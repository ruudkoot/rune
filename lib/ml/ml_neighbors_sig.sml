(* Spatial neighbor search indexes (`Brute`, `KdTree`, `BallTree`) across dense
   and sparse designs, k-NN and radius classifiers/regressors, and Nearest
   Centroid with optional shrinkage.

   External equivalents: scikit-learn sklearn.neighbors (`NearestNeighbors`,
   `KNeighborsClassifier`, `KNeighborsRegressor`, `RadiusNeighborsClassifier`,
   `RadiusNeighborsRegressor`, `NearestCentroid`, `KDTree`, `BallTree`),
   SciPy scipy.spatial.cKDTree, Julia NearestNeighbors.jl.

   Area: Machine learning, NLP, and vision *)
signature ML_NEIGHBORS =
sig
  (* Spatial search backend algorithm for neighbor index construction. *)
  datatype neighbor_algo =
      AutoAlgo (* Automatically selects `Brute`, `KdTree`, or `BallTree` from data and metric. *)
    | Brute    (* Exact pairwise distance scan using BLAS `Tensor.cdist` or sparse CSR loops. *)
    | KdTree   (* Axis-aligned space-partitioning tree for Minkowski metrics with `p >= 1.0`. *)
    | BallTree (* Hypersphere bounding-ball tree supporting all dense metrics. *)

  (* Distance metric for neighbor search and nearest-centroid classification. *)
  datatype distance_metric =
      MetricEuclidean                             (* Euclidean L2 distance. *)
    | MetricSqEuclidean                           (* Squared Euclidean distance. *)
    | MetricManhattan                             (* Manhattan L1 distance. *)
    | MetricChebyshev                             (* Chebyshev L-inf distance. *)
    | MetricMinkowski of real                     (* Minkowski Lp distance for `p > 0`. *)
    | MetricCosine                                (* Cosine distance `1 - cos(theta)`. *)
    | MetricMahalanobis of Tensor.f64             (* Mahalanobis distance parameterized by SPD inverse covariance `VI`. *)
    | MetricHaversine                             (* Great-circle Haversine distance in radians on `[lat, lon]` pairs. *)
    | MetricCustom of (Tensor.f64 * Tensor.f64 -> real) (* User-supplied pairwise metric over 1-D sample tensors. *)

  (* Neighbor weighting mode for k-NN and radius predictions. *)
  datatype weight_mode =
      UniformWeights  (* Equal weight `1.0` for every neighbor. *)
    | DistanceWeights (* Inverse-distance weights `1.0 / d` (exact match takes weight `1.0`). *)

  (* Fitted spatial neighbor search index over dense or sparse training samples. *)
  type index

  (* Fitted k-nearest-neighbors classifier. *)
  type knn_classifier

  (* Fitted k-nearest-neighbors regressor. *)
  type knn_regressor

  (* Fitted radius-neighbors classifier. *)
  type radius_classifier

  (* Fitted radius-neighbors regressor. *)
  type radius_regressor

  (* Fitted nearest-centroid classifier with optional feature shrinkage. *)
  type nearest_centroid

  (* Configuration record for `fitIndex`. *)
  type index_config = {
    algo : neighbor_algo,
    metric : distance_metric,
    leafSize : int
  }

  (* Configuration record for `fitKnnClassifier` and `fitKnnRegressor`. *)
  type knn_config = {
    nNeighbors : int,
    weights : weight_mode,
    algo : neighbor_algo,
    metric : distance_metric,
    leafSize : int
  }

  (* Configuration record for `fitRadiusClassifier` and `fitRadiusRegressor`. *)
  type radius_config = {
    radius : real,
    weights : weight_mode,
    algo : neighbor_algo,
    metric : distance_metric,
    leafSize : int,
    outlierLabel : Int64.int option
  }

  (* Default index configuration (`AutoAlgo`, `MetricEuclidean`, `leafSize = 30`). *)
  val defaultIndexConfig : index_config

  (* Default k-NN configuration (`nNeighbors = 5`, `UniformWeights`, `AutoAlgo`, `MetricEuclidean`, `leafSize = 30`). *)
  val defaultKnnConfig : knn_config

  (* Default radius-neighbors configuration (`radius = 1.0`, `UniformWeights`, `AutoAlgo`, `MetricEuclidean`, `leafSize = 30`). *)
  val defaultRadiusConfig : radius_config

  (* ---- Spatial Indexes & Graph Construction ---- *)

  (* `fitIndex cfg d` builds a spatial neighbor search index over design matrix `d`.

     Raises: `MlError.MlError` on invalid configuration, incompatible metric, or non-finite input. *)
  val fitIndex : index_config -> MlMatrix.design -> index

  (* `kneighbors idx {x, nNeighbors}` finds the `nNeighbors` closest training points for each row of `x`.

     Raises: `MlError.MlError` on invalid `nNeighbors`, feature mismatch, or non-finite input. *)
  val kneighbors : index -> {x : MlMatrix.design, nNeighbors : int} -> {distances : Tensor.f64, indices : Tensor.i64}

  (* `radiusNeighbors idx {x, radius}` returns all training points within `radius` for each row of `x`.

     Raises: `MlError.MlError` on negative/non-finite `radius`, feature mismatch, or non-finite input. *)
  val radiusNeighbors : index -> {x : MlMatrix.design, radius : real} -> {distances : Tensor.f64 vector, indices : Tensor.i64 vector}

  (* `kneighborsGraph idx {x, nNeighbors, mode}` builds a `[nQueries, nTrain]` CSR graph (`"connectivity"` or `"distance"`).

     Raises: `MlError.MlError` on invalid `mode`, invalid `nNeighbors`, or shape mismatch. *)
  val kneighborsGraph : index -> {x : MlMatrix.design, nNeighbors : int, mode : string} -> SparseLinAlg.csr_mat

  (* ---- k-Nearest Neighbors Estimators ---- *)

  (* `fitKnnClassifier cfg (x, y)` fits a k-NN classifier on dense features `x` and labels `y`.

     Raises: `MlError.MlError` on invalid configuration, shape mismatch, or non-finite input. *)
  val fitKnnClassifier : knn_config -> Tensor.f64 * Tensor.i64 -> knn_classifier

  (* `predictKnnClassifier model x` predicts discrete class labels for rows of `x`.

     Raises: `MlError.MlError` on feature mismatch or non-finite input. *)
  val predictKnnClassifier : knn_classifier -> Tensor.f64 -> Tensor.i64

  (* `predictProbaKnn model x` predicts `[nSamples, nClasses]` class probabilities for rows of `x`.

     Raises: `MlError.MlError` on feature mismatch or non-finite input. *)
  val predictProbaKnn : knn_classifier -> Tensor.f64 -> Tensor.f64

  (* `fitKnnRegressor cfg (x, y)` fits a k-NN regressor on dense features `x` and 1-D targets `y`.

     Raises: `MlError.MlError` on invalid configuration, shape mismatch, or non-finite input. *)
  val fitKnnRegressor : knn_config -> Tensor.f64 * Tensor.f64 -> knn_regressor

  (* `predictKnnRegressor model x` predicts continuous 1-D targets for rows of `x`.

     Raises: `MlError.MlError` on feature mismatch or non-finite input. *)
  val predictKnnRegressor : knn_regressor -> Tensor.f64 -> Tensor.f64

  (* ---- Radius Neighbors Estimators ---- *)

  (* `fitRadiusClassifier cfg (x, y)` fits a radius-neighbors classifier on dense features `x` and labels `y`.

     Raises: `MlError.MlError` on invalid configuration, shape mismatch, or non-finite input. *)
  val fitRadiusClassifier : radius_config -> Tensor.f64 * Tensor.i64 -> radius_classifier

  (* `predictRadiusClassifier model x` predicts discrete class labels for rows of `x`.

     Raises: `MlError.MlError` on feature mismatch, non-finite input, or missing neighbors without `outlierLabel`. *)
  val predictRadiusClassifier : radius_classifier -> Tensor.f64 -> Tensor.i64

  (* `fitRadiusRegressor cfg (x, y)` fits a radius-neighbors regressor on dense features `x` and 1-D targets `y`.

     Raises: `MlError.MlError` on invalid configuration, shape mismatch, or non-finite input. *)
  val fitRadiusRegressor : radius_config -> Tensor.f64 * Tensor.f64 -> radius_regressor

  (* `predictRadiusRegressor model x` predicts continuous 1-D targets for rows of `x`.

     Raises: `MlError.MlError` on feature mismatch, non-finite input, or empty neighbor set. *)
  val predictRadiusRegressor : radius_regressor -> Tensor.f64 -> Tensor.f64

  (* ---- Nearest Centroid Classifier ---- *)

  (* `fitNearestCentroid {metric, shrinkThreshold} (x, y)` fits class centroids with optional soft-threshold shrinkage.

     Raises: `MlError.MlError` on invalid configuration, shape mismatch, or non-finite input. *)
  val fitNearestCentroid : {metric : distance_metric, shrinkThreshold : real option} -> Tensor.f64 * Tensor.i64 -> nearest_centroid

  (* `predictNearestCentroid model x` assigns each row of `x` to the label of its nearest centroid.

     Raises: `MlError.MlError` on feature mismatch or non-finite input. *)
  val predictNearestCentroid : nearest_centroid -> Tensor.f64 -> Tensor.i64

  (* `centroids model` returns sorted class labels and their `[nClasses, nFeatures]` centroid matrix. *)
  val centroids : nearest_centroid -> {classes : Tensor.i64, centroids : Tensor.f64}

  (* ---- MlPipe Adapters ---- *)

  (* `asKnnClassifier cfg` wraps `fitKnnClassifier cfg` as an open `MlPipe.classifier_spec`. *)
  val asKnnClassifier : knn_config -> MlPipe.classifier_spec

  (* `asKnnRegressor cfg` wraps `fitKnnRegressor cfg` as an open `MlPipe.regressor_spec`. *)
  val asKnnRegressor : knn_config -> MlPipe.regressor_spec

  (* `asRadiusClassifier cfg` wraps `fitRadiusClassifier cfg` as an open `MlPipe.classifier_spec`. *)
  val asRadiusClassifier : radius_config -> MlPipe.classifier_spec

  (* `asRadiusRegressor cfg` wraps `fitRadiusRegressor cfg` as an open `MlPipe.regressor_spec`. *)
  val asRadiusRegressor : radius_config -> MlPipe.regressor_spec

  (* `asNearestCentroid cfg` wraps `fitNearestCentroid cfg` as an open `MlPipe.classifier_spec`. *)
  val asNearestCentroid : {metric : distance_metric, shrinkThreshold : real option} -> MlPipe.classifier_spec
end
