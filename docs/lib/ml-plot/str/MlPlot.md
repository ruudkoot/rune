# structure MlPlot

[Machine learning diagnostic plots](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; [Structures](../structures.md) &rsaquo; **MlPlot**

|  |  |
| --- | --- |
| Signature | [`ML_PLOT`](../sig/ML_PLOT.md) |
| Status | required |
| Members | 20 |
| Tests | not listed |
| Source | [lib/ml/plot/ml\_plot.sml](../../../../lib/ml/plot/ml_plot.sml) |

## Synopsis

```sml
structure MlPlot :> ML_PLOT
```

Publication-ready machine learning diagnostic visualizations over `lib/ml`,
`lib/plot`, and `lib/viz`.

## Members

What each means is on [`ML_PLOT`](../sig/ML_PLOT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`color_by`](../sig/ML_PLOT.md#type-color_by) | `ColorNone` &#124; `ColorDiscrete` &#124; `ColorContinuous` |
| type | [`plot_opts`](../sig/ML_PLOT.md#type-plot_opts) | `{heightPt : real, theme : {bandAlpha : real, baselineColor : Color.t, confusionCmap : (real * Color.t) list, highlightColor : Color.t, palette : Color.t vector, plotTheme : {axisLabelSizePt : real, base : {background : Color.t, borderColor : Color.t, colormap : (real * Color.t) list, divergingColormap : (real * Color.t) list, foreground : Color.t, labelSizePt : real, mutedForeground : Color.t, name : string, palette : Color.t vector, smallSizePt : real, subtitleSizePt : real, surface : Color.t, titleSizePt : real, typeface : {mathFamily : string, prose : {families : string list, monospace : bool, slant : FontBook.slant, stretch : FontBook.stretch, weight : int}, scaleMathToExHeight : bool}}, gridColor : Color.t, heightPt : real, legendSizePt : real, lineWidthPt : real, minorGridColor : Color.t option, panelBackground : Color.t, showMajorGrid : bool, showMinorGrid : bool, showTopRightSpines : bool, tickLabelSizePt : real, widthPt : real}, shapDivergingCmap : (real * Color.t) list, shapNegColor : Color.t, shapPosColor : Color.t}, title : string option, widthPt : real, xLabel : string option, yLabel : string option}` |
| datatype | [`shap_summary_kind`](../sig/ML_PLOT.md#type-shap_summary_kind) | `ShapBar` &#124; `ShapBeeswarm` |
| val | [`biplot`](../sig/ML_PLOT.md#val-biplot) | `plot_opts -> {featureNames : string vector option, labels : Int64.int Tensor.t option, loadings : real Tensor.t, pcIndices : int * int, scaleArrows : real, scores : real Tensor.t} -> VizFigure.t` |
| val | [`calibrationPlot`](../sig/ML_PLOT.md#val-calibrationplot) | `plot_opts -> {label : string option, nBins : int, strategy : string, yProb : real Tensor.t, yTrue : Int64.int Tensor.t} -> VizFigure.t` |
| val | [`confusionMatrixPlot`](../sig/ML_PLOT.md#val-confusionmatrixplot) | `plot_opts -> {classNames : string vector option, labels : Int64.int Tensor.t option, normalize : bool, yPred : Int64.int Tensor.t, yTrue : Int64.int Tensor.t} -> VizFigure.t` |
| val | [`decisionBoundaryPlot`](../sig/ML_PLOT.md#val-decisionboundaryplot) | `plot_opts -> {padding : real, predictFn : real Tensor.t -> real Tensor.t, resolution : int, x : real Tensor.t, y : Int64.int Tensor.t} -> VizFigure.t` |
| val | [`defaultOpts`](../sig/ML_PLOT.md#val-defaultopts) | `plot_opts` |
| val | [`dendrogramPlot`](../sig/ML_PLOT.md#val-dendrogramplot) | `plot_opts -> {colorThreshold : real option, labels : string vector option, leafRotationDeg : real, linkage : real Tensor.t} -> VizFigure.t` |
| val | [`embeddingPlot`](../sig/ML_PLOT.md#val-embeddingplot) | `plot_opts -> {colorBy : color_by, dims : int * int, embedding : real Tensor.t} -> VizFigure.t` |
| val | [`featureImportancePlot`](../sig/ML_PLOT.md#val-featureimportanceplot) | `plot_opts -> {featureNames : string vector option, importances : real Tensor.t, maxDisplay : int option, std : real Tensor.t option} -> VizFigure.t` |
| val | [`learningCurvePlot`](../sig/ML_PLOT.md#val-learningcurveplot) | `plot_opts -> {testScores : real Tensor.t, trainScores : real Tensor.t, trainSizes : Int64.int Tensor.t} -> VizFigure.t` |
| val | [`pdpPlot1d`](../sig/ML_PLOT.md#val-pdpplot1d) | `plot_opts -> {average : real Tensor.t, grid : real Tensor.t, individual : real Tensor.t option, maxIceLines : int, targetIndex : int option} -> VizFigure.t` |
| val | [`pdpPlot2d`](../sig/ML_PLOT.md#val-pdpplot2d) | `plot_opts -> {average : real Tensor.t, gridX : real Tensor.t, gridY : real Tensor.t, levels : int, targetIndex : int option} -> VizFigure.t` |
| val | [`prCurvePlot`](../sig/ML_PLOT.md#val-prcurveplot) | `plot_opts -> {label : string option, yScore : real Tensor.t, yTrue : Int64.int Tensor.t} -> VizFigure.t` |
| val | [`rocCurvePlot`](../sig/ML_PLOT.md#val-roccurveplot) | `plot_opts -> {label : string option, yScore : real Tensor.t, yTrue : Int64.int Tensor.t} -> VizFigure.t` |
| val | [`screePlot`](../sig/ML_PLOT.md#val-screeplot) | `plot_opts -> {explainedVarianceRatio : real Tensor.t, showCumulative : bool} -> VizFigure.t` |
| val | [`shapSummaryPlot`](../sig/ML_PLOT.md#val-shapsummaryplot) | `plot_opts -> {featureNames : string vector option, features : real Tensor.t option, kind : shap_summary_kind, maxDisplay : int, shapValues : real Tensor.t} -> VizFigure.t` |
| val | [`shapWaterfallPlot`](../sig/ML_PLOT.md#val-shapwaterfallplot) | `plot_opts -> {baseValue : real, featureNames : string vector option, featureValues : real Tensor.t option, maxDisplay : int, shapValues : real Tensor.t} -> VizFigure.t` |
| val | [`validationCurvePlot`](../sig/ML_PLOT.md#val-validationcurveplot) | `plot_opts -> {logX : bool, paramValues : real Tensor.t, testScores : real Tensor.t, trainScores : real Tensor.t} -> VizFigure.t` |

---

<sub>Generated by runedoc from lib/ml/plot/ml\_plot.sml; do not edit.</sub>
