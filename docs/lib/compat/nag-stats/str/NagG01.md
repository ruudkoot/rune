# structure NagG01

[NAG Compatibility: Statistics, Probability &amp; Time Series (G01-G22)](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **NagG01**

|  |  |
| --- | --- |
| Signature | [`NAG_G01`](../sig/NAG_G01.md) |
| Status | required |
| Members | 38 |
| Tests | not listed |
| Source | [lib/compat/nag/stats/nag\_g01.sml](../../../../../lib/compat/nag/stats/nag_g01.sml) |

## Synopsis

```sml
structure NagG01 :> NAG_G01
```

NAG Mark 31.1 Chapter G01 compatibility facade.

## Members

What each means is on [`NAG_G01`](../sig/NAG_G01.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| val | [`g01aa`](../sig/NAG_G01.md#val-g01aa) | `real vector -> {iqr : real, kurtosis : real, mad : real, max : real, mean : real, median : real, min : real, n : int, q25 : real, q75 : real, sd : real, skewness : real, variance : real}` |
| val | [`g01am`](../sig/NAG_G01.md#val-g01am) | `real vector * real vector -> real vector` |
| val | [`g01ea`](../sig/NAG_G01.md#val-g01ea) | `real -> real` |
| val | [`g01eb`](../sig/NAG_G01.md#val-g01eb) | `real * real -> real` |
| val | [`g01ec`](../sig/NAG_G01.md#val-g01ec) | `real * real -> real` |
| val | [`g01ed`](../sig/NAG_G01.md#val-g01ed) | `real * real * real -> real` |
| val | [`g01em`](../sig/NAG_G01.md#val-g01em) | `{df : real, nGroups : int, q : real} -> real` |
| val | [`g01ep`](../sig/NAG_G01.md#val-g01ep) | `{alternative : HypothesisTest.alternative, residuals : RealVector.vector, x : real Tensor.t} -> {eigenvalues : RealVector.vector, pValue : real, pValueLower : real, pValueUpper : real, statistic : real}` |
| val | [`g01ey`](../sig/NAG_G01.md#val-g01ey) | `{d : real, n : int} -> real` |
| val | [`g01fa`](../sig/NAG_G01.md#val-g01fa) | `real -> real` |
| val | [`g01fb`](../sig/NAG_G01.md#val-g01fb) | `real * real -> real` |
| val | [`g01fc`](../sig/NAG_G01.md#val-g01fc) | `real * real -> real` |
| val | [`g01fd`](../sig/NAG_G01.md#val-g01fd) | `real * real * real -> real` |
| val | [`g01fm`](../sig/NAG_G01.md#val-g01fm) | `{df : real, nGroups : int, p : real} -> real` |
| val | [`g01ha`](../sig/NAG_G01.md#val-g01ha) | `{rho : real, x : real, y : real} -> real` |
| val | [`g01hb`](../sig/NAG_G01.md#val-g01hb) | `{cov : real Tensor.t, limits : {maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int}, lower : RealVector.vector, mean : RealVector.vector, nSamples : int, nShifts : int, rng : Random.gen, upper : RealVector.vector} -> {evaluations : int, probability : real, rng : Random.gen, stdError : real}` |
| val | [`g01hc`](../sig/NAG_G01.md#val-g01hc) | `{df : real, limits : {maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int}, lower : RealVector.vector, mean : RealVector.vector, nSamples : int, nShifts : int, rng : Random.gen, scale : real Tensor.t, upper : RealVector.vector} -> {evaluations : int, probability : real, rng : Random.gen, stdError : real}` |
| val | [`g01ja`](../sig/NAG_G01.md#val-g01ja) | `{a2 : real, n : int option} -> real` |
| val | [`g01na`](../sig/NAG_G01.md#val-g01na) | `{alternative : HypothesisTest.alternative} -> real vector -> {alternative : HypothesisTest.alternative, outlierIndex : int, outlierValue : real, pValue : real, statistic : real}` |
| val | [`nag_deviates_chi_sq`](../sig/NAG_G01.md#val-nag_deviates_chi_sq) | `real * real -> real` |
| val | [`nag_deviates_f_dist`](../sig/NAG_G01.md#val-nag_deviates_f_dist) | `real * real * real -> real` |
| val | [`nag_deviates_normal`](../sig/NAG_G01.md#val-nag_deviates_normal) | `real -> real` |
| val | [`nag_deviates_studentized_range`](../sig/NAG_G01.md#val-nag_deviates_studentized_range) | `{df : real, nGroups : int, p : real} -> real` |
| val | [`nag_deviates_students_t`](../sig/NAG_G01.md#val-nag_deviates_students_t) | `real * real -> real` |
| val | [`nag_outlier_grubbs`](../sig/NAG_G01.md#val-nag_outlier_grubbs) | `{alternative : HypothesisTest.alternative} -> real vector -> {alternative : HypothesisTest.alternative, outlierIndex : int, outlierValue : real, pValue : real, statistic : real}` |
| val | [`nag_prob_anderson_darling`](../sig/NAG_G01.md#val-nag_prob_anderson_darling) | `{a2 : real, n : int option} -> real` |
| val | [`nag_prob_bivariate_normal`](../sig/NAG_G01.md#val-nag_prob_bivariate_normal) | `{rho : real, x : real, y : real} -> real` |
| val | [`nag_prob_chi_sq`](../sig/NAG_G01.md#val-nag_prob_chi_sq) | `real * real -> real` |
| val | [`nag_prob_durbin_watson`](../sig/NAG_G01.md#val-nag_prob_durbin_watson) | `{alternative : HypothesisTest.alternative, residuals : RealVector.vector, x : real Tensor.t} -> {eigenvalues : RealVector.vector, pValue : real, pValueLower : real, pValueUpper : real, statistic : real}` |
| val | [`nag_prob_f_dist`](../sig/NAG_G01.md#val-nag_prob_f_dist) | `real * real * real -> real` |
| val | [`nag_prob_kolmogorov_1`](../sig/NAG_G01.md#val-nag_prob_kolmogorov_1) | `{d : real, n : int} -> real` |
| val | [`nag_prob_multi_normal`](../sig/NAG_G01.md#val-nag_prob_multi_normal) | `{cov : real Tensor.t, limits : {maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int}, lower : RealVector.vector, mean : RealVector.vector, nSamples : int, nShifts : int, rng : Random.gen, upper : RealVector.vector} -> {evaluations : int, probability : real, rng : Random.gen, stdError : real}` |
| val | [`nag_prob_multi_students_t`](../sig/NAG_G01.md#val-nag_prob_multi_students_t) | `{df : real, limits : {maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int}, lower : RealVector.vector, mean : RealVector.vector, nSamples : int, nShifts : int, rng : Random.gen, scale : real Tensor.t, upper : RealVector.vector} -> {evaluations : int, probability : real, rng : Random.gen, stdError : real}` |
| val | [`nag_prob_normal`](../sig/NAG_G01.md#val-nag_prob_normal) | `real -> real` |
| val | [`nag_prob_studentized_range`](../sig/NAG_G01.md#val-nag_prob_studentized_range) | `{df : real, nGroups : int, q : real} -> real` |
| val | [`nag_prob_students_t`](../sig/NAG_G01.md#val-nag_prob_students_t) | `real * real -> real` |
| val | [`nag_quantiles`](../sig/NAG_G01.md#val-nag_quantiles) | `real vector * real vector -> real vector` |
| val | [`nag_summary_stats_1var`](../sig/NAG_G01.md#val-nag_summary_stats_1var) | `real vector -> {iqr : real, kurtosis : real, mad : real, max : real, mean : real, median : real, min : real, n : int, q25 : real, q75 : real, sd : real, skewness : real, variance : real}` |

---

<sub>Generated by runedoc from lib/compat/nag/stats/nag\_g01.sml; do not edit.</sub>
