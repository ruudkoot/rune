(* Numerically stable neural-network loss functions (`MSE`, `L1`, `SmoothL1`,
   `Huber`, `BCE`, `BCEWithLogits`, `NLL`, `CrossEntropy`, `KLDiv`,
   `CosineEmbedding`, `TripletMargin`, `Focal`, and log-space `CTC`).

   Implements: NN_LOSS *)
structure NnLoss :> NN_LOSS =
struct
  structure A = Autograd
  structure D = TensorDtype

  datatype reduction = Mean | Sum | NoReduction

  fun scalarOf (dt : 'a D.dtype, r : real) : 'a =
    Tensor.item (Tensor.cast dt (Tensor.scalar D.f64 r))

  fun checkFloat (opName : string, x : 'a A.var) : unit =
    if D.isFloat (D.id (A.dtype x)) then ()
    else NnError.dtypeError (opName, "expected float tensor, got " ^ D.name (A.dtype x))

  fun checkSameShapeAndDtype (opName : string, a : 'a A.var, b : 'a A.var) : unit =
    let
      val () = checkFloat (opName, a)
      val () =
        if D.id (A.dtype a) = D.id (A.dtype b) then ()
        else NnError.dtypeError (opName, "dtype mismatch")
      val () =
        if A.shape a = A.shape b then ()
        else NnError.shapeError (opName, "shape mismatch")
    in
      ()
    end

  fun toF64Vec (x : 'a Tensor.t) : RealVector.vector =
    Tensor.toRealVector (Tensor.contiguous (Tensor.cast D.f64 x))

  fun fromF64Vec (dt : 'a D.dtype, shp : int list, v : RealVector.vector) : 'a Tensor.t =
    Tensor.cast dt (Tensor.fromRealVector (shp, v))

  fun applyReduction (red : reduction) (x : 'a A.var) : 'a A.var =
    case red of
      NoReduction => x
    | Sum => A.sum {axes = NONE, keepdims = false} x
    | Mean => A.mean {axes = NONE, keepdims = false} x

  fun mse (red : reduction) (pred : 'a A.var, target : 'a A.var) : 'a A.var =
    let
      val () = checkSameShapeAndDtype ("NnLoss.mse", pred, target)
      val diff = A.sub (pred, target)
    in
      applyReduction red (A.mul (diff, diff))
    end

  fun l1 (red : reduction) (pred : 'a A.var, target : 'a A.var) : 'a A.var =
    let
      val () = checkSameShapeAndDtype ("NnLoss.l1", pred, target)
    in
      applyReduction red (A.abs (A.sub (pred, target)))
    end

  fun smoothL1 {beta : real, reduction : reduction} (pred : 'a A.var, target : 'a A.var) : 'a A.var =
    let
      val opName = "NnLoss.smoothL1"
      val () = checkSameShapeAndDtype (opName, pred, target)
      val () =
        if not (Real.isFinite beta) orelse beta < 0.0 then
          NnError.argError (opName, "beta must be finite and non-negative")
        else ()
    in
      if Real.== (beta, 0.0) then l1 reduction (pred, target)
      else
        let
          val diff = A.sub (pred, target)
          val raw =
            A.customVjp {
              forward = (fn [pd] =>
                let
                  val dt = Tensor.dtype pd
                  val shp = Tensor.shape pd
                  val dv = toF64Vec pd
                  val n = RealVector.length dv
                  val outArr = RealArray.array (n, 0.0)
                  val halfBeta = 0.5 * beta
                  fun fwd i =
                    if i >= n then ()
                    else
                      let
                        val d = RealVector.sub (dv, i)
                        val ad = Real.abs d
                        val v = if ad < beta then 0.5 * d * d / beta else ad - halfBeta
                      in
                        RealArray.update (outArr, i, v);
                        fwd (i + 1)
                      end
                  val () = fwd 0
                  fun pullback gY =
                    let
                      val gv = toF64Vec gY
                      val gdArr = RealArray.array (n, 0.0)
                      fun bwd i =
                        if i >= n then ()
                        else
                          let
                            val d = RealVector.sub (dv, i)
                            val ad = Real.abs d
                            val g = RealVector.sub (gv, i)
                            val gradD =
                              if Real.isNan d then d
                              else if ad < beta then d / beta
                              else if d > 0.0 then 1.0
                              else if d < 0.0 then ~1.0
                              else 0.0
                          in
                            RealArray.update (gdArr, i, g * gradD);
                            bwd (i + 1)
                          end
                      val () = bwd 0
                    in
                      [fromF64Vec (dt, shp, RealArray.vector gdArr)]
                    end
                in
                  (fromF64Vec (dt, shp, RealArray.vector outArr), pullback)
                end
                | _ => NnError.argError (opName, "internal arity"))
            } [diff]
        in
          applyReduction reduction raw
        end
    end

  fun huber {delta : real, reduction : reduction} (pred : 'a A.var, target : 'a A.var) : 'a A.var =
    let
      val opName = "NnLoss.huber"
      val () = checkSameShapeAndDtype (opName, pred, target)
      val () =
        if not (Real.isFinite delta) orelse delta <= 0.0 then
          NnError.argError (opName, "delta must be finite and positive")
        else ()
      val dt = A.dtype pred
      val sl1 = smoothL1 {beta = delta, reduction = NoReduction} (pred, target)
    in
      applyReduction reduction (A.scale (scalarOf (dt, delta), sl1))
    end

  fun bce (red : reduction) (probs : 'a A.var, target : 'a A.var) : 'a A.var =
    let
      val opName = "NnLoss.bce"
      val () = checkSameShapeAndDtype (opName, probs, target)
      val dt = A.dtype probs
      val eps =
        case D.id dt of
          D.F64 => 1.0e~12
        | D.F32 => 1.0e~6
        | _ => 1.0e~4
      val clamped = A.clip {min = SOME (scalarOf (dt, eps)), max = SOME (scalarOf (dt, 1.0 - eps))} probs
      val ones = A.const (Tensor.onesLike (A.primal probs))
      val term1 = A.mul (target, A.ln clamped)
      val term2 = A.mul (A.sub (ones, target), A.ln (A.sub (ones, clamped)))
      val loss = A.neg (A.add (term1, term2))
    in
      applyReduction red loss
    end

  fun spReal (v : real) : real =
    if Real.isNan v then v
    else if Real.== (v, Real.negInf) then 0.0
    else if Real.== (v, Real.posInf) then Real.posInf
    else Real.max (v, 0.0) + Special.log1p (Math.exp (~(Real.abs v)))

  fun sigReal (v : real) : real =
    if Real.isNan v then v
    else if v >= 0.0 then 1.0 / (1.0 + Math.exp (~v))
    else let val ex = Math.exp v in ex / (1.0 + ex) end

  fun bceWithLogits {posWeight : 'a Tensor.t option, reduction : reduction}
      (logits : 'a A.var, target : 'a A.var) : 'a A.var =
    let
      val opName = "NnLoss.bceWithLogits"
      val () = checkSameShapeAndDtype (opName, logits, target)
      val dt = A.dtype logits
      val shp = A.shape logits
      val pwBOpt =
        case posWeight of
          NONE => NONE
        | SOME pw =>
            let
              val () =
                if D.id (Tensor.dtype pw) = D.id dt then ()
                else NnError.dtypeError (opName, "posWeight dtype mismatch")
              val pwB =
                Tensor.broadcastTo (pw, shp)
                handle TensorError.TensorError {message, ...} =>
                  NnError.shapeError (opName, "posWeight shape cannot broadcast: " ^ message)
            in
              SOME pwB
            end
      val pwVecOpt = Option.map toF64Vec pwBOpt
      val loss =
        A.customVjpHigherOrder {
          forward = (fn [px, py] =>
            let
              val xv = toF64Vec px
              val yv = toF64Vec py
              val n = RealVector.length xv
              val outArr = RealArray.array (n, 0.0)
              fun fwd i =
                if i >= n then ()
                else
                  let
                    val x = RealVector.sub (xv, i)
                    val y = RealVector.sub (yv, i)
                    val w = case pwVecOpt of NONE => 1.0 | SOME wv => RealVector.sub (wv, i)
                    val v =
                      if Real.isNan x orelse Real.isNan y orelse Real.isNan w then 0.0 / 0.0
                      else
                        let
                          val tPos = if Real.== (y, 0.0) then 0.0 else w * y * spReal (~x)
                          val tNeg = if Real.== (y, 1.0) then 0.0 else (1.0 - y) * spReal x
                        in
                          tPos + tNeg
                        end
                  in
                    RealArray.update (outArr, i, v);
                    fwd (i + 1)
                  end
              val () = fwd 0
              fun pullback gOut =
                let
                  val gv = toF64Vec gOut
                  val gxArr = RealArray.array (n, 0.0)
                  val gyArr = RealArray.array (n, 0.0)
                  fun bwd i =
                    if i >= n then ()
                    else
                      let
                        val x = RealVector.sub (xv, i)
                        val y = RealVector.sub (yv, i)
                        val w = case pwVecOpt of NONE => 1.0 | SOME wv => RealVector.sub (wv, i)
                        val g = RealVector.sub (gv, i)
                        val (dx, dy) =
                          if Real.isNan x orelse Real.isNan y orelse Real.isNan w then
                            (0.0 / 0.0, 0.0 / 0.0)
                          else
                            let
                              val dp = if Real.== (y, 0.0) then 0.0 else w * y * sigReal (~x)
                              val dn = if Real.== (y, 1.0) then 0.0 else (1.0 - y) * sigReal x
                            in
                              (dn - dp, w * spReal (~x) - spReal x)
                            end
                      in
                        RealArray.update (gxArr, i, g * dx);
                        RealArray.update (gyArr, i, g * dy);
                        bwd (i + 1)
                      end
                  val () = bwd 0
                in
                  [fromF64Vec (dt, shp, RealArray.vector gxArr),
                   fromF64Vec (dt, shp, RealArray.vector gyArr)]
                end
            in
              (fromF64Vec (dt, shp, RealArray.vector outArr), pullback)
            end
            | _ => NnError.argError (opName, "internal arity")),
          forwardVar = SOME (fn [vx, vy] =>
            let
              val ones = A.const (Tensor.onesLike (A.primal vx))
              val spNeg = A.softplus (A.neg vx)
              val spPos = A.softplus vx
              val sigNeg = A.sigmoid (A.neg vx)
              val sigPos = A.sigmoid vx
              val oneMinusY = A.sub (ones, vy)
              val (termPos, dxPos, dyPos) =
                case pwBOpt of
                  NONE => (A.mul (vy, spNeg), A.mul (vy, sigNeg), spNeg)
                | SOME pwB =>
                    let val pwV = A.const pwB
                    in (A.mul (pwV, A.mul (vy, spNeg)),
                        A.mul (pwV, A.mul (vy, sigNeg)),
                        A.mul (pwV, spNeg))
                    end
              val y = A.add (termPos, A.mul (oneMinusY, spPos))
              val dx = A.sub (A.mul (oneMinusY, sigPos), dxPos)
              val dy = A.sub (dyPos, spPos)
            in
              (y, fn g => [A.mul (g, dx), A.mul (g, dy)])
            end
            | _ => NnError.argError (opName, "internal arity"))
        } [logits, target]
    in
      applyReduction reduction loss
    end

  (* ---- NLL & CrossEntropy ---- *)

  fun resolveClassWeights (opName : string, dt : 'a D.dtype, cDim : int,
                           wOpt : 'a Tensor.t option) : RealVector.vector option =
    case wOpt of
      NONE => NONE
    | SOME w =>
        let
          val () =
            if D.id (Tensor.dtype w) = D.id dt then ()
            else NnError.dtypeError (opName, "classWeights dtype mismatch")
          val () =
            if Tensor.shape w = [cDim] then ()
            else NnError.shapeError (opName, "classWeights must have shape [" ^ Int.toString cDim ^ "]")
        in
          SOME (toF64Vec w)
        end

  fun nll {ignoreIndex : int option, weight : 'a Tensor.t option, reduction : reduction}
      (logProbs : 'a A.var, targets : Tensor.i64) : 'a A.var =
    let
      val opName = "NnLoss.nll"
      val () = checkFloat (opName, logProbs)
      val dt = A.dtype logProbs
      val lpShp = A.shape logProbs
      val tShp = Tensor.shape targets
      val lpRk = List.length lpShp
      val (was1d, nBatch, cDim, spatialSize, outShp) =
        case lpShp of
          [c] =>
            if tShp = [] then (true, 1, c, 1, [])
            else NnError.shapeError (opName, "1-D logProbs requires 0-D scalar target")
        | n :: c :: spatial =>
            if tShp = n :: spatial then (false, n, c, List.foldl (op * ) 1 spatial, tShp)
            else NnError.shapeError (opName, "targets shape does not match [N, ...spatial]")
        | _ => NnError.shapeError (opName, "logProbs must have rank >= 1")
      val () =
        if cDim <= 0 then NnError.shapeError (opName, "number of classes must be positive")
        else ()
      val wVecOpt = resolveClassWeights (opName, dt, cDim, weight)
      val tVec64 = Tensor.toVector (Tensor.contiguous targets)
      val totalSamples = nBatch * spatialSize
      val tgtArr =
        Array.tabulate (totalSamples, fn idx =>
          let
            val t =
              Int64.toInt (Vector.sub (tVec64, idx))
              handle Overflow => NnError.argError (opName, "target index overflow")
          in
            case ignoreIndex of
              SOME ign =>
                if t = ign then ~1
                else if t < 0 orelse t >= cDim then
                  NnError.argError (opName, "target index out of range [0, " ^ Int.toString cDim ^ ")")
                else t
            | NONE =>
                if t < 0 orelse t >= cDim then
                  NnError.argError (opName, "target index out of range [0, " ^ Int.toString cDim ^ ")")
                else t
          end)
      val _ = was1d
    in
      A.customVjp {
        forward = (fn [pLp] =>
          if totalSamples = 0 then
            let
              val emptyOut = case reduction of NoReduction => Tensor.zeros dt outShp | _ => Tensor.scalar dt (scalarOf (dt, 0.0))
            in
              (emptyOut, fn _ => [Tensor.zeros dt lpShp])
            end
          else
            let
              val lpVec = toF64Vec pLp
              val perSample = RealArray.array (totalSamples, 0.0)
              val wSumRef = ref 0.0
              fun comp (n, s) =
                if n >= nBatch then ()
                else if s >= spatialSize then comp (n + 1, 0)
                else
                  let
                    val sampleIdx = n * spatialSize + s
                    val cls = Array.sub (tgtArr, sampleIdx)
                  in
                    if cls < 0 then RealArray.update (perSample, sampleIdx, 0.0)
                    else
                      let
                        val w = case wVecOpt of NONE => 1.0 | SOME wv => RealVector.sub (wv, cls)
                        val lpIdx = (n * cDim + cls) * spatialSize + s
                        val l = ~w * RealVector.sub (lpVec, lpIdx)
                      in
                        wSumRef := !wSumRef + w;
                        RealArray.update (perSample, sampleIdx, l)
                      end;
                    comp (n, s + 1)
                  end
              val () = comp (0, 0)
              val wSum = !wSumRef
              val outT =
                case reduction of
                  NoReduction => fromF64Vec (dt, outShp, RealArray.vector perSample)
                | Sum =>
                    let
                      val total = RealArray.foldl (op +) 0.0 perSample
                    in
                      Tensor.scalar dt (scalarOf (dt, total))
                    end
                | Mean =>
                    let
                      val total = RealArray.foldl (op +) 0.0 perSample
                      val m = if Real.== (wSum, 0.0) then 0.0 else total / wSum
                    in
                      Tensor.scalar dt (scalarOf (dt, m))
                    end
              fun pullback gOut =
                let
                  val gLpArr = RealArray.array (nBatch * cDim * spatialSize, 0.0)
                  val gScalar =
                    case reduction of
                      NoReduction => 0.0
                    | _ => Tensor.item (Tensor.cast D.f64 gOut)
                  val gVec =
                    case reduction of
                      NoReduction => toF64Vec gOut
                    | _ => RealVector.fromList []
                  fun bwd (n, s) =
                    if n >= nBatch then ()
                    else if s >= spatialSize then bwd (n + 1, 0)
                    else
                      let
                        val sampleIdx = n * spatialSize + s
                        val cls = Array.sub (tgtArr, sampleIdx)
                      in
                        if cls >= 0 then
                          let
                            val w = case wVecOpt of NONE => 1.0 | SOME wv => RealVector.sub (wv, cls)
                            val g =
                              case reduction of
                                NoReduction => RealVector.sub (gVec, sampleIdx)
                              | Sum => gScalar
                              | Mean => if Real.== (wSum, 0.0) then 0.0 else gScalar / wSum
                            val lpIdx = (n * cDim + cls) * spatialSize + s
                          in
                            RealArray.update (gLpArr, lpIdx, ~w * g)
                          end
                        else ();
                        bwd (n, s + 1)
                      end
                  val () = bwd (0, 0)
                in
                  [fromF64Vec (dt, lpShp, RealArray.vector gLpArr)]
                end
            in
              (outT, pullback)
            end
          | _ => NnError.argError (opName, "internal arity"))
      } [logProbs]
    end

  fun crossEntropy {labelSmoothing : real, ignoreIndex : int option,
                    classWeights : 'a Tensor.t option, reduction : reduction}
      (logits : 'a A.var, targets : Tensor.i64) : 'a A.var =
    let
      val opName = "NnLoss.crossEntropy"
      val () = checkFloat (opName, logits)
      val () =
        if not (Real.isFinite labelSmoothing) orelse labelSmoothing < 0.0 orelse labelSmoothing > 1.0 then
          NnError.argError (opName, "labelSmoothing must be in [0.0, 1.0]")
        else ()
      val dt = A.dtype logits
      val shp = A.shape logits
      val rk = List.length shp
      val classAxis = if rk = 1 then 0 else 1
      val cDim =
        if rk < 1 then NnError.shapeError (opName, "logits must have rank >= 1")
        else List.nth (shp, classAxis)
      val logProbs = A.logSoftmax {axis = classAxis} logits
    in
      if Real.== (labelSmoothing, 0.0) then
        nll {ignoreIndex = ignoreIndex, weight = classWeights, reduction = reduction} (logProbs, targets)
      else
        let
          val wVecOpt = resolveClassWeights (opName, dt, cDim, classWeights)
          val nllLoss =
            nll {ignoreIndex = ignoreIndex, weight = classWeights, reduction = NoReduction}
                (logProbs, targets)
          val lpWeighted =
            case classWeights of
              NONE => logProbs
            | SOME cw =>
                let
                  val wShp =
                    if rk = 1 then [cDim]
                    else 1 :: cDim :: List.tabulate (rk - 2, fn _ => 1)
                in
                  A.mul (logProbs, A.const (Tensor.reshape (cw, wShp)))
                end
          val smoothLoss = A.neg (A.mean {axes = SOME [classAxis], keepdims = false} lpWeighted)
          val tVec64 = Tensor.toVector (Tensor.contiguous targets)
          val totalSamples = Tensor.size targets
          val meanClassW =
            case wVecOpt of
              NONE => 1.0
            | SOME wv =>
                let
                  val s = RealVector.foldl (op +) 0.0 wv
                in
                  s / Real.fromInt cDim
                end
          val activeBoolArr = Array.array (totalSamples, true)
          val wSumRef = ref 0.0
          val () =
            let
              fun scan i =
                if i >= totalSamples then ()
                else
                  let
                    val t =
                      Int64.toInt (Vector.sub (tVec64, i))
                      handle Overflow => NnError.argError (opName, "target index overflow")
                    val ignored = case ignoreIndex of SOME ign => t = ign | NONE => false
                  in
                    if ignored then Array.update (activeBoolArr, i, false)
                    else
                      let
                        val w =
                          case wVecOpt of
                            NONE => 1.0
                          | SOME wv =>
                              if t >= 0 andalso t < cDim then RealVector.sub (wv, t) else 1.0
                        val effW = (1.0 - labelSmoothing) * w + labelSmoothing * meanClassW
                      in
                        wSumRef := !wSumRef + effW
                      end;
                    scan (i + 1)
                  end
            in
              scan 0
            end
          val outShp = Tensor.shape targets
          val activeBoolMask =
            Tensor.fromVector D.bool (outShp, Array.vector activeBoolArr)
          val zerosOut = A.const (Tensor.zeros dt outShp)
          val maskedSmooth = A.whereOp (activeBoolMask, smoothLoss, zerosOut)
          val combined =
            A.add (A.scale (scalarOf (dt, 1.0 - labelSmoothing), nllLoss),
                   A.scale (scalarOf (dt, labelSmoothing), maskedSmooth))
        in
          case reduction of
            NoReduction => combined
          | Sum => A.sum {axes = NONE, keepdims = false} combined
          | Mean =>
              let val wSum = !wSumRef
              in
                if Real.== (wSum, 0.0) then A.const (Tensor.scalar dt (scalarOf (dt, 0.0)))
                else A.scale (scalarOf (dt, 1.0 / wSum), A.sum {axes = NONE, keepdims = false} combined)
              end
        end
    end

  fun klDiv {logTarget : bool, reduction : reduction}
      (inputLogProbs : 'a A.var, target : 'a A.var) : 'a A.var =
    let
      val opName = "NnLoss.klDiv"
      val () = checkSameShapeAndDtype (opName, inputLogProbs, target)
      val pt = A.primal target
      val zeros = A.const (Tensor.zerosLike pt)
      val loss =
        if logTarget then
          let
            val dt = A.dtype target
            val negInfT = Tensor.fullLike (pt, scalarOf (dt, Real.negInf))
            val activeMask = Tensor.ne (pt, negInfT)
            val safeT = A.whereOp (activeMask, target, zeros)
            val safeIn = A.whereOp (activeMask, inputLogProbs, zeros)
            val raw = A.mul (A.exp safeT, A.sub (safeT, safeIn))
          in
            A.whereOp (activeMask, raw, zeros)
          end
        else
          let
            val posMask =
              Tensor.logicalOr (Tensor.gt (pt, Tensor.zerosLike pt), Tensor.isNan pt)
            val safeT = A.whereOp (posMask, target, A.const (Tensor.onesLike pt))
            val safeIn = A.whereOp (posMask, inputLogProbs, zeros)
            val raw = A.mul (safeT, A.sub (A.ln safeT, safeIn))
          in
            A.whereOp (posMask, raw, zeros)
          end
    in
      applyReduction reduction loss
    end

  fun cosineEmbedding {margin : real, reduction : reduction}
      {x1 : 'a A.var, x2 : 'a A.var, target : 'a Tensor.t} : 'a A.var =
    let
      val opName = "NnLoss.cosineEmbedding"
      val () = checkSameShapeAndDtype (opName, x1, x2)
      val () =
        if not (Real.isFinite margin) orelse margin < ~1.0 orelse margin > 1.0 then
          NnError.argError (opName, "margin must be in [-1.0, 1.0]")
        else ()
      val dt = A.dtype x1
      val shp = A.shape x1
      val rk = List.length shp
      val (was1d, expectedTShp) =
        case shp of
          [_] => (true, [])
        | [n, _] => (false, [n])
        | _ => NnError.shapeError (opName, "x1 and x2 must be 1-D [D] or 2-D [N, D]")
      val () =
        if D.id (Tensor.dtype target) <> D.id dt then
          NnError.dtypeError (opName, "target dtype must match x1")
        else if Tensor.shape target <> expectedTShp then
          NnError.shapeError (opName, "target shape mismatch")
        else ()
      val () =
        RealVector.app (fn v =>
          if Real.== (v, 1.0) orelse Real.== (v, ~1.0) then ()
          else NnError.argError (opName, "cosineEmbedding target entries must be 1.0 or -1.0"))
          (toF64Vec target)
      val _ = was1d
      val (epsVal, epsSqVal) =
        case D.id dt of
          D.F64 => (1.0e~12, 1.0e~24)
        | D.F32 => (1.0e~8, 1.0e~16)
        | _ => (1.0e~3, 1.0e~6)
      val epsC = A.const (Tensor.scalar dt (scalarOf (dt, epsVal)))
      val epsSqC = A.const (Tensor.scalar dt (scalarOf (dt, epsSqVal)))
      val featAx = rk - 1
      val dot = A.sum {axes = SOME [featAx], keepdims = false} (A.mul (x1, x2))
      val n1 = A.maximum (epsC, A.sqrt (A.add (epsSqC, A.sum {axes = SOME [featAx], keepdims = false} (A.mul (x1, x1)))))
      val n2 = A.maximum (epsC, A.sqrt (A.add (epsSqC, A.sum {axes = SOME [featAx], keepdims = false} (A.mul (x2, x2)))))
      val cosSim = A.divOp (dot, A.mul (n1, n2))
      val ones = A.const (Tensor.onesLike (A.primal cosSim))
      val posLoss = A.sub (ones, cosSim)
      val negLoss = A.relu (A.sub (cosSim, A.const (Tensor.full dt (expectedTShp, scalarOf (dt, margin)))))
      val isPos = Tensor.gt (target, Tensor.zerosLike target)
      val perSample = A.whereOp (isPos, posLoss, negLoss)
    in
      applyReduction reduction perSample
    end

  fun tripletMargin {margin : real, p : real, eps : real, swap : bool, reduction : reduction}
      {anchor : 'a A.var, positive : 'a A.var, negative : 'a A.var} : 'a A.var =
    let
      val opName = "NnLoss.tripletMargin"
      val () = checkSameShapeAndDtype (opName, anchor, positive)
      val () = checkSameShapeAndDtype (opName, anchor, negative)
      val () =
        if not (Real.isFinite margin) orelse not (Real.isFinite p) orelse p <= 0.0
           orelse not (Real.isFinite eps) orelse eps < 0.0 then
          NnError.argError (opName, "invalid margin/p/eps")
        else ()
      val dt = A.dtype anchor
      val shp = A.shape anchor
      val rk = List.length shp
      val () = if rk < 1 then NnError.shapeError (opName, "expected rank >= 1") else ()
      val ax = rk - 1
      fun dist (a, b) =
        let
          val diff = A.sub (a, b)
          val epsC = A.const (Tensor.scalar dt (scalarOf (dt, eps)))
          val epsSqC = A.const (Tensor.scalar dt (scalarOf (dt, eps * eps)))
        in
          if Real.== (p, 2.0) then
            let
              val sumSq = A.sum {axes = SOME [ax], keepdims = false} (A.mul (diff, diff))
            in
              if Real.== (eps, 0.0) then
                let
                  val pSq = A.primal sumSq
                  val posM = Tensor.gt (pSq, Tensor.zerosLike pSq)
                  val safeSq = A.whereOp (posM, sumSq, A.const (Tensor.onesLike pSq))
                in
                  A.whereOp (posM, A.sqrt safeSq, A.const (Tensor.zerosLike pSq))
                end
              else A.sqrt (A.add (sumSq, epsSqC))
            end
          else if Real.== (p, 1.0) then
            A.sum {axes = SOME [ax], keepdims = false} (A.abs diff)
          else
            let
              val d = A.abs diff
              val pC = A.const (Tensor.scalar dt (scalarOf (dt, p)))
              val invPC = A.const (Tensor.scalar dt (scalarOf (dt, 1.0 / p)))
              val sumP = A.sum {axes = SOME [ax], keepdims = false} (A.pow (A.add (d, epsC), pC))
            in
              if Real.== (eps, 0.0) then
                let
                  val pS = A.primal sumP
                  val posM = Tensor.gt (pS, Tensor.zerosLike pS)
                  val safeS = A.whereOp (posM, sumP, A.const (Tensor.onesLike pS))
                in
                  A.whereOp (posM, A.pow (safeS, invPC), A.const (Tensor.zerosLike pS))
                end
              else A.pow (A.add (sumP, epsC), invPC)
            end
        end
      val dAp = dist (anchor, positive)
      val dAn0 = dist (anchor, negative)
      val dAn = if swap then A.minimum (dAn0, dist (positive, negative)) else dAn0
      val margC = A.const (Tensor.scalar dt (scalarOf (dt, margin)))
      val perSample = A.relu (A.add (A.sub (dAp, dAn), margC))
    in
      applyReduction reduction perSample
    end

  fun focal {alpha : real option, gamma : real, reduction : reduction}
      (logits : 'a A.var, targets : Tensor.i64) : 'a A.var =
    let
      val opName = "NnLoss.focal"
      val () = checkFloat (opName, logits)
      val () =
        if not (Real.isFinite gamma) orelse gamma < 0.0 then
          NnError.argError (opName, "gamma must be finite and non-negative")
        else ()
      val () =
        case alpha of
          NONE => ()
        | SOME a =>
            if not (Real.isFinite a) orelse a < 0.0 then
              NnError.argError (opName, "alpha must be finite and non-negative")
            else ()
      val dt = A.dtype logits
      val shp = A.shape logits
      val (nBatch, cDim) =
        case shp of
          [n, c] => (n, c)
        | _ => NnError.shapeError (opName, "focal expects 2-D [N, C] logits")
      val () =
        if cDim <= 0 then NnError.shapeError (opName, "number of classes must be positive")
        else if Tensor.shape targets <> [nBatch] then
          NnError.shapeError (opName, "targets must have shape [N]")
        else ()
      val tVec64 = Tensor.toVector (Tensor.contiguous targets)
      val tVec =
        Vector.tabulate (nBatch, fn i =>
          let
            val t =
              Int64.toInt (Vector.sub (tVec64, i))
              handle Overflow => NnError.argError (opName, "target index overflow")
          in
            if t < 0 orelse t >= cDim then
              NnError.argError (opName, "target index out of range")
            else t
          end)
      val alphaScale = case alpha of NONE => 1.0 | SOME a => a
      val raw =
        A.customVjp {
          forward = (fn [pLogits] =>
            if nBatch = 0 then
              (Tensor.zeros dt [0], fn _ => [Tensor.zeros dt shp])
            else
              let
                val pLogSm = Tensor.logSoftmax {axis = 1} pLogits
                val lpVec = toF64Vec pLogSm
                val lossArr = RealArray.array (nBatch, 0.0)
                val dLogPtArr = RealArray.array (nBatch, 0.0)
                fun fwd i =
                  if i >= nBatch then ()
                  else
                    let
                      val t = Vector.sub (tVec, i)
                      val logPt = RealVector.sub (lpVec, i * cDim + t)
                      val (lv, dlp) =
                        if Real.isNan logPt then (logPt, logPt)
                        else if Real.== (gamma, 0.0) then
                          (~alphaScale * logPt, ~alphaScale)
                        else
                          let
                            val oneMinusPt = ~(Special.expm1 logPt)
                          in
                            if Real.== (oneMinusPt, 0.0) orelse Real.== (logPt, 0.0) then
                              (0.0, 0.0)
                            else
                              let
                                val pt = Math.exp logPt
                                val modF = Math.pow (oneMinusPt, gamma)
                                val ptLogPt = if Real.== (pt, 0.0) then 0.0 else pt * logPt
                                val dCore =
                                  ~modF + gamma * Math.pow (oneMinusPt, gamma - 1.0) * ptLogPt
                              in
                                (~alphaScale * modF * logPt, alphaScale * dCore)
                              end
                          end
                    in
                      RealArray.update (lossArr, i, lv);
                      RealArray.update (dLogPtArr, i, dlp);
                      fwd (i + 1)
                    end
                val () = fwd 0
                fun pullback gOut =
                  let
                    val gv = toF64Vec gOut
                    val gLogitsArr = RealArray.array (nBatch * cDim, 0.0)
                    fun bwdRow i =
                      if i >= nBatch then ()
                      else
                        let
                          val t = Vector.sub (tVec, i)
                          val scaleI = RealVector.sub (gv, i) * RealArray.sub (dLogPtArr, i)
                          val base = i * cDim
                          fun bwdCol j =
                            if j >= cDim then ()
                            else
                              let
                                val p = Math.exp (RealVector.sub (lpVec, base + j))
                                val ind = if j = t then 1.0 else 0.0
                              in
                                RealArray.update (gLogitsArr, base + j, scaleI * (ind - p));
                                bwdCol (j + 1)
                              end
                        in
                          bwdCol 0;
                          bwdRow (i + 1)
                        end
                    val () = bwdRow 0
                  in
                    [fromF64Vec (dt, shp, RealArray.vector gLogitsArr)]
                  end
              in
                (fromF64Vec (dt, [nBatch], RealArray.vector lossArr), pullback)
              end
            | _ => NnError.argError (opName, "internal arity"))
        } [logits]
    in
      if nBatch = 0 then
        case reduction of
          NoReduction => raw
        | _ => A.const (Tensor.scalar dt (scalarOf (dt, 0.0)))
      else
        applyReduction reduction raw
    end

  (* ---- Exact Log-Space Forward-Backward CTC Loss ---- *)

  fun logAddExp (a : real, b : real) : real =
    if Real.== (a, Real.negInf) then b
    else if Real.== (b, Real.negInf) then a
    else if a >= b then a + Special.log1p (Math.exp (b - a))
    else b + Special.log1p (Math.exp (a - b))

  fun logAddExp3 (a : real, b : real, c : real) : real =
    logAddExp (logAddExp (a, b), c)

  fun ctc {blank : int, zeroInfinity : bool, reduction : reduction}
      {logProbs : 'a A.var, targets : int vector list,
       inputLengths : int vector, targetLengths : int vector} : 'a A.var =
    let
      val opName = "NnLoss.ctc"
      val () = checkFloat (opName, logProbs)
      val dt = A.dtype logProbs
      val lpShp = A.shape logProbs
      val (tMax, nBatch, nClasses) =
        case lpShp of
          [t, b, c] => (t, b, c)
        | _ => NnError.shapeError (opName, "logProbs must be 3-D [T, B, C]")
      val () =
        if blank < 0 orelse blank >= nClasses then
          NnError.argError (opName, "blank index out of [0, C)")
        else if List.length targets <> nBatch
                orelse Vector.length inputLengths <> nBatch
                orelse Vector.length targetLengths <> nBatch then
          NnError.shapeError (opName, "batch size mismatch across targets/lengths")
        else ()
      val () =
        ListPair.app (fn (tgt, (inL, tgtL)) =>
          if inL < 0 orelse inL > tMax then
            NnError.argError (opName, "inputLength out of [0, T]")
          else if tgtL < 0 orelse tgtL > Vector.length tgt then
            NnError.argError (opName, "targetLength exceeds target vector length")
          else
            let
              fun chk i =
                if i >= tgtL then ()
                else
                  let val sym = Vector.sub (tgt, i)
                  in
                    if sym < 0 orelse sym >= nClasses orelse sym = blank then
                      NnError.argError (opName, "invalid target symbol or blank in target")
                    else chk (i + 1)
                  end
            in
              chk 0
            end)
          (targets, List.tabulate (nBatch, fn b =>
            (Vector.sub (inputLengths, b), Vector.sub (targetLengths, b))))
    in
      A.customVjp {
        forward = (fn [pLogits] =>
          let
            (* Renormalize along class axis via logSoftmax so inputs & gradients are invariant & exact *)
            val pLogSm = Tensor.logSoftmax {axis = 2} pLogits
            val lpVec = toF64Vec pLogSm
            val targetsVec = Vector.fromList targets
            val losses = RealArray.array (nBatch, 0.0)
            val gradLpArr = RealArray.array (tMax * nBatch * nClasses, 0.0)

            fun runBatch b =
              let
                val tLen = Vector.sub (inputLengths, b)
                val uLen = Vector.sub (targetLengths, b)
                val tgt = Vector.sub (targetsVec, b)
                val sLen = 2 * uLen + 1
                val lPrime =
                  Vector.tabulate (sLen, fn s =>
                    if s mod 2 = 0 then blank else Vector.sub (tgt, s div 2))
                fun lpAt (t, k) = RealVector.sub (lpVec, (t * nBatch + b) * nClasses + k)
                fun addGrad (t, k, delta) =
                  let val idx = (t * nBatch + b) * nClasses + k
                  in RealArray.update (gradLpArr, idx, RealArray.sub (gradLpArr, idx) + delta) end
              in
                if tLen = 0 orelse uLen = 0 andalso tLen < 1 then
                  if zeroInfinity then RealArray.update (losses, b, 0.0)
                  else RealArray.update (losses, b, Real.posInf)
                else
                  let
                    val alpha = RealArray.array (tLen * sLen, Real.negInf)
                    val beta = RealArray.array (tLen * sLen, Real.negInf)
                    fun getA (t, s) = RealArray.sub (alpha, t * sLen + s)
                    fun setA (t, s, v) = RealArray.update (alpha, t * sLen + s, v)
                    fun getB (t, s) = RealArray.sub (beta, t * sLen + s)
                    fun setB (t, s, v) = RealArray.update (beta, t * sLen + s, v)

                    (* Forward pass *)
                    val () = setA (0, 0, lpAt (0, blank))
                    val () =
                      if sLen > 1 then setA (0, 1, lpAt (0, Vector.sub (lPrime, 1)))
                      else ()
                    fun fwdT t =
                      if t >= tLen then ()
                      else
                        let
                          fun fwdS s =
                            if s >= sLen then ()
                            else
                              let
                                val sym = Vector.sub (lPrime, s)
                                val a0 = getA (t - 1, s)
                                val a1 = if s >= 1 then getA (t - 1, s - 1) else Real.negInf
                                val a2 =
                                  if s >= 2 andalso sym <> blank
                                     andalso sym <> Vector.sub (lPrime, s - 2) then
                                    getA (t - 1, s - 2)
                                  else Real.negInf
                                val v = lpAt (t, sym) + logAddExp3 (a0, a1, a2)
                              in
                                setA (t, s, v);
                                fwdS (s + 1)
                              end
                        in
                          fwdS 0;
                          fwdT (t + 1)
                        end
                    val () = fwdT 1

                    val logZ =
                      if sLen = 1 then getA (tLen - 1, 0)
                      else logAddExp (getA (tLen - 1, sLen - 1), getA (tLen - 1, sLen - 2))
                  in
                    if Real.isNan logZ then
                      let
                        val nanV = 0.0 / 0.0
                        fun setNanGrad (t, k) =
                          if t >= tLen then ()
                          else if k >= nClasses then setNanGrad (t + 1, 0)
                          else
                            (RealArray.update (gradLpArr, (t * nBatch + b) * nClasses + k, nanV);
                             setNanGrad (t, k + 1))
                      in
                        RealArray.update (losses, b, nanV);
                        setNanGrad (0, 0)
                      end
                    else if not (Real.isFinite logZ) then
                      RealArray.update (losses, b, if zeroInfinity then 0.0 else Real.posInf)
                    else
                      let
                        (* Backward pass *)
                        val () = setB (tLen - 1, sLen - 1, 0.0)
                        val () = if sLen > 1 then setB (tLen - 1, sLen - 2, 0.0) else ()
                        fun bwdT t =
                          if t < 0 then ()
                          else
                            let
                              fun bwdS s =
                                if s >= sLen then ()
                                else
                                  let
                                    val sym = Vector.sub (lPrime, s)
                                    val b0 = getB (t + 1, s) + lpAt (t + 1, sym)
                                    val b1 =
                                      if s + 1 < sLen then
                                        getB (t + 1, s + 1) + lpAt (t + 1, Vector.sub (lPrime, s + 1))
                                      else Real.negInf
                                    val b2 =
                                      if s + 2 < sLen andalso sym <> blank
                                         andalso sym <> Vector.sub (lPrime, s + 2) then
                                        getB (t + 1, s + 2) + lpAt (t + 1, Vector.sub (lPrime, s + 2))
                                      else Real.negInf
                                  in
                                    setB (t, s, logAddExp3 (b0, b1, b2));
                                    bwdS (s + 1)
                                  end
                            in
                              bwdS 0;
                              bwdT (t - 1)
                            end
                        val () = bwdT (tLen - 2)

                        val () = RealArray.update (losses, b, ~logZ)

                        (* Gradient d(-log Z)/d(logit_{t, b, k}) = exp(log_p_{t, k}) - exp(lse_{t, k} - logZ) *)
                        val lseClass = RealArray.array (nClasses, Real.negInf)
                        fun gradT t =
                          if t >= tLen then ()
                          else
                            let
                              fun clearK k =
                                if k >= nClasses then ()
                                else (RealArray.update (lseClass, k, Real.negInf); clearK (k + 1))
                              val () = clearK 0
                              fun accumS s =
                                if s >= sLen then ()
                                else
                                  let
                                    val k = Vector.sub (lPrime, s)
                                    val ab = getA (t, s) + getB (t, s)
                                  in
                                    RealArray.update (lseClass, k,
                                      logAddExp (RealArray.sub (lseClass, k), ab));
                                    accumS (s + 1)
                                  end
                              val () = accumS 0
                              fun writeK k =
                                if k >= nClasses then ()
                                else
                                  let
                                    val p = Math.exp (lpAt (t, k))
                                    val post =
                                      let val lse = RealArray.sub (lseClass, k)
                                      in if Real.== (lse, Real.negInf) then 0.0 else Math.exp (lse - logZ) end
                                  in
                                    addGrad (t, k, p - post);
                                    writeK (k + 1)
                                  end
                            in
                              writeK 0;
                              gradT (t + 1)
                            end
                      in
                        gradT 0
                      end
                  end
              end

            fun loopB b = if b >= nBatch then () else (runBatch b; loopB (b + 1))
            val () = loopB 0

            val outT =
              case reduction of
                NoReduction => fromF64Vec (dt, [nBatch], RealArray.vector losses)
              | Sum =>
                  let val s = RealArray.foldl (op +) 0.0 losses
                  in Tensor.scalar dt (scalarOf (dt, s)) end
              | Mean =>
                  let
                    val sumScaled =
                      let
                        fun go (b, acc) =
                          if b >= nBatch then acc
                          else
                            let
                              val u = Real.fromInt (Int.max (1, Vector.sub (targetLengths, b)))
                            in
                              go (b + 1, acc + RealArray.sub (losses, b) / u)
                            end
                      in
                        go (0, 0.0)
                      end
                    val m = if nBatch = 0 then 0.0 else sumScaled / Real.fromInt nBatch
                  in
                    Tensor.scalar dt (scalarOf (dt, m))
                  end

            fun pullback gOut =
              let
                val outGradArr = RealArray.array (tMax * nBatch * nClasses, 0.0)
                val gScalar =
                  case reduction of
                    NoReduction => 0.0
                  | _ => Tensor.item (Tensor.cast D.f64 gOut)
                val gVec =
                  case reduction of
                    NoReduction => toF64Vec gOut
                  | _ => RealVector.fromList []
                fun scaleBatch b =
                  if b >= nBatch then ()
                  else
                    let
                      val scale =
                        case reduction of
                          NoReduction => RealVector.sub (gVec, b)
                        | Sum => gScalar
                        | Mean =>
                            let val u = Real.fromInt (Int.max (1, Vector.sub (targetLengths, b)))
                            in gScalar / (Real.fromInt nBatch * u) end
                      val tLen = Vector.sub (inputLengths, b)
                      fun scaleT (t, k) =
                        if t >= tLen then ()
                        else if k >= nClasses then scaleT (t + 1, 0)
                        else
                          let val idx = (t * nBatch + b) * nClasses + k
                          in
                            RealArray.update (outGradArr, idx,
                              scale * RealArray.sub (gradLpArr, idx));
                            scaleT (t, k + 1)
                          end
                    in
                      scaleT (0, 0);
                      scaleBatch (b + 1)
                    end
                val () = scaleBatch 0
              in
                [fromF64Vec (dt, lpShp, RealArray.vector outGradArr)]
              end
          in
            (outT, pullback)
          end
          | _ => NnError.argError (opName, "internal arity"))
      } [logProbs]
    end
end
