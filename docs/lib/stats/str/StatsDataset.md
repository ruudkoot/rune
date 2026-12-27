# structure StatsDataset

[Statistical Modeling, Econometrics, Survival, Time Series &amp; Bayesian Inference](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **StatsDataset**

|  |  |
| --- | --- |
| Signature | [`STATS_DATASET`](../sig/STATS_DATASET.md) |
| Status | required |
| Members | 22 |
| Tests | not listed |
| Source | [lib/stats/stats\_dataset.sml](../../../../lib/stats/stats_dataset.sml) |

## Synopsis

```sml
structure StatsDataset :> STATS_DATASET
```

Embedded NIST StRD certified regression and ANOVA benchmarks, classic
survival, time-series, and hierarchical datasets, and deterministic synthetic
data generators.

## Members

What each means is on [`STATS_DATASET`](../sig/STATS_DATASET.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`nist_anova`](../sig/STATS_DATASET.md#type-nist_anova) | `{betweenDF : int, betweenMS : real, betweenSS : real, fStat : real, group : Int64.int Tensor.t, groups : RealVector.vector vector, name : string, rSquared : real, residualSd : real, withinDF : int, withinMS : real, withinSS : real, y : real Tensor.t}` |
| type | [`nist_reg`](../sig/STATS_DATASET.md#type-nist_reg) | `{beta : real vector, fStat : real, featureNames : string vector, name : string, rSquared : real, residualSS : real, residualSd : real, se : real vector, x : real Tensor.t, y : real Tensor.t}` |
| val | [`airPassengers`](../sig/STATS_DATASET.md#val-airpassengers) | `unit -> {freq : int, startYear : int, values : real Tensor.t}` |
| val | [`anscombe`](../sig/STATS_DATASET.md#val-anscombe) | `unit -> {quartets : {x : real Tensor.t, y : real Tensor.t} vector}` |
| val | [`eightSchools`](../sig/STATS_DATASET.md#val-eightschools) | `unit -> {names : string vector, sigma : real Tensor.t, y : real Tensor.t}` |
| val | [`lungSurvival`](../sig/STATS_DATASET.md#val-lungsurvival) | `unit -> {age : real Tensor.t, event : Int64.int Tensor.t, mealCal : real option vector, patKarno : real option vector, phEcog : real option vector, phKarno : real option vector, sex : Int64.int Tensor.t, time : real Tensor.t, wtLoss : real option vector}` |
| val | [`makeArimaSeries`](../sig/STATS_DATASET.md#val-makearimaseries) | `{ar : real vector, d : int, ma : real vector, mean : real, n : int, seed : Word64.word, sigma : real} -> {innovations : real Tensor.t, y : real Tensor.t}` |
| val | [`makeGarchSeries`](../sig/STATS_DATASET.md#val-makegarchseries) | `{alpha : real vector, beta : real vector, mu : real, n : int, omega : real, seed : Word64.word} -> {sigma : real Tensor.t, y : real Tensor.t}` |
| val | [`makeGlmData`](../sig/STATS_DATASET.md#val-makeglmdata) | `{family : string, nFeatures : int, nSamples : int, seed : Word64.word} -> {beta : real Tensor.t, dispersion : real, x : real Tensor.t, y : real Tensor.t}` |
| val | [`makeLinearInference`](../sig/STATS_DATASET.md#val-makelinearinference) | `{colinear : real, nFeatures : int, nSamples : int, noiseStd : real, seed : Word64.word} -> {beta : real Tensor.t, sigma : real, x : real Tensor.t, y : real Tensor.t}` |
| val | [`makeMixedData`](../sig/STATS_DATASET.md#val-makemixeddata) | `{nFeatures : int, nGroups : int, nPerGroup : int, randomSlope : bool, seed : Word64.word, sigma : real, tau0 : real, tau1 : real} -> {bTrue : real Tensor.t, beta : real Tensor.t, group : Int64.int Tensor.t, x : real Tensor.t, y : real Tensor.t}` |
| val | [`makeSurvivalData`](../sig/STATS_DATASET.md#val-makesurvivaldata) | `{baselineRate : real, baselineShape : real, censorRate : real, nFeatures : int, nSamples : int, seed : Word64.word} -> {beta : real Tensor.t, event : Int64.int Tensor.t, time : real Tensor.t, x : real Tensor.t}` |
| val | [`makeVarSeries`](../sig/STATS_DATASET.md#val-makevarseries) | `{lags : int, n : int, nVars : int, seed : Word64.word} -> {coefs : real Tensor.t list, cov : real Tensor.t, y : real Tensor.t}` |
| val | [`nileFlow`](../sig/STATS_DATASET.md#val-nileflow) | `unit -> {startYear : int, values : real Tensor.t}` |
| val | [`nistAtmWtAg`](../sig/STATS_DATASET.md#val-nistatmwtag) | `unit -> nist_anova` |
| val | [`nistFilip`](../sig/STATS_DATASET.md#val-nistfilip) | `unit -> nist_reg` |
| val | [`nistLongley`](../sig/STATS_DATASET.md#val-nistlongley) | `unit -> nist_reg` |
| val | [`nistNorris`](../sig/STATS_DATASET.md#val-nistnorris) | `unit -> nist_reg` |
| val | [`nistPontius`](../sig/STATS_DATASET.md#val-nistpontius) | `unit -> nist_reg` |
| val | [`nistWampler1`](../sig/STATS_DATASET.md#val-nistwampler1) | `unit -> nist_reg` |
| val | [`radonSubset`](../sig/STATS_DATASET.md#val-radonsubset) | `unit -> {countyIdx : Int64.int Tensor.t, countyNames : string vector, floor : real Tensor.t, logRadon : real Tensor.t, uranium : real Tensor.t}` |
| val | [`veteranSurvival`](../sig/STATS_DATASET.md#val-veteransurvival) | `unit -> {age : real Tensor.t, celltype : string vector, diagtime : real Tensor.t, event : Int64.int Tensor.t, karno : real Tensor.t, prior : Int64.int Tensor.t, time : real Tensor.t, trt : Int64.int Tensor.t}` |

---

<sub>Generated by runedoc from lib/stats/stats\_dataset.sml; do not edit.</sub>
