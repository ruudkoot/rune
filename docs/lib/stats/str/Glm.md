# structure Glm

[Statistical Modeling, Econometrics, Survival, Time Series &amp; Bayesian Inference](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **Glm**

|  |  |
| --- | --- |
| Signature | [`GLM`](../sig/GLM.md) |
| Status | required |
| Members | 32 |
| Tests | not listed |
| Source | [lib/stats/glm.sml](../../../../lib/stats/glm.sml) |

## Synopsis

```sml
structure Glm :> GLM
```

Generalized Linear Models (IRLS across 13 exponential-dispersion,
quasi-likelihood, Tweedie, Beta, zero-inflated, and hurdle families), profile
likelihood confidence intervals, marginal effects, and discrete-choice /
censored models (Multinomial Logit, Ordinal, Tobit, Heckman).

## Members

What each means is on [`GLM`](../sig/GLM.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`family`](../sig/GLM.md#type-family) | `FamGaussian` &#124; `FamBinomial` &#124; `FamQuasiBinomial` &#124; `FamPoisson` &#124; `FamQuasiPoisson` &#124; `FamNegBin` &#124; `FamGamma` &#124; `FamInverseGaussian` &#124; `FamTweedie` &#124; `FamBeta` &#124; `FamZeroInflatedPoisson` &#124; `FamZeroInflatedNegBin` &#124; `FamHurdlePoisson` &#124; `FamHurdleNegBin` |
| type | [`glm_fit`](../sig/GLM.md#type-glm_fit) | *a type of its own* |
| type | [`heckman_fit`](../sig/GLM.md#type-heckman_fit) | *a type of its own* |
| datatype | [`link`](../sig/GLM.md#type-link) | `LinkCanonical` &#124; `LinkIdentity` &#124; `LinkLog` &#124; `LinkLogit` &#124; `LinkProbit` &#124; `LinkCloglog` &#124; `LinkCauchit` &#124; `LinkInverse` &#124; `LinkInverseSq` &#124; `LinkSqrt` &#124; `LinkPower` |
| type | [`mnlogit_fit`](../sig/GLM.md#type-mnlogit_fit) | *a type of its own* |
| type | [`ordinal_fit`](../sig/GLM.md#type-ordinal_fit) | *a type of its own* |
| datatype | [`residual_kind`](../sig/GLM.md#type-residual_kind) | `ResidResponse` &#124; `ResidPearson` &#124; `ResidDeviance` &#124; `ResidWorking` &#124; `ResidAnscombe` &#124; `ResidQuantile` |
| type | [`tobit_fit`](../sig/GLM.md#type-tobit_fit) | *a type of its own* |
| val | [`coefTable`](../sig/GLM.md#val-coeftable) | `glm_fit -> {aliased : bool, ciHi : real, ciLo : real, estimate : real, name : string, pValue : real, se : real, stat : real} vector` |
| val | [`fit`](../sig/GLM.md#val-fit) | `{alpha : real, covType : Regression.cov_type, family : family, featureNames : string vector option, link : link, maxIter : int, offset : real Tensor.t option, tol : real, trials : real Tensor.t option, weights : real Tensor.t option, x : real Tensor.t, xInflate : real Tensor.t option, y : real Tensor.t} -> glm_fit` |
| val | [`fitHeckman`](../sig/GLM.md#val-fitheckman) | `{method : string, selected : Int64.int Tensor.t, xOutcome : real Tensor.t, xSelect : real Tensor.t, yOutcome : real Tensor.t} -> heckman_fit` |
| val | [`fitMultinomialLogit`](../sig/GLM.md#val-fitmultinomiallogit) | `{featureNames : string vector option, maxIter : int, tol : real, x : real Tensor.t, y : Int64.int Tensor.t} -> mnlogit_fit` |
| val | [`fitOrdinal`](../sig/GLM.md#val-fitordinal) | `{featureNames : string vector option, link : link, maxIter : int, tol : real, x : real Tensor.t, y : Int64.int Tensor.t} -> ordinal_fit` |
| val | [`fitTobit`](../sig/GLM.md#val-fittobit) | `{featureNames : string vector option, lower : real option, upper : real option, x : real Tensor.t, y : real Tensor.t} -> tobit_fit` |
| val | [`heckmanCoefTable`](../sig/GLM.md#val-heckmancoeftable) | `heckman_fit -> {aliased : bool, ciHi : real, ciLo : real, estimate : real, name : string, pValue : real, se : real, stat : real} vector` |
| val | [`heckmanPredict`](../sig/GLM.md#val-heckmanpredict) | `heckman_fit -> {xOutcomeNew : real Tensor.t, xSelectNew : real Tensor.t option} -> {outcome : real Tensor.t, selectionProb : real Tensor.t}` |
| val | [`heckmanSummary`](../sig/GLM.md#val-heckmansummary) | `heckman_fit -> {converged : bool, lambdaImr : real, lambdaPValue : real, lambdaSe : real, logLik : real option, n : int, nSelected : int, rho : real, sigma : real}` |
| val | [`likelihoodRatioTest`](../sig/GLM.md#val-likelihoodratiotest) | `glm_fit * glm_fit -> {df : int, pValue : real, stat : real}` |
| val | [`marginalEffects`](../sig/GLM.md#val-marginaleffects) | `{kind : string} -> glm_fit -> {aliased : bool, ciHi : real, ciLo : real, estimate : real, name : string, pValue : real, se : real, stat : real} vector` |
| val | [`mnlogitCoefTable`](../sig/GLM.md#val-mnlogitcoeftable) | `mnlogit_fit -> {aliased : bool, ciHi : real, ciLo : real, estimate : real, name : string, pValue : real, se : real, stat : real} vector` |
| val | [`mnlogitPredict`](../sig/GLM.md#val-mnlogitpredict) | `mnlogit_fit -> real Tensor.t -> {classes : Int64.int Tensor.t, probs : real Tensor.t}` |
| val | [`mnlogitSummary`](../sig/GLM.md#val-mnlogitsummary) | `mnlogit_fit -> {aic : real, bic : real, converged : bool, dfResid : int, iterations : int, logLik : real, n : int, nClasses : int, nullLogLik : real, pseudoR2McFadden : real}` |
| val | [`ordinalCoefTable`](../sig/GLM.md#val-ordinalcoeftable) | `ordinal_fit -> {aliased : bool, ciHi : real, ciLo : real, estimate : real, name : string, pValue : real, se : real, stat : real} vector` |
| val | [`ordinalPredict`](../sig/GLM.md#val-ordinalpredict) | `ordinal_fit -> real Tensor.t -> {classes : Int64.int Tensor.t, probs : real Tensor.t}` |
| val | [`ordinalSummary`](../sig/GLM.md#val-ordinalsummary) | `ordinal_fit -> {aic : real, bic : real, converged : bool, dfResid : int, iterations : int, logLik : real, n : int, nClasses : int, nullLogLik : real}` |
| val | [`predict`](../sig/GLM.md#val-predict) | `glm_fit -> {kind : string, offsetNew : real Tensor.t option, xNew : real Tensor.t} -> {se : real Tensor.t, value : real Tensor.t}` |
| val | [`profileCi`](../sig/GLM.md#val-profileci) | `{alpha : real, paramIdx : int} -> glm_fit -> real * real` |
| val | [`residuals`](../sig/GLM.md#val-residuals) | `residual_kind -> glm_fit -> real Tensor.t` |
| val | [`summary`](../sig/GLM.md#val-summary) | `glm_fit -> {aic : real, aicc : real, bic : real, converged : bool, deviance : real, dfNull : int, dfResid : int, dispersion : real, iterations : int, logLik : real, n : int, nullDeviance : real, pearsonChi2 : real, pseudoR2McFadden : real, pseudoR2Nagelkerke : real, theta : real option}` |
| val | [`tobitCoefTable`](../sig/GLM.md#val-tobitcoeftable) | `tobit_fit -> {aliased : bool, ciHi : real, ciLo : real, estimate : real, name : string, pValue : real, se : real, stat : real} vector` |
| val | [`tobitPredict`](../sig/GLM.md#val-tobitpredict) | `tobit_fit -> real Tensor.t -> {expected : real Tensor.t, latent : real Tensor.t, se : real Tensor.t}` |
| val | [`tobitSummary`](../sig/GLM.md#val-tobitsummary) | `tobit_fit -> {aic : real, bic : real, converged : bool, logLik : real, n : int, nLeftCensored : int, nRightCensored : int, nUncensored : int, sigma : real}` |

---

<sub>Generated by runedoc from lib/stats/glm.sml; do not edit.</sub>
