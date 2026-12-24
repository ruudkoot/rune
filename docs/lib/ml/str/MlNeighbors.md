# structure MlNeighbors

[Classical machine learning](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; [Structures](../structures.md) &rsaquo; **MlNeighbors**

|  |  |
| --- | --- |
| Signature | [`ML_NEIGHBORS`](../sig/ML_NEIGHBORS.md) |
| Status | required |
| Members | 36 |
| Tests | not listed |
| Source | [lib/ml/ml\_neighbors.sml](../../../../lib/ml/ml_neighbors.sml) |

## Synopsis

```sml
structure MlNeighbors :> ML_NEIGHBORS
```

Spatial neighbor search indexes ([`Brute`](../sig/ML_NEIGHBORS.md#con-brute), [`KdTree`](../sig/ML_NEIGHBORS.md#con-kdtree), [`BallTree`](../sig/ML_NEIGHBORS.md#con-balltree)) across dense
and sparse designs, k-NN and radius classifiers/regressors, and Nearest
Centroid with optional shrinkage.

## Members

What each means is on [`ML_NEIGHBORS`](../sig/ML_NEIGHBORS.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`distance_metric`](../sig/ML_NEIGHBORS.md#type-distance_metric) | `MetricEuclidean` &#124; `MetricSqEuclidean` &#124; `MetricManhattan` &#124; `MetricChebyshev` &#124; `MetricMinkowski` &#124; `MetricCosine` &#124; `MetricMahalanobis` &#124; `MetricHaversine` &#124; `MetricCustom` |
| type | [`index`](../sig/ML_NEIGHBORS.md#type-index) | *a type of its own* |
| type | [`index_config`](../sig/ML_NEIGHBORS.md#type-index_config) | `{algo : neighbor_algo, leafSize : int, metric : distance_metric}` |
| type | [`knn_classifier`](../sig/ML_NEIGHBORS.md#type-knn_classifier) | *a type of its own* |
| type | [`knn_config`](../sig/ML_NEIGHBORS.md#type-knn_config) | `{algo : neighbor_algo, leafSize : int, metric : distance_metric, nNeighbors : int, weights : weight_mode}` |
| type | [`knn_regressor`](../sig/ML_NEIGHBORS.md#type-knn_regressor) | *a type of its own* |
| type | [`nearest_centroid`](../sig/ML_NEIGHBORS.md#type-nearest_centroid) | *a type of its own* |
| datatype | [`neighbor_algo`](../sig/ML_NEIGHBORS.md#type-neighbor_algo) | `AutoAlgo` &#124; `Brute` &#124; `KdTree` &#124; `BallTree` |
| type | [`radius_classifier`](../sig/ML_NEIGHBORS.md#type-radius_classifier) | *a type of its own* |
| type | [`radius_config`](../sig/ML_NEIGHBORS.md#type-radius_config) | `{algo : neighbor_algo, leafSize : int, metric : distance_metric, outlierLabel : Int64.int option, radius : real, weights : weight_mode}` |
| type | [`radius_regressor`](../sig/ML_NEIGHBORS.md#type-radius_regressor) | *a type of its own* |
| datatype | [`weight_mode`](../sig/ML_NEIGHBORS.md#type-weight_mode) | `UniformWeights` &#124; `DistanceWeights` |
| val | [`asKnnClassifier`](../sig/ML_NEIGHBORS.md#val-asknnclassifier) | `knn_config -> {fit : real Tensor.t * Int64.int Tensor.t * real Tensor.t option -> {classes : Int64.int Tensor.t, decisionFunction : (real Tensor.t -> real Tensor.t) option, name : string, predict : real Tensor.t -> Int64.int Tensor.t, predictProba : (real Tensor.t -> real Tensor.t) option}, name : string}` |
| val | [`asKnnRegressor`](../sig/ML_NEIGHBORS.md#val-asknnregressor) | `knn_config -> {fit : real Tensor.t * real Tensor.t * real Tensor.t option -> {name : string, predict : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`asNearestCentroid`](../sig/ML_NEIGHBORS.md#val-asnearestcentroid) | `{metric : distance_metric, shrinkThreshold : real option} -> {fit : real Tensor.t * Int64.int Tensor.t * real Tensor.t option -> {classes : Int64.int Tensor.t, decisionFunction : (real Tensor.t -> real Tensor.t) option, name : string, predict : real Tensor.t -> Int64.int Tensor.t, predictProba : (real Tensor.t -> real Tensor.t) option}, name : string}` |
| val | [`asRadiusClassifier`](../sig/ML_NEIGHBORS.md#val-asradiusclassifier) | `radius_config -> {fit : real Tensor.t * Int64.int Tensor.t * real Tensor.t option -> {classes : Int64.int Tensor.t, decisionFunction : (real Tensor.t -> real Tensor.t) option, name : string, predict : real Tensor.t -> Int64.int Tensor.t, predictProba : (real Tensor.t -> real Tensor.t) option}, name : string}` |
| val | [`asRadiusRegressor`](../sig/ML_NEIGHBORS.md#val-asradiusregressor) | `radius_config -> {fit : real Tensor.t * real Tensor.t * real Tensor.t option -> {name : string, predict : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`centroids`](../sig/ML_NEIGHBORS.md#val-centroids) | `nearest_centroid -> {centroids : real Tensor.t, classes : Int64.int Tensor.t}` |
| val | [`defaultIndexConfig`](../sig/ML_NEIGHBORS.md#val-defaultindexconfig) | `index_config` |
| val | [`defaultKnnConfig`](../sig/ML_NEIGHBORS.md#val-defaultknnconfig) | `knn_config` |
| val | [`defaultRadiusConfig`](../sig/ML_NEIGHBORS.md#val-defaultradiusconfig) | `radius_config` |
| val | [`fitIndex`](../sig/ML_NEIGHBORS.md#val-fitindex) | `index_config -> MlMatrix.design -> index` |
| val | [`fitKnnClassifier`](../sig/ML_NEIGHBORS.md#val-fitknnclassifier) | `knn_config -> real Tensor.t * Int64.int Tensor.t -> knn_classifier` |
| val | [`fitKnnRegressor`](../sig/ML_NEIGHBORS.md#val-fitknnregressor) | `knn_config -> real Tensor.t * real Tensor.t -> knn_regressor` |
| val | [`fitNearestCentroid`](../sig/ML_NEIGHBORS.md#val-fitnearestcentroid) | `{metric : distance_metric, shrinkThreshold : real option} -> real Tensor.t * Int64.int Tensor.t -> nearest_centroid` |
| val | [`fitRadiusClassifier`](../sig/ML_NEIGHBORS.md#val-fitradiusclassifier) | `radius_config -> real Tensor.t * Int64.int Tensor.t -> radius_classifier` |
| val | [`fitRadiusRegressor`](../sig/ML_NEIGHBORS.md#val-fitradiusregressor) | `radius_config -> real Tensor.t * real Tensor.t -> radius_regressor` |
| val | [`kneighbors`](../sig/ML_NEIGHBORS.md#val-kneighbors) | `index -> {nNeighbors : int, x : MlMatrix.design} -> {distances : real Tensor.t, indices : Int64.int Tensor.t}` |
| val | [`kneighborsGraph`](../sig/ML_NEIGHBORS.md#val-kneighborsgraph) | `index -> {mode : string, nNeighbors : int, x : MlMatrix.design} -> SparseLinAlg.csr_mat` |
| val | [`predictKnnClassifier`](../sig/ML_NEIGHBORS.md#val-predictknnclassifier) | `knn_classifier -> real Tensor.t -> Int64.int Tensor.t` |
| val | [`predictKnnRegressor`](../sig/ML_NEIGHBORS.md#val-predictknnregressor) | `knn_regressor -> real Tensor.t -> real Tensor.t` |
| val | [`predictNearestCentroid`](../sig/ML_NEIGHBORS.md#val-predictnearestcentroid) | `nearest_centroid -> real Tensor.t -> Int64.int Tensor.t` |
| val | [`predictProbaKnn`](../sig/ML_NEIGHBORS.md#val-predictprobaknn) | `knn_classifier -> real Tensor.t -> real Tensor.t` |
| val | [`predictRadiusClassifier`](../sig/ML_NEIGHBORS.md#val-predictradiusclassifier) | `radius_classifier -> real Tensor.t -> Int64.int Tensor.t` |
| val | [`predictRadiusRegressor`](../sig/ML_NEIGHBORS.md#val-predictradiusregressor) | `radius_regressor -> real Tensor.t -> real Tensor.t` |
| val | [`radiusNeighbors`](../sig/ML_NEIGHBORS.md#val-radiusneighbors) | `index -> {radius : real, x : MlMatrix.design} -> {distances : real Tensor.t vector, indices : Int64.int Tensor.t vector}` |

---

<sub>Generated by runedoc from lib/ml/ml\_neighbors.sml; do not edit.</sub>
