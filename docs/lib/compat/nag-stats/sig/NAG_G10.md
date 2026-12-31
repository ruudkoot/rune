# signature NAG_G10

[NAG Compatibility: Statistics, Probability &amp; Time Series (G01-G22)](../README.md) &rsaquo; Mathematics &rsaquo; **NAG_G10**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/compat/nag/stats/nag\_g10\_sig.sml](../../../../../lib/compat/nag/stats/nag_g10_sig.sml) |

## Synopsis

```sml
signature NAG_G10
structure NagG10 :> NAG_G10
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NagG10`](../str/NagG10.md) | NAG Mark 31.1 Chapter G10 compatibility facade. | [lib/compat/nag/stats/nag\_g10.sml](../../../../../lib/compat/nag/stats/nag_g10.sml) |

NAG Mark 31.1 Chapter `G10` compatibility facade: Reinsch cubic smoothing
splines with GCV/df selection, 1D kernel density estimation, Tukey compound
running medians, and weighted PAVA isotonic regression.

**Equivalents** NAG Mark 31.1 `G10` ([`g10ab`](#val-g10ab), [`g10ac`](#val-g10ac), [`g10ad`](#val-g10ad), [`g10ba`](#val-g10ba),
[`g10ca`](#val-g10ca), [`g10za`](#val-g10za)); [`StatsSmooth`](../../../stats/str/StatsSmooth.md), [`Stats`](../../../stats-core/str/Stats.md).

## Interface

<pre>
signature NAG_G10 =
sig
  val <a href="#val-g10ab">g10ab</a> : {
    <a href="#fld-g10ab.limits">limits</a> : StatsLimits.t, <a href="#fld-g10ab.x">x</a> : RealVector.vector, <a href="#fld-g10ab.y">y</a> : RealVector.vector,
    <a href="#fld-g10ab.weights">weights</a> : RealVector.vector option, <a href="#fld-g10ab.criterion">criterion</a> : StatsSmooth.smooth_criterion
  } -&gt; StatsSmooth.smooth_spline_fit
  val <a href="#val-nag_smooth_fit_spline">nag_smooth_fit_spline</a> : {
    <a href="#fld-nag_smooth_fit_spline.limits">limits</a> : StatsLimits.t, <a href="#fld-nag_smooth_fit_spline.x">x</a> : RealVector.vector, <a href="#fld-nag_smooth_fit_spline.y">y</a> : RealVector.vector,
    <a href="#fld-nag_smooth_fit_spline.weights">weights</a> : RealVector.vector option, <a href="#fld-nag_smooth_fit_spline.criterion">criterion</a> : StatsSmooth.smooth_criterion
  } -&gt; StatsSmooth.smooth_spline_fit
  val <a href="#val-g10ac">g10ac</a> : StatsSmooth.smooth_spline_fit -&gt; RealVector.vector -&gt; RealVector.vector
  val <a href="#val-nag_smooth_eval_spline">nag_smooth_eval_spline</a> : StatsSmooth.smooth_spline_fit -&gt; RealVector.vector -&gt; RealVector.vector
  val <a href="#val-g10ad">g10ad</a> : StatsSmooth.smooth_spline_fit -&gt; {<a href="#fld-g10ad.xnew">xNew</a> : RealVector.vector, <a href="#fld-g10ad.order">order</a> : int} -&gt; RealVector.vector
  val <a href="#val-nag_smooth_deriv_spline">nag_smooth_deriv_spline</a> : StatsSmooth.smooth_spline_fit -&gt; {<a href="#fld-nag_smooth_deriv_spline.xnew">xNew</a> : RealVector.vector, <a href="#fld-nag_smooth_deriv_spline.order">order</a> : int} -&gt; RealVector.vector
  val <a href="#val-g10ba">g10ba</a> : {
    <a href="#fld-g10ba.kernel">kernel</a> : Stats.kernel, <a href="#fld-g10ba.bandwidth">bandwidth</a> : Stats.bw_rule, <a href="#fld-g10ba.gridsize">gridSize</a> : int, <a href="#fld-g10ba.range">range</a> : (real * real) option
  } -&gt; real vector -&gt; {xs : real vector, densities : real vector, bw : real}
  val <a href="#val-nag_smooth_kde_1d">nag_smooth_kde_1d</a> : {
    <a href="#fld-nag_smooth_kde_1d.kernel">kernel</a> : Stats.kernel, <a href="#fld-nag_smooth_kde_1d.bandwidth">bandwidth</a> : Stats.bw_rule, <a href="#fld-nag_smooth_kde_1d.gridsize">gridSize</a> : int, <a href="#fld-nag_smooth_kde_1d.range">range</a> : (real * real) option
  } -&gt; real vector -&gt; {xs : real vector, densities : real vector, bw : real}
  val <a href="#val-g10ca">g10ca</a> : StatsSmooth.median_rule -&gt; RealVector.vector -&gt; {<a href="#fld-g10ca.smooth">smooth</a> : RealVector.vector, <a href="#fld-g10ca.rough">rough</a> : RealVector.vector}
  val <a href="#val-nag_smooth_data_running_median">nag_smooth_data_running_median</a> : StatsSmooth.median_rule -&gt; RealVector.vector -&gt; {<a href="#fld-nag_smooth_data_running_median.smooth">smooth</a> : RealVector.vector, <a href="#fld-nag_smooth_data_running_median.rough">rough</a> : RealVector.vector}
  val <a href="#val-g10za">g10za</a> : {
    <a href="#fld-g10za.x">x</a> : RealVector.vector, <a href="#fld-g10za.y">y</a> : RealVector.vector, <a href="#fld-g10za.weights">weights</a> : RealVector.vector option, <a href="#fld-g10za.increasing">increasing</a> : bool
  } -&gt; {xSorted : RealVector.vector, yFitted : RealVector.vector, yFittedOriginalOrder : RealVector.vector, rss : real}
  val <a href="#val-nag_smooth_isotonic">nag_smooth_isotonic</a> : {
    <a href="#fld-nag_smooth_isotonic.x">x</a> : RealVector.vector, <a href="#fld-nag_smooth_isotonic.y">y</a> : RealVector.vector, <a href="#fld-nag_smooth_isotonic.weights">weights</a> : RealVector.vector option, <a href="#fld-nag_smooth_isotonic.increasing">increasing</a> : bool
  } -&gt; {xSorted : RealVector.vector, yFitted : RealVector.vector, yFittedOriginalOrder : RealVector.vector, rss : real}
end
</pre>

### <a name="val-g10ab"></a>`g10ab`

```sml
val g10ab : {
  limits : StatsLimits.t, x : RealVector.vector, y : RealVector.vector,
  weights : RealVector.vector option, criterion : StatsSmooth.smooth_criterion
} -> StatsSmooth.smooth_spline_fit
```

`g10ab args` fits a Reinsch `O(n)` cubic smoothing spline ([`StatsSmooth.smoothSpline`](../../../stats/sig/STATS_SMOOTH.md#val-smoothspline)).

**Equivalents** NAG [`g10ab`](#val-g10ab) ([`nag_smooth_fit_spline`](#val-nag_smooth_fit_spline)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g10ab.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-g10ab.x"></a>`x` | `RealVector.vector` |  |
| <a name="fld-g10ab.y"></a>`y` | `RealVector.vector` |  |
| <a name="fld-g10ab.weights"></a>`weights` | `RealVector.vector option` |  |
| <a name="fld-g10ab.criterion"></a>`criterion` | `StatsSmooth.smooth_criterion` |  |

### <a name="val-nag_smooth_fit_spline"></a>`nag_smooth_fit_spline`

```sml
val nag_smooth_fit_spline : {
  limits : StatsLimits.t, x : RealVector.vector, y : RealVector.vector,
  weights : RealVector.vector option, criterion : StatsSmooth.smooth_criterion
} -> StatsSmooth.smooth_spline_fit
```

`nag_smooth_fit_spline args` fits a cubic smoothing spline ([`g10ab`](#val-g10ab)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_smooth_fit_spline.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-nag_smooth_fit_spline.x"></a>`x` | `RealVector.vector` |  |
| <a name="fld-nag_smooth_fit_spline.y"></a>`y` | `RealVector.vector` |  |
| <a name="fld-nag_smooth_fit_spline.weights"></a>`weights` | `RealVector.vector option` |  |
| <a name="fld-nag_smooth_fit_spline.criterion"></a>`criterion` | `StatsSmooth.smooth_criterion` |  |

### <a name="val-g10ac"></a>`g10ac`

```sml
val g10ac : StatsSmooth.smooth_spline_fit -> RealVector.vector -> RealVector.vector
```

`g10ac fit xNew` evaluates a fitted cubic smoothing spline ([`StatsSmooth.evalSmoothSpline`](../../../stats/sig/STATS_SMOOTH.md#val-evalsmoothspline)).

**Equivalents** NAG [`g10ac`](#val-g10ac) ([`nag_smooth_eval_spline`](#val-nag_smooth_eval_spline)).

### <a name="val-nag_smooth_eval_spline"></a>`nag_smooth_eval_spline`

```sml
val nag_smooth_eval_spline : StatsSmooth.smooth_spline_fit -> RealVector.vector -> RealVector.vector
```

`nag_smooth_eval_spline fit xNew` evaluates a cubic smoothing spline ([`g10ac`](#val-g10ac)).

### <a name="val-g10ad"></a>`g10ad`

```sml
val g10ad : StatsSmooth.smooth_spline_fit -> {xNew : RealVector.vector, order : int} -> RealVector.vector
```

`g10ad fit args` evaluates derivatives of a cubic smoothing spline ([`StatsSmooth.derivSmoothSpline`](../../../stats/sig/STATS_SMOOTH.md#val-derivsmoothspline)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g10ad.xnew"></a>`xNew` | `RealVector.vector` |  |
| <a name="fld-g10ad.order"></a>`order` | `int` |  |

### <a name="val-nag_smooth_deriv_spline"></a>`nag_smooth_deriv_spline`

```sml
val nag_smooth_deriv_spline : StatsSmooth.smooth_spline_fit -> {xNew : RealVector.vector, order : int} -> RealVector.vector
```

`nag_smooth_deriv_spline fit args` evaluates derivatives of a smoothing spline ([`g10ad`](#val-g10ad)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_smooth_deriv_spline.xnew"></a>`xNew` | `RealVector.vector` |  |
| <a name="fld-nag_smooth_deriv_spline.order"></a>`order` | `int` |  |

### <a name="val-g10ba"></a>`g10ba`

```sml
val g10ba : {
  kernel : Stats.kernel, bandwidth : Stats.bw_rule, gridSize : int, range : (real * real) option
} -> real vector -> {xs : real vector, densities : real vector, bw : real}
```

`g10ba cfg xs` computes 1D kernel density estimation ([`Stats.kde1d`](../../../stats-core/sig/STATS_DESC.md#val-kde1d)).

**Equivalents** NAG [`g10ba`](#val-g10ba) ([`nag_smooth_kde_1d`](#val-nag_smooth_kde_1d)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g10ba.kernel"></a>`kernel` | `Stats.kernel` |  |
| <a name="fld-g10ba.bandwidth"></a>`bandwidth` | `Stats.bw_rule` |  |
| <a name="fld-g10ba.gridsize"></a>`gridSize` | `int` |  |
| <a name="fld-g10ba.range"></a>`range` | `(real * real) option` |  |

### <a name="val-nag_smooth_kde_1d"></a>`nag_smooth_kde_1d`

```sml
val nag_smooth_kde_1d : {
  kernel : Stats.kernel, bandwidth : Stats.bw_rule, gridSize : int, range : (real * real) option
} -> real vector -> {xs : real vector, densities : real vector, bw : real}
```

`nag_smooth_kde_1d cfg xs` computes 1D kernel density estimation ([`g10ba`](#val-g10ba)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_smooth_kde_1d.kernel"></a>`kernel` | `Stats.kernel` |  |
| <a name="fld-nag_smooth_kde_1d.bandwidth"></a>`bandwidth` | `Stats.bw_rule` |  |
| <a name="fld-nag_smooth_kde_1d.gridsize"></a>`gridSize` | `int` |  |
| <a name="fld-nag_smooth_kde_1d.range"></a>`range` | `(real * real) option` |  |

### <a name="val-g10ca"></a>`g10ca`

```sml
val g10ca : StatsSmooth.median_rule -> RealVector.vector -> {smooth : RealVector.vector, rough : RealVector.vector}
```

`g10ca rule y` applies Tukey compound running-median smoothing ([`StatsSmooth.runningMedian`](../../../stats/sig/STATS_SMOOTH.md#val-runningmedian)).

**Equivalents** NAG [`g10ca`](#val-g10ca) ([`nag_smooth_data_running_median`](#val-nag_smooth_data_running_median)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g10ca.smooth"></a>`smooth` | `RealVector.vector` |  |
| <a name="fld-g10ca.rough"></a>`rough` | `RealVector.vector` |  |

### <a name="val-nag_smooth_data_running_median"></a>`nag_smooth_data_running_median`

```sml
val nag_smooth_data_running_median : StatsSmooth.median_rule -> RealVector.vector -> {smooth : RealVector.vector, rough : RealVector.vector}
```

`nag_smooth_data_running_median rule y` applies running-median smoothing ([`g10ca`](#val-g10ca)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_smooth_data_running_median.smooth"></a>`smooth` | `RealVector.vector` |  |
| <a name="fld-nag_smooth_data_running_median.rough"></a>`rough` | `RealVector.vector` |  |

### <a name="val-g10za"></a>`g10za`

```sml
val g10za : {
  x : RealVector.vector, y : RealVector.vector, weights : RealVector.vector option, increasing : bool
} -> {xSorted : RealVector.vector, yFitted : RealVector.vector, yFittedOriginalOrder : RealVector.vector, rss : real}
```

`g10za args` performs weighted PAVA isotonic regression ([`StatsSmooth.isotonic`](../../../stats/sig/STATS_SMOOTH.md#val-isotonic)).

**Equivalents** NAG [`g10za`](#val-g10za) ([`nag_smooth_isotonic`](#val-nag_smooth_isotonic)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-g10za.x"></a>`x` | `RealVector.vector` |  |
| <a name="fld-g10za.y"></a>`y` | `RealVector.vector` |  |
| <a name="fld-g10za.weights"></a>`weights` | `RealVector.vector option` |  |
| <a name="fld-g10za.increasing"></a>`increasing` | `bool` |  |

### <a name="val-nag_smooth_isotonic"></a>`nag_smooth_isotonic`

```sml
val nag_smooth_isotonic : {
  x : RealVector.vector, y : RealVector.vector, weights : RealVector.vector option, increasing : bool
} -> {xSorted : RealVector.vector, yFitted : RealVector.vector, yFittedOriginalOrder : RealVector.vector, rss : real}
```

`nag_smooth_isotonic args` performs weighted PAVA isotonic regression ([`g10za`](#val-g10za)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_smooth_isotonic.x"></a>`x` | `RealVector.vector` |  |
| <a name="fld-nag_smooth_isotonic.y"></a>`y` | `RealVector.vector` |  |
| <a name="fld-nag_smooth_isotonic.weights"></a>`weights` | `RealVector.vector option` |  |
| <a name="fld-nag_smooth_isotonic.increasing"></a>`increasing` | `bool` |  |

---

<sub>Generated by runedoc from lib/compat/nag/stats/nag\_g10\_sig.sml; do not edit.</sub>
