# structure Regression

[Statistical Modeling, Econometrics, Survival, Time Series &amp; Bayesian Inference](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **Regression**

|  |  |
| --- | --- |
| Signature | [`REGRESSION`](../sig/REGRESSION.md) |
| Status | required |
| Members | 29 |
| Tests | not listed |
| Source | [lib/stats/regression.sml](../../../../lib/stats/regression.sml) |

## Synopsis

```sml
structure Regression :> REGRESSION
```

Inferential linear regression (`OLS`/`WLS`/`GLS`), classical and sandwich
covariances (`HC0`\--`HC4`, Newey-West HAC, 1-/2-way Cluster, Driscoll-Kraay),
regression diagnostics and specification tests, robust M/MM estimators, and
Portnoy-Koenker Frisch-Newton quantile regression.

## Members

What each means is on [`REGRESSION`](../sig/REGRESSION.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`coef_row`](../sig/REGRESSION.md#type-coef_row) | `{aliased : bool, ciHi : real, ciLo : real, estimate : real, name : string, pValue : real, se : real, stat : real}` |
| datatype | [`cov_type`](../sig/REGRESSION.md#type-cov_type) | `CovClassical` &#124; `CovHC0` &#124; `CovHC1` &#124; `CovHC2` &#124; `CovHC3` &#124; `CovHC4` &#124; `CovHAC` &#124; `CovCluster1` &#124; `CovCluster2` &#124; `CovDriscollKraay` |
| type | [`ols_fit`](../sig/REGRESSION.md#type-ols_fit) | *a type of its own* |
| type | [`quantile_fit`](../sig/REGRESSION.md#type-quantile_fit) | *a type of its own* |
| type | [`robust_fit`](../sig/REGRESSION.md#type-robust_fit) | *a type of its own* |
| datatype | [`robust_norm`](../sig/REGRESSION.md#type-robust_norm) | `NormHuber` &#124; `NormTukey` &#124; `NormAndrews` &#124; `NormHampel` |
| val | [`breuschGodfrey`](../sig/REGRESSION.md#val-breuschgodfrey) | `{lags : int} -> ols_fit -> {df : int, pValue : real, stat : real}` |
| val | [`breuschPagan`](../sig/REGRESSION.md#val-breuschpagan) | `ols_fit -> {df : int, pValue : real, stat : real}` |
| val | [`coefTable`](../sig/REGRESSION.md#val-coeftable) | `ols_fit -> coef_row vector` |
| val | [`covParams`](../sig/REGRESSION.md#val-covparams) | `ols_fit -> real Tensor.t` |
| val | [`diagnostics`](../sig/REGRESSION.md#val-diagnostics) | `ols_fit -> {cooksD : real Tensor.t, dffits : real Tensor.t, durbinWatson : real, leverage : real Tensor.t, studentizedResid : real Tensor.t, vif : real Tensor.t}` |
| val | [`fitGls`](../sig/REGRESSION.md#val-fitgls) | `{alpha : real, featureNames : string vector option, sigma : real Tensor.t, x : real Tensor.t, y : real Tensor.t} -> ols_fit` |
| val | [`fitOls`](../sig/REGRESSION.md#val-fitols) | `{alpha : real, covType : cov_type, featureNames : string vector option, weights : real Tensor.t option, x : real Tensor.t, y : real Tensor.t} -> ols_fit` |
| val | [`fitQuantile`](../sig/REGRESSION.md#val-fitquantile) | `{alpha : real, bootstrapReps : int, seMethod : string, seed : Word64.word, tau : real} -> {featureNames : string vector option, x : real Tensor.t, y : real Tensor.t} -> quantile_fit` |
| val | [`fitRobustM`](../sig/REGRESSION.md#val-fitrobustm) | `{maxIter : int, norm : robust_norm, tol : real} -> {featureNames : string vector option, x : real Tensor.t, y : real Tensor.t} -> robust_fit` |
| val | [`fitRobustMm`](../sig/REGRESSION.md#val-fitrobustmm) | `{seed : Word64.word} -> {featureNames : string vector option, x : real Tensor.t, y : real Tensor.t} -> robust_fit` |
| val | [`fittedValues`](../sig/REGRESSION.md#val-fittedvalues) | `ols_fit -> real Tensor.t` |
| val | [`params`](../sig/REGRESSION.md#val-params) | `ols_fit -> real Tensor.t` |
| val | [`predict`](../sig/REGRESSION.md#val-predict) | `ols_fit -> {alpha : real, xNew : real Tensor.t} -> {ciHi : real Tensor.t, ciLo : real Tensor.t, mean : real Tensor.t, piHi : real Tensor.t, piLo : real Tensor.t, seMean : real Tensor.t}` |
| val | [`quantileCoefTable`](../sig/REGRESSION.md#val-quantilecoeftable) | `quantile_fit -> coef_row vector` |
| val | [`quantileDualityGap`](../sig/REGRESSION.md#val-quantiledualitygap) | `quantile_fit -> real` |
| val | [`quantilePredict`](../sig/REGRESSION.md#val-quantilepredict) | `quantile_fit -> real Tensor.t -> real Tensor.t` |
| val | [`ramseyReset`](../sig/REGRESSION.md#val-ramseyreset) | `{power : int} -> ols_fit -> {df1 : int, df2 : int, fStat : real, pValue : real}` |
| val | [`residuals`](../sig/REGRESSION.md#val-residuals) | `ols_fit -> real Tensor.t` |
| val | [`robustCoefTable`](../sig/REGRESSION.md#val-robustcoeftable) | `robust_fit -> coef_row vector` |
| val | [`summary`](../sig/REGRESSION.md#val-summary) | `ols_fit -> {adjRSquared : real, aic : real, aicc : real, bic : real, dfModel : int, dfResid : int, fPValue : real, fStat : real, logLik : real, n : int, rSquared : real, rank : int, sigma : real}` |
| val | [`waldLinear`](../sig/REGRESSION.md#val-waldlinear) | `{qVec : real Tensor.t, rMat : real Tensor.t} -> ols_fit -> {df : int, pValue : real, stat : real}` |
| val | [`whiteTest`](../sig/REGRESSION.md#val-whitetest) | `ols_fit -> {df : int, pValue : real, stat : real}` |
| val | [`withCovType`](../sig/REGRESSION.md#val-withcovtype) | `cov_type -> ols_fit -> ols_fit` |

---

<sub>Generated by runedoc from lib/stats/regression.sml; do not edit.</sub>
