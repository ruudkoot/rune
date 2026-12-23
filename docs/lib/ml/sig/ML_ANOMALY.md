# signature ML_ANOMALY

[Classical machine learning](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **ML_ANOMALY**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 34 of 34 entries documented |
| Tests | not listed |
| Source | [lib/ml/ml\_anomaly\_sig.sml](../../../../lib/ml/ml_anomaly_sig.sml) |

## Synopsis

```sml
signature ML_ANOMALY
structure MlAnomaly :> ML_ANOMALY
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MlAnomaly`](../str/MlAnomaly.md) | Anomaly and outlier detection algorithms: Isolation Forest, Local Outlier Factor, FastMCD Elliptic Envelope, and One-Class SVM pipeline adapter. | [lib/ml/ml\_anomaly.sml](../../../../lib/ml/ml_anomaly.sml) |

Anomaly and outlier detection algorithms: Isolation Forest, Local Outlier
Factor, FastMCD Elliptic Envelope, and One-Class SVM pipeline adapter.

External equivalents: `scikit-learn` (`IsolationForest`,
`LocalOutlierFactor`, `EllipticEnvelope`, `OneClassSVM`), R `isotree` /
`dbscan::lof` / `robustbase::covMcd`, Julia OutlierDetection.jl.

## Contents

[Isolation Forest](#isolation-forest) &middot;
[Local Outlier Factor (LOF)](#local-outlier-factor-lof) &middot;
[Elliptic Envelope (FastMCD)](#elliptic-envelope-fastmcd) &middot;
[First-Class \`MlPipe\` Adapters](#first-class-mlpipe-adapters)

## Interface

<pre>
signature ML_ANOMALY =
sig
  type <a href="#type-itree_node">itree_node</a> = {
    <a href="#fld-itree_node.feature">feature</a> : int,
    <a href="#fld-itree_node.splitval">splitVal</a> : real,
    <a href="#fld-itree_node.leftchild">leftChild</a> : int,
    <a href="#fld-itree_node.rightchild">rightChild</a> : int,
    <a href="#fld-itree_node.size">size</a> : int
  }
  type <a href="#type-itree">itree</a> = {
    <a href="#fld-itree.maxsamples">maxSamples</a> : int,
    <a href="#fld-itree.nodes">nodes</a> : itree_node vector
  }
  type <a href="#type-iforest_config">iforest_config</a> = {
    <a href="#fld-iforest_config.nestimators">nEstimators</a> : int,
    <a href="#fld-iforest_config.maxsamples">maxSamples</a> : int option,
    <a href="#fld-iforest_config.contamination">contamination</a> : real option,
    <a href="#fld-iforest_config.maxfeatures">maxFeatures</a> : real,
    <a href="#fld-iforest_config.bootstrap">bootstrap</a> : bool,
    <a href="#fld-iforest_config.seed">seed</a> : Word64.word
  }
  type <a href="#type-lof_config">lof_config</a> = {
    <a href="#fld-lof_config.nneighbors">nNeighbors</a> : int,
    <a href="#fld-lof_config.algo">algo</a> : MlNeighbors.neighbor_algo,
    <a href="#fld-lof_config.metric">metric</a> : MlNeighbors.distance_metric,
    <a href="#fld-lof_config.leafsize">leafSize</a> : int,
    <a href="#fld-lof_config.contamination">contamination</a> : real option,
    <a href="#fld-lof_config.novelty">novelty</a> : bool
  }
  type <a href="#type-elliptic_envelope_config">elliptic_envelope_config</a> = {
    <a href="#fld-elliptic_envelope_config.contamination">contamination</a> : real,
    <a href="#fld-elliptic_envelope_config.supportfraction">supportFraction</a> : real option,
    <a href="#fld-elliptic_envelope_config.assumecentered">assumeCentered</a> : bool,
    <a href="#fld-elliptic_envelope_config.seed">seed</a> : Word64.word
  }
  type <a href="#type-iforest_model">iforest_model</a>
  type <a href="#type-lof_model">lof_model</a>
  type <a href="#type-elliptic_envelope_model">elliptic_envelope_model</a>
  val <a href="#val-defaultiforestconfig">defaultIForestConfig</a> : iforest_config
  val <a href="#val-defaultlofconfig">defaultLofConfig</a> : lof_config
  val <a href="#val-defaultellipticenvelopeconfig">defaultEllipticEnvelopeConfig</a> : elliptic_envelope_config
  val <a href="#val-fitiforest">fitIForest</a> : iforest_config -&gt; Tensor.f64 -&gt; iforest_model
  val <a href="#val-scoresamplesiforest">scoreSamplesIForest</a> : iforest_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-decisionfunctioniforest">decisionFunctionIForest</a> : iforest_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-predictiforest">predictIForest</a> : iforest_model -&gt; Tensor.f64 -&gt; Tensor.i64
  val <a href="#val-iforesttrees">iforestTrees</a> : iforest_model -&gt; {<a href="#fld-iforesttrees.trees">trees</a> : itree vector, <a href="#fld-iforesttrees.maxsamples">maxSamples</a> : int, <a href="#fld-iforesttrees.nfeatures">nFeatures</a> : int, <a href="#fld-iforesttrees.offset">offset</a> : real}
  val <a href="#val-fromiforestspec">fromIForestSpec</a> : {<a href="#fld-fromiforestspec.trees">trees</a> : itree vector, <a href="#fld-fromiforestspec.maxsamples">maxSamples</a> : int, <a href="#fld-fromiforestspec.nfeatures">nFeatures</a> : int, <a href="#fld-fromiforestspec.offset">offset</a> : real} -&gt; iforest_model
  val <a href="#val-fitlof">fitLof</a> : lof_config -&gt; Tensor.f64 -&gt; lof_model
  val <a href="#val-fitpredictlof">fitPredictLof</a> : lof_config -&gt; Tensor.f64 -&gt; Tensor.i64
  val <a href="#val-scoresampleslof">scoreSamplesLof</a> : lof_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-decisionfunctionlof">decisionFunctionLof</a> : lof_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-predictlof">predictLof</a> : lof_model -&gt; Tensor.f64 -&gt; Tensor.i64
  val <a href="#val-negativeoutlierfactor">negativeOutlierFactor</a> : lof_model -&gt; Tensor.f64
  val <a href="#val-fitellipticenvelope">fitEllipticEnvelope</a> : elliptic_envelope_config -&gt; Tensor.f64 -&gt; elliptic_envelope_model
  val <a href="#val-mahalanobisellipticenvelope">mahalanobisEllipticEnvelope</a> : elliptic_envelope_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-scoresamplesellipticenvelope">scoreSamplesEllipticEnvelope</a> : elliptic_envelope_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-decisionfunctionellipticenvelope">decisionFunctionEllipticEnvelope</a> : elliptic_envelope_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-predictellipticenvelope">predictEllipticEnvelope</a> : elliptic_envelope_model -&gt; Tensor.f64 -&gt; Tensor.i64
  val <a href="#val-ellipticenvelopeparams">ellipticEnvelopeParams</a> : elliptic_envelope_model -&gt; {
    <a href="#fld-ellipticenvelopeparams.location">location</a> : Tensor.f64,
    <a href="#fld-ellipticenvelopeparams.covariance">covariance</a> : Tensor.f64,
    <a href="#fld-ellipticenvelopeparams.precision">precision</a> : Tensor.f64,
    <a href="#fld-ellipticenvelopeparams.offset">offset</a> : real,
    <a href="#fld-ellipticenvelopeparams.support">support</a> : Tensor.mask
  }
  val <a href="#val-fromellipticenvelopespec">fromEllipticEnvelopeSpec</a> : {
    <a href="#fld-fromellipticenvelopespec.location">location</a> : Tensor.f64,
    <a href="#fld-fromellipticenvelopespec.covariance">covariance</a> : Tensor.f64,
    <a href="#fld-fromellipticenvelopespec.precision">precision</a> : Tensor.f64,
    <a href="#fld-fromellipticenvelopespec.offset">offset</a> : real,
    <a href="#fld-fromellipticenvelopespec.support">support</a> : Tensor.mask
  } -&gt; elliptic_envelope_model
  val <a href="#val-asiforest">asIForest</a> : iforest_config -&gt; MlPipe.anomaly_spec
  val <a href="#val-aslof">asLof</a> : lof_config -&gt; MlPipe.anomaly_spec
  val <a href="#val-asellipticenvelope">asEllipticEnvelope</a> : elliptic_envelope_config -&gt; MlPipe.anomaly_spec
  val <a href="#val-asoneclasssvm">asOneClassSvm</a> : {<a href="#fld-asoneclasssvm.nu">nu</a> : real, <a href="#fld-asoneclasssvm.kernel">kernel</a> : MlSvm.kernel, <a href="#fld-asoneclasssvm.tol">tol</a> : real, <a href="#fld-asoneclasssvm.maxiter">maxIter</a> : int, <a href="#fld-asoneclasssvm.shrinking">shrinking</a> : bool, <a href="#fld-asoneclasssvm.cachesizemb">cacheSizeMb</a> : real}
                      -&gt; MlPipe.anomaly_spec
end
</pre>

### <a name="type-itree_node"></a>`itree_node`

```sml
type itree_node = {
  feature : int,
  splitVal : real,
  leftChild : int,
  rightChild : int,
  size : int
}
```

Single node in an Isolation Forest tree (`feature = ~1` denotes a leaf).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-itree_node.feature"></a>`feature` | `int` |  |
| <a name="fld-itree_node.splitval"></a>`splitVal` | `real` |  |
| <a name="fld-itree_node.leftchild"></a>`leftChild` | `int` |  |
| <a name="fld-itree_node.rightchild"></a>`rightChild` | `int` |  |
| <a name="fld-itree_node.size"></a>`size` | `int` |  |

### <a name="type-itree"></a>`itree`

```sml
type itree = {
  maxSamples : int,
  nodes : itree_node vector
}
```

Single randomized isolation tree in an `IsolationForest`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-itree.maxsamples"></a>`maxSamples` | `int` |  |
| <a name="fld-itree.nodes"></a>`nodes` | `itree_node vector` |  |

### <a name="type-iforest_config"></a>`iforest_config`

```sml
type iforest_config = {
  nEstimators : int,
  maxSamples : int option,
  contamination : real option,
  maxFeatures : real,
  bootstrap : bool,
  seed : Word64.word
}
```

Configuration for [`fitIForest`](#val-fitiforest).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-iforest_config.nestimators"></a>`nEstimators` | `int` |  |
| <a name="fld-iforest_config.maxsamples"></a>`maxSamples` | `int option` |  |
| <a name="fld-iforest_config.contamination"></a>`contamination` | `real option` |  |
| <a name="fld-iforest_config.maxfeatures"></a>`maxFeatures` | `real` |  |
| <a name="fld-iforest_config.bootstrap"></a>`bootstrap` | `bool` |  |
| <a name="fld-iforest_config.seed"></a>`seed` | `Word64.word` |  |

### <a name="type-lof_config"></a>`lof_config`

```sml
type lof_config = {
  nNeighbors : int,
  algo : MlNeighbors.neighbor_algo,
  metric : MlNeighbors.distance_metric,
  leafSize : int,
  contamination : real option,
  novelty : bool
}
```

Configuration for [`fitLof`](#val-fitlof) and [`fitPredictLof`](#val-fitpredictlof).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lof_config.nneighbors"></a>`nNeighbors` | `int` |  |
| <a name="fld-lof_config.algo"></a>`algo` | `MlNeighbors.neighbor_algo` |  |
| <a name="fld-lof_config.metric"></a>`metric` | `MlNeighbors.distance_metric` |  |
| <a name="fld-lof_config.leafsize"></a>`leafSize` | `int` |  |
| <a name="fld-lof_config.contamination"></a>`contamination` | `real option` |  |
| <a name="fld-lof_config.novelty"></a>`novelty` | `bool` |  |

### <a name="type-elliptic_envelope_config"></a>`elliptic_envelope_config`

```sml
type elliptic_envelope_config = {
  contamination : real,
  supportFraction : real option,
  assumeCentered : bool,
  seed : Word64.word
}
```

Configuration for [`fitEllipticEnvelope`](#val-fitellipticenvelope) (FastMCD).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-elliptic_envelope_config.contamination"></a>`contamination` | `real` |  |
| <a name="fld-elliptic_envelope_config.supportfraction"></a>`supportFraction` | `real option` |  |
| <a name="fld-elliptic_envelope_config.assumecentered"></a>`assumeCentered` | `bool` |  |
| <a name="fld-elliptic_envelope_config.seed"></a>`seed` | `Word64.word` |  |

### <a name="type-iforest_model"></a>`iforest_model`

```sml
type iforest_model
```

Fitted `IsolationForest` anomaly detection model.

### <a name="type-lof_model"></a>`lof_model`

```sml
type lof_model
```

Fitted `LocalOutlierFactor` density-based anomaly detection model.

### <a name="type-elliptic_envelope_model"></a>`elliptic_envelope_model`

```sml
type elliptic_envelope_model
```

Fitted `EllipticEnvelope` robust covariance anomaly detection model.

### <a name="val-defaultiforestconfig"></a>`defaultIForestConfig`

```sml
val defaultIForestConfig : iforest_config
```

Default `IsolationForest` configuration (`nEstimators = 100`, `maxFeatures = 1.0`).

### <a name="val-defaultlofconfig"></a>`defaultLofConfig`

```sml
val defaultLofConfig : lof_config
```

Default `LocalOutlierFactor` configuration (`nNeighbors = 20`, `MetricEuclidean`, `novelty = false`).

### <a name="val-defaultellipticenvelopeconfig"></a>`defaultEllipticEnvelopeConfig`

```sml
val defaultEllipticEnvelopeConfig : elliptic_envelope_config
```

Default `EllipticEnvelope` configuration (`contamination = 0.1`, `assumeCentered = false`).

## Isolation Forest

### <a name="val-fitiforest"></a>`fitIForest`

```sml
val fitIForest : iforest_config -> Tensor.f64 -> iforest_model
```

`fitIForest cfg x` fits an ensemble of randomized isolation trees on `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid configuration, empty data, or non-finite input.

### <a name="val-scoresamplesiforest"></a>`scoreSamplesIForest`

```sml
val scoreSamplesIForest : iforest_model -> Tensor.f64 -> Tensor.f64
```

`scoreSamplesIForest m x` computes opposite mean anomaly scores `-2^(-E(h(x))/c(psi))` (lower is more anomalous).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite input.

### <a name="val-decisionfunctioniforest"></a>`decisionFunctionIForest`

```sml
val decisionFunctionIForest : iforest_model -> Tensor.f64 -> Tensor.f64
```

`decisionFunctionIForest m x` returns shifted scores `scoreSamples - offset` (`< 0` outlier, `>= 0` inlier).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite input.

### <a name="val-predictiforest"></a>`predictIForest`

```sml
val predictIForest : iforest_model -> Tensor.f64 -> Tensor.i64
```

`predictIForest m x` classifies each row of `x` as `+1` (inlier) or `~1` (outlier).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite input.

### <a name="val-iforesttrees"></a>`iforestTrees`

```sml
val iforestTrees : iforest_model -> {trees : itree vector, maxSamples : int, nFeatures : int, offset : real}
```

`iforestTrees m` returns `{trees, maxSamples, nFeatures, offset}` of fitted `IsolationForest` `m`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-iforesttrees.trees"></a>`trees` | `itree vector` |  |
| <a name="fld-iforesttrees.maxsamples"></a>`maxSamples` | `int` |  |
| <a name="fld-iforesttrees.nfeatures"></a>`nFeatures` | `int` |  |
| <a name="fld-iforesttrees.offset"></a>`offset` | `real` |  |

### <a name="val-fromiforestspec"></a>`fromIForestSpec`

```sml
val fromIForestSpec : {trees : itree vector, maxSamples : int, nFeatures : int, offset : real} -> iforest_model
```

`fromIForestSpec spec` validates and reconstructs an opaque [`iforest_model`](#type-iforest_model) from explicit trees and offset.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on cyclic or out-of-bounds nodes, non-finite values, or limit exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromiforestspec.trees"></a>`trees` | `itree vector` |  |
| <a name="fld-fromiforestspec.maxsamples"></a>`maxSamples` | `int` |  |
| <a name="fld-fromiforestspec.nfeatures"></a>`nFeatures` | `int` |  |
| <a name="fld-fromiforestspec.offset"></a>`offset` | `real` |  |

## Local Outlier Factor (LOF)

### <a name="val-fitlof"></a>`fitLof`

```sml
val fitLof : lof_config -> Tensor.f64 -> lof_model
```

`fitLof cfg x` computes k-distance reachability densities and LOF scores on training data `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid configuration, empty data, or non-finite input.

### <a name="val-fitpredictlof"></a>`fitPredictLof`

```sml
val fitPredictLof : lof_config -> Tensor.f64 -> Tensor.i64
```

`fitPredictLof cfg x` fits LOF on `x` and returns `+1` (inlier) or `~1` (outlier) training labels.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid configuration, empty data, or non-finite input.

### <a name="val-scoresampleslof"></a>`scoreSamplesLof`

```sml
val scoreSamplesLof : lof_model -> Tensor.f64 -> Tensor.f64
```

`scoreSamplesLof m x` computes negative LOF scores `-LOF(x)` for unseen rows `x` (requires `novelty = true`).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) if `novelty = false`, on feature mismatch, or on non-finite input.

### <a name="val-decisionfunctionlof"></a>`decisionFunctionLof`

```sml
val decisionFunctionLof : lof_model -> Tensor.f64 -> Tensor.f64
```

`decisionFunctionLof m x` returns `scoreSamples - offset` (`< 0` outlier, requires `novelty = true`).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) if `novelty = false`, on feature mismatch, or on non-finite input.

### <a name="val-predictlof"></a>`predictLof`

```sml
val predictLof : lof_model -> Tensor.f64 -> Tensor.i64
```

`predictLof m x` predicts `+1` (inlier) or `~1` (outlier) for unseen rows `x` (requires `novelty = true`).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) if `novelty = false`, on feature mismatch, or on non-finite input.

### <a name="val-negativeoutlierfactor"></a>`negativeOutlierFactor`

```sml
val negativeOutlierFactor : lof_model -> Tensor.f64
```

`negativeOutlierFactor m` returns training negative LOF scores `-LOF` (`<= ~1` typical, much smaller for outliers).

## Elliptic Envelope (FastMCD)

### <a name="val-fitellipticenvelope"></a>`fitEllipticEnvelope`

```sml
val fitEllipticEnvelope : elliptic_envelope_config -> Tensor.f64 -> elliptic_envelope_model
```

`fitEllipticEnvelope cfg x` fits a robust minimum covariance determinant Gaussian envelope via FastMCD C-steps.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid configuration, too few samples, non-finite input, or singular covariance.

### <a name="val-mahalanobisellipticenvelope"></a>`mahalanobisEllipticEnvelope`

```sml
val mahalanobisEllipticEnvelope : elliptic_envelope_model -> Tensor.f64 -> Tensor.f64
```

`mahalanobisEllipticEnvelope m x` computes squared Mahalanobis distances `(x - mu)^T Sigma^-1 (x - mu)` for `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite input.

### <a name="val-scoresamplesellipticenvelope"></a>`scoreSamplesEllipticEnvelope`

```sml
val scoreSamplesEllipticEnvelope : elliptic_envelope_model -> Tensor.f64 -> Tensor.f64
```

`scoreSamplesEllipticEnvelope m x` returns negative squared Mahalanobis distances `-d_M^2(x)` for `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite input.

### <a name="val-decisionfunctionellipticenvelope"></a>`decisionFunctionEllipticEnvelope`

```sml
val decisionFunctionEllipticEnvelope : elliptic_envelope_model -> Tensor.f64 -> Tensor.f64
```

`decisionFunctionEllipticEnvelope m x` returns `scoreSamples - offset` (`< 0` outlier, `>= 0` inlier).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite input.

### <a name="val-predictellipticenvelope"></a>`predictEllipticEnvelope`

```sml
val predictEllipticEnvelope : elliptic_envelope_model -> Tensor.f64 -> Tensor.i64
```

`predictEllipticEnvelope m x` classifies each row of `x` as `+1` (inlier) or `~1` (outlier).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite input.

### <a name="val-ellipticenvelopeparams"></a>`ellipticEnvelopeParams`

```sml
val ellipticEnvelopeParams : elliptic_envelope_model -> {
  location : Tensor.f64,
  covariance : Tensor.f64,
  precision : Tensor.f64,
  offset : real,
  support : Tensor.mask
}
```

`ellipticEnvelopeParams m` returns `{location, covariance, precision, offset, support}` of `m`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ellipticenvelopeparams.location"></a>`location` | `Tensor.f64` |  |
| <a name="fld-ellipticenvelopeparams.covariance"></a>`covariance` | `Tensor.f64` |  |
| <a name="fld-ellipticenvelopeparams.precision"></a>`precision` | `Tensor.f64` |  |
| <a name="fld-ellipticenvelopeparams.offset"></a>`offset` | `real` |  |
| <a name="fld-ellipticenvelopeparams.support"></a>`support` | `Tensor.mask` |  |

### <a name="val-fromellipticenvelopespec"></a>`fromEllipticEnvelopeSpec`

```sml
val fromEllipticEnvelopeSpec : {
  location : Tensor.f64,
  covariance : Tensor.f64,
  precision : Tensor.f64,
  offset : real,
  support : Tensor.mask
} -> elliptic_envelope_model
```

`fromEllipticEnvelopeSpec spec` validates and reconstructs an opaque [`elliptic_envelope_model`](#type-elliptic_envelope_model).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on shape mismatch, non-finite values, or non-SPD covariance/precision.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromellipticenvelopespec.location"></a>`location` | `Tensor.f64` |  |
| <a name="fld-fromellipticenvelopespec.covariance"></a>`covariance` | `Tensor.f64` |  |
| <a name="fld-fromellipticenvelopespec.precision"></a>`precision` | `Tensor.f64` |  |
| <a name="fld-fromellipticenvelopespec.offset"></a>`offset` | `real` |  |
| <a name="fld-fromellipticenvelopespec.support"></a>`support` | `Tensor.mask` |  |

## First-Class \`MlPipe\` Adapters

### <a name="val-asiforest"></a>`asIForest`

```sml
val asIForest : iforest_config -> MlPipe.anomaly_spec
```

`asIForest cfg` wraps `fitIForest cfg` as a first-class [`MlPipe.anomaly_spec`](../sig/ML_PIPE.md#type-anomaly_spec).

### <a name="val-aslof"></a>`asLof`

```sml
val asLof : lof_config -> MlPipe.anomaly_spec
```

`asLof cfg` wraps [`fitLof`](#val-fitlof) (with novelty mode enabled) as a first-class [`MlPipe.anomaly_spec`](../sig/ML_PIPE.md#type-anomaly_spec).

### <a name="val-asellipticenvelope"></a>`asEllipticEnvelope`

```sml
val asEllipticEnvelope : elliptic_envelope_config -> MlPipe.anomaly_spec
```

`asEllipticEnvelope cfg` wraps `fitEllipticEnvelope cfg` as a first-class [`MlPipe.anomaly_spec`](../sig/ML_PIPE.md#type-anomaly_spec).

### <a name="val-asoneclasssvm"></a>`asOneClassSvm`

```sml
val asOneClassSvm : {nu : real, kernel : MlSvm.kernel, tol : real, maxIter : int, shrinking : bool, cacheSizeMb : real}
                    -> MlPipe.anomaly_spec
```

`asOneClassSvm cfg` wraps `MlSvm.fitOneClassSvm cfg` as a first-class [`MlPipe.anomaly_spec`](../sig/ML_PIPE.md#type-anomaly_spec).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-asoneclasssvm.nu"></a>`nu` | `real` |  |
| <a name="fld-asoneclasssvm.kernel"></a>`kernel` | `MlSvm.kernel` |  |
| <a name="fld-asoneclasssvm.tol"></a>`tol` | `real` |  |
| <a name="fld-asoneclasssvm.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-asoneclasssvm.shrinking"></a>`shrinking` | `bool` |  |
| <a name="fld-asoneclasssvm.cachesizemb"></a>`cacheSizeMb` | `real` |  |

---

<sub>Generated by runedoc from lib/ml/ml\_anomaly\_sig.sml; do not edit.</sub>
