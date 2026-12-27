# signature RESAMPLE

[Statistical Modeling, Econometrics, Survival, Time Series &amp; Bayesian Inference](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **RESAMPLE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/stats/resample\_sig.sml](../../../../lib/stats/resample_sig.sml) |

## Synopsis

```sml
signature RESAMPLE
structure Resample :> RESAMPLE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Resample`](../str/Resample.md) | Non-parametric, block, and parametric bootstrap resampling, percentile/basic/ normal/studentized/BCa confidence intervals, jackknife estimation, and exact or Monte Carlo permutation tests. | [lib/stats/resample.sml](../../../../lib/stats/resample.sml) |

Non-parametric, block, and parametric bootstrap resampling, percentile/basic/
normal/studentized/BCa confidence intervals, jackknife estimation, and exact
or Monte Carlo permutation tests.

## Interface

<pre>
signature RESAMPLE =
sig
  datatype <a href="#type-boot_ci_kind">boot_ci_kind</a> =
      <a href="#con-cipercentile">CiPercentile</a>
    | <a href="#con-cibasic">CiBasic</a>
    | <a href="#con-cinormal">CiNormal</a>
    | <a href="#con-cistudentized">CiStudentized</a>
    | <a href="#con-cibca">CiBca</a>
  type <a href="#type-boot_result">boot_result</a> = {
    <a href="#fld-boot_result.estimate">estimate</a> : real,
    <a href="#fld-boot_result.replicates">replicates</a> : RealVector.vector,
    <a href="#fld-boot_result.bias">bias</a> : real,
    <a href="#fld-boot_result.se">se</a> : real
  }
  type <a href="#type-jackknife_result">jackknife_result</a> = {
    <a href="#fld-jackknife_result.estimate">estimate</a> : real,
    <a href="#fld-jackknife_result.leaveoneout">leaveOneOut</a> : RealVector.vector,
    <a href="#fld-jackknife_result.bias">bias</a> : real,
    <a href="#fld-jackknife_result.se">se</a> : real,
    <a href="#fld-jackknife_result.pseudovalues">pseudoValues</a> : RealVector.vector
  }
  val <a href="#val-bootstrap">bootstrap</a> : {<a href="#fld-bootstrap.nresamples">nResamples</a> : int, <a href="#fld-bootstrap.seed">seed</a> : Word64.word} -&gt; (RealVector.vector -&gt; real) -&gt; RealVector.vector -&gt; boot_result
  val <a href="#val-bootstrapci">bootstrapCi</a> : {<a href="#fld-bootstrapci.kind">kind</a> : boot_ci_kind, <a href="#fld-bootstrapci.conflevel">confLevel</a> : real} -&gt; (RealVector.vector -&gt; real) -&gt; RealVector.vector -&gt; boot_result -&gt; real * real
  val <a href="#val-blockbootstrap">blockBootstrap</a> : {<a href="#fld-blockbootstrap.blocklen">blockLen</a> : int, <a href="#fld-blockbootstrap.circular">circular</a> : bool, <a href="#fld-blockbootstrap.nresamples">nResamples</a> : int, <a href="#fld-blockbootstrap.seed">seed</a> : Word64.word} -&gt; (RealVector.vector -&gt; real) -&gt; RealVector.vector -&gt; boot_result
  val <a href="#val-parametricbootstrap">parametricBootstrap</a> : {<a href="#fld-parametricbootstrap.nresamples">nResamples</a> : int, <a href="#fld-parametricbootstrap.seed">seed</a> : Word64.word} -&gt; (Random.gen -&gt; RealVector.vector * Random.gen) -&gt; (RealVector.vector -&gt; real) -&gt; RealVector.vector -&gt; boot_result
  val <a href="#val-jackknife">jackknife</a> : (RealVector.vector -&gt; real) -&gt; RealVector.vector -&gt; jackknife_result
  val <a href="#val-permutationtest">permutationTest</a> : {<a href="#fld-permutationtest.nresamples">nResamples</a> : int, <a href="#fld-permutationtest.alternative">alternative</a> : HypothesisTest.alternative, <a href="#fld-permutationtest.seed">seed</a> : Word64.word} -&gt; (RealVector.vector * RealVector.vector -&gt; real) -&gt; RealVector.vector * RealVector.vector -&gt; HypothesisTest.test_result
  val <a href="#val-permutationtestwithlimits">permutationTestWithLimits</a> : StatsLimits.t -&gt; {<a href="#fld-permutationtestwithlimits.exactonly">exactOnly</a> : bool, <a href="#fld-permutationtestwithlimits.nresamples">nResamples</a> : int, <a href="#fld-permutationtestwithlimits.alternative">alternative</a> : HypothesisTest.alternative, <a href="#fld-permutationtestwithlimits.seed">seed</a> : Word64.word} -&gt; (RealVector.vector * RealVector.vector -&gt; real) -&gt; RealVector.vector * RealVector.vector -&gt; HypothesisTest.test_result
end
</pre>

### <a name="type-boot_ci_kind"></a>`boot_ci_kind`

```sml
datatype boot_ci_kind =
    CiPercentile
  | CiBasic
  | CiNormal
  | CiStudentized
  | CiBca
```

Confidence interval construction method for bootstrap replicates.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-cipercentile"></a>`CiPercentile` |  | Empirical bootstrap percentile interval. |
| <a name="con-cibasic"></a>`CiBasic` |  | Pivotal basic (reverse-percentile) bootstrap interval. |
| <a name="con-cinormal"></a>`CiNormal` |  | Bias-corrected normal-approximation interval. |
| <a name="con-cistudentized"></a>`CiStudentized` |  | Studentized (bootstrap-t) pivotal interval. |
| <a name="con-cibca"></a>`CiBca` |  | Bias-corrected and accelerated (BCa) interval matching R `boot::boot.ci`. |

### <a name="type-boot_result"></a>`boot_result`

```sml
type boot_result = {
  estimate : real,
  replicates : RealVector.vector,
  bias : real,
  se : real
}
```

Result record returned by bootstrap procedures.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-boot_result.estimate"></a>`estimate` | `real` |  |
| <a name="fld-boot_result.replicates"></a>`replicates` | `RealVector.vector` |  |
| <a name="fld-boot_result.bias"></a>`bias` | `real` |  |
| <a name="fld-boot_result.se"></a>`se` | `real` |  |

### <a name="type-jackknife_result"></a>`jackknife_result`

```sml
type jackknife_result = {
  estimate : real,
  leaveOneOut : RealVector.vector,
  bias : real,
  se : real,
  pseudoValues : RealVector.vector
}
```

Result record returned by leave-one-out jackknife estimation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-jackknife_result.estimate"></a>`estimate` | `real` |  |
| <a name="fld-jackknife_result.leaveoneout"></a>`leaveOneOut` | `RealVector.vector` |  |
| <a name="fld-jackknife_result.bias"></a>`bias` | `real` |  |
| <a name="fld-jackknife_result.se"></a>`se` | `real` |  |
| <a name="fld-jackknife_result.pseudovalues"></a>`pseudoValues` | `RealVector.vector` |  |

### <a name="val-bootstrap"></a>`bootstrap`

```sml
val bootstrap : {nResamples : int, seed : Word64.word} -> (RealVector.vector -> real) -> RealVector.vector -> boot_result
```

`bootstrap opts stat data` draws `#nResamples opts` i.i.d. resamples with replacement and evaluates `stat`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `data` is empty, contains non-finite values, `#nResamples opts` is invalid, or `stat` returns non-finite values.

**Example** `RealVector.length (#replicates (bootstrap {nResamples = 20, seed = 0w1} (fn v => RealVector.sub (v, 0)) (RealVector.fromList [1.0, 2.0, 3.0]))) = 20`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bootstrap.nresamples"></a>`nResamples` | `int` |  |
| <a name="fld-bootstrap.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-bootstrapci"></a>`bootstrapCi`

```sml
val bootstrapCi : {kind : boot_ci_kind, confLevel : real} -> (RealVector.vector -> real) -> RealVector.vector -> boot_result -> real * real
```

`bootstrapCi opts stat data boot` computes a bootstrap confidence interval `(lo, hi)` of kind `#kind opts`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `confLevel` is outside `(0, 1)`, `data` is insufficient, or `boot` replicates are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bootstrapci.kind"></a>`kind` | `boot_ci_kind` |  |
| <a name="fld-bootstrapci.conflevel"></a>`confLevel` | `real` |  |

### <a name="val-blockbootstrap"></a>`blockBootstrap`

```sml
val blockBootstrap : {blockLen : int, circular : bool, nResamples : int, seed : Word64.word} -> (RealVector.vector -> real) -> RealVector.vector -> boot_result
```

`blockBootstrap opts stat data` performs circular or moving block bootstrap resampling for dependent series.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `data` is empty, `blockLen` is outside `[1, n]`, or `nResamples` is invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-blockbootstrap.blocklen"></a>`blockLen` | `int` |  |
| <a name="fld-blockbootstrap.circular"></a>`circular` | `bool` |  |
| <a name="fld-blockbootstrap.nresamples"></a>`nResamples` | `int` |  |
| <a name="fld-blockbootstrap.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-parametricbootstrap"></a>`parametricBootstrap`

```sml
val parametricBootstrap : {nResamples : int, seed : Word64.word} -> (Random.gen -> RealVector.vector * Random.gen) -> (RealVector.vector -> real) -> RealVector.vector -> boot_result
```

`parametricBootstrap opts sampler stat data` simulates `#nResamples opts` datasets via `sampler` and evaluates `stat`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `data` is empty, `#nResamples opts` is invalid, or any evaluation is non-finite.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parametricbootstrap.nresamples"></a>`nResamples` | `int` |  |
| <a name="fld-parametricbootstrap.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-jackknife"></a>`jackknife`

```sml
val jackknife : (RealVector.vector -> real) -> RealVector.vector -> jackknife_result
```

`jackknife stat data` computes leave-one-out estimates, jackknife bias, standard error, and pseudo-values.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `data` has fewer than 2 observations or contains non-finite values.

**Example** `Real.abs (#estimate (jackknife (fn v => RealVector.foldl (op +) 0.0 v / Real.fromInt (RealVector.length v)) (RealVector.fromList [1.0, 2.0, 3.0])) - 2.0) < 1.0e~14`

### <a name="val-permutationtest"></a>`permutationTest`

```sml
val permutationTest : {nResamples : int, alternative : HypothesisTest.alternative, seed : Word64.word} -> (RealVector.vector * RealVector.vector -> real) -> RealVector.vector * RealVector.vector -> HypothesisTest.test_result
```

`permutationTest opts stat (xs, ys)` tests `stat (xs, ys)` via exact enumeration when small or Monte Carlo shuffles up to [`StatsLimits.default`](../../stats-core/sig/STATS_LIMITS.md#val-default).

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if either sample is empty, contains non-finite values, or `#nResamples opts` is invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-permutationtest.nresamples"></a>`nResamples` | `int` |  |
| <a name="fld-permutationtest.alternative"></a>`alternative` | `HypothesisTest.alternative` |  |
| <a name="fld-permutationtest.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-permutationtestwithlimits"></a>`permutationTestWithLimits`

```sml
val permutationTestWithLimits : StatsLimits.t -> {exactOnly : bool, nResamples : int, alternative : HypothesisTest.alternative, seed : Word64.word} -> (RealVector.vector * RealVector.vector -> real) -> RealVector.vector * RealVector.vector -> HypothesisTest.test_result
```

`permutationTestWithLimits lim opts stat (xs, ys)` runs a two-sample permutation test for `stat` under state-budget limits `lim`.

When `exactOnly = true` and combinations exceed `#maxExactStates lim`, it raises [`StatsError.LimitExceeded`](../../stats-core/sig/STATS_ERROR.md#con-limitexceeded) before allocation.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) (`LimitExceeded`, `EmptyData`, `NonFiniteInput`, or `InvalidConfig`) on invalid inputs or exceeded state limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-permutationtestwithlimits.exactonly"></a>`exactOnly` | `bool` |  |
| <a name="fld-permutationtestwithlimits.nresamples"></a>`nResamples` | `int` |  |
| <a name="fld-permutationtestwithlimits.alternative"></a>`alternative` | `HypothesisTest.alternative` |  |
| <a name="fld-permutationtestwithlimits.seed"></a>`seed` | `Word64.word` |  |

---

<sub>Generated by runedoc from lib/stats/resample\_sig.sml; do not edit.</sub>
