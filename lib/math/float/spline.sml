(* Piecewise cubic (natural, clamped, not-a-knot, periodic), Fritsch-Carlson
   monotone PCHIP, and Akima splines with exact first/second derivatives and
   exact definite integration, plus Cox-de Boor B-spline and natural cubic
   regression bases over unboxed `RealVector.vector`. *)

(* Implements: SPLINE *)
structure Spline :> SPLINE =
struct
  datatype kind =
      NaturalCubic
    | ClampedCubic of real * real
    | NotAKnotCubic
    | PeriodicCubic
    | MonotonePchip
    | Akima

  datatype extrap_mode =
      ExtrapZero
    | ExtrapClamp
    | ExtrapLinear
    | ExtrapPeriodic

  type t = {
    xs : RealVector.vector,
    a : RealVector.vector,
    b : RealVector.vector,
    c : RealVector.vector,
    d : RealVector.vector,
    periodic : bool
  }

  (* Pure-SML O(n) Thomas tridiagonal solver (lower/upper have length max(0, n - 1)). *)
  fun solveTridiagonal (lower : RealVector.vector, diag : RealVector.vector,
                        upper : RealVector.vector, rhs : RealVector.vector) : RealVector.vector =
    let
      val n = RealVector.length diag
      val expectedOff = if n <= 1 then 0 else n - 1
      val () =
        if RealVector.length rhs <> n
           orelse RealVector.length lower <> expectedOff
           orelse RealVector.length upper <> expectedOff then
          MathError.raiseError (MathError.DimensionMismatch, "Spline.solveTridiagonal",
            "inconsistent tridiagonal system lengths")
        else ()
    in
      if n = 0 then RealVector.fromList []
      else
        let
          val d0 = RealVector.sub (diag, 0)
          val () =
            if not (Real.isFinite d0) orelse Real.== (d0, 0.0) then
              MathError.raiseError (MathError.Singular, "Spline.solveTridiagonal",
                "zero or non-finite initial diagonal pivot")
            else ()
          val c' = RealArray.array (n, 0.0)
          val r' = RealArray.array (n, 0.0)
          val () = RealArray.update (r', 0, RealVector.sub (rhs, 0) / d0)
          val () = if n > 1 then RealArray.update (c', 0, RealVector.sub (upper, 0) / d0) else ()
          fun fwd i =
            if i >= n then ()
            else
              let
                val li = RealVector.sub (lower, i - 1)
                val di = RealVector.sub (diag, i)
                val denom = di - li * RealArray.sub (c', i - 1)
                val () =
                  if not (Real.isFinite denom) orelse Real.== (denom, 0.0) then
                    MathError.raiseError (MathError.Singular, "Spline.solveTridiagonal",
                      "zero or non-finite pivot during tridiagonal elimination")
                  else ()
                val rhsVal = (RealVector.sub (rhs, i) - li * RealArray.sub (r', i - 1)) / denom
                val () = RealArray.update (r', i, rhsVal)
                val () =
                  if i + 1 < n then
                    RealArray.update (c', i, RealVector.sub (upper, i) / denom)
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
          val res = RealArray.vector x
          val () =
            if RealVector.all Real.isFinite res then ()
            else
              MathError.raiseError (MathError.Singular, "Spline.solveTridiagonal",
                "non-finite tridiagonal solution")
        in
          res
        end
    end

  fun fromSecondDerivs (xs : RealVector.vector, ys : RealVector.vector,
                        hs : RealVector.vector, ds : RealVector.vector,
                        m : RealArray.array, periodic : bool) : t =
    let
      val segs = RealVector.length xs - 1
      val a = RealVector.tabulate (segs, fn i => RealVector.sub (ys, i))
      val b = RealVector.tabulate (segs, fn i =>
        RealVector.sub (ds, i)
        - (RealVector.sub (hs, i) / 6.0) * (2.0 * RealArray.sub (m, i) + RealArray.sub (m, i + 1)))
      val c = RealVector.tabulate (segs, fn i => 0.5 * RealArray.sub (m, i))
      val d = RealVector.tabulate (segs, fn i =>
        (RealArray.sub (m, i + 1) - RealArray.sub (m, i)) / (6.0 * RealVector.sub (hs, i)))
    in
      {xs = xs, a = a, b = b, c = c, d = d, periodic = periodic}
    end

  fun fromSlopes (xs : RealVector.vector, ys : RealVector.vector,
                  hs : RealVector.vector, ds : RealVector.vector,
                  slopes : RealArray.array) : t =
    let
      val segs = RealVector.length xs - 1
      val a = RealVector.tabulate (segs, fn i => RealVector.sub (ys, i))
      val b = RealVector.tabulate (segs, fn i => RealArray.sub (slopes, i))
      val c = RealVector.tabulate (segs, fn i =>
        let
          val hi = RealVector.sub (hs, i)
          val di = RealVector.sub (ds, i)
          val m0 = RealArray.sub (slopes, i)
          val m1 = RealArray.sub (slopes, i + 1)
        in
          (3.0 * di - 2.0 * m0 - m1) / hi
        end)
      val d = RealVector.tabulate (segs, fn i =>
        let
          val hi = RealVector.sub (hs, i)
          val di = RealVector.sub (ds, i)
          val m0 = RealArray.sub (slopes, i)
          val m1 = RealArray.sub (slopes, i + 1)
        in
          (m0 + m1 - 2.0 * di) / (hi * hi)
        end)
    in
      {xs = xs, a = a, b = b, c = c, d = d, periodic = false}
    end

  fun fitNatural (xs, ys, hs, ds) =
    let
      val n = RealVector.length xs
      val m = RealArray.array (n, 0.0)
    in
      if n <= 2 then fromSecondDerivs (xs, ys, hs, ds, m, false)
      else
        let
          val interior = n - 2
          val offLen = if interior <= 1 then 0 else interior - 1
          val lo = RealVector.tabulate (offLen, fn k => RealVector.sub (hs, k + 1))
          val dg = RealVector.tabulate (interior, fn k =>
            2.0 * (RealVector.sub (hs, k) + RealVector.sub (hs, k + 1)))
          val up = RealVector.tabulate (offLen, fn k => RealVector.sub (hs, k + 1))
          val rh = RealVector.tabulate (interior, fn k =>
            6.0 * (RealVector.sub (ds, k + 1) - RealVector.sub (ds, k)))
          val sol = solveTridiagonal (lo, dg, up, rh)
          fun copy k =
            if k >= interior then ()
            else (RealArray.update (m, k + 1, RealVector.sub (sol, k)); copy (k + 1))
          val () = copy 0
        in
          fromSecondDerivs (xs, ys, hs, ds, m, false)
        end
    end

  fun fitClamped (dy0, dyn, xs, ys, hs, ds) =
    let
      val () =
        if not (Real.isFinite dy0) orelse not (Real.isFinite dyn) then
          MathError.raiseError (MathError.Domain, "Spline.fit",
            "clamped endpoint derivatives must be finite")
        else ()
      val n = RealVector.length xs
      val h0 = RealVector.sub (hs, 0)
      val hLast = RealVector.sub (hs, n - 2)
      val lo = RealVector.tabulate (n - 1, fn k => RealVector.sub (hs, k))
      val dg = RealVector.tabulate (n, fn i =>
        if i = 0 then 2.0 * h0
        else if i = n - 1 then 2.0 * hLast
        else 2.0 * (RealVector.sub (hs, i - 1) + RealVector.sub (hs, i)))
      val up = RealVector.tabulate (n - 1, fn k => RealVector.sub (hs, k))
      val rh = RealVector.tabulate (n, fn i =>
        if i = 0 then 6.0 * (RealVector.sub (ds, 0) - dy0)
        else if i = n - 1 then 6.0 * (dyn - RealVector.sub (ds, n - 2))
        else 6.0 * (RealVector.sub (ds, i) - RealVector.sub (ds, i - 1)))
      val sol = solveTridiagonal (lo, dg, up, rh)
      val m = RealArray.tabulate (n, fn i => RealVector.sub (sol, i))
    in
      fromSecondDerivs (xs, ys, hs, ds, m, false)
    end

  fun fitNotAKnot (xs, ys, hs, ds) =
    let
      val n = RealVector.length xs
      val m = RealArray.array (n, 0.0)
    in
      if n = 2 then
        fromSecondDerivs (xs, ys, hs, ds, m, false)
      else if n = 3 then
        let
          val mConst =
            2.0 * (RealVector.sub (ds, 1) - RealVector.sub (ds, 0))
            / (RealVector.sub (hs, 0) + RealVector.sub (hs, 1))
        in
          RealArray.update (m, 0, mConst);
          RealArray.update (m, 1, mConst);
          RealArray.update (m, 2, mConst);
          fromSecondDerivs (xs, ys, hs, ds, m, false)
        end
      else
        let
          val interior = n - 2
          val h0 = RealVector.sub (hs, 0)
          val h1 = RealVector.sub (hs, 1)
          val p = RealVector.sub (hs, n - 3)
          val q = RealVector.sub (hs, n - 2)
          val last = interior - 1
          val lo = RealVector.tabulate (interior - 1, fn j =>
            if j = last - 1 then p * p - q * q
            else RealVector.sub (hs, j + 1))
          val dg = RealVector.tabulate (interior, fn k =>
            if k = 0 then (h0 + h1) * (h0 + 2.0 * h1)
            else if k = last then (p + q) * (2.0 * p + q)
            else 2.0 * (RealVector.sub (hs, k) + RealVector.sub (hs, k + 1)))
          val up = RealVector.tabulate (interior - 1, fn k =>
            if k = 0 then h1 * h1 - h0 * h0
            else RealVector.sub (hs, k + 1))
          val rh = RealVector.tabulate (interior, fn k =>
            if k = 0 then 6.0 * h1 * (RealVector.sub (ds, 1) - RealVector.sub (ds, 0))
            else if k = last then 6.0 * p * (RealVector.sub (ds, n - 2) - RealVector.sub (ds, n - 3))
            else 6.0 * (RealVector.sub (ds, k + 1) - RealVector.sub (ds, k)))
          val sol = solveTridiagonal (lo, dg, up, rh)
          fun copy k =
            if k >= interior then ()
            else (RealArray.update (m, k + 1, RealVector.sub (sol, k)); copy (k + 1))
          val () = copy 0
          val m1 = RealArray.sub (m, 1)
          val m2 = RealArray.sub (m, 2)
          val mNm2 = RealArray.sub (m, n - 2)
          val mNm3 = RealArray.sub (m, n - 3)
          val () = RealArray.update (m, 0, ((h0 + h1) * m1 - h0 * m2) / h1)
          val () = RealArray.update (m, n - 1, ((p + q) * mNm2 - q * mNm3) / p)
        in
          fromSecondDerivs (xs, ys, hs, ds, m, false)
        end
    end

  (* Cyclic tridiagonal periodic cubic spline via SPD Sherman-Morrison update:
     A = B + u v^T with u = [h_{m-1}, 0, ..., 0, h_{m-1}] and v = [1, 0, ..., 0, 1],
     so B is symmetric strictly diagonally dominant and 1 + v^T B^-1 u > 1 unconditionally. *)
  fun fitPeriodic (xs, ys, hs, ds) =
    let
      val n = RealVector.length xs
      val y0 = RealVector.sub (ys, 0)
      val yLast = RealVector.sub (ys, n - 1)
      val scale = Real.max (1.0, Real.max (Real.abs y0, Real.abs yLast))
      val () =
        if Real.abs (y0 - yLast) > 1.0e~12 * scale then
          MathError.raiseError (MathError.Domain, "Spline.fit",
            "periodic spline requires equal endpoint values")
        else ()
      val segs = n - 1
      val mArr = RealArray.array (n, 0.0)
    in
      if segs = 1 then
        fromSecondDerivs (xs, ys, hs, ds, mArr, true)
      else if segs = 2 then
        let
          val h0 = RealVector.sub (hs, 0)
          val h1 = RealVector.sub (hs, 1)
          val m0 = 6.0 * (RealVector.sub (ds, 0) - RealVector.sub (ds, 1)) / (h0 + h1)
        in
          RealArray.update (mArr, 0, m0);
          RealArray.update (mArr, 1, ~m0);
          RealArray.update (mArr, 2, m0);
          fromSecondDerivs (xs, ys, hs, ds, mArr, true)
        end
      else
        let
          val hLast = RealVector.sub (hs, segs - 1)
          val lo = RealVector.tabulate (segs - 1, fn k => RealVector.sub (hs, k))
          val up = RealVector.tabulate (segs - 1, fn k => RealVector.sub (hs, k))
          val dg = RealVector.tabulate (segs, fn i =>
            if i = 0 then hLast + 2.0 * RealVector.sub (hs, 0)
            else if i = segs - 1 then 2.0 * RealVector.sub (hs, segs - 2) + hLast
            else 2.0 * (RealVector.sub (hs, i - 1) + RealVector.sub (hs, i)))
          val rh = RealVector.tabulate (segs, fn i =>
            let
              val dPrev = if i = 0 then RealVector.sub (ds, segs - 1) else RealVector.sub (ds, i - 1)
            in
              6.0 * (RealVector.sub (ds, i) - dPrev)
            end)
          val uVec = RealVector.tabulate (segs, fn i =>
            if i = 0 orelse i = segs - 1 then hLast else 0.0)
          val ySol = solveTridiagonal (lo, dg, up, rh)
          val zSol = solveTridiagonal (lo, dg, up, uVec)
          val denom = 1.0 + RealVector.sub (zSol, 0) + RealVector.sub (zSol, segs - 1)
          val fact = (RealVector.sub (ySol, 0) + RealVector.sub (ySol, segs - 1)) / denom
          fun fill i =
            if i >= segs then ()
            else
              (RealArray.update (mArr, i, RealVector.sub (ySol, i) - fact * RealVector.sub (zSol, i));
               fill (i + 1))
          val () = fill 0
          val () = RealArray.update (mArr, segs, RealArray.sub (mArr, 0))
        in
          fromSecondDerivs (xs, ys, hs, ds, mArr, true)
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
      val n = RealVector.length xs
      val slopes = RealArray.array (n, 0.0)
    in
      if n = 2 then
        let val d0 = RealVector.sub (ds, 0)
        in
          RealArray.update (slopes, 0, d0);
          RealArray.update (slopes, 1, d0);
          fromSlopes (xs, ys, hs, ds, slopes)
        end
      else
        let
          fun fillInterior i =
            if i >= n - 1 then ()
            else
              let
                val dPrev = RealVector.sub (ds, i - 1)
                val dCur = RealVector.sub (ds, i)
                val mi =
                  if not (sameSign (dPrev, dCur)) then 0.0
                  else
                    let
                      val hPrev = RealVector.sub (hs, i - 1)
                      val hCur = RealVector.sub (hs, i)
                      val w1 = 2.0 * hCur + hPrev
                      val w2 = hCur + 2.0 * hPrev
                    in
                      (w1 + w2) / (w1 / dPrev + w2 / dCur)
                    end
              in
                RealArray.update (slopes, i, mi);
                fillInterior (i + 1)
              end
          val () = fillInterior 1
          val () = RealArray.update (slopes, 0,
            pchipEndSlope (RealVector.sub (hs, 0), RealVector.sub (hs, 1),
                           RealVector.sub (ds, 0), RealVector.sub (ds, 1)))
          val () = RealArray.update (slopes, n - 1,
            pchipEndSlope (RealVector.sub (hs, n - 2), RealVector.sub (hs, n - 3),
                           RealVector.sub (ds, n - 2), RealVector.sub (ds, n - 3)))
        in
          fromSlopes (xs, ys, hs, ds, slopes)
        end
    end

  fun fitAkima (xs, ys, hs, ds) =
    let
      val n = RealVector.length xs
      val slopes = RealArray.array (n, 0.0)
    in
      if n = 2 then
        let val d0 = RealVector.sub (ds, 0)
        in
          RealArray.update (slopes, 0, d0);
          RealArray.update (slopes, 1, d0);
          fromSlopes (xs, ys, hs, ds, slopes)
        end
      else
        let
          val m = n - 1
          (* Extended secant array shifted by +2: ext[k + 2] = s_k for k = -2 .. m + 1 *)
          val ext = RealArray.array (m + 4, 0.0)
          fun copySec i =
            if i >= m then ()
            else (RealArray.update (ext, i + 2, RealVector.sub (ds, i)); copySec (i + 1))
          val () = copySec 0
          val s0 = RealArray.sub (ext, 2)
          val s1 = RealArray.sub (ext, 3)
          val sm1 = 2.0 * s0 - s1
          val sm2 = 2.0 * sm1 - s0
          val () = RealArray.update (ext, 1, sm1)
          val () = RealArray.update (ext, 0, sm2)
          val slast = RealArray.sub (ext, m + 1)
          val sprev = RealArray.sub (ext, m)
          val sp1 = 2.0 * slast - sprev
          val sp2 = 2.0 * sp1 - slast
          val () = RealArray.update (ext, m + 2, sp1)
          val () = RealArray.update (ext, m + 3, sp2)
          fun fillSlopes i =
            if i >= n then ()
            else
              let
                val sm2i = RealArray.sub (ext, i)
                val sm1i = RealArray.sub (ext, i + 1)
                val s0i = RealArray.sub (ext, i + 2)
                val s1i = RealArray.sub (ext, i + 3)
                val w1 = Real.abs (s1i - s0i)
                val w2 = Real.abs (sm1i - sm2i)
                val mi =
                  if Real.== (w1 + w2, 0.0) then 0.5 * (sm1i + s0i)
                  else (w1 * sm1i + w2 * s0i) / (w1 + w2)
              in
                RealArray.update (slopes, i, mi);
                fillSlopes (i + 1)
              end
          val () = fillSlopes 0
        in
          fromSlopes (xs, ys, hs, ds, slopes)
        end
    end

  fun fit (k : kind) (xs : RealVector.vector, ys : RealVector.vector) : t =
    let
      val n = RealVector.length xs
      val () =
        if n <> RealVector.length ys then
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
            val xi = RealVector.sub (xs, i)
            val yi = RealVector.sub (ys, i)
          in
            if not (Real.isFinite xi) orelse not (Real.isFinite yi) then
              MathError.raiseError (MathError.Domain, "Spline.fit",
                "non-finite knot coordinate")
            else if i > 0 andalso xi <= RealVector.sub (xs, i - 1) then
              MathError.raiseError (MathError.Domain, "Spline.fit",
                "xs must be strictly increasing")
            else validate (i + 1)
          end
      val () = validate 0
      val hs = RealVector.tabulate (n - 1, fn i => RealVector.sub (xs, i + 1) - RealVector.sub (xs, i))
      val ds = RealVector.tabulate (n - 1, fn i =>
        (RealVector.sub (ys, i + 1) - RealVector.sub (ys, i)) / RealVector.sub (hs, i))
      val () =
        if RealVector.all Real.isFinite hs andalso RealVector.all Real.isFinite ds then ()
        else
          MathError.raiseError (MathError.Domain, "Spline.fit",
            "knot spacing or secant slope overflowed")
    in
      case k of
        NaturalCubic => fitNatural (xs, ys, hs, ds)
      | ClampedCubic (dy0, dyn) => fitClamped (dy0, dyn, xs, ys, hs, ds)
      | NotAKnotCubic => fitNotAKnot (xs, ys, hs, ds)
      | PeriodicCubic => fitPeriodic (xs, ys, hs, ds)
      | MonotonePchip => fitPchip (xs, ys, hs, ds)
      | Akima => fitAkima (xs, ys, hs, ds)
    end

  fun domain ({xs, ...} : t) =
    (RealVector.sub (xs, 0), RealVector.sub (xs, RealVector.length xs - 1))

  (* Binary search returning segment index i in 0 .. n - 2. *)
  fun findSegment (xs : RealVector.vector, x : real) : int =
    let
      val segs = RealVector.length xs - 1
    in
      if x <= RealVector.sub (xs, 0) then 0
      else if x >= RealVector.sub (xs, segs) then segs - 1
      else BinarySearch.partitionPoint (fn j => RealVector.sub (xs, j) <= x) (1, segs) - 1
    end

  fun wrapPeriodic (xs : RealVector.vector, x : real) : real =
    let
      val x0 = RealVector.sub (xs, 0)
      val xN = RealVector.sub (xs, RealVector.length xs - 1)
    in
      if x >= x0 andalso x <= xN then x
      else
        let
          val span = xN - x0
          val k = Real.realFloor ((x - x0) / span)
          val xw = x - k * span
        in
          if xw < x0 orelse xw >= xN then x0 else xw
        end
    end

  fun eval ({xs, a, b, c, d, periodic} : t, x : real) : real =
    if periodic andalso not (Real.isFinite x) then 0.0 / 0.0
    else
      let
        val x' = if periodic then wrapPeriodic (xs, x) else x
        val i = findSegment (xs, x')
        val dx = x' - RealVector.sub (xs, i)
      in
        RealVector.sub (a, i)
        + dx * (RealVector.sub (b, i) + dx * (RealVector.sub (c, i) + dx * RealVector.sub (d, i)))
      end

  fun deriv ({xs, b, c, d, periodic, ...} : t, x : real) : real =
    if periodic andalso not (Real.isFinite x) then 0.0 / 0.0
    else
      let
        val x' = if periodic then wrapPeriodic (xs, x) else x
        val i = findSegment (xs, x')
        val dx = x' - RealVector.sub (xs, i)
      in
        RealVector.sub (b, i) + dx * (2.0 * RealVector.sub (c, i) + 3.0 * dx * RealVector.sub (d, i))
      end

  fun secondDeriv ({xs, c, d, periodic, ...} : t, x : real) : real =
    if periodic andalso not (Real.isFinite x) then 0.0 / 0.0
    else
      let
        val x' = if periodic then wrapPeriodic (xs, x) else x
        val i = findSegment (xs, x')
        val dx = x' - RealVector.sub (xs, i)
      in
        2.0 * RealVector.sub (c, i) + 6.0 * dx * RealVector.sub (d, i)
      end

  (* Factored exact integral of segment i from u1 = x1 - xs[i] to u2 = x2 - xs[i]. *)
  fun segIntegralRange ({a, b, c, d, ...} : t, i : int, u1 : real, u2 : real) : real =
    let
      val du = u2 - u1
      val uSum = u1 + u2
      val u1Sq = u1 * u1
      val u2Sq = u2 * u2
      val ai = RealVector.sub (a, i)
      val bi = RealVector.sub (b, i)
      val ci = RealVector.sub (c, i)
      val di = RealVector.sub (d, i)
    in
      du * (ai + 0.5 * bi * uSum
            + (ci / 3.0) * (u1Sq + u1 * u2 + u2Sq)
            + 0.25 * di * uSum * (u1Sq + u2Sq))
    end

  fun segIntegralFull (s as {a, b, c, d, ...} : t, i : int, h : real) : real =
    let
      val _ = s
    in
      h * (RealVector.sub (a, i)
           + h * (0.5 * RealVector.sub (b, i)
                  + h * ((1.0 / 3.0) * RealVector.sub (c, i)
                         + h * (0.25 * RealVector.sub (d, i)))))
    end

  fun integrateNonPeriodicOrdered (s as {xs, ...} : t, lo : real, hi : real) : real =
    let
      val ia = findSegment (xs, lo)
      val ib = findSegment (xs, hi)
    in
      if ia = ib then
        let val xStart = RealVector.sub (xs, ia)
        in segIntegralRange (s, ia, lo - xStart, hi - xStart) end
      else
        let
          val headVal =
            segIntegralRange (s, ia, lo - RealVector.sub (xs, ia),
                              RealVector.sub (xs, ia + 1) - RealVector.sub (xs, ia))
          val tailVal = segIntegralFull (s, ib, hi - RealVector.sub (xs, ib))
          fun addNeumaier (acc, comp, x) =
            let
              val t = acc + x
              val comp' =
                if Real.abs acc >= Real.abs x then comp + ((acc - t) + x)
                else comp + ((x - t) + acc)
            in
              (t, comp')
            end
          fun sumMid (k, acc, comp) =
            if k >= ib then (acc, comp)
            else
              let
                val segV = segIntegralFull (s, k, RealVector.sub (xs, k + 1) - RealVector.sub (xs, k))
                val (acc', comp') = addNeumaier (acc, comp, segV)
              in
                sumMid (k + 1, acc', comp')
              end
          val (acc1, comp1) = sumMid (ia + 1, headVal, 0.0)
          val (acc2, comp2) = addNeumaier (acc1, comp1, tailVal)
        in
          acc2 + comp2
        end
    end

  fun integrate (s as {xs, periodic, ...} : t, lo : real, hi : real) : real =
    if not (Real.isFinite lo) orelse not (Real.isFinite hi) then
      MathError.raiseError (MathError.Domain, "Spline.integrate",
        "integration bounds must be finite")
    else if Real.== (lo, hi) then
      0.0
    else if lo > hi then
      ~(integrate (s, hi, lo))
    else if not periodic then
      integrateNonPeriodicOrdered (s, lo, hi)
    else
      let
        val x0 = RealVector.sub (xs, 0)
        val xN = RealVector.sub (xs, RealVector.length xs - 1)
        val span = xN - x0
        val ka = Real.realFloor ((lo - x0) / span)
        val kb = Real.realFloor ((hi - x0) / span)
        fun clampRem r = if r < 0.0 then 0.0 else if r > span then span else r
        val ra = clampRem (lo - x0 - ka * span)
        val rb = clampRem (hi - x0 - kb * span)
      in
        if Real.== (ka, kb) then
          integrateNonPeriodicOrdered (s, x0 + ra, x0 + rb)
        else
          let
            val fullPeriod = integrateNonPeriodicOrdered (s, x0, xN)
            val partA = if Real.== (ra, 0.0) then 0.0 else integrateNonPeriodicOrdered (s, x0, x0 + ra)
            val partB = if Real.== (rb, 0.0) then 0.0 else integrateNonPeriodicOrdered (s, x0, x0 + rb)
          in
            (kb - ka) * fullPeriod + (partB - partA)
          end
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

  fun clampedKnotVector {interiorKnots : RealVector.vector, degree : int, lo : real, hi : real} : RealVector.vector =
    let
      val () =
        if degree < 0 then
          MathError.raiseError (MathError.Domain, "Spline.clampedKnotVector",
            "degree must be non-negative")
        else if not (Real.isFinite lo) orelse not (Real.isFinite hi) orelse lo >= hi then
          MathError.raiseError (MathError.Domain, "Spline.clampedKnotVector",
            "require finite lo < hi")
        else ()
      val nInt = RealVector.length interiorKnots
      fun chk i =
        if i >= nInt then ()
        else
          let val ti = RealVector.sub (interiorKnots, i)
          in
            if not (Real.isFinite ti) then
              MathError.raiseError (MathError.Domain, "Spline.clampedKnotVector",
                "non-finite interior knot")
            else if ti < lo orelse ti > hi then
              MathError.raiseError (MathError.Domain, "Spline.clampedKnotVector",
                "interior knot outside [lo, hi]")
            else if i > 0 andalso ti < RealVector.sub (interiorKnots, i - 1) then
              MathError.raiseError (MathError.Domain, "Spline.clampedKnotVector",
                "interior knots must be non-decreasing")
            else chk (i + 1)
          end
      val () = chk 0
      val m = 2 * (degree + 1) + nInt
    in
      RealVector.tabulate (m, fn i =>
        if i <= degree then lo
        else if i < degree + 1 + nInt then RealVector.sub (interiorKnots, i - degree - 1)
        else hi)
    end

  fun validateBsplineSpec (whereName : string, knots : RealVector.vector, degree : int) : int * int * real * real =
    let
      val () =
        if degree < 0 then
          MathError.raiseError (MathError.Domain, whereName, "degree must be non-negative")
        else ()
      val m = RealVector.length knots
      val () =
        if m < 2 * degree + 2 then
          MathError.raiseError (MathError.Domain, whereName,
            "knot vector too short for degree")
        else ()
      fun chk i =
        if i >= m then ()
        else
          let val ki = RealVector.sub (knots, i)
          in
            if not (Real.isFinite ki) then
              MathError.raiseError (MathError.Domain, whereName, "non-finite knot value")
            else if i > 0 andalso ki < RealVector.sub (knots, i - 1) then
              MathError.raiseError (MathError.Domain, whereName, "knots must be non-decreasing")
            else chk (i + 1)
          end
      val () = chk 0
      val tLo = RealVector.sub (knots, degree)
      val tHi = RealVector.sub (knots, m - degree - 1)
      val () =
        if tLo >= tHi then
          MathError.raiseError (MathError.Domain, whereName,
            "boundary knot interval [t_k, t_{m-k-1}] must have positive width")
        else ()
    in
      (m, m - degree - 1, tLo, tHi)
    end

  (* Cox-de Boor Algorithm A2.3 (Piegl & Tiller, The NURBS Book) for x in [tLo, tHi]. *)
  fun evalBsplineInDomain (knots : RealVector.vector, m : int, d : int, nBasis : int, tHi : real,
                           x : real, maxDeriv : int) : RealVector.vector vector =
    let
      val mu =
        if x >= tHi then
          BinarySearch.partitionPoint (fn j => RealVector.sub (knots, j) < tHi) (d + 1, m - d - 1) - 1
        else
          BinarySearch.partitionPoint (fn j => RealVector.sub (knots, j) <= x) (d + 1, m - d - 1) - 1
      val dp1 = d + 1
      val ndu = RealArray.array (dp1 * dp1, 0.0)
      val left = RealArray.array (dp1, 0.0)
      val right = RealArray.array (dp1, 0.0)
      val () = RealArray.update (ndu, 0, 1.0)
      fun buildNdu j =
        if j > d then ()
        else
          let
            val () = RealArray.update (left, j, x - RealVector.sub (knots, mu + 1 - j))
            val () = RealArray.update (right, j, RealVector.sub (knots, mu + j) - x)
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
        RealVector.tabulate (nBasis, fn j =>
          if j >= startIdx andalso j <= startIdx + d then
            RealArray.sub (out, k * dp1 + (j - startIdx))
          else
            0.0))
    end

  fun bsplineBasisAndDerivs {knots : RealVector.vector, degree : int, maxDeriv : int, extrap : extrap_mode}
      : real -> RealVector.vector vector =
    let
      val () =
        if maxDeriv < 0 then
          MathError.raiseError (MathError.Domain, "Spline.bsplineBasisAndDerivs",
            "maxDeriv must be non-negative")
        else ()
      val (m, nBasis, tLo, tHi) = validateBsplineSpec ("Spline.bsplineBasisAndDerivs", knots, degree)
      val span = tHi - tLo
      val zeroRow = RealVector.tabulate (nBasis, fn _ => 0.0)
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
                val valRow = RealVector.tabulate (nBasis, fn j =>
                  RealVector.sub (b0, j) + dx * RealVector.sub (b1, j))
              in
                Vector.tabulate (maxDeriv + 1, fn k =>
                  if k = 0 then valRow
                  else if k = 1 then b1
                  else zeroRow)
              end
    end

  fun bsplineBasis {knots : RealVector.vector, degree : int, extrap : extrap_mode} : real -> RealVector.vector =
    let
      val (m, nBasis, tLo, tHi) = validateBsplineSpec ("Spline.bsplineBasis", knots, degree)
      val span = tHi - tLo
      val zeroRow = RealVector.tabulate (nBasis, fn _ => 0.0)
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
                RealVector.tabulate (nBasis, fn j =>
                  RealVector.sub (b0, j) + dx * RealVector.sub (b1, j))
              end
    end

  (* Complete Householder QR nullspace Q[:, 2..] for an nSub x 2 constraint matrix C. *)
  fun twoColNullspace (nSub : int, c0 : RealVector.vector, c1 : RealVector.vector) : RealArray.array =
    let
      val nOut = nSub - 2
      val a0 = RealArray.tabulate (nSub, fn i => RealVector.sub (c0, i))
      val a1 = RealArray.tabulate (nSub, fn i => RealVector.sub (c1, i))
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

  fun naturalCubicBasis {knots : RealVector.vector, includeIntercept : bool} : real -> RealVector.vector =
    let
      val kCount = RealVector.length knots
      val () =
        if kCount < 2 then
          MathError.raiseError (MathError.Domain, "Spline.naturalCubicBasis",
            "at least 2 boundary knots are required")
        else ()
      fun chk i =
        if i >= kCount then ()
        else
          let val ki = RealVector.sub (knots, i)
          in
            if not (Real.isFinite ki) then
              MathError.raiseError (MathError.Domain, "Spline.naturalCubicBasis",
                "non-finite knot value")
            else if i > 0 andalso ki <= RealVector.sub (knots, i - 1) then
              MathError.raiseError (MathError.Domain, "Spline.naturalCubicBasis",
                "knots must be strictly increasing")
            else chk (i + 1)
          end
      val () = chk 0
      val k0 = RealVector.sub (knots, 0)
      val kLast = RealVector.sub (knots, kCount - 1)
      val interior = RealVector.tabulate (kCount - 2, fn i => RealVector.sub (knots, i + 1))
      val fullKnots = clampedKnotVector {interiorKnots = interior, degree = 3, lo = k0, hi = kLast}
      val m = RealVector.length fullKnots
      val nFull = m - 4
      val d2LoTbl = evalBsplineInDomain (fullKnots, m, 3, nFull, kLast, k0, 2)
      val d2HiTbl = evalBsplineInDomain (fullKnots, m, 3, nFull, kLast, kLast, 2)
      val d2LoFull = Vector.sub (d2LoTbl, 2)
      val d2HiFull = Vector.sub (d2HiTbl, 2)
      val offset = if includeIntercept then 0 else 1
      val nSub = nFull - offset
      val nOut = nSub - 2
      val c0 = RealVector.tabulate (nSub, fn j => RealVector.sub (d2LoFull, j + offset))
      val c1 = RealVector.tabulate (nSub, fn j => RealVector.sub (d2HiFull, j + offset))
      val qNull = twoColNullspace (nSub, c0, c1)
      fun projectVec (bFull : RealVector.vector) : RealVector.vector =
        RealVector.tabulate (nOut, fn c =>
          let
            fun dot (j, acc) =
              if j >= nSub then acc
              else dot (j + 1, acc + RealVector.sub (bFull, j + offset) * RealArray.sub (qNull, j * nOut + c))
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
          in RealVector.tabulate (nOut, fn c => RealVector.sub (vLo, c) + dx * RealVector.sub (dLo, c)) end
        else if x > kLast then
          let val dx = x - kLast
          in RealVector.tabulate (nOut, fn c => RealVector.sub (vHi, c) + dx * RealVector.sub (dHi, c)) end
        else
          projectVec (Vector.sub (evalBsplineInDomain (fullKnots, m, 3, nFull, kLast, x, 0), 0))
    end
end
