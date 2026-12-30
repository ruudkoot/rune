# structure Survival

[Statistical Modeling, Econometrics, Survival, Time Series &amp; Bayesian Inference](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **Survival**

|  |  |
| --- | --- |
| Signature | [`SURVIVAL`](../sig/SURVIVAL.md) |
| Status | required |
| Members | 61 |
| Tests | not listed |
| Source | [lib/stats/survival.sml](../../../../lib/stats/survival.sml) |

## Synopsis

```sml
structure Survival :> SURVIVAL
```

Non-parametric survival estimators (Kaplan-Meier, Nelson-Aalen, Turnbull EM,
Aalen-Johansen), log-rank and Gray tests, Cox PH and Fine-Gray models,
parametric AFT, and shared Gamma frailty models.

## Members

What each means is on [`SURVIVAL`](../sig/SURVIVAL.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`aalen_johansen_fit`](../sig/SURVIVAL.md#type-aalen_johansen_fit) | `{causes : Int64.int Tensor.t, ciHi : real Tensor.t, ciLo : real Tensor.t, cif : real Tensor.t, confLevel : real, nEvent : real Tensor.t, nRisk : real Tensor.t, nTotal : int, overallSurvival : real Tensor.t, se : real Tensor.t, times : real Tensor.t, variance : real Tensor.t}` |
| datatype | [`aft_dist`](../sig/SURVIVAL.md#type-aft_dist) | `AftWeibull` &#124; `AftExponential` &#124; `AftLogNormal` &#124; `AftLogLogistic` &#124; `AftGenGamma` |
| type | [`aft_fit`](../sig/SURVIVAL.md#type-aft_fit) | *a type of its own* |
| type | [`baseline_hazard`](../sig/SURVIVAL.md#type-baseline_hazard) | `{cumHazard : real Tensor.t, strata : Int64.int Tensor.t, survival : real Tensor.t, times : real Tensor.t}` |
| datatype | [`concordance_method`](../sig/SURVIVAL.md#type-concordance_method) | `HarrellC` &#124; `UnoC` |
| type | [`concordance_result`](../sig/SURVIVAL.md#type-concordance_result) | `{cIndex : real, concordant : real, discordant : real, nPairs : real, se : real, tiedRisk : real, tiedTime : real}` |
| type | [`cox_fit`](../sig/SURVIVAL.md#type-cox_fit) | *a type of its own* |
| datatype | [`cox_residual`](../sig/SURVIVAL.md#type-cox_residual) | `Martingale` &#124; `Deviance` &#124; `Score` &#124; `Schoenfeld` &#124; `ScaledSchoenfeld` |
| type | [`cox_zph_result`](../sig/SURVIVAL.md#type-cox_zph_result) | `{eventTimes : real Tensor.t, global : zph_row, rows : zph_row vector, scaledSchoenfeld : real Tensor.t, transformedTimes : real Tensor.t}` |
| datatype | [`diff_weight`](../sig/SURVIVAL.md#type-diff_weight) | `LogRank` &#124; `PetoPeto` &#124; `GehanWilcoxon` &#124; `TaroneWare` &#124; `FlemingHarrington` |
| type | [`fine_gray_fit`](../sig/SURVIVAL.md#type-fine_gray_fit) | *a type of its own* |
| type | [`frailty_fit`](../sig/SURVIVAL.md#type-frailty_fit) | *a type of its own* |
| type | [`gray_test_result`](../sig/SURVIVAL.md#type-gray_test_result) | `{cause : int, cov : real Tensor.t, df : int, groupLabels : Int64.int Tensor.t, pValue : real, scores : real Tensor.t, statistic : real}` |
| type | [`km_fit`](../sig/SURVIVAL.md#type-km_fit) | `{ciHi : real Tensor.t, ciLo : real Tensor.t, confLevel : real, median : real option, medianCi : real option * real option, nCensor : real Tensor.t, nEvent : real Tensor.t, nEvents : int, nRisk : real Tensor.t, nTotal : int, se : real Tensor.t, survival : real Tensor.t, times : real Tensor.t}` |
| type | [`life_table_fit`](../sig/SURVIVAL.md#type-life_table_fit) | `{confLevel : real, median : real option, nDeaths : real, nTotal : real, nWithdrawals : real, rows : life_table_row vector}` |
| type | [`life_table_row`](../sig/SURVIVAL.md#type-life_table_row) | `{ciHi : real, ciLo : real, cumSurvival : real, density : real, hazard : real, hazardSe : real, lower : real, mortality : real, nDeath : real, nEffective : real, nEnter : real, nWithdraw : real, se : real, survivalProb : real, upper : real, width : real}` |
| type | [`nelson_aalen_fit`](../sig/SURVIVAL.md#type-nelson_aalen_fit) | `{ciHi : real Tensor.t, ciLo : real Tensor.t, confLevel : real, cumHazard : real Tensor.t, nEvent : real Tensor.t, nEvents : int, nRisk : real Tensor.t, nTotal : int, se : real Tensor.t, survival : real Tensor.t, times : real Tensor.t, variance : real Tensor.t}` |
| type | [`surv_diff_result`](../sig/SURVIVAL.md#type-surv_diff_result) | `{df : int, expected : real Tensor.t, groupLabels : Int64.int Tensor.t, n : Int64.int Tensor.t, observed : real Tensor.t, pValue : real, statistic : real, weight : diff_weight, zStat : real option}` |
| datatype | [`tie_method`](../sig/SURVIVAL.md#type-tie_method) | `TieBreslow` &#124; `TieEfron` &#124; `TieExact` |
| type | [`turnbull_fit`](../sig/SURVIVAL.md#type-turnbull_fit) | `{converged : bool, intervals : (real * real) vector, iterations : int, logLik : real, mass : real Tensor.t, nTotal : int, survival : real Tensor.t}` |
| type | [`zph_row`](../sig/SURVIVAL.md#type-zph_row) | `{chisq : real, df : int, name : string, pValue : real, rho : real}` |
| datatype | [`zph_transform`](../sig/SURVIVAL.md#type-zph_transform) | `ZphKm` &#124; `ZphRank` &#124; `ZphIdentity` &#124; `ZphLog` |
| val | [`aalenJohansen`](../sig/SURVIVAL.md#val-aalenjohansen) | `{confLevel : real, entry : real Tensor.t option, event : Int64.int Tensor.t, time : real Tensor.t, weights : real Tensor.t option} -> aalen_johansen_fit` |
| val | [`aftCoefTable`](../sig/SURVIVAL.md#val-aftcoeftable) | `aft_fit -> {aliased : bool, ciHi : real, ciLo : real, estimate : real, name : string, pValue : real, se : real, stat : real} vector` |
| val | [`aftCovParams`](../sig/SURVIVAL.md#val-aftcovparams) | `aft_fit -> real Tensor.t` |
| val | [`aftParams`](../sig/SURVIVAL.md#val-aftparams) | `aft_fit -> real Tensor.t` |
| val | [`aftPredict`](../sig/SURVIVAL.md#val-aftpredict) | `aft_fit -> {offsetNew : real Tensor.t option, p : real, xNew : real Tensor.t} -> {linearPredictor : real Tensor.t, medianTime : real Tensor.t, quantileTime : real Tensor.t}` |
| val | [`aftScale`](../sig/SURVIVAL.md#val-aftscale) | `aft_fit -> real` |
| val | [`aftShape`](../sig/SURVIVAL.md#val-aftshape) | `aft_fit -> real option` |
| val | [`aftSummary`](../sig/SURVIVAL.md#val-aftsummary) | `aft_fit -> {aic : real, bic : real, converged : bool, dist : aft_dist, iterations : int, logLik : real, lrtPValue : real, lrtStat : real, n : int, nEvents : int, nullLogLik : real, scale : real, scaleSe : real, scoreNorm : real, shape : real option}` |
| val | [`baselineHazard`](../sig/SURVIVAL.md#val-baselinehazard) | `cox_fit -> baseline_hazard` |
| val | [`concordance`](../sig/SURVIVAL.md#val-concordance) | `{method : concordance_method, strata : Int64.int Tensor.t option, weights : real Tensor.t option} -> {event : Int64.int Tensor.t, riskScore : real Tensor.t, time : real Tensor.t} -> concordance_result` |
| val | [`coxCoefTable`](../sig/SURVIVAL.md#val-coxcoeftable) | `cox_fit -> {aliased : bool, ciHi : real, ciLo : real, estimate : real, name : string, pValue : real, se : real, stat : real} vector` |
| val | [`coxCovParams`](../sig/SURVIVAL.md#val-coxcovparams) | `cox_fit -> real Tensor.t` |
| val | [`coxLinearPredictors`](../sig/SURVIVAL.md#val-coxlinearpredictors) | `cox_fit -> real Tensor.t` |
| val | [`coxParams`](../sig/SURVIVAL.md#val-coxparams) | `cox_fit -> real Tensor.t` |
| val | [`coxPredict`](../sig/SURVIVAL.md#val-coxpredict) | `cox_fit -> {offsetNew : real Tensor.t option, xNew : real Tensor.t} -> {linearPredictor : real Tensor.t, riskScore : real Tensor.t, se : real Tensor.t}` |
| val | [`coxResiduals`](../sig/SURVIVAL.md#val-coxresiduals) | `cox_residual -> cox_fit -> real Tensor.t` |
| val | [`coxSummary`](../sig/SURVIVAL.md#val-coxsummary) | `cox_fit -> {concordance : real, concordanceSe : real, converged : bool, iterations : int, logLik : real, lrtPValue : real, lrtStat : real, n : int, nEvents : int, nullLogLik : real, rank : int, scoreNorm : real, scorePValue : real, scoreStat : real, waldPValue : real, waldStat : real}` |
| val | [`coxZph`](../sig/SURVIVAL.md#val-coxzph) | `{transform : zph_transform} -> cox_fit -> cox_zph_result` |
| val | [`fineGrayCoefTable`](../sig/SURVIVAL.md#val-finegraycoeftable) | `fine_gray_fit -> {aliased : bool, ciHi : real, ciLo : real, estimate : real, name : string, pValue : real, se : real, stat : real} vector` |
| val | [`fineGrayCovParams`](../sig/SURVIVAL.md#val-finegraycovparams) | `fine_gray_fit -> real Tensor.t` |
| val | [`fineGrayParams`](../sig/SURVIVAL.md#val-finegrayparams) | `fine_gray_fit -> real Tensor.t` |
| val | [`fineGraySummary`](../sig/SURVIVAL.md#val-finegraysummary) | `fine_gray_fit -> {cause : int, converged : bool, iterations : int, logLik : real, n : int, nCensored : int, nEventsCause : int, nEventsCompeting : int, nullLogLik : real, scoreNorm : real, waldPValue : real, waldStat : real}` |
| val | [`fitAft`](../sig/SURVIVAL.md#val-fitaft) | `{alpha : real, dist : aft_dist, event : Int64.int Tensor.t, featureNames : string vector option, maxIter : int, offset : real Tensor.t option, time : real Tensor.t, tol : real, weights : real Tensor.t option, x : real Tensor.t} -> aft_fit` |
| val | [`fitCoxPh`](../sig/SURVIVAL.md#val-fitcoxph) | `{alpha : real, cluster : Int64.int Tensor.t option, event : Int64.int Tensor.t, featureNames : string vector option, maxIter : int, offset : real Tensor.t option, ridge : real, robust : bool, startTime : real Tensor.t option, strata : Int64.int Tensor.t option, tieMethod : tie_method, time : real Tensor.t, tol : real, weights : real Tensor.t option, x : real Tensor.t} -> cox_fit` |
| val | [`fitFineGray`](../sig/SURVIVAL.md#val-fitfinegray) | `{alpha : real, cause : int, event : Int64.int Tensor.t, featureNames : string vector option, maxIter : int, offset : real Tensor.t option, strata : Int64.int Tensor.t option, time : real Tensor.t, tol : real, x : real Tensor.t} -> fine_gray_fit` |
| val | [`fitGammaFrailty`](../sig/SURVIVAL.md#val-fitgammafrailty) | `{alpha : real, cluster : Int64.int Tensor.t, event : Int64.int Tensor.t, featureNames : string vector option, maxIter : int, offset : real Tensor.t option, startTime : real Tensor.t option, strata : Int64.int Tensor.t option, tieMethod : tie_method, time : real Tensor.t, tol : real, x : real Tensor.t} -> frailty_fit` |
| val | [`frailtyCoefTable`](../sig/SURVIVAL.md#val-frailtycoeftable) | `frailty_fit -> {aliased : bool, ciHi : real, ciLo : real, estimate : real, name : string, pValue : real, se : real, stat : real} vector` |
| val | [`frailtyCovParams`](../sig/SURVIVAL.md#val-frailtycovparams) | `frailty_fit -> real Tensor.t` |
| val | [`frailtyParams`](../sig/SURVIVAL.md#val-frailtyparams) | `frailty_fit -> real Tensor.t` |
| val | [`frailtySummary`](../sig/SURVIVAL.md#val-frailtysummary) | `frailty_fit -> {converged : bool, dfEff : real, iterations : int, logLik : real, lrtFrailtyPValue : real, lrtFrailtyStat : real, marginalLogLik : real, n : int, nClusters : int, nEvents : int, theta : real, thetaSe : real}` |
| val | [`frailtyTerms`](../sig/SURVIVAL.md#val-frailtyterms) | `frailty_fit -> {clusterLabels : Int64.int Tensor.t, frailties : real Tensor.t, logFrailties : real Tensor.t}` |
| val | [`grayTest`](../sig/SURVIVAL.md#val-graytest) | `{cause : int, event : Int64.int Tensor.t, group : Int64.int Tensor.t, time : real Tensor.t} -> gray_test_result` |
| val | [`kaplanMeier`](../sig/SURVIVAL.md#val-kaplanmeier) | `{confLevel : real, entry : real Tensor.t option, event : Int64.int Tensor.t, time : real Tensor.t, weights : real Tensor.t option} -> km_fit` |
| val | [`lifeTable`](../sig/SURVIVAL.md#val-lifetable) | `{breaks : RealVector.vector, confLevel : real, event : Int64.int Tensor.t, time : real Tensor.t} -> life_table_fit` |
| val | [`lifeTableFromCounts`](../sig/SURVIVAL.md#val-lifetablefromcounts) | `{breaks : RealVector.vector, confLevel : real, nDeath : RealVector.vector, nEnter0 : real, nWithdraw : RealVector.vector} -> life_table_fit` |
| val | [`nelsonAalen`](../sig/SURVIVAL.md#val-nelsonaalen) | `{confLevel : real, entry : real Tensor.t option, event : Int64.int Tensor.t, time : real Tensor.t, weights : real Tensor.t option} -> nelson_aalen_fit` |
| val | [`rmst`](../sig/SURVIVAL.md#val-rmst) | `{tau : real} -> km_fit -> {ciHi : real, ciLo : real, rmst : real, se : real}` |
| val | [`survDiff`](../sig/SURVIVAL.md#val-survdiff) | `{event : Int64.int Tensor.t, group : Int64.int Tensor.t, strata : Int64.int Tensor.t option, time : real Tensor.t, weight : diff_weight} -> surv_diff_result` |
| val | [`turnbullEm`](../sig/SURVIVAL.md#val-turnbullem) | `{left : real Tensor.t, maxIter : int, right : real Tensor.t, tol : real} -> turnbull_fit` |

---

<sub>Generated by runedoc from lib/stats/survival.sml; do not edit.</sub>
