# signature STATS_PLOT

[Statistical diagnostic plots](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **STATS_PLOT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 24 of 24 entries documented |
| Tests | not listed |
| Source | [lib/stats/plot/stats\_plot\_sig.sml](../../../../lib/stats/plot/stats_plot_sig.sml) |

## Synopsis

```sml
signature STATS_PLOT
structure StatsPlot :> STATS_PLOT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`StatsPlot`](../str/StatsPlot.md) | Publication-ready statistical, survival, time-series, and ArviZ/bayesplot Bayesian diagnostic visualizations over `lib/stats`, `lib/plot`, and `lib/viz`. | [lib/stats/plot/stats\_plot.sml](../../../../lib/stats/plot/stats_plot.sml) |

Publication-ready statistical, survival, time-series, and ArviZ/bayesplot
Bayesian diagnostic visualizations over `lib/stats`, `lib/plot`, and
`lib/viz`.

## Contents

[Types &amp; Configuration](#types--configuration) &middot;
[Regression, Mixed-Effects &amp; Causal Plots](#regression-mixed-effects--causal-plots) &middot;
[Survival Analysis Plots](#survival-analysis-plots) &middot;
[Time Series &amp; Volatility Plots](#time-series--volatility-plots) &middot;
[Bayesian MCMC &amp; ArviZ/Bayesplot Diagnostics](#bayesian-mcmc--arvizbayesplot-diagnostics)

## Interface

<pre>
signature STATS_PLOT =
sig
  type <a href="#type-plot_opts">plot_opts</a> = {
    <a href="#fld-plot_opts.title">title</a> : string option,
    <a href="#fld-plot_opts.xlabel">xLabel</a> : string option,
    <a href="#fld-plot_opts.ylabel">yLabel</a> : string option,
    <a href="#fld-plot_opts.widthpt">widthPt</a> : real,
    <a href="#fld-plot_opts.heightpt">heightPt</a> : real,
    <a href="#fld-plot_opts.theme">theme</a> : StatsPlotTheme.t
  }
  val <a href="#val-defaultopts">defaultOpts</a> : plot_opts
  val <a href="#val-regressiondiagnostics4panel">regressionDiagnostics4Panel</a> : plot_opts -&gt; Regression.ols_fit -&gt; Plot.figure
  val <a href="#val-coefforestplot">coefForestPlot</a> : plot_opts -&gt; {
    <a href="#fld-coefforestplot.rows">rows</a> : Regression.coef_row vector,
    <a href="#fld-coefforestplot.dropintercept">dropIntercept</a> : bool,
    <a href="#fld-coefforestplot.nullvalue">nullValue</a> : real
  } -&gt; Plot.figure
  val <a href="#val-caterpillarplot">caterpillarPlot</a> : plot_opts -&gt; {
    <a href="#fld-caterpillarplot.block">block</a> : MixedEffects.random_effect_block,
    <a href="#fld-caterpillarplot.colidx">colIdx</a> : int,
    <a href="#fld-caterpillarplot.zcrit">zCrit</a> : real,
    <a href="#fld-caterpillarplot.maxdisplay">maxDisplay</a> : int option
  } -&gt; Plot.figure
  val <a href="#val-gamsmoothplot">gamSmoothPlot</a> : plot_opts -&gt; {
    <a href="#fld-gamsmoothplot.fit">fit</a> : Gam.gam_fit,
    <a href="#fld-gamsmoothplot.smoothidx">smoothIdx</a> : int,
    <a href="#fld-gamsmoothplot.xgrid">xGrid</a> : Tensor.f64,
    <a href="#fld-gamsmoothplot.xparametricnew">xParametricNew</a> : Tensor.f64 option,
    <a href="#fld-gamsmoothplot.othersmooths">otherSmooths</a> : Gam.predict_smooth list option,
    <a href="#fld-gamsmoothplot.rugx">rugX</a> : Tensor.f64 option,
    <a href="#fld-gamsmoothplot.zcrit">zCrit</a> : real
  } -&gt; Plot.figure
  val <a href="#val-eventstudyplot">eventStudyPlot</a> : plot_opts -&gt; Causal.event_study_result -&gt; Plot.figure
  val <a href="#val-rddplot">rddPlot</a> : plot_opts -&gt; {
    <a href="#fld-rddplot.y">y</a> : Tensor.f64,
    <a href="#fld-rddplot.running">running</a> : Tensor.f64,
    <a href="#fld-rddplot.cutoff">cutoff</a> : real,
    <a href="#fld-rddplot.result">result</a> : Causal.rdd_result,
    <a href="#fld-rddplot.nbins">nBins</a> : int
  } -&gt; Plot.figure
  val <a href="#val-kaplanmeierplot">kaplanMeierPlot</a> : plot_opts -&gt; {
    <a href="#fld-kaplanmeierplot.curves">curves</a> : (string * Survival.km_fit) list,
    <a href="#fld-kaplanmeierplot.showci">showCi</a> : bool,
    <a href="#fld-kaplanmeierplot.showcensorticks">showCensorTicks</a> : bool,
    <a href="#fld-kaplanmeierplot.pvalue">pValue</a> : real option,
    <a href="#fld-kaplanmeierplot.showrisktable">showRiskTable</a> : bool
  } -&gt; Plot.figure
  val <a href="#val-competingrisksplot">competingRisksPlot</a> : plot_opts -&gt; {
    <a href="#fld-competingrisksplot.fit">fit</a> : Survival.aalen_johansen_fit,
    <a href="#fld-competingrisksplot.causenames">causeNames</a> : string vector option,
    <a href="#fld-competingrisksplot.showci">showCi</a> : bool
  } -&gt; Plot.figure
  val <a href="#val-schoenfeldplot">schoenfeldPlot</a> : plot_opts -&gt; {
    <a href="#fld-schoenfeldplot.zph">zph</a> : Survival.cox_zph_result,
    <a href="#fld-schoenfeldplot.varidx">varIdx</a> : int,
    <a href="#fld-schoenfeldplot.showsmooth">showSmooth</a> : bool
  } -&gt; Plot.figure
  val <a href="#val-correlogramplot">correlogramPlot</a> : plot_opts -&gt; {
    <a href="#fld-correlogramplot.y">y</a> : Tensor.f64,
    <a href="#fld-correlogramplot.maxlag">maxLag</a> : int,
    <a href="#fld-correlogramplot.alpha">alpha</a> : real,
    <a href="#fld-correlogramplot.pacfmethod">pacfMethod</a> : string
  } -&gt; Plot.figure
  val <a href="#val-stlplot">stlPlot</a> : plot_opts -&gt; {
    <a href="#fld-stlplot.observed">observed</a> : Tensor.f64,
    <a href="#fld-stlplot.trend">trend</a> : Tensor.f64,
    <a href="#fld-stlplot.seasonal">seasonal</a> : Tensor.f64,
    <a href="#fld-stlplot.resid">resid</a> : Tensor.f64
  } -&gt; Plot.figure
  val <a href="#val-forecastfanplot">forecastFanPlot</a> : plot_opts -&gt; {
    <a href="#fld-forecastfanplot.history">history</a> : Tensor.f64,
    <a href="#fld-forecastfanplot.mean">mean</a> : Tensor.f64,
    <a href="#fld-forecastfanplot.se">se</a> : Tensor.f64
  } -&gt; Plot.figure
  val <a href="#val-irfgridplot">irfGridPlot</a> : plot_opts -&gt; {
    <a href="#fld-irfgridplot.irf">irf</a> : Tensor.f64,
    <a href="#fld-irfgridplot.cilo">ciLo</a> : Tensor.f64 option,
    <a href="#fld-irfgridplot.cihi">ciHi</a> : Tensor.f64 option,
    <a href="#fld-irfgridplot.varnames">varNames</a> : string vector option
  } -&gt; Plot.figure
  val <a href="#val-volatilityplot">volatilityPlot</a> : plot_opts -&gt; {
    <a href="#fld-volatilityplot.returns">returns</a> : Tensor.f64,
    <a href="#fld-volatilityplot.volatility">volatility</a> : Tensor.f64,
    <a href="#fld-volatilityplot.forecastvol">forecastVol</a> : Tensor.f64 option
  } -&gt; Plot.figure
  val <a href="#val-traceplot">tracePlot</a> : plot_opts -&gt; {
    <a href="#fld-traceplot.idata">idata</a> : Mcmc.inference_data,
    <a href="#fld-traceplot.params">params</a> : string list option,
    <a href="#fld-traceplot.maxparams">maxParams</a> : int
  } -&gt; Plot.figure
  val <a href="#val-rankhistplot">rankHistPlot</a> : plot_opts -&gt; {
    <a href="#fld-rankhistplot.idata">idata</a> : Mcmc.inference_data,
    <a href="#fld-rankhistplot.param">param</a> : string,
    <a href="#fld-rankhistplot.nbins">nBins</a> : int
  } -&gt; Plot.figure
  val <a href="#val-posteriorridgeplot">posteriorRidgePlot</a> : plot_opts -&gt; {
    <a href="#fld-posteriorridgeplot.idata">idata</a> : Mcmc.inference_data,
    <a href="#fld-posteriorridgeplot.params">params</a> : string list option,
    <a href="#fld-posteriorridgeplot.overlap">overlap</a> : real,
    <a href="#fld-posteriorridgeplot.maxparams">maxParams</a> : int
  } -&gt; Plot.figure
  val <a href="#val-posteriorforestplot">posteriorForestPlot</a> : plot_opts -&gt; {
    <a href="#fld-posteriorforestplot.summaries">summaries</a> : McmcDiag.param_summary vector,
    <a href="#fld-posteriorforestplot.maxdisplay">maxDisplay</a> : int option,
    <a href="#fld-posteriorforestplot.refvalue">refValue</a> : real option
  } -&gt; Plot.figure
  val <a href="#val-pairdivergenceplot">pairDivergencePlot</a> : plot_opts -&gt; {
    <a href="#fld-pairdivergenceplot.idata">idata</a> : Mcmc.inference_data,
    <a href="#fld-pairdivergenceplot.params">params</a> : string list option,
    <a href="#fld-pairdivergenceplot.maxparams">maxParams</a> : int
  } -&gt; Plot.figure
  val <a href="#val-energybfmiplot">energyBfmiPlot</a> : plot_opts -&gt; {
    <a href="#fld-energybfmiplot.idata">idata</a> : Mcmc.inference_data
  } -&gt; Plot.figure
  val <a href="#val-ppcoverlayplot">ppcOverlayPlot</a> : plot_opts -&gt; {
    <a href="#fld-ppcoverlayplot.yobs">yObs</a> : Tensor.f64,
    <a href="#fld-ppcoverlayplot.yrep">yRep</a> : Tensor.f64,
    <a href="#fld-ppcoverlayplot.maxdraws">maxDraws</a> : int
  } -&gt; Plot.figure
  val <a href="#val-paretokplot">paretoKPlot</a> : plot_opts -&gt; {
    <a href="#fld-paretokplot.loo">loo</a> : McmcDiag.loo_result
  } -&gt; Plot.figure
end
</pre>

## Types &amp; Configuration

### <a name="type-plot_opts"></a>`plot_opts`

```sml
type plot_opts = {
  title : string option,
  xLabel : string option,
  yLabel : string option,
  widthPt : real,
  heightPt : real,
  theme : StatsPlotTheme.t
}
```

Shared figure layout, label overrides, and theme options for all [`StatsPlot`](../str/StatsPlot.md) charts.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-plot_opts.title"></a>`title` | `string option` |  |
| <a name="fld-plot_opts.xlabel"></a>`xLabel` | `string option` |  |
| <a name="fld-plot_opts.ylabel"></a>`yLabel` | `string option` |  |
| <a name="fld-plot_opts.widthpt"></a>`widthPt` | `real` |  |
| <a name="fld-plot_opts.heightpt"></a>`heightPt` | `real` |  |
| <a name="fld-plot_opts.theme"></a>`theme` | `StatsPlotTheme.t` |  |

### <a name="val-defaultopts"></a>`defaultOpts`

```sml
val defaultOpts : plot_opts
```

Default [`plot_opts`](#type-plot_opts) (`432 x 288 pt`, [`StatsPlotTheme.publication`](../sig/STATS_PLOT_THEME.md#val-publication), automatic labels).

**Example** `Real.== (#widthPt defaultOpts, 432.0)`

## Regression, Mixed-Effects &amp; Causal Plots

### <a name="val-regressiondiagnostics4panel"></a>`regressionDiagnostics4Panel`

```sml
val regressionDiagnostics4Panel : plot_opts -> Regression.ols_fit -> Plot.figure
```

`regressionDiagnostics4Panel opts fit` plots a 2x2 OLS residual, Q-Q, scale-location, and Cook's distance figure.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid `opts`, insufficient degrees of freedom, or non-finite diagnostics.

### <a name="val-coefforestplot"></a>`coefForestPlot`

```sml
val coefForestPlot : plot_opts -> {
  rows : Regression.coef_row vector,
  dropIntercept : bool,
  nullValue : real
} -> Plot.figure
```

`coefForestPlot opts spec` plots a horizontal forest of regression estimates and CIs around `nullValue`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid `opts`, empty `rows`, or non-finite estimates or bounds.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-coefforestplot.rows"></a>`rows` | `Regression.coef_row vector` |  |
| <a name="fld-coefforestplot.dropintercept"></a>`dropIntercept` | `bool` |  |
| <a name="fld-coefforestplot.nullvalue"></a>`nullValue` | `real` |  |

### <a name="val-caterpillarplot"></a>`caterpillarPlot`

```sml
val caterpillarPlot : plot_opts -> {
  block : MixedEffects.random_effect_block,
  colIdx : int,
  zCrit : real,
  maxDisplay : int option
} -> Plot.figure
```

`caterpillarPlot opts spec` plots sorted random-effect BLUPs and posterior intervals for column `colIdx`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid `opts`, out-of-range `colIdx`, invalid `zCrit`/`maxDisplay`, or shape mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-caterpillarplot.block"></a>`block` | `MixedEffects.random_effect_block` |  |
| <a name="fld-caterpillarplot.colidx"></a>`colIdx` | `int` |  |
| <a name="fld-caterpillarplot.zcrit"></a>`zCrit` | `real` |  |
| <a name="fld-caterpillarplot.maxdisplay"></a>`maxDisplay` | `int option` |  |

### <a name="val-gamsmoothplot"></a>`gamSmoothPlot`

```sml
val gamSmoothPlot : plot_opts -> {
  fit : Gam.gam_fit,
  smoothIdx : int,
  xGrid : Tensor.f64,
  xParametricNew : Tensor.f64 option,
  otherSmooths : Gam.predict_smooth list option,
  rugX : Tensor.f64 option,
  zCrit : real
} -> Plot.figure
```

`gamSmoothPlot opts spec` plots a fitted GAM smooth term over `xGrid` with confidence band and optional rug.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid `opts`, invalid `smoothIdx`/`zCrit`, shape mismatch, or prediction error.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gamsmoothplot.fit"></a>`fit` | `Gam.gam_fit` |  |
| <a name="fld-gamsmoothplot.smoothidx"></a>`smoothIdx` | `int` |  |
| <a name="fld-gamsmoothplot.xgrid"></a>`xGrid` | `Tensor.f64` |  |
| <a name="fld-gamsmoothplot.xparametricnew"></a>`xParametricNew` | `Tensor.f64 option` |  |
| <a name="fld-gamsmoothplot.othersmooths"></a>`otherSmooths` | `Gam.predict_smooth list option` |  |
| <a name="fld-gamsmoothplot.rugx"></a>`rugX` | `Tensor.f64 option` |  |
| <a name="fld-gamsmoothplot.zcrit"></a>`zCrit` | `real` |  |

### <a name="val-eventstudyplot"></a>`eventStudyPlot`

```sml
val eventStudyPlot : plot_opts -> Causal.event_study_result -> Plot.figure
```

`eventStudyPlot opts res` plots dynamic event-study ATT estimates, CIs, and pre-trend p-value.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid `opts`, empty `res`, shape mismatch, or non-finite entries.

### <a name="val-rddplot"></a>`rddPlot`

```sml
val rddPlot : plot_opts -> {
  y : Tensor.f64,
  running : Tensor.f64,
  cutoff : real,
  result : Causal.rdd_result,
  nBins : int
} -> Plot.figure
```

`rddPlot opts spec` plots binned outcome means, local-linear fits, and cutoff jump for an RDD design.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid `opts`, empty/non-finite inputs, `nBins < 2`, or shape mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rddplot.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-rddplot.running"></a>`running` | `Tensor.f64` |  |
| <a name="fld-rddplot.cutoff"></a>`cutoff` | `real` |  |
| <a name="fld-rddplot.result"></a>`result` | `Causal.rdd_result` |  |
| <a name="fld-rddplot.nbins"></a>`nBins` | `int` |  |

## Survival Analysis Plots

### <a name="val-kaplanmeierplot"></a>`kaplanMeierPlot`

```sml
val kaplanMeierPlot : plot_opts -> {
  curves : (string * Survival.km_fit) list,
  showCi : bool,
  showCensorTicks : bool,
  pValue : real option,
  showRiskTable : bool
} -> Plot.figure
```

`kaplanMeierPlot opts spec` plots step Kaplan-Meier survival curves with optional CI bands, censor ticks, and risk table.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid `opts`, empty `curves`, invalid `pValue`, or non-finite fit tensors.

**Example** `let val t = Tensor.fromRealVector ([4], RealVector.fromList [1.0, 2.0, 3.0, 4.0]) val e = Tensor.fromList TensorDtype.i64 ([4], [1, 0, 1, 1]) val km = Survival.kaplanMeier {time = t, event = e, entry = NONE, weights = NONE, confLevel = 0.95} val sc = Plot.toDraw (FontBook.default ()) (kaplanMeierPlot defaultOpts {curves = [("Arm A", km)], showCi = true, showCensorTicks = true, pValue = NONE, showRiskTable = true}) in #widthPt sc > 0.0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-kaplanmeierplot.curves"></a>`curves` | `(string * Survival.km_fit) list` |  |
| <a name="fld-kaplanmeierplot.showci"></a>`showCi` | `bool` |  |
| <a name="fld-kaplanmeierplot.showcensorticks"></a>`showCensorTicks` | `bool` |  |
| <a name="fld-kaplanmeierplot.pvalue"></a>`pValue` | `real option` |  |
| <a name="fld-kaplanmeierplot.showrisktable"></a>`showRiskTable` | `bool` |  |

### <a name="val-competingrisksplot"></a>`competingRisksPlot`

```sml
val competingRisksPlot : plot_opts -> {
  fit : Survival.aalen_johansen_fit,
  causeNames : string vector option,
  showCi : bool
} -> Plot.figure
```

`competingRisksPlot opts spec` plots Aalen-Johansen cumulative incidence step curves across competing causes.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid `opts`, `causeNames` length mismatch, or non-finite fit tensors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-competingrisksplot.fit"></a>`fit` | `Survival.aalen_johansen_fit` |  |
| <a name="fld-competingrisksplot.causenames"></a>`causeNames` | `string vector option` |  |
| <a name="fld-competingrisksplot.showci"></a>`showCi` | `bool` |  |

### <a name="val-schoenfeldplot"></a>`schoenfeldPlot`

```sml
val schoenfeldPlot : plot_opts -> {
  zph : Survival.cox_zph_result,
  varIdx : int,
  showSmooth : bool
} -> Plot.figure
```

`schoenfeldPlot opts spec` plots scaled Schoenfeld residuals against transformed event time with trend smooth.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid `opts`, out-of-range `varIdx`, empty events, or non-finite residuals.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-schoenfeldplot.zph"></a>`zph` | `Survival.cox_zph_result` |  |
| <a name="fld-schoenfeldplot.varidx"></a>`varIdx` | `int` |  |
| <a name="fld-schoenfeldplot.showsmooth"></a>`showSmooth` | `bool` |  |

## Time Series &amp; Volatility Plots

### <a name="val-correlogramplot"></a>`correlogramPlot`

```sml
val correlogramPlot : plot_opts -> {
  y : Tensor.f64,
  maxLag : int,
  alpha : real,
  pacfMethod : string
} -> Plot.figure
```

`correlogramPlot opts spec` plots stacked ACF and PACF impulse stems with Bartlett and white-noise bands.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid `opts`, invalid `maxLag`/`alpha`/`pacfMethod`, or non-finite `y`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-correlogramplot.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-correlogramplot.maxlag"></a>`maxLag` | `int` |  |
| <a name="fld-correlogramplot.alpha"></a>`alpha` | `real` |  |
| <a name="fld-correlogramplot.pacfmethod"></a>`pacfMethod` | `string` |  |

### <a name="val-stlplot"></a>`stlPlot`

```sml
val stlPlot : plot_opts -> {
  observed : Tensor.f64,
  trend : Tensor.f64,
  seasonal : Tensor.f64,
  resid : Tensor.f64
} -> Plot.figure
```

`stlPlot opts spec` plots a 4-panel vertical stack of observed, trend, seasonal, and remainder components.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid `opts`, empty series, or mismatched component shapes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stlplot.observed"></a>`observed` | `Tensor.f64` |  |
| <a name="fld-stlplot.trend"></a>`trend` | `Tensor.f64` |  |
| <a name="fld-stlplot.seasonal"></a>`seasonal` | `Tensor.f64` |  |
| <a name="fld-stlplot.resid"></a>`resid` | `Tensor.f64` |  |

### <a name="val-forecastfanplot"></a>`forecastFanPlot`

```sml
val forecastFanPlot : plot_opts -> {
  history : Tensor.f64,
  mean : Tensor.f64,
  se : Tensor.f64
} -> Plot.figure
```

`forecastFanPlot opts spec` plots historical series followed by mean forecast and 80%/95% fan intervals.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid `opts`, empty/non-finite inputs, negative `se`, or shape mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-forecastfanplot.history"></a>`history` | `Tensor.f64` |  |
| <a name="fld-forecastfanplot.mean"></a>`mean` | `Tensor.f64` |  |
| <a name="fld-forecastfanplot.se"></a>`se` | `Tensor.f64` |  |

### <a name="val-irfgridplot"></a>`irfGridPlot`

```sml
val irfGridPlot : plot_opts -> {
  irf : Tensor.f64,
  ciLo : Tensor.f64 option,
  ciHi : Tensor.f64 option,
  varNames : string vector option
} -> Plot.figure
```

`irfGridPlot opts spec` plots a k-by-k grid of impulse response functions with optional confidence ribbons.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid `opts`, non-3-D `irf`, `varNames` mismatch, or non-finite entries.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-irfgridplot.irf"></a>`irf` | `Tensor.f64` |  |
| <a name="fld-irfgridplot.cilo"></a>`ciLo` | `Tensor.f64 option` |  |
| <a name="fld-irfgridplot.cihi"></a>`ciHi` | `Tensor.f64 option` |  |
| <a name="fld-irfgridplot.varnames"></a>`varNames` | `string vector option` |  |

### <a name="val-volatilityplot"></a>`volatilityPlot`

```sml
val volatilityPlot : plot_opts -> {
  returns : Tensor.f64,
  volatility : Tensor.f64,
  forecastVol : Tensor.f64 option
} -> Plot.figure
```

`volatilityPlot opts spec` plots returns with +/- 2\*sigma envelope above conditional volatility and optional forecast.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid `opts`, empty/non-finite inputs, negative volatility, or shape mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-volatilityplot.returns"></a>`returns` | `Tensor.f64` |  |
| <a name="fld-volatilityplot.volatility"></a>`volatility` | `Tensor.f64` |  |
| <a name="fld-volatilityplot.forecastvol"></a>`forecastVol` | `Tensor.f64 option` |  |

## Bayesian MCMC &amp; ArviZ/Bayesplot Diagnostics

### <a name="val-traceplot"></a>`tracePlot`

```sml
val tracePlot : plot_opts -> {
  idata : Mcmc.inference_data,
  params : string list option,
  maxParams : int
} -> Plot.figure
```

`tracePlot opts spec` plots multi-chain MCMC parameter trace lines with optional divergence tick marks.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid `opts`, empty/unknown `params`, invalid `maxParams`, or non-finite draws.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-traceplot.idata"></a>`idata` | `Mcmc.inference_data` |  |
| <a name="fld-traceplot.params"></a>`params` | `string list option` |  |
| <a name="fld-traceplot.maxparams"></a>`maxParams` | `int` |  |

### <a name="val-rankhistplot"></a>`rankHistPlot`

```sml
val rankHistPlot : plot_opts -> {
  idata : Mcmc.inference_data,
  param : string,
  nBins : int
} -> Plot.figure
```

`rankHistPlot opts spec` plots per-chain Vehtari rank histograms with uniform expectation band for `param`.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid `opts`, unknown `param`, `nBins < 2`, or non-finite draws.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rankhistplot.idata"></a>`idata` | `Mcmc.inference_data` |  |
| <a name="fld-rankhistplot.param"></a>`param` | `string` |  |
| <a name="fld-rankhistplot.nbins"></a>`nBins` | `int` |  |

### <a name="val-posteriorridgeplot"></a>`posteriorRidgePlot`

```sml
val posteriorRidgePlot : plot_opts -> {
  idata : Mcmc.inference_data,
  params : string list option,
  overlap : real,
  maxParams : int
} -> Plot.figure
```

`posteriorRidgePlot opts spec` plots overlapping posterior density ridges across selected parameters.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid `opts`, empty/unknown `params`, invalid `maxParams`, or non-finite draws.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-posteriorridgeplot.idata"></a>`idata` | `Mcmc.inference_data` |  |
| <a name="fld-posteriorridgeplot.params"></a>`params` | `string list option` |  |
| <a name="fld-posteriorridgeplot.overlap"></a>`overlap` | `real` |  |
| <a name="fld-posteriorridgeplot.maxparams"></a>`maxParams` | `int` |  |

### <a name="val-posteriorforestplot"></a>`posteriorForestPlot`

```sml
val posteriorForestPlot : plot_opts -> {
  summaries : McmcDiag.param_summary vector,
  maxDisplay : int option,
  refValue : real option
} -> Plot.figure
```

`posteriorForestPlot opts spec` plots posterior medians, means, 90% quantile intervals, and HDIs across parameters.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid `opts`, empty `summaries`, invalid `maxDisplay`, or non-finite values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-posteriorforestplot.summaries"></a>`summaries` | `McmcDiag.param_summary vector` |  |
| <a name="fld-posteriorforestplot.maxdisplay"></a>`maxDisplay` | `int option` |  |
| <a name="fld-posteriorforestplot.refvalue"></a>`refValue` | `real option` |  |

### <a name="val-pairdivergenceplot"></a>`pairDivergencePlot`

```sml
val pairDivergencePlot : plot_opts -> {
  idata : Mcmc.inference_data,
  params : string list option,
  maxParams : int
} -> Plot.figure
```

`pairDivergencePlot opts spec` plots a bivariate scatter/KDE matrix highlighting NUTS divergent transitions.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid `opts`, fewer than 2 selected parameters, or non-finite draws.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pairdivergenceplot.idata"></a>`idata` | `Mcmc.inference_data` |  |
| <a name="fld-pairdivergenceplot.params"></a>`params` | `string list option` |  |
| <a name="fld-pairdivergenceplot.maxparams"></a>`maxParams` | `int` |  |

### <a name="val-energybfmiplot"></a>`energyBfmiPlot`

```sml
val energyBfmiPlot : plot_opts -> {
  idata : Mcmc.inference_data
} -> Plot.figure
```

`energyBfmiPlot opts spec` plots overlaid marginal energy and energy transition densities with E-BFMI summary.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid `opts`, missing `sampleStats`, insufficient draws, or non-finite energy.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-energybfmiplot.idata"></a>`idata` | `Mcmc.inference_data` |  |

### <a name="val-ppcoverlayplot"></a>`ppcOverlayPlot`

```sml
val ppcOverlayPlot : plot_opts -> {
  yObs : Tensor.f64,
  yRep : Tensor.f64,
  maxDraws : int
} -> Plot.figure
```

`ppcOverlayPlot opts spec` plots posterior predictive `yRep` densities overlaid with the observed `yObs` density.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid `opts`, invalid `maxDraws`, shape mismatch, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ppcoverlayplot.yobs"></a>`yObs` | `Tensor.f64` |  |
| <a name="fld-ppcoverlayplot.yrep"></a>`yRep` | `Tensor.f64` |  |
| <a name="fld-ppcoverlayplot.maxdraws"></a>`maxDraws` | `int` |  |

### <a name="val-paretokplot"></a>`paretoKPlot`

```sml
val paretoKPlot : plot_opts -> {
  loo : McmcDiag.loo_result
} -> Plot.figure
```

`paretoKPlot opts spec` plots PSIS-LOO Pareto-k diagnostics with 0.5 and 0.7 reliability threshold lines.

**Raises** [`StatsError.Error`](../../stats-core/sig/STATS_ERROR.md#exn-error) on invalid `opts`, empty `paretoK`, or non-finite values.

**Example** `let val loo : McmcDiag.loo_result = {elpdLoo = ~10.0, se = 1.2, pLoo = 1.5, looIc = 20.0, paretoK = Tensor.fromRealVector ([4], RealVector.fromList [0.1, 0.3, 0.6, 0.8]), badKCount = 1, pointwiseElpd = Tensor.fromRealVector ([4], RealVector.fromList [~2.0, ~2.5, ~2.5, ~3.0])} val sc = Plot.toDraw (FontBook.default ()) (paretoKPlot defaultOpts {loo = loo}) in #widthPt sc > 0.0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-paretokplot.loo"></a>`loo` | `McmcDiag.loo_result` |  |

---

<sub>Generated by runedoc from lib/stats/plot/stats\_plot\_sig.sml; do not edit.</sub>
