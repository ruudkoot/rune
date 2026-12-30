# signature STATS_ROBUST

[Statistical Modeling, Econometrics, Survival, Time Series &amp; Bayesian Inference](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **STATS_ROBUST**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/stats/stats\_robust\_sig.sml](../../../../lib/stats/stats_robust_sig.sml) |

## Synopsis

```sml
signature STATS_ROBUST
structure StatsRobust :> STATS_ROBUST
```

| Implementation |  | Source |
| --- | --- | --- |
| [`StatsRobust`](../str/StatsRobust.md) | Censored and grouped univariate MLE with profile-likelihood confidence intervals, Huber Proposal-2 simultaneous location/scale M-estimation, trimmed and Winsorized means, and Peirce's outlier criterion (`G07`, docs/plans/math/nag/stats-g.md, P8.M2). | [lib/stats/stats\_robust.sml](../../../../lib/stats/stats_robust.sml) |

Censored and grouped univariate MLE with profile-likelihood confidence
intervals, Huber Proposal-2 simultaneous location/scale M-estimation,
trimmed and Winsorized means, and Peirce's outlier criterion (`G07`).

**Equivalents** NAG Mark 31.1 `G07` (`g07bb`, `g07be`, `g07da`, `g07db`,
`g07dd`); R `MASS::hubers`, `fitdistrplus::fitdistcens`; Peirce (1852);
Ross (2003).

## Contents

[Censored &amp; Grouped Parametric MLE with Profile CIs (\`G07\`)](#censored--grouped-parametric-mle-with-profile-cis-g07) &middot;
[Robust Location/Scale Estimators &amp; Outlier Detection (\`G07\`)](#robust-locationscale-estimators--outlier-detection-g07)

## Interface

<pre>
signature STATS_ROBUST =
sig
  datatype <a href="#type-censor_obs">censor_obs</a> =
      <a href="#con-obsexact">ObsExact</a> of real
    | <a href="#con-obsright">ObsRight</a> of real
    | <a href="#con-obsleft">ObsLeft</a> of real
    | <a href="#con-obsinterval">ObsInterval</a> of real * real
  type <a href="#type-censored_fit">censored_fit</a> = {
    <a href="#fld-censored_fit.family">family</a> : string,
    <a href="#fld-censored_fit.paramnames">paramNames</a> : string vector,
    <a href="#fld-censored_fit.params">params</a> : RealVector.vector,
    <a href="#fld-censored_fit.se">se</a> : RealVector.vector,
    <a href="#fld-censored_fit.profileci">profileCi</a> : (real * real) vector,
    <a href="#fld-censored_fit.loglik">logLik</a> : real,
    <a href="#fld-censored_fit.aic">aic</a> : real,
    <a href="#fld-censored_fit.bic">bic</a> : real,
    <a href="#fld-censored_fit.nobs">nObs</a> : int,
    <a href="#fld-censored_fit.nexact">nExact</a> : int,
    <a href="#fld-censored_fit.ncensored">nCensored</a> : int,
    <a href="#fld-censored_fit.converged">converged</a> : bool
  }
  val <a href="#val-fitcensorednormal">fitCensoredNormal</a> : {
    <a href="#fld-fitcensorednormal.obs">obs</a> : censor_obs vector,
    <a href="#fld-fitcensorednormal.conflevel">confLevel</a> : real,
    <a href="#fld-fitcensorednormal.maxiter">maxIter</a> : int,
    <a href="#fld-fitcensorednormal.tol">tol</a> : real
  } -&gt; censored_fit
  val <a href="#val-fitgroupednormal">fitGroupedNormal</a> : {
    <a href="#fld-fitgroupednormal.edges">edges</a> : RealVector.vector,
    <a href="#fld-fitgroupednormal.counts">counts</a> : int vector,
    <a href="#fld-fitgroupednormal.conflevel">confLevel</a> : real,
    <a href="#fld-fitgroupednormal.maxiter">maxIter</a> : int,
    <a href="#fld-fitgroupednormal.tol">tol</a> : real
  } -&gt; censored_fit
  val <a href="#val-fitcensoredweibull">fitCensoredWeibull</a> : {
    <a href="#fld-fitcensoredweibull.obs">obs</a> : censor_obs vector,
    <a href="#fld-fitcensoredweibull.conflevel">confLevel</a> : real,
    <a href="#fld-fitcensoredweibull.maxiter">maxIter</a> : int,
    <a href="#fld-fitcensoredweibull.tol">tol</a> : real
  } -&gt; censored_fit
  val <a href="#val-fitcensoredgpd">fitCensoredGpd</a> : {
    <a href="#fld-fitcensoredgpd.obs">obs</a> : censor_obs vector,
    <a href="#fld-fitcensoredgpd.threshold">threshold</a> : real,
    <a href="#fld-fitcensoredgpd.conflevel">confLevel</a> : real,
    <a href="#fld-fitcensoredgpd.maxiter">maxIter</a> : int,
    <a href="#fld-fitcensoredgpd.tol">tol</a> : real
  } -&gt; censored_fit
  val <a href="#val-huberproposal2">huberProposal2</a> : {<a href="#fld-huberproposal2.k">k</a> : real, <a href="#fld-huberproposal2.maxiter">maxIter</a> : int, <a href="#fld-huberproposal2.tol">tol</a> : real} -&gt; real vector -&gt; {
    location : real,
    scale : real,
    seLocation : real,
    iterations : int,
    converged : bool
  }
  val <a href="#val-trimmedmean">trimmedMean</a> : {<a href="#fld-trimmedmean.trim">trim</a> : real, <a href="#fld-trimmedmean.conflevel">confLevel</a> : real} -&gt; real vector -&gt; {
    mean : real,
    se : real,
    df : int,
    ciLo : real,
    ciHi : real,
    nTrimmedEach : int
  }
  val <a href="#val-winsorizedmean">winsorizedMean</a> : {<a href="#fld-winsorizedmean.trim">trim</a> : real, <a href="#fld-winsorizedmean.conflevel">confLevel</a> : real} -&gt; real vector -&gt; {
    mean : real,
    variance : real,
    se : real,
    df : int,
    ciLo : real,
    ciHi : real,
    nWinsorizedEach : int
  }
  val <a href="#val-peirceoutliertest">peirceOutlierTest</a> : {<a href="#fld-peirceoutliertest.nparams">nParams</a> : int, <a href="#fld-peirceoutliertest.maxoutliers">maxOutliers</a> : int option} -&gt; real vector -&gt; {
    outlierIndices : int vector,
    cutoffZ : real,
    mean : real,
    sd : real,
    nOutliers : int
  }
end
</pre>

### <a name="type-censor_obs"></a>`censor_obs`

```sml
datatype censor_obs =
    ObsExact of real
  | ObsRight of real
  | ObsLeft of real
  | ObsInterval of real * real
```

Observation type for exact, right-, left-, or interval-censored univariate data.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-obsexact"></a>`ObsExact` | `real` | Exact uncensored observation `X = x`. |
| <a name="con-obsright"></a>`ObsRight` | `real` | Right-censored observation `X >= c`. |
| <a name="con-obsleft"></a>`ObsLeft` | `real` | Left-censored observation `X <= c`. |
| <a name="con-obsinterval"></a>`ObsInterval` | `real * real` | Interval-censored observation `lo <= X <= hi`. |

### <a name="type-censored_fit"></a>`censored_fit`

```sml
type censored_fit = {
  family : string,
  paramNames : string vector,
  params : RealVector.vector,
  se : RealVector.vector,
  profileCi : (real * real) vector,
  logLik : real,
  aic : real,
  bic : real,
  nObs : int,
  nExact : int,
  nCensored : int,
  converged : bool
}
```

Fitted two-parameter censored/grouped MLE with Hessian SEs and profile-likelihood CIs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-censored_fit.family"></a>`family` | `string` |  |
| <a name="fld-censored_fit.paramnames"></a>`paramNames` | `string vector` |  |
| <a name="fld-censored_fit.params"></a>`params` | `RealVector.vector` |  |
| <a name="fld-censored_fit.se"></a>`se` | `RealVector.vector` |  |
| <a name="fld-censored_fit.profileci"></a>`profileCi` | `(real * real) vector` |  |
| <a name="fld-censored_fit.loglik"></a>`logLik` | `real` |  |
| <a name="fld-censored_fit.aic"></a>`aic` | `real` |  |
| <a name="fld-censored_fit.bic"></a>`bic` | `real` |  |
| <a name="fld-censored_fit.nobs"></a>`nObs` | `int` |  |
| <a name="fld-censored_fit.nexact"></a>`nExact` | `int` |  |
| <a name="fld-censored_fit.ncensored"></a>`nCensored` | `int` |  |
| <a name="fld-censored_fit.converged"></a>`converged` | `bool` |  |

## Censored &amp; Grouped Parametric MLE with Profile CIs (\`G07\`)

### <a name="val-fitcensorednormal"></a>`fitCensoredNormal`

```sml
val fitCensoredNormal : {
  obs : censor_obs vector,
  confLevel : real,
  maxIter : int,
  tol : real
} -> censored_fit
```

`fitCensoredNormal {obs, confLevel, maxIter, tol}` fits Normal `(mu, sigma)` by MLE under exact/right/left/interval censoring with profile-likelihood CIs.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on empty/non-finite observations, invalid intervals or `confLevel`, or convergence failure.

**Equivalents** NAG `g07bb` (`nag_univar_normal_censored`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitcensorednormal.obs"></a>`obs` | `censor_obs vector` |  |
| <a name="fld-fitcensorednormal.conflevel"></a>`confLevel` | `real` |  |
| <a name="fld-fitcensorednormal.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-fitcensorednormal.tol"></a>`tol` | `real` |  |

### <a name="val-fitgroupednormal"></a>`fitGroupedNormal`

```sml
val fitGroupedNormal : {
  edges : RealVector.vector,
  counts : int vector,
  confLevel : real,
  maxIter : int,
  tol : real
} -> censored_fit
```

`fitGroupedNormal {edges, counts, confLevel, maxIter, tol}` fits Normal `(mu, sigma)` to grouped frequency bins `[edges[i], edges[i+1]]` with counts.

Outer edges may be [`Real.negInf`](../../basis/sig/REAL.md#val-neginf) or [`Real.posInf`](../../basis/sig/REAL.md#val-posinf).

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid edges, negative counts, zero total count, or invalid `confLevel`.

**Equivalents** NAG `g07bb`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitgroupednormal.edges"></a>`edges` | `RealVector.vector` |  |
| <a name="fld-fitgroupednormal.counts"></a>`counts` | `int vector` |  |
| <a name="fld-fitgroupednormal.conflevel"></a>`confLevel` | `real` |  |
| <a name="fld-fitgroupednormal.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-fitgroupednormal.tol"></a>`tol` | `real` |  |

### <a name="val-fitcensoredweibull"></a>`fitCensoredWeibull`

```sml
val fitCensoredWeibull : {
  obs : censor_obs vector,
  confLevel : real,
  maxIter : int,
  tol : real
} -> censored_fit
```

`fitCensoredWeibull {obs, confLevel, maxIter, tol}` fits Weibull `(shape, scale)` to positive censored/interval observations with profile-likelihood CIs.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-positive values, empty data, invalid intervals, or convergence failure.

**Equivalents** NAG `g07be` (`nag_univar_weibull_censored`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitcensoredweibull.obs"></a>`obs` | `censor_obs vector` |  |
| <a name="fld-fitcensoredweibull.conflevel"></a>`confLevel` | `real` |  |
| <a name="fld-fitcensoredweibull.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-fitcensoredweibull.tol"></a>`tol` | `real` |  |

### <a name="val-fitcensoredgpd"></a>`fitCensoredGpd`

```sml
val fitCensoredGpd : {
  obs : censor_obs vector,
  threshold : real,
  confLevel : real,
  maxIter : int,
  tol : real
} -> censored_fit
```

`fitCensoredGpd {obs, threshold, confLevel, maxIter, tol}` fits Generalized Pareto `(scale, shape)` above `threshold` under censoring with profile CIs.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on observations below `threshold`, empty data, invalid intervals, or convergence failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitcensoredgpd.obs"></a>`obs` | `censor_obs vector` |  |
| <a name="fld-fitcensoredgpd.threshold"></a>`threshold` | `real` |  |
| <a name="fld-fitcensoredgpd.conflevel"></a>`confLevel` | `real` |  |
| <a name="fld-fitcensoredgpd.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-fitcensoredgpd.tol"></a>`tol` | `real` |  |

## Robust Location/Scale Estimators &amp; Outlier Detection (\`G07\`)

### <a name="val-huberproposal2"></a>`huberProposal2`

```sml
val huberProposal2 : {k : real, maxIter : int, tol : real} -> real vector -> {
  location : real,
  scale : real,
  seLocation : real,
  iterations : int,
  converged : bool
}
```

`huberProposal2 {k, maxIter, tol} xs` computes Huber's Proposal-2 simultaneous M-estimator of location and scale with tuning constant `k > 0`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on empty/non-finite data, zero MAD scale, or invalid `k`/`maxIter`/`tol`.

**Equivalents** NAG `g07db` (`nag_robust_1var_mestim`); R `MASS::hubers`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-huberproposal2.k"></a>`k` | `real` |  |
| <a name="fld-huberproposal2.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-huberproposal2.tol"></a>`tol` | `real` |  |

### <a name="val-trimmedmean"></a>`trimmedMean`

```sml
val trimmedMean : {trim : real, confLevel : real} -> real vector -> {
  mean : real,
  se : real,
  df : int,
  ciLo : real,
  ciHi : real,
  nTrimmedEach : int
}
```

`trimmedMean {trim, confLevel} xs` computes the symmetric `trim`\-trimmed mean and Tukey-McLaughlin Student-t confidence interval.

Requires `trim in [0.0, 0.5)`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on empty/non-finite data, invalid `trim` or `confLevel`, or fewer than 2 remaining observations.

**Equivalents** NAG `g07dd` (`nag_univar_trimmed_mean`); R `mean(x, trim = ...)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-trimmedmean.trim"></a>`trim` | `real` |  |
| <a name="fld-trimmedmean.conflevel"></a>`confLevel` | `real` |  |

### <a name="val-winsorizedmean"></a>`winsorizedMean`

```sml
val winsorizedMean : {trim : real, confLevel : real} -> real vector -> {
  mean : real,
  variance : real,
  se : real,
  df : int,
  ciLo : real,
  ciHi : real,
  nWinsorizedEach : int
}
```

`winsorizedMean {trim, confLevel} xs` computes the symmetric `trim`\-Winsorized mean, Winsorized variance, and confidence interval.

Requires `trim in [0.0, 0.5)`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on empty/non-finite data, invalid `trim` or `confLevel`, or insufficient observations.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-winsorizedmean.trim"></a>`trim` | `real` |  |
| <a name="fld-winsorizedmean.conflevel"></a>`confLevel` | `real` |  |

### <a name="val-peirceoutliertest"></a>`peirceOutlierTest`

```sml
val peirceOutlierTest : {nParams : int, maxOutliers : int option} -> real vector -> {
  outlierIndices : int vector,
  cutoffZ : real,
  mean : real,
  sd : real,
  nOutliers : int
}
```

`peirceOutlierTest {nParams, maxOutliers} xs` applies Peirce's criterion to iteratively identify suspect outliers in `xs`.

`nParams` is the number of fitted model parameters (`>= 1`, typically `1` for sample mean).

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on insufficient data (`n <= nParams + 1`), zero variance, non-finite inputs, or invalid options.

**Equivalents** NAG `g07da`; `Peirce (1852)` / `Ross (2003)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-peirceoutliertest.nparams"></a>`nParams` | `int` |  |
| <a name="fld-peirceoutliertest.maxoutliers"></a>`maxOutliers` | `int option` |  |

---

<sub>Generated by runedoc from lib/stats/stats\_robust\_sig.sml; do not edit.</sub>
