(* Classification and regression decision trees (CART) with cost-complexity
   pruning, Random Forests, Extra-Trees, and AdaBoost ensembles.

   External equivalents: scikit-learn sklearn.tree and sklearn.ensemble,
   R `rpart`/`ranger`/`randomForest`/`adabag`, Julia DecisionTree.jl.

   Area: Machine learning, NLP, and vision *)
signature ML_TREE =
sig
  (* Impurity criterion for classification trees and tree ensembles. *)
  datatype class_criterion =
      Gini        (* Gini impurity `1 - sum_c p_c^2`. *)
    | Entropy     (* Shannon information entropy `-sum_c p_c log2(p_c)`. *)
    | LogLossCrit (* Log-loss (cross-entropy) impurity matching `Entropy`. *)

  (* Impurity criterion for regression trees and tree ensembles. *)
  datatype reg_criterion =
      SquaredError  (* Mean squared error (variance reduction, L2 loss). *)
    | FriedmanMse   (* Friedman mean squared error improvement criterion. *)
    | AbsoluteError (* Mean absolute error (weighted median, L1 loss). *)
    | PoissonCrit   (* Half Poisson deviance impurity for non-negative targets. *)

  (* Feature subsampling strategy evaluated at each split node. *)
  datatype max_features =
      AllFeatures              (* Consider all `nFeatures` features at each split. *)
    | SqrtFeatures             (* Consider `max(1, floor(sqrt(nFeatures)))` features. *)
    | Log2Features             (* Consider `max(1, floor(log2(nFeatures)))` features. *)
    | FractionFeatures of real (* Consider `max(1, floor(frac * nFeatures))` features. *)
    | CountFeatures of int     (* Consider `min(nFeatures, k)` features per split. *)

  (* Flat struct-of-arrays CART tree representation with leaf sentinel `leftChild = ~1`. *)
  type cart_tree = {
    feature : int vector,
    threshold : RealVector.vector,
    leftChild : int vector,
    rightChild : int vector,
    impurity : RealVector.vector,
    nNodeSamples : int vector,
    weightedSamples : RealVector.vector,
    value : Tensor.f64
  }

  (* Hyperparameters controlling single-tree CART growth and pruning. *)
  type tree_config = {
    maxDepth : int option,
    minSamplesSplit : int,
    minSamplesLeaf : int,
    minWeightFractionLeaf : real,
    maxFeatures : max_features,
    minImpurityDecrease : real,
    ccpAlpha : real,
    seed : Word64.word
  }

  (* Hyperparameters for Random Forest and Extra-Trees ensembles. *)
  type forest_config = {
    nEstimators : int,
    tree : tree_config,
    bootstrap : bool,
    oobScore : bool,
    maxSamples : real option
  }

  (* Hyperparameters for SAMME AdaBoost classification ensembles. *)
  type adaboost_config = {nEstimators : int, learningRate : real, maxDepth : int, seed : Word64.word}

  (* Fitted CART decision tree classifier. *)
  type dt_classifier

  (* Fitted CART decision tree regressor. *)
  type dt_regressor

  (* Fitted Random Forest classifier. *)
  type rf_classifier

  (* Fitted Random Forest regressor. *)
  type rf_regressor

  (* Fitted Extremely Randomized Trees classifier. *)
  type et_classifier

  (* Fitted Extremely Randomized Trees regressor. *)
  type et_regressor

  (* Fitted AdaBoost SAMME classifier. *)
  type adaboost_classifier

  (* Fitted AdaBoost.R2 regressor. *)
  type adaboost_regressor

  (* Default single-tree configuration (`minSamplesSplit=2`, `minSamplesLeaf=1`, `AllFeatures`). *)
  val defaultTreeConfig : tree_config

  (* Default ensemble forest configuration (`nEstimators=100`, `bootstrap=true`). *)
  val defaultForestConfig : forest_config

  (* Default AdaBoost classifier configuration (`nEstimators=50`, `learningRate=1.0`, `maxDepth=1`). *)
  val defaultAdaBoostConfig : adaboost_config

  (* ---- Decision Tree Classifier ---- *)

  (* `fitDtClassifier {criterion, config} {x, y, sampleWeight}` fits a CART decision tree classifier.

     Raises: `MlError.MlError` on invalid config, empty data, non-finite inputs, or shape mismatch. *)
  val fitDtClassifier : {criterion : class_criterion, config : tree_config}
                        -> {x : Tensor.f64, y : Tensor.i64, sampleWeight : Tensor.f64 option}
                        -> dt_classifier

  (* `predictDtClassifier model x` predicts class labels for rows of `x`.

     Raises: `MlError.MlError` on invalid `x` or feature count mismatch. *)
  val predictDtClassifier : dt_classifier -> Tensor.f64 -> Tensor.i64

  (* `predictProbaDt model x` predicts `[nSamples, nClasses]` class probabilities for `x`.

     Raises: `MlError.MlError` on invalid `x` or feature count mismatch. *)
  val predictProbaDt : dt_classifier -> Tensor.f64 -> Tensor.f64

  (* `dtClassifierTree model` returns the fitted class labels, feature count, and `cart_tree`. *)
  val dtClassifierTree : dt_classifier -> {classes : Tensor.i64, nFeatures : int, tree : cart_tree}

  (* `dtClassifierImportances model` returns normalized MDI feature importances of shape `[nFeatures]`. *)
  val dtClassifierImportances : dt_classifier -> Tensor.f64

  (* `ccpPruningPathClassifier {criterion, config} (x, y)` computes Breiman's minimal cost-complexity pruning path.

     Raises: `MlError.MlError` on invalid config, empty data, non-finite inputs, or shape mismatch. *)
  val ccpPruningPathClassifier : {criterion : class_criterion, config : tree_config}
                                 -> Tensor.f64 * Tensor.i64
                                 -> {ccpAlphas : Tensor.f64, impurities : Tensor.f64}

  (* `fromDtClassifierSpec {classes, nFeatures, tree}` reconstructs a `dt_classifier` after validating invariants.

     Raises: `MlError.MlError` on cyclic indices, invalid shapes, non-finite entries, or limit exceeded. *)
  val fromDtClassifierSpec : {classes : Tensor.i64, nFeatures : int, tree : cart_tree} -> dt_classifier

  (* ---- Decision Tree Regressor ---- *)

  (* `fitDtRegressor {criterion, config} {x, y, sampleWeight}` fits a CART decision tree regressor.

     Raises: `MlError.MlError` on invalid config, negative `PoissonCrit` targets, non-finite inputs, or shape mismatch. *)
  val fitDtRegressor : {criterion : reg_criterion, config : tree_config}
                       -> {x : Tensor.f64, y : Tensor.f64, sampleWeight : Tensor.f64 option}
                       -> dt_regressor

  (* `predictDtRegressor model x` predicts continuous 1-D targets for rows of `x`.

     Raises: `MlError.MlError` on invalid `x` or feature count mismatch. *)
  val predictDtRegressor : dt_regressor -> Tensor.f64 -> Tensor.f64

  (* `dtRegressorTree model` returns the feature count and underlying `cart_tree`. *)
  val dtRegressorTree : dt_regressor -> {nFeatures : int, tree : cart_tree}

  (* `dtRegressorImportances model` returns normalized MDI feature importances of shape `[nFeatures]`. *)
  val dtRegressorImportances : dt_regressor -> Tensor.f64

  (* `ccpPruningPathRegressor {criterion, config} (x, y)` computes Breiman's minimal cost-complexity pruning path.

     Raises: `MlError.MlError` on invalid config, empty data, non-finite inputs, or shape mismatch. *)
  val ccpPruningPathRegressor : {criterion : reg_criterion, config : tree_config}
                                -> Tensor.f64 * Tensor.f64
                                -> {ccpAlphas : Tensor.f64, impurities : Tensor.f64}

  (* `fromDtRegressorSpec {nFeatures, tree}` reconstructs a `dt_regressor` after validating invariants.

     Raises: `MlError.MlError` on cyclic indices, invalid shapes, non-finite entries, or limit exceeded. *)
  val fromDtRegressorSpec : {nFeatures : int, tree : cart_tree} -> dt_regressor

  (* ---- Random Forest Classifier & Regressor ---- *)

  (* `fitRfClassifier {criterion, config} (x, y)` fits a Random Forest classifier with optional OOB scoring.

     Raises: `MlError.MlError` on invalid config, empty data, non-finite inputs, or shape mismatch. *)
  val fitRfClassifier : {criterion : class_criterion, config : forest_config}
                        -> Tensor.f64 * Tensor.i64
                        -> rf_classifier

  (* `predictRfClassifier model x` predicts class labels for rows of `x`.

     Raises: `MlError.MlError` on invalid `x` or feature count mismatch. *)
  val predictRfClassifier : rf_classifier -> Tensor.f64 -> Tensor.i64

  (* `predictProbaRf model x` predicts mean class probabilities across trees for rows of `x`.

     Raises: `MlError.MlError` on invalid `x` or feature count mismatch. *)
  val predictProbaRf : rf_classifier -> Tensor.f64 -> Tensor.f64

  (* `rfClassifierOobScore model` returns the out-of-bag accuracy if `oobScore` was enabled and evaluable. *)
  val rfClassifierOobScore : rf_classifier -> real option

  (* `rfClassifierImportances model` returns mean normalized MDI feature importances of shape `[nFeatures]`. *)
  val rfClassifierImportances : rf_classifier -> Tensor.f64

  (* `rfClassifierTrees model` returns the fitted class labels, feature count, and forest trees. *)
  val rfClassifierTrees : rf_classifier -> {classes : Tensor.i64, nFeatures : int, trees : cart_tree vector}

  (* `fromRfClassifierSpec {classes, nFeatures, trees, oobScore}` reconstructs a validated `rf_classifier`.

     Raises: `MlError.MlError` on invalid trees, shapes, non-finite values, or limit exceeded. *)
  val fromRfClassifierSpec : {classes : Tensor.i64, nFeatures : int, trees : cart_tree vector, oobScore : real option}
                             -> rf_classifier

  (* `fitRfRegressor {criterion, config} (x, y)` fits a Random Forest regressor with optional OOB R^2 scoring.

     Raises: `MlError.MlError` on invalid config, empty data, non-finite inputs, or shape mismatch. *)
  val fitRfRegressor : {criterion : reg_criterion, config : forest_config}
                       -> Tensor.f64 * Tensor.f64
                       -> rf_regressor

  (* `predictRfRegressor model x` predicts mean regression targets across trees for rows of `x`.

     Raises: `MlError.MlError` on invalid `x` or feature count mismatch. *)
  val predictRfRegressor : rf_regressor -> Tensor.f64 -> Tensor.f64

  (* `rfRegressorOobScore model` returns the out-of-bag R^2 score if `oobScore` was enabled and evaluable. *)
  val rfRegressorOobScore : rf_regressor -> real option

  (* `rfRegressorImportances model` returns mean normalized MDI feature importances of shape `[nFeatures]`. *)
  val rfRegressorImportances : rf_regressor -> Tensor.f64

  (* `rfRegressorTrees model` returns the feature count and forest trees. *)
  val rfRegressorTrees : rf_regressor -> {nFeatures : int, trees : cart_tree vector}

  (* `fromRfRegressorSpec {nFeatures, trees, oobScore}` reconstructs a validated `rf_regressor`.

     Raises: `MlError.MlError` on invalid trees, shapes, non-finite values, or limit exceeded. *)
  val fromRfRegressorSpec : {nFeatures : int, trees : cart_tree vector, oobScore : real option} -> rf_regressor

  (* ---- Extra-Trees Classifier & Regressor ---- *)

  (* `fitEtClassifier {criterion, config} (x, y)` fits an Extremely Randomized Trees classifier.

     Raises: `MlError.MlError` on invalid config, empty data, non-finite inputs, or shape mismatch. *)
  val fitEtClassifier : {criterion : class_criterion, config : forest_config}
                        -> Tensor.f64 * Tensor.i64
                        -> et_classifier

  (* `predictEtClassifier model x` predicts class labels for rows of `x`.

     Raises: `MlError.MlError` on invalid `x` or feature count mismatch. *)
  val predictEtClassifier : et_classifier -> Tensor.f64 -> Tensor.i64

  (* `predictProbaEt model x` predicts mean class probabilities across trees for rows of `x`.

     Raises: `MlError.MlError` on invalid `x` or feature count mismatch. *)
  val predictProbaEt : et_classifier -> Tensor.f64 -> Tensor.f64

  (* `etClassifierImportances model` returns mean normalized MDI feature importances of shape `[nFeatures]`. *)
  val etClassifierImportances : et_classifier -> Tensor.f64

  (* `etClassifierTrees model` returns the fitted class labels, feature count, and forest trees. *)
  val etClassifierTrees : et_classifier -> {classes : Tensor.i64, nFeatures : int, trees : cart_tree vector}

  (* `fromEtClassifierSpec {classes, nFeatures, trees}` reconstructs a validated `et_classifier`.

     Raises: `MlError.MlError` on invalid trees, shapes, non-finite values, or limit exceeded. *)
  val fromEtClassifierSpec : {classes : Tensor.i64, nFeatures : int, trees : cart_tree vector} -> et_classifier

  (* `fitEtRegressor {criterion, config} (x, y)` fits an Extremely Randomized Trees regressor.

     Raises: `MlError.MlError` on invalid config, empty data, non-finite inputs, or shape mismatch. *)
  val fitEtRegressor : {criterion : reg_criterion, config : forest_config}
                       -> Tensor.f64 * Tensor.f64
                       -> et_regressor

  (* `predictEtRegressor model x` predicts mean regression targets across trees for rows of `x`.

     Raises: `MlError.MlError` on invalid `x` or feature count mismatch. *)
  val predictEtRegressor : et_regressor -> Tensor.f64 -> Tensor.f64

  (* `etRegressorImportances model` returns mean normalized MDI feature importances of shape `[nFeatures]`. *)
  val etRegressorImportances : et_regressor -> Tensor.f64

  (* `etRegressorTrees model` returns the feature count and forest trees. *)
  val etRegressorTrees : et_regressor -> {nFeatures : int, trees : cart_tree vector}

  (* `fromEtRegressorSpec {nFeatures, trees}` reconstructs a validated `et_regressor`.

     Raises: `MlError.MlError` on invalid trees, shapes, non-finite values, or limit exceeded. *)
  val fromEtRegressorSpec : {nFeatures : int, trees : cart_tree vector} -> et_regressor

  (* ---- AdaBoost Classifier (SAMME) & Regressor (AdaBoost.R2) ---- *)

  (* `fitAdaBoostClassifier cfg (x, y)` fits a SAMME AdaBoost classifier over decision tree base learners.

     Raises: `MlError.MlError` on invalid config, empty data, non-finite inputs, or shape mismatch. *)
  val fitAdaBoostClassifier : adaboost_config -> Tensor.f64 * Tensor.i64 -> adaboost_classifier

  (* `predictAdaBoostClassifier model x` predicts class labels for rows of `x`.

     Raises: `MlError.MlError` on invalid `x` or feature count mismatch. *)
  val predictAdaBoostClassifier : adaboost_classifier -> Tensor.f64 -> Tensor.i64

  (* `predictProbaAdaBoost model x` predicts normalized SAMME class probabilities for rows of `x`.

     Raises: `MlError.MlError` on invalid `x` or feature count mismatch. *)
  val predictProbaAdaBoost : adaboost_classifier -> Tensor.f64 -> Tensor.f64

  (* `adaBoostClassifierInfo model` returns classes, feature count, weak trees, and estimator weights. *)
  val adaBoostClassifierInfo : adaboost_classifier
                               -> {classes : Tensor.i64, nFeatures : int, trees : cart_tree vector, estimatorWeights : RealVector.vector}

  (* `fromAdaBoostClassifierSpec {classes, nFeatures, trees, estimatorWeights}` reconstructs a validated `adaboost_classifier`.

     Raises: `MlError.MlError` on invalid trees, mismatched weights, non-finite values, or limit exceeded. *)
  val fromAdaBoostClassifierSpec : {classes : Tensor.i64, nFeatures : int, trees : cart_tree vector, estimatorWeights : RealVector.vector}
                                   -> adaboost_classifier

  (* `fitAdaBoostRegressor spec (x, y)` fits an AdaBoost.R2 regressor (`loss` in `"linear"`, `"square"`, `"exponential"`).

     Raises: `MlError.MlError` on invalid config, empty data, non-finite inputs, or shape mismatch. *)
  val fitAdaBoostRegressor : {nEstimators : int, learningRate : real, maxDepth : int, loss : string, seed : Word64.word}
                             -> Tensor.f64 * Tensor.f64
                             -> adaboost_regressor

  (* `predictAdaBoostRegressor model x` predicts weighted-median regression targets for rows of `x`.

     Raises: `MlError.MlError` on invalid `x` or feature count mismatch. *)
  val predictAdaBoostRegressor : adaboost_regressor -> Tensor.f64 -> Tensor.f64

  (* `adaBoostRegressorInfo model` returns feature count, weak trees, and estimator weights. *)
  val adaBoostRegressorInfo : adaboost_regressor
                              -> {nFeatures : int, trees : cart_tree vector, estimatorWeights : RealVector.vector}

  (* `fromAdaBoostRegressorSpec {nFeatures, trees, estimatorWeights}` reconstructs a validated `adaboost_regressor`.

     Raises: `MlError.MlError` on invalid trees, mismatched weights, non-finite values, or limit exceeded. *)
  val fromAdaBoostRegressorSpec : {nFeatures : int, trees : cart_tree vector, estimatorWeights : RealVector.vector}
                                  -> adaboost_regressor

  (* ---- MlPipe Adapters ---- *)

  (* `asDtClassifier spec` wraps `fitDtClassifier spec` as an `MlPipe.classifier_spec`. *)
  val asDtClassifier : {criterion : class_criterion, config : tree_config} -> MlPipe.classifier_spec

  (* `asDtRegressor spec` wraps `fitDtRegressor spec` as an `MlPipe.regressor_spec`. *)
  val asDtRegressor : {criterion : reg_criterion, config : tree_config} -> MlPipe.regressor_spec

  (* `asRfClassifier spec` wraps `fitRfClassifier spec` as an `MlPipe.classifier_spec`. *)
  val asRfClassifier : {criterion : class_criterion, config : forest_config} -> MlPipe.classifier_spec

  (* `asRfRegressor spec` wraps `fitRfRegressor spec` as an `MlPipe.regressor_spec`. *)
  val asRfRegressor : {criterion : reg_criterion, config : forest_config} -> MlPipe.regressor_spec

  (* `asEtClassifier spec` wraps `fitEtClassifier spec` as an `MlPipe.classifier_spec`. *)
  val asEtClassifier : {criterion : class_criterion, config : forest_config} -> MlPipe.classifier_spec

  (* `asEtRegressor spec` wraps `fitEtRegressor spec` as an `MlPipe.regressor_spec`. *)
  val asEtRegressor : {criterion : reg_criterion, config : forest_config} -> MlPipe.regressor_spec

  (* `asAdaBoostClassifier cfg` wraps `fitAdaBoostClassifier cfg` as an `MlPipe.classifier_spec`. *)
  val asAdaBoostClassifier : adaboost_config -> MlPipe.classifier_spec

  (* `asAdaBoostRegressor spec` wraps `fitAdaBoostRegressor spec` as an `MlPipe.regressor_spec`. *)
  val asAdaBoostRegressor : {nEstimators : int, learningRate : real, maxDepth : int, loss : string, seed : Word64.word}
                            -> MlPipe.regressor_spec
end
