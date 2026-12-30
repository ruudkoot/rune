(* Semidefinite programming (SDP) and bilinear matrix inequality (BMI-SDP)
   solvers: primal-dual symmetric-cone Mehrotra IPM (HKM & Nesterov-Todd) over
   `Lapack`, dual-form LMI solver, and PENNON-style generalized augmented
   Lagrangian solver (Stingl-Kocvara) for BMI-SDP.

   Implements: OPT_SDP *)
structure OptSdp :> OPT_SDP =
struct
  structure E = OptError
  structure L = OptLimits
  structure C = OptCommon

  datatype status = datatype OptLp.status
  datatype sense = datatype OptLp.sense

  datatype direction =
      Hkm
    | NesterovTodd

  datatype block_spec =
      PsdBlock of int
    | DiagBlock of int

  type problem = {
    blockStruct : block_spec list,
    b : RealVector.vector,
    cBlocks : Tensor.f64 list,
    aBlocks : (int * int * Tensor.f64) list
  }

  type lmi_con = {
    dim : int,
    f0 : Tensor.f64,
    fi : (int * Tensor.f64) list
  }

  type bmi_con = {
    dim : int,
    f0 : Tensor.f64,
    fi : (int * Tensor.f64) list,
    bij : (int * int * Tensor.f64) list
  }

  type lmi_problem = {
    sense : sense,
    c : RealVector.vector,
    objOffset : real,
    lmis : lmi_con list,
    a : SparseMat.f64 option,
    rowLower : RealVector.vector option,
    rowUpper : RealVector.vector option,
    colLower : RealVector.vector,
    colUpper : RealVector.vector
  }

  type bmi_problem = {
    sense : sense,
    h : SparseMat.f64 option,
    c : RealVector.vector,
    objOffset : real,
    bmis : bmi_con list,
    a : SparseMat.f64 option,
    rowLower : RealVector.vector option,
    rowUpper : RealVector.vector option,
    colLower : RealVector.vector,
    colUpper : RealVector.vector,
    x0 : RealVector.vector option
  }

  type options = {
    direction : direction,
    tolFeas : real,
    tolGap : real,
    maxIter : int,
    initPenalty : real,
    limits : OptLimits.t
  }

  type solution = {
    status : status,
    primalObj : real,
    dualObj : real,
    xBlocks : Tensor.f64 list,
    y : RealVector.vector,
    zBlocks : Tensor.f64 list,
    primalRes : real,
    dualRes : real,
    dualityGap : real,
    minEigX : real,
    minEigZ : real,
    iterations : int
  }

  type bmi_solution = {
    status : status,
    objVal : real,
    x : RealVector.vector,
    matrixSlacks : Tensor.f64 list,
    matrixDuals : Tensor.f64 list,
    minEig : real,
    primalRes : real,
    dualRes : real,
    dualityGap : real,
    iterations : int
  }

  val defaultOptions : options = {
    direction = NesterovTodd,
    tolFeas = 1.0e~7,
    tolGap = 1.0e~7,
    maxIter = 100,
    initPenalty = 1.0,
    limits = L.default
  }

  fun validateOptions (opts : options) : unit =
    let
      val () = L.validate (#limits opts)
    in
      if not (Real.isFinite (#tolFeas opts)) orelse #tolFeas opts <= 0.0 then
        E.fail (E.InvalidConfig, "tolFeas must be finite and positive")
      else if not (Real.isFinite (#tolGap opts)) orelse #tolGap opts <= 0.0 then
        E.fail (E.InvalidConfig, "tolGap must be finite and positive")
      else if #maxIter opts <= 0 then
        E.fail (E.InvalidConfig, "maxIter must be positive")
      else if not (Real.isFinite (#initPenalty opts)) orelse #initPenalty opts <= 0.0 then
        E.fail (E.InvalidConfig, "initPenalty must be finite and positive")
      else ()
    end

  (* ---- Dense symmetric matrix helpers on flat [d*d] RealVector ---- *)

  fun symFlat (d : int, v : RealVector.vector) : RealVector.vector =
    let
      val out = RealArray.array (d * d, 0.0)
      fun loopI i =
        if i >= d then ()
        else
          let
            fun loopJ j =
              if j >= d then ()
              else
                let val avg = 0.5 * (RealVector.sub (v, i * d + j) + RealVector.sub (v, j * d + i))
                in
                  RealArray.update (out, i * d + j, avg);
                  RealArray.update (out, j * d + i, avg);
                  loopJ (j + 1)
                end
          in loopJ i; loopI (i + 1) end
    in
      loopI 0;
      RealArray.vector out
    end

  fun eyeFlat (d : int, alpha : real) : RealVector.vector =
    RealVector.tabulate (d * d, fn idx => if idx div d = idx mod d then alpha else 0.0)

  fun addFlat (a : RealVector.vector, b : RealVector.vector) : RealVector.vector =
    RealVector.tabulate (RealVector.length a, fn i => RealVector.sub (a, i) + RealVector.sub (b, i))

  fun subFlat (a : RealVector.vector, b : RealVector.vector) : RealVector.vector =
    RealVector.tabulate (RealVector.length a, fn i => RealVector.sub (a, i) - RealVector.sub (b, i))

  fun scaleFlat (alpha : real, a : RealVector.vector) : RealVector.vector =
    RealVector.map (fn v => alpha * v) a

  fun transposeFlat (d : int, a : RealVector.vector) : RealVector.vector =
    RealVector.tabulate (d * d, fn idx =>
      let val r = idx div d
          val c = idx mod d
      in RealVector.sub (a, c * d + r) end)

  (* Solve L * X = B for lower triangular L (d x d) and RHS B (d x d) *)
  fun solveLowerMat (d : int, lFlat : RealVector.vector, bFlat : RealVector.vector) : RealVector.vector =
    let
      val lT = Tensor.fromRealVector ([d, d], lFlat)
      val bT = Tensor.fromRealVector ([d, d], bFlat)
      val xT = Lapack.solveTriangular {uplo = Lapack.Lower, trans = Blas.NoTrans, unitDiag = false} (lT, bT)
    in
      Tensor.toRealVector xT
    end

  fun cholLower (d : int, aFlat : RealVector.vector) : RealVector.vector option =
    let
      val aT = Tensor.fromRealVector ([d, d], symFlat (d, aFlat))
      val lT = Lapack.cholesky {uplo = Lapack.Lower} aT
      val lV = Tensor.toRealVector lT
      fun ok i =
        if i >= d then true
        else
          let val diag = RealVector.sub (lV, i * d + i)
          in Real.isFinite diag andalso diag > 1.0e~15 andalso ok (i + 1) end
    in
      if ok 0 then SOME lV else NONE
    end
    handle _ => NONE

  fun cholInv (d : int, lFlat : RealVector.vector) : RealVector.vector =
    let
      val lT = Tensor.fromRealVector ([d, d], lFlat)
      val invT = Lapack.choleskyInv {uplo = Lapack.Lower} lT
    in
      symFlat (d, Tensor.toRealVector invT)
    end

  fun minEigSym (d : int, aFlat : RealVector.vector) : real =
    if d = 0 then 0.0
    else
      let
        val ev = Tensor.toRealVector (Lapack.eigvalsh {uplo = Lapack.Lower}
                   (Tensor.fromRealVector ([d, d], symFlat (d, aFlat))))
      in RealVector.sub (ev, 0) end

  (* Exact maximum PSD step alpha in [0, 1] for X + alpha * dX >= 0 given L = chol(X) *)
  fun psdMaxStep (d : int, lFlat : RealVector.vector, dxFlat : RealVector.vector) : real =
    let
      (* Form S = L^{-1} dX L^{-T} = (L^{-1} (L^{-1} dX)^T)^T *)
      val t1 = solveLowerMat (d, lFlat, symFlat (d, dxFlat))
      val t2 = solveLowerMat (d, lFlat, transposeFlat (d, t1))
      val sSym = symFlat (d, t2)
      val lamMin = minEigSym (d, sSym)
    in
      if lamMin < ~1.0e~20 then Real.min (1.0, (~1.0) / lamMin)
      else 1.0
    end
    handle _ => 0.0

  (* ================================================================
     1. Primal-Dual Symmetric-Cone SDP IPM (HKM & Nesterov-Todd)
     ================================================================ *)

  (* Normalized block value: either dense [d*d] symmetric or diag [d] vector *)
  datatype blk_val =
      BVPsd of int * RealVector.vector
    | BVDiag of int * RealVector.vector

  fun bvDim (BVPsd (d, _)) = d
    | bvDim (BVDiag (d, _)) = d

  fun bvInner (BVPsd (_, a), BVPsd (_, b)) = C.dot (a, b)
    | bvInner (BVDiag (_, a), BVDiag (_, b)) = C.dot (a, b)
    | bvInner _ = E.fail (E.ShapeMismatch, "block type mismatch")

  fun bvNormFroSq (BVPsd (_, a)) = C.dot (a, a)
    | bvNormFroSq (BVDiag (_, a)) = C.dot (a, a)

  fun bvMinEig (BVPsd (d, a)) = minEigSym (d, a)
    | bvMinEig (BVDiag (d, a)) =
        let
          fun go (i, mn) = if i >= d then mn else go (i + 1, Real.min (mn, RealVector.sub (a, i)))
        in if d = 0 then 0.0 else go (1, RealVector.sub (a, 0)) end

  fun bvToTensor (BVPsd (d, a)) = Tensor.fromRealVector ([d, d], a)
    | bvToTensor (BVDiag (d, a)) = Tensor.fromRealVector ([d], a)

  fun bvAdd (BVPsd (d, a), BVPsd (_, b)) = BVPsd (d, addFlat (a, b))
    | bvAdd (BVDiag (d, a), BVDiag (_, b)) = BVDiag (d, addFlat (a, b))
    | bvAdd _ = E.fail (E.ShapeMismatch, "block type mismatch")

  fun bvSub (BVPsd (d, a), BVPsd (_, b)) = BVPsd (d, subFlat (a, b))
    | bvSub (BVDiag (d, a), BVDiag (_, b)) = BVDiag (d, subFlat (a, b))
    | bvSub _ = E.fail (E.ShapeMismatch, "block type mismatch")

  fun bvAxpy (alpha : real, BVPsd (d, a), BVPsd (_, b)) =
        BVPsd (d, RealVector.tabulate (d * d, fn i => RealVector.sub (a, i) + alpha * RealVector.sub (b, i)))
    | bvAxpy (alpha, BVDiag (d, a), BVDiag (_, b)) =
        BVDiag (d, RealVector.tabulate (d, fn i => RealVector.sub (a, i) + alpha * RealVector.sub (b, i)))
    | bvAxpy _ = E.fail (E.ShapeMismatch, "block type mismatch")

  fun bvZero (PsdBlock d) = BVPsd (d, C.zerosVec (d * d))
    | bvZero (DiagBlock d) = BVDiag (d, C.zerosVec d)

  fun bvEye (PsdBlock d, alpha) = BVPsd (d, eyeFlat (d, alpha))
    | bvEye (DiagBlock d, alpha) = BVDiag (d, RealVector.tabulate (d, fn _ => alpha))

  fun checkBlockTensor (lim : L.t, label : string, spec : block_spec, t : Tensor.f64) : blk_val =
    case spec of
      PsdBlock d =>
        if d <= 0 then E.fail (E.InvalidModel, label ^ " PsdBlock dimension must be >= 1")
        else if d > #maxSdpDim lim then E.fail (E.LimitExceeded, label ^ " dimension exceeds maxSdpDim")
        else
          (case Tensor.shape t of
             [r, c] =>
               if r <> d orelse c <> d then
                 E.fail (E.ShapeMismatch, label ^ " shape does not match PsdBlock " ^ Int.toString d)
               else (C.checkFiniteTensor (label, t); BVPsd (d, symFlat (d, Tensor.toRealVector t)))
           | _ => E.fail (E.ShapeMismatch, label ^ " must be 2-D tensor"))
    | DiagBlock d =>
        if d <= 0 then E.fail (E.InvalidModel, label ^ " DiagBlock dimension must be >= 1")
        else if d > #maxVars lim then E.fail (E.LimitExceeded, label ^ " dimension exceeds maxVars")
        else
          (case Tensor.shape t of
             [n] =>
               if n <> d then E.fail (E.ShapeMismatch, label ^ " length does not match DiagBlock " ^ Int.toString d)
               else (C.checkFiniteTensor (label, t); BVDiag (d, Tensor.toRealVector t))
           | [r, c] =>
               if r = d andalso c = d then
                 (C.checkFiniteTensor (label, t);
                  let val v = Tensor.toRealVector t
                  in BVDiag (d, RealVector.tabulate (d, fn i => RealVector.sub (v, i * d + i))) end)
               else E.fail (E.ShapeMismatch, label ^ " shape does not match DiagBlock " ^ Int.toString d)
           | _ => E.fail (E.ShapeMismatch, label ^ " must be 1-D or diagonal 2-D tensor"))

  datatype block_scale =
      ScDiag of {d : int, x : RealVector.vector, z : RealVector.vector}
    | ScHkm of {d : int, x : RealVector.vector, lx : RealVector.vector,
                z : RealVector.vector, lz : RealVector.vector, zInv : RealVector.vector}
    | ScNt of {d : int, x : RealVector.vector, lx : RealVector.vector,
               z : RealVector.vector, lz : RealVector.vector,
               g : RealVector.vector, gInv : RealVector.vector,
               w : RealVector.vector, lamSqrt : RealVector.vector,
               zInv : RealVector.vector}

  fun solve (opts : options) (prob : problem) : solution =
    let
      val () = validateOptions opts
      val lim = #limits opts
      val specs = Vector.fromList (#blockStruct prob)
      val nBlocks = Vector.length specs
      val m = RealVector.length (#b prob)
      val () =
        if m > #maxCons lim then E.fail (E.LimitExceeded, "SDP constraint count exceeds maxCons")
        else if List.length (#cBlocks prob) <> nBlocks then
          E.fail (E.ShapeMismatch, "cBlocks length must match blockStruct length")
        else C.checkFiniteVec ("b", #b prob)

      val cArr = Vector.tabulate (nBlocks, fn k =>
        checkBlockTensor (lim, "C[" ^ Int.toString k ^ "]", Vector.sub (specs, k), List.nth (#cBlocks prob, k)))

      (* Group constraint blocks by (constraint i) and by (block k) *)
      val aByCon = Array.array (m, [] : (int * blk_val) list)
      val () = List.app (fn (ci, bk, t) =>
        if ci < 0 orelse ci >= m orelse bk < 0 orelse bk >= nBlocks then
          E.fail (E.ShapeMismatch, "aBlocks index out of bounds")
        else
          let
            val bv = checkBlockTensor (lim, "A[" ^ Int.toString ci ^ "," ^ Int.toString bk ^ "]",
                                       Vector.sub (specs, bk), t)
            (* Sum duplicate (ci, bk) entries cleanly *)
            fun merge [] = [(bk, bv)]
              | merge ((b0, v0) :: rest) =
                  if b0 = bk then (b0, bvAdd (v0, bv)) :: rest
                  else (b0, v0) :: merge rest
          in
            Array.update (aByCon, ci, merge (Array.sub (aByCon, ci)))
          end) (#aBlocks prob)

      (* Also index per constraint as vector of blk_val option per block for fast Schur lookup *)
      val aLookup = Vector.tabulate (m, fn i =>
        let
          val arr = Array.array (nBlocks, NONE : blk_val option)
          val () = List.app (fn (bk, bv) => Array.update (arr, bk, SOME bv)) (Array.sub (aByCon, i))
        in Array.vector arr end)

      val totalOrder = Vector.foldl (fn (sp, acc) =>
        case sp of PsdBlock d => acc + d | DiagBlock d => acc + d) 0 specs
      val normB = 1.0 + C.norm2 (#b prob)
      val normC = 1.0 + Math.sqrt (Vector.foldl (fn (cb, acc) => acc + bvNormFroSq cb) 0.0 cArr)

      (* Initial strict interior point *)
      val initScale = Real.max (10.0, Real.max (C.normInf (#b prob), normC))
      val xRef = ref (Vector.tabulate (nBlocks, fn k => bvEye (Vector.sub (specs, k), initScale)))
      val zRef = ref (Vector.tabulate (nBlocks, fn k => bvEye (Vector.sub (specs, k), initScale)))
      val yRef = ref (C.zerosVec m)

      val maxIters = Int.min (#maxIter opts, #maxIter lim)
      val tolFeas = #tolFeas opts
      val tolGap = #tolGap opts
      val dirKind = #direction opts

      fun computeScales (xs : blk_val vector, zs : blk_val vector) : block_scale vector option =
        let
          fun makeOne k =
            case (Vector.sub (xs, k), Vector.sub (zs, k)) of
              (BVDiag (d, xv), BVDiag (_, zv)) => SOME (ScDiag {d = d, x = xv, z = zv})
            | (BVPsd (d, xv), BVPsd (_, zv)) =>
                (case (cholLower (d, xv), cholLower (d, zv)) of
                   (SOME lx, SOME lz) =>
                     let val zInv = cholInv (d, lz)
                     in
                       case dirKind of
                         Hkm => SOME (ScHkm {d = d, x = xv, lx = lx, z = zv, lz = lz, zInv = zInv})
                       | NesterovTodd =>
                           let
                             (* S = L_X^T Z L_X = Q Lambda Q^T *)
                             val lxT = transposeFlat (d, lx)
                             val sMat = symFlat (d, C.denseMatMul (d, d, d, lxT, C.denseMatMul (d, d, d, zv, lx)))
                             val {values, vectors} = Lapack.eigh {uplo = Lapack.Lower} (Tensor.fromRealVector ([d, d], sMat))
                             val evals = Tensor.toRealVector values
                             val qFlat = Tensor.toRealVector vectors
                             val lamSqrt = RealVector.tabulate (d, fn i => Math.sqrt (Real.max (1.0e~24, RealVector.sub (evals, i))))
                             val lamM14 = RealVector.tabulate (d, fn i => 1.0 / Math.sqrt (RealVector.sub (lamSqrt, i)))
                             val lamP14 = RealVector.tabulate (d, fn i => Math.sqrt (RealVector.sub (lamSqrt, i)))
                             (* G = L_X * Q * diag(lam^{-1/4}) *)
                             val lxq = C.denseMatMul (d, d, d, lx, qFlat)
                             val gFlat = RealVector.tabulate (d * d, fn idx =>
                               RealVector.sub (lxq, idx) * RealVector.sub (lamM14, idx mod d))
                             (* G^{-1} = diag(lam^{+1/4}) * Q^T * L_X^{-1} *)
                             val qT = transposeFlat (d, qFlat)
                             val lxInv = solveLowerMat (d, lx, eyeFlat (d, 1.0))
                             val qTlxInv = C.denseMatMul (d, d, d, qT, lxInv)
                             val gInvFlat = RealVector.tabulate (d * d, fn idx =>
                               RealVector.sub (lamP14, idx div d) * RealVector.sub (qTlxInv, idx))
                             val wFlat = symFlat (d, C.denseMatMul (d, d, d, gFlat, transposeFlat (d, gFlat)))
                           in
                             SOME (ScNt {d = d, x = xv, lx = lx, z = zv, lz = lz,
                                         g = gFlat, gInv = gInvFlat, w = wFlat,
                                         lamSqrt = lamSqrt, zInv = zInv})
                           end
                     end
                 | _ => NONE)
            | _ => NONE
          fun loop (k, acc) =
            if k >= nBlocks then SOME (Vector.fromList (List.rev acc))
            else
              case makeOne k of
                NONE => NONE
              | SOME sc => loop (k + 1, sc :: acc)
        in
          loop (0, [])
        end

      (* Apply scaling operator S(M) = W M W (for NT) or X M Z^{-1} (for HKM) to block k *)
      fun applyScaleOp (sc : block_scale, mat : blk_val) : blk_val =
        case (sc, mat) of
          (ScDiag {d, x, z}, BVDiag (_, v)) =>
            BVDiag (d, RealVector.tabulate (d, fn i =>
              RealVector.sub (v, i) * RealVector.sub (x, i) / Real.max (1.0e~30, RealVector.sub (z, i))))
        | (ScHkm {d, x, zInv, ...}, BVPsd (_, v)) =>
            BVPsd (d, symFlat (d, C.denseMatMul (d, d, d, C.denseMatMul (d, d, d, x, v), zInv)))
        | (ScNt {d, w, ...}, BVPsd (_, v)) =>
            BVPsd (d, symFlat (d, C.denseMatMul (d, d, d, C.denseMatMul (d, d, d, w, v), w)))
        | _ => E.fail (E.ShapeMismatch, "block scale mismatch")

      (* Assemble symmetric Schur complement M[i, j] = sum_k <A_{i,k}, S_k(A_{j,k})> *)
      fun buildSchur (scales : block_scale vector) : RealVector.vector =
        let
          val mArr = RealArray.array (m * m, 0.0)
          (* Precompute S_k(A_{j,k}) for each constraint j and block k *)
          val sA = Vector.tabulate (m, fn j =>
            List.map (fn (bk, ajk) => (bk, applyScaleOp (Vector.sub (scales, bk), ajk)))
              (Array.sub (aByCon, j)))
          fun loopI i =
            if i >= m then ()
            else
              let
                val rowI = Vector.sub (aLookup, i)
                fun loopJ j =
                  if j >= m then ()
                  else
                    let
                      val sum = List.foldl (fn ((bk, saj), acc) =>
                        case Vector.sub (rowI, bk) of
                          SOME aik => acc + bvInner (aik, saj)
                        | NONE => acc) 0.0 (Vector.sub (sA, j))
                    in
                      RealArray.update (mArr, i * m + j, sum);
                      RealArray.update (mArr, j * m + i, sum);
                      loopJ (j + 1)
                    end
              in loopJ i; loopI (i + 1) end
        in
          loopI 0;
          RealArray.vector mArr
        end

      (* Factor symmetric positive definite M with gentle Tikhonov fallback *)
      fun factorSchur (mFlat : RealVector.vector) : (RealVector.vector -> RealVector.vector) option =
        let
          fun tryShift (shift : real, tries : int) =
            let
              val mat = if Real.== (shift, 0.0) then mFlat else C.addDiag (m, mFlat, shift)
            in
              case cholLower (m, mat) of
                SOME lF =>
                  let val lT = Tensor.fromRealVector ([m, m], lF)
                  in
                    SOME (fn rhs =>
                      Tensor.toRealVector (Lapack.choleskySolve {uplo = Lapack.Lower} (lT, Tensor.fromRealVector ([m, 1], rhs))))
                  end
              | NONE =>
                  if tries <= 0 then NONE
                  else tryShift (if Real.== (shift, 0.0) then 1.0e~10 else shift * 100.0, tries - 1)
            end
        in
          if m = 0 then SOME (fn _ => C.zerosVec 0) else tryShift (0.0, 5)
        end

      fun maxStepAll (scales : block_scale vector, dx : blk_val vector, dz : blk_val vector) : real * real =
        let
          fun loop (k, aP, aD) =
            if k >= nBlocks then (aP, aD)
            else
              let
                val (p1, d1) =
                  case (Vector.sub (scales, k), Vector.sub (dx, k), Vector.sub (dz, k)) of
                    (ScDiag {d, x, z}, BVDiag (_, dxv), BVDiag (_, dzv)) =>
                      let
                        fun go (i, ap, ad) =
                          if i >= d then (ap, ad)
                          else
                            let
                              val dxi = RealVector.sub (dxv, i)
                              val dzi = RealVector.sub (dzv, i)
                              val ap' = if dxi < ~1.0e~20 then Real.min (ap, ~(RealVector.sub (x, i)) / dxi) else ap
                              val ad' = if dzi < ~1.0e~20 then Real.min (ad, ~(RealVector.sub (z, i)) / dzi) else ad
                            in go (i + 1, ap', ad') end
                      in go (0, 1.0, 1.0) end
                  | (ScHkm {d, lx, lz, ...}, BVPsd (_, dxv), BVPsd (_, dzv)) =>
                      (psdMaxStep (d, lx, dxv), psdMaxStep (d, lz, dzv))
                  | (ScNt {d, lx, lz, ...}, BVPsd (_, dxv), BVPsd (_, dzv)) =>
                      (psdMaxStep (d, lx, dxv), psdMaxStep (d, lz, dzv))
                  | _ => (0.0, 0.0)
              in loop (k + 1, Real.min (aP, p1), Real.min (aD, d1)) end
        in
          loop (0, 1.0, 1.0)
        end

      fun buildCorrectorR (scales : block_scale vector, sigmaMu : real,
                           dxAff : blk_val vector, dzAff : blk_val vector) : blk_val vector =
        Vector.tabulate (nBlocks, fn k =>
          case (Vector.sub (scales, k), Vector.sub (dxAff, k), Vector.sub (dzAff, k)) of
            (ScDiag {d, x, z}, BVDiag (_, dxa), BVDiag (_, dza)) =>
              BVDiag (d, RealVector.tabulate (d, fn i =>
                (sigmaMu - RealVector.sub (x, i) * RealVector.sub (z, i)
                 - RealVector.sub (dxa, i) * RealVector.sub (dza, i))
                / Real.max (1.0e~30, RealVector.sub (z, i))))
          | (ScHkm {d, x, zInv, ...}, BVPsd (_, dxa), BVPsd (_, dza)) =>
              let
                val prod = C.denseMatMul (d, d, d, C.denseMatMul (d, d, d, dxa, dza), zInv)
                val r = RealVector.tabulate (d * d, fn i =>
                  sigmaMu * RealVector.sub (zInv, i) - RealVector.sub (x, i) - RealVector.sub (prod, i))
              in BVPsd (d, symFlat (d, r)) end
          | (ScNt {d, g, gInv, lamSqrt, ...}, BVPsd (_, dxa), BVPsd (_, dza)) =>
              (* Exact Todd-Toh-Tutuncu NT Mehrotra corrector in G-scaled diagonal basis *)
              let
                val gInvT = transposeFlat (d, gInv)
                val gT = transposeFlat (d, g)
                val dxs = symFlat (d, C.denseMatMul (d, d, d, C.denseMatMul (d, d, d, gInv, dxa), gInvT))
                val dzs = symFlat (d, C.denseMatMul (d, d, d, C.denseMatMul (d, d, d, gT, dza), g))
                val corrProd = symFlat (d, C.denseMatMul (d, d, d, dxs, dzs))
                val yMat = RealVector.tabulate (d * d, fn idx =>
                  let
                    val p = idx div d
                    val q = idx mod d
                    val vp = RealVector.sub (lamSqrt, p)
                    val vq = RealVector.sub (lamSqrt, q)
                    val diagTerm = if p = q then sigmaMu - vp * vp else 0.0
                    val rhs = 2.0 * (diagTerm - RealVector.sub (corrProd, idx))
                  in rhs / Real.max (1.0e~30, vp + vq) end)
                val rNt = symFlat (d, C.denseMatMul (d, d, d, C.denseMatMul (d, d, d, g, yMat), gT))
              in BVPsd (d, rNt) end
          | _ => E.fail (E.ShapeMismatch, "block scale mismatch"))

      fun ipmLoop (iter : int) : status * int * real * real * real =
        let
          val xs = !xRef
          val zs = !zRef
          val y = !yRef

          (* Primal residual rp[i] = b[i] - sum_k <A_{i,k}, X_k> *)
          val rp = RealVector.tabulate (m, fn i =>
            let
              val ax = List.foldl (fn ((bk, aik), acc) => acc + bvInner (aik, Vector.sub (xs, bk))) 0.0 (Array.sub (aByCon, i))
            in RealVector.sub (#b prob, i) - ax end)

          (* Dual residual Rd_k = C_k - Z_k - sum_i y_i A_{i,k} *)
          val rdArr = Array.tabulate (nBlocks, fn k => bvSub (Vector.sub (cArr, k), Vector.sub (zs, k)))
          val () =
            let
              fun rowLoop i =
                if i >= m then ()
                else
                  let val yi = RealVector.sub (y, i)
                  in
                    if Real.!= (yi, 0.0) then
                      List.app (fn (bk, aik) =>
                        Array.update (rdArr, bk, bvAxpy (~yi, Array.sub (rdArr, bk), aik)))
                        (Array.sub (aByCon, i))
                    else ();
                    rowLoop (i + 1)
                  end
            in rowLoop 0 end
          val rdVec = Array.vector rdArr

          val pRes = C.norm2 rp / normB
          val dRes = Math.sqrt (Vector.foldl (fn (rb, acc) => acc + bvNormFroSq rb) 0.0 rdVec) / normC
          val pObj =
            let fun go (k, acc) = if k >= nBlocks then acc else go (k + 1, acc + bvInner (Vector.sub (cArr, k), Vector.sub (xs, k)))
            in go (0, 0.0) end
          val dObj = C.dot (#b prob, y)
          val xz =
            let fun go (k, acc) = if k >= nBlocks then acc else go (k + 1, acc + bvInner (Vector.sub (xs, k), Vector.sub (zs, k)))
            in go (0, 0.0) end
          val relGap = Real.max (Real.abs (pObj - dObj), Real.abs xz) / (1.0 + Real.max (Real.abs pObj, Real.abs dObj))
          val mu = if totalOrder > 0 then xz / Real.fromInt totalOrder else 0.0
        in
          if pRes <= tolFeas andalso dRes <= tolFeas andalso relGap <= tolGap then
            (Optimal, iter, pRes, dRes, relGap)
          else if iter >= maxIters then
            if pRes <= 100.0 * tolFeas andalso dRes <= 100.0 * tolFeas andalso relGap <= 100.0 * tolGap then
              (Suboptimal, iter, pRes, dRes, relGap)
            else (MaxIter, iter, pRes, dRes, relGap)
          else if not (Real.isFinite pObj) orelse not (Real.isFinite dObj) orelse Real.abs pObj > 1.0e16 then
            (InfeasibleOrUnbounded, iter, pRes, dRes, relGap)
          else
            case computeScales (xs, zs) of
              NONE => (Stalled, iter, pRes, dRes, relGap)
            | SOME scales =>
                let
                  val mSchur = buildSchur scales
                in
                  case factorSchur mSchur of
                    NONE => (Stalled, iter, pRes, dRes, relGap)
                  | SOME solveM =>
                      let
                        (* Precompute S_k(Rd_k) *)
                        val sRd = Vector.tabulate (nBlocks, fn k =>
                          applyScaleOp (Vector.sub (scales, k), Vector.sub (rdVec, k)))

                        fun recoverDxDz (rVec : blk_val vector, dy : RealVector.vector) : blk_val vector * blk_val vector =
                          let
                            val dzArr = Array.tabulate (nBlocks, fn k => Vector.sub (rdVec, k))
                            val () =
                              let
                                fun loop i =
                                  if i >= m then ()
                                  else
                                    let val dyi = RealVector.sub (dy, i)
                                    in
                                      if Real.!= (dyi, 0.0) then
                                        List.app (fn (bk, aik) =>
                                          Array.update (dzArr, bk, bvAxpy (~dyi, Array.sub (dzArr, bk), aik)))
                                          (Array.sub (aByCon, i))
                                      else ();
                                      loop (i + 1)
                                    end
                              in loop 0 end
                            val dz = Array.vector dzArr
                            val dx = Vector.tabulate (nBlocks, fn k =>
                              bvSub (Vector.sub (rVec, k),
                                     applyScaleOp (Vector.sub (scales, k), Vector.sub (dz, k))))
                          in
                            (dx, dz)
                          end

                        (* 1. Predictor (affine-scaling): R_aff = -X *)
                        val rAff = Vector.tabulate (nBlocks, fn k =>
                          case Vector.sub (xs, k) of
                            BVPsd (d, v) => BVPsd (d, RealVector.map (fn t => ~t) v)
                          | BVDiag (d, v) => BVDiag (d, RealVector.map (fn t => ~t) v))
                        val rhsAff = RealVector.tabulate (m, fn i =>
                          let
                            val term = List.foldl (fn ((bk, aik), acc) =>
                              acc + bvInner (aik, bvSub (Vector.sub (sRd, bk), Vector.sub (rAff, bk))))
                              0.0 (Array.sub (aByCon, i))
                          in RealVector.sub (rp, i) + term end)
                        val dyAff = solveM rhsAff
                        val (dxAff, dzAff) = recoverDxDz (rAff, dyAff)
                        val (aPAff, aDAff) = maxStepAll (scales, dxAff, dzAff)
                        val muAff =
                          let
                            fun go (k, acc) =
                              if k >= nBlocks then
                                if totalOrder > 0 then acc / Real.fromInt totalOrder else 0.0
                              else
                                let
                                  val xNew = bvAxpy (aPAff, Vector.sub (xs, k), Vector.sub (dxAff, k))
                                  val zNew = bvAxpy (aDAff, Vector.sub (zs, k), Vector.sub (dzAff, k))
                                in go (k + 1, acc + Real.max (0.0, bvInner (xNew, zNew))) end
                          in go (0, 0.0) end
                        val sigma =
                          if mu > 1.0e~30 then
                            let val e = if Real.min (aPAff, aDAff) > 0.5 then 3.0 else 2.0
                                val ratio = C.clamp (0.0, 1.0, muAff / mu)
                            in C.clamp (1.0e~4, 0.85, Math.pow (ratio, e)) end
                          else 0.1

                        (* 2. Mehrotra Corrector *)
                        val rCor = buildCorrectorR (scales, sigma * mu, dxAff, dzAff)
                        val rhsCor = RealVector.tabulate (m, fn i =>
                          let
                            val term = List.foldl (fn ((bk, aik), acc) =>
                              acc + bvInner (aik, bvSub (Vector.sub (sRd, bk), Vector.sub (rCor, bk))))
                              0.0 (Array.sub (aByCon, i))
                          in RealVector.sub (rp, i) + term end)
                        val dy = solveM rhsCor
                        val (dx, dz) = recoverDxDz (rCor, dy)
                        val (aPMax, aDMax) = maxStepAll (scales, dx, dz)
                        val aP = Real.min (1.0, 0.98 * aPMax)
                        val aD = Real.min (1.0, 0.98 * aDMax)
                      in
                        if aP < 1.0e~10 andalso aD < 1.0e~10 then
                          (if pRes <= 1.0e~5 andalso dRes <= 1.0e~5 andalso relGap <= 1.0e~5 then Suboptimal else Stalled,
                           iter, pRes, dRes, relGap)
                        else
                          (xRef := Vector.tabulate (nBlocks, fn k => bvAxpy (aP, Vector.sub (xs, k), Vector.sub (dx, k)));
                           zRef := Vector.tabulate (nBlocks, fn k => bvAxpy (aD, Vector.sub (zs, k), Vector.sub (dz, k)));
                           yRef := RealVector.tabulate (m, fn i => RealVector.sub (y, i) + aD * RealVector.sub (dy, i));
                           ipmLoop (iter + 1))
                      end
                end
        end

      val (st, iters, pRes, dRes, gap) = ipmLoop 0
      val xs = !xRef
      val zs = !zRef
      val y = !yRef
      val pObj =
        let fun go (k, acc) = if k >= nBlocks then acc else go (k + 1, acc + bvInner (Vector.sub (cArr, k), Vector.sub (xs, k)))
        in go (0, 0.0) end
      val dObj = C.dot (#b prob, y)
      val minEigX = Vector.foldl (fn (b, mn) => Real.min (mn, bvMinEig b)) C.inf xs
      val minEigZ = Vector.foldl (fn (b, mn) => Real.min (mn, bvMinEig b)) C.inf zs
    in
      {status = st,
       primalObj = pObj,
       dualObj = dObj,
       xBlocks = List.tabulate (nBlocks, fn k => bvToTensor (Vector.sub (xs, k))),
       y = y,
       zBlocks = List.tabulate (nBlocks, fn k => bvToTensor (Vector.sub (zs, k))),
       primalRes = pRes,
       dualRes = dRes,
       dualityGap = gap,
       minEigX = if nBlocks = 0 then 0.0 else minEigX,
       minEigZ = if nBlocks = 0 then 0.0 else minEigZ,
       iterations = iters}
    end

  (* ================================================================
     2. Dual-Form LMI-SDP Solver (`solveLmi` via Standard SDP Dual)
     ================================================================ *)

  fun solveLmi (opts : options) (prob : lmi_problem) : bmi_solution =
    let
      val () = validateOptions opts
      val lim = #limits opts
      val n = RealVector.length (#c prob)
      val () = C.checkFiniteVec ("c", #c prob)
      val () = C.checkFinite ("objOffset", #objOffset prob)
      val () = C.checkBoundVecs ("col", #colLower prob, #colUpper prob, n)
      val isMax = (#sense prob = Maximize)
      val sign = if isMax then ~1.0 else 1.0
      val cMin = if isMax then RealVector.map (fn v => ~v) (#c prob) else #c prob
      val offsetMin = sign * (#objOffset prob)

      (* Dual SDP form:
           max (-cMin)^T y  s.t.  sum_i y_i (-F_{k,i}) + Z_k = F_{k,0}, Z_k >= 0
         so b = -cMin, C_k = F_{k,0}, A_{i,k} = -F_{k,i}, and Z_k = G_k(y) >= 0, X_k = dual U_k >= 0! *)
      val lmiCount = List.length (#lmis prob)
      val lmiSpecs = List.map (fn {dim, ...} => PsdBlock dim) (#lmis prob)
      val lmiC = List.map (fn {dim, f0, ...} =>
        let val _ = checkBlockTensor (lim, "LMI F0", PsdBlock dim, f0)
        in C.symmetrizeTensor f0 end) (#lmis prob)
      val lmiA =
        let
          fun collect ([], _, acc) = acc
            | collect ({dim, fi, ...} :: rest, blkIdx, acc) =
                let
                  val acc' = List.foldl (fn ((varIdx, mat), a2) =>
                    if varIdx < 0 orelse varIdx >= n then
                      E.fail (E.ShapeMismatch, "LMI variable index out of bounds")
                    else
                      let
                        val _ = checkBlockTensor (lim, "LMI Fi", PsdBlock dim, mat)
                        val negF = Tensor.fromRealVector ([dim, dim],
                          RealVector.map (fn v => ~v) (Tensor.toRealVector (C.symmetrizeTensor mat)))
                      in (varIdx, blkIdx, negF) :: a2 end) acc fi
                in collect (rest, blkIdx + 1, acc') end
        in collect (#lmis prob, 0, []) end

      (* Linear inequalities and variable bounds -> one DiagBlock of nonnegative slacks!
         For scalar inequality s_r = g_r + sum_j coeff_j x_j >= 0:
         C_diag[r] = g_r, A_{j, diag}[r] = -coeff_j  =>  Z_diag[r] = g_r + sum_j coeff_j x_j >= 0! *)
      val diagCList = ref ([] : real list)
      val diagRowList = ref ([] : (int * int * real) list) (* (varIdx, diagEntry, aVal) *)
      val diagCount = ref 0

      fun addLinGe (terms : (int * real) list, rhsConst : real) : unit =
        let val r = !diagCount
        in
          diagCList := rhsConst :: !diagCList;
          List.app (fn (j, coeff) =>
            if Real.abs coeff > 0.0 then diagRowList := (j, r, ~coeff) :: !diagRowList else ()) terms;
          diagCount := r + 1
        end

      (* Variable bounds: x_j - lo >= 0 and hi - x_j >= 0 *)
      val () =
        let
          fun loop j =
            if j >= n then ()
            else
              let
                val lo = RealVector.sub (#colLower prob, j)
                val hi = RealVector.sub (#colUpper prob, j)
              in
                if Real.isFinite lo then addLinGe ([(j, 1.0)], ~lo) else ();
                if Real.isFinite hi then addLinGe ([(j, ~1.0)], hi) else ();
                loop (j + 1)
              end
        in loop 0 end

      (* Optional linear rows *)
      val () =
        case (#a prob, #rowLower prob, #rowUpper prob) of
          (NONE, NONE, NONE) => ()
        | (SOME aMat, SOME rL, SOME rU) =>
            let
              val (mLin, nA) = SparseMat.shape aMat
              val () =
                if nA <> n then E.fail (E.ShapeMismatch, "LMI linear A cols must equal n")
                else (C.checkFiniteSparse ("A", aMat); C.checkBoundVecs ("row", rL, rU, mLin))
              val csr = SparseMat.toCsr aMat
              val rp = SparseMat.rowPtr csr
              val ci = SparseMat.colIdx csr
              val rv = SparseMat.valuesReal csr
              fun rowLoop i =
                if i >= mLin then ()
                else
                  let
                    val s = Vector.sub (rp, i)
                    val e = Vector.sub (rp, i + 1)
                    fun go (p, acc) =
                      if p >= e then acc else go (p + 1, (Vector.sub (ci, p), RealVector.sub (rv, p)) :: acc)
                    val ents = go (s, [])
                    val lo = RealVector.sub (rL, i)
                    val hi = RealVector.sub (rU, i)
                  in
                    if Real.isFinite lo then addLinGe (ents, ~lo) else ();
                    if Real.isFinite hi then addLinGe (List.map (fn (c, v) => (c, ~v)) ents, hi) else ();
                    rowLoop (i + 1)
                  end
            in rowLoop 0 end
        | _ => E.fail (E.InvalidModel, "LMI a, rowLower, and rowUpper must all be SOME or all NONE")

      val nDiag = !diagCount
      val (allSpecs, allC, allA) =
        if nDiag = 0 then (lmiSpecs, lmiC, lmiA)
        else
          let
            val diagBlkIdx = lmiCount
            val diagCVec = Tensor.fromRealVector ([nDiag], RealVector.fromList (List.rev (!diagCList)))
            (* Group diagRowList by varIdx *)
            val byVar = Array.array (n, [] : (int * real) list)
            val () = List.app (fn (j, r, v) => Array.update (byVar, j, (r, v) :: Array.sub (byVar, j))) (!diagRowList)
            fun addDiagA (j, acc) =
              if j >= n then acc
              else
                case Array.sub (byVar, j) of
                  [] => addDiagA (j + 1, acc)
                | ents =>
                    let
                      val arr = RealArray.array (nDiag, 0.0)
                      val () = List.app (fn (r, v) => RealArray.update (arr, r, RealArray.sub (arr, r) + v)) ents
                    in
                      addDiagA (j + 1, (j, diagBlkIdx, Tensor.fromRealVector ([nDiag], RealArray.vector arr)) :: acc)
                    end
          in
            (lmiSpecs @ [DiagBlock nDiag], lmiC @ [diagCVec], addDiagA (0, lmiA))
          end

      val bStd = RealVector.map (fn v => ~v) cMin
      val sdpSol = solve opts {
        blockStruct = allSpecs,
        b = bStd,
        cBlocks = allC,
        aBlocks = allA
      }
      val x = #y sdpSol
      val objMin = C.dot (cMin, x) + offsetMin
      val slacks = List.take (#zBlocks sdpSol, lmiCount)
      val duals = List.take (#xBlocks sdpSol, lmiCount)
      val minEigLmi = List.foldl (fn (t, mn) =>
        case Tensor.shape t of
          [d, _] => Real.min (mn, minEigSym (d, Tensor.toRealVector t))
        | _ => mn) C.inf slacks
    in
      {status = #status sdpSol,
       objVal = sign * objMin,
       x = x,
       matrixSlacks = slacks,
       matrixDuals = duals,
       minEig = if lmiCount = 0 then 0.0 else minEigLmi,
       primalRes = #dualRes sdpSol,
       dualRes = #primalRes sdpSol,
       dualityGap = #dualityGap sdpSol,
       iterations = #iterations sdpSol}
    end

  (* ================================================================
     3. PENNON-Style Generalized Augmented Lagrangian for BMI-SDP
        (Stingl & Kocvara 2003, NAG e04sv)
     ================================================================ *)

  fun solveBmi (opts : options) (prob : bmi_problem) : bmi_solution =
    let
      val () = validateOptions opts
      val lim = #limits opts
      val n = RealVector.length (#c prob)
      val () =
        if n > #maxVars lim then E.fail (E.LimitExceeded, "BMI variables exceed maxVars")
        else (C.checkFiniteVec ("c", #c prob); C.checkFinite ("objOffset", #objOffset prob);
              C.checkBoundVecs ("col", #colLower prob, #colUpper prob, n))
      val isMax = (#sense prob = Maximize)
      val sign = if isMax then ~1.0 else 1.0
      val cMin = if isMax then RealVector.map (fn v => ~v) (#c prob) else #c prob
      val offsetMin = sign * (#objOffset prob)
      val hMinOpt = Option.map (fn hM =>
        let
          val (r1, r2) = SparseMat.shape hM
          val () =
            if r1 <> n orelse r2 <> n then E.fail (E.ShapeMismatch, "BMI H must be [n, n]")
            else C.checkFiniteSparse ("H", hM)
          val hs = C.symmetrizeSparse hM
        in if isMax then SparseMat.neg hs else hs end) (#h prob)

      (* Validate and flatten BMI constraints *)
      type flat_bmi = {
        dim : int,
        f0 : RealVector.vector,
        fi : (int * RealVector.vector) list,
        bij : (int * int * RealVector.vector) list
      }
      val flatBmis = Vector.fromList (List.map (fn {dim, f0, fi, bij} =>
        let
          val _ = checkBlockTensor (lim, "BMI F0", PsdBlock dim, f0)
          val f0V = symFlat (dim, Tensor.toRealVector f0)
          val fiV = List.map (fn (i, t) =>
            if i < 0 orelse i >= n then E.fail (E.ShapeMismatch, "BMI linear var index out of bounds")
            else (ignore (checkBlockTensor (lim, "BMI Fi", PsdBlock dim, t));
                  (i, symFlat (dim, Tensor.toRealVector t)))) fi
          val bijV = List.map (fn (i, j, t) =>
            if i < 0 orelse i >= n orelse j < 0 orelse j >= n then
              E.fail (E.ShapeMismatch, "BMI bilinear var index out of bounds")
            else (ignore (checkBlockTensor (lim, "BMI Bij", PsdBlock dim, t));
                  (i, j, symFlat (dim, Tensor.toRealVector t)))) bij
        in {dim = dim, f0 = f0V, fi = fiV, bij = bijV} end) (#bmis prob))
      val nBmi = Vector.length flatBmis

      (* Collect scalar linear inequalities g_r(x) = a_r^T x - rhs_r >= 0 and equalities a_e^T x - rhs_e = 0 *)
      val eqList = ref ([] : ((int * real) list * real) list)
      val ineqList = ref ([] : ((int * real) list * real) list) (* a^T x + b >= 0 *)
      val () =
        let
          fun loop j =
            if j >= n then ()
            else
              let
                val lo = RealVector.sub (#colLower prob, j)
                val hi = RealVector.sub (#colUpper prob, j)
              in
                if Real.isFinite lo andalso Real.isFinite hi andalso (hi - lo) <= 1.0e~12 then
                  eqList := ([(j, 1.0)], 0.5 * (lo + hi)) :: !eqList
                else
                  (if Real.isFinite lo then ineqList := ([(j, 1.0)], ~lo) :: !ineqList else ();
                   if Real.isFinite hi then ineqList := ([(j, ~1.0)], hi) :: !ineqList else ());
                loop (j + 1)
              end
        in loop 0 end
      val () =
        case (#a prob, #rowLower prob, #rowUpper prob) of
          (NONE, NONE, NONE) => ()
        | (SOME aMat, SOME rL, SOME rU) =>
            let
              val (mLin, nA) = SparseMat.shape aMat
              val () =
                if nA <> n then E.fail (E.ShapeMismatch, "BMI linear A cols must equal n")
                else (C.checkFiniteSparse ("A", aMat); C.checkBoundVecs ("row", rL, rU, mLin))
              val csr = SparseMat.toCsr aMat
              val rp = SparseMat.rowPtr csr
              val ci = SparseMat.colIdx csr
              val rv = SparseMat.valuesReal csr
              fun rowLoop i =
                if i >= mLin then ()
                else
                  let
                    val s = Vector.sub (rp, i)
                    val e = Vector.sub (rp, i + 1)
                    fun go (p, acc) = if p >= e then acc else go (p + 1, (Vector.sub (ci, p), RealVector.sub (rv, p)) :: acc)
                    val ents = go (s, [])
                    val lo = RealVector.sub (rL, i)
                    val hi = RealVector.sub (rU, i)
                  in
                    if Real.isFinite lo andalso Real.isFinite hi andalso (hi - lo) <= 1.0e~12 then
                      eqList := (ents, 0.5 * (lo + hi)) :: !eqList
                    else
                      (if Real.isFinite lo then ineqList := (ents, ~lo) :: !ineqList else ();
                       if Real.isFinite hi then ineqList := (List.map (fn (c, v) => (c, ~v)) ents, hi) :: !ineqList else ());
                    rowLoop (i + 1)
                  end
            in rowLoop 0 end
        | _ => E.fail (E.InvalidModel, "BMI a, rowLower, and rowUpper must all be SOME or all NONE")

      val eqVec = Vector.fromList (List.rev (!eqList))
      val nEq = Vector.length eqVec
      val ineqVec = Vector.fromList (List.rev (!ineqList))
      val nIneq = Vector.length ineqVec

      fun evalBmi (bmi : flat_bmi, x : RealVector.vector) : RealVector.vector =
        let
          val d = #dim bmi
          val arr = C.vecToArr (#f0 bmi)
          val () = List.app (fn (i, fi) =>
            let val xi = RealVector.sub (x, i)
                fun go t = if t >= d * d then () else (RealArray.update (arr, t, RealArray.sub (arr, t) + xi * RealVector.sub (fi, t)); go (t + 1))
            in if Real.!= (xi, 0.0) then go 0 else () end) (#fi bmi)
          val () = List.app (fn (i, j, bij) =>
            let val prod = RealVector.sub (x, i) * RealVector.sub (x, j)
                fun go t = if t >= d * d then () else (RealArray.update (arr, t, RealArray.sub (arr, t) + prod * RealVector.sub (bij, t)); go (t + 1))
            in if Real.!= (prod, 0.0) then go 0 else () end) (#bij bmi)
        in
          RealArray.vector arr
        end

      (* First derivative dG_k / dx_var at x *)
      fun derivBmi (bmi : flat_bmi, x : RealVector.vector) : RealVector.vector vector =
        let
          val d = #dim bmi
          val dArr = Array.tabulate (n, fn _ => RealArray.array (d * d, 0.0))
          val () = List.app (fn (i, fi) =>
            let val target = Array.sub (dArr, i)
                fun go t = if t >= d * d then () else (RealArray.update (target, t, RealArray.sub (target, t) + RealVector.sub (fi, t)); go (t + 1))
            in go 0 end) (#fi bmi)
          val () = List.app (fn (i, j, bij) =>
            let
              val xi = RealVector.sub (x, i)
              val xj = RealVector.sub (x, j)
              val ti = Array.sub (dArr, i)
              val tj = Array.sub (dArr, j)
              fun addScaled (arr, s) =
                let fun go t = if t >= d * d then () else (RealArray.update (arr, t, RealArray.sub (arr, t) + s * RealVector.sub (bij, t)); go (t + 1))
                in if Real.!= (s, 0.0) then go 0 else () end
            in
              addScaled (ti, xj);
              addScaled (tj, xi)
            end) (#bij bmi)
        in
          Vector.tabulate (n, fn i => RealArray.vector (Array.sub (dArr, i)))
        end

      fun evalRow (terms : (int * real) list, x : RealVector.vector) : real =
        List.foldl (fn ((j, v), acc) => acc + v * RealVector.sub (x, j)) 0.0 terms

      (* Initial x *)
      val xInit =
        case #x0 prob of
          SOME v =>
            if RealVector.length v <> n then E.fail (E.ShapeMismatch, "x0 length must equal n")
            else (C.checkFiniteVec ("x0", v); v)
        | NONE =>
            RealVector.tabulate (n, fn j =>
              let val lo = RealVector.sub (#colLower prob, j)
                  val hi = RealVector.sub (#colUpper prob, j)
              in
                if Real.isFinite lo andalso Real.isFinite hi then 0.5 * (lo + hi)
                else if Real.isFinite lo then lo + 0.5
                else if Real.isFinite hi then hi - 0.5
                else 0.0
              end)
      val xRef = ref xInit

      (* Initial matrix multipliers U_k = I, scalar multipliers lamEq = 0, lamIneq = 1 *)
      val uArr = Array.tabulate (nBmi, fn k => eyeFlat (#dim (Vector.sub (flatBmis, k)), 1.0))
      val lamEqA = RealArray.array (nEq, 0.0)
      val lamIneqA = RealArray.array (nIneq, 1.0)

      (* Ensure initial penalty p satisfies G_k(x0) + p I > 0 for every BMI block *)
      val initMinEig =
        let
          fun go (k, mn) =
            if k >= nBmi then mn
            else
              let val bmi = Vector.sub (flatBmis, k)
              in go (k + 1, Real.min (mn, minEigSym (#dim bmi, evalBmi (bmi, !xRef)))) end
        in go (0, 0.0) end
      val pStart = Real.max (#initPenalty opts, Real.max (1.0, ~initMinEig + 1.0))
      val penRef = ref pStart
      val penLinRef = ref (Real.max (1.0, pStart))

      val hDense =
        case hMinOpt of
          SOME hm => C.matToDenseVec (n, n, hm)
        | NONE => C.zerosVec (n * n)

      (* Evaluate PENNON augmented Lagrangian value (NONE if any G_k(x) + p I is not strictly PD) *)
      fun evalAugLagVal (x : RealVector.vector, p : real, pLin : real) : real option =
        let
          val hx = C.denseMatVec (n, n, hDense, x)
          val f0 = 0.5 * C.dot (x, hx) + C.dot (cMin, x) + offsetMin
          (* Equality PHR penalty *)
          val eqPen =
            let
              fun go (i, acc) =
                if i >= nEq then acc
                else
                  let
                    val (terms, rhs) = Vector.sub (eqVec, i)
                    val r = evalRow (terms, x) - rhs
                    val lam = RealArray.sub (lamEqA, i)
                  in go (i + 1, acc - lam * r + 0.5 * pLin * r * r) end
            in go (0, 0.0) end
          (* Scalar inequality PHR penalty for g(x) >= 0 *)
          val ineqPen =
            let
              fun go (i, acc) =
                if i >= nIneq then acc
                else
                  let
                    val (terms, b0) = Vector.sub (ineqVec, i)
                    val g = evalRow (terms, x) + b0
                    val lam = RealArray.sub (lamIneqA, i)
                    val t = lam - pLin * g
                    val term = if t > 0.0 then (t * t - lam * lam) / (2.0 * pLin) else ~(lam * lam) / (2.0 * pLin)
                  in go (i + 1, acc + term) end
            in go (0, 0.0) end
          (* Matrix barrier Phi_p(G_k, U_k) = <U_k, p^2 (G_k + p I)^{-1} - p I> *)
          fun bmiLoop (k, acc) =
            if k >= nBmi then SOME (f0 + eqPen + ineqPen + acc)
            else
              let
                val bmi = Vector.sub (flatBmis, k)
                val d = #dim bmi
                val gMat = evalBmi (bmi, x)
                val gp = C.addDiag (d, gMat, p)
              in
                case cholLower (d, gp) of
                  NONE => NONE
                | SOME lF =>
                    let
                      val gpInv = cholInv (d, lF)
                      val uK = Array.sub (uArr, k)
                      val penMat = RealVector.tabulate (d * d, fn idx =>
                        p * p * RealVector.sub (gpInv, idx) - (if idx div d = idx mod d then p else 0.0))
                    in bmiLoop (k + 1, acc + C.dot (uK, penMat)) end
              end
        in
          bmiLoop (0, 0.0)
        end

      (* Evaluate PENNON augmented Lagrangian value, exact gradient, and exact Hessian *)
      fun evalAugLagAll (x : RealVector.vector, p : real, pLin : real)
          : (real * RealVector.vector * RealVector.vector) option =
        let
          val hx = C.denseMatVec (n, n, hDense, x)
          val fVal = ref (0.5 * C.dot (x, hx) + C.dot (cMin, x) + offsetMin)
          val gradA = RealArray.tabulate (n, fn j => RealVector.sub (hx, j) + RealVector.sub (cMin, j))
          val hessA = C.vecToArr hDense

          (* Equalities *)
          val () =
            let
              fun go i =
                if i >= nEq then ()
                else
                  let
                    val (terms, rhs) = Vector.sub (eqVec, i)
                    val r = evalRow (terms, x) - rhs
                    val lam = RealArray.sub (lamEqA, i)
                    val mult = ~lam + pLin * r
                  in
                    fVal := !fVal - lam * r + 0.5 * pLin * r * r;
                    List.app (fn (j, v) => RealArray.update (gradA, j, RealArray.sub (gradA, j) + mult * v)) terms;
                    List.app (fn (j1, v1) =>
                      List.app (fn (j2, v2) =>
                        RealArray.update (hessA, j1 * n + j2, RealArray.sub (hessA, j1 * n + j2) + pLin * v1 * v2))
                        terms) terms;
                    go (i + 1)
                  end
            in go 0 end

          (* Scalar inequalities g >= 0 *)
          val () =
            let
              fun go i =
                if i >= nIneq then ()
                else
                  let
                    val (terms, b0) = Vector.sub (ineqVec, i)
                    val g = evalRow (terms, x) + b0
                    val lam = RealArray.sub (lamIneqA, i)
                    val t = lam - pLin * g
                  in
                    if t > 0.0 then
                      (fVal := !fVal + (t * t - lam * lam) / (2.0 * pLin);
                       List.app (fn (j, v) => RealArray.update (gradA, j, RealArray.sub (gradA, j) - t * v)) terms;
                       List.app (fn (j1, v1) =>
                         List.app (fn (j2, v2) =>
                           RealArray.update (hessA, j1 * n + j2, RealArray.sub (hessA, j1 * n + j2) + pLin * v1 * v2))
                           terms) terms)
                    else
                      fVal := !fVal - (lam * lam) / (2.0 * pLin);
                    go (i + 1)
                  end
            in go 0 end

          (* BMI blocks *)
          fun bmiLoop k =
            if k >= nBmi then true
            else
              let
                val bmi = Vector.sub (flatBmis, k)
                val d = #dim bmi
                val gMat = evalBmi (bmi, x)
                val gp = C.addDiag (d, gMat, p)
              in
                case cholLower (d, gp) of
                  NONE => false
                | SOME lF =>
                    let
                      val gpInv = cholInv (d, lF)
                      val uK = Array.sub (uArr, k)
                      val penMat = RealVector.tabulate (d * d, fn idx =>
                        p * p * RealVector.sub (gpInv, idx) - (if idx div d = idx mod d then p else 0.0))
                      val () = fVal := !fVal + C.dot (uK, penMat)
                      (* U_hat = p^2 (G + p I)^{-1} U (G + p I)^{-1} *)
                      val uHat = scaleFlat (p * p, symFlat (d, C.denseMatMul (d, d, d, C.denseMatMul (d, d, d, gpInv, uK), gpInv)))
                      val dGs = derivBmi (bmi, x)
                      (* Precompute M_i = (G + p I)^{-1} (dG/dx_i) for Hessian *)
                      val invDG = Vector.tabulate (n, fn i => C.denseMatMul (d, d, d, gpInv, Vector.sub (dGs, i)))
                      (* Gradient: -<U_hat, dG/dx_i> *)
                      fun gLoop i =
                        if i >= n then ()
                        else
                          (RealArray.update (gradA, i, RealArray.sub (gradA, i) - C.dot (uHat, Vector.sub (dGs, i)));
                           gLoop (i + 1))
                      val () = gLoop 0
                      (* First-order barrier Hessian: 2 * <U_hat, (dG/dx_i) (G+pI)^{-1} (dG/dx_j)> *)
                      fun hLoopI i =
                        if i >= n then ()
                        else
                          let
                            val uHatDGi = C.denseMatMul (d, d, d, uHat, Vector.sub (dGs, i))
                            fun hLoopJ j =
                              if j >= n then ()
                              else
                                let val hij = 2.0 * C.dot (uHatDGi, Vector.sub (invDG, j))
                                in
                                  RealArray.update (hessA, i * n + j, RealArray.sub (hessA, i * n + j) + hij);
                                  if i <> j then
                                    RealArray.update (hessA, j * n + i, RealArray.sub (hessA, j * n + i) + hij)
                                  else ();
                                  hLoopJ (j + 1)
                                end
                          in hLoopJ i; hLoopI (i + 1) end
                      val () = hLoopI 0
                      (* Second-order bilinear Hessian: -<U_hat, d^2 G / (dx_i dx_j)> *)
                      val () = List.app (fn (i, j, bij) =>
                        let val c2 = ~(C.dot (uHat, bij))
                        in
                          if i = j then
                            RealArray.update (hessA, i * n + i, RealArray.sub (hessA, i * n + i) + 2.0 * c2)
                          else
                            (RealArray.update (hessA, i * n + j, RealArray.sub (hessA, i * n + j) + c2);
                             RealArray.update (hessA, j * n + i, RealArray.sub (hessA, j * n + i) + c2))
                        end) (#bij bmi)
                    in
                      bmiLoop (k + 1)
                    end
              end
        in
          if bmiLoop 0 then SOME (!fVal, RealArray.vector gradA, symFlat (n, RealArray.vector hessA))
          else NONE
        end

      (* Modified Newton inner minimization for fixed (p, pLin, U, lam) *)
      fun innerMinimize (p : real, pLin : real, innerTol : real) : unit =
        let
          fun step it =
            if it >= 25 then ()
            else
              case evalAugLagAll (!xRef, p, pLin) of
                NONE => ()
              | SOME (fv, gv, hv) =>
                  let val gNorm = C.normInf gv
                  in
                    if gNorm <= innerTol then ()
                    else
                      let
                        (* Modified Cholesky via eigendecomposition so non-convex BMI Hessians yield guaranteed descent *)
                        val {values, vectors} = Lapack.eigh {uplo = Lapack.Lower} (Tensor.fromRealVector ([n, n], hv))
                        val evals = Tensor.toRealVector values
                        val evecs = Tensor.toRealVector vectors
                        val dirA = RealArray.array (n, 0.0)
                        fun modeLoop k =
                          if k >= n then ()
                          else
                            let
                              val lk = Real.max (1.0e~6, RealVector.sub (evals, k))
                              fun dotMode (i, acc) =
                                if i >= n then acc else dotMode (i + 1, acc + RealVector.sub (evecs, i * n + k) * RealVector.sub (gv, i))
                              val coeff = ~(dotMode (0, 0.0)) / lk
                              fun addMode i =
                                if i >= n then ()
                                else (RealArray.update (dirA, i, RealArray.sub (dirA, i) + coeff * RealVector.sub (evecs, i * n + k));
                                      addMode (i + 1))
                            in addMode 0; modeLoop (k + 1) end
                        val () = modeLoop 0
                        val dir = RealArray.vector dirA
                        val gtd = C.dot (gv, dir)
                        (* Backtracking Armijo line search maintaining G_k(x + a d) + p I > 0 *)
                        fun ls (alpha : real, tries : int) =
                          if tries <= 0 then false
                          else
                            let
                              val xCand = RealVector.tabulate (n, fn j => RealVector.sub (!xRef, j) + alpha * RealVector.sub (dir, j))
                            in
                              case evalAugLagVal (xCand, p, pLin) of
                                SOME fCand =>
                                  if fCand <= fv + 1.0e~4 * alpha * gtd then
                                    (xRef := xCand; true)
                                  else ls (0.5 * alpha, tries - 1)
                              | NONE => ls (0.5 * alpha, tries - 1)
                            end
                      in
                        if gtd < 0.0 andalso ls (1.0, 25) then step (it + 1)
                        else ()
                      end
                  end
        in
          step 0
        end

      val maxOuter = Int.min (#maxIter opts, #maxIter lim)
      val tolFeas = #tolFeas opts
      val tolGap = #tolGap opts

      fun computeStatusMetrics (x : RealVector.vector) =
        let
          val hx = C.denseMatVec (n, n, hDense, x)
          val gradL = RealArray.tabulate (n, fn j => RealVector.sub (hx, j) + RealVector.sub (cMin, j))
          (* Equality & inequality residuals + Lagrangian gradient contributions *)
          val eqRes =
            let
              fun go (i, mx) =
                if i >= nEq then mx
                else
                  let
                    val (terms, rhs) = Vector.sub (eqVec, i)
                    val r = evalRow (terms, x) - rhs
                    val lam = RealArray.sub (lamEqA, i)
                    val () = List.app (fn (j, v) => RealArray.update (gradL, j, RealArray.sub (gradL, j) - lam * v)) terms
                  in go (i + 1, Real.max (mx, Real.abs r)) end
            in go (0, 0.0) end
          val (ineqRes, ineqComp) =
            let
              fun go (i, mx, cAcc) =
                if i >= nIneq then (mx, cAcc)
                else
                  let
                    val (terms, b0) = Vector.sub (ineqVec, i)
                    val g = evalRow (terms, x) + b0
                    val lam = RealArray.sub (lamIneqA, i)
                    val () = List.app (fn (j, v) => RealArray.update (gradL, j, RealArray.sub (gradL, j) - lam * v)) terms
                  in go (i + 1, Real.max (mx, Real.max (0.0, ~g)), cAcc + Real.abs (lam * g)) end
            in go (0, 0.0, 0.0) end
          val (minE, bmiComp) =
            let
              fun go (k, mn, cAcc) =
                if k >= nBmi then (mn, cAcc)
                else
                  let
                    val bmi = Vector.sub (flatBmis, k)
                    val d = #dim bmi
                    val gMat = evalBmi (bmi, x)
                    val uK = Array.sub (uArr, k)
                    val dGs = derivBmi (bmi, x)
                    fun gLoop i =
                      if i >= n then ()
                      else (RealArray.update (gradL, i, RealArray.sub (gradL, i) - C.dot (uK, Vector.sub (dGs, i))); gLoop (i + 1))
                    val () = gLoop 0
                  in go (k + 1, Real.min (mn, minEigSym (d, gMat)), cAcc + Real.abs (C.dot (uK, gMat))) end
            in go (0, C.inf, 0.0) end
          val eigViol = if nBmi = 0 then 0.0 else Real.max (0.0, ~minE)
          val pRes = Real.max (Real.max (eqRes, ineqRes), eigViol)
          val objMin = 0.5 * C.dot (x, hx) + C.dot (cMin, x) + offsetMin
          val dRes = C.normInfArr gradL / (1.0 + C.normInf cMin)
          val compGap = (ineqComp + bmiComp) / (1.0 + Real.abs objMin)
        in
          {objMin = objMin, minEig = if nBmi = 0 then 0.0 else minE,
           pRes = pRes, dRes = dRes, gap = compGap}
        end

      fun outerLoop (iter : int) : status * int =
        let
          val p = !penRef
          val pLin = !penLinRef
          val innerTol = Real.max (tolFeas * 0.1, Real.min (1.0e~2, p * 0.05))
          val () = innerMinimize (p, pLin, innerTol)
          val x = !xRef

          (* Update scalar multipliers *)
          val () =
            let
              fun goEq i =
                if i >= nEq then ()
                else
                  let val (terms, rhs) = Vector.sub (eqVec, i)
                      val r = evalRow (terms, x) - rhs
                  in RealArray.update (lamEqA, i, RealArray.sub (lamEqA, i) - pLin * r); goEq (i + 1) end
              fun goIneq i =
                if i >= nIneq then ()
                else
                  let val (terms, b0) = Vector.sub (ineqVec, i)
                      val g = evalRow (terms, x) + b0
                  in RealArray.update (lamIneqA, i, Real.max (0.0, RealArray.sub (lamIneqA, i) - pLin * g)); goIneq (i + 1) end
            in goEq 0; goIneq 0 end

          (* Update PSD matrix multipliers: U_k <- p^2 (G_k + p I)^{-1} U_k (G_k + p I)^{-1} *)
          val () =
            let
              fun goBmi k =
                if k >= nBmi then ()
                else
                  let
                    val bmi = Vector.sub (flatBmis, k)
                    val d = #dim bmi
                    val gp = C.addDiag (d, evalBmi (bmi, x), p)
                  in
                    (case cholLower (d, gp) of
                       SOME lF =>
                         let
                           val gpInv = cholInv (d, lF)
                           val uOld = Array.sub (uArr, k)
                           val uNew = scaleFlat (p * p, symFlat (d, C.denseMatMul (d, d, d, C.denseMatMul (d, d, d, gpInv, uOld), gpInv)))
                           (* Safeguard U_k eigenvalues inside [1e-12, 1e6] *)
                           val {values, vectors} = Lapack.eigh {uplo = Lapack.Lower} (Tensor.fromRealVector ([d, d], uNew))
                           val ev = Tensor.toRealVector values
                           val q = Tensor.toRealVector vectors
                           val uClamped = RealArray.array (d * d, 0.0)
                           fun recon mIdx =
                             if mIdx >= d then ()
                             else
                               let val lam = C.clamp (1.0e~12, 1.0e6, RealVector.sub (ev, mIdx))
                                   fun loopI i =
                                     if i >= d then ()
                                     else
                                       let val qi = RealVector.sub (q, i * d + mIdx)
                                           fun loopJ j =
                                             if j >= d then ()
                                             else (RealArray.update (uClamped, i * d + j,
                                                     RealArray.sub (uClamped, i * d + j) + lam * qi * RealVector.sub (q, j * d + mIdx));
                                                   loopJ (j + 1))
                                       in loopJ 0; loopI (i + 1) end
                               in loopI 0; recon (mIdx + 1) end
                         in
                           recon 0;
                           Array.update (uArr, k, symFlat (d, RealArray.vector uClamped))
                         end
                     | NONE => ());
                    goBmi (k + 1)
                  end
            in goBmi 0 end

          val mtr = computeStatusMetrics x
        in
          if #pRes mtr <= tolFeas andalso #dRes mtr <= tolFeas * 10.0 andalso #gap mtr <= tolGap then
            (Optimal, iter + 1)
          else if iter + 1 >= maxOuter then
            if #pRes mtr <= 100.0 * tolFeas andalso #dRes mtr <= 100.0 * tolFeas andalso #gap mtr <= 100.0 * tolGap then
              (Suboptimal, iter + 1)
            else (MaxIter, iter + 1)
          else
            let
              (* Safely shrink p while keeping G_k(x) + p_next I strictly PD *)
              val pCand = Real.max (1.0e~7, p * 0.5)
              val minMargin = if nBmi = 0 then 0.0 else #minEig mtr
              val pNext =
                if minMargin + pCand > 1.0e~5 then pCand
                else Real.max (pCand, ~minMargin + 0.5 * (p + minMargin))
              val pLinNext = Real.min (1.0e8, if #pRes mtr > tolFeas then pLin * 2.0 else pLin)
            in
              penRef := pNext;
              penLinRef := pLinNext;
              outerLoop (iter + 1)
            end
        end

      val (st, iters) = if n = 0 then (Optimal, 0) else outerLoop 0
      val xFinal = !xRef
      val mtr = computeStatusMetrics xFinal
      val slacks = List.tabulate (nBmi, fn k =>
        let val bmi = Vector.sub (flatBmis, k)
        in Tensor.fromRealVector ([#dim bmi, #dim bmi], evalBmi (bmi, xFinal)) end)
      val duals = List.tabulate (nBmi, fn k =>
        let val bmi = Vector.sub (flatBmis, k)
        in Tensor.fromRealVector ([#dim bmi, #dim bmi], Array.sub (uArr, k)) end)
    in
      {status = st,
       objVal = sign * (#objMin mtr),
       x = xFinal,
       matrixSlacks = slacks,
       matrixDuals = duals,
       minEig = #minEig mtr,
       primalRes = #pRes mtr,
       dualRes = #dRes mtr,
       dualityGap = #gap mtr,
       iterations = iters}
    end
end
