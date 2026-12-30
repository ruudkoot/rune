# signature STATS_SMOOTH

[Statistical Modeling, Econometrics, Survival, Time Series &amp; Bayesian Inference](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **STATS_SMOOTH**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 9 of 9 entries documented |
| Tests | not listed |
| Source | [lib/stats/stats\_smooth\_sig.sml](../../../../lib/stats/stats_smooth_sig.sml) |

## Synopsis

```sml
signature STATS_SMOOTH
structure StatsSmooth :> STATS_SMOOTH
```

| Implementation |  | Source |
| --- | --- | --- |
| [`StatsSmooth`](../str/StatsSmooth.md) | Statistical smoothing (`G10`, docs/plans/math/nag/stats-g.md, P8.M4): Reinsch `O(n)` banded-Cholesky cubic smoothing splines with exact Takahashi effective-df &amp; GCV/LOOCV, Tukey compound running medians (`4253H`, `3RSSH`, twicing), and weighted PAVA isotonic regression. | [lib/stats/stats\_smooth.sml](../../../../lib/stats/stats_smooth.sml) |

Statistical smoothing (`G10`): Reinsch `O(n)` banded-Cholesky cubic smoothing
splines with exact Takahashi effective-df, GCV, and LOOCV selection; Tukey
compound running medians (`4253H`, `3RSSH`, twicing); and weighted
Pool-Adjacent-Violators Algorithm (`PAVA`) isotonic regression.

**Equivalents** NAG Mark 31.1 `G10` (`g10ab`, `g10ac`, `g10ca`, `g10za`);
R `stats::smooth.spline`, `stats::smooth`, `stats::runmed`, `stats::isoreg`;
Reinsch (1967); Hutchinson &amp; de Hoog (1985); Tukey (1977).

## Contents

[Reinsch O(n) Cubic Smoothing Spline (\`G10AB\`)](#reinsch-on-cubic-smoothing-spline-g10ab) &middot;
[Tukey Compound Running Medians (\`G10CA\`)](#tukey-compound-running-medians-g10ca) &middot;
[Weighted PAVA Isotonic Regression (\`G10ZA\`)](#weighted-pava-isotonic-regression-g10za)

## Interface

<pre>
signature STATS_SMOOTH =
sig
  datatype <a href="#type-smooth_criterion">smooth_criterion</a> =
      <a href="#con-smoothlambda">SmoothLambda</a> of real
    | <a href="#con-smoothdf">SmoothDf</a> of real
    | <a href="#con-smoothgcv">SmoothGcv</a>
    | <a href="#con-smoothcv">SmoothCv</a>
  type <a href="#type-smooth_spline_fit">smooth_spline_fit</a>
  datatype <a href="#type-median_rule">median_rule</a> =
      <a href="#con-med3">Med3</a>
    | <a href="#con-med3r">Med3R</a>
    | <a href="#con-med3rssh">Med3RSSH</a>
    | <a href="#con-med4253h">Med4253H</a>
    | <a href="#con-med4253htwice">Med4253HTwice</a>
    | <a href="#con-med3rsshtwice">Med3RSSHTwice</a>
    | <a href="#con-medspan">MedSpan</a> of int
  val <a href="#val-smoothspline">smoothSpline</a> : {
    <a href="#fld-smoothspline.limits">limits</a> : StatsLimits.t,
    <a href="#fld-smoothspline.x">x</a> : RealVector.vector,
    <a href="#fld-smoothspline.y">y</a> : RealVector.vector,
    <a href="#fld-smoothspline.weights">weights</a> : RealVector.vector option,
    <a href="#fld-smoothspline.criterion">criterion</a> : smooth_criterion
  } -&gt; smooth_spline_fit
  val <a href="#val-evalsmoothspline">evalSmoothSpline</a> : smooth_spline_fit -&gt; RealVector.vector -&gt; RealVector.vector
  val <a href="#val-derivsmoothspline">derivSmoothSpline</a> : smooth_spline_fit -&gt; {<a href="#fld-derivsmoothspline.xnew">xNew</a> : RealVector.vector, <a href="#fld-derivsmoothspline.order">order</a> : int} -&gt; RealVector.vector
  val <a href="#val-smoothsplinesummary">smoothSplineSummary</a> : smooth_spline_fit -&gt; {
    <a href="#fld-smoothsplinesummary.knots">knots</a> : RealVector.vector,
    <a href="#fld-smoothsplinesummary.fitted">fitted</a> : RealVector.vector,
    <a href="#fld-smoothsplinesummary.leverage">leverage</a> : RealVector.vector,
    <a href="#fld-smoothsplinesummary.df">df</a> : real,
    <a href="#fld-smoothsplinesummary.lambda">lambda</a> : real,
    <a href="#fld-smoothsplinesummary.gcv">gcv</a> : real,
    <a href="#fld-smoothsplinesummary.cv">cv</a> : real,
    <a href="#fld-smoothsplinesummary.rss">rss</a> : real
  }
  val <a href="#val-runningmedian">runningMedian</a> : median_rule -&gt; RealVector.vector -&gt; {
    <a href="#fld-runningmedian.smooth">smooth</a> : RealVector.vector,
    <a href="#fld-runningmedian.rough">rough</a> : RealVector.vector
  }
  val <a href="#val-isotonic">isotonic</a> : {
    <a href="#fld-isotonic.x">x</a> : RealVector.vector,
    <a href="#fld-isotonic.y">y</a> : RealVector.vector,
    <a href="#fld-isotonic.weights">weights</a> : RealVector.vector option,
    <a href="#fld-isotonic.increasing">increasing</a> : bool
  } -&gt; {
    xSorted : RealVector.vector,
    yFitted : RealVector.vector,
    yFittedOriginalOrder : RealVector.vector,
    rss : real
  }
end
</pre>

### <a name="type-smooth_criterion"></a>`smooth_criterion`

```sml
datatype smooth_criterion =
    SmoothLambda of real
  | SmoothDf of real
  | SmoothGcv
  | SmoothCv
```

Smoothing parameter selection strategy for [`smoothSpline`](#val-smoothspline).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-smoothlambda"></a>`SmoothLambda` | `real` | Explicit roughness penalty `lambda >= 0` in original `x` scale. |
| <a name="con-smoothdf"></a>`SmoothDf` | `real` | Target effective degrees of freedom `df in (2, m]`. |
| <a name="con-smoothgcv"></a>`SmoothGcv` |  | Automatic Generalized Cross-Validation (`GCV`) minimization. |
| <a name="con-smoothcv"></a>`SmoothCv` |  | Automatic ordinary Leave-One-Out Cross-Validation (`LOOCV`) minimization. |

### <a name="type-smooth_spline_fit"></a>`smooth_spline_fit`

```sml
type smooth_spline_fit
```

Fitted Reinsch natural cubic smoothing spline (immutable, zero mutable state).

### <a name="type-median_rule"></a>`median_rule`

```sml
datatype median_rule =
    Med3
  | Med3R
  | Med3RSSH
  | Med4253H
  | Med4253HTwice
  | Med3RSSHTwice
  | MedSpan of int
```

Compound running-median smoother specification (`g10ca`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-med3"></a>`Med3` |  | Single pass of running medians of span 3 with Tukey endpoint extrapolation. |
| <a name="con-med3r"></a>`Med3R` |  | Repeated span-3 running medians iterated to convergence (`3R`). |
| <a name="con-med3rssh"></a>`Med3RSSH` |  | Tukey `3R` followed by flat-pair splitting `S`, `S`, and Hanning `H`. |
| <a name="con-med4253h"></a>`Med4253H` |  | Velleman compound smoother: span 4, recentering span 2, span 5, span 3, and Hanning `H`. |
| <a name="con-med4253htwice"></a>`Med4253HTwice` |  | [`Med4253H`](#con-med4253h) with Tukey twicing (`smooth(y) + smooth(y - smooth(y))`). |
| <a name="con-med3rsshtwice"></a>`Med3RSSHTwice` |  | [`Med3RSSH`](#con-med3rssh) with Tukey twicing. |
| <a name="con-medspan"></a>`MedSpan` | `int` | Single running median of odd window length `k >= 3` with constant endpoints. |

## Reinsch O(n) Cubic Smoothing Spline (\`G10AB\`)

### <a name="val-smoothspline"></a>`smoothSpline`

```sml
val smoothSpline : {
  limits : StatsLimits.t,
  x : RealVector.vector,
  y : RealVector.vector,
  weights : RealVector.vector option,
  criterion : smooth_criterion
} -> smooth_spline_fit
```

`smoothSpline spec` fits a weighted natural cubic smoothing spline in `O(n)` via banded Cholesky and exact Takahashi banded-inverse effective-df.

Automatically sorts inputs and aggregates duplicate `x` values into weighted means matching R `stats::smooth.spline`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on fewer than 4 distinct `x` values, non-positive weights, invalid `criterion`, non-finite inputs, or limit violation.

**Equivalents** NAG `g10ab` (`nag_smooth_fit_spline`); R `stats::smooth.spline`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-smoothspline.limits"></a>`limits` | `StatsLimits.t` |  |
| <a name="fld-smoothspline.x"></a>`x` | `RealVector.vector` |  |
| <a name="fld-smoothspline.y"></a>`y` | `RealVector.vector` |  |
| <a name="fld-smoothspline.weights"></a>`weights` | `RealVector.vector option` |  |
| <a name="fld-smoothspline.criterion"></a>`criterion` | `smooth_criterion` |  |

### <a name="val-evalsmoothspline"></a>`evalSmoothSpline`

```sml
val evalSmoothSpline : smooth_spline_fit -> RealVector.vector -> RealVector.vector
```

`evalSmoothSpline fit xNew` evaluates fitted smoothing spline `fit` at query vector `xNew` with natural linear extrapolation outside the knot range.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on non-finite query points.

### <a name="val-derivsmoothspline"></a>`derivSmoothSpline`

```sml
val derivSmoothSpline : smooth_spline_fit -> {xNew : RealVector.vector, order : int} -> RealVector.vector
```

`derivSmoothSpline fit {xNew, order}` evaluates the `order`\-th derivative (`0`, `1`, `2`, or `3`) of `fit` across `xNew`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) if `order` is outside `{0, 1, 2, 3}` or `xNew` contains non-finite values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-derivsmoothspline.xnew"></a>`xNew` | `RealVector.vector` |  |
| <a name="fld-derivsmoothspline.order"></a>`order` | `int` |  |

### <a name="val-smoothsplinesummary"></a>`smoothSplineSummary`

```sml
val smoothSplineSummary : smooth_spline_fit -> {
  knots : RealVector.vector,
  fitted : RealVector.vector,
  leverage : RealVector.vector,
  df : real,
  lambda : real,
  gcv : real,
  cv : real,
  rss : real
}
```

`smoothSplineSummary fit` returns sorted unique knots, fitted values at knots, smoother hat leverages, effective df, penalty `lambda`, `gcv`, `cv`, and weighted `rss`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-smoothsplinesummary.knots"></a>`knots` | `RealVector.vector` |  |
| <a name="fld-smoothsplinesummary.fitted"></a>`fitted` | `RealVector.vector` |  |
| <a name="fld-smoothsplinesummary.leverage"></a>`leverage` | `RealVector.vector` |  |
| <a name="fld-smoothsplinesummary.df"></a>`df` | `real` |  |
| <a name="fld-smoothsplinesummary.lambda"></a>`lambda` | `real` |  |
| <a name="fld-smoothsplinesummary.gcv"></a>`gcv` | `real` |  |
| <a name="fld-smoothsplinesummary.cv"></a>`cv` | `real` |  |
| <a name="fld-smoothsplinesummary.rss"></a>`rss` | `real` |  |

## Tukey Compound Running Medians (\`G10CA\`)

### <a name="val-runningmedian"></a>`runningMedian`

```sml
val runningMedian : median_rule -> RealVector.vector -> {
  smooth : RealVector.vector,
  rough : RealVector.vector
}
```

`runningMedian rule y` smooths time series `y` using Tukey compound running median `rule` and returns smoothed values and rough residuals `y - smooth`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on empty/non-finite `y` or invalid odd window span in [`MedSpan`](#con-medspan).

**Equivalents** NAG `g10ca` (`nag_smooth_data_running_median`); R `stats::smooth`, `stats::runmed`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-runningmedian.smooth"></a>`smooth` | `RealVector.vector` |  |
| <a name="fld-runningmedian.rough"></a>`rough` | `RealVector.vector` |  |

## Weighted PAVA Isotonic Regression (\`G10ZA\`)

### <a name="val-isotonic"></a>`isotonic`

```sml
val isotonic : {
  x : RealVector.vector,
  y : RealVector.vector,
  weights : RealVector.vector option,
  increasing : bool
} -> {
  xSorted : RealVector.vector,
  yFitted : RealVector.vector,
  yFittedOriginalOrder : RealVector.vector,
  rss : real
}
```

`isotonic spec` computes exact weighted monotone (`increasing = true` non-decreasing, `false` non-increasing) regression via `O(n)` Pool-Adjacent-Violators.

Handles unsorted and tied `x` values by sorting and pooling identical abscissae before PAVA.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on empty/mismatched/non-finite inputs or non-positive weights.

**Equivalents** NAG `g10za`; R `stats::isoreg`; scikit-learn `IsotonicRegression`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-isotonic.x"></a>`x` | `RealVector.vector` |  |
| <a name="fld-isotonic.y"></a>`y` | `RealVector.vector` |  |
| <a name="fld-isotonic.weights"></a>`weights` | `RealVector.vector option` |  |
| <a name="fld-isotonic.increasing"></a>`increasing` | `bool` |  |

---

<sub>Generated by runedoc from lib/stats/stats\_smooth\_sig.sml; do not edit.</sub>
