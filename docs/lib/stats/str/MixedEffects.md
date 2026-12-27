# structure MixedEffects

[Statistical Modeling, Econometrics, Survival, Time Series &amp; Bayesian Inference](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **MixedEffects**

|  |  |
| --- | --- |
| Signature | [`MIXED_EFFECTS`](../sig/MIXED_EFFECTS.md) |
| Status | required |
| Members | 38 |
| Tests | not listed |
| Source | [lib/stats/mixed\_effects.sml](../../../../lib/stats/mixed_effects.sml) |

## Synopsis

```sml
structure MixedEffects :> MIXED_EFFECTS
```

Linear and generalized linear mixed-effects models (`lmer` via sparse-Cholesky
profiled REML/ML, `glmer` via PIRLS with Laplace and Adaptive Gauss-Hermite
Quadrature) and Generalized Estimating Equations ([`fitGee`](../sig/MIXED_EFFECTS.md#val-fitgee)).

## Members

What each means is on [`MIXED_EFFECTS`](../sig/MIXED_EFFECTS.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`cov_struct`](../sig/MIXED_EFFECTS.md#type-cov_struct) | `CovUnstructured` &#124; `CovDiag` &#124; `CovCompoundSym` &#124; `CovAr1` |
| datatype | [`df_method`](../sig/MIXED_EFFECTS.md#type-df_method) | `DfAsymptotic` &#124; `DfSatterthwaite` &#124; `DfKenwardRoger` |
| type | [`fixed_effect_row`](../sig/MIXED_EFFECTS.md#type-fixed_effect_row) | `{ciHi : real, ciLo : real, df : real option, estimate : real, name : string, pValue : real, se : real, stat : real}` |
| datatype | [`gee_corr`](../sig/MIXED_EFFECTS.md#type-gee_corr) | `Indep` &#124; `Exch` &#124; `Ar1` &#124; `Unstruct` |
| type | [`gee_fit`](../sig/MIXED_EFFECTS.md#type-gee_fit) | *a type of its own* |
| type | [`glmer_fit`](../sig/MIXED_EFFECTS.md#type-glmer_fit) | *a type of its own* |
| type | [`lmer_fit`](../sig/MIXED_EFFECTS.md#type-lmer_fit) | *a type of its own* |
| type | [`random_effect_block`](../sig/MIXED_EFFECTS.md#type-random_effect_block) | `{colNames : string vector, condVar : real Tensor.t, estimates : real Tensor.t, groupLabels : Int64.int Tensor.t, termName : string}` |
| datatype | [`random_spec`](../sig/MIXED_EFFECTS.md#type-random_spec) | `RandomIntercept` &#124; `RandomSlope` &#124; `Nested` &#124; `Crossed` |
| type | [`var_comp_row`](../sig/MIXED_EFFECTS.md#type-var_comp_row) | `{colNames : string vector, corr : real Tensor.t, cov : real Tensor.t, sd : real Tensor.t, termName : string}` |
| val | [`bootstrapLrtLmer`](../sig/MIXED_EFFECTS.md#val-bootstraplrtlmer) | `{nBoot : int, seed : Word64.word} -> {altFit : lmer_fit, nullFit : lmer_fit} -> {bootStats : real Tensor.t, observedStat : real, pValue : real}` |
| val | [`fitGee`](../sig/MIXED_EFFECTS.md#val-fitgee) | `{alpha : real, corrStruct : gee_corr, family : Glm.family, featureNames : string vector option, group : Int64.int Tensor.t, link : Glm.link, maxIter : int, offset : real Tensor.t option, time : Int64.int Tensor.t option, tol : real, trials : real Tensor.t option, weights : real Tensor.t option, x : real Tensor.t, y : real Tensor.t} -> gee_fit` |
| val | [`fitGlmer`](../sig/MIXED_EFFECTS.md#val-fitglmer) | `{alpha : real, family : Glm.family, featureNames : string vector option, link : Glm.link, maxIter : int, nAgq : int, offset : real Tensor.t option, random : random_spec list, tol : real, trials : real Tensor.t option, weights : real Tensor.t option, x : real Tensor.t, y : real Tensor.t} -> glmer_fit` |
| val | [`fitLmer`](../sig/MIXED_EFFECTS.md#val-fitlmer) | `{alpha : real, featureNames : string vector option, maxIter : int, offset : real Tensor.t option, random : random_spec list, reml : bool, tol : real, weights : real Tensor.t option, x : real Tensor.t, y : real Tensor.t} -> lmer_fit` |
| val | [`fixedEffects`](../sig/MIXED_EFFECTS.md#val-fixedeffects) | `df_method -> lmer_fit -> fixed_effect_row vector` |
| val | [`geeCoefTable`](../sig/MIXED_EFFECTS.md#val-geecoeftable) | `gee_fit -> {aliased : bool, ciHi : real, ciLo : real, estimate : real, name : string, pValue : real, se : real, stat : real} vector` |
| val | [`geeNaiveCov`](../sig/MIXED_EFFECTS.md#val-geenaivecov) | `gee_fit -> real Tensor.t` |
| val | [`geeRobustCov`](../sig/MIXED_EFFECTS.md#val-geerobustcov) | `gee_fit -> real Tensor.t` |
| val | [`geeSummary`](../sig/MIXED_EFFECTS.md#val-geesummary) | `gee_fit -> {alphaCorr : real option, converged : bool, iterations : int, maxClusterSize : int, minClusterSize : int, n : int, nClusters : int, p : int, qic : real, qicu : real, scale : real}` |
| val | [`geeWorkingCorr`](../sig/MIXED_EFFECTS.md#val-geeworkingcorr) | `gee_fit -> real Tensor.t` |
| val | [`glmerFixedEffects`](../sig/MIXED_EFFECTS.md#val-glmerfixedeffects) | `glmer_fit -> fixed_effect_row vector` |
| val | [`glmerRandomEffects`](../sig/MIXED_EFFECTS.md#val-glmerrandomeffects) | `glmer_fit -> random_effect_block vector` |
| val | [`glmerSummary`](../sig/MIXED_EFFECTS.md#val-glmersummary) | `glmer_fit -> {aic : real, bic : real, converged : bool, deviance : real, dispersion : real, iterations : int, logLik : real, n : int, nAgq : int, nGroups : int vector, p : int, q : int}` |
| val | [`glmerVarianceComponents`](../sig/MIXED_EFFECTS.md#val-glmervariancecomponents) | `glmer_fit -> var_comp_row vector` |
| val | [`icc`](../sig/MIXED_EFFECTS.md#val-icc) | `lmer_fit -> {adjusted : real, unadjusted : real}` |
| val | [`lmerCovParams`](../sig/MIXED_EFFECTS.md#val-lmercovparams) | `df_method -> lmer_fit -> real Tensor.t` |
| val | [`lmerFitted`](../sig/MIXED_EFFECTS.md#val-lmerfitted) | `lmer_fit -> real Tensor.t` |
| val | [`lmerParams`](../sig/MIXED_EFFECTS.md#val-lmerparams) | `lmer_fit -> real Tensor.t` |
| val | [`lmerResiduals`](../sig/MIXED_EFFECTS.md#val-lmerresiduals) | `lmer_fit -> real Tensor.t` |
| val | [`lrtLmer`](../sig/MIXED_EFFECTS.md#val-lrtlmer) | `lmer_fit * lmer_fit -> {df : int, pValue : real, stat : real}` |
| val | [`predictGee`](../sig/MIXED_EFFECTS.md#val-predictgee) | `gee_fit -> {kind : string, offsetNew : real Tensor.t option, xNew : real Tensor.t} -> {se : real Tensor.t, value : real Tensor.t}` |
| val | [`predictGlmer`](../sig/MIXED_EFFECTS.md#val-predictglmer) | `glmer_fit -> {allowNewLevels : bool, kind : string, offsetNew : real Tensor.t option, randomNew : random_spec list option, xNew : real Tensor.t} -> {fixedOnly : real Tensor.t, seFixed : real Tensor.t, value : real Tensor.t}` |
| val | [`predictLmer`](../sig/MIXED_EFFECTS.md#val-predictlmer) | `lmer_fit -> {allowNewLevels : bool, offsetNew : real Tensor.t option, randomNew : random_spec list option, xNew : real Tensor.t} -> {fixedOnly : real Tensor.t, mean : real Tensor.t, seFixed : real Tensor.t}` |
| val | [`qic`](../sig/MIXED_EFFECTS.md#val-qic) | `gee_fit -> {qic : real, qicu : real, quasiLik : real, traceTerm : real}` |
| val | [`randomEffects`](../sig/MIXED_EFFECTS.md#val-randomeffects) | `lmer_fit -> random_effect_block vector` |
| val | [`remlGradientNorm`](../sig/MIXED_EFFECTS.md#val-remlgradientnorm) | `lmer_fit -> real` |
| val | [`summaryLmer`](../sig/MIXED_EFFECTS.md#val-summarylmer) | `lmer_fit -> {aic : real, bic : real, converged : bool, deviance : real, iterations : int, logLik : real, n : int, nGroups : int vector, p : int, q : int, reml : bool, remlGradientNorm : real, sigma : real}` |
| val | [`varianceComponents`](../sig/MIXED_EFFECTS.md#val-variancecomponents) | `lmer_fit -> var_comp_row vector` |

---

<sub>Generated by runedoc from lib/stats/mixed\_effects.sml; do not edit.</sub>
