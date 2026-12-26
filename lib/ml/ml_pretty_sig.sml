(* Pretty-printing documents and tabular/tree summaries for machine learning
   metrics, cross-validation results, hyperparameter search leaderboards,
   fitted models, feature importances, and Shapley explanations.

   Area: Machine learning, NLP, and vision

   Equivalents: scikit-learn `classification_report` / `export_text`;
   Python `shap` text plots. *)
signature ML_PRETTY =
sig
  (* Formatting options controlling numeric precision, row/depth truncation, line width, and ASCII vs Unicode drawing. *)
  type print_options = {
    precision : int,
    maxRows : int,
    maxDepth : int,
    lineWidth : int,
    unicode : bool
  }

  (* Default print options (`precision = 4`, `maxRows = 20`, `maxDepth = 4`, `lineWidth = 80`, `unicode = false`). *)
  val defaultOptions : print_options

  (* `docConfusionMatrix opts {labels, matrix}` formats an aligned `[K, K]` confusion matrix table.

     Raises: `MlError.MlError` on non-1-D `labels`, non-square `matrix`, or dimension mismatch. *)
  val docConfusionMatrix : print_options -> {labels : Tensor.i64, matrix : Tensor.i64} -> unit Pretty.doc

  (* `docClassReport opts report` formats per-class precision, recall, F1, support, and macro/weighted averages. *)
  val docClassReport : print_options -> MlMetrics.class_report -> unit Pretty.doc

  (* `docCvScores opts {name, scores}` formats cross-validation fold scores with mean, standard deviation, and range.

     Raises: `MlError.MlError` on empty or non-1-D `scores`. *)
  val docCvScores : print_options -> {name : string, scores : Tensor.f64} -> unit Pretty.doc

  (* `docHpoResult opts res` formats the best hyperparameter configuration and ranked CV leaderboard table. *)
  val docHpoResult : print_options -> MlHpo.hpo_result -> unit Pretty.doc

  (* `docDtClassifier opts model` formats a CART classification tree summary and ASCII/Unicode diagram up to `maxDepth`. *)
  val docDtClassifier : print_options -> MlTree.dt_classifier -> unit Pretty.doc

  (* `docDtRegressor opts model` formats a CART regression tree summary and ASCII/Unicode diagram up to `maxDepth`. *)
  val docDtRegressor : print_options -> MlTree.dt_regressor -> unit Pretty.doc

  (* `docGbdtClassifier opts model` formats a gradient-boosted classifier summary, top gain importances, and root tree preview. *)
  val docGbdtClassifier : print_options -> MlGbdt.classifier_model -> unit Pretty.doc

  (* `docGbdtRegressor opts model` formats a gradient-boosted regressor summary, top gain importances, and root tree preview. *)
  val docGbdtRegressor : print_options -> MlGbdt.regressor_model -> unit Pretty.doc

  (* `docSvc opts model` formats an SVM classifier summary with kernel, support vector counts, and KKT violation. *)
  val docSvc : print_options -> MlSvm.svc_model -> unit Pretty.doc

  (* `docLogistic opts model` formats a logistic regression summary with classes, intercepts, and leading weights. *)
  val docLogistic : print_options -> MlLinear.logistic_model -> unit Pretty.doc

  (* `docKMeans opts model` formats a K-Means clustering summary with inertia, cluster sizes, and centroid preview. *)
  val docKMeans : print_options -> MlCluster.kmeans_model -> unit Pretty.doc

  (* `docPca opts model` formats a PCA model summary with singular values and cumulative explained variance ratios. *)
  val docPca : print_options -> MlDimReduce.pca_model -> unit Pretty.doc

  (* `docFeatureImportances opts {names, importances}` formats ranked feature importances with proportional bar charts.

     Raises: `MlError.MlError` on empty or non-1-D `importances` or `names` length mismatch. *)
  val docFeatureImportances : print_options
                              -> {names : string vector option, importances : Tensor.f64}
                              -> unit Pretty.doc

  (* `docShap opts {names, sampleIdx, explanation}` formats Shapley base value, prediction sum, and top feature contributions.

     Raises: `MlError.MlError` on out-of-range `sampleIdx`, invalid shapes, or `names` length mismatch. *)
  val docShap : print_options
                -> {names : string vector option, sampleIdx : int, explanation : MlExplain.shap_explanation}
                -> unit Pretty.doc

  (* `render width doc` renders `doc` to a string wrapped at `width` columns (minimum 20). *)
  val render : int -> unit Pretty.doc -> string
end
