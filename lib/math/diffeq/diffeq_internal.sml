(* Private internal numerical utilities shared across `lib/math/diffeq`:
   unboxed RealVector operations, reusable dense/banded real and complex LU
   factorizations, Curtis-Powell-Reid banded FD, graph-colored sparse FD over
   `SparseMat.bool_t`, sparse LU wrappers, matrix-free GMRES wrappers, cubic
   Hermite dense output, and Brent root localization. *)
structure DiffEqInternal =
struct
  val eps : real = 2.2204460492503131e~16
  val sqrtEps : real = 1.4901161193847656e~8

  (* ---- Validation & limits ---- *)

  fun resolveLimits (limOpt : DiffEqLimits.t option) : DiffEqLimits.t =
    let
      val lim = case limOpt of SOME l => l | NONE => DiffEqLimits.default
      val () = DiffEqLimits.validate lim
    in
      lim
    end

  fun checkFiniteReal (ctx : string, x : real) : unit =
    if Real.isFinite x then ()
    else DiffEqError.fail (DiffEqError.NonFiniteInput, ctx ^ ": non-finite real value")

  fun checkFiniteVec (ctx : string, v : RealVector.vector) : unit =
    let
      val n = RealVector.length v
      fun loop i =
        if i >= n then ()
        else if Real.isFinite (RealVector.sub (v, i)) then loop (i + 1)
        else DiffEqError.fail (DiffEqError.NonFiniteInput, ctx ^ ": non-finite vector entry at index " ^ Int.toString i)
    in
      loop 0
    end

  fun checkDim (ctx : string, expected : int, got : int) : unit =
    if expected = got then ()
    else DiffEqError.fail (DiffEqError.DimensionMismatch,
      ctx ^ ": expected dimension " ^ Int.toString expected ^ ", got " ^ Int.toString got)

  fun checkBytes (lim : DiffEqLimits.t, ctx : string, bytes : IntInf.int) : unit =
    if IntInf.> (bytes, #maxBytes lim) then
      DiffEqError.fail (DiffEqError.LimitExceeded,
        ctx ^ ": requested " ^ IntInf.toString bytes ^ " bytes exceeds maxBytes=" ^ IntInf.toString (#maxBytes lim))
    else ()

  fun checkStateDim (lim : DiffEqLimits.t, ctx : string, n : int) : unit =
    if n <= 0 then
      DiffEqError.fail (DiffEqError.InvalidInput, ctx ^ ": state dimension must be positive")
    else if n > #maxStateDim lim then
      DiffEqError.fail (DiffEqError.LimitExceeded,
        ctx ^ ": state dimension " ^ Int.toString n ^ " exceeds maxStateDim=" ^ Int.toString (#maxStateDim lim))
    else ()

  fun checkTolerances (ctx : string, rtol : real, atol : real, atolVec : RealVector.vector option, n : int) : unit =
    let
      val () =
        if not (Real.isFinite rtol) orelse rtol <= 0.0 then
          DiffEqError.fail (DiffEqError.InvalidConfig, ctx ^ ": rtol must be positive and finite")
        else if not (Real.isFinite atol) orelse atol < 0.0 then
          DiffEqError.fail (DiffEqError.InvalidConfig, ctx ^ ": atol must be non-negative and finite")
        else ()
      val () =
        case atolVec of
          NONE => ()
        | SOME av =>
            let
              val () = checkDim (ctx ^ " atolVec", n, RealVector.length av)
              fun lp i =
                if i >= n then ()
                else
                  let val a = RealVector.sub (av, i)
                  in
                    if not (Real.isFinite a) orelse a < 0.0 then
                      DiffEqError.fail (DiffEqError.InvalidConfig, ctx ^ ": atolVec entries must be non-negative and finite")
                    else lp (i + 1)
                  end
            in
              lp 0
            end
    in
      ()
    end

  (* ---- Unboxed RealVector helpers ---- *)

  fun vecZero (n : int) : RealVector.vector =
    RealVector.tabulate (n, fn _ => 0.0)

  fun vecAdd (a : RealVector.vector, b : RealVector.vector) : RealVector.vector =
    RealVector.tabulate (RealVector.length a, fn i =>
      RealVector.sub (a, i) + RealVector.sub (b, i))

  fun vecSub (a : RealVector.vector, b : RealVector.vector) : RealVector.vector =
    RealVector.tabulate (RealVector.length a, fn i =>
      RealVector.sub (a, i) - RealVector.sub (b, i))

  fun vecScale (s : real, a : RealVector.vector) : RealVector.vector =
    RealVector.tabulate (RealVector.length a, fn i => s * RealVector.sub (a, i))

  fun vecAxpy (a : real, x : RealVector.vector, y : RealVector.vector) : RealVector.vector =
    RealVector.tabulate (RealVector.length x, fn i =>
      a * RealVector.sub (x, i) + RealVector.sub (y, i))

  fun vecDot (a : RealVector.vector, b : RealVector.vector) : real =
    let
      val n = RealVector.length a
      fun loop (i, acc) =
        if i >= n then acc
        else loop (i + 1, acc + RealVector.sub (a, i) * RealVector.sub (b, i))
    in
      loop (0, 0.0)
    end

  fun vecNormInf (a : RealVector.vector) : real =
    let
      val n = RealVector.length a
      fun loop (i, m) =
        if i >= n then m
        else
          let val v = Real.abs (RealVector.sub (a, i))
          in loop (i + 1, if v > m then v else m) end
    in
      loop (0, 0.0)
    end

  fun vecNorm2 (a : RealVector.vector) : real =
    let
      val n = RealVector.length a
      val sc = vecNormInf a
    in
      if Real.== (sc, 0.0) then 0.0
      else if not (Real.isFinite sc) then sc
      else
        let
          fun loop (i, acc) =
            if i >= n then sc * Math.sqrt acc
            else
              let val r = RealVector.sub (a, i) / sc
              in loop (i + 1, acc + r * r) end
        in
          loop (0, 0.0)
        end
    end

  fun wrmsNorm (v : RealVector.vector, yRef1 : RealVector.vector, yRef2 : RealVector.vector,
                rtol : real, atol : real, atolVec : RealVector.vector option) : real =
    let
      val n = RealVector.length v
      fun loop (i, acc) =
        if i >= n then Math.sqrt (acc / Real.fromInt n)
        else
          let
            val ai = case atolVec of SOME av => RealVector.sub (av, i) | NONE => atol
            val yr = Real.max (Real.abs (RealVector.sub (yRef1, i)), Real.abs (RealVector.sub (yRef2, i)))
            val sc = Real.max (1.0e~300, ai + rtol * yr)
            val r = RealVector.sub (v, i) / sc
          in
            loop (i + 1, acc + r * r)
          end
    in
      if n = 0 then 0.0 else loop (0, 0.0)
    end

  fun wrmsNormMasked (v : RealVector.vector, yRef1 : RealVector.vector, yRef2 : RealVector.vector,
                      rtol : real, atol : real, atolVec : RealVector.vector option,
                      includeMask : bool vector) : real =
    let
      val n = RealVector.length v
      fun loop (i, acc, cnt) =
        if i >= n then
          if cnt = 0 then 0.0 else Math.sqrt (acc / Real.fromInt cnt)
        else if Vector.sub (includeMask, i) then
          let
            val ai = case atolVec of SOME av => RealVector.sub (av, i) | NONE => atol
            val yr = Real.max (Real.abs (RealVector.sub (yRef1, i)), Real.abs (RealVector.sub (yRef2, i)))
            val sc = Real.max (1.0e~300, ai + rtol * yr)
            val r = RealVector.sub (v, i) / sc
          in
            loop (i + 1, acc + r * r, cnt + 1)
          end
        else
          loop (i + 1, acc, cnt)
    in
      loop (0, 0.0, 0)
    end

  fun denseMatVec (a : RealVector.vector, n : int, x : RealVector.vector) : RealVector.vector =
    RealVector.tabulate (n, fn i =>
      let
        val rowOff = i * n
        fun lp (j, acc) =
          if j >= n then acc
          else lp (j + 1, acc + RealVector.sub (a, rowOff + j) * RealVector.sub (x, j))
      in
        lp (0, 0.0)
      end)

  fun tensorToFlatMat (ctx : string, t : Tensor.f64, rows : int, cols : int) : RealVector.vector =
    let
      val shp = Tensor.shape t
      val () =
        if shp <> [rows, cols] then
          DiffEqError.fail (DiffEqError.DimensionMismatch,
            ctx ^ ": expected matrix shape [" ^ Int.toString rows ^ ", " ^ Int.toString cols ^ "]")
        else ()
      val v = Tensor.toRealVector (Tensor.contiguous t)
      val () = checkFiniteVec (ctx, v)
    in
      v
    end

  (* ---- Reusable Dense Real LU (partial pivoting) ---- *)

  type dense_lu = {
    n : int,
    lu : RealArray.array,
    piv : int array
  }

  fun denseLuFactor (n : int, mat : RealVector.vector) : dense_lu =
    let
      val a = RealArray.tabulate (n * n, fn idx => RealVector.sub (mat, idx))
      val piv = Array.tabulate (n, fn i => i)
      fun subA (r, c) = RealArray.sub (a, r * n + c)
      fun setA (r, c, v) = RealArray.update (a, r * n + c, v)

      fun factorCol k =
        if k >= n then ()
        else
          let
            fun findPiv (r, bestR, bestV) =
              if r >= n then (bestR, bestV)
              else
                let val v = Real.abs (subA (r, k))
                in if v > bestV then findPiv (r + 1, r, v) else findPiv (r + 1, bestR, bestV) end
            val (pRow, pVal) = findPiv (k + 1, k, Real.abs (subA (k, k)))
            val () =
              if not (Real.isFinite pVal) orelse pVal <= 1.0e~300 then
                DiffEqError.fail (DiffEqError.SingularJacobian, "denseLuFactor: singular matrix at column " ^ Int.toString k)
              else ()
            val () =
              if pRow <> k then
                let
                  val tmpP = Array.sub (piv, k)
                  val () = Array.update (piv, k, Array.sub (piv, pRow))
                  val () = Array.update (piv, pRow, tmpP)
                  fun swC c =
                    if c >= n then ()
                    else
                      let
                        val v1 = subA (k, c)
                        val v2 = subA (pRow, c)
                      in
                        setA (k, c, v2); setA (pRow, c, v1); swC (c + 1)
                      end
                in
                  swC 0
                end
              else ()
            val diag = subA (k, k)
            fun elimRow r =
              if r >= n then ()
              else
                let
                  val m = subA (r, k) / diag
                  val () = setA (r, k, m)
                  fun elimCol c =
                    if c >= n then ()
                    else (setA (r, c, subA (r, c) - m * subA (k, c)); elimCol (c + 1))
                in
                  if Real.!= (m, 0.0) then elimCol (k + 1) else ();
                  elimRow (r + 1)
                end
          in
            elimRow (k + 1);
            factorCol (k + 1)
          end
      val () = factorCol 0
    in
      {n = n, lu = a, piv = piv}
    end

  fun denseLuSolve ({n, lu, piv} : dense_lu, b : RealVector.vector) : RealVector.vector =
    let
      val x = RealArray.tabulate (n, fn i => RealVector.sub (b, Array.sub (piv, i)))
      fun fwd i =
        if i >= n then ()
        else
          let
            val rowOff = i * n
            fun lp (j, s) =
              if j >= i then s
              else lp (j + 1, s - RealArray.sub (lu, rowOff + j) * RealArray.sub (x, j))
          in
            RealArray.update (x, i, lp (0, RealArray.sub (x, i)));
            fwd (i + 1)
          end
      fun bwd i =
        if i < 0 then ()
        else
          let
            val rowOff = i * n
            fun lp (j, s) =
              if j >= n then s
              else lp (j + 1, s - RealArray.sub (lu, rowOff + j) * RealArray.sub (x, j))
            val num = lp (i + 1, RealArray.sub (x, i))
            val diag = RealArray.sub (lu, rowOff + i)
          in
            RealArray.update (x, i, num / diag);
            bwd (i - 1)
          end
      val () = fwd 0
      val () = bwd (n - 1)
    in
      RealArray.vector x
    end

  (* ---- Reusable Dense Complex LU (for Radau IIA complex block) ---- *)

  fun cAbs (re : real, im : real) : real =
    let
      val ar = Real.abs re
      val ai = Real.abs im
    in
      if Real.== (ar, 0.0) then ai
      else if Real.== (ai, 0.0) then ar
      else if ar >= ai then
        let val r = ai / ar in ar * Math.sqrt (1.0 + r * r) end
      else
        let val r = ar / ai in ai * Math.sqrt (1.0 + r * r) end
    end

  fun cDiv (ar : real, ai : real, br : real, bi : real) : real * real =
    if Real.abs br >= Real.abs bi then
      let
        val r = bi / br
        val d = br + bi * r
      in
        ((ar + ai * r) / d, (ai - ar * r) / d)
      end
    else
      let
        val r = br / bi
        val d = bi + br * r
      in
        ((ar * r + ai) / d, (ai * r - ar) / d)
      end

  type complex_lu = {
    n : int,
    re : RealArray.array,
    im : RealArray.array,
    piv : int array
  }

  fun complexLuFactor (n : int, reV : RealVector.vector, imV : RealVector.vector) : complex_lu =
    let
      val ar = RealArray.tabulate (n * n, fn idx => RealVector.sub (reV, idx))
      val ai = RealArray.tabulate (n * n, fn idx => RealVector.sub (imV, idx))
      val piv = Array.tabulate (n, fn i => i)
      fun subR (r, c) = RealArray.sub (ar, r * n + c)
      fun subI (r, c) = RealArray.sub (ai, r * n + c)
      fun setC (r, c, vr, vi) = (RealArray.update (ar, r * n + c, vr); RealArray.update (ai, r * n + c, vi))

      fun factorCol k =
        if k >= n then ()
        else
          let
            fun findPiv (r, bestR, bestV) =
              if r >= n then (bestR, bestV)
              else
                let val v = cAbs (subR (r, k), subI (r, k))
                in if v > bestV then findPiv (r + 1, r, v) else findPiv (r + 1, bestR, bestV) end
            val (pRow, pVal) = findPiv (k + 1, k, cAbs (subR (k, k), subI (k, k)))
            val () =
              if not (Real.isFinite pVal) orelse pVal <= 1.0e~300 then
                DiffEqError.fail (DiffEqError.SingularJacobian, "complexLuFactor: singular complex matrix at column " ^ Int.toString k)
              else ()
            val () =
              if pRow <> k then
                let
                  val tmpP = Array.sub (piv, k)
                  val () = Array.update (piv, k, Array.sub (piv, pRow))
                  val () = Array.update (piv, pRow, tmpP)
                  fun swC c =
                    if c >= n then ()
                    else
                      let
                        val (r1, i1) = (subR (k, c), subI (k, c))
                        val (r2, i2) = (subR (pRow, c), subI (pRow, c))
                      in
                        setC (k, c, r2, i2); setC (pRow, c, r1, i1); swC (c + 1)
                      end
                in
                  swC 0
                end
              else ()
            val (dr, di) = (subR (k, k), subI (k, k))
            fun elimRow r =
              if r >= n then ()
              else
                let
                  val (mr, mi) = cDiv (subR (r, k), subI (r, k), dr, di)
                  val () = setC (r, k, mr, mi)
                  fun elimCol c =
                    if c >= n then ()
                    else
                      let
                        val (ur, ui) = (subR (k, c), subI (k, c))
                        val (vr, vi) = (subR (r, c), subI (r, c))
                        val nr = vr - (mr * ur - mi * ui)
                        val ni = vi - (mr * ui + mi * ur)
                      in
                        setC (r, c, nr, ni); elimCol (c + 1)
                      end
                in
                  if Real.!= (mr, 0.0) orelse Real.!= (mi, 0.0) then elimCol (k + 1) else ();
                  elimRow (r + 1)
                end
          in
            elimRow (k + 1);
            factorCol (k + 1)
          end
      val () = factorCol 0
    in
      {n = n, re = ar, im = ai, piv = piv}
    end

  fun complexLuSolve ({n, re, im, piv} : complex_lu, bRe : RealVector.vector, bIm : RealVector.vector)
      : RealVector.vector * RealVector.vector =
    let
      val xr = RealArray.tabulate (n, fn i => RealVector.sub (bRe, Array.sub (piv, i)))
      val xi = RealArray.tabulate (n, fn i => RealVector.sub (bIm, Array.sub (piv, i)))
      fun fwd i =
        if i >= n then ()
        else
          let
            val rowOff = i * n
            fun lp (j, sr, si) =
              if j >= i then (sr, si)
              else
                let
                  val lr = RealArray.sub (re, rowOff + j)
                  val li = RealArray.sub (im, rowOff + j)
                  val vr = RealArray.sub (xr, j)
                  val vi = RealArray.sub (xi, j)
                in
                  lp (j + 1, sr - (lr * vr - li * vi), si - (lr * vi + li * vr))
                end
            val (sr, si) = lp (0, RealArray.sub (xr, i), RealArray.sub (xi, i))
          in
            RealArray.update (xr, i, sr);
            RealArray.update (xi, i, si);
            fwd (i + 1)
          end
      fun bwd i =
        if i < 0 then ()
        else
          let
            val rowOff = i * n
            fun lp (j, sr, si) =
              if j >= n then (sr, si)
              else
                let
                  val ur = RealArray.sub (re, rowOff + j)
                  val ui = RealArray.sub (im, rowOff + j)
                  val vr = RealArray.sub (xr, j)
                  val vi = RealArray.sub (xi, j)
                in
                  lp (j + 1, sr - (ur * vr - ui * vi), si - (ur * vi + ui * vr))
                end
            val (sr, si) = lp (i + 1, RealArray.sub (xr, i), RealArray.sub (xi, i))
            val (qr, qi) = cDiv (sr, si, RealArray.sub (re, rowOff + i), RealArray.sub (im, rowOff + i))
          in
            RealArray.update (xr, i, qr);
            RealArray.update (xi, i, qi);
            bwd (i - 1)
          end
      val () = fwd 0
      val () = bwd (n - 1)
    in
      (RealArray.vector xr, RealArray.vector xi)
    end

  (* ---- Reusable Banded Real & Complex LU (LAPACK band layout [ml+mu+1, n]) ---- *)

  type band_lu = {
    n : int,
    ml : int,
    mu : int,
    ldab : int,
    ab : RealArray.array,
    piv : int array
  }

  (* Input flat `abIn` has shape `[ml + mu + 1, n]`, with A(i, j) at row `mu + i - j`, col `j`. *)
  fun bandLuFactor (n : int, ml : int, mu : int, abIn : RealVector.vector) : band_lu =
    let
      val kv = ml + mu
      val ldab = 2 * ml + mu + 1
      val work = RealArray.array (ldab * n, 0.0)
      val piv = Array.array (n, 0)
      val inRows = ml + mu + 1
      val () =
        let
          fun cpR r =
            if r >= inRows then ()
            else
              let
                fun cpC c =
                  if c >= n then ()
                  else
                    (RealArray.update (work, (ml + r) * n + c, RealVector.sub (abIn, r * n + c));
                     cpC (c + 1))
              in
                cpC 0; cpR (r + 1)
              end
        in
          cpR 0
        end
      fun getW (r, c) = RealArray.sub (work, r * n + c)
      fun setW (r, c, v) = RealArray.update (work, r * n + c, v)

      fun factorCol j =
        if j >= n then ()
        else
          let
            val km = Int.min (ml, n - 1 - j)
            fun findPiv (off, bestOff, bestV) =
              if off > km then (bestOff, bestV)
              else
                let val v = Real.abs (getW (kv + off, j))
                in if v > bestV then findPiv (off + 1, off, v) else findPiv (off + 1, bestOff, bestV) end
            val (jp, pVal) = findPiv (1, 0, Real.abs (getW (kv, j)))
            val () =
              if not (Real.isFinite pVal) orelse pVal <= 1.0e~300 then
                DiffEqError.fail (DiffEqError.SingularJacobian, "bandLuFactor: singular banded matrix at column " ^ Int.toString j)
              else ()
            val () = Array.update (piv, j, jp)
            val ju = Int.min (n - 1, j + kv)
            val () =
              if jp <> 0 then
                let
                  fun swC c =
                    if c > ju then ()
                    else
                      let
                        val r1 = kv + j - c
                        val r2 = kv + j + jp - c
                        val v1 = getW (r1, c)
                        val v2 = getW (r2, c)
                      in
                        setW (r1, c, v2); setW (r2, c, v1); swC (c + 1)
                      end
                in
                  swC j
                end
              else ()
            val diag = getW (kv, j)
            fun elimOff off =
              if off > km then ()
              else
                let
                  val m = getW (kv + off, j) / diag
                  val () = setW (kv + off, j, m)
                  fun updC c =
                    if c > ju then ()
                    else
                      let
                        val rPivot = kv + j - c
                        val rTarget = kv + j + off - c
                      in
                        setW (rTarget, c, getW (rTarget, c) - m * getW (rPivot, c));
                        updC (c + 1)
                      end
                in
                  if Real.!= (m, 0.0) then updC (j + 1) else ();
                  elimOff (off + 1)
                end
          in
            elimOff 1;
            factorCol (j + 1)
          end
      val () = factorCol 0
    in
      {n = n, ml = ml, mu = mu, ldab = ldab, ab = work, piv = piv}
    end

  fun bandLuSolve ({n, ml, mu, ab, piv, ...} : band_lu, b : RealVector.vector) : RealVector.vector =
    let
      val kv = ml + mu
      val x = RealArray.tabulate (n, fn i => RealVector.sub (b, i))
      fun getW (r, c) = RealArray.sub (ab, r * n + c)
      fun fwd j =
        if j >= n then ()
        else
          let
            val jp = Array.sub (piv, j)
            val () =
              if jp <> 0 then
                let
                  val v1 = RealArray.sub (x, j)
                  val v2 = RealArray.sub (x, j + jp)
                in
                  RealArray.update (x, j, v2);
                  RealArray.update (x, j + jp, v1)
                end
              else ()
            val xj = RealArray.sub (x, j)
            val km = Int.min (ml, n - 1 - j)
            fun lp off =
              if off > km then ()
              else
                (RealArray.update (x, j + off, RealArray.sub (x, j + off) - getW (kv + off, j) * xj);
                 lp (off + 1))
          in
            if Real.!= (xj, 0.0) then lp 1 else ();
            fwd (j + 1)
          end
      fun bwd j =
        if j < 0 then ()
        else
          let
            val ju = Int.min (n - 1, j + kv)
            fun lp (c, s) =
              if c > ju then s
              else lp (c + 1, s - getW (kv + j - c, c) * RealArray.sub (x, c))
            val num = lp (j + 1, RealArray.sub (x, j))
          in
            RealArray.update (x, j, num / getW (kv, j));
            bwd (j - 1)
          end
      val () = fwd 0
      val () = bwd (n - 1)
    in
      RealArray.vector x
    end

  type band_complex_lu = {
    n : int,
    ml : int,
    mu : int,
    re : RealArray.array,
    im : RealArray.array,
    piv : int array
  }

  fun bandComplexLuFactor (n : int, ml : int, mu : int,
                           abRe : RealVector.vector, abIm : RealVector.vector) : band_complex_lu =
    let
      val kv = ml + mu
      val ldab = 2 * ml + mu + 1
      val wr = RealArray.array (ldab * n, 0.0)
      val wi = RealArray.array (ldab * n, 0.0)
      val piv = Array.array (n, 0)
      val inRows = ml + mu + 1
      val () =
        let
          fun cpR r =
            if r >= inRows then ()
            else
              let
                fun cpC c =
                  if c >= n then ()
                  else
                    (RealArray.update (wr, (ml + r) * n + c, RealVector.sub (abRe, r * n + c));
                     RealArray.update (wi, (ml + r) * n + c, RealVector.sub (abIm, r * n + c));
                     cpC (c + 1))
              in
                cpC 0; cpR (r + 1)
              end
        in
          cpR 0
        end
      fun getR (r, c) = RealArray.sub (wr, r * n + c)
      fun getI (r, c) = RealArray.sub (wi, r * n + c)
      fun setC (r, c, vr, vi) = (RealArray.update (wr, r * n + c, vr); RealArray.update (wi, r * n + c, vi))

      fun factorCol j =
        if j >= n then ()
        else
          let
            val km = Int.min (ml, n - 1 - j)
            fun findPiv (off, bestOff, bestV) =
              if off > km then (bestOff, bestV)
              else
                let val v = cAbs (getR (kv + off, j), getI (kv + off, j))
                in if v > bestV then findPiv (off + 1, off, v) else findPiv (off + 1, bestOff, bestV) end
            val (jp, pVal) = findPiv (1, 0, cAbs (getR (kv, j), getI (kv, j)))
            val () =
              if not (Real.isFinite pVal) orelse pVal <= 1.0e~300 then
                DiffEqError.fail (DiffEqError.SingularJacobian, "bandComplexLuFactor: singular banded complex matrix")
              else ()
            val () = Array.update (piv, j, jp)
            val ju = Int.min (n - 1, j + kv)
            val () =
              if jp <> 0 then
                let
                  fun swC c =
                    if c > ju then ()
                    else
                      let
                        val r1 = kv + j - c
                        val r2 = kv + j + jp - c
                        val (vr1, vi1) = (getR (r1, c), getI (r1, c))
                        val (vr2, vi2) = (getR (r2, c), getI (r2, c))
                      in
                        setC (r1, c, vr2, vi2); setC (r2, c, vr1, vi1); swC (c + 1)
                      end
                in
                  swC j
                end
              else ()
            val (dr, di) = (getR (kv, j), getI (kv, j))
            fun elimOff off =
              if off > km then ()
              else
                let
                  val (mr, mi) = cDiv (getR (kv + off, j), getI (kv + off, j), dr, di)
                  val () = setC (kv + off, j, mr, mi)
                  fun updC c =
                    if c > ju then ()
                    else
                      let
                        val rP = kv + j - c
                        val rT = kv + j + off - c
                        val (ur, ui) = (getR (rP, c), getI (rP, c))
                        val (vr, vi) = (getR (rT, c), getI (rT, c))
                      in
                        setC (rT, c, vr - (mr * ur - mi * ui), vi - (mr * ui + mi * ur));
                        updC (c + 1)
                      end
                in
                  if Real.!= (mr, 0.0) orelse Real.!= (mi, 0.0) then updC (j + 1) else ();
                  elimOff (off + 1)
                end
          in
            elimOff 1;
            factorCol (j + 1)
          end
      val () = factorCol 0
    in
      {n = n, ml = ml, mu = mu, re = wr, im = wi, piv = piv}
    end

  fun bandComplexLuSolve ({n, ml, mu, re, im, piv} : band_complex_lu,
                          bRe : RealVector.vector, bIm : RealVector.vector)
      : RealVector.vector * RealVector.vector =
    let
      val kv = ml + mu
      val xr = RealArray.tabulate (n, fn i => RealVector.sub (bRe, i))
      val xi = RealArray.tabulate (n, fn i => RealVector.sub (bIm, i))
      fun getR (r, c) = RealArray.sub (re, r * n + c)
      fun getI (r, c) = RealArray.sub (im, r * n + c)
      fun fwd j =
        if j >= n then ()
        else
          let
            val jp = Array.sub (piv, j)
            val () =
              if jp <> 0 then
                let
                  val (vr1, vi1) = (RealArray.sub (xr, j), RealArray.sub (xi, j))
                  val (vr2, vi2) = (RealArray.sub (xr, j + jp), RealArray.sub (xi, j + jp))
                in
                  RealArray.update (xr, j, vr2); RealArray.update (xi, j, vi2);
                  RealArray.update (xr, j + jp, vr1); RealArray.update (xi, j + jp, vi1)
                end
              else ()
            val (xjr, xji) = (RealArray.sub (xr, j), RealArray.sub (xi, j))
            val km = Int.min (ml, n - 1 - j)
            fun lp off =
              if off > km then ()
              else
                let
                  val (mr, mi) = (getR (kv + off, j), getI (kv + off, j))
                  val vr = RealArray.sub (xr, j + off) - (mr * xjr - mi * xji)
                  val vi = RealArray.sub (xi, j + off) - (mr * xji + mi * xjr)
                in
                  RealArray.update (xr, j + off, vr);
                  RealArray.update (xi, j + off, vi);
                  lp (off + 1)
                end
          in
            if Real.!= (xjr, 0.0) orelse Real.!= (xji, 0.0) then lp 1 else ();
            fwd (j + 1)
          end
      fun bwd j =
        if j < 0 then ()
        else
          let
            val ju = Int.min (n - 1, j + kv)
            fun lp (c, sr, si) =
              if c > ju then (sr, si)
              else
                let
                  val (ur, ui) = (getR (kv + j - c, c), getI (kv + j - c, c))
                  val (vr, vi) = (RealArray.sub (xr, c), RealArray.sub (xi, c))
                in
                  lp (c + 1, sr - (ur * vr - ui * vi), si - (ur * vi + ui * vr))
                end
            val (sr, si) = lp (j + 1, RealArray.sub (xr, j), RealArray.sub (xi, j))
            val (qr, qi) = cDiv (sr, si, getR (kv, j), getI (kv, j))
          in
            RealArray.update (xr, j, qr);
            RealArray.update (xi, j, qi);
            bwd (j - 1)
          end
      val () = fwd 0
      val () = bwd (n - 1)
    in
      (RealArray.vector xr, RealArray.vector xi)
    end

  (* ---- Finite-Difference Jacobian Evaluators (Dense, Banded CPR, Graph-Colored Sparse) ---- *)

  fun fdDenseJacobian (evalF : RealVector.vector -> RealVector.vector,
                       y : RealVector.vector, f0 : RealVector.vector) : RealVector.vector * int =
    let
      val n = RealVector.length y
      val m = RealVector.length f0
      val jac = RealArray.array (m * n, 0.0)
      val yWork = RealArray.tabulate (n, fn i => RealVector.sub (y, i))
      fun colLoop j =
        if j >= n then ()
        else
          let
            val yj = RealVector.sub (y, j)
            val h = sqrtEps * Real.max (Real.abs yj, 1.0)
            val () = RealArray.update (yWork, j, yj + h)
            val f1 = evalF (RealArray.vector yWork)
            val () = RealArray.update (yWork, j, yj)
            val invH = 1.0 / h
            fun rowLoop i =
              if i >= m then ()
              else
                (RealArray.update (jac, i * n + j, (RealVector.sub (f1, i) - RealVector.sub (f0, i)) * invH);
                 rowLoop (i + 1))
          in
            rowLoop 0;
            colLoop (j + 1)
          end
      val () = colLoop 0
    in
      (RealArray.vector jac, n)
    end

  (* Curtis-Powell-Reid banded FD coloring: only `min(n, ml + mu + 1)` evaluations! *)
  fun fdBandedJacobian (evalF : RealVector.vector -> RealVector.vector,
                        y : RealVector.vector, f0 : RealVector.vector,
                        ml : int, mu : int) : RealVector.vector * int =
    let
      val n = RealVector.length y
      val rows = ml + mu + 1
      val ab = RealArray.array (rows * n, 0.0)
      val width = Int.min (n, rows)
      val yWork = RealArray.tabulate (n, fn i => RealVector.sub (y, i))
      val hs = RealArray.tabulate (n, fn j => sqrtEps * Real.max (Real.abs (RealVector.sub (y, j)), 1.0))

      fun colorLoop c =
        if c >= width then ()
        else
          let
            fun perturb j =
              if j >= n then ()
              else (RealArray.update (yWork, j, RealVector.sub (y, j) + RealArray.sub (hs, j));
                    perturb (j + width))
            fun restore j =
              if j >= n then ()
              else (RealArray.update (yWork, j, RealVector.sub (y, j));
                    restore (j + width))
            val () = perturb c
            val f1 = evalF (RealArray.vector yWork)
            val () = restore c
            fun fillCol j =
              if j >= n then ()
              else
                let
                  val invH = 1.0 / RealArray.sub (hs, j)
                  val iLo = Int.max (0, j - mu)
                  val iHi = Int.min (n - 1, j + ml)
                  fun fillRow i =
                    if i > iHi then ()
                    else
                      (RealArray.update (ab, (mu + i - j) * n + j,
                         (RealVector.sub (f1, i) - RealVector.sub (f0, i)) * invH);
                       fillRow (i + 1))
                in
                  fillRow iLo;
                  fillCol (j + width)
                end
          in
            fillCol c;
            colorLoop (c + 1)
          end
      val () = colorLoop 0
    in
      (RealArray.vector ab, width)
    end

  (* Distance-2 column coloring for sparse FD over `SparseMat.bool_t`. *)
  type sparse_coloring = {
    n : int,
    csc : SparseMat.bool_t,
    groups : int list vector
  }

  fun buildSparseColoring (pat : SparseMat.bool_t) : sparse_coloring =
    let
      val (nr, nc) = SparseMat.shape pat
      val () =
        if nr <> nc then
          DiffEqError.fail (DiffEqError.DimensionMismatch, "buildSparseColoring: sparsity pattern must be square")
        else ()
      val n = nr
      val csr = SparseMat.toCsr pat
      val csc = SparseMat.toCsc pat
      val rowPtr = SparseMat.rowPtr csr
      val colIdx = SparseMat.colIdx csr
      val colPtr = SparseMat.colPtr csc
      val rowIdx = SparseMat.rowIdx csc
      val colorOf = Array.array (n, ~1)
      val usedMark = Array.array (n, ~1)
      val maxColor = ref ~1

      fun colorCol j =
        if j >= n then ()
        else
          let
            val p0 = Vector.sub (colPtr, j)
            val p1 = Vector.sub (colPtr, j + 1)
            (* Mark colors of all columns sharing any row with column j *)
            fun markRows p =
              if p >= p1 then ()
              else
                let
                  val r = Vector.sub (rowIdx, p)
                  val rp0 = Vector.sub (rowPtr, r)
                  val rp1 = Vector.sub (rowPtr, r + 1)
                  fun markCols q =
                    if q >= rp1 then ()
                    else
                      let
                        val k = Vector.sub (colIdx, q)
                        val ck = Array.sub (colorOf, k)
                      in
                        if ck >= 0 then Array.update (usedMark, ck, j) else ();
                        markCols (q + 1)
                      end
                in
                  markCols rp0;
                  markRows (p + 1)
                end
            val () = markRows p0
            fun pick c =
              if c >= n then c
              else if Array.sub (usedMark, c) <> j then c
              else pick (c + 1)
            val c = pick 0
          in
            Array.update (colorOf, j, c);
            if c > !maxColor then maxColor := c else ();
            colorCol (j + 1)
          end
      val () = colorCol 0
      val numColors = !maxColor + 1
      val buckets = Array.array (Int.max (1, numColors), [] : int list)
      val () =
        let
          fun fill j =
            if j < 0 then ()
            else
              let val c = Array.sub (colorOf, j)
              in Array.update (buckets, c, j :: Array.sub (buckets, c)); fill (j - 1) end
        in
          if n > 0 then fill (n - 1) else ()
        end
      val groups = Vector.tabulate (numColors, fn c => Array.sub (buckets, c))
    in
      {n = n, csc = csc, groups = groups}
    end

  fun fdSparseJacobian (coloring : sparse_coloring,
                        evalF : RealVector.vector -> RealVector.vector,
                        y : RealVector.vector, f0 : RealVector.vector) : SparseMat.f64 * int =
    let
      val {n, csc, groups} = coloring
      val colPtr = SparseMat.colPtr csc
      val rowIdx = SparseMat.rowIdx csc
      val nnz = SparseMat.nnz csc
      val vals = RealArray.array (nnz, 0.0)
      val yWork = RealArray.tabulate (n, fn i => RealVector.sub (y, i))
      val hs = RealArray.tabulate (n, fn j => sqrtEps * Real.max (Real.abs (RealVector.sub (y, j)), 1.0))
      val numColors = Vector.length groups

      fun doGroup c =
        if c >= numColors then ()
        else
          let
            val cols = Vector.sub (groups, c)
            val () = List.app (fn j =>
              RealArray.update (yWork, j, RealVector.sub (y, j) + RealArray.sub (hs, j))) cols
            val f1 = evalF (RealArray.vector yWork)
            val () = List.app (fn j =>
              RealArray.update (yWork, j, RealVector.sub (y, j))) cols
            val () = List.app (fn j =>
              let
                val invH = 1.0 / RealArray.sub (hs, j)
                val p0 = Vector.sub (colPtr, j)
                val p1 = Vector.sub (colPtr, j + 1)
                fun fill p =
                  if p >= p1 then ()
                  else
                    let val r = Vector.sub (rowIdx, p)
                    in
                      RealArray.update (vals, p, (RealVector.sub (f1, r) - RealVector.sub (f0, r)) * invH);
                      fill (p + 1)
                    end
              in
                fill p0
              end) cols
          in
            doGroup (c + 1)
          end
      val () = doGroup 0
      val matCsc = SparseMat.fromCscReal {
        rows = n, cols = n, colPtr = colPtr, rowIdx = rowIdx, values = RealArray.vector vals
      }
    in
      (SparseMat.toCsr matCsc, numColors)
    end

  (* ---- Sparse complex combination `(alpha + i*beta) * M - J` -> `SparseMat.c128` ---- *)

  fun sparseComplexPencil (n : int,
                           alpha : real, beta : real,
                           mOpt : SparseMat.f64 option,
                           jMat : SparseMat.f64) : SparseMat.c128 =
    let
      val jCsr = SparseMat.toCsr jMat
      val jRp = SparseMat.rowPtr jCsr
      val jCi = SparseMat.colIdx jCsr
      val jVals = SparseMat.valuesReal jCsr
      val bld = SparseBuild.CooBuilder.create TensorDtype.c128 (n, n)
      val () =
        let
          fun addJ r =
            if r >= n then ()
            else
              let
                val p0 = Vector.sub (jRp, r)
                val p1 = Vector.sub (jRp, r + 1)
                fun lp p =
                  if p >= p1 then ()
                  else
                    (SparseBuild.CooBuilder.push (bld, r, Vector.sub (jCi, p),
                       {re = ~(RealVector.sub (jVals, p)), im = 0.0});
                     lp (p + 1))
              in
                lp p0; addJ (r + 1)
              end
        in
          addJ 0
        end
      val () =
        case mOpt of
          NONE =>
            let
              fun addDiag i =
                if i >= n then ()
                else (SparseBuild.CooBuilder.push (bld, i, i, {re = alpha, im = beta}); addDiag (i + 1))
            in
              addDiag 0
            end
        | SOME mMat =>
            let
              val mCsr = SparseMat.toCsr mMat
              val mRp = SparseMat.rowPtr mCsr
              val mCi = SparseMat.colIdx mCsr
              val mVals = SparseMat.valuesReal mCsr
              fun addM r =
                if r >= n then ()
                else
                  let
                    val p0 = Vector.sub (mRp, r)
                    val p1 = Vector.sub (mRp, r + 1)
                    fun lp p =
                      if p >= p1 then ()
                      else
                        let val mv = RealVector.sub (mVals, p)
                        in
                          SparseBuild.CooBuilder.push (bld, r, Vector.sub (mCi, p),
                            {re = alpha * mv, im = beta * mv});
                          lp (p + 1)
                        end
                  in
                    lp p0; addM (r + 1)
                  end
            in
              addM 0
            end
    in
      SparseBuild.CooBuilder.toCsr SparseBuild.Sum bld
    end

  fun sparseLuFactorF64 (a : SparseMat.f64) : real SparseLu.factor =
    let
      val sym = SparseLu.analyze SparseLu.defaultOptions a
    in
      SparseLu.factorize (sym, a)
    end
    handle SparseError.Error {message, ...} =>
      DiffEqError.fail (DiffEqError.SingularJacobian, "SparseLu: " ^ message)

  fun sparseLuSolveF64 (fac : real SparseLu.factor, b : RealVector.vector) : RealVector.vector =
    let
      val bt = Tensor.fromRealVector ([RealVector.length b], b)
      val xt = SparseLu.solveVec (fac, bt)
    in
      Tensor.toRealVector xt
    end
    handle SparseError.Error {message, ...} =>
      DiffEqError.fail (DiffEqError.SingularJacobian, "SparseLu solve: " ^ message)

  fun sparseLuFactorC128 (a : SparseMat.c128) : TensorDtype.complex128 SparseLu.factor =
    let
      val sym = SparseLu.analyze SparseLu.defaultOptions a
    in
      SparseLu.factorize (sym, a)
    end
    handle SparseError.Error {message, ...} =>
      DiffEqError.fail (DiffEqError.SingularJacobian, "SparseLu(c128): " ^ message)

  fun sparseLuSolveC128 (fac : TensorDtype.complex128 SparseLu.factor,
                         bRe : RealVector.vector, bIm : RealVector.vector)
      : RealVector.vector * RealVector.vector =
    let
      val n = RealVector.length bRe
      val bt = Tensor.tabulate TensorDtype.c128 ([n], fn [i] =>
        {re = RealVector.sub (bRe, i), im = RealVector.sub (bIm, i)} | _ => {re = 0.0, im = 0.0})
      val xt = SparseLu.solveVec (fac, bt)
      val xRe = RealVector.tabulate (n, fn i => #re (Tensor.get (xt, [i])))
      val xIm = RealVector.tabulate (n, fn i => #im (Tensor.get (xt, [i])))
    in
      (xRe, xIm)
    end
    handle SparseError.Error {message, ...} =>
      DiffEqError.fail (DiffEqError.SingularJacobian, "SparseLu(c128) solve: " ^ message)

  (* ---- Matrix-Free GMRES Linear Solve over `SparseKrylov.gmres` ---- *)

  fun gmresSolveF64 (n : int,
                     matvec : RealVector.vector -> RealVector.vector,
                     precondOpt : (RealVector.vector -> RealVector.vector) option,
                     b : RealVector.vector,
                     rtol : real,
                     maxIter : int) : RealVector.vector =
    let
      val aOp = LinearOp.fromFn TensorDtype.f64 {
        shape = (n, n),
        matvec = fn xT =>
          let val v = matvec (Tensor.toRealVector xT)
          in Tensor.fromRealVector ([n], v) end,
        rmatvec = NONE,
        matmat = NONE,
        rmatmat = NONE
      }
      val pOp =
        case precondOpt of
          NONE => NONE
        | SOME pf => SOME (LinearOp.fromFn TensorDtype.f64 {
            shape = (n, n),
            matvec = fn xT => Tensor.fromRealVector ([n], pf (Tensor.toRealVector xT)),
            rmatvec = NONE,
            matmat = NONE,
            rmatmat = NONE
          })
      val opts : SparseKrylov.options = {
        rtol = rtol,
        atol = 1.0e~14,
        maxIter = Int.max (10, maxIter),
        restart = Int.min (n, 30),
        outerK = 3,
        s = 4,
        ell = 2,
        damp = 0.0,
        btol = 0.0,
        conlim = 0.0,
        precondSide = SparseKrylov.Right,
        callback = NONE
      }
      val res = SparseKrylov.gmres opts {
        a = aOp,
        b = Tensor.fromRealVector ([n], b),
        x0 = NONE,
        precond = pOp
      }
    in
      Tensor.toRealVector (#solution res)
    end
    handle SparseError.Error {message, ...} =>
      DiffEqError.fail (DiffEqError.ConvergenceFailure, "GMRES: " ^ message)

  (* ---- Piecewise Dense Output Evaluator & Cubic Hermite ---- *)

  fun evalCubicHermite (t0 : real, h : real,
                        y0 : RealVector.vector, f0 : RealVector.vector,
                        y1 : RealVector.vector, f1 : RealVector.vector,
                        t : real) : RealVector.vector =
    let
      val s = if Real.== (h, 0.0) then 0.0 else (t - t0) / h
      val s2 = s * s
      val s3 = s2 * s
      val h00 = 2.0 * s3 - 3.0 * s2 + 1.0
      val h10 = (s3 - 2.0 * s2 + s) * h
      val h01 = ~2.0 * s3 + 3.0 * s2
      val h11 = (s3 - s2) * h
    in
      RealVector.tabulate (RealVector.length y0, fn i =>
        h00 * RealVector.sub (y0, i)
        + h10 * RealVector.sub (f0, i)
        + h01 * RealVector.sub (y1, i)
        + h11 * RealVector.sub (f1, i))
    end

  fun evalCubicHermiteDeriv (t0 : real, h : real,
                             y0 : RealVector.vector, f0 : RealVector.vector,
                             y1 : RealVector.vector, f1 : RealVector.vector,
                             t : real) : RealVector.vector =
    if Real.== (h, 0.0) then f0
    else
      let
        val s = (t - t0) / h
        val s2 = s * s
        val dh00 = (6.0 * s2 - 6.0 * s) / h
        val dh10 = 3.0 * s2 - 4.0 * s + 1.0
        val dh01 = (~6.0 * s2 + 6.0 * s) / h
        val dh11 = 3.0 * s2 - 2.0 * s
      in
        RealVector.tabulate (RealVector.length y0, fn i =>
          dh00 * RealVector.sub (y0, i)
          + dh10 * RealVector.sub (f0, i)
          + dh01 * RealVector.sub (y1, i)
          + dh11 * RealVector.sub (f1, i))
      end

  (* Binary search for interval index `k` in monotonic knot array `ts` of length `m >= 1`.
     Works for both ascending (`dir > 0`) and descending (`dir < 0`) trajectories. *)
  fun findSegment (ts : RealVector.vector, t : real) : int =
    let
      val m = RealVector.length ts
    in
      if m <= 1 then 0
      else
        let
          val asc = RealVector.sub (ts, m - 1) >= RealVector.sub (ts, 0)
          fun bsearch (lo, hi) =
            if hi - lo <= 1 then lo
            else
              let
                val mid = lo + (hi - lo) div 2
                val tm = RealVector.sub (ts, mid)
              in
                if asc then
                  if t < tm then bsearch (lo, mid) else bsearch (mid, hi)
                else
                  if t > tm then bsearch (lo, mid) else bsearch (mid, hi)
              end
        in
          if asc then
            if t <= RealVector.sub (ts, 0) then 0
            else if t >= RealVector.sub (ts, m - 1) then m - 2
            else bsearch (0, m - 1)
          else
            if t >= RealVector.sub (ts, 0) then 0
            else if t <= RealVector.sub (ts, m - 1) then m - 2
            else bsearch (0, m - 1)
        end
    end

  (* ---- Brent Root Localization on a Dense-Output Segment ---- *)

  fun brentEventRoot (gAtT : real -> real, ta : real, tb : real, ga : real, gb : real) : real =
    if Real.== (ga, 0.0) then ta
    else if Real.== (gb, 0.0) then tb
    else
      let
        val (lo, hi) = if ta <= tb then (ta, tb) else (tb, ta)
        val tol = 1.0e~14 * (1.0 + Real.abs lo + Real.abs hi)
        val res = RootFind.brent {f = gAtT, a = lo, b = hi, tol = tol, maxIter = 100}
      in
        #root res
      end
      handle MathError.Error _ =>
        (* Fallback safeguarded bisection if floating rounding disrupted sign *)
        let
          fun bisect (a, b, fa, fb, iter) =
            if iter >= 80 orelse Real.abs (b - a) <= 1.0e~14 * (1.0 + Real.abs a + Real.abs b) then
              0.5 * (a + b)
            else
              let
                val m = 0.5 * (a + b)
                val fm = gAtT m
              in
                if Real.== (fm, 0.0) then m
                else if (fa < 0.0 andalso fm > 0.0) orelse (fa > 0.0 andalso fm < 0.0) then
                  bisect (a, m, fa, fm, iter + 1)
                else
                  bisect (m, b, fm, fb, iter + 1)
              end
        in
          bisect (ta, tb, ga, gb, 0)
        end

  (* ---- Hairer-Norsett-Wanner Initial Step Size Estimator ---- *)

  fun selectInitialStep (f0 : RealVector.vector, y0 : RealVector.vector,
                         rhs : real * RealVector.vector -> RealVector.vector,
                         t0 : real, t1 : real, order : int,
                         rtol : real, atol : real, atolVec : RealVector.vector option,
                         maxStep : real) : real * int =
    let
      val dir = if t1 >= t0 then 1.0 else ~1.0
      val span = Real.abs (t1 - t0)
      val d0 = wrmsNorm (y0, y0, y0, rtol, atol, atolVec)
      val d1 = wrmsNorm (f0, y0, y0, rtol, atol, atolVec)
      val h0 =
        if d0 < 1.0e~5 orelse d1 < 1.0e~5 then 1.0e~6
        else 0.01 * (d0 / d1)
      val h0 = Real.min (h0, span)
      val y1 = vecAxpy (dir * h0, f0, y0)
      val f1 = rhs (t0 + dir * h0, y1)
      val d2 = wrmsNorm (vecSub (f1, f0), y0, y0, rtol, atol, atolVec) / Real.max (h0, 1.0e~300)
      val maxD = Real.max (d1, d2)
      val h1 =
        if maxD <= 1.0e~15 then Real.max (1.0e~6, h0 * 1.0e~3)
        else Math.pow (0.01 / maxD, 1.0 / Real.fromInt (order + 1))
      val h = Real.min (100.0 * h0, h1)
      val h = Real.min (h, Real.min (span, maxStep))
      val h = if not (Real.isFinite h) orelse h <= 0.0 then Real.min (1.0e~6, span) else h
    in
      (dir * h, 1)
    end
end
