(* High-level pure-functional training steps, AMP mixed-precision step driver,
   evaluation loops, and epoch trainer with early stopping, EMA, and checkpoints.

   External equivalents: PyTorch Lightning Trainer, Flax TrainState,
   HuggingFace Trainer.

   Area: Machine learning, NLP, and vision *)
signature NN_TRAIN =
sig
  (* Per-epoch summary metrics emitted by `fit`. *)
  type epoch_metrics = {
    epoch : int,
    trainLoss : real,
    valLoss : real option,
    steps : int
  }

  (* Configuration record for `fit`. *)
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

  (* `trainStep optim lossFn (params, optState)` computes one value-and-grad optimizer step. *)
  val trainStep :
    'a NnOptim.gradient_transform
    -> ('a ParamTree.var_tree -> 'a Autograd.var)
    -> 'a ParamTree.t * 'a NnOptim.transform_state
    -> 'a Tensor.t * 'a ParamTree.t * 'a NnOptim.transform_state

  (* `trainStepAmp cfg lossFn (masterParams, optState, ctx)` runs one AMP mixed-precision step.

     Casts master parameters to `computeDtype`, scales the loss, unscales master
     gradients, skips the update on `Inf`/`NaN`, and updates `GradScaler`. *)
  val trainStepAmp :
    {optimizer : 'm NnOptim.gradient_transform,
     computeDtype : 'c TensorDtype.dtype}
    -> ('c ParamTree.var_tree -> 'c Autograd.var)
    -> 'm ParamTree.t * 'm NnOptim.transform_state * NnContext.t
    -> {loss : real,
        skipped : bool,
        masterParams : 'm ParamTree.t,
        optState : 'm NnOptim.transform_state,
        ctx : NnContext.t}

  (* `evalLoop evalFn params ctx rng loader` computes mean loss over `loader` in `Eval` mode. *)
  val evalLoop :
    ('a ParamTree.t * NnContext.t * 'batch -> real * NnContext.t)
    -> 'a ParamTree.t -> NnContext.t -> Random.gen -> ('item, 'batch) NnData.DataLoader.t
    -> real * NnContext.t * Random.gen

  (* `fit cfg {params, ctx, trainLoader, valLoader}` trains across epochs with optional EMA and checkpoints.

     Raises: `NnError` with `InvalidArgument` on invalid epoch counts or config. *)
  val fit :
    ('a, 'batch) fit_config
    -> {params : 'a ParamTree.t,
        ctx : NnContext.t,
        trainLoader : ('item, 'batch) NnData.DataLoader.t,
        valLoader : ('item, 'batch) NnData.DataLoader.t option}
    -> {params : 'a ParamTree.t,
        optState : 'a NnOptim.transform_state,
        ema : 'a NnOptim.ema_state option,
        ctx : NnContext.t,
        history : epoch_metrics list}
end
