# structure StatsPlot

[Statistical diagnostic plots](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **StatsPlot**

|  |  |
| --- | --- |
| Signature | [`STATS_PLOT`](../sig/STATS_PLOT.md) |
| Status | required |
| Members | 24 |
| Tests | not listed |
| Source | [lib/stats/plot/stats\_plot.sml](../../../../lib/stats/plot/stats_plot.sml) |

## Synopsis

```sml
structure StatsPlot :> STATS_PLOT
```

Publication-ready statistical, survival, time-series, and ArviZ/bayesplot
Bayesian diagnostic visualizations over `lib/stats`, `lib/plot`, and
`lib/viz`.

## Members

What each means is on [`STATS_PLOT`](../sig/STATS_PLOT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`plot_opts`](../sig/STATS_PLOT.md#type-plot_opts) | `{heightPt : real, theme : {baselineColor : Color.t, ciFillAlpha : real, divergenceColor : Color.t, divergingCmap : (real * Color.t) list, highlightColor : Color.t, palette : Color.t vector, plotTheme : {axisLabelSizePt : real, base : {background : Color.t, borderColor : Color.t, colormap : (real * Color.t) list, divergingColormap : (real * Color.t) list, foreground : Color.t, labelSizePt : real, mutedForeground : Color.t, name : string, palette : Color.t vector, smallSizePt : real, subtitleSizePt : real, surface : Color.t, titleSizePt : real, typeface : {mathFamily : string, prose : {families : string list, monospace : bool, slant : FontBook.slant, stretch : FontBook.stretch, weight : int}, scaleMathToExHeight : bool}}, gridColor : Color.t, heightPt : real, legendSizePt : real, lineWidthPt : real, minorGridColor : Color.t option, panelBackground : Color.t, showMajorGrid : bool, showMinorGrid : bool, showTopRightSpines : bool, tickLabelSizePt : real, widthPt : real}, sequentialCmap : (real * Color.t) list}, title : string option, widthPt : real, xLabel : string option, yLabel : string option}` |
| val | [`caterpillarPlot`](../sig/STATS_PLOT.md#val-caterpillarplot) | `plot_opts -> {block : {colNames : string vector, condVar : real Tensor.t, estimates : real Tensor.t, groupLabels : Int64.int Tensor.t, termName : string}, colIdx : int, maxDisplay : int option, zCrit : real} -> VizFigure.t` |
| val | [`coefForestPlot`](../sig/STATS_PLOT.md#val-coefforestplot) | `plot_opts -> {dropIntercept : bool, nullValue : real, rows : {aliased : bool, ciHi : real, ciLo : real, estimate : real, name : string, pValue : real, se : real, stat : real} vector} -> VizFigure.t` |
| val | [`competingRisksPlot`](../sig/STATS_PLOT.md#val-competingrisksplot) | `plot_opts -> {causeNames : string vector option, fit : {causes : Int64.int Tensor.t, ciHi : real Tensor.t, ciLo : real Tensor.t, cif : real Tensor.t, confLevel : real, nEvent : real Tensor.t, nRisk : real Tensor.t, nTotal : int, overallSurvival : real Tensor.t, se : real Tensor.t, times : real Tensor.t, variance : real Tensor.t}, showCi : bool} -> VizFigure.t` |
| val | [`correlogramPlot`](../sig/STATS_PLOT.md#val-correlogramplot) | `plot_opts -> {alpha : real, maxLag : int, pacfMethod : string, y : real Tensor.t} -> VizFigure.t` |
| val | [`defaultOpts`](../sig/STATS_PLOT.md#val-defaultopts) | `plot_opts` |
| val | [`energyBfmiPlot`](../sig/STATS_PLOT.md#val-energybfmiplot) | `plot_opts -> {idata : {logLikelihood : real Tensor.t option, nChains : int, nDraws : int, posterior : (string * real Tensor.t) list, posteriorPredictive : (string * real Tensor.t) list, sampleStats : {acceptStat : real Tensor.t, divergent : bool Tensor.t, energy : real Tensor.t, lp : real Tensor.t, stepSize : real Tensor.t, treeDepth : Int64.int Tensor.t} option}} -> VizFigure.t` |
| val | [`eventStudyPlot`](../sig/STATS_PLOT.md#val-eventstudyplot) | `plot_opts -> {ciHi : RealVector.vector, ciLo : RealVector.vector, estimates : RealVector.vector, n : int, pValues : RealVector.vector, periods : int vector, preTrendTest : {df : int, pValue : real, stat : real}, refPeriod : int, ses : RealVector.vector} -> VizFigure.t` |
| val | [`forecastFanPlot`](../sig/STATS_PLOT.md#val-forecastfanplot) | `plot_opts -> {history : real Tensor.t, mean : real Tensor.t, se : real Tensor.t} -> VizFigure.t` |
| val | [`gamSmoothPlot`](../sig/STATS_PLOT.md#val-gamsmoothplot) | `plot_opts -> {fit : Gam.gam_fit, otherSmooths : Gam.predict_smooth list option, rugX : real Tensor.t option, smoothIdx : int, xGrid : real Tensor.t, xParametricNew : real Tensor.t option, zCrit : real} -> VizFigure.t` |
| val | [`irfGridPlot`](../sig/STATS_PLOT.md#val-irfgridplot) | `plot_opts -> {ciHi : real Tensor.t option, ciLo : real Tensor.t option, irf : real Tensor.t, varNames : string vector option} -> VizFigure.t` |
| val | [`kaplanMeierPlot`](../sig/STATS_PLOT.md#val-kaplanmeierplot) | `plot_opts -> {curves : (string * {ciHi : real Tensor.t, ciLo : real Tensor.t, confLevel : real, median : real option, medianCi : real option * real option, nCensor : real Tensor.t, nEvent : real Tensor.t, nEvents : int, nRisk : real Tensor.t, nTotal : int, se : real Tensor.t, survival : real Tensor.t, times : real Tensor.t}) list, pValue : real option, showCensorTicks : bool, showCi : bool, showRiskTable : bool} -> VizFigure.t` |
| val | [`pairDivergencePlot`](../sig/STATS_PLOT.md#val-pairdivergenceplot) | `plot_opts -> {idata : {logLikelihood : real Tensor.t option, nChains : int, nDraws : int, posterior : (string * real Tensor.t) list, posteriorPredictive : (string * real Tensor.t) list, sampleStats : {acceptStat : real Tensor.t, divergent : bool Tensor.t, energy : real Tensor.t, lp : real Tensor.t, stepSize : real Tensor.t, treeDepth : Int64.int Tensor.t} option}, maxParams : int, params : string list option} -> VizFigure.t` |
| val | [`paretoKPlot`](../sig/STATS_PLOT.md#val-paretokplot) | `plot_opts -> {loo : {badKCount : int, elpdLoo : real, looIc : real, pLoo : real, paretoK : real Tensor.t, pointwiseElpd : real Tensor.t, se : real}} -> VizFigure.t` |
| val | [`posteriorForestPlot`](../sig/STATS_PLOT.md#val-posteriorforestplot) | `plot_opts -> {maxDisplay : int option, refValue : real option, summaries : {essBulk : real, essTail : real, hdiHi : real, hdiLo : real, mcseMean : real, mcseSd : real, mean : real, median : real, name : string, q05 : real, q95 : real, rHat : real, sd : real} vector} -> VizFigure.t` |
| val | [`posteriorRidgePlot`](../sig/STATS_PLOT.md#val-posteriorridgeplot) | `plot_opts -> {idata : {logLikelihood : real Tensor.t option, nChains : int, nDraws : int, posterior : (string * real Tensor.t) list, posteriorPredictive : (string * real Tensor.t) list, sampleStats : {acceptStat : real Tensor.t, divergent : bool Tensor.t, energy : real Tensor.t, lp : real Tensor.t, stepSize : real Tensor.t, treeDepth : Int64.int Tensor.t} option}, maxParams : int, overlap : real, params : string list option} -> VizFigure.t` |
| val | [`ppcOverlayPlot`](../sig/STATS_PLOT.md#val-ppcoverlayplot) | `plot_opts -> {maxDraws : int, yObs : real Tensor.t, yRep : real Tensor.t} -> VizFigure.t` |
| val | [`rankHistPlot`](../sig/STATS_PLOT.md#val-rankhistplot) | `plot_opts -> {idata : {logLikelihood : real Tensor.t option, nChains : int, nDraws : int, posterior : (string * real Tensor.t) list, posteriorPredictive : (string * real Tensor.t) list, sampleStats : {acceptStat : real Tensor.t, divergent : bool Tensor.t, energy : real Tensor.t, lp : real Tensor.t, stepSize : real Tensor.t, treeDepth : Int64.int Tensor.t} option}, nBins : int, param : string} -> VizFigure.t` |
| val | [`rddPlot`](../sig/STATS_PLOT.md#val-rddplot) | `plot_opts -> {cutoff : real, nBins : int, result : {bandwidth : real, bcEstimate : real, biasBandwidth : real, ciHi : real, ciLo : real, estimate : real, nEffLeft : int, nEffRight : int, nLeft : int, nRight : int, pValue : real, robustCiHi : real, robustCiLo : real, robustPValue : real, robustSe : real, robustStat : real, se : real, stat : real}, running : real Tensor.t, y : real Tensor.t} -> VizFigure.t` |
| val | [`regressionDiagnostics4Panel`](../sig/STATS_PLOT.md#val-regressiondiagnostics4panel) | `plot_opts -> Regression.ols_fit -> VizFigure.t` |
| val | [`schoenfeldPlot`](../sig/STATS_PLOT.md#val-schoenfeldplot) | `plot_opts -> {showSmooth : bool, varIdx : int, zph : {eventTimes : real Tensor.t, global : {chisq : real, df : int, name : string, pValue : real, rho : real}, rows : {chisq : real, df : int, name : string, pValue : real, rho : real} vector, scaledSchoenfeld : real Tensor.t, transformedTimes : real Tensor.t}} -> VizFigure.t` |
| val | [`stlPlot`](../sig/STATS_PLOT.md#val-stlplot) | `plot_opts -> {observed : real Tensor.t, resid : real Tensor.t, seasonal : real Tensor.t, trend : real Tensor.t} -> VizFigure.t` |
| val | [`tracePlot`](../sig/STATS_PLOT.md#val-traceplot) | `plot_opts -> {idata : {logLikelihood : real Tensor.t option, nChains : int, nDraws : int, posterior : (string * real Tensor.t) list, posteriorPredictive : (string * real Tensor.t) list, sampleStats : {acceptStat : real Tensor.t, divergent : bool Tensor.t, energy : real Tensor.t, lp : real Tensor.t, stepSize : real Tensor.t, treeDepth : Int64.int Tensor.t} option}, maxParams : int, params : string list option} -> VizFigure.t` |
| val | [`volatilityPlot`](../sig/STATS_PLOT.md#val-volatilityplot) | `plot_opts -> {forecastVol : real Tensor.t option, returns : real Tensor.t, volatility : real Tensor.t} -> VizFigure.t` |

---

<sub>Generated by runedoc from lib/stats/plot/stats\_plot.sml; do not edit.</sub>
