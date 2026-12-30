# structure Nag.G04

[NAG Mark 31.1 Compatibility Facade](../README.md) &rsaquo; [Structures](../structures.md) &rsaquo; **Nag.G04**

|  |  |
| --- | --- |
| Signatures | none: [`NAG`](../sig/NAG.md) specifies it inside [`Nag`](../str/Nag.md) |
| Status | required |
| Members | 32 |
| Tests | not listed |
| Source | [lib/compat/nag/nag.sml](../../../../../lib/compat/nag/nag.sml) |

## Members

The types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| val | `g04bb` | `{col : int vector, row : int vector, treatment : int vector, y : real vector} -> {grandMean : real, residualDf : int, residualMs : real, rows : {df : int, fStat : real option, meanSq : real, pValue : real option, source : string, sumSq : real} vector, treatmentMeans : RealVector.vector}` |
| val | `g04bc` | `{block : int vector, subPlot : int vector, wholePlot : int vector, y : real vector} -> {subPlotErrorDf : int, subPlotErrorMs : real, subPlotStratum : {df : int, fStat : real option, meanSq : real, pValue : real option, source : string, sumSq : real} vector, wholePlotErrorDf : int, wholePlotErrorMs : real, wholePlotStratum : {df : int, fStat : real option, meanSq : real, pValue : real option, source : string, sumSq : real} vector}` |
| val | `g04bd` | `{block : int vector, treatment : int vector, y : real vector} -> {adjustedMeans : RealVector.vector, efficiency : real, residualDf : int, residualMs : real, rows : {df : int, fStat : real option, meanSq : real, pValue : real option, source : string, sumSq : real} vector}` |
| val | `g04ca` | `{ssType : HypothesisTest.anova_ss_type} -> {factors : int vector vector, y : real vector} -> {residualDf : int, residualMs : real, residualSs : real, rows : {df : int, fStat : real, meanSq : real, pValue : real, sumSq : real, term : string} vector, ssType : HypothesisTest.anova_ss_type}` |
| val | `g04da` | `{confLevel : real, contrast : real vector} -> real vector vector -> {df : int, estimate : real, pValue : real, scheffeCi : real * real, scheffePValue : real, se : real, tCi : real * real, tStat : real}` |
| val | `g04db` | `{confLevel : real} -> real vector vector -> {ci : (real * real) option, df : real option, diff : real, group1 : int, group2 : int, pValue : real, se : real, statistic : real} vector` |
| val | `g04dc` | `{alpha : real} -> real vector vector -> {ci : (real * real) option, criticalValue : real, diff : real, group1 : int, group2 : int, pValue : real option, se : real, significant : bool, statistic : real} vector` |
| val | `g04dd` | `{alpha : real} -> real vector vector -> {ci : (real * real) option, criticalValue : real, diff : real, group1 : int, group2 : int, pValue : real option, se : real, significant : bool, statistic : real} vector` |
| val | `g04de` | `{confLevel : real} -> real vector vector -> {ci : (real * real) option, criticalValue : real, diff : real, group1 : int, group2 : int, pValue : real option, se : real, significant : bool, statistic : real} vector` |
| val | `g04ea` | `{n : int, seed : Word64.word} -> Int64.int Tensor.t` |
| val | `g04eb` | `{n : int} -> Int64.int Tensor.t vector` |
| val | `g04ec` | `{k : int, r : int, v : int} -> {b : int, blocks : int vector vector, efficiency : real, incidence : Int64.int Tensor.t, k : int, lambda : int, r : int, v : int}` |
| val | `g04ed` | `{generators : (int * int list) list, k : int} -> {aliases : (string * string list) vector, definingRelation : string vector, design : real Tensor.t, k : int, nRuns : int, p : int, resolution : int}` |
| val | `g04ee` | `{alpha : real option, centerPoints : int, k : int} -> real Tensor.t` |
| val | `g04ef` | `{centerPoints : int, k : int} -> real Tensor.t` |
| val | `g04eg` | `{candidates : real Tensor.t, limits : {maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int}, maxIter : int, nRestarts : int, nRuns : int, rng : Random.gen} -> {dEfficiency : real, design : real Tensor.t, iterations : int, logDet : real, selectedIndices : int vector} * Random.gen` |
| val | `nag_anova_bibd` | `{block : int vector, treatment : int vector, y : real vector} -> {adjustedMeans : RealVector.vector, efficiency : real, residualDf : int, residualMs : real, rows : {df : int, fStat : real option, meanSq : real, pValue : real option, source : string, sumSq : real} vector}` |
| val | `nag_anova_confid_interval` | `{confLevel : real} -> real vector vector -> {ci : (real * real) option, df : real option, diff : real, group1 : int, group2 : int, pValue : real, se : real, statistic : real} vector` |
| val | `nag_anova_contrast` | `{confLevel : real, contrast : real vector} -> real vector vector -> {df : int, estimate : real, pValue : real, scheffeCi : real * real, scheffePValue : real, se : real, tCi : real * real, tStat : real}` |
| val | `nag_anova_duncan` | `{alpha : real} -> real vector vector -> {ci : (real * real) option, criticalValue : real, diff : real, group1 : int, group2 : int, pValue : real option, se : real, significant : bool, statistic : real} vector` |
| val | `nag_anova_factorial` | `{ssType : HypothesisTest.anova_ss_type} -> {factors : int vector vector, y : real vector} -> {residualDf : int, residualMs : real, residualSs : real, rows : {df : int, fStat : real, meanSq : real, pValue : real, sumSq : real, term : string} vector, ssType : HypothesisTest.anova_ss_type}` |
| val | `nag_anova_latin_square` | `{col : int vector, row : int vector, treatment : int vector, y : real vector} -> {grandMean : real, residualDf : int, residualMs : real, rows : {df : int, fStat : real option, meanSq : real, pValue : real option, source : string, sumSq : real} vector, treatmentMeans : RealVector.vector}` |
| val | `nag_anova_newman_keuls` | `{alpha : real} -> real vector vector -> {ci : (real * real) option, criticalValue : real, diff : real, group1 : int, group2 : int, pValue : real option, se : real, significant : bool, statistic : real} vector` |
| val | `nag_anova_scheffe` | `{confLevel : real} -> real vector vector -> {ci : (real * real) option, criticalValue : real, diff : real, group1 : int, group2 : int, pValue : real option, se : real, significant : bool, statistic : real} vector` |
| val | `nag_anova_split_plot` | `{block : int vector, subPlot : int vector, wholePlot : int vector, y : real vector} -> {subPlotErrorDf : int, subPlotErrorMs : real, subPlotStratum : {df : int, fStat : real option, meanSq : real, pValue : real option, source : string, sumSq : real} vector, wholePlotErrorDf : int, wholePlotErrorMs : real, wholePlotStratum : {df : int, fStat : real option, meanSq : real, pValue : real option, source : string, sumSq : real} vector}` |
| val | `nag_doe_bibd` | `{k : int, r : int, v : int} -> {b : int, blocks : int vector vector, efficiency : real, incidence : Int64.int Tensor.t, k : int, lambda : int, r : int, v : int}` |
| val | `nag_doe_box_behnken` | `{centerPoints : int, k : int} -> real Tensor.t` |
| val | `nag_doe_ccd` | `{alpha : real option, centerPoints : int, k : int} -> real Tensor.t` |
| val | `nag_doe_d_optimal` | `{candidates : real Tensor.t, limits : {maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int}, maxIter : int, nRestarts : int, nRuns : int, rng : Random.gen} -> {dEfficiency : real, design : real Tensor.t, iterations : int, logDet : real, selectedIndices : int vector} * Random.gen` |
| val | `nag_doe_frac_factorial` | `{generators : (int * int list) list, k : int} -> {aliases : (string * string list) vector, definingRelation : string vector, design : real Tensor.t, k : int, nRuns : int, p : int, resolution : int}` |
| val | `nag_doe_latin_square` | `{n : int, seed : Word64.word} -> Int64.int Tensor.t` |
| val | `nag_doe_mols` | `{n : int} -> Int64.int Tensor.t vector` |

---

<sub>Generated by runedoc from lib/compat/nag/nag.sml; do not edit.</sub>
