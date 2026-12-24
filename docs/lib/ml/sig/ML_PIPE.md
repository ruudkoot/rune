# signature ML_PIPE

[Classical machine learning](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **ML_PIPE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 30 of 30 entries documented |
| Tests | not listed |
| Source | [lib/ml/ml\_pipe\_sig.sml](../../../../lib/ml/ml_pipe_sig.sml) |

## Synopsis

```sml
signature ML_PIPE
structure MlPipe :> ML_PIPE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MlPipe`](../str/MlPipe.md) | First-class open value-level estimator and transformer composition: pipelines, feature unions, column transformers, target transforms, multiclass/multioutput wrappers, voting, stacking, and bagging. | [lib/ml/ml\_pipe.sml](../../../../lib/ml/ml_pipe.sml) |

First-class open value-level estimator and transformer composition: pipelines,
feature unions, column transformers, target transforms, multiclass/multioutput
wrappers, voting, stacking, and bagging.

## Contents

[Pipelines, Unions, Column &amp; Target Transforms](#pipelines-unions-column--target-transforms) &middot;
[Multi-Class, Multi-Output &amp; Ensemble Meta-Estimators](#multi-class-multi-output--ensemble-meta-estimators)

## Interface

<pre>
signature ML_PIPE =
sig
  type <a href="#type-fitted_transformer">fitted_transformer</a> = {
    <a href="#fld-fitted_transformer.name">name</a> : string,
    <a href="#fld-fitted_transformer.transform">transform</a> : Tensor.f64 -&gt; Tensor.f64,
    <a href="#fld-fitted_transformer.inversetransform">inverseTransform</a> : (Tensor.f64 -&gt; Tensor.f64) option
  }
  type <a href="#type-transformer_spec">transformer_spec</a> = {
    <a href="#fld-transformer_spec.name">name</a> : string,
    <a href="#fld-transformer_spec.fit">fit</a> : Tensor.f64 * Tensor.i64 option * Tensor.f64 option -&gt; fitted_transformer
  }
  type <a href="#type-fitted_classifier">fitted_classifier</a> = {
    <a href="#fld-fitted_classifier.name">name</a> : string,
    <a href="#fld-fitted_classifier.classes">classes</a> : Tensor.i64,
    <a href="#fld-fitted_classifier.predict">predict</a> : Tensor.f64 -&gt; Tensor.i64,
    <a href="#fld-fitted_classifier.predictproba">predictProba</a> : (Tensor.f64 -&gt; Tensor.f64) option,
    <a href="#fld-fitted_classifier.decisionfunction">decisionFunction</a> : (Tensor.f64 -&gt; Tensor.f64) option
  }
  type <a href="#type-classifier_spec">classifier_spec</a> = {
    <a href="#fld-classifier_spec.name">name</a> : string,
    <a href="#fld-classifier_spec.fit">fit</a> : Tensor.f64 * Tensor.i64 * Tensor.f64 option -&gt; fitted_classifier
  }
  type <a href="#type-fitted_regressor">fitted_regressor</a> = {
    <a href="#fld-fitted_regressor.name">name</a> : string,
    <a href="#fld-fitted_regressor.predict">predict</a> : Tensor.f64 -&gt; Tensor.f64
  }
  type <a href="#type-regressor_spec">regressor_spec</a> = {
    <a href="#fld-regressor_spec.name">name</a> : string,
    <a href="#fld-regressor_spec.fit">fit</a> : Tensor.f64 * Tensor.f64 * Tensor.f64 option -&gt; fitted_regressor
  }
  type <a href="#type-fitted_clusterer">fitted_clusterer</a> = {
    <a href="#fld-fitted_clusterer.name">name</a> : string,
    <a href="#fld-fitted_clusterer.labels">labels</a> : Tensor.i64,
    <a href="#fld-fitted_clusterer.predict">predict</a> : (Tensor.f64 -&gt; Tensor.i64) option
  }
  type <a href="#type-clusterer_spec">clusterer_spec</a> = {
    <a href="#fld-clusterer_spec.name">name</a> : string,
    <a href="#fld-clusterer_spec.fit">fit</a> : Tensor.f64 -&gt; fitted_clusterer
  }
  type <a href="#type-fitted_anomaly">fitted_anomaly</a> = {
    <a href="#fld-fitted_anomaly.name">name</a> : string,
    <a href="#fld-fitted_anomaly.decisionfunction">decisionFunction</a> : Tensor.f64 -&gt; Tensor.f64,
    <a href="#fld-fitted_anomaly.predict">predict</a> : Tensor.f64 -&gt; Tensor.i64
  }
  type <a href="#type-anomaly_spec">anomaly_spec</a> = {
    <a href="#fld-anomaly_spec.name">name</a> : string,
    <a href="#fld-anomaly_spec.fit">fit</a> : Tensor.f64 -&gt; fitted_anomaly
  }
  datatype <a href="#type-voting_mode">voting_mode</a> =
      <a href="#con-hardvote">HardVote</a>
    | <a href="#con-softvote">SoftVote</a>
  val <a href="#val-pipelineclassifier">pipelineClassifier</a> : transformer_spec list * classifier_spec -&gt; classifier_spec
  val <a href="#val-pipelineregressor">pipelineRegressor</a> : transformer_spec list * regressor_spec -&gt; regressor_spec
  val <a href="#val-pipelinetransformer">pipelineTransformer</a> : transformer_spec list -&gt; transformer_spec
  val <a href="#val-pipelineclusterer">pipelineClusterer</a> : transformer_spec list * clusterer_spec -&gt; clusterer_spec
  val <a href="#val-featureunion">featureUnion</a> : transformer_spec list -&gt; transformer_spec
  val <a href="#val-columntransformer">columnTransformer</a> : {
    <a href="#fld-columntransformer.transformers">transformers</a> : (string * int list * transformer_spec) list,
    <a href="#fld-columntransformer.remainder">remainder</a> : string
  } -&gt; transformer_spec
  val <a href="#val-transformedtargetregressor">transformedTargetRegressor</a> : {
    <a href="#fld-transformedtargetregressor.regressor">regressor</a> : regressor_spec,
    <a href="#fld-transformedtargetregressor.func">func</a> : Tensor.f64 -&gt; Tensor.f64,
    <a href="#fld-transformedtargetregressor.inversefunc">inverseFunc</a> : Tensor.f64 -&gt; Tensor.f64
  } -&gt; regressor_spec
  val <a href="#val-onevsrestclassifier">oneVsRestClassifier</a> : classifier_spec -&gt; classifier_spec
  val <a href="#val-onevsoneclassifier">oneVsOneClassifier</a> : classifier_spec -&gt; classifier_spec
  val <a href="#val-outputcodeclassifier">outputCodeClassifier</a> : {<a href="#fld-outputcodeclassifier.estimator">estimator</a> : classifier_spec, <a href="#fld-outputcodeclassifier.codesize">codeSize</a> : real, <a href="#fld-outputcodeclassifier.seed">seed</a> : Word64.word} -&gt; classifier_spec
  val <a href="#val-multioutputregressor">multiOutputRegressor</a> : regressor_spec -&gt; {<a href="#fld-multioutputregressor.fit">fit</a> : Tensor.f64 * Tensor.f64 -&gt; {predict : Tensor.f64 -&gt; Tensor.f64}}
  val <a href="#val-multioutputclassifier">multiOutputClassifier</a> : classifier_spec -&gt; {<a href="#fld-multioutputclassifier.fit">fit</a> : Tensor.f64 * Tensor.i64 -&gt; {predict : Tensor.f64 -&gt; Tensor.i64}}
  val <a href="#val-classifierchain">classifierChain</a> : {<a href="#fld-classifierchain.estimator">estimator</a> : classifier_spec, <a href="#fld-classifierchain.order">order</a> : int list option, <a href="#fld-classifierchain.seed">seed</a> : Word64.word}
                        -&gt; {fit : Tensor.f64 * Tensor.i64 -&gt; {predict : Tensor.f64 -&gt; Tensor.i64}}
  val <a href="#val-votingclassifier">votingClassifier</a> : {<a href="#fld-votingclassifier.estimators">estimators</a> : classifier_spec list, <a href="#fld-votingclassifier.voting">voting</a> : voting_mode, <a href="#fld-votingclassifier.weights">weights</a> : real list option} -&gt; classifier_spec
  val <a href="#val-votingregressor">votingRegressor</a> : {<a href="#fld-votingregressor.estimators">estimators</a> : regressor_spec list, <a href="#fld-votingregressor.weights">weights</a> : real list option} -&gt; regressor_spec
  val <a href="#val-stackingclassifier">stackingClassifier</a> : {<a href="#fld-stackingclassifier.estimators">estimators</a> : classifier_spec list, <a href="#fld-stackingclassifier.finalestimator">finalEstimator</a> : classifier_spec, <a href="#fld-stackingclassifier.cvfolds">cvFolds</a> : int, <a href="#fld-stackingclassifier.passthrough">passthrough</a> : bool, <a href="#fld-stackingclassifier.seed">seed</a> : Word64.word} -&gt; classifier_spec
  val <a href="#val-stackingregressor">stackingRegressor</a> : {<a href="#fld-stackingregressor.estimators">estimators</a> : regressor_spec list, <a href="#fld-stackingregressor.finalestimator">finalEstimator</a> : regressor_spec, <a href="#fld-stackingregressor.cvfolds">cvFolds</a> : int, <a href="#fld-stackingregressor.passthrough">passthrough</a> : bool, <a href="#fld-stackingregressor.seed">seed</a> : Word64.word} -&gt; regressor_spec
  val <a href="#val-baggingclassifier">baggingClassifier</a> : {<a href="#fld-baggingclassifier.estimator">estimator</a> : classifier_spec, <a href="#fld-baggingclassifier.nestimators">nEstimators</a> : int, <a href="#fld-baggingclassifier.maxsamples">maxSamples</a> : real, <a href="#fld-baggingclassifier.maxfeatures">maxFeatures</a> : real, <a href="#fld-baggingclassifier.bootstrap">bootstrap</a> : bool, <a href="#fld-baggingclassifier.seed">seed</a> : Word64.word} -&gt; classifier_spec
  val <a href="#val-baggingregressor">baggingRegressor</a> : {<a href="#fld-baggingregressor.estimator">estimator</a> : regressor_spec, <a href="#fld-baggingregressor.nestimators">nEstimators</a> : int, <a href="#fld-baggingregressor.maxsamples">maxSamples</a> : real, <a href="#fld-baggingregressor.maxfeatures">maxFeatures</a> : real, <a href="#fld-baggingregressor.bootstrap">bootstrap</a> : bool, <a href="#fld-baggingregressor.seed">seed</a> : Word64.word} -&gt; regressor_spec
end
</pre>

### <a name="type-fitted_transformer"></a>`fitted_transformer`

```sml
type fitted_transformer = {
  name : string,
  transform : Tensor.f64 -> Tensor.f64,
  inverseTransform : (Tensor.f64 -> Tensor.f64) option
}
```

Fitted data transformer producing feature matrices and optional inverses.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitted_transformer.name"></a>`name` | `string` |  |
| <a name="fld-fitted_transformer.transform"></a>`transform` | `Tensor.f64 -> Tensor.f64` |  |
| <a name="fld-fitted_transformer.inversetransform"></a>`inverseTransform` | `(Tensor.f64 -> Tensor.f64) option` |  |

### <a name="type-transformer_spec"></a>`transformer_spec`

```sml
type transformer_spec = {
  name : string,
  fit : Tensor.f64 * Tensor.i64 option * Tensor.f64 option -> fitted_transformer
}
```

Unfitted data transformer specification.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-transformer_spec.name"></a>`name` | `string` |  |
| <a name="fld-transformer_spec.fit"></a>`fit` | `Tensor.f64 * Tensor.i64 option * Tensor.f64 option -> fitted_transformer` |  |

### <a name="type-fitted_classifier"></a>`fitted_classifier`

```sml
type fitted_classifier = {
  name : string,
  classes : Tensor.i64,
  predict : Tensor.f64 -> Tensor.i64,
  predictProba : (Tensor.f64 -> Tensor.f64) option,
  decisionFunction : (Tensor.f64 -> Tensor.f64) option
}
```

Fitted classifier exposing class labels, predictions, and optional scores.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitted_classifier.name"></a>`name` | `string` |  |
| <a name="fld-fitted_classifier.classes"></a>`classes` | `Tensor.i64` |  |
| <a name="fld-fitted_classifier.predict"></a>`predict` | `Tensor.f64 -> Tensor.i64` |  |
| <a name="fld-fitted_classifier.predictproba"></a>`predictProba` | `(Tensor.f64 -> Tensor.f64) option` |  |
| <a name="fld-fitted_classifier.decisionfunction"></a>`decisionFunction` | `(Tensor.f64 -> Tensor.f64) option` |  |

### <a name="type-classifier_spec"></a>`classifier_spec`

```sml
type classifier_spec = {
  name : string,
  fit : Tensor.f64 * Tensor.i64 * Tensor.f64 option -> fitted_classifier
}
```

Unfitted classifier specification.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-classifier_spec.name"></a>`name` | `string` |  |
| <a name="fld-classifier_spec.fit"></a>`fit` | `Tensor.f64 * Tensor.i64 * Tensor.f64 option -> fitted_classifier` |  |

### <a name="type-fitted_regressor"></a>`fitted_regressor`

```sml
type fitted_regressor = {
  name : string,
  predict : Tensor.f64 -> Tensor.f64
}
```

Fitted regressor predicting continuous 1-D targets.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitted_regressor.name"></a>`name` | `string` |  |
| <a name="fld-fitted_regressor.predict"></a>`predict` | `Tensor.f64 -> Tensor.f64` |  |

### <a name="type-regressor_spec"></a>`regressor_spec`

```sml
type regressor_spec = {
  name : string,
  fit : Tensor.f64 * Tensor.f64 * Tensor.f64 option -> fitted_regressor
}
```

Unfitted regressor specification.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-regressor_spec.name"></a>`name` | `string` |  |
| <a name="fld-regressor_spec.fit"></a>`fit` | `Tensor.f64 * Tensor.f64 * Tensor.f64 option -> fitted_regressor` |  |

### <a name="type-fitted_clusterer"></a>`fitted_clusterer`

```sml
type fitted_clusterer = {
  name : string,
  labels : Tensor.i64,
  predict : (Tensor.f64 -> Tensor.i64) option
}
```

Fitted clusterer exposing training cluster labels and optional out-of-sample predictor.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitted_clusterer.name"></a>`name` | `string` |  |
| <a name="fld-fitted_clusterer.labels"></a>`labels` | `Tensor.i64` |  |
| <a name="fld-fitted_clusterer.predict"></a>`predict` | `(Tensor.f64 -> Tensor.i64) option` |  |

### <a name="type-clusterer_spec"></a>`clusterer_spec`

```sml
type clusterer_spec = {
  name : string,
  fit : Tensor.f64 -> fitted_clusterer
}
```

Unfitted clusterer specification.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-clusterer_spec.name"></a>`name` | `string` |  |
| <a name="fld-clusterer_spec.fit"></a>`fit` | `Tensor.f64 -> fitted_clusterer` |  |

### <a name="type-fitted_anomaly"></a>`fitted_anomaly`

```sml
type fitted_anomaly = {
  name : string,
  decisionFunction : Tensor.f64 -> Tensor.f64,
  predict : Tensor.f64 -> Tensor.i64
}
```

Fitted anomaly detector scoring samples (`+1` inlier, `-1` outlier).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitted_anomaly.name"></a>`name` | `string` |  |
| <a name="fld-fitted_anomaly.decisionfunction"></a>`decisionFunction` | `Tensor.f64 -> Tensor.f64` |  |
| <a name="fld-fitted_anomaly.predict"></a>`predict` | `Tensor.f64 -> Tensor.i64` |  |

### <a name="type-anomaly_spec"></a>`anomaly_spec`

```sml
type anomaly_spec = {
  name : string,
  fit : Tensor.f64 -> fitted_anomaly
}
```

Unfitted anomaly detector specification.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-anomaly_spec.name"></a>`name` | `string` |  |
| <a name="fld-anomaly_spec.fit"></a>`fit` | `Tensor.f64 -> fitted_anomaly` |  |

### <a name="type-voting_mode"></a>`voting_mode`

```sml
datatype voting_mode =
    HardVote
  | SoftVote
```

Voting aggregation mode for [`votingClassifier`](#val-votingclassifier).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-hardvote"></a>`HardVote` |  | Weighted majority vote over predicted class labels. |
| <a name="con-softvote"></a>`SoftVote` |  | Weighted argmax over averaged predicted class probabilities. |

## Pipelines, Unions, Column &amp; Target Transforms

### <a name="val-pipelineclassifier"></a>`pipelineClassifier`

```sml
val pipelineClassifier : transformer_spec list * classifier_spec -> classifier_spec
```

`pipelineClassifier (stages, final)` chains transformers `stages` into classifier `final`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) if any stage or final estimator fails during fitting or prediction.

### <a name="val-pipelineregressor"></a>`pipelineRegressor`

```sml
val pipelineRegressor : transformer_spec list * regressor_spec -> regressor_spec
```

`pipelineRegressor (stages, final)` chains transformers `stages` into regressor `final`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) if any stage or final estimator fails during fitting or prediction.

### <a name="val-pipelinetransformer"></a>`pipelineTransformer`

```sml
val pipelineTransformer : transformer_spec list -> transformer_spec
```

`pipelineTransformer stages` chains transformers `stages` sequentially into one transformer.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) if any stage fails during fitting or transformation.

### <a name="val-pipelineclusterer"></a>`pipelineClusterer`

```sml
val pipelineClusterer : transformer_spec list * clusterer_spec -> clusterer_spec
```

`pipelineClusterer (stages, final)` chains transformers `stages` into clusterer `final`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) if any stage or clusterer fails during fitting or prediction.

### <a name="val-featureunion"></a>`featureUnion`

```sml
val featureUnion : transformer_spec list -> transformer_spec
```

`featureUnion transformers` fits `transformers` independently and concatenates outputs horizontally.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) if `transformers` is empty or outputs have mismatched row counts.

### <a name="val-columntransformer"></a>`columnTransformer`

```sml
val columnTransformer : {
  transformers : (string * int list * transformer_spec) list,
  remainder : string
} -> transformer_spec
```

`columnTransformer {transformers, remainder}` applies per-column-subset transformers (`remainder` is `"drop"` or `"passthrough"`).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `remainder`, out-of-range column indices, or empty output.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-columntransformer.transformers"></a>`transformers` | `(string * int list * transformer_spec) list` |  |
| <a name="fld-columntransformer.remainder"></a>`remainder` | `string` |  |

### <a name="val-transformedtargetregressor"></a>`transformedTargetRegressor`

```sml
val transformedTargetRegressor : {
  regressor : regressor_spec,
  func : Tensor.f64 -> Tensor.f64,
  inverseFunc : Tensor.f64 -> Tensor.f64
} -> regressor_spec
```

`transformedTargetRegressor {regressor, func, inverseFunc}` fits `regressor` on `func y` and maps predictions via `inverseFunc`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) if transformed targets are invalid or fitting fails.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-transformedtargetregressor.regressor"></a>`regressor` | `regressor_spec` |  |
| <a name="fld-transformedtargetregressor.func"></a>`func` | `Tensor.f64 -> Tensor.f64` |  |
| <a name="fld-transformedtargetregressor.inversefunc"></a>`inverseFunc` | `Tensor.f64 -> Tensor.f64` |  |

## Multi-Class, Multi-Output &amp; Ensemble Meta-Estimators

### <a name="val-onevsrestclassifier"></a>`oneVsRestClassifier`

```sml
val oneVsRestClassifier : classifier_spec -> classifier_spec
```

`oneVsRestClassifier est` wraps binary classifier `est` for multiclass classification via one-vs-rest reduction.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid labels or base estimator failure.

### <a name="val-onevsoneclassifier"></a>`oneVsOneClassifier`

```sml
val oneVsOneClassifier : classifier_spec -> classifier_spec
```

`oneVsOneClassifier est` wraps binary classifier `est` for multiclass classification via all-pairs voting.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid labels or base estimator failure.

### <a name="val-outputcodeclassifier"></a>`outputCodeClassifier`

```sml
val outputCodeClassifier : {estimator : classifier_spec, codeSize : real, seed : Word64.word} -> classifier_spec
```

`outputCodeClassifier {estimator, codeSize, seed}` solves multiclass classification via error-correcting output codes.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on non-positive `codeSize`, fewer than 2 classes, or estimator failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-outputcodeclassifier.estimator"></a>`estimator` | `classifier_spec` |  |
| <a name="fld-outputcodeclassifier.codesize"></a>`codeSize` | `real` |  |
| <a name="fld-outputcodeclassifier.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-multioutputregressor"></a>`multiOutputRegressor`

```sml
val multiOutputRegressor : regressor_spec -> {fit : Tensor.f64 * Tensor.f64 -> {predict : Tensor.f64 -> Tensor.f64}}
```

`multiOutputRegressor est` fits one independent regressor `est` per target column of 2-D `y`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid 2-D targets or base estimator failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-multioutputregressor.fit"></a>`fit` | `Tensor.f64 * Tensor.f64 -> {predict : Tensor.f64 -> Tensor.f64}` |  |

### <a name="val-multioutputclassifier"></a>`multiOutputClassifier`

```sml
val multiOutputClassifier : classifier_spec -> {fit : Tensor.f64 * Tensor.i64 -> {predict : Tensor.f64 -> Tensor.i64}}
```

`multiOutputClassifier est` fits one independent classifier `est` per target column of 2-D `y`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid 2-D targets or base estimator failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-multioutputclassifier.fit"></a>`fit` | `Tensor.f64 * Tensor.i64 -> {predict : Tensor.f64 -> Tensor.i64}` |  |

### <a name="val-classifierchain"></a>`classifierChain`

```sml
val classifierChain : {estimator : classifier_spec, order : int list option, seed : Word64.word}
                      -> {fit : Tensor.f64 * Tensor.i64 -> {predict : Tensor.f64 -> Tensor.i64}}
```

`classifierChain {estimator, order, seed}` fits a sequential classifier chain augmenting features with prior targets.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid 2-D targets, invalid `order`, or base estimator failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-classifierchain.estimator"></a>`estimator` | `classifier_spec` |  |
| <a name="fld-classifierchain.order"></a>`order` | `int list option` |  |
| <a name="fld-classifierchain.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-votingclassifier"></a>`votingClassifier`

```sml
val votingClassifier : {estimators : classifier_spec list, voting : voting_mode, weights : real list option} -> classifier_spec
```

`votingClassifier {estimators, voting, weights}` combines `estimators` via [`HardVote`](#con-hardvote) or [`SoftVote`](#con-softvote).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on empty `estimators`, invalid `weights`, or missing `predictProba` in [`SoftVote`](#con-softvote).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-votingclassifier.estimators"></a>`estimators` | `classifier_spec list` |  |
| <a name="fld-votingclassifier.voting"></a>`voting` | `voting_mode` |  |
| <a name="fld-votingclassifier.weights"></a>`weights` | `real list option` |  |

### <a name="val-votingregressor"></a>`votingRegressor`

```sml
val votingRegressor : {estimators : regressor_spec list, weights : real list option} -> regressor_spec
```

`votingRegressor {estimators, weights}` combines `estimators` via weighted prediction averaging.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on empty `estimators` or invalid `weights`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-votingregressor.estimators"></a>`estimators` | `regressor_spec list` |  |
| <a name="fld-votingregressor.weights"></a>`weights` | `real list option` |  |

### <a name="val-stackingclassifier"></a>`stackingClassifier`

```sml
val stackingClassifier : {estimators : classifier_spec list, finalEstimator : classifier_spec, cvFolds : int, passthrough : bool, seed : Word64.word} -> classifier_spec
```

`stackingClassifier {estimators, finalEstimator, cvFolds, passthrough, seed}` stacks out-of-fold base classifier outputs into `finalEstimator`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on empty `estimators`, `cvFolds < 2`, or estimator failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stackingclassifier.estimators"></a>`estimators` | `classifier_spec list` |  |
| <a name="fld-stackingclassifier.finalestimator"></a>`finalEstimator` | `classifier_spec` |  |
| <a name="fld-stackingclassifier.cvfolds"></a>`cvFolds` | `int` |  |
| <a name="fld-stackingclassifier.passthrough"></a>`passthrough` | `bool` |  |
| <a name="fld-stackingclassifier.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-stackingregressor"></a>`stackingRegressor`

```sml
val stackingRegressor : {estimators : regressor_spec list, finalEstimator : regressor_spec, cvFolds : int, passthrough : bool, seed : Word64.word} -> regressor_spec
```

`stackingRegressor {estimators, finalEstimator, cvFolds, passthrough, seed}` stacks out-of-fold base regressor predictions into `finalEstimator`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on empty `estimators`, `cvFolds < 2`, or estimator failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stackingregressor.estimators"></a>`estimators` | `regressor_spec list` |  |
| <a name="fld-stackingregressor.finalestimator"></a>`finalEstimator` | `regressor_spec` |  |
| <a name="fld-stackingregressor.cvfolds"></a>`cvFolds` | `int` |  |
| <a name="fld-stackingregressor.passthrough"></a>`passthrough` | `bool` |  |
| <a name="fld-stackingregressor.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-baggingclassifier"></a>`baggingClassifier`

```sml
val baggingClassifier : {estimator : classifier_spec, nEstimators : int, maxSamples : real, maxFeatures : real, bootstrap : bool, seed : Word64.word} -> classifier_spec
```

`baggingClassifier {estimator, nEstimators, maxSamples, maxFeatures, bootstrap, seed}` builds a bootstrap-aggregated classifier ensemble.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `nEstimators`, `maxSamples`, or `maxFeatures`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-baggingclassifier.estimator"></a>`estimator` | `classifier_spec` |  |
| <a name="fld-baggingclassifier.nestimators"></a>`nEstimators` | `int` |  |
| <a name="fld-baggingclassifier.maxsamples"></a>`maxSamples` | `real` |  |
| <a name="fld-baggingclassifier.maxfeatures"></a>`maxFeatures` | `real` |  |
| <a name="fld-baggingclassifier.bootstrap"></a>`bootstrap` | `bool` |  |
| <a name="fld-baggingclassifier.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-baggingregressor"></a>`baggingRegressor`

```sml
val baggingRegressor : {estimator : regressor_spec, nEstimators : int, maxSamples : real, maxFeatures : real, bootstrap : bool, seed : Word64.word} -> regressor_spec
```

`baggingRegressor {estimator, nEstimators, maxSamples, maxFeatures, bootstrap, seed}` builds a bootstrap-aggregated regressor ensemble.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `nEstimators`, `maxSamples`, or `maxFeatures`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-baggingregressor.estimator"></a>`estimator` | `regressor_spec` |  |
| <a name="fld-baggingregressor.nestimators"></a>`nEstimators` | `int` |  |
| <a name="fld-baggingregressor.maxsamples"></a>`maxSamples` | `real` |  |
| <a name="fld-baggingregressor.maxfeatures"></a>`maxFeatures` | `real` |  |
| <a name="fld-baggingregressor.bootstrap"></a>`bootstrap` | `bool` |  |
| <a name="fld-baggingregressor.seed"></a>`seed` | `Word64.word` |  |

---

<sub>Generated by runedoc from lib/ml/ml\_pipe\_sig.sml; do not edit.</sub>
