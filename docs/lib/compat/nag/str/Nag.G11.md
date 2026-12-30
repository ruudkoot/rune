# structure Nag.G11

[NAG Mark 31.1 Compatibility Facade](../README.md) &rsaquo; [Structures](../structures.md) &rsaquo; **Nag.G11**

|  |  |
| --- | --- |
| Signatures | none: [`NAG`](../sig/NAG.md) specifies it inside [`Nag`](../str/Nag.md) |
| Status | required |
| Members | 12 |
| Tests | not listed |
| Source | [lib/compat/nag/nag.sml](../../../../../lib/compat/nag/nag.sml) |

## Members

The types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| val | `g11aa` | `{correct : bool, nSim : int, seed : Word64.word, simulatePValue : bool} -> int vector vector -> {alternative : HypothesisTest.alternative, ci : (real * real) option, df : real option, estimate : real option, method : string, nullValue : real, pValue : real, statistic : real}` |
| val | `g11ab` | `{limits : {maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int}, maxIter : int, tol : real, x : real Tensor.t, y : Int64.int Tensor.t} -> {aic : real, bic : real, coef : real Tensor.t, converged : bool, deviance : real, fittedProbs : real Tensor.t, iterations : int, logLik : real, nullLogLik : real, pValues : real Tensor.t, se : real Tensor.t, zStats : real Tensor.t}` |
| val | `g11ac` | `{limits : {maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int}, maxIter : int, tol : real, x : real Tensor.t, y : Int64.int Tensor.t} -> {aic : real, bic : real, converged : bool, fittedProbs : real Tensor.t, iterations : int, logLik : real, nClasses : int, slopeSe : real Tensor.t, slopes : real Tensor.t, thresholdSe : real Tensor.t, thresholds : real Tensor.t}` |
| val | `g11ba` | `{dims : int vector, observations : Int64.int Tensor.t} -> Contingency.table` |
| val | `g11bb` | `Contingency.table -> int list -> Contingency.table` |
| val | `g11ca` | `{limits : {maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int}, margins : int list list, maxIter : int, table : Contingency.table, tol : real} -> {converged : bool, df : int, fitted : Contingency.table, iterations : int, lrt : real, lrtPValue : real, maxMarginDiff : real, pearson : real, pearsonPValue : real}` |
| val | `nag_contab_chi_sq` | `{correct : bool, nSim : int, seed : Word64.word, simulatePValue : bool} -> int vector vector -> {alternative : HypothesisTest.alternative, ci : (real * real) option, df : real option, estimate : real option, method : string, nullValue : real, pValue : real, statistic : real}` |
| val | `nag_contab_crosstab` | `{dims : int vector, observations : Int64.int Tensor.t} -> Contingency.table` |
| val | `nag_contab_loglin_ipf` | `{limits : {maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int}, margins : int list list, maxIter : int, table : Contingency.table, tol : real} -> {converged : bool, df : int, fitted : Contingency.table, iterations : int, lrt : real, lrtPValue : real, maxMarginDiff : real, pearson : real, pearsonPValue : real}` |
| val | `nag_contab_marginal` | `Contingency.table -> int list -> Contingency.table` |
| val | `nag_contab_ordered_probit` | `{limits : {maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int}, maxIter : int, tol : real, x : real Tensor.t, y : Int64.int Tensor.t} -> {aic : real, bic : real, converged : bool, fittedProbs : real Tensor.t, iterations : int, logLik : real, nClasses : int, slopeSe : real Tensor.t, slopes : real Tensor.t, thresholdSe : real Tensor.t, thresholds : real Tensor.t}` |
| val | `nag_contab_probit` | `{limits : {maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int}, maxIter : int, tol : real, x : real Tensor.t, y : Int64.int Tensor.t} -> {aic : real, bic : real, coef : real Tensor.t, converged : bool, deviance : real, fittedProbs : real Tensor.t, iterations : int, logLik : real, nullLogLik : real, pValues : real Tensor.t, se : real Tensor.t, zStats : real Tensor.t}` |

---

<sub>Generated by runedoc from lib/compat/nag/nag.sml; do not edit.</sub>
