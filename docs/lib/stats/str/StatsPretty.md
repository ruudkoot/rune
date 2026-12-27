# structure StatsPretty

[Statistical Modeling, Econometrics, Survival, Time Series &amp; Bayesian Inference](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **StatsPretty**

|  |  |
| --- | --- |
| Signature | [`STATS_PRETTY`](../sig/STATS_PRETTY.md) |
| Status | required |
| Members | 75 |
| Tests | not listed |
| Source | [lib/stats/stats\_pretty.sml](../../../../lib/stats/stats_pretty.sml) |

## Synopsis

```sml
structure StatsPretty :> STATS_PRETTY
```

Pretty-printing documents and publication tables ([`ASCII`](../../unicode/sig/ASCII.md), `Markdown`, `LaTeX`,
and `HTML`) for hypothesis tests, regression, GLMs, GAMs, mixed models,
econometrics, survival, time series, and Bayesian MCMC diagnostics.

## Members

What each means is on [`STATS_PRETTY`](../sig/STATS_PRETTY.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`print_options`](../sig/STATS_PRETTY.md#type-print_options) | `{maxWidth : int, precision : int, showCi : bool, showStars : bool}` |
| datatype | [`stargazer_model`](../sig/STATS_PRETTY.md#type-stargazer_model) | `StargazerOls` &#124; `StargazerGlm` &#124; `StargazerGam` &#124; `StargazerLmer` &#124; `StargazerIv` &#124; `StargazerPanel` &#124; `StargazerCox` |
| datatype | [`table_format`](../sig/STATS_PRETTY.md#type-table_format) | `FormatAscii` &#124; `FormatMarkdown` &#124; `FormatLatex` &#124; `FormatHtml` |
| val | [`defaultOptions`](../sig/STATS_PRETTY.md#val-defaultoptions) | `print_options` |
| val | [`docAb`](../sig/STATS_PRETTY.md#val-docab) | `print_options -> Econometrics.ab_fit -> unit Pretty.doc` |
| val | [`docAft`](../sig/STATS_PRETTY.md#val-docaft) | `print_options -> Survival.aft_fit -> unit Pretty.doc` |
| val | [`docArima`](../sig/STATS_PRETTY.md#val-docarima) | `print_options -> TimeSeries.arima_fit -> unit Pretty.doc` |
| val | [`docCallawaySantAnna`](../sig/STATS_PRETTY.md#val-doccallawaysantanna) | `print_options -> {attGt : {att : real, ciHi : real, ciLo : real, group : Int64.int, pValue : real, se : real, time : Int64.int, uniformBandHi : real, uniformBandLo : real} vector, dynamicAtt : {att : real, ciHi : real, ciLo : real, relTime : int, se : real, uniformBandHi : real, uniformBandLo : real} vector, nUnits : int, overallAtt : real, overallCiHi : real, overallCiLo : real, overallPValue : real, overallSe : real, uniformCritVal : real} -> unit Pretty.doc` |
| val | [`docCox`](../sig/STATS_PRETTY.md#val-doccox) | `print_options -> Survival.cox_fit -> unit Pretty.doc` |
| val | [`docDccGarch`](../sig/STATS_PRETTY.md#val-docdccgarch) | `print_options -> TimeSeries.dcc_garch_fit -> unit Pretty.doc` |
| val | [`docDiD`](../sig/STATS_PRETTY.md#val-docdid) | `print_options -> {att : real, ciHi : real, ciLo : real, n : int, nControlPost : int, nControlPre : int, nTreatedPost : int, nTreatedPre : int, pValue : real, se : real, stat : real} -> unit Pretty.doc` |
| val | [`docEts`](../sig/STATS_PRETTY.md#val-docets) | `print_options -> TimeSeries.ets_fit -> unit Pretty.doc` |
| val | [`docEventStudy`](../sig/STATS_PRETTY.md#val-doceventstudy) | `print_options -> {ciHi : RealVector.vector, ciLo : RealVector.vector, estimates : RealVector.vector, n : int, pValues : RealVector.vector, periods : int vector, preTrendTest : {df : int, pValue : real, stat : real}, refPeriod : int, ses : RealVector.vector} -> unit Pretty.doc` |
| val | [`docFineGray`](../sig/STATS_PRETTY.md#val-docfinegray) | `print_options -> Survival.fine_gray_fit -> unit Pretty.doc` |
| val | [`docFrailty`](../sig/STATS_PRETTY.md#val-docfrailty) | `print_options -> Survival.frailty_fit -> unit Pretty.doc` |
| val | [`docGam`](../sig/STATS_PRETTY.md#val-docgam) | `print_options -> Gam.gam_fit -> unit Pretty.doc` |
| val | [`docGarch`](../sig/STATS_PRETTY.md#val-docgarch) | `print_options -> TimeSeries.garch_fit -> unit Pretty.doc` |
| val | [`docGee`](../sig/STATS_PRETTY.md#val-docgee) | `print_options -> MixedEffects.gee_fit -> unit Pretty.doc` |
| val | [`docGlm`](../sig/STATS_PRETTY.md#val-docglm) | `print_options -> Glm.glm_fit -> unit Pretty.doc` |
| val | [`docGlmer`](../sig/STATS_PRETTY.md#val-docglmer) | `print_options -> MixedEffects.glmer_fit -> unit Pretty.doc` |
| val | [`docHeckman`](../sig/STATS_PRETTY.md#val-docheckman) | `print_options -> Glm.heckman_fit -> unit Pretty.doc` |
| val | [`docInferenceData`](../sig/STATS_PRETTY.md#val-docinferencedata) | `print_options -> {logLikelihood : real Tensor.t option, nChains : int, nDraws : int, posterior : (string * real Tensor.t) list, posteriorPredictive : (string * real Tensor.t) list, sampleStats : {acceptStat : real Tensor.t, divergent : bool Tensor.t, energy : real Tensor.t, lp : real Tensor.t, stepSize : real Tensor.t, treeDepth : Int64.int Tensor.t} option} -> unit Pretty.doc` |
| val | [`docIv`](../sig/STATS_PRETTY.md#val-dociv) | `print_options -> Econometrics.iv_fit -> unit Pretty.doc` |
| val | [`docKm`](../sig/STATS_PRETTY.md#val-dockm) | `print_options -> {ciHi : real Tensor.t, ciLo : real Tensor.t, confLevel : real, median : real option, medianCi : real option * real option, nCensor : real Tensor.t, nEvent : real Tensor.t, nEvents : int, nRisk : real Tensor.t, nTotal : int, se : real Tensor.t, survival : real Tensor.t, times : real Tensor.t} -> unit Pretty.doc` |
| val | [`docLmer`](../sig/STATS_PRETTY.md#val-doclmer) | `print_options -> MixedEffects.lmer_fit -> unit Pretty.doc` |
| val | [`docLoo`](../sig/STATS_PRETTY.md#val-docloo) | `print_options -> {badKCount : int, elpdLoo : real, looIc : real, pLoo : real, paretoK : real Tensor.t, pointwiseElpd : real Tensor.t, se : real} -> unit Pretty.doc` |
| val | [`docMatch`](../sig/STATS_PRETTY.md#val-docmatch) | `print_options -> {ciHi : real, ciLo : real, estimand : Causal.estimand, estimate : real, nMatched : int, nUnmatched : int, pValue : real, propensityScores : real Tensor.t, se : real, stat : real} -> unit Pretty.doc` |
| val | [`docMccrary`](../sig/STATS_PRETTY.md#val-docmccrary) | `print_options -> {bandwidth : real, binSize : real, nLeft : int, nRight : int, pValue : real, se : real, theta : real, zStat : real} -> unit Pretty.doc` |
| val | [`docMcmcSummary`](../sig/STATS_PRETTY.md#val-docmcmcsummary) | `print_options -> {essBulk : real, essTail : real, hdiHi : real, hdiLo : real, mcseMean : real, mcseSd : real, mean : real, median : real, name : string, q05 : real, q95 : real, rHat : real, sd : real} vector -> unit Pretty.doc` |
| val | [`docMnlogit`](../sig/STATS_PRETTY.md#val-docmnlogit) | `print_options -> Glm.mnlogit_fit -> unit Pretty.doc` |
| val | [`docOls`](../sig/STATS_PRETTY.md#val-docols) | `print_options -> Regression.ols_fit -> unit Pretty.doc` |
| val | [`docOrdinal`](../sig/STATS_PRETTY.md#val-docordinal) | `print_options -> Glm.ordinal_fit -> unit Pretty.doc` |
| val | [`docPanel`](../sig/STATS_PRETTY.md#val-docpanel) | `print_options -> Econometrics.panel_fit -> unit Pretty.doc` |
| val | [`docQuantile`](../sig/STATS_PRETTY.md#val-docquantile) | `print_options -> Regression.quantile_fit -> unit Pretty.doc` |
| val | [`docRdd`](../sig/STATS_PRETTY.md#val-docrdd) | `print_options -> {bandwidth : real, bcEstimate : real, biasBandwidth : real, ciHi : real, ciLo : real, estimate : real, nEffLeft : int, nEffRight : int, nLeft : int, nRight : int, pValue : real, robustCiHi : real, robustCiLo : real, robustPValue : real, robustSe : real, robustStat : real, se : real, stat : real} -> unit Pretty.doc` |
| val | [`docRobust`](../sig/STATS_PRETTY.md#val-docrobust) | `print_options -> Regression.robust_fit -> unit Pretty.doc` |
| val | [`docSvar`](../sig/STATS_PRETTY.md#val-docsvar) | `print_options -> TimeSeries.svar_fit -> unit Pretty.doc` |
| val | [`docSynth`](../sig/STATS_PRETTY.md#val-docsynth) | `print_options -> {avgPostEffect : real, converged : bool, effects : real Tensor.t, periodPValues : real Tensor.t option, placeboPValue : real option, postRmspe : real, postSynth : real Tensor.t, postTreated : real Tensor.t, preRmspe : real, preSynth : real Tensor.t, preTreated : real Tensor.t, rmspeRatio : real, vWeights : real Tensor.t, weights : real Tensor.t} -> unit Pretty.doc` |
| val | [`docSystem`](../sig/STATS_PRETTY.md#val-docsystem) | `print_options -> Econometrics.system_fit -> unit Pretty.doc` |
| val | [`docTest`](../sig/STATS_PRETTY.md#val-doctest) | `print_options -> {alternative : HypothesisTest.alternative, ci : (real * real) option, df : real option, estimate : real option, method : string, nullValue : real, pValue : real, statistic : real} -> unit Pretty.doc` |
| val | [`docTobit`](../sig/STATS_PRETTY.md#val-doctobit) | `print_options -> Glm.tobit_fit -> unit Pretty.doc` |
| val | [`docTreatmentEffect`](../sig/STATS_PRETTY.md#val-doctreatmenteffect) | `print_options -> {ciHi : real, ciLo : real, estimand : Causal.estimand, estimate : real, n : int, nControl : int, nTreated : int, pValue : real, se : real, stat : real} -> unit Pretty.doc` |
| val | [`docVar`](../sig/STATS_PRETTY.md#val-docvar) | `print_options -> TimeSeries.var_fit -> unit Pretty.doc` |
| val | [`docVecm`](../sig/STATS_PRETTY.md#val-docvecm) | `print_options -> TimeSeries.vecm_fit -> unit Pretty.doc` |
| val | [`render`](../sig/STATS_PRETTY.md#val-render) | `int -> unit Pretty.doc -> string` |
| val | [`renderAft`](../sig/STATS_PRETTY.md#val-renderaft) | `print_options -> Survival.aft_fit -> string` |
| val | [`renderArima`](../sig/STATS_PRETTY.md#val-renderarima) | `print_options -> TimeSeries.arima_fit -> string` |
| val | [`renderCallawaySantAnna`](../sig/STATS_PRETTY.md#val-rendercallawaysantanna) | `print_options -> {attGt : {att : real, ciHi : real, ciLo : real, group : Int64.int, pValue : real, se : real, time : Int64.int, uniformBandHi : real, uniformBandLo : real} vector, dynamicAtt : {att : real, ciHi : real, ciLo : real, relTime : int, se : real, uniformBandHi : real, uniformBandLo : real} vector, nUnits : int, overallAtt : real, overallCiHi : real, overallCiLo : real, overallPValue : real, overallSe : real, uniformCritVal : real} -> string` |
| val | [`renderCox`](../sig/STATS_PRETTY.md#val-rendercox) | `print_options -> Survival.cox_fit -> string` |
| val | [`renderDiD`](../sig/STATS_PRETTY.md#val-renderdid) | `print_options -> {att : real, ciHi : real, ciLo : real, n : int, nControlPost : int, nControlPre : int, nTreatedPost : int, nTreatedPre : int, pValue : real, se : real, stat : real} -> string` |
| val | [`renderEventStudy`](../sig/STATS_PRETTY.md#val-rendereventstudy) | `print_options -> {ciHi : RealVector.vector, ciLo : RealVector.vector, estimates : RealVector.vector, n : int, pValues : RealVector.vector, periods : int vector, preTrendTest : {df : int, pValue : real, stat : real}, refPeriod : int, ses : RealVector.vector} -> string` |
| val | [`renderGam`](../sig/STATS_PRETTY.md#val-rendergam) | `print_options -> Gam.gam_fit -> string` |
| val | [`renderGarch`](../sig/STATS_PRETTY.md#val-rendergarch) | `print_options -> TimeSeries.garch_fit -> string` |
| val | [`renderGee`](../sig/STATS_PRETTY.md#val-rendergee) | `print_options -> MixedEffects.gee_fit -> string` |
| val | [`renderGlm`](../sig/STATS_PRETTY.md#val-renderglm) | `print_options -> Glm.glm_fit -> string` |
| val | [`renderGlmer`](../sig/STATS_PRETTY.md#val-renderglmer) | `print_options -> MixedEffects.glmer_fit -> string` |
| val | [`renderInferenceData`](../sig/STATS_PRETTY.md#val-renderinferencedata) | `print_options -> {logLikelihood : real Tensor.t option, nChains : int, nDraws : int, posterior : (string * real Tensor.t) list, posteriorPredictive : (string * real Tensor.t) list, sampleStats : {acceptStat : real Tensor.t, divergent : bool Tensor.t, energy : real Tensor.t, lp : real Tensor.t, stepSize : real Tensor.t, treeDepth : Int64.int Tensor.t} option} -> string` |
| val | [`renderIv`](../sig/STATS_PRETTY.md#val-renderiv) | `print_options -> Econometrics.iv_fit -> string` |
| val | [`renderKm`](../sig/STATS_PRETTY.md#val-renderkm) | `print_options -> {ciHi : real Tensor.t, ciLo : real Tensor.t, confLevel : real, median : real option, medianCi : real option * real option, nCensor : real Tensor.t, nEvent : real Tensor.t, nEvents : int, nRisk : real Tensor.t, nTotal : int, se : real Tensor.t, survival : real Tensor.t, times : real Tensor.t} -> string` |
| val | [`renderLmer`](../sig/STATS_PRETTY.md#val-renderlmer) | `print_options -> MixedEffects.lmer_fit -> string` |
| val | [`renderLoo`](../sig/STATS_PRETTY.md#val-renderloo) | `print_options -> {badKCount : int, elpdLoo : real, looIc : real, pLoo : real, paretoK : real Tensor.t, pointwiseElpd : real Tensor.t, se : real} -> string` |
| val | [`renderMatch`](../sig/STATS_PRETTY.md#val-rendermatch) | `print_options -> {ciHi : real, ciLo : real, estimand : Causal.estimand, estimate : real, nMatched : int, nUnmatched : int, pValue : real, propensityScores : real Tensor.t, se : real, stat : real} -> string` |
| val | [`renderMccrary`](../sig/STATS_PRETTY.md#val-rendermccrary) | `print_options -> {bandwidth : real, binSize : real, nLeft : int, nRight : int, pValue : real, se : real, theta : real, zStat : real} -> string` |
| val | [`renderMcmcSummary`](../sig/STATS_PRETTY.md#val-rendermcmcsummary) | `print_options -> {essBulk : real, essTail : real, hdiHi : real, hdiLo : real, mcseMean : real, mcseSd : real, mean : real, median : real, name : string, q05 : real, q95 : real, rHat : real, sd : real} vector -> string` |
| val | [`renderOls`](../sig/STATS_PRETTY.md#val-renderols) | `print_options -> Regression.ols_fit -> string` |
| val | [`renderPanel`](../sig/STATS_PRETTY.md#val-renderpanel) | `print_options -> Econometrics.panel_fit -> string` |
| val | [`renderQuantile`](../sig/STATS_PRETTY.md#val-renderquantile) | `print_options -> Regression.quantile_fit -> string` |
| val | [`renderRdd`](../sig/STATS_PRETTY.md#val-renderrdd) | `print_options -> {bandwidth : real, bcEstimate : real, biasBandwidth : real, ciHi : real, ciLo : real, estimate : real, nEffLeft : int, nEffRight : int, nLeft : int, nRight : int, pValue : real, robustCiHi : real, robustCiLo : real, robustPValue : real, robustSe : real, robustStat : real, se : real, stat : real} -> string` |
| val | [`renderRobust`](../sig/STATS_PRETTY.md#val-renderrobust) | `print_options -> Regression.robust_fit -> string` |
| val | [`renderSynth`](../sig/STATS_PRETTY.md#val-rendersynth) | `print_options -> {avgPostEffect : real, converged : bool, effects : real Tensor.t, periodPValues : real Tensor.t option, placeboPValue : real option, postRmspe : real, postSynth : real Tensor.t, postTreated : real Tensor.t, preRmspe : real, preSynth : real Tensor.t, preTreated : real Tensor.t, rmspeRatio : real, vWeights : real Tensor.t, weights : real Tensor.t} -> string` |
| val | [`renderTest`](../sig/STATS_PRETTY.md#val-rendertest) | `print_options -> {alternative : HypothesisTest.alternative, ci : (real * real) option, df : real option, estimate : real option, method : string, nullValue : real, pValue : real, statistic : real} -> string` |
| val | [`renderTreatmentEffect`](../sig/STATS_PRETTY.md#val-rendertreatmenteffect) | `print_options -> {ciHi : real, ciLo : real, estimand : Causal.estimand, estimate : real, n : int, nControl : int, nTreated : int, pValue : real, se : real, stat : real} -> string` |
| val | [`renderVar`](../sig/STATS_PRETTY.md#val-rendervar) | `print_options -> TimeSeries.var_fit -> string` |
| val | [`stargazer`](../sig/STATS_PRETTY.md#val-stargazer) | `table_format -> (string * stargazer_model) list -> string` |
| val | [`stargazerWith`](../sig/STATS_PRETTY.md#val-stargazerwith) | `print_options -> table_format -> (string * stargazer_model) list -> string` |

---

<sub>Generated by runedoc from lib/stats/stats\_pretty.sml; do not edit.</sub>
