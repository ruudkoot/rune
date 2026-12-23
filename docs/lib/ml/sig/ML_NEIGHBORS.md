# signature ML_NEIGHBORS

[Classical machine learning](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **ML_NEIGHBORS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 36 of 36 entries documented |
| Tests | not listed |
| Source | [lib/ml/ml\_neighbors\_sig.sml](../../../../lib/ml/ml_neighbors_sig.sml) |

## Synopsis

```sml
signature ML_NEIGHBORS
structure MlNeighbors :> ML_NEIGHBORS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MlNeighbors`](../str/MlNeighbors.md) | Spatial neighbor search indexes ([`Brute`](#con-brute), [`KdTree`](#con-kdtree), [`BallTree`](#con-balltree)) across dense and sparse designs, k-NN and radius classifiers/regressors, and Nearest Centroid with optional shrinkage. | [lib/ml/ml\_neighbors.sml](../../../../lib/ml/ml_neighbors.sml) |

Spatial neighbor search indexes ([`Brute`](#con-brute), [`KdTree`](#con-kdtree), [`BallTree`](#con-balltree)) across dense
and sparse designs, k-NN and radius classifiers/regressors, and Nearest
Centroid with optional shrinkage.

External equivalents: scikit-learn sklearn.neighbors (`NearestNeighbors`,
`KNeighborsClassifier`, `KNeighborsRegressor`, `RadiusNeighborsClassifier`,
`RadiusNeighborsRegressor`, `NearestCentroid`, `KDTree`, [`BallTree`](#con-balltree)),
SciPy scipy.spatial.cKDTree, Julia NearestNeighbors.jl.

## Contents

[Spatial Indexes &amp; Graph Construction](#spatial-indexes--graph-construction) &middot;
[k-Nearest Neighbors Estimators](#k-nearest-neighbors-estimators) &middot;
[Radius Neighbors Estimators](#radius-neighbors-estimators) &middot;
[Nearest Centroid Classifier](#nearest-centroid-classifier) &middot;
[MlPipe Adapters](#mlpipe-adapters)

## Interface

<pre>
signature ML_NEIGHBORS =
sig
  datatype <a href="#type-neighbor_algo">neighbor_algo</a> =
      <a href="#con-autoalgo">AutoAlgo</a>
    | <a href="#con-brute">Brute</a>
    | <a href="#con-kdtree">KdTree</a>
    | <a href="#con-balltree">BallTree</a>
  datatype <a href="#type-distance_metric">distance_metric</a> =
      <a href="#con-metriceuclidean">MetricEuclidean</a>
    | <a href="#con-metricsqeuclidean">MetricSqEuclidean</a>
    | <a href="#con-metricmanhattan">MetricManhattan</a>
    | <a href="#con-metricchebyshev">MetricChebyshev</a>
    | <a href="#con-metricminkowski">MetricMinkowski</a> of real
    | <a href="#con-metriccosine">MetricCosine</a>
    | <a href="#con-metricmahalanobis">MetricMahalanobis</a> of Tensor.f64
    | <a href="#con-metrichaversine">MetricHaversine</a>
    | <a href="#con-metriccustom">MetricCustom</a> of (Tensor.f64 * Tensor.f64 -&gt; real)
  datatype <a href="#type-weight_mode">weight_mode</a> =
      <a href="#con-uniformweights">UniformWeights</a>
    | <a href="#con-distanceweights">DistanceWeights</a>
  type <a href="#type-index">index</a>
  type <a href="#type-knn_classifier">knn_classifier</a>
  type <a href="#type-knn_regressor">knn_regressor</a>
  type <a href="#type-radius_classifier">radius_classifier</a>
  type <a href="#type-radius_regressor">radius_regressor</a>
  type <a href="#type-nearest_centroid">nearest_centroid</a>
  type <a href="#type-index_config">index_config</a> = {
    <a href="#fld-index_config.algo">algo</a> : neighbor_algo,
    <a href="#fld-index_config.metric">metric</a> : distance_metric,
    <a href="#fld-index_config.leafsize">leafSize</a> : int
  }
  type <a href="#type-knn_config">knn_config</a> = {
    <a href="#fld-knn_config.nneighbors">nNeighbors</a> : int,
    <a href="#fld-knn_config.weights">weights</a> : weight_mode,
    <a href="#fld-knn_config.algo">algo</a> : neighbor_algo,
    <a href="#fld-knn_config.metric">metric</a> : distance_metric,
    <a href="#fld-knn_config.leafsize">leafSize</a> : int
  }
  type <a href="#type-radius_config">radius_config</a> = {
    <a href="#fld-radius_config.radius">radius</a> : real,
    <a href="#fld-radius_config.weights">weights</a> : weight_mode,
    <a href="#fld-radius_config.algo">algo</a> : neighbor_algo,
    <a href="#fld-radius_config.metric">metric</a> : distance_metric,
    <a href="#fld-radius_config.leafsize">leafSize</a> : int,
    <a href="#fld-radius_config.outlierlabel">outlierLabel</a> : Int64.int option
  }
  val <a href="#val-defaultindexconfig">defaultIndexConfig</a> : index_config
  val <a href="#val-defaultknnconfig">defaultKnnConfig</a> : knn_config
  val <a href="#val-defaultradiusconfig">defaultRadiusConfig</a> : radius_config
  val <a href="#val-fitindex">fitIndex</a> : index_config -&gt; MlMatrix.design -&gt; index
  val <a href="#val-kneighbors">kneighbors</a> : index -&gt; {<a href="#fld-kneighbors.x">x</a> : MlMatrix.design, <a href="#fld-kneighbors.nneighbors">nNeighbors</a> : int} -&gt; {distances : Tensor.f64, indices : Tensor.i64}
  val <a href="#val-radiusneighbors">radiusNeighbors</a> : index -&gt; {<a href="#fld-radiusneighbors.x">x</a> : MlMatrix.design, <a href="#fld-radiusneighbors.radius">radius</a> : real} -&gt; {distances : Tensor.f64 vector, indices : Tensor.i64 vector}
  val <a href="#val-kneighborsgraph">kneighborsGraph</a> : index -&gt; {<a href="#fld-kneighborsgraph.x">x</a> : MlMatrix.design, <a href="#fld-kneighborsgraph.nneighbors">nNeighbors</a> : int, <a href="#fld-kneighborsgraph.mode">mode</a> : string} -&gt; SparseLinAlg.csr_mat
  val <a href="#val-fitknnclassifier">fitKnnClassifier</a> : knn_config -&gt; Tensor.f64 * Tensor.i64 -&gt; knn_classifier
  val <a href="#val-predictknnclassifier">predictKnnClassifier</a> : knn_classifier -&gt; Tensor.f64 -&gt; Tensor.i64
  val <a href="#val-predictprobaknn">predictProbaKnn</a> : knn_classifier -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-fitknnregressor">fitKnnRegressor</a> : knn_config -&gt; Tensor.f64 * Tensor.f64 -&gt; knn_regressor
  val <a href="#val-predictknnregressor">predictKnnRegressor</a> : knn_regressor -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-fitradiusclassifier">fitRadiusClassifier</a> : radius_config -&gt; Tensor.f64 * Tensor.i64 -&gt; radius_classifier
  val <a href="#val-predictradiusclassifier">predictRadiusClassifier</a> : radius_classifier -&gt; Tensor.f64 -&gt; Tensor.i64
  val <a href="#val-fitradiusregressor">fitRadiusRegressor</a> : radius_config -&gt; Tensor.f64 * Tensor.f64 -&gt; radius_regressor
  val <a href="#val-predictradiusregressor">predictRadiusRegressor</a> : radius_regressor -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-fitnearestcentroid">fitNearestCentroid</a> : {<a href="#fld-fitnearestcentroid.metric">metric</a> : distance_metric, <a href="#fld-fitnearestcentroid.shrinkthreshold">shrinkThreshold</a> : real option} -&gt; Tensor.f64 * Tensor.i64 -&gt; nearest_centroid
  val <a href="#val-predictnearestcentroid">predictNearestCentroid</a> : nearest_centroid -&gt; Tensor.f64 -&gt; Tensor.i64
  val <a href="#val-centroids">centroids</a> : nearest_centroid -&gt; {<a href="#fld-centroids.classes">classes</a> : Tensor.i64, <a href="#fld-centroids.centroids">centroids</a> : Tensor.f64}
  val <a href="#val-asknnclassifier">asKnnClassifier</a> : knn_config -&gt; MlPipe.classifier_spec
  val <a href="#val-asknnregressor">asKnnRegressor</a> : knn_config -&gt; MlPipe.regressor_spec
  val <a href="#val-asradiusclassifier">asRadiusClassifier</a> : radius_config -&gt; MlPipe.classifier_spec
  val <a href="#val-asradiusregressor">asRadiusRegressor</a> : radius_config -&gt; MlPipe.regressor_spec
  val <a href="#val-asnearestcentroid">asNearestCentroid</a> : {<a href="#fld-asnearestcentroid.metric">metric</a> : distance_metric, <a href="#fld-asnearestcentroid.shrinkthreshold">shrinkThreshold</a> : real option} -&gt; MlPipe.classifier_spec
end
</pre>

### <a name="type-neighbor_algo"></a>`neighbor_algo`

```sml
datatype neighbor_algo =
    AutoAlgo
  | Brute
  | KdTree
  | BallTree
```

Spatial search backend algorithm for neighbor index construction.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-autoalgo"></a>`AutoAlgo` |  | Automatically selects [`Brute`](#con-brute), [`KdTree`](#con-kdtree), or [`BallTree`](#con-balltree) from data and metric. |
| <a name="con-brute"></a>`Brute` |  | Exact pairwise distance scan using BLAS `Tensor.cdist` or sparse CSR loops. |
| <a name="con-kdtree"></a>`KdTree` |  | Axis-aligned space-partitioning tree for Minkowski metrics with `p >= 1.0`. |
| <a name="con-balltree"></a>`BallTree` |  | Hypersphere bounding-ball tree supporting all dense metrics. |

### <a name="type-distance_metric"></a>`distance_metric`

```sml
datatype distance_metric =
    MetricEuclidean
  | MetricSqEuclidean
  | MetricManhattan
  | MetricChebyshev
  | MetricMinkowski of real
  | MetricCosine
  | MetricMahalanobis of Tensor.f64
  | MetricHaversine
  | MetricCustom of (Tensor.f64 * Tensor.f64 -> real)
```

Distance metric for neighbor search and nearest-centroid classification.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-metriceuclidean"></a>`MetricEuclidean` |  | Euclidean L2 distance. |
| <a name="con-metricsqeuclidean"></a>`MetricSqEuclidean` |  | Squared Euclidean distance. |
| <a name="con-metricmanhattan"></a>`MetricManhattan` |  | Manhattan L1 distance. |
| <a name="con-metricchebyshev"></a>`MetricChebyshev` |  | Chebyshev L-inf distance. |
| <a name="con-metricminkowski"></a>`MetricMinkowski` | `real` | Minkowski Lp distance for `p > 0`. |
| <a name="con-metriccosine"></a>`MetricCosine` |  | Cosine distance `1 - cos(theta)`. |
| <a name="con-metricmahalanobis"></a>`MetricMahalanobis` | `Tensor.f64` | Mahalanobis distance parameterized by SPD inverse covariance `VI`. |
| <a name="con-metrichaversine"></a>`MetricHaversine` |  | Great-circle Haversine distance in radians on `[lat, lon]` pairs. |
| <a name="con-metriccustom"></a>`MetricCustom` | `Tensor.f64 * Tensor.f64 -> real` | User-supplied pairwise metric over 1-D sample tensors. |

### <a name="type-weight_mode"></a>`weight_mode`

```sml
datatype weight_mode =
    UniformWeights
  | DistanceWeights
```

Neighbor weighting mode for k-NN and radius predictions.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-uniformweights"></a>`UniformWeights` |  | Equal weight `1.0` for every neighbor. |
| <a name="con-distanceweights"></a>`DistanceWeights` |  | Inverse-distance weights `1.0 / d` (exact match takes weight `1.0`). |

### <a name="type-index"></a>`index`

```sml
type index
```

Fitted spatial neighbor search index over dense or sparse training samples.

### <a name="type-knn_classifier"></a>`knn_classifier`

```sml
type knn_classifier
```

Fitted k-nearest-neighbors classifier.

### <a name="type-knn_regressor"></a>`knn_regressor`

```sml
type knn_regressor
```

Fitted k-nearest-neighbors regressor.

### <a name="type-radius_classifier"></a>`radius_classifier`

```sml
type radius_classifier
```

Fitted radius-neighbors classifier.

### <a name="type-radius_regressor"></a>`radius_regressor`

```sml
type radius_regressor
```

Fitted radius-neighbors regressor.

### <a name="type-nearest_centroid"></a>`nearest_centroid`

```sml
type nearest_centroid
```

Fitted nearest-centroid classifier with optional feature shrinkage.

### <a name="type-index_config"></a>`index_config`

```sml
type index_config = {
  algo : neighbor_algo,
  metric : distance_metric,
  leafSize : int
}
```

Configuration record for [`fitIndex`](#val-fitindex).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-index_config.algo"></a>`algo` | `neighbor_algo` |  |
| <a name="fld-index_config.metric"></a>`metric` | `distance_metric` |  |
| <a name="fld-index_config.leafsize"></a>`leafSize` | `int` |  |

### <a name="type-knn_config"></a>`knn_config`

```sml
type knn_config = {
  nNeighbors : int,
  weights : weight_mode,
  algo : neighbor_algo,
  metric : distance_metric,
  leafSize : int
}
```

Configuration record for [`fitKnnClassifier`](#val-fitknnclassifier) and [`fitKnnRegressor`](#val-fitknnregressor).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-knn_config.nneighbors"></a>`nNeighbors` | `int` |  |
| <a name="fld-knn_config.weights"></a>`weights` | `weight_mode` |  |
| <a name="fld-knn_config.algo"></a>`algo` | `neighbor_algo` |  |
| <a name="fld-knn_config.metric"></a>`metric` | `distance_metric` |  |
| <a name="fld-knn_config.leafsize"></a>`leafSize` | `int` |  |

### <a name="type-radius_config"></a>`radius_config`

```sml
type radius_config = {
  radius : real,
  weights : weight_mode,
  algo : neighbor_algo,
  metric : distance_metric,
  leafSize : int,
  outlierLabel : Int64.int option
}
```

Configuration record for [`fitRadiusClassifier`](#val-fitradiusclassifier) and [`fitRadiusRegressor`](#val-fitradiusregressor).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-radius_config.radius"></a>`radius` | `real` |  |
| <a name="fld-radius_config.weights"></a>`weights` | `weight_mode` |  |
| <a name="fld-radius_config.algo"></a>`algo` | `neighbor_algo` |  |
| <a name="fld-radius_config.metric"></a>`metric` | `distance_metric` |  |
| <a name="fld-radius_config.leafsize"></a>`leafSize` | `int` |  |
| <a name="fld-radius_config.outlierlabel"></a>`outlierLabel` | `Int64.int option` |  |

### <a name="val-defaultindexconfig"></a>`defaultIndexConfig`

```sml
val defaultIndexConfig : index_config
```

Default index configuration ([`AutoAlgo`](#con-autoalgo), [`MetricEuclidean`](#con-metriceuclidean), `leafSize = 30`).

### <a name="val-defaultknnconfig"></a>`defaultKnnConfig`

```sml
val defaultKnnConfig : knn_config
```

Default k-NN configuration (`nNeighbors = 5`, [`UniformWeights`](#con-uniformweights), [`AutoAlgo`](#con-autoalgo), [`MetricEuclidean`](#con-metriceuclidean), `leafSize = 30`).

### <a name="val-defaultradiusconfig"></a>`defaultRadiusConfig`

```sml
val defaultRadiusConfig : radius_config
```

Default radius-neighbors configuration (`radius = 1.0`, [`UniformWeights`](#con-uniformweights), [`AutoAlgo`](#con-autoalgo), [`MetricEuclidean`](#con-metriceuclidean), `leafSize = 30`).

## Spatial Indexes &amp; Graph Construction

### <a name="val-fitindex"></a>`fitIndex`

```sml
val fitIndex : index_config -> MlMatrix.design -> index
```

`fitIndex cfg d` builds a spatial neighbor search index over design matrix `d`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid configuration, incompatible metric, or non-finite input.

### <a name="val-kneighbors"></a>`kneighbors`

```sml
val kneighbors : index -> {x : MlMatrix.design, nNeighbors : int} -> {distances : Tensor.f64, indices : Tensor.i64}
```

`kneighbors idx {x, nNeighbors}` finds the `nNeighbors` closest training points for each row of `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `nNeighbors`, feature mismatch, or non-finite input.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-kneighbors.x"></a>`x` | `MlMatrix.design` |  |
| <a name="fld-kneighbors.nneighbors"></a>`nNeighbors` | `int` |  |

### <a name="val-radiusneighbors"></a>`radiusNeighbors`

```sml
val radiusNeighbors : index -> {x : MlMatrix.design, radius : real} -> {distances : Tensor.f64 vector, indices : Tensor.i64 vector}
```

`radiusNeighbors idx {x, radius}` returns all training points within `radius` for each row of `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on negative/non-finite `radius`, feature mismatch, or non-finite input.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-radiusneighbors.x"></a>`x` | `MlMatrix.design` |  |
| <a name="fld-radiusneighbors.radius"></a>`radius` | `real` |  |

### <a name="val-kneighborsgraph"></a>`kneighborsGraph`

```sml
val kneighborsGraph : index -> {x : MlMatrix.design, nNeighbors : int, mode : string} -> SparseLinAlg.csr_mat
```

`kneighborsGraph idx {x, nNeighbors, mode}` builds a `[nQueries, nTrain]` CSR graph (`"connectivity"` or `"distance"`).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `mode`, invalid `nNeighbors`, or shape mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-kneighborsgraph.x"></a>`x` | `MlMatrix.design` |  |
| <a name="fld-kneighborsgraph.nneighbors"></a>`nNeighbors` | `int` |  |
| <a name="fld-kneighborsgraph.mode"></a>`mode` | `string` |  |

## k-Nearest Neighbors Estimators

### <a name="val-fitknnclassifier"></a>`fitKnnClassifier`

```sml
val fitKnnClassifier : knn_config -> Tensor.f64 * Tensor.i64 -> knn_classifier
```

`fitKnnClassifier cfg (x, y)` fits a k-NN classifier on dense features `x` and labels `y`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid configuration, shape mismatch, or non-finite input.

### <a name="val-predictknnclassifier"></a>`predictKnnClassifier`

```sml
val predictKnnClassifier : knn_classifier -> Tensor.f64 -> Tensor.i64
```

`predictKnnClassifier model x` predicts discrete class labels for rows of `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite input.

### <a name="val-predictprobaknn"></a>`predictProbaKnn`

```sml
val predictProbaKnn : knn_classifier -> Tensor.f64 -> Tensor.f64
```

`predictProbaKnn model x` predicts `[nSamples, nClasses]` class probabilities for rows of `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite input.

### <a name="val-fitknnregressor"></a>`fitKnnRegressor`

```sml
val fitKnnRegressor : knn_config -> Tensor.f64 * Tensor.f64 -> knn_regressor
```

`fitKnnRegressor cfg (x, y)` fits a k-NN regressor on dense features `x` and 1-D targets `y`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid configuration, shape mismatch, or non-finite input.

### <a name="val-predictknnregressor"></a>`predictKnnRegressor`

```sml
val predictKnnRegressor : knn_regressor -> Tensor.f64 -> Tensor.f64
```

`predictKnnRegressor model x` predicts continuous 1-D targets for rows of `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite input.

## Radius Neighbors Estimators

### <a name="val-fitradiusclassifier"></a>`fitRadiusClassifier`

```sml
val fitRadiusClassifier : radius_config -> Tensor.f64 * Tensor.i64 -> radius_classifier
```

`fitRadiusClassifier cfg (x, y)` fits a radius-neighbors classifier on dense features `x` and labels `y`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid configuration, shape mismatch, or non-finite input.

### <a name="val-predictradiusclassifier"></a>`predictRadiusClassifier`

```sml
val predictRadiusClassifier : radius_classifier -> Tensor.f64 -> Tensor.i64
```

`predictRadiusClassifier model x` predicts discrete class labels for rows of `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch, non-finite input, or missing neighbors without `outlierLabel`.

### <a name="val-fitradiusregressor"></a>`fitRadiusRegressor`

```sml
val fitRadiusRegressor : radius_config -> Tensor.f64 * Tensor.f64 -> radius_regressor
```

`fitRadiusRegressor cfg (x, y)` fits a radius-neighbors regressor on dense features `x` and 1-D targets `y`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid configuration, shape mismatch, or non-finite input.

### <a name="val-predictradiusregressor"></a>`predictRadiusRegressor`

```sml
val predictRadiusRegressor : radius_regressor -> Tensor.f64 -> Tensor.f64
```

`predictRadiusRegressor model x` predicts continuous 1-D targets for rows of `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch, non-finite input, or empty neighbor set.

## Nearest Centroid Classifier

### <a name="val-fitnearestcentroid"></a>`fitNearestCentroid`

```sml
val fitNearestCentroid : {metric : distance_metric, shrinkThreshold : real option} -> Tensor.f64 * Tensor.i64 -> nearest_centroid
```

`fitNearestCentroid {metric, shrinkThreshold} (x, y)` fits class centroids with optional soft-threshold shrinkage.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid configuration, shape mismatch, or non-finite input.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitnearestcentroid.metric"></a>`metric` | `distance_metric` |  |
| <a name="fld-fitnearestcentroid.shrinkthreshold"></a>`shrinkThreshold` | `real option` |  |

### <a name="val-predictnearestcentroid"></a>`predictNearestCentroid`

```sml
val predictNearestCentroid : nearest_centroid -> Tensor.f64 -> Tensor.i64
```

`predictNearestCentroid model x` assigns each row of `x` to the label of its nearest centroid.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite input.

### <a name="val-centroids"></a>`centroids`

```sml
val centroids : nearest_centroid -> {classes : Tensor.i64, centroids : Tensor.f64}
```

`centroids model` returns sorted class labels and their `[nClasses, nFeatures]` centroid matrix.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-centroids.classes"></a>`classes` | `Tensor.i64` |  |
| <a name="fld-centroids.centroids"></a>`centroids` | `Tensor.f64` |  |

## MlPipe Adapters

### <a name="val-asknnclassifier"></a>`asKnnClassifier`

```sml
val asKnnClassifier : knn_config -> MlPipe.classifier_spec
```

`asKnnClassifier cfg` wraps `fitKnnClassifier cfg` as an open [`MlPipe.classifier_spec`](../sig/ML_PIPE.md#type-classifier_spec).

### <a name="val-asknnregressor"></a>`asKnnRegressor`

```sml
val asKnnRegressor : knn_config -> MlPipe.regressor_spec
```

`asKnnRegressor cfg` wraps `fitKnnRegressor cfg` as an open [`MlPipe.regressor_spec`](../sig/ML_PIPE.md#type-regressor_spec).

### <a name="val-asradiusclassifier"></a>`asRadiusClassifier`

```sml
val asRadiusClassifier : radius_config -> MlPipe.classifier_spec
```

`asRadiusClassifier cfg` wraps `fitRadiusClassifier cfg` as an open [`MlPipe.classifier_spec`](../sig/ML_PIPE.md#type-classifier_spec).

### <a name="val-asradiusregressor"></a>`asRadiusRegressor`

```sml
val asRadiusRegressor : radius_config -> MlPipe.regressor_spec
```

`asRadiusRegressor cfg` wraps `fitRadiusRegressor cfg` as an open [`MlPipe.regressor_spec`](../sig/ML_PIPE.md#type-regressor_spec).

### <a name="val-asnearestcentroid"></a>`asNearestCentroid`

```sml
val asNearestCentroid : {metric : distance_metric, shrinkThreshold : real option} -> MlPipe.classifier_spec
```

`asNearestCentroid cfg` wraps `fitNearestCentroid cfg` as an open [`MlPipe.classifier_spec`](../sig/ML_PIPE.md#type-classifier_spec).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-asnearestcentroid.metric"></a>`metric` | `distance_metric` |  |
| <a name="fld-asnearestcentroid.shrinkthreshold"></a>`shrinkThreshold` | `real option` |  |

---

<sub>Generated by runedoc from lib/ml/ml\_neighbors\_sig.sml; do not edit.</sub>
