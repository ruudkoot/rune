(* Publication-ready statistical, survival, time-series, and ArviZ/bayesplot
   Bayesian diagnostic visualizations over `lib/stats`, `lib/plot`, and
   `lib/viz`.

   Area: Numerical computing and statistics *)
signature STATS_PLOT =
sig
  (* ---- Types & Configuration ---- *)

  (* Shared figure layout, label overrides, and theme options for all `StatsPlot` charts. *)
  type plot_opts = {
    title : string option,
    xLabel : string option,
    yLabel : string option,
    widthPt : real,
    heightPt : real,
    theme : StatsPlotTheme.t
  }

  (* Default `plot_opts` (`432 x 288 pt`, `StatsPlotTheme.publication`, automatic labels).

     Example: `Real.== (#widthPt defaultOpts, 432.0)` *)
  val defaultOpts : plot_opts

  (* ---- Regression, Mixed-Effects & Causal Plots ---- *)

  (* `regressionDiagnostics4Panel opts fit` plots a 2x2 OLS residual, Q-Q, scale-location, and Cook's distance figure.

     Raises: `StatsError.Error` on invalid `opts`, insufficient degrees of freedom, or non-finite diagnostics. *)
  val regressionDiagnostics4Panel : plot_opts -> Regression.ols_fit -> Plot.figure

  (* `coefForestPlot opts spec` plots a horizontal forest of regression estimates and CIs around `nullValue`.

     Raises: `StatsError.Error` on invalid `opts`, empty `rows`, or non-finite estimates or bounds. *)
  val coefForestPlot : plot_opts -> {
    rows : Regression.coef_row vector,
    dropIntercept : bool,
    nullValue : real
  } -> Plot.figure

  (* `caterpillarPlot opts spec` plots sorted random-effect BLUPs and posterior intervals for column `colIdx`.

     Raises: `StatsError.Error` on invalid `opts`, out-of-range `colIdx`, invalid `zCrit`/`maxDisplay`, or shape mismatch. *)
  val caterpillarPlot : plot_opts -> {
    block : MixedEffects.random_effect_block,
    colIdx : int,
    zCrit : real,
    maxDisplay : int option
  } -> Plot.figure

  (* `gamSmoothPlot opts spec` plots a fitted GAM smooth term over `xGrid` with confidence band and optional rug.

     Raises: `StatsError.Error` on invalid `opts`, invalid `smoothIdx`/`zCrit`, shape mismatch, or prediction error. *)
  val gamSmoothPlot : plot_opts -> {
    fit : Gam.gam_fit,
    smoothIdx : int,
    xGrid : Tensor.f64,
    xParametricNew : Tensor.f64 option,
    otherSmooths : Gam.predict_smooth list option,
    rugX : Tensor.f64 option,
    zCrit : real
  } -> Plot.figure

  (* `eventStudyPlot opts res` plots dynamic event-study ATT estimates, CIs, and pre-trend p-value.

     Raises: `StatsError.Error` on invalid `opts`, empty `res`, shape mismatch, or non-finite entries. *)
  val eventStudyPlot : plot_opts -> Causal.event_study_result -> Plot.figure

  (* `rddPlot opts spec` plots binned outcome means, local-linear fits, and cutoff jump for an RDD design.

     Raises: `StatsError.Error` on invalid `opts`, empty/non-finite inputs, `nBins < 2`, or shape mismatch. *)
  val rddPlot : plot_opts -> {
    y : Tensor.f64,
    running : Tensor.f64,
    cutoff : real,
    result : Causal.rdd_result,
    nBins : int
  } -> Plot.figure

  (* ---- Survival Analysis Plots ---- *)

  (* `kaplanMeierPlot opts spec` plots step Kaplan-Meier survival curves with optional CI bands, censor ticks, and risk table.

     Raises: `StatsError.Error` on invalid `opts`, empty `curves`, invalid `pValue`, or non-finite fit tensors.

     Example: `let val t = Tensor.fromRealVector ([4], RealVector.fromList [1.0, 2.0, 3.0, 4.0]) val e = Tensor.fromList TensorDtype.i64 ([4], [1, 0, 1, 1]) val km = Survival.kaplanMeier {time = t, event = e, entry = NONE, weights = NONE, confLevel = 0.95} val sc = Plot.toDraw (FontBook.default ()) (kaplanMeierPlot defaultOpts {curves = [("Arm A", km)], showCi = true, showCensorTicks = true, pValue = NONE, showRiskTable = true}) in #widthPt sc > 0.0 end` *)
  val kaplanMeierPlot : plot_opts -> {
    curves : (string * Survival.km_fit) list,
    showCi : bool,
    showCensorTicks : bool,
    pValue : real option,
    showRiskTable : bool
  } -> Plot.figure

  (* `competingRisksPlot opts spec` plots Aalen-Johansen cumulative incidence step curves across competing causes.

     Raises: `StatsError.Error` on invalid `opts`, `causeNames` length mismatch, or non-finite fit tensors. *)
  val competingRisksPlot : plot_opts -> {
    fit : Survival.aalen_johansen_fit,
    causeNames : string vector option,
    showCi : bool
  } -> Plot.figure

  (* `schoenfeldPlot opts spec` plots scaled Schoenfeld residuals against transformed event time with trend smooth.

     Raises: `StatsError.Error` on invalid `opts`, out-of-range `varIdx`, empty events, or non-finite residuals. *)
  val schoenfeldPlot : plot_opts -> {
    zph : Survival.cox_zph_result,
    varIdx : int,
    showSmooth : bool
  } -> Plot.figure

  (* ---- Time Series & Volatility Plots ---- *)

  (* `correlogramPlot opts spec` plots stacked ACF and PACF impulse stems with Bartlett and white-noise bands.

     Raises: `StatsError.Error` on invalid `opts`, invalid `maxLag`/`alpha`/`pacfMethod`, or non-finite `y`. *)
  val correlogramPlot : plot_opts -> {
    y : Tensor.f64,
    maxLag : int,
    alpha : real,
    pacfMethod : string
  } -> Plot.figure

  (* `stlPlot opts spec` plots a 4-panel vertical stack of observed, trend, seasonal, and remainder components.

     Raises: `StatsError.Error` on invalid `opts`, empty series, or mismatched component shapes. *)
  val stlPlot : plot_opts -> {
    observed : Tensor.f64,
    trend : Tensor.f64,
    seasonal : Tensor.f64,
    resid : Tensor.f64
  } -> Plot.figure

  (* `forecastFanPlot opts spec` plots historical series followed by mean forecast and 80%/95% fan intervals.

     Raises: `StatsError.Error` on invalid `opts`, empty/non-finite inputs, negative `se`, or shape mismatch. *)
  val forecastFanPlot : plot_opts -> {
    history : Tensor.f64,
    mean : Tensor.f64,
    se : Tensor.f64
  } -> Plot.figure

  (* `irfGridPlot opts spec` plots a k-by-k grid of impulse response functions with optional confidence ribbons.

     Raises: `StatsError.Error` on invalid `opts`, non-3-D `irf`, `varNames` mismatch, or non-finite entries. *)
  val irfGridPlot : plot_opts -> {
    irf : Tensor.f64,
    ciLo : Tensor.f64 option,
    ciHi : Tensor.f64 option,
    varNames : string vector option
  } -> Plot.figure

  (* `volatilityPlot opts spec` plots returns with +/- 2*sigma envelope above conditional volatility and optional forecast.

     Raises: `StatsError.Error` on invalid `opts`, empty/non-finite inputs, negative volatility, or shape mismatch. *)
  val volatilityPlot : plot_opts -> {
    returns : Tensor.f64,
    volatility : Tensor.f64,
    forecastVol : Tensor.f64 option
  } -> Plot.figure

  (* ---- Bayesian MCMC & ArviZ/Bayesplot Diagnostics ---- *)

  (* `tracePlot opts spec` plots multi-chain MCMC parameter trace lines with optional divergence tick marks.

     Raises: `StatsError.Error` on invalid `opts`, empty/unknown `params`, invalid `maxParams`, or non-finite draws. *)
  val tracePlot : plot_opts -> {
    idata : Mcmc.inference_data,
    params : string list option,
    maxParams : int
  } -> Plot.figure

  (* `rankHistPlot opts spec` plots per-chain Vehtari rank histograms with uniform expectation band for `param`.

     Raises: `StatsError.Error` on invalid `opts`, unknown `param`, `nBins < 2`, or non-finite draws. *)
  val rankHistPlot : plot_opts -> {
    idata : Mcmc.inference_data,
    param : string,
    nBins : int
  } -> Plot.figure

  (* `posteriorRidgePlot opts spec` plots overlapping posterior density ridges across selected parameters.

     Raises: `StatsError.Error` on invalid `opts`, empty/unknown `params`, invalid `maxParams`, or non-finite draws. *)
  val posteriorRidgePlot : plot_opts -> {
    idata : Mcmc.inference_data,
    params : string list option,
    overlap : real,
    maxParams : int
  } -> Plot.figure

  (* `posteriorForestPlot opts spec` plots posterior medians, means, 90% quantile intervals, and HDIs across parameters.

     Raises: `StatsError.Error` on invalid `opts`, empty `summaries`, invalid `maxDisplay`, or non-finite values. *)
  val posteriorForestPlot : plot_opts -> {
    summaries : McmcDiag.param_summary vector,
    maxDisplay : int option,
    refValue : real option
  } -> Plot.figure

  (* `pairDivergencePlot opts spec` plots a bivariate scatter/KDE matrix highlighting NUTS divergent transitions.

     Raises: `StatsError.Error` on invalid `opts`, fewer than 2 selected parameters, or non-finite draws. *)
  val pairDivergencePlot : plot_opts -> {
    idata : Mcmc.inference_data,
    params : string list option,
    maxParams : int
  } -> Plot.figure

  (* `energyBfmiPlot opts spec` plots overlaid marginal energy and energy transition densities with E-BFMI summary.

     Raises: `StatsError.Error` on invalid `opts`, missing `sampleStats`, insufficient draws, or non-finite energy. *)
  val energyBfmiPlot : plot_opts -> {
    idata : Mcmc.inference_data
  } -> Plot.figure

  (* `ppcOverlayPlot opts spec` plots posterior predictive `yRep` densities overlaid with the observed `yObs` density.

     Raises: `StatsError.Error` on invalid `opts`, invalid `maxDraws`, shape mismatch, or non-finite inputs. *)
  val ppcOverlayPlot : plot_opts -> {
    yObs : Tensor.f64,
    yRep : Tensor.f64,
    maxDraws : int
  } -> Plot.figure

  (* `paretoKPlot opts spec` plots PSIS-LOO Pareto-k diagnostics with 0.5 and 0.7 reliability threshold lines.

     Raises: `StatsError.Error` on invalid `opts`, empty `paretoK`, or non-finite values.

     Example: `let val loo : McmcDiag.loo_result = {elpdLoo = ~10.0, se = 1.2, pLoo = 1.5, looIc = 20.0, paretoK = Tensor.fromRealVector ([4], RealVector.fromList [0.1, 0.3, 0.6, 0.8]), badKCount = 1, pointwiseElpd = Tensor.fromRealVector ([4], RealVector.fromList [~2.0, ~2.5, ~2.5, ~3.0])} val sc = Plot.toDraw (FontBook.default ()) (paretoKPlot defaultOpts {loo = loo}) in #widthPt sc > 0.0 end` *)
  val paretoKPlot : plot_opts -> {
    loo : McmcDiag.loo_result
  } -> Plot.figure
end
