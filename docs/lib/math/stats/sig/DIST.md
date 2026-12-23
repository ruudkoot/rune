# signature DIST

[Probability distributions and statistics](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **DIST**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 9 of 9 entries documented |
| Tests | not listed |
| Source | [lib/math/stats/dist\_sig.sml](../../../../../lib/math/stats/dist_sig.sml) |

## Synopsis

```sml
signature DIST
structure Dist :> DIST
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Dist`](../str/Dist.md) |  | [lib/math/stats/dist.sml](../../../../../lib/math/stats/dist.sml) |

Continuous probability distributions: density, log-density, CDF, survival,
and high-precision quantiles.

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
  exception <a href="#exn-domainerror">DomainError</a> of string
  val <a href="#val-pdf">pdf</a> : t -&gt; real -&gt; real
  val <a href="#val-logpdf">logPdf</a> : t -&gt; real -&gt; real
  val <a href="#val-cdf">cdf</a> : t -&gt; real -&gt; real
  val <a href="#val-sf">sf</a> : t -&gt; real -&gt; real
  val <a href="#val-quantile">quantile</a> : t -&gt; real -&gt; real
  val <a href="#val-mean">mean</a> : t -&gt; real option
  val <a href="#val-variance">variance</a> : t -&gt; real option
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

### <a name="exn-domainerror"></a>`DomainError`

```sml
exception DomainError of string
```

Raised when distribution parameters are invalid or a probability lies outside `[0, 1]`.

### <a name="val-pdf"></a>`pdf`

```sml
val pdf : t -> real -> real
```

`pdf d x` evaluates the probability density function of `d` at `x`.

**Raises** [`DomainError`](#exn-domainerror) if the parameters of `d` are invalid.

**Example** `Real.abs (pdf (Normal {mu = 0.0, sigma = 1.0}) 0.0 - 1.0 / Math.sqrt (2.0 * Math.pi)) < 1.0e~14`

### <a name="val-logpdf"></a>`logPdf`

```sml
val logPdf : t -> real -> real
```

`logPdf d x` evaluates the natural logarithm of the probability density of `d` at `x`.

**Raises** [`DomainError`](#exn-domainerror) if the parameters of `d` are invalid.

### <a name="val-cdf"></a>`cdf`

```sml
val cdf : t -> real -> real
```

`cdf d x` evaluates the cumulative distribution function `P(X <= x)` of `d` at `x`.

**Raises** [`DomainError`](#exn-domainerror) if the parameters of `d` are invalid.

**Example** `Real.abs (cdf (Normal {mu = 0.0, sigma = 1.0}) 0.0 - 0.5) < 1.0e~15`

### <a name="val-sf"></a>`sf`

```sml
val sf : t -> real -> real
```

`sf d x` evaluates the survival function `P(X > x) = 1 - cdf d x` accurately in the upper tail.

**Raises** [`DomainError`](#exn-domainerror) if the parameters of `d` are invalid.

### <a name="val-quantile"></a>`quantile`

```sml
val quantile : t -> real -> real
```

`quantile d p` evaluates the inverse cumulative distribution function of `d` at probability `p in [0, 1]`.

**Raises** [`DomainError`](#exn-domainerror) if the parameters of `d` are invalid or `p` is outside `[0, 1]`.

**Example** `Real.abs (quantile (Normal {mu = 0.0, sigma = 1.0}) 0.975 - 1.959963984540054) < 1.0e~13`

### <a name="val-mean"></a>`mean`

```sml
val mean : t -> real option
```

`mean d` returns `SOME` of the finite expected value of `d`, or `NONE` when the expectation is undefined or infinite.

**Raises** [`DomainError`](#exn-domainerror) if the parameters of `d` are invalid.

### <a name="val-variance"></a>`variance`

```sml
val variance : t -> real option
```

`variance d` returns `SOME` of the finite variance of `d`, or `NONE` when the variance is undefined or infinite.

**Raises** [`DomainError`](#exn-domainerror) if the parameters of `d` are invalid.

---

<sub>Generated by runedoc from lib/math/stats/dist\_sig.sml; do not edit.</sub>
