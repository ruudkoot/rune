# structure StatsRel

[Stats Relation](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **StatsRel**

|  |  |
| --- | --- |
| Signature | [`STATS_REL`](../sig/STATS_REL.md) |
| Status | required |
| Members | 34 |
| Tests | not listed |
| Source | [lib/stats/relation/stats\_rel.sml](../../../../lib/stats/relation/stats_rel.sml) |

## Synopsis

```sml
structure StatsRel :> STATS_REL
```

Relational DataFrame bridge between `lib/relation` ([`Rel.t`](../../relation/sig/REL.md#type-t)),
`lib/calendar` ([`CalendarSeries`](../../calendar/str/CalendarSeries.md)), and `lib/stats`: Wilkinson formula
materialization, chronological time-series extraction, formula-driven
model wrappers, and `broom`\-style `tidy`, `glance`, and `augment` tables.

## Members

What each means is on [`STATS_REL`](../sig/STATS_REL.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`na_action`](../sig/STATS_REL.md#type-na_action) | `DropNa` &#124; `FailNa` |
| val | [`augmentGlm`](../sig/STATS_REL.md#val-augmentglm) | `Glm.glm_fit -> Rel.t -> Rel.t` |
| val | [`augmentLmer`](../sig/STATS_REL.md#val-augmentlmer) | `MixedEffects.lmer_fit -> Rel.t -> Rel.t` |
| val | [`augmentOls`](../sig/STATS_REL.md#val-augmentols) | `Regression.ols_fit -> Rel.t -> Rel.t` |
| val | [`coxPhRel`](../sig/STATS_REL.md#val-coxphrel) | `{alpha : real, cluster : string option, contrasts : (string * StatsFormula.contrast_kind) list, formula : StatsFormula.formula, maxIter : int, naAction : na_action, ridge : real, robust : bool, strata : string option, tieMethod : Survival.tie_method, tol : real, weights : string option} -> Rel.t -> Survival.cox_fit` |
| val | [`fromCalendarTimed`](../sig/STATS_REL.md#val-fromcalendartimed) | `{dateCol : string, valueCol : string} -> {date : CivilDate.t, value : real} vector -> Rel.t` |
| val | [`gamRel`](../sig/STATS_REL.md#val-gamrel) | `{alpha : real, contrasts : (string * StatsFormula.contrast_kind) list, criterion : Gam.criterion, family : Glm.family, formula : StatsFormula.formula, link : Glm.link, maxIter : int, naAction : na_action, tol : real, weights : string option} -> Rel.t -> Gam.gam_fit` |
| val | [`glanceAft`](../sig/STATS_REL.md#val-glanceaft) | `Survival.aft_fit -> Rel.t` |
| val | [`glanceArima`](../sig/STATS_REL.md#val-glancearima) | `TimeSeries.arima_fit -> Rel.t` |
| val | [`glanceCoxPh`](../sig/STATS_REL.md#val-glancecoxph) | `Survival.cox_fit -> Rel.t` |
| val | [`glanceGam`](../sig/STATS_REL.md#val-glancegam) | `Gam.gam_fit -> Rel.t` |
| val | [`glanceGarch`](../sig/STATS_REL.md#val-glancegarch) | `TimeSeries.garch_fit -> Rel.t` |
| val | [`glanceGlm`](../sig/STATS_REL.md#val-glanceglm) | `Glm.glm_fit -> Rel.t` |
| val | [`glanceLmer`](../sig/STATS_REL.md#val-glancelmer) | `MixedEffects.lmer_fit -> Rel.t` |
| val | [`glanceOls`](../sig/STATS_REL.md#val-glanceols) | `Regression.ols_fit -> Rel.t` |
| val | [`glmRel`](../sig/STATS_REL.md#val-glmrel) | `{alpha : real, contrasts : (string * StatsFormula.contrast_kind) list, covType : Regression.cov_type, family : Glm.family, formula : StatsFormula.formula, link : Glm.link, maxIter : int, naAction : na_action, tol : real, trials : string option, weights : string option} -> Rel.t -> Glm.glm_fit` |
| val | [`glmerRel`](../sig/STATS_REL.md#val-glmerrel) | `{alpha : real, contrasts : (string * StatsFormula.contrast_kind) list, family : Glm.family, formula : StatsFormula.formula, link : Glm.link, maxIter : int, nAgq : int, naAction : na_action, tol : real, trials : string option, weights : string option} -> Rel.t -> MixedEffects.glmer_fit` |
| val | [`kmRel`](../sig/STATS_REL.md#val-kmrel) | `{confLevel : real, formula : StatsFormula.formula, naAction : na_action, weights : string option} -> Rel.t -> (string * {ciHi : real Tensor.t, ciLo : real Tensor.t, confLevel : real, median : real option, medianCi : real option * real option, nCensor : real Tensor.t, nEvent : real Tensor.t, nEvents : int, nRisk : real Tensor.t, nTotal : int, se : real Tensor.t, survival : real Tensor.t, times : real Tensor.t}) vector` |
| val | [`lmRel`](../sig/STATS_REL.md#val-lmrel) | `{alpha : real, contrasts : (string * StatsFormula.contrast_kind) list, covType : Regression.cov_type, formula : StatsFormula.formula, naAction : na_action, weights : string option} -> Rel.t -> Regression.ols_fit` |
| val | [`lmerRel`](../sig/STATS_REL.md#val-lmerrel) | `{alpha : real, contrasts : (string * StatsFormula.contrast_kind) list, formula : StatsFormula.formula, maxIter : int, naAction : na_action, reml : bool, tol : real, weights : string option} -> Rel.t -> MixedEffects.lmer_fit` |
| val | [`mixedModelData`](../sig/STATS_REL.md#val-mixedmodeldata) | `{contrasts : (string * StatsFormula.contrast_kind) list, formula : StatsFormula.formula, naAction : na_action} -> Rel.t -> {featureNames : string vector, keptRows : Int64.int Tensor.t, offset : real Tensor.t option, random : MixedEffects.random_spec list, x : real Tensor.t, y : real Tensor.t option}` |
| val | [`modelMatrix`](../sig/STATS_REL.md#val-modelmatrix) | `{contrasts : (string * StatsFormula.contrast_kind) list, formula : StatsFormula.formula, naAction : na_action} -> Rel.t -> {featureNames : string vector, keptRows : Int64.int Tensor.t, offset : real Tensor.t option, x : real Tensor.t, y : real Tensor.t option}` |
| val | [`panelData`](../sig/STATS_REL.md#val-paneldata) | `{contrasts : (string * StatsFormula.contrast_kind) list, entityCol : string, formula : StatsFormula.formula, naAction : na_action, timeCol : string option} -> Rel.t -> {entityIds : Int64.int Tensor.t, entityLabels : string vector, featureNames : string vector, keptRows : Int64.int Tensor.t, timeIds : Int64.int Tensor.t option, x : real Tensor.t, y : real Tensor.t option}` |
| val | [`survivalData`](../sig/STATS_REL.md#val-survivaldata) | `{contrasts : (string * StatsFormula.contrast_kind) list, formula : StatsFormula.formula, naAction : na_action} -> Rel.t -> {event : Int64.int Tensor.t, featureNames : string vector, keptRows : Int64.int Tensor.t, offset : real Tensor.t option, startTime : real Tensor.t option, time : real Tensor.t, x : real Tensor.t}` |
| val | [`tidyAft`](../sig/STATS_REL.md#val-tidyaft) | `Survival.aft_fit -> Rel.t` |
| val | [`tidyArima`](../sig/STATS_REL.md#val-tidyarima) | `TimeSeries.arima_fit -> Rel.t` |
| val | [`tidyCoxPh`](../sig/STATS_REL.md#val-tidycoxph) | `Survival.cox_fit -> Rel.t` |
| val | [`tidyGam`](../sig/STATS_REL.md#val-tidygam) | `Gam.gam_fit -> Rel.t` |
| val | [`tidyGarch`](../sig/STATS_REL.md#val-tidygarch) | `TimeSeries.garch_fit -> Rel.t` |
| val | [`tidyGlm`](../sig/STATS_REL.md#val-tidyglm) | `Glm.glm_fit -> Rel.t` |
| val | [`tidyLmer`](../sig/STATS_REL.md#val-tidylmer) | `MixedEffects.df_method -> MixedEffects.lmer_fit -> Rel.t` |
| val | [`tidyMcmc`](../sig/STATS_REL.md#val-tidymcmc) | `{hdiProb : real} -> {logLikelihood : real Tensor.t option, nChains : int, nDraws : int, posterior : (string * real Tensor.t) list, posteriorPredictive : (string * real Tensor.t) list, sampleStats : {acceptStat : real Tensor.t, divergent : bool Tensor.t, energy : real Tensor.t, lp : real Tensor.t, stepSize : real Tensor.t, treeDepth : Int64.int Tensor.t} option} -> Rel.t` |
| val | [`tidyOls`](../sig/STATS_REL.md#val-tidyols) | `Regression.ols_fit -> Rel.t` |
| val | [`timeSeriesColumn`](../sig/STATS_REL.md#val-timeseriescolumn) | `{naAction : na_action, timeCol : string, valueCol : string} -> Rel.t -> {order : Int64.int Tensor.t, timed : {date : CivilDate.t, value : real} vector option, values : real Tensor.t}` |

---

<sub>Generated by runedoc from lib/stats/relation/stats\_rel.sml; do not edit.</sub>
