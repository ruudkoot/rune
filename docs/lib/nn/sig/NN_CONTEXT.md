# signature NN_CONTEXT

[Neural Networks](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **NN_CONTEXT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 23 of 23 entries documented |
| Tests | not listed |
| Source | [lib/nn/nn\_context\_sig.sml](../../../../lib/nn/nn_context_sig.sml) |

## Synopsis

```sml
signature NN_CONTEXT
structure NnContext :> NN_CONTEXT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NnContext`](../str/NnContext.md) | Pure functional training/evaluation execution context carrying mode, splittable PRNG state, AMP dtype policy, and dynamic `GradScaler`. | [lib/nn/nn\_context.sml](../../../../lib/nn/nn_context.sml) |

Pure functional training/evaluation execution context carrying mode,
splittable PRNG state, AMP dtype policy, and dynamic `GradScaler`.

External equivalents: PyTorch torch.cuda.amp.GradScaler and train/eval modes,
Flax nnx.Rngs, Optax mixed-precision state.

## Contents

[Context Construction &amp; Accessors](#context-construction--accessors) &middot;
[AMP Policy &amp; Dynamic GradScaler](#amp-policy--dynamic-gradscaler)

## Interface

<pre>
signature NN_CONTEXT =
sig
  datatype <a href="#type-mode">mode</a> =
      <a href="#con-train">Train</a>
    | <a href="#con-eval">Eval</a>
  datatype <a href="#type-amp_dtype">amp_dtype</a> =
      <a href="#con-ampf16">AmpF16</a>
    | <a href="#con-ampbf16">AmpBF16</a>
  type <a href="#type-grad_scaler">grad_scaler</a> = {
    <a href="#fld-grad_scaler.scale">scale</a> : real,
    <a href="#fld-grad_scaler.growthfactor">growthFactor</a> : real,
    <a href="#fld-grad_scaler.backofffactor">backoffFactor</a> : real,
    <a href="#fld-grad_scaler.growthinterval">growthInterval</a> : int,
    <a href="#fld-grad_scaler.growthtracker">growthTracker</a> : int
  }
  type <a href="#type-t">t</a>
  val <a href="#val-make">make</a> : {
    <a href="#fld-make.mode">mode</a> : mode,
    <a href="#fld-make.rng">rng</a> : Random.gen,
    <a href="#fld-make.amp">amp</a> : amp_dtype option,
    <a href="#fld-make.scaler">scaler</a> : grad_scaler option
  } -&gt; t
  val <a href="#val-train">train</a> : Random.gen -&gt; t
  val <a href="#val-eval">eval</a> : Random.gen -&gt; t
  val <a href="#val-withmode">withMode</a> : mode -&gt; t -&gt; t
  val <a href="#val-mode">mode</a> : t -&gt; mode
  val <a href="#val-istrain">isTrain</a> : t -&gt; bool
  val <a href="#val-rng">rng</a> : t -&gt; Random.gen
  val <a href="#val-splitrng">splitRng</a> : t -&gt; Random.gen * t
  val <a href="#val-setrng">setRng</a> : Random.gen -&gt; t -&gt; t
  val <a href="#val-ampdtype">ampDtype</a> : t -&gt; amp_dtype option
  val <a href="#val-withamp">withAmp</a> : amp_dtype option -&gt; grad_scaler option -&gt; t -&gt; t
  val <a href="#val-defaultscaler">defaultScaler</a> : grad_scaler
  val <a href="#val-makescaler">makeScaler</a> : {
    <a href="#fld-makescaler.initscale">initScale</a> : real,
    <a href="#fld-makescaler.growthfactor">growthFactor</a> : real,
    <a href="#fld-makescaler.backofffactor">backoffFactor</a> : real,
    <a href="#fld-makescaler.growthinterval">growthInterval</a> : int
  } -&gt; grad_scaler
  val <a href="#val-scaler">scaler</a> : t -&gt; grad_scaler option
  val <a href="#val-setscaler">setScaler</a> : grad_scaler option -&gt; t -&gt; t
  val <a href="#val-scaleloss">scaleLoss</a> : t -&gt; 'a Autograd.var -&gt; 'a Autograd.var
  val <a href="#val-unscaletree">unscaleTree</a> : t -&gt; 'a ParamTree.t -&gt; 'a ParamTree.t * bool
  val <a href="#val-updatescaler">updateScaler</a> : bool -&gt; t -&gt; t
  val <a href="#val-stepamp">stepAmp</a> : t -&gt; 'a ParamTree.t -&gt; ('a ParamTree.t -&gt; 'b) -&gt; 'b option * t
end
</pre>

### <a name="type-mode"></a>`mode`

```sml
datatype mode =
    Train
  | Eval
```

Layer execution mode controlling stochastic layers and normalization statistics.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-train"></a>`Train` |  | Training mode: enables dropout and updates running statistics. |
| <a name="con-eval"></a>`Eval` |  | Evaluation mode: disables dropout and uses stored statistics. |

### <a name="type-amp_dtype"></a>`amp_dtype`

```sml
datatype amp_dtype =
    AmpF16
  | AmpBF16
```

Reduced-precision target dtype for automatic mixed precision (AMP).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-ampf16"></a>`AmpF16` |  | IEEE 754 binary16 (`Float16`). |
| <a name="con-ampbf16"></a>`AmpBF16` |  | Brain floating point 16 (`BFloat16`). |

### <a name="type-grad_scaler"></a>`grad_scaler`

```sml
type grad_scaler = {
  scale : real,
  growthFactor : real,
  backoffFactor : real,
  growthInterval : int,
  growthTracker : int
}
```

Dynamic loss-scaling state for mixed-precision gradient underflow protection.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-grad_scaler.scale"></a>`scale` | `real` | Current multiplicative loss scale factor. |
| <a name="fld-grad_scaler.growthfactor"></a>`growthFactor` | `real` | Factor applied after `growthInterval` finite steps. |
| <a name="fld-grad_scaler.backofffactor"></a>`backoffFactor` | `real` | Factor applied immediately on `Inf` or `NaN` gradients. |
| <a name="fld-grad_scaler.growthinterval"></a>`growthInterval` | `int` | Consecutive finite steps required before scaling up. |
| <a name="fld-grad_scaler.growthtracker"></a>`growthTracker` | `int` | Count of consecutive finite steps since last adjustment. |

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable training/evaluation context threading mode, PRNG, AMP, and scaler state.

## Context Construction &amp; Accessors

### <a name="val-make"></a>`make`

```sml
val make : {
  mode : mode,
  rng : Random.gen,
  amp : amp_dtype option,
  scaler : grad_scaler option
} -> t
```

`make cfg` constructs a context from explicit mode, PRNG, AMP, and scaler settings.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` if a provided [`grad_scaler`](#type-grad_scaler) has invalid factors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-make.mode"></a>`mode` | `mode` |  |
| <a name="fld-make.rng"></a>`rng` | `Random.gen` |  |
| <a name="fld-make.amp"></a>`amp` | `amp_dtype option` |  |
| <a name="fld-make.scaler"></a>`scaler` | `grad_scaler option` |  |

### <a name="val-train"></a>`train`

```sml
val train : Random.gen -> t
```

`train rng` creates a [`Train`](#con-train)\-mode context with `rng` and no AMP policy.

### <a name="val-eval"></a>`eval`

```sml
val eval : Random.gen -> t
```

`eval rng` creates an [`Eval`](#con-eval)\-mode context with `rng` and no AMP policy.

### <a name="val-withmode"></a>`withMode`

```sml
val withMode : mode -> t -> t
```

`withMode m ctx` returns `ctx` updated to mode `m`.

### <a name="val-mode"></a>`mode`

```sml
val mode : t -> mode
```

`mode ctx` returns the execution mode ([`Train`](#con-train) or [`Eval`](#con-eval)) of `ctx`.

### <a name="val-istrain"></a>`isTrain`

```sml
val isTrain : t -> bool
```

`isTrain ctx` returns `true` iff `ctx` is in [`Train`](#con-train) mode.

### <a name="val-rng"></a>`rng`

```sml
val rng : t -> Random.gen
```

`rng ctx` returns the current [`Random.gen`](../../random/sig/RANDOM.md#type-gen) carried by `ctx`.

### <a name="val-splitrng"></a>`splitRng`

```sml
val splitRng : t -> Random.gen * t
```

`splitRng ctx` splits `ctx`'s PRNG into `(childRng, nextCtx)`.

### <a name="val-setrng"></a>`setRng`

```sml
val setRng : Random.gen -> t -> t
```

`setRng g ctx` replaces `ctx`'s PRNG with `g`.

## AMP Policy &amp; Dynamic GradScaler

### <a name="val-ampdtype"></a>`ampDtype`

```sml
val ampDtype : t -> amp_dtype option
```

`ampDtype ctx` returns the configured AMP reduced-precision dtype, if any.

### <a name="val-withamp"></a>`withAmp`

```sml
val withAmp : amp_dtype option -> grad_scaler option -> t -> t
```

`withAmp ampOpt scalerOpt ctx` sets the AMP dtype and optional [`grad_scaler`](#type-grad_scaler).

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` if `scalerOpt` contains invalid parameters.

### <a name="val-defaultscaler"></a>`defaultScaler`

```sml
val defaultScaler : grad_scaler
```

Default [`grad_scaler`](#type-grad_scaler) (`scale = 65536.0`, growth `2.0`, backoff `0.5`, interval `2000`).

### <a name="val-makescaler"></a>`makeScaler`

```sml
val makeScaler : {
  initScale : real,
  growthFactor : real,
  backoffFactor : real,
  growthInterval : int
} -> grad_scaler
```

`makeScaler cfg` validates and constructs a [`grad_scaler`](#type-grad_scaler) with `growthTracker = 0`.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` if scale or factors are out of range.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makescaler.initscale"></a>`initScale` | `real` |  |
| <a name="fld-makescaler.growthfactor"></a>`growthFactor` | `real` |  |
| <a name="fld-makescaler.backofffactor"></a>`backoffFactor` | `real` |  |
| <a name="fld-makescaler.growthinterval"></a>`growthInterval` | `int` |  |

### <a name="val-scaler"></a>`scaler`

```sml
val scaler : t -> grad_scaler option
```

`scaler ctx` returns the active [`grad_scaler`](#type-grad_scaler) of `ctx`, if any.

### <a name="val-setscaler"></a>`setScaler`

```sml
val setScaler : grad_scaler option -> t -> t
```

`setScaler scalerOpt ctx` updates the [`grad_scaler`](#type-grad_scaler) of `ctx`.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` if `scalerOpt` contains invalid parameters.

### <a name="val-scaleloss"></a>`scaleLoss`

```sml
val scaleLoss : t -> 'a Autograd.var -> 'a Autograd.var
```

`scaleLoss ctx loss` multiplies `loss` by the active scaler factor when enabled.

### <a name="val-unscaletree"></a>`unscaleTree`

```sml
val unscaleTree : t -> 'a ParamTree.t -> 'a ParamTree.t * bool
```

`unscaleTree ctx grads` unscales `grads` by `1 / scale` and checks finiteness.

### <a name="val-updatescaler"></a>`updateScaler`

```sml
val updateScaler : bool -> t -> t
```

`updateScaler isFinite ctx` updates scale and tracker after a finite or overflow step.

### <a name="val-stepamp"></a>`stepAmp`

```sml
val stepAmp : t -> 'a ParamTree.t -> ('a ParamTree.t -> 'b) -> 'b option * t
```

`stepAmp ctx grads applyFn` unscales `grads`, skips `applyFn` on Inf/NaN, and updates scale.

---

<sub>Generated by runedoc from lib/nn/nn\_context\_sig.sml; do not edit.</sub>
