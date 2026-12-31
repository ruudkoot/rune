# structure HypothesisTest

[Statistical Modeling, Econometrics, Survival, Time Series &amp; Bayesian Inference](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **HypothesisTest**

|  |  |
| --- | --- |
| Signature | [`HYPOTHESIS_TEST`](../sig/HYPOTHESIS_TEST.md) |
| Status | required |
| Members | 65 |
| Tests | not listed |
| Source | [lib/stats/hypothesis\_test.sml](../../../../lib/stats/hypothesis_test.sml) |

## Synopsis

```sml
structure HypothesisTest :> HYPOTHESIS_TEST
```

Parametric, non-parametric, contingency, goodness-of-fit, post-hoc, and
multiple-testing hypothesis tests with exact p-values and confidence intervals.

## Members

What each means is on [`HYPOTHESIS_TEST`](../sig/HYPOTHESIS_TEST.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`adjust_method`](../sig/HYPOTHESIS_TEST.md#type-adjust_method) | `Bonferroni` &#124; `Holm` &#124; `Hochberg` &#124; `Hommel` &#124; `Sidak` &#124; `BenjaminiHochberg` &#124; `BenjaminiYekutieli` &#124; `StoreyQ` |
| datatype | [`alternative`](../sig/HYPOTHESIS_TEST.md#type-alternative) | `TwoSided` &#124; `Less` &#124; `Greater` |
| datatype | [`anova_ss_type`](../sig/HYPOTHESIS_TEST.md#type-anova_ss_type) | `TypeI` &#124; `TypeII` &#124; `TypeIII` |
| datatype | [`cor_method`](../sig/HYPOTHESIS_TEST.md#type-cor_method) | `Pearson` &#124; `Spearman` &#124; `KendallTauB` &#124; `KendallTauC` |
| type | [`factorial_anova_result`](../sig/HYPOTHESIS_TEST.md#type-factorial_anova_result) | `{residualDf : int, residualMs : real, residualSs : real, rows : factorial_row vector, ssType : anova_ss_type}` |
| type | [`factorial_row`](../sig/HYPOTHESIS_TEST.md#type-factorial_row) | `{df : int, fStat : real, meanSq : real, pValue : real, sumSq : real, term : string}` |
| datatype | [`levene_center`](../sig/HYPOTHESIS_TEST.md#type-levene_center) | `LeveneMean` &#124; `LeveneMedian` |
| type | [`posthoc_pair`](../sig/HYPOTHESIS_TEST.md#type-posthoc_pair) | `{ci : (real * real) option, df : real option, diff : real, group1 : int, group2 : int, pValue : real, se : real, statistic : real}` |
| datatype | [`prop_ci_method`](../sig/HYPOTHESIS_TEST.md#type-prop_ci_method) | `Wilson` &#124; `AgrestiCoull` &#124; `ClopperPearson` &#124; `Wald` |
| type | [`rm_anova_result`](../sig/HYPOTHESIS_TEST.md#type-rm_anova_result) | `{dfDen : real, dfNum : real, fStat : real, ggDfDen : real, ggDfNum : real, ggEpsilon : real, ggPValue : real, hfDfDen : real, hfDfNum : real, hfEpsilon : real, hfPValue : real, pValue : real}` |
| type | [`test_result`](../sig/HYPOTHESIS_TEST.md#type-test_result) | `{alternative : alternative, ci : (real * real) option, df : real option, estimate : real option, method : string, nullValue : real, pValue : real, statistic : real}` |
| val | [`andersonDarling`](../sig/HYPOTHESIS_TEST.md#val-andersondarling) | `real vector -> test_result` |
| val | [`anovaFactorial`](../sig/HYPOTHESIS_TEST.md#val-anovafactorial) | `{ssType : anova_ss_type} -> {factors : int vector vector, y : real vector} -> factorial_anova_result` |
| val | [`anovaOneWay`](../sig/HYPOTHESIS_TEST.md#val-anovaoneway) | `real vector vector -> test_result` |
| val | [`anovaRepeatedMeasures`](../sig/HYPOTHESIS_TEST.md#val-anovarepeatedmeasures) | `real vector vector -> rm_anova_result` |
| val | [`anovaWelch`](../sig/HYPOTHESIS_TEST.md#val-anovawelch) | `real vector vector -> test_result` |
| val | [`bartlettTest`](../sig/HYPOTHESIS_TEST.md#val-bartletttest) | `real vector vector -> test_result` |
| val | [`binomTestExact`](../sig/HYPOTHESIS_TEST.md#val-binomtestexact) | `{alternative : alternative, confLevel : real, p : real} -> int * int -> test_result` |
| val | [`chiSqCont`](../sig/HYPOTHESIS_TEST.md#val-chisqcont) | `{correct : bool, nSim : int, seed : Word64.word, simulatePValue : bool} -> int vector vector -> test_result` |
| val | [`chiSqTest`](../sig/HYPOTHESIS_TEST.md#val-chisqtest) | `{probs : real vector option} -> int vector -> test_result` |
| val | [`cochranMantelHaenszel`](../sig/HYPOTHESIS_TEST.md#val-cochranmantelhaenszel) | `{alternative : alternative, confLevel : real, correct : bool} -> ((int * int) * (int * int)) vector -> test_result` |
| val | [`cochranQTest`](../sig/HYPOTHESIS_TEST.md#val-cochranqtest) | `int vector vector -> test_result` |
| val | [`corTest`](../sig/HYPOTHESIS_TEST.md#val-cortest) | `{alternative : alternative, confLevel : real, method : cor_method} -> real vector * real vector -> test_result` |
| val | [`cramerVonMises`](../sig/HYPOTHESIS_TEST.md#val-cramervonmises) | `{cdf : real -> real} -> real vector -> test_result` |
| val | [`dagostinoPearson`](../sig/HYPOTHESIS_TEST.md#val-dagostinopearson) | `real vector -> test_result` |
| val | [`dunnTest`](../sig/HYPOTHESIS_TEST.md#val-dunntest) | `{adjust : adjust_method} -> real vector vector -> posthoc_pair vector` |
| val | [`dunnettTest`](../sig/HYPOTHESIS_TEST.md#val-dunnetttest) | `{alternative : alternative, confLevel : real, control : int} -> real vector vector -> posthoc_pair vector` |
| val | [`durbinWatsonExact`](../sig/HYPOTHESIS_TEST.md#val-durbinwatsonexact) | `{alternative : alternative, residuals : RealVector.vector, x : real Tensor.t} -> {eigenvalues : RealVector.vector, pValue : real, pValueLower : real, pValueUpper : real, statistic : real}` |
| val | [`fTestVar`](../sig/HYPOTHESIS_TEST.md#val-ftestvar) | `{alternative : alternative, confLevel : real, ratio : real} -> real vector * real vector -> test_result` |
| val | [`fisherExact2x2`](../sig/HYPOTHESIS_TEST.md#val-fisherexact2x2) | `{alternative : alternative, confLevel : real, orNull : real} -> (int * int) * (int * int) -> test_result` |
| val | [`fisherExactRxC`](../sig/HYPOTHESIS_TEST.md#val-fisherexactrxc) | `{seed : Word64.word} -> int vector vector -> test_result` |
| val | [`fisherExactRxCWithLimits`](../sig/HYPOTHESIS_TEST.md#val-fisherexactrxcwithlimits) | `{maxBytes : IntInf.int, maxChains : int, maxDraws : int, maxExactStates : int, maxFeatures : int, maxFormulaDepth : int, maxFormulaTerms : int, maxGroups : int, maxIter : int, maxJsonDepth : int, maxLag : int, maxOrder : int, maxSamples : int, maxTreeDepth : int} -> {exactOnly : bool, seed : Word64.word} -> int vector vector -> test_result` |
| val | [`flignerKilleenTest`](../sig/HYPOTHESIS_TEST.md#val-flignerkilleentest) | `real vector vector -> test_result` |
| val | [`friedmanTest`](../sig/HYPOTHESIS_TEST.md#val-friedmantest) | `real vector vector -> test_result` |
| val | [`gTest`](../sig/HYPOTHESIS_TEST.md#val-gtest) | `{williams : bool} -> int vector vector -> test_result` |
| val | [`gamesHowell`](../sig/HYPOTHESIS_TEST.md#val-gameshowell) | `{confLevel : real} -> real vector vector -> posthoc_pair vector` |
| val | [`grubbsTest`](../sig/HYPOTHESIS_TEST.md#val-grubbstest) | `{alternative : alternative} -> real vector -> {alternative : alternative, outlierIndex : int, outlierValue : real, pValue : real, statistic : real}` |
| val | [`jarqueBera`](../sig/HYPOTHESIS_TEST.md#val-jarquebera) | `real vector -> test_result` |
| val | [`kruskalWallis`](../sig/HYPOTHESIS_TEST.md#val-kruskalwallis) | `real vector vector -> test_result` |
| val | [`ksTest1Sample`](../sig/HYPOTHESIS_TEST.md#val-kstest1sample) | `{alternative : alternative, cdf : real -> real} -> real vector -> test_result` |
| val | [`ksTest2Sample`](../sig/HYPOTHESIS_TEST.md#val-kstest2sample) | `{alternative : alternative, exact : bool option} -> real vector * real vector -> test_result` |
| val | [`leveneTest`](../sig/HYPOTHESIS_TEST.md#val-levenetest) | `{center : levene_center} -> real vector vector -> test_result` |
| val | [`lilliefors`](../sig/HYPOTHESIS_TEST.md#val-lilliefors) | `real vector -> test_result` |
| val | [`mannWhitneyExactCdf`](../sig/HYPOTHESIS_TEST.md#val-mannwhitneyexactcdf) | `{n1 : int, n2 : int, u : int} -> {cdf : real, pmf : real, sf : real}` |
| val | [`mannWhitneyU`](../sig/HYPOTHESIS_TEST.md#val-mannwhitneyu) | `{alternative : alternative, confLevel : real, correct : bool, exact : bool option} -> real vector * real vector -> test_result` |
| val | [`mcnemarTest`](../sig/HYPOTHESIS_TEST.md#val-mcnemartest) | `{correct : bool} -> (int * int) * (int * int) -> test_result` |
| val | [`moodScaleTest`](../sig/HYPOTHESIS_TEST.md#val-moodscaletest) | `{alternative : alternative} -> real vector * real vector -> test_result` |
| val | [`moodsMedianTest`](../sig/HYPOTHESIS_TEST.md#val-moodsmediantest) | `real vector vector -> test_result` |
| val | [`pAdjust`](../sig/HYPOTHESIS_TEST.md#val-padjust) | `adjust_method -> real vector -> real vector` |
| val | [`propCi`](../sig/HYPOTHESIS_TEST.md#val-propci) | `prop_ci_method -> {confLevel : real} -> int * int -> real * real` |
| val | [`propTest`](../sig/HYPOTHESIS_TEST.md#val-proptest) | `{alternative : alternative, confLevel : real, correct : bool, p0 : real} -> int * int -> test_result` |
| val | [`propTestTwoSample`](../sig/HYPOTHESIS_TEST.md#val-proptesttwosample) | `{alternative : alternative, confLevel : real, correct : bool} -> (int * int) * (int * int) -> test_result` |
| val | [`runsTest`](../sig/HYPOTHESIS_TEST.md#val-runstest) | `{alternative : alternative} -> real vector -> test_result` |
| val | [`shapiroWilk`](../sig/HYPOTHESIS_TEST.md#val-shapirowilk) | `real vector -> test_result` |
| val | [`siegelTukeyTest`](../sig/HYPOTHESIS_TEST.md#val-siegeltukeytest) | `{alternative : alternative, correct : bool, exact : bool option} -> real vector * real vector -> test_result` |
| val | [`signTest`](../sig/HYPOTHESIS_TEST.md#val-signtest) | `{alternative : alternative, confLevel : real, mu : real} -> real vector -> test_result` |
| val | [`tTestOneSample`](../sig/HYPOTHESIS_TEST.md#val-ttestonesample) | `{alternative : alternative, confLevel : real, mu : real} -> real vector -> test_result` |
| val | [`tTestPaired`](../sig/HYPOTHESIS_TEST.md#val-ttestpaired) | `{alternative : alternative, confLevel : real, mu : real} -> real vector * real vector -> test_result` |
| val | [`tTestTwoSample`](../sig/HYPOTHESIS_TEST.md#val-ttesttwosample) | `{alternative : alternative, confLevel : real, equalVar : bool, mu : real} -> real vector * real vector -> test_result` |
| val | [`tukeyHsd`](../sig/HYPOTHESIS_TEST.md#val-tukeyhsd) | `{confLevel : real} -> real vector vector -> posthoc_pair vector` |
| val | [`wilcoxonSignedRank`](../sig/HYPOTHESIS_TEST.md#val-wilcoxonsignedrank) | `{alternative : alternative, confLevel : real, correct : bool, exact : bool option, mu : real} -> real vector -> test_result` |
| val | [`wilcoxonSignedRankExactCdf`](../sig/HYPOTHESIS_TEST.md#val-wilcoxonsignedrankexactcdf) | `{n : int, w : int} -> {cdf : real, pmf : real, sf : real}` |
| val | [`wilcoxonSignedRankPaired`](../sig/HYPOTHESIS_TEST.md#val-wilcoxonsignedrankpaired) | `{alternative : alternative, confLevel : real, correct : bool, exact : bool option, mu : real} -> real vector * real vector -> test_result` |
| val | [`zTestOneSample`](../sig/HYPOTHESIS_TEST.md#val-ztestonesample) | `{alternative : alternative, confLevel : real, mu : real, sigma : real} -> real vector -> test_result` |
| val | [`zTestTwoSample`](../sig/HYPOTHESIS_TEST.md#val-ztesttwosample) | `{alternative : alternative, confLevel : real, mu : real, sigmaX : real, sigmaY : real} -> real vector * real vector -> test_result` |

---

<sub>Generated by runedoc from lib/stats/hypothesis\_test.sml; do not edit.</sub>
