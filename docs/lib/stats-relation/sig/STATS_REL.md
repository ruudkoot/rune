# signature STATS_REL

[Stats Relation](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **STATS_REL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 34 of 34 entries documented |
| Tests | not listed |
| Source | [lib/stats/relation/stats\_rel\_sig.sml](../../../../lib/stats/relation/stats_rel_sig.sml) |

## Synopsis

```sml
signature STATS_REL
structure StatsRel :> STATS_REL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`StatsRel`](../str/StatsRel.md) | Relational DataFrame bridge between `lib/relation` (`Rel.t`), `lib/calendar` (`CalendarSeries`), and `lib/stats`: Wilkinson formula materialization, chronological time-series extraction, formula-driven model wrappers, and `broom`\-style `tidy`, `glance`, and `augment` tables. | [lib/stats/relation/stats\_rel.sml](../../../../lib/stats/relation/stats_rel.sml) |

Relational DataFrame bridge between `lib/relation` ([`Rel.t`](../../relation/sig/REL.md#type-t)),
`lib/calendar` ([`CalendarSeries`](../../calendar/str/CalendarSeries.md)), and `lib/stats`: Wilkinson formula
materialization, chronological time-series extraction, formula-driven
model wrappers, and `broom`\-style `tidy`, `glance`, and `augment` tables.

External equivalents: R `stats::model.matrix` \+ `broom::{tidy,glance,augment}`,
Python patsy / formulaic on pandas DataFrame, Julia StatsModels.jl.

## Contents

[Missing-Value Policy](#missing-value-policy) &middot;
[Formula Materialization &amp; Specialized Extractors](#formula-materialization--specialized-extractors) &middot;
[Formula-Driven Model Wrappers](#formula-driven-model-wrappers) &middot;
[\`broom\`-Style Tidy Coefficient Tables](#broom-style-tidy-coefficient-tables) &middot;
[\`broom\`-Style Glance Model Summaries](#broom-style-glance-model-summaries) &middot;
[\`broom\`-Style Augment Observation Columns](#broom-style-augment-observation-columns)

## Interface

<pre>
signature STATS_REL =
sig
  datatype <a href="#type-na_action">na_action</a> =
      <a href="#con-dropna">DropNa</a>
    | <a href="#con-failna">FailNa</a>
  val <a href="#val-modelmatrix">modelMatrix</a> : {
    <a href="#fld-modelmatrix.formula">formula</a> : StatsFormula.formula,
    <a href="#fld-modelmatrix.contrasts">contrasts</a> : (string * StatsFormula.contrast_kind) list,
    <a href="#fld-modelmatrix.naaction">naAction</a> : na_action
  } -&gt; Rel.t -&gt; {
    y : Tensor.f64 option,
    x : Tensor.f64,
    offset : Tensor.f64 option,
    featureNames : string vector,
    keptRows : Tensor.i64
  }
  val <a href="#val-mixedmodeldata">mixedModelData</a> : {
    <a href="#fld-mixedmodeldata.formula">formula</a> : StatsFormula.formula,
    <a href="#fld-mixedmodeldata.contrasts">contrasts</a> : (string * StatsFormula.contrast_kind) list,
    <a href="#fld-mixedmodeldata.naaction">naAction</a> : na_action
  } -&gt; Rel.t -&gt; {
    y : Tensor.f64 option,
    x : Tensor.f64,
    offset : Tensor.f64 option,
    random : MixedEffects.random_spec list,
    featureNames : string vector,
    keptRows : Tensor.i64
  }
  val <a href="#val-survivaldata">survivalData</a> : {
    <a href="#fld-survivaldata.formula">formula</a> : StatsFormula.formula,
    <a href="#fld-survivaldata.contrasts">contrasts</a> : (string * StatsFormula.contrast_kind) list,
    <a href="#fld-survivaldata.naaction">naAction</a> : na_action
  } -&gt; Rel.t -&gt; {
    startTime : Tensor.f64 option,
    time : Tensor.f64,
    event : Tensor.i64,
    x : Tensor.f64,
    offset : Tensor.f64 option,
    featureNames : string vector,
    keptRows : Tensor.i64
  }
  val <a href="#val-paneldata">panelData</a> : {
    <a href="#fld-paneldata.formula">formula</a> : StatsFormula.formula,
    <a href="#fld-paneldata.entitycol">entityCol</a> : string,
    <a href="#fld-paneldata.timecol">timeCol</a> : string option,
    <a href="#fld-paneldata.contrasts">contrasts</a> : (string * StatsFormula.contrast_kind) list,
    <a href="#fld-paneldata.naaction">naAction</a> : na_action
  } -&gt; Rel.t -&gt; {
    y : Tensor.f64 option,
    x : Tensor.f64,
    entityIds : Tensor.i64,
    timeIds : Tensor.i64 option,
    entityLabels : string vector,
    featureNames : string vector,
    keptRows : Tensor.i64
  }
  val <a href="#val-timeseriescolumn">timeSeriesColumn</a> : {
    <a href="#fld-timeseriescolumn.timecol">timeCol</a> : string,
    <a href="#fld-timeseriescolumn.valuecol">valueCol</a> : string,
    <a href="#fld-timeseriescolumn.naaction">naAction</a> : na_action
  } -&gt; Rel.t -&gt; {
    values : Tensor.f64,
    order : Tensor.i64,
    timed : real CalendarSeries.timed vector option
  }
  val <a href="#val-fromcalendartimed">fromCalendarTimed</a> : {
    <a href="#fld-fromcalendartimed.datecol">dateCol</a> : string,
    <a href="#fld-fromcalendartimed.valuecol">valueCol</a> : string
  } -&gt; real CalendarSeries.timed vector -&gt; Rel.t
  val <a href="#val-lmrel">lmRel</a> : {
    <a href="#fld-lmrel.formula">formula</a> : StatsFormula.formula,
    <a href="#fld-lmrel.contrasts">contrasts</a> : (string * StatsFormula.contrast_kind) list,
    <a href="#fld-lmrel.naaction">naAction</a> : na_action,
    <a href="#fld-lmrel.weights">weights</a> : string option,
    <a href="#fld-lmrel.covtype">covType</a> : Regression.cov_type,
    <a href="#fld-lmrel.alpha">alpha</a> : real
  } -&gt; Rel.t -&gt; Regression.ols_fit
  val <a href="#val-glmrel">glmRel</a> : {
    <a href="#fld-glmrel.formula">formula</a> : StatsFormula.formula,
    <a href="#fld-glmrel.family">family</a> : Glm.family,
    <a href="#fld-glmrel.link">link</a> : Glm.link,
    <a href="#fld-glmrel.contrasts">contrasts</a> : (string * StatsFormula.contrast_kind) list,
    <a href="#fld-glmrel.naaction">naAction</a> : na_action,
    <a href="#fld-glmrel.trials">trials</a> : string option,
    <a href="#fld-glmrel.weights">weights</a> : string option,
    <a href="#fld-glmrel.covtype">covType</a> : Regression.cov_type,
    <a href="#fld-glmrel.maxiter">maxIter</a> : int,
    <a href="#fld-glmrel.tol">tol</a> : real,
    <a href="#fld-glmrel.alpha">alpha</a> : real
  } -&gt; Rel.t -&gt; Glm.glm_fit
  val <a href="#val-gamrel">gamRel</a> : {
    <a href="#fld-gamrel.formula">formula</a> : StatsFormula.formula,
    <a href="#fld-gamrel.family">family</a> : Glm.family,
    <a href="#fld-gamrel.link">link</a> : Glm.link,
    <a href="#fld-gamrel.contrasts">contrasts</a> : (string * StatsFormula.contrast_kind) list,
    <a href="#fld-gamrel.naaction">naAction</a> : na_action,
    <a href="#fld-gamrel.weights">weights</a> : string option,
    <a href="#fld-gamrel.criterion">criterion</a> : Gam.criterion,
    <a href="#fld-gamrel.maxiter">maxIter</a> : int,
    <a href="#fld-gamrel.tol">tol</a> : real,
    <a href="#fld-gamrel.alpha">alpha</a> : real
  } -&gt; Rel.t -&gt; Gam.gam_fit
  val <a href="#val-lmerrel">lmerRel</a> : {
    <a href="#fld-lmerrel.formula">formula</a> : StatsFormula.formula,
    <a href="#fld-lmerrel.contrasts">contrasts</a> : (string * StatsFormula.contrast_kind) list,
    <a href="#fld-lmerrel.naaction">naAction</a> : na_action,
    <a href="#fld-lmerrel.reml">reml</a> : bool,
    <a href="#fld-lmerrel.weights">weights</a> : string option,
    <a href="#fld-lmerrel.maxiter">maxIter</a> : int,
    <a href="#fld-lmerrel.tol">tol</a> : real,
    <a href="#fld-lmerrel.alpha">alpha</a> : real
  } -&gt; Rel.t -&gt; MixedEffects.lmer_fit
  val <a href="#val-glmerrel">glmerRel</a> : {
    <a href="#fld-glmerrel.formula">formula</a> : StatsFormula.formula,
    <a href="#fld-glmerrel.family">family</a> : Glm.family,
    <a href="#fld-glmerrel.link">link</a> : Glm.link,
    <a href="#fld-glmerrel.nagq">nAgq</a> : int,
    <a href="#fld-glmerrel.contrasts">contrasts</a> : (string * StatsFormula.contrast_kind) list,
    <a href="#fld-glmerrel.naaction">naAction</a> : na_action,
    <a href="#fld-glmerrel.trials">trials</a> : string option,
    <a href="#fld-glmerrel.weights">weights</a> : string option,
    <a href="#fld-glmerrel.maxiter">maxIter</a> : int,
    <a href="#fld-glmerrel.tol">tol</a> : real,
    <a href="#fld-glmerrel.alpha">alpha</a> : real
  } -&gt; Rel.t -&gt; MixedEffects.glmer_fit
  val <a href="#val-coxphrel">coxPhRel</a> : {
    <a href="#fld-coxphrel.formula">formula</a> : StatsFormula.formula,
    <a href="#fld-coxphrel.contrasts">contrasts</a> : (string * StatsFormula.contrast_kind) list,
    <a href="#fld-coxphrel.naaction">naAction</a> : na_action,
    <a href="#fld-coxphrel.strata">strata</a> : string option,
    <a href="#fld-coxphrel.weights">weights</a> : string option,
    <a href="#fld-coxphrel.cluster">cluster</a> : string option,
    <a href="#fld-coxphrel.robust">robust</a> : bool,
    <a href="#fld-coxphrel.tiemethod">tieMethod</a> : Survival.tie_method,
    <a href="#fld-coxphrel.ridge">ridge</a> : real,
    <a href="#fld-coxphrel.alpha">alpha</a> : real,
    <a href="#fld-coxphrel.maxiter">maxIter</a> : int,
    <a href="#fld-coxphrel.tol">tol</a> : real
  } -&gt; Rel.t -&gt; Survival.cox_fit
  val <a href="#val-kmrel">kmRel</a> : {
    <a href="#fld-kmrel.formula">formula</a> : StatsFormula.formula,
    <a href="#fld-kmrel.naaction">naAction</a> : na_action,
    <a href="#fld-kmrel.weights">weights</a> : string option,
    <a href="#fld-kmrel.conflevel">confLevel</a> : real
  } -&gt; Rel.t -&gt; (string * Survival.km_fit) vector
  val <a href="#val-tidyols">tidyOls</a> : Regression.ols_fit -&gt; Rel.t
  val <a href="#val-tidyglm">tidyGlm</a> : Glm.glm_fit -&gt; Rel.t
  val <a href="#val-tidygam">tidyGam</a> : Gam.gam_fit -&gt; Rel.t
  val <a href="#val-tidylmer">tidyLmer</a> : MixedEffects.df_method -&gt; MixedEffects.lmer_fit -&gt; Rel.t
  val <a href="#val-tidycoxph">tidyCoxPh</a> : Survival.cox_fit -&gt; Rel.t
  val <a href="#val-tidyaft">tidyAft</a> : Survival.aft_fit -&gt; Rel.t
  val <a href="#val-tidyarima">tidyArima</a> : TimeSeries.arima_fit -&gt; Rel.t
  val <a href="#val-tidygarch">tidyGarch</a> : TimeSeries.garch_fit -&gt; Rel.t
  val <a href="#val-tidymcmc">tidyMcmc</a> : {<a href="#fld-tidymcmc.hdiprob">hdiProb</a> : real} -&gt; Mcmc.inference_data -&gt; Rel.t
  val <a href="#val-glanceols">glanceOls</a> : Regression.ols_fit -&gt; Rel.t
  val <a href="#val-glanceglm">glanceGlm</a> : Glm.glm_fit -&gt; Rel.t
  val <a href="#val-glancegam">glanceGam</a> : Gam.gam_fit -&gt; Rel.t
  val <a href="#val-glancelmer">glanceLmer</a> : MixedEffects.lmer_fit -&gt; Rel.t
  val <a href="#val-glancecoxph">glanceCoxPh</a> : Survival.cox_fit -&gt; Rel.t
  val <a href="#val-glanceaft">glanceAft</a> : Survival.aft_fit -&gt; Rel.t
  val <a href="#val-glancearima">glanceArima</a> : TimeSeries.arima_fit -&gt; Rel.t
  val <a href="#val-glancegarch">glanceGarch</a> : TimeSeries.garch_fit -&gt; Rel.t
  val <a href="#val-augmentols">augmentOls</a> : Regression.ols_fit -&gt; Rel.t -&gt; Rel.t
  val <a href="#val-augmentglm">augmentGlm</a> : Glm.glm_fit -&gt; Rel.t -&gt; Rel.t
  val <a href="#val-augmentlmer">augmentLmer</a> : MixedEffects.lmer_fit -&gt; Rel.t -&gt; Rel.t
end
</pre>

## Missing-Value Policy

### <a name="type-na_action"></a>`na_action`

```sml
datatype na_action =
    DropNa
  | FailNa
```

Missing-value handling policy for formula materialization and extraction.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-dropna"></a>`DropNa` |  | Drop rows with missing (`NULL`) or `NaN` entries in any referenced column. |
| <a name="con-failna"></a>`FailNa` |  | Raise `StatsError.Error` when any referenced column contains missing or `NaN` entries. |

## Formula Materialization &amp; Specialized Extractors

### <a name="val-modelmatrix"></a>`modelMatrix`

```sml
val modelMatrix : {
  formula : StatsFormula.formula,
  contrasts : (string * StatsFormula.contrast_kind) list,
  naAction : na_action
} -> Rel.t -> {
  y : Tensor.f64 option,
  x : Tensor.f64,
  offset : Tensor.f64 option,
  featureNames : string vector,
  keptRows : Tensor.i64
}
```

`modelMatrix spec rel` materializes a Wilkinson formula over `rel` into response, design matrix, and offset tensors.

Supports numeric (`KInt`, `KInt64`, `KReal`, `KBool`) and categorical
(`KString`) columns, [`StatsFormula.contrast_kind`](../../stats/sig/STATS_FORMULA.md#type-contrast_kind), interactions (`:`, `*`,
`/`, [`^`](../../basis/sig/STRING.md#val-op-caret)), `- 1` / `+ 0`, `.`, `poly`, `bs`, `ns`, `I`, and `offset`, using
a zero-copy [`RelCol.toRealVector`](../../relation/sig/REL_COL.md#val-torealvector) fast path where applicable.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on missing columns, invalid formulas, empty data, non-finite inputs, or resource limit violations.

**Example** `let val r = Rel.fromColumns [RelCol.fromList (RelCol.real "y") [1.0, 2.0, 3.0], RelCol.fromList (RelCol.real "x") [0.0, 1.0, 2.0]] val mm = modelMatrix {formula = StatsFormula.parse "y ~ x", contrasts = [], naAction = DropNa} r in Tensor.shape (#x mm) = [3, 2] end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-modelmatrix.formula"></a>`formula` | `StatsFormula.formula` |  |
| <a name="fld-modelmatrix.contrasts"></a>`contrasts` | `(string * StatsFormula.contrast_kind) list` |  |
| <a name="fld-modelmatrix.naaction"></a>`naAction` | `na_action` |  |

### <a name="val-mixedmodeldata"></a>`mixedModelData`

```sml
val mixedModelData : {
  formula : StatsFormula.formula,
  contrasts : (string * StatsFormula.contrast_kind) list,
  naAction : na_action
} -> Rel.t -> {
  y : Tensor.f64 option,
  x : Tensor.f64,
  offset : Tensor.f64 option,
  random : MixedEffects.random_spec list,
  featureNames : string vector,
  keptRows : Tensor.i64
}
```

`mixedModelData spec rel` extracts fixed-effect and `lme4`\-style random-effect design inputs from `rel`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on missing columns, invalid formulas, missing data, or limit violations.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mixedmodeldata.formula"></a>`formula` | `StatsFormula.formula` |  |
| <a name="fld-mixedmodeldata.contrasts"></a>`contrasts` | `(string * StatsFormula.contrast_kind) list` |  |
| <a name="fld-mixedmodeldata.naaction"></a>`naAction` | `na_action` |  |

### <a name="val-survivaldata"></a>`survivalData`

```sml
val survivalData : {
  formula : StatsFormula.formula,
  contrasts : (string * StatsFormula.contrast_kind) list,
  naAction : na_action
} -> Rel.t -> {
  startTime : Tensor.f64 option,
  time : Tensor.f64,
  event : Tensor.i64,
  x : Tensor.f64,
  offset : Tensor.f64 option,
  featureNames : string vector,
  keptRows : Tensor.i64
}
```

`survivalData spec rel` extracts survival times, event indicators, and covariate matrix from `rel`.

Requires a `Surv(time, event)` or `Surv(start, stop, event)` formula left-hand side.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on missing `Surv(...)` LHS, missing columns, empty data, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-survivaldata.formula"></a>`formula` | `StatsFormula.formula` |  |
| <a name="fld-survivaldata.contrasts"></a>`contrasts` | `(string * StatsFormula.contrast_kind) list` |  |
| <a name="fld-survivaldata.naaction"></a>`naAction` | `na_action` |  |

### <a name="val-paneldata"></a>`panelData`

```sml
val panelData : {
  formula : StatsFormula.formula,
  entityCol : string,
  timeCol : string option,
  contrasts : (string * StatsFormula.contrast_kind) list,
  naAction : na_action
} -> Rel.t -> {
  y : Tensor.f64 option,
  x : Tensor.f64,
  entityIds : Tensor.i64,
  timeIds : Tensor.i64 option,
  entityLabels : string vector,
  featureNames : string vector,
  keptRows : Tensor.i64
}
```

`panelData spec rel` extracts panel response, regressors, entity IDs, and optional time IDs from `rel`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on missing columns, invalid formulas, empty data, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-paneldata.formula"></a>`formula` | `StatsFormula.formula` |  |
| <a name="fld-paneldata.entitycol"></a>`entityCol` | `string` |  |
| <a name="fld-paneldata.timecol"></a>`timeCol` | `string option` |  |
| <a name="fld-paneldata.contrasts"></a>`contrasts` | `(string * StatsFormula.contrast_kind) list` |  |
| <a name="fld-paneldata.naaction"></a>`naAction` | `na_action` |  |

### <a name="val-timeseriescolumn"></a>`timeSeriesColumn`

```sml
val timeSeriesColumn : {
  timeCol : string,
  valueCol : string,
  naAction : na_action
} -> Rel.t -> {
  values : Tensor.f64,
  order : Tensor.i64,
  timed : real CalendarSeries.timed vector option
}
```

`timeSeriesColumn spec rel` orders `valueCol` by a `KDate`, `KInstant`, `KInt`, `KInt64`, or `KReal` column.

For `KDate` and `KInstant` time columns, also returns a chronologically
ordered `real CalendarSeries.timed vector` for calendar resampling.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on missing columns, unsupported time column kind, empty data, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-timeseriescolumn.timecol"></a>`timeCol` | `string` |  |
| <a name="fld-timeseriescolumn.valuecol"></a>`valueCol` | `string` |  |
| <a name="fld-timeseriescolumn.naaction"></a>`naAction` | `na_action` |  |

### <a name="val-fromcalendartimed"></a>`fromCalendarTimed`

```sml
val fromCalendarTimed : {
  dateCol : string,
  valueCol : string
} -> real CalendarSeries.timed vector -> Rel.t
```

`fromCalendarTimed cols xs` builds a [`Rel.t`](../../relation/sig/REL.md#type-t) with `KDate` and `KReal` columns from [`CalendarSeries.timed`](../../calendar/sig/CALENDAR_SERIES.md#type-timed) observations.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on duplicate column names or non-finite values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromcalendartimed.datecol"></a>`dateCol` | `string` |  |
| <a name="fld-fromcalendartimed.valuecol"></a>`valueCol` | `string` |  |

## Formula-Driven Model Wrappers

### <a name="val-lmrel"></a>`lmRel`

```sml
val lmRel : {
  formula : StatsFormula.formula,
  contrasts : (string * StatsFormula.contrast_kind) list,
  naAction : na_action,
  weights : string option,
  covType : Regression.cov_type,
  alpha : real
} -> Rel.t -> Regression.ols_fit
```

`lmRel spec rel` fits an OLS or WLS linear model specified by `#formula spec` over `rel`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on missing response, invalid formula/weights, or estimation failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lmrel.formula"></a>`formula` | `StatsFormula.formula` |  |
| <a name="fld-lmrel.contrasts"></a>`contrasts` | `(string * StatsFormula.contrast_kind) list` |  |
| <a name="fld-lmrel.naaction"></a>`naAction` | `na_action` |  |
| <a name="fld-lmrel.weights"></a>`weights` | `string option` |  |
| <a name="fld-lmrel.covtype"></a>`covType` | `Regression.cov_type` |  |
| <a name="fld-lmrel.alpha"></a>`alpha` | `real` |  |

### <a name="val-glmrel"></a>`glmRel`

```sml
val glmRel : {
  formula : StatsFormula.formula,
  family : Glm.family,
  link : Glm.link,
  contrasts : (string * StatsFormula.contrast_kind) list,
  naAction : na_action,
  trials : string option,
  weights : string option,
  covType : Regression.cov_type,
  maxIter : int,
  tol : real,
  alpha : real
} -> Rel.t -> Glm.glm_fit
```

`glmRel spec rel` fits a generalized linear model specified by `#formula spec` over `rel`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on missing response, invalid family/link/trials/weights, or estimation failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-glmrel.formula"></a>`formula` | `StatsFormula.formula` |  |
| <a name="fld-glmrel.family"></a>`family` | `Glm.family` |  |
| <a name="fld-glmrel.link"></a>`link` | `Glm.link` |  |
| <a name="fld-glmrel.contrasts"></a>`contrasts` | `(string * StatsFormula.contrast_kind) list` |  |
| <a name="fld-glmrel.naaction"></a>`naAction` | `na_action` |  |
| <a name="fld-glmrel.trials"></a>`trials` | `string option` |  |
| <a name="fld-glmrel.weights"></a>`weights` | `string option` |  |
| <a name="fld-glmrel.covtype"></a>`covType` | `Regression.cov_type` |  |
| <a name="fld-glmrel.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-glmrel.tol"></a>`tol` | `real` |  |
| <a name="fld-glmrel.alpha"></a>`alpha` | `real` |  |

### <a name="val-gamrel"></a>`gamRel`

```sml
val gamRel : {
  formula : StatsFormula.formula,
  family : Glm.family,
  link : Glm.link,
  contrasts : (string * StatsFormula.contrast_kind) list,
  naAction : na_action,
  weights : string option,
  criterion : Gam.criterion,
  maxIter : int,
  tol : real,
  alpha : real
} -> Rel.t -> Gam.gam_fit
```

`gamRel spec rel` fits a penalized spline generalized additive model specified by `#formula spec` over `rel`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on missing response, absent smooth terms, invalid columns, or estimation failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gamrel.formula"></a>`formula` | `StatsFormula.formula` |  |
| <a name="fld-gamrel.family"></a>`family` | `Glm.family` |  |
| <a name="fld-gamrel.link"></a>`link` | `Glm.link` |  |
| <a name="fld-gamrel.contrasts"></a>`contrasts` | `(string * StatsFormula.contrast_kind) list` |  |
| <a name="fld-gamrel.naaction"></a>`naAction` | `na_action` |  |
| <a name="fld-gamrel.weights"></a>`weights` | `string option` |  |
| <a name="fld-gamrel.criterion"></a>`criterion` | `Gam.criterion` |  |
| <a name="fld-gamrel.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-gamrel.tol"></a>`tol` | `real` |  |
| <a name="fld-gamrel.alpha"></a>`alpha` | `real` |  |

### <a name="val-lmerrel"></a>`lmerRel`

```sml
val lmerRel : {
  formula : StatsFormula.formula,
  contrasts : (string * StatsFormula.contrast_kind) list,
  naAction : na_action,
  reml : bool,
  weights : string option,
  maxIter : int,
  tol : real,
  alpha : real
} -> Rel.t -> MixedEffects.lmer_fit
```

`lmerRel spec rel` fits a linear mixed-effects model specified by `#formula spec` over `rel`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on missing response or random-effect terms, invalid data, or estimation failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lmerrel.formula"></a>`formula` | `StatsFormula.formula` |  |
| <a name="fld-lmerrel.contrasts"></a>`contrasts` | `(string * StatsFormula.contrast_kind) list` |  |
| <a name="fld-lmerrel.naaction"></a>`naAction` | `na_action` |  |
| <a name="fld-lmerrel.reml"></a>`reml` | `bool` |  |
| <a name="fld-lmerrel.weights"></a>`weights` | `string option` |  |
| <a name="fld-lmerrel.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-lmerrel.tol"></a>`tol` | `real` |  |
| <a name="fld-lmerrel.alpha"></a>`alpha` | `real` |  |

### <a name="val-glmerrel"></a>`glmerRel`

```sml
val glmerRel : {
  formula : StatsFormula.formula,
  family : Glm.family,
  link : Glm.link,
  nAgq : int,
  contrasts : (string * StatsFormula.contrast_kind) list,
  naAction : na_action,
  trials : string option,
  weights : string option,
  maxIter : int,
  tol : real,
  alpha : real
} -> Rel.t -> MixedEffects.glmer_fit
```

`glmerRel spec rel` fits a generalized linear mixed-effects model specified by `#formula spec` over `rel`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on missing response or random-effect terms, invalid options, or estimation failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-glmerrel.formula"></a>`formula` | `StatsFormula.formula` |  |
| <a name="fld-glmerrel.family"></a>`family` | `Glm.family` |  |
| <a name="fld-glmerrel.link"></a>`link` | `Glm.link` |  |
| <a name="fld-glmerrel.nagq"></a>`nAgq` | `int` |  |
| <a name="fld-glmerrel.contrasts"></a>`contrasts` | `(string * StatsFormula.contrast_kind) list` |  |
| <a name="fld-glmerrel.naaction"></a>`naAction` | `na_action` |  |
| <a name="fld-glmerrel.trials"></a>`trials` | `string option` |  |
| <a name="fld-glmerrel.weights"></a>`weights` | `string option` |  |
| <a name="fld-glmerrel.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-glmerrel.tol"></a>`tol` | `real` |  |
| <a name="fld-glmerrel.alpha"></a>`alpha` | `real` |  |

### <a name="val-coxphrel"></a>`coxPhRel`

```sml
val coxPhRel : {
  formula : StatsFormula.formula,
  contrasts : (string * StatsFormula.contrast_kind) list,
  naAction : na_action,
  strata : string option,
  weights : string option,
  cluster : string option,
  robust : bool,
  tieMethod : Survival.tie_method,
  ridge : real,
  alpha : real,
  maxIter : int,
  tol : real
} -> Rel.t -> Survival.cox_fit
```

`coxPhRel spec rel` fits a Cox proportional hazards model specified by `Surv(...)` formula `#formula spec`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid `Surv(...)` formula, zero covariates, invalid options, or estimation failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-coxphrel.formula"></a>`formula` | `StatsFormula.formula` |  |
| <a name="fld-coxphrel.contrasts"></a>`contrasts` | `(string * StatsFormula.contrast_kind) list` |  |
| <a name="fld-coxphrel.naaction"></a>`naAction` | `na_action` |  |
| <a name="fld-coxphrel.strata"></a>`strata` | `string option` |  |
| <a name="fld-coxphrel.weights"></a>`weights` | `string option` |  |
| <a name="fld-coxphrel.cluster"></a>`cluster` | `string option` |  |
| <a name="fld-coxphrel.robust"></a>`robust` | `bool` |  |
| <a name="fld-coxphrel.tiemethod"></a>`tieMethod` | `Survival.tie_method` |  |
| <a name="fld-coxphrel.ridge"></a>`ridge` | `real` |  |
| <a name="fld-coxphrel.alpha"></a>`alpha` | `real` |  |
| <a name="fld-coxphrel.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-coxphrel.tol"></a>`tol` | `real` |  |

### <a name="val-kmrel"></a>`kmRel`

```sml
val kmRel : {
  formula : StatsFormula.formula,
  naAction : na_action,
  weights : string option,
  confLevel : real
} -> Rel.t -> (string * Survival.km_fit) vector
```

`kmRel spec rel` fits overall or group-stratified Kaplan-Meier survival curves from `Surv(...)` formula `#formula spec`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid `Surv(...)` formula, invalid options, or empty strata.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-kmrel.formula"></a>`formula` | `StatsFormula.formula` |  |
| <a name="fld-kmrel.naaction"></a>`naAction` | `na_action` |  |
| <a name="fld-kmrel.weights"></a>`weights` | `string option` |  |
| <a name="fld-kmrel.conflevel"></a>`confLevel` | `real` |  |

## \`broom\`-Style Tidy Coefficient Tables

### <a name="val-tidyols"></a>`tidyOls`

```sml
val tidyOls : Regression.ols_fit -> Rel.t
```

`tidyOls fit` converts OLS regression coefficients and inference statistics into a typed [`Rel.t`](../../relation/sig/REL.md#type-t) table.

### <a name="val-tidyglm"></a>`tidyGlm`

```sml
val tidyGlm : Glm.glm_fit -> Rel.t
```

`tidyGlm fit` converts GLM coefficients and inference statistics into a typed [`Rel.t`](../../relation/sig/REL.md#type-t) table.

### <a name="val-tidygam"></a>`tidyGam`

```sml
val tidyGam : Gam.gam_fit -> Rel.t
```

`tidyGam fit` converts GAM parametric and smooth term summaries into a typed [`Rel.t`](../../relation/sig/REL.md#type-t) table.

### <a name="val-tidylmer"></a>`tidyLmer`

```sml
val tidyLmer : MixedEffects.df_method -> MixedEffects.lmer_fit -> Rel.t
```

`tidyLmer dfMethod fit` converts mixed-model fixed effects and variance components into a typed [`Rel.t`](../../relation/sig/REL.md#type-t) table.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if degrees-of-freedom covariance computation fails.

### <a name="val-tidycoxph"></a>`tidyCoxPh`

```sml
val tidyCoxPh : Survival.cox_fit -> Rel.t
```

`tidyCoxPh fit` converts Cox PH log-hazard coefficients and hazard ratios into a typed [`Rel.t`](../../relation/sig/REL.md#type-t) table.

### <a name="val-tidyaft"></a>`tidyAft`

```sml
val tidyAft : Survival.aft_fit -> Rel.t
```

`tidyAft fit` converts parametric AFT coefficients and inference statistics into a typed [`Rel.t`](../../relation/sig/REL.md#type-t) table.

### <a name="val-tidyarima"></a>`tidyArima`

```sml
val tidyArima : TimeSeries.arima_fit -> Rel.t
```

`tidyArima fit` converts ARIMA parameter estimates and standard errors into a typed [`Rel.t`](../../relation/sig/REL.md#type-t) table.

### <a name="val-tidygarch"></a>`tidyGarch`

```sml
val tidyGarch : TimeSeries.garch_fit -> Rel.t
```

`tidyGarch fit` converts GARCH parameter estimates, classical SEs, and QML SEs into a typed [`Rel.t`](../../relation/sig/REL.md#type-t) table.

### <a name="val-tidymcmc"></a>`tidyMcmc`

```sml
val tidyMcmc : {hdiProb : real} -> Mcmc.inference_data -> Rel.t
```

`tidyMcmc opts idata` summarizes posterior MCMC draws into a typed [`Rel.t`](../../relation/sig/REL.md#type-t) table with HDI, ESS, and split-R-hat.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `hdiProb` is outside `(0, 1)` or `idata` has invalid draws.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tidymcmc.hdiprob"></a>`hdiProb` | `real` |  |

## \`broom\`-Style Glance Model Summaries

### <a name="val-glanceols"></a>`glanceOls`

```sml
val glanceOls : Regression.ols_fit -> Rel.t
```

`glanceOls fit` returns a single-row [`Rel.t`](../../relation/sig/REL.md#type-t) summary of OLS goodness-of-fit and information criteria.

### <a name="val-glanceglm"></a>`glanceGlm`

```sml
val glanceGlm : Glm.glm_fit -> Rel.t
```

`glanceGlm fit` returns a single-row [`Rel.t`](../../relation/sig/REL.md#type-t) summary of GLM deviance, dispersion, and information criteria.

### <a name="val-glancegam"></a>`glanceGam`

```sml
val glanceGam : Gam.gam_fit -> Rel.t
```

`glanceGam fit` returns a single-row [`Rel.t`](../../relation/sig/REL.md#type-t) summary of GAM effective df, deviance, and REML/GCV scores.

### <a name="val-glancelmer"></a>`glanceLmer`

```sml
val glanceLmer : MixedEffects.lmer_fit -> Rel.t
```

`glanceLmer fit` returns a single-row [`Rel.t`](../../relation/sig/REL.md#type-t) summary of mixed-model REML/ML criterion and dimensions.

### <a name="val-glancecoxph"></a>`glanceCoxPh`

```sml
val glanceCoxPh : Survival.cox_fit -> Rel.t
```

`glanceCoxPh fit` returns a single-row [`Rel.t`](../../relation/sig/REL.md#type-t) summary of Cox PH likelihood tests and concordance.

### <a name="val-glanceaft"></a>`glanceAft`

```sml
val glanceAft : Survival.aft_fit -> Rel.t
```

`glanceAft fit` returns a single-row [`Rel.t`](../../relation/sig/REL.md#type-t) summary of parametric AFT scale, likelihood, and criteria.

### <a name="val-glancearima"></a>`glanceArima`

```sml
val glanceArima : TimeSeries.arima_fit -> Rel.t
```

`glanceArima fit` returns a single-row [`Rel.t`](../../relation/sig/REL.md#type-t) summary of ARIMA orders, variance, and information criteria.

### <a name="val-glancegarch"></a>`glanceGarch`

```sml
val glanceGarch : TimeSeries.garch_fit -> Rel.t
```

`glanceGarch fit` returns a single-row [`Rel.t`](../../relation/sig/REL.md#type-t) summary of GARCH orders, persistence, and information criteria.

## \`broom\`-Style Augment Observation Columns

### <a name="val-augmentols"></a>`augmentOls`

```sml
val augmentOls : Regression.ols_fit -> Rel.t -> Rel.t
```

`augmentOls fit rel` attaches `.fitted`, `.resid`, and influence columns onto `rel`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on row count mismatch.

### <a name="val-augmentglm"></a>`augmentGlm`

```sml
val augmentGlm : Glm.glm_fit -> Rel.t -> Rel.t
```

`augmentGlm fit rel` attaches `.resid`, `.pearson_resid`, `.deviance_resid`, and `.working_resid` onto `rel`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on row count mismatch.

### <a name="val-augmentlmer"></a>`augmentLmer`

```sml
val augmentLmer : MixedEffects.lmer_fit -> Rel.t -> Rel.t
```

`augmentLmer fit rel` attaches conditional `.fitted` and `.resid` columns onto `rel`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on row count mismatch.

---

<sub>Generated by runedoc from lib/stats/relation/stats\_rel\_sig.sml; do not edit.</sub>
