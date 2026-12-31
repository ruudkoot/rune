(* Pure-SML Randomized Numerical Linear Algebra (`F10`, Mark 31.1):
   Halko-Martinsson-Tropp `rsvd` with QR-reorthogonalized power iterations,
   internal radix-2 SRDCT `dctProjection` (zero `lib/fft` dependency),
   adaptive fixed-precision `randQb`, and stabilized SPSD `nystrom`.

   Implements: RAND_LINALG *)
structure RandLinAlg :> RAND_LINALG =
struct
  structure I = TensorInternal

  datatype sketch_kind = SketchGaussian | SketchRademacher | SketchSrdct

  (* ---- Deterministic Random Sampling Helpers ---- *)

  fun sampleNormal (g : Random.gen) : real * real * Random.gen =
    let
      val (u1Raw, g1) = Random.real g
      val (u2, g2) = Random.real g1
      val u1 = Real.max (1.0e~300, u1Raw)
      val r = Math.sqrt (~2.0 * Math.ln u1)
      val theta = FloatConst.twoPi * u2
    in
      (r * Math.cos theta, r * Math.sin theta, g2)
    end

  fun gaussianMatrix (m : int, n : int, g0 : Random.gen) : Tensor.f64 * Random.gen =
    let
      val total = m * n
      val arr = RealArray.array (total, 0.0)
      fun fill (i, g) =
        if i >= total then g
        else
          let
            val (z1, z2, g') = sampleNormal g
            val () = RealArray.update (arr, i, z1)
            val () = if i + 1 < total then RealArray.update (arr, i + 1, z2) else ()
          in
            fill (i + 2, g')
          end
      val gFinal = fill (0, g0)
    in
      (I.fromRealVector ([m, n], RealArray.vector arr), gFinal)
    end

  fun rademacherMatrix (m : int, n : int, g0 : Random.gen) : Tensor.f64 * Random.gen =
    let
      val total = m * n
      val arr = RealArray.array (total, 0.0)
      fun fill (i, g) =
        if i >= total then g
        else
          let
            val (b, g') = Random.bool g
            val () = RealArray.update (arr, i, if b then 1.0 else ~1.0)
          in
            fill (i + 1, g')
          end
      val gFinal = fill (0, g0)
    in
      (I.fromRealVector ([m, n], RealArray.vector arr), gFinal)
    end

  fun checkFinite2D (opName : string, a : Tensor.f64) : int * int =
    let
      val (m, n) =
        case I.shape a of
          [r, c] => (r, c)
        | _ => TensorError.fail (TensorError.ShapeMismatch, opName ^ ": expected 2-D matrix")
      val ok = Tensor.item (Tensor.all {axes = NONE, keepdims = false} (Tensor.isFinite a))
      val () = if ok then () else TensorError.fail (TensorError.NonFiniteInput, opName ^ ": input contains NaN or Inf")
    in
      (m, n)
    end

  fun checkAllocLimit (opName : string, m : int, n : int) : unit =
    let
      val elems = IntInf.* (IntInf.fromInt m, IntInf.fromInt n)
    in
      if IntInf.> (elems, #maxElements TensorLimits.default) then
        TensorError.fail (TensorError.LimitExceeded, opName ^ ": sketch dimensions exceed resource limit")
      else ()
    end

  (* ---- Lightweight Internal Radix-2 FFT & Makhoul Type-II Orthonormal DCT ---- *)

  fun nextPow2 (n : int) : int =
    let
      fun lp p = if p >= n then p else lp (p * 2)
    in
      if n <= 1 then 1 else lp 1
    end

  fun fftRadix2 (n : int, re : RealArray.array, im : RealArray.array) : unit =
    if n <= 1 then ()
    else
      let
        (* Bit-reversal permutation *)
        fun bitRev (i, j) =
          if i >= n then ()
          else
            let
              val () =
                if i < j then
                  let
                    val tr = RealArray.sub (re, i)
                    val ti = RealArray.sub (im, i)
                  in
                    RealArray.update (re, i, RealArray.sub (re, j));
                    RealArray.update (im, i, RealArray.sub (im, j));
                    RealArray.update (re, j, tr);
                    RealArray.update (im, j, ti)
                  end
                else ()
              fun advBit (bit, jj) =
                if bit > 0 andalso jj >= bit then advBit (bit div 2, jj - bit)
                else jj + bit
            in
              bitRev (i + 1, advBit (n div 2, j))
            end
        val () = bitRev (0, 0)
        (* Iterative Cooley-Tukey butterflies *)
        fun stage len =
          if len > n then ()
          else
            let
              val half = len div 2
              val angStep = ~(FloatConst.twoPi / Real.fromInt len)
              val wLenRe = Math.cos angStep
              val wLenIm = Math.sin angStep
              fun block i =
                if i >= n then ()
                else
                  let
                    fun bfly (j, wRe, wIm) =
                      if j >= half then ()
                      else
                        let
                          val uIdx = i + j
                          val vIdx = i + j + half
                          val uRe = RealArray.sub (re, uIdx)
                          val uIm = RealArray.sub (im, uIdx)
                          val vRe0 = RealArray.sub (re, vIdx)
                          val vIm0 = RealArray.sub (im, vIdx)
                          val vRe = vRe0 * wRe - vIm0 * wIm
                          val vIm = vRe0 * wIm + vIm0 * wRe
                        in
                          RealArray.update (re, uIdx, uRe + vRe);
                          RealArray.update (im, uIdx, uIm + vIm);
                          RealArray.update (re, vIdx, uRe - vRe);
                          RealArray.update (im, vIdx, uIm - vIm);
                          bfly (j + 1, wRe * wLenRe - wIm * wLenIm, wRe * wLenIm + wIm * wLenRe)
                        end
                  in bfly (0, 1.0, 0.0); block (i + len) end
            in block 0; stage (len * 2) end
      in
        stage 2
      end

  (* Orthonormal Type-II DCT of power-of-2 length n via Makhoul (1980) reordering + radix-2 FFT *)
  fun dct2Pow2 (n : int, x : RealArray.array, out : RealArray.array,
                reBuf : RealArray.array, imBuf : RealArray.array,
                twCos : RealVector.vector, twSin : RealVector.vector) : unit =
    if n = 1 then
      RealArray.update (out, 0, RealArray.sub (x, 0))
    else
      let
        val half = n div 2
        fun reorder k =
          if k >= half then ()
          else
            (RealArray.update (reBuf, k, RealArray.sub (x, 2 * k));
             RealArray.update (reBuf, n - 1 - k, RealArray.sub (x, 2 * k + 1));
             RealArray.update (imBuf, k, 0.0);
             RealArray.update (imBuf, n - 1 - k, 0.0);
             reorder (k + 1))
        val () = reorder 0
        val () = fftRadix2 (n, reBuf, imBuf)
        val sc0 = Math.sqrt (1.0 / Real.fromInt n)
        val scK = Math.sqrt (2.0 / Real.fromInt n)
        val () = RealArray.update (out, 0, sc0 * RealArray.sub (reBuf, 0))
        fun extract k =
          if k >= n then ()
          else
            let
              val rk = RealArray.sub (reBuf, k)
              val ik = RealArray.sub (imBuf, k)
              val c = RealVector.sub (twCos, k)
              val s = RealVector.sub (twSin, k)
              (* Re((rk + i*ik) * (cos - i*sin)) = rk*cos + ik*sin *)
            in
              RealArray.update (out, k, scK * (rk * c + ik * s));
              extract (k + 1)
            end
      in
        extract 1
      end

  (* ---- Fast SRDCT Random Projection (`f10da`) ---- *)

  fun dctProjection {targetDim : int} (a : Tensor.f64) (g0 : Random.gen) : Tensor.f64 * Random.gen =
    let
      val (m, n) = checkFinite2D ("dctProjection", a)
      val () =
        if m = 0 orelse n = 0 then
          TensorError.fail (TensorError.InvalidShape, "dctProjection: matrix must be non-empty")
        else if targetDim <= 0 orelse targetDim > n then
          TensorError.fail (TensorError.InvalidShape,
            "dctProjection: targetDim must satisfy 0 < targetDim <= n")
        else ()
      val nPad = nextPow2 n
      val () = checkAllocLimit ("dctProjection", m, nPad)
      (* Random Rademacher signs D (length n) *)
      val signs = RealArray.array (n, 1.0)
      fun fillSigns (j, g) =
        if j >= n then g
        else
          let val (b, g') = Random.bool g
          in RealArray.update (signs, j, if b then 1.0 else ~1.0); fillSigns (j + 1, g') end
      val g1 = fillSigns (0, g0)
      (* Sample targetDim distinct coordinates from 0 .. nPad-1 without replacement (partial Fisher-Yates) *)
      val perm = Array.tabulate (nPad, fn i => i)
      fun shuffle (i, g) =
        if i >= targetDim then g
        else
          let
            val (j, g') = Random.int (i, nPad - 1) g
            val tmp = Array.sub (perm, i)
            val () = Array.update (perm, i, Array.sub (perm, j))
            val () = Array.update (perm, j, tmp)
          in shuffle (i + 1, g') end
      val g2 = shuffle (0, g1)
      val chosen = Array.tabulate (targetDim, fn i => Array.sub (perm, i))
      (* Precompute DCT-II twiddle tables for length nPad *)
      val twCos = RealVector.tabulate (nPad, fn k => Math.cos (FloatConst.halfPi * Real.fromInt k / Real.fromInt nPad))
      val twSin = RealVector.tabulate (nPad, fn k => Math.sin (FloatConst.halfPi * Real.fromInt k / Real.fromInt nPad))
      val scale = Math.sqrt (Real.fromInt nPad / Real.fromInt targetDim)
      val aVec = I.toRealVector a
      val rowIn = RealArray.array (nPad, 0.0)
      val rowOut = RealArray.array (nPad, 0.0)
      val reBuf = RealArray.array (nPad, 0.0)
      val imBuf = RealArray.array (nPad, 0.0)
      val yArr = RealArray.array (m * targetDim, 0.0)
      fun procRow i =
        if i >= m then ()
        else
          let
            fun load j = if j >= nPad then () else
              (RealArray.update (rowIn, j,
                 if j < n then RealVector.sub (aVec, i * n + j) * RealArray.sub (signs, j) else 0.0);
               load (j + 1))
            val () = load 0
            val () = dct2Pow2 (nPad, rowIn, rowOut, reBuf, imBuf, twCos, twSin)
            fun pick c = if c >= targetDim then () else
              (RealArray.update (yArr, i * targetDim + c, scale * RealArray.sub (rowOut, Array.sub (chosen, c)));
               pick (c + 1))
          in pick 0; procRow (i + 1) end
      val () = procRow 0
    in
      (I.fromRealVector ([m, targetDim], RealArray.vector yArr), g2)
    end

  (* ---- Randomized SVD with Power Iterations (`f10ca`, Halko-Martinsson-Tropp) ---- *)

  fun rsvd {rank : int, oversample : int, powerIter : int, sketch : sketch_kind}
           (a : Tensor.f64) (g0 : Random.gen)
    : {u : Tensor.f64, s : Tensor.f64, vt : Tensor.f64} * Random.gen =
    let
      val (m, n) = checkFinite2D ("rsvd", a)
      val () =
        if m = 0 orelse n = 0 then
          TensorError.fail (TensorError.InvalidShape, "rsvd: matrix must be non-empty")
        else if rank <= 0 then
          TensorError.fail (TensorError.InvalidShape, "rsvd: rank must be > 0")
        else if oversample < 0 then
          TensorError.fail (TensorError.InvalidShape, "rsvd: oversample must be >= 0")
        else if powerIter < 0 then
          TensorError.fail (TensorError.InvalidShape, "rsvd: powerIter must be >= 0")
        else ()
      val minDim = Int.min (m, n)
      val k = Int.min (rank, minDim)
      val l = Int.min (minDim, rank + oversample)
      val () = checkAllocLimit ("rsvd", Int.max (m, n), l)
    in
      if l >= minDim then
        (* Exact truncated economy SVD when sketch dimension covers full rank *)
        let
          val {u, s, vh} = Lapack.svd {mode = Lapack.SvdReduced, algo = Lapack.SvdBidiagQr} a
          val rK = I.Range {start = SOME 0, stop = SOME k, step = SOME 1}
        in
          ({u = Tensor.contiguous (I.slice (u, [I.All, rK])),
            s = Tensor.contiguous (I.slice (s, [rK])),
            vt = Tensor.contiguous (I.slice (vh, [rK, I.All]))}, g0)
        end
      else
        let
          (* Step 1: Sketch Y = A * Omega ([m, l]) *)
          val (y0, g1) =
            case sketch of
              SketchGaussian =>
                let val (omega, g') = gaussianMatrix (n, l, g0)
                in (Blas.matmul (a, omega), g') end
            | SketchRademacher =>
                let val (omega, g') = rademacherMatrix (n, l, g0)
                in (Blas.matmul (a, omega), g') end
            | SketchSrdct =>
                dctProjection {targetDim = l} a g0

          (* Step 2: Orthonormalize Q = orth(Y) and run QR-reorthogonalized power iterations *)
          val aT = I.permute (a, [1, 0])
          fun orthQ mat = #q (Lapack.qr {mode = Lapack.QrReduced} mat)
          fun powerLoop (iter, qCur) =
            if iter <= 0 then qCur
            else
              let
                val qZ = orthQ (Blas.matmul (aT, qCur))
                val qNext = orthQ (Blas.matmul (a, qZ))
              in powerLoop (iter - 1, qNext) end
          val qBasis = powerLoop (powerIter, orthQ y0)

          (* Step 3: Project B = Q^T A ([l, n]) and compute small exact SVD *)
          val bMat = Blas.matmul (I.permute (qBasis, [1, 0]), a)
          val {u = uTilde, s = sFull, vh = vtFull} = Lapack.svd {mode = Lapack.SvdReduced, algo = Lapack.SvdBidiagQr} bMat
          val uFull = Blas.matmul (qBasis, uTilde)
          val rK = I.Range {start = SOME 0, stop = SOME k, step = SOME 1}
        in
          ({u = Tensor.contiguous (I.slice (uFull, [I.All, rK])),
            s = Tensor.contiguous (I.slice (sFull, [rK])),
            vt = Tensor.contiguous (I.slice (vtFull, [rK, I.All]))}, g1)
        end
    end

  (* ---- Adaptive Fixed-Precision Blocked Randomized QB (Martinsson-Voronin 2016) ---- *)

  fun randQb {tol : real, maxRank : int, blockSize : int, powerIter : int}
             (a : Tensor.f64) (g0 : Random.gen)
    : {q : Tensor.f64, b : Tensor.f64, rank : int, residualNorm : real} * Random.gen =
    let
      val (m, n) = checkFinite2D ("randQb", a)
      val () =
        if m = 0 orelse n = 0 then
          TensorError.fail (TensorError.InvalidShape, "randQb: matrix must be non-empty")
        else if not (Real.isFinite tol) orelse tol < 0.0 then
          TensorError.fail (TensorError.InvalidShape, "randQb: tol must be finite and >= 0")
        else if maxRank <= 0 orelse blockSize <= 0 orelse powerIter < 0 then
          TensorError.fail (TensorError.InvalidShape, "randQb: invalid maxRank, blockSize, or powerIter")
        else ()
      val kCap = Int.min (maxRank, Int.min (m, n))
      val normA = Blas.geNorm Blas.MatNormFro a
      val target = tol * Real.max (1.0, normA)
    in
      if normA <= target then
        ({q = Tensor.zeros TensorDtype.f64 [m, 0],
          b = Tensor.zeros TensorDtype.f64 [0, n],
          rank = 0, residualNorm = normA}, g0)
      else
        let
          fun orthQ mat = #q (Lapack.qr {mode = Lapack.QrReduced} mat)
          fun loop (aRem : Tensor.f64, qAccOpt : Tensor.f64 option, bAccOpt : Tensor.f64 option,
                    curRank : int, curRes : real, g : Random.gen) =
            if curRank >= kCap orelse curRes <= target then
              let
                val qOut = case qAccOpt of SOME q => q | NONE => Tensor.zeros TensorDtype.f64 [m, 0]
                val bOut = case bAccOpt of SOME b => b | NONE => Tensor.zeros TensorDtype.f64 [0, n]
              in
                ({q = qOut, b = bOut, rank = curRank, residualNorm = curRes}, g)
              end
            else
              let
                val blk = Int.min (blockSize, kCap - curRank)
                val (omega, g1) = gaussianMatrix (n, blk, g)
                val y0 = Blas.matmul (aRem, omega)
                val aRemT = I.permute (aRem, [1, 0])
                fun pwr (iter, qBlk) =
                  if iter <= 0 then qBlk
                  else
                    let
                      val qZ = orthQ (Blas.matmul (aRemT, qBlk))
                    in pwr (iter - 1, orthQ (Blas.matmul (aRem, qZ))) end
                val qi0 = pwr (powerIter, orthQ y0)
                (* Two-pass reorthogonalization against existing Q basis *)
                val qi =
                  case qAccOpt of
                    NONE => qi0
                  | SOME qPrev =>
                      let
                        val qPrevT = I.permute (qPrev, [1, 0])
                        val p1 = Tensor.sub (qi0, Blas.matmul (qPrev, Blas.matmul (qPrevT, qi0)))
                        val p2 = Tensor.sub (p1, Blas.matmul (qPrev, Blas.matmul (qPrevT, p1)))
                      in orthQ p2 end
                val bi = Blas.matmul (I.permute (qi, [1, 0]), aRem)
                val aRemNext = Tensor.sub (aRem, Blas.matmul (qi, bi))
                val resNext = Blas.geNorm Blas.MatNormFro aRemNext
                val qAccNext = case qAccOpt of NONE => SOME qi | SOME qp => SOME (Tensor.concat {axis = 1} [qp, qi])
                val bAccNext = case bAccOpt of NONE => SOME bi | SOME bp => SOME (Tensor.concat {axis = 0} [bp, bi])
              in
                loop (aRemNext, qAccNext, bAccNext, curRank + blk, resNext, g1)
              end
        in
          loop (a, NONE, NONE, 0, normA, g0)
        end
    end

  (* ---- Stabilized SPSD Nystrom Low-Rank Approximation (Tropp et al. 2017) ---- *)

  fun nystrom {rank : int, oversample : int} (a : Tensor.f64) (g0 : Random.gen)
    : {u : Tensor.f64, values : Tensor.f64} * Random.gen =
    let
      val (m, n) = checkFinite2D ("nystrom", a)
      val () =
        if m <> n then TensorError.fail (TensorError.ShapeMismatch, "nystrom: matrix must be square")
        else if n = 0 then TensorError.fail (TensorError.InvalidShape, "nystrom: matrix must be non-empty")
        else if rank <= 0 orelse oversample < 0 then
          TensorError.fail (TensorError.InvalidShape, "nystrom: rank must be > 0 and oversample >= 0")
        else ()
      val k = Int.min (rank, n)
      val l = Int.min (n, rank + oversample)
      val () = checkAllocLimit ("nystrom", n, l)
      val (omRaw, g1) = gaussianMatrix (n, l, g0)
      val omega = #q (Lapack.qr {mode = Lapack.QrReduced} omRaw)
      val y = Blas.matmul (a, omega) (* n x l *)
      val yNorm = Blas.geNorm Blas.MatNormFro y
    in
      if Real.== (yNorm, 0.0) then
        ({u = Tensor.contiguous (I.slice (omega, [I.All, I.Range {start = SOME 0, stop = SOME k, step = SOME 1}])),
          values = Tensor.zeros TensorDtype.f64 [k]}, g1)
      else
        let
          val nu = FloatConst.machineEps * yNorm
          val yNu = Tensor.add (y, Tensor.mul (Tensor.scalar TensorDtype.f64 nu, omega))
          val bRaw = Blas.matmul (I.permute (omega, [1, 0]), yNu)
          val bSym = Tensor.mul (Tensor.scalar TensorDtype.f64 0.5, Tensor.add (bRaw, I.permute (bRaw, [1, 0])))
          (* Compute Z = Y_nu * B^{-1/2} via Cholesky with eigh fallback for semidefinite B *)
          val zMat =
            let
              val cFac = Lapack.cholesky {uplo = Lapack.Lower} bSym
            in
              Blas.trsm {side = Blas.Right, uplo = Blas.Lower, trans = Blas.Trans, diag = Blas.NonUnit, alpha = 1.0} (cFac, yNu)
            end
            handle TensorError.Error _ =>
              let
                val {values = dVals, vectors = vMat} = Lapack.eigh {uplo = Lapack.Lower} bSym
                val dMax = Real.max (nu, Tensor.get (dVals, [l - 1]))
                val cut = FloatConst.machineEps * dMax
                val invSqrtD = Tensor.tabulate TensorDtype.f64 ([l, 1], fn [i, _] =>
                  let val di = Tensor.get (dVals, [i])
                  in if di > cut then 1.0 / Math.sqrt di else 0.0 end | _ => 0.0)
                val bInvHalf = Blas.matmul (vMat, Tensor.mul (invSqrtD, I.permute (vMat, [1, 0])))
              in
                Blas.matmul (yNu, bInvHalf)
              end
          val {u = uFull, s = sigFull, ...} = Lapack.svd {mode = Lapack.SvdReduced, algo = Lapack.SvdBidiagQr} zMat
          val lamArr = RealArray.tabulate (k, fn i =>
            let val si = Tensor.get (sigFull, [i])
            in Real.max (0.0, si * si - nu) end)
          val rK = I.Range {start = SOME 0, stop = SOME k, step = SOME 1}
        in
          ({u = Tensor.contiguous (I.slice (uFull, [I.All, rK])),
            values = I.fromRealVector ([k], RealArray.vector lamArr)}, g1)
        end
    end
end
