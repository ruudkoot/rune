(* Publication-ready machine learning diagnostic visualizations over `lib/ml`,
   `lib/plot`, and `lib/viz`: ROC and precision-recall curves, confusion
   matrices, calibration diagrams, learning and validation curves, decision
   boundaries, dendrograms, PCA scree plots and biplots, embeddings, feature
   importances, 1-D/2-D PDP and ICE plots, and SHAP waterfall and summary plots.

   Area: Machine learning, NLP, and vision *)
signature ML_PLOT =
sig
  (* ---- Types & Configuration ---- *)

  (* Shared figure layout, label overrides, and theme options for all `MlPlot` charts. *)
  type plot_opts = {
    title : string option,
    xLabel : string option,
    yLabel : string option,
    widthPt : real,
    heightPt : real,
    theme : MlPlotTheme.t
  }

  (* Coloring mode for `embeddingPlot` 2-D scatter projections. *)
  datatype color_by =
      ColorNone                                                                              (* Single uniform palette color across all points. *)
    | ColorDiscrete of {labels : Tensor.i64, classNames : string vector option}              (* Discrete categorical coloring by integer label. *)
    | ColorContinuous of {values : Tensor.f64, label : string option, cmap : (real * Color.t) list option} (* Continuous colormap with colorbar. *)

  (* Summary aggregation mode for `shapSummaryPlot`. *)
  datatype shap_summary_kind =
      ShapBar      (* Horizontal bars showing mean absolute SHAP importance per feature. *)
    | ShapBeeswarm (* Per-sample SHAP dot distribution colored by normalized feature value. *)

  (* Default `plot_opts` (`432 x 288 pt`, `MlPlotTheme.publication`, automatic labels). *)
  val defaultOpts : plot_opts

  (* ---- Classification, Calibration & CV Diagnostic Plots ---- *)

  (* `rocCurvePlot opts spec` plots a binary ROC curve with chance diagonal and AUC legend entry.

     Raises: `MlError.MlError` on invalid dimensions, non-finite scores, or non-binary labels. *)
  val rocCurvePlot : plot_opts -> {
    yTrue : Tensor.i64,
    yScore : Tensor.f64,
    label : string option
  } -> Plot.figure

  (* `prCurvePlot opts spec` plots a binary precision-recall curve with positive-rate baseline and AP label.

     Raises: `MlError.MlError` on invalid dimensions, non-finite scores, or non-binary labels. *)
  val prCurvePlot : plot_opts -> {
    yTrue : Tensor.i64,
    yScore : Tensor.f64,
    label : string option
  } -> Plot.figure

  (* `confusionMatrixPlot opts spec` plots an annotated confusion matrix heatmap over `MlMetrics.confusionMatrix`.

     Raises: `MlError.MlError` on invalid labels, duplicate labels, or `classNames` length mismatch. *)
  val confusionMatrixPlot : plot_opts -> {
    yTrue : Tensor.i64,
    yPred : Tensor.i64,
    labels : Tensor.i64 option,
    classNames : string vector option,
    normalize : bool
  } -> Plot.figure

  (* `calibrationPlot opts spec` plots a reliability curve over diagonal calibration above a probability histogram.

     Raises: `MlError.MlError` on invalid `nBins`, unknown `strategy`, shape mismatch, or out-of-range probabilities. *)
  val calibrationPlot : plot_opts -> {
    yTrue : Tensor.i64,
    yProb : Tensor.f64,
    nBins : int,
    strategy : string,
    label : string option
  } -> Plot.figure

  (* `learningCurvePlot opts spec` plots training and CV score curves with mean +/- std uncertainty bands.

     Raises: `MlError.MlError` on shape mismatch, empty data, or non-finite values. *)
  val learningCurvePlot : plot_opts -> {
    trainSizes : Tensor.i64,
    trainScores : Tensor.f64,
    testScores : Tensor.f64
  } -> Plot.figure

  (* `validationCurvePlot opts spec` plots hyperparameter sweep train and CV curves with mean +/- std bands.

     Raises: `MlError.MlError` on shape mismatch, non-positive values under `logX`, or non-finite inputs. *)
  val validationCurvePlot : plot_opts -> {
    paramValues : Tensor.f64,
    trainScores : Tensor.f64,
    testScores : Tensor.f64,
    logX : bool
  } -> Plot.figure

  (* `decisionBoundaryPlot opts spec` plots filled 2-D `predictFn` decision contours with scattered sample points.

     Raises: `MlError.MlError` on non-2-D features with `nFeatures <> 2`, invalid `resolution`, or prediction errors. *)
  val decisionBoundaryPlot : plot_opts -> {
    x : Tensor.f64,
    y : Tensor.i64,
    predictFn : Tensor.f64 -> Tensor.f64,
    resolution : int,
    padding : real
  } -> Plot.figure

  (* ---- Clustering & Dimensionality Reduction Plots ---- *)

  (* `dendrogramPlot opts spec` renders a hierarchical dendrogram from a SciPy-format `[n - 1, 4]` linkage matrix.

     Raises: `MlError.MlError` on malformed linkage matrix, invalid cluster indices, or label length mismatch. *)
  val dendrogramPlot : plot_opts -> {
    linkage : Tensor.f64,
    labels : string vector option,
    colorThreshold : real option,
    leafRotationDeg : real
  } -> Plot.figure

  (* `screePlot opts spec` plots per-component explained variance ratio bars with an optional cumulative line.

     Raises: `MlError.MlError` on empty, non-1-D, negative, or non-finite explained variance ratios. *)
  val screePlot : plot_opts -> {
    explainedVarianceRatio : Tensor.f64,
    showCumulative : bool
  } -> Plot.figure

  (* `biplot opts spec` plots 2-D PCA sample scores overlaid with scaled feature loading vectors.

     Raises: `MlError.MlError` on shape mismatch, invalid `pcIndices`, non-positive `scaleArrows`, or non-finite input. *)
  val biplot : plot_opts -> {
    scores : Tensor.f64,
    loadings : Tensor.f64,
    featureNames : string vector option,
    labels : Tensor.i64 option,
    pcIndices : int * int,
    scaleArrows : real
  } -> Plot.figure

  (* `embeddingPlot opts spec` plots a 2-D manifold or latent embedding colored discretely or continuously.

     Raises: `MlError.MlError` on invalid embedding dimensions, bad `dims`, or color length mismatch. *)
  val embeddingPlot : plot_opts -> {
    embedding : Tensor.f64,
    colorBy : color_by,
    dims : int * int
  } -> Plot.figure

  (* ---- Feature Importance, PDP/ICE & SHAP Explainability Plots ---- *)

  (* `featureImportancePlot opts spec` plots sorted horizontal importance bars with optional error bars.

     Raises: `MlError.MlError` on shape mismatch, negative `std`, invalid `maxDisplay`, or non-finite input. *)
  val featureImportancePlot : plot_opts -> {
    importances : Tensor.f64,
    std : Tensor.f64 option,
    featureNames : string vector option,
    maxDisplay : int option
  } -> Plot.figure

  (* `pdpPlot1d opts spec` plots the 1-D partial dependence average line overlaid on optional ICE sample curves.

     Raises: `MlError.MlError` on shape mismatch, out-of-range `targetIndex`, or non-finite inputs. *)
  val pdpPlot1d : plot_opts -> {
    grid : Tensor.f64,
    average : Tensor.f64,
    individual : Tensor.f64 option,
    targetIndex : int option,
    maxIceLines : int
  } -> Plot.figure

  (* `pdpPlot2d opts spec` plots a 2-D partial dependence filled contour heatmap over `(gridX, gridY)`.

     Raises: `MlError.MlError` on shape mismatch, out-of-range `targetIndex`, `levels < 2`, or non-finite inputs. *)
  val pdpPlot2d : plot_opts -> {
    gridX : Tensor.f64,
    gridY : Tensor.f64,
    average : Tensor.f64,
    targetIndex : int option,
    levels : int
  } -> Plot.figure

  (* `shapWaterfallPlot opts spec` plots single-sample additive SHAP attributions from `baseValue` to `f(x)`.

     Raises: `MlError.MlError` on shape mismatch, invalid `maxDisplay`, or non-finite inputs. *)
  val shapWaterfallPlot : plot_opts -> {
    baseValue : real,
    shapValues : Tensor.f64,
    featureValues : Tensor.f64 option,
    featureNames : string vector option,
    maxDisplay : int
  } -> Plot.figure

  (* `shapSummaryPlot opts spec` plots global mean-|SHAP| bars or a colored beeswarm attribution summary.

     Raises: `MlError.MlError` on shape mismatch, invalid `maxDisplay`, or non-finite inputs. *)
  val shapSummaryPlot : plot_opts -> {
    shapValues : Tensor.f64,
    features : Tensor.f64 option,
    featureNames : string vector option,
    maxDisplay : int,
    kind : shap_summary_kind
  } -> Plot.figure
end
