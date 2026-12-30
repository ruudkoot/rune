# signature NAG_G12

[NAG Compatibility: Statistics, Probability &amp; Time Series (G01-G22)](../README.md) &rsaquo; Mathematics &rsaquo; **NAG_G12**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 14 of 14 entries documented |
| Tests | not listed |
| Source | [lib/compat/nag/stats/nag\_g12\_sig.sml](../../../../../lib/compat/nag/stats/nag_g12_sig.sml) |

## Synopsis

```sml
signature NAG_G12
structure NagG12 :> NAG_G12
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NagG12`](../str/NagG12.md) | NAG Mark 31.1 Chapter G12 compatibility facade. | [lib/compat/nag/stats/nag\_g12.sml](../../../../../lib/compat/nag/stats/nag_g12.sml) |

NAG Mark 31.1 Chapter `G12` compatibility facade: actuarial life tables,
Kaplan-Meier, Nelson-Aalen, Turnbull EM, Aalen-Johansen, log-rank tests,
Cox proportional hazards, Fine-Gray, and parametric AFT survival models.

**Equivalents** NAG Mark 31.1 `G12` ([`g12aa`](#val-g12aa), [`g12ab`](#val-g12ab), [`g12ac`](#val-g12ac), [`g12ad`](#val-g12ad),
[`g12ba`](#val-g12ba), [`g12za`](#val-g12za)); [`Survival`](../../../stats/str/Survival.md).

## Interface

<pre>
signature NAG_G12 =
sig
  val <a href="#val-g12aa">g12aa</a> : {
    <a href="#fld-g12aa.time">time</a> : Tensor.f64,
    <a href="#fld-g12aa.event">event</a> : Tensor.i64,
    <a href="#fld-g12aa.breaks">breaks</a> : RealVector.vector,
    <a href="#fld-g12aa.conflevel">confLevel</a> : real
  } -&gt; Survival.life_table_fit
  val <a href="#val-nag_surviv_life_table">nag_surviv_life_table</a> : {
    <a href="#fld-nag_surviv_life_table.time">time</a> : Tensor.f64,
    <a href="#fld-nag_surviv_life_table.event">event</a> : Tensor.i64,
    <a href="#fld-nag_surviv_life_table.breaks">breaks</a> : RealVector.vector,
    <a href="#fld-nag_surviv_life_table.conflevel">confLevel</a> : real
  } -&gt; Survival.life_table_fit
  val <a href="#val-g12ab">g12ab</a> : {
    <a href="#fld-g12ab.breaks">breaks</a> : RealVector.vector,
    <a href="#fld-g12ab.nenter0">nEnter0</a> : real,
    <a href="#fld-g12ab.nwithdraw">nWithdraw</a> : RealVector.vector,
    <a href="#fld-g12ab.ndeath">nDeath</a> : RealVector.vector,
    <a href="#fld-g12ab.conflevel">confLevel</a> : real
  } -&gt; Survival.life_table_fit
  val <a href="#val-nag_surviv_life_table_counts">nag_surviv_life_table_counts</a> : {
    <a href="#fld-nag_surviv_life_table_counts.breaks">breaks</a> : RealVector.vector,
    <a href="#fld-nag_surviv_life_table_counts.nenter0">nEnter0</a> : real,
    <a href="#fld-nag_surviv_life_table_counts.nwithdraw">nWithdraw</a> : RealVector.vector,
    <a href="#fld-nag_surviv_life_table_counts.ndeath">nDeath</a> : RealVector.vector,
    <a href="#fld-nag_surviv_life_table_counts.conflevel">confLevel</a> : real
  } -&gt; Survival.life_table_fit
  val <a href="#val-g12ac">g12ac</a> : {
    <a href="#fld-g12ac.time">time</a> : Tensor.f64,
    <a href="#fld-g12ac.event">event</a> : Tensor.i64,
    <a href="#fld-g12ac.entry">entry</a> : Tensor.f64 option,
    <a href="#fld-g12ac.weights">weights</a> : Tensor.f64 option,
    <a href="#fld-g12ac.conflevel">confLevel</a> : real
  } -&gt; Survival.km_fit
  val <a href="#val-nag_surviv_kaplan_meier">nag_surviv_kaplan_meier</a> : {
    <a href="#fld-nag_surviv_kaplan_meier.time">time</a> : Tensor.f64,
    <a href="#fld-nag_surviv_kaplan_meier.event">event</a> : Tensor.i64,
    <a href="#fld-nag_surviv_kaplan_meier.entry">entry</a> : Tensor.f64 option,
    <a href="#fld-nag_surviv_kaplan_meier.weights">weights</a> : Tensor.f64 option,
    <a href="#fld-nag_surviv_kaplan_meier.conflevel">confLevel</a> : real
  } -&gt; Survival.km_fit
  val <a href="#val-g12ad">g12ad</a> : {
    <a href="#fld-g12ad.time">time</a> : Tensor.f64,
    <a href="#fld-g12ad.event">event</a> : Tensor.i64,
    <a href="#fld-g12ad.entry">entry</a> : Tensor.f64 option,
    <a href="#fld-g12ad.weights">weights</a> : Tensor.f64 option,
    <a href="#fld-g12ad.conflevel">confLevel</a> : real
  } -&gt; Survival.nelson_aalen_fit
  val <a href="#val-nag_surviv_nelson_aalen">nag_surviv_nelson_aalen</a> : {
    <a href="#fld-nag_surviv_nelson_aalen.time">time</a> : Tensor.f64,
    <a href="#fld-nag_surviv_nelson_aalen.event">event</a> : Tensor.i64,
    <a href="#fld-nag_surviv_nelson_aalen.entry">entry</a> : Tensor.f64 option,
    <a href="#fld-nag_surviv_nelson_aalen.weights">weights</a> : Tensor.f64 option,
    <a href="#fld-nag_surviv_nelson_aalen.conflevel">confLevel</a> : real
  } -&gt; Survival.nelson_aalen_fit
  val <a href="#val-g12ae">g12ae</a> : {
    <a href="#fld-g12ae.time">time</a> : Tensor.f64,
    <a href="#fld-g12ae.event">event</a> : Tensor.i64,
    <a href="#fld-g12ae.group">group</a> : Tensor.i64,
    <a href="#fld-g12ae.strata">strata</a> : Tensor.i64 option,
    <a href="#fld-g12ae.weight">weight</a> : Survival.diff_weight
  } -&gt; Survival.surv_diff_result
  val <a href="#val-nag_surviv_logrank">nag_surviv_logrank</a> : {
    <a href="#fld-nag_surviv_logrank.time">time</a> : Tensor.f64,
    <a href="#fld-nag_surviv_logrank.event">event</a> : Tensor.i64,
    <a href="#fld-nag_surviv_logrank.group">group</a> : Tensor.i64,
    <a href="#fld-nag_surviv_logrank.strata">strata</a> : Tensor.i64 option,
    <a href="#fld-nag_surviv_logrank.weight">weight</a> : Survival.diff_weight
  } -&gt; Survival.surv_diff_result
  val <a href="#val-g12ba">g12ba</a> : {
    <a href="#fld-g12ba.time">time</a> : Tensor.f64,
    <a href="#fld-g12ba.event">event</a> : Tensor.i64,
    <a href="#fld-g12ba.x">x</a> : Tensor.f64,
    <a href="#fld-g12ba.starttime">startTime</a> : Tensor.f64 option,
    <a href="#fld-g12ba.strata">strata</a> : Tensor.i64 option,
    <a href="#fld-g12ba.offset">offset</a> : Tensor.f64 option,
    <a href="#fld-g12ba.weights">weights</a> : Tensor.f64 option,
    <a href="#fld-g12ba.cluster">cluster</a> : Tensor.i64 option,
    <a href="#fld-g12ba.robust">robust</a> : bool,
    <a href="#fld-g12ba.tiemethod">tieMethod</a> : Survival.tie_method,
    <a href="#fld-g12ba.ridge">ridge</a> : real,
    <a href="#fld-g12ba.featurenames">featureNames</a> : string vector option,
    <a href="#fld-g12ba.alpha">alpha</a> : real,
    <a href="#fld-g12ba.maxiter">maxIter</a> : int,
    <a href="#fld-g12ba.tol">tol</a> : real
  } -&gt; Survival.cox_fit
  val <a href="#val-nag_surviv_cox_model">nag_surviv_cox_model</a> : {
    <a href="#fld-nag_surviv_cox_model.time">time</a> : Tensor.f64,
    <a href="#fld-nag_surviv_cox_model.event">event</a> : Tensor.i64,
    <a href="#fld-nag_surviv_cox_model.x">x</a> : Tensor.f64,
    <a href="#fld-nag_surviv_cox_model.starttime">startTime</a> : Tensor.f64 option,
    <a href="#fld-nag_surviv_cox_model.strata">strata</a> : Tensor.i64 option,
    <a href="#fld-nag_surviv_cox_model.offset">offset</a> : Tensor.f64 option,
    <a href="#fld-nag_surviv_cox_model.weights">weights</a> : Tensor.f64 option,
    <a href="#fld-nag_surviv_cox_model.cluster">cluster</a> : Tensor.i64 option,
    <a href="#fld-nag_surviv_cox_model.robust">robust</a> : bool,
    <a href="#fld-nag_surviv_cox_model.tiemethod">tieMethod</a> : Survival.tie_method,
    <a href="#fld-nag_surviv_cox_model.ridge">ridge</a> : real,
    <a href="#fld-nag_surviv_cox_model.featurenames">featureNames</a> : string vector option,
    <a href="#fld-nag_surviv_cox_model.alpha">alpha</a> : real,
    <a href="#fld-nag_surviv_cox_model.maxiter">maxIter</a> : int,
    <a href="#fld-nag_surviv_cox_model.tol">tol</a> : real
  } -&gt; Survival.cox_fit
  val <a href="#val-g12za">g12za</a> : {
    <a href="#fld-g12za.dist">dist</a> : Survival.aft_dist,
    <a href="#fld-g12za.time">time</a> : Tensor.f64,
    <a href="#fld-g12za.event">event</a> : Tensor.i64,
    <a href="#fld-g12za.x">x</a> : Tensor.f64,
    <a href="#fld-g12za.offset">offset</a> : Tensor.f64 option,
    <a href="#fld-g12za.weights">weights</a> : Tensor.f64 option,
    <a href="#fld-g12za.featurenames">featureNames</a> : string vector option,
    <a href="#fld-g12za.alpha">alpha</a> : real,
    <a href="#fld-g12za.maxiter">maxIter</a> : int,
    <a href="#fld-g12za.tol">tol</a> : real
  } -&gt; Survival.aft_fit
  val <a href="#val-nag_surviv_aft_model">nag_surviv_aft_model</a> : {
    <a href="#fld-nag_surviv_aft_model.dist">dist</a> : Survival.aft_dist,
    <a href="#fld-nag_surviv_aft_model.time">time</a> : Tensor.f64,
    <a href="#fld-nag_surviv_aft_model.event">event</a> : Tensor.i64,
    <a href="#fld-nag_surviv_aft_model.x">x</a> : Tensor.f64,
    <a href="#fld-nag_surviv_aft_model.offset">offset</a> : Tensor.f64 option,
    <a href="#fld-nag_surviv_aft_model.weights">weights</a> : Tensor.f64 option,
    <a href="#fld-nag_surviv_aft_model.featurenames">featureNames</a> : string vector option,
    <a href="#fld-nag_surviv_aft_model.alpha">alpha</a> : real,
    <a href="#fld-nag_surviv_aft_model.maxiter">maxIter</a> : int,
    <a href="#fld-nag_surviv_aft_model.tol">tol</a> : real
  } -&gt; Survival.aft_fit
end
</pre>

### <a name="val-g12aa"></a>`g12aa`

```sml
val g12aa : {
  time : Tensor.f64,
  event : Tensor.i64,
  breaks : RealVector.vector,
  confLevel : real
} -> Survival.life_table_fit
```

`g12aa spec` tabulates raw survival data into an actuarial life table ([`Survival.lifeTable`](../../../stats/sig/SURVIVAL.md#val-lifetable)).

**Equivalents** NAG [`g12aa`](#val-g12aa) ([`nag_surviv_life_table`](#val-nag_surviv_life_table)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g12aa.time"></a>`time` | `Tensor.f64` |  |
| <a name="fld-g12aa.event"></a>`event` | `Tensor.i64` |  |
| <a name="fld-g12aa.breaks"></a>`breaks` | `RealVector.vector` |  |
| <a name="fld-g12aa.conflevel"></a>`confLevel` | `real` |  |

### <a name="val-nag_surviv_life_table"></a>`nag_surviv_life_table`

```sml
val nag_surviv_life_table : {
  time : Tensor.f64,
  event : Tensor.i64,
  breaks : RealVector.vector,
  confLevel : real
} -> Survival.life_table_fit
```

`nag_surviv_life_table spec` constructs an actuarial life table from raw data ([`g12aa`](#val-g12aa)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_surviv_life_table.time"></a>`time` | `Tensor.f64` |  |
| <a name="fld-nag_surviv_life_table.event"></a>`event` | `Tensor.i64` |  |
| <a name="fld-nag_surviv_life_table.breaks"></a>`breaks` | `RealVector.vector` |  |
| <a name="fld-nag_surviv_life_table.conflevel"></a>`confLevel` | `real` |  |

### <a name="val-g12ab"></a>`g12ab`

```sml
val g12ab : {
  breaks : RealVector.vector,
  nEnter0 : real,
  nWithdraw : RealVector.vector,
  nDeath : RealVector.vector,
  confLevel : real
} -> Survival.life_table_fit
```

`g12ab spec` constructs an actuarial life table from interval counts ([`Survival.lifeTableFromCounts`](../../../stats/sig/SURVIVAL.md#val-lifetablefromcounts)).

**Equivalents** NAG [`g12aa`](#val-g12aa) ([`nag_surviv_life_table_counts`](#val-nag_surviv_life_table_counts)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g12ab.breaks"></a>`breaks` | `RealVector.vector` |  |
| <a name="fld-g12ab.nenter0"></a>`nEnter0` | `real` |  |
| <a name="fld-g12ab.nwithdraw"></a>`nWithdraw` | `RealVector.vector` |  |
| <a name="fld-g12ab.ndeath"></a>`nDeath` | `RealVector.vector` |  |
| <a name="fld-g12ab.conflevel"></a>`confLevel` | `real` |  |

### <a name="val-nag_surviv_life_table_counts"></a>`nag_surviv_life_table_counts`

```sml
val nag_surviv_life_table_counts : {
  breaks : RealVector.vector,
  nEnter0 : real,
  nWithdraw : RealVector.vector,
  nDeath : RealVector.vector,
  confLevel : real
} -> Survival.life_table_fit
```

`nag_surviv_life_table_counts spec` constructs a life table from grouped counts ([`g12ab`](#val-g12ab)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_surviv_life_table_counts.breaks"></a>`breaks` | `RealVector.vector` |  |
| <a name="fld-nag_surviv_life_table_counts.nenter0"></a>`nEnter0` | `real` |  |
| <a name="fld-nag_surviv_life_table_counts.nwithdraw"></a>`nWithdraw` | `RealVector.vector` |  |
| <a name="fld-nag_surviv_life_table_counts.ndeath"></a>`nDeath` | `RealVector.vector` |  |
| <a name="fld-nag_surviv_life_table_counts.conflevel"></a>`confLevel` | `real` |  |

### <a name="val-g12ac"></a>`g12ac`

```sml
val g12ac : {
  time : Tensor.f64,
  event : Tensor.i64,
  entry : Tensor.f64 option,
  weights : Tensor.f64 option,
  confLevel : real
} -> Survival.km_fit
```

`g12ac spec` computes the Kaplan-Meier survival curve estimator ([`Survival.kaplanMeier`](../../../stats/sig/SURVIVAL.md#val-kaplanmeier)).

**Equivalents** NAG [`g12aa`](#val-g12aa)/[`g12ac`](#val-g12ac) ([`nag_surviv_kaplan_meier`](#val-nag_surviv_kaplan_meier)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g12ac.time"></a>`time` | `Tensor.f64` |  |
| <a name="fld-g12ac.event"></a>`event` | `Tensor.i64` |  |
| <a name="fld-g12ac.entry"></a>`entry` | `Tensor.f64 option` |  |
| <a name="fld-g12ac.weights"></a>`weights` | `Tensor.f64 option` |  |
| <a name="fld-g12ac.conflevel"></a>`confLevel` | `real` |  |

### <a name="val-nag_surviv_kaplan_meier"></a>`nag_surviv_kaplan_meier`

```sml
val nag_surviv_kaplan_meier : {
  time : Tensor.f64,
  event : Tensor.i64,
  entry : Tensor.f64 option,
  weights : Tensor.f64 option,
  confLevel : real
} -> Survival.km_fit
```

`nag_surviv_kaplan_meier spec` computes the Kaplan-Meier estimator ([`g12ac`](#val-g12ac)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_surviv_kaplan_meier.time"></a>`time` | `Tensor.f64` |  |
| <a name="fld-nag_surviv_kaplan_meier.event"></a>`event` | `Tensor.i64` |  |
| <a name="fld-nag_surviv_kaplan_meier.entry"></a>`entry` | `Tensor.f64 option` |  |
| <a name="fld-nag_surviv_kaplan_meier.weights"></a>`weights` | `Tensor.f64 option` |  |
| <a name="fld-nag_surviv_kaplan_meier.conflevel"></a>`confLevel` | `real` |  |

### <a name="val-g12ad"></a>`g12ad`

```sml
val g12ad : {
  time : Tensor.f64,
  event : Tensor.i64,
  entry : Tensor.f64 option,
  weights : Tensor.f64 option,
  confLevel : real
} -> Survival.nelson_aalen_fit
```

`g12ad spec` computes the Nelson-Aalen cumulative hazard estimator ([`Survival.nelsonAalen`](../../../stats/sig/SURVIVAL.md#val-nelsonaalen)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g12ad.time"></a>`time` | `Tensor.f64` |  |
| <a name="fld-g12ad.event"></a>`event` | `Tensor.i64` |  |
| <a name="fld-g12ad.entry"></a>`entry` | `Tensor.f64 option` |  |
| <a name="fld-g12ad.weights"></a>`weights` | `Tensor.f64 option` |  |
| <a name="fld-g12ad.conflevel"></a>`confLevel` | `real` |  |

### <a name="val-nag_surviv_nelson_aalen"></a>`nag_surviv_nelson_aalen`

```sml
val nag_surviv_nelson_aalen : {
  time : Tensor.f64,
  event : Tensor.i64,
  entry : Tensor.f64 option,
  weights : Tensor.f64 option,
  confLevel : real
} -> Survival.nelson_aalen_fit
```

`nag_surviv_nelson_aalen spec` computes the Nelson-Aalen estimator ([`g12ad`](#val-g12ad)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_surviv_nelson_aalen.time"></a>`time` | `Tensor.f64` |  |
| <a name="fld-nag_surviv_nelson_aalen.event"></a>`event` | `Tensor.i64` |  |
| <a name="fld-nag_surviv_nelson_aalen.entry"></a>`entry` | `Tensor.f64 option` |  |
| <a name="fld-nag_surviv_nelson_aalen.weights"></a>`weights` | `Tensor.f64 option` |  |
| <a name="fld-nag_surviv_nelson_aalen.conflevel"></a>`confLevel` | `real` |  |

### <a name="val-g12ae"></a>`g12ae`

```sml
val g12ae : {
  time : Tensor.f64,
  event : Tensor.i64,
  group : Tensor.i64,
  strata : Tensor.i64 option,
  weight : Survival.diff_weight
} -> Survival.surv_diff_result
```

`g12ae spec` tests multi-group survival curve equality via weighted log-rank tests ([`Survival.survDiff`](../../../stats/sig/SURVIVAL.md#val-survdiff)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g12ae.time"></a>`time` | `Tensor.f64` |  |
| <a name="fld-g12ae.event"></a>`event` | `Tensor.i64` |  |
| <a name="fld-g12ae.group"></a>`group` | `Tensor.i64` |  |
| <a name="fld-g12ae.strata"></a>`strata` | `Tensor.i64 option` |  |
| <a name="fld-g12ae.weight"></a>`weight` | `Survival.diff_weight` |  |

### <a name="val-nag_surviv_logrank"></a>`nag_surviv_logrank`

```sml
val nag_surviv_logrank : {
  time : Tensor.f64,
  event : Tensor.i64,
  group : Tensor.i64,
  strata : Tensor.i64 option,
  weight : Survival.diff_weight
} -> Survival.surv_diff_result
```

`nag_surviv_logrank spec` performs a weighted log-rank survival test ([`g12ae`](#val-g12ae)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_surviv_logrank.time"></a>`time` | `Tensor.f64` |  |
| <a name="fld-nag_surviv_logrank.event"></a>`event` | `Tensor.i64` |  |
| <a name="fld-nag_surviv_logrank.group"></a>`group` | `Tensor.i64` |  |
| <a name="fld-nag_surviv_logrank.strata"></a>`strata` | `Tensor.i64 option` |  |
| <a name="fld-nag_surviv_logrank.weight"></a>`weight` | `Survival.diff_weight` |  |

### <a name="val-g12ba"></a>`g12ba`

```sml
val g12ba : {
  time : Tensor.f64,
  event : Tensor.i64,
  x : Tensor.f64,
  startTime : Tensor.f64 option,
  strata : Tensor.i64 option,
  offset : Tensor.f64 option,
  weights : Tensor.f64 option,
  cluster : Tensor.i64 option,
  robust : bool,
  tieMethod : Survival.tie_method,
  ridge : real,
  featureNames : string vector option,
  alpha : real,
  maxIter : int,
  tol : real
} -> Survival.cox_fit
```

`g12ba spec` fits a Cox proportional hazards regression model ([`Survival.fitCoxPh`](../../../stats/sig/SURVIVAL.md#val-fitcoxph)).

**Equivalents** NAG [`g12ba`](#val-g12ba) ([`nag_surviv_cox_model`](#val-nag_surviv_cox_model)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g12ba.time"></a>`time` | `Tensor.f64` |  |
| <a name="fld-g12ba.event"></a>`event` | `Tensor.i64` |  |
| <a name="fld-g12ba.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-g12ba.starttime"></a>`startTime` | `Tensor.f64 option` |  |
| <a name="fld-g12ba.strata"></a>`strata` | `Tensor.i64 option` |  |
| <a name="fld-g12ba.offset"></a>`offset` | `Tensor.f64 option` |  |
| <a name="fld-g12ba.weights"></a>`weights` | `Tensor.f64 option` |  |
| <a name="fld-g12ba.cluster"></a>`cluster` | `Tensor.i64 option` |  |
| <a name="fld-g12ba.robust"></a>`robust` | `bool` |  |
| <a name="fld-g12ba.tiemethod"></a>`tieMethod` | `Survival.tie_method` |  |
| <a name="fld-g12ba.ridge"></a>`ridge` | `real` |  |
| <a name="fld-g12ba.featurenames"></a>`featureNames` | `string vector option` |  |
| <a name="fld-g12ba.alpha"></a>`alpha` | `real` |  |
| <a name="fld-g12ba.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-g12ba.tol"></a>`tol` | `real` |  |

### <a name="val-nag_surviv_cox_model"></a>`nag_surviv_cox_model`

```sml
val nag_surviv_cox_model : {
  time : Tensor.f64,
  event : Tensor.i64,
  x : Tensor.f64,
  startTime : Tensor.f64 option,
  strata : Tensor.i64 option,
  offset : Tensor.f64 option,
  weights : Tensor.f64 option,
  cluster : Tensor.i64 option,
  robust : bool,
  tieMethod : Survival.tie_method,
  ridge : real,
  featureNames : string vector option,
  alpha : real,
  maxIter : int,
  tol : real
} -> Survival.cox_fit
```

`nag_surviv_cox_model spec` fits a Cox proportional hazards model ([`g12ba`](#val-g12ba)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_surviv_cox_model.time"></a>`time` | `Tensor.f64` |  |
| <a name="fld-nag_surviv_cox_model.event"></a>`event` | `Tensor.i64` |  |
| <a name="fld-nag_surviv_cox_model.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-nag_surviv_cox_model.starttime"></a>`startTime` | `Tensor.f64 option` |  |
| <a name="fld-nag_surviv_cox_model.strata"></a>`strata` | `Tensor.i64 option` |  |
| <a name="fld-nag_surviv_cox_model.offset"></a>`offset` | `Tensor.f64 option` |  |
| <a name="fld-nag_surviv_cox_model.weights"></a>`weights` | `Tensor.f64 option` |  |
| <a name="fld-nag_surviv_cox_model.cluster"></a>`cluster` | `Tensor.i64 option` |  |
| <a name="fld-nag_surviv_cox_model.robust"></a>`robust` | `bool` |  |
| <a name="fld-nag_surviv_cox_model.tiemethod"></a>`tieMethod` | `Survival.tie_method` |  |
| <a name="fld-nag_surviv_cox_model.ridge"></a>`ridge` | `real` |  |
| <a name="fld-nag_surviv_cox_model.featurenames"></a>`featureNames` | `string vector option` |  |
| <a name="fld-nag_surviv_cox_model.alpha"></a>`alpha` | `real` |  |
| <a name="fld-nag_surviv_cox_model.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-nag_surviv_cox_model.tol"></a>`tol` | `real` |  |

### <a name="val-g12za"></a>`g12za`

```sml
val g12za : {
  dist : Survival.aft_dist,
  time : Tensor.f64,
  event : Tensor.i64,
  x : Tensor.f64,
  offset : Tensor.f64 option,
  weights : Tensor.f64 option,
  featureNames : string vector option,
  alpha : real,
  maxIter : int,
  tol : real
} -> Survival.aft_fit
```

`g12za spec` fits a parametric accelerated failure time (AFT) model ([`Survival.fitAft`](../../../stats/sig/SURVIVAL.md#val-fitaft)).

**Equivalents** NAG [`g12za`](#val-g12za) ([`nag_surviv_aft_model`](#val-nag_surviv_aft_model)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g12za.dist"></a>`dist` | `Survival.aft_dist` |  |
| <a name="fld-g12za.time"></a>`time` | `Tensor.f64` |  |
| <a name="fld-g12za.event"></a>`event` | `Tensor.i64` |  |
| <a name="fld-g12za.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-g12za.offset"></a>`offset` | `Tensor.f64 option` |  |
| <a name="fld-g12za.weights"></a>`weights` | `Tensor.f64 option` |  |
| <a name="fld-g12za.featurenames"></a>`featureNames` | `string vector option` |  |
| <a name="fld-g12za.alpha"></a>`alpha` | `real` |  |
| <a name="fld-g12za.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-g12za.tol"></a>`tol` | `real` |  |

### <a name="val-nag_surviv_aft_model"></a>`nag_surviv_aft_model`

```sml
val nag_surviv_aft_model : {
  dist : Survival.aft_dist,
  time : Tensor.f64,
  event : Tensor.i64,
  x : Tensor.f64,
  offset : Tensor.f64 option,
  weights : Tensor.f64 option,
  featureNames : string vector option,
  alpha : real,
  maxIter : int,
  tol : real
} -> Survival.aft_fit
```

`nag_surviv_aft_model spec` fits a parametric AFT survival model ([`g12za`](#val-g12za)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_surviv_aft_model.dist"></a>`dist` | `Survival.aft_dist` |  |
| <a name="fld-nag_surviv_aft_model.time"></a>`time` | `Tensor.f64` |  |
| <a name="fld-nag_surviv_aft_model.event"></a>`event` | `Tensor.i64` |  |
| <a name="fld-nag_surviv_aft_model.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-nag_surviv_aft_model.offset"></a>`offset` | `Tensor.f64 option` |  |
| <a name="fld-nag_surviv_aft_model.weights"></a>`weights` | `Tensor.f64 option` |  |
| <a name="fld-nag_surviv_aft_model.featurenames"></a>`featureNames` | `string vector option` |  |
| <a name="fld-nag_surviv_aft_model.alpha"></a>`alpha` | `real` |  |
| <a name="fld-nag_surviv_aft_model.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-nag_surviv_aft_model.tol"></a>`tol` | `real` |  |

---

<sub>Generated by runedoc from lib/compat/nag/stats/nag\_g12\_sig.sml; do not edit.</sub>
