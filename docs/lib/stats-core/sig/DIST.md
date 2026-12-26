# signature DIST

[Core Probability Distributions &amp; Descriptive Statistics](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **DIST**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 24 of 24 entries documented |
| Tests | not listed |
| Source | [lib/stats/core/dist\_sig.sml](../../../../lib/stats/core/dist_sig.sml) |

## Synopsis

```sml
signature DIST
structure Dist :> DIST
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Dist`](../str/Dist.md) |  | [lib/stats/core/dist.sml](../../../../lib/stats/core/dist.sml) |

Continuous and discrete probability distributions: density/PMF, log-density,
CDF, survival, log-CDF, log-survival, quantiles, moments, and sampling.

## Interface

<pre>
signature DIST =
sig
  datatype <a href="#type-t">t</a> =
      <a href="#con-normal">Normal</a> of {<a href="#fld-normal.mu">mu</a> : real, <a href="#fld-normal.sigma">sigma</a> : real}
    | <a href="#con-uniform">Uniform</a> of {<a href="#fld-uniform.a">a</a> : real, <a href="#fld-uniform.b">b</a> : real}
    | <a href="#con-studentt">StudentT</a> of {<a href="#fld-studentt.df">df</a> : real}
    | <a href="#con-chisquare">ChiSquare</a> of {<a href="#fld-chisquare.df">df</a> : real}
    | <a href="#con-fisherf">FisherF</a> of {<a href="#fld-fisherf.df1">df1</a> : real, <a href="#fld-fisherf.df2">df2</a> : real}
    | <a href="#con-exponential">Exponential</a> of {<a href="#fld-exponential.rate">rate</a> : real}
    | <a href="#con-gammadist">GammaDist</a> of {<a href="#fld-gammadist.shape">shape</a> : real, <a href="#fld-gammadist.rate">rate</a> : real}
    | <a href="#con-betadist">BetaDist</a> of {<a href="#fld-betadist.alpha">alpha</a> : real, <a href="#fld-betadist.beta">beta</a> : real}
    | <a href="#con-lognormal">LogNormal</a> of {<a href="#fld-lognormal.mulog">muLog</a> : real, <a href="#fld-lognormal.sigmalog">sigmaLog</a> : real}
    | <a href="#con-weibull">Weibull</a> of {<a href="#fld-weibull.shape">shape</a> : real, <a href="#fld-weibull.scale">scale</a> : real}
    | <a href="#con-cauchy">Cauchy</a> of {<a href="#fld-cauchy.loc">loc</a> : real, <a href="#fld-cauchy.scale">scale</a> : real}
    | <a href="#con-laplace">Laplace</a> of {<a href="#fld-laplace.loc">loc</a> : real, <a href="#fld-laplace.scale">scale</a> : real}
    | <a href="#con-logistic">Logistic</a> of {<a href="#fld-logistic.loc">loc</a> : real, <a href="#fld-logistic.scale">scale</a> : real}
    | <a href="#con-pareto">Pareto</a> of {<a href="#fld-pareto.scale">scale</a> : real, <a href="#fld-pareto.shape">shape</a> : real}
    | <a href="#con-halfnormal">HalfNormal</a> of {<a href="#fld-halfnormal.sigma">sigma</a> : real}
    | <a href="#con-halfcauchy">HalfCauchy</a> of {<a href="#fld-halfcauchy.scale">scale</a> : real}
    | <a href="#con-halfstudentt">HalfStudentT</a> of {<a href="#fld-halfstudentt.df">df</a> : real, <a href="#fld-halfstudentt.scale">scale</a> : real}
    | <a href="#con-inversegamma">InverseGamma</a> of {<a href="#fld-inversegamma.shape">shape</a> : real, <a href="#fld-inversegamma.scale">scale</a> : real}
    | <a href="#con-inversegaussian">InverseGaussian</a> of {<a href="#fld-inversegaussian.mu">mu</a> : real, <a href="#fld-inversegaussian.lambda">lambda</a> : real}
    | <a href="#con-gumbel">Gumbel</a> of {<a href="#fld-gumbel.loc">loc</a> : real, <a href="#fld-gumbel.scale">scale</a> : real}
  datatype <a href="#type-discrete_t">discrete_t</a> =
      <a href="#con-bernoulli">Bernoulli</a> of {<a href="#fld-bernoulli.p">p</a> : real}
    | <a href="#con-binomial">Binomial</a> of {<a href="#fld-binomial.n">n</a> : int, <a href="#fld-binomial.p">p</a> : real}
    | <a href="#con-poisson">Poisson</a> of {<a href="#fld-poisson.lambda">lambda</a> : real}
    | <a href="#con-geometric">Geometric</a> of {<a href="#fld-geometric.p">p</a> : real}
    | <a href="#con-negativebinomial">NegativeBinomial</a> of {<a href="#fld-negativebinomial.r">r</a> : real, <a href="#fld-negativebinomial.p">p</a> : real}
    | <a href="#con-hypergeometric">Hypergeometric</a> of {<a href="#fld-hypergeometric.popn">popN</a> : int, <a href="#fld-hypergeometric.succk">succK</a> : int, <a href="#fld-hypergeometric.drawsn">drawsN</a> : int}
    | <a href="#con-discreteuniform">DiscreteUniform</a> of {<a href="#fld-discreteuniform.lo">lo</a> : int, <a href="#fld-discreteuniform.hi">hi</a> : int}
    | <a href="#con-categorical">Categorical</a> of {<a href="#fld-categorical.probs">probs</a> : real vector}
  val <a href="#val-pdf">pdf</a> : t -&gt; real -&gt; real
  val <a href="#val-logpdf">logPdf</a> : t -&gt; real -&gt; real
  val <a href="#val-cdf">cdf</a> : t -&gt; real -&gt; real
  val <a href="#val-sf">sf</a> : t -&gt; real -&gt; real
  val <a href="#val-logcdf">logCdf</a> : t -&gt; real -&gt; real
  val <a href="#val-logsf">logSf</a> : t -&gt; real -&gt; real
  val <a href="#val-quantile">quantile</a> : t -&gt; real -&gt; real
  val <a href="#val-mean">mean</a> : t -&gt; real option
  val <a href="#val-variance">variance</a> : t -&gt; real option
  val <a href="#val-sample">sample</a> : t -&gt; Random.gen -&gt; real * Random.gen
  val <a href="#val-samplen">sampleN</a> : t -&gt; int * Random.gen -&gt; RealVector.vector * Random.gen
  val <a href="#val-pmf">pmf</a> : discrete_t -&gt; int -&gt; real
  val <a href="#val-logpmf">logPmf</a> : discrete_t -&gt; int -&gt; real
  val <a href="#val-discretecdf">discreteCdf</a> : discrete_t -&gt; int -&gt; real
  val <a href="#val-discretesf">discreteSf</a> : discrete_t -&gt; int -&gt; real
  val <a href="#val-discretelogcdf">discreteLogCdf</a> : discrete_t -&gt; int -&gt; real
  val <a href="#val-discretelogsf">discreteLogSf</a> : discrete_t -&gt; int -&gt; real
  val <a href="#val-discretequantile">discreteQuantile</a> : discrete_t -&gt; real -&gt; int
  val <a href="#val-discretemean">discreteMean</a> : discrete_t -&gt; real
  val <a href="#val-discretevariance">discreteVariance</a> : discrete_t -&gt; real
  val <a href="#val-samplediscrete">sampleDiscrete</a> : discrete_t -&gt; Random.gen -&gt; int * Random.gen
  val <a href="#val-samplediscreten">sampleDiscreteN</a> : discrete_t -&gt; int * Random.gen -&gt; int vector * Random.gen
end
</pre>

### <a name="type-t"></a>`t`

```sml
datatype t =
    Normal of {mu : real, sigma : real}
  | Uniform of {a : real, b : real}
  | StudentT of {df : real}
  | ChiSquare of {df : real}
  | FisherF of {df1 : real, df2 : real}
  | Exponential of {rate : real}
  | GammaDist of {shape : real, rate : real}
  | BetaDist of {alpha : real, beta : real}
  | LogNormal of {muLog : real, sigmaLog : real}
  | Weibull of {shape : real, scale : real}
  | Cauchy of {loc : real, scale : real}
  | Laplace of {loc : real, scale : real}
  | Logistic of {loc : real, scale : real}
  | Pareto of {scale : real, shape : real}
  | HalfNormal of {sigma : real}
  | HalfCauchy of {scale : real}
  | HalfStudentT of {df : real, scale : real}
  | InverseGamma of {shape : real, scale : real}
  | InverseGaussian of {mu : real, lambda : real}
  | Gumbel of {loc : real, scale : real}
```

Continuous univariate probability distribution family and parameters.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-normal"></a>`Normal` | `{mu : real, sigma : real}` | Normal (Gaussian) distribution with mean `mu` and standard deviation `sigma > 0`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-normal.mu"></a>`mu` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-normal.sigma"></a>`sigma` | `real` |  |
| <a name="con-uniform"></a>`Uniform` | `{a : real, b : real}` | Continuous uniform distribution on `[a, b]` with `a < b`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-uniform.a"></a>`a` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-uniform.b"></a>`b` | `real` |  |
| <a name="con-studentt"></a>`StudentT` | `{df : real}` | Student's t distribution with `df > 0` degrees of freedom. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-studentt.df"></a>`df` | `real` |  |
| <a name="con-chisquare"></a>`ChiSquare` | `{df : real}` | Chi-square distribution with `df > 0` degrees of freedom. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-chisquare.df"></a>`df` | `real` |  |
| <a name="con-fisherf"></a>`FisherF` | `{df1 : real, df2 : real}` | Fisher-Snedecor F distribution with `df1 > 0` and `df2 > 0` degrees of freedom. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fisherf.df1"></a>`df1` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fisherf.df2"></a>`df2` | `real` |  |
| <a name="con-exponential"></a>`Exponential` | `{rate : real}` | Exponential distribution with `rate > 0`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-exponential.rate"></a>`rate` | `real` |  |
| <a name="con-gammadist"></a>`GammaDist` | `{shape : real, rate : real}` | Gamma distribution with `shape > 0` and `rate > 0`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-gammadist.shape"></a>`shape` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-gammadist.rate"></a>`rate` | `real` |  |
| <a name="con-betadist"></a>`BetaDist` | `{alpha : real, beta : real}` | Beta distribution on `[0, 1]` with `alpha > 0` and `beta > 0`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-betadist.alpha"></a>`alpha` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-betadist.beta"></a>`beta` | `real` |  |
| <a name="con-lognormal"></a>`LogNormal` | `{muLog : real, sigmaLog : real}` | Log-normal distribution with log-scale location `muLog` and scale `sigmaLog > 0`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lognormal.mulog"></a>`muLog` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lognormal.sigmalog"></a>`sigmaLog` | `real` |  |
| <a name="con-weibull"></a>`Weibull` | `{shape : real, scale : real}` | Weibull distribution with `shape > 0` and `scale > 0`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-weibull.shape"></a>`shape` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-weibull.scale"></a>`scale` | `real` |  |
| <a name="con-cauchy"></a>`Cauchy` | `{loc : real, scale : real}` | Cauchy distribution with location `loc` and scale `scale > 0`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cauchy.loc"></a>`loc` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cauchy.scale"></a>`scale` | `real` |  |
| <a name="con-laplace"></a>`Laplace` | `{loc : real, scale : real}` | Laplace distribution with location `loc` and scale `scale > 0`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-laplace.loc"></a>`loc` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-laplace.scale"></a>`scale` | `real` |  |
| <a name="con-logistic"></a>`Logistic` | `{loc : real, scale : real}` | Logistic distribution with location `loc` and scale `scale > 0`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-logistic.loc"></a>`loc` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-logistic.scale"></a>`scale` | `real` |  |
| <a name="con-pareto"></a>`Pareto` | `{scale : real, shape : real}` | Pareto Type I distribution on `[scale, +inf)` with `scale > 0` and `shape > 0`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pareto.scale"></a>`scale` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pareto.shape"></a>`shape` | `real` |  |
| <a name="con-halfnormal"></a>`HalfNormal` | `{sigma : real}` | Half-normal distribution on `[0, +inf)` with scale `sigma > 0`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-halfnormal.sigma"></a>`sigma` | `real` |  |
| <a name="con-halfcauchy"></a>`HalfCauchy` | `{scale : real}` | Half-Cauchy distribution on `[0, +inf)` with `scale > 0`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-halfcauchy.scale"></a>`scale` | `real` |  |
| <a name="con-halfstudentt"></a>`HalfStudentT` | `{df : real, scale : real}` | Half-Student's t distribution on `[0, +inf)` with `df > 0` and `scale > 0`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-halfstudentt.df"></a>`df` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-halfstudentt.scale"></a>`scale` | `real` |  |
| <a name="con-inversegamma"></a>`InverseGamma` | `{shape : real, scale : real}` | Inverse-gamma distribution on `(0, +inf)` with `shape > 0` and `scale > 0`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-inversegamma.shape"></a>`shape` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-inversegamma.scale"></a>`scale` | `real` |  |
| <a name="con-inversegaussian"></a>`InverseGaussian` | `{mu : real, lambda : real}` | Inverse-Gaussian (Wald) distribution on `(0, +inf)` with mean `mu > 0` and shape `lambda > 0`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-inversegaussian.mu"></a>`mu` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-inversegaussian.lambda"></a>`lambda` | `real` |  |
| <a name="con-gumbel"></a>`Gumbel` | `{loc : real, scale : real}` | Right-skewed Gumbel (Type I extreme value) distribution with `loc` and `scale > 0`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-gumbel.loc"></a>`loc` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-gumbel.scale"></a>`scale` | `real` |  |

### <a name="type-discrete_t"></a>`discrete_t`

```sml
datatype discrete_t =
    Bernoulli of {p : real}
  | Binomial of {n : int, p : real}
  | Poisson of {lambda : real}
  | Geometric of {p : real}
  | NegativeBinomial of {r : real, p : real}
  | Hypergeometric of {popN : int, succK : int, drawsN : int}
  | DiscreteUniform of {lo : int, hi : int}
  | Categorical of {probs : real vector}
```

Discrete univariate probability distribution family and parameters.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-bernoulli"></a>`Bernoulli` | `{p : real}` | Bernoulli distribution on `{0, 1}` with success probability `p in [0, 1]`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-bernoulli.p"></a>`p` | `real` |  |
| <a name="con-binomial"></a>`Binomial` | `{n : int, p : real}` | Binomial distribution on `{0, ..., n}` with `n >= 0` and `p in [0, 1]`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-binomial.n"></a>`n` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-binomial.p"></a>`p` | `real` |  |
| <a name="con-poisson"></a>`Poisson` | `{lambda : real}` | Poisson distribution on `{0, 1, ...}` with rate `lambda >= 0`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-poisson.lambda"></a>`lambda` | `real` |  |
| <a name="con-geometric"></a>`Geometric` | `{p : real}` | Zero-based geometric distribution (`k >= 0` failures before first success) with `p in (0, 1]`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-geometric.p"></a>`p` | `real` |  |
| <a name="con-negativebinomial"></a>`NegativeBinomial` | `{r : real, p : real}` | Negative binomial distribution (`k >= 0` failures before `r > 0` successes) with `p in (0, 1]`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-negativebinomial.r"></a>`r` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-negativebinomial.p"></a>`p` | `real` |  |
| <a name="con-hypergeometric"></a>`Hypergeometric` | `{popN : int, succK : int, drawsN : int}` | Hypergeometric distribution drawing `drawsN` from `popN` items containing `succK` successes. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-hypergeometric.popn"></a>`popN` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-hypergeometric.succk"></a>`succK` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-hypergeometric.drawsn"></a>`drawsN` | `int` |  |
| <a name="con-discreteuniform"></a>`DiscreteUniform` | `{lo : int, hi : int}` | Discrete uniform distribution on integers `{lo, ..., hi}` with `lo <= hi`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-discreteuniform.lo"></a>`lo` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-discreteuniform.hi"></a>`hi` | `int` |  |
| <a name="con-categorical"></a>`Categorical` | `{probs : real vector}` | Categorical distribution on `{0, ..., length probs - 1}` with non-negative weights summing \> 0. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-categorical.probs"></a>`probs` | `real vector` |  |

### <a name="val-pdf"></a>`pdf`

```sml
val pdf : t -> real -> real
```

`pdf d x` evaluates the probability density function of `d` at `x`.

**Raises** [`StatsError.Error`](../sig/STATS_ERROR.md#exn-error) with [`StatsError.InvalidDistribution`](../sig/STATS_ERROR.md#con-invaliddistribution) if the parameters of `d` are invalid.

**Example** `Real.abs (pdf (Normal {mu = 0.0, sigma = 1.0}) 0.0 - 1.0 / Math.sqrt (2.0 * Math.pi)) < 1.0e~14`

### <a name="val-logpdf"></a>`logPdf`

```sml
val logPdf : t -> real -> real
```

`logPdf d x` evaluates the natural logarithm of the probability density of `d` at `x`.

**Raises** [`StatsError.Error`](../sig/STATS_ERROR.md#exn-error) with [`StatsError.InvalidDistribution`](../sig/STATS_ERROR.md#con-invaliddistribution) if the parameters of `d` are invalid.

### <a name="val-cdf"></a>`cdf`

```sml
val cdf : t -> real -> real
```

`cdf d x` evaluates the cumulative distribution function `P(X <= x)` of `d` at `x`.

**Raises** [`StatsError.Error`](../sig/STATS_ERROR.md#exn-error) with [`StatsError.InvalidDistribution`](../sig/STATS_ERROR.md#con-invaliddistribution) if the parameters of `d` are invalid.

**Example** `Real.abs (cdf (Normal {mu = 0.0, sigma = 1.0}) 0.0 - 0.5) < 1.0e~15`

### <a name="val-sf"></a>`sf`

```sml
val sf : t -> real -> real
```

`sf d x` evaluates the survival function `P(X > x) = 1 - cdf d x` accurately in the upper tail.

**Raises** [`StatsError.Error`](../sig/STATS_ERROR.md#exn-error) with [`StatsError.InvalidDistribution`](../sig/STATS_ERROR.md#con-invaliddistribution) if the parameters of `d` are invalid.

### <a name="val-logcdf"></a>`logCdf`

```sml
val logCdf : t -> real -> real
```

`logCdf d x` evaluates `ln P(X <= x)` accurately in the lower tail without underflow.

**Raises** [`StatsError.Error`](../sig/STATS_ERROR.md#exn-error) with [`StatsError.InvalidDistribution`](../sig/STATS_ERROR.md#con-invaliddistribution) if the parameters of `d` are invalid.

**Example** `Real.isFinite (logCdf (Normal {mu = 0.0, sigma = 1.0}) ~50.0)`

### <a name="val-logsf"></a>`logSf`

```sml
val logSf : t -> real -> real
```

`logSf d x` evaluates `ln P(X > x)` accurately in the upper tail without underflow.

**Raises** [`StatsError.Error`](../sig/STATS_ERROR.md#exn-error) with [`StatsError.InvalidDistribution`](../sig/STATS_ERROR.md#con-invaliddistribution) if the parameters of `d` are invalid.

**Example** `Real.isFinite (logSf (Normal {mu = 0.0, sigma = 1.0}) 50.0)`

### <a name="val-quantile"></a>`quantile`

```sml
val quantile : t -> real -> real
```

`quantile d p` evaluates the inverse cumulative distribution function of `d` at probability `p in [0, 1]`.

**Raises** [`StatsError.Error`](../sig/STATS_ERROR.md#exn-error) with [`StatsError.InvalidDistribution`](../sig/STATS_ERROR.md#con-invaliddistribution) if the parameters of `d` are invalid, or [`StatsError.InvalidInput`](../sig/STATS_ERROR.md#con-invalidinput)/[`StatsError.NonFiniteInput`](../sig/STATS_ERROR.md#con-nonfiniteinput) if `p` is outside `[0, 1]`.

**Example** `Real.abs (quantile (Normal {mu = 0.0, sigma = 1.0}) 0.975 - 1.959963984540054) < 1.0e~13`

### <a name="val-mean"></a>`mean`

```sml
val mean : t -> real option
```

`mean d` returns `SOME` of the finite expected value of `d`, or `NONE` when undefined or infinite.

**Raises** [`StatsError.Error`](../sig/STATS_ERROR.md#exn-error) with [`StatsError.InvalidDistribution`](../sig/STATS_ERROR.md#con-invaliddistribution) if the parameters of `d` are invalid.

### <a name="val-variance"></a>`variance`

```sml
val variance : t -> real option
```

`variance d` returns `SOME` of the finite variance of `d`, or `NONE` when undefined or infinite.

**Raises** [`StatsError.Error`](../sig/STATS_ERROR.md#exn-error) with [`StatsError.InvalidDistribution`](../sig/STATS_ERROR.md#con-invaliddistribution) if the parameters of `d` are invalid.

### <a name="val-sample"></a>`sample`

```sml
val sample : t -> Random.gen -> real * Random.gen
```

`sample d g` draws one variate from continuous distribution `d` and advances `g`.

**Raises** [`StatsError.Error`](../sig/STATS_ERROR.md#exn-error) with [`StatsError.InvalidDistribution`](../sig/STATS_ERROR.md#con-invaliddistribution) if the parameters of `d` are invalid.

**Example** `let val (x, _) = sample (Uniform {a = 0.0, b = 1.0}) (Random.fromSeed 0w1) in x >= 0.0 andalso x <= 1.0 end`

### <a name="val-samplen"></a>`sampleN`

```sml
val sampleN : t -> int * Random.gen -> RealVector.vector * Random.gen
```

`sampleN d (n, g)` draws `n` variates from continuous distribution `d` and advances `g`.

**Raises** [`StatsError.Error`](../sig/STATS_ERROR.md#exn-error) with [`StatsError.InvalidDistribution`](../sig/STATS_ERROR.md#con-invaliddistribution) if the parameters of `d` are invalid, or [`StatsError.InvalidInput`](../sig/STATS_ERROR.md#con-invalidinput) if `n < 0`.

**Example** `RealVector.length (#1 (sampleN (Normal {mu = 0.0, sigma = 1.0}) (4, Random.fromSeed 0w1))) = 4`

### <a name="val-pmf"></a>`pmf`

```sml
val pmf : discrete_t -> int -> real
```

`pmf d k` evaluates the probability mass function `P(X = k)` of discrete distribution `d` at `k`.

**Raises** [`StatsError.Error`](../sig/STATS_ERROR.md#exn-error) with [`StatsError.InvalidDistribution`](../sig/STATS_ERROR.md#con-invaliddistribution) if the parameters of `d` are invalid.

**Example** `Real.abs (pmf (Geometric {p = 0.3}) 0 - 0.3) < 1.0e~14`

### <a name="val-logpmf"></a>`logPmf`

```sml
val logPmf : discrete_t -> int -> real
```

`logPmf d k` evaluates `ln P(X = k)` of discrete distribution `d` at `k`.

**Raises** [`StatsError.Error`](../sig/STATS_ERROR.md#exn-error) with [`StatsError.InvalidDistribution`](../sig/STATS_ERROR.md#con-invaliddistribution) if the parameters of `d` are invalid.

### <a name="val-discretecdf"></a>`discreteCdf`

```sml
val discreteCdf : discrete_t -> int -> real
```

`discreteCdf d k` evaluates the cumulative distribution function `P(X <= k)` of `d` at `k`.

**Raises** [`StatsError.Error`](../sig/STATS_ERROR.md#exn-error) with [`StatsError.InvalidDistribution`](../sig/STATS_ERROR.md#con-invaliddistribution) if the parameters of `d` are invalid.

**Example** `Real.abs (discreteCdf (Bernoulli {p = 0.3}) 0 - 0.7) < 1.0e~14`

### <a name="val-discretesf"></a>`discreteSf`

```sml
val discreteSf : discrete_t -> int -> real
```

`discreteSf d k` evaluates the survival function `P(X > k) = 1 - discreteCdf d k`.

**Raises** [`StatsError.Error`](../sig/STATS_ERROR.md#exn-error) with [`StatsError.InvalidDistribution`](../sig/STATS_ERROR.md#con-invaliddistribution) if the parameters of `d` are invalid.

### <a name="val-discretelogcdf"></a>`discreteLogCdf`

```sml
val discreteLogCdf : discrete_t -> int -> real
```

`discreteLogCdf d k` evaluates `ln P(X <= k)` accurately in the lower tail without underflow.

**Raises** [`StatsError.Error`](../sig/STATS_ERROR.md#exn-error) with [`StatsError.InvalidDistribution`](../sig/STATS_ERROR.md#con-invaliddistribution) if the parameters of `d` are invalid.

### <a name="val-discretelogsf"></a>`discreteLogSf`

```sml
val discreteLogSf : discrete_t -> int -> real
```

`discreteLogSf d k` evaluates `ln P(X > k)` accurately in the upper tail without underflow.

**Raises** [`StatsError.Error`](../sig/STATS_ERROR.md#exn-error) with [`StatsError.InvalidDistribution`](../sig/STATS_ERROR.md#con-invaliddistribution) if the parameters of `d` are invalid.

### <a name="val-discretequantile"></a>`discreteQuantile`

```sml
val discreteQuantile : discrete_t -> real -> int
```

`discreteQuantile d p` returns the smallest integer `k` in support with `P(X <= k) >= p`.

**Raises** [`StatsError.Error`](../sig/STATS_ERROR.md#exn-error) if `d` is invalid, `p` is outside `[0, 1]`, or `p = 1.0` for an unbounded distribution.

**Example** `discreteQuantile (DiscreteUniform {lo = 1, hi = 6}) 0.5 = 3`

### <a name="val-discretemean"></a>`discreteMean`

```sml
val discreteMean : discrete_t -> real
```

`discreteMean d` returns the finite expected value of discrete distribution `d`.

**Raises** [`StatsError.Error`](../sig/STATS_ERROR.md#exn-error) with [`StatsError.InvalidDistribution`](../sig/STATS_ERROR.md#con-invaliddistribution) if the parameters of `d` are invalid.

**Example** `Real.abs (discreteMean (Poisson {lambda = 3.5}) - 3.5) < 1.0e~14`

### <a name="val-discretevariance"></a>`discreteVariance`

```sml
val discreteVariance : discrete_t -> real
```

`discreteVariance d` returns the finite variance of discrete distribution `d`.

**Raises** [`StatsError.Error`](../sig/STATS_ERROR.md#exn-error) with [`StatsError.InvalidDistribution`](../sig/STATS_ERROR.md#con-invaliddistribution) if the parameters of `d` are invalid.

### <a name="val-samplediscrete"></a>`sampleDiscrete`

```sml
val sampleDiscrete : discrete_t -> Random.gen -> int * Random.gen
```

`sampleDiscrete d g` draws one integer variate from discrete distribution `d` and advances `g`.

**Raises** [`StatsError.Error`](../sig/STATS_ERROR.md#exn-error) with [`StatsError.InvalidDistribution`](../sig/STATS_ERROR.md#con-invaliddistribution) if the parameters of `d` are invalid.

**Example** `let val (k, _) = sampleDiscrete (Bernoulli {p = 0.5}) (Random.fromSeed 0w7) in k = 0 orelse k = 1 end`

### <a name="val-samplediscreten"></a>`sampleDiscreteN`

```sml
val sampleDiscreteN : discrete_t -> int * Random.gen -> int vector * Random.gen
```

`sampleDiscreteN d (n, g)` draws `n` integer variates from discrete distribution `d` and advances `g`.

**Raises** [`StatsError.Error`](../sig/STATS_ERROR.md#exn-error) with [`StatsError.InvalidDistribution`](../sig/STATS_ERROR.md#con-invaliddistribution) if the parameters of `d` are invalid, or [`StatsError.InvalidInput`](../sig/STATS_ERROR.md#con-invalidinput) if `n < 0`.

**Example** `Vector.length (#1 (sampleDiscreteN (DiscreteUniform {lo = 1, hi = 6}) (5, Random.fromSeed 0w2))) = 5`

---

<sub>Generated by runedoc from lib/stats/core/dist\_sig.sml; do not edit.</sub>
