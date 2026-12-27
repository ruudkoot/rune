# structure Causal

[Statistical Modeling, Econometrics, Survival, Time Series &amp; Bayesian Inference](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **Causal**

|  |  |
| --- | --- |
| Signature | [`CAUSAL`](../sig/CAUSAL.md) |
| Status | required |
| Members | 25 |
| Tests | not listed |
| Source | [lib/stats/causal.sml](../../../../lib/stats/causal.sml) |

## Synopsis

```sml
structure Causal :> CAUSAL
```

Causal inference estimators: 2x2 DiD, TWFE event studies, Callaway-Sant'Anna
staggered DiD with Rademacher uniform bands, propensity matching, IPW, AIPW,
sharp/fuzzy local-linear RDD with IK/CCT &amp; McCrary, and synthetic control.

## Members

What each means is on [`CAUSAL`](../sig/CAUSAL.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`cs_control`](../sig/CAUSAL.md#type-cs_control) | `NeverTreated` &#124; `NotYetTreated` |
| type | [`cs_event_row`](../sig/CAUSAL.md#type-cs_event_row) | `{att : real, ciHi : real, ciLo : real, relTime : int, se : real, uniformBandHi : real, uniformBandLo : real}` |
| type | [`cs_gt_row`](../sig/CAUSAL.md#type-cs_gt_row) | `{att : real, ciHi : real, ciLo : real, group : Int64.int, pValue : real, se : real, time : Int64.int, uniformBandHi : real, uniformBandLo : real}` |
| type | [`cs_result`](../sig/CAUSAL.md#type-cs_result) | `{attGt : cs_gt_row vector, dynamicAtt : cs_event_row vector, nUnits : int, overallAtt : real, overallCiHi : real, overallCiLo : real, overallPValue : real, overallSe : real, uniformCritVal : real}` |
| type | [`did2x2_result`](../sig/CAUSAL.md#type-did2x2_result) | `{att : real, ciHi : real, ciLo : real, n : int, nControlPost : int, nControlPre : int, nTreatedPost : int, nTreatedPre : int, pValue : real, se : real, stat : real}` |
| datatype | [`estimand`](../sig/CAUSAL.md#type-estimand) | `ATE` &#124; `ATT` |
| type | [`event_study_result`](../sig/CAUSAL.md#type-event_study_result) | `{ciHi : RealVector.vector, ciLo : RealVector.vector, estimates : RealVector.vector, n : int, pValues : RealVector.vector, periods : int vector, preTrendTest : {df : int, pValue : real, stat : real}, refPeriod : int, ses : RealVector.vector}` |
| type | [`match_result`](../sig/CAUSAL.md#type-match_result) | `{ciHi : real, ciLo : real, estimand : estimand, estimate : real, nMatched : int, nUnmatched : int, pValue : real, propensityScores : real Tensor.t, se : real, stat : real}` |
| datatype | [`match_se_method`](../sig/CAUSAL.md#type-match_se_method) | `MatchAbadieImbens` &#124; `MatchBootstrap` |
| type | [`mccrary_result`](../sig/CAUSAL.md#type-mccrary_result) | `{bandwidth : real, binSize : real, nLeft : int, nRight : int, pValue : real, se : real, theta : real, zStat : real}` |
| datatype | [`rdd_bw`](../sig/CAUSAL.md#type-rdd_bw) | `BwIk` &#124; `BwCct` &#124; `BwFixed` |
| datatype | [`rdd_kernel`](../sig/CAUSAL.md#type-rdd_kernel) | `KernelTriangular` &#124; `KernelEpanechnikov` &#124; `KernelUniform` |
| type | [`rdd_result`](../sig/CAUSAL.md#type-rdd_result) | `{bandwidth : real, bcEstimate : real, biasBandwidth : real, ciHi : real, ciLo : real, estimate : real, nEffLeft : int, nEffRight : int, nLeft : int, nRight : int, pValue : real, robustCiHi : real, robustCiLo : real, robustPValue : real, robustSe : real, robustStat : real, se : real, stat : real}` |
| type | [`synth_result`](../sig/CAUSAL.md#type-synth_result) | `{avgPostEffect : real, converged : bool, effects : real Tensor.t, periodPValues : real Tensor.t option, placeboPValue : real option, postRmspe : real, postSynth : real Tensor.t, postTreated : real Tensor.t, preRmspe : real, preSynth : real Tensor.t, preTreated : real Tensor.t, rmspeRatio : real, vWeights : real Tensor.t, weights : real Tensor.t}` |
| type | [`treatment_effect`](../sig/CAUSAL.md#type-treatment_effect) | `{ciHi : real, ciLo : real, estimand : estimand, estimate : real, n : int, nControl : int, nTreated : int, pValue : real, se : real, stat : real}` |
| val | [`aipw`](../sig/CAUSAL.md#val-aipw) | `{alpha : real, crossFitFolds : int option, estimand : estimand, seed : Word64.word, treat : Int64.int Tensor.t, trimTol : real, x : real Tensor.t, y : real Tensor.t} -> treatment_effect` |
| val | [`callawaySantAnna`](../sig/CAUSAL.md#val-callawaysantanna) | `{alpha : real, controlGroup : cs_control, covariates : real Tensor.t option, nBootstrap : int, seed : Word64.word, timeIds : Int64.int Tensor.t, treatTime : Int64.int Tensor.t, treated : Int64.int Tensor.t, unitIds : Int64.int Tensor.t, y : real Tensor.t} -> cs_result` |
| val | [`did2x2`](../sig/CAUSAL.md#val-did2x2) | `{alpha : real, cluster : Int64.int Tensor.t option, covariates : real Tensor.t option, post : Int64.int Tensor.t, treated : Int64.int Tensor.t, y : real Tensor.t} -> did2x2_result` |
| val | [`eventStudy`](../sig/CAUSAL.md#val-eventstudy) | `{alpha : real, cluster : Int64.int Tensor.t option, covariates : real Tensor.t option, maxRelTime : int option, minRelTime : int option, refPeriod : int, timeIds : Int64.int Tensor.t, treatTime : Int64.int Tensor.t, treated : Int64.int Tensor.t, unitIds : Int64.int Tensor.t, y : real Tensor.t} -> event_study_result` |
| val | [`ipw`](../sig/CAUSAL.md#val-ipw) | `{alpha : real, estimand : estimand, normalized : bool, treat : Int64.int Tensor.t, trimTol : real, x : real Tensor.t, y : real Tensor.t} -> treatment_effect` |
| val | [`mccraryDensityTest`](../sig/CAUSAL.md#val-mccrarydensitytest) | `{bandwidth : real option, binSize : real option, cutoff : real, running : real Tensor.t} -> mccrary_result` |
| val | [`propensityMatch`](../sig/CAUSAL.md#val-propensitymatch) | `{alpha : real, caliper : real option, estimand : estimand, nBootstrap : int, nNeighbors : int, replace : bool, seMethod : match_se_method, seed : Word64.word, treat : Int64.int Tensor.t, x : real Tensor.t, y : real Tensor.t} -> match_result` |
| val | [`rddFuzzy`](../sig/CAUSAL.md#val-rddfuzzy) | `{alpha : real, bandwidth : rdd_bw, cutoff : real, kernel : rdd_kernel, running : real Tensor.t, treat : real Tensor.t, y : real Tensor.t} -> rdd_result` |
| val | [`rddSharp`](../sig/CAUSAL.md#val-rddsharp) | `{alpha : real, bandwidth : rdd_bw, cutoff : real, kernel : rdd_kernel, running : real Tensor.t, y : real Tensor.t} -> rdd_result` |
| val | [`syntheticControl`](../sig/CAUSAL.md#val-syntheticcontrol) | `{maxIter : int, runPlacebo : bool, tol : real, vWeights : real Tensor.t option, xControl : real Tensor.t option, xTreated : real Tensor.t option, yPostControl : real Tensor.t, yPostTreated : real Tensor.t, yPreControl : real Tensor.t, yPreTreated : real Tensor.t} -> synth_result` |

---

<sub>Generated by runedoc from lib/stats/causal.sml; do not edit.</sub>
