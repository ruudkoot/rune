# structure Econometrics

[Statistical Modeling, Econometrics, Survival, Time Series &amp; Bayesian Inference](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **Econometrics**

|  |  |
| --- | --- |
| Signature | [`ECONOMETRICS`](../sig/ECONOMETRICS.md) |
| Status | required |
| Members | 54 |
| Tests | not listed |
| Source | [lib/stats/econometrics.sml](../../../../lib/stats/econometrics.sml) |

## Synopsis

```sml
structure Econometrics :> ECONOMETRICS
```

Instrumental-variables estimation (2SLS, LIML, Fuller, 2-step/iterated/CUE
GMM, weak-IV &amp; overidentification diagnostics), SUR/3SLS systems, and panel
models (multi-way FE, Swamy-Arora/Nerlove RE, FD, Between, Arellano-Bond).

## Members

What each means is on [`ECONOMETRICS`](../sig/ECONOMETRICS.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`ab_fit`](../sig/ECONOMETRICS.md#type-ab_fit) | *a type of its own* |
| type | [`equation_spec`](../sig/ECONOMETRICS.md#type-equation_spec) | `{featureNames : string vector option, x : real Tensor.t, y : real Tensor.t}` |
| datatype | [`gmm_mode`](../sig/ECONOMETRICS.md#type-gmm_mode) | `GmmTwoStep` &#124; `GmmIterated` &#124; `GmmCue` |
| type | [`iv_fit`](../sig/ECONOMETRICS.md#type-iv_fit) | *a type of its own* |
| type | [`panel_fit`](../sig/ECONOMETRICS.md#type-panel_fit) | *a type of its own* |
| datatype | [`re_method`](../sig/ECONOMETRICS.md#type-re_method) | `ReSwamyArora` &#124; `ReNerlove` |
| type | [`system_fit`](../sig/ECONOMETRICS.md#type-system_fit) | *a type of its own* |
| val | [`abCoefTable`](../sig/ECONOMETRICS.md#val-abcoeftable) | `ab_fit -> {aliased : bool, ciHi : real, ciLo : real, estimate : real, name : string, pValue : real, se : real, stat : real} vector` |
| val | [`abCovParams`](../sig/ECONOMETRICS.md#val-abcovparams) | `ab_fit -> real Tensor.t` |
| val | [`abDiagnostics`](../sig/ECONOMETRICS.md#val-abdiagnostics) | `ab_fit -> {ar1 : {pValue : real, zStat : real}, ar2 : {pValue : real, zStat : real}, hansen : {df : int, pValue : real, stat : real}}` |
| val | [`abParams`](../sig/ECONOMETRICS.md#val-abparams) | `ab_fit -> real Tensor.t` |
| val | [`abSummary`](../sig/ECONOMETRICS.md#val-absummary) | `ab_fit -> {arLags : int, nEntities : int, nInstruments : int, nObs : int, sigma : real, twoStep : bool}` |
| val | [`coefTable`](../sig/ECONOMETRICS.md#val-coeftable) | `iv_fit -> {aliased : bool, ciHi : real, ciLo : real, estimate : real, name : string, pValue : real, se : real, stat : real} vector` |
| val | [`covParams`](../sig/ECONOMETRICS.md#val-covparams) | `iv_fit -> real Tensor.t` |
| val | [`fitArellanoBond`](../sig/ECONOMETRICS.md#val-fitarellanobond) | `{alpha : real, arLags : int, collapse : bool, entityIds : Int64.int Tensor.t, maxInstrLags : int option, timeIds : Int64.int Tensor.t, twoStep : bool, xExog : real Tensor.t option, y : real Tensor.t} -> ab_fit` |
| val | [`fitFuller`](../sig/ECONOMETRICS.md#val-fitfuller) | `{alpha : real, covType : Regression.cov_type, featureNames : string vector option, fullerAlpha : real, weights : real Tensor.t option, xEndog : real Tensor.t, xExog : real Tensor.t option, y : real Tensor.t, zExcl : real Tensor.t} -> iv_fit` |
| val | [`fitGmm`](../sig/ECONOMETRICS.md#val-fitgmm) | `{alpha : real, covType : Regression.cov_type, featureNames : string vector option, mode : gmm_mode, weights : real Tensor.t option, xEndog : real Tensor.t, xExog : real Tensor.t option, y : real Tensor.t, zExcl : real Tensor.t} -> iv_fit` |
| val | [`fitIv2sls`](../sig/ECONOMETRICS.md#val-fitiv2sls) | `{alpha : real, covType : Regression.cov_type, featureNames : string vector option, weights : real Tensor.t option, xEndog : real Tensor.t, xExog : real Tensor.t option, y : real Tensor.t, zExcl : real Tensor.t} -> iv_fit` |
| val | [`fitLiml`](../sig/ECONOMETRICS.md#val-fitliml) | `{alpha : real, covType : Regression.cov_type, featureNames : string vector option, weights : real Tensor.t option, xEndog : real Tensor.t, xExog : real Tensor.t option, y : real Tensor.t, zExcl : real Tensor.t} -> iv_fit` |
| val | [`fitPanelBetween`](../sig/ECONOMETRICS.md#val-fitpanelbetween) | `{alpha : real, covType : Regression.cov_type, entityIds : Int64.int Tensor.t, featureNames : string vector option, x : real Tensor.t, y : real Tensor.t} -> panel_fit` |
| val | [`fitPanelFd`](../sig/ECONOMETRICS.md#val-fitpanelfd) | `{alpha : real, covType : Regression.cov_type, entityIds : Int64.int Tensor.t, featureNames : string vector option, timeIds : Int64.int Tensor.t, x : real Tensor.t, y : real Tensor.t} -> panel_fit` |
| val | [`fitPanelFe`](../sig/ECONOMETRICS.md#val-fitpanelfe) | `{alpha : real, covType : Regression.cov_type, feIds : Int64.int Tensor.t vector, featureNames : string vector option, maxIter : int, tol : real, weights : real Tensor.t option, x : real Tensor.t, y : real Tensor.t} -> panel_fit` |
| val | [`fitPanelRe`](../sig/ECONOMETRICS.md#val-fitpanelre) | `{alpha : real, covType : Regression.cov_type, entityIds : Int64.int Tensor.t, featureNames : string vector option, method : re_method, x : real Tensor.t, y : real Tensor.t} -> panel_fit` |
| val | [`fitSur`](../sig/ECONOMETRICS.md#val-fitsur) | `{alpha : real, equations : equation_spec list, iterated : bool, maxIter : int, tol : real} -> system_fit` |
| val | [`fitThreeSls`](../sig/ECONOMETRICS.md#val-fitthreesls) | `{alpha : real, equations : equation_spec list, instruments : real Tensor.t, iterated : bool, maxIter : int, tol : real} -> system_fit` |
| val | [`fittedValues`](../sig/ECONOMETRICS.md#val-fittedvalues) | `iv_fit -> real Tensor.t` |
| val | [`hansenJ`](../sig/ECONOMETRICS.md#val-hansenj) | `iv_fit -> {df : int, pValue : real, stat : real}` |
| val | [`hausmanFeRe`](../sig/ECONOMETRICS.md#val-hausmanfere) | `panel_fit * panel_fit -> {df : int, pValue : real, stat : real}` |
| val | [`hausmanTest`](../sig/ECONOMETRICS.md#val-hausmantest) | `iv_fit -> {df : int, pValue : real, stat : real}` |
| val | [`mundlakTest`](../sig/ECONOMETRICS.md#val-mundlaktest) | `{covType : Regression.cov_type, entityIds : Int64.int Tensor.t, x : real Tensor.t, y : real Tensor.t} -> {df : int, pValue : real, stat : real}` |
| val | [`panelCoefTable`](../sig/ECONOMETRICS.md#val-panelcoeftable) | `panel_fit -> {aliased : bool, ciHi : real, ciLo : real, estimate : real, name : string, pValue : real, se : real, stat : real} vector` |
| val | [`panelCovParams`](../sig/ECONOMETRICS.md#val-panelcovparams) | `panel_fit -> real Tensor.t` |
| val | [`panelFittedValues`](../sig/ECONOMETRICS.md#val-panelfittedvalues) | `panel_fit -> real Tensor.t` |
| val | [`panelFixedEffects`](../sig/ECONOMETRICS.md#val-panelfixedeffects) | `panel_fit -> real Tensor.t vector` |
| val | [`panelParams`](../sig/ECONOMETRICS.md#val-panelparams) | `panel_fit -> real Tensor.t` |
| val | [`panelPredict`](../sig/ECONOMETRICS.md#val-panelpredict) | `panel_fit -> real Tensor.t -> {mean : real Tensor.t, se : real Tensor.t}` |
| val | [`panelResiduals`](../sig/ECONOMETRICS.md#val-panelresiduals) | `panel_fit -> real Tensor.t` |
| val | [`panelSummary`](../sig/ECONOMETRICS.md#val-panelsummary) | `panel_fit -> {dfAbsorbed : int, dfResid : int, fPValue : real, fStat : real, method : string, n : int, nEntities : int, rSquared : real, rSquaredWithin : real, rank : int, rho : real option, sigma : real, sigmaA : real option, sigmaU : real option}` |
| val | [`params`](../sig/ECONOMETRICS.md#val-params) | `iv_fit -> real Tensor.t` |
| val | [`predict`](../sig/ECONOMETRICS.md#val-predict) | `iv_fit -> real Tensor.t -> {mean : real Tensor.t, se : real Tensor.t}` |
| val | [`residuals`](../sig/ECONOMETRICS.md#val-residuals) | `iv_fit -> real Tensor.t` |
| val | [`summary`](../sig/ECONOMETRICS.md#val-summary) | `iv_fit -> {adjRSquared : real, dfResid : int, fPValue : real, fStat : real, kClass : real option, method : string, n : int, nInstruments : int, rSquared : real, rank : int, sigma : real}` |
| val | [`systemCoefTable`](../sig/ECONOMETRICS.md#val-systemcoeftable) | `system_fit -> {aliased : bool, ciHi : real, ciLo : real, estimate : real, name : string, pValue : real, se : real, stat : real} vector` |
| val | [`systemCovParams`](../sig/ECONOMETRICS.md#val-systemcovparams) | `system_fit -> real Tensor.t` |
| val | [`systemEquationCoefTable`](../sig/ECONOMETRICS.md#val-systemequationcoeftable) | `int -> system_fit -> {aliased : bool, ciHi : real, ciLo : real, estimate : real, name : string, pValue : real, se : real, stat : real} vector` |
| val | [`systemFittedValues`](../sig/ECONOMETRICS.md#val-systemfittedvalues) | `system_fit -> real Tensor.t vector` |
| val | [`systemParams`](../sig/ECONOMETRICS.md#val-systemparams) | `system_fit -> real Tensor.t` |
| val | [`systemPredict`](../sig/ECONOMETRICS.md#val-systempredict) | `int -> system_fit -> real Tensor.t -> {mean : real Tensor.t, se : real Tensor.t}` |
| val | [`systemResidualCov`](../sig/ECONOMETRICS.md#val-systemresidualcov) | `system_fit -> real Tensor.t` |
| val | [`systemResiduals`](../sig/ECONOMETRICS.md#val-systemresiduals) | `system_fit -> real Tensor.t vector` |
| val | [`systemSummary`](../sig/ECONOMETRICS.md#val-systemsummary) | `system_fit -> {bpDf : int, bpPValue : real, bpStat : real, converged : bool, dfResid : int, iterations : int, method : string, n : int, nEquations : int, systemRSquared : real}` |
| val | [`weakIvDiagnostics`](../sig/ECONOMETRICS.md#val-weakivdiagnostics) | `iv_fit -> {craggDonaldF : real, firstStageF : RealVector.vector, firstStagePValues : RealVector.vector, kleibergenPaapF : real}` |
| val | [`withIvCovType`](../sig/ECONOMETRICS.md#val-withivcovtype) | `Regression.cov_type -> iv_fit -> iv_fit` |
| val | [`withPanelCovType`](../sig/ECONOMETRICS.md#val-withpanelcovtype) | `Regression.cov_type -> panel_fit -> panel_fit` |

---

<sub>Generated by runedoc from lib/stats/econometrics.sml; do not edit.</sub>
