(* Scaled dot-product attention (Flash-style tiled online softmax + analytic
   tiled backward), multi-head / grouped-query attention with KV-cache, RoPE
   (standard/PI/NTK/YaRN/Llama3), ALiBi, and positional encodings.

   Implements: NN_ATTENTION *)
structure NnAttention :> NN_ATTENTION =
struct
  structure A = Autograd
  structure D = TensorDtype

  type sdpa_opts = {
    scale : real option,
    causal : bool,
    slidingWindow : int option,
    dropoutP : real,
    blockSizeQ : int option,
    blockSizeKv : int option
  }

  val defaultSdpaOpts : sdpa_opts = {
    scale = NONE,
    causal = false,
    slidingWindow = NONE,
    dropoutP = 0.0,
    blockSizeQ = NONE,
    blockSizeKv = NONE
  }

  fun scalarOf (dt : 'a D.dtype, r : real) : 'a =
    Tensor.item (Tensor.cast dt (Tensor.scalar D.f64 r))

  fun checkFloat (opName : string, x : 'a A.var) : unit =
    if D.isFloat (D.id (A.dtype x)) then ()
    else NnError.dtypeError (opName, "expected float tensor, got " ^ D.name (A.dtype x))

  fun checkSameDtype (opName : string, a : 'a A.var, b : 'b A.var) : unit =
    if D.id (A.dtype a) = D.id (A.dtype b) then ()
    else NnError.dtypeError (opName, "dtype mismatch")

  fun toF64Vec (x : 'a Tensor.t) : RealVector.vector =
    Tensor.toRealVector (Tensor.contiguous (Tensor.cast D.f64 x))

  fun fromF64Vec (dt : 'a D.dtype, shp : int list, v : RealVector.vector) : 'a Tensor.t =
    Tensor.cast dt (Tensor.fromRealVector (shp, v))

  fun parseQkvShapes (opName : string, qShp : int list, kShp : int list, vShp : int list)
    : bool * int list * int * int * int * int * int * int * int =
    let
      val qRk = List.length qShp
      val kRk = List.length kShp
      val vRk = List.length vShp
      val () =
        if qRk < 3 orelse kRk <> qRk orelse vRk <> qRk then
          NnError.shapeError (opName, "q, k, v must have matching rank >= 3 ([..., H, N, D])")
        else ()
      val was3d = qRk = 3
      val batchDims = List.take (qShp, qRk - 3)
      val kBatch = List.take (kShp, kRk - 3)
      val vBatch = List.take (vShp, vRk - 3)
      val () =
        if batchDims <> kBatch orelse batchDims <> vBatch then
          NnError.shapeError (opName, "q, k, v batch dimensions must match")
        else ()
      val bEff = List.foldl (op * ) 1 batchDims
      val hQ = List.nth (qShp, qRk - 3)
      val nQ = List.nth (qShp, qRk - 2)
      val dK = List.nth (qShp, qRk - 1)
      val hKv = List.nth (kShp, kRk - 3)
      val nK = List.nth (kShp, kRk - 2)
      val dK2 = List.nth (kShp, kRk - 1)
      val hV = List.nth (vShp, vRk - 3)
      val nV = List.nth (vShp, vRk - 2)
      val dV = List.nth (vShp, vRk - 1)
      val () =
        if hQ <= 0 orelse hKv <= 0 orelse hKv <> hV then
          NnError.shapeError (opName, "k and v must have identical positive head counts")
        else if hQ mod hKv <> 0 then
          NnError.shapeError (opName, "numQueryHeads must be divisible by numKvHeads")
        else if dK <= 0 orelse dK <> dK2 then
          NnError.shapeError (opName, "q and k must have identical positive headDim")
        else if nK <> nV then
          NnError.shapeError (opName, "k and v must have identical sequence lengths")
        else if dV <= 0 then
          NnError.shapeError (opName, "v headDim must be positive")
        else ()
    in
      (was3d, batchDims, bEff, hQ, hKv, nQ, nK, dK, dV)
    end

  fun resolveSdpaMask (opName : string, dt : 'a D.dtype, maskOpt : 'a Tensor.t option,
                       batchDims : int list, bEff : int, hQ : int, nQ : int, nK : int)
    : RealVector.vector option =
    case maskOpt of
      NONE => NONE
    | SOME m =>
        let
          val () =
            if D.id (Tensor.dtype m) = D.id dt then ()
            else NnError.dtypeError (opName, "mask dtype must match q dtype")
          val targetShp = batchDims @ [hQ, nQ, nK]
          val mBcast =
            Tensor.broadcastTo (m, targetShp)
            handle TensorError.TensorError {message, ...} =>
              NnError.shapeError (opName, "mask shape cannot broadcast to q/k: " ^ message)
          val mFlat = Tensor.reshape (mBcast, [bEff, hQ, nQ, nK])
        in
          SOME (toF64Vec mFlat)
        end

  fun dropKeep (seed : Word64.word, idx : int, keepProb : real) : bool =
    let
      val h = Random.hash (Word64.+ (seed, Word64.fromInt idx))
      val u = Real.fromLargeInt (Word64.toLargeInt (Word64.>> (h, 0w11)))
              * 1.1102230246251565e~16
    in
      u < keepProb
    end

  (* ---- Flash-Style Tiled SDPA Core ---- *)

  fun sdpaCore (opts : sdpa_opts, dropSeedOpt : Word64.word option)
      {q : 'a A.var, k : 'a A.var, v : 'a A.var, mask : 'a Tensor.t option} : 'a A.var =
    let
      val opName = "NnAttention.sdpa"
      val () = checkFloat (opName, q)
      val () = checkSameDtype (opName, q, k)
      val () = checkSameDtype (opName, q, v)
      val dropP = #dropoutP opts
      val () =
        if not (Real.isFinite dropP) orelse dropP < 0.0 orelse dropP >= 1.0 then
          NnError.argError (opName, "dropoutP must be in [0.0, 1.0)")
        else ()
      val () =
        case #slidingWindow opts of
          NONE => ()
        | SOME w => if w <= 0 then NnError.argError (opName, "slidingWindow must be positive") else ()
      val br = case #blockSizeQ opts of NONE => 64 | SOME b =>
                 if b <= 0 then NnError.argError (opName, "blockSizeQ must be positive") else b
      val bc = case #blockSizeKv opts of NONE => 64 | SOME b =>
                 if b <= 0 then NnError.argError (opName, "blockSizeKv must be positive") else b
      val () = NnLimits.validateTensorSize NnLimits.defaultLimits [br, bc] 8

      val qShp = A.shape q
      val kShp = A.shape k
      val vShp = A.shape v
      val (_, batchDims, bEff, hQ, hKv, nQ, nK, dK, dV) =
        parseQkvShapes (opName, qShp, kShp, vShp)
      val dt = A.dtype q
      val outShp = batchDims @ [hQ, nQ, dV]
      val scaleVal =
        case #scale opts of
          SOME s =>
            if Real.isFinite s then s
            else NnError.argError (opName, "scale must be finite")
        | NONE => 1.0 / Math.sqrt (Real.fromInt dK)
      val causal = #causal opts
      val winOpt = #slidingWindow opts
      val maskVecOpt = resolveSdpaMask (opName, dt, mask, batchDims, bEff, hQ, nQ, nK)
      val groupSize = hQ div hKv
      val posOffset = Int.max (0, nK - nQ)
      val (useDrop, dropSeed, keepProb, dropScale) =
        case dropSeedOpt of
          SOME sd =>
            if dropP > 0.0 then (true, sd, 1.0 - dropP, 1.0 / (1.0 - dropP))
            else (false, 0w0, 1.0, 1.0)
        | NONE => (false, 0w0, 1.0, 1.0)

      fun isAllowed (qi : int, kj : int) : bool =
        let
          val posQ = posOffset + qi
          val okCausal = (not causal) orelse (kj <= posQ)
          val okWin =
            case winOpt of
              NONE => true
            | SOME w => kj >= posQ - w + 1
        in
          okCausal andalso okWin
        end

      fun canSkipTile (qStart : int, qEnd : int, kStart : int, kEnd : int) : bool =
        let
          val skipCausal = causal andalso (kStart > posOffset + (qEnd - 1))
          val skipWin =
            case winOpt of
              NONE => false
            | SOME w => (kEnd - 1) < (posOffset + qStart - w + 1)
        in
          skipCausal orelse skipWin
        end

      fun canTryBackend () : bool =
        not (A.isCreateGraph ())
        andalso not useDrop
        andalso not (Option.isSome winOpt)
      val tracked =
        A.isGradEnabled ()
        andalso (A.isTracked q orelse A.isTracked k orelse A.isTracked v)
    in
      if not tracked andalso not useDrop andalso not (Option.isSome winOpt) then
        A.const (NnOps.scaledDotProductAttention {scale = #scale opts, mask = mask, causal = causal}
                   (A.primal q, A.primal k, A.primal v))
      else
      A.customVjp {
        forward = (fn [pq, pk, pv] =>
          if bEff = 0 orelse nQ = 0 then
            (Tensor.zeros dt outShp,
             fn _ => [Tensor.zeros dt qShp, Tensor.zeros dt kShp, Tensor.zeros dt vShp])
          else if nK = 0 then
            (Tensor.zeros dt outShp,
             fn _ => [Tensor.zeros dt qShp, Tensor.zeros dt kShp, Tensor.zeros dt vShp])
          else
            let
              val qVec = toF64Vec pq
              val kVec = toF64Vec pk
              val vVec = toF64Vec pv
              val totalHeadsQ = bEff * hQ

              fun tiledForward () : RealVector.vector * RealVector.vector =
                let
                  val oArr = RealArray.array (totalHeadsQ * nQ * dV, 0.0)
                  val lseArr = RealArray.array (totalHeadsQ * nQ, Real.negInf)
                  val mTile = RealArray.array (br, Real.negInf)
                  val lTile = RealArray.array (br, 0.0)
                  val pRow = RealArray.array (bc, 0.0)
                  val sTile = RealArray.array (br * bc, 0.0)

                  fun runHead (b, hq) =
                    let
                      val hkv = hq div groupSize
                      val qHeadBase = (b * hQ + hq) * nQ * dK
                      val oHeadBase = (b * hQ + hq) * nQ * dV
                      val lHeadBase = (b * hQ + hq) * nQ
                      val kHeadBase = (b * hKv + hkv) * nK * dK
                      val vHeadBase = (b * hKv + hkv) * nK * dV
                      val mHeadBase = (b * hQ + hq) * nQ * nK
                      val dHeadBase = (b * hQ + hq) * nQ * nK

                      fun loopQ qStart =
                        if qStart >= nQ then ()
                        else
                          let
                            val qEnd = Int.min (nQ, qStart + br)
                            val curBr = qEnd - qStart
                            fun initRow r =
                              if r >= curBr then ()
                              else
                                (RealArray.update (mTile, r, Real.negInf);
                                 RealArray.update (lTile, r, 0.0);
                                 initRow (r + 1))
                            val () = initRow 0

                            fun loopK kStart =
                              if kStart >= nK then ()
                              else
                                let
                                  val kEnd = Int.min (nK, kStart + bc)
                                  val curBc = kEnd - kStart
                                in
                                  if canSkipTile (qStart, qEnd, kStart, kEnd) then
                                    loopK kEnd
                                  else
                                    let
                                      (* Compute S_ij = scale * Q_i @ K_j^T + mask_ij *)
                                      fun compScoresR r =
                                        if r >= curBr then ()
                                        else
                                          let
                                            val qi = qStart + r
                                            val qOff = qHeadBase + qi * dK
                                            fun compScoresC c =
                                              if c >= curBc then ()
                                              else
                                                let
                                                  val kj = kStart + c
                                                  val sVal =
                                                    if not (isAllowed (qi, kj)) then Real.negInf
                                                    else
                                                      let
                                                        val kOff = kHeadBase + kj * dK
                                                        fun dotD (d, acc) =
                                                          if d >= dK then acc
                                                          else
                                                            dotD (d + 1,
                                                              acc + RealVector.sub (qVec, qOff + d)
                                                                    * RealVector.sub (kVec, kOff + d))
                                                        val rawS = scaleVal * dotD (0, 0.0)
                                                      in
                                                        case maskVecOpt of
                                                          NONE => rawS
                                                        | SOME mv => rawS + RealVector.sub (mv, mHeadBase + qi * nK + kj)
                                                      end
                                                in
                                                  RealArray.update (sTile, r * curBc + c, sVal);
                                                  compScoresC (c + 1)
                                                end
                                          in
                                            compScoresC 0;
                                            compScoresR (r + 1)
                                          end
                                      val () = compScoresR 0

                                      (* Online softmax update per row r *)
                                      fun updateRow r =
                                        if r >= curBr then ()
                                        else
                                          let
                                            val qi = qStart + r
                                            val sRowOff = r * curBc
                                            val mOld = RealArray.sub (mTile, r)
                                            fun findMax (c, mx) =
                                              if c >= curBc then mx
                                              else
                                                let val v = RealArray.sub (sTile, sRowOff + c)
                                                in
                                                  if Real.isNan v then v
                                                  else findMax (c + 1, if v > mx then v else mx)
                                                end
                                            val rowMax = findMax (0, Real.negInf)
                                          in
                                            if Real.isNan mOld orelse Real.isNan rowMax then
                                              let
                                                val nanV = 0.0 / 0.0
                                                val oOff = oHeadBase + qi * dV
                                                fun setNan d =
                                                  if d >= dV then ()
                                                  else (RealArray.update (oArr, oOff + d, nanV); setNan (d + 1))
                                              in
                                                setNan 0;
                                                RealArray.update (mTile, r, nanV);
                                                RealArray.update (lTile, r, nanV);
                                                updateRow (r + 1)
                                              end
                                            else if Real.== (rowMax, Real.negInf) then
                                              updateRow (r + 1)
                                            else
                                              let
                                                val mNew = Real.max (mOld, rowMax)
                                                val alpha =
                                                  if Real.== (mOld, Real.negInf) then 0.0
                                                  else Math.exp (mOld - mNew)
                                                fun compExp (c, sumP) =
                                                  if c >= curBc then sumP
                                                  else
                                                    let
                                                      val sv = RealArray.sub (sTile, sRowOff + c)
                                                      val p =
                                                        if Real.== (sv, Real.negInf) then 0.0
                                                        else Math.exp (sv - mNew)
                                                    in
                                                      RealArray.update (pRow, c, p);
                                                      compExp (c + 1, sumP + p)
                                                    end
                                                val rowSumP = compExp (0, 0.0)
                                                val lOld = RealArray.sub (lTile, r)
                                                val lNew = alpha * lOld + rowSumP
                                                val oOff = oHeadBase + qi * dV

                                                (* Scale O[r, :] by alpha *)
                                                fun scaleO d =
                                                  if d >= dV then ()
                                                  else
                                                    (RealArray.update (oArr, oOff + d,
                                                       alpha * RealArray.sub (oArr, oOff + d));
                                                     scaleO (d + 1))
                                                val () = scaleO 0

                                                (* Accumulate O[r, :] += P[r, c] * V[kStart + c, :] *)
                                                fun accumV c =
                                                  if c >= curBc then ()
                                                  else
                                                    let
                                                      val kj = kStart + c
                                                      val pRaw = RealArray.sub (pRow, c)
                                                      val pEff =
                                                        if Real.== (pRaw, 0.0) then 0.0
                                                        else if not useDrop then pRaw
                                                        else if dropKeep (dropSeed, dHeadBase + qi * nK + kj, keepProb) then
                                                          pRaw * dropScale
                                                        else 0.0
                                                    in
                                                      if Real.== (pEff, 0.0) then ()
                                                      else
                                                        let
                                                          val vOff = vHeadBase + kj * dV
                                                          fun addD d =
                                                            if d >= dV then ()
                                                            else
                                                              (RealArray.update (oArr, oOff + d,
                                                                 RealArray.sub (oArr, oOff + d)
                                                                 + pEff * RealVector.sub (vVec, vOff + d));
                                                               addD (d + 1))
                                                        in
                                                          addD 0
                                                        end;
                                                      accumV (c + 1)
                                                    end
                                                val () = accumV 0
                                              in
                                                RealArray.update (mTile, r, mNew);
                                                RealArray.update (lTile, r, lNew);
                                                updateRow (r + 1)
                                              end
                                          end
                                      val () = updateRow 0
                                    in
                                      loopK kEnd
                                    end
                                end
                            val () = loopK 0

                            (* Finalize O[r, :] /= l[r], L[r] = m[r] + ln(l[r]) *)
                            fun finalizeR r =
                              if r >= curBr then ()
                              else
                                let
                                  val qi = qStart + r
                                  val lVal = RealArray.sub (lTile, r)
                                  val mVal = RealArray.sub (mTile, r)
                                  val oOff = oHeadBase + qi * dV
                                in
                                  if Real.isNan lVal orelse Real.isNan mVal then
                                    RealArray.update (lseArr, lHeadBase + qi, 0.0 / 0.0)
                                  else if lVal > 0.0 then
                                    let
                                      val invL = 1.0 / lVal
                                      fun divD d =
                                        if d >= dV then ()
                                        else
                                          (RealArray.update (oArr, oOff + d,
                                             RealArray.sub (oArr, oOff + d) * invL);
                                           divD (d + 1))
                                    in
                                      divD 0;
                                      RealArray.update (lseArr, lHeadBase + qi, mVal + Math.ln lVal)
                                    end
                                  else
                                    RealArray.update (lseArr, lHeadBase + qi, Real.negInf);
                                  finalizeR (r + 1)
                                end
                            val () = finalizeR 0
                          in
                            loopQ qEnd
                          end
                    in
                      loopQ 0
                    end

                  fun loopAll (b, hq) =
                    if b >= bEff then ()
                    else if hq >= hQ then loopAll (b + 1, 0)
                    else (runHead (b, hq); loopAll (b, hq + 1))
                  val () = loopAll (0, 0)
                in
                  (RealArray.vector oArr, RealArray.vector lseArr)
                end

              val (oVec, lseVec) =
                if canTryBackend () then
                  case #sdpaForward (NnBackend.currentBackend ()) {
                    q = DynTensor.pack (Tensor.reshape (pq, [bEff, hQ, nQ, dK])),
                    k = DynTensor.pack (Tensor.reshape (pk, [bEff, hKv, nK, dK])),
                    v = DynTensor.pack (Tensor.reshape (pv, [bEff, hKv, nK, dV])),
                    mask = Option.map DynTensor.pack mask,
                    scale = scaleVal,
                    causal = causal
                  } of
                    SOME (dynO, dynLse) =>
                      let
                        val tO =
                          DynTensor.unpackExn dt dynO
                          handle TensorError.TensorError {message, ...} =>
                            NnError.dtypeError (opName, "backend sdpaForward O dtype mismatch: " ^ message)
                        val tL =
                          DynTensor.unpackExn dt dynLse
                          handle TensorError.TensorError {message, ...} =>
                            NnError.dtypeError (opName, "backend sdpaForward L dtype mismatch: " ^ message)
                        val expectedO4d = [bEff, hQ, nQ, dV]
                        val oShp = Tensor.shape tO
                        val () =
                          if oShp = expectedO4d orelse oShp = outShp then ()
                          else NnError.shapeError (opName, "backend sdpaForward O returned unexpected shape")
                        val () =
                          if Tensor.size tL = totalHeadsQ * nQ then ()
                          else NnError.shapeError (opName, "backend sdpaForward L returned unexpected shape")
                      in
                        (toF64Vec tO, toF64Vec tL)
                      end
                  | NONE => tiledForward ()
                else tiledForward ()

              val yOut = fromF64Vec (dt, outShp, oVec)

              fun pullback gO =
                let
                  val gOVec = toF64Vec gO
                  val dqArr = RealArray.array (bEff * hQ * nQ * dK, 0.0)
                  val dkArr = RealArray.array (bEff * hKv * nK * dK, 0.0)
                  val dvArr = RealArray.array (bEff * hKv * nK * dV, 0.0)
                  val dVec = RealArray.array (nQ, 0.0)
                  val pDropTile = RealArray.array (br * bc, 0.0)
                  val dsTile = RealArray.array (br * bc, 0.0)

                  fun bwdHead (b, hq) =
                    let
                      val hkv = hq div groupSize
                      val qHeadBase = (b * hQ + hq) * nQ * dK
                      val oHeadBase = (b * hQ + hq) * nQ * dV
                      val lHeadBase = (b * hQ + hq) * nQ
                      val kHeadBase = (b * hKv + hkv) * nK * dK
                      val vHeadBase = (b * hKv + hkv) * nK * dV
                      val mHeadBase = (b * hQ + hq) * nQ * nK
                      val dHeadBase = (b * hQ + hq) * nQ * nK

                      (* D_i = sum_d dO[i, d] * O[i, d] *)
                      fun compD qi =
                        if qi >= nQ then ()
                        else
                          let
                            val off = oHeadBase + qi * dV
                            fun sumD (d, acc) =
                              if d >= dV then acc
                              else
                                sumD (d + 1,
                                  acc + RealVector.sub (gOVec, off + d)
                                        * RealVector.sub (oVec, off + d))
                          in
                            RealArray.update (dVec, qi, sumD (0, 0.0));
                            compD (qi + 1)
                          end
                      val () = compD 0

                      fun loopQ qStart =
                        if qStart >= nQ then ()
                        else
                          let
                            val qEnd = Int.min (nQ, qStart + br)
                            val curBr = qEnd - qStart
                            fun loopK kStart =
                              if kStart >= nK then ()
                              else
                                let
                                  val kEnd = Int.min (nK, kStart + bc)
                                  val curBc = kEnd - kStart
                                in
                                  if canSkipTile (qStart, qEnd, kStart, kEnd) then
                                    loopK kEnd
                                  else
                                    let
                                      (* Recompute P_ij and dS_ij *)
                                      fun compTileR r =
                                        if r >= curBr then ()
                                        else
                                          let
                                            val qi = qStart + r
                                            val lse = RealVector.sub (lseVec, lHeadBase + qi)
                                            val dRow = RealArray.sub (dVec, qi)
                                            val qOff = qHeadBase + qi * dK
                                            val goOff = oHeadBase + qi * dV
                                            fun compTileC c =
                                              if c >= curBc then ()
                                              else
                                                let
                                                  val kj = kStart + c
                                                  val tIdx = r * curBc + c
                                                  val (pDropVal, dsVal) =
                                                    if Real.== (lse, Real.negInf) orelse not (isAllowed (qi, kj)) then
                                                      (0.0, 0.0)
                                                    else
                                                      let
                                                        val kOff = kHeadBase + kj * dK
                                                        fun dotQK (d, acc) =
                                                          if d >= dK then acc
                                                          else
                                                            dotQK (d + 1,
                                                              acc + RealVector.sub (qVec, qOff + d)
                                                                    * RealVector.sub (kVec, kOff + d))
                                                        val rawS = scaleVal * dotQK (0, 0.0)
                                                        val s =
                                                          case maskVecOpt of
                                                            NONE => rawS
                                                          | SOME mv => rawS + RealVector.sub (mv, mHeadBase + qi * nK + kj)
                                                      in
                                                        if Real.== (s, Real.negInf) then (0.0, 0.0)
                                                        else
                                                          let
                                                            val p = Math.exp (s - lse)
                                                            val keepMul =
                                                              if not useDrop then 1.0
                                                              else if dropKeep (dropSeed, dHeadBase + qi * nK + kj, keepProb) then
                                                                dropScale
                                                              else 0.0
                                                            val pDrop = p * keepMul
                                                            val vOff = vHeadBase + kj * dV
                                                            fun dotOV (d, acc) =
                                                              if d >= dV then acc
                                                              else
                                                                dotOV (d + 1,
                                                                  acc + RealVector.sub (gOVec, goOff + d)
                                                                        * RealVector.sub (vVec, vOff + d))
                                                            val dpRaw = dotOV (0, 0.0)
                                                            val dp = dpRaw * keepMul
                                                            val ds = p * (dp - dRow)
                                                          in
                                                            (pDrop, ds)
                                                          end
                                                      end
                                                in
                                                  RealArray.update (pDropTile, tIdx, pDropVal);
                                                  RealArray.update (dsTile, tIdx, dsVal);
                                                  compTileC (c + 1)
                                                end
                                          in
                                            compTileC 0;
                                            compTileR (r + 1)
                                          end
                                      val () = compTileR 0

                                      (* Accumulate dV_j += P_drop^T @ dO_i, dQ_i += scale * dS @ K_j, dK_j += scale * dS^T @ Q_i *)
                                      fun accumR r =
                                        if r >= curBr then ()
                                        else
                                          let
                                            val qi = qStart + r
                                            val qOff = qHeadBase + qi * dK
                                            val goOff = oHeadBase + qi * dV
                                            fun accumC c =
                                              if c >= curBc then ()
                                              else
                                                let
                                                  val kj = kStart + c
                                                  val tIdx = r * curBc + c
                                                  val pDrop = RealArray.sub (pDropTile, tIdx)
                                                  val ds = RealArray.sub (dsTile, tIdx)
                                                in
                                                  if not (Real.== (pDrop, 0.0)) then
                                                    let
                                                      val vOff = vHeadBase + kj * dV
                                                      fun addV d =
                                                        if d >= dV then ()
                                                        else
                                                          (RealArray.update (dvArr, vOff + d,
                                                             RealArray.sub (dvArr, vOff + d)
                                                             + pDrop * RealVector.sub (gOVec, goOff + d));
                                                           addV (d + 1))
                                                    in
                                                      addV 0
                                                    end
                                                  else ();
                                                  if not (Real.== (ds, 0.0)) then
                                                    let
                                                      val sDs = scaleVal * ds
                                                      val kOff = kHeadBase + kj * dK
                                                      fun addQK d =
                                                        if d >= dK then ()
                                                        else
                                                          (RealArray.update (dqArr, qOff + d,
                                                             RealArray.sub (dqArr, qOff + d)
                                                             + sDs * RealVector.sub (kVec, kOff + d));
                                                           RealArray.update (dkArr, kOff + d,
                                                             RealArray.sub (dkArr, kOff + d)
                                                             + sDs * RealVector.sub (qVec, qOff + d));
                                                           addQK (d + 1))
                                                    in
                                                      addQK 0
                                                    end
                                                  else ();
                                                  accumC (c + 1)
                                                end
                                          in
                                            accumC 0;
                                            accumR (r + 1)
                                          end
                                      val () = accumR 0
                                    in
                                      loopK kEnd
                                    end
                                end
                            val () = loopK 0
                          in
                            loopQ qEnd
                          end
                    in
                      loopQ 0
                    end

                  fun loopAllBwd (b, hq) =
                    if b >= bEff then ()
                    else if hq >= hQ then loopAllBwd (b + 1, 0)
                    else (bwdHead (b, hq); loopAllBwd (b, hq + 1))
                  val () = loopAllBwd (0, 0)
                in
                  [fromF64Vec (dt, qShp, RealArray.vector dqArr),
                   fromF64Vec (dt, kShp, RealArray.vector dkArr),
                   fromF64Vec (dt, vShp, RealArray.vector dvArr)]
                end
            in
              (yOut, pullback)
            end
          | _ => NnError.argError (opName, "internal arity"))
      } [q, k, v]
    end

  fun sdpa (opts : sdpa_opts) args : 'a A.var =
    sdpaCore (opts, NONE) args

  fun sdpaWithCtx (opts : sdpa_opts) (ctx : NnContext.t) args : 'a A.var * NnContext.t =
    if #dropoutP opts > 0.0 andalso NnContext.isTrain ctx then
      let
        val (gChild, ctx') = NnContext.splitRng ctx
        val (seedW, _) = Random.word64 gChild
      in
        (sdpaCore (opts, SOME seedW) args, ctx')
      end
    else
      (sdpaCore (opts, NONE) args, ctx)

  fun repeatKvHeads (groupSize : int, x : 'a A.var, bEff : int, hKv : int, nK : int, d : int)
    : 'a A.var =
    if groupSize = 1 then x
    else
      let
        val xExp = A.unsqueeze (x, 2) (* [B, hKv, 1, nK, d] *)
        val xBroad = A.broadcastTo (xExp, [bEff, hKv, groupSize, nK, d])
      in
        A.reshape (xBroad, [bEff, hKv * groupSize, nK, d])
      end

  fun sdpaNaive {scale, causal, slidingWindow} {q, k, v, mask} : 'a A.var =
    let
      val opName = "NnAttention.sdpaNaive"
      val () = checkFloat (opName, q)
      val () = checkSameDtype (opName, q, k)
      val () = checkSameDtype (opName, q, v)
      val () =
        case slidingWindow of
          NONE => ()
        | SOME w => if w <= 0 then NnError.argError (opName, "slidingWindow must be positive") else ()
      val qShp = A.shape q
      val kShp = A.shape k
      val vShp = A.shape v
      val (_, batchDims, bEff, hQ, hKv, nQ, nK, dK, dV) =
        parseQkvShapes (opName, qShp, kShp, vShp)
      val dt = A.dtype q
      val outShp = batchDims @ [hQ, nQ, dV]
      val scaleVal =
        case scale of
          SOME s =>
            if Real.isFinite s then s
            else NnError.argError (opName, "scale must be finite")
        | NONE => 1.0 / Math.sqrt (Real.fromInt dK)
      val mask4Opt =
        case mask of
          NONE => NONE
        | SOME m =>
            let
              val () =
                if D.id (Tensor.dtype m) = D.id dt then ()
                else NnError.dtypeError (opName, "mask dtype must match q dtype")
              val mBcast =
                Tensor.broadcastTo (m, batchDims @ [hQ, nQ, nK])
                handle TensorError.TensorError {message, ...} =>
                  NnError.shapeError (opName, "mask shape cannot broadcast to q/k: " ^ message)
            in
              SOME (Tensor.reshape (mBcast, [bEff, hQ, nQ, nK]))
            end
    in
      if bEff = 0 orelse nQ = 0 orelse nK = 0 then
        A.const (Tensor.zeros dt outShp)
      else
      let
      val groupSize = hQ div hKv
      val q4 = A.reshape (q, [bEff, hQ, nQ, dK])
      val k4 = repeatKvHeads (groupSize, A.reshape (k, [bEff, hKv, nK, dK]), bEff, hKv, nK, dK)
      val v4 = repeatKvHeads (groupSize, A.reshape (v, [bEff, hKv, nK, dV]), bEff, hKv, nK, dV)
      val scores = A.scale (scalarOf (dt, scaleVal), A.matmul (q4, A.transpose2d k4))
      val posOffset = Int.max (0, nK - nQ)
      val scoresMasked =
        if causal orelse Option.isSome slidingWindow then
          let
            val mArr = RealArray.array (nQ * nK, 0.0)
            fun fill (qi, kj) =
              if qi >= nQ then ()
              else if kj >= nK then fill (qi + 1, 0)
              else
                let
                  val posQ = posOffset + qi
                  val okC = (not causal) orelse (kj <= posQ)
                  val okW =
                    case slidingWindow of
                      NONE => true
                    | SOME w => kj >= posQ - w + 1
                in
                  if okC andalso okW then ()
                  else RealArray.update (mArr, qi * nK + kj, Real.negInf);
                  fill (qi, kj + 1)
                end
            val () = fill (0, 0)
            val mT = Tensor.cast dt (Tensor.fromRealVector ([1, 1, nQ, nK], RealArray.vector mArr))
          in
            A.add (scores, A.const mT)
          end
        else scores
      val scoresFinal =
        case mask4Opt of
          NONE => scoresMasked
        | SOME m4 => A.add (scoresMasked, A.const m4)
      val pScores = A.primal scoresFinal
      val rowHasValid =
        Tensor.any {axes = SOME [~1], keepdims = true}
          (Tensor.ne (pScores, Tensor.fullLike (pScores, scalarOf (dt, Real.negInf))))
      val allRowsValid =
        Tensor.item (Tensor.all {axes = NONE, keepdims = false} rowHasValid)
      val probs =
        if allRowsValid then
          A.softmax {axis = ~1} scoresFinal
        else
          let
            val rowValidMask = Tensor.broadcastTo (rowHasValid, Tensor.shape pScores)
            val zerosScores = A.const (Tensor.zerosLike pScores)
            val safeScores = A.whereOp (rowValidMask, scoresFinal, zerosScores)
            val probsRaw = A.softmax {axis = ~1} safeScores
          in
            A.whereOp (rowValidMask, probsRaw, zerosScores)
          end
      val out4 = A.matmul (probs, v4)
    in
      A.reshape (out4, outShp)
    end
    end

  (* ---- Rotary Position Embeddings (RoPE) ---- *)

  datatype rope_layout = Interleaved | SplitHalf

  datatype rope_scaling =
      Standard
    | LinearPI of real
    | NtkAware of real
    | YaRN of {factor : real, origMaxPos : int, betaFast : real,
               betaSlow : real, mscale : real}
    | Llama3 of {factor : real, lowFreqFactor : real, highFreqFactor : real,
                 origMaxPos : int}

  type rope_cache = {
    cos : RealVector.vector,
    sin : RealVector.vector,
    headDim : int,
    rotaryDim : int,
    maxSeqLen : int,
    layout : rope_layout,
    mscale : real
  }

  fun ropeCache {headDim : int, rotaryDim : int option, maxSeqLen : int,
                 base : real, layout : rope_layout, scaling : rope_scaling} : rope_cache =
    let
      val opName = "NnAttention.ropeCache"
      val rDim = case rotaryDim of NONE => headDim | SOME d => d
      val () =
        if headDim <= 0 orelse rDim <= 0 orelse rDim > headDim orelse rDim mod 2 <> 0 then
          NnError.argError (opName, "rotaryDim must be positive even and <= headDim")
        else if maxSeqLen <= 0 then
          NnError.argError (opName, "maxSeqLen must be positive")
        else if not (Real.isFinite base) orelse base <= 1.0 then
          NnError.argError (opName, "base must be finite and > 1.0")
        else ()
      val half = rDim div 2
      val rDimReal = Real.fromInt rDim
      val twoPi = 2.0 * Math.pi

      fun baseInvFreq (k : int, theta : real) : real =
        Math.pow (theta, ~(Real.fromInt (2 * k) / rDimReal))

      val (invFreqs, mscaleVal) =
        case scaling of
          Standard => (Vector.tabulate (half, fn k => baseInvFreq (k, base)), 1.0)
        | LinearPI factor =>
            if not (Real.isFinite factor) orelse factor <= 0.0 then
              NnError.argError (opName, "LinearPI factor must be positive")
            else
              (Vector.tabulate (half, fn k => baseInvFreq (k, base) / factor), 1.0)
        | NtkAware alpha =>
            if not (Real.isFinite alpha) orelse alpha <= 0.0 then
              NnError.argError (opName, "NtkAware alpha must be positive")
            else
              let
                val effBase =
                  if rDim > 2 then
                    base * Math.pow (alpha, rDimReal / Real.fromInt (rDim - 2))
                  else base * alpha
              in
                (Vector.tabulate (half, fn k => baseInvFreq (k, effBase)), 1.0)
              end
        | YaRN {factor, origMaxPos, betaFast, betaSlow, mscale} =>
            if not (Real.isFinite factor) orelse factor <= 0.0
               orelse origMaxPos <= 0
               orelse not (Real.isFinite betaFast) orelse betaFast <= 0.0
               orelse not (Real.isFinite betaSlow) orelse betaSlow <= 0.0
               orelse not (Real.isFinite mscale) then
              NnError.argError (opName, "invalid YaRN scaling parameters")
            else
              let
                val lnBase = Math.ln base
                val origR = Real.fromInt origMaxPos
                val low =
                  rDimReal * Math.ln (origR / (betaFast * twoPi)) / (2.0 * lnBase)
                val high =
                  rDimReal * Math.ln (origR / (betaSlow * twoPi)) / (2.0 * lnBase)
                val span = Real.max (high - low, 0.001)
                val vec =
                  Vector.tabulate (half, fn k =>
                    let
                      val f0 = baseInvFreq (k, base)
                      val ramp = Real.min (1.0, Real.max (0.0, (Real.fromInt k - low) / span))
                    in
                      (1.0 - ramp) * f0 + ramp * (f0 / factor)
                    end)
                val ms =
                  if factor <= 1.0 then 1.0
                  else if mscale > 0.0 then 0.1 * mscale * Math.ln factor + 1.0
                  else 0.1 * Math.ln factor + 1.0
              in
                (vec, ms)
              end
        | Llama3 {factor, lowFreqFactor, highFreqFactor, origMaxPos} =>
            if not (Real.isFinite factor) orelse factor <= 0.0
               orelse origMaxPos <= 0
               orelse not (Real.isFinite lowFreqFactor) orelse lowFreqFactor <= 0.0
               orelse not (Real.isFinite highFreqFactor) orelse highFreqFactor <= 0.0
               orelse highFreqFactor <= lowFreqFactor then
              NnError.argError (opName, "invalid Llama3 scaling parameters")
            else
              let
                val origR = Real.fromInt origMaxPos
                val lowWavelen = origR / lowFreqFactor
                val highWavelen = origR / highFreqFactor
                val vec =
                  Vector.tabulate (half, fn k =>
                    let
                      val f0 = baseInvFreq (k, base)
                      val wavelen = twoPi / f0
                    in
                      if wavelen < highWavelen then f0
                      else if wavelen > lowWavelen then f0 / factor
                      else
                        let
                          val smooth = (origR / wavelen - lowFreqFactor)
                                       / (highFreqFactor - lowFreqFactor)
                        in
                          (1.0 - smooth) * (f0 / factor) + smooth * f0
                        end
                    end)
              in
                (vec, 1.0)
              end

      val () = NnLimits.validateTensorSize NnLimits.defaultLimits [maxSeqLen, half] 8
      val cosArr = RealArray.array (maxSeqLen * half, 0.0)
      val sinArr = RealArray.array (maxSeqLen * half, 0.0)
      fun fillPos (p, k) =
        if p >= maxSeqLen then ()
        else if k >= half then fillPos (p + 1, 0)
        else
          let
            val ang = Real.fromInt p * Vector.sub (invFreqs, k)
            val idx = p * half + k
          in
            RealArray.update (cosArr, idx, Math.cos ang);
            RealArray.update (sinArr, idx, Math.sin ang);
            fillPos (p, k + 1)
          end
      val () = fillPos (0, 0)
    in
      {
        cos = RealArray.vector cosArr,
        sin = RealArray.vector sinArr,
        headDim = headDim,
        rotaryDim = rDim,
        maxSeqLen = maxSeqLen,
        layout = layout,
        mscale = mscaleVal
      }
    end

  fun ropeMscale (c : rope_cache) : real = #mscale c
  fun ropeLayout (c : rope_cache) : rope_layout = #layout c

  fun applyRopeCore (opName : string, cache : rope_cache, posVec : int vector,
                     seqAxisOpt : int option, x : 'a A.var) : 'a A.var =
    let
      val () = checkFloat (opName, x)
      val shp = A.shape x
      val rk = List.length shp
      val () =
        if rk < 2 then
          NnError.shapeError (opName, "applyRope requires rank >= 2, got " ^ Int.toString rk)
        else ()
      val seqAxis =
        case seqAxisOpt of
          NONE => rk - 2
        | SOME ax =>
            let val norm = if ax < 0 then rk + ax else ax
            in
              if norm < 0 orelse norm >= rk - 1 then
                NnError.argError (opName, "seqAxis must be in [0, rank - 2]")
              else norm
            end
      val dHead = List.nth (shp, rk - 1)
      val seqLen = List.nth (shp, seqAxis)
      val () =
        if dHead <> #headDim cache then
          NnError.shapeError (opName,
            "expected headDim " ^ Int.toString (#headDim cache) ^ ", got " ^ Int.toString dHead)
        else if Vector.length posVec <> seqLen then
          NnError.shapeError (opName,
            "positions length " ^ Int.toString (Vector.length posVec)
            ^ " does not match seqLen " ^ Int.toString seqLen)
        else ()
      val () =
        Vector.app (fn p =>
          if p < 0 orelse p >= #maxSeqLen cache then
            NnError.argError (opName,
              "RoPE position " ^ Int.toString p ^ " out of [0, "
              ^ Int.toString (#maxSeqLen cache) ^ ")")
          else ()) posVec

      val needPerm = seqAxis <> rk - 2
      val permTo =
        if not needPerm then []
        else
          let
            fun build i =
              if i >= rk then []
              else if i = seqAxis then build (i + 1)
              else if i = rk - 1 then seqAxis :: (rk - 1) :: []
              else i :: build (i + 1)
          in
            build 0
          end
      val permBack =
        if not needPerm then []
        else
          let
            val inv = Array.array (rk, 0)
            fun fill (idx, []) = ()
              | fill (idx, a :: rest) = (Array.update (inv, a, idx); fill (idx + 1, rest))
            val () = fill (0, permTo)
          in
            Array.foldr (op ::) [] inv
          end

      val xCanon = if needPerm then A.permute (x, permTo) else x
      val canonShp = A.shape xCanon
      val bEff = List.foldl (op * ) 1 (List.take (canonShp, rk - 2))
      val rDim = #rotaryDim cache
      val half = rDim div 2
      val cosVec = #cos cache
      val sinVec = #sin cache
      val isInterleaved =
        case #layout cache of Interleaved => true | SplitHalf => false

      fun rotateTensor (signSin : real, px : 'a Tensor.t) : 'a Tensor.t =
        let
          val dt = Tensor.dtype px
        in
          if bEff = 0 orelse seqLen = 0 then px
          else
            let
              val xv = toF64Vec px
              val outArr = RealArray.array (bEff * seqLen * dHead, 0.0)
              fun loop (b, s) =
                if b >= bEff then ()
                else if s >= seqLen then loop (b + 1, 0)
                else
                  let
                    val p = Vector.sub (posVec, s)
                    val trigBase = p * half
                    val xBase = (b * seqLen + s) * dHead
                    fun rotPair k =
                      if k >= half then ()
                      else
                        let
                          val c = RealVector.sub (cosVec, trigBase + k)
                          val sn = signSin * RealVector.sub (sinVec, trigBase + k)
                          val (i0, i1) =
                            if isInterleaved then (2 * k, 2 * k + 1)
                            else (k, k + half)
                          val x0 = RealVector.sub (xv, xBase + i0)
                          val x1 = RealVector.sub (xv, xBase + i1)
                        in
                          RealArray.update (outArr, xBase + i0, x0 * c - x1 * sn);
                          RealArray.update (outArr, xBase + i1, x0 * sn + x1 * c);
                          rotPair (k + 1)
                        end
                    fun copyTail d =
                      if d >= dHead then ()
                      else
                        (RealArray.update (outArr, xBase + d, RealVector.sub (xv, xBase + d));
                         copyTail (d + 1))
                  in
                    rotPair 0;
                    copyTail rDim;
                    loop (b, s + 1)
                  end
              val () = loop (0, 0)
            in
              fromF64Vec (dt, canonShp, RealArray.vector outArr)
            end
        end

      fun applyRotVar (signSin : real, vx : 'a A.var) : 'a A.var * ('a A.var -> 'a A.var list) =
        let
          val y =
            A.customVjp {
              forward = (fn [px] =>
                (rotateTensor (signSin, px), fn g => [rotateTensor (~signSin, g)])
                | _ => NnError.argError (opName, "internal arity"))
            } [vx]
        in
          (y, fn g => [A.customVjp {
            forward = (fn [pg] =>
              (rotateTensor (~signSin, pg), fn dx => [rotateTensor (signSin, dx)])
              | _ => NnError.argError (opName, "internal arity"))
          } [g]])
        end

      val yCanon =
        A.customVjpHigherOrder {
          forward = (fn [px] =>
            (rotateTensor (1.0, px), fn g => [rotateTensor (~1.0, g)])
            | _ => NnError.argError (opName, "internal arity")),
          forwardVar = SOME (fn [vx] => applyRotVar (1.0, vx)
                              | _ => NnError.argError (opName, "internal arity"))
        } [xCanon]
    in
      if needPerm then A.permute (yCanon, permBack) else yCanon
    end

  fun applyRope {cache : rope_cache, posOffset : int, seqAxis : int option}
      (x : 'a A.var) : 'a A.var =
    let
      val opName = "NnAttention.applyRope"
      val () =
        if posOffset < 0 then NnError.argError (opName, "posOffset must be >= 0")
        else ()
      val shp = A.shape x
      val rk = List.length shp
      val () =
        if rk < 2 then NnError.shapeError (opName, "applyRope requires rank >= 2")
        else ()
      val seqAx =
        case seqAxis of
          NONE => rk - 2
        | SOME ax => if ax < 0 then rk + ax else ax
      val seqLen =
        if seqAx < 0 orelse seqAx >= rk - 1 then
          NnError.argError (opName, "seqAxis out of range")
        else List.nth (shp, seqAx)
      val posVec = Vector.tabulate (seqLen, fn i => posOffset + i)
    in
      applyRopeCore (opName, cache, posVec, seqAxis, x)
    end

  fun applyRopePositions {cache : rope_cache, positions : Tensor.i64, seqAxis : int option}
      (x : 'a A.var) : 'a A.var =
    let
      val opName = "NnAttention.applyRopePositions"
      val () =
        if Tensor.rank positions <> 1 then
          NnError.shapeError (opName, "positions must be 1-D i64 tensor")
        else ()
      val p64 = Tensor.toVector (Tensor.contiguous positions)
      val posVec =
        Vector.tabulate (Vector.length p64, fn i =>
          Int64.toInt (Vector.sub (p64, i))
          handle Overflow => NnError.argError (opName, "RoPE position overflow"))
    in
      applyRopeCore (opName, cache, posVec, seqAxis, x)
    end

  (* ---- ALiBi, Sinusoidal & Learned Positional Encodings ---- *)

  fun alibiSlopes (numHeads : int) : real vector =
    let
      val opName = "NnAttention.alibiSlopes"
      val () =
        if numHeads <= 0 then NnError.argError (opName, "numHeads must be positive")
        else ()
      fun pow2Floor (n, p) = if p > n div 2 then p else pow2Floor (n, p * 2)
      val closestPow2 = pow2Floor (numHeads, 1)
      fun slopesPowerOf2 n =
        let
          val start = Math.pow (2.0, ~(Math.pow (2.0, ~(Math.ln (Real.fromInt n) / Math.ln 2.0 - 3.0))))
        in
          Vector.tabulate (n, fn i => Math.pow (start, Real.fromInt (i + 1)))
        end
    in
      if closestPow2 = numHeads then slopesPowerOf2 numHeads
      else
        let
          val baseSlopes = slopesPowerOf2 closestPow2
          val extraSlopes = slopesPowerOf2 (2 * closestPow2)
        in
          Vector.tabulate (numHeads, fn i =>
            if i < closestPow2 then Vector.sub (baseSlopes, i)
            else Vector.sub (extraSlopes, 2 * (i - closestPow2)))
        end
    end

  fun alibiBias (dt : 'a D.dtype) {numHeads : int, seqLenQ : int, seqLenK : int} : 'a Tensor.t =
    let
      val opName = "NnAttention.alibiBias"
      val () =
        if not (D.isFloat (D.id dt)) then
          NnError.dtypeError (opName, "expected float dtype")
        else if numHeads <= 0 orelse seqLenQ < 0 orelse seqLenK < 0 then
          NnError.argError (opName, "numHeads and sequence lengths must be valid")
        else ()
    in
      if seqLenQ = 0 orelse seqLenK = 0 then
        Tensor.zeros dt [1, numHeads, seqLenQ, seqLenK]
      else
        let
          val slopes = alibiSlopes numHeads
          val posOffset = Int.max (0, seqLenK - seqLenQ)
          val arr = RealArray.array (numHeads * seqLenQ * seqLenK, 0.0)
          fun fill (h, qi, kj) =
            if h >= numHeads then ()
            else if qi >= seqLenQ then fill (h + 1, 0, 0)
            else if kj >= seqLenK then fill (h, qi + 1, 0)
            else
              let
                val slope = Vector.sub (slopes, h)
                val dist = Real.fromInt (kj - (posOffset + qi))
                val idx = (h * seqLenQ + qi) * seqLenK + kj
              in
                RealArray.update (arr, idx, slope * dist);
                fill (h, qi, kj + 1)
              end
          val () = fill (0, 0, 0)
        in
          fromF64Vec (dt, [1, numHeads, seqLenQ, seqLenK], RealArray.vector arr)
        end
    end

  fun sinusoidalPosEnc (dt : 'a D.dtype) {maxLen : int, dModel : int} : 'a Tensor.t =
    let
      val opName = "NnAttention.sinusoidalPosEnc"
      val () =
        if not (D.isFloat (D.id dt)) then
          NnError.dtypeError (opName, "expected float dtype")
        else if maxLen <= 0 orelse dModel <= 0 then
          NnError.argError (opName, "maxLen and dModel must be positive")
        else ()
    in
      if dModel mod 2 = 0 then
        NnOps.sinusoidalPosEmb {maxLen = maxLen, dim = dModel, dtype = dt}
      else
      let
      val arr = RealArray.array (maxLen * dModel, 0.0)
      val dReal = Real.fromInt dModel
      val ln10000 = Math.ln 10000.0
      fun fill (pos, i) =
        if pos >= maxLen then ()
        else if i >= dModel then fill (pos + 1, 0)
        else
          let
            val pairIdx = (i div 2) * 2
            val divTerm = Math.exp (~(Real.fromInt pairIdx / dReal) * ln10000)
            val ang = Real.fromInt pos * divTerm
            val v = if i mod 2 = 0 then Math.sin ang else Math.cos ang
          in
            RealArray.update (arr, pos * dModel + i, v);
            fill (pos, i + 1)
          end
      val () = fill (0, 0)
    in
      fromF64Vec (dt, [maxLen, dModel], RealArray.vector arr)
    end
    end

  fun learnedPosEmb {maxLen : int, dModel : int} =
    NnLayer.embedding {numEmbeddings = maxLen, embeddingDim = dModel, paddingIdx = NONE}

  (* ---- Multi-Head / Grouped-Query Attention ---- *)

  type mha_config = {
    embedDim : int,
    numHeads : int,
    numKvHeads : int,
    bias : bool,
    causal : bool,
    dropoutP : real,
    slidingWindow : int option,
    rope : rope_cache option,
    useAlibi : bool
  }

  fun validateMhaCfg (opName : string, cfg : mha_config) : int =
    let
      val ed = #embedDim cfg
      val nh = #numHeads cfg
      val nkv = #numKvHeads cfg
      val () =
        if ed <= 0 orelse nh <= 0 orelse nkv <= 0 then
          NnError.argError (opName, "embedDim, numHeads, and numKvHeads must be positive")
        else if ed mod nh <> 0 then
          NnError.argError (opName, "embedDim must be divisible by numHeads")
        else if nh mod nkv <> 0 then
          NnError.argError (opName, "numHeads must be divisible by numKvHeads")
        else if not (Real.isFinite (#dropoutP cfg))
                orelse #dropoutP cfg < 0.0 orelse #dropoutP cfg >= 1.0 then
          NnError.argError (opName, "dropoutP must be in [0.0, 1.0)")
        else ()
    in
      ed div nh
    end

  fun multiHeadAttention (cfg : mha_config) =
    let
      val opName = "NnAttention.multiHeadAttention"
      val headDim = validateMhaCfg (opName, cfg)
      val ed = #embedDim cfg
      val nh = #numHeads cfg
      val nkv = #numKvHeads cfg
      val kvDim = nkv * headDim
      val qMod = NnLayer.linear {inFeatures = ed, outFeatures = ed, bias = #bias cfg}
      val kMod = NnLayer.linear {inFeatures = ed, outFeatures = kvDim, bias = #bias cfg}
      val vMod = NnLayer.linear {inFeatures = ed, outFeatures = kvDim, bias = #bias cfg}
      val oMod = NnLayer.linear {inFeatures = ed, outFeatures = ed, bias = #bias cfg}

      fun initFn dt g0 =
        let
          val (qp, (), g1) = #init qMod dt g0
          val (kp, (), g2) = #init kMod dt g1
          val (vp, (), g3) = #init vMod dt g2
          val (op_, (), g4) = #init oMod dt g3
          val pt =
            List.foldl ParamTree.merge ParamTree.empty [
              ParamTree.prefix "q_proj" qp,
              ParamTree.prefix "k_proj" kp,
              ParamTree.prefix "v_proj" vp,
              ParamTree.prefix "out_proj" op_
            ]
        in
          (pt, g4)
        end

      fun applyFn (vt, kvCacheOpt, ctx, {query, key, value, mask, posOffset}) =
        let
          val () = checkFloat (opName, query)
          val () = checkSameDtype (opName, query, key)
          val () = checkSameDtype (opName, query, value)
          val dt = A.dtype query
          val qShp = A.shape query
          val kShp = A.shape key
          val vShp = A.shape value
          val (was2d, bSz, lQ, qDim) =
            case qShp of
              [l, d] => (true, 1, l, d)
            | [b, l, d] => (false, b, l, d)
            | _ => NnError.shapeError (opName, "expected [B, L, D] or [L, D] query")
          val (kWas2d, kB, lK, kDim) =
            case kShp of
              [l, d] => (true, 1, l, d)
            | [b, l, d] => (false, b, l, d)
            | _ => NnError.shapeError (opName, "expected [B, L, D] or [L, D] key")
          val (vWas2d, vB, lV, vDim) =
            case vShp of
              [l, d] => (true, 1, l, d)
            | [b, l, d] => (false, b, l, d)
            | _ => NnError.shapeError (opName, "expected [B, L, D] or [L, D] value")
          val () =
            if was2d <> kWas2d orelse was2d <> vWas2d then
              NnError.shapeError (opName, "query, key, and value must have matching rank")
            else if qDim <> ed orelse kDim <> ed orelse vDim <> ed then
              NnError.shapeError (opName, "query/key/value feature dim must equal embedDim")
            else if kB <> bSz orelse vB <> bSz orelse lK <> lV then
              NnError.shapeError (opName, "query/key/value batch or kv sequence mismatch")
            else ()
          val qIn = if was2d then A.unsqueeze (query, 0) else query
          val kIn = if was2d then A.unsqueeze (key, 0) else key
          val vIn = if was2d then A.unsqueeze (value, 0) else value

          val (qProj, (), ctx1) = #apply qMod (ParamTree.subVarTree "q_proj" vt, (), ctx, qIn)
          val (kProj, (), ctx2) = #apply kMod (ParamTree.subVarTree "k_proj" vt, (), ctx1, kIn)
          val (vProj, (), ctx3) = #apply vMod (ParamTree.subVarTree "v_proj" vt, (), ctx2, vIn)

          val qHeads = A.permute (A.reshape (qProj, [bSz, lQ, nh, headDim]), [0, 2, 1, 3])
          val kHeads = A.permute (A.reshape (kProj, [bSz, lK, nkv, headDim]), [0, 2, 1, 3])
          val vHeads = A.permute (A.reshape (vProj, [bSz, lK, nkv, headDim]), [0, 2, 1, 3])

          val (qRot, kRot) =
            case #rope cfg of
              NONE => (qHeads, kHeads)
            | SOME rc =>
                (applyRope {cache = rc, posOffset = posOffset, seqAxis = NONE} qHeads,
                 applyRope {cache = rc, posOffset = posOffset, seqAxis = NONE} kHeads)

          val (kFull, vFull) =
            case kvCacheOpt of
              NONE => (kRot, vHeads)
            | SOME (kPrev, vPrev) =>
                let
                  val () =
                    if D.id (Tensor.dtype kPrev) <> D.id dt
                       orelse D.id (Tensor.dtype vPrev) <> D.id dt then
                      NnError.dtypeError (opName, "KV-cache dtype mismatch")
                    else ()
                  val prevLen =
                    case (Tensor.shape kPrev, Tensor.shape vPrev) of
                      ([kb, kh, kl, kd], [vb, vh, vl, vd]) =>
                        if kb <> bSz orelse vb <> bSz orelse kh <> nkv orelse vh <> nkv
                           orelse kd <> headDim orelse vd <> headDim orelse kl <> vl then
                          NnError.shapeError (opName, "KV-cache shape mismatch")
                        else kl
                    | _ => NnError.shapeError (opName, "KV-cache entries must be 4-D [B, H_kv, L, D]")
                  val () =
                    if prevLen + lK > #maxKvSeqLen NnLimits.defaultLimits then
                      NnError.limitError (opName, "KV-cache sequence length exceeds maxKvSeqLen")
                    else ()
                in
                  (A.concat {axis = 2} [A.const kPrev, kRot],
                   A.concat {axis = 2} [A.const vPrev, vHeads])
                end
          val totalK = List.nth (A.shape kFull, 2)
          val nextKv = SOME (A.primal kFull, A.primal vFull)

          val fullMaskOpt =
            if not (#useAlibi cfg) then mask
            else
              let
                val ab = alibiBias dt {numHeads = nh, seqLenQ = lQ, seqLenK = totalK}
              in
                case mask of
                  NONE => SOME ab
                | SOME m =>
                    let
                      val () =
                        if D.id (Tensor.dtype m) = D.id dt then ()
                        else NnError.dtypeError (opName, "mask dtype mismatch")
                    in
                      SOME (Tensor.add (m, ab)
                        handle TensorError.TensorError {message, ...} =>
                          NnError.shapeError (opName, "mask cannot broadcast with ALiBi bias: " ^ message))
                    end
              end

          val scaleOpt =
            case #rope cfg of
              NONE => NONE
            | SOME rc =>
                let val ms = #mscale rc
                in
                  if Real.== (ms, 1.0) then NONE
                  else SOME ((ms * ms) / Math.sqrt (Real.fromInt headDim))
                end

          val sdpaOpts : sdpa_opts = {
            scale = scaleOpt,
            causal = #causal cfg,
            slidingWindow = #slidingWindow cfg,
            dropoutP = #dropoutP cfg,
            blockSizeQ = NONE,
            blockSizeKv = NONE
          }
          val (attnOut, ctx4) =
            sdpaWithCtx sdpaOpts ctx3 {q = qRot, k = kFull, v = vFull, mask = fullMaskOpt}
          val merged = A.reshape (A.permute (attnOut, [0, 2, 1, 3]), [bSz, lQ, ed])
          val (projOut, (), ctx5) = #apply oMod (ParamTree.subVarTree "out_proj" vt, (), ctx4, merged)
          val finalOut = if was2d then A.squeeze (projOut, SOME [0]) else projOut
        in
          (finalOut, nextKv, ctx5)
        end
    in
      {init = initFn, apply = applyFn}
    end

  fun selfAttention (cfg : mha_config) : ('a, ('a Tensor.t * 'a Tensor.t) option) NnLayer.module =
    let
      val mha = multiHeadAttention cfg
    in
      {
        init = (fn dt => fn g =>
          let val (pt, g') = #init mha dt g
          in (pt, NONE, g') end),
        apply = (fn (vt, kvOpt, ctx, x) =>
          let
            val posOffset =
              case kvOpt of
                NONE => 0
              | SOME (kPrev, _) =>
                  case Tensor.shape kPrev of
                    [_, _, kl, _] => kl
                  | _ => NnError.shapeError ("NnAttention.selfAttention",
                           "KV-cache key must be 4-D [B, H_kv, L, D]")
            val (y, nextKv, ctx') =
              #apply mha (vt, kvOpt, ctx, {query = x, key = x, value = x, mask = NONE, posOffset = posOffset})
            val outState = if NnContext.isTrain ctx then NONE else nextKv
          in
            (y, outState, ctx')
          end)
      }
    end
end
