# structure MlCluster

[Classical machine learning](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; [Structures](../structures.md) &rsaquo; **MlCluster**

|  |  |
| --- | --- |
| Signature | [`ML_CLUSTER`](../sig/ML_CLUSTER.md) |
| Status | required |
| Members | 116 |
| Tests | not listed |
| Source | [lib/ml/ml\_cluster.sml](../../../../lib/ml/ml_cluster.sml) |

## Synopsis

```sml
structure MlCluster :> ML_CLUSTER
```

Unsupervised clustering algorithms: Lloyd/Elkan/MiniBatch K-Means, FasterPAM
K-Medoids, DBSCAN, OPTICS, HDBSCAN, NN-chain Agglomerative, GMM, Variational
Bayesian GMM, Spectral, MeanShift, AffinityPropagation, and BIRCH.

## Members

What each means is on [`ML_CLUSTER`](../sig/ML_CLUSTER.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`affinity_prop_config`](../sig/ML_CLUSTER.md#type-affinity_prop_config) | `{convergenceIter : int, damping : real, maxIter : int, preference : real option}` |
| type | [`affinity_prop_model`](../sig/ML_CLUSTER.md#type-affinity_prop_model) | *a type of its own* |
| type | [`agglomerative_config`](../sig/ML_CLUSTER.md#type-agglomerative_config) | `{distanceThreshold : real option, linkage : linkage_method, metric : Tensor.dist_metric, nClusters : int option}` |
| type | [`agglomerative_model`](../sig/ML_CLUSTER.md#type-agglomerative_model) | *a type of its own* |
| type | [`bgmm_config`](../sig/ML_CLUSTER.md#type-bgmm_config) | `{covType : cov_type, maxIter : int, nComponents : int, nInit : int, regCovar : real, seed : Word64.word, tol : real, weightConcentrationPrior : real option}` |
| type | [`bgmm_model`](../sig/ML_CLUSTER.md#type-bgmm_model) | *a type of its own* |
| type | [`birch_config`](../sig/ML_CLUSTER.md#type-birch_config) | `{branchingFactor : int, nClusters : int option, threshold : real}` |
| type | [`birch_model`](../sig/ML_CLUSTER.md#type-birch_model) | *a type of its own* |
| type | [`condensed_node`](../sig/ML_CLUSTER.md#type-condensed_node) | `{child : int, childSize : int, lambdaVal : real, parent : int}` |
| datatype | [`cov_type`](../sig/ML_CLUSTER.md#type-cov_type) | `FullCov` &#124; `TiedCov` &#124; `DiagCov` &#124; `SphericalCov` |
| type | [`dbscan_config`](../sig/ML_CLUSTER.md#type-dbscan_config) | `{algo : MlNeighbors.neighbor_algo, eps : real, leafSize : int, metric : MlNeighbors.distance_metric, minSamples : int}` |
| type | [`dbscan_result`](../sig/ML_CLUSTER.md#type-dbscan_result) | *a type of its own* |
| type | [`gmm_config`](../sig/ML_CLUSTER.md#type-gmm_config) | `{covType : cov_type, maxIter : int, nComponents : int, nInit : int, regCovar : real, seed : Word64.word, tol : real}` |
| type | [`gmm_model`](../sig/ML_CLUSTER.md#type-gmm_model) | *a type of its own* |
| type | [`hdbscan_config`](../sig/ML_CLUSTER.md#type-hdbscan_config) | `{allowSingleCluster : bool, clusterSelection : hdbscan_select, clusterSelectionEpsilon : real, metric : MlNeighbors.distance_metric, minClusterSize : int, minSamples : int option}` |
| type | [`hdbscan_model`](../sig/ML_CLUSTER.md#type-hdbscan_model) | *a type of its own* |
| datatype | [`hdbscan_select`](../sig/ML_CLUSTER.md#type-hdbscan_select) | `EomSelect` &#124; `LeafSelect` |
| datatype | [`kmeans_algo`](../sig/ML_CLUSTER.md#type-kmeans_algo) | `Lloyd` &#124; `Elkan` |
| type | [`kmeans_config`](../sig/ML_CLUSTER.md#type-kmeans_config) | `{algo : kmeans_algo, init : kmeans_init, maxIter : int, nClusters : int, nInit : int, seed : Word64.word, tol : real}` |
| datatype | [`kmeans_init`](../sig/ML_CLUSTER.md#type-kmeans_init) | `KMeansPlusPlus` &#124; `RandomInit` |
| type | [`kmeans_model`](../sig/ML_CLUSTER.md#type-kmeans_model) | *a type of its own* |
| type | [`kmedoids_config`](../sig/ML_CLUSTER.md#type-kmedoids_config) | `{init : kmedoids_init, maxIter : int, metric : Tensor.dist_metric, nClusters : int, seed : Word64.word}` |
| datatype | [`kmedoids_init`](../sig/ML_CLUSTER.md#type-kmedoids_init) | `KMedoidsPlusPlus` &#124; `BuildInit` &#124; `RandomMedoids` |
| type | [`kmedoids_model`](../sig/ML_CLUSTER.md#type-kmedoids_model) | *a type of its own* |
| datatype | [`linkage_method`](../sig/ML_CLUSTER.md#type-linkage_method) | `SingleLinkage` &#124; `CompleteLinkage` &#124; `AverageLinkage` &#124; `WardLinkage` |
| type | [`meanshift_config`](../sig/ML_CLUSTER.md#type-meanshift_config) | `{bandwidth : real option, binSeeding : bool, clusterAll : bool, maxIter : int, minBinFreq : int}` |
| type | [`meanshift_model`](../sig/ML_CLUSTER.md#type-meanshift_model) | *a type of its own* |
| type | [`minibatch_config`](../sig/ML_CLUSTER.md#type-minibatch_config) | `{batchSize : int, maxIter : int, maxNoImprovement : int, nClusters : int, reassignmentRatio : real, seed : Word64.word, tol : real}` |
| type | [`optics_config`](../sig/ML_CLUSTER.md#type-optics_config) | `{maxEps : real option, metric : MlNeighbors.distance_metric, minClusterSize : int option, minSamples : int, xi : real}` |
| type | [`optics_result`](../sig/ML_CLUSTER.md#type-optics_result) | *a type of its own* |
| datatype | [`spectral_affinity`](../sig/ML_CLUSTER.md#type-spectral_affinity) | `RbfAffinity` &#124; `NearestNeighborsAffinity` |
| type | [`spectral_config`](../sig/ML_CLUSTER.md#type-spectral_config) | `{affinity : spectral_affinity, nClusters : int, nInit : int, seed : Word64.word}` |
| type | [`spectral_result`](../sig/ML_CLUSTER.md#type-spectral_result) | *a type of its own* |
| val | [`affinityPropInfo`](../sig/ML_CLUSTER.md#val-affinitypropinfo) | `affinity_prop_model -> {clusterCenters : real Tensor.t, clusterCentersIndices : Int64.int Tensor.t, labels : Int64.int Tensor.t, nIter : int}` |
| val | [`agglomerativeLabels`](../sig/ML_CLUSTER.md#val-agglomerativelabels) | `agglomerative_model -> Int64.int Tensor.t` |
| val | [`agglomerativeLinkage`](../sig/ML_CLUSTER.md#val-agglomerativelinkage) | `agglomerative_model -> real Tensor.t` |
| val | [`asAffinityProp`](../sig/ML_CLUSTER.md#val-asaffinityprop) | `affinity_prop_config -> {fit : real Tensor.t -> {labels : Int64.int Tensor.t, name : string, predict : (real Tensor.t -> Int64.int Tensor.t) option}, name : string}` |
| val | [`asAgglomerative`](../sig/ML_CLUSTER.md#val-asagglomerative) | `agglomerative_config -> {fit : real Tensor.t -> {labels : Int64.int Tensor.t, name : string, predict : (real Tensor.t -> Int64.int Tensor.t) option}, name : string}` |
| val | [`asBgmm`](../sig/ML_CLUSTER.md#val-asbgmm) | `bgmm_config -> {fit : real Tensor.t -> {labels : Int64.int Tensor.t, name : string, predict : (real Tensor.t -> Int64.int Tensor.t) option}, name : string}` |
| val | [`asBirch`](../sig/ML_CLUSTER.md#val-asbirch) | `birch_config -> {fit : real Tensor.t -> {labels : Int64.int Tensor.t, name : string, predict : (real Tensor.t -> Int64.int Tensor.t) option}, name : string}` |
| val | [`asDbscan`](../sig/ML_CLUSTER.md#val-asdbscan) | `dbscan_config -> {fit : real Tensor.t -> {labels : Int64.int Tensor.t, name : string, predict : (real Tensor.t -> Int64.int Tensor.t) option}, name : string}` |
| val | [`asGmm`](../sig/ML_CLUSTER.md#val-asgmm) | `gmm_config -> {fit : real Tensor.t -> {labels : Int64.int Tensor.t, name : string, predict : (real Tensor.t -> Int64.int Tensor.t) option}, name : string}` |
| val | [`asHdbscan`](../sig/ML_CLUSTER.md#val-ashdbscan) | `hdbscan_config -> {fit : real Tensor.t -> {labels : Int64.int Tensor.t, name : string, predict : (real Tensor.t -> Int64.int Tensor.t) option}, name : string}` |
| val | [`asKMeans`](../sig/ML_CLUSTER.md#val-askmeans) | `kmeans_config -> {fit : real Tensor.t -> {labels : Int64.int Tensor.t, name : string, predict : (real Tensor.t -> Int64.int Tensor.t) option}, name : string}` |
| val | [`asKMedoids`](../sig/ML_CLUSTER.md#val-askmedoids) | `kmedoids_config -> {fit : real Tensor.t -> {labels : Int64.int Tensor.t, name : string, predict : (real Tensor.t -> Int64.int Tensor.t) option}, name : string}` |
| val | [`asMeanShift`](../sig/ML_CLUSTER.md#val-asmeanshift) | `meanshift_config -> {fit : real Tensor.t -> {labels : Int64.int Tensor.t, name : string, predict : (real Tensor.t -> Int64.int Tensor.t) option}, name : string}` |
| val | [`asMiniBatchKMeans`](../sig/ML_CLUSTER.md#val-asminibatchkmeans) | `minibatch_config -> {fit : real Tensor.t -> {labels : Int64.int Tensor.t, name : string, predict : (real Tensor.t -> Int64.int Tensor.t) option}, name : string}` |
| val | [`asOptics`](../sig/ML_CLUSTER.md#val-asoptics) | `optics_config -> {fit : real Tensor.t -> {labels : Int64.int Tensor.t, name : string, predict : (real Tensor.t -> Int64.int Tensor.t) option}, name : string}` |
| val | [`asSpectral`](../sig/ML_CLUSTER.md#val-asspectral) | `spectral_config -> {fit : real Tensor.t -> {labels : Int64.int Tensor.t, name : string, predict : (real Tensor.t -> Int64.int Tensor.t) option}, name : string}` |
| val | [`bgmmParams`](../sig/ML_CLUSTER.md#val-bgmmparams) | `bgmm_model -> {converged : bool, covType : cov_type, covariances : real Tensor.t, lowerBound : real, means : real Tensor.t, nIter : int, weightConcentration : real Tensor.t, weights : real Tensor.t}` |
| val | [`birchInfo`](../sig/ML_CLUSTER.md#val-birchinfo) | `birch_model -> {labels : Int64.int Tensor.t, subclusterCenters : real Tensor.t, subclusterLabels : Int64.int Tensor.t}` |
| val | [`condensedTree`](../sig/ML_CLUSTER.md#val-condensedtree) | `hdbscan_model -> condensed_node vector` |
| val | [`cutTree`](../sig/ML_CLUSTER.md#val-cuttree) | `real Tensor.t * int -> Int64.int Tensor.t` |
| val | [`dbscanComponents`](../sig/ML_CLUSTER.md#val-dbscancomponents) | `dbscan_result -> real Tensor.t` |
| val | [`dbscanCoreSampleIndices`](../sig/ML_CLUSTER.md#val-dbscancoresampleindices) | `dbscan_result -> Int64.int Tensor.t` |
| val | [`dbscanLabels`](../sig/ML_CLUSTER.md#val-dbscanlabels) | `dbscan_result -> Int64.int Tensor.t` |
| val | [`defaultAffinityPropConfig`](../sig/ML_CLUSTER.md#val-defaultaffinitypropconfig) | `affinity_prop_config` |
| val | [`defaultAgglomerativeConfig`](../sig/ML_CLUSTER.md#val-defaultagglomerativeconfig) | `agglomerative_config` |
| val | [`defaultBgmmConfig`](../sig/ML_CLUSTER.md#val-defaultbgmmconfig) | `bgmm_config` |
| val | [`defaultBirchConfig`](../sig/ML_CLUSTER.md#val-defaultbirchconfig) | `birch_config` |
| val | [`defaultDbscanConfig`](../sig/ML_CLUSTER.md#val-defaultdbscanconfig) | `dbscan_config` |
| val | [`defaultGmmConfig`](../sig/ML_CLUSTER.md#val-defaultgmmconfig) | `gmm_config` |
| val | [`defaultHdbscanConfig`](../sig/ML_CLUSTER.md#val-defaulthdbscanconfig) | `hdbscan_config` |
| val | [`defaultKMeansConfig`](../sig/ML_CLUSTER.md#val-defaultkmeansconfig) | `kmeans_config` |
| val | [`defaultKMedoidsConfig`](../sig/ML_CLUSTER.md#val-defaultkmedoidsconfig) | `kmedoids_config` |
| val | [`defaultMeanShiftConfig`](../sig/ML_CLUSTER.md#val-defaultmeanshiftconfig) | `meanshift_config` |
| val | [`defaultMiniBatchConfig`](../sig/ML_CLUSTER.md#val-defaultminibatchconfig) | `minibatch_config` |
| val | [`defaultOpticsConfig`](../sig/ML_CLUSTER.md#val-defaultopticsconfig) | `optics_config` |
| val | [`defaultSpectralConfig`](../sig/ML_CLUSTER.md#val-defaultspectralconfig) | `spectral_config` |
| val | [`estimateBandwidth`](../sig/ML_CLUSTER.md#val-estimatebandwidth) | `{nSamples : int option, quantile : real, seed : Word64.word} -> real Tensor.t -> real` |
| val | [`fitAffinityProp`](../sig/ML_CLUSTER.md#val-fitaffinityprop) | `affinity_prop_config -> real Tensor.t -> affinity_prop_model` |
| val | [`fitAgglomerative`](../sig/ML_CLUSTER.md#val-fitagglomerative) | `agglomerative_config -> real Tensor.t -> agglomerative_model` |
| val | [`fitBgmm`](../sig/ML_CLUSTER.md#val-fitbgmm) | `bgmm_config -> real Tensor.t -> bgmm_model` |
| val | [`fitBirch`](../sig/ML_CLUSTER.md#val-fitbirch) | `birch_config -> real Tensor.t -> birch_model` |
| val | [`fitDbscan`](../sig/ML_CLUSTER.md#val-fitdbscan) | `dbscan_config -> real Tensor.t -> dbscan_result` |
| val | [`fitGmm`](../sig/ML_CLUSTER.md#val-fitgmm) | `gmm_config -> real Tensor.t -> gmm_model` |
| val | [`fitHdbscan`](../sig/ML_CLUSTER.md#val-fithdbscan) | `hdbscan_config -> real Tensor.t -> hdbscan_model` |
| val | [`fitKMeans`](../sig/ML_CLUSTER.md#val-fitkmeans) | `kmeans_config -> real Tensor.t -> kmeans_model` |
| val | [`fitKMedoids`](../sig/ML_CLUSTER.md#val-fitkmedoids) | `kmedoids_config -> real Tensor.t -> kmedoids_model` |
| val | [`fitMeanShift`](../sig/ML_CLUSTER.md#val-fitmeanshift) | `meanshift_config -> real Tensor.t -> meanshift_model` |
| val | [`fitMiniBatchKMeans`](../sig/ML_CLUSTER.md#val-fitminibatchkmeans) | `minibatch_config -> real Tensor.t -> kmeans_model` |
| val | [`fitOptics`](../sig/ML_CLUSTER.md#val-fitoptics) | `optics_config -> real Tensor.t -> optics_result` |
| val | [`fitSpectral`](../sig/ML_CLUSTER.md#val-fitspectral) | `spectral_config -> real Tensor.t -> spectral_result` |
| val | [`fromGmmSpec`](../sig/ML_CLUSTER.md#val-fromgmmspec) | `{covType : cov_type, covariances : real Tensor.t, means : real Tensor.t, weights : real Tensor.t} -> gmm_model` |
| val | [`fromKMeansSpec`](../sig/ML_CLUSTER.md#val-fromkmeansspec) | `{centers : real Tensor.t, inertia : real, labels : Int64.int Tensor.t, nIter : int} -> kmeans_model` |
| val | [`gmmAic`](../sig/ML_CLUSTER.md#val-gmmaic) | `gmm_model -> real Tensor.t -> real` |
| val | [`gmmBic`](../sig/ML_CLUSTER.md#val-gmmbic) | `gmm_model -> real Tensor.t -> real` |
| val | [`gmmParams`](../sig/ML_CLUSTER.md#val-gmmparams) | `gmm_model -> {converged : bool, covType : cov_type, covariances : real Tensor.t, lowerBound : real, means : real Tensor.t, nIter : int, weights : real Tensor.t}` |
| val | [`hdbscanLabels`](../sig/ML_CLUSTER.md#val-hdbscanlabels) | `hdbscan_model -> Int64.int Tensor.t` |
| val | [`hdbscanProbabilities`](../sig/ML_CLUSTER.md#val-hdbscanprobabilities) | `hdbscan_model -> real Tensor.t` |
| val | [`hdbscanSingleLinkage`](../sig/ML_CLUSTER.md#val-hdbscansinglelinkage) | `hdbscan_model -> real Tensor.t` |
| val | [`kmeansCenters`](../sig/ML_CLUSTER.md#val-kmeanscenters) | `kmeans_model -> real Tensor.t` |
| val | [`kmeansInfo`](../sig/ML_CLUSTER.md#val-kmeansinfo) | `kmeans_model -> {centers : real Tensor.t, inertia : real, labels : Int64.int Tensor.t, nIter : int}` |
| val | [`kmedoidsInfo`](../sig/ML_CLUSTER.md#val-kmedoidsinfo) | `kmedoids_model -> {inertia : real, labels : Int64.int Tensor.t, medoidIndices : Int64.int Tensor.t, medoids : real Tensor.t, nIter : int}` |
| val | [`meanShiftInfo`](../sig/ML_CLUSTER.md#val-meanshiftinfo) | `meanshift_model -> {clusterCenters : real Tensor.t, labels : Int64.int Tensor.t, nIter : int}` |
| val | [`opticsInfo`](../sig/ML_CLUSTER.md#val-opticsinfo) | `optics_result -> {coreDistances : real Tensor.t, labels : Int64.int Tensor.t, ordering : Int64.int Tensor.t, predecessor : Int64.int Tensor.t, reachability : real Tensor.t}` |
| val | [`opticsLabels`](../sig/ML_CLUSTER.md#val-opticslabels) | `optics_result -> Int64.int Tensor.t` |
| val | [`outlierScores`](../sig/ML_CLUSTER.md#val-outlierscores) | `hdbscan_model -> real Tensor.t` |
| val | [`partialFitMiniBatchKMeans`](../sig/ML_CLUSTER.md#val-partialfitminibatchkmeans) | `minibatch_config -> kmeans_model option -> real Tensor.t -> kmeans_model` |
| val | [`predictAffinityProp`](../sig/ML_CLUSTER.md#val-predictaffinityprop) | `affinity_prop_model -> real Tensor.t -> Int64.int Tensor.t` |
| val | [`predictBgmm`](../sig/ML_CLUSTER.md#val-predictbgmm) | `bgmm_model -> real Tensor.t -> Int64.int Tensor.t` |
| val | [`predictBirch`](../sig/ML_CLUSTER.md#val-predictbirch) | `birch_model -> real Tensor.t -> Int64.int Tensor.t` |
| val | [`predictGmm`](../sig/ML_CLUSTER.md#val-predictgmm) | `gmm_model -> real Tensor.t -> Int64.int Tensor.t` |
| val | [`predictKMeans`](../sig/ML_CLUSTER.md#val-predictkmeans) | `kmeans_model -> real Tensor.t -> Int64.int Tensor.t` |
| val | [`predictKMedoids`](../sig/ML_CLUSTER.md#val-predictkmedoids) | `kmedoids_model -> real Tensor.t -> Int64.int Tensor.t` |
| val | [`predictMeanShift`](../sig/ML_CLUSTER.md#val-predictmeanshift) | `meanshift_model -> real Tensor.t -> Int64.int Tensor.t` |
| val | [`predictProbaBgmm`](../sig/ML_CLUSTER.md#val-predictprobabgmm) | `bgmm_model -> real Tensor.t -> real Tensor.t` |
| val | [`predictProbaGmm`](../sig/ML_CLUSTER.md#val-predictprobagmm) | `gmm_model -> real Tensor.t -> real Tensor.t` |
| val | [`sampleGmm`](../sig/ML_CLUSTER.md#val-samplegmm) | `gmm_model -> {nSamples : int, seed : Word64.word} -> real Tensor.t * Int64.int Tensor.t` |
| val | [`scoreGmm`](../sig/ML_CLUSTER.md#val-scoregmm) | `gmm_model -> real Tensor.t -> real` |
| val | [`scoreSamplesGmm`](../sig/ML_CLUSTER.md#val-scoresamplesgmm) | `gmm_model -> real Tensor.t -> real Tensor.t` |
| val | [`spectralAffinityMatrix`](../sig/ML_CLUSTER.md#val-spectralaffinitymatrix) | `spectral_result -> SparseLinAlg.csr_mat` |
| val | [`spectralLabels`](../sig/ML_CLUSTER.md#val-spectrallabels) | `spectral_result -> Int64.int Tensor.t` |
| val | [`transformBirch`](../sig/ML_CLUSTER.md#val-transformbirch) | `birch_model -> real Tensor.t -> real Tensor.t` |
| val | [`transformKMeans`](../sig/ML_CLUSTER.md#val-transformkmeans) | `kmeans_model -> real Tensor.t -> real Tensor.t` |
| val | [`transformKMedoids`](../sig/ML_CLUSTER.md#val-transformkmedoids) | `kmedoids_model -> real Tensor.t -> real Tensor.t` |

---

<sub>Generated by runedoc from lib/ml/ml\_cluster.sml; do not edit.</sub>
