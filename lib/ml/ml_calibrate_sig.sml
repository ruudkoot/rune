(* Probability calibration (exact O(n) PAVA isotonic regression, Lin-Lin-Weng
   Platt sigmoid scaling, temperature scaling, cross-validated calibrators, and
   threshold tuning) and distribution-free split/CQR conformal prediction.

   Equivalents: scikit-learn `sklearn.calibration`,
   `sklearn.isotonic`, `sklearn.model_selection.TunedThresholdClassifierCV`,
   Python `MAPIE`, R `isoreg`/`conformalInference`.

   Area: Machine learning, NLP, and vision *)
signature ML_CALIBRATE =
sig
  (* ---- Types & Conformal Score Selectors ---- *)

  (* Fitted monotonic piecewise-linear isotonic regression model. *)
  type isotonic_model

  (* Fitted binary Platt sigmoid calibrator `1 / (1 + exp(a * f + b))`. *)
  type platt_model

  (* Fitted temperature scaling logit calibrator `softmax(logits / T)`. *)
  type temperature_model

  (* Fitted cross-validated probability-calibrated classifier ensemble. *)
  type calibrated_classifier

  (* Fitted binary classifier with CV-tuned decision threshold. *)
  type tuned_threshold_classifier

  (* Nonconformity score rule for split conformal classification. *)
  datatype conformal_class_score =
      Lac (* Least Ambiguous Classifier score `1 - p(y | x)`. *)
    | Aps of {randomized : bool, seed : Word64.word} (* Adaptive Prediction Sets cumulative score. *)
    | Raps of {kReg : int, lamReg : real, randomized : bool, seed : Word64.word} (* Regularized APS penalizing sets larger than `kReg`. *)

  (* Fitted distribution-free split conformal classifier. *)
  type split_conformal_classifier

  (* Fitted distribution-free split conformal regressor. *)
  type split_conformal_regressor

  (* Fitted Conformalized Quantile Regression (CQR) interval predictor. *)
  type cqr_conformal_regressor

  (* ---- Isotonic Regression (Exact O(n) PAVA) ---- *)

  (* `fitIsotonic config data` fits weighted isotonic regression via exact O(n) Pool Adjacent Violators.

     Raises: `MlError.MlError` on invalid config, empty data, shape mismatch, non-finite inputs, or invalid weights. *)
  val fitIsotonic : {
    increasing : bool,
    yMin : real option,
    yMax : real option,
    outOfBounds : string
  } -> {
    x : Tensor.f64,
    y : Tensor.f64,
    sampleWeight : Tensor.f64 option
  } -> isotonic_model

  (* `predictIsotonic model x` evaluates piecewise-linear isotonic predictions on 1-D `x`.

     Raises: `MlError.MlError` on empty or non-1-D `x`, non-finite inputs, or out-of-bounds `x` when `outOfBounds = "raise"`. *)
  val predictIsotonic : isotonic_model -> Tensor.f64 -> Tensor.f64

  (* `isotonicThresholds model` returns the fitted threshold knots, direction, bounds, and extrapolation mode. *)
  val isotonicThresholds : isotonic_model -> {
    xThresholds : Tensor.f64,
    yThresholds : Tensor.f64,
    increasing : bool,
    yMin : real option,
    yMax : real option,
    outOfBounds : string
  }

  (* `fromIsotonicSpec spec` reconstructs an `isotonic_model` while enforcing monotonicity and bounds invariants.

     Raises: `MlError.MlError` on invalid thresholds, violated monotonicity, invalid `outOfBounds`, or limit exceeded. *)
  val fromIsotonicSpec : {
    xThresholds : Tensor.f64,
    yThresholds : Tensor.f64,
    increasing : bool,
    yMin : real option,
    yMax : real option,
    outOfBounds : string
  } -> isotonic_model

  (* ---- Platt Sigmoid Calibration (Lin-Lin-Weng 2007) ---- *)

  (* `fitPlatt {scores, y}` fits regularized Newton Platt scaling with smoothed targets on binary `y`.

     Raises: `MlError.MlError` on shape mismatch, non-finite scores, or non-binary labels. *)
  val fitPlatt : {scores : Tensor.f64, y : Tensor.i64} -> platt_model

  (* `predictPlatt model scores` maps 1-D decision `scores` to calibrated positive-class probabilities.

     Raises: `MlError.MlError` on empty, non-1-D, or non-finite `scores`. *)
  val predictPlatt : platt_model -> Tensor.f64 -> Tensor.f64

  (* `plattParams model` returns the fitted sigmoid slope `a`, intercept `b`, and sorted binary `classes`. *)
  val plattParams : platt_model -> {a : real, b : real, classes : Tensor.i64}

  (* `fromPlattSpec {a, b, classes}` reconstructs a `platt_model` from validated parameters.

     Raises: `MlError.MlError` on non-finite `a`/`b` or invalid binary `classes`. *)
  val fromPlattSpec : {a : real, b : real, classes : Tensor.i64} -> platt_model

  (* ---- Temperature Scaling ---- *)

  (* `fitTemperature {logits, y}` fits scalar temperature `T > 0` minimizing cross-entropy of `logits / T`.

     Raises: `MlError.MlError` on invalid shapes, non-finite logits, or invalid class labels. *)
  val fitTemperature : {logits : Tensor.f64, y : Tensor.i64} -> temperature_model

  (* `predictTemperature model logits` returns calibrated probabilities `softmax(logits / T)` or `sigmoid(logits / T)`.

     Raises: `MlError.MlError` on shape mismatch, class count mismatch, or non-finite logits. *)
  val predictTemperature : temperature_model -> Tensor.f64 -> Tensor.f64

  (* `temperatureParam model` returns the fitted positive scalar `temperature` and class vector. *)
  val temperatureParam : temperature_model -> {temperature : real, classes : Tensor.i64}

  (* `fromTemperatureSpec {temperature, classes}` reconstructs a `temperature_model` with validated `temperature > 0`.

     Raises: `MlError.MlError` on non-positive/non-finite `temperature` or invalid `classes`. *)
  val fromTemperatureSpec : {temperature : real, classes : Tensor.i64} -> temperature_model

  (* ---- Cross-Validated Classifier Calibration & Threshold Tuning ---- *)

  (* `fitCalibratedClassifier spec (x, y)` fits an ensemble of fold calibrators (`"sigmoid"` or `"isotonic"`).

     Raises: `MlError.MlError` on invalid config, missing score/probability methods, invalid data, or single-class `y`. *)
  val fitCalibratedClassifier : {
    estimator : MlPipe.classifier_spec,
    method : string,
    cv : int,
    seed : Word64.word
  } -> Tensor.f64 * Tensor.i64 -> calibrated_classifier

  (* `predictCalibratedClassifier model x` predicts class labels as the argmax of calibrated probabilities.

     Raises: `MlError.MlError` on invalid `x` or feature count mismatch. *)
  val predictCalibratedClassifier : calibrated_classifier -> Tensor.f64 -> Tensor.i64

  (* `predictProbaCalibratedClassifier model x` returns ensemble-averaged `[nSamples, nClasses]` calibrated probabilities.

     Raises: `MlError.MlError` on invalid `x` or feature count mismatch. *)
  val predictProbaCalibratedClassifier : calibrated_classifier -> Tensor.f64 -> Tensor.f64

  (* `asCalibratedClassifier spec` wraps `fitCalibratedClassifier` as an `MlPipe.classifier_spec`.

     Raises: `MlError.MlError` if fitting or prediction fails. *)
  val asCalibratedClassifier : {
    estimator : MlPipe.classifier_spec,
    method : string,
    cv : int,
    seed : Word64.word
  } -> MlPipe.classifier_spec

  (* `fitTunedThreshold spec (x, y)` tunes the binary classification probability threshold maximizing `scorer`.

     Raises: `MlError.MlError` on invalid config, non-binary `y`, missing `predictProba`, or fit failure. *)
  val fitTunedThreshold : {
    estimator : MlPipe.classifier_spec,
    scorer : MlMetrics.class_scorer,
    cv : int,
    nThresholds : int,
    seed : Word64.word
  } -> Tensor.f64 * Tensor.i64 -> tuned_threshold_classifier

  (* `predictTunedThreshold model x` classifies `x` using the CV-tuned positive-class threshold.

     Raises: `MlError.MlError` on invalid `x` or feature count mismatch. *)
  val predictTunedThreshold : tuned_threshold_classifier -> Tensor.f64 -> Tensor.i64

  (* `tunedThresholdInfo model` returns the tuned decision `threshold`, CV `bestScore`, and binary `classes`. *)
  val tunedThresholdInfo : tuned_threshold_classifier -> {threshold : real, bestScore : real, classes : Tensor.i64}

  (* `asTunedThreshold spec` wraps `fitTunedThreshold` as an `MlPipe.classifier_spec`.

     Raises: `MlError.MlError` if fitting or prediction fails. *)
  val asTunedThreshold : {
    estimator : MlPipe.classifier_spec,
    scorer : MlMetrics.class_scorer,
    cv : int,
    nThresholds : int,
    seed : Word64.word
  } -> MlPipe.classifier_spec

  (* ---- Distribution-Free Conformal Prediction ---- *)

  (* `fitConformalClassifier spec (xCal, yCal)` calibrates finite-sample conformal prediction sets at level `1 - alpha`.

     Raises: `MlError.MlError` on invalid `alpha`, invalid `Raps` params, missing `predictProba`, or invalid calibration data. *)
  val fitConformalClassifier : {
    estimator : MlPipe.fitted_classifier,
    score : conformal_class_score,
    alpha : real
  } -> Tensor.f64 * Tensor.i64 -> split_conformal_classifier

  (* `predictSetConformal model x` returns a `[nSamples, nClasses]` boolean mask of conformal prediction sets.

     Raises: `MlError.MlError` on invalid `x` or prediction failure. *)
  val predictSetConformal : split_conformal_classifier -> Tensor.f64 -> Tensor.mask

  (* `conformalClassifierCoverage model (xTest, yTest)` evaluates empirical coverage, mean set size, and quantile `qHat`.

     Raises: `MlError.MlError` on invalid `xTest`, invalid `yTest`, or unseen labels. *)
  val conformalClassifierCoverage : split_conformal_classifier -> Tensor.f64 * Tensor.i64 -> {
    coverage : real,
    avgSetSize : real,
    qHat : real
  }

  (* `fitConformalRegressor spec (xCal, yCal)` calibrates symmetric split conformal intervals at level `1 - alpha`.

     Raises: `MlError.MlError` on invalid `alpha` or invalid calibration data. *)
  val fitConformalRegressor : {
    estimator : MlPipe.fitted_regressor,
    alpha : real
  } -> Tensor.f64 * Tensor.f64 -> split_conformal_regressor

  (* `predictIntervalConformal model x` returns point predictions and `[lower, upper]` conformal intervals.

     Raises: `MlError.MlError` on invalid `x` or prediction failure. *)
  val predictIntervalConformal : split_conformal_regressor -> Tensor.f64 -> {
    pred : Tensor.f64,
    lower : Tensor.f64,
    upper : Tensor.f64
  }

  (* `fitCqrRegressor spec (xCal, yCal)` calibrates Conformalized Quantile Regression intervals at level `1 - alpha`.

     Raises: `MlError.MlError` on invalid `alpha` or invalid calibration data. *)
  val fitCqrRegressor : {
    lowerEstimator : MlPipe.fitted_regressor,
    upperEstimator : MlPipe.fitted_regressor,
    alpha : real
  } -> Tensor.f64 * Tensor.f64 -> cqr_conformal_regressor

  (* `predictIntervalCqr model x` returns midpoint predictions and CQR `[lower, upper]` intervals.

     Raises: `MlError.MlError` on invalid `x` or prediction failure. *)
  val predictIntervalCqr : cqr_conformal_regressor -> Tensor.f64 -> {
    pred : Tensor.f64,
    lower : Tensor.f64,
    upper : Tensor.f64
  }
end
