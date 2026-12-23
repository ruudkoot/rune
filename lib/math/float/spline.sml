(* Piecewise cubic (natural, clamped, not-a-knot), Fritsch-Carlson monotone
   PCHIP, and Akima splines with exact first and second derivatives. *)

(* Implements: SPLINE *)
structure Spline :> SPLINE =
struct
  datatype kind =
      NaturalCubic
    | ClampedCubic of real * real
    | NotAKnotCubic
    | MonotonePchip
    | Akima

  exception SplineError of string

  type t = {
    xs : real vector,
    a : real vector,
    b : real vector,
    c : real vector,
    d : real vector
  }

  (* Solve tridiagonal system via LinAlg.solveTridiagonal (lower/upper have length max(0, n - 1)). *)
  fun solveTridiagonal (lower : real vector, diag : real vector, upper : real vector, rhs : real vector) : real vector =
    LinAlg.solveTridiagonal {lower = lower, diag = diag, upper = upper, rhs = rhs}
    handle LinAlg.SingularMatrix msg => raise SplineError msg
         | LinAlg.DimensionMismatch msg => raise SplineError msg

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
          raise SplineError "clamped endpoint derivatives must be finite"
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

  fun pchipEndSlope (h0, h1, d0, d1) =
    let
      val raw = ((2.0 * h0 + h1) * d0 - h0 * d1) / (h0 + h1)
    in
      if raw * d0 <= 0.0 then 0.0
      else if d0 * d1 <= 0.0 andalso Real.abs raw > 3.0 * Real.abs d0 then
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
                  if dPrev * dCur <= 0.0 then 0.0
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
          raise SplineError "fit: xs and ys must have equal length"
        else if n < 2 then
          raise SplineError "fit: at least 2 knots are required"
        else ()
      fun validate i =
        if i >= n then ()
        else
          let
            val xi = Vector.sub (xs, i)
            val yi = Vector.sub (ys, i)
          in
            if not (Real.isFinite xi) orelse not (Real.isFinite yi) then
              raise SplineError "fit: non-finite knot coordinate"
            else if i > 0 andalso xi <= Vector.sub (xs, i - 1) then
              raise SplineError "fit: xs must be strictly increasing"
            else validate (i + 1)
          end
      val () = validate 0
      val hs = Vector.tabulate (n - 1, fn i => Vector.sub (xs, i + 1) - Vector.sub (xs, i))
      val ds = Vector.tabulate (n - 1, fn i =>
        (Vector.sub (ys, i + 1) - Vector.sub (ys, i)) / Vector.sub (hs, i))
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
    if n < 1 then raise SplineError "sample: count must be at least 1"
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
end
