(* Histogram and exact gradient-boosted decision trees (`HistGbdtClassifier`,
   `HistGbdtRegressor`, `HistGbdtRanker`) with 2nd-order Newton leaf weights,
   depth-wise and leaf-wise growth, native `NaN` and categorical splits,
   monotonic and interaction constraints, and LambdaMART ranking.

   External equivalents: `XGBoost`, `LightGBM`, scikit-learn
   `HistGradientBoostingClassifier` / `HistGradientBoostingRegressor`.

   Area: Machine learning, NLP, and vision *)
signature ML_GBDT =
sig
  (* Split-finding strategy for continuous numerical features. *)
  datatype split_method =
      Hist of {maxBins : int} (* Quantile-sketch histogram binning up to `maxBins <= 256` (bin 255 reserved for `NaN`). *)
    | Exact                   (* Exact greedy split search over sorted feature values. *)

  (* Tree expansion policy controlling node split order and capacity. *)
  datatype growth_policy =
      DepthWise                   (* Level-by-level breadth-first expansion up to `maxDepth` (XGBoost style). *)
    | LeafWise of {maxLeaves : int} (* Best-first max-gain expansion up to `maxLeaves` leaves (LightGBM style). *)

  (* Objective loss function optimized during gradient boosting. *)
  datatype loss_fn =
      SquaredError     (* L2 squared error regression loss `0.5 * (y - yhat)^2`. *)
    | AbsoluteError    (* L1 absolute error regression loss `|y - yhat|`. *)
    | Huber of real    (* Smooth Huber regression loss with transition threshold `delta > 0`. *)
    | Quantile of real (* Pinball quantile regression loss for quantile `alpha in [0, 1]`. *)
    | Poisson          (* Poisson log-link deviance regression loss for non-negative targets. *)
    | LogLoss          (* Binary logistic cross-entropy loss. *)
    | MultiSoftmax     (* Multiclass softmax cross-entropy loss. *)
    | LambdaRank       (* Pairwise LambdaMART NDCG ranking objective over query groups. *)

  (* Single node inside a GBDT decision tree (`feature = ~1` marks a leaf). *)
  type tree_node = {
    feature : int,
    threshold : real,
    catLeft : int list option,
    defaultLeft : bool,
    leftChild : int,
    rightChild : int,
    gain : real,
    cover : real,
    value : real
  }

  (* Flat node-vector representation of one GBDT decision tree. *)
  type gbdt_tree = {nodes : tree_node vector}

  (* Hyperparameters controlling GBDT boosting, regularization, subsampling, constraints, and early stopping. *)
  type config = {
    nEstimators : int,
    learningRate : real,
    maxDepth : int,
    growth : growth_policy,
    splitMethod : split_method,
    minChildWeight : real,
    minSamplesLeaf : int,
    regLambda : real,
    regAlpha : real,
    minSplitGain : real,
    subsample : real,
    colsampleByTree : real,
    colsampleByLevel : real,
    categoricalFeatures : int list,
    monotonicConstraints : int vector option,
    interactionConstraints : int list list option,
    earlyStoppingRounds : int option,
    valFraction : real,
    seed : Word64.word
  }

  (* Fitted gradient-boosted binary or multiclass classifier. *)
  type classifier_model

  (* Fitted gradient-boosted regressor. *)
  type regressor_model

  (* Fitted LambdaMART gradient-boosted learning-to-rank model. *)
  type ranker_model

  (* Default GBDT configuration (`nEstimators=100`, `learningRate=0.1`, `maxDepth=6`, `DepthWise`, `Hist {maxBins=256}`). *)
  val defaultConfig : config

  (* ---- Classifier ---- *)

  (* `fitClassifier cfg (x, y)` fits a gradient-boosted classifier on dense features `x` (allowing `NaN`) and labels `y`.

     Raises: `MlError.MlError` on invalid config, empty/non-finite inputs, fewer than 2 classes, or limit exceeded. *)
  val fitClassifier : config -> Tensor.f64 * Tensor.i64 -> classifier_model

  (* `fitClassifierWeighted cfg spec` fits a gradient-boosted classifier with optional sample weights and validation set.

     Raises: `MlError.MlError` on invalid config, shape mismatch, invalid weights/labels, or limit exceeded. *)
  val fitClassifierWeighted : config
                              -> {x : Tensor.f64, y : Tensor.i64, sampleWeight : Tensor.f64 option, evalSet : (Tensor.f64 * Tensor.i64) option}
                              -> classifier_model

  (* `predictClassifier model x` predicts class labels for rows of `x` (allowing `NaN`).

     Raises: `MlError.MlError` on invalid `x`, `+Inf`/`-Inf` inputs, or feature count mismatch. *)
  val predictClassifier : classifier_model -> Tensor.f64 -> Tensor.i64

  (* `predictProba model x` predicts `[nSamples, nClasses]` class probabilities for rows of `x`.

     Raises: `MlError.MlError` on invalid `x`, `+Inf`/`-Inf` inputs, or feature count mismatch. *)
  val predictProba : classifier_model -> Tensor.f64 -> Tensor.f64

  (* `predictRawClassifier model x` returns raw additive margins (`[nSamples]` binary or `[nSamples, nClasses]` multiclass).

     Raises: `MlError.MlError` on invalid `x`, `+Inf`/`-Inf` inputs, or feature count mismatch. *)
  val predictRawClassifier : classifier_model -> Tensor.f64 -> Tensor.f64

  (* `stagedPredictProba model x` returns per-round `[nSamples, nClasses]` probability matrices across boosting stages.

     Raises: `MlError.MlError` on invalid `x`, `+Inf`/`-Inf` inputs, or feature count mismatch. *)
  val stagedPredictProba : classifier_model -> Tensor.f64 -> Tensor.f64 list

  (* `classifierTrees model` returns classes, base scores, trees, feature count, and learning rate. *)
  val classifierTrees : classifier_model
                        -> {classes : Tensor.i64, baseScores : real vector, trees : gbdt_tree vector, nFeatures : int, learningRate : real}

  (* `classifierImportances {kind} model` returns normalized `[nFeatures]` importances (`"gain"`, `"split"`, or `"cover"`).

     Raises: `MlError.MlError` if `kind` is not `"gain"`, `"split"`, or `"cover"`. *)
  val classifierImportances : {kind : string} -> classifier_model -> Tensor.f64

  (* `fromClassifierSpec spec` reconstructs a `classifier_model` after validating shapes, acyclicity, finiteness, and limits.

     Raises: `MlError.MlError` on cyclic indices, non-finite scalars, invalid shapes, or limit exceeded. *)
  val fromClassifierSpec : {classes : Tensor.i64, baseScores : real vector, trees : gbdt_tree vector, nFeatures : int, learningRate : real}
                           -> classifier_model

  (* ---- Regressor ---- *)

  (* `fitRegressor {config, loss} (x, y)` fits a gradient-boosted regressor under `loss` on `x` (allowing `NaN`) and `y`.

     Raises: `MlError.MlError` on invalid config/loss, negative `Poisson` targets, shape mismatch, or limit exceeded. *)
  val fitRegressor : {config : config, loss : loss_fn} -> Tensor.f64 * Tensor.f64 -> regressor_model

  (* `fitRegressorWeighted {config, loss} spec` fits a regressor with optional sample weights and validation set.

     Raises: `MlError.MlError` on invalid config/loss, shape mismatch, invalid weights, or limit exceeded. *)
  val fitRegressorWeighted : {config : config, loss : loss_fn}
                             -> {x : Tensor.f64, y : Tensor.f64, sampleWeight : Tensor.f64 option, evalSet : (Tensor.f64 * Tensor.f64) option}
                             -> regressor_model

  (* `predictRegressor model x` predicts continuous 1-D targets for rows of `x` (allowing `NaN`).

     Raises: `MlError.MlError` on invalid `x`, `+Inf`/`-Inf` inputs, or feature count mismatch. *)
  val predictRegressor : regressor_model -> Tensor.f64 -> Tensor.f64

  (* `stagedPredictRegressor model x` returns per-round `[nSamples]` predictions across boosting stages.

     Raises: `MlError.MlError` on invalid `x`, `+Inf`/`-Inf` inputs, or feature count mismatch. *)
  val stagedPredictRegressor : regressor_model -> Tensor.f64 -> Tensor.f64 list

  (* `regressorTrees model` returns base score, trees, feature count, learning rate, and loss function. *)
  val regressorTrees : regressor_model
                       -> {baseScore : real, trees : gbdt_tree vector, nFeatures : int, learningRate : real, loss : loss_fn}

  (* `regressorImportances {kind} model` returns normalized `[nFeatures]` importances (`"gain"`, `"split"`, or `"cover"`).

     Raises: `MlError.MlError` if `kind` is not `"gain"`, `"split"`, or `"cover"`. *)
  val regressorImportances : {kind : string} -> regressor_model -> Tensor.f64

  (* `fromRegressorSpec spec` reconstructs a `regressor_model` after validating shapes, acyclicity, finiteness, and limits.

     Raises: `MlError.MlError` on cyclic indices, non-finite scalars, invalid shapes, or limit exceeded. *)
  val fromRegressorSpec : {baseScore : real, trees : gbdt_tree vector, nFeatures : int, learningRate : real, loss : loss_fn}
                          -> regressor_model

  (* ---- Ranker (LambdaMART) ---- *)

  (* `fitRanker cfg {x, y, groups}` fits a LambdaMART ranking ensemble optimizing pairwise NDCG over query `groups`.

     Raises: `MlError.MlError` on invalid config, negative relevance `y`, invalid `groups`, or limit exceeded. *)
  val fitRanker : config -> {x : Tensor.f64, y : Tensor.f64, groups : int vector} -> ranker_model

  (* `predictRanker model x` predicts continuous 1-D ranking scores for rows of `x` (allowing `NaN`).

     Raises: `MlError.MlError` on invalid `x`, `+Inf`/`-Inf` inputs, or feature count mismatch. *)
  val predictRanker : ranker_model -> Tensor.f64 -> Tensor.f64

  (* ---- MlPipe Adapters ---- *)

  (* `asClassifier cfg` wraps `fitClassifierWeighted cfg` as an `MlPipe.classifier_spec`. *)
  val asClassifier : config -> MlPipe.classifier_spec

  (* `asRegressor spec` wraps `fitRegressorWeighted spec` as an `MlPipe.regressor_spec`. *)
  val asRegressor : {config : config, loss : loss_fn} -> MlPipe.regressor_spec
end
