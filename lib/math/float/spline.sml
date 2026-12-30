(* Piecewise cubic (natural, clamped, not-a-knot), Fritsch-Carlson monotone
   PCHIP, and Akima splines with exact first and second derivatives, plus
   Cox-de Boor B-spline and natural cubic regression bases. *)

(* Implements: SPLINE *)
structure Spline :> SPLINE =
struct
  datatype kind =
      NaturalCubic
    | ClampedCubic of real * real
    | NotAKnotCubic
    | MonotonePchip
    | Akima

  datatype extrap_mode =
      ExtrapZero
    | ExtrapClamp
    | ExtrapLinear
    | ExtrapPeriodic

  type t = {
    xs : real vector,
    a : real vector,
    b : real vector,
    c : real vector,
    d : real vector
  }

  (* Pure-SML O(n) Thomas tridiagonal solver (lower/upper have length max(0, n - 1)). *)
  fun solveTridiagonal (lower : real vector, diag : real vector, upper : real vector, rhs : real vector) : real vector =
    let
      val n = Vector.length diag
      val expectedOff = if n <= 1 then 0 else n - 1
      val () =
        if Vector.length rhs <> n
           orelse Vector.length lower <> expectedOff
           orelse Vector.length upper <> expectedOff then
          MathError.raiseError (MathError.DimensionMismatch, "Spline.solveTridiagonal",
            "inconsistent tridiagonal system lengths")
        else ()
    in
      if n = 0 then Vector.fromList []
      else
        let
          val d0 = Vector.sub (diag, 0)
          val () =
            if not (Real.isFinite d0) orelse Real.== (d0, 0.0) then
              MathError.raiseError (MathError.Singular, "Spline.solveTridiagonal",
                "zero or non-finite initial diagonal pivot")
            else ()
          val c' = RealArray.array (n, 0.0)
          val r' = RealArray.array (n, 0.0)
          val () = RealArray.update (r', 0, Vector.sub (rhs, 0) / d0)
          val () = if n > 1 then RealArray.update (c', 0, Vector.sub (upper, 0) / d0) else ()
          fun fwd i =
            if i >= n then ()
            else
              let
                val li = Vector.sub (lower, i - 1)
                val di = Vector.sub (diag, i)
                val denom = di - li * RealArray.sub (c', i - 1)
                val () =
                  if not (Real.isFinite denom) orelse Real.== (denom, 0.0) then
                    MathError.raiseError (MathError.Singular, "Spline.solveTridiagonal",
                      "zero or non-finite pivot during tridiagonal elimination")
                  else ()
                val rhsVal = (Vector.sub (rhs, i) - li * RealArray.sub (r', i - 1)) / denom
                val () = RealArray.update (r', i, rhsVal)
                val () =
                  if i + 1 < n then
                    RealArray.update (c', i, Vector.sub (upper, i) / denom)
                  else ()
              in
                fwd (i + 1)
              end
          val () = fwd 1
          val x = RealArray.array (n, 0.0)
          val () = RealArray.update (x, n - 1, RealArray.sub (r', n - 1))
          fun bwd i =
            if i < 0 then ()
            else
              let
                val xi = RealArray.sub (r', i) - RealArray.sub (c', i) * RealArray.sub (x, i + 1)
              in
                RealArray.update (x, i, xi);
                bwd (i - 1)
              end
          val () = bwd (n - 2)
          val res = Vector.tabulate (n, fn i => RealArray.sub (x, i))
          val () =
            if Vector.all Real.isFinite res then ()
            else
              MathError.raiseError (MathError.Singular, "Spline.solveTridiagonal",
                "non-finite tridiagonal solution")
        in
          res
        end
    end

  fun fromSecondDerivs (xs : real vector, ys : real vector, hs : real vector, ds : real vector, m : real array) : t =
    let
      val segs = Vector.length xs - 1
      val a = Vector.tabulate (segs, fn i => Vector.sub (ys, i))
      val b = Vector.tabulate (segs, fn i =>
        Vector.sub (ds, i) - (Vector.sub (hs, i) / 6.0) * (2.0 * Array.sub (m, i) + Array.sub (m, i + 1)))
      val c = Vector.tabulate (segs, fn i => 0.5 * Array.sub (m, i))
      val d = Vector.tabulate (segs, fn i =>
        (Array.sub (m, i + 1) - Array.sub (m, i)) / (6.0 * Vector.sub (hs, i)))
    in
      {xs = xs, a = a, b = b, c = c, d = d}
    end

  fun fromSlopes (xs : real vector, ys : real vector, hs : real vector, ds : real vector, slopes : real array) : t =
    let
      val segs = Vector.length xs - 1
      val a = Vector.tabulate (segs, fn i => Vector.sub (ys, i))
      val b = Vector.tabulate (segs, fn i => Array.sub (slopes, i))
      val c = Vector.tabulate (segs, fn i =>
        let
          val hi = Vector.sub (hs, i)
          val di = Vector.sub (ds, i)
          val m0 = Array.sub (slopes, i)
          val m1 = Array.sub (slopes, i + 1)
        in
          (3.0 * di - 2.0 * m0 - m1) / hi
        end)
      val d = Vector.tabulate (segs, fn i =>
        let
          val hi = Vector.sub (hs, i)
          val di = Vector.sub (ds, i)
          val m0 = Array.sub (slopes, i)
          val m1 = Array.sub (slopes, i + 1)
        in
          (m0 + m1 - 2.0 * di) / (hi * hi)
        end)
    in
      {xs = xs, a = a, b = b, c = c, d = d}
    end

  fun fitNatural (xs, ys, hs, ds) =
    let
      val n = Vector.length xs
      val m = Array.array (n, 0.0)
    in
      if n <= 2 then fromSecondDerivs (xs, ys, hs, ds, m)
      else
        let
          val interior = n - 2
          val offLen = if interior <= 1 then 0 else interior - 1
          val lo = Vector.tabulate (offLen, fn k => Vector.sub (hs, k + 1))
          val dg = Vector.tabulate (interior, fn k =>
            2.0 * (Vector.sub (hs, k) + Vector.sub (hs, k + 1)))
          val up = Vector.tabulate (offLen, fn k => Vector.sub (hs, k + 1))
          val rh = Vector.tabulate (interior, fn k =>
            6.0 * (Vector.sub (ds, k + 1) - Vector.sub (ds, k)))
          val sol = solveTridiagonal (lo, dg, up, rh)
          fun copy k =
            if k >= interior then ()
            else (Array.update (m, k + 1, Vector.sub (sol, k)); copy (k + 1))
          val () = copy 0
        in
          fromSecondDerivs (xs, ys, hs, ds, m)
        end
    end

  fun fitClamped (dy0, dyn, xs, ys, hs, ds) =
    let
      val () =
        if not (Real.isFinite dy0) orelse not (Real.isFinite dyn) then
          MathError.raiseError (MathError.Domain, "Spline.fit",
            "clamped endpoint derivatives must be finite")
        else ()
      val n = Vector.length xs
      val h0 = Vector.sub (hs, 0)
      val hLast = Vector.sub (hs, n - 2)
      val lo = Vector.tabulate (n - 1, fn k => Vector.sub (hs, k))
      val dg = Vector.tabulate (n, fn i =>
        if i = 0 then 2.0 * h0
        else if i = n - 1 then 2.0 * hLast
        else 2.0 * (Vector.sub (hs, i - 1) + Vector.sub (hs, i)))
      val up = Vector.tabulate (n - 1, fn k => Vector.sub (hs, k))
      val rh = Vector.tabulate (n, fn i =>
        if i = 0 then 6.0 * (Vector.sub (ds, 0) - dy0)
        else if i = n - 1 then 6.0 * (dyn - Vector.sub (ds, n - 2))
        else 6.0 * (Vector.sub (ds, i) - Vector.sub (ds, i - 1)))
      val sol = solveTridiagonal (lo, dg, up, rh)
      val m = Array.tabulate (n, fn i => Vector.sub (sol, i))
    in
      fromSecondDerivs (xs, ys, hs, ds, m)
    end

  fun fitNotAKnot (xs, ys, hs, ds) =
    let
      val n = Vector.length xs
      val m = Array.array (n, 0.0)
    in
      if n = 2 then
        fromSecondDerivs (xs, ys, hs, ds, m)
      else if n = 3 then
        let
          val mConst = 2.0 * (Vector.sub (ds, 1) - Vector.sub (ds, 0)) / (Vector.sub (hs, 0) + Vector.sub (hs, 1))
        in
          Array.update (m, 0, mConst);
          Array.update (m, 1, mConst);
          Array.update (m, 2, mConst);
          fromSecondDerivs (xs, ys, hs, ds, m)
        end
      else
        let
          val interior = n - 2
          val h0 = Vector.sub (hs, 0)
          val h1 = Vector.sub (hs, 1)
          val p = Vector.sub (hs, n - 3)
          val q = Vector.sub (hs, n - 2)
          val last = interior - 1
          val lo = Vector.tabulate (interior - 1, fn j =>
            if j = last - 1 then p * p - q * q
            else Vector.sub (hs, j + 1))
          val dg = Vector.tabulate (interior, fn k =>
            if k = 0 then (h0 + h1) * (h0 + 2.0 * h1)
            else if k = last then (p + q) * (2.0 * p + q)
            else 2.0 * (Vector.sub (hs, k) + Vector.sub (hs, k + 1)))
          val up = Vector.tabulate (interior - 1, fn k =>
            if k = 0 then h1 * h1 - h0 * h0
            else Vector.sub (hs, k + 1))
          val rh = Vector.tabulate (interior, fn k =>
            if k = 0 then 6.0 * h1 * (Vector.sub (ds, 1) - Vector.sub (ds, 0))
            else if k = last then 6.0 * p * (Vector.sub (ds, n - 2) - Vector.sub (ds, n - 3))
            else 6.0 * (Vector.sub (ds, k + 1) - Vector.sub (ds, k)))
          val sol = solveTridiagonal (lo, dg, up, rh)
          fun copy k =
            if k >= interior then ()
            else (Array.update (m, k + 1, Vector.sub (sol, k)); copy (k + 1))
          val () = copy 0
          val m1 = Array.sub (m, 1)
          val m2 = Array.sub (m, 2)
          val mNm2 = Array.sub (m, n - 2)
          val mNm3 = Array.sub (m, n - 3)
          val () = Array.update (m, 0, ((h0 + h1) * m1 - h0 * m2) / h1)
          val () = Array.update (m, n - 1, ((p + q) * mNm2 - q * mNm3) / p)
        in
          fromSecondDerivs (xs, ys, hs, ds, m)
        end
    end

  fun sameSign (a : real, b : real) : bool =
    (a > 0.0 andalso b > 0.0) orelse (a < 0.0 andalso b < 0.0)

  fun pchipEndSlope (h0, h1, d0, d1) =
    let
      val raw = ((2.0 * h0 + h1) * d0 - h0 * d1) / (h0 + h1)
    in
      if not (sameSign (raw, d0)) then 0.0
      else if not (sameSign (d0, d1)) andalso Real.abs raw > 3.0 * Real.abs d0 then
        3.0 * d0
      else
        raw
    end

  fun fitPchip (xs, ys, hs, ds) =
    let
      val n = Vector.length xs
      val slopes = Array.array (n, 0.0)
    in
      if n = 2 then
        let val d0 = Vector.sub (ds, 0)
        in
          Array.update (slopes, 0, d0);
          Array.update (slopes, 1, d0);
          fromSlopes (xs, ys, hs, ds, slopes)
        end
      else
        let
          fun fillInterior i =
            if i >= n - 1 then ()
            else
              let
                val dPrev = Vector.sub (ds, i - 1)
                val dCur = Vector.sub (ds, i)
                val mi =
                  if not (sameSign (dPrev, dCur)) then 0.0
                  else
                    let
                      val hPrev = Vector.sub (hs, i - 1)
                      val hCur = Vector.sub (hs, i)
                      val w1 = 2.0 * hCur + hPrev
                      val w2 = hCur + 2.0 * hPrev
                    in
                      (w1 + w2) / (w1 / dPrev + w2 / dCur)
                    end
              in
                Array.update (slopes, i, mi);
                fillInterior (i + 1)
              end
          val () = fillInterior 1
          val () = Array.update (slopes, 0,
            pchipEndSlope (Vector.sub (hs, 0), Vector.sub (hs, 1),
                           Vector.sub (ds, 0), Vector.sub (ds, 1)))
          val () = Array.update (slopes, n - 1,
            pchipEndSlope (Vector.sub (hs, n - 2), Vector.sub (hs, n - 3),
                           Vector.sub (ds, n - 2), Vector.sub (ds, n - 3)))
        in
          fromSlopes (xs, ys, hs, ds, slopes)
        end
    end

  fun fitAkima (xs, ys, hs, ds) =
    let
      val n = Vector.length xs
      val slopes = Array.array (n, 0.0)
    in
      if n = 2 then
        let val d0 = Vector.sub (ds, 0)
        in
          Array.update (slopes, 0, d0);
          Array.update (slopes, 1, d0);
          fromSlopes (xs, ys, hs, ds, slopes)
        end
      else
        let
          val m = n - 1
          (* Extended secant array shifted by +2: ext[k + 2] = s_k for k = -2 .. m + 1 *)
          val ext = Array.array (m + 4, 0.0)
          fun copySec i =
            if i >= m then ()
            else (Array.update (ext, i + 2, Vector.sub (ds, i)); copySec (i + 1))
          val () = copySec 0
          val s0 = Array.sub (ext, 2)
          val s1 = Array.sub (ext, 3)
          val sm1 = 2.0 * s0 - s1
          val sm2 = 2.0 * sm1 - s0
          val () = Array.update (ext, 1, sm1)
          val () = Array.update (ext, 0, sm2)
          val slast = Array.sub (ext, m + 1)
          val sprev = Array.sub (ext, m)
          val sp1 = 2.0 * slast - sprev
          val sp2 = 2.0 * sp1 - slast
          val () = Array.update (ext, m + 2, sp1)
          val () = Array.update (ext, m + 3, sp2)
          fun fillSlopes i =
            if i >= n then ()
            else
              let
                val sm2i = Array.sub (ext, i)
                val sm1i = Array.sub (ext, i + 1)
                val s0i = Array.sub (ext, i + 2)
                val s1i = Array.sub (ext, i + 3)
                val w1 = Real.abs (s1i - s0i)
                val w2 = Real.abs (sm1i - sm2i)
                val mi =
                  if Real.== (w1 + w2, 0.0) then 0.5 * (sm1i + s0i)
                  else (w1 * sm1i + w2 * s0i) / (w1 + w2)
              in
                Array.update (slopes, i, mi);
                fillSlopes (i + 1)
              end
          val () = fillSlopes 0
        in
          fromSlopes (xs, ys, hs, ds, slopes)
        end
    end

  fun fit (k : kind) (xs : real vector, ys : real vector) : t =
    let
      val n = Vector.length xs
      val () =
        if n <> Vector.length ys then
          MathError.raiseError (MathError.DimensionMismatch, "Spline.fit",
            "xs and ys must have equal length")
        else if n < 2 then
          MathError.raiseError (MathError.Domain, "Spline.fit",
            "at least 2 knots are required")
        else ()
      fun validate i =
        if i >= n then ()
        else
          let
            val xi = Vector.sub (xs, i)
            val yi = Vector.sub (ys, i)
          in
            if not (Real.isFinite xi) orelse not (Real.isFinite yi) then
              MathError.raiseError (MathError.Domain, "Spline.fit",
                "non-finite knot coordinate")
            else if i > 0 andalso xi <= Vector.sub (xs, i - 1) then
              MathError.raiseError (MathError.Domain, "Spline.fit",
                "xs must be strictly increasing")
            else validate (i + 1)
          end
      val () = validate 0
      val hs = Vector.tabulate (n - 1, fn i => Vector.sub (xs, i + 1) - Vector.sub (xs, i))
      val ds = Vector.tabulate (n - 1, fn i =>
        (Vector.sub (ys, i + 1) - Vector.sub (ys, i)) / Vector.sub (hs, i))
      val () =
        if Vector.all Real.isFinite hs andalso Vector.all Real.isFinite ds then ()
        else
          MathError.raiseError (MathError.Domain, "Spline.fit",
            "knot spacing or secant slope overflowed")
    in
      case k of
        NaturalCubic => fitNatural (xs, ys, hs, ds)
      | ClampedCubic (dy0, dyn) => fitClamped (dy0, dyn, xs, ys, hs, ds)
      | NotAKnotCubic => fitNotAKnot (xs, ys, hs, ds)
      | MonotonePchip => fitPchip (xs, ys, hs, ds)
      | Akima => fitAkima (xs, ys, hs, ds)
    end

  fun domain ({xs, ...} : t) =
    (Vector.sub (xs, 0), Vector.sub (xs, Vector.length xs - 1))

  (* Binary search returning segment index i in 0 .. n - 2. *)
  fun findSegment (xs : real vector, x : real) : int =
    let
      val segs = Vector.length xs - 1
    in
      if x <= Vector.sub (xs, 0) then 0
      else if x >= Vector.sub (xs, segs) then segs - 1
      else BinarySearch.partitionPoint (fn j => Vector.sub (xs, j) <= x) (1, segs) - 1
    end

  fun eval (s as {xs, a, b, c, d} : t, x : real) : real =
    let
      val i = findSegment (xs, x)
      val dx = x - Vector.sub (xs, i)
      val _ = s
    in
      Vector.sub (a, i)
      + dx * (Vector.sub (b, i) + dx * (Vector.sub (c, i) + dx * Vector.sub (d, i)))
    end

  fun deriv ({xs, b, c, d, ...} : t, x : real) : real =
    let
      val i = findSegment (xs, x)
      val dx = x - Vector.sub (xs, i)
    in
      Vector.sub (b, i) + dx * (2.0 * Vector.sub (c, i) + 3.0 * dx * Vector.sub (d, i))
    end

  fun secondDeriv ({xs, c, d, ...} : t, x : real) : real =
    let
      val i = findSegment (xs, x)
      val dx = x - Vector.sub (xs, i)
    in
      2.0 * Vector.sub (c, i) + 6.0 * dx * Vector.sub (d, i)
    end

  fun sample (s : t, n : int) : (real * real) vector =
    if n < 1 then
      MathError.raiseError (MathError.Domain, "Spline.sample", "count must be at least 1")
    else
      let
        val (x0, x1) = domain s
      in
        if n = 1 then Vector.fromList [(x0, eval (s, x0))]
        else
          let val inv = 1.0 / Real.fromInt (n - 1)
          in
            Vector.tabulate (n, fn i =>
              let
                val x = if i = n - 1 then x1 else x0 + (x1 - x0) * (Real.fromInt i * inv)
              in
                (x, eval (s, x))
              end)
          end
      end

  (* ---- B-spline and natural cubic regression bases ---- *)

  fun clampedKnotVector {interiorKnots : real vector, degree : int, lo : real, hi : real} : real vector =
    let
      val () =
        if degree < 0 then
          MathError.raiseError (MathError.Domain, "Spline.clampedKnotVector",
            "degree must be non-negative")
        else if not (Real.isFinite lo) orelse not (Real.isFinite hi) orelse lo >= hi then
          MathError.raiseError (MathError.Domain, "Spline.clampedKnotVector",
            "require finite lo < hi")
        else ()
      val nInt = Vector.length interiorKnots
      fun chk i =
        if i >= nInt then ()
        else
          let val ti = Vector.sub (interiorKnots, i)
          in
            if not (Real.isFinite ti) then
              MathError.raiseError (MathError.Domain, "Spline.clampedKnotVector",
                "non-finite interior knot")
            else if ti < lo orelse ti > hi then
              MathError.raiseError (MathError.Domain, "Spline.clampedKnotVector",
                "interior knot outside [lo, hi]")
            else if i > 0 andalso ti < Vector.sub (interiorKnots, i - 1) then
              MathError.raiseError (MathError.Domain, "Spline.clampedKnotVector",
                "interior knots must be non-decreasing")
            else chk (i + 1)
          end
      val () = chk 0
      val m = 2 * (degree + 1) + nInt
    in
      Vector.tabulate (m, fn i =>
        if i <= degree then lo
        else if i < degree + 1 + nInt then Vector.sub (interiorKnots, i - degree - 1)
        else hi)
    end

  fun validateBsplineSpec (whereName : string, knots : real vector, degree : int) : int * int * real * real =
    let
      val () =
        if degree < 0 then
          MathError.raiseError (MathError.Domain, whereName, "degree must be non-negative")
        else ()
      val m = Vector.length knots
      val () =
        if m < 2 * degree + 2 then
          MathError.raiseError (MathError.Domain, whereName,
            "knot vector too short for degree")
        else ()
      fun chk i =
        if i >= m then ()
        else
          let val ki = Vector.sub (knots, i)
          in
            if not (Real.isFinite ki) then
              MathError.raiseError (MathError.Domain, whereName, "non-finite knot value")
            else if i > 0 andalso ki < Vector.sub (knots, i - 1) then
              MathError.raiseError (MathError.Domain, whereName, "knots must be non-decreasing")
            else chk (i + 1)
          end
      val () = chk 0
      val tLo = Vector.sub (knots, degree)
      val tHi = Vector.sub (knots, m - degree - 1)
      val () =
        if tLo >= tHi then
          MathError.raiseError (MathError.Domain, whereName,
            "boundary knot interval [t_k, t_{m-k-1}] must have positive width")
        else ()
    in
      (m, m - degree - 1, tLo, tHi)
    end

  (* Cox-de Boor Algorithm A2.3 (Piegl & Tiller, The NURBS Book) for x in [tLo, tHi]. *)
  fun evalBsplineInDomain (knots : real vector, m : int, d : int, nBasis : int, tHi : real,
                           x : real, maxDeriv : int) : real vector vector =
    let
      val mu =
        if x >= tHi then
          BinarySearch.partitionPoint (fn j => Vector.sub (knots, j) < tHi) (d + 1, m - d - 1) - 1
        else
          BinarySearch.partitionPoint (fn j => Vector.sub (knots, j) <= x) (d + 1, m - d - 1) - 1
      val dp1 = d + 1
      val ndu = RealArray.array (dp1 * dp1, 0.0)
      val left = RealArray.array (dp1, 0.0)
      val right = RealArray.array (dp1, 0.0)
      val () = RealArray.update (ndu, 0, 1.0)
      fun buildNdu j =
        if j > d then ()
        else
          let
            val () = RealArray.update (left, j, x - Vector.sub (knots, mu + 1 - j))
            val () = RealArray.update (right, j, Vector.sub (knots, mu + j) - x)
            fun inner (r, saved) =
              if r >= j then RealArray.update (ndu, j * dp1 + j, saved)
              else
                let
                  val den = RealArray.sub (right, r + 1) + RealArray.sub (left, j - r)
                  val () = RealArray.update (ndu, j * dp1 + r, den)
                  val temp = RealArray.sub (ndu, r * dp1 + (j - 1)) / den
                  val () = RealArray.update (ndu, r * dp1 + j, saved + RealArray.sub (right, r + 1) * temp)
                in
                  inner (r + 1, RealArray.sub (left, j - r) * temp)
                end
          in
            inner (0, 0.0);
            buildNdu (j + 1)
          end
      val () = buildNdu 1
      val out = RealArray.array ((maxDeriv + 1) * dp1, 0.0)
      fun loadVals j =
        if j > d then ()
        else (RealArray.update (out, j, RealArray.sub (ndu, j * dp1 + d)); loadVals (j + 1))
      val () = loadVals 0
      val kMax = Int.min (d, maxDeriv)
      val a = RealArray.array (2 * dp1, 0.0)
      fun derivLoop r =
        if r > d then ()
        else
          let
            val () = RealArray.update (a, 0, 1.0)
            fun kLoop (k, s1, s2) =
              if k > kMax then ()
              else
                let
                  val rk = r - k
                  val pk = d - k
                  val dAcc = ref 0.0
                  val () =
                    if r >= k then
                      let
                        val v = RealArray.sub (a, s1 * dp1) / RealArray.sub (ndu, (pk + 1) * dp1 + rk)
                      in
                        RealArray.update (a, s2 * dp1, v);
                        dAcc := v * RealArray.sub (ndu, rk * dp1 + pk)
                      end
                    else ()
                  val j1 = if rk >= ~1 then 1 else ~rk
                  val j2 = if r - 1 <= pk then k - 1 else d - r
                  fun jLp j =
                    if j > j2 then ()
                    else
                      let
                        val v =
                          (RealArray.sub (a, s1 * dp1 + j) - RealArray.sub (a, s1 * dp1 + (j - 1)))
                          / RealArray.sub (ndu, (pk + 1) * dp1 + (rk + j))
                      in
                        RealArray.update (a, s2 * dp1 + j, v);
                        dAcc := !dAcc + v * RealArray.sub (ndu, (rk + j) * dp1 + pk);
                        jLp (j + 1)
                      end
                  val () = jLp j1
                  val () =
                    if r <= pk then
                      let
                        val v = ~(RealArray.sub (a, s1 * dp1 + (k - 1)))
                                / RealArray.sub (ndu, (pk + 1) * dp1 + r)
                      in
                        RealArray.update (a, s2 * dp1 + k, v);
                        dAcc := !dAcc + v * RealArray.sub (ndu, r * dp1 + pk)
                      end
                    else ()
                in
                  RealArray.update (out, k * dp1 + r, !dAcc);
                  kLoop (k + 1, s2, s1)
                end
          in
            kLoop (1, 0, 1);
            derivLoop (r + 1)
          end
      val () = if kMax >= 1 then derivLoop 0 else ()
      fun scaleDerivs (k, fac) =
        if k > kMax then ()
        else
          let
            val nextFac = fac * Real.fromInt (d - k + 1)
            fun jLp j =
              if j > d then ()
              else
                (RealArray.update (out, k * dp1 + j, RealArray.sub (out, k * dp1 + j) * nextFac);
                 jLp (j + 1))
          in
            jLp 0;
            scaleDerivs (k + 1, nextFac)
          end
      val () = scaleDerivs (1, 1.0)
      val startIdx = mu - d
    in
      Vector.tabulate (maxDeriv + 1, fn k =>
        Vector.tabulate (nBasis, fn j =>
          if j >= startIdx andalso j <= startIdx + d then
            RealArray.sub (out, k * dp1 + (j - startIdx))
          else
            0.0))
    end

  fun bsplineBasisAndDerivs {knots : real vector, degree : int, maxDeriv : int, extrap : extrap_mode}
      : real -> real vector vector =
    let
      val () =
        if maxDeriv < 0 then
          MathError.raiseError (MathError.Domain, "Spline.bsplineBasisAndDerivs",
            "maxDeriv must be non-negative")
        else ()
      val (m, nBasis, tLo, tHi) = validateBsplineSpec ("Spline.bsplineBasisAndDerivs", knots, degree)
      val span = tHi - tLo
      val zeroRow = Vector.tabulate (nBasis, fn _ => 0.0)
      val zeroTbl = Vector.tabulate (maxDeriv + 1, fn _ => zeroRow)
      val boundaryOpt =
        case extrap of
          ExtrapLinear =>
            SOME (evalBsplineInDomain (knots, m, degree, nBasis, tHi, tLo, 1),
                  evalBsplineInDomain (knots, m, degree, nBasis, tHi, tHi, 1))
        | _ => NONE
    in
      fn x : real =>
        if not (Real.isFinite x) then
          MathError.raiseError (MathError.Domain, "Spline.bsplineBasisAndDerivs",
            "non-finite evaluation point")
        else if x >= tLo andalso x <= tHi then
          evalBsplineInDomain (knots, m, degree, nBasis, tHi, x, maxDeriv)
        else
          case extrap of
            ExtrapZero => zeroTbl
          | ExtrapClamp =>
              let val xc = if x < tLo then tLo else tHi
              in evalBsplineInDomain (knots, m, degree, nBasis, tHi, xc, maxDeriv) end
          | ExtrapPeriodic =>
              let
                val cycles = Real.realFloor ((x - tLo) / span)
                val xw0 = x - cycles * span
                val xw = if xw0 < tLo orelse xw0 >= tHi then tLo else xw0
              in
                evalBsplineInDomain (knots, m, degree, nBasis, tHi, xw, maxDeriv)
              end
          | ExtrapLinear =>
              let
                val (leftTbl, rightTbl) = valOf boundaryOpt
                val (bTbl, dx) =
                  if x < tLo then (leftTbl, x - tLo)
                  else (rightTbl, x - tHi)
                val b0 = Vector.sub (bTbl, 0)
                val b1 = Vector.sub (bTbl, 1)
                val valRow = Vector.tabulate (nBasis, fn j =>
                  Vector.sub (b0, j) + dx * Vector.sub (b1, j))
              in
                Vector.tabulate (maxDeriv + 1, fn k =>
                  if k = 0 then valRow
                  else if k = 1 then b1
                  else zeroRow)
              end
    end

  fun bsplineBasis {knots : real vector, degree : int, extrap : extrap_mode} : real -> real vector =
    let
      val (m, nBasis, tLo, tHi) = validateBsplineSpec ("Spline.bsplineBasis", knots, degree)
      val span = tHi - tLo
      val zeroRow = Vector.tabulate (nBasis, fn _ => 0.0)
      val boundaryOpt =
        case extrap of
          ExtrapLinear =>
            SOME (evalBsplineInDomain (knots, m, degree, nBasis, tHi, tLo, 1),
                  evalBsplineInDomain (knots, m, degree, nBasis, tHi, tHi, 1))
        | _ => NONE
    in
      fn x : real =>
        if not (Real.isFinite x) then
          MathError.raiseError (MathError.Domain, "Spline.bsplineBasis",
            "non-finite evaluation point")
        else if x >= tLo andalso x <= tHi then
          Vector.sub (evalBsplineInDomain (knots, m, degree, nBasis, tHi, x, 0), 0)
        else
          case extrap of
            ExtrapZero => zeroRow
          | ExtrapClamp =>
              let val xc = if x < tLo then tLo else tHi
              in Vector.sub (evalBsplineInDomain (knots, m, degree, nBasis, tHi, xc, 0), 0) end
          | ExtrapPeriodic =>
              let
                val cycles = Real.realFloor ((x - tLo) / span)
                val xw0 = x - cycles * span
                val xw = if xw0 < tLo orelse xw0 >= tHi then tLo else xw0
              in
                Vector.sub (evalBsplineInDomain (knots, m, degree, nBasis, tHi, xw, 0), 0)
              end
          | ExtrapLinear =>
              let
                val (leftTbl, rightTbl) = valOf boundaryOpt
                val (bTbl, dx) =
                  if x < tLo then (leftTbl, x - tLo)
                  else (rightTbl, x - tHi)
                val b0 = Vector.sub (bTbl, 0)
                val b1 = Vector.sub (bTbl, 1)
              in
                Vector.tabulate (nBasis, fn j =>
                  Vector.sub (b0, j) + dx * Vector.sub (b1, j))
              end
    end

  (* Complete Householder QR nullspace Q[:, 2..] for an nSub x 2 constraint matrix C. *)
  fun twoColNullspace (nSub : int, c0 : real vector, c1 : real vector) : RealArray.array =
    let
      val nOut = nSub - 2
      val a0 = RealArray.tabulate (nSub, fn i => Vector.sub (c0, i))
      val a1 = RealArray.tabulate (nSub, fn i => Vector.sub (c1, i))
      val q = RealArray.tabulate (nSub * nSub, fn k =>
        if k div nSub = k mod nSub then 1.0 else 0.0)
      fun applyHouseholderRight (v : RealArray.array, startRow : int, beta : real) =
        let
          fun rowLoop r =
            if r >= nSub then ()
            else
              let
                val rowOff = r * nSub
                fun dotLoop (j, acc) =
                  if j >= nSub then acc
                  else dotLoop (j + 1, acc + RealArray.sub (q, rowOff + j) * RealArray.sub (v, j))
                val s = beta * dotLoop (startRow, 0.0)
                fun updLoop j =
                  if j >= nSub then ()
                  else
                    (RealArray.update (q, rowOff + j,
                       RealArray.sub (q, rowOff + j) - s * RealArray.sub (v, j));
                     updLoop (j + 1))
              in
                updLoop startRow;
                rowLoop (r + 1)
              end
        in
          rowLoop 0
        end
      fun stepCol (colArr : RealArray.array, otherOpt : RealArray.array option, startRow : int) =
        let
          fun maxAbsLoop (i, mx) =
            if i >= nSub then mx
            else maxAbsLoop (i + 1, Real.max (mx, Real.abs (RealArray.sub (colArr, i))))
          val scale = maxAbsLoop (startRow, 0.0)
        in
          if not (Real.isFinite scale) orelse Real.== (scale, 0.0) then ()
          else
            let
              val invScale = 1.0 / scale
              fun normSqLoop (i, acc) =
                if i >= nSub then acc
                else
                  let val u = RealArray.sub (colArr, i) * invScale
                  in normSqLoop (i + 1, acc + u * u) end
              val nrm = Math.sqrt (normSqLoop (startRow, 0.0))
              val x0 = RealArray.sub (colArr, startRow) * invScale
              val sgn = if x0 >= 0.0 then nrm else ~nrm
              val v = RealArray.array (nSub, 0.0)
              val v0 = x0 + sgn
              val () = RealArray.update (v, startRow, v0)
              fun copyTail (i, tailSq) =
                if i >= nSub then tailSq
                else
                  let val ui = RealArray.sub (colArr, i) * invScale
                  in RealArray.update (v, i, ui); copyTail (i + 1, tailSq + ui * ui) end
              val vNormSq = v0 * v0 + copyTail (startRow + 1, 0.0)
            in
              if vNormSq <= 1.0e~300 then ()
              else
                let
                  val beta = 2.0 / vNormSq
                  val () =
                    case otherOpt of
                      NONE => ()
                    | SOME other =>
                        let
                          fun dotO (i, acc) =
                            if i >= nSub then acc
                            else dotO (i + 1, acc + RealArray.sub (v, i) * RealArray.sub (other, i))
                          val s = beta * dotO (startRow, 0.0)
                          fun updO i =
                            if i >= nSub then ()
                            else
                              (RealArray.update (other, i,
                                 RealArray.sub (other, i) - s * RealArray.sub (v, i));
                               updO (i + 1))
                        in
                          updO startRow
                        end
                in
                  applyHouseholderRight (v, startRow, beta)
                end
            end
        end
      val () = stepCol (a0, SOME a1, 0)
      val () = stepCol (a1, NONE, 1)
    in
      RealArray.tabulate (nSub * nOut, fn k =>
        let
          val r = k div nOut
          val c = (k mod nOut) + 2
        in
          RealArray.sub (q, r * nSub + c)
        end)
    end

  fun naturalCubicBasis {knots : real vector, includeIntercept : bool} : real -> real vector =
    let
      val kCount = Vector.length knots
      val () =
        if kCount < 2 then
          MathError.raiseError (MathError.Domain, "Spline.naturalCubicBasis",
            "at least 2 boundary knots are required")
        else ()
      fun chk i =
        if i >= kCount then ()
        else
          let val ki = Vector.sub (knots, i)
          in
            if not (Real.isFinite ki) then
              MathError.raiseError (MathError.Domain, "Spline.naturalCubicBasis",
                "non-finite knot value")
            else if i > 0 andalso ki <= Vector.sub (knots, i - 1) then
              MathError.raiseError (MathError.Domain, "Spline.naturalCubicBasis",
                "knots must be strictly increasing")
            else chk (i + 1)
          end
      val () = chk 0
      val k0 = Vector.sub (knots, 0)
      val kLast = Vector.sub (knots, kCount - 1)
      val interior = Vector.tabulate (kCount - 2, fn i => Vector.sub (knots, i + 1))
      val fullKnots = clampedKnotVector {interiorKnots = interior, degree = 3, lo = k0, hi = kLast}
      val m = Vector.length fullKnots
      val nFull = m - 4
      val d2LoTbl = evalBsplineInDomain (fullKnots, m, 3, nFull, kLast, k0, 2)
      val d2HiTbl = evalBsplineInDomain (fullKnots, m, 3, nFull, kLast, kLast, 2)
      val d2LoFull = Vector.sub (d2LoTbl, 2)
      val d2HiFull = Vector.sub (d2HiTbl, 2)
      val offset = if includeIntercept then 0 else 1
      val nSub = nFull - offset
      val nOut = nSub - 2
      val c0 = Vector.tabulate (nSub, fn j => Vector.sub (d2LoFull, j + offset))
      val c1 = Vector.tabulate (nSub, fn j => Vector.sub (d2HiFull, j + offset))
      val qNull = twoColNullspace (nSub, c0, c1)
      fun projectVec (bFull : real vector) : real vector =
        Vector.tabulate (nOut, fn c =>
          let
            fun dot (j, acc) =
              if j >= nSub then acc
              else dot (j + 1, acc + Vector.sub (bFull, j + offset) * RealArray.sub (qNull, j * nOut + c))
          in
            dot (0, 0.0)
          end)
      val vLo = projectVec (Vector.sub (d2LoTbl, 0))
      val dLo = projectVec (Vector.sub (d2LoTbl, 1))
      val vHi = projectVec (Vector.sub (d2HiTbl, 0))
      val dHi = projectVec (Vector.sub (d2HiTbl, 1))
    in
      fn x : real =>
        if not (Real.isFinite x) then
          MathError.raiseError (MathError.Domain, "Spline.naturalCubicBasis",
            "non-finite evaluation point")
        else if x < k0 then
          let val dx = x - k0
          in Vector.tabulate (nOut, fn c => Vector.sub (vLo, c) + dx * Vector.sub (dLo, c)) end
        else if x > kLast then
          let val dx = x - kLast
          in Vector.tabulate (nOut, fn c => Vector.sub (vHi, c) + dx * Vector.sub (dHi, c)) end
        else
          projectVec (Vector.sub (evalBsplineInDomain (fullKnots, m, 3, nFull, kLast, x, 0), 0))
    end
end
