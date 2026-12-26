# signature ML_CALIBRATE

[Classical machine learning](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **ML_CALIBRATE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 36 of 36 entries documented |
| Tests | not listed |
| Source | [lib/ml/ml\_calibrate\_sig.sml](../../../../lib/ml/ml_calibrate_sig.sml) |

## Synopsis

```sml
signature ML_CALIBRATE
structure MlCalibrate :> ML_CALIBRATE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MlCalibrate`](../str/MlCalibrate.md) | Probability calibration (exact O(n) PAVA isotonic regression, Lin-Lin-Weng Platt sigmoid scaling, temperature scaling, cross-validated calibrators, and threshold tuning) and distribution-free split/CQR conformal prediction. | [lib/ml/ml\_calibrate.sml](../../../../lib/ml/ml_calibrate.sml) |

Probability calibration (exact O(n) PAVA isotonic regression, Lin-Lin-Weng
Platt sigmoid scaling, temperature scaling, cross-validated calibrators, and
threshold tuning) and distribution-free split/CQR conformal prediction.

**Equivalents** scikit-learn `sklearn.calibration`,
`sklearn.isotonic`, `sklearn.model_selection.TunedThresholdClassifierCV`,
Python `MAPIE`, R `isoreg`/`conformalInference`.

## Contents

[Types &amp; Conformal Score Selectors](#types--conformal-score-selectors) &middot;
[Isotonic Regression (Exact O(n) PAVA)](#isotonic-regression-exact-on-pava) &middot;
[Platt Sigmoid Calibration (Lin-Lin-Weng 2007)](#platt-sigmoid-calibration-lin-lin-weng-2007) &middot;
[Temperature Scaling](#temperature-scaling) &middot;
[Cross-Validated Classifier Calibration &amp; Threshold Tuning](#cross-validated-classifier-calibration--threshold-tuning) &middot;
[Distribution-Free Conformal Prediction](#distribution-free-conformal-prediction)

## Interface

<pre>
signature ML_CALIBRATE =
sig
  type <a href="#type-isotonic_model">isotonic_model</a>
  type <a href="#type-platt_model">platt_model</a>
  type <a href="#type-temperature_model">temperature_model</a>
  type <a href="#type-calibrated_classifier">calibrated_classifier</a>
  type <a href="#type-tuned_threshold_classifier">tuned_threshold_classifier</a>
  datatype <a href="#type-conformal_class_score">conformal_class_score</a> =
      <a href="#con-lac">Lac</a>
    | <a href="#con-aps">Aps</a> of {<a href="#fld-aps.randomized">randomized</a> : bool, <a href="#fld-aps.seed">seed</a> : Word64.word}
    | <a href="#con-raps">Raps</a> of {<a href="#fld-raps.kreg">kReg</a> : int, <a href="#fld-raps.lamreg">lamReg</a> : real, <a href="#fld-raps.randomized">randomized</a> : bool, <a href="#fld-raps.seed">seed</a> : Word64.word}
  type <a href="#type-split_conformal_classifier">split_conformal_classifier</a>
  type <a href="#type-split_conformal_regressor">split_conformal_regressor</a>
  type <a href="#type-cqr_conformal_regressor">cqr_conformal_regressor</a>
  val <a href="#val-fitisotonic">fitIsotonic</a> : {
    <a href="#fld-fitisotonic.increasing">increasing</a> : bool,
    <a href="#fld-fitisotonic.ymin">yMin</a> : real option,
    <a href="#fld-fitisotonic.ymax">yMax</a> : real option,
    <a href="#fld-fitisotonic.outofbounds">outOfBounds</a> : string
  } -&gt; {
    x : Tensor.f64,
    y : Tensor.f64,
    sampleWeight : Tensor.f64 option
  } -&gt; isotonic_model
  val <a href="#val-predictisotonic">predictIsotonic</a> : isotonic_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-isotonicthresholds">isotonicThresholds</a> : isotonic_model -&gt; {
    <a href="#fld-isotonicthresholds.xthresholds">xThresholds</a> : Tensor.f64,
    <a href="#fld-isotonicthresholds.ythresholds">yThresholds</a> : Tensor.f64,
    <a href="#fld-isotonicthresholds.increasing">increasing</a> : bool,
    <a href="#fld-isotonicthresholds.ymin">yMin</a> : real option,
    <a href="#fld-isotonicthresholds.ymax">yMax</a> : real option,
    <a href="#fld-isotonicthresholds.outofbounds">outOfBounds</a> : string
  }
  val <a href="#val-fromisotonicspec">fromIsotonicSpec</a> : {
    <a href="#fld-fromisotonicspec.xthresholds">xThresholds</a> : Tensor.f64,
    <a href="#fld-fromisotonicspec.ythresholds">yThresholds</a> : Tensor.f64,
    <a href="#fld-fromisotonicspec.increasing">increasing</a> : bool,
    <a href="#fld-fromisotonicspec.ymin">yMin</a> : real option,
    <a href="#fld-fromisotonicspec.ymax">yMax</a> : real option,
    <a href="#fld-fromisotonicspec.outofbounds">outOfBounds</a> : string
  } -&gt; isotonic_model
  val <a href="#val-fitplatt">fitPlatt</a> : {<a href="#fld-fitplatt.scores">scores</a> : Tensor.f64, <a href="#fld-fitplatt.y">y</a> : Tensor.i64} -&gt; platt_model
  val <a href="#val-predictplatt">predictPlatt</a> : platt_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-plattparams">plattParams</a> : platt_model -&gt; {<a href="#fld-plattparams.a">a</a> : real, <a href="#fld-plattparams.b">b</a> : real, <a href="#fld-plattparams.classes">classes</a> : Tensor.i64}
  val <a href="#val-fromplattspec">fromPlattSpec</a> : {<a href="#fld-fromplattspec.a">a</a> : real, <a href="#fld-fromplattspec.b">b</a> : real, <a href="#fld-fromplattspec.classes">classes</a> : Tensor.i64} -&gt; platt_model
  val <a href="#val-fittemperature">fitTemperature</a> : {<a href="#fld-fittemperature.logits">logits</a> : Tensor.f64, <a href="#fld-fittemperature.y">y</a> : Tensor.i64} -&gt; temperature_model
  val <a href="#val-predicttemperature">predictTemperature</a> : temperature_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-temperatureparam">temperatureParam</a> : temperature_model -&gt; {<a href="#fld-temperatureparam.temperature">temperature</a> : real, <a href="#fld-temperatureparam.classes">classes</a> : Tensor.i64}
  val <a href="#val-fromtemperaturespec">fromTemperatureSpec</a> : {<a href="#fld-fromtemperaturespec.temperature">temperature</a> : real, <a href="#fld-fromtemperaturespec.classes">classes</a> : Tensor.i64} -&gt; temperature_model
  val <a href="#val-fitcalibratedclassifier">fitCalibratedClassifier</a> : {
    <a href="#fld-fitcalibratedclassifier.estimator">estimator</a> : MlPipe.classifier_spec,
    <a href="#fld-fitcalibratedclassifier.method">method</a> : string,
    <a href="#fld-fitcalibratedclassifier.cv">cv</a> : int,
    <a href="#fld-fitcalibratedclassifier.seed">seed</a> : Word64.word
  } -&gt; Tensor.f64 * Tensor.i64 -&gt; calibrated_classifier
  val <a href="#val-predictcalibratedclassifier">predictCalibratedClassifier</a> : calibrated_classifier -&gt; Tensor.f64 -&gt; Tensor.i64
  val <a href="#val-predictprobacalibratedclassifier">predictProbaCalibratedClassifier</a> : calibrated_classifier -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-ascalibratedclassifier">asCalibratedClassifier</a> : {
    <a href="#fld-ascalibratedclassifier.estimator">estimator</a> : MlPipe.classifier_spec,
    <a href="#fld-ascalibratedclassifier.method">method</a> : string,
    <a href="#fld-ascalibratedclassifier.cv">cv</a> : int,
    <a href="#fld-ascalibratedclassifier.seed">seed</a> : Word64.word
  } -&gt; MlPipe.classifier_spec
  val <a href="#val-fittunedthreshold">fitTunedThreshold</a> : {
    <a href="#fld-fittunedthreshold.estimator">estimator</a> : MlPipe.classifier_spec,
    <a href="#fld-fittunedthreshold.scorer">scorer</a> : MlMetrics.class_scorer,
    <a href="#fld-fittunedthreshold.cv">cv</a> : int,
    <a href="#fld-fittunedthreshold.nthresholds">nThresholds</a> : int,
    <a href="#fld-fittunedthreshold.seed">seed</a> : Word64.word
  } -&gt; Tensor.f64 * Tensor.i64 -&gt; tuned_threshold_classifier
  val <a href="#val-predicttunedthreshold">predictTunedThreshold</a> : tuned_threshold_classifier -&gt; Tensor.f64 -&gt; Tensor.i64
  val <a href="#val-tunedthresholdinfo">tunedThresholdInfo</a> : tuned_threshold_classifier -&gt; {<a href="#fld-tunedthresholdinfo.threshold">threshold</a> : real, <a href="#fld-tunedthresholdinfo.bestscore">bestScore</a> : real, <a href="#fld-tunedthresholdinfo.classes">classes</a> : Tensor.i64}
  val <a href="#val-astunedthreshold">asTunedThreshold</a> : {
    <a href="#fld-astunedthreshold.estimator">estimator</a> : MlPipe.classifier_spec,
    <a href="#fld-astunedthreshold.scorer">scorer</a> : MlMetrics.class_scorer,
    <a href="#fld-astunedthreshold.cv">cv</a> : int,
    <a href="#fld-astunedthreshold.nthresholds">nThresholds</a> : int,
    <a href="#fld-astunedthreshold.seed">seed</a> : Word64.word
  } -&gt; MlPipe.classifier_spec
  val <a href="#val-fitconformalclassifier">fitConformalClassifier</a> : {
    <a href="#fld-fitconformalclassifier.estimator">estimator</a> : MlPipe.fitted_classifier,
    <a href="#fld-fitconformalclassifier.score">score</a> : conformal_class_score,
    <a href="#fld-fitconformalclassifier.alpha">alpha</a> : real
  } -&gt; Tensor.f64 * Tensor.i64 -&gt; split_conformal_classifier
  val <a href="#val-predictsetconformal">predictSetConformal</a> : split_conformal_classifier -&gt; Tensor.f64 -&gt; Tensor.mask
  val <a href="#val-conformalclassifiercoverage">conformalClassifierCoverage</a> : split_conformal_classifier -&gt; Tensor.f64 * Tensor.i64 -&gt; {
    <a href="#fld-conformalclassifiercoverage.coverage">coverage</a> : real,
    <a href="#fld-conformalclassifiercoverage.avgsetsize">avgSetSize</a> : real,
    <a href="#fld-conformalclassifiercoverage.qhat">qHat</a> : real
  }
  val <a href="#val-fitconformalregressor">fitConformalRegressor</a> : {
    <a href="#fld-fitconformalregressor.estimator">estimator</a> : MlPipe.fitted_regressor,
    <a href="#fld-fitconformalregressor.alpha">alpha</a> : real
  } -&gt; Tensor.f64 * Tensor.f64 -&gt; split_conformal_regressor
  val <a href="#val-predictintervalconformal">predictIntervalConformal</a> : split_conformal_regressor -&gt; Tensor.f64 -&gt; {
    <a href="#fld-predictintervalconformal.pred">pred</a> : Tensor.f64,
    <a href="#fld-predictintervalconformal.lower">lower</a> : Tensor.f64,
    <a href="#fld-predictintervalconformal.upper">upper</a> : Tensor.f64
  }
  val <a href="#val-fitcqrregressor">fitCqrRegressor</a> : {
    <a href="#fld-fitcqrregressor.lowerestimator">lowerEstimator</a> : MlPipe.fitted_regressor,
    <a href="#fld-fitcqrregressor.upperestimator">upperEstimator</a> : MlPipe.fitted_regressor,
    <a href="#fld-fitcqrregressor.alpha">alpha</a> : real
  } -&gt; Tensor.f64 * Tensor.f64 -&gt; cqr_conformal_regressor
  val <a href="#val-predictintervalcqr">predictIntervalCqr</a> : cqr_conformal_regressor -&gt; Tensor.f64 -&gt; {
    <a href="#fld-predictintervalcqr.pred">pred</a> : Tensor.f64,
    <a href="#fld-predictintervalcqr.lower">lower</a> : Tensor.f64,
    <a href="#fld-predictintervalcqr.upper">upper</a> : Tensor.f64
  }
end
</pre>

## Types &amp; Conformal Score Selectors

### <a name="type-isotonic_model"></a>`isotonic_model`

```sml
type isotonic_model
```

Fitted monotonic piecewise-linear isotonic regression model.

### <a name="type-platt_model"></a>`platt_model`

```sml
type platt_model
```

Fitted binary Platt sigmoid calibrator `1 / (1 + exp(a * f + b))`.

### <a name="type-temperature_model"></a>`temperature_model`

```sml
type temperature_model
```

Fitted temperature scaling logit calibrator `softmax(logits / T)`.

### <a name="type-calibrated_classifier"></a>`calibrated_classifier`

```sml
type calibrated_classifier
```

Fitted cross-validated probability-calibrated classifier ensemble.

### <a name="type-tuned_threshold_classifier"></a>`tuned_threshold_classifier`

```sml
type tuned_threshold_classifier
```

Fitted binary classifier with CV-tuned decision threshold.

### <a name="type-conformal_class_score"></a>`conformal_class_score`

```sml
datatype conformal_class_score =
    Lac
  | Aps of {randomized : bool, seed : Word64.word}
  | Raps of {kReg : int, lamReg : real, randomized : bool, seed : Word64.word}
```

Nonconformity score rule for split conformal classification.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-lac"></a>`Lac` |  | Least Ambiguous Classifier score `1 - p(y \| x)`. |
| <a name="con-aps"></a>`Aps` | `{randomized : bool, seed : Word64.word}` | Adaptive Prediction Sets cumulative score. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-aps.randomized"></a>`randomized` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-aps.seed"></a>`seed` | `Word64.word` |  |
| <a name="con-raps"></a>`Raps` | `{kReg : int, lamReg : real, randomized : bool, seed : Word64.word}` | Regularized APS penalizing sets larger than `kReg`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-raps.kreg"></a>`kReg` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-raps.lamreg"></a>`lamReg` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-raps.randomized"></a>`randomized` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-raps.seed"></a>`seed` | `Word64.word` |  |

### <a name="type-split_conformal_classifier"></a>`split_conformal_classifier`

```sml
type split_conformal_classifier
```

Fitted distribution-free split conformal classifier.

### <a name="type-split_conformal_regressor"></a>`split_conformal_regressor`

```sml
type split_conformal_regressor
```

Fitted distribution-free split conformal regressor.

### <a name="type-cqr_conformal_regressor"></a>`cqr_conformal_regressor`

```sml
type cqr_conformal_regressor
```

Fitted Conformalized Quantile Regression (CQR) interval predictor.

## Isotonic Regression (Exact O(n) PAVA)

### <a name="val-fitisotonic"></a>`fitIsotonic`

```sml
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
```

`fitIsotonic config data` fits weighted isotonic regression via exact O(n) Pool Adjacent Violators.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid config, empty data, shape mismatch, non-finite inputs, or invalid weights.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitisotonic.increasing"></a>`increasing` | `bool` |  |
| <a name="fld-fitisotonic.ymin"></a>`yMin` | `real option` |  |
| <a name="fld-fitisotonic.ymax"></a>`yMax` | `real option` |  |
| <a name="fld-fitisotonic.outofbounds"></a>`outOfBounds` | `string` |  |

### <a name="val-predictisotonic"></a>`predictIsotonic`

```sml
val predictIsotonic : isotonic_model -> Tensor.f64 -> Tensor.f64
```

`predictIsotonic model x` evaluates piecewise-linear isotonic predictions on 1-D `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on empty or non-1-D `x`, non-finite inputs, or out-of-bounds `x` when `outOfBounds = "raise"`.

### <a name="val-isotonicthresholds"></a>`isotonicThresholds`

```sml
val isotonicThresholds : isotonic_model -> {
  xThresholds : Tensor.f64,
  yThresholds : Tensor.f64,
  increasing : bool,
  yMin : real option,
  yMax : real option,
  outOfBounds : string
}
```

`isotonicThresholds model` returns the fitted threshold knots, direction, bounds, and extrapolation mode.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-isotonicthresholds.xthresholds"></a>`xThresholds` | `Tensor.f64` |  |
| <a name="fld-isotonicthresholds.ythresholds"></a>`yThresholds` | `Tensor.f64` |  |
| <a name="fld-isotonicthresholds.increasing"></a>`increasing` | `bool` |  |
| <a name="fld-isotonicthresholds.ymin"></a>`yMin` | `real option` |  |
| <a name="fld-isotonicthresholds.ymax"></a>`yMax` | `real option` |  |
| <a name="fld-isotonicthresholds.outofbounds"></a>`outOfBounds` | `string` |  |

### <a name="val-fromisotonicspec"></a>`fromIsotonicSpec`

```sml
val fromIsotonicSpec : {
  xThresholds : Tensor.f64,
  yThresholds : Tensor.f64,
  increasing : bool,
  yMin : real option,
  yMax : real option,
  outOfBounds : string
} -> isotonic_model
```

`fromIsotonicSpec spec` reconstructs an [`isotonic_model`](#type-isotonic_model) while enforcing monotonicity and bounds invariants.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid thresholds, violated monotonicity, invalid `outOfBounds`, or limit exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromisotonicspec.xthresholds"></a>`xThresholds` | `Tensor.f64` |  |
| <a name="fld-fromisotonicspec.ythresholds"></a>`yThresholds` | `Tensor.f64` |  |
| <a name="fld-fromisotonicspec.increasing"></a>`increasing` | `bool` |  |
| <a name="fld-fromisotonicspec.ymin"></a>`yMin` | `real option` |  |
| <a name="fld-fromisotonicspec.ymax"></a>`yMax` | `real option` |  |
| <a name="fld-fromisotonicspec.outofbounds"></a>`outOfBounds` | `string` |  |

## Platt Sigmoid Calibration (Lin-Lin-Weng 2007)

### <a name="val-fitplatt"></a>`fitPlatt`

```sml
val fitPlatt : {scores : Tensor.f64, y : Tensor.i64} -> platt_model
```

`fitPlatt {scores, y}` fits regularized Newton Platt scaling with smoothed targets on binary `y`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on shape mismatch, non-finite scores, or non-binary labels.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitplatt.scores"></a>`scores` | `Tensor.f64` |  |
| <a name="fld-fitplatt.y"></a>`y` | `Tensor.i64` |  |

### <a name="val-predictplatt"></a>`predictPlatt`

```sml
val predictPlatt : platt_model -> Tensor.f64 -> Tensor.f64
```

`predictPlatt model scores` maps 1-D decision `scores` to calibrated positive-class probabilities.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on empty, non-1-D, or non-finite `scores`.

### <a name="val-plattparams"></a>`plattParams`

```sml
val plattParams : platt_model -> {a : real, b : real, classes : Tensor.i64}
```

`plattParams model` returns the fitted sigmoid slope `a`, intercept `b`, and sorted binary `classes`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-plattparams.a"></a>`a` | `real` |  |
| <a name="fld-plattparams.b"></a>`b` | `real` |  |
| <a name="fld-plattparams.classes"></a>`classes` | `Tensor.i64` |  |

### <a name="val-fromplattspec"></a>`fromPlattSpec`

```sml
val fromPlattSpec : {a : real, b : real, classes : Tensor.i64} -> platt_model
```

`fromPlattSpec {a, b, classes}` reconstructs a [`platt_model`](#type-platt_model) from validated parameters.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on non-finite `a`/`b` or invalid binary `classes`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromplattspec.a"></a>`a` | `real` |  |
| <a name="fld-fromplattspec.b"></a>`b` | `real` |  |
| <a name="fld-fromplattspec.classes"></a>`classes` | `Tensor.i64` |  |

## Temperature Scaling

### <a name="val-fittemperature"></a>`fitTemperature`

```sml
val fitTemperature : {logits : Tensor.f64, y : Tensor.i64} -> temperature_model
```

`fitTemperature {logits, y}` fits scalar temperature `T > 0` minimizing cross-entropy of `logits / T`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid shapes, non-finite logits, or invalid class labels.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fittemperature.logits"></a>`logits` | `Tensor.f64` |  |
| <a name="fld-fittemperature.y"></a>`y` | `Tensor.i64` |  |

### <a name="val-predicttemperature"></a>`predictTemperature`

```sml
val predictTemperature : temperature_model -> Tensor.f64 -> Tensor.f64
```

`predictTemperature model logits` returns calibrated probabilities `softmax(logits / T)` or `sigmoid(logits / T)`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on shape mismatch, class count mismatch, or non-finite logits.

### <a name="val-temperatureparam"></a>`temperatureParam`

```sml
val temperatureParam : temperature_model -> {temperature : real, classes : Tensor.i64}
```

`temperatureParam model` returns the fitted positive scalar `temperature` and class vector.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-temperatureparam.temperature"></a>`temperature` | `real` |  |
| <a name="fld-temperatureparam.classes"></a>`classes` | `Tensor.i64` |  |

### <a name="val-fromtemperaturespec"></a>`fromTemperatureSpec`

```sml
val fromTemperatureSpec : {temperature : real, classes : Tensor.i64} -> temperature_model
```

`fromTemperatureSpec {temperature, classes}` reconstructs a [`temperature_model`](#type-temperature_model) with validated `temperature > 0`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on non-positive/non-finite `temperature` or invalid `classes`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromtemperaturespec.temperature"></a>`temperature` | `real` |  |
| <a name="fld-fromtemperaturespec.classes"></a>`classes` | `Tensor.i64` |  |

## Cross-Validated Classifier Calibration &amp; Threshold Tuning

### <a name="val-fitcalibratedclassifier"></a>`fitCalibratedClassifier`

```sml
val fitCalibratedClassifier : {
  estimator : MlPipe.classifier_spec,
  method : string,
  cv : int,
  seed : Word64.word
} -> Tensor.f64 * Tensor.i64 -> calibrated_classifier
```

`fitCalibratedClassifier spec (x, y)` fits an ensemble of fold calibrators (`"sigmoid"` or `"isotonic"`).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid config, missing score/probability methods, invalid data, or single-class `y`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitcalibratedclassifier.estimator"></a>`estimator` | `MlPipe.classifier_spec` |  |
| <a name="fld-fitcalibratedclassifier.method"></a>`method` | `string` |  |
| <a name="fld-fitcalibratedclassifier.cv"></a>`cv` | `int` |  |
| <a name="fld-fitcalibratedclassifier.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-predictcalibratedclassifier"></a>`predictCalibratedClassifier`

```sml
val predictCalibratedClassifier : calibrated_classifier -> Tensor.f64 -> Tensor.i64
```

`predictCalibratedClassifier model x` predicts class labels as the argmax of calibrated probabilities.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `x` or feature count mismatch.

### <a name="val-predictprobacalibratedclassifier"></a>`predictProbaCalibratedClassifier`

```sml
val predictProbaCalibratedClassifier : calibrated_classifier -> Tensor.f64 -> Tensor.f64
```

`predictProbaCalibratedClassifier model x` returns ensemble-averaged `[nSamples, nClasses]` calibrated probabilities.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `x` or feature count mismatch.

### <a name="val-ascalibratedclassifier"></a>`asCalibratedClassifier`

```sml
val asCalibratedClassifier : {
  estimator : MlPipe.classifier_spec,
  method : string,
  cv : int,
  seed : Word64.word
} -> MlPipe.classifier_spec
```

`asCalibratedClassifier spec` wraps [`fitCalibratedClassifier`](#val-fitcalibratedclassifier) as an [`MlPipe.classifier_spec`](../sig/ML_PIPE.md#type-classifier_spec).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) if fitting or prediction fails.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ascalibratedclassifier.estimator"></a>`estimator` | `MlPipe.classifier_spec` |  |
| <a name="fld-ascalibratedclassifier.method"></a>`method` | `string` |  |
| <a name="fld-ascalibratedclassifier.cv"></a>`cv` | `int` |  |
| <a name="fld-ascalibratedclassifier.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-fittunedthreshold"></a>`fitTunedThreshold`

```sml
val fitTunedThreshold : {
  estimator : MlPipe.classifier_spec,
  scorer : MlMetrics.class_scorer,
  cv : int,
  nThresholds : int,
  seed : Word64.word
} -> Tensor.f64 * Tensor.i64 -> tuned_threshold_classifier
```

`fitTunedThreshold spec (x, y)` tunes the binary classification probability threshold maximizing `scorer`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid config, non-binary `y`, missing `predictProba`, or fit failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fittunedthreshold.estimator"></a>`estimator` | `MlPipe.classifier_spec` |  |
| <a name="fld-fittunedthreshold.scorer"></a>`scorer` | `MlMetrics.class_scorer` |  |
| <a name="fld-fittunedthreshold.cv"></a>`cv` | `int` |  |
| <a name="fld-fittunedthreshold.nthresholds"></a>`nThresholds` | `int` |  |
| <a name="fld-fittunedthreshold.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-predicttunedthreshold"></a>`predictTunedThreshold`

```sml
val predictTunedThreshold : tuned_threshold_classifier -> Tensor.f64 -> Tensor.i64
```

`predictTunedThreshold model x` classifies `x` using the CV-tuned positive-class threshold.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `x` or feature count mismatch.

### <a name="val-tunedthresholdinfo"></a>`tunedThresholdInfo`

```sml
val tunedThresholdInfo : tuned_threshold_classifier -> {threshold : real, bestScore : real, classes : Tensor.i64}
```

`tunedThresholdInfo model` returns the tuned decision `threshold`, CV `bestScore`, and binary `classes`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tunedthresholdinfo.threshold"></a>`threshold` | `real` |  |
| <a name="fld-tunedthresholdinfo.bestscore"></a>`bestScore` | `real` |  |
| <a name="fld-tunedthresholdinfo.classes"></a>`classes` | `Tensor.i64` |  |

### <a name="val-astunedthreshold"></a>`asTunedThreshold`

```sml
val asTunedThreshold : {
  estimator : MlPipe.classifier_spec,
  scorer : MlMetrics.class_scorer,
  cv : int,
  nThresholds : int,
  seed : Word64.word
} -> MlPipe.classifier_spec
```

`asTunedThreshold spec` wraps [`fitTunedThreshold`](#val-fittunedthreshold) as an [`MlPipe.classifier_spec`](../sig/ML_PIPE.md#type-classifier_spec).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) if fitting or prediction fails.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-astunedthreshold.estimator"></a>`estimator` | `MlPipe.classifier_spec` |  |
| <a name="fld-astunedthreshold.scorer"></a>`scorer` | `MlMetrics.class_scorer` |  |
| <a name="fld-astunedthreshold.cv"></a>`cv` | `int` |  |
| <a name="fld-astunedthreshold.nthresholds"></a>`nThresholds` | `int` |  |
| <a name="fld-astunedthreshold.seed"></a>`seed` | `Word64.word` |  |

## Distribution-Free Conformal Prediction

### <a name="val-fitconformalclassifier"></a>`fitConformalClassifier`

```sml
val fitConformalClassifier : {
  estimator : MlPipe.fitted_classifier,
  score : conformal_class_score,
  alpha : real
} -> Tensor.f64 * Tensor.i64 -> split_conformal_classifier
```

`fitConformalClassifier spec (xCal, yCal)` calibrates finite-sample conformal prediction sets at level `1 - alpha`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `alpha`, invalid [`Raps`](#con-raps) params, missing `predictProba`, or invalid calibration data.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitconformalclassifier.estimator"></a>`estimator` | `MlPipe.fitted_classifier` |  |
| <a name="fld-fitconformalclassifier.score"></a>`score` | `conformal_class_score` |  |
| <a name="fld-fitconformalclassifier.alpha"></a>`alpha` | `real` |  |

### <a name="val-predictsetconformal"></a>`predictSetConformal`

```sml
val predictSetConformal : split_conformal_classifier -> Tensor.f64 -> Tensor.mask
```

`predictSetConformal model x` returns a `[nSamples, nClasses]` boolean mask of conformal prediction sets.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `x` or prediction failure.

### <a name="val-conformalclassifiercoverage"></a>`conformalClassifierCoverage`

```sml
val conformalClassifierCoverage : split_conformal_classifier -> Tensor.f64 * Tensor.i64 -> {
  coverage : real,
  avgSetSize : real,
  qHat : real
}
```

`conformalClassifierCoverage model (xTest, yTest)` evaluates empirical coverage, mean set size, and quantile `qHat`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `xTest`, invalid `yTest`, or unseen labels.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-conformalclassifiercoverage.coverage"></a>`coverage` | `real` |  |
| <a name="fld-conformalclassifiercoverage.avgsetsize"></a>`avgSetSize` | `real` |  |
| <a name="fld-conformalclassifiercoverage.qhat"></a>`qHat` | `real` |  |

### <a name="val-fitconformalregressor"></a>`fitConformalRegressor`

```sml
val fitConformalRegressor : {
  estimator : MlPipe.fitted_regressor,
  alpha : real
} -> Tensor.f64 * Tensor.f64 -> split_conformal_regressor
```

`fitConformalRegressor spec (xCal, yCal)` calibrates symmetric split conformal intervals at level `1 - alpha`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `alpha` or invalid calibration data.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitconformalregressor.estimator"></a>`estimator` | `MlPipe.fitted_regressor` |  |
| <a name="fld-fitconformalregressor.alpha"></a>`alpha` | `real` |  |

### <a name="val-predictintervalconformal"></a>`predictIntervalConformal`

```sml
val predictIntervalConformal : split_conformal_regressor -> Tensor.f64 -> {
  pred : Tensor.f64,
  lower : Tensor.f64,
  upper : Tensor.f64
}
```

`predictIntervalConformal model x` returns point predictions and `[lower, upper]` conformal intervals.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `x` or prediction failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-predictintervalconformal.pred"></a>`pred` | `Tensor.f64` |  |
| <a name="fld-predictintervalconformal.lower"></a>`lower` | `Tensor.f64` |  |
| <a name="fld-predictintervalconformal.upper"></a>`upper` | `Tensor.f64` |  |

### <a name="val-fitcqrregressor"></a>`fitCqrRegressor`

```sml
val fitCqrRegressor : {
  lowerEstimator : MlPipe.fitted_regressor,
  upperEstimator : MlPipe.fitted_regressor,
  alpha : real
} -> Tensor.f64 * Tensor.f64 -> cqr_conformal_regressor
```

`fitCqrRegressor spec (xCal, yCal)` calibrates Conformalized Quantile Regression intervals at level `1 - alpha`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `alpha` or invalid calibration data.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitcqrregressor.lowerestimator"></a>`lowerEstimator` | `MlPipe.fitted_regressor` |  |
| <a name="fld-fitcqrregressor.upperestimator"></a>`upperEstimator` | `MlPipe.fitted_regressor` |  |
| <a name="fld-fitcqrregressor.alpha"></a>`alpha` | `real` |  |

### <a name="val-predictintervalcqr"></a>`predictIntervalCqr`

```sml
val predictIntervalCqr : cqr_conformal_regressor -> Tensor.f64 -> {
  pred : Tensor.f64,
  lower : Tensor.f64,
  upper : Tensor.f64
}
```

`predictIntervalCqr model x` returns midpoint predictions and CQR `[lower, upper]` intervals.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `x` or prediction failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-predictintervalcqr.pred"></a>`pred` | `Tensor.f64` |  |
| <a name="fld-predictintervalcqr.lower"></a>`lower` | `Tensor.f64` |  |
| <a name="fld-predictintervalcqr.upper"></a>`upper` | `Tensor.f64` |  |

---

<sub>Generated by runedoc from lib/ml/ml\_calibrate\_sig.sml; do not edit.</sub>
