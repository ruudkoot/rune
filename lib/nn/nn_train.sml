(* High-level pure-functional training steps, AMP mixed-precision step driver,
   evaluation loops, and epoch trainer with early stopping, EMA, and checkpoints.

   Implements: NN_TRAIN *)
structure NnTrain :> NN_TRAIN =
struct
  structure D = TensorDtype

  type epoch_metrics = {
    epoch : int,
    trainLoss : real,
    valLoss : real option,
    steps : int
  }

  type ('a, 'batch) fit_config = {
    epochs : int,
    optimizer : 'a NnOptim.gradient_transform,
    lossFn : 'a ParamTree.var_tree * NnContext.t * 'batch -> 'a Autograd.var * NnContext.t,
    valLossFn : ('a ParamTree.t * NnContext.t * 'batch -> real * NnContext.t) option,
    emaDecay : real option,
    patience : int option,
    checkpointDir : string option,
    onEpochEnd : (epoch_metrics -> 'a ParamTree.t -> unit) option
  }

  fun trainStep (optim : 'a NnOptim.gradient_transform)
      (lossFn : 'a ParamTree.var_tree -> 'a Autograd.var)
      (params : 'a ParamTree.t, optState : 'a NnOptim.transform_state)
    : 'a Tensor.t * 'a ParamTree.t * 'a NnOptim.transform_state =
    let
      val (loss, grads) = ParamTree.valueAndGradTree lossFn params
      val (params', optState') = NnOptim.step optim (grads, params, optState)
    in
      (loss, params', optState')
    end

  fun masterDtypeOf (tree : 'm ParamTree.t) : 'm D.dtype option =
    case ParamTree.toList tree of
      [] => NONE
    | (_, t) :: _ => SOME (Tensor.dtype t)

  fun trainStepAmp {optimizer : 'm NnOptim.gradient_transform, computeDtype : 'c D.dtype}
      (lossFn : 'c ParamTree.var_tree -> 'c Autograd.var)
      (masterParams : 'm ParamTree.t, optState : 'm NnOptim.transform_state, ctx : NnContext.t)
    : {loss : real, skipped : bool, masterParams : 'm ParamTree.t,
       optState : 'm NnOptim.transform_state, ctx : NnContext.t} =
    let
      val computeParams = ParamTree.cast computeDtype masterParams
      val (scaledLoss, computeGrads) =
        ParamTree.valueAndGradTree (fn vt => NnContext.scaleLoss ctx (lossFn vt)) computeParams
      val rawLoss64 = Tensor.item (Tensor.cast D.f64 scaledLoss)
      val unscaledLoss =
        case NnContext.scaler ctx of
          NONE => rawLoss64
        | SOME s => rawLoss64 / #scale s
      val masterGrads =
        case masterDtypeOf masterParams of
          NONE => masterParams
        | SOME mDt => ParamTree.cast mDt computeGrads
      val (resOpt, ctx') =
        NnContext.stepAmp ctx masterGrads (fn unscaledGrads =>
          NnOptim.step optimizer (unscaledGrads, masterParams, optState))
    in
      case resOpt of
        SOME (nextParams, nextOpt) =>
          {loss = unscaledLoss, skipped = false, masterParams = nextParams,
           optState = nextOpt, ctx = ctx'}
      | NONE =>
          {loss = unscaledLoss, skipped = true, masterParams = masterParams,
           optState = optState, ctx = ctx'}
    end

  fun evalLoop (evalFn : 'a ParamTree.t * NnContext.t * 'batch -> real * NnContext.t)
      (params : 'a ParamTree.t) (ctx0 : NnContext.t) (rng0 : Random.gen)
      (loader : ('item, 'batch) NnData.DataLoader.t) : real * NnContext.t * Random.gen =
    let
      val evalCtx0 = NnContext.withMode NnContext.Eval ctx0
      val ((lossSum, nBatches, finalCtx), rng') =
        NnData.DataLoader.foldBatches (fn (batch, (s, cnt, c)) =>
          let val (l, c') = evalFn (params, c, batch)
          in (s + l, cnt + 1, c') end) (0.0, 0, evalCtx0) rng0 loader
      val meanLoss = if nBatches = 0 then 0.0 else lossSum / Real.fromInt nBatches
    in
      (meanLoss, NnContext.withMode (NnContext.mode ctx0) finalCtx, rng')
    end

  fun fit (cfg : ('a, 'batch) fit_config)
      {params : 'a ParamTree.t,
       ctx : NnContext.t,
       trainLoader : ('item, 'batch) NnData.DataLoader.t,
       valLoader : ('item, 'batch) NnData.DataLoader.t option} =
    let
      val opName = "NnTrain.fit"
      val () =
        if #epochs cfg < 0 then NnError.argError (opName, "epochs must be >= 0")
        else ()
      val () =
        case #patience cfg of
          NONE => ()
        | SOME p => if p <= 0 then NnError.argError (opName, "patience must be positive") else ()
      val opt0 = NnOptim.init (#optimizer cfg) params
      val ema0 = Option.map (fn d => NnOptim.emaInit {decay = d} params) (#emaDecay cfg)

      fun runEpoch (ep : int, curP : 'a ParamTree.t, curOpt : 'a NnOptim.transform_state,
                    curEma : 'a NnOptim.ema_state option, curCtx : NnContext.t,
                    bestValOpt : real option, badCount : int,
                    histAcc : epoch_metrics list) =
        if ep > #epochs cfg then
          {params = curP, optState = curOpt, ema = curEma, ctx = curCtx, history = List.rev histAcc}
        else
          let
            val (epochRng, ctxTrain0) = NnContext.splitRng (NnContext.withMode NnContext.Train curCtx)
            val ((pEnd, optEnd, emaEnd, ctxEnd, lossSum, nSteps), _) =
              NnData.DataLoader.foldBatches (fn (batch, (p, oSt, eOpt, c, lSum, stps)) =>
                let
                  val ctxRef = ref c
                  val (lossT, grads) =
                    ParamTree.valueAndGradTree (fn vt =>
                      let val (l, c') = #lossFn cfg (vt, !ctxRef, batch)
                      in ctxRef := c'; l end) p
                  val lVal = Tensor.item (Tensor.cast D.f64 lossT)
                  val (p', oSt') = NnOptim.step (#optimizer cfg) (grads, p, oSt)
                  val eOpt' = Option.map (NnOptim.emaUpdate p') eOpt
                in
                  (p', oSt', eOpt', !ctxRef, lSum + lVal, stps + 1)
                end) (curP, curOpt, curEma, ctxTrain0, 0.0, 0) epochRng trainLoader
            val trainLoss = if nSteps = 0 then 0.0 else lossSum / Real.fromInt nSteps
            val (valLossOpt, ctxAfterVal) =
              case (valLoader, #valLossFn cfg) of
                (SOME vl, SOME vfn) =>
                  let
                    val evalParams =
                      case emaEnd of SOME e => NnOptim.emaParams e | NONE => pEnd
                    val (vRng, cTmp) = NnContext.splitRng ctxEnd
                    val (vlVal, cDone, _) = evalLoop vfn evalParams cTmp vRng vl
                  in
                    (SOME vlVal, cDone)
                  end
              | _ => (NONE, ctxEnd)
            val metrics : epoch_metrics = {
              epoch = ep,
              trainLoss = trainLoss,
              valLoss = valLossOpt,
              steps = nSteps
            }
            val () =
              case #onEpochEnd cfg of
                NONE => ()
              | SOME cb => cb metrics pEnd
            val () =
              case #checkpointDir cfg of
                NONE => ()
              | SOME dir =>
                  ParamTree.saveNpyDir (OS.Path.joinDirFile {dir = dir, file = "epoch_" ^ Int.toString ep}) pEnd
            val (nextBest, nextBad, shouldStop) =
              case (valLossOpt, #patience cfg) of
                (SOME vl, SOME pat) =>
                  if not (Real.isFinite vl) then
                    let val nb = badCount + 1
                    in (bestValOpt, nb, nb >= pat) end
                  else
                    (case bestValOpt of
                       NONE => (SOME vl, 0, false)
                     | SOME b =>
                         if vl < b then (SOME vl, 0, false)
                         else
                           let val nb = badCount + 1
                           in (SOME b, nb, nb >= pat) end)
              | _ => (bestValOpt, badCount, false)
          in
            if shouldStop then
              {params = pEnd, optState = optEnd, ema = emaEnd, ctx = ctxAfterVal,
               history = List.rev (metrics :: histAcc)}
            else
              runEpoch (ep + 1, pEnd, optEnd, emaEnd, ctxAfterVal, nextBest, nextBad, metrics :: histAcc)
          end
    in
      runEpoch (1, params, opt0, ema0, ctx, NONE, 0, [])
    end
end
