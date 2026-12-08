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

  (* Solve tridiagonal system lower[i]*x[i-1] + diag[i]*x[i] + upper[i]*x[i+1] = rhs[i]. *)
  fun solveTridiagonal (lower : real array, diag : real array, upper : real array, rhs : real array) : real array =
    let
      val n = Array.length diag
      val cPrime = Array.array (n, 0.0)
      val dPrime = Array.array (n, 0.0)
      val x = Array.array (n, 0.0)
    in
      if n = 0 then x
      else
        let
          val d0 = Array.sub (diag, 0)
          val () =
            if Real.== (d0, 0.0) orelse not (Real.isFinite d0) then
              raise SplineError "singular tridiagonal system"
            else ()
          val () = Array.update (cPrime, 0, if n > 1 then Array.sub (upper, 0) / d0 else 0.0)
          val () = Array.update (dPrime, 0, Array.sub (rhs, 0) / d0)
          fun fwd i =
            if i >= n then ()
            else
              let
                val li = Array.sub (lower, i)
                val denom = Array.sub (diag, i) - li * Array.sub (cPrime, i - 1)
                val () =
                  if Real.== (denom, 0.0) orelse not (Real.isFinite denom) then
                    raise SplineError "singular tridiagonal system"
                  else ()
              in
                if i < n - 1 then
                  Array.update (cPrime, i, Array.sub (upper, i) / denom)
                else ();
                Array.update (dPrime, i, (Array.sub (rhs, i) - li * Array.sub (dPrime, i - 1)) / denom);
                fwd (i + 1)
              end
          val () = fwd 1
          val () = Array.update (x, n - 1, Array.sub (dPrime, n - 1))
          fun bwd i =
            if i < 0 then ()
            else
              (Array.update (x, i, Array.sub (dPrime, i) - Array.sub (cPrime, i) * Array.sub (x, i + 1));
               bwd (i - 1))
          val () = bwd (n - 2)
        in
          x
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
          val lo = Array.array (interior, 0.0)
          val dg = Array.array (interior, 0.0)
          val up = Array.array (interior, 0.0)
          val rh = Array.array (interior, 0.0)
          fun fill k =
            if k >= interior then ()
            else
              let
                val i = k + 1
                val hPrev = Vector.sub (hs, i - 1)
                val hCur = Vector.sub (hs, i)
              in
                if k > 0 then Array.update (lo, k, hPrev) else ();
                Array.update (dg, k, 2.0 * (hPrev + hCur));
                if k < interior - 1 then Array.update (up, k, hCur) else ();
                Array.update (rh, k, 6.0 * (Vector.sub (ds, i) - Vector.sub (ds, i - 1)));
                fill (k + 1)
              end
          val () = fill 0
          val sol = solveTridiagonal (lo, dg, up, rh)
          fun copy k =
            if k >= interior then ()
            else (Array.update (m, k + 1, Array.sub (sol, k)); copy (k + 1))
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
      val lo = Array.array (n, 0.0)
      val dg = Array.array (n, 0.0)
      val up = Array.array (n, 0.0)
      val rh = Array.array (n, 0.0)
      val h0 = Vector.sub (hs, 0)
      val hLast = Vector.sub (hs, n - 2)
      val () = Array.update (dg, 0, 2.0 * h0)
      val () = Array.update (up, 0, h0)
      val () = Array.update (rh, 0, 6.0 * (Vector.sub (ds, 0) - dy0))
      fun fill i =
        if i >= n - 1 then ()
        else
          let
            val hPrev = Vector.sub (hs, i - 1)
            val hCur = Vector.sub (hs, i)
          in
            Array.update (lo, i, hPrev);
            Array.update (dg, i, 2.0 * (hPrev + hCur));
            Array.update (up, i, hCur);
            Array.update (rh, i, 6.0 * (Vector.sub (ds, i) - Vector.sub (ds, i - 1)));
            fill (i + 1)
          end
      val () = fill 1
      val () = Array.update (lo, n - 1, hLast)
      val () = Array.update (dg, n - 1, 2.0 * hLast)
      val () = Array.update (rh, n - 1, 6.0 * (dyn - Vector.sub (ds, n - 2)))
      val m = solveTridiagonal (lo, dg, up, rh)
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
          val lo = Array.array (interior, 0.0)
          val dg = Array.array (interior, 0.0)
          val up = Array.array (interior, 0.0)
          val rh = Array.array (interior, 0.0)
          val h0 = Vector.sub (hs, 0)
          val h1 = Vector.sub (hs, 1)
          val () = Array.update (dg, 0, (h0 + h1) * (h0 + 2.0 * h1))
          val () = Array.update (up, 0, h1 * h1 - h0 * h0)
          val () = Array.update (rh, 0, 6.0 * h1 * (Vector.sub (ds, 1) - Vector.sub (ds, 0)))
          fun fill k =
            if k >= interior - 1 then ()
            else
              let
                val i = k + 1
                val hPrev = Vector.sub (hs, i - 1)
                val hCur = Vector.sub (hs, i)
              in
                Array.update (lo, k, hPrev);
                Array.update (dg, k, 2.0 * (hPrev + hCur));
                Array.update (up, k, hCur);
                Array.update (rh, k, 6.0 * (Vector.sub (ds, i) - Vector.sub (ds, i - 1)));
                fill (k + 1)
              end
          val () = fill 1
          val p = Vector.sub (hs, n - 3)
          val q = Vector.sub (hs, n - 2)
          val last = interior - 1
          val () = Array.update (lo, last, p * p - q * q)
          val () = Array.update (dg, last, (p + q) * (2.0 * p + q))
          val () = Array.update (rh, last, 6.0 * p * (Vector.sub (ds, n - 2) - Vector.sub (ds, n - 3)))
          val sol = solveTridiagonal (lo, dg, up, rh)
          fun copy k =
            if k >= interior then ()
            else (Array.update (m, k + 1, Array.sub (sol, k)); copy (k + 1))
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
      else
        let
          fun bsearch (lo, hi) =
            if hi - lo <= 1 then lo
            else
              let val mid = lo + (hi - lo) div 2
              in
                if x < Vector.sub (xs, mid) then bsearch (lo, mid)
                else bsearch (mid, hi)
              end
        in
          bsearch (0, segs)
        end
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
