(* First-class open value-level estimator and transformer composition: pipelines,
   feature unions, column transformers, target transforms, multiclass/multioutput
   wrappers, voting, stacking, and bagging.

   Area: Machine learning, NLP, and vision *)
signature ML_PIPE =
sig
  (* Fitted data transformer producing feature matrices and optional inverses. *)
  type fitted_transformer = {
    name : string,
    transform : Tensor.f64 -> Tensor.f64,
    inverseTransform : (Tensor.f64 -> Tensor.f64) option
  }

  (* Unfitted data transformer specification. *)
  type transformer_spec = {
    name : string,
    fit : Tensor.f64 * Tensor.i64 option * Tensor.f64 option -> fitted_transformer
  }

  (* Fitted classifier exposing class labels, predictions, and optional scores. *)
  type fitted_classifier = {
    name : string,
    classes : Tensor.i64,
    predict : Tensor.f64 -> Tensor.i64,
    predictProba : (Tensor.f64 -> Tensor.f64) option,
    decisionFunction : (Tensor.f64 -> Tensor.f64) option
  }

  (* Unfitted classifier specification. *)
  type classifier_spec = {
    name : string,
    fit : Tensor.f64 * Tensor.i64 * Tensor.f64 option -> fitted_classifier
  }

  (* Fitted regressor predicting continuous 1-D targets. *)
  type fitted_regressor = {
    name : string,
    predict : Tensor.f64 -> Tensor.f64
  }

  (* Unfitted regressor specification. *)
  type regressor_spec = {
    name : string,
    fit : Tensor.f64 * Tensor.f64 * Tensor.f64 option -> fitted_regressor
  }

  (* Fitted clusterer exposing training cluster labels and optional out-of-sample predictor. *)
  type fitted_clusterer = {
    name : string,
    labels : Tensor.i64,
    predict : (Tensor.f64 -> Tensor.i64) option
  }

  (* Unfitted clusterer specification. *)
  type clusterer_spec = {
    name : string,
    fit : Tensor.f64 -> fitted_clusterer
  }

  (* Fitted anomaly detector scoring samples (`+1` inlier, `-1` outlier). *)
  type fitted_anomaly = {
    name : string,
    decisionFunction : Tensor.f64 -> Tensor.f64,
    predict : Tensor.f64 -> Tensor.i64
  }

  (* Unfitted anomaly detector specification. *)
  type anomaly_spec = {
    name : string,
    fit : Tensor.f64 -> fitted_anomaly
  }

  (* Voting aggregation mode for `votingClassifier`. *)
  datatype voting_mode =
      HardVote (* Weighted majority vote over predicted class labels. *)
    | SoftVote (* Weighted argmax over averaged predicted class probabilities. *)

  (* ---- Pipelines, Unions, Column & Target Transforms ---- *)

  (* `pipelineClassifier (stages, final)` chains transformers `stages` into classifier `final`.

     Raises: `MlError.MlError` if any stage or final estimator fails during fitting or prediction. *)
  val pipelineClassifier : transformer_spec list * classifier_spec -> classifier_spec

  (* `pipelineRegressor (stages, final)` chains transformers `stages` into regressor `final`.

     Raises: `MlError.MlError` if any stage or final estimator fails during fitting or prediction. *)
  val pipelineRegressor : transformer_spec list * regressor_spec -> regressor_spec

  (* `pipelineTransformer stages` chains transformers `stages` sequentially into one transformer.

     Raises: `MlError.MlError` if any stage fails during fitting or transformation. *)
  val pipelineTransformer : transformer_spec list -> transformer_spec

  (* `pipelineClusterer (stages, final)` chains transformers `stages` into clusterer `final`.

     Raises: `MlError.MlError` if any stage or clusterer fails during fitting or prediction. *)
  val pipelineClusterer : transformer_spec list * clusterer_spec -> clusterer_spec

  (* `featureUnion transformers` fits `transformers` independently and concatenates outputs horizontally.

     Raises: `MlError.MlError` if `transformers` is empty or outputs have mismatched row counts. *)
  val featureUnion : transformer_spec list -> transformer_spec

  (* `columnTransformer {transformers, remainder}` applies per-column-subset transformers (`remainder` is `"drop"` or `"passthrough"`).

     Raises: `MlError.MlError` on invalid `remainder`, out-of-range column indices, or empty output. *)
  val columnTransformer : {
    transformers : (string * int list * transformer_spec) list,
    remainder : string
  } -> transformer_spec

  (* `transformedTargetRegressor {regressor, func, inverseFunc}` fits `regressor` on `func y` and maps predictions via `inverseFunc`.

     Raises: `MlError.MlError` if transformed targets are invalid or fitting fails. *)
  val transformedTargetRegressor : {
    regressor : regressor_spec,
    func : Tensor.f64 -> Tensor.f64,
    inverseFunc : Tensor.f64 -> Tensor.f64
  } -> regressor_spec

  (* ---- Multi-Class, Multi-Output & Ensemble Meta-Estimators ---- *)

  (* `oneVsRestClassifier est` wraps binary classifier `est` for multiclass classification via one-vs-rest reduction.

     Raises: `MlError.MlError` on invalid labels or base estimator failure. *)
  val oneVsRestClassifier : classifier_spec -> classifier_spec

  (* `oneVsOneClassifier est` wraps binary classifier `est` for multiclass classification via all-pairs voting.

     Raises: `MlError.MlError` on invalid labels or base estimator failure. *)
  val oneVsOneClassifier : classifier_spec -> classifier_spec

  (* `outputCodeClassifier {estimator, codeSize, seed}` solves multiclass classification via error-correcting output codes.

     Raises: `MlError.MlError` on non-positive `codeSize`, fewer than 2 classes, or estimator failure. *)
  val outputCodeClassifier : {estimator : classifier_spec, codeSize : real, seed : Word64.word} -> classifier_spec

  (* `multiOutputRegressor est` fits one independent regressor `est` per target column of 2-D `y`.

     Raises: `MlError.MlError` on invalid 2-D targets or base estimator failure. *)
  val multiOutputRegressor : regressor_spec -> {fit : Tensor.f64 * Tensor.f64 -> {predict : Tensor.f64 -> Tensor.f64}}

  (* `multiOutputClassifier est` fits one independent classifier `est` per target column of 2-D `y`.

     Raises: `MlError.MlError` on invalid 2-D targets or base estimator failure. *)
  val multiOutputClassifier : classifier_spec -> {fit : Tensor.f64 * Tensor.i64 -> {predict : Tensor.f64 -> Tensor.i64}}

  (* `classifierChain {estimator, order, seed}` fits a sequential classifier chain augmenting features with prior targets.

     Raises: `MlError.MlError` on invalid 2-D targets, invalid `order`, or base estimator failure. *)
  val classifierChain : {estimator : classifier_spec, order : int list option, seed : Word64.word}
                        -> {fit : Tensor.f64 * Tensor.i64 -> {predict : Tensor.f64 -> Tensor.i64}}

  (* `votingClassifier {estimators, voting, weights}` combines `estimators` via `HardVote` or `SoftVote`.

     Raises: `MlError.MlError` on empty `estimators`, invalid `weights`, or missing `predictProba` in `SoftVote`. *)
  val votingClassifier : {estimators : classifier_spec list, voting : voting_mode, weights : real list option} -> classifier_spec

  (* `votingRegressor {estimators, weights}` combines `estimators` via weighted prediction averaging.

     Raises: `MlError.MlError` on empty `estimators` or invalid `weights`. *)
  val votingRegressor : {estimators : regressor_spec list, weights : real list option} -> regressor_spec

  (* `stackingClassifier {estimators, finalEstimator, cvFolds, passthrough, seed}` stacks out-of-fold base classifier outputs into `finalEstimator`.

     Raises: `MlError.MlError` on empty `estimators`, `cvFolds < 2`, or estimator failure. *)
  val stackingClassifier : {estimators : classifier_spec list, finalEstimator : classifier_spec, cvFolds : int, passthrough : bool, seed : Word64.word} -> classifier_spec

  (* `stackingRegressor {estimators, finalEstimator, cvFolds, passthrough, seed}` stacks out-of-fold base regressor predictions into `finalEstimator`.

     Raises: `MlError.MlError` on empty `estimators`, `cvFolds < 2`, or estimator failure. *)
  val stackingRegressor : {estimators : regressor_spec list, finalEstimator : regressor_spec, cvFolds : int, passthrough : bool, seed : Word64.word} -> regressor_spec

  (* `baggingClassifier {estimator, nEstimators, maxSamples, maxFeatures, bootstrap, seed}` builds a bootstrap-aggregated classifier ensemble.

     Raises: `MlError.MlError` on invalid `nEstimators`, `maxSamples`, or `maxFeatures`. *)
  val baggingClassifier : {estimator : classifier_spec, nEstimators : int, maxSamples : real, maxFeatures : real, bootstrap : bool, seed : Word64.word} -> classifier_spec

  (* `baggingRegressor {estimator, nEstimators, maxSamples, maxFeatures, bootstrap, seed}` builds a bootstrap-aggregated regressor ensemble.

     Raises: `MlError.MlError` on invalid `nEstimators`, `maxSamples`, or `maxFeatures`. *)
  val baggingRegressor : {estimator : regressor_spec, nEstimators : int, maxSamples : real, maxFeatures : real, bootstrap : bool, seed : Word64.word} -> regressor_spec
end
