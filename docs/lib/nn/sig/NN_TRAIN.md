# signature NN_TRAIN

[Neural Networks](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **NN_TRAIN**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 6 of 6 entries documented |
| Tests | not listed |
| Source | [lib/nn/nn\_train\_sig.sml](../../../../lib/nn/nn_train_sig.sml) |

## Synopsis

```sml
signature NN_TRAIN
structure NnTrain :> NN_TRAIN
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NnTrain`](../str/NnTrain.md) | High-level pure-functional training steps, AMP mixed-precision step driver, evaluation loops, and epoch trainer with early stopping, EMA, and checkpoints. | [lib/nn/nn\_train.sml](../../../../lib/nn/nn_train.sml) |

High-level pure-functional training steps, AMP mixed-precision step driver,
evaluation loops, and epoch trainer with early stopping, EMA, and checkpoints.

External equivalents: PyTorch Lightning Trainer, Flax TrainState,
HuggingFace Trainer.

## Interface

<pre>
signature NN_TRAIN =
sig
  type <a href="#type-epoch_metrics">epoch_metrics</a> = {
    <a href="#fld-epoch_metrics.epoch">epoch</a> : int,
    <a href="#fld-epoch_metrics.trainloss">trainLoss</a> : real,
    <a href="#fld-epoch_metrics.valloss">valLoss</a> : real option,
    <a href="#fld-epoch_metrics.steps">steps</a> : int
  }
  type ('a, 'batch) <a href="#type-fit_config">fit_config</a> = {
    <a href="#fld-fit_config.epochs">epochs</a> : int,
    <a href="#fld-fit_config.optimizer">optimizer</a> : 'a NnOptim.gradient_transform,
    <a href="#fld-fit_config.lossfn">lossFn</a> : 'a ParamTree.var_tree * NnContext.t * 'batch -&gt; 'a Autograd.var * NnContext.t,
    <a href="#fld-fit_config.vallossfn">valLossFn</a> : ('a ParamTree.t * NnContext.t * 'batch -&gt; real * NnContext.t) option,
    <a href="#fld-fit_config.emadecay">emaDecay</a> : real option,
    <a href="#fld-fit_config.patience">patience</a> : int option,
    <a href="#fld-fit_config.checkpointdir">checkpointDir</a> : string option,
    <a href="#fld-fit_config.onepochend">onEpochEnd</a> : (epoch_metrics -&gt; 'a ParamTree.t -&gt; unit) option
  }
  val <a href="#val-trainstep">trainStep</a> :
    'a NnOptim.gradient_transform
    -&gt; ('a ParamTree.var_tree -&gt; 'a Autograd.var)
    -&gt; 'a ParamTree.t * 'a NnOptim.transform_state
    -&gt; 'a Tensor.t * 'a ParamTree.t * 'a NnOptim.transform_state
  val <a href="#val-trainstepamp">trainStepAmp</a> :
    {<a href="#fld-trainstepamp.optimizer">optimizer</a> : 'm NnOptim.gradient_transform,
     <a href="#fld-trainstepamp.computedtype">computeDtype</a> : 'c TensorDtype.dtype}
    -&gt; ('c ParamTree.var_tree -&gt; 'c Autograd.var)
    -&gt; 'm ParamTree.t * 'm NnOptim.transform_state * NnContext.t
    -&gt; {loss : real,
        skipped : bool,
        masterParams : 'm ParamTree.t,
        optState : 'm NnOptim.transform_state,
        ctx : NnContext.t}
  val <a href="#val-evalloop">evalLoop</a> :
    ('a ParamTree.t * NnContext.t * 'batch -&gt; real * NnContext.t)
    -&gt; 'a ParamTree.t -&gt; NnContext.t -&gt; Random.gen -&gt; ('item, 'batch) NnData.DataLoader.t
    -&gt; real * NnContext.t * Random.gen
  val <a href="#val-fit">fit</a> :
    ('a, 'batch) fit_config
    -&gt; {<a href="#fld-fit.params">params</a> : 'a ParamTree.t,
        <a href="#fld-fit.ctx">ctx</a> : NnContext.t,
        <a href="#fld-fit.trainloader">trainLoader</a> : ('item, 'batch) NnData.DataLoader.t,
        <a href="#fld-fit.valloader">valLoader</a> : ('item, 'batch) NnData.DataLoader.t option}
    -&gt; {params : 'a ParamTree.t,
        optState : 'a NnOptim.transform_state,
        ema : 'a NnOptim.ema_state option,
        ctx : NnContext.t,
        history : epoch_metrics list}
end
</pre>

### <a name="type-epoch_metrics"></a>`epoch_metrics`

```sml
type epoch_metrics = {
  epoch : int,
  trainLoss : real,
  valLoss : real option,
  steps : int
}
```

Per-epoch summary metrics emitted by [`fit`](#val-fit).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-epoch_metrics.epoch"></a>`epoch` | `int` |  |
| <a name="fld-epoch_metrics.trainloss"></a>`trainLoss` | `real` |  |
| <a name="fld-epoch_metrics.valloss"></a>`valLoss` | `real option` |  |
| <a name="fld-epoch_metrics.steps"></a>`steps` | `int` |  |

### <a name="type-fit_config"></a>`fit_config`

```sml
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
```

Configuration record for [`fit`](#val-fit).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fit_config.epochs"></a>`epochs` | `int` |  |
| <a name="fld-fit_config.optimizer"></a>`optimizer` | `'a NnOptim.gradient_transform` |  |
| <a name="fld-fit_config.lossfn"></a>`lossFn` | `'a ParamTree.var_tree * NnContext.t * 'batch -> 'a Autograd.var * NnContext.t` |  |
| <a name="fld-fit_config.vallossfn"></a>`valLossFn` | `('a ParamTree.t * NnContext.t * 'batch -> real * NnContext.t) option` |  |
| <a name="fld-fit_config.emadecay"></a>`emaDecay` | `real option` |  |
| <a name="fld-fit_config.patience"></a>`patience` | `int option` |  |
| <a name="fld-fit_config.checkpointdir"></a>`checkpointDir` | `string option` |  |
| <a name="fld-fit_config.onepochend"></a>`onEpochEnd` | `(epoch_metrics -> 'a ParamTree.t -> unit) option` |  |

### <a name="val-trainstep"></a>`trainStep`

```sml
val trainStep :
  'a NnOptim.gradient_transform
  -> ('a ParamTree.var_tree -> 'a Autograd.var)
  -> 'a ParamTree.t * 'a NnOptim.transform_state
  -> 'a Tensor.t * 'a ParamTree.t * 'a NnOptim.transform_state
```

`trainStep optim lossFn (params, optState)` computes one value-and-grad optimizer step.

### <a name="val-trainstepamp"></a>`trainStepAmp`

```sml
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
```

`trainStepAmp cfg lossFn (masterParams, optState, ctx)` runs one AMP mixed-precision step.

Casts master parameters to `computeDtype`, scales the loss, unscales master
gradients, skips the update on `Inf`/`NaN`, and updates `GradScaler`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-trainstepamp.optimizer"></a>`optimizer` | `'m NnOptim.gradient_transform` |  |
| <a name="fld-trainstepamp.computedtype"></a>`computeDtype` | `'c TensorDtype.dtype` |  |

### <a name="val-evalloop"></a>`evalLoop`

```sml
val evalLoop :
  ('a ParamTree.t * NnContext.t * 'batch -> real * NnContext.t)
  -> 'a ParamTree.t -> NnContext.t -> Random.gen -> ('item, 'batch) NnData.DataLoader.t
  -> real * NnContext.t * Random.gen
```

`evalLoop evalFn params ctx rng loader` computes mean loss over `loader` in `Eval` mode.

### <a name="val-fit"></a>`fit`

```sml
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
```

`fit cfg {params, ctx, trainLoader, valLoader}` trains across epochs with optional EMA and checkpoints.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` on invalid epoch counts or config.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fit.params"></a>`params` | `'a ParamTree.t` |  |
| <a name="fld-fit.ctx"></a>`ctx` | `NnContext.t` |  |
| <a name="fld-fit.trainloader"></a>`trainLoader` | `('item, 'batch) NnData.DataLoader.t` |  |
| <a name="fld-fit.valloader"></a>`valLoader` | `('item, 'batch) NnData.DataLoader.t option` |  |

---

<sub>Generated by runedoc from lib/nn/nn\_train\_sig.sml; do not edit.</sub>
