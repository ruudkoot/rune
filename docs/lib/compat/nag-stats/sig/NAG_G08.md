# signature NAG_G08

[NAG Compatibility: Statistics, Probability &amp; Time Series (G01-G22)](../README.md) &rsaquo; Mathematics &rsaquo; **NAG_G08**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 24 of 24 entries documented |
| Tests | not listed |
| Source | [lib/compat/nag/stats/nag\_g08\_sig.sml](../../../../../lib/compat/nag/stats/nag_g08_sig.sml) |

## Synopsis

```sml
signature NAG_G08
structure NagG08 :> NAG_G08
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NagG08`](../str/NagG08.md) | NAG Mark 31.1 Chapter G08 compatibility facade. | [lib/compat/nag/stats/nag\_g08.sml](../../../../../lib/compat/nag/stats/nag_g08.sml) |

NAG Mark 31.1 Chapter `G08` compatibility facade: sign, Wilcoxon, Mann-Whitney
U, Cochran's Q, Mood and Siegel-Tukey scale tests, exact 1-/2-sample KS,
Anderson-Darling, Kruskal-Wallis, Friedman, and runs tests.

**Equivalents** NAG Mark 31.1 `G08` ([`g08aa`](#val-g08aa), [`g08ag`](#val-g08ag), [`g08ah`](#val-g08ah), [`g08al`](#val-g08al),
[`g08ba`](#val-g08ba), [`g08bb`](#val-g08bb), [`g08ca`](#val-g08ca), [`g08cb`](#val-g08cb), [`g08cc`](#val-g08cc), [`g08cg`](#val-g08cg), [`g08da`](#val-g08da), [`g08db`](#val-g08db));
[`HypothesisTest`](../../../stats/str/HypothesisTest.md).

## Interface

<pre>
signature NAG_G08 =
sig
  val <a href="#val-g08aa">g08aa</a> : {<a href="#fld-g08aa.mu">mu</a> : real, <a href="#fld-g08aa.conflevel">confLevel</a> : real, <a href="#fld-g08aa.alternative">alternative</a> : HypothesisTest.alternative} -&gt; real vector -&gt; HypothesisTest.test_result
  val <a href="#val-nag_sign_test">nag_sign_test</a> : {<a href="#fld-nag_sign_test.mu">mu</a> : real, <a href="#fld-nag_sign_test.conflevel">confLevel</a> : real, <a href="#fld-nag_sign_test.alternative">alternative</a> : HypothesisTest.alternative} -&gt; real vector -&gt; HypothesisTest.test_result
  val <a href="#val-g08ag">g08ag</a> : {
    <a href="#fld-g08ag.mu">mu</a> : real, <a href="#fld-g08ag.conflevel">confLevel</a> : real, <a href="#fld-g08ag.alternative">alternative</a> : HypothesisTest.alternative, <a href="#fld-g08ag.exact">exact</a> : bool option, <a href="#fld-g08ag.correct">correct</a> : bool
  } -&gt; real vector -&gt; HypothesisTest.test_result
  val <a href="#val-nag_wilcoxon_test">nag_wilcoxon_test</a> : {
    <a href="#fld-nag_wilcoxon_test.mu">mu</a> : real, <a href="#fld-nag_wilcoxon_test.conflevel">confLevel</a> : real, <a href="#fld-nag_wilcoxon_test.alternative">alternative</a> : HypothesisTest.alternative, <a href="#fld-nag_wilcoxon_test.exact">exact</a> : bool option, <a href="#fld-nag_wilcoxon_test.correct">correct</a> : bool
  } -&gt; real vector -&gt; HypothesisTest.test_result
  val <a href="#val-g08ah">g08ah</a> : {
    <a href="#fld-g08ah.conflevel">confLevel</a> : real, <a href="#fld-g08ah.alternative">alternative</a> : HypothesisTest.alternative, <a href="#fld-g08ah.exact">exact</a> : bool option, <a href="#fld-g08ah.correct">correct</a> : bool
  } -&gt; real vector * real vector -&gt; HypothesisTest.test_result
  val <a href="#val-nag_mann_whitney">nag_mann_whitney</a> : {
    <a href="#fld-nag_mann_whitney.conflevel">confLevel</a> : real, <a href="#fld-nag_mann_whitney.alternative">alternative</a> : HypothesisTest.alternative, <a href="#fld-nag_mann_whitney.exact">exact</a> : bool option, <a href="#fld-nag_mann_whitney.correct">correct</a> : bool
  } -&gt; real vector * real vector -&gt; HypothesisTest.test_result
  val <a href="#val-g08al">g08al</a> : int vector vector -&gt; HypothesisTest.test_result
  val <a href="#val-nag_cochran_q">nag_cochran_q</a> : int vector vector -&gt; HypothesisTest.test_result
  val <a href="#val-g08ba">g08ba</a> : {<a href="#fld-g08ba.alternative">alternative</a> : HypothesisTest.alternative} -&gt; real vector * real vector -&gt; HypothesisTest.test_result
  val <a href="#val-nag_mood_scale">nag_mood_scale</a> : {<a href="#fld-nag_mood_scale.alternative">alternative</a> : HypothesisTest.alternative} -&gt; real vector * real vector -&gt; HypothesisTest.test_result
  val <a href="#val-g08bb">g08bb</a> : {<a href="#fld-g08bb.alternative">alternative</a> : HypothesisTest.alternative, <a href="#fld-g08bb.exact">exact</a> : bool option, <a href="#fld-g08bb.correct">correct</a> : bool} -&gt; real vector * real vector -&gt; HypothesisTest.test_result
  val <a href="#val-nag_siegel_tukey">nag_siegel_tukey</a> : {<a href="#fld-nag_siegel_tukey.alternative">alternative</a> : HypothesisTest.alternative, <a href="#fld-nag_siegel_tukey.exact">exact</a> : bool option, <a href="#fld-nag_siegel_tukey.correct">correct</a> : bool} -&gt; real vector * real vector -&gt; HypothesisTest.test_result
  val <a href="#val-g08ca">g08ca</a> : {<a href="#fld-g08ca.cdf">cdf</a> : real -&gt; real, <a href="#fld-g08ca.alternative">alternative</a> : HypothesisTest.alternative} -&gt; real vector -&gt; HypothesisTest.test_result
  val <a href="#val-nag_ks_1sample">nag_ks_1sample</a> : {<a href="#fld-nag_ks_1sample.cdf">cdf</a> : real -&gt; real, <a href="#fld-nag_ks_1sample.alternative">alternative</a> : HypothesisTest.alternative} -&gt; real vector -&gt; HypothesisTest.test_result
  val <a href="#val-g08cb">g08cb</a> : {<a href="#fld-g08cb.alternative">alternative</a> : HypothesisTest.alternative, <a href="#fld-g08cb.exact">exact</a> : bool option} -&gt; real vector * real vector -&gt; HypothesisTest.test_result
  val <a href="#val-nag_ks_2sample">nag_ks_2sample</a> : {<a href="#fld-nag_ks_2sample.alternative">alternative</a> : HypothesisTest.alternative, <a href="#fld-nag_ks_2sample.exact">exact</a> : bool option} -&gt; real vector * real vector -&gt; HypothesisTest.test_result
  val <a href="#val-g08cc">g08cc</a> : real vector -&gt; HypothesisTest.test_result
  val <a href="#val-nag_anderson_darling">nag_anderson_darling</a> : real vector -&gt; HypothesisTest.test_result
  val <a href="#val-g08cg">g08cg</a> : real vector vector -&gt; HypothesisTest.test_result
  val <a href="#val-nag_kruskal_wallis">nag_kruskal_wallis</a> : real vector vector -&gt; HypothesisTest.test_result
  val <a href="#val-g08da">g08da</a> : real vector vector -&gt; HypothesisTest.test_result
  val <a href="#val-nag_friedman_test">nag_friedman_test</a> : real vector vector -&gt; HypothesisTest.test_result
  val <a href="#val-g08db">g08db</a> : {<a href="#fld-g08db.alternative">alternative</a> : HypothesisTest.alternative} -&gt; real vector -&gt; HypothesisTest.test_result
  val <a href="#val-nag_runs_test">nag_runs_test</a> : {<a href="#fld-nag_runs_test.alternative">alternative</a> : HypothesisTest.alternative} -&gt; real vector -&gt; HypothesisTest.test_result
end
</pre>

### <a name="val-g08aa"></a>`g08aa`

```sml
val g08aa : {mu : real, confLevel : real, alternative : HypothesisTest.alternative} -> real vector -> HypothesisTest.test_result
```

`g08aa opts xs` performs the exact binomial sign test ([`HypothesisTest.signTest`](../../../stats/sig/HYPOTHESIS_TEST.md#val-signtest)).

**Equivalents** NAG [`g08aa`](#val-g08aa) ([`nag_sign_test`](#val-nag_sign_test)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g08aa.mu"></a>`mu` | `real` |  |
| <a name="fld-g08aa.conflevel"></a>`confLevel` | `real` |  |
| <a name="fld-g08aa.alternative"></a>`alternative` | `HypothesisTest.alternative` |  |

### <a name="val-nag_sign_test"></a>`nag_sign_test`

```sml
val nag_sign_test : {mu : real, confLevel : real, alternative : HypothesisTest.alternative} -> real vector -> HypothesisTest.test_result
```

`nag_sign_test opts xs` performs the exact sign test ([`g08aa`](#val-g08aa)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_sign_test.mu"></a>`mu` | `real` |  |
| <a name="fld-nag_sign_test.conflevel"></a>`confLevel` | `real` |  |
| <a name="fld-nag_sign_test.alternative"></a>`alternative` | `HypothesisTest.alternative` |  |

### <a name="val-g08ag"></a>`g08ag`

```sml
val g08ag : {
  mu : real, confLevel : real, alternative : HypothesisTest.alternative, exact : bool option, correct : bool
} -> real vector -> HypothesisTest.test_result
```

`g08ag opts xs` performs the Wilcoxon signed-rank test ([`HypothesisTest.wilcoxonSignedRank`](../../../stats/sig/HYPOTHESIS_TEST.md#val-wilcoxonsignedrank)).

**Equivalents** NAG [`g08ag`](#val-g08ag) ([`nag_wilcoxon_test`](#val-nag_wilcoxon_test)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g08ag.mu"></a>`mu` | `real` |  |
| <a name="fld-g08ag.conflevel"></a>`confLevel` | `real` |  |
| <a name="fld-g08ag.alternative"></a>`alternative` | `HypothesisTest.alternative` |  |
| <a name="fld-g08ag.exact"></a>`exact` | `bool option` |  |
| <a name="fld-g08ag.correct"></a>`correct` | `bool` |  |

### <a name="val-nag_wilcoxon_test"></a>`nag_wilcoxon_test`

```sml
val nag_wilcoxon_test : {
  mu : real, confLevel : real, alternative : HypothesisTest.alternative, exact : bool option, correct : bool
} -> real vector -> HypothesisTest.test_result
```

`nag_wilcoxon_test opts xs` performs the Wilcoxon signed-rank test ([`g08ag`](#val-g08ag)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_wilcoxon_test.mu"></a>`mu` | `real` |  |
| <a name="fld-nag_wilcoxon_test.conflevel"></a>`confLevel` | `real` |  |
| <a name="fld-nag_wilcoxon_test.alternative"></a>`alternative` | `HypothesisTest.alternative` |  |
| <a name="fld-nag_wilcoxon_test.exact"></a>`exact` | `bool option` |  |
| <a name="fld-nag_wilcoxon_test.correct"></a>`correct` | `bool` |  |

### <a name="val-g08ah"></a>`g08ah`

```sml
val g08ah : {
  confLevel : real, alternative : HypothesisTest.alternative, exact : bool option, correct : bool
} -> real vector * real vector -> HypothesisTest.test_result
```

`g08ah opts samples` performs the Mann-Whitney U test ([`HypothesisTest.mannWhitneyU`](../../../stats/sig/HYPOTHESIS_TEST.md#val-mannwhitneyu)).

**Equivalents** NAG [`g08ah`](#val-g08ah) ([`nag_mann_whitney`](#val-nag_mann_whitney)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g08ah.conflevel"></a>`confLevel` | `real` |  |
| <a name="fld-g08ah.alternative"></a>`alternative` | `HypothesisTest.alternative` |  |
| <a name="fld-g08ah.exact"></a>`exact` | `bool option` |  |
| <a name="fld-g08ah.correct"></a>`correct` | `bool` |  |

### <a name="val-nag_mann_whitney"></a>`nag_mann_whitney`

```sml
val nag_mann_whitney : {
  confLevel : real, alternative : HypothesisTest.alternative, exact : bool option, correct : bool
} -> real vector * real vector -> HypothesisTest.test_result
```

`nag_mann_whitney opts samples` performs the Mann-Whitney U test ([`g08ah`](#val-g08ah)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_mann_whitney.conflevel"></a>`confLevel` | `real` |  |
| <a name="fld-nag_mann_whitney.alternative"></a>`alternative` | `HypothesisTest.alternative` |  |
| <a name="fld-nag_mann_whitney.exact"></a>`exact` | `bool option` |  |
| <a name="fld-nag_mann_whitney.correct"></a>`correct` | `bool` |  |

### <a name="val-g08al"></a>`g08al`

```sml
val g08al : int vector vector -> HypothesisTest.test_result
```

`g08al blocks` performs Cochran's Q test for matched binary treatments ([`HypothesisTest.cochranQTest`](../../../stats/sig/HYPOTHESIS_TEST.md#val-cochranqtest)).

### <a name="val-nag_cochran_q"></a>`nag_cochran_q`

```sml
val nag_cochran_q : int vector vector -> HypothesisTest.test_result
```

`nag_cochran_q blocks` performs Cochran's Q test ([`g08al`](#val-g08al)).

### <a name="val-g08ba"></a>`g08ba`

```sml
val g08ba : {alternative : HypothesisTest.alternative} -> real vector * real vector -> HypothesisTest.test_result
```

`g08ba opts samples` performs Mood's two-sample rank scale test ([`HypothesisTest.moodScaleTest`](../../../stats/sig/HYPOTHESIS_TEST.md#val-moodscaletest)).

**Equivalents** NAG [`g08ba`](#val-g08ba) ([`nag_mood_scale`](#val-nag_mood_scale)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g08ba.alternative"></a>`alternative` | `HypothesisTest.alternative` |  |

### <a name="val-nag_mood_scale"></a>`nag_mood_scale`

```sml
val nag_mood_scale : {alternative : HypothesisTest.alternative} -> real vector * real vector -> HypothesisTest.test_result
```

`nag_mood_scale opts samples` performs Mood's scale test ([`g08ba`](#val-g08ba)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_mood_scale.alternative"></a>`alternative` | `HypothesisTest.alternative` |  |

### <a name="val-g08bb"></a>`g08bb`

```sml
val g08bb : {alternative : HypothesisTest.alternative, exact : bool option, correct : bool} -> real vector * real vector -> HypothesisTest.test_result
```

`g08bb opts samples` performs the Siegel-Tukey rank scale test ([`HypothesisTest.siegelTukeyTest`](../../../stats/sig/HYPOTHESIS_TEST.md#val-siegeltukeytest)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g08bb.alternative"></a>`alternative` | `HypothesisTest.alternative` |  |
| <a name="fld-g08bb.exact"></a>`exact` | `bool option` |  |
| <a name="fld-g08bb.correct"></a>`correct` | `bool` |  |

### <a name="val-nag_siegel_tukey"></a>`nag_siegel_tukey`

```sml
val nag_siegel_tukey : {alternative : HypothesisTest.alternative, exact : bool option, correct : bool} -> real vector * real vector -> HypothesisTest.test_result
```

`nag_siegel_tukey opts samples` performs the Siegel-Tukey scale test ([`g08bb`](#val-g08bb)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_siegel_tukey.alternative"></a>`alternative` | `HypothesisTest.alternative` |  |
| <a name="fld-nag_siegel_tukey.exact"></a>`exact` | `bool option` |  |
| <a name="fld-nag_siegel_tukey.correct"></a>`correct` | `bool` |  |

### <a name="val-g08ca"></a>`g08ca`

```sml
val g08ca : {cdf : real -> real, alternative : HypothesisTest.alternative} -> real vector -> HypothesisTest.test_result
```

`g08ca opts xs` performs the exact one-sample Kolmogorov-Smirnov test ([`HypothesisTest.ksTest1Sample`](../../../stats/sig/HYPOTHESIS_TEST.md#val-kstest1sample)).

**Equivalents** NAG [`g08ca`](#val-g08ca) ([`nag_ks_1sample`](#val-nag_ks_1sample)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g08ca.cdf"></a>`cdf` | `real -> real` |  |
| <a name="fld-g08ca.alternative"></a>`alternative` | `HypothesisTest.alternative` |  |

### <a name="val-nag_ks_1sample"></a>`nag_ks_1sample`

```sml
val nag_ks_1sample : {cdf : real -> real, alternative : HypothesisTest.alternative} -> real vector -> HypothesisTest.test_result
```

`nag_ks_1sample opts xs` performs the one-sample KS test ([`g08ca`](#val-g08ca)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_ks_1sample.cdf"></a>`cdf` | `real -> real` |  |
| <a name="fld-nag_ks_1sample.alternative"></a>`alternative` | `HypothesisTest.alternative` |  |

### <a name="val-g08cb"></a>`g08cb`

```sml
val g08cb : {alternative : HypothesisTest.alternative, exact : bool option} -> real vector * real vector -> HypothesisTest.test_result
```

`g08cb opts samples` performs the two-sample Kolmogorov-Smirnov test ([`HypothesisTest.ksTest2Sample`](../../../stats/sig/HYPOTHESIS_TEST.md#val-kstest2sample)).

**Equivalents** NAG [`g08cb`](#val-g08cb) ([`nag_ks_2sample`](#val-nag_ks_2sample)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g08cb.alternative"></a>`alternative` | `HypothesisTest.alternative` |  |
| <a name="fld-g08cb.exact"></a>`exact` | `bool option` |  |

### <a name="val-nag_ks_2sample"></a>`nag_ks_2sample`

```sml
val nag_ks_2sample : {alternative : HypothesisTest.alternative, exact : bool option} -> real vector * real vector -> HypothesisTest.test_result
```

`nag_ks_2sample opts samples` performs the two-sample KS test ([`g08cb`](#val-g08cb)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_ks_2sample.alternative"></a>`alternative` | `HypothesisTest.alternative` |  |
| <a name="fld-nag_ks_2sample.exact"></a>`exact` | `bool option` |  |

### <a name="val-g08cc"></a>`g08cc`

```sml
val g08cc : real vector -> HypothesisTest.test_result
```

`g08cc xs` performs the Anderson-Darling normality test ([`HypothesisTest.andersonDarling`](../../../stats/sig/HYPOTHESIS_TEST.md#val-andersondarling)).

### <a name="val-nag_anderson_darling"></a>`nag_anderson_darling`

```sml
val nag_anderson_darling : real vector -> HypothesisTest.test_result
```

`nag_anderson_darling xs` performs the Anderson-Darling normality test ([`g08cc`](#val-g08cc)).

### <a name="val-g08cg"></a>`g08cg`

```sml
val g08cg : real vector vector -> HypothesisTest.test_result
```

`g08cg groups` performs the Kruskal-Wallis rank-sum test ([`HypothesisTest.kruskalWallis`](../../../stats/sig/HYPOTHESIS_TEST.md#val-kruskalwallis)).

**Equivalents** NAG [`g08cg`](#val-g08cg) ([`nag_kruskal_wallis`](#val-nag_kruskal_wallis)).

### <a name="val-nag_kruskal_wallis"></a>`nag_kruskal_wallis`

```sml
val nag_kruskal_wallis : real vector vector -> HypothesisTest.test_result
```

`nag_kruskal_wallis groups` performs the Kruskal-Wallis test ([`g08cg`](#val-g08cg)).

### <a name="val-g08da"></a>`g08da`

```sml
val g08da : real vector vector -> HypothesisTest.test_result
```

`g08da blocks` performs Friedman's rank-sum test ([`HypothesisTest.friedmanTest`](../../../stats/sig/HYPOTHESIS_TEST.md#val-friedmantest)).

**Equivalents** NAG [`g08da`](#val-g08da) ([`nag_friedman_test`](#val-nag_friedman_test)).

### <a name="val-nag_friedman_test"></a>`nag_friedman_test`

```sml
val nag_friedman_test : real vector vector -> HypothesisTest.test_result
```

`nag_friedman_test blocks` performs Friedman's rank-sum test ([`g08da`](#val-g08da)).

### <a name="val-g08db"></a>`g08db`

```sml
val g08db : {alternative : HypothesisTest.alternative} -> real vector -> HypothesisTest.test_result
```

`g08db opts xs` performs the Wald-Wolfowitz runs test ([`HypothesisTest.runsTest`](../../../stats/sig/HYPOTHESIS_TEST.md#val-runstest)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g08db.alternative"></a>`alternative` | `HypothesisTest.alternative` |  |

### <a name="val-nag_runs_test"></a>`nag_runs_test`

```sml
val nag_runs_test : {alternative : HypothesisTest.alternative} -> real vector -> HypothesisTest.test_result
```

`nag_runs_test opts xs` performs the Wald-Wolfowitz runs test ([`g08db`](#val-g08db)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_runs_test.alternative"></a>`alternative` | `HypothesisTest.alternative` |  |

---

<sub>Generated by runedoc from lib/compat/nag/stats/nag\_g08\_sig.sml; do not edit.</sub>
