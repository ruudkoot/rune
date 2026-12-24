(* Cross-validation splitters, out-of-fold evaluation and prediction, and
   learning and validation curve diagnostics over `MlPipe` estimator specs.

   External equivalents: scikit-learn sklearn.model_selection, R `rsample` /
   `caret::trainControl`, Julia MLJ.jl resampling, Rust `linfa` CV.

   Area: Machine learning, NLP, and vision *)
signature ML_SELECT =
sig
  (* ---- Split Types & Cross-Validation Splitters ---- *)

  (* Pair of 1-D `Tensor.i64` index vectors for training and held-out test rows. *)
  type split_indices = MlSplit.split_indices

  (* `trainTestSplit {nSamples, testSize, stratify, shuffle, seed}` splits `[0, nSamples)` into one train/test pair.

     Raises: `MlError.MlError` on invalid `nSamples`, `testSize` outside `(0, 1)`, or invalid `stratify` labels. *)
  val trainTestSplit : {
    nSamples : int,
    testSize : real,
    stratify : Tensor.i64 option,
    shuffle : bool,
    seed : Word64.word
  } -> split_indices

  (* `kFold {nSamples, nSplits, shuffle, seed}` partitions `[0, nSamples)` into `nSplits` K-fold splits.

     Raises: `MlError.MlError` on `nSplits < 2`, `nSamples < nSplits`, or limit exceeded. *)
  val kFold : {
    nSamples : int,
    nSplits : int,
    shuffle : bool,
    seed : Word64.word
  } -> split_indices vector

  (* `stratifiedKFold {y, nSplits, shuffle, seed}` builds `nSplits` class-stratified folds preserving class proportions.

     Raises: `MlError.MlError` on `nSplits < 2`, invalid `y`, or insufficient samples. *)
  val stratifiedKFold : {
    y : Tensor.i64,
    nSplits : int,
    shuffle : bool,
    seed : Word64.word
  } -> split_indices vector

  (* `groupKFold {groups, nSplits}` builds `nSplits` non-overlapping group folds keeping each group intact.

     Raises: `MlError.MlError` on `nSplits < 2`, empty `groups`, or fewer groups than `nSplits`. *)
  val groupKFold : {
    groups : Tensor.i64,
    nSplits : int
  } -> split_indices vector

  (* `stratifiedGroupKFold {y, groups, nSplits, shuffle, seed}` builds group-disjoint folds balancing class counts.

     Raises: `MlError.MlError` on `nSplits < 2`, shape mismatch, or fewer groups than `nSplits`. *)
  val stratifiedGroupKFold : {
    y : Tensor.i64,
    groups : Tensor.i64,
    nSplits : int,
    shuffle : bool,
    seed : Word64.word
  } -> split_indices vector

  (* `repeatedKFold {nSamples, nSplits, nRepeats, seed}` runs `nRepeats` independently shuffled `kFold` passes.

     Raises: `MlError.MlError` on `nRepeats < 1`, `nSplits < 2`, or `nSamples < nSplits`. *)
  val repeatedKFold : {
    nSamples : int,
    nSplits : int,
    nRepeats : int,
    seed : Word64.word
  } -> split_indices vector

  (* `repeatedStratifiedKFold {y, nSplits, nRepeats, seed}` runs `nRepeats` shuffled `stratifiedKFold` passes.

     Raises: `MlError.MlError` on `nRepeats < 1`, `nSplits < 2`, or invalid `y`. *)
  val repeatedStratifiedKFold : {
    y : Tensor.i64,
    nSplits : int,
    nRepeats : int,
    seed : Word64.word
  } -> split_indices vector

  (* `leaveOneOut nSamples` builds `nSamples` leave-one-out splits holding out one sample per fold.

     Raises: `MlError.MlError` on `nSamples < 2` or limit exceeded. *)
  val leaveOneOut : int -> split_indices vector

  (* `leaveOneGroupOut groups` holds out one distinct group per fold across all groups in `groups`.

     Raises: `MlError.MlError` on empty `groups` or fewer than 2 distinct groups. *)
  val leaveOneGroupOut : Tensor.i64 -> split_indices vector

  (* `shuffleSplit {nSamples, nSplits, testSize, seed}` draws `nSplits` random subsampled train/test splits.

     Raises: `MlError.MlError` on invalid `nSamples`, `nSplits < 1`, or `testSize` outside `(0, 1)`. *)
  val shuffleSplit : {
    nSamples : int,
    nSplits : int,
    testSize : real,
    seed : Word64.word
  } -> split_indices vector

  (* `stratifiedShuffleSplit {y, nSplits, testSize, seed}` draws `nSplits` class-stratified random splits.

     Raises: `MlError.MlError` on invalid `y`, `nSplits < 1`, or `testSize` outside `(0, 1)`. *)
  val stratifiedShuffleSplit : {
    y : Tensor.i64,
    nSplits : int,
    testSize : real,
    seed : Word64.word
  } -> split_indices vector

  (* `timeSeriesSplit {nSamples, nSplits, maxTrainSize, gap, testSize}` builds expanding or sliding causal folds.

     Raises: `MlError.MlError` on invalid `nSplits`, negative `gap`, or insufficient `nSamples`. *)
  val timeSeriesSplit : {
    nSamples : int,
    nSplits : int,
    maxTrainSize : int option,
    gap : int,
    testSize : int option
  } -> split_indices vector

  (* ---- Cross-Validation Scoring & Out-of-Fold Prediction ---- *)

  (* `crossValScoreClass spec` evaluates classifier `estimator` over folds `cv`, returning 1-D test scores.

     Raises: `MlError.MlError` on invalid inputs, bad fold indices, missing `predictProba`, or fit failure. *)
  val crossValScoreClass : {
    estimator : MlPipe.classifier_spec,
    x : Tensor.f64,
    y : Tensor.i64,
    sampleWeight : Tensor.f64 option,
    cv : split_indices vector,
    scorer : MlMetrics.class_scorer
  } -> Tensor.f64

  (* `crossValScoreReg spec` evaluates regressor `estimator` over folds `cv`, returning 1-D test scores.

     Raises: `MlError.MlError` on invalid inputs, bad fold indices, or fit failure. *)
  val crossValScoreReg : {
    estimator : MlPipe.regressor_spec,
    x : Tensor.f64,
    y : Tensor.f64,
    sampleWeight : Tensor.f64 option,
    cv : split_indices vector,
    scorer : MlMetrics.reg_scorer
  } -> Tensor.f64

  (* `crossValidateClass spec` runs cross-validation returning test scores, optional train scores, and fitted models.

     Raises: `MlError.MlError` on invalid inputs, bad fold indices, missing `predictProba`, or fit failure. *)
  val crossValidateClass : {
    estimator : MlPipe.classifier_spec,
    x : Tensor.f64,
    y : Tensor.i64,
    sampleWeight : Tensor.f64 option,
    cv : split_indices vector,
    scorer : MlMetrics.class_scorer,
    returnTrainScore : bool,
    returnEstimators : bool
  } -> {
    testScores : Tensor.f64,
    trainScores : Tensor.f64 option,
    estimators : MlPipe.fitted_classifier vector option,
    meanTestScore : real,
    stdTestScore : real
  }

  (* `crossValidateReg spec` runs regression cross-validation returning scores and optional fitted models.

     Raises: `MlError.MlError` on invalid inputs, bad fold indices, or fit failure. *)
  val crossValidateReg : {
    estimator : MlPipe.regressor_spec,
    x : Tensor.f64,
    y : Tensor.f64,
    sampleWeight : Tensor.f64 option,
    cv : split_indices vector,
    scorer : MlMetrics.reg_scorer,
    returnTrainScore : bool,
    returnEstimators : bool
  } -> {
    testScores : Tensor.f64,
    trainScores : Tensor.f64 option,
    estimators : MlPipe.fitted_regressor vector option,
    meanTestScore : real,
    stdTestScore : real
  }

  (* `crossValPredictClass spec` computes out-of-fold class label predictions across partitioning folds `cv`.

     Raises: `MlError.MlError` if test folds do not partition `[0, nSamples)` or fitting fails. *)
  val crossValPredictClass : {
    estimator : MlPipe.classifier_spec,
    x : Tensor.f64,
    y : Tensor.i64,
    sampleWeight : Tensor.f64 option,
    cv : split_indices vector
  } -> Tensor.i64

  (* `crossValPredictProba spec` computes out-of-fold `[nSamples, nClasses]` probabilities across partitioning `cv`.

     Raises: `MlError.MlError` if test folds do not partition `[0, nSamples)`, `predictProba` is missing, or fitting fails. *)
  val crossValPredictProba : {
    estimator : MlPipe.classifier_spec,
    x : Tensor.f64,
    y : Tensor.i64,
    sampleWeight : Tensor.f64 option,
    cv : split_indices vector
  } -> Tensor.f64

  (* `crossValPredictReg spec` computes out-of-fold regression predictions across partitioning folds `cv`.

     Raises: `MlError.MlError` if test folds do not partition `[0, nSamples)` or fitting fails. *)
  val crossValPredictReg : {
    estimator : MlPipe.regressor_spec,
    x : Tensor.f64,
    y : Tensor.f64,
    sampleWeight : Tensor.f64 option,
    cv : split_indices vector
  } -> Tensor.f64

  (* ---- Learning & Validation Curves ---- *)

  (* `learningCurveClass spec` evaluates classifier train/test scores over increasing training-set fractions.

     Raises: `MlError.MlError` on invalid `trainSizes`, invalid `cv`, or fit/score failure. *)
  val learningCurveClass : {
    estimator : MlPipe.classifier_spec,
    x : Tensor.f64,
    y : Tensor.i64,
    sampleWeight : Tensor.f64 option,
    cv : split_indices vector,
    trainSizes : real list,
    scorer : MlMetrics.class_scorer,
    shuffle : bool,
    seed : Word64.word
  } -> {
    trainSizesAbs : Tensor.i64,
    trainScores : Tensor.f64,
    testScores : Tensor.f64
  }

  (* `learningCurveReg spec` evaluates regressor train/test scores over increasing training-set fractions.

     Raises: `MlError.MlError` on invalid `trainSizes`, invalid `cv`, or fit/score failure. *)
  val learningCurveReg : {
    estimator : MlPipe.regressor_spec,
    x : Tensor.f64,
    y : Tensor.f64,
    sampleWeight : Tensor.f64 option,
    cv : split_indices vector,
    trainSizes : real list,
    scorer : MlMetrics.reg_scorer,
    shuffle : bool,
    seed : Word64.word
  } -> {
    trainSizesAbs : Tensor.i64,
    trainScores : Tensor.f64,
    testScores : Tensor.f64
  }

  (* `validationCurveClass spec` evaluates classifier train/test CV scores across `paramValues`.

     Raises: `MlError.MlError` on empty `paramValues`, invalid `cv`, or fit/score failure. *)
  val validationCurveClass : {
    buildEstimator : 'a -> MlPipe.classifier_spec,
    paramValues : 'a list,
    x : Tensor.f64,
    y : Tensor.i64,
    sampleWeight : Tensor.f64 option,
    cv : split_indices vector,
    scorer : MlMetrics.class_scorer
  } -> {
    trainScores : Tensor.f64,
    testScores : Tensor.f64
  }

  (* `validationCurveReg spec` evaluates regressor train/test CV scores across `paramValues`.

     Raises: `MlError.MlError` on empty `paramValues`, invalid `cv`, or fit/score failure. *)
  val validationCurveReg : {
    buildEstimator : 'a -> MlPipe.regressor_spec,
    paramValues : 'a list,
    x : Tensor.f64,
    y : Tensor.f64,
    sampleWeight : Tensor.f64 option,
    cv : split_indices vector,
    scorer : MlMetrics.reg_scorer
  } -> {
    trainScores : Tensor.f64,
    testScores : Tensor.f64
  }
end
