# signature HYPOTHESIS_TEST

[Statistical Modeling, Econometrics, Survival, Time Series &amp; Bayesian Inference](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **HYPOTHESIS_TEST**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 65 of 65 entries documented |
| Tests | not listed |
| Source | [lib/stats/hypothesis\_test\_sig.sml](../../../../lib/stats/hypothesis_test_sig.sml) |

## Synopsis

```sml
signature HYPOTHESIS_TEST
structure HypothesisTest :> HYPOTHESIS_TEST
```

| Implementation |  | Source |
| --- | --- | --- |
| [`HypothesisTest`](../str/HypothesisTest.md) | Parametric, non-parametric, contingency, goodness-of-fit, post-hoc, and multiple-testing hypothesis tests with exact p-values and confidence intervals. | [lib/stats/hypothesis\_test.sml](../../../../lib/stats/hypothesis_test.sml) |

Parametric, non-parametric, contingency, goodness-of-fit, post-hoc, and
multiple-testing hypothesis tests with exact p-values and confidence intervals.

## Contents

[Parametric Location, Scale &amp; ANOVA Tests](#parametric-location-scale--anova-tests) &middot;
[Contingency Tables &amp; Goodness-of-Fit](#contingency-tables--goodness-of-fit) &middot;
[Non-Parametric &amp; Multiple Testing](#non-parametric--multiple-testing) &middot;
[Outliers, Exact Durbin-Watson &amp; Additional Non-Parametric Tests (\`G01\`, \`G08\`)](#outliers-exact-durbin-watson--additional-non-parametric-tests-g01-g08)

## Interface

<pre>
signature HYPOTHESIS_TEST =
sig
  datatype <a href="#type-alternative">alternative</a> =
      <a href="#con-twosided">TwoSided</a>
    | <a href="#con-less">Less</a>
    | <a href="#con-greater">Greater</a>
  datatype <a href="#type-anova_ss_type">anova_ss_type</a> =
      <a href="#con-typei">TypeI</a>
    | <a href="#con-typeii">TypeII</a>
    | <a href="#con-typeiii">TypeIII</a>
  datatype <a href="#type-levene_center">levene_center</a> =
      <a href="#con-levenemean">LeveneMean</a>
    | <a href="#con-levenemedian">LeveneMedian</a>
  datatype <a href="#type-prop_ci_method">prop_ci_method</a> =
      <a href="#con-wilson">Wilson</a>
    | <a href="#con-agresticoull">AgrestiCoull</a>
    | <a href="#con-clopperpearson">ClopperPearson</a>
    | <a href="#con-wald">Wald</a>
  datatype <a href="#type-cor_method">cor_method</a> =
      <a href="#con-pearson">Pearson</a>
    | <a href="#con-spearman">Spearman</a>
    | <a href="#con-kendalltaub">KendallTauB</a>
    | <a href="#con-kendalltauc">KendallTauC</a>
  datatype <a href="#type-adjust_method">adjust_method</a> =
      <a href="#con-bonferroni">Bonferroni</a>
    | <a href="#con-holm">Holm</a>
    | <a href="#con-hochberg">Hochberg</a>
    | <a href="#con-hommel">Hommel</a>
    | <a href="#con-sidak">Sidak</a>
    | <a href="#con-benjaminihochberg">BenjaminiHochberg</a>
    | <a href="#con-benjaminiyekutieli">BenjaminiYekutieli</a>
    | <a href="#con-storeyq">StoreyQ</a>
  type <a href="#type-test_result">test_result</a> = {
    <a href="#fld-test_result.method">method</a> : string,
    <a href="#fld-test_result.statistic">statistic</a> : real,
    <a href="#fld-test_result.df">df</a> : real option,
    <a href="#fld-test_result.pvalue">pValue</a> : real,
    <a href="#fld-test_result.ci">ci</a> : (real * real) option,
    <a href="#fld-test_result.estimate">estimate</a> : real option,
    <a href="#fld-test_result.nullvalue">nullValue</a> : real,
    <a href="#fld-test_result.alternative">alternative</a> : alternative
  }
  type <a href="#type-factorial_row">factorial_row</a> = {
    <a href="#fld-factorial_row.term">term</a> : string,
    <a href="#fld-factorial_row.df">df</a> : int,
    <a href="#fld-factorial_row.sumsq">sumSq</a> : real,
    <a href="#fld-factorial_row.meansq">meanSq</a> : real,
    <a href="#fld-factorial_row.fstat">fStat</a> : real,
    <a href="#fld-factorial_row.pvalue">pValue</a> : real
  }
  type <a href="#type-factorial_anova_result">factorial_anova_result</a> = {
    <a href="#fld-factorial_anova_result.rows">rows</a> : factorial_row vector,
    <a href="#fld-factorial_anova_result.residualdf">residualDf</a> : int,
    <a href="#fld-factorial_anova_result.residualss">residualSs</a> : real,
    <a href="#fld-factorial_anova_result.residualms">residualMs</a> : real,
    <a href="#fld-factorial_anova_result.sstype">ssType</a> : anova_ss_type
  }
  type <a href="#type-rm_anova_result">rm_anova_result</a> = {
    <a href="#fld-rm_anova_result.fstat">fStat</a> : real,
    <a href="#fld-rm_anova_result.dfnum">dfNum</a> : real,
    <a href="#fld-rm_anova_result.dfden">dfDen</a> : real,
    <a href="#fld-rm_anova_result.pvalue">pValue</a> : real,
    <a href="#fld-rm_anova_result.ggepsilon">ggEpsilon</a> : real,
    <a href="#fld-rm_anova_result.ggdfnum">ggDfNum</a> : real,
    <a href="#fld-rm_anova_result.ggdfden">ggDfDen</a> : real,
    <a href="#fld-rm_anova_result.ggpvalue">ggPValue</a> : real,
    <a href="#fld-rm_anova_result.hfepsilon">hfEpsilon</a> : real,
    <a href="#fld-rm_anova_result.hfdfnum">hfDfNum</a> : real,
    <a href="#fld-rm_anova_result.hfdfden">hfDfDen</a> : real,
    <a href="#fld-rm_anova_result.hfpvalue">hfPValue</a> : real
  }
  type <a href="#type-posthoc_pair">posthoc_pair</a> = {
    <a href="#fld-posthoc_pair.group1">group1</a> : int,
    <a href="#fld-posthoc_pair.group2">group2</a> : int,
    <a href="#fld-posthoc_pair.diff">diff</a> : real,
    <a href="#fld-posthoc_pair.se">se</a> : real,
    <a href="#fld-posthoc_pair.statistic">statistic</a> : real,
    <a href="#fld-posthoc_pair.df">df</a> : real option,
    <a href="#fld-posthoc_pair.ci">ci</a> : (real * real) option,
    <a href="#fld-posthoc_pair.pvalue">pValue</a> : real
  }
  val <a href="#val-ttestonesample">tTestOneSample</a> : {<a href="#fld-ttestonesample.mu">mu</a> : real, <a href="#fld-ttestonesample.conflevel">confLevel</a> : real, <a href="#fld-ttestonesample.alternative">alternative</a> : alternative} -&gt; real vector -&gt; test_result
  val <a href="#val-ttesttwosample">tTestTwoSample</a> : {<a href="#fld-ttesttwosample.mu">mu</a> : real, <a href="#fld-ttesttwosample.equalvar">equalVar</a> : bool, <a href="#fld-ttesttwosample.conflevel">confLevel</a> : real, <a href="#fld-ttesttwosample.alternative">alternative</a> : alternative} -&gt; real vector * real vector -&gt; test_result
  val <a href="#val-ttestpaired">tTestPaired</a> : {<a href="#fld-ttestpaired.mu">mu</a> : real, <a href="#fld-ttestpaired.conflevel">confLevel</a> : real, <a href="#fld-ttestpaired.alternative">alternative</a> : alternative} -&gt; real vector * real vector -&gt; test_result
  val <a href="#val-ztestonesample">zTestOneSample</a> : {<a href="#fld-ztestonesample.mu">mu</a> : real, <a href="#fld-ztestonesample.sigma">sigma</a> : real, <a href="#fld-ztestonesample.conflevel">confLevel</a> : real, <a href="#fld-ztestonesample.alternative">alternative</a> : alternative} -&gt; real vector -&gt; test_result
  val <a href="#val-ztesttwosample">zTestTwoSample</a> : {<a href="#fld-ztesttwosample.mu">mu</a> : real, <a href="#fld-ztesttwosample.sigmax">sigmaX</a> : real, <a href="#fld-ztesttwosample.sigmay">sigmaY</a> : real, <a href="#fld-ztesttwosample.conflevel">confLevel</a> : real, <a href="#fld-ztesttwosample.alternative">alternative</a> : alternative} -&gt; real vector * real vector -&gt; test_result
  val <a href="#val-anovaoneway">anovaOneWay</a> : real vector vector -&gt; test_result
  val <a href="#val-anovawelch">anovaWelch</a> : real vector vector -&gt; test_result
  val <a href="#val-anovafactorial">anovaFactorial</a> : {<a href="#fld-anovafactorial.sstype">ssType</a> : anova_ss_type} -&gt; {y : real vector, factors : int vector vector} -&gt; factorial_anova_result
  val <a href="#val-anovarepeatedmeasures">anovaRepeatedMeasures</a> : real vector vector -&gt; rm_anova_result
  val <a href="#val-tukeyhsd">tukeyHsd</a> : {<a href="#fld-tukeyhsd.conflevel">confLevel</a> : real} -&gt; real vector vector -&gt; posthoc_pair vector
  val <a href="#val-dunnetttest">dunnettTest</a> : {<a href="#fld-dunnetttest.control">control</a> : int, <a href="#fld-dunnetttest.conflevel">confLevel</a> : real, <a href="#fld-dunnetttest.alternative">alternative</a> : alternative} -&gt; real vector vector -&gt; posthoc_pair vector
  val <a href="#val-gameshowell">gamesHowell</a> : {<a href="#fld-gameshowell.conflevel">confLevel</a> : real} -&gt; real vector vector -&gt; posthoc_pair vector
  val <a href="#val-ftestvar">fTestVar</a> : {<a href="#fld-ftestvar.ratio">ratio</a> : real, <a href="#fld-ftestvar.conflevel">confLevel</a> : real, <a href="#fld-ftestvar.alternative">alternative</a> : alternative} -&gt; real vector * real vector -&gt; test_result
  val <a href="#val-levenetest">leveneTest</a> : {<a href="#fld-levenetest.center">center</a> : levene_center} -&gt; real vector vector -&gt; test_result
  val <a href="#val-bartletttest">bartlettTest</a> : real vector vector -&gt; test_result
  val <a href="#val-flignerkilleentest">flignerKilleenTest</a> : real vector vector -&gt; test_result
  val <a href="#val-proptest">propTest</a> : {<a href="#fld-proptest.p0">p0</a> : real, <a href="#fld-proptest.conflevel">confLevel</a> : real, <a href="#fld-proptest.alternative">alternative</a> : alternative, <a href="#fld-proptest.correct">correct</a> : bool} -&gt; int * int -&gt; test_result
  val <a href="#val-proptesttwosample">propTestTwoSample</a> : {<a href="#fld-proptesttwosample.conflevel">confLevel</a> : real, <a href="#fld-proptesttwosample.alternative">alternative</a> : alternative, <a href="#fld-proptesttwosample.correct">correct</a> : bool} -&gt; (int * int) * (int * int) -&gt; test_result
  val <a href="#val-binomtestexact">binomTestExact</a> : {<a href="#fld-binomtestexact.p">p</a> : real, <a href="#fld-binomtestexact.conflevel">confLevel</a> : real, <a href="#fld-binomtestexact.alternative">alternative</a> : alternative} -&gt; int * int -&gt; test_result
  val <a href="#val-propci">propCi</a> : prop_ci_method -&gt; {<a href="#fld-propci.conflevel">confLevel</a> : real} -&gt; int * int -&gt; real * real
  val <a href="#val-cortest">corTest</a> : {<a href="#fld-cortest.method">method</a> : cor_method, <a href="#fld-cortest.conflevel">confLevel</a> : real, <a href="#fld-cortest.alternative">alternative</a> : alternative} -&gt; real vector * real vector -&gt; test_result
  val <a href="#val-chisqtest">chiSqTest</a> : {<a href="#fld-chisqtest.probs">probs</a> : real vector option} -&gt; int vector -&gt; test_result
  val <a href="#val-chisqcont">chiSqCont</a> : {<a href="#fld-chisqcont.correct">correct</a> : bool, <a href="#fld-chisqcont.simulatepvalue">simulatePValue</a> : bool, <a href="#fld-chisqcont.nsim">nSim</a> : int, <a href="#fld-chisqcont.seed">seed</a> : Word64.word} -&gt; int vector vector -&gt; test_result
  val <a href="#val-gtest">gTest</a> : {<a href="#fld-gtest.williams">williams</a> : bool} -&gt; int vector vector -&gt; test_result
  val <a href="#val-fisherexact2x2">fisherExact2x2</a> : {<a href="#fld-fisherexact2x2.ornull">orNull</a> : real, <a href="#fld-fisherexact2x2.conflevel">confLevel</a> : real, <a href="#fld-fisherexact2x2.alternative">alternative</a> : alternative} -&gt; (int * int) * (int * int) -&gt; test_result
  val <a href="#val-fisherexactrxc">fisherExactRxC</a> : {<a href="#fld-fisherexactrxc.seed">seed</a> : Word64.word} -&gt; int vector vector -&gt; test_result
  val <a href="#val-fisherexactrxcwithlimits">fisherExactRxCWithLimits</a> : StatsLimits.t -&gt; {<a href="#fld-fisherexactrxcwithlimits.exactonly">exactOnly</a> : bool, <a href="#fld-fisherexactrxcwithlimits.seed">seed</a> : Word64.word} -&gt; int vector vector -&gt; test_result
  val <a href="#val-mcnemartest">mcnemarTest</a> : {<a href="#fld-mcnemartest.correct">correct</a> : bool} -&gt; (int * int) * (int * int) -&gt; test_result
  val <a href="#val-cochranmantelhaenszel">cochranMantelHaenszel</a> : {<a href="#fld-cochranmantelhaenszel.correct">correct</a> : bool, <a href="#fld-cochranmantelhaenszel.conflevel">confLevel</a> : real, <a href="#fld-cochranmantelhaenszel.alternative">alternative</a> : alternative} -&gt; ((int * int) * (int * int)) vector -&gt; test_result
  val <a href="#val-shapirowilk">shapiroWilk</a> : real vector -&gt; test_result
  val <a href="#val-andersondarling">andersonDarling</a> : real vector -&gt; test_result
  val <a href="#val-jarquebera">jarqueBera</a> : real vector -&gt; test_result
  val <a href="#val-dagostinopearson">dagostinoPearson</a> : real vector -&gt; test_result
  val <a href="#val-lilliefors">lilliefors</a> : real vector -&gt; test_result
  val <a href="#val-kstest1sample">ksTest1Sample</a> : {<a href="#fld-kstest1sample.cdf">cdf</a> : real -&gt; real, <a href="#fld-kstest1sample.alternative">alternative</a> : alternative} -&gt; real vector -&gt; test_result
  val <a href="#val-kstest2sample">ksTest2Sample</a> : {<a href="#fld-kstest2sample.alternative">alternative</a> : alternative, <a href="#fld-kstest2sample.exact">exact</a> : bool option} -&gt; real vector * real vector -&gt; test_result
  val <a href="#val-cramervonmises">cramerVonMises</a> : {<a href="#fld-cramervonmises.cdf">cdf</a> : real -&gt; real} -&gt; real vector -&gt; test_result
  val <a href="#val-mannwhitneyu">mannWhitneyU</a> : {<a href="#fld-mannwhitneyu.conflevel">confLevel</a> : real, <a href="#fld-mannwhitneyu.alternative">alternative</a> : alternative, <a href="#fld-mannwhitneyu.exact">exact</a> : bool option, <a href="#fld-mannwhitneyu.correct">correct</a> : bool} -&gt; real vector * real vector -&gt; test_result
  val <a href="#val-wilcoxonsignedrank">wilcoxonSignedRank</a> : {<a href="#fld-wilcoxonsignedrank.mu">mu</a> : real, <a href="#fld-wilcoxonsignedrank.conflevel">confLevel</a> : real, <a href="#fld-wilcoxonsignedrank.alternative">alternative</a> : alternative, <a href="#fld-wilcoxonsignedrank.exact">exact</a> : bool option, <a href="#fld-wilcoxonsignedrank.correct">correct</a> : bool} -&gt; real vector -&gt; test_result
  val <a href="#val-wilcoxonsignedrankpaired">wilcoxonSignedRankPaired</a> : {<a href="#fld-wilcoxonsignedrankpaired.mu">mu</a> : real, <a href="#fld-wilcoxonsignedrankpaired.conflevel">confLevel</a> : real, <a href="#fld-wilcoxonsignedrankpaired.alternative">alternative</a> : alternative, <a href="#fld-wilcoxonsignedrankpaired.exact">exact</a> : bool option, <a href="#fld-wilcoxonsignedrankpaired.correct">correct</a> : bool} -&gt; real vector * real vector -&gt; test_result
  val <a href="#val-kruskalwallis">kruskalWallis</a> : real vector vector -&gt; test_result
  val <a href="#val-dunntest">dunnTest</a> : {<a href="#fld-dunntest.adjust">adjust</a> : adjust_method} -&gt; real vector vector -&gt; posthoc_pair vector
  val <a href="#val-friedmantest">friedmanTest</a> : real vector vector -&gt; test_result
  val <a href="#val-signtest">signTest</a> : {<a href="#fld-signtest.mu">mu</a> : real, <a href="#fld-signtest.conflevel">confLevel</a> : real, <a href="#fld-signtest.alternative">alternative</a> : alternative} -&gt; real vector -&gt; test_result
  val <a href="#val-runstest">runsTest</a> : {<a href="#fld-runstest.alternative">alternative</a> : alternative} -&gt; real vector -&gt; test_result
  val <a href="#val-moodsmediantest">moodsMedianTest</a> : real vector vector -&gt; test_result
  val <a href="#val-padjust">pAdjust</a> : adjust_method -&gt; real vector -&gt; real vector
  val <a href="#val-grubbstest">grubbsTest</a> : {<a href="#fld-grubbstest.alternative">alternative</a> : alternative} -&gt; real vector -&gt; {
    statistic : real,
    pValue : real,
    outlierIndex : int,
    outlierValue : real,
    alternative : alternative
  }
  val <a href="#val-durbinwatsonexact">durbinWatsonExact</a> : {
    <a href="#fld-durbinwatsonexact.x">x</a> : Tensor.f64,
    <a href="#fld-durbinwatsonexact.residuals">residuals</a> : RealVector.vector,
    <a href="#fld-durbinwatsonexact.alternative">alternative</a> : alternative
  } -&gt; {
    statistic : real,
    pValue : real,
    pValueLower : real,
    pValueUpper : real,
    eigenvalues : RealVector.vector
  }
  val <a href="#val-moodscaletest">moodScaleTest</a> : {<a href="#fld-moodscaletest.alternative">alternative</a> : alternative} -&gt; real vector * real vector -&gt; test_result
  val <a href="#val-siegeltukeytest">siegelTukeyTest</a> : {<a href="#fld-siegeltukeytest.alternative">alternative</a> : alternative, <a href="#fld-siegeltukeytest.exact">exact</a> : bool option, <a href="#fld-siegeltukeytest.correct">correct</a> : bool} -&gt; real vector * real vector -&gt; test_result
  val <a href="#val-cochranqtest">cochranQTest</a> : int vector vector -&gt; test_result
  val <a href="#val-mannwhitneyexactcdf">mannWhitneyExactCdf</a> : {<a href="#fld-mannwhitneyexactcdf.n1">n1</a> : int, <a href="#fld-mannwhitneyexactcdf.n2">n2</a> : int, <a href="#fld-mannwhitneyexactcdf.u">u</a> : int} -&gt; {cdf : real, sf : real, pmf : real}
  val <a href="#val-wilcoxonsignedrankexactcdf">wilcoxonSignedRankExactCdf</a> : {<a href="#fld-wilcoxonsignedrankexactcdf.n">n</a> : int, <a href="#fld-wilcoxonsignedrankexactcdf.w">w</a> : int} -&gt; {cdf : real, sf : real, pmf : real}
end
</pre>

### <a name="type-alternative"></a>`alternative`

```sml
datatype alternative =
    TwoSided
  | Less
  | Greater
```

Alternative hypothesis direction for one- and two-sided tests.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-twosided"></a>`TwoSided` |  | Two-sided alternative hypothesis (`theta <> theta0`). |
| <a name="con-less"></a>`Less` |  | Lower-tail one-sided alternative (`theta < theta0`). |
| <a name="con-greater"></a>`Greater` |  | Upper-tail one-sided alternative (`theta > theta0`). |

### <a name="type-anova_ss_type"></a>`anova_ss_type`

```sml
datatype anova_ss_type =
    TypeI
  | TypeII
  | TypeIII
```

Sum-of-squares decomposition rule for factorial ANOVA.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-typei"></a>`TypeI` |  | Sequential (hierarchical) sums of squares. |
| <a name="con-typeii"></a>`TypeII` |  | Marginality-respecting partial sums of squares. |
| <a name="con-typeiii"></a>`TypeIII` |  | Orthogonal sum-to-zero partial sums of squares. |

### <a name="type-levene_center"></a>`levene_center`

```sml
datatype levene_center =
    LeveneMean
  | LeveneMedian
```

Centering statistic for Levene homogeneity-of-variance tests.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-levenemean"></a>`LeveneMean` |  | Classic Levene test centered at group sample means. |
| <a name="con-levenemedian"></a>`LeveneMedian` |  | Brown-Forsythe test centered at group sample medians. |

### <a name="type-prop_ci_method"></a>`prop_ci_method`

```sml
datatype prop_ci_method =
    Wilson
  | AgrestiCoull
  | ClopperPearson
  | Wald
```

Confidence interval method for binomial proportions.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-wilson"></a>`Wilson` |  | Wilson score interval. |
| <a name="con-agresticoull"></a>`AgrestiCoull` |  | Agresti-Coull adjusted Wald interval. |
| <a name="con-clopperpearson"></a>`ClopperPearson` |  | Exact Clopper-Pearson beta quantile interval. |
| <a name="con-wald"></a>`Wald` |  | Asymptotic normal Wald interval. |

### <a name="type-cor_method"></a>`cor_method`

```sml
datatype cor_method =
    Pearson
  | Spearman
  | KendallTauB
  | KendallTauC
```

Correlation coefficient family for [`corTest`](#val-cortest).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-pearson"></a>`Pearson` |  | Pearson product-moment correlation `r`. |
| <a name="con-spearman"></a>`Spearman` |  | Spearman rank-order correlation `rho`. |
| <a name="con-kendalltaub"></a>`KendallTauB` |  | Kendall's `tau-b` accounting for ties. |
| <a name="con-kendalltauc"></a>`KendallTauC` |  | Stuart-Kendall's `tau-c` for rectangular/tied tables. |

### <a name="type-adjust_method"></a>`adjust_method`

```sml
datatype adjust_method =
    Bonferroni
  | Holm
  | Hochberg
  | Hommel
  | Sidak
  | BenjaminiHochberg
  | BenjaminiYekutieli
  | StoreyQ
```

Multiple-testing p-value adjustment and FDR control method.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-bonferroni"></a>`Bonferroni` |  | Bonferroni FWER adjustment `min(1, m * p)`. |
| <a name="con-holm"></a>`Holm` |  | Holm-Bonferroni step-down FWER adjustment. |
| <a name="con-hochberg"></a>`Hochberg` |  | Hochberg step-up FWER adjustment. |
| <a name="con-hommel"></a>`Hommel` |  | Hommel closed-testing FWER adjustment. |
| <a name="con-sidak"></a>`Sidak` |  | Dunn-Sidak FWER adjustment `1 - (1 - p)^m`. |
| <a name="con-benjaminihochberg"></a>`BenjaminiHochberg` |  | Benjamini-Hochberg step-up FDR control. |
| <a name="con-benjaminiyekutieli"></a>`BenjaminiYekutieli` |  | Benjamini-Yekutieli step-up FDR under arbitrary dependence. |
| <a name="con-storeyq"></a>`StoreyQ` |  | Storey-Tibshirani adaptive q-value FDR estimate. |

### <a name="type-test_result"></a>`test_result`

```sml
type test_result = {
  method : string,
  statistic : real,
  df : real option,
  pValue : real,
  ci : (real * real) option,
  estimate : real option,
  nullValue : real,
  alternative : alternative
}
```

Unified result record returned by hypothesis test procedures.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-test_result.method"></a>`method` | `string` |  |
| <a name="fld-test_result.statistic"></a>`statistic` | `real` |  |
| <a name="fld-test_result.df"></a>`df` | `real option` |  |
| <a name="fld-test_result.pvalue"></a>`pValue` | `real` |  |
| <a name="fld-test_result.ci"></a>`ci` | `(real * real) option` |  |
| <a name="fld-test_result.estimate"></a>`estimate` | `real option` |  |
| <a name="fld-test_result.nullvalue"></a>`nullValue` | `real` |  |
| <a name="fld-test_result.alternative"></a>`alternative` | `alternative` |  |

### <a name="type-factorial_row"></a>`factorial_row`

```sml
type factorial_row = {
  term : string,
  df : int,
  sumSq : real,
  meanSq : real,
  fStat : real,
  pValue : real
}
```

Single term row in a factorial ANOVA table.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-factorial_row.term"></a>`term` | `string` |  |
| <a name="fld-factorial_row.df"></a>`df` | `int` |  |
| <a name="fld-factorial_row.sumsq"></a>`sumSq` | `real` |  |
| <a name="fld-factorial_row.meansq"></a>`meanSq` | `real` |  |
| <a name="fld-factorial_row.fstat"></a>`fStat` | `real` |  |
| <a name="fld-factorial_row.pvalue"></a>`pValue` | `real` |  |

### <a name="type-factorial_anova_result"></a>`factorial_anova_result`

```sml
type factorial_anova_result = {
  rows : factorial_row vector,
  residualDf : int,
  residualSs : real,
  residualMs : real,
  ssType : anova_ss_type
}
```

Full factorial ANOVA decomposition including residual sum of squares.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-factorial_anova_result.rows"></a>`rows` | `factorial_row vector` |  |
| <a name="fld-factorial_anova_result.residualdf"></a>`residualDf` | `int` |  |
| <a name="fld-factorial_anova_result.residualss"></a>`residualSs` | `real` |  |
| <a name="fld-factorial_anova_result.residualms"></a>`residualMs` | `real` |  |
| <a name="fld-factorial_anova_result.sstype"></a>`ssType` | `anova_ss_type` |  |

### <a name="type-rm_anova_result"></a>`rm_anova_result`

```sml
type rm_anova_result = {
  fStat : real,
  dfNum : real,
  dfDen : real,
  pValue : real,
  ggEpsilon : real,
  ggDfNum : real,
  ggDfDen : real,
  ggPValue : real,
  hfEpsilon : real,
  hfDfNum : real,
  hfDfDen : real,
  hfPValue : real
}
```

Repeated-measures one-way ANOVA result with Greenhouse-Geisser and Huynh-Feldt corrections.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rm_anova_result.fstat"></a>`fStat` | `real` |  |
| <a name="fld-rm_anova_result.dfnum"></a>`dfNum` | `real` |  |
| <a name="fld-rm_anova_result.dfden"></a>`dfDen` | `real` |  |
| <a name="fld-rm_anova_result.pvalue"></a>`pValue` | `real` |  |
| <a name="fld-rm_anova_result.ggepsilon"></a>`ggEpsilon` | `real` |  |
| <a name="fld-rm_anova_result.ggdfnum"></a>`ggDfNum` | `real` |  |
| <a name="fld-rm_anova_result.ggdfden"></a>`ggDfDen` | `real` |  |
| <a name="fld-rm_anova_result.ggpvalue"></a>`ggPValue` | `real` |  |
| <a name="fld-rm_anova_result.hfepsilon"></a>`hfEpsilon` | `real` |  |
| <a name="fld-rm_anova_result.hfdfnum"></a>`hfDfNum` | `real` |  |
| <a name="fld-rm_anova_result.hfdfden"></a>`hfDfDen` | `real` |  |
| <a name="fld-rm_anova_result.hfpvalue"></a>`hfPValue` | `real` |  |

### <a name="type-posthoc_pair"></a>`posthoc_pair`

```sml
type posthoc_pair = {
  group1 : int,
  group2 : int,
  diff : real,
  se : real,
  statistic : real,
  df : real option,
  ci : (real * real) option,
  pValue : real
}
```

Pairwise or many-to-one post-hoc comparison entry.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-posthoc_pair.group1"></a>`group1` | `int` |  |
| <a name="fld-posthoc_pair.group2"></a>`group2` | `int` |  |
| <a name="fld-posthoc_pair.diff"></a>`diff` | `real` |  |
| <a name="fld-posthoc_pair.se"></a>`se` | `real` |  |
| <a name="fld-posthoc_pair.statistic"></a>`statistic` | `real` |  |
| <a name="fld-posthoc_pair.df"></a>`df` | `real option` |  |
| <a name="fld-posthoc_pair.ci"></a>`ci` | `(real * real) option` |  |
| <a name="fld-posthoc_pair.pvalue"></a>`pValue` | `real` |  |

## Parametric Location, Scale &amp; ANOVA Tests

### <a name="val-ttestonesample"></a>`tTestOneSample`

```sml
val tTestOneSample : {mu : real, confLevel : real, alternative : alternative} -> real vector -> test_result
```

`tTestOneSample opts xs` performs a one-sample Student's t-test against `#mu opts`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `xs` has fewer than 2 points, zero variance, non-finite inputs, or invalid `opts`.

**Example** `Real.abs (#pValue (tTestOneSample {mu = 2.0, confLevel = 0.95, alternative = TwoSided} (Vector.fromList [1.0, 2.0, 3.0])) - 1.0) < 1.0e~12`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ttestonesample.mu"></a>`mu` | `real` |  |
| <a name="fld-ttestonesample.conflevel"></a>`confLevel` | `real` |  |
| <a name="fld-ttestonesample.alternative"></a>`alternative` | `alternative` |  |

### <a name="val-ttesttwosample"></a>`tTestTwoSample`

```sml
val tTestTwoSample : {mu : real, equalVar : bool, confLevel : real, alternative : alternative} -> real vector * real vector -> test_result
```

`tTestTwoSample opts (xs, ys)` performs a two-sample Student (`equalVar = true`) or Welch (`equalVar = false`) t-test.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if either sample has fewer than 2 points, zero pooled/combined variance, non-finite inputs, or invalid `opts`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ttesttwosample.mu"></a>`mu` | `real` |  |
| <a name="fld-ttesttwosample.equalvar"></a>`equalVar` | `bool` |  |
| <a name="fld-ttesttwosample.conflevel"></a>`confLevel` | `real` |  |
| <a name="fld-ttesttwosample.alternative"></a>`alternative` | `alternative` |  |

### <a name="val-ttestpaired"></a>`tTestPaired`

```sml
val tTestPaired : {mu : real, confLevel : real, alternative : alternative} -> real vector * real vector -> test_result
```

`tTestPaired opts (xs, ys)` performs a paired-sample Student's t-test on `xs - ys`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if lengths differ, fewer than 2 pairs exist, difference variance is zero, or inputs are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ttestpaired.mu"></a>`mu` | `real` |  |
| <a name="fld-ttestpaired.conflevel"></a>`confLevel` | `real` |  |
| <a name="fld-ttestpaired.alternative"></a>`alternative` | `alternative` |  |

### <a name="val-ztestonesample"></a>`zTestOneSample`

```sml
val zTestOneSample : {mu : real, sigma : real, confLevel : real, alternative : alternative} -> real vector -> test_result
```

`zTestOneSample opts xs` performs a one-sample Gaussian z-test with known standard deviation `#sigma opts`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `xs` is empty, contains non-finite values, or `#sigma opts <= 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ztestonesample.mu"></a>`mu` | `real` |  |
| <a name="fld-ztestonesample.sigma"></a>`sigma` | `real` |  |
| <a name="fld-ztestonesample.conflevel"></a>`confLevel` | `real` |  |
| <a name="fld-ztestonesample.alternative"></a>`alternative` | `alternative` |  |

### <a name="val-ztesttwosample"></a>`zTestTwoSample`

```sml
val zTestTwoSample : {mu : real, sigmaX : real, sigmaY : real, confLevel : real, alternative : alternative} -> real vector * real vector -> test_result
```

`zTestTwoSample opts (xs, ys)` performs a two-sample Gaussian z-test with known standard deviations.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if either sample is empty, contains non-finite values, or standard deviations are non-positive.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ztesttwosample.mu"></a>`mu` | `real` |  |
| <a name="fld-ztesttwosample.sigmax"></a>`sigmaX` | `real` |  |
| <a name="fld-ztesttwosample.sigmay"></a>`sigmaY` | `real` |  |
| <a name="fld-ztesttwosample.conflevel"></a>`confLevel` | `real` |  |
| <a name="fld-ztesttwosample.alternative"></a>`alternative` | `alternative` |  |

### <a name="val-anovaoneway"></a>`anovaOneWay`

```sml
val anovaOneWay : real vector vector -> test_result
```

`anovaOneWay groups` performs classical equal-variance one-way ANOVA across two or more groups.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if fewer than 2 groups exist, any group is empty, within-group MS is zero, or values are non-finite.

### <a name="val-anovawelch"></a>`anovaWelch`

```sml
val anovaWelch : real vector vector -> test_result
```

`anovaWelch groups` performs Welch's heteroscedastic one-way ANOVA across two or more groups.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if fewer than 2 groups exist, any group has fewer than 2 points or zero variance, or values are non-finite.

### <a name="val-anovafactorial"></a>`anovaFactorial`

```sml
val anovaFactorial : {ssType : anova_ss_type} -> {y : real vector, factors : int vector vector} -> factorial_anova_result
```

`anovaFactorial opts data` computes Type I, II, or III factorial ANOVA across integer-coded factor columns.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if factors are empty, lengths mismatch, residual df is 0, or inputs are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-anovafactorial.sstype"></a>`ssType` | `anova_ss_type` |  |

### <a name="val-anovarepeatedmeasures"></a>`anovaRepeatedMeasures`

```sml
val anovaRepeatedMeasures : real vector vector -> rm_anova_result
```

`anovaRepeatedMeasures subjects` runs one-way within-subjects repeated-measures ANOVA on a `[nSubjects, kConditions]` table.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if fewer than 2 subjects or 2 conditions exist, rows differ in length, or values are non-finite.

### <a name="val-tukeyhsd"></a>`tukeyHsd`

```sml
val tukeyHsd : {confLevel : real} -> real vector vector -> posthoc_pair vector
```

`tukeyHsd opts groups` computes Tukey-Kramer HSD all-pairs comparisons with exact Studentized range p-values and CIs.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if fewer than 2 groups exist, any group is empty, MSE is zero, or `confLevel` is invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tukeyhsd.conflevel"></a>`confLevel` | `real` |  |

### <a name="val-dunnetttest"></a>`dunnettTest`

```sml
val dunnettTest : {control : int, confLevel : real, alternative : alternative} -> real vector vector -> posthoc_pair vector
```

`dunnettTest opts groups` compares each treatment group against control group index `#control opts`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `#control opts` is out of bounds, fewer than 2 groups exist, MSE is zero, or `opts` are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dunnetttest.control"></a>`control` | `int` |  |
| <a name="fld-dunnetttest.conflevel"></a>`confLevel` | `real` |  |
| <a name="fld-dunnetttest.alternative"></a>`alternative` | `alternative` |  |

### <a name="val-gameshowell"></a>`gamesHowell`

```sml
val gamesHowell : {confLevel : real} -> real vector vector -> posthoc_pair vector
```

`gamesHowell opts groups` performs Games-Howell unequal-variance pairwise comparisons using Welch df and Studentized range q.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if fewer than 2 groups exist, any group has `< 2` points or zero variance, or `confLevel` is invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gameshowell.conflevel"></a>`confLevel` | `real` |  |

### <a name="val-ftestvar"></a>`fTestVar`

```sml
val fTestVar : {ratio : real, confLevel : real, alternative : alternative} -> real vector * real vector -> test_result
```

`fTestVar opts (xs, ys)` tests equality of variance ratio `var(xs) / var(ys)` against `#ratio opts`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if either sample has `< 2` points, zero variance, non-finite values, or invalid `opts`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ftestvar.ratio"></a>`ratio` | `real` |  |
| <a name="fld-ftestvar.conflevel"></a>`confLevel` | `real` |  |
| <a name="fld-ftestvar.alternative"></a>`alternative` | `alternative` |  |

### <a name="val-levenetest"></a>`leveneTest`

```sml
val leveneTest : {center : levene_center} -> real vector vector -> test_result
```

`leveneTest opts groups` tests homogeneity of variance across groups using mean or median (Brown-Forsythe) centering.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if fewer than 2 groups exist, total points are insufficient, or values are non-finite.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-levenetest.center"></a>`center` | `levene_center` |  |

### <a name="val-bartletttest"></a>`bartlettTest`

```sml
val bartlettTest : real vector vector -> test_result
```

`bartlettTest groups` performs Bartlett's chi-square test of homogeneity of variances across groups.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if fewer than 2 groups exist, any group has `< 2` points or zero variance, or values are non-finite.

### <a name="val-flignerkilleentest"></a>`flignerKilleenTest`

```sml
val flignerKilleenTest : real vector vector -> test_result
```

`flignerKilleenTest groups` performs the non-parametric median-centered Fligner-Killeen test of equal variances.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if fewer than 2 groups exist, total points are insufficient, or values are non-finite.

### <a name="val-proptest"></a>`propTest`

```sml
val propTest : {p0 : real, confLevel : real, alternative : alternative, correct : bool} -> int * int -> test_result
```

`propTest opts (successes, trials)` performs an asymptotic one-sample proportion score test with Wilson CI.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `trials <= 0`, `successes` is outside `[0, trials]`, or `opts` are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-proptest.p0"></a>`p0` | `real` |  |
| <a name="fld-proptest.conflevel"></a>`confLevel` | `real` |  |
| <a name="fld-proptest.alternative"></a>`alternative` | `alternative` |  |
| <a name="fld-proptest.correct"></a>`correct` | `bool` |  |

### <a name="val-proptesttwosample"></a>`propTestTwoSample`

```sml
val propTestTwoSample : {confLevel : real, alternative : alternative, correct : bool} -> (int * int) * (int * int) -> test_result
```

`propTestTwoSample opts ((x1, n1), (x2, n2))` tests equality of two binomial proportions with optional Yates continuity correction.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if counts are out of range, sample sizes are non-positive, or `confLevel` is invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-proptesttwosample.conflevel"></a>`confLevel` | `real` |  |
| <a name="fld-proptesttwosample.alternative"></a>`alternative` | `alternative` |  |
| <a name="fld-proptesttwosample.correct"></a>`correct` | `bool` |  |

### <a name="val-binomtestexact"></a>`binomTestExact`

```sml
val binomTestExact : {p : real, confLevel : real, alternative : alternative} -> int * int -> test_result
```

`binomTestExact opts (successes, trials)` runs an exact two-sided or one-sided binomial test with Clopper-Pearson CI.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `trials <= 0`, `successes` is outside `[0, trials]`, or `opts` are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-binomtestexact.p"></a>`p` | `real` |  |
| <a name="fld-binomtestexact.conflevel"></a>`confLevel` | `real` |  |
| <a name="fld-binomtestexact.alternative"></a>`alternative` | `alternative` |  |

### <a name="val-propci"></a>`propCi`

```sml
val propCi : prop_ci_method -> {confLevel : real} -> int * int -> real * real
```

`propCi method opts (successes, trials)` computes a binomial proportion confidence interval `(lo, hi)`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `trials <= 0`, `successes` is outside `[0, trials]`, or `confLevel` is outside `(0, 1)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-propci.conflevel"></a>`confLevel` | `real` |  |

### <a name="val-cortest"></a>`corTest`

```sml
val corTest : {method : cor_method, confLevel : real, alternative : alternative} -> real vector * real vector -> test_result
```

`corTest opts (xs, ys)` tests correlation between `xs` and `ys` under Pearson, Spearman, Kendall tau-b, or tau-c.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if lengths differ, sample size is too small, vectors are constant, or values are non-finite.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cortest.method"></a>`method` | `cor_method` |  |
| <a name="fld-cortest.conflevel"></a>`confLevel` | `real` |  |
| <a name="fld-cortest.alternative"></a>`alternative` | `alternative` |  |

## Contingency Tables &amp; Goodness-of-Fit

### <a name="val-chisqtest"></a>`chiSqTest`

```sml
val chiSqTest : {probs : real vector option} -> int vector -> test_result
```

`chiSqTest opts counts` performs a one-way Pearson chi-square goodness-of-fit test against `#probs opts` (uniform when `NONE`).

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `counts` is empty, has negative counts, sums to 0, or `probs` is invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-chisqtest.probs"></a>`probs` | `real vector option` |  |

### <a name="val-chisqcont"></a>`chiSqCont`

```sml
val chiSqCont : {correct : bool, simulatePValue : bool, nSim : int, seed : Word64.word} -> int vector vector -> test_result
```

`chiSqCont opts table` performs a Pearson chi-square independence test on an `r x c` count table, with optional Yates or Monte Carlo p-value.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `table` is smaller than `2 x 2`, ragged, negative, has zero marginals, or `nSim` exceeds limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-chisqcont.correct"></a>`correct` | `bool` |  |
| <a name="fld-chisqcont.simulatepvalue"></a>`simulatePValue` | `bool` |  |
| <a name="fld-chisqcont.nsim"></a>`nSim` | `int` |  |
| <a name="fld-chisqcont.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-gtest"></a>`gTest`

```sml
val gTest : {williams : bool} -> int vector vector -> test_result
```

`gTest opts table` performs a log-likelihood ratio G-test of independence on an `r x c` table with optional Williams' correction.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `table` is smaller than `2 x 2`, ragged, negative, or has zero marginals.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gtest.williams"></a>`williams` | `bool` |  |

### <a name="val-fisherexact2x2"></a>`fisherExact2x2`

```sml
val fisherExact2x2 : {orNull : real, confLevel : real, alternative : alternative} -> (int * int) * (int * int) -> test_result
```

`fisherExact2x2 opts ((a, b), (c, d))` runs Fisher's exact 2x2 test matching R `stats::fisher.test` ordering, conditional MLE OR, and exact CI.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if any cell is negative, marginals are zero, or `opts` are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fisherexact2x2.ornull"></a>`orNull` | `real` |  |
| <a name="fld-fisherexact2x2.conflevel"></a>`confLevel` | `real` |  |
| <a name="fld-fisherexact2x2.alternative"></a>`alternative` | `alternative` |  |

### <a name="val-fisherexactrxc"></a>`fisherExactRxC`

```sml
val fisherExactRxC : {seed : Word64.word} -> int vector vector -> test_result
```

`fisherExactRxC opts table` runs Freeman-Halton exact Fisher test for small tables or deterministic Monte Carlo Patefield simulation above `defaultLimits`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `table` is smaller than `2 x 2`, ragged, negative, or has zero marginals.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fisherexactrxc.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-fisherexactrxcwithlimits"></a>`fisherExactRxCWithLimits`

```sml
val fisherExactRxCWithLimits : StatsLimits.t -> {exactOnly : bool, seed : Word64.word} -> int vector vector -> test_result
```

`fisherExactRxCWithLimits lim opts table` runs Freeman-Halton exact or Monte Carlo Fisher test on `table` under budget `lim`.

When `exactOnly = true` and exact states exceed `#maxExactStates lim`, it raises [`StatsError.LimitExceeded`](../../stats-core/sig/STATS_ERROR.md#con-limitexceeded) before allocation.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) (`LimitExceeded`, `InvalidInput`, or `ShapeMismatch`) on invalid table or exceeded exact state budget.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fisherexactrxcwithlimits.exactonly"></a>`exactOnly` | `bool` |  |
| <a name="fld-fisherexactrxcwithlimits.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-mcnemartest"></a>`mcnemarTest`

```sml
val mcnemarTest : {correct : bool} -> (int * int) * (int * int) -> test_result
```

`mcnemarTest opts ((a, b), (c, d))` tests marginal homogeneity in a paired 2x2 table with optional Edwards continuity correction.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if any cell count is negative.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mcnemartest.correct"></a>`correct` | `bool` |  |

### <a name="val-cochranmantelhaenszel"></a>`cochranMantelHaenszel`

```sml
val cochranMantelHaenszel : {correct : bool, confLevel : real, alternative : alternative} -> ((int * int) * (int * int)) vector -> test_result
```

`cochranMantelHaenszel opts strata` runs the Cochran-Mantel-Haenszel stratified 2x2 test and Mantel-Haenszel common odds ratio.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `strata` is empty, any cell is negative, or total informative variance is zero.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cochranmantelhaenszel.correct"></a>`correct` | `bool` |  |
| <a name="fld-cochranmantelhaenszel.conflevel"></a>`confLevel` | `real` |  |
| <a name="fld-cochranmantelhaenszel.alternative"></a>`alternative` | `alternative` |  |

### <a name="val-shapirowilk"></a>`shapiroWilk`

```sml
val shapiroWilk : real vector -> test_result
```

`shapiroWilk xs` performs the Royston AS R94 Shapiro-Wilk normality test for `3 <= n <= 5000`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `n < 3`, `n > 5000`, `xs` is constant, or `xs` contains non-finite values.

### <a name="val-andersondarling"></a>`andersonDarling`

```sml
val andersonDarling : real vector -> test_result
```

`andersonDarling xs` performs the Stephens-corrected Anderson-Darling normality test.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `n < 4`, `xs` has zero variance, or `xs` contains non-finite values.

### <a name="val-jarquebera"></a>`jarqueBera`

```sml
val jarqueBera : real vector -> test_result
```

`jarqueBera xs` performs the Jarque-Bera skewness-kurtosis normality test.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `n < 3`, `xs` has zero variance, or `xs` contains non-finite values.

### <a name="val-dagostinopearson"></a>`dagostinoPearson`

```sml
val dagostinoPearson : real vector -> test_result
```

`dagostinoPearson xs` performs the D'Agostino-Pearson `K^2` omnibus normality test.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `n < 8`, `xs` has zero variance, or `xs` contains non-finite values.

### <a name="val-lilliefors"></a>`lilliefors`

```sml
val lilliefors : real vector -> test_result
```

`lilliefors xs` performs the Lilliefors (Kolmogorov-Smirnov with estimated mean/sd) normality test.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `n < 5`, `xs` has zero variance, or `xs` contains non-finite values.

### <a name="val-kstest1sample"></a>`ksTest1Sample`

```sml
val ksTest1Sample : {cdf : real -> real, alternative : alternative} -> real vector -> test_result
```

`ksTest1Sample opts xs` performs an exact Marsaglia-Tsang-Wang (two-sided) or Birnbaum-Tingey (one-sided) one-sample Kolmogorov-Smirnov test.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `xs` is empty, contains non-finite values, or `cdf` returns non-finite or out-of-range values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-kstest1sample.cdf"></a>`cdf` | `real -> real` |  |
| <a name="fld-kstest1sample.alternative"></a>`alternative` | `alternative` |  |

### <a name="val-kstest2sample"></a>`ksTest2Sample`

```sml
val ksTest2Sample : {alternative : alternative, exact : bool option} -> real vector * real vector -> test_result
```

`ksTest2Sample opts (xs, ys)` performs a two-sample Kolmogorov-Smirnov test using Kim-Jennrich exact DP when tie-free or asymptotic series.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if either sample is empty or contains non-finite values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-kstest2sample.alternative"></a>`alternative` | `alternative` |  |
| <a name="fld-kstest2sample.exact"></a>`exact` | `bool option` |  |

### <a name="val-cramervonmises"></a>`cramerVonMises`

```sml
val cramerVonMises : {cdf : real -> real} -> real vector -> test_result
```

`cramerVonMises opts xs` performs a one-sample Cramer-von Mises goodness-of-fit test against continuous `#cdf opts`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `xs` is empty, contains non-finite values, or `cdf` returns invalid values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cramervonmises.cdf"></a>`cdf` | `real -> real` |  |

## Non-Parametric &amp; Multiple Testing

### <a name="val-mannwhitneyu"></a>`mannWhitneyU`

```sml
val mannWhitneyU : {confLevel : real, alternative : alternative, exact : bool option, correct : bool} -> real vector * real vector -> test_result
```

`mannWhitneyU opts (xs, ys)` computes the Mann-Whitney U test (exact DP for `n1 + n2 <= 60` tie-free) and Hodges-Lehmann location shift &amp; CI.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if either sample is empty, contains non-finite values, or `confLevel` is invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mannwhitneyu.conflevel"></a>`confLevel` | `real` |  |
| <a name="fld-mannwhitneyu.alternative"></a>`alternative` | `alternative` |  |
| <a name="fld-mannwhitneyu.exact"></a>`exact` | `bool option` |  |
| <a name="fld-mannwhitneyu.correct"></a>`correct` | `bool` |  |

### <a name="val-wilcoxonsignedrank"></a>`wilcoxonSignedRank`

```sml
val wilcoxonSignedRank : {mu : real, confLevel : real, alternative : alternative, exact : bool option, correct : bool} -> real vector -> test_result
```

`wilcoxonSignedRank opts xs` runs the one-sample Wilcoxon signed-rank test around `#mu opts` with Hodges-Lehmann pseudomedian &amp; CI.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `xs` is empty, all values equal `#mu opts`, or inputs are non-finite or invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-wilcoxonsignedrank.mu"></a>`mu` | `real` |  |
| <a name="fld-wilcoxonsignedrank.conflevel"></a>`confLevel` | `real` |  |
| <a name="fld-wilcoxonsignedrank.alternative"></a>`alternative` | `alternative` |  |
| <a name="fld-wilcoxonsignedrank.exact"></a>`exact` | `bool option` |  |
| <a name="fld-wilcoxonsignedrank.correct"></a>`correct` | `bool` |  |

### <a name="val-wilcoxonsignedrankpaired"></a>`wilcoxonSignedRankPaired`

```sml
val wilcoxonSignedRankPaired : {mu : real, confLevel : real, alternative : alternative, exact : bool option, correct : bool} -> real vector * real vector -> test_result
```

`wilcoxonSignedRankPaired opts (xs, ys)` runs the paired Wilcoxon signed-rank test on `xs - ys`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if lengths differ, samples are empty, all differences equal `#mu opts`, or inputs are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-wilcoxonsignedrankpaired.mu"></a>`mu` | `real` |  |
| <a name="fld-wilcoxonsignedrankpaired.conflevel"></a>`confLevel` | `real` |  |
| <a name="fld-wilcoxonsignedrankpaired.alternative"></a>`alternative` | `alternative` |  |
| <a name="fld-wilcoxonsignedrankpaired.exact"></a>`exact` | `bool option` |  |
| <a name="fld-wilcoxonsignedrankpaired.correct"></a>`correct` | `bool` |  |

### <a name="val-kruskalwallis"></a>`kruskalWallis`

```sml
val kruskalWallis : real vector vector -> test_result
```

`kruskalWallis groups` performs the tie-corrected Kruskal-Wallis rank-sum test across two or more groups.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if fewer than 2 groups exist, any group is empty, all values are tied, or inputs are non-finite.

### <a name="val-dunntest"></a>`dunnTest`

```sml
val dunnTest : {adjust : adjust_method} -> real vector vector -> posthoc_pair vector
```

`dunnTest opts groups` performs Dunn's tie-corrected pairwise post-hoc rank-sum comparisons with [`pAdjust`](#val-padjust) correction.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if fewer than 2 groups exist, any group is empty, all values are tied, or inputs are non-finite.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dunntest.adjust"></a>`adjust` | `adjust_method` |  |

### <a name="val-friedmantest"></a>`friedmanTest`

```sml
val friedmanTest : real vector vector -> test_result
```

`friedmanTest blocks` performs Friedman's rank-sum test across `nBlocks >= 2` rows and `kTreatments >= 2` columns.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if fewer than 2 blocks or 2 treatments exist, rows differ in length, or values are non-finite.

### <a name="val-signtest"></a>`signTest`

```sml
val signTest : {mu : real, confLevel : real, alternative : alternative} -> real vector -> test_result
```

`signTest opts xs` performs an exact binomial sign test for the median around `#mu opts`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `xs` is empty, contains non-finite values, or `#confLevel opts` is invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-signtest.mu"></a>`mu` | `real` |  |
| <a name="fld-signtest.conflevel"></a>`confLevel` | `real` |  |
| <a name="fld-signtest.alternative"></a>`alternative` | `alternative` |  |

### <a name="val-runstest"></a>`runsTest`

```sml
val runsTest : {alternative : alternative} -> real vector -> test_result
```

`runsTest opts xs` performs the Wald-Wolfowitz runs test around the sample median.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if fewer than 2 observations exist above/below the median or inputs are non-finite.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-runstest.alternative"></a>`alternative` | `alternative` |  |

### <a name="val-moodsmediantest"></a>`moodsMedianTest`

```sml
val moodsMedianTest : real vector vector -> test_result
```

`moodsMedianTest groups` performs Mood's median chi-square test across two or more groups.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if fewer than 2 groups exist, any group is empty, or values are non-finite.

### <a name="val-padjust"></a>`pAdjust`

```sml
val pAdjust : adjust_method -> real vector -> real vector
```

`pAdjust method ps` adjusts a vector of raw p-values in `[0, 1]` for multiple testing under `method`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if any p-value is non-finite or outside `[0, 1]`.

**Example** `Real.abs (Vector.sub (pAdjust Bonferroni (Vector.fromList [0.01, 0.04]), 0) - 0.02) < 1.0e~14`

## Outliers, Exact Durbin-Watson &amp; Additional Non-Parametric Tests (\`G01\`, \`G08\`)

### <a name="val-grubbstest"></a>`grubbsTest`

```sml
val grubbsTest : {alternative : alternative} -> real vector -> {
  statistic : real,
  pValue : real,
  outlierIndex : int,
  outlierValue : real,
  alternative : alternative
}
```

`grubbsTest opts xs` performs Grubbs' test for a single outlier in a normal sample ([`TwoSided`](#con-twosided), [`Greater`](#con-greater) max, or [`Less`](#con-less) min).

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `n < 3`, variance is zero, or inputs contain non-finite values.

**Equivalents** NAG `g01*`; R `outliers::grubbs.test`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-grubbstest.alternative"></a>`alternative` | `alternative` |  |

### <a name="val-durbinwatsonexact"></a>`durbinWatsonExact`

```sml
val durbinWatsonExact : {
  x : Tensor.f64,
  residuals : RealVector.vector,
  alternative : alternative
} -> {
  statistic : real,
  pValue : real,
  pValueLower : real,
  pValueUpper : real,
  eigenvalues : RealVector.vector
}
```

`durbinWatsonExact opts` computes the Durbin-Watson statistic and exact Imhof characteristic-function p-value for OLS residuals on design matrix `x`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on shape mismatch, insufficient df (`n <= rank(x)`), zero residual norm, or non-finite inputs.

**Equivalents** NAG `g01ep`; Imhof (1961); R `lmtest::dwtest(..., exact = TRUE)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-durbinwatsonexact.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-durbinwatsonexact.residuals"></a>`residuals` | `RealVector.vector` |  |
| <a name="fld-durbinwatsonexact.alternative"></a>`alternative` | `alternative` |  |

### <a name="val-moodscaletest"></a>`moodScaleTest`

```sml
val moodScaleTest : {alternative : alternative} -> real vector * real vector -> test_result
```

`moodScaleTest opts (xs, ys)` performs Mood's two-sample non-parametric rank test for equality of scale matching R `stats::mood.test`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if either sample is empty, total sample size `< 3`, variance is zero, or values are non-finite.

**Equivalents** NAG `g08ba`; R `stats::mood.test`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-moodscaletest.alternative"></a>`alternative` | `alternative` |  |

### <a name="val-siegeltukeytest"></a>`siegelTukeyTest`

```sml
val siegelTukeyTest : {alternative : alternative, exact : bool option, correct : bool} -> real vector * real vector -> test_result
```

`siegelTukeyTest opts (xs, ys)` performs the Siegel-Tukey interleaved-rank two-sample test for equality of scale.

Uses exact small-sample Mann-Whitney DP when tie-free and `n1 + n2 <= 60`, otherwise tie-corrected normal approximation.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if either sample is empty, values are constant, or inputs are non-finite.

**Equivalents** NAG `g08*`; Siegel &amp; Tukey (1960).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-siegeltukeytest.alternative"></a>`alternative` | `alternative` |  |
| <a name="fld-siegeltukeytest.exact"></a>`exact` | `bool option` |  |
| <a name="fld-siegeltukeytest.correct"></a>`correct` | `bool` |  |

### <a name="val-cochranqtest"></a>`cochranQTest`

```sml
val cochranQTest : int vector vector -> test_result
```

`cochranQTest blocks` performs Cochran's Q test for `k >= 2` matched binary (`0` or `1`) treatments across `b >= 2` blocks.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `blocks` is ragged, has `< 2` blocks or treatments, contains non-binary values, or has zero informative blocks.

**Equivalents** NAG `g08*`; Cochran (1950).

### <a name="val-mannwhitneyexactcdf"></a>`mannWhitneyExactCdf`

```sml
val mannWhitneyExactCdf : {n1 : int, n2 : int, u : int} -> {cdf : real, sf : real, pmf : real}
```

`mannWhitneyExactCdf {n1, n2, u}` computes the exact tie-free Mann-Whitney `U` CDF `P(U <= u)` and SF `P(U >= u)` by dynamic programming.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on `n1 < 1`, `n2 < 1`, or `n1 * n2` exceeding [`StatsLimits.default`](../../stats-core/sig/STATS_LIMITS.md#val-default).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mannwhitneyexactcdf.n1"></a>`n1` | `int` |  |
| <a name="fld-mannwhitneyexactcdf.n2"></a>`n2` | `int` |  |
| <a name="fld-mannwhitneyexactcdf.u"></a>`u` | `int` |  |

### <a name="val-wilcoxonsignedrankexactcdf"></a>`wilcoxonSignedRankExactCdf`

```sml
val wilcoxonSignedRankExactCdf : {n : int, w : int} -> {cdf : real, sf : real, pmf : real}
```

`wilcoxonSignedRankExactCdf {n, w}` computes the exact tie-free Wilcoxon signed-rank `W+` CDF `P(W+ <= w)` and SF `P(W+ >= w)` by DP.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on `n < 1` or `n * (n + 1) div 2` exceeding [`StatsLimits.default`](../../stats-core/sig/STATS_LIMITS.md#val-default).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-wilcoxonsignedrankexactcdf.n"></a>`n` | `int` |  |
| <a name="fld-wilcoxonsignedrankexactcdf.w"></a>`w` | `int` |  |

---

<sub>Generated by runedoc from lib/stats/hypothesis\_test\_sig.sml; do not edit.</sub>
