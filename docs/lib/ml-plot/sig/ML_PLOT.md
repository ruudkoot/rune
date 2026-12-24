# signature ML_PLOT

[Machine learning diagnostic plots](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **ML_PLOT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 20 of 20 entries documented |
| Tests | not listed |
| Source | [lib/ml/plot/ml\_plot\_sig.sml](../../../../lib/ml/plot/ml_plot_sig.sml) |

## Synopsis

```sml
signature ML_PLOT
structure MlPlot :> ML_PLOT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MlPlot`](../str/MlPlot.md) | Publication-ready machine learning diagnostic visualizations over `lib/ml`, `lib/plot`, and `lib/viz`. | [lib/ml/plot/ml\_plot.sml](../../../../lib/ml/plot/ml_plot.sml) |

Publication-ready machine learning diagnostic visualizations over `lib/ml`,
`lib/plot`, and `lib/viz`: ROC and precision-recall curves, confusion
matrices, calibration diagrams, learning and validation curves, decision
boundaries, dendrograms, PCA scree plots and biplots, embeddings, feature
importances, 1-D/2-D PDP and ICE plots, and SHAP waterfall and summary plots.

## Contents

[Types &amp; Configuration](#types--configuration) &middot;
[Classification, Calibration &amp; CV Diagnostic Plots](#classification-calibration--cv-diagnostic-plots) &middot;
[Clustering &amp; Dimensionality Reduction Plots](#clustering--dimensionality-reduction-plots) &middot;
[Feature Importance, PDP/ICE &amp; SHAP Explainability Plots](#feature-importance-pdpice--shap-explainability-plots)

## Interface

<pre>
signature ML_PLOT =
sig
  type <a href="#type-plot_opts">plot_opts</a> = {
    <a href="#fld-plot_opts.title">title</a> : string option,
    <a href="#fld-plot_opts.xlabel">xLabel</a> : string option,
    <a href="#fld-plot_opts.ylabel">yLabel</a> : string option,
    <a href="#fld-plot_opts.widthpt">widthPt</a> : real,
    <a href="#fld-plot_opts.heightpt">heightPt</a> : real,
    <a href="#fld-plot_opts.theme">theme</a> : MlPlotTheme.t
  }
  datatype <a href="#type-color_by">color_by</a> =
      <a href="#con-colornone">ColorNone</a>
    | <a href="#con-colordiscrete">ColorDiscrete</a> of {<a href="#fld-colordiscrete.labels">labels</a> : Tensor.i64, <a href="#fld-colordiscrete.classnames">classNames</a> : string vector option}
    | <a href="#con-colorcontinuous">ColorContinuous</a> of {<a href="#fld-colorcontinuous.values">values</a> : Tensor.f64, <a href="#fld-colorcontinuous.label">label</a> : string option, <a href="#fld-colorcontinuous.cmap">cmap</a> : (real * Color.t) list option}
  datatype <a href="#type-shap_summary_kind">shap_summary_kind</a> =
      <a href="#con-shapbar">ShapBar</a>
    | <a href="#con-shapbeeswarm">ShapBeeswarm</a>
  val <a href="#val-defaultopts">defaultOpts</a> : plot_opts
  val <a href="#val-roccurveplot">rocCurvePlot</a> : plot_opts -&gt; {
    <a href="#fld-roccurveplot.ytrue">yTrue</a> : Tensor.i64,
    <a href="#fld-roccurveplot.yscore">yScore</a> : Tensor.f64,
    <a href="#fld-roccurveplot.label">label</a> : string option
  } -&gt; Plot.figure
  val <a href="#val-prcurveplot">prCurvePlot</a> : plot_opts -&gt; {
    <a href="#fld-prcurveplot.ytrue">yTrue</a> : Tensor.i64,
    <a href="#fld-prcurveplot.yscore">yScore</a> : Tensor.f64,
    <a href="#fld-prcurveplot.label">label</a> : string option
  } -&gt; Plot.figure
  val <a href="#val-confusionmatrixplot">confusionMatrixPlot</a> : plot_opts -&gt; {
    <a href="#fld-confusionmatrixplot.ytrue">yTrue</a> : Tensor.i64,
    <a href="#fld-confusionmatrixplot.ypred">yPred</a> : Tensor.i64,
    <a href="#fld-confusionmatrixplot.labels">labels</a> : Tensor.i64 option,
    <a href="#fld-confusionmatrixplot.classnames">classNames</a> : string vector option,
    <a href="#fld-confusionmatrixplot.normalize">normalize</a> : bool
  } -&gt; Plot.figure
  val <a href="#val-calibrationplot">calibrationPlot</a> : plot_opts -&gt; {
    <a href="#fld-calibrationplot.ytrue">yTrue</a> : Tensor.i64,
    <a href="#fld-calibrationplot.yprob">yProb</a> : Tensor.f64,
    <a href="#fld-calibrationplot.nbins">nBins</a> : int,
    <a href="#fld-calibrationplot.strategy">strategy</a> : string,
    <a href="#fld-calibrationplot.label">label</a> : string option
  } -&gt; Plot.figure
  val <a href="#val-learningcurveplot">learningCurvePlot</a> : plot_opts -&gt; {
    <a href="#fld-learningcurveplot.trainsizes">trainSizes</a> : Tensor.i64,
    <a href="#fld-learningcurveplot.trainscores">trainScores</a> : Tensor.f64,
    <a href="#fld-learningcurveplot.testscores">testScores</a> : Tensor.f64
  } -&gt; Plot.figure
  val <a href="#val-validationcurveplot">validationCurvePlot</a> : plot_opts -&gt; {
    <a href="#fld-validationcurveplot.paramvalues">paramValues</a> : Tensor.f64,
    <a href="#fld-validationcurveplot.trainscores">trainScores</a> : Tensor.f64,
    <a href="#fld-validationcurveplot.testscores">testScores</a> : Tensor.f64,
    <a href="#fld-validationcurveplot.logx">logX</a> : bool
  } -&gt; Plot.figure
  val <a href="#val-decisionboundaryplot">decisionBoundaryPlot</a> : plot_opts -&gt; {
    <a href="#fld-decisionboundaryplot.x">x</a> : Tensor.f64,
    <a href="#fld-decisionboundaryplot.y">y</a> : Tensor.i64,
    <a href="#fld-decisionboundaryplot.predictfn">predictFn</a> : Tensor.f64 -&gt; Tensor.f64,
    <a href="#fld-decisionboundaryplot.resolution">resolution</a> : int,
    <a href="#fld-decisionboundaryplot.padding">padding</a> : real
  } -&gt; Plot.figure
  val <a href="#val-dendrogramplot">dendrogramPlot</a> : plot_opts -&gt; {
    <a href="#fld-dendrogramplot.linkage">linkage</a> : Tensor.f64,
    <a href="#fld-dendrogramplot.labels">labels</a> : string vector option,
    <a href="#fld-dendrogramplot.colorthreshold">colorThreshold</a> : real option,
    <a href="#fld-dendrogramplot.leafrotationdeg">leafRotationDeg</a> : real
  } -&gt; Plot.figure
  val <a href="#val-screeplot">screePlot</a> : plot_opts -&gt; {
    <a href="#fld-screeplot.explainedvarianceratio">explainedVarianceRatio</a> : Tensor.f64,
    <a href="#fld-screeplot.showcumulative">showCumulative</a> : bool
  } -&gt; Plot.figure
  val <a href="#val-biplot">biplot</a> : plot_opts -&gt; {
    <a href="#fld-biplot.scores">scores</a> : Tensor.f64,
    <a href="#fld-biplot.loadings">loadings</a> : Tensor.f64,
    <a href="#fld-biplot.featurenames">featureNames</a> : string vector option,
    <a href="#fld-biplot.labels">labels</a> : Tensor.i64 option,
    <a href="#fld-biplot.pcindices">pcIndices</a> : int * int,
    <a href="#fld-biplot.scalearrows">scaleArrows</a> : real
  } -&gt; Plot.figure
  val <a href="#val-embeddingplot">embeddingPlot</a> : plot_opts -&gt; {
    <a href="#fld-embeddingplot.embedding">embedding</a> : Tensor.f64,
    <a href="#fld-embeddingplot.colorby">colorBy</a> : color_by,
    <a href="#fld-embeddingplot.dims">dims</a> : int * int
  } -&gt; Plot.figure
  val <a href="#val-featureimportanceplot">featureImportancePlot</a> : plot_opts -&gt; {
    <a href="#fld-featureimportanceplot.importances">importances</a> : Tensor.f64,
    <a href="#fld-featureimportanceplot.std">std</a> : Tensor.f64 option,
    <a href="#fld-featureimportanceplot.featurenames">featureNames</a> : string vector option,
    <a href="#fld-featureimportanceplot.maxdisplay">maxDisplay</a> : int option
  } -&gt; Plot.figure
  val <a href="#val-pdpplot1d">pdpPlot1d</a> : plot_opts -&gt; {
    <a href="#fld-pdpplot1d.grid">grid</a> : Tensor.f64,
    <a href="#fld-pdpplot1d.average">average</a> : Tensor.f64,
    <a href="#fld-pdpplot1d.individual">individual</a> : Tensor.f64 option,
    <a href="#fld-pdpplot1d.targetindex">targetIndex</a> : int option,
    <a href="#fld-pdpplot1d.maxicelines">maxIceLines</a> : int
  } -&gt; Plot.figure
  val <a href="#val-pdpplot2d">pdpPlot2d</a> : plot_opts -&gt; {
    <a href="#fld-pdpplot2d.gridx">gridX</a> : Tensor.f64,
    <a href="#fld-pdpplot2d.gridy">gridY</a> : Tensor.f64,
    <a href="#fld-pdpplot2d.average">average</a> : Tensor.f64,
    <a href="#fld-pdpplot2d.targetindex">targetIndex</a> : int option,
    <a href="#fld-pdpplot2d.levels">levels</a> : int
  } -&gt; Plot.figure
  val <a href="#val-shapwaterfallplot">shapWaterfallPlot</a> : plot_opts -&gt; {
    <a href="#fld-shapwaterfallplot.basevalue">baseValue</a> : real,
    <a href="#fld-shapwaterfallplot.shapvalues">shapValues</a> : Tensor.f64,
    <a href="#fld-shapwaterfallplot.featurevalues">featureValues</a> : Tensor.f64 option,
    <a href="#fld-shapwaterfallplot.featurenames">featureNames</a> : string vector option,
    <a href="#fld-shapwaterfallplot.maxdisplay">maxDisplay</a> : int
  } -&gt; Plot.figure
  val <a href="#val-shapsummaryplot">shapSummaryPlot</a> : plot_opts -&gt; {
    <a href="#fld-shapsummaryplot.shapvalues">shapValues</a> : Tensor.f64,
    <a href="#fld-shapsummaryplot.features">features</a> : Tensor.f64 option,
    <a href="#fld-shapsummaryplot.featurenames">featureNames</a> : string vector option,
    <a href="#fld-shapsummaryplot.maxdisplay">maxDisplay</a> : int,
    <a href="#fld-shapsummaryplot.kind">kind</a> : shap_summary_kind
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
  theme : MlPlotTheme.t
}
```

Shared figure layout, label overrides, and theme options for all [`MlPlot`](../str/MlPlot.md) charts.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-plot_opts.title"></a>`title` | `string option` |  |
| <a name="fld-plot_opts.xlabel"></a>`xLabel` | `string option` |  |
| <a name="fld-plot_opts.ylabel"></a>`yLabel` | `string option` |  |
| <a name="fld-plot_opts.widthpt"></a>`widthPt` | `real` |  |
| <a name="fld-plot_opts.heightpt"></a>`heightPt` | `real` |  |
| <a name="fld-plot_opts.theme"></a>`theme` | `MlPlotTheme.t` |  |

### <a name="type-color_by"></a>`color_by`

```sml
datatype color_by =
    ColorNone
  | ColorDiscrete of {labels : Tensor.i64, classNames : string vector option}
  | ColorContinuous of {values : Tensor.f64, label : string option, cmap : (real * Color.t) list option}
```

Coloring mode for [`embeddingPlot`](#val-embeddingplot) 2-D scatter projections.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-colornone"></a>`ColorNone` |  | Single uniform palette color across all points. |
| <a name="con-colordiscrete"></a>`ColorDiscrete` | `{labels : Tensor.i64, classNames : string vector option}` | Discrete categorical coloring by integer label. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-colordiscrete.labels"></a>`labels` | `Tensor.i64` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-colordiscrete.classnames"></a>`classNames` | `string vector option` |  |
| <a name="con-colorcontinuous"></a>`ColorContinuous` | `{values : Tensor.f64, label : string option, cmap : (real * Color.t) list option}` | Continuous colormap with colorbar. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-colorcontinuous.values"></a>`values` | `Tensor.f64` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-colorcontinuous.label"></a>`label` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-colorcontinuous.cmap"></a>`cmap` | `(real * Color.t) list option` |  |

### <a name="type-shap_summary_kind"></a>`shap_summary_kind`

```sml
datatype shap_summary_kind =
    ShapBar
  | ShapBeeswarm
```

Summary aggregation mode for [`shapSummaryPlot`](#val-shapsummaryplot).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-shapbar"></a>`ShapBar` |  | Horizontal bars showing mean absolute SHAP importance per feature. |
| <a name="con-shapbeeswarm"></a>`ShapBeeswarm` |  | Per-sample SHAP dot distribution colored by normalized feature value. |

### <a name="val-defaultopts"></a>`defaultOpts`

```sml
val defaultOpts : plot_opts
```

Default [`plot_opts`](#type-plot_opts) (`432 x 288 pt`, [`MlPlotTheme.publication`](../sig/ML_PLOT_THEME.md#val-publication), automatic labels).

## Classification, Calibration &amp; CV Diagnostic Plots

### <a name="val-roccurveplot"></a>`rocCurvePlot`

```sml
val rocCurvePlot : plot_opts -> {
  yTrue : Tensor.i64,
  yScore : Tensor.f64,
  label : string option
} -> Plot.figure
```

`rocCurvePlot opts spec` plots a binary ROC curve with chance diagonal and AUC legend entry.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) on invalid dimensions, non-finite scores, or non-binary labels.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-roccurveplot.ytrue"></a>`yTrue` | `Tensor.i64` |  |
| <a name="fld-roccurveplot.yscore"></a>`yScore` | `Tensor.f64` |  |
| <a name="fld-roccurveplot.label"></a>`label` | `string option` |  |

### <a name="val-prcurveplot"></a>`prCurvePlot`

```sml
val prCurvePlot : plot_opts -> {
  yTrue : Tensor.i64,
  yScore : Tensor.f64,
  label : string option
} -> Plot.figure
```

`prCurvePlot opts spec` plots a binary precision-recall curve with positive-rate baseline and AP label.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) on invalid dimensions, non-finite scores, or non-binary labels.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-prcurveplot.ytrue"></a>`yTrue` | `Tensor.i64` |  |
| <a name="fld-prcurveplot.yscore"></a>`yScore` | `Tensor.f64` |  |
| <a name="fld-prcurveplot.label"></a>`label` | `string option` |  |

### <a name="val-confusionmatrixplot"></a>`confusionMatrixPlot`

```sml
val confusionMatrixPlot : plot_opts -> {
  yTrue : Tensor.i64,
  yPred : Tensor.i64,
  labels : Tensor.i64 option,
  classNames : string vector option,
  normalize : bool
} -> Plot.figure
```

`confusionMatrixPlot opts spec` plots an annotated confusion matrix heatmap over [`MlMetrics.confusionMatrix`](../../ml/sig/ML_METRICS.md#val-confusionmatrix).

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) on invalid labels, duplicate labels, or `classNames` length mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-confusionmatrixplot.ytrue"></a>`yTrue` | `Tensor.i64` |  |
| <a name="fld-confusionmatrixplot.ypred"></a>`yPred` | `Tensor.i64` |  |
| <a name="fld-confusionmatrixplot.labels"></a>`labels` | `Tensor.i64 option` |  |
| <a name="fld-confusionmatrixplot.classnames"></a>`classNames` | `string vector option` |  |
| <a name="fld-confusionmatrixplot.normalize"></a>`normalize` | `bool` |  |

### <a name="val-calibrationplot"></a>`calibrationPlot`

```sml
val calibrationPlot : plot_opts -> {
  yTrue : Tensor.i64,
  yProb : Tensor.f64,
  nBins : int,
  strategy : string,
  label : string option
} -> Plot.figure
```

`calibrationPlot opts spec` plots a reliability curve over diagonal calibration above a probability histogram.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) on invalid `nBins`, unknown `strategy`, shape mismatch, or out-of-range probabilities.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-calibrationplot.ytrue"></a>`yTrue` | `Tensor.i64` |  |
| <a name="fld-calibrationplot.yprob"></a>`yProb` | `Tensor.f64` |  |
| <a name="fld-calibrationplot.nbins"></a>`nBins` | `int` |  |
| <a name="fld-calibrationplot.strategy"></a>`strategy` | `string` |  |
| <a name="fld-calibrationplot.label"></a>`label` | `string option` |  |

### <a name="val-learningcurveplot"></a>`learningCurvePlot`

```sml
val learningCurvePlot : plot_opts -> {
  trainSizes : Tensor.i64,
  trainScores : Tensor.f64,
  testScores : Tensor.f64
} -> Plot.figure
```

`learningCurvePlot opts spec` plots training and CV score curves with mean +/- std uncertainty bands.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) on shape mismatch, empty data, or non-finite values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-learningcurveplot.trainsizes"></a>`trainSizes` | `Tensor.i64` |  |
| <a name="fld-learningcurveplot.trainscores"></a>`trainScores` | `Tensor.f64` |  |
| <a name="fld-learningcurveplot.testscores"></a>`testScores` | `Tensor.f64` |  |

### <a name="val-validationcurveplot"></a>`validationCurvePlot`

```sml
val validationCurvePlot : plot_opts -> {
  paramValues : Tensor.f64,
  trainScores : Tensor.f64,
  testScores : Tensor.f64,
  logX : bool
} -> Plot.figure
```

`validationCurvePlot opts spec` plots hyperparameter sweep train and CV curves with mean +/- std bands.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) on shape mismatch, non-positive values under `logX`, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-validationcurveplot.paramvalues"></a>`paramValues` | `Tensor.f64` |  |
| <a name="fld-validationcurveplot.trainscores"></a>`trainScores` | `Tensor.f64` |  |
| <a name="fld-validationcurveplot.testscores"></a>`testScores` | `Tensor.f64` |  |
| <a name="fld-validationcurveplot.logx"></a>`logX` | `bool` |  |

### <a name="val-decisionboundaryplot"></a>`decisionBoundaryPlot`

```sml
val decisionBoundaryPlot : plot_opts -> {
  x : Tensor.f64,
  y : Tensor.i64,
  predictFn : Tensor.f64 -> Tensor.f64,
  resolution : int,
  padding : real
} -> Plot.figure
```

`decisionBoundaryPlot opts spec` plots filled 2-D `predictFn` decision contours with scattered sample points.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) on non-2-D features with `nFeatures <> 2`, invalid `resolution`, or prediction errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decisionboundaryplot.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-decisionboundaryplot.y"></a>`y` | `Tensor.i64` |  |
| <a name="fld-decisionboundaryplot.predictfn"></a>`predictFn` | `Tensor.f64 -> Tensor.f64` |  |
| <a name="fld-decisionboundaryplot.resolution"></a>`resolution` | `int` |  |
| <a name="fld-decisionboundaryplot.padding"></a>`padding` | `real` |  |

## Clustering &amp; Dimensionality Reduction Plots

### <a name="val-dendrogramplot"></a>`dendrogramPlot`

```sml
val dendrogramPlot : plot_opts -> {
  linkage : Tensor.f64,
  labels : string vector option,
  colorThreshold : real option,
  leafRotationDeg : real
} -> Plot.figure
```

`dendrogramPlot opts spec` renders a hierarchical dendrogram from a SciPy-format `[n - 1, 4]` linkage matrix.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) on malformed linkage matrix, invalid cluster indices, or label length mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dendrogramplot.linkage"></a>`linkage` | `Tensor.f64` |  |
| <a name="fld-dendrogramplot.labels"></a>`labels` | `string vector option` |  |
| <a name="fld-dendrogramplot.colorthreshold"></a>`colorThreshold` | `real option` |  |
| <a name="fld-dendrogramplot.leafrotationdeg"></a>`leafRotationDeg` | `real` |  |

### <a name="val-screeplot"></a>`screePlot`

```sml
val screePlot : plot_opts -> {
  explainedVarianceRatio : Tensor.f64,
  showCumulative : bool
} -> Plot.figure
```

`screePlot opts spec` plots per-component explained variance ratio bars with an optional cumulative line.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) on empty, non-1-D, negative, or non-finite explained variance ratios.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-screeplot.explainedvarianceratio"></a>`explainedVarianceRatio` | `Tensor.f64` |  |
| <a name="fld-screeplot.showcumulative"></a>`showCumulative` | `bool` |  |

### <a name="val-biplot"></a>`biplot`

```sml
val biplot : plot_opts -> {
  scores : Tensor.f64,
  loadings : Tensor.f64,
  featureNames : string vector option,
  labels : Tensor.i64 option,
  pcIndices : int * int,
  scaleArrows : real
} -> Plot.figure
```

`biplot opts spec` plots 2-D PCA sample scores overlaid with scaled feature loading vectors.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) on shape mismatch, invalid `pcIndices`, non-positive `scaleArrows`, or non-finite input.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-biplot.scores"></a>`scores` | `Tensor.f64` |  |
| <a name="fld-biplot.loadings"></a>`loadings` | `Tensor.f64` |  |
| <a name="fld-biplot.featurenames"></a>`featureNames` | `string vector option` |  |
| <a name="fld-biplot.labels"></a>`labels` | `Tensor.i64 option` |  |
| <a name="fld-biplot.pcindices"></a>`pcIndices` | `int * int` |  |
| <a name="fld-biplot.scalearrows"></a>`scaleArrows` | `real` |  |

### <a name="val-embeddingplot"></a>`embeddingPlot`

```sml
val embeddingPlot : plot_opts -> {
  embedding : Tensor.f64,
  colorBy : color_by,
  dims : int * int
} -> Plot.figure
```

`embeddingPlot opts spec` plots a 2-D manifold or latent embedding colored discretely or continuously.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) on invalid embedding dimensions, bad `dims`, or color length mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-embeddingplot.embedding"></a>`embedding` | `Tensor.f64` |  |
| <a name="fld-embeddingplot.colorby"></a>`colorBy` | `color_by` |  |
| <a name="fld-embeddingplot.dims"></a>`dims` | `int * int` |  |

## Feature Importance, PDP/ICE &amp; SHAP Explainability Plots

### <a name="val-featureimportanceplot"></a>`featureImportancePlot`

```sml
val featureImportancePlot : plot_opts -> {
  importances : Tensor.f64,
  std : Tensor.f64 option,
  featureNames : string vector option,
  maxDisplay : int option
} -> Plot.figure
```

`featureImportancePlot opts spec` plots sorted horizontal importance bars with optional error bars.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) on shape mismatch, negative `std`, invalid `maxDisplay`, or non-finite input.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-featureimportanceplot.importances"></a>`importances` | `Tensor.f64` |  |
| <a name="fld-featureimportanceplot.std"></a>`std` | `Tensor.f64 option` |  |
| <a name="fld-featureimportanceplot.featurenames"></a>`featureNames` | `string vector option` |  |
| <a name="fld-featureimportanceplot.maxdisplay"></a>`maxDisplay` | `int option` |  |

### <a name="val-pdpplot1d"></a>`pdpPlot1d`

```sml
val pdpPlot1d : plot_opts -> {
  grid : Tensor.f64,
  average : Tensor.f64,
  individual : Tensor.f64 option,
  targetIndex : int option,
  maxIceLines : int
} -> Plot.figure
```

`pdpPlot1d opts spec` plots the 1-D partial dependence average line overlaid on optional ICE sample curves.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) on shape mismatch, out-of-range `targetIndex`, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pdpplot1d.grid"></a>`grid` | `Tensor.f64` |  |
| <a name="fld-pdpplot1d.average"></a>`average` | `Tensor.f64` |  |
| <a name="fld-pdpplot1d.individual"></a>`individual` | `Tensor.f64 option` |  |
| <a name="fld-pdpplot1d.targetindex"></a>`targetIndex` | `int option` |  |
| <a name="fld-pdpplot1d.maxicelines"></a>`maxIceLines` | `int` |  |

### <a name="val-pdpplot2d"></a>`pdpPlot2d`

```sml
val pdpPlot2d : plot_opts -> {
  gridX : Tensor.f64,
  gridY : Tensor.f64,
  average : Tensor.f64,
  targetIndex : int option,
  levels : int
} -> Plot.figure
```

`pdpPlot2d opts spec` plots a 2-D partial dependence filled contour heatmap over `(gridX, gridY)`.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) on shape mismatch, out-of-range `targetIndex`, `levels < 2`, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pdpplot2d.gridx"></a>`gridX` | `Tensor.f64` |  |
| <a name="fld-pdpplot2d.gridy"></a>`gridY` | `Tensor.f64` |  |
| <a name="fld-pdpplot2d.average"></a>`average` | `Tensor.f64` |  |
| <a name="fld-pdpplot2d.targetindex"></a>`targetIndex` | `int option` |  |
| <a name="fld-pdpplot2d.levels"></a>`levels` | `int` |  |

### <a name="val-shapwaterfallplot"></a>`shapWaterfallPlot`

```sml
val shapWaterfallPlot : plot_opts -> {
  baseValue : real,
  shapValues : Tensor.f64,
  featureValues : Tensor.f64 option,
  featureNames : string vector option,
  maxDisplay : int
} -> Plot.figure
```

`shapWaterfallPlot opts spec` plots single-sample additive SHAP attributions from `baseValue` to `f(x)`.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) on shape mismatch, invalid `maxDisplay`, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-shapwaterfallplot.basevalue"></a>`baseValue` | `real` |  |
| <a name="fld-shapwaterfallplot.shapvalues"></a>`shapValues` | `Tensor.f64` |  |
| <a name="fld-shapwaterfallplot.featurevalues"></a>`featureValues` | `Tensor.f64 option` |  |
| <a name="fld-shapwaterfallplot.featurenames"></a>`featureNames` | `string vector option` |  |
| <a name="fld-shapwaterfallplot.maxdisplay"></a>`maxDisplay` | `int` |  |

### <a name="val-shapsummaryplot"></a>`shapSummaryPlot`

```sml
val shapSummaryPlot : plot_opts -> {
  shapValues : Tensor.f64,
  features : Tensor.f64 option,
  featureNames : string vector option,
  maxDisplay : int,
  kind : shap_summary_kind
} -> Plot.figure
```

`shapSummaryPlot opts spec` plots global mean-\|SHAP\| bars or a colored beeswarm attribution summary.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) on shape mismatch, invalid `maxDisplay`, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-shapsummaryplot.shapvalues"></a>`shapValues` | `Tensor.f64` |  |
| <a name="fld-shapsummaryplot.features"></a>`features` | `Tensor.f64 option` |  |
| <a name="fld-shapsummaryplot.featurenames"></a>`featureNames` | `string vector option` |  |
| <a name="fld-shapsummaryplot.maxdisplay"></a>`maxDisplay` | `int` |  |
| <a name="fld-shapsummaryplot.kind"></a>`kind` | `shap_summary_kind` |  |

---

<sub>Generated by runedoc from lib/ml/plot/ml\_plot\_sig.sml; do not edit.</sub>
