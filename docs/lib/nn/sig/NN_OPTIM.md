# signature NN_OPTIM

[Neural Networks](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **NN_OPTIM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 32 of 32 entries documented |
| Tests | not listed |
| Source | [lib/nn/nn\_optim\_sig.sml](../../../../lib/nn/nn_optim_sig.sml) |

## Synopsis

```sml
signature NN_OPTIM
structure NnOptim :> NN_OPTIM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NnOptim`](../str/NnOptim.md) | Pure-functional Optax-composable gradient transforms, optimizers (`SGD`, `Adam`, `AdamW`, `RMSprop`, `Adagrad`, `Adadelta`, `Lion`, `Muon`, `L-BFGS`), gradient accumulation, and `ModelEma`. | [lib/nn/nn\_optim.sml](../../../../lib/nn/nn_optim.sml) |

Pure-functional Optax-composable gradient transforms, optimizers (`SGD`,
`Adam`, `AdamW`, `RMSprop`, `Adagrad`, `Adadelta`, `Lion`, `Muon`, `L-BFGS`),
gradient accumulation, and `ModelEma`.

External equivalents: Optax ([`chain`](#val-chain), `multi_transform`, `adamw`, [`lion`](#val-lion), [`muon`](#val-muon)),
PyTorch torch.optim.{SGD, AdamW, RMSprop, Adagrad, Adadelta, LBFGS}.

## Contents

[Core Transform Application &amp; Combinators](#core-transform-application--combinators) &middot;
[Optimizers &amp; Newton-Schulz Orthogonalization](#optimizers--newton-schulz-orthogonalization) &middot;
[Closure-Based L-BFGS](#closure-based-l-bfgs) &middot;
[Exponential Moving Average (ModelEma)](#exponential-moving-average-modelema)

## Interface

<pre>
signature NN_OPTIM =
sig
  type 'a <a href="#type-transform_state">transform_state</a>
  type 'a <a href="#type-gradient_transform">gradient_transform</a> = {
    <a href="#fld-gradient_transform.init">init</a> : 'a ParamTree.t -&gt; 'a transform_state,
    <a href="#fld-gradient_transform.update">update</a> : 'a ParamTree.t * 'a ParamTree.t * 'a transform_state
             -&gt; 'a ParamTree.t * 'a transform_state
  }
  type 'a <a href="#type-lbfgs_state">lbfgs_state</a>
  type 'a <a href="#type-ema_state">ema_state</a>
  val <a href="#val-init">init</a> : 'a gradient_transform -&gt; 'a ParamTree.t -&gt; 'a transform_state
  val <a href="#val-update">update</a> :
    'a gradient_transform
    -&gt; 'a ParamTree.t * 'a ParamTree.t * 'a transform_state
    -&gt; 'a ParamTree.t * 'a transform_state
  val <a href="#val-applyupdates">applyUpdates</a> : 'a ParamTree.t * 'a ParamTree.t -&gt; 'a ParamTree.t
  val <a href="#val-step">step</a> :
    'a gradient_transform
    -&gt; 'a ParamTree.t * 'a ParamTree.t * 'a transform_state
    -&gt; 'a ParamTree.t * 'a transform_state
  val <a href="#val-identity">identity</a> : 'a gradient_transform
  val <a href="#val-chain">chain</a> : 'a gradient_transform list -&gt; 'a gradient_transform
  val <a href="#val-scale">scale</a> : real -&gt; 'a gradient_transform
  val <a href="#val-scalebyschedule">scaleBySchedule</a> : (int -&gt; real) -&gt; 'a gradient_transform
  val <a href="#val-clipbyglobalnorm">clipByGlobalNorm</a> : real -&gt; 'a gradient_transform
  val <a href="#val-clipbyvalue">clipByValue</a> : {<a href="#fld-clipbyvalue.min">min</a> : real, <a href="#fld-clipbyvalue.max">max</a> : real} -&gt; 'a gradient_transform
  val <a href="#val-adddecayedweights">addDecayedWeights</a> : real -&gt; 'a gradient_transform
  val <a href="#val-zeronans">zeroNans</a> : 'a gradient_transform
  val <a href="#val-multitransform">multiTransform</a> :
    (string -&gt; string) -&gt; (string * 'a gradient_transform) list -&gt; 'a gradient_transform
  val <a href="#val-gradaccum">gradAccum</a> :
    {<a href="#fld-gradaccum.everysteps">everySteps</a> : int, <a href="#fld-gradaccum.inner">inner</a> : 'a gradient_transform} -&gt; 'a gradient_transform
  val <a href="#val-sgd">sgd</a> :
    {<a href="#fld-sgd.lr">lr</a> : real, <a href="#fld-sgd.momentum">momentum</a> : real, <a href="#fld-sgd.dampening">dampening</a> : real, <a href="#fld-sgd.nesterov">nesterov</a> : bool, <a href="#fld-sgd.weightdecay">weightDecay</a> : real}
    -&gt; 'a gradient_transform
  val <a href="#val-adam">adam</a> :
    {<a href="#fld-adam.lr">lr</a> : real, <a href="#fld-adam.beta1">beta1</a> : real, <a href="#fld-adam.beta2">beta2</a> : real, <a href="#fld-adam.eps">eps</a> : real, <a href="#fld-adam.weightdecay">weightDecay</a> : real}
    -&gt; 'a gradient_transform
  val <a href="#val-adamw">adamW</a> :
    {<a href="#fld-adamw.lr">lr</a> : real, <a href="#fld-adamw.beta1">beta1</a> : real, <a href="#fld-adamw.beta2">beta2</a> : real, <a href="#fld-adamw.eps">eps</a> : real, <a href="#fld-adamw.weightdecay">weightDecay</a> : real}
    -&gt; 'a gradient_transform
  val <a href="#val-rmsprop">rmsprop</a> :
    {<a href="#fld-rmsprop.lr">lr</a> : real, <a href="#fld-rmsprop.alpha">alpha</a> : real, <a href="#fld-rmsprop.eps">eps</a> : real, <a href="#fld-rmsprop.momentum">momentum</a> : real,
     <a href="#fld-rmsprop.weightdecay">weightDecay</a> : real, <a href="#fld-rmsprop.centered">centered</a> : bool}
    -&gt; 'a gradient_transform
  val <a href="#val-adagrad">adagrad</a> :
    {<a href="#fld-adagrad.lr">lr</a> : real, <a href="#fld-adagrad.lrdecay">lrDecay</a> : real, <a href="#fld-adagrad.weightdecay">weightDecay</a> : real, <a href="#fld-adagrad.eps">eps</a> : real, <a href="#fld-adagrad.initialaccum">initialAccum</a> : real}
    -&gt; 'a gradient_transform
  val <a href="#val-adadelta">adadelta</a> :
    {<a href="#fld-adadelta.lr">lr</a> : real, <a href="#fld-adadelta.rho">rho</a> : real, <a href="#fld-adadelta.eps">eps</a> : real, <a href="#fld-adadelta.weightdecay">weightDecay</a> : real}
    -&gt; 'a gradient_transform
  val <a href="#val-lion">lion</a> :
    {<a href="#fld-lion.lr">lr</a> : real, <a href="#fld-lion.beta1">beta1</a> : real, <a href="#fld-lion.beta2">beta2</a> : real, <a href="#fld-lion.weightdecay">weightDecay</a> : real}
    -&gt; 'a gradient_transform
  val <a href="#val-newtonschulz5">newtonSchulz5</a> : int -&gt; 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-muon">muon</a> :
    {<a href="#fld-muon.lr">lr</a> : real, <a href="#fld-muon.momentum">momentum</a> : real, <a href="#fld-muon.nesterov">nesterov</a> : bool, <a href="#fld-muon.nssteps">nsSteps</a> : int, <a href="#fld-muon.weightdecay">weightDecay</a> : real}
    -&gt; 'a gradient_transform
  val <a href="#val-lbfgsinit">lbfgsInit</a> :
    {<a href="#fld-lbfgsinit.historysize">historySize</a> : int, <a href="#fld-lbfgsinit.lr">lr</a> : real, <a href="#fld-lbfgsinit.maxlinesearch">maxLineSearch</a> : int}
    -&gt; 'a ParamTree.t -&gt; 'a lbfgs_state
  val <a href="#val-lbfgsstep">lbfgsStep</a> :
    ('a ParamTree.t -&gt; 'a Tensor.t * 'a ParamTree.t)
    -&gt; 'a ParamTree.t * 'a lbfgs_state
    -&gt; 'a Tensor.t * 'a ParamTree.t * 'a lbfgs_state
  val <a href="#val-emainit">emaInit</a> : {<a href="#fld-emainit.decay">decay</a> : real} -&gt; 'a ParamTree.t -&gt; 'a ema_state
  val <a href="#val-emaupdate">emaUpdate</a> : 'a ParamTree.t -&gt; 'a ema_state -&gt; 'a ema_state
  val <a href="#val-emaparams">emaParams</a> : 'a ema_state -&gt; 'a ParamTree.t
end
</pre>

### <a name="type-transform_state"></a>`transform_state`

```sml
type 'a transform_state
```

Opaque state threaded across optimizer update steps.

### <a name="type-gradient_transform"></a>`gradient_transform`

```sml
type 'a gradient_transform = {
  init : 'a ParamTree.t -> 'a transform_state,
  update : 'a ParamTree.t * 'a ParamTree.t * 'a transform_state
           -> 'a ParamTree.t * 'a transform_state
}
```

Pure functional Optax-style gradient transformation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gradient_transform.init"></a>`init` | `'a ParamTree.t -> 'a transform_state` |  |
| <a name="fld-gradient_transform.update"></a>`update` | `'a ParamTree.t * 'a ParamTree.t * 'a transform_state -> 'a ParamTree.t * 'a transform_state` |  |

### <a name="type-lbfgs_state"></a>`lbfgs_state`

```sml
type 'a lbfgs_state
```

Opaque state for limited-memory BFGS closure optimization.

### <a name="type-ema_state"></a>`ema_state`

```sml
type 'a ema_state
```

Opaque state for exponential moving average (`ModelEma`) of parameters.

## Core Transform Application &amp; Combinators

### <a name="val-init"></a>`init`

```sml
val init : 'a gradient_transform -> 'a ParamTree.t -> 'a transform_state
```

`init tx params` initializes the optimizer state for `params`.

### <a name="val-update"></a>`update`

```sml
val update :
  'a gradient_transform
  -> 'a ParamTree.t * 'a ParamTree.t * 'a transform_state
  -> 'a ParamTree.t * 'a transform_state
```

`update tx (grads, params, state)` transforms `grads` and advances `state`.

### <a name="val-applyupdates"></a>`applyUpdates`

```sml
val applyUpdates : 'a ParamTree.t * 'a ParamTree.t -> 'a ParamTree.t
```

`applyUpdates (params, updates)` computes elementwise `params + updates`.

### <a name="val-step"></a>`step`

```sml
val step :
  'a gradient_transform
  -> 'a ParamTree.t * 'a ParamTree.t * 'a transform_state
  -> 'a ParamTree.t * 'a transform_state
```

`step tx (grads, params, state)` computes updates and returns `(params', state')`.

### <a name="val-identity"></a>`identity`

```sml
val identity : 'a gradient_transform
```

Identity transform passing gradients through unchanged.

### <a name="val-chain"></a>`chain`

```sml
val chain : 'a gradient_transform list -> 'a gradient_transform
```

`chain txs` composes transforms sequentially from left to right.

### <a name="val-scale"></a>`scale`

```sml
val scale : real -> 'a gradient_transform
```

`scale factor` multiplies every gradient tensor by `factor`.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` if `factor` is non-finite.

### <a name="val-scalebyschedule"></a>`scaleBySchedule`

```sml
val scaleBySchedule : (int -> real) -> 'a gradient_transform
```

`scaleBySchedule sched` multiplies updates by `sched step` and increments [`step`](#val-step).

### <a name="val-clipbyglobalnorm"></a>`clipByGlobalNorm`

```sml
val clipByGlobalNorm : real -> 'a gradient_transform
```

`clipByGlobalNorm maxNorm` rescales gradients if global L2 norm exceeds `maxNorm`.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` if `maxNorm <= 0` or non-finite.

### <a name="val-clipbyvalue"></a>`clipByValue`

```sml
val clipByValue : {min : real, max : real} -> 'a gradient_transform
```

`clipByValue {min, max}` clamps every gradient element to `[min, max]`.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` if `min > max` or bounds are non-finite.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-clipbyvalue.min"></a>`min` | `real` |  |
| <a name="fld-clipbyvalue.max"></a>`max` | `real` |  |

### <a name="val-adddecayedweights"></a>`addDecayedWeights`

```sml
val addDecayedWeights : real -> 'a gradient_transform
```

`addDecayedWeights weightDecay` adds `weightDecay * params` to gradients.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` if `weightDecay` is negative or non-finite.

### <a name="val-zeronans"></a>`zeroNans`

```sml
val zeroNans : 'a gradient_transform
```

Zeroes out any `NaN` entries in gradient tensors.

### <a name="val-multitransform"></a>`multiTransform`

```sml
val multiTransform :
  (string -> string) -> (string * 'a gradient_transform) list -> 'a gradient_transform
```

`multiTransform selector labeledTxs` routes each parameter key to a named transform.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` if `selector` returns an unknown label.

### <a name="val-gradaccum"></a>`gradAccum`

```sml
val gradAccum :
  {everySteps : int, inner : 'a gradient_transform} -> 'a gradient_transform
```

`gradAccum {everySteps, inner}` averages `everySteps` micro-batches before stepping `inner`.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` if `everySteps <= 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gradaccum.everysteps"></a>`everySteps` | `int` |  |
| <a name="fld-gradaccum.inner"></a>`inner` | `'a gradient_transform` |  |

## Optimizers &amp; Newton-Schulz Orthogonalization

### <a name="val-sgd"></a>`sgd`

```sml
val sgd :
  {lr : real, momentum : real, dampening : real, nesterov : bool, weightDecay : real}
  -> 'a gradient_transform
```

`sgd cfg` builds stochastic gradient descent with optional momentum, Nesterov, and weight decay.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` on invalid hyperparameters.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sgd.lr"></a>`lr` | `real` |  |
| <a name="fld-sgd.momentum"></a>`momentum` | `real` |  |
| <a name="fld-sgd.dampening"></a>`dampening` | `real` |  |
| <a name="fld-sgd.nesterov"></a>`nesterov` | `bool` |  |
| <a name="fld-sgd.weightdecay"></a>`weightDecay` | `real` |  |

### <a name="val-adam"></a>`adam`

```sml
val adam :
  {lr : real, beta1 : real, beta2 : real, eps : real, weightDecay : real}
  -> 'a gradient_transform
```

`adam cfg` builds Kingma &amp; Ba Adam with bias-corrected moment estimates.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` on invalid hyperparameters.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-adam.lr"></a>`lr` | `real` |  |
| <a name="fld-adam.beta1"></a>`beta1` | `real` |  |
| <a name="fld-adam.beta2"></a>`beta2` | `real` |  |
| <a name="fld-adam.eps"></a>`eps` | `real` |  |
| <a name="fld-adam.weightdecay"></a>`weightDecay` | `real` |  |

### <a name="val-adamw"></a>`adamW`

```sml
val adamW :
  {lr : real, beta1 : real, beta2 : real, eps : real, weightDecay : real}
  -> 'a gradient_transform
```

`adamW cfg` builds Loshchilov &amp; Hutter decoupled weight-decay AdamW.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` on invalid hyperparameters.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-adamw.lr"></a>`lr` | `real` |  |
| <a name="fld-adamw.beta1"></a>`beta1` | `real` |  |
| <a name="fld-adamw.beta2"></a>`beta2` | `real` |  |
| <a name="fld-adamw.eps"></a>`eps` | `real` |  |
| <a name="fld-adamw.weightdecay"></a>`weightDecay` | `real` |  |

### <a name="val-rmsprop"></a>`rmsprop`

```sml
val rmsprop :
  {lr : real, alpha : real, eps : real, momentum : real,
   weightDecay : real, centered : bool}
  -> 'a gradient_transform
```

`rmsprop cfg` builds RMSprop with optional centering, momentum, and weight decay.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` on invalid hyperparameters.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rmsprop.lr"></a>`lr` | `real` |  |
| <a name="fld-rmsprop.alpha"></a>`alpha` | `real` |  |
| <a name="fld-rmsprop.eps"></a>`eps` | `real` |  |
| <a name="fld-rmsprop.momentum"></a>`momentum` | `real` |  |
| <a name="fld-rmsprop.weightdecay"></a>`weightDecay` | `real` |  |
| <a name="fld-rmsprop.centered"></a>`centered` | `bool` |  |

### <a name="val-adagrad"></a>`adagrad`

```sml
val adagrad :
  {lr : real, lrDecay : real, weightDecay : real, eps : real, initialAccum : real}
  -> 'a gradient_transform
```

`adagrad cfg` builds Adagrad with optional learning-rate decay and weight decay.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` on invalid hyperparameters.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-adagrad.lr"></a>`lr` | `real` |  |
| <a name="fld-adagrad.lrdecay"></a>`lrDecay` | `real` |  |
| <a name="fld-adagrad.weightdecay"></a>`weightDecay` | `real` |  |
| <a name="fld-adagrad.eps"></a>`eps` | `real` |  |
| <a name="fld-adagrad.initialaccum"></a>`initialAccum` | `real` |  |

### <a name="val-adadelta"></a>`adadelta`

```sml
val adadelta :
  {lr : real, rho : real, eps : real, weightDecay : real}
  -> 'a gradient_transform
```

`adadelta cfg` builds Adadelta running squared-gradient and squared-delta optimizer.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` on invalid hyperparameters.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-adadelta.lr"></a>`lr` | `real` |  |
| <a name="fld-adadelta.rho"></a>`rho` | `real` |  |
| <a name="fld-adadelta.eps"></a>`eps` | `real` |  |
| <a name="fld-adadelta.weightdecay"></a>`weightDecay` | `real` |  |

### <a name="val-lion"></a>`lion`

```sml
val lion :
  {lr : real, beta1 : real, beta2 : real, weightDecay : real}
  -> 'a gradient_transform
```

`lion cfg` builds Chen et al. EvoLved Sign Momentum (`Lion`) optimizer.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` on invalid hyperparameters.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lion.lr"></a>`lr` | `real` |  |
| <a name="fld-lion.beta1"></a>`beta1` | `real` |  |
| <a name="fld-lion.beta2"></a>`beta2` | `real` |  |
| <a name="fld-lion.weightdecay"></a>`weightDecay` | `real` |  |

### <a name="val-newtonschulz5"></a>`newtonSchulz5`

```sml
val newtonSchulz5 : int -> 'a Tensor.t -> 'a Tensor.t
```

`newtonSchulz5 steps mat` runs `steps` quintic Newton-Schulz orthogonalization steps on 2-D `mat`.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch` or `InvalidArgument`.

### <a name="val-muon"></a>`muon`

```sml
val muon :
  {lr : real, momentum : real, nesterov : bool, nsSteps : int, weightDecay : real}
  -> 'a gradient_transform
```

`muon cfg` builds the Muon optimizer (Nesterov momentum + Newton-Schulz on 2-D weights).

Falls back to Nesterov momentum for non-2-D tensors.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` on invalid hyperparameters.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-muon.lr"></a>`lr` | `real` |  |
| <a name="fld-muon.momentum"></a>`momentum` | `real` |  |
| <a name="fld-muon.nesterov"></a>`nesterov` | `bool` |  |
| <a name="fld-muon.nssteps"></a>`nsSteps` | `int` |  |
| <a name="fld-muon.weightdecay"></a>`weightDecay` | `real` |  |

## Closure-Based L-BFGS

### <a name="val-lbfgsinit"></a>`lbfgsInit`

```sml
val lbfgsInit :
  {historySize : int, lr : real, maxLineSearch : int}
  -> 'a ParamTree.t -> 'a lbfgs_state
```

`lbfgsInit cfg params` initializes two-loop L-BFGS curvature history state.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` if `historySize <= 0` or `lr <= 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lbfgsinit.historysize"></a>`historySize` | `int` |  |
| <a name="fld-lbfgsinit.lr"></a>`lr` | `real` |  |
| <a name="fld-lbfgsinit.maxlinesearch"></a>`maxLineSearch` | `int` |  |

### <a name="val-lbfgsstep"></a>`lbfgsStep`

```sml
val lbfgsStep :
  ('a ParamTree.t -> 'a Tensor.t * 'a ParamTree.t)
  -> 'a ParamTree.t * 'a lbfgs_state
  -> 'a Tensor.t * 'a ParamTree.t * 'a lbfgs_state
```

`lbfgsStep valueAndGrad (params, state)` runs one L-BFGS step with Armijo line search.

## Exponential Moving Average (ModelEma)

### <a name="val-emainit"></a>`emaInit`

```sml
val emaInit : {decay : real} -> 'a ParamTree.t -> 'a ema_state
```

`emaInit {decay} params` initializes `ModelEma` from initial `params`.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` if `decay` is outside `[0.0, 1.0)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-emainit.decay"></a>`decay` | `real` |  |

### <a name="val-emaupdate"></a>`emaUpdate`

```sml
val emaUpdate : 'a ParamTree.t -> 'a ema_state -> 'a ema_state
```

`emaUpdate params ema` updates the shadow parameters using `params`.

### <a name="val-emaparams"></a>`emaParams`

```sml
val emaParams : 'a ema_state -> 'a ParamTree.t
```

`emaParams ema` returns the smoothed shadow [`ParamTree`](../str/ParamTree.md).

---

<sub>Generated by runedoc from lib/nn/nn\_optim\_sig.sml; do not edit.</sub>
