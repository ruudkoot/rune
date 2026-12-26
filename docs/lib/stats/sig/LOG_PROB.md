# signature LOG_PROB

[Statistical Modeling, Econometrics, Survival, Time Series &amp; Bayesian Inference](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **LOG_PROB**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 26 of 26 entries documented |
| Tests | not listed |
| Source | [lib/stats/log\_prob\_sig.sml](../../../../lib/stats/log_prob_sig.sml) |

## Synopsis

```sml
signature LOG_PROB
structure LogProb :> LOG_PROB
```

| Implementation |  | Source |
| --- | --- | --- |
| [`LogProb`](../str/LogProb.md) | Differentiable scalar total log-probability functions over `Autograd.f64` for univariate, discrete-observation, and multivariate distributions. | [lib/stats/log\_prob.sml](../../../../lib/stats/log_prob.sml) |

Differentiable scalar total log-probability functions over [`Autograd.f64`](../../autograd/sig/AUTOGRAD.md#type-f64)
for univariate, discrete-observation, and multivariate distributions.

## Contents

[Univariate Continuous Log-Densities](#univariate-continuous-log-densities) &middot;
[Discrete-Observation Log-Probabilities](#discrete-observation-log-probabilities) &middot;
[Multivariate &amp; Matrix Log-Densities](#multivariate--matrix-log-densities)

## Interface

<pre>
signature LOG_PROB =
sig
  val <a href="#val-normal">normal</a> : {<a href="#fld-normal.mu">mu</a> : Autograd.f64, <a href="#fld-normal.sigma">sigma</a> : Autograd.f64} -&gt; Autograd.f64 -&gt; Autograd.f64
  val <a href="#val-studentt">studentT</a> : {<a href="#fld-studentt.df">df</a> : Autograd.f64, <a href="#fld-studentt.loc">loc</a> : Autograd.f64, <a href="#fld-studentt.scale">scale</a> : Autograd.f64} -&gt; Autograd.f64 -&gt; Autograd.f64
  val <a href="#val-halfnormal">halfNormal</a> : {<a href="#fld-halfnormal.sigma">sigma</a> : Autograd.f64} -&gt; Autograd.f64 -&gt; Autograd.f64
  val <a href="#val-halfcauchy">halfCauchy</a> : {<a href="#fld-halfcauchy.scale">scale</a> : Autograd.f64} -&gt; Autograd.f64 -&gt; Autograd.f64
  val <a href="#val-halfstudentt">halfStudentT</a> : {<a href="#fld-halfstudentt.df">df</a> : Autograd.f64, <a href="#fld-halfstudentt.scale">scale</a> : Autograd.f64} -&gt; Autograd.f64 -&gt; Autograd.f64
  val <a href="#val-exponential">exponential</a> : {<a href="#fld-exponential.rate">rate</a> : Autograd.f64} -&gt; Autograd.f64 -&gt; Autograd.f64
  val <a href="#val-gamma">gamma</a> : {<a href="#fld-gamma.shape">shape</a> : Autograd.f64, <a href="#fld-gamma.rate">rate</a> : Autograd.f64} -&gt; Autograd.f64 -&gt; Autograd.f64
  val <a href="#val-invgamma">invGamma</a> : {<a href="#fld-invgamma.shape">shape</a> : Autograd.f64, <a href="#fld-invgamma.scale">scale</a> : Autograd.f64} -&gt; Autograd.f64 -&gt; Autograd.f64
  val <a href="#val-beta">beta</a> : {<a href="#fld-beta.alpha">alpha</a> : Autograd.f64, <a href="#fld-beta.beta">beta</a> : Autograd.f64} -&gt; Autograd.f64 -&gt; Autograd.f64
  val <a href="#val-lognormal">logNormal</a> : {<a href="#fld-lognormal.mulog">muLog</a> : Autograd.f64, <a href="#fld-lognormal.sigmalog">sigmaLog</a> : Autograd.f64} -&gt; Autograd.f64 -&gt; Autograd.f64
  val <a href="#val-weibull">weibull</a> : {<a href="#fld-weibull.shape">shape</a> : Autograd.f64, <a href="#fld-weibull.scale">scale</a> : Autograd.f64} -&gt; Autograd.f64 -&gt; Autograd.f64
  val <a href="#val-laplace">laplace</a> : {<a href="#fld-laplace.loc">loc</a> : Autograd.f64, <a href="#fld-laplace.scale">scale</a> : Autograd.f64} -&gt; Autograd.f64 -&gt; Autograd.f64
  val <a href="#val-cauchy">cauchy</a> : {<a href="#fld-cauchy.loc">loc</a> : Autograd.f64, <a href="#fld-cauchy.scale">scale</a> : Autograd.f64} -&gt; Autograd.f64 -&gt; Autograd.f64
  val <a href="#val-logistic">logistic</a> : {<a href="#fld-logistic.loc">loc</a> : Autograd.f64, <a href="#fld-logistic.scale">scale</a> : Autograd.f64} -&gt; Autograd.f64 -&gt; Autograd.f64
  val <a href="#val-bernoullilogit">bernoulliLogit</a> : {<a href="#fld-bernoullilogit.logits">logits</a> : Autograd.f64} -&gt; Tensor.f64 -&gt; Autograd.f64
  val <a href="#val-binomiallogit">binomialLogit</a> : {<a href="#fld-binomiallogit.trials">trials</a> : Tensor.f64, <a href="#fld-binomiallogit.logits">logits</a> : Autograd.f64} -&gt; Tensor.f64 -&gt; Autograd.f64
  val <a href="#val-poissonlog">poissonLog</a> : {<a href="#fld-poissonlog.lograte">logRate</a> : Autograd.f64} -&gt; Tensor.f64 -&gt; Autograd.f64
  val <a href="#val-negbinlog">negBinLog</a> : {<a href="#fld-negbinlog.logmu">logMu</a> : Autograd.f64, <a href="#fld-negbinlog.alpha">alpha</a> : Autograd.f64} -&gt; Tensor.f64 -&gt; Autograd.f64
  val <a href="#val-categoricallogit">categoricalLogit</a> : {<a href="#fld-categoricallogit.logits">logits</a> : Autograd.f64} -&gt; Tensor.i64 -&gt; Autograd.f64
  val <a href="#val-mvnormalcholesky">mvNormalCholesky</a> : {<a href="#fld-mvnormalcholesky.mean">mean</a> : Autograd.f64, <a href="#fld-mvnormalcholesky.chol">chol</a> : Autograd.f64} -&gt; Autograd.f64 -&gt; Autograd.f64
  val <a href="#val-mvstudenttcholesky">mvStudentTCholesky</a> : {<a href="#fld-mvstudenttcholesky.df">df</a> : Autograd.f64, <a href="#fld-mvstudenttcholesky.mean">mean</a> : Autograd.f64, <a href="#fld-mvstudenttcholesky.chol">chol</a> : Autograd.f64} -&gt; Autograd.f64 -&gt; Autograd.f64
  val <a href="#val-dirichlet">dirichlet</a> : {<a href="#fld-dirichlet.alpha">alpha</a> : Autograd.f64} -&gt; Autograd.f64 -&gt; Autograd.f64
  val <a href="#val-multinomiallogit">multinomialLogit</a> : {<a href="#fld-multinomiallogit.logits">logits</a> : Autograd.f64} -&gt; Tensor.f64 -&gt; Autograd.f64
  val <a href="#val-wishartcholesky">wishartCholesky</a> : {<a href="#fld-wishartcholesky.df">df</a> : real, <a href="#fld-wishartcholesky.scalechol">scaleChol</a> : Autograd.f64} -&gt; Autograd.f64 -&gt; Autograd.f64
  val <a href="#val-invwishartcholesky">invWishartCholesky</a> : {<a href="#fld-invwishartcholesky.df">df</a> : real, <a href="#fld-invwishartcholesky.scalechol">scaleChol</a> : Autograd.f64} -&gt; Autograd.f64 -&gt; Autograd.f64
  val <a href="#val-lkjcholesky">lkjCholesky</a> : {<a href="#fld-lkjcholesky.eta">eta</a> : real} -&gt; Autograd.f64 -&gt; Autograd.f64
end
</pre>

## Univariate Continuous Log-Densities

### <a name="val-normal"></a>`normal`

```sml
val normal : {mu : Autograd.f64, sigma : Autograd.f64} -> Autograd.f64 -> Autograd.f64
```

`normal {mu, sigma} x` evaluates total normal log-density at `x`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-finite inputs, `sigma <= 0`, or shape mismatch.

**Example** `Real.abs (Tensor.item (Autograd.primal (normal {mu = Autograd.const (Tensor.scalar TensorDtype.f64 0.0), sigma = Autograd.const (Tensor.scalar TensorDtype.f64 1.0)} (Autograd.const (Tensor.scalar TensorDtype.f64 0.0)))) + 0.5 * Math.ln (2.0 * Math.pi)) < 1.0e~14`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-normal.mu"></a>`mu` | `Autograd.f64` |  |
| <a name="fld-normal.sigma"></a>`sigma` | `Autograd.f64` |  |

### <a name="val-studentt"></a>`studentT`

```sml
val studentT : {df : Autograd.f64, loc : Autograd.f64, scale : Autograd.f64} -> Autograd.f64 -> Autograd.f64
```

`studentT {df, loc, scale} x` evaluates total Student's t log-density at `x`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-finite inputs, `df <= 0`, `scale <= 0`, or shape mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-studentt.df"></a>`df` | `Autograd.f64` |  |
| <a name="fld-studentt.loc"></a>`loc` | `Autograd.f64` |  |
| <a name="fld-studentt.scale"></a>`scale` | `Autograd.f64` |  |

### <a name="val-halfnormal"></a>`halfNormal`

```sml
val halfNormal : {sigma : Autograd.f64} -> Autograd.f64 -> Autograd.f64
```

`halfNormal {sigma} x` evaluates total half-normal log-density at `x >= 0`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-finite inputs, `sigma <= 0`, or `x < 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-halfnormal.sigma"></a>`sigma` | `Autograd.f64` |  |

### <a name="val-halfcauchy"></a>`halfCauchy`

```sml
val halfCauchy : {scale : Autograd.f64} -> Autograd.f64 -> Autograd.f64
```

`halfCauchy {scale} x` evaluates total half-Cauchy log-density at `x >= 0`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-finite inputs, `scale <= 0`, or `x < 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-halfcauchy.scale"></a>`scale` | `Autograd.f64` |  |

### <a name="val-halfstudentt"></a>`halfStudentT`

```sml
val halfStudentT : {df : Autograd.f64, scale : Autograd.f64} -> Autograd.f64 -> Autograd.f64
```

`halfStudentT {df, scale} x` evaluates total half-Student's t log-density at `x >= 0`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-finite inputs, `df <= 0`, `scale <= 0`, or `x < 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-halfstudentt.df"></a>`df` | `Autograd.f64` |  |
| <a name="fld-halfstudentt.scale"></a>`scale` | `Autograd.f64` |  |

### <a name="val-exponential"></a>`exponential`

```sml
val exponential : {rate : Autograd.f64} -> Autograd.f64 -> Autograd.f64
```

`exponential {rate} x` evaluates total exponential log-density at `x >= 0`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-finite inputs, `rate <= 0`, or `x < 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-exponential.rate"></a>`rate` | `Autograd.f64` |  |

### <a name="val-gamma"></a>`gamma`

```sml
val gamma : {shape : Autograd.f64, rate : Autograd.f64} -> Autograd.f64 -> Autograd.f64
```

`gamma {shape, rate} x` evaluates total gamma log-density at `x > 0`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-finite inputs, `shape <= 0`, `rate <= 0`, or `x <= 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gamma.shape"></a>`shape` | `Autograd.f64` |  |
| <a name="fld-gamma.rate"></a>`rate` | `Autograd.f64` |  |

### <a name="val-invgamma"></a>`invGamma`

```sml
val invGamma : {shape : Autograd.f64, scale : Autograd.f64} -> Autograd.f64 -> Autograd.f64
```

`invGamma {shape, scale} x` evaluates total inverse-gamma log-density at `x > 0`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-finite inputs, `shape <= 0`, `scale <= 0`, or `x <= 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-invgamma.shape"></a>`shape` | `Autograd.f64` |  |
| <a name="fld-invgamma.scale"></a>`scale` | `Autograd.f64` |  |

### <a name="val-beta"></a>`beta`

```sml
val beta : {alpha : Autograd.f64, beta : Autograd.f64} -> Autograd.f64 -> Autograd.f64
```

`beta {alpha, beta} x` evaluates total beta log-density at `x in (0, 1)`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-finite inputs, `alpha <= 0`, `beta <= 0`, or `x` outside `(0, 1)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-beta.alpha"></a>`alpha` | `Autograd.f64` |  |
| <a name="fld-beta.beta"></a>`beta` | `Autograd.f64` |  |

### <a name="val-lognormal"></a>`logNormal`

```sml
val logNormal : {muLog : Autograd.f64, sigmaLog : Autograd.f64} -> Autograd.f64 -> Autograd.f64
```

`logNormal {muLog, sigmaLog} x` evaluates total log-normal log-density at `x > 0`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-finite inputs, `sigmaLog <= 0`, or `x <= 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lognormal.mulog"></a>`muLog` | `Autograd.f64` |  |
| <a name="fld-lognormal.sigmalog"></a>`sigmaLog` | `Autograd.f64` |  |

### <a name="val-weibull"></a>`weibull`

```sml
val weibull : {shape : Autograd.f64, scale : Autograd.f64} -> Autograd.f64 -> Autograd.f64
```

`weibull {shape, scale} x` evaluates total Weibull log-density at `x > 0`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-finite inputs, `shape <= 0`, `scale <= 0`, or `x <= 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-weibull.shape"></a>`shape` | `Autograd.f64` |  |
| <a name="fld-weibull.scale"></a>`scale` | `Autograd.f64` |  |

### <a name="val-laplace"></a>`laplace`

```sml
val laplace : {loc : Autograd.f64, scale : Autograd.f64} -> Autograd.f64 -> Autograd.f64
```

`laplace {loc, scale} x` evaluates total Laplace log-density at `x`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-finite inputs, `scale <= 0`, or shape mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-laplace.loc"></a>`loc` | `Autograd.f64` |  |
| <a name="fld-laplace.scale"></a>`scale` | `Autograd.f64` |  |

### <a name="val-cauchy"></a>`cauchy`

```sml
val cauchy : {loc : Autograd.f64, scale : Autograd.f64} -> Autograd.f64 -> Autograd.f64
```

`cauchy {loc, scale} x` evaluates total Cauchy log-density at `x`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-finite inputs, `scale <= 0`, or shape mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cauchy.loc"></a>`loc` | `Autograd.f64` |  |
| <a name="fld-cauchy.scale"></a>`scale` | `Autograd.f64` |  |

### <a name="val-logistic"></a>`logistic`

```sml
val logistic : {loc : Autograd.f64, scale : Autograd.f64} -> Autograd.f64 -> Autograd.f64
```

`logistic {loc, scale} x` evaluates total logistic log-density at `x`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-finite inputs, `scale <= 0`, or shape mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-logistic.loc"></a>`loc` | `Autograd.f64` |  |
| <a name="fld-logistic.scale"></a>`scale` | `Autograd.f64` |  |

## Discrete-Observation Log-Probabilities

### <a name="val-bernoullilogit"></a>`bernoulliLogit`

```sml
val bernoulliLogit : {logits : Autograd.f64} -> Tensor.f64 -> Autograd.f64
```

`bernoulliLogit {logits} y` evaluates total Bernoulli log-PMF for `{0, 1}` targets `y`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-finite inputs, targets outside `{0, 1}`, or shape mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bernoullilogit.logits"></a>`logits` | `Autograd.f64` |  |

### <a name="val-binomiallogit"></a>`binomialLogit`

```sml
val binomialLogit : {trials : Tensor.f64, logits : Autograd.f64} -> Tensor.f64 -> Autograd.f64
```

`binomialLogit {trials, logits} k` evaluates total Binomial log-PMF for counts `k`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-finite inputs, invalid `trials`/`k`, or shape mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-binomiallogit.trials"></a>`trials` | `Tensor.f64` |  |
| <a name="fld-binomiallogit.logits"></a>`logits` | `Autograd.f64` |  |

### <a name="val-poissonlog"></a>`poissonLog`

```sml
val poissonLog : {logRate : Autograd.f64} -> Tensor.f64 -> Autograd.f64
```

`poissonLog {logRate} k` evaluates total Poisson log-PMF for counts `k >= 0`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-finite inputs, invalid counts `k`, or shape mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-poissonlog.lograte"></a>`logRate` | `Autograd.f64` |  |

### <a name="val-negbinlog"></a>`negBinLog`

```sml
val negBinLog : {logMu : Autograd.f64, alpha : Autograd.f64} -> Tensor.f64 -> Autograd.f64
```

`negBinLog {logMu, alpha} k` evaluates total negative binomial log-PMF for counts `k >= 0`.

Uses mean `exp(logMu)` and Gamma-Poisson concentration `alpha > 0` (`Var = mu + mu^2 / alpha`).

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-finite inputs, `alpha <= 0`, invalid `k`, or shape mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-negbinlog.logmu"></a>`logMu` | `Autograd.f64` |  |
| <a name="fld-negbinlog.alpha"></a>`alpha` | `Autograd.f64` |  |

### <a name="val-categoricallogit"></a>`categoricalLogit`

```sml
val categoricalLogit : {logits : Autograd.f64} -> Tensor.i64 -> Autograd.f64
```

`categoricalLogit {logits} k` evaluates total categorical log-PMF for indices `k`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-finite inputs, out-of-range indices `k`, or shape mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-categoricallogit.logits"></a>`logits` | `Autograd.f64` |  |

## Multivariate &amp; Matrix Log-Densities

### <a name="val-mvnormalcholesky"></a>`mvNormalCholesky`

```sml
val mvNormalCholesky : {mean : Autograd.f64, chol : Autograd.f64} -> Autograd.f64 -> Autograd.f64
```

`mvNormalCholesky {mean, chol} x` evaluates total multivariate normal log-density.

`chol` is `[d, d]` lower-triangular with positive diagonal; `x` is `[d]` or `[n, d]`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid Cholesky factor, non-finite inputs, or shape mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mvnormalcholesky.mean"></a>`mean` | `Autograd.f64` |  |
| <a name="fld-mvnormalcholesky.chol"></a>`chol` | `Autograd.f64` |  |

### <a name="val-mvstudenttcholesky"></a>`mvStudentTCholesky`

```sml
val mvStudentTCholesky : {df : Autograd.f64, mean : Autograd.f64, chol : Autograd.f64} -> Autograd.f64 -> Autograd.f64
```

`mvStudentTCholesky {df, mean, chol} x` evaluates total multivariate Student's t log-density.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on `df <= 0`, invalid Cholesky factor, non-finite inputs, or shape mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mvstudenttcholesky.df"></a>`df` | `Autograd.f64` |  |
| <a name="fld-mvstudenttcholesky.mean"></a>`mean` | `Autograd.f64` |  |
| <a name="fld-mvstudenttcholesky.chol"></a>`chol` | `Autograd.f64` |  |

### <a name="val-dirichlet"></a>`dirichlet`

```sml
val dirichlet : {alpha : Autograd.f64} -> Autograd.f64 -> Autograd.f64
```

`dirichlet {alpha} x` evaluates total Dirichlet log-density on the open simplex.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on `alpha <= 0`, non-simplex `x`, non-finite inputs, or shape mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dirichlet.alpha"></a>`alpha` | `Autograd.f64` |  |

### <a name="val-multinomiallogit"></a>`multinomialLogit`

```sml
val multinomialLogit : {logits : Autograd.f64} -> Tensor.f64 -> Autograd.f64
```

`multinomialLogit {logits} counts` evaluates total multinomial log-PMF for count vectors.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-finite inputs, invalid `counts`, or shape mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-multinomiallogit.logits"></a>`logits` | `Autograd.f64` |  |

### <a name="val-wishartcholesky"></a>`wishartCholesky`

```sml
val wishartCholesky : {df : real, scaleChol : Autograd.f64} -> Autograd.f64 -> Autograd.f64
```

`wishartCholesky {df, scaleChol} cholX` evaluates Wishart log-density on lower Cholesky factor `cholX`.

Includes the Cholesky change-of-variables Jacobian so `cholX @ cholX^T ~ Wishart(df, scaleChol @ scaleChol^T)`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on `df <= d - 1`, invalid Cholesky factors, or shape mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-wishartcholesky.df"></a>`df` | `real` |  |
| <a name="fld-wishartcholesky.scalechol"></a>`scaleChol` | `Autograd.f64` |  |

### <a name="val-invwishartcholesky"></a>`invWishartCholesky`

```sml
val invWishartCholesky : {df : real, scaleChol : Autograd.f64} -> Autograd.f64 -> Autograd.f64
```

`invWishartCholesky {df, scaleChol} cholX` evaluates inverse-Wishart log-density on lower Cholesky `cholX`.

Includes the Cholesky change-of-variables Jacobian so `cholX @ cholX^T ~ InvWishart(df, scaleChol @ scaleChol^T)`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on `df <= d - 1`, invalid Cholesky factors, or shape mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-invwishartcholesky.df"></a>`df` | `real` |  |
| <a name="fld-invwishartcholesky.scalechol"></a>`scaleChol` | `Autograd.f64` |  |

### <a name="val-lkjcholesky"></a>`lkjCholesky`

```sml
val lkjCholesky : {eta : real} -> Autograd.f64 -> Autograd.f64
```

`lkjCholesky {eta} chol` evaluates LKJ correlation Cholesky log-density at `chol`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on `eta <= 0`, invalid correlation Cholesky factor, or shape mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lkjcholesky.eta"></a>`eta` | `real` |  |

---

<sub>Generated by runedoc from lib/stats/log\_prob\_sig.sml; do not edit.</sub>
