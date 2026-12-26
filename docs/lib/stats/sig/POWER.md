# signature POWER

[Statistical Modeling, Econometrics, Survival, Time Series &amp; Bayesian Inference](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **POWER**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 20 of 20 entries documented |
| Tests | not listed |
| Source | [lib/stats/power\_sig.sml](../../../../lib/stats/power_sig.sml) |

## Synopsis

```sml
signature POWER
structure Power :> POWER
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Power`](../str/Power.md) | Effect-size estimators and exact noncentral power and sample-size solvers. | [lib/stats/power.sml](../../../../lib/stats/power.sml) |

Effect-size estimators (Cohen's d, Hedges' g, Glass's delta, eta^2, omega^2,
Cramer's V, Cohen's h, odds ratio) and exact noncentral power and sample-size
solvers for t, proportion, ANOVA, chi-square, and correlation tests.

## Contents

[Effect-Size Estimators](#effect-size-estimators) &middot;
[Exact Noncentral Power &amp; Sample-Size Solvers](#exact-noncentral-power--sample-size-solvers)

## Interface

<pre>
signature POWER =
sig
  datatype <a href="#type-t_test_kind">t_test_kind</a> =
      <a href="#con-onesamplet">OneSampleT</a>
    | <a href="#con-twosamplet">TwoSampleT</a>
    | <a href="#con-pairedt">PairedT</a>
  val <a href="#val-cohensd">cohensD</a> : real vector * real vector -&gt; real
  val <a href="#val-hedgesg">hedgesG</a> : real vector * real vector -&gt; real
  val <a href="#val-glassdelta">glassDelta</a> : real vector * real vector -&gt; real
  val <a href="#val-etasquared">etaSquared</a> : {<a href="#fld-etasquared.sseffect">ssEffect</a> : real, <a href="#fld-etasquared.sstotal">ssTotal</a> : real} -&gt; real
  val <a href="#val-partialetasquared">partialEtaSquared</a> : {<a href="#fld-partialetasquared.sseffect">ssEffect</a> : real, <a href="#fld-partialetasquared.sserror">ssError</a> : real} -&gt; real
  val <a href="#val-omegasquared">omegaSquared</a> : {<a href="#fld-omegasquared.sseffect">ssEffect</a> : real, <a href="#fld-omegasquared.dfeffect">dfEffect</a> : real, <a href="#fld-omegasquared.mserror">msError</a> : real, <a href="#fld-omegasquared.sstotal">ssTotal</a> : real} -&gt; real
  val <a href="#val-cramersv">cramersV</a> : int vector vector -&gt; real
  val <a href="#val-cohensh">cohensH</a> : real * real -&gt; real
  val <a href="#val-oddsratio">oddsRatio</a> : (int * int) * (int * int) -&gt; real
  val <a href="#val-powerttest">powerTTest</a> : {<a href="#fld-powerttest.kind">kind</a> : t_test_kind, <a href="#fld-powerttest.n">n</a> : real, <a href="#fld-powerttest.delta">delta</a> : real, <a href="#fld-powerttest.sd">sd</a> : real, <a href="#fld-powerttest.alpha">alpha</a> : real, <a href="#fld-powerttest.alternative">alternative</a> : HypothesisTest.alternative} -&gt; real
  val <a href="#val-samplesizettest">sampleSizeTTest</a> : {<a href="#fld-samplesizettest.kind">kind</a> : t_test_kind, <a href="#fld-samplesizettest.power">power</a> : real, <a href="#fld-samplesizettest.delta">delta</a> : real, <a href="#fld-samplesizettest.sd">sd</a> : real, <a href="#fld-samplesizettest.alpha">alpha</a> : real, <a href="#fld-samplesizettest.alternative">alternative</a> : HypothesisTest.alternative} -&gt; real
  val <a href="#val-powerproptest">powerPropTest</a> : {<a href="#fld-powerproptest.n">n</a> : real, <a href="#fld-powerproptest.p1">p1</a> : real, <a href="#fld-powerproptest.p2">p2</a> : real, <a href="#fld-powerproptest.alpha">alpha</a> : real, <a href="#fld-powerproptest.alternative">alternative</a> : HypothesisTest.alternative} -&gt; real
  val <a href="#val-samplesizeproptest">sampleSizePropTest</a> : {<a href="#fld-samplesizeproptest.power">power</a> : real, <a href="#fld-samplesizeproptest.p1">p1</a> : real, <a href="#fld-samplesizeproptest.p2">p2</a> : real, <a href="#fld-samplesizeproptest.alpha">alpha</a> : real, <a href="#fld-samplesizeproptest.alternative">alternative</a> : HypothesisTest.alternative} -&gt; real
  val <a href="#val-poweranova">powerAnova</a> : {<a href="#fld-poweranova.k">k</a> : int, <a href="#fld-poweranova.npergroup">nPerGroup</a> : real, <a href="#fld-poweranova.feffect">fEffect</a> : real, <a href="#fld-poweranova.alpha">alpha</a> : real} -&gt; real
  val <a href="#val-samplesizeanova">sampleSizeAnova</a> : {<a href="#fld-samplesizeanova.k">k</a> : int, <a href="#fld-samplesizeanova.power">power</a> : real, <a href="#fld-samplesizeanova.feffect">fEffect</a> : real, <a href="#fld-samplesizeanova.alpha">alpha</a> : real} -&gt; real
  val <a href="#val-powerchisq">powerChiSq</a> : {<a href="#fld-powerchisq.w">w</a> : real, <a href="#fld-powerchisq.n">n</a> : real, <a href="#fld-powerchisq.df">df</a> : real, <a href="#fld-powerchisq.alpha">alpha</a> : real} -&gt; real
  val <a href="#val-samplesizechisq">sampleSizeChiSq</a> : {<a href="#fld-samplesizechisq.w">w</a> : real, <a href="#fld-samplesizechisq.power">power</a> : real, <a href="#fld-samplesizechisq.df">df</a> : real, <a href="#fld-samplesizechisq.alpha">alpha</a> : real} -&gt; real
  val <a href="#val-powercorrelation">powerCorrelation</a> : {<a href="#fld-powercorrelation.r">r</a> : real, <a href="#fld-powercorrelation.n">n</a> : real, <a href="#fld-powercorrelation.alpha">alpha</a> : real, <a href="#fld-powercorrelation.alternative">alternative</a> : HypothesisTest.alternative} -&gt; real
  val <a href="#val-samplesizecorrelation">sampleSizeCorrelation</a> : {<a href="#fld-samplesizecorrelation.r">r</a> : real, <a href="#fld-samplesizecorrelation.power">power</a> : real, <a href="#fld-samplesizecorrelation.alpha">alpha</a> : real, <a href="#fld-samplesizecorrelation.alternative">alternative</a> : HypothesisTest.alternative} -&gt; real
end
</pre>

### <a name="type-t_test_kind"></a>`t_test_kind`

```sml
datatype t_test_kind =
    OneSampleT
  | TwoSampleT
  | PairedT
```

Design variant for t-test power and sample-size calculations.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-onesamplet"></a>`OneSampleT` |  | One-sample t-test (`df = n - 1`, `ncp = sqrt(n) * delta / sd`). |
| <a name="con-twosamplet"></a>`TwoSampleT` |  | Balanced two-sample t-test with `n` per group (`df = 2*(n - 1)`). |
| <a name="con-pairedt"></a>`PairedT` |  | Paired-sample t-test (`df = n - 1`, `ncp = sqrt(n) * delta / sd`). |

## Effect-Size Estimators

### <a name="val-cohensd"></a>`cohensD`

```sml
val cohensD : real vector * real vector -> real
```

`cohensD (xs, ys)` computes the pooled-SD standardized mean difference `(mean xs - mean ys) / s_pooled`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if either sample has `< 2` points, pooled SD is 0, or inputs are non-finite.

**Example** `Real.abs (cohensD (Vector.fromList [2.0, 4.0, 6.0], Vector.fromList [0.0, 2.0, 4.0]) - 1.0) < 1.0e~12`

### <a name="val-hedgesg"></a>`hedgesG`

```sml
val hedgesG : real vector * real vector -> real
```

`hedgesG (xs, ys)` computes Hedges' exact small-sample bias-corrected standardized mean difference.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if either sample has `< 2` points, pooled SD is 0, or inputs are non-finite.

### <a name="val-glassdelta"></a>`glassDelta`

```sml
val glassDelta : real vector * real vector -> real
```

`glassDelta (treatment, control)` computes Glass's delta `(mean treatment - mean control) / sd control`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `treatment` is empty, `control` has `< 2` points or zero SD, or inputs are non-finite.

### <a name="val-etasquared"></a>`etaSquared`

```sml
val etaSquared : {ssEffect : real, ssTotal : real} -> real
```

`etaSquared {ssEffect, ssTotal}` computes `ssEffect / ssTotal`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `ssTotal <= 0`, `ssEffect < 0`, or inputs are non-finite.

**Example** `Real.abs (etaSquared {ssEffect = 3.0, ssTotal = 12.0} - 0.25) < 1.0e~14`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-etasquared.sseffect"></a>`ssEffect` | `real` |  |
| <a name="fld-etasquared.sstotal"></a>`ssTotal` | `real` |  |

### <a name="val-partialetasquared"></a>`partialEtaSquared`

```sml
val partialEtaSquared : {ssEffect : real, ssError : real} -> real
```

`partialEtaSquared {ssEffect, ssError}` computes `ssEffect / (ssEffect + ssError)`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `ssEffect < 0`, `ssError < 0`, their sum is 0, or inputs are non-finite.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-partialetasquared.sseffect"></a>`ssEffect` | `real` |  |
| <a name="fld-partialetasquared.sserror"></a>`ssError` | `real` |  |

### <a name="val-omegasquared"></a>`omegaSquared`

```sml
val omegaSquared : {ssEffect : real, dfEffect : real, msError : real, ssTotal : real} -> real
```

`omegaSquared {ssEffect, dfEffect, msError, ssTotal}` computes Hays' unbiased variance-accounted-for `omega^2`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if inputs are invalid, non-finite, or `ssTotal + msError <= 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-omegasquared.sseffect"></a>`ssEffect` | `real` |  |
| <a name="fld-omegasquared.dfeffect"></a>`dfEffect` | `real` |  |
| <a name="fld-omegasquared.mserror"></a>`msError` | `real` |  |
| <a name="fld-omegasquared.sstotal"></a>`ssTotal` | `real` |  |

### <a name="val-cramersv"></a>`cramersV`

```sml
val cramersV : int vector vector -> real
```

`cramersV table` computes Cramer's V association measure on an `r x c` count table.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `table` is smaller than `2 x 2`, ragged, negative, or has zero marginals.

### <a name="val-cohensh"></a>`cohensH`

```sml
val cohensH : real * real -> real
```

`cohensH (p1, p2)` computes Cohen's arcsine effect size `2 * asin(sqrt p1) - 2 * asin(sqrt p2)`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `p1` or `p2` is non-finite or outside `[0, 1]`.

**Example** `Real.abs (cohensH (0.5, 0.5)) < 1.0e~15`

### <a name="val-oddsratio"></a>`oddsRatio`

```sml
val oddsRatio : (int * int) * (int * int) -> real
```

`oddsRatio ((a, b), (c, d))` computes the sample odds ratio `(a * d) / (b * c)` for a 2x2 table.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if any cell count is negative or `b * c = 0` when `a * d = 0`.

## Exact Noncentral Power &amp; Sample-Size Solvers

### <a name="val-powerttest"></a>`powerTTest`

```sml
val powerTTest : {kind : t_test_kind, n : real, delta : real, sd : real, alpha : real, alternative : HypothesisTest.alternative} -> real
```

`powerTTest spec` computes exact noncentral-t statistical power in `[0, 1]`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `n <= 1`, `sd <= 0`, `alpha` is outside `(0, 1)`, or `delta` is non-finite.

**Example** `Real.abs (powerTTest {kind = TwoSampleT, n = 20.0, delta = 0.5, sd = 1.0, alpha = 0.05, alternative = HypothesisTest.TwoSided} - 0.337939) < 1.0e~5`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-powerttest.kind"></a>`kind` | `t_test_kind` |  |
| <a name="fld-powerttest.n"></a>`n` | `real` |  |
| <a name="fld-powerttest.delta"></a>`delta` | `real` |  |
| <a name="fld-powerttest.sd"></a>`sd` | `real` |  |
| <a name="fld-powerttest.alpha"></a>`alpha` | `real` |  |
| <a name="fld-powerttest.alternative"></a>`alternative` | `HypothesisTest.alternative` |  |

### <a name="val-samplesizettest"></a>`sampleSizeTTest`

```sml
val sampleSizeTTest : {kind : t_test_kind, power : real, delta : real, sd : real, alpha : real, alternative : HypothesisTest.alternative} -> real
```

`sampleSizeTTest spec` solves for sample size `n` (per group for [`TwoSampleT`](#con-twosamplet)) achieving target `#power spec`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if parameters are invalid, `delta` is in the wrong direction, or root-finding fails.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-samplesizettest.kind"></a>`kind` | `t_test_kind` |  |
| <a name="fld-samplesizettest.power"></a>`power` | `real` |  |
| <a name="fld-samplesizettest.delta"></a>`delta` | `real` |  |
| <a name="fld-samplesizettest.sd"></a>`sd` | `real` |  |
| <a name="fld-samplesizettest.alpha"></a>`alpha` | `real` |  |
| <a name="fld-samplesizettest.alternative"></a>`alternative` | `HypothesisTest.alternative` |  |

### <a name="val-powerproptest"></a>`powerPropTest`

```sml
val powerPropTest : {n : real, p1 : real, p2 : real, alpha : real, alternative : HypothesisTest.alternative} -> real
```

`powerPropTest spec` computes two-sample proportion test power for `n` observations per group.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `n <= 0`, `p1`/`p2` are outside `(0, 1)`, or `alpha` is outside `(0, 1)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-powerproptest.n"></a>`n` | `real` |  |
| <a name="fld-powerproptest.p1"></a>`p1` | `real` |  |
| <a name="fld-powerproptest.p2"></a>`p2` | `real` |  |
| <a name="fld-powerproptest.alpha"></a>`alpha` | `real` |  |
| <a name="fld-powerproptest.alternative"></a>`alternative` | `HypothesisTest.alternative` |  |

### <a name="val-samplesizeproptest"></a>`sampleSizePropTest`

```sml
val sampleSizePropTest : {power : real, p1 : real, p2 : real, alpha : real, alternative : HypothesisTest.alternative} -> real
```

`sampleSizePropTest spec` solves for per-group sample size `n` achieving target `#power spec`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if parameters are invalid, `p1 = p2`, or root-finding fails.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-samplesizeproptest.power"></a>`power` | `real` |  |
| <a name="fld-samplesizeproptest.p1"></a>`p1` | `real` |  |
| <a name="fld-samplesizeproptest.p2"></a>`p2` | `real` |  |
| <a name="fld-samplesizeproptest.alpha"></a>`alpha` | `real` |  |
| <a name="fld-samplesizeproptest.alternative"></a>`alternative` | `HypothesisTest.alternative` |  |

### <a name="val-poweranova"></a>`powerAnova`

```sml
val powerAnova : {k : int, nPerGroup : real, fEffect : real, alpha : real} -> real
```

`powerAnova spec` computes exact noncentral-F power for balanced `k`\-group one-way ANOVA with effect size `f = sigma_between / sigma_within`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `k < 2`, `nPerGroup <= 1`, `fEffect < 0`, or `alpha` is outside `(0, 1)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-poweranova.k"></a>`k` | `int` |  |
| <a name="fld-poweranova.npergroup"></a>`nPerGroup` | `real` |  |
| <a name="fld-poweranova.feffect"></a>`fEffect` | `real` |  |
| <a name="fld-poweranova.alpha"></a>`alpha` | `real` |  |

### <a name="val-samplesizeanova"></a>`sampleSizeAnova`

```sml
val sampleSizeAnova : {k : int, power : real, fEffect : real, alpha : real} -> real
```

`sampleSizeAnova spec` solves for per-group sample size `nPerGroup` achieving target `#power spec`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `k < 2`, `fEffect <= 0`, `power` or `alpha` is outside `(0, 1)`, or root-finding fails.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-samplesizeanova.k"></a>`k` | `int` |  |
| <a name="fld-samplesizeanova.power"></a>`power` | `real` |  |
| <a name="fld-samplesizeanova.feffect"></a>`fEffect` | `real` |  |
| <a name="fld-samplesizeanova.alpha"></a>`alpha` | `real` |  |

### <a name="val-powerchisq"></a>`powerChiSq`

```sml
val powerChiSq : {w : real, n : real, df : real, alpha : real} -> real
```

`powerChiSq spec` computes exact noncentral chi-square power for Cohen's `w` and total sample size `n`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `n <= 0`, `df <= 0`, `w < 0`, or `alpha` is outside `(0, 1)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-powerchisq.w"></a>`w` | `real` |  |
| <a name="fld-powerchisq.n"></a>`n` | `real` |  |
| <a name="fld-powerchisq.df"></a>`df` | `real` |  |
| <a name="fld-powerchisq.alpha"></a>`alpha` | `real` |  |

### <a name="val-samplesizechisq"></a>`sampleSizeChiSq`

```sml
val sampleSizeChiSq : {w : real, power : real, df : real, alpha : real} -> real
```

`sampleSizeChiSq spec` solves for total sample size `n` achieving target `#power spec` in a chi-square test.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `w <= 0`, `df <= 0`, `power` or `alpha` is outside `(0, 1)`, or root-finding fails.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-samplesizechisq.w"></a>`w` | `real` |  |
| <a name="fld-samplesizechisq.power"></a>`power` | `real` |  |
| <a name="fld-samplesizechisq.df"></a>`df` | `real` |  |
| <a name="fld-samplesizechisq.alpha"></a>`alpha` | `real` |  |

### <a name="val-powercorrelation"></a>`powerCorrelation`

```sml
val powerCorrelation : {r : real, n : real, alpha : real, alternative : HypothesisTest.alternative} -> real
```

`powerCorrelation spec` computes Pearson correlation test power via Fisher-z transformation and exact t critical threshold.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `n <= 3`, `|r| >= 1`, or `alpha` is outside `(0, 1)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-powercorrelation.r"></a>`r` | `real` |  |
| <a name="fld-powercorrelation.n"></a>`n` | `real` |  |
| <a name="fld-powercorrelation.alpha"></a>`alpha` | `real` |  |
| <a name="fld-powercorrelation.alternative"></a>`alternative` | `HypothesisTest.alternative` |  |

### <a name="val-samplesizecorrelation"></a>`sampleSizeCorrelation`

```sml
val sampleSizeCorrelation : {r : real, power : real, alpha : real, alternative : HypothesisTest.alternative} -> real
```

`sampleSizeCorrelation spec` solves for sample size `n` achieving target `#power spec` for correlation `r`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `|r| >= 1`, `r = 0`, `power` or `alpha` is outside `(0, 1)`, or root-finding fails.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-samplesizecorrelation.r"></a>`r` | `real` |  |
| <a name="fld-samplesizecorrelation.power"></a>`power` | `real` |  |
| <a name="fld-samplesizecorrelation.alpha"></a>`alpha` | `real` |  |
| <a name="fld-samplesizecorrelation.alternative"></a>`alternative` | `HypothesisTest.alternative` |  |

---

<sub>Generated by runedoc from lib/stats/power\_sig.sml; do not edit.</sub>
