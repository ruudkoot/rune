# signature NN_SCHED

[Neural Networks](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **NN_SCHED**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 13 of 13 entries documented |
| Tests | not listed |
| Source | [lib/nn/nn\_sched\_sig.sml](../../../../lib/nn/nn_sched_sig.sml) |

## Synopsis

```sml
signature NN_SCHED
structure NnSched :> NN_SCHED
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NnSched`](../str/NnSched.md) | Pure-functional learning-rate schedules (`int -> real`) and stateful `ReduceLROnPlateau` adaptive scheduler. | [lib/nn/nn\_sched.sml](../../../../lib/nn/nn_sched.sml) |

Pure-functional learning-rate schedules (`int -> real`) and stateful
`ReduceLROnPlateau` adaptive scheduler.

External equivalents: PyTorch torch.optim.lr\_scheduler,
Optax schedules (`linear_schedule`, `cosine_decay_schedule`, ...).

## Contents

[Pure Learning-Rate Schedules](#pure-learning-rate-schedules) &middot;
[Stateful ReduceLROnPlateau](#stateful-reducelronplateau)

## Interface

<pre>
signature NN_SCHED =
sig
  datatype <a href="#type-plateau_mode">plateau_mode</a> =
      <a href="#con-plateaumin">PlateauMin</a>
    | <a href="#con-plateaumax">PlateauMax</a>
  type <a href="#type-plateau_state">plateau_state</a>
  val <a href="#val-constant">constant</a> : real -&gt; int -&gt; real
  val <a href="#val-linearwarmup">linearWarmup</a> : {<a href="#fld-linearwarmup.warmupsteps">warmupSteps</a> : int, <a href="#fld-linearwarmup.baselr">baseLr</a> : real, <a href="#fld-linearwarmup.endlr">endLr</a> : real} -&gt; int -&gt; real
  val <a href="#val-steplr">stepLr</a> : {<a href="#fld-steplr.stepsize">stepSize</a> : int, <a href="#fld-steplr.gamma">gamma</a> : real, <a href="#fld-steplr.baselr">baseLr</a> : real} -&gt; int -&gt; real
  val <a href="#val-multisteplr">multiStepLr</a> : {<a href="#fld-multisteplr.milestones">milestones</a> : int list, <a href="#fld-multisteplr.gamma">gamma</a> : real, <a href="#fld-multisteplr.baselr">baseLr</a> : real} -&gt; int -&gt; real
  val <a href="#val-exponentiallr">exponentialLr</a> : {<a href="#fld-exponentiallr.gamma">gamma</a> : real, <a href="#fld-exponentiallr.baselr">baseLr</a> : real} -&gt; int -&gt; real
  val <a href="#val-cosineannealing">cosineAnnealing</a> : {<a href="#fld-cosineannealing.tmax">tMax</a> : int, <a href="#fld-cosineannealing.baselr">baseLr</a> : real, <a href="#fld-cosineannealing.etamin">etaMin</a> : real} -&gt; int -&gt; real
  val <a href="#val-cosinewarmup">cosineWarmup</a> :
    {<a href="#fld-cosinewarmup.warmupsteps">warmupSteps</a> : int, <a href="#fld-cosinewarmup.totalsteps">totalSteps</a> : int, <a href="#fld-cosinewarmup.baselr">baseLr</a> : real, <a href="#fld-cosinewarmup.minlr">minLr</a> : real} -&gt; int -&gt; real
  val <a href="#val-onecycle">oneCycle</a> :
    {<a href="#fld-onecycle.maxlr">maxLr</a> : real, <a href="#fld-onecycle.totalsteps">totalSteps</a> : int, <a href="#fld-onecycle.pctstart">pctStart</a> : real,
     <a href="#fld-onecycle.divfactor">divFactor</a> : real, <a href="#fld-onecycle.finaldivfactor">finalDivFactor</a> : real}
    -&gt; int -&gt; real
  val <a href="#val-plateauinit">plateauInit</a> : {
    <a href="#fld-plateauinit.mode">mode</a> : plateau_mode,
    <a href="#fld-plateauinit.factor">factor</a> : real,
    <a href="#fld-plateauinit.patience">patience</a> : int,
    <a href="#fld-plateauinit.threshold">threshold</a> : real,
    <a href="#fld-plateauinit.minlr">minLr</a> : real,
    <a href="#fld-plateauinit.initlr">initLr</a> : real
  } -&gt; plateau_state
  val <a href="#val-plateaustep">plateauStep</a> : real -&gt; plateau_state -&gt; plateau_state
  val <a href="#val-plateaulr">plateauLr</a> : plateau_state -&gt; real
end
</pre>

### <a name="type-plateau_mode"></a>`plateau_mode`

```sml
datatype plateau_mode =
    PlateauMin
  | PlateauMax
```

Metric optimization direction for `ReduceLROnPlateau`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-plateaumin"></a>`PlateauMin` |  | Lower metric values are better (e.g. validation loss). |
| <a name="con-plateaumax"></a>`PlateauMax` |  | Higher metric values are better (e.g. accuracy). |

### <a name="type-plateau_state"></a>`plateau_state`

```sml
type plateau_state
```

Immutable state for `ReduceLROnPlateau`.

## Pure Learning-Rate Schedules

### <a name="val-constant"></a>`constant`

```sml
val constant : real -> int -> real
```

`constant lr step` returns constant learning rate `lr`.

### <a name="val-linearwarmup"></a>`linearWarmup`

```sml
val linearWarmup : {warmupSteps : int, baseLr : real, endLr : real} -> int -> real
```

`linearWarmup {warmupSteps, baseLr, endLr} step` ramps linearly from `baseLr` to `endLr`.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` on invalid step count or non-finite rates.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-linearwarmup.warmupsteps"></a>`warmupSteps` | `int` |  |
| <a name="fld-linearwarmup.baselr"></a>`baseLr` | `real` |  |
| <a name="fld-linearwarmup.endlr"></a>`endLr` | `real` |  |

### <a name="val-steplr"></a>`stepLr`

```sml
val stepLr : {stepSize : int, gamma : real, baseLr : real} -> int -> real
```

`stepLr {stepSize, gamma, baseLr} step` decays `baseLr` by `gamma` every `stepSize` steps.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` if `stepSize <= 0` or parameters are non-finite.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-steplr.stepsize"></a>`stepSize` | `int` |  |
| <a name="fld-steplr.gamma"></a>`gamma` | `real` |  |
| <a name="fld-steplr.baselr"></a>`baseLr` | `real` |  |

### <a name="val-multisteplr"></a>`multiStepLr`

```sml
val multiStepLr : {milestones : int list, gamma : real, baseLr : real} -> int -> real
```

`multiStepLr {milestones, gamma, baseLr} step` decays by `gamma` at each milestone passed.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` if parameters are non-finite.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-multisteplr.milestones"></a>`milestones` | `int list` |  |
| <a name="fld-multisteplr.gamma"></a>`gamma` | `real` |  |
| <a name="fld-multisteplr.baselr"></a>`baseLr` | `real` |  |

### <a name="val-exponentiallr"></a>`exponentialLr`

```sml
val exponentialLr : {gamma : real, baseLr : real} -> int -> real
```

`exponentialLr {gamma, baseLr} step` evaluates `baseLr * gamma^step`.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` if parameters are non-finite or `gamma < 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-exponentiallr.gamma"></a>`gamma` | `real` |  |
| <a name="fld-exponentiallr.baselr"></a>`baseLr` | `real` |  |

### <a name="val-cosineannealing"></a>`cosineAnnealing`

```sml
val cosineAnnealing : {tMax : int, baseLr : real, etaMin : real} -> int -> real
```

`cosineAnnealing {tMax, baseLr, etaMin} step` decays smoothly with cosine annealing.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` if `tMax <= 0` or rates are non-finite.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cosineannealing.tmax"></a>`tMax` | `int` |  |
| <a name="fld-cosineannealing.baselr"></a>`baseLr` | `real` |  |
| <a name="fld-cosineannealing.etamin"></a>`etaMin` | `real` |  |

### <a name="val-cosinewarmup"></a>`cosineWarmup`

```sml
val cosineWarmup :
  {warmupSteps : int, totalSteps : int, baseLr : real, minLr : real} -> int -> real
```

`cosineWarmup cfg step` linearly warms up then cosine-decays to `minLr`.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` on invalid step counts or non-finite rates.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cosinewarmup.warmupsteps"></a>`warmupSteps` | `int` |  |
| <a name="fld-cosinewarmup.totalsteps"></a>`totalSteps` | `int` |  |
| <a name="fld-cosinewarmup.baselr"></a>`baseLr` | `real` |  |
| <a name="fld-cosinewarmup.minlr"></a>`minLr` | `real` |  |

### <a name="val-onecycle"></a>`oneCycle`

```sml
val oneCycle :
  {maxLr : real, totalSteps : int, pctStart : real,
   divFactor : real, finalDivFactor : real}
  -> int -> real
```

`oneCycle cfg step` implements Smith's 1-cycle learning-rate policy.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` on invalid counts, factors, or `pctStart`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-onecycle.maxlr"></a>`maxLr` | `real` |  |
| <a name="fld-onecycle.totalsteps"></a>`totalSteps` | `int` |  |
| <a name="fld-onecycle.pctstart"></a>`pctStart` | `real` |  |
| <a name="fld-onecycle.divfactor"></a>`divFactor` | `real` |  |
| <a name="fld-onecycle.finaldivfactor"></a>`finalDivFactor` | `real` |  |

## Stateful ReduceLROnPlateau

### <a name="val-plateauinit"></a>`plateauInit`

```sml
val plateauInit : {
  mode : plateau_mode,
  factor : real,
  patience : int,
  threshold : real,
  minLr : real,
  initLr : real
} -> plateau_state
```

`plateauInit cfg` initializes a `ReduceLROnPlateau` tracker.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` on invalid factor, patience, or rates.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-plateauinit.mode"></a>`mode` | `plateau_mode` |  |
| <a name="fld-plateauinit.factor"></a>`factor` | `real` |  |
| <a name="fld-plateauinit.patience"></a>`patience` | `int` |  |
| <a name="fld-plateauinit.threshold"></a>`threshold` | `real` |  |
| <a name="fld-plateauinit.minlr"></a>`minLr` | `real` |  |
| <a name="fld-plateauinit.initlr"></a>`initLr` | `real` |  |

### <a name="val-plateaustep"></a>`plateauStep`

```sml
val plateauStep : real -> plateau_state -> plateau_state
```

`plateauStep metric st` updates `st` with the observed validation `metric`.

### <a name="val-plateaulr"></a>`plateauLr`

```sml
val plateauLr : plateau_state -> real
```

`plateauLr st` returns the current learning rate of `st`.

---

<sub>Generated by runedoc from lib/nn/nn\_sched\_sig.sml; do not edit.</sub>
