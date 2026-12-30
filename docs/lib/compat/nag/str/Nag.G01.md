# structure Nag.G01

[NAG Mark 31.1 Compatibility Facade](../README.md) &rsaquo; [Structures](../structures.md) &rsaquo; **Nag.G01**

|  |  |
| --- | --- |
| Signatures | none: [`NAG`](../sig/NAG.md) specifies it inside [`Nag`](../str/Nag.md) |
| Status | required |
| Members | 38 |
| Tests | not listed |
| Source | [lib/compat/nag/nag.sml](../../../../../lib/compat/nag/nag.sml) |

## Members

The types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| val | `g01aa` | `real vector -> {iqr : real, kurtosis : real, mad : real, max : real, mean : real, median : real, min : real, n : int, q25 : real, q75 : real, sd : real, skewness : real, variance : real}` |
| val | `g01am` | `real vector * real vector -> real vector` |
| val | `g01ea` | `real -> real` |
| val | `g01eb` | `real * real -> real` |
| val | `g01ec` | `real * real -> real` |
| val | `g01ed` | `real * real * real -> real` |
| val | `g01em` | `{df : real, nGroups : int, q : real} -> real` |
| val | `g01ep` | `{alternative : HypothesisTest.alternative, residuals : RealVector.vector, x : real Tensor.t} -> {eigenvalues : RealVector.vector, pValue : real, pValueLower : real, pValueUpper : real, statistic : real}` |
| val | `g01ey` | `{d : real, n : int} -> real` |
| val | `g01fa` | `real -> real` |
| val | `g01fb` | `real * real -> real` |
| val | `g01fc` | `real * real -> real` |
| val | `g01fd` | `real * real * real -> real` |
| val | `g01fm` | `{df : real, nGroups : int, p : real} -> real` |
| val | `g01ha` | `{rho : real, x : real, y : real} -> real` |
| val | `g01hb` | `{cov : real Tensor.t, limits : {maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int}, lower : RealVector.vector, mean : RealVector.vector, nSamples : int, nShifts : int, rng : Random.gen, upper : RealVector.vector} -> {evaluations : int, probability : real, rng : Random.gen, stdError : real}` |
| val | `g01hc` | `{df : real, limits : {maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int}, lower : RealVector.vector, mean : RealVector.vector, nSamples : int, nShifts : int, rng : Random.gen, scale : real Tensor.t, upper : RealVector.vector} -> {evaluations : int, probability : real, rng : Random.gen, stdError : real}` |
| val | `g01ja` | `{a2 : real, n : int option} -> real` |
| val | `g01na` | `{alternative : HypothesisTest.alternative} -> real vector -> {alternative : HypothesisTest.alternative, outlierIndex : int, outlierValue : real, pValue : real, statistic : real}` |
| val | `nag_deviates_chi_sq` | `real * real -> real` |
| val | `nag_deviates_f_dist` | `real * real * real -> real` |
| val | `nag_deviates_normal` | `real -> real` |
| val | `nag_deviates_studentized_range` | `{df : real, nGroups : int, p : real} -> real` |
| val | `nag_deviates_students_t` | `real * real -> real` |
| val | `nag_outlier_grubbs` | `{alternative : HypothesisTest.alternative} -> real vector -> {alternative : HypothesisTest.alternative, outlierIndex : int, outlierValue : real, pValue : real, statistic : real}` |
| val | `nag_prob_anderson_darling` | `{a2 : real, n : int option} -> real` |
| val | `nag_prob_bivariate_normal` | `{rho : real, x : real, y : real} -> real` |
| val | `nag_prob_chi_sq` | `real * real -> real` |
| val | `nag_prob_durbin_watson` | `{alternative : HypothesisTest.alternative, residuals : RealVector.vector, x : real Tensor.t} -> {eigenvalues : RealVector.vector, pValue : real, pValueLower : real, pValueUpper : real, statistic : real}` |
| val | `nag_prob_f_dist` | `real * real * real -> real` |
| val | `nag_prob_kolmogorov_1` | `{d : real, n : int} -> real` |
| val | `nag_prob_multi_normal` | `{cov : real Tensor.t, limits : {maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int}, lower : RealVector.vector, mean : RealVector.vector, nSamples : int, nShifts : int, rng : Random.gen, upper : RealVector.vector} -> {evaluations : int, probability : real, rng : Random.gen, stdError : real}` |
| val | `nag_prob_multi_students_t` | `{df : real, limits : {maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int}, lower : RealVector.vector, mean : RealVector.vector, nSamples : int, nShifts : int, rng : Random.gen, scale : real Tensor.t, upper : RealVector.vector} -> {evaluations : int, probability : real, rng : Random.gen, stdError : real}` |
| val | `nag_prob_normal` | `real -> real` |
| val | `nag_prob_studentized_range` | `{df : real, nGroups : int, q : real} -> real` |
| val | `nag_prob_students_t` | `real * real -> real` |
| val | `nag_quantiles` | `real vector * real vector -> real vector` |
| val | `nag_summary_stats_1var` | `real vector -> {iqr : real, kurtosis : real, mad : real, max : real, mean : real, median : real, min : real, n : int, q25 : real, q75 : real, sd : real, skewness : real, variance : real}` |

---

<sub>Generated by runedoc from lib/compat/nag/nag.sml; do not edit.</sub>
