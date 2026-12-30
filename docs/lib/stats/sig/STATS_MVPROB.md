# signature STATS_MVPROB

[Statistical Modeling, Econometrics, Survival, Time Series &amp; Bayesian Inference](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **STATS_MVPROB**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 13 of 13 entries documented |
| Tests | not listed |
| Source | [lib/stats/stats\_mvprob\_sig.sml](../../../../lib/stats/stats_mvprob_sig.sml) |

## Synopsis

```sml
signature STATS_MVPROB
structure StatsMvProb :> STATS_MVPROB
```

| Implementation |  | Source |
| --- | --- | --- |
| [`StatsMvProb`](../str/StatsMvProb.md) | Exact bivariate Normal CDF (Genz 2004), Genz QMC multivariate Normal and Student-t rectangle probabilities (1992/1999), Studentized range (Tukey q), Marsaglia-Tsang-Wang Kolmogorov-Smirnov, and Marsaglia-Marsaglia Anderson-Darling distributions (docs/plans/math/nag/stats-g.md, P8.M2). | [lib/stats/stats\_mvprob.sml](../../../../lib/stats/stats_mvprob.sml) |

Exact bivariate Normal CDF, Genz QMC multivariate Normal and Student-t
rectangle probabilities, Studentized range (Tukey q), exact Marsaglia
Kolmogorov-Smirnov, and Marsaglia-Marsaglia Anderson-Darling distributions.

**Equivalents** NAG Mark 31.1 `G01` (`g01ha`, `g01hb`, `g01hc`, `g01em`,
`g01fm`, `g01ey`, `g01ez`); R `mvtnorm::pmvnorm`, `mvtnorm::pmvt`,
`stats::ptukey`, `stats::qtukey`; Genz (1992, 1999, 2004); Marsaglia,
Tsang &amp; Wang (2003); Marsaglia &amp; Marsaglia (2004).

## Contents

[Bivariate &amp; Multivariate Normal / Student-t CDF (\`G01HA\`-\`G01HC\`)](#bivariate--multivariate-normal--student-t-cdf-g01ha-g01hc) &middot;
[Studentized Range, Kolmogorov-Smirnov &amp; Anderson-Darling (\`G01\`)](#studentized-range-kolmogorov-smirnov--anderson-darling-g01)

## Interface

<pre>
signature STATS_MVPROB =
sig
  type <a href="#type-mv_prob_result">mv_prob_result</a> = {
    <a href="#fld-mv_prob_result.probability">probability</a> : real,
    <a href="#fld-mv_prob_result.stderror">stdError</a> : real,
    <a href="#fld-mv_prob_result.evaluations">evaluations</a> : int,
    <a href="#fld-mv_prob_result.rng">rng</a> : Random.gen
  }
  val <a href="#val-bivnormalcdf">bivNormalCdf</a> : {<a href="#fld-bivnormalcdf.x">x</a> : real, <a href="#fld-bivnormalcdf.y">y</a> : real, <a href="#fld-bivnormalcdf.rho">rho</a> : real} -&gt; real
  val <a href="#val-bivnormalrectcdf">bivNormalRectCdf</a> : {
    <a href="#fld-bivnormalrectcdf.lower">lower</a> : real * real,
    <a href="#fld-bivnormalrectcdf.upper">upper</a> : real * real,
    <a href="#fld-bivnormalrectcdf.mean">mean</a> : real * real,
    <a href="#fld-bivnormalrectcdf.cov">cov</a> : (real * real) * (real * real)
  } -&gt; real
  val <a href="#val-mvnormalcdf">mvNormalCdf</a> : {
    <a href="#fld-mvnormalcdf.limits">limits</a> : StatsLimits.t,
    <a href="#fld-mvnormalcdf.lower">lower</a> : RealVector.vector,
    <a href="#fld-mvnormalcdf.upper">upper</a> : RealVector.vector,
    <a href="#fld-mvnormalcdf.mean">mean</a> : RealVector.vector,
    <a href="#fld-mvnormalcdf.cov">cov</a> : Tensor.f64,
    <a href="#fld-mvnormalcdf.nsamples">nSamples</a> : int,
    <a href="#fld-mvnormalcdf.nshifts">nShifts</a> : int,
    <a href="#fld-mvnormalcdf.rng">rng</a> : Random.gen
  } -&gt; mv_prob_result
  val <a href="#val-mvstudenttcdf">mvStudentTCdf</a> : {
    <a href="#fld-mvstudenttcdf.limits">limits</a> : StatsLimits.t,
    <a href="#fld-mvstudenttcdf.df">df</a> : real,
    <a href="#fld-mvstudenttcdf.lower">lower</a> : RealVector.vector,
    <a href="#fld-mvstudenttcdf.upper">upper</a> : RealVector.vector,
    <a href="#fld-mvstudenttcdf.mean">mean</a> : RealVector.vector,
    <a href="#fld-mvstudenttcdf.scale">scale</a> : Tensor.f64,
    <a href="#fld-mvstudenttcdf.nsamples">nSamples</a> : int,
    <a href="#fld-mvstudenttcdf.nshifts">nShifts</a> : int,
    <a href="#fld-mvstudenttcdf.rng">rng</a> : Random.gen
  } -&gt; mv_prob_result
  val <a href="#val-studentizedrangecdf">studentizedRangeCdf</a> : {<a href="#fld-studentizedrangecdf.q">q</a> : real, <a href="#fld-studentizedrangecdf.ngroups">nGroups</a> : int, <a href="#fld-studentizedrangecdf.df">df</a> : real} -&gt; real
  val <a href="#val-studentizedrangequantile">studentizedRangeQuantile</a> : {<a href="#fld-studentizedrangequantile.p">p</a> : real, <a href="#fld-studentizedrangequantile.ngroups">nGroups</a> : int, <a href="#fld-studentizedrangequantile.df">df</a> : real} -&gt; real
  val <a href="#val-ksdistcdf">ksDistCdf</a> : {<a href="#fld-ksdistcdf.n">n</a> : int, <a href="#fld-ksdistcdf.d">d</a> : real} -&gt; real
  val <a href="#val-ksdistsf">ksDistSf</a> : {<a href="#fld-ksdistsf.n">n</a> : int, <a href="#fld-ksdistsf.d">d</a> : real} -&gt; real
  val <a href="#val-ksdistonesidedcdf">ksDistOneSidedCdf</a> : {<a href="#fld-ksdistonesidedcdf.n">n</a> : int, <a href="#fld-ksdistonesidedcdf.d">d</a> : real} -&gt; real
  val <a href="#val-ksdistonesidedsf">ksDistOneSidedSf</a> : {<a href="#fld-ksdistonesidedsf.n">n</a> : int, <a href="#fld-ksdistonesidedsf.d">d</a> : real} -&gt; real
  val <a href="#val-andersondarlingcdf">andersonDarlingCdf</a> : {<a href="#fld-andersondarlingcdf.n">n</a> : int option, <a href="#fld-andersondarlingcdf.a2">a2</a> : real} -&gt; real
  val <a href="#val-andersondarlingsf">andersonDarlingSf</a> : {<a href="#fld-andersondarlingsf.n">n</a> : int option, <a href="#fld-andersondarlingsf.a2">a2</a> : real} -&gt; real
end
</pre>

### <a name="type-mv_prob_result"></a>`mv_prob_result`

```sml
type mv_prob_result = {
  probability : real,
  stdError : real,
  evaluations : int,
  rng : Random.gen
}
```

Certified randomized-QMC multivariate probability estimate.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mv_prob_result.probability"></a>`probability` | `real` |  |
| <a name="fld-mv_prob_result.stderror"></a>`stdError` | `real` |  |
| <a name="fld-mv_prob_result.evaluations"></a>`evaluations` | `int` |  |
| <a name="fld-mv_prob_result.rng"></a>`rng` | `Random.gen` |  |

## Bivariate &amp; Multivariate Normal / Student-t CDF (\`G01HA\`-\`G01HC\`)

### <a name="val-bivnormalcdf"></a>`bivNormalCdf`

```sml
val bivNormalCdf : {x : real, y : real, rho : real} -> real
```

`bivNormalCdf {x, y, rho}` evaluates the standard bivariate normal CDF `P(X <= x, Y <= y)` to `< 1e~14` via Genz (2004) Gauss-Legendre quadrature.

Supports [`Real.negInf`](../../basis/sig/REAL.md#val-neginf) and [`Real.posInf`](../../basis/sig/REAL.md#val-posinf) bounds and `rho in [~1.0, 1.0]`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `x` or `y` is `NaN`, or `rho` is non-finite or outside `[~1.0, 1.0]`.

**Equivalents** NAG `g01ha` (`nag_prob_bivariate_normal`); Genz (2004) `BVND`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bivnormalcdf.x"></a>`x` | `real` |  |
| <a name="fld-bivnormalcdf.y"></a>`y` | `real` |  |
| <a name="fld-bivnormalcdf.rho"></a>`rho` | `real` |  |

### <a name="val-bivnormalrectcdf"></a>`bivNormalRectCdf`

```sml
val bivNormalRectCdf : {
  lower : real * real,
  upper : real * real,
  mean : real * real,
  cov : (real * real) * (real * real)
} -> real
```

`bivNormalRectCdf spec` evaluates exact bivariate normal rectangle probability `P(lower <= X <= upper)` for general `mean` and SPD `cov`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid bounds, non-SPD covariance, or shape mismatch.

**Equivalents** NAG `g01ha`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bivnormalrectcdf.lower"></a>`lower` | `real * real` |  |
| <a name="fld-bivnormalrectcdf.upper"></a>`upper` | `real * real` |  |
| <a name="fld-bivnormalrectcdf.mean"></a>`mean` | `real * real` |  |
| <a name="fld-bivnormalrectcdf.cov"></a>`cov` | `(real * real) * (real * real)` |  |

### <a name="val-mvnormalcdf"></a>`mvNormalCdf`

```sml
val mvNormalCdf : {
  limits : StatsLimits.t,
  lower : RealVector.vector,
  upper : RealVector.vector,
  mean : RealVector.vector,
  cov : Tensor.f64,
  nSamples : int,
  nShifts : int,
  rng : Random.gen
} -> mv_prob_result
```

`mvNormalCdf spec` computes `P(lower <= X <= upper)` for `X ~ N(mean, cov)` via Genz Cholesky reordering and randomized [`Qmc.Sobol`](../../random/sig/QMC.md#con-sobol) integration.

Returns exact values with `stdError = 0.0` for `d = 1` and `d = 2`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on shape mismatch, non-SPD covariance, invalid bounds, or limit violation.

**Equivalents** NAG `g01hb` (`nag_prob_multi_normal`); R `mvtnorm::pmvnorm`; Genz (1992).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mvnormalcdf.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-mvnormalcdf.lower"></a>`lower` | `RealVector.vector` |  |
| <a name="fld-mvnormalcdf.upper"></a>`upper` | `RealVector.vector` |  |
| <a name="fld-mvnormalcdf.mean"></a>`mean` | `RealVector.vector` |  |
| <a name="fld-mvnormalcdf.cov"></a>`cov` | `Tensor.f64` |  |
| <a name="fld-mvnormalcdf.nsamples"></a>`nSamples` | `int` |  |
| <a name="fld-mvnormalcdf.nshifts"></a>`nShifts` | `int` |  |
| <a name="fld-mvnormalcdf.rng"></a>`rng` | `Random.gen` |  |

### <a name="val-mvstudenttcdf"></a>`mvStudentTCdf`

```sml
val mvStudentTCdf : {
  limits : StatsLimits.t,
  df : real,
  lower : RealVector.vector,
  upper : RealVector.vector,
  mean : RealVector.vector,
  scale : Tensor.f64,
  nSamples : int,
  nShifts : int,
  rng : Random.gen
} -> mv_prob_result
```

`mvStudentTCdf spec` computes `P(lower <= T <= upper)` for multivariate Student-t `(df, mean, scale)` via Genz-Bretz QMC integration.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on `df <= 0`, shape mismatch, non-SPD `scale`, invalid bounds, or limit violation.

**Equivalents** NAG `g01hc` (`nag_prob_multi_students_t`); R `mvtnorm::pmvt`; Genz &amp; Bretz (1999).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mvstudenttcdf.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-mvstudenttcdf.df"></a>`df` | `real` |  |
| <a name="fld-mvstudenttcdf.lower"></a>`lower` | `RealVector.vector` |  |
| <a name="fld-mvstudenttcdf.upper"></a>`upper` | `RealVector.vector` |  |
| <a name="fld-mvstudenttcdf.mean"></a>`mean` | `RealVector.vector` |  |
| <a name="fld-mvstudenttcdf.scale"></a>`scale` | `Tensor.f64` |  |
| <a name="fld-mvstudenttcdf.nsamples"></a>`nSamples` | `int` |  |
| <a name="fld-mvstudenttcdf.nshifts"></a>`nShifts` | `int` |  |
| <a name="fld-mvstudenttcdf.rng"></a>`rng` | `Random.gen` |  |

## Studentized Range, Kolmogorov-Smirnov &amp; Anderson-Darling (\`G01\`)

### <a name="val-studentizedrangecdf"></a>`studentizedRangeCdf`

```sml
val studentizedRangeCdf : {q : real, nGroups : int, df : real} -> real
```

`studentizedRangeCdf {q, nGroups, df}` evaluates the Studentized range CDF `P(Q <= q)` via Copenhaver-Holland Gauss-Legendre quadrature.

`df = Real.posInf` evaluates the asymptotic Gaussian range distribution.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `q` is `NaN`, `nGroups < 2`, or `df <= 0`.

**Equivalents** NAG `g01em` (`nag_prob_studentized_range`); R `stats::ptukey`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-studentizedrangecdf.q"></a>`q` | `real` |  |
| <a name="fld-studentizedrangecdf.ngroups"></a>`nGroups` | `int` |  |
| <a name="fld-studentizedrangecdf.df"></a>`df` | `real` |  |

### <a name="val-studentizedrangequantile"></a>`studentizedRangeQuantile`

```sml
val studentizedRangeQuantile : {p : real, nGroups : int, df : real} -> real
```

`studentizedRangeQuantile {p, nGroups, df}` computes the inverse Studentized range CDF at probability `p in [0, 1]`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `p` is outside `[0, 1]`, `nGroups < 2`, or `df <= 0`.

**Equivalents** NAG `g01fm` (`nag_deviates_studentized_range`); R `stats::qtukey`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-studentizedrangequantile.p"></a>`p` | `real` |  |
| <a name="fld-studentizedrangequantile.ngroups"></a>`nGroups` | `int` |  |
| <a name="fld-studentizedrangequantile.df"></a>`df` | `real` |  |

### <a name="val-ksdistcdf"></a>`ksDistCdf`

```sml
val ksDistCdf : {n : int, d : real} -> real
```

`ksDistCdf {n, d}` evaluates the exact finite-sample one-sample two-sided Kolmogorov-Smirnov CDF `P(D_n <= d)` via Marsaglia-Tsang-Wang (2003).

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `n < 1` or `d` is `NaN`.

**Equivalents** NAG `g01ey`; Marsaglia, Tsang &amp; Wang (2003).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ksdistcdf.n"></a>`n` | `int` |  |
| <a name="fld-ksdistcdf.d"></a>`d` | `real` |  |

### <a name="val-ksdistsf"></a>`ksDistSf`

```sml
val ksDistSf : {n : int, d : real} -> real
```

`ksDistSf {n, d}` evaluates the upper-tail probability `P(D_n >= d) = 1 - ksDistCdf {n, d}`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `n < 1` or `d` is `NaN`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ksdistsf.n"></a>`n` | `int` |  |
| <a name="fld-ksdistsf.d"></a>`d` | `real` |  |

### <a name="val-ksdistonesidedcdf"></a>`ksDistOneSidedCdf`

```sml
val ksDistOneSidedCdf : {n : int, d : real} -> real
```

`ksDistOneSidedCdf {n, d}` evaluates the exact one-sample one-sided Kolmogorov-Smirnov CDF `P(D_n^+ <= d)` via Birnbaum-Tingey.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `n < 1` or `d` is `NaN`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ksdistonesidedcdf.n"></a>`n` | `int` |  |
| <a name="fld-ksdistonesidedcdf.d"></a>`d` | `real` |  |

### <a name="val-ksdistonesidedsf"></a>`ksDistOneSidedSf`

```sml
val ksDistOneSidedSf : {n : int, d : real} -> real
```

`ksDistOneSidedSf {n, d}` evaluates the upper-tail one-sided Kolmogorov-Smirnov probability `P(D_n^+ >= d)`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `n < 1` or `d` is `NaN`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ksdistonesidedsf.n"></a>`n` | `int` |  |
| <a name="fld-ksdistonesidedsf.d"></a>`d` | `real` |  |

### <a name="val-andersondarlingcdf"></a>`andersonDarlingCdf`

```sml
val andersonDarlingCdf : {n : int option, a2 : real} -> real
```

`andersonDarlingCdf {n, a2}` evaluates the Anderson-Darling distribution CDF `P(A_n^2 <= a2)` via Marsaglia-Marsaglia (2004).

When `n = NONE`, evaluates the exact asymptotic distribution `ADinf(a2)`; when `n = SOME m`, applies the exact finite-sample correction.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `m < 1` or `a2` is `NaN`.

**Equivalents** Marsaglia &amp; Marsaglia (2004); R `goftest::pAD`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-andersondarlingcdf.n"></a>`n` | `int option` |  |
| <a name="fld-andersondarlingcdf.a2"></a>`a2` | `real` |  |

### <a name="val-andersondarlingsf"></a>`andersonDarlingSf`

```sml
val andersonDarlingSf : {n : int option, a2 : real} -> real
```

`andersonDarlingSf {n, a2}` evaluates the upper-tail Anderson-Darling probability `P(A_n^2 >= a2)`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `m < 1` or `a2` is `NaN`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-andersondarlingsf.n"></a>`n` | `int option` |  |
| <a name="fld-andersondarlingsf.a2"></a>`a2` | `real` |  |

---

<sub>Generated by runedoc from lib/stats/stats\_mvprob\_sig.sml; do not edit.</sub>
