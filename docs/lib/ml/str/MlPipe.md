# structure MlPipe

[Classical machine learning](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; [Structures](../structures.md) &rsaquo; **MlPipe**

|  |  |
| --- | --- |
| Signature | [`ML_PIPE`](../sig/ML_PIPE.md) |
| Status | required |
| Members | 30 |
| Tests | not listed |
| Source | [lib/ml/ml\_pipe.sml](../../../../lib/ml/ml_pipe.sml) |

## Synopsis

```sml
structure MlPipe :> ML_PIPE
```

First-class open value-level estimator and transformer composition: pipelines,
feature unions, column transformers, target transforms, multiclass/multioutput
wrappers, voting, stacking, and bagging.

## Members

What each means is on [`ML_PIPE`](../sig/ML_PIPE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`anomaly_spec`](../sig/ML_PIPE.md#type-anomaly_spec) | `{fit : real Tensor.t -> fitted_anomaly, name : string}` |
| type | [`classifier_spec`](../sig/ML_PIPE.md#type-classifier_spec) | `{fit : real Tensor.t * Int64.int Tensor.t * real Tensor.t option -> fitted_classifier, name : string}` |
| type | [`clusterer_spec`](../sig/ML_PIPE.md#type-clusterer_spec) | `{fit : real Tensor.t -> fitted_clusterer, name : string}` |
| type | [`fitted_anomaly`](../sig/ML_PIPE.md#type-fitted_anomaly) | `{decisionFunction : real Tensor.t -> real Tensor.t, name : string, predict : real Tensor.t -> Int64.int Tensor.t}` |
| type | [`fitted_classifier`](../sig/ML_PIPE.md#type-fitted_classifier) | `{classes : Int64.int Tensor.t, decisionFunction : (real Tensor.t -> real Tensor.t) option, name : string, predict : real Tensor.t -> Int64.int Tensor.t, predictProba : (real Tensor.t -> real Tensor.t) option}` |
| type | [`fitted_clusterer`](../sig/ML_PIPE.md#type-fitted_clusterer) | `{labels : Int64.int Tensor.t, name : string, predict : (real Tensor.t -> Int64.int Tensor.t) option}` |
| type | [`fitted_regressor`](../sig/ML_PIPE.md#type-fitted_regressor) | `{name : string, predict : real Tensor.t -> real Tensor.t}` |
| type | [`fitted_transformer`](../sig/ML_PIPE.md#type-fitted_transformer) | `{inverseTransform : (real Tensor.t -> real Tensor.t) option, name : string, transform : real Tensor.t -> real Tensor.t}` |
| type | [`regressor_spec`](../sig/ML_PIPE.md#type-regressor_spec) | `{fit : real Tensor.t * real Tensor.t * real Tensor.t option -> fitted_regressor, name : string}` |
| type | [`transformer_spec`](../sig/ML_PIPE.md#type-transformer_spec) | `{fit : real Tensor.t * Int64.int Tensor.t option * real Tensor.t option -> fitted_transformer, name : string}` |
| datatype | [`voting_mode`](../sig/ML_PIPE.md#type-voting_mode) | `HardVote` &#124; `SoftVote` |
| val | [`baggingClassifier`](../sig/ML_PIPE.md#val-baggingclassifier) | `{bootstrap : bool, estimator : classifier_spec, maxFeatures : real, maxSamples : real, nEstimators : int, seed : Word64.word} -> classifier_spec` |
| val | [`baggingRegressor`](../sig/ML_PIPE.md#val-baggingregressor) | `{bootstrap : bool, estimator : regressor_spec, maxFeatures : real, maxSamples : real, nEstimators : int, seed : Word64.word} -> regressor_spec` |
| val | [`classifierChain`](../sig/ML_PIPE.md#val-classifierchain) | `{estimator : classifier_spec, order : int list option, seed : Word64.word} -> {fit : real Tensor.t * Int64.int Tensor.t -> {predict : real Tensor.t -> Int64.int Tensor.t}}` |
| val | [`columnTransformer`](../sig/ML_PIPE.md#val-columntransformer) | `{remainder : string, transformers : (string * int list * transformer_spec) list} -> transformer_spec` |
| val | [`featureUnion`](../sig/ML_PIPE.md#val-featureunion) | `transformer_spec list -> transformer_spec` |
| val | [`multiOutputClassifier`](../sig/ML_PIPE.md#val-multioutputclassifier) | `classifier_spec -> {fit : real Tensor.t * Int64.int Tensor.t -> {predict : real Tensor.t -> Int64.int Tensor.t}}` |
| val | [`multiOutputRegressor`](../sig/ML_PIPE.md#val-multioutputregressor) | `regressor_spec -> {fit : real Tensor.t * real Tensor.t -> {predict : real Tensor.t -> real Tensor.t}}` |
| val | [`oneVsOneClassifier`](../sig/ML_PIPE.md#val-onevsoneclassifier) | `classifier_spec -> classifier_spec` |
| val | [`oneVsRestClassifier`](../sig/ML_PIPE.md#val-onevsrestclassifier) | `classifier_spec -> classifier_spec` |
| val | [`outputCodeClassifier`](../sig/ML_PIPE.md#val-outputcodeclassifier) | `{codeSize : real, estimator : classifier_spec, seed : Word64.word} -> classifier_spec` |
| val | [`pipelineClassifier`](../sig/ML_PIPE.md#val-pipelineclassifier) | `transformer_spec list * classifier_spec -> classifier_spec` |
| val | [`pipelineClusterer`](../sig/ML_PIPE.md#val-pipelineclusterer) | `transformer_spec list * clusterer_spec -> clusterer_spec` |
| val | [`pipelineRegressor`](../sig/ML_PIPE.md#val-pipelineregressor) | `transformer_spec list * regressor_spec -> regressor_spec` |
| val | [`pipelineTransformer`](../sig/ML_PIPE.md#val-pipelinetransformer) | `transformer_spec list -> transformer_spec` |
| val | [`stackingClassifier`](../sig/ML_PIPE.md#val-stackingclassifier) | `{cvFolds : int, estimators : classifier_spec list, finalEstimator : classifier_spec, passthrough : bool, seed : Word64.word} -> classifier_spec` |
| val | [`stackingRegressor`](../sig/ML_PIPE.md#val-stackingregressor) | `{cvFolds : int, estimators : regressor_spec list, finalEstimator : regressor_spec, passthrough : bool, seed : Word64.word} -> regressor_spec` |
| val | [`transformedTargetRegressor`](../sig/ML_PIPE.md#val-transformedtargetregressor) | `{func : real Tensor.t -> real Tensor.t, inverseFunc : real Tensor.t -> real Tensor.t, regressor : regressor_spec} -> regressor_spec` |
| val | [`votingClassifier`](../sig/ML_PIPE.md#val-votingclassifier) | `{estimators : classifier_spec list, voting : voting_mode, weights : real list option} -> classifier_spec` |
| val | [`votingRegressor`](../sig/ML_PIPE.md#val-votingregressor) | `{estimators : regressor_spec list, weights : real list option} -> regressor_spec` |

---

<sub>Generated by runedoc from lib/ml/ml\_pipe.sml; do not edit.</sub>
