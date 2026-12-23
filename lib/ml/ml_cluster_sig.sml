(* Unsupervised clustering algorithms: Lloyd/Elkan/MiniBatch K-Means, FasterPAM
   K-Medoids, DBSCAN, OPTICS, HDBSCAN, NN-chain Agglomerative, GMM, Variational
   Bayesian GMM, Spectral, MeanShift, AffinityPropagation, and BIRCH.

   External equivalents: `scikit-learn` (sklearn.cluster, sklearn.mixture),
   scipy.cluster.hierarchy, `hdbscan`, R `stats::kmeans`/`hclust`/`mclust`,
   Julia Clustering.jl, Rust `linfa-clustering`.

   Area: Machine learning, NLP, and vision *)
signature ML_CLUSTER =
sig
  (* Initialization strategy for `KMeans`. *)
  datatype kmeans_init =
      KMeansPlusPlus (* Arthur-Vassilvitskii D^2-weighted probabilistic seeding. *)
    | RandomInit     (* Uniform random selection of `nClusters` distinct training samples. *)

  (* Exact assignment algorithm for `KMeans`. *)
  datatype kmeans_algo =
      Lloyd (* Standard expectation-maximization alternating assignment and centroid update. *)
    | Elkan (* Triangle-inequality accelerated exact K-Means yielding identical results to `Lloyd`. *)

  (* Initialization strategy for `KMedoids`. *)
  datatype kmedoids_init =
      KMedoidsPlusPlus (* D^2-weighted medoid++ seeding. *)
    | BuildInit        (* Greedy Kaufman-Rousseeuw PAM BUILD initialization. *)
    | RandomMedoids    (* Uniform random selection of `nClusters` distinct medoid indices. *)

  (* Cluster extraction criterion for `Hdbscan`. *)
  datatype hdbscan_select =
      EomSelect  (* Excess of Mass stability maximization over the condensed tree. *)
    | LeafSelect (* Select all leaf clusters of the condensed cluster tree. *)

  (* Linkage criterion for `AgglomerativeClustering`. *)
  datatype linkage_method =
      SingleLinkage   (* Minimum pairwise distance between cluster members. *)
    | CompleteLinkage (* Maximum pairwise distance between cluster members. *)
    | AverageLinkage  (* Unweighted Pair Group Method with Arithmetic Mean (UPGMA). *)
    | WardLinkage     (* Minimum within-cluster variance increase (requires Euclidean metric). *)

  (* Covariance parameterization for `GaussianMixture` and `BayesianGaussianMixture`. *)
  datatype cov_type =
      FullCov      (* Separate unconstrained `[p, p]` covariance matrix per component. *)
    | TiedCov      (* Single shared `[p, p]` covariance matrix across all components. *)
    | DiagCov      (* Diagonal variance vector `[p]` per component. *)
    | SphericalCov (* Single scalar isotropic variance per component. *)

  (* Affinity graph construction mode for `SpectralClustering`. *)
  datatype spectral_affinity =
      RbfAffinity of real            (* Dense Gaussian RBF similarity `exp(-gamma * ||x - y||^2)`. *)
    | NearestNeighborsAffinity of int (* Symmetrized `k`-nearest-neighbor connectivity graph. *)

  (* Configuration for `fitKMeans`. *)
  type kmeans_config = {
    nClusters : int,
    init : kmeans_init,
    algo : kmeans_algo,
    nInit : int,
    maxIter : int,
    tol : real,
    seed : Word64.word
  }

  (* Configuration for `fitMiniBatchKMeans` and `partialFitMiniBatchKMeans`. *)
  type minibatch_config = {
    nClusters : int,
    batchSize : int,
    maxIter : int,
    tol : real,
    maxNoImprovement : int,
    reassignmentRatio : real,
    seed : Word64.word
  }

  (* Configuration for `fitKMedoids` (FasterPAM). *)
  type kmedoids_config = {
    nClusters : int,
    metric : Tensor.dist_metric,
    init : kmedoids_init,
    maxIter : int,
    seed : Word64.word
  }

  (* Configuration for `fitDbscan`. *)
  type dbscan_config = {
    eps : real,
    minSamples : int,
    metric : MlNeighbors.distance_metric,
    algo : MlNeighbors.neighbor_algo,
    leafSize : int
  }

  (* Configuration for `fitOptics`. *)
  type optics_config = {
    minSamples : int,
    maxEps : real option,
    metric : MlNeighbors.distance_metric,
    xi : real,
    minClusterSize : int option
  }

  (* Configuration for `fitHdbscan`. *)
  type hdbscan_config = {
    minClusterSize : int,
    minSamples : int option,
    metric : MlNeighbors.distance_metric,
    clusterSelection : hdbscan_select,
    clusterSelectionEpsilon : real,
    allowSingleCluster : bool
  }

  (* Edge in an HDBSCAN condensed cluster hierarchy tree. *)
  type condensed_node = {
    parent : int,
    child : int,
    lambdaVal : real,
    childSize : int
  }

  (* Configuration for `fitAgglomerative`. *)
  type agglomerative_config = {
    nClusters : int option,
    distanceThreshold : real option,
    linkage : linkage_method,
    metric : Tensor.dist_metric
  }

  (* Configuration for `fitGmm`. *)
  type gmm_config = {
    nComponents : int,
    covType : cov_type,
    regCovar : real,
    tol : real,
    maxIter : int,
    nInit : int,
    seed : Word64.word
  }

  (* Configuration for `fitBgmm` (Variational Dirichlet Process GMM). *)
  type bgmm_config = {
    nComponents : int,
    covType : cov_type,
    weightConcentrationPrior : real option,
    regCovar : real,
    tol : real,
    maxIter : int,
    nInit : int,
    seed : Word64.word
  }

  (* Configuration for `fitSpectral`. *)
  type spectral_config = {
    nClusters : int,
    affinity : spectral_affinity,
    nInit : int,
    seed : Word64.word
  }

  (* Configuration for `fitMeanShift`. *)
  type meanshift_config = {
    bandwidth : real option,
    binSeeding : bool,
    minBinFreq : int,
    clusterAll : bool,
    maxIter : int
  }

  (* Configuration for `fitAffinityProp`. *)
  type affinity_prop_config = {
    damping : real,
    maxIter : int,
    convergenceIter : int,
    preference : real option
  }

  (* Configuration for `fitBirch`. *)
  type birch_config = {
    threshold : real,
    branchingFactor : int,
    nClusters : int option
  }

  (* Fitted `KMeans` or `MiniBatchKMeans` clustering model. *)
  type kmeans_model

  (* Fitted `KMedoids` clustering model. *)
  type kmedoids_model

  (* Fitted `Dbscan` clustering result. *)
  type dbscan_result

  (* Fitted `Optics` reachability ordering and cluster result. *)
  type optics_result

  (* Fitted `Hdbscan` hierarchical density clustering model. *)
  type hdbscan_model

  (* Fitted `AgglomerativeClustering` model with SciPy-compatible linkage matrix. *)
  type agglomerative_model

  (* Fitted `GaussianMixture` EM model. *)
  type gmm_model

  (* Fitted `BayesianGaussianMixture` variational Dirichlet process model. *)
  type bgmm_model

  (* Fitted `SpectralClustering` result. *)
  type spectral_result

  (* Fitted `MeanShift` mode-seeking clustering model. *)
  type meanshift_model

  (* Fitted `AffinityPropagation` exemplar clustering model. *)
  type affinity_prop_model

  (* Fitted `Birch` CF-tree clustering model. *)
  type birch_model

  (* Default `KMeans` configuration (`nClusters = 8`, `KMeansPlusPlus`, `Elkan`). *)
  val defaultKMeansConfig : kmeans_config

  (* Default `MiniBatchKMeans` configuration (`nClusters = 8`, `batchSize = 256`). *)
  val defaultMiniBatchConfig : minibatch_config

  (* Default `KMedoids` configuration (`nClusters = 8`, `DistEuclidean`, `KMedoidsPlusPlus`). *)
  val defaultKMedoidsConfig : kmedoids_config

  (* Default `Dbscan` configuration (`eps = 0.5`, `minSamples = 5`, `MetricEuclidean`). *)
  val defaultDbscanConfig : dbscan_config

  (* Default `Optics` configuration (`minSamples = 5`, `xi = 0.05`, `MetricEuclidean`). *)
  val defaultOpticsConfig : optics_config

  (* Default `Hdbscan` configuration (`minClusterSize = 5`, `EomSelect`, `MetricEuclidean`). *)
  val defaultHdbscanConfig : hdbscan_config

  (* Default `AgglomerativeClustering` configuration (`nClusters = SOME 2`, `WardLinkage`). *)
  val defaultAgglomerativeConfig : agglomerative_config

  (* Default `GaussianMixture` configuration (`nComponents = 1`, `FullCov`, `regCovar = 1e~6`). *)
  val defaultGmmConfig : gmm_config

  (* Default `BayesianGaussianMixture` configuration (`nComponents = 1`, `FullCov`). *)
  val defaultBgmmConfig : bgmm_config

  (* Default `SpectralClustering` configuration (`nClusters = 8`, `RbfAffinity 1.0`). *)
  val defaultSpectralConfig : spectral_config

  (* Default `MeanShift` configuration (`binSeeding = false`, `clusterAll = true`). *)
  val defaultMeanShiftConfig : meanshift_config

  (* Default `AffinityPropagation` configuration (`damping = 0.5`, `maxIter = 200`). *)
  val defaultAffinityPropConfig : affinity_prop_config

  (* Default `Birch` configuration (`threshold = 0.5`, `branchingFactor = 50`, `nClusters = SOME 3`). *)
  val defaultBirchConfig : birch_config

  (* ---- K-Means & MiniBatch K-Means ---- *)

  (* `fitKMeans cfg x` fits K-Means clustering via `Lloyd` or `Elkan` triangle-inequality acceleration.

     Raises: `MlError.MlError` on invalid configuration, non-finite input, or fewer samples than `nClusters`. *)
  val fitKMeans : kmeans_config -> Tensor.f64 -> kmeans_model

  (* `predictKMeans m x` assigns each row of `x` to its nearest cluster center index.

     Raises: `MlError.MlError` on feature mismatch or non-finite input. *)
  val predictKMeans : kmeans_model -> Tensor.f64 -> Tensor.i64

  (* `transformKMeans m x` computes `[nSamples, nClusters]` Euclidean distances from `x` to cluster centers.

     Raises: `MlError.MlError` on feature mismatch or non-finite input. *)
  val transformKMeans : kmeans_model -> Tensor.f64 -> Tensor.f64

  (* `kmeansInfo m` returns `{centers, labels, inertia, nIter}` of fitted model `m`. *)
  val kmeansInfo : kmeans_model -> {centers : Tensor.f64, labels : Tensor.i64, inertia : real, nIter : int}

  (* `kmeansCenters m` returns the `[nClusters, nFeatures]` centroid matrix of `m`. *)
  val kmeansCenters : kmeans_model -> Tensor.f64

  (* `fromKMeansSpec spec` validates and reconstructs a `kmeans_model` from centers, labels, inertia, and `nIter`.

     Raises: `MlError.MlError` on invalid shapes, non-finite entries, or limit exceeded. *)
  val fromKMeansSpec : {centers : Tensor.f64, labels : Tensor.i64, inertia : real, nIter : int} -> kmeans_model

  (* `fitMiniBatchKMeans cfg x` fits mini-batch K-Means clustering on `x`.

     Raises: `MlError.MlError` on invalid configuration, non-finite input, or fewer samples than `nClusters`. *)
  val fitMiniBatchKMeans : minibatch_config -> Tensor.f64 -> kmeans_model

  (* `partialFitMiniBatchKMeans cfg prevOpt x` updates a mini-batch K-Means model on batch `x`.

     Raises: `MlError.MlError` on invalid configuration, feature mismatch, or non-finite input. *)
  val partialFitMiniBatchKMeans : minibatch_config -> kmeans_model option -> Tensor.f64 -> kmeans_model

  (* ---- K-Medoids (FasterPAM) ---- *)

  (* `fitKMedoids cfg x` fits K-Medoids clustering on `x` using FasterPAM eager swap acceleration.

     Raises: `MlError.MlError` on invalid configuration, non-finite input, or fewer samples than `nClusters`. *)
  val fitKMedoids : kmedoids_config -> Tensor.f64 -> kmedoids_model

  (* `predictKMedoids m x` assigns each row of `x` to its nearest medoid under the fitted metric.

     Raises: `MlError.MlError` on feature mismatch or non-finite input. *)
  val predictKMedoids : kmedoids_model -> Tensor.f64 -> Tensor.i64

  (* `transformKMedoids m x` computes `[nSamples, nClusters]` distances from `x` to each medoid.

     Raises: `MlError.MlError` on feature mismatch or non-finite input. *)
  val transformKMedoids : kmedoids_model -> Tensor.f64 -> Tensor.f64

  (* `kmedoidsInfo m` returns `{medoidIndices, medoids, labels, inertia, nIter}` of `m`. *)
  val kmedoidsInfo : kmedoids_model -> {medoidIndices : Tensor.i64, medoids : Tensor.f64, labels : Tensor.i64, inertia : real, nIter : int}

  (* ---- Density Clustering: DBSCAN, OPTICS, HDBSCAN ---- *)

  (* `fitDbscan cfg x` clusters `x` via DBSCAN density-connectivity using `MlNeighbors`.

     Noise samples receive label `~1`.

     Raises: `MlError.MlError` on invalid configuration or non-finite input. *)
  val fitDbscan : dbscan_config -> Tensor.f64 -> dbscan_result

  (* `dbscanLabels res` returns `[nSamples]` cluster labels (`~1` for noise). *)
  val dbscanLabels : dbscan_result -> Tensor.i64

  (* `dbscanCoreSampleIndices res` returns 1-D `i64` indices of core samples in ascending order. *)
  val dbscanCoreSampleIndices : dbscan_result -> Tensor.i64

  (* `dbscanComponents res` returns a copy of the core sample feature rows `[nCore, nFeatures]`. *)
  val dbscanComponents : dbscan_result -> Tensor.f64

  (* `fitOptics cfg x` computes the OPTICS reachability ordering and Xi cluster extraction on `x`.

     Raises: `MlError.MlError` on invalid configuration or non-finite input. *)
  val fitOptics : optics_config -> Tensor.f64 -> optics_result

  (* `opticsInfo res` returns `{labels, reachability, ordering, coreDistances, predecessor}`. *)
  val opticsInfo : optics_result -> {labels : Tensor.i64, reachability : Tensor.f64, ordering : Tensor.i64, coreDistances : Tensor.f64, predecessor : Tensor.i64}

  (* `opticsLabels res` returns extracted `[nSamples]` cluster labels (`~1` for noise). *)
  val opticsLabels : optics_result -> Tensor.i64

  (* `fitHdbscan cfg x` runs HDBSCAN via mutual-reachability MST, condensed tree, EOM/Leaf selection, and GLOSH.

     Raises: `MlError.MlError` on invalid configuration or non-finite input. *)
  val fitHdbscan : hdbscan_config -> Tensor.f64 -> hdbscan_model

  (* `hdbscanLabels m` returns `[nSamples]` cluster labels (`~1` for noise). *)
  val hdbscanLabels : hdbscan_model -> Tensor.i64

  (* `hdbscanProbabilities m` returns `[nSamples]` cluster membership strengths in `[0, 1]`. *)
  val hdbscanProbabilities : hdbscan_model -> Tensor.f64

  (* `outlierScores m` returns `[nSamples]` GLOSH outlier scores in `[0, 1]`. *)
  val outlierScores : hdbscan_model -> Tensor.f64

  (* `condensedTree m` returns the condensed cluster hierarchy edges of `m`. *)
  val condensedTree : hdbscan_model -> condensed_node vector

  (* `hdbscanSingleLinkage m` returns the SciPy-compatible `[n - 1, 4]` mutual-reachability linkage matrix. *)
  val hdbscanSingleLinkage : hdbscan_model -> Tensor.f64

  (* ---- Agglomerative Hierarchical Clustering & Dendrogram ---- *)

  (* `fitAgglomerative cfg x` performs exact `O(n^2)` Benzecri NN-chain hierarchical clustering on `x`.

     Raises: `MlError.MlError` on invalid configuration, incompatible Ward metric, or non-finite input. *)
  val fitAgglomerative : agglomerative_config -> Tensor.f64 -> agglomerative_model

  (* `agglomerativeLabels m` returns `[nSamples]` flat cluster labels for `m`. *)
  val agglomerativeLabels : agglomerative_model -> Tensor.i64

  (* `agglomerativeLinkage m` returns the SciPy-compatible `[n - 1, 4]` linkage matrix `[c1, c2, dist, count]`. *)
  val agglomerativeLinkage : agglomerative_model -> Tensor.f64

  (* `cutTree (linkage, k)` cuts a SciPy-compatible `[n - 1, 4]` linkage matrix into `k` clusters.

     Raises: `MlError.MlError` on invalid linkage matrix shape/entries or `k` outside `[1, n]`. *)
  val cutTree : Tensor.f64 * int -> Tensor.i64

  (* ---- Gaussian Mixture & Variational Bayesian GMM ---- *)

  (* `fitGmm cfg x` fits a Gaussian Mixture Model via EM with `FullCov`, `TiedCov`, `DiagCov`, or `SphericalCov`.

     Raises: `MlError.MlError` on invalid configuration, non-finite input, or singular covariance. *)
  val fitGmm : gmm_config -> Tensor.f64 -> gmm_model

  (* `predictGmm m x` predicts the most likely component index `[nSamples]` for rows of `x`.

     Raises: `MlError.MlError` on feature mismatch or non-finite input. *)
  val predictGmm : gmm_model -> Tensor.f64 -> Tensor.i64

  (* `predictProbaGmm m x` predicts posterior component responsibilities `[nSamples, nComponents]`.

     Raises: `MlError.MlError` on feature mismatch or non-finite input. *)
  val predictProbaGmm : gmm_model -> Tensor.f64 -> Tensor.f64

  (* `scoreSamplesGmm m x` computes per-sample log-likelihood `ln p(x_i)` for rows of `x`.

     Raises: `MlError.MlError` on feature mismatch or non-finite input. *)
  val scoreSamplesGmm : gmm_model -> Tensor.f64 -> Tensor.f64

  (* `scoreGmm m x` computes mean log-likelihood across all rows of `x`.

     Raises: `MlError.MlError` on feature mismatch or non-finite input. *)
  val scoreGmm : gmm_model -> Tensor.f64 -> real

  (* `gmmBic m x` computes the Bayesian Information Criterion on `x`.

     Raises: `MlError.MlError` on feature mismatch or non-finite input. *)
  val gmmBic : gmm_model -> Tensor.f64 -> real

  (* `gmmAic m x` computes the Akaike Information Criterion on `x`.

     Raises: `MlError.MlError` on feature mismatch or non-finite input. *)
  val gmmAic : gmm_model -> Tensor.f64 -> real

  (* `sampleGmm m {nSamples, seed}` draws `nSamples` synthetic samples and component labels `(x, y)`.

     Raises: `MlError.MlError` on `nSamples <= 0` or limit exceeded. *)
  val sampleGmm : gmm_model -> {nSamples : int, seed : Word64.word} -> Tensor.f64 * Tensor.i64

  (* `gmmParams m` returns `{weights, means, covariances, covType, converged, nIter, lowerBound}`. *)
  val gmmParams : gmm_model -> {
    weights : Tensor.f64,
    means : Tensor.f64,
    covariances : Tensor.f64,
    covType : cov_type,
    converged : bool,
    nIter : int,
    lowerBound : real
  }

  (* `fromGmmSpec spec` validates and reconstructs a `gmm_model` from weights, means, covariances, and `covType`.

     Raises: `MlError.MlError` on invalid shapes, non-finite entries, negative weights, or non-SPD covariance. *)
  val fromGmmSpec : {
    weights : Tensor.f64,
    means : Tensor.f64,
    covariances : Tensor.f64,
    covType : cov_type
  } -> gmm_model

  (* `fitBgmm cfg x` fits a Variational Dirichlet Process Gaussian Mixture Model via variational EM.

     Raises: `MlError.MlError` on invalid configuration, non-finite input, or singular covariance. *)
  val fitBgmm : bgmm_config -> Tensor.f64 -> bgmm_model

  (* `predictBgmm m x` predicts the most likely component index `[nSamples]` for rows of `x`.

     Raises: `MlError.MlError` on feature mismatch or non-finite input. *)
  val predictBgmm : bgmm_model -> Tensor.f64 -> Tensor.i64

  (* `predictProbaBgmm m x` predicts posterior component responsibilities `[nSamples, nComponents]`.

     Raises: `MlError.MlError` on feature mismatch or non-finite input. *)
  val predictProbaBgmm : bgmm_model -> Tensor.f64 -> Tensor.f64

  (* `bgmmParams m` returns variational parameters `{weights, means, covariances, covType, weightConcentration, converged, nIter, lowerBound}`. *)
  val bgmmParams : bgmm_model -> {
    weights : Tensor.f64,
    means : Tensor.f64,
    covariances : Tensor.f64,
    covType : cov_type,
    weightConcentration : Tensor.f64,
    converged : bool,
    nIter : int,
    lowerBound : real
  }

  (* ---- Spectral, MeanShift, AffinityPropagation & BIRCH ---- *)

  (* `fitSpectral cfg x` clusters `x` via `SparseLinAlg.symEigenSmallest` on the normalized graph Laplacian.

     Raises: `MlError.MlError` on invalid configuration, non-finite input, or eigensolver failure. *)
  val fitSpectral : spectral_config -> Tensor.f64 -> spectral_result

  (* `spectralLabels res` returns `[nSamples]` cluster labels from spectral clustering. *)
  val spectralLabels : spectral_result -> Tensor.i64

  (* `spectralAffinityMatrix res` returns the symmetric sparse affinity matrix used by spectral clustering. *)
  val spectralAffinityMatrix : spectral_result -> SparseLinAlg.csr_mat

  (* `estimateBandwidth {quantile, nSamples, seed} x` estimates MeanShift kernel bandwidth from pairwise k-NN quantiles.

     Raises: `MlError.MlError` on invalid `quantile` outside `(0, 1]`, empty/non-finite `x`, or invalid `nSamples`. *)
  val estimateBandwidth : {quantile : real, nSamples : int option, seed : Word64.word} -> Tensor.f64 -> real

  (* `fitMeanShift cfg x` finds density modes of `x` via iterative kernel mean shift.

     Raises: `MlError.MlError` on invalid configuration or non-finite input. *)
  val fitMeanShift : meanshift_config -> Tensor.f64 -> meanshift_model

  (* `predictMeanShift m x` assigns each row of `x` to its nearest learned mode (or `~1` when `clusterAll = false`).

     Raises: `MlError.MlError` on feature mismatch or non-finite input. *)
  val predictMeanShift : meanshift_model -> Tensor.f64 -> Tensor.i64

  (* `meanShiftInfo m` returns `{clusterCenters, labels, nIter}` of fitted MeanShift model `m`. *)
  val meanShiftInfo : meanshift_model -> {clusterCenters : Tensor.f64, labels : Tensor.i64, nIter : int}

  (* `fitAffinityProp cfg x` clusters `x` by damped responsibility/availability message passing.

     Raises: `MlError.MlError` on invalid configuration or non-finite input. *)
  val fitAffinityProp : affinity_prop_config -> Tensor.f64 -> affinity_prop_model

  (* `predictAffinityProp m x` assigns each row of `x` to its nearest exemplar.

     Raises: `MlError.MlError` on feature mismatch or non-finite input. *)
  val predictAffinityProp : affinity_prop_model -> Tensor.f64 -> Tensor.i64

  (* `affinityPropInfo m` returns `{clusterCentersIndices, clusterCenters, labels, nIter}`. *)
  val affinityPropInfo : affinity_prop_model -> {clusterCentersIndices : Tensor.i64, clusterCenters : Tensor.f64, labels : Tensor.i64, nIter : int}

  (* `fitBirch cfg x` incrementally summarizes `x` in a CF-tree and optionally merges subclusters.

     Raises: `MlError.MlError` on invalid configuration or non-finite input. *)
  val fitBirch : birch_config -> Tensor.f64 -> birch_model

  (* `predictBirch m x` assigns each row of `x` to the cluster of its nearest CF subcluster centroid.

     Raises: `MlError.MlError` on feature mismatch or non-finite input. *)
  val predictBirch : birch_model -> Tensor.f64 -> Tensor.i64

  (* `transformBirch m x` computes `[nSamples, nSubclusters]` Euclidean distances from `x` to CF subclusters.

     Raises: `MlError.MlError` on feature mismatch or non-finite input. *)
  val transformBirch : birch_model -> Tensor.f64 -> Tensor.f64

  (* `birchInfo m` returns `{subclusterCenters, subclusterLabels, labels}` of fitted BIRCH model `m`. *)
  val birchInfo : birch_model -> {subclusterCenters : Tensor.f64, subclusterLabels : Tensor.i64, labels : Tensor.i64}

  (* ---- First-Class `MlPipe` Adapters ---- *)

  (* `asKMeans cfg` wraps `fitKMeans cfg` as a first-class `MlPipe.clusterer_spec`. *)
  val asKMeans : kmeans_config -> MlPipe.clusterer_spec

  (* `asMiniBatchKMeans cfg` wraps `fitMiniBatchKMeans cfg` as a first-class `MlPipe.clusterer_spec`. *)
  val asMiniBatchKMeans : minibatch_config -> MlPipe.clusterer_spec

  (* `asKMedoids cfg` wraps `fitKMedoids cfg` as a first-class `MlPipe.clusterer_spec`. *)
  val asKMedoids : kmedoids_config -> MlPipe.clusterer_spec

  (* `asDbscan cfg` wraps `fitDbscan cfg` as a first-class `MlPipe.clusterer_spec`. *)
  val asDbscan : dbscan_config -> MlPipe.clusterer_spec

  (* `asOptics cfg` wraps `fitOptics cfg` as a first-class `MlPipe.clusterer_spec`. *)
  val asOptics : optics_config -> MlPipe.clusterer_spec

  (* `asHdbscan cfg` wraps `fitHdbscan cfg` as a first-class `MlPipe.clusterer_spec`. *)
  val asHdbscan : hdbscan_config -> MlPipe.clusterer_spec

  (* `asAgglomerative cfg` wraps `fitAgglomerative cfg` as a first-class `MlPipe.clusterer_spec`. *)
  val asAgglomerative : agglomerative_config -> MlPipe.clusterer_spec

  (* `asGmm cfg` wraps `fitGmm cfg` as a first-class `MlPipe.clusterer_spec`. *)
  val asGmm : gmm_config -> MlPipe.clusterer_spec

  (* `asBgmm cfg` wraps `fitBgmm cfg` as a first-class `MlPipe.clusterer_spec`. *)
  val asBgmm : bgmm_config -> MlPipe.clusterer_spec

  (* `asSpectral cfg` wraps `fitSpectral cfg` as a first-class `MlPipe.clusterer_spec`. *)
  val asSpectral : spectral_config -> MlPipe.clusterer_spec

  (* `asMeanShift cfg` wraps `fitMeanShift cfg` as a first-class `MlPipe.clusterer_spec`. *)
  val asMeanShift : meanshift_config -> MlPipe.clusterer_spec

  (* `asAffinityProp cfg` wraps `fitAffinityProp cfg` as a first-class `MlPipe.clusterer_spec`. *)
  val asAffinityProp : affinity_prop_config -> MlPipe.clusterer_spec

  (* `asBirch cfg` wraps `fitBirch cfg` as a first-class `MlPipe.clusterer_spec`. *)
  val asBirch : birch_config -> MlPipe.clusterer_spec
end
