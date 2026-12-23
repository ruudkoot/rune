# structure MlAnomaly

[Classical machine learning](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; [Structures](../structures.md) &rsaquo; **MlAnomaly**

|  |  |
| --- | --- |
| Signature | [`ML_ANOMALY`](../sig/ML_ANOMALY.md) |
| Status | required |
| Members | 34 |
| Tests | not listed |
| Source | [lib/ml/ml\_anomaly.sml](../../../../lib/ml/ml_anomaly.sml) |

## Synopsis

```sml
structure MlAnomaly :> ML_ANOMALY
```

Anomaly and outlier detection algorithms: Isolation Forest, Local Outlier
Factor, FastMCD Elliptic Envelope, and One-Class SVM pipeline adapter.

## Members

What each means is on [`ML_ANOMALY`](../sig/ML_ANOMALY.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`elliptic_envelope_config`](../sig/ML_ANOMALY.md#type-elliptic_envelope_config) | `{assumeCentered : bool, contamination : real, seed : Word64.word, supportFraction : real option}` |
| type | [`elliptic_envelope_model`](../sig/ML_ANOMALY.md#type-elliptic_envelope_model) | *a type of its own* |
| type | [`iforest_config`](../sig/ML_ANOMALY.md#type-iforest_config) | `{bootstrap : bool, contamination : real option, maxFeatures : real, maxSamples : int option, nEstimators : int, seed : Word64.word}` |
| type | [`iforest_model`](../sig/ML_ANOMALY.md#type-iforest_model) | *a type of its own* |
| type | [`itree`](../sig/ML_ANOMALY.md#type-itree) | `{maxSamples : int, nodes : itree_node vector}` |
| type | [`itree_node`](../sig/ML_ANOMALY.md#type-itree_node) | `{feature : int, leftChild : int, rightChild : int, size : int, splitVal : real}` |
| type | [`lof_config`](../sig/ML_ANOMALY.md#type-lof_config) | `{algo : MlNeighbors.neighbor_algo, contamination : real option, leafSize : int, metric : MlNeighbors.distance_metric, nNeighbors : int, novelty : bool}` |
| type | [`lof_model`](../sig/ML_ANOMALY.md#type-lof_model) | *a type of its own* |
| val | [`asEllipticEnvelope`](../sig/ML_ANOMALY.md#val-asellipticenvelope) | `elliptic_envelope_config -> {fit : real Tensor.t -> {decisionFunction : real Tensor.t -> real Tensor.t, name : string, predict : real Tensor.t -> Int64.int Tensor.t}, name : string}` |
| val | [`asIForest`](../sig/ML_ANOMALY.md#val-asiforest) | `iforest_config -> {fit : real Tensor.t -> {decisionFunction : real Tensor.t -> real Tensor.t, name : string, predict : real Tensor.t -> Int64.int Tensor.t}, name : string}` |
| val | [`asLof`](../sig/ML_ANOMALY.md#val-aslof) | `lof_config -> {fit : real Tensor.t -> {decisionFunction : real Tensor.t -> real Tensor.t, name : string, predict : real Tensor.t -> Int64.int Tensor.t}, name : string}` |
| val | [`asOneClassSvm`](../sig/ML_ANOMALY.md#val-asoneclasssvm) | `{cacheSizeMb : real, kernel : MlSvm.kernel, maxIter : int, nu : real, shrinking : bool, tol : real} -> {fit : real Tensor.t -> {decisionFunction : real Tensor.t -> real Tensor.t, name : string, predict : real Tensor.t -> Int64.int Tensor.t}, name : string}` |
| val | [`decisionFunctionEllipticEnvelope`](../sig/ML_ANOMALY.md#val-decisionfunctionellipticenvelope) | `elliptic_envelope_model -> real Tensor.t -> real Tensor.t` |
| val | [`decisionFunctionIForest`](../sig/ML_ANOMALY.md#val-decisionfunctioniforest) | `iforest_model -> real Tensor.t -> real Tensor.t` |
| val | [`decisionFunctionLof`](../sig/ML_ANOMALY.md#val-decisionfunctionlof) | `lof_model -> real Tensor.t -> real Tensor.t` |
| val | [`defaultEllipticEnvelopeConfig`](../sig/ML_ANOMALY.md#val-defaultellipticenvelopeconfig) | `elliptic_envelope_config` |
| val | [`defaultIForestConfig`](../sig/ML_ANOMALY.md#val-defaultiforestconfig) | `iforest_config` |
| val | [`defaultLofConfig`](../sig/ML_ANOMALY.md#val-defaultlofconfig) | `lof_config` |
| val | [`ellipticEnvelopeParams`](../sig/ML_ANOMALY.md#val-ellipticenvelopeparams) | `elliptic_envelope_model -> {covariance : real Tensor.t, location : real Tensor.t, offset : real, precision : real Tensor.t, support : bool Tensor.t}` |
| val | [`fitEllipticEnvelope`](../sig/ML_ANOMALY.md#val-fitellipticenvelope) | `elliptic_envelope_config -> real Tensor.t -> elliptic_envelope_model` |
| val | [`fitIForest`](../sig/ML_ANOMALY.md#val-fitiforest) | `iforest_config -> real Tensor.t -> iforest_model` |
| val | [`fitLof`](../sig/ML_ANOMALY.md#val-fitlof) | `lof_config -> real Tensor.t -> lof_model` |
| val | [`fitPredictLof`](../sig/ML_ANOMALY.md#val-fitpredictlof) | `lof_config -> real Tensor.t -> Int64.int Tensor.t` |
| val | [`fromEllipticEnvelopeSpec`](../sig/ML_ANOMALY.md#val-fromellipticenvelopespec) | `{covariance : real Tensor.t, location : real Tensor.t, offset : real, precision : real Tensor.t, support : bool Tensor.t} -> elliptic_envelope_model` |
| val | [`fromIForestSpec`](../sig/ML_ANOMALY.md#val-fromiforestspec) | `{maxSamples : int, nFeatures : int, offset : real, trees : itree vector} -> iforest_model` |
| val | [`iforestTrees`](../sig/ML_ANOMALY.md#val-iforesttrees) | `iforest_model -> {maxSamples : int, nFeatures : int, offset : real, trees : itree vector}` |
| val | [`mahalanobisEllipticEnvelope`](../sig/ML_ANOMALY.md#val-mahalanobisellipticenvelope) | `elliptic_envelope_model -> real Tensor.t -> real Tensor.t` |
| val | [`negativeOutlierFactor`](../sig/ML_ANOMALY.md#val-negativeoutlierfactor) | `lof_model -> real Tensor.t` |
| val | [`predictEllipticEnvelope`](../sig/ML_ANOMALY.md#val-predictellipticenvelope) | `elliptic_envelope_model -> real Tensor.t -> Int64.int Tensor.t` |
| val | [`predictIForest`](../sig/ML_ANOMALY.md#val-predictiforest) | `iforest_model -> real Tensor.t -> Int64.int Tensor.t` |
| val | [`predictLof`](../sig/ML_ANOMALY.md#val-predictlof) | `lof_model -> real Tensor.t -> Int64.int Tensor.t` |
| val | [`scoreSamplesEllipticEnvelope`](../sig/ML_ANOMALY.md#val-scoresamplesellipticenvelope) | `elliptic_envelope_model -> real Tensor.t -> real Tensor.t` |
| val | [`scoreSamplesIForest`](../sig/ML_ANOMALY.md#val-scoresamplesiforest) | `iforest_model -> real Tensor.t -> real Tensor.t` |
| val | [`scoreSamplesLof`](../sig/ML_ANOMALY.md#val-scoresampleslof) | `lof_model -> real Tensor.t -> real Tensor.t` |

---

<sub>Generated by runedoc from lib/ml/ml\_anomaly.sml; do not edit.</sub>
