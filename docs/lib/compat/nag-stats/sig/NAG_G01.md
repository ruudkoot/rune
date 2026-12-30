# signature NAG_G01

[NAG Compatibility: Statistics, Probability &amp; Time Series (G01-G22)](../README.md) &rsaquo; Mathematics &rsaquo; **NAG_G01**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 38 of 38 entries documented |
| Tests | not listed |
| Source | [lib/compat/nag/stats/nag\_g01\_sig.sml](../../../../../lib/compat/nag/stats/nag_g01_sig.sml) |

## Synopsis

```sml
signature NAG_G01
structure NagG01 :> NAG_G01
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NagG01`](../str/NagG01.md) | NAG Mark 31.1 Chapter G01 compatibility facade. | [lib/compat/nag/stats/nag\_g01.sml](../../../../../lib/compat/nag/stats/nag_g01.sml) |

NAG Mark 31.1 Chapter `G01` compatibility facade: univariate summaries,
quantiles, univariate/bivariate/multivariate Normal and Student-t CDFs,
Studentized range, exact KS/AD distributions, Grubbs, and exact DW.

**Equivalents** NAG Mark 31.1 `G01` ([`g01aa`](#val-g01aa), [`g01am`](#val-g01am), [`g01ea`](#val-g01ea)..[`g01ed`](#val-g01ed),
[`g01em`](#val-g01em), [`g01ep`](#val-g01ep), [`g01ey`](#val-g01ey), [`g01fa`](#val-g01fa)..[`g01fd`](#val-g01fd), [`g01fm`](#val-g01fm), [`g01ha`](#val-g01ha), [`g01hb`](#val-g01hb),
[`g01hc`](#val-g01hc)); [`Stats`](../../../stats-core/str/Stats.md), [`Dist`](../../../stats-core/str/Dist.md), [`StatsMvProb`](../../../stats/str/StatsMvProb.md), [`HypothesisTest`](../../../stats/str/HypothesisTest.md).

## Interface

<pre>
signature NAG_G01 =
sig
  val <a href="#val-g01aa">g01aa</a> : real vector -&gt; Stats.summary
  val <a href="#val-nag_summary_stats_1var">nag_summary_stats_1var</a> : real vector -&gt; Stats.summary
  val <a href="#val-g01am">g01am</a> : real vector * real vector -&gt; real vector
  val <a href="#val-nag_quantiles">nag_quantiles</a> : real vector * real vector -&gt; real vector
  val <a href="#val-g01ea">g01ea</a> : real -&gt; real
  val <a href="#val-nag_prob_normal">nag_prob_normal</a> : real -&gt; real
  val <a href="#val-g01eb">g01eb</a> : real * real -&gt; real
  val <a href="#val-nag_prob_students_t">nag_prob_students_t</a> : real * real -&gt; real
  val <a href="#val-g01ec">g01ec</a> : real * real -&gt; real
  val <a href="#val-nag_prob_chi_sq">nag_prob_chi_sq</a> : real * real -&gt; real
  val <a href="#val-g01ed">g01ed</a> : real * real * real -&gt; real
  val <a href="#val-nag_prob_f_dist">nag_prob_f_dist</a> : real * real * real -&gt; real
  val <a href="#val-g01em">g01em</a> : {<a href="#fld-g01em.q">q</a> : real, <a href="#fld-g01em.ngroups">nGroups</a> : int, <a href="#fld-g01em.df">df</a> : real} -&gt; real
  val <a href="#val-nag_prob_studentized_range">nag_prob_studentized_range</a> : {<a href="#fld-nag_prob_studentized_range.q">q</a> : real, <a href="#fld-nag_prob_studentized_range.ngroups">nGroups</a> : int, <a href="#fld-nag_prob_studentized_range.df">df</a> : real} -&gt; real
  val <a href="#val-g01ep">g01ep</a> : {<a href="#fld-g01ep.x">x</a> : Tensor.f64, <a href="#fld-g01ep.residuals">residuals</a> : RealVector.vector, <a href="#fld-g01ep.alternative">alternative</a> : HypothesisTest.alternative} -&gt; {
    statistic : real, pValue : real, pValueLower : real, pValueUpper : real, eigenvalues : RealVector.vector
  }
  val <a href="#val-nag_prob_durbin_watson">nag_prob_durbin_watson</a> : {<a href="#fld-nag_prob_durbin_watson.x">x</a> : Tensor.f64, <a href="#fld-nag_prob_durbin_watson.residuals">residuals</a> : RealVector.vector, <a href="#fld-nag_prob_durbin_watson.alternative">alternative</a> : HypothesisTest.alternative} -&gt; {
    statistic : real, pValue : real, pValueLower : real, pValueUpper : real, eigenvalues : RealVector.vector
  }
  val <a href="#val-g01ey">g01ey</a> : {<a href="#fld-g01ey.n">n</a> : int, <a href="#fld-g01ey.d">d</a> : real} -&gt; real
  val <a href="#val-nag_prob_kolmogorov_1">nag_prob_kolmogorov_1</a> : {<a href="#fld-nag_prob_kolmogorov_1.n">n</a> : int, <a href="#fld-nag_prob_kolmogorov_1.d">d</a> : real} -&gt; real
  val <a href="#val-g01fa">g01fa</a> : real -&gt; real
  val <a href="#val-nag_deviates_normal">nag_deviates_normal</a> : real -&gt; real
  val <a href="#val-g01fb">g01fb</a> : real * real -&gt; real
  val <a href="#val-nag_deviates_students_t">nag_deviates_students_t</a> : real * real -&gt; real
  val <a href="#val-g01fc">g01fc</a> : real * real -&gt; real
  val <a href="#val-nag_deviates_chi_sq">nag_deviates_chi_sq</a> : real * real -&gt; real
  val <a href="#val-g01fd">g01fd</a> : real * real * real -&gt; real
  val <a href="#val-nag_deviates_f_dist">nag_deviates_f_dist</a> : real * real * real -&gt; real
  val <a href="#val-g01fm">g01fm</a> : {<a href="#fld-g01fm.p">p</a> : real, <a href="#fld-g01fm.ngroups">nGroups</a> : int, <a href="#fld-g01fm.df">df</a> : real} -&gt; real
  val <a href="#val-nag_deviates_studentized_range">nag_deviates_studentized_range</a> : {<a href="#fld-nag_deviates_studentized_range.p">p</a> : real, <a href="#fld-nag_deviates_studentized_range.ngroups">nGroups</a> : int, <a href="#fld-nag_deviates_studentized_range.df">df</a> : real} -&gt; real
  val <a href="#val-g01ha">g01ha</a> : {<a href="#fld-g01ha.x">x</a> : real, <a href="#fld-g01ha.y">y</a> : real, <a href="#fld-g01ha.rho">rho</a> : real} -&gt; real
  val <a href="#val-nag_prob_bivariate_normal">nag_prob_bivariate_normal</a> : {<a href="#fld-nag_prob_bivariate_normal.x">x</a> : real, <a href="#fld-nag_prob_bivariate_normal.y">y</a> : real, <a href="#fld-nag_prob_bivariate_normal.rho">rho</a> : real} -&gt; real
  val <a href="#val-g01hb">g01hb</a> : {
    <a href="#fld-g01hb.limits">limits</a> : StatsLimits.t,
    <a href="#fld-g01hb.lower">lower</a> : RealVector.vector,
    <a href="#fld-g01hb.upper">upper</a> : RealVector.vector,
    <a href="#fld-g01hb.mean">mean</a> : RealVector.vector,
    <a href="#fld-g01hb.cov">cov</a> : Tensor.f64,
    <a href="#fld-g01hb.nsamples">nSamples</a> : int,
    <a href="#fld-g01hb.nshifts">nShifts</a> : int,
    <a href="#fld-g01hb.rng">rng</a> : Random.gen
  } -&gt; StatsMvProb.mv_prob_result
  val <a href="#val-nag_prob_multi_normal">nag_prob_multi_normal</a> : {
    <a href="#fld-nag_prob_multi_normal.limits">limits</a> : StatsLimits.t,
    <a href="#fld-nag_prob_multi_normal.lower">lower</a> : RealVector.vector,
    <a href="#fld-nag_prob_multi_normal.upper">upper</a> : RealVector.vector,
    <a href="#fld-nag_prob_multi_normal.mean">mean</a> : RealVector.vector,
    <a href="#fld-nag_prob_multi_normal.cov">cov</a> : Tensor.f64,
    <a href="#fld-nag_prob_multi_normal.nsamples">nSamples</a> : int,
    <a href="#fld-nag_prob_multi_normal.nshifts">nShifts</a> : int,
    <a href="#fld-nag_prob_multi_normal.rng">rng</a> : Random.gen
  } -&gt; StatsMvProb.mv_prob_result
  val <a href="#val-g01hc">g01hc</a> : {
    <a href="#fld-g01hc.limits">limits</a> : StatsLimits.t,
    <a href="#fld-g01hc.df">df</a> : real,
    <a href="#fld-g01hc.lower">lower</a> : RealVector.vector,
    <a href="#fld-g01hc.upper">upper</a> : RealVector.vector,
    <a href="#fld-g01hc.mean">mean</a> : RealVector.vector,
    <a href="#fld-g01hc.scale">scale</a> : Tensor.f64,
    <a href="#fld-g01hc.nsamples">nSamples</a> : int,
    <a href="#fld-g01hc.nshifts">nShifts</a> : int,
    <a href="#fld-g01hc.rng">rng</a> : Random.gen
  } -&gt; StatsMvProb.mv_prob_result
  val <a href="#val-nag_prob_multi_students_t">nag_prob_multi_students_t</a> : {
    <a href="#fld-nag_prob_multi_students_t.limits">limits</a> : StatsLimits.t,
    <a href="#fld-nag_prob_multi_students_t.df">df</a> : real,
    <a href="#fld-nag_prob_multi_students_t.lower">lower</a> : RealVector.vector,
    <a href="#fld-nag_prob_multi_students_t.upper">upper</a> : RealVector.vector,
    <a href="#fld-nag_prob_multi_students_t.mean">mean</a> : RealVector.vector,
    <a href="#fld-nag_prob_multi_students_t.scale">scale</a> : Tensor.f64,
    <a href="#fld-nag_prob_multi_students_t.nsamples">nSamples</a> : int,
    <a href="#fld-nag_prob_multi_students_t.nshifts">nShifts</a> : int,
    <a href="#fld-nag_prob_multi_students_t.rng">rng</a> : Random.gen
  } -&gt; StatsMvProb.mv_prob_result
  val <a href="#val-g01ja">g01ja</a> : {<a href="#fld-g01ja.n">n</a> : int option, <a href="#fld-g01ja.a2">a2</a> : real} -&gt; real
  val <a href="#val-nag_prob_anderson_darling">nag_prob_anderson_darling</a> : {<a href="#fld-nag_prob_anderson_darling.n">n</a> : int option, <a href="#fld-nag_prob_anderson_darling.a2">a2</a> : real} -&gt; real
  val <a href="#val-g01na">g01na</a> : {<a href="#fld-g01na.alternative">alternative</a> : HypothesisTest.alternative} -&gt; real vector -&gt; {
    statistic : real, pValue : real, outlierIndex : int, outlierValue : real, alternative : HypothesisTest.alternative
  }
  val <a href="#val-nag_outlier_grubbs">nag_outlier_grubbs</a> : {<a href="#fld-nag_outlier_grubbs.alternative">alternative</a> : HypothesisTest.alternative} -&gt; real vector -&gt; {
    statistic : real, pValue : real, outlierIndex : int, outlierValue : real, alternative : HypothesisTest.alternative
  }
end
</pre>

### <a name="val-g01aa"></a>`g01aa`

```sml
val g01aa : real vector -> Stats.summary
```

`g01aa xs` computes Welford univariate summary statistics ([`Stats.summarize`](../../../stats-core/sig/STATS_DESC.md#val-summarize)).

**Equivalents** NAG [`g01aa`](#val-g01aa) ([`nag_summary_stats_1var`](#val-nag_summary_stats_1var)).

### <a name="val-nag_summary_stats_1var"></a>`nag_summary_stats_1var`

```sml
val nag_summary_stats_1var : real vector -> Stats.summary
```

`nag_summary_stats_1var xs` computes univariate summary statistics ([`g01aa`](#val-g01aa)).

### <a name="val-g01am"></a>`g01am`

```sml
val g01am : real vector * real vector -> real vector
```

`g01am (xs, ps)` computes R7 sample quantiles at probabilities `ps` ([`Stats.quantiles`](../../../stats-core/sig/STATS_DESC.md#val-quantiles)).

**Equivalents** NAG [`g01am`](#val-g01am) ([`nag_quantiles`](#val-nag_quantiles)).

### <a name="val-nag_quantiles"></a>`nag_quantiles`

```sml
val nag_quantiles : real vector * real vector -> real vector
```

`nag_quantiles (xs, ps)` computes sample quantiles ([`g01am`](#val-g01am)).

### <a name="val-g01ea"></a>`g01ea`

```sml
val g01ea : real -> real
```

`g01ea x` evaluates the standard normal CDF `Phi(x)` ([`Dist.cdf`](../../../stats-core/sig/DIST.md#val-cdf)).

**Equivalents** NAG [`g01ea`](#val-g01ea) ([`nag_prob_normal`](#val-nag_prob_normal)).

### <a name="val-nag_prob_normal"></a>`nag_prob_normal`

```sml
val nag_prob_normal : real -> real
```

`nag_prob_normal x` evaluates the standard normal CDF ([`g01ea`](#val-g01ea)).

### <a name="val-g01eb"></a>`g01eb`

```sml
val g01eb : real * real -> real
```

`g01eb (t, df)` evaluates Student's t CDF ([`Dist.cdf`](../../../stats-core/sig/DIST.md#val-cdf)).

**Equivalents** NAG [`g01eb`](#val-g01eb) ([`nag_prob_students_t`](#val-nag_prob_students_t)).

### <a name="val-nag_prob_students_t"></a>`nag_prob_students_t`

```sml
val nag_prob_students_t : real * real -> real
```

`nag_prob_students_t (t, df)` evaluates Student's t CDF ([`g01eb`](#val-g01eb)).

### <a name="val-g01ec"></a>`g01ec`

```sml
val g01ec : real * real -> real
```

`g01ec (x, df)` evaluates the chi-square CDF ([`Dist.cdf`](../../../stats-core/sig/DIST.md#val-cdf)).

**Equivalents** NAG [`g01ec`](#val-g01ec) ([`nag_prob_chi_sq`](#val-nag_prob_chi_sq)).

### <a name="val-nag_prob_chi_sq"></a>`nag_prob_chi_sq`

```sml
val nag_prob_chi_sq : real * real -> real
```

`nag_prob_chi_sq (x, df)` evaluates the chi-square CDF ([`g01ec`](#val-g01ec)).

### <a name="val-g01ed"></a>`g01ed`

```sml
val g01ed : real * real * real -> real
```

`g01ed (f, df1, df2)` evaluates the Fisher F CDF ([`Dist.cdf`](../../../stats-core/sig/DIST.md#val-cdf)).

**Equivalents** NAG [`g01ed`](#val-g01ed) ([`nag_prob_f_dist`](#val-nag_prob_f_dist)).

### <a name="val-nag_prob_f_dist"></a>`nag_prob_f_dist`

```sml
val nag_prob_f_dist : real * real * real -> real
```

`nag_prob_f_dist (f, df1, df2)` evaluates the Fisher F CDF ([`g01ed`](#val-g01ed)).

### <a name="val-g01em"></a>`g01em`

```sml
val g01em : {q : real, nGroups : int, df : real} -> real
```

`g01em args` evaluates the Studentized range CDF ([`StatsMvProb.studentizedRangeCdf`](../../../stats/sig/STATS_MVPROB.md#val-studentizedrangecdf)).

**Equivalents** NAG [`g01em`](#val-g01em) ([`nag_prob_studentized_range`](#val-nag_prob_studentized_range)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g01em.q"></a>`q` | `real` |  |
| <a name="fld-g01em.ngroups"></a>`nGroups` | `int` |  |
| <a name="fld-g01em.df"></a>`df` | `real` |  |

### <a name="val-nag_prob_studentized_range"></a>`nag_prob_studentized_range`

```sml
val nag_prob_studentized_range : {q : real, nGroups : int, df : real} -> real
```

`nag_prob_studentized_range args` evaluates the Studentized range CDF ([`g01em`](#val-g01em)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_prob_studentized_range.q"></a>`q` | `real` |  |
| <a name="fld-nag_prob_studentized_range.ngroups"></a>`nGroups` | `int` |  |
| <a name="fld-nag_prob_studentized_range.df"></a>`df` | `real` |  |

### <a name="val-g01ep"></a>`g01ep`

```sml
val g01ep : {x : Tensor.f64, residuals : RealVector.vector, alternative : HypothesisTest.alternative} -> {
  statistic : real, pValue : real, pValueLower : real, pValueUpper : real, eigenvalues : RealVector.vector
}
```

`g01ep args` computes exact Imhof Durbin-Watson p-values ([`HypothesisTest.durbinWatsonExact`](../../../stats/sig/HYPOTHESIS_TEST.md#val-durbinwatsonexact)).

**Equivalents** NAG [`g01ep`](#val-g01ep) ([`nag_prob_durbin_watson`](#val-nag_prob_durbin_watson)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g01ep.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-g01ep.residuals"></a>`residuals` | `RealVector.vector` |  |
| <a name="fld-g01ep.alternative"></a>`alternative` | `HypothesisTest.alternative` |  |

### <a name="val-nag_prob_durbin_watson"></a>`nag_prob_durbin_watson`

```sml
val nag_prob_durbin_watson : {x : Tensor.f64, residuals : RealVector.vector, alternative : HypothesisTest.alternative} -> {
  statistic : real, pValue : real, pValueLower : real, pValueUpper : real, eigenvalues : RealVector.vector
}
```

`nag_prob_durbin_watson args` computes exact Durbin-Watson p-values ([`g01ep`](#val-g01ep)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_prob_durbin_watson.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-nag_prob_durbin_watson.residuals"></a>`residuals` | `RealVector.vector` |  |
| <a name="fld-nag_prob_durbin_watson.alternative"></a>`alternative` | `HypothesisTest.alternative` |  |

### <a name="val-g01ey"></a>`g01ey`

```sml
val g01ey : {n : int, d : real} -> real
```

`g01ey args` evaluates the exact one-sample Kolmogorov-Smirnov upper-tail probability ([`StatsMvProb.ksDistSf`](../../../stats/sig/STATS_MVPROB.md#val-ksdistsf)).

**Equivalents** NAG [`g01ey`](#val-g01ey) ([`nag_prob_kolmogorov_1`](#val-nag_prob_kolmogorov_1)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g01ey.n"></a>`n` | `int` |  |
| <a name="fld-g01ey.d"></a>`d` | `real` |  |

### <a name="val-nag_prob_kolmogorov_1"></a>`nag_prob_kolmogorov_1`

```sml
val nag_prob_kolmogorov_1 : {n : int, d : real} -> real
```

`nag_prob_kolmogorov_1 args` evaluates the exact KS upper-tail probability ([`g01ey`](#val-g01ey)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_prob_kolmogorov_1.n"></a>`n` | `int` |  |
| <a name="fld-nag_prob_kolmogorov_1.d"></a>`d` | `real` |  |

### <a name="val-g01fa"></a>`g01fa`

```sml
val g01fa : real -> real
```

`g01fa p` evaluates the standard normal quantile `Phi^{-1}(p)` ([`Dist.quantile`](../../../stats-core/sig/DIST.md#val-quantile)).

**Equivalents** NAG [`g01fa`](#val-g01fa) ([`nag_deviates_normal`](#val-nag_deviates_normal)).

### <a name="val-nag_deviates_normal"></a>`nag_deviates_normal`

```sml
val nag_deviates_normal : real -> real
```

`nag_deviates_normal p` evaluates the standard normal quantile ([`g01fa`](#val-g01fa)).

### <a name="val-g01fb"></a>`g01fb`

```sml
val g01fb : real * real -> real
```

`g01fb (p, df)` evaluates Student's t quantile ([`Dist.quantile`](../../../stats-core/sig/DIST.md#val-quantile)).

**Equivalents** NAG [`g01fb`](#val-g01fb) ([`nag_deviates_students_t`](#val-nag_deviates_students_t)).

### <a name="val-nag_deviates_students_t"></a>`nag_deviates_students_t`

```sml
val nag_deviates_students_t : real * real -> real
```

`nag_deviates_students_t (p, df)` evaluates Student's t quantile ([`g01fb`](#val-g01fb)).

### <a name="val-g01fc"></a>`g01fc`

```sml
val g01fc : real * real -> real
```

`g01fc (p, df)` evaluates the chi-square quantile ([`Dist.quantile`](../../../stats-core/sig/DIST.md#val-quantile)).

**Equivalents** NAG [`g01fc`](#val-g01fc) ([`nag_deviates_chi_sq`](#val-nag_deviates_chi_sq)).

### <a name="val-nag_deviates_chi_sq"></a>`nag_deviates_chi_sq`

```sml
val nag_deviates_chi_sq : real * real -> real
```

`nag_deviates_chi_sq (p, df)` evaluates the chi-square quantile ([`g01fc`](#val-g01fc)).

### <a name="val-g01fd"></a>`g01fd`

```sml
val g01fd : real * real * real -> real
```

`g01fd (p, df1, df2)` evaluates the Fisher F quantile ([`Dist.quantile`](../../../stats-core/sig/DIST.md#val-quantile)).

**Equivalents** NAG [`g01fd`](#val-g01fd) ([`nag_deviates_f_dist`](#val-nag_deviates_f_dist)).

### <a name="val-nag_deviates_f_dist"></a>`nag_deviates_f_dist`

```sml
val nag_deviates_f_dist : real * real * real -> real
```

`nag_deviates_f_dist (p, df1, df2)` evaluates the Fisher F quantile ([`g01fd`](#val-g01fd)).

### <a name="val-g01fm"></a>`g01fm`

```sml
val g01fm : {p : real, nGroups : int, df : real} -> real
```

`g01fm args` evaluates the Studentized range quantile ([`StatsMvProb.studentizedRangeQuantile`](../../../stats/sig/STATS_MVPROB.md#val-studentizedrangequantile)).

**Equivalents** NAG [`g01fm`](#val-g01fm) ([`nag_deviates_studentized_range`](#val-nag_deviates_studentized_range)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g01fm.p"></a>`p` | `real` |  |
| <a name="fld-g01fm.ngroups"></a>`nGroups` | `int` |  |
| <a name="fld-g01fm.df"></a>`df` | `real` |  |

### <a name="val-nag_deviates_studentized_range"></a>`nag_deviates_studentized_range`

```sml
val nag_deviates_studentized_range : {p : real, nGroups : int, df : real} -> real
```

`nag_deviates_studentized_range args` evaluates the Studentized range quantile ([`g01fm`](#val-g01fm)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_deviates_studentized_range.p"></a>`p` | `real` |  |
| <a name="fld-nag_deviates_studentized_range.ngroups"></a>`nGroups` | `int` |  |
| <a name="fld-nag_deviates_studentized_range.df"></a>`df` | `real` |  |

### <a name="val-g01ha"></a>`g01ha`

```sml
val g01ha : {x : real, y : real, rho : real} -> real
```

`g01ha args` evaluates the exact bivariate normal CDF ([`StatsMvProb.bivNormalCdf`](../../../stats/sig/STATS_MVPROB.md#val-bivnormalcdf)).

**Equivalents** NAG [`g01ha`](#val-g01ha) ([`nag_prob_bivariate_normal`](#val-nag_prob_bivariate_normal)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g01ha.x"></a>`x` | `real` |  |
| <a name="fld-g01ha.y"></a>`y` | `real` |  |
| <a name="fld-g01ha.rho"></a>`rho` | `real` |  |

### <a name="val-nag_prob_bivariate_normal"></a>`nag_prob_bivariate_normal`

```sml
val nag_prob_bivariate_normal : {x : real, y : real, rho : real} -> real
```

`nag_prob_bivariate_normal args` evaluates the exact bivariate normal CDF ([`g01ha`](#val-g01ha)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_prob_bivariate_normal.x"></a>`x` | `real` |  |
| <a name="fld-nag_prob_bivariate_normal.y"></a>`y` | `real` |  |
| <a name="fld-nag_prob_bivariate_normal.rho"></a>`rho` | `real` |  |

### <a name="val-g01hb"></a>`g01hb`

```sml
val g01hb : {
  limits : StatsLimits.t,
  lower : RealVector.vector,
  upper : RealVector.vector,
  mean : RealVector.vector,
  cov : Tensor.f64,
  nSamples : int,
  nShifts : int,
  rng : Random.gen
} -> StatsMvProb.mv_prob_result
```

`g01hb args` computes multivariate normal rectangle probabilities via Genz QMC ([`StatsMvProb.mvNormalCdf`](../../../stats/sig/STATS_MVPROB.md#val-mvnormalcdf)).

**Equivalents** NAG [`g01hb`](#val-g01hb) ([`nag_prob_multi_normal`](#val-nag_prob_multi_normal)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g01hb.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-g01hb.lower"></a>`lower` | `RealVector.vector` |  |
| <a name="fld-g01hb.upper"></a>`upper` | `RealVector.vector` |  |
| <a name="fld-g01hb.mean"></a>`mean` | `RealVector.vector` |  |
| <a name="fld-g01hb.cov"></a>`cov` | `Tensor.f64` |  |
| <a name="fld-g01hb.nsamples"></a>`nSamples` | `int` |  |
| <a name="fld-g01hb.nshifts"></a>`nShifts` | `int` |  |
| <a name="fld-g01hb.rng"></a>`rng` | `Random.gen` |  |

### <a name="val-nag_prob_multi_normal"></a>`nag_prob_multi_normal`

```sml
val nag_prob_multi_normal : {
  limits : StatsLimits.t,
  lower : RealVector.vector,
  upper : RealVector.vector,
  mean : RealVector.vector,
  cov : Tensor.f64,
  nSamples : int,
  nShifts : int,
  rng : Random.gen
} -> StatsMvProb.mv_prob_result
```

`nag_prob_multi_normal args` computes multivariate normal rectangle probabilities ([`g01hb`](#val-g01hb)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_prob_multi_normal.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nag_prob_multi_normal.lower"></a>`lower` | `RealVector.vector` |  |
| <a name="fld-nag_prob_multi_normal.upper"></a>`upper` | `RealVector.vector` |  |
| <a name="fld-nag_prob_multi_normal.mean"></a>`mean` | `RealVector.vector` |  |
| <a name="fld-nag_prob_multi_normal.cov"></a>`cov` | `Tensor.f64` |  |
| <a name="fld-nag_prob_multi_normal.nsamples"></a>`nSamples` | `int` |  |
| <a name="fld-nag_prob_multi_normal.nshifts"></a>`nShifts` | `int` |  |
| <a name="fld-nag_prob_multi_normal.rng"></a>`rng` | `Random.gen` |  |

### <a name="val-g01hc"></a>`g01hc`

```sml
val g01hc : {
  limits : StatsLimits.t,
  df : real,
  lower : RealVector.vector,
  upper : RealVector.vector,
  mean : RealVector.vector,
  scale : Tensor.f64,
  nSamples : int,
  nShifts : int,
  rng : Random.gen
} -> StatsMvProb.mv_prob_result
```

`g01hc args` computes multivariate Student-t rectangle probabilities via Genz-Bretz QMC ([`StatsMvProb.mvStudentTCdf`](../../../stats/sig/STATS_MVPROB.md#val-mvstudenttcdf)).

**Equivalents** NAG [`g01hc`](#val-g01hc) ([`nag_prob_multi_students_t`](#val-nag_prob_multi_students_t)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g01hc.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-g01hc.df"></a>`df` | `real` |  |
| <a name="fld-g01hc.lower"></a>`lower` | `RealVector.vector` |  |
| <a name="fld-g01hc.upper"></a>`upper` | `RealVector.vector` |  |
| <a name="fld-g01hc.mean"></a>`mean` | `RealVector.vector` |  |
| <a name="fld-g01hc.scale"></a>`scale` | `Tensor.f64` |  |
| <a name="fld-g01hc.nsamples"></a>`nSamples` | `int` |  |
| <a name="fld-g01hc.nshifts"></a>`nShifts` | `int` |  |
| <a name="fld-g01hc.rng"></a>`rng` | `Random.gen` |  |

### <a name="val-nag_prob_multi_students_t"></a>`nag_prob_multi_students_t`

```sml
val nag_prob_multi_students_t : {
  limits : StatsLimits.t,
  df : real,
  lower : RealVector.vector,
  upper : RealVector.vector,
  mean : RealVector.vector,
  scale : Tensor.f64,
  nSamples : int,
  nShifts : int,
  rng : Random.gen
} -> StatsMvProb.mv_prob_result
```

`nag_prob_multi_students_t args` computes multivariate Student-t rectangle probabilities ([`g01hc`](#val-g01hc)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_prob_multi_students_t.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nag_prob_multi_students_t.df"></a>`df` | `real` |  |
| <a name="fld-nag_prob_multi_students_t.lower"></a>`lower` | `RealVector.vector` |  |
| <a name="fld-nag_prob_multi_students_t.upper"></a>`upper` | `RealVector.vector` |  |
| <a name="fld-nag_prob_multi_students_t.mean"></a>`mean` | `RealVector.vector` |  |
| <a name="fld-nag_prob_multi_students_t.scale"></a>`scale` | `Tensor.f64` |  |
| <a name="fld-nag_prob_multi_students_t.nsamples"></a>`nSamples` | `int` |  |
| <a name="fld-nag_prob_multi_students_t.nshifts"></a>`nShifts` | `int` |  |
| <a name="fld-nag_prob_multi_students_t.rng"></a>`rng` | `Random.gen` |  |

### <a name="val-g01ja"></a>`g01ja`

```sml
val g01ja : {n : int option, a2 : real} -> real
```

`g01ja args` evaluates the exact Anderson-Darling upper-tail probability ([`StatsMvProb.andersonDarlingSf`](../../../stats/sig/STATS_MVPROB.md#val-andersondarlingsf)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g01ja.n"></a>`n` | `int option` |  |
| <a name="fld-g01ja.a2"></a>`a2` | `real` |  |

### <a name="val-nag_prob_anderson_darling"></a>`nag_prob_anderson_darling`

```sml
val nag_prob_anderson_darling : {n : int option, a2 : real} -> real
```

`nag_prob_anderson_darling args` evaluates the exact Anderson-Darling upper-tail probability ([`g01ja`](#val-g01ja)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_prob_anderson_darling.n"></a>`n` | `int option` |  |
| <a name="fld-nag_prob_anderson_darling.a2"></a>`a2` | `real` |  |

### <a name="val-g01na"></a>`g01na`

```sml
val g01na : {alternative : HypothesisTest.alternative} -> real vector -> {
  statistic : real, pValue : real, outlierIndex : int, outlierValue : real, alternative : HypothesisTest.alternative
}
```

`g01na opts xs` runs Grubbs' test for a single outlier ([`HypothesisTest.grubbsTest`](../../../stats/sig/HYPOTHESIS_TEST.md#val-grubbstest)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g01na.alternative"></a>`alternative` | `HypothesisTest.alternative` |  |

### <a name="val-nag_outlier_grubbs"></a>`nag_outlier_grubbs`

```sml
val nag_outlier_grubbs : {alternative : HypothesisTest.alternative} -> real vector -> {
  statistic : real, pValue : real, outlierIndex : int, outlierValue : real, alternative : HypothesisTest.alternative
}
```

`nag_outlier_grubbs opts xs` runs Grubbs' outlier test ([`g01na`](#val-g01na)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_outlier_grubbs.alternative"></a>`alternative` | `HypothesisTest.alternative` |  |

---

<sub>Generated by runedoc from lib/compat/nag/stats/nag\_g01\_sig.sml; do not edit.</sub>
