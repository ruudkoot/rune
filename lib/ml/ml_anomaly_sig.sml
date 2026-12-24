(* Anomaly and outlier detection algorithms: Isolation Forest, Local Outlier
   Factor, FastMCD Elliptic Envelope, and One-Class SVM pipeline adapter.

   External equivalents: `scikit-learn` (`IsolationForest`,
   `LocalOutlierFactor`, `EllipticEnvelope`, `OneClassSVM`), R `isotree` /
   `dbscan::lof` / `robustbase::covMcd`, Julia OutlierDetection.jl.

   Area: Machine learning, NLP, and vision *)
signature ML_ANOMALY =
sig
  (* Single node in an Isolation Forest tree (`feature = ~1` denotes a leaf). *)
  type itree_node = {
    feature : int,
    splitVal : real,
    leftChild : int,
    rightChild : int,
    size : int
  }

  (* Single randomized isolation tree in an `IsolationForest`. *)
  type itree = {
    maxSamples : int,
    nodes : itree_node vector
  }

  (* Configuration for `fitIForest`. *)
  type iforest_config = {
    nEstimators : int,
    maxSamples : int option,
    contamination : real option,
    maxFeatures : real,
    bootstrap : bool,
    seed : Word64.word
  }

  (* Configuration for `fitLof` and `fitPredictLof`. *)
  type lof_config = {
    nNeighbors : int,
    algo : MlNeighbors.neighbor_algo,
    metric : MlNeighbors.distance_metric,
    leafSize : int,
    contamination : real option,
    novelty : bool
  }

  (* Configuration for `fitEllipticEnvelope` (FastMCD). *)
  type elliptic_envelope_config = {
    contamination : real,
    supportFraction : real option,
    assumeCentered : bool,
    seed : Word64.word
  }

  (* Fitted `IsolationForest` anomaly detection model. *)
  type iforest_model

  (* Fitted `LocalOutlierFactor` density-based anomaly detection model. *)
  type lof_model

  (* Fitted `EllipticEnvelope` robust covariance anomaly detection model. *)
  type elliptic_envelope_model

  (* Default `IsolationForest` configuration (`nEstimators = 100`, `maxFeatures = 1.0`). *)
  val defaultIForestConfig : iforest_config

  (* Default `LocalOutlierFactor` configuration (`nNeighbors = 20`, `MetricEuclidean`, `novelty = false`). *)
  val defaultLofConfig : lof_config

  (* Default `EllipticEnvelope` configuration (`contamination = 0.1`, `assumeCentered = false`). *)
  val defaultEllipticEnvelopeConfig : elliptic_envelope_config

  (* ---- Isolation Forest ---- *)

  (* `fitIForest cfg x` fits an ensemble of randomized isolation trees on `x`.

     Raises: `MlError.MlError` on invalid configuration, empty data, or non-finite input. *)
  val fitIForest : iforest_config -> Tensor.f64 -> iforest_model

  (* `scoreSamplesIForest m x` computes opposite mean anomaly scores `-2^(-E(h(x))/c(psi))` (lower is more anomalous).

     Raises: `MlError.MlError` on feature mismatch or non-finite input. *)
  val scoreSamplesIForest : iforest_model -> Tensor.f64 -> Tensor.f64

  (* `decisionFunctionIForest m x` returns shifted scores `scoreSamples - offset` (`< 0` outlier, `>= 0` inlier).

     Raises: `MlError.MlError` on feature mismatch or non-finite input. *)
  val decisionFunctionIForest : iforest_model -> Tensor.f64 -> Tensor.f64

  (* `predictIForest m x` classifies each row of `x` as `+1` (inlier) or `~1` (outlier).

     Raises: `MlError.MlError` on feature mismatch or non-finite input. *)
  val predictIForest : iforest_model -> Tensor.f64 -> Tensor.i64

  (* `iforestTrees m` returns `{trees, maxSamples, nFeatures, offset}` of fitted `IsolationForest` `m`. *)
  val iforestTrees : iforest_model -> {trees : itree vector, maxSamples : int, nFeatures : int, offset : real}

  (* `fromIForestSpec spec` validates and reconstructs an opaque `iforest_model` from explicit trees and offset.

     Raises: `MlError.MlError` on cyclic or out-of-bounds nodes, non-finite values, or limit exceeded. *)
  val fromIForestSpec : {trees : itree vector, maxSamples : int, nFeatures : int, offset : real} -> iforest_model

  (* ---- Local Outlier Factor (LOF) ---- *)

  (* `fitLof cfg x` computes k-distance reachability densities and LOF scores on training data `x`.

     Raises: `MlError.MlError` on invalid configuration, empty data, or non-finite input. *)
  val fitLof : lof_config -> Tensor.f64 -> lof_model

  (* `fitPredictLof cfg x` fits LOF on `x` and returns `+1` (inlier) or `~1` (outlier) training labels.

     Raises: `MlError.MlError` on invalid configuration, empty data, or non-finite input. *)
  val fitPredictLof : lof_config -> Tensor.f64 -> Tensor.i64

  (* `scoreSamplesLof m x` computes negative LOF scores `-LOF(x)` for unseen rows `x` (requires `novelty = true`).

     Raises: `MlError.MlError` if `novelty = false`, on feature mismatch, or on non-finite input. *)
  val scoreSamplesLof : lof_model -> Tensor.f64 -> Tensor.f64

  (* `decisionFunctionLof m x` returns `scoreSamples - offset` (`< 0` outlier, requires `novelty = true`).

     Raises: `MlError.MlError` if `novelty = false`, on feature mismatch, or on non-finite input. *)
  val decisionFunctionLof : lof_model -> Tensor.f64 -> Tensor.f64

  (* `predictLof m x` predicts `+1` (inlier) or `~1` (outlier) for unseen rows `x` (requires `novelty = true`).

     Raises: `MlError.MlError` if `novelty = false`, on feature mismatch, or on non-finite input. *)
  val predictLof : lof_model -> Tensor.f64 -> Tensor.i64

  (* `negativeOutlierFactor m` returns training negative LOF scores `-LOF` (`<= ~1` typical, much smaller for outliers). *)
  val negativeOutlierFactor : lof_model -> Tensor.f64

  (* ---- Elliptic Envelope (FastMCD) ---- *)

  (* `fitEllipticEnvelope cfg x` fits a robust minimum covariance determinant Gaussian envelope via FastMCD C-steps.

     Raises: `MlError.MlError` on invalid configuration, too few samples, non-finite input, or singular covariance. *)
  val fitEllipticEnvelope : elliptic_envelope_config -> Tensor.f64 -> elliptic_envelope_model

  (* `mahalanobisEllipticEnvelope m x` computes squared Mahalanobis distances `(x - mu)^T Sigma^-1 (x - mu)` for `x`.

     Raises: `MlError.MlError` on feature mismatch or non-finite input. *)
  val mahalanobisEllipticEnvelope : elliptic_envelope_model -> Tensor.f64 -> Tensor.f64

  (* `scoreSamplesEllipticEnvelope m x` returns negative squared Mahalanobis distances `-d_M^2(x)` for `x`.

     Raises: `MlError.MlError` on feature mismatch or non-finite input. *)
  val scoreSamplesEllipticEnvelope : elliptic_envelope_model -> Tensor.f64 -> Tensor.f64

  (* `decisionFunctionEllipticEnvelope m x` returns `scoreSamples - offset` (`< 0` outlier, `>= 0` inlier).

     Raises: `MlError.MlError` on feature mismatch or non-finite input. *)
  val decisionFunctionEllipticEnvelope : elliptic_envelope_model -> Tensor.f64 -> Tensor.f64

  (* `predictEllipticEnvelope m x` classifies each row of `x` as `+1` (inlier) or `~1` (outlier).

     Raises: `MlError.MlError` on feature mismatch or non-finite input. *)
  val predictEllipticEnvelope : elliptic_envelope_model -> Tensor.f64 -> Tensor.i64

  (* `ellipticEnvelopeParams m` returns `{location, covariance, precision, offset, support}` of `m`. *)
  val ellipticEnvelopeParams : elliptic_envelope_model -> {
    location : Tensor.f64,
    covariance : Tensor.f64,
    precision : Tensor.f64,
    offset : real,
    support : Tensor.mask
  }

  (* `fromEllipticEnvelopeSpec spec` validates and reconstructs an opaque `elliptic_envelope_model`.

     Raises: `MlError.MlError` on shape mismatch, non-finite values, or non-SPD covariance/precision. *)
  val fromEllipticEnvelopeSpec : {
    location : Tensor.f64,
    covariance : Tensor.f64,
    precision : Tensor.f64,
    offset : real,
    support : Tensor.mask
  } -> elliptic_envelope_model

  (* ---- First-Class `MlPipe` Adapters ---- *)

  (* `asIForest cfg` wraps `fitIForest cfg` as a first-class `MlPipe.anomaly_spec`. *)
  val asIForest : iforest_config -> MlPipe.anomaly_spec

  (* `asLof cfg` wraps `fitLof` (with novelty mode enabled) as a first-class `MlPipe.anomaly_spec`. *)
  val asLof : lof_config -> MlPipe.anomaly_spec

  (* `asEllipticEnvelope cfg` wraps `fitEllipticEnvelope cfg` as a first-class `MlPipe.anomaly_spec`. *)
  val asEllipticEnvelope : elliptic_envelope_config -> MlPipe.anomaly_spec

  (* `asOneClassSvm cfg` wraps `MlSvm.fitOneClassSvm cfg` as a first-class `MlPipe.anomaly_spec`. *)
  val asOneClassSvm : {nu : real, kernel : MlSvm.kernel, tol : real, maxIter : int, shrinking : bool, cacheSizeMb : real}
                      -> MlPipe.anomaly_spec
end
