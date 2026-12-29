# signature STATS_DESC

[Core Probability Distributions &amp; Descriptive Statistics](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **STATS_DESC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 26 of 26 entries documented |
| Tests | not listed |
| Source | [lib/stats/core/stats\_sig.sml](../../../../lib/stats/core/stats_sig.sml) |

## Synopsis

```sml
signature STATS_DESC
structure Stats :> STATS_DESC
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Stats`](../str/Stats.md) |  | [lib/stats/core/stats.sml](../../../../lib/stats/core/stats.sml) |

Descriptive statistics, quantiles, KDE, ECDF, Q-Q plots, OLS/polynomial fits,
Cleveland LOESS, and correlation/covariance matrices in `lib/stats/core`.

Zero-tensor and zero-`LinAlg` implementation providing Hyndman-Fan [`R1`](#con-r1)..[`R9`](#con-r9)
quantiles, Tukey notched boxplots, histograms, 1D/2D KDE, ECDF with DKW
bands, Q-Q plots, correlation and covariance matrices over
`RealVector.vector vector`, simple OLS/polynomial fits, and Cleveland LOESS.

**Equivalents** R `stats` ([`quantile`](#val-quantile), `density`, [`ecdf`](#val-ecdf), `cov`, `cor`, [`loess`](#val-loess));
NumPy `percentile`/[`histogram`](#val-histogram)/`cov`; SciPy `scipy.stats`.

## Interface

<pre>
signature STATS_DESC =
sig
  datatype <a href="#type-quantile_type">quantile_type</a> =
      <a href="#con-r1">R1</a>
    | <a href="#con-r2">R2</a>
    | <a href="#con-r3">R3</a>
    | <a href="#con-r4">R4</a>
    | <a href="#con-r5">R5</a>
    | <a href="#con-r6">R6</a>
    | <a href="#con-r7">R7</a>
    | <a href="#con-r8">R8</a>
    | <a href="#con-r9">R9</a>
  datatype <a href="#type-bin_rule">bin_rule</a> =
      <a href="#con-freedmandiaconis">FreedmanDiaconis</a>
    | <a href="#con-scott">Scott</a>
    | <a href="#con-sturges">Sturges</a>
    | <a href="#con-doane">Doane</a>
    | <a href="#con-fixedbins">FixedBins</a> of int
    | <a href="#con-explicitedges">ExplicitEdges</a> of real vector
  datatype <a href="#type-kernel">kernel</a> =
      <a href="#con-gaussiankernel">GaussianKernel</a>
    | <a href="#con-epanechnikovkernel">EpanechnikovKernel</a>
    | <a href="#con-triangularkernel">TriangularKernel</a>
    | <a href="#con-cosinekernel">CosineKernel</a>
  datatype <a href="#type-bw_rule">bw_rule</a> =
      <a href="#con-silverman">Silverman</a>
    | <a href="#con-sheatherjones">SheatherJones</a>
    | <a href="#con-scottbw">ScottBw</a>
    | <a href="#con-fixedbw">FixedBw</a> of real
  type <a href="#type-summary">summary</a> = {
    <a href="#fld-summary.n">n</a> : int,
    <a href="#fld-summary.mean">mean</a> : real,
    <a href="#fld-summary.variance">variance</a> : real,
    <a href="#fld-summary.sd">sd</a> : real,
    <a href="#fld-summary.skewness">skewness</a> : real,
    <a href="#fld-summary.kurtosis">kurtosis</a> : real,
    <a href="#fld-summary.min">min</a> : real,
    <a href="#fld-summary.q25">q25</a> : real,
    <a href="#fld-summary.median">median</a> : real,
    <a href="#fld-summary.q75">q75</a> : real,
    <a href="#fld-summary.max">max</a> : real,
    <a href="#fld-summary.iqr">iqr</a> : real,
    <a href="#fld-summary.mad">mad</a> : real
  }
  type <a href="#type-boxplot_stats">boxplot_stats</a> = {
    <a href="#fld-boxplot_stats.n">n</a> : int,
    <a href="#fld-boxplot_stats.lowhisker">loWhisker</a> : real,
    <a href="#fld-boxplot_stats.q25">q25</a> : real,
    <a href="#fld-boxplot_stats.median">median</a> : real,
    <a href="#fld-boxplot_stats.q75">q75</a> : real,
    <a href="#fld-boxplot_stats.hiwhisker">hiWhisker</a> : real,
    <a href="#fld-boxplot_stats.notchlo">notchLo</a> : real,
    <a href="#fld-boxplot_stats.notchhi">notchHi</a> : real,
    <a href="#fld-boxplot_stats.outliers">outliers</a> : real vector
  }
  type <a href="#type-ols_fit">ols_fit</a> = {
    <a href="#fld-ols_fit.intercept">intercept</a> : real,
    <a href="#fld-ols_fit.slope">slope</a> : real,
    <a href="#fld-ols_fit.rsquared">rSquared</a> : real,
    <a href="#fld-ols_fit.adjrsquared">adjRSquared</a> : real,
    <a href="#fld-ols_fit.residualse">residualSe</a> : real,
    <a href="#fld-ols_fit.df">df</a> : int,
    <a href="#fld-ols_fit.slopese">slopeSe</a> : real,
    <a href="#fld-ols_fit.slopetstat">slopeTStat</a> : real,
    <a href="#fld-ols_fit.slopepvalue">slopePValue</a> : real,
    <a href="#fld-ols_fit.predict">predict</a> : real -&gt; {
      mean : real,
      ci95Lo : real,
      ci95Hi : real,
      pi95Lo : real,
      pi95Hi : real
    }
  }
  type <a href="#type-poly_fit">poly_fit</a> = {
    <a href="#fld-poly_fit.degree">degree</a> : int,
    <a href="#fld-poly_fit.coeffs">coeffs</a> : real vector,
    <a href="#fld-poly_fit.rsquared">rSquared</a> : real,
    <a href="#fld-poly_fit.residualse">residualSe</a> : real,
    <a href="#fld-poly_fit.predict">predict</a> : real -&gt; {mean : real, ci95Lo : real, ci95Hi : real}
  }
  type <a href="#type-loess_fit">loess_fit</a> = {
    <a href="#fld-loess_fit.span">span</a> : real,
    <a href="#fld-loess_fit.degree">degree</a> : int,
    <a href="#fld-loess_fit.robustiters">robustIters</a> : int,
    <a href="#fld-loess_fit.eval">eval</a> : real -&gt; {mean : real, se : real}
  }
  val <a href="#val-summarize">summarize</a> : real vector -&gt; summary
  val <a href="#val-quantile">quantile</a> : quantile_type -&gt; real vector * real -&gt; real
  val <a href="#val-quantiles">quantiles</a> : quantile_type -&gt; real vector * real vector -&gt; real vector
  val <a href="#val-boxplot">boxplot</a> : real vector -&gt; boxplot_stats
  val <a href="#val-histogram">histogram</a> : bin_rule -&gt; real vector -&gt; {
    <a href="#fld-histogram.edges">edges</a> : real vector,
    <a href="#fld-histogram.counts">counts</a> : int vector,
    <a href="#fld-histogram.densities">densities</a> : real vector
  }
  val <a href="#val-kde1d">kde1d</a> : {
    <a href="#fld-kde1d.kernel">kernel</a> : kernel,
    <a href="#fld-kde1d.bandwidth">bandwidth</a> : bw_rule,
    <a href="#fld-kde1d.gridsize">gridSize</a> : int,
    <a href="#fld-kde1d.range">range</a> : (real * real) option
  } -&gt; real vector -&gt; {xs : real vector, densities : real vector, bw : real}
  val <a href="#val-kde2d">kde2d</a> : {
    <a href="#fld-kde2d.gridx">gridX</a> : int,
    <a href="#fld-kde2d.gridy">gridY</a> : int,
    <a href="#fld-kde2d.xrange">xRange</a> : (real * real) option,
    <a href="#fld-kde2d.yrange">yRange</a> : (real * real) option
  } -&gt; real vector * real vector -&gt; {
    xs : real vector,
    ys : real vector,
    z : real vector,
    bwX : real,
    bwY : real
  }
  val <a href="#val-ecdf">ecdf</a> : real vector -&gt; {
    <a href="#fld-ecdf.xs">xs</a> : real vector,
    <a href="#fld-ecdf.ps">ps</a> : real vector,
    <a href="#fld-ecdf.dkwband95">dkwBand95</a> : real
  }
  val <a href="#val-qqnormal">qqNormal</a> : real vector -&gt; {
    <a href="#fld-qqnormal.theoretical">theoretical</a> : real vector,
    <a href="#fld-qqnormal.sample">sample</a> : real vector,
    <a href="#fld-qqnormal.intercept">intercept</a> : real,
    <a href="#fld-qqnormal.slope">slope</a> : real,
    <a href="#fld-qqnormal.ci95lo">ci95Lo</a> : real vector,
    <a href="#fld-qqnormal.ci95hi">ci95Hi</a> : real vector
  }
  val <a href="#val-qqdist">qqDist</a> : Dist.t -&gt; real vector -&gt; {
    <a href="#fld-qqdist.theoretical">theoretical</a> : real vector,
    <a href="#fld-qqdist.sample">sample</a> : real vector,
    <a href="#fld-qqdist.intercept">intercept</a> : real,
    <a href="#fld-qqdist.slope">slope</a> : real
  }
  val <a href="#val-ols">ols</a> : real vector * real vector -&gt; ols_fit
  val <a href="#val-polyfit">polyFit</a> : int -&gt; real vector * real vector -&gt; poly_fit
  val <a href="#val-loess">loess</a> : {<a href="#fld-loess.span">span</a> : real, <a href="#fld-loess.degree">degree</a> : int, <a href="#fld-loess.robustiters">robustIters</a> : int} -&gt; real vector * real vector -&gt; loess_fit
  val <a href="#val-corpearson">corPearson</a> : real vector * real vector -&gt; real
  val <a href="#val-corspearman">corSpearman</a> : real vector * real vector -&gt; real
  val <a href="#val-covmatrix">covMatrix</a> : real vector vector -&gt; RealVector.vector vector
  val <a href="#val-cormatrix">corMatrix</a> : real vector vector -&gt; RealVector.vector vector
end
</pre>

### <a name="type-quantile_type"></a>`quantile_type`

```sml
datatype quantile_type =
    R1
  | R2
  | R3
  | R4
  | R5
  | R6
  | R7
  | R8
  | R9
```

Hyndman and Fan (1996) sample quantile estimator definitions ([`R1`](#con-r1)..[`R9`](#con-r9)).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-r1"></a>`R1` |  | Inverse empirical distribution function (NumPy `inverted_cdf`). |
| <a name="con-r2"></a>`R2` |  | Inverse empirical distribution function with averaging at discontinuities (`averaged_inverted_cdf`). |
| <a name="con-r3"></a>`R3` |  | Closest observation with ties rounded to even 0-based index (`closest_observation`). |
| <a name="con-r4"></a>`R4` |  | Linear interpolation of the empirical CDF (`interpolated_inverted_cdf`). |
| <a name="con-r5"></a>`R5` |  | Piecewise linear Hazen estimator (`hazen`, `m = 1/2`). |
| <a name="con-r6"></a>`R6` |  | Piecewise linear Weibull estimator (`weibull`, `m = p`). |
| <a name="con-r7"></a>`R7` |  | R and NumPy default piecewise linear estimator (`linear`, `m = 1 - p`). |
| <a name="con-r8"></a>`R8` |  | Median-unbiased piecewise linear estimator (`median_unbiased`, `m = (p + 1)/3`). |
| <a name="con-r9"></a>`R9` |  | Approximately normal-unbiased piecewise linear estimator (`normal_unbiased`, `m = p/4 + 3/8`). |

### <a name="type-bin_rule"></a>`bin_rule`

```sml
datatype bin_rule =
    FreedmanDiaconis
  | Scott
  | Sturges
  | Doane
  | FixedBins of int
  | ExplicitEdges of real vector
```

Histogram bin-width or edge-selection strategy.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-freedmandiaconis"></a>`FreedmanDiaconis` |  | Freedman-Diaconis rule `h = 2 * IQR * n^(-1/3)`. |
| <a name="con-scott"></a>`Scott` |  | Scott's normal reference rule `h = 3.49 * sd * n^(-1/3)`. |
| <a name="con-sturges"></a>`Sturges` |  | Sturges' rule `k = ceil(log2 n + 1)`. |
| <a name="con-doane"></a>`Doane` |  | Doane's skewness-adjusted extension of Sturges' rule. |
| <a name="con-fixedbins"></a>`FixedBins` | `int` | Explicit number of equal-width bins (`>= 1`). |
| <a name="con-explicitedges"></a>`ExplicitEdges` | `real vector` | User-supplied strictly increasing bin edges (length `>= 2`). |

### <a name="type-kernel"></a>`kernel`

```sml
datatype kernel =
    GaussianKernel
  | EpanechnikovKernel
  | TriangularKernel
  | CosineKernel
```

Kernel function for one-dimensional kernel density estimation.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-gaussiankernel"></a>`GaussianKernel` |  | Standard normal kernel `(1 / sqrt(2*pi)) * exp(-u^2 / 2)`. |
| <a name="con-epanechnikovkernel"></a>`EpanechnikovKernel` |  | Parabolic Epanechnikov kernel `0.75 * (1 - u^2)` on `[-1, 1]`. |
| <a name="con-triangularkernel"></a>`TriangularKernel` |  | Triangular tent kernel `1 - \|u\|` on `[-1, 1]`. |
| <a name="con-cosinekernel"></a>`CosineKernel` |  | Raised-cosine kernel `(pi / 4) * cos(pi * u / 2)` on `[-1, 1]`. |

### <a name="type-bw_rule"></a>`bw_rule`

```sml
datatype bw_rule =
    Silverman
  | SheatherJones
  | ScottBw
  | FixedBw of real
```

Bandwidth selection strategy for one-dimensional kernel density estimation.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-silverman"></a>`Silverman` |  | Silverman's rule of thumb `0.9 * min(sd, IQR / 1.34) * n^(-1/5)`. |
| <a name="con-sheatherjones"></a>`SheatherJones` |  | Sheather-Jones (1991) solve-the-equation plug-in bandwidth. |
| <a name="con-scottbw"></a>`ScottBw` |  | Scott's rule `1.06 * sd * n^(-1/5)`. |
| <a name="con-fixedbw"></a>`FixedBw` | `real` | Explicit positive bandwidth. |

### <a name="type-summary"></a>`summary`

```sml
type summary = {
  n : int,
  mean : real,
  variance : real,
  sd : real,
  skewness : real,
  kurtosis : real,
  min : real,
  q25 : real,
  median : real,
  q75 : real,
  max : real,
  iqr : real,
  mad : real
}
```

Comprehensive univariate descriptive summary statistics.

`variance` uses the `n - 1` denominator; `skewness` and excess `kurtosis` are population sample moments; `mad` is the raw median absolute deviation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-summary.n"></a>`n` | `int` |  |
| <a name="fld-summary.mean"></a>`mean` | `real` |  |
| <a name="fld-summary.variance"></a>`variance` | `real` |  |
| <a name="fld-summary.sd"></a>`sd` | `real` |  |
| <a name="fld-summary.skewness"></a>`skewness` | `real` |  |
| <a name="fld-summary.kurtosis"></a>`kurtosis` | `real` |  |
| <a name="fld-summary.min"></a>`min` | `real` |  |
| <a name="fld-summary.q25"></a>`q25` | `real` |  |
| <a name="fld-summary.median"></a>`median` | `real` |  |
| <a name="fld-summary.q75"></a>`q75` | `real` |  |
| <a name="fld-summary.max"></a>`max` | `real` |  |
| <a name="fld-summary.iqr"></a>`iqr` | `real` |  |
| <a name="fld-summary.mad"></a>`mad` | `real` |  |

### <a name="type-boxplot_stats"></a>`boxplot_stats`

```sml
type boxplot_stats = {
  n : int,
  loWhisker : real,
  q25 : real,
  median : real,
  q75 : real,
  hiWhisker : real,
  notchLo : real,
  notchHi : real,
  outliers : real vector
}
```

Tukey five-number summary, 1.5\*IQR retracted whiskers, 95% median notches (`median +/- 1.58 * IQR / sqrt n`), and sorted outliers.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-boxplot_stats.n"></a>`n` | `int` |  |
| <a name="fld-boxplot_stats.lowhisker"></a>`loWhisker` | `real` |  |
| <a name="fld-boxplot_stats.q25"></a>`q25` | `real` |  |
| <a name="fld-boxplot_stats.median"></a>`median` | `real` |  |
| <a name="fld-boxplot_stats.q75"></a>`q75` | `real` |  |
| <a name="fld-boxplot_stats.hiwhisker"></a>`hiWhisker` | `real` |  |
| <a name="fld-boxplot_stats.notchlo"></a>`notchLo` | `real` |  |
| <a name="fld-boxplot_stats.notchhi"></a>`notchHi` | `real` |  |
| <a name="fld-boxplot_stats.outliers"></a>`outliers` | `real vector` |  |

### <a name="type-ols_fit"></a>`ols_fit`

```sml
type ols_fit = {
  intercept : real,
  slope : real,
  rSquared : real,
  adjRSquared : real,
  residualSe : real,
  df : int,
  slopeSe : real,
  slopeTStat : real,
  slopePValue : real,
  predict : real -> {
    mean : real,
    ci95Lo : real,
    ci95Hi : real,
    pi95Lo : real,
    pi95Hi : real
  }
}
```

Simple ordinary least-squares linear regression fit with inference statistics and 95% confidence/prediction interval predictor.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ols_fit.intercept"></a>`intercept` | `real` |  |
| <a name="fld-ols_fit.slope"></a>`slope` | `real` |  |
| <a name="fld-ols_fit.rsquared"></a>`rSquared` | `real` |  |
| <a name="fld-ols_fit.adjrsquared"></a>`adjRSquared` | `real` |  |
| <a name="fld-ols_fit.residualse"></a>`residualSe` | `real` |  |
| <a name="fld-ols_fit.df"></a>`df` | `int` |  |
| <a name="fld-ols_fit.slopese"></a>`slopeSe` | `real` |  |
| <a name="fld-ols_fit.slopetstat"></a>`slopeTStat` | `real` |  |
| <a name="fld-ols_fit.slopepvalue"></a>`slopePValue` | `real` |  |
| <a name="fld-ols_fit.predict"></a>`predict` | `real -> { mean : real, ci95Lo : real, ci95Hi : real, pi95Lo : real, pi95Hi : real }` |  |

### <a name="type-poly_fit"></a>`poly_fit`

```sml
type poly_fit = {
  degree : int,
  coeffs : real vector,
  rSquared : real,
  residualSe : real,
  predict : real -> {mean : real, ci95Lo : real, ci95Hi : real}
}
```

Polynomial least-squares regression fit with monomial coefficients `[c0, c1, ..., cd]` and 95% confidence band predictor.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-poly_fit.degree"></a>`degree` | `int` |  |
| <a name="fld-poly_fit.coeffs"></a>`coeffs` | `real vector` |  |
| <a name="fld-poly_fit.rsquared"></a>`rSquared` | `real` |  |
| <a name="fld-poly_fit.residualse"></a>`residualSe` | `real` |  |
| <a name="fld-poly_fit.predict"></a>`predict` | `real -> {mean : real, ci95Lo : real, ci95Hi : real}` |  |

### <a name="type-loess_fit"></a>`loess_fit`

```sml
type loess_fit = {
  span : real,
  degree : int,
  robustIters : int,
  eval : real -> {mean : real, se : real}
}
```

Cleveland (1979) locally weighted scatterplot smoothing fit with pointwise prediction and standard error.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-loess_fit.span"></a>`span` | `real` |  |
| <a name="fld-loess_fit.degree"></a>`degree` | `int` |  |
| <a name="fld-loess_fit.robustiters"></a>`robustIters` | `int` |  |
| <a name="fld-loess_fit.eval"></a>`eval` | `real -> {mean : real, se : real}` |  |

### <a name="val-summarize"></a>`summarize`

```sml
val summarize : real vector -> summary
```

`summarize xs` computes Welford-centered moments, quartiles, IQR, and MAD of `xs`.

**Raises** [`StatsError.Error`](../sig/STATS_ERROR.md#exn-error) with [`StatsError.EmptyData`](../sig/STATS_ERROR.md#con-emptydata) or [`StatsError.NonFiniteInput`](../sig/STATS_ERROR.md#con-nonfiniteinput).

**Example** `Real.abs (#mean (summarize (Vector.fromList [1.0, 2.0, 3.0, 4.0])) - 2.5) < 1.0e~14`

### <a name="val-quantile"></a>`quantile`

```sml
val quantile : quantile_type -> real vector * real -> real
```

`quantile kind (xs, p)` computes the Hyndman-Fan `kind` sample quantile of `xs` at probability `p in [0, 1]`.

**Raises** [`StatsError.Error`](../sig/STATS_ERROR.md#exn-error) with [`StatsError.EmptyData`](../sig/STATS_ERROR.md#con-emptydata), [`StatsError.NonFiniteInput`](../sig/STATS_ERROR.md#con-nonfiniteinput), or [`StatsError.InvalidInput`](../sig/STATS_ERROR.md#con-invalidinput).

**Example** `Real.abs (quantile R7 (Vector.fromList [1.0, 2.0, 3.0, 4.0], 0.5) - 2.5) < 1.0e~14`

### <a name="val-quantiles"></a>`quantiles`

```sml
val quantiles : quantile_type -> real vector * real vector -> real vector
```

`quantiles kind (xs, ps)` computes the Hyndman-Fan `kind` sample quantiles of `xs` at all probabilities in `ps` in one sort pass.

**Raises** [`StatsError.Error`](../sig/STATS_ERROR.md#exn-error) with [`StatsError.EmptyData`](../sig/STATS_ERROR.md#con-emptydata), [`StatsError.NonFiniteInput`](../sig/STATS_ERROR.md#con-nonfiniteinput), or [`StatsError.InvalidInput`](../sig/STATS_ERROR.md#con-invalidinput).

### <a name="val-boxplot"></a>`boxplot`

```sml
val boxplot : real vector -> boxplot_stats
```

`boxplot xs` computes Tukey boxplot whiskers, 95% notches, and sorted outliers of `xs`.

**Raises** [`StatsError.Error`](../sig/STATS_ERROR.md#exn-error) with [`StatsError.EmptyData`](../sig/STATS_ERROR.md#con-emptydata) or [`StatsError.NonFiniteInput`](../sig/STATS_ERROR.md#con-nonfiniteinput).

### <a name="val-histogram"></a>`histogram`

```sml
val histogram : bin_rule -> real vector -> {
  edges : real vector,
  counts : int vector,
  densities : real vector
}
```

`histogram rule xs` bins `xs` according to `rule` and returns bin edges, integer counts, and unit-area densities.

Bins cover half-open intervals `[e_i, e_{i+1})` with the final bin closed on the right.

**Raises** [`StatsError.Error`](../sig/STATS_ERROR.md#exn-error) with [`StatsError.EmptyData`](../sig/STATS_ERROR.md#con-emptydata), [`StatsError.NonFiniteInput`](../sig/STATS_ERROR.md#con-nonfiniteinput), or [`StatsError.InvalidInput`](../sig/STATS_ERROR.md#con-invalidinput).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-histogram.edges"></a>`edges` | `real vector` |  |
| <a name="fld-histogram.counts"></a>`counts` | `int vector` |  |
| <a name="fld-histogram.densities"></a>`densities` | `real vector` |  |

### <a name="val-kde1d"></a>`kde1d`

```sml
val kde1d : {
  kernel : kernel,
  bandwidth : bw_rule,
  gridSize : int,
  range : (real * real) option
} -> real vector -> {xs : real vector, densities : real vector, bw : real}
```

`kde1d cfg xs` computes a one-dimensional kernel density estimate of `xs` on an evenly spaced grid of size `#gridSize cfg`.

**Raises** [`StatsError.Error`](../sig/STATS_ERROR.md#exn-error) on invalid `cfg` parameters, empty/insufficient sample, or non-finite values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-kde1d.kernel"></a>`kernel` | `kernel` |  |
| <a name="fld-kde1d.bandwidth"></a>`bandwidth` | `bw_rule` |  |
| <a name="fld-kde1d.gridsize"></a>`gridSize` | `int` |  |
| <a name="fld-kde1d.range"></a>`range` | `(real * real) option` |  |

### <a name="val-kde2d"></a>`kde2d`

```sml
val kde2d : {
  gridX : int,
  gridY : int,
  xRange : (real * real) option,
  yRange : (real * real) option
} -> real vector * real vector -> {
  xs : real vector,
  ys : real vector,
  z : real vector,
  bwX : real,
  bwY : real
}
```

`kde2d cfg (xs, ys)` computes a two-dimensional product Gaussian kernel density estimate using Scott's `n^(-1/6)` bandwidths.

The returned `z` vector is stored in row-major order where index `iy * gridX + ix` corresponds to `(xs[ix], ys[iy])`.

**Raises** [`StatsError.Error`](../sig/STATS_ERROR.md#exn-error) on unequal lengths, fewer than 2 points, non-finite values, or invalid grid/range settings.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-kde2d.gridx"></a>`gridX` | `int` |  |
| <a name="fld-kde2d.gridy"></a>`gridY` | `int` |  |
| <a name="fld-kde2d.xrange"></a>`xRange` | `(real * real) option` |  |
| <a name="fld-kde2d.yrange"></a>`yRange` | `(real * real) option` |  |

### <a name="val-ecdf"></a>`ecdf`

```sml
val ecdf : real vector -> {
  xs : real vector,
  ps : real vector,
  dkwBand95 : real
}
```

`ecdf xs` computes the right-continuous empirical cumulative distribution function of `xs` and its 95% DKW band half-width.

Evaluates at the unique sorted values of `xs` with band half-width `sqrt(ln(2 / 0.05) / (2n))`.

**Raises** [`StatsError.Error`](../sig/STATS_ERROR.md#exn-error) with [`StatsError.EmptyData`](../sig/STATS_ERROR.md#con-emptydata) or [`StatsError.NonFiniteInput`](../sig/STATS_ERROR.md#con-nonfiniteinput).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ecdf.xs"></a>`xs` | `real vector` |  |
| <a name="fld-ecdf.ps"></a>`ps` | `real vector` |  |
| <a name="fld-ecdf.dkwband95"></a>`dkwBand95` | `real` |  |

### <a name="val-qqnormal"></a>`qqNormal`

```sml
val qqNormal : real vector -> {
  theoretical : real vector,
  sample : real vector,
  intercept : real,
  slope : real,
  ci95Lo : real vector,
  ci95Hi : real vector
}
```

`qqNormal xs` computes Blom normal Q-Q plotting coordinates, the quartile reference line, and the pointwise 95% order-statistic standard-error envelope.

**Raises** [`StatsError.Error`](../sig/STATS_ERROR.md#exn-error) with [`StatsError.EmptyData`](../sig/STATS_ERROR.md#con-emptydata), [`StatsError.InsufficientData`](../sig/STATS_ERROR.md#con-insufficientdata), or [`StatsError.NonFiniteInput`](../sig/STATS_ERROR.md#con-nonfiniteinput).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-qqnormal.theoretical"></a>`theoretical` | `real vector` |  |
| <a name="fld-qqnormal.sample"></a>`sample` | `real vector` |  |
| <a name="fld-qqnormal.intercept"></a>`intercept` | `real` |  |
| <a name="fld-qqnormal.slope"></a>`slope` | `real` |  |
| <a name="fld-qqnormal.ci95lo"></a>`ci95Lo` | `real vector` |  |
| <a name="fld-qqnormal.ci95hi"></a>`ci95Hi` | `real vector` |  |

### <a name="val-qqdist"></a>`qqDist`

```sml
val qqDist : Dist.t -> real vector -> {
  theoretical : real vector,
  sample : real vector,
  intercept : real,
  slope : real
}
```

`qqDist d xs` computes Blom Q-Q plotting coordinates and the quartile reference line against continuous distribution `d`.

**Raises** [`StatsError.Error`](../sig/STATS_ERROR.md#exn-error) with [`StatsError.EmptyData`](../sig/STATS_ERROR.md#con-emptydata), [`StatsError.InsufficientData`](../sig/STATS_ERROR.md#con-insufficientdata), [`StatsError.NonFiniteInput`](../sig/STATS_ERROR.md#con-nonfiniteinput), or [`StatsError.InvalidDistribution`](../sig/STATS_ERROR.md#con-invaliddistribution).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-qqdist.theoretical"></a>`theoretical` | `real vector` |  |
| <a name="fld-qqdist.sample"></a>`sample` | `real vector` |  |
| <a name="fld-qqdist.intercept"></a>`intercept` | `real` |  |
| <a name="fld-qqdist.slope"></a>`slope` | `real` |  |

### <a name="val-ols"></a>`ols`

```sml
val ols : real vector * real vector -> ols_fit
```

`ols (xs, ys)` fits a simple linear model `y = intercept + slope * x` via centered and scaled Householder QR.

Includes inference statistics and exact Student-t 95% confidence and prediction intervals.

**Raises** [`StatsError.Error`](../sig/STATS_ERROR.md#exn-error) on shape mismatch, fewer than 3 points, non-finite values, or constant `xs`.

**Example** `Real.abs (#slope (ols (Vector.fromList [1.0, 2.0, 3.0, 4.0], Vector.fromList [3.0, 5.0, 7.0, 9.0])) - 2.0) < 1.0e~12`

### <a name="val-polyfit"></a>`polyFit`

```sml
val polyFit : int -> real vector * real vector -> poly_fit
```

`polyFit deg (xs, ys)` fits a degree-`deg` polynomial via centered Chebyshev-basis Householder QR.

Returns monomial coefficients `[c0, ..., cd]` and a 95% confidence-band predictor evaluated in the orthogonal basis.

**Raises** [`StatsError.Error`](../sig/STATS_ERROR.md#exn-error) on invalid `deg`, unequal length, fewer than `deg + 1` points, non-finite values, or rank-deficient design.

### <a name="val-loess"></a>`loess`

```sml
val loess : {span : real, degree : int, robustIters : int} -> real vector * real vector -> loess_fit
```

`loess cfg (xs, ys)` fits a Cleveland (1979) tricube locally weighted polynomial smoother of degree `0`, `1`, or `2`.

Performs `#robustIters cfg` bisquare robustness reweighting passes and computes local hat-weight standard errors.

**Raises** [`StatsError.Error`](../sig/STATS_ERROR.md#exn-error) on invalid `cfg`, mismatched/non-finite inputs, or insufficient observations.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-loess.span"></a>`span` | `real` |  |
| <a name="fld-loess.degree"></a>`degree` | `int` |  |
| <a name="fld-loess.robustiters"></a>`robustIters` | `int` |  |

### <a name="val-corpearson"></a>`corPearson`

```sml
val corPearson : real vector * real vector -> real
```

`corPearson (xs, ys)` computes the Pearson product-moment correlation coefficient in `[-1, 1]`.

**Raises** [`StatsError.Error`](../sig/STATS_ERROR.md#exn-error) on shape mismatch, fewer than 2 points, non-finite values, or zero variance.

### <a name="val-corspearman"></a>`corSpearman`

```sml
val corSpearman : real vector * real vector -> real
```

`corSpearman (xs, ys)` computes the Spearman rank correlation coefficient with average midranks for ties.

**Raises** [`StatsError.Error`](../sig/STATS_ERROR.md#exn-error) on shape mismatch, fewer than 2 points, non-finite values, or zero rank variance.

### <a name="val-covmatrix"></a>`covMatrix`

```sml
val covMatrix : real vector vector -> RealVector.vector vector
```

`covMatrix series` computes the `p`\-by-`p` unbiased (`n - 1` denominator) sample covariance matrix of `series`.

Requires `p >= 1` equal-length variable vectors, each of length `n >= 2`.
Returns a `p`\-element vector of `p`\-element row [`RealVector.vector`](../../basis/sig/MONO_VECTOR.md#type-vector)s without requiring `Tensor` or `LinAlg`.

**Raises** [`StatsError.Error`](../sig/STATS_ERROR.md#exn-error) with [`StatsError.EmptyData`](../sig/STATS_ERROR.md#con-emptydata), [`StatsError.ShapeMismatch`](../sig/STATS_ERROR.md#con-shapemismatch), [`StatsError.InsufficientData`](../sig/STATS_ERROR.md#con-insufficientdata), or [`StatsError.NonFiniteInput`](../sig/STATS_ERROR.md#con-nonfiniteinput).

### <a name="val-cormatrix"></a>`corMatrix`

```sml
val corMatrix : real vector vector -> RealVector.vector vector
```

`corMatrix series` computes the `p`\-by-`p` sample Pearson correlation matrix across `p` equal-length variable vectors `series`, each of length `n >= 2`.

Returns a `p`\-element vector of `p`\-element row [`RealVector.vector`](../../basis/sig/MONO_VECTOR.md#type-vector)s with `1.0` on the diagonal.

**Raises** [`StatsError.Error`](../sig/STATS_ERROR.md#exn-error) with [`StatsError.EmptyData`](../sig/STATS_ERROR.md#con-emptydata), [`StatsError.ShapeMismatch`](../sig/STATS_ERROR.md#con-shapemismatch), [`StatsError.InsufficientData`](../sig/STATS_ERROR.md#con-insufficientdata), [`StatsError.NonFiniteInput`](../sig/STATS_ERROR.md#con-nonfiniteinput), or [`StatsError.InvalidInput`](../sig/STATS_ERROR.md#con-invalidinput) (zero-variance column).

---

<sub>Generated by runedoc from lib/stats/core/stats\_sig.sml; do not edit.</sub>
