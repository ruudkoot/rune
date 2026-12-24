# structure MlCalibrate

[Classical machine learning](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; [Structures](../structures.md) &rsaquo; **MlCalibrate**

|  |  |
| --- | --- |
| Signature | [`ML_CALIBRATE`](../sig/ML_CALIBRATE.md) |
| Status | required |
| Members | 36 |
| Tests | not listed |
| Source | [lib/ml/ml\_calibrate.sml](../../../../lib/ml/ml_calibrate.sml) |

## Synopsis

```sml
structure MlCalibrate :> ML_CALIBRATE
```

Probability calibration (exact O(n) PAVA isotonic regression, Lin-Lin-Weng
Platt sigmoid scaling, temperature scaling, cross-validated calibrators, and
threshold tuning) and distribution-free split/CQR conformal prediction.

## Members

What each means is on [`ML_CALIBRATE`](../sig/ML_CALIBRATE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`calibrated_classifier`](../sig/ML_CALIBRATE.md#type-calibrated_classifier) | *a type of its own* |
| datatype | [`conformal_class_score`](../sig/ML_CALIBRATE.md#type-conformal_class_score) | `Lac` &#124; `Aps` &#124; `Raps` |
| type | [`cqr_conformal_regressor`](../sig/ML_CALIBRATE.md#type-cqr_conformal_regressor) | *a type of its own* |
| type | [`isotonic_model`](../sig/ML_CALIBRATE.md#type-isotonic_model) | *a type of its own* |
| type | [`platt_model`](../sig/ML_CALIBRATE.md#type-platt_model) | *a type of its own* |
| type | [`split_conformal_classifier`](../sig/ML_CALIBRATE.md#type-split_conformal_classifier) | *a type of its own* |
| type | [`split_conformal_regressor`](../sig/ML_CALIBRATE.md#type-split_conformal_regressor) | *a type of its own* |
| type | [`temperature_model`](../sig/ML_CALIBRATE.md#type-temperature_model) | *a type of its own* |
| type | [`tuned_threshold_classifier`](../sig/ML_CALIBRATE.md#type-tuned_threshold_classifier) | *a type of its own* |
| val | [`asCalibratedClassifier`](../sig/ML_CALIBRATE.md#val-ascalibratedclassifier) | `{cv : int, estimator : {fit : real Tensor.t * Int64.int Tensor.t * real Tensor.t option -> {classes : Int64.int Tensor.t, decisionFunction : (real Tensor.t -> real Tensor.t) option, name : string, predict : real Tensor.t -> Int64.int Tensor.t, predictProba : (real Tensor.t -> real Tensor.t) option}, name : string}, method : string, seed : Word64.word} -> {fit : real Tensor.t * Int64.int Tensor.t * real Tensor.t option -> {classes : Int64.int Tensor.t, decisionFunction : (real Tensor.t -> real Tensor.t) option, name : string, predict : real Tensor.t -> Int64.int Tensor.t, predictProba : (real Tensor.t -> real Tensor.t) option}, name : string}` |
| val | [`asTunedThreshold`](../sig/ML_CALIBRATE.md#val-astunedthreshold) | `{cv : int, estimator : {fit : real Tensor.t * Int64.int Tensor.t * real Tensor.t option -> {classes : Int64.int Tensor.t, decisionFunction : (real Tensor.t -> real Tensor.t) option, name : string, predict : real Tensor.t -> Int64.int Tensor.t, predictProba : (real Tensor.t -> real Tensor.t) option}, name : string}, nThresholds : int, scorer : {name : string, needsProba : bool, score : {yPred : Int64.int Tensor.t, yProba : real Tensor.t option, yTrue : Int64.int Tensor.t} -> real}, seed : Word64.word} -> {fit : real Tensor.t * Int64.int Tensor.t * real Tensor.t option -> {classes : Int64.int Tensor.t, decisionFunction : (real Tensor.t -> real Tensor.t) option, name : string, predict : real Tensor.t -> Int64.int Tensor.t, predictProba : (real Tensor.t -> real Tensor.t) option}, name : string}` |
| val | [`conformalClassifierCoverage`](../sig/ML_CALIBRATE.md#val-conformalclassifiercoverage) | `split_conformal_classifier -> real Tensor.t * Int64.int Tensor.t -> {avgSetSize : real, coverage : real, qHat : real}` |
| val | [`fitCalibratedClassifier`](../sig/ML_CALIBRATE.md#val-fitcalibratedclassifier) | `{cv : int, estimator : {fit : real Tensor.t * Int64.int Tensor.t * real Tensor.t option -> {classes : Int64.int Tensor.t, decisionFunction : (real Tensor.t -> real Tensor.t) option, name : string, predict : real Tensor.t -> Int64.int Tensor.t, predictProba : (real Tensor.t -> real Tensor.t) option}, name : string}, method : string, seed : Word64.word} -> real Tensor.t * Int64.int Tensor.t -> calibrated_classifier` |
| val | [`fitConformalClassifier`](../sig/ML_CALIBRATE.md#val-fitconformalclassifier) | `{alpha : real, estimator : {classes : Int64.int Tensor.t, decisionFunction : (real Tensor.t -> real Tensor.t) option, name : string, predict : real Tensor.t -> Int64.int Tensor.t, predictProba : (real Tensor.t -> real Tensor.t) option}, score : conformal_class_score} -> real Tensor.t * Int64.int Tensor.t -> split_conformal_classifier` |
| val | [`fitConformalRegressor`](../sig/ML_CALIBRATE.md#val-fitconformalregressor) | `{alpha : real, estimator : {name : string, predict : real Tensor.t -> real Tensor.t}} -> real Tensor.t * real Tensor.t -> split_conformal_regressor` |
| val | [`fitCqrRegressor`](../sig/ML_CALIBRATE.md#val-fitcqrregressor) | `{alpha : real, lowerEstimator : {name : string, predict : real Tensor.t -> real Tensor.t}, upperEstimator : {name : string, predict : real Tensor.t -> real Tensor.t}} -> real Tensor.t * real Tensor.t -> cqr_conformal_regressor` |
| val | [`fitIsotonic`](../sig/ML_CALIBRATE.md#val-fitisotonic) | `{increasing : bool, outOfBounds : string, yMax : real option, yMin : real option} -> {sampleWeight : real Tensor.t option, x : real Tensor.t, y : real Tensor.t} -> isotonic_model` |
| val | [`fitPlatt`](../sig/ML_CALIBRATE.md#val-fitplatt) | `{scores : real Tensor.t, y : Int64.int Tensor.t} -> platt_model` |
| val | [`fitTemperature`](../sig/ML_CALIBRATE.md#val-fittemperature) | `{logits : real Tensor.t, y : Int64.int Tensor.t} -> temperature_model` |
| val | [`fitTunedThreshold`](../sig/ML_CALIBRATE.md#val-fittunedthreshold) | `{cv : int, estimator : {fit : real Tensor.t * Int64.int Tensor.t * real Tensor.t option -> {classes : Int64.int Tensor.t, decisionFunction : (real Tensor.t -> real Tensor.t) option, name : string, predict : real Tensor.t -> Int64.int Tensor.t, predictProba : (real Tensor.t -> real Tensor.t) option}, name : string}, nThresholds : int, scorer : {name : string, needsProba : bool, score : {yPred : Int64.int Tensor.t, yProba : real Tensor.t option, yTrue : Int64.int Tensor.t} -> real}, seed : Word64.word} -> real Tensor.t * Int64.int Tensor.t -> tuned_threshold_classifier` |
| val | [`fromIsotonicSpec`](../sig/ML_CALIBRATE.md#val-fromisotonicspec) | `{increasing : bool, outOfBounds : string, xThresholds : real Tensor.t, yMax : real option, yMin : real option, yThresholds : real Tensor.t} -> isotonic_model` |
| val | [`fromPlattSpec`](../sig/ML_CALIBRATE.md#val-fromplattspec) | `{a : real, b : real, classes : Int64.int Tensor.t} -> platt_model` |
| val | [`fromTemperatureSpec`](../sig/ML_CALIBRATE.md#val-fromtemperaturespec) | `{classes : Int64.int Tensor.t, temperature : real} -> temperature_model` |
| val | [`isotonicThresholds`](../sig/ML_CALIBRATE.md#val-isotonicthresholds) | `isotonic_model -> {increasing : bool, outOfBounds : string, xThresholds : real Tensor.t, yMax : real option, yMin : real option, yThresholds : real Tensor.t}` |
| val | [`plattParams`](../sig/ML_CALIBRATE.md#val-plattparams) | `platt_model -> {a : real, b : real, classes : Int64.int Tensor.t}` |
| val | [`predictCalibratedClassifier`](../sig/ML_CALIBRATE.md#val-predictcalibratedclassifier) | `calibrated_classifier -> real Tensor.t -> Int64.int Tensor.t` |
| val | [`predictIntervalConformal`](../sig/ML_CALIBRATE.md#val-predictintervalconformal) | `split_conformal_regressor -> real Tensor.t -> {lower : real Tensor.t, pred : real Tensor.t, upper : real Tensor.t}` |
| val | [`predictIntervalCqr`](../sig/ML_CALIBRATE.md#val-predictintervalcqr) | `cqr_conformal_regressor -> real Tensor.t -> {lower : real Tensor.t, pred : real Tensor.t, upper : real Tensor.t}` |
| val | [`predictIsotonic`](../sig/ML_CALIBRATE.md#val-predictisotonic) | `isotonic_model -> real Tensor.t -> real Tensor.t` |
| val | [`predictPlatt`](../sig/ML_CALIBRATE.md#val-predictplatt) | `platt_model -> real Tensor.t -> real Tensor.t` |
| val | [`predictProbaCalibratedClassifier`](../sig/ML_CALIBRATE.md#val-predictprobacalibratedclassifier) | `calibrated_classifier -> real Tensor.t -> real Tensor.t` |
| val | [`predictSetConformal`](../sig/ML_CALIBRATE.md#val-predictsetconformal) | `split_conformal_classifier -> real Tensor.t -> bool Tensor.t` |
| val | [`predictTemperature`](../sig/ML_CALIBRATE.md#val-predicttemperature) | `temperature_model -> real Tensor.t -> real Tensor.t` |
| val | [`predictTunedThreshold`](../sig/ML_CALIBRATE.md#val-predicttunedthreshold) | `tuned_threshold_classifier -> real Tensor.t -> Int64.int Tensor.t` |
| val | [`temperatureParam`](../sig/ML_CALIBRATE.md#val-temperatureparam) | `temperature_model -> {classes : Int64.int Tensor.t, temperature : real}` |
| val | [`tunedThresholdInfo`](../sig/ML_CALIBRATE.md#val-tunedthresholdinfo) | `tuned_threshold_classifier -> {bestScore : real, classes : Int64.int Tensor.t, threshold : real}` |

---

<sub>Generated by runedoc from lib/ml/ml\_calibrate.sml; do not edit.</sub>
