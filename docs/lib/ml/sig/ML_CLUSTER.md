# signature ML_CLUSTER

[Classical machine learning](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **ML_CLUSTER**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 116 of 116 entries documented |
| Tests | not listed |
| Source | [lib/ml/ml\_cluster\_sig.sml](../../../../lib/ml/ml_cluster_sig.sml) |

## Synopsis

```sml
signature ML_CLUSTER
structure MlCluster :> ML_CLUSTER
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MlCluster`](../str/MlCluster.md) | Unsupervised clustering algorithms: Lloyd/Elkan/MiniBatch K-Means, FasterPAM K-Medoids, DBSCAN, OPTICS, HDBSCAN, NN-chain Agglomerative, GMM, Variational Bayesian GMM, Spectral, MeanShift, AffinityPropagation, and BIRCH. | [lib/ml/ml\_cluster.sml](../../../../lib/ml/ml_cluster.sml) |

Unsupervised clustering algorithms: Lloyd/Elkan/MiniBatch K-Means, FasterPAM
K-Medoids, DBSCAN, OPTICS, HDBSCAN, NN-chain Agglomerative, GMM, Variational
Bayesian GMM, Spectral, MeanShift, AffinityPropagation, and BIRCH.

External equivalents: `scikit-learn` (sklearn.cluster, sklearn.mixture),
scipy.cluster.hierarchy, `hdbscan`, R `stats::kmeans`/`hclust`/`mclust`,
Julia Clustering.jl, Rust `linfa-clustering`.

## Contents

[K-Means &amp; MiniBatch K-Means](#k-means--minibatch-k-means) &middot;
[K-Medoids (FasterPAM)](#k-medoids-fasterpam) &middot;
[Density Clustering: DBSCAN, OPTICS, HDBSCAN](#density-clustering-dbscan-optics-hdbscan) &middot;
[Agglomerative Hierarchical Clustering &amp; Dendrogram](#agglomerative-hierarchical-clustering--dendrogram) &middot;
[Gaussian Mixture &amp; Variational Bayesian GMM](#gaussian-mixture--variational-bayesian-gmm) &middot;
[Spectral, MeanShift, AffinityPropagation &amp; BIRCH](#spectral-meanshift-affinitypropagation--birch) &middot;
[First-Class \`MlPipe\` Adapters](#first-class-mlpipe-adapters)

## Interface

<pre>
signature ML_CLUSTER =
sig
  datatype <a href="#type-kmeans_init">kmeans_init</a> =
      <a href="#con-kmeansplusplus">KMeansPlusPlus</a>
    | <a href="#con-randominit">RandomInit</a>
  datatype <a href="#type-kmeans_algo">kmeans_algo</a> =
      <a href="#con-lloyd">Lloyd</a>
    | <a href="#con-elkan">Elkan</a>
  datatype <a href="#type-kmedoids_init">kmedoids_init</a> =
      <a href="#con-kmedoidsplusplus">KMedoidsPlusPlus</a>
    | <a href="#con-buildinit">BuildInit</a>
    | <a href="#con-randommedoids">RandomMedoids</a>
  datatype <a href="#type-hdbscan_select">hdbscan_select</a> =
      <a href="#con-eomselect">EomSelect</a>
    | <a href="#con-leafselect">LeafSelect</a>
  datatype <a href="#type-linkage_method">linkage_method</a> =
      <a href="#con-singlelinkage">SingleLinkage</a>
    | <a href="#con-completelinkage">CompleteLinkage</a>
    | <a href="#con-averagelinkage">AverageLinkage</a>
    | <a href="#con-wardlinkage">WardLinkage</a>
  datatype <a href="#type-cov_type">cov_type</a> =
      <a href="#con-fullcov">FullCov</a>
    | <a href="#con-tiedcov">TiedCov</a>
    | <a href="#con-diagcov">DiagCov</a>
    | <a href="#con-sphericalcov">SphericalCov</a>
  datatype <a href="#type-spectral_affinity">spectral_affinity</a> =
      <a href="#con-rbfaffinity">RbfAffinity</a> of real
    | <a href="#con-nearestneighborsaffinity">NearestNeighborsAffinity</a> of int
  type <a href="#type-kmeans_config">kmeans_config</a> = {
    <a href="#fld-kmeans_config.nclusters">nClusters</a> : int,
    <a href="#fld-kmeans_config.init">init</a> : kmeans_init,
    <a href="#fld-kmeans_config.algo">algo</a> : kmeans_algo,
    <a href="#fld-kmeans_config.ninit">nInit</a> : int,
    <a href="#fld-kmeans_config.maxiter">maxIter</a> : int,
    <a href="#fld-kmeans_config.tol">tol</a> : real,
    <a href="#fld-kmeans_config.seed">seed</a> : Word64.word
  }
  type <a href="#type-minibatch_config">minibatch_config</a> = {
    <a href="#fld-minibatch_config.nclusters">nClusters</a> : int,
    <a href="#fld-minibatch_config.batchsize">batchSize</a> : int,
    <a href="#fld-minibatch_config.maxiter">maxIter</a> : int,
    <a href="#fld-minibatch_config.tol">tol</a> : real,
    <a href="#fld-minibatch_config.maxnoimprovement">maxNoImprovement</a> : int,
    <a href="#fld-minibatch_config.reassignmentratio">reassignmentRatio</a> : real,
    <a href="#fld-minibatch_config.seed">seed</a> : Word64.word
  }
  type <a href="#type-kmedoids_config">kmedoids_config</a> = {
    <a href="#fld-kmedoids_config.nclusters">nClusters</a> : int,
    <a href="#fld-kmedoids_config.metric">metric</a> : Tensor.dist_metric,
    <a href="#fld-kmedoids_config.init">init</a> : kmedoids_init,
    <a href="#fld-kmedoids_config.maxiter">maxIter</a> : int,
    <a href="#fld-kmedoids_config.seed">seed</a> : Word64.word
  }
  type <a href="#type-dbscan_config">dbscan_config</a> = {
    <a href="#fld-dbscan_config.eps">eps</a> : real,
    <a href="#fld-dbscan_config.minsamples">minSamples</a> : int,
    <a href="#fld-dbscan_config.metric">metric</a> : MlNeighbors.distance_metric,
    <a href="#fld-dbscan_config.algo">algo</a> : MlNeighbors.neighbor_algo,
    <a href="#fld-dbscan_config.leafsize">leafSize</a> : int
  }
  type <a href="#type-optics_config">optics_config</a> = {
    <a href="#fld-optics_config.minsamples">minSamples</a> : int,
    <a href="#fld-optics_config.maxeps">maxEps</a> : real option,
    <a href="#fld-optics_config.metric">metric</a> : MlNeighbors.distance_metric,
    <a href="#fld-optics_config.xi">xi</a> : real,
    <a href="#fld-optics_config.minclustersize">minClusterSize</a> : int option
  }
  type <a href="#type-hdbscan_config">hdbscan_config</a> = {
    <a href="#fld-hdbscan_config.minclustersize">minClusterSize</a> : int,
    <a href="#fld-hdbscan_config.minsamples">minSamples</a> : int option,
    <a href="#fld-hdbscan_config.metric">metric</a> : MlNeighbors.distance_metric,
    <a href="#fld-hdbscan_config.clusterselection">clusterSelection</a> : hdbscan_select,
    <a href="#fld-hdbscan_config.clusterselectionepsilon">clusterSelectionEpsilon</a> : real,
    <a href="#fld-hdbscan_config.allowsinglecluster">allowSingleCluster</a> : bool
  }
  type <a href="#type-condensed_node">condensed_node</a> = {
    <a href="#fld-condensed_node.parent">parent</a> : int,
    <a href="#fld-condensed_node.child">child</a> : int,
    <a href="#fld-condensed_node.lambdaval">lambdaVal</a> : real,
    <a href="#fld-condensed_node.childsize">childSize</a> : int
  }
  type <a href="#type-agglomerative_config">agglomerative_config</a> = {
    <a href="#fld-agglomerative_config.nclusters">nClusters</a> : int option,
    <a href="#fld-agglomerative_config.distancethreshold">distanceThreshold</a> : real option,
    <a href="#fld-agglomerative_config.linkage">linkage</a> : linkage_method,
    <a href="#fld-agglomerative_config.metric">metric</a> : Tensor.dist_metric
  }
  type <a href="#type-gmm_config">gmm_config</a> = {
    <a href="#fld-gmm_config.ncomponents">nComponents</a> : int,
    <a href="#fld-gmm_config.covtype">covType</a> : cov_type,
    <a href="#fld-gmm_config.regcovar">regCovar</a> : real,
    <a href="#fld-gmm_config.tol">tol</a> : real,
    <a href="#fld-gmm_config.maxiter">maxIter</a> : int,
    <a href="#fld-gmm_config.ninit">nInit</a> : int,
    <a href="#fld-gmm_config.seed">seed</a> : Word64.word
  }
  type <a href="#type-bgmm_config">bgmm_config</a> = {
    <a href="#fld-bgmm_config.ncomponents">nComponents</a> : int,
    <a href="#fld-bgmm_config.covtype">covType</a> : cov_type,
    <a href="#fld-bgmm_config.weightconcentrationprior">weightConcentrationPrior</a> : real option,
    <a href="#fld-bgmm_config.regcovar">regCovar</a> : real,
    <a href="#fld-bgmm_config.tol">tol</a> : real,
    <a href="#fld-bgmm_config.maxiter">maxIter</a> : int,
    <a href="#fld-bgmm_config.ninit">nInit</a> : int,
    <a href="#fld-bgmm_config.seed">seed</a> : Word64.word
  }
  type <a href="#type-spectral_config">spectral_config</a> = {
    <a href="#fld-spectral_config.nclusters">nClusters</a> : int,
    <a href="#fld-spectral_config.affinity">affinity</a> : spectral_affinity,
    <a href="#fld-spectral_config.ninit">nInit</a> : int,
    <a href="#fld-spectral_config.seed">seed</a> : Word64.word
  }
  type <a href="#type-meanshift_config">meanshift_config</a> = {
    <a href="#fld-meanshift_config.bandwidth">bandwidth</a> : real option,
    <a href="#fld-meanshift_config.binseeding">binSeeding</a> : bool,
    <a href="#fld-meanshift_config.minbinfreq">minBinFreq</a> : int,
    <a href="#fld-meanshift_config.clusterall">clusterAll</a> : bool,
    <a href="#fld-meanshift_config.maxiter">maxIter</a> : int
  }
  type <a href="#type-affinity_prop_config">affinity_prop_config</a> = {
    <a href="#fld-affinity_prop_config.damping">damping</a> : real,
    <a href="#fld-affinity_prop_config.maxiter">maxIter</a> : int,
    <a href="#fld-affinity_prop_config.convergenceiter">convergenceIter</a> : int,
    <a href="#fld-affinity_prop_config.preference">preference</a> : real option
  }
  type <a href="#type-birch_config">birch_config</a> = {
    <a href="#fld-birch_config.threshold">threshold</a> : real,
    <a href="#fld-birch_config.branchingfactor">branchingFactor</a> : int,
    <a href="#fld-birch_config.nclusters">nClusters</a> : int option
  }
  type <a href="#type-kmeans_model">kmeans_model</a>
  type <a href="#type-kmedoids_model">kmedoids_model</a>
  type <a href="#type-dbscan_result">dbscan_result</a>
  type <a href="#type-optics_result">optics_result</a>
  type <a href="#type-hdbscan_model">hdbscan_model</a>
  type <a href="#type-agglomerative_model">agglomerative_model</a>
  type <a href="#type-gmm_model">gmm_model</a>
  type <a href="#type-bgmm_model">bgmm_model</a>
  type <a href="#type-spectral_result">spectral_result</a>
  type <a href="#type-meanshift_model">meanshift_model</a>
  type <a href="#type-affinity_prop_model">affinity_prop_model</a>
  type <a href="#type-birch_model">birch_model</a>
  val <a href="#val-defaultkmeansconfig">defaultKMeansConfig</a> : kmeans_config
  val <a href="#val-defaultminibatchconfig">defaultMiniBatchConfig</a> : minibatch_config
  val <a href="#val-defaultkmedoidsconfig">defaultKMedoidsConfig</a> : kmedoids_config
  val <a href="#val-defaultdbscanconfig">defaultDbscanConfig</a> : dbscan_config
  val <a href="#val-defaultopticsconfig">defaultOpticsConfig</a> : optics_config
  val <a href="#val-defaulthdbscanconfig">defaultHdbscanConfig</a> : hdbscan_config
  val <a href="#val-defaultagglomerativeconfig">defaultAgglomerativeConfig</a> : agglomerative_config
  val <a href="#val-defaultgmmconfig">defaultGmmConfig</a> : gmm_config
  val <a href="#val-defaultbgmmconfig">defaultBgmmConfig</a> : bgmm_config
  val <a href="#val-defaultspectralconfig">defaultSpectralConfig</a> : spectral_config
  val <a href="#val-defaultmeanshiftconfig">defaultMeanShiftConfig</a> : meanshift_config
  val <a href="#val-defaultaffinitypropconfig">defaultAffinityPropConfig</a> : affinity_prop_config
  val <a href="#val-defaultbirchconfig">defaultBirchConfig</a> : birch_config
  val <a href="#val-fitkmeans">fitKMeans</a> : kmeans_config -&gt; Tensor.f64 -&gt; kmeans_model
  val <a href="#val-predictkmeans">predictKMeans</a> : kmeans_model -&gt; Tensor.f64 -&gt; Tensor.i64
  val <a href="#val-transformkmeans">transformKMeans</a> : kmeans_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-kmeansinfo">kmeansInfo</a> : kmeans_model -&gt; {<a href="#fld-kmeansinfo.centers">centers</a> : Tensor.f64, <a href="#fld-kmeansinfo.labels">labels</a> : Tensor.i64, <a href="#fld-kmeansinfo.inertia">inertia</a> : real, <a href="#fld-kmeansinfo.niter">nIter</a> : int}
  val <a href="#val-kmeanscenters">kmeansCenters</a> : kmeans_model -&gt; Tensor.f64
  val <a href="#val-fromkmeansspec">fromKMeansSpec</a> : {<a href="#fld-fromkmeansspec.centers">centers</a> : Tensor.f64, <a href="#fld-fromkmeansspec.labels">labels</a> : Tensor.i64, <a href="#fld-fromkmeansspec.inertia">inertia</a> : real, <a href="#fld-fromkmeansspec.niter">nIter</a> : int} -&gt; kmeans_model
  val <a href="#val-fitminibatchkmeans">fitMiniBatchKMeans</a> : minibatch_config -&gt; Tensor.f64 -&gt; kmeans_model
  val <a href="#val-partialfitminibatchkmeans">partialFitMiniBatchKMeans</a> : minibatch_config -&gt; kmeans_model option -&gt; Tensor.f64 -&gt; kmeans_model
  val <a href="#val-fitkmedoids">fitKMedoids</a> : kmedoids_config -&gt; Tensor.f64 -&gt; kmedoids_model
  val <a href="#val-predictkmedoids">predictKMedoids</a> : kmedoids_model -&gt; Tensor.f64 -&gt; Tensor.i64
  val <a href="#val-transformkmedoids">transformKMedoids</a> : kmedoids_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-kmedoidsinfo">kmedoidsInfo</a> : kmedoids_model -&gt; {<a href="#fld-kmedoidsinfo.medoidindices">medoidIndices</a> : Tensor.i64, <a href="#fld-kmedoidsinfo.medoids">medoids</a> : Tensor.f64, <a href="#fld-kmedoidsinfo.labels">labels</a> : Tensor.i64, <a href="#fld-kmedoidsinfo.inertia">inertia</a> : real, <a href="#fld-kmedoidsinfo.niter">nIter</a> : int}
  val <a href="#val-fitdbscan">fitDbscan</a> : dbscan_config -&gt; Tensor.f64 -&gt; dbscan_result
  val <a href="#val-dbscanlabels">dbscanLabels</a> : dbscan_result -&gt; Tensor.i64
  val <a href="#val-dbscancoresampleindices">dbscanCoreSampleIndices</a> : dbscan_result -&gt; Tensor.i64
  val <a href="#val-dbscancomponents">dbscanComponents</a> : dbscan_result -&gt; Tensor.f64
  val <a href="#val-fitoptics">fitOptics</a> : optics_config -&gt; Tensor.f64 -&gt; optics_result
  val <a href="#val-opticsinfo">opticsInfo</a> : optics_result -&gt; {<a href="#fld-opticsinfo.labels">labels</a> : Tensor.i64, <a href="#fld-opticsinfo.reachability">reachability</a> : Tensor.f64, <a href="#fld-opticsinfo.ordering">ordering</a> : Tensor.i64, <a href="#fld-opticsinfo.coredistances">coreDistances</a> : Tensor.f64, <a href="#fld-opticsinfo.predecessor">predecessor</a> : Tensor.i64}
  val <a href="#val-opticslabels">opticsLabels</a> : optics_result -&gt; Tensor.i64
  val <a href="#val-fithdbscan">fitHdbscan</a> : hdbscan_config -&gt; Tensor.f64 -&gt; hdbscan_model
  val <a href="#val-hdbscanlabels">hdbscanLabels</a> : hdbscan_model -&gt; Tensor.i64
  val <a href="#val-hdbscanprobabilities">hdbscanProbabilities</a> : hdbscan_model -&gt; Tensor.f64
  val <a href="#val-outlierscores">outlierScores</a> : hdbscan_model -&gt; Tensor.f64
  val <a href="#val-condensedtree">condensedTree</a> : hdbscan_model -&gt; condensed_node vector
  val <a href="#val-hdbscansinglelinkage">hdbscanSingleLinkage</a> : hdbscan_model -&gt; Tensor.f64
  val <a href="#val-fitagglomerative">fitAgglomerative</a> : agglomerative_config -&gt; Tensor.f64 -&gt; agglomerative_model
  val <a href="#val-agglomerativelabels">agglomerativeLabels</a> : agglomerative_model -&gt; Tensor.i64
  val <a href="#val-agglomerativelinkage">agglomerativeLinkage</a> : agglomerative_model -&gt; Tensor.f64
  val <a href="#val-cuttree">cutTree</a> : Tensor.f64 * int -&gt; Tensor.i64
  val <a href="#val-fitgmm">fitGmm</a> : gmm_config -&gt; Tensor.f64 -&gt; gmm_model
  val <a href="#val-predictgmm">predictGmm</a> : gmm_model -&gt; Tensor.f64 -&gt; Tensor.i64
  val <a href="#val-predictprobagmm">predictProbaGmm</a> : gmm_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-scoresamplesgmm">scoreSamplesGmm</a> : gmm_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-scoregmm">scoreGmm</a> : gmm_model -&gt; Tensor.f64 -&gt; real
  val <a href="#val-gmmbic">gmmBic</a> : gmm_model -&gt; Tensor.f64 -&gt; real
  val <a href="#val-gmmaic">gmmAic</a> : gmm_model -&gt; Tensor.f64 -&gt; real
  val <a href="#val-samplegmm">sampleGmm</a> : gmm_model -&gt; {<a href="#fld-samplegmm.nsamples">nSamples</a> : int, <a href="#fld-samplegmm.seed">seed</a> : Word64.word} -&gt; Tensor.f64 * Tensor.i64
  val <a href="#val-gmmparams">gmmParams</a> : gmm_model -&gt; {
    <a href="#fld-gmmparams.weights">weights</a> : Tensor.f64,
    <a href="#fld-gmmparams.means">means</a> : Tensor.f64,
    <a href="#fld-gmmparams.covariances">covariances</a> : Tensor.f64,
    <a href="#fld-gmmparams.covtype">covType</a> : cov_type,
    <a href="#fld-gmmparams.converged">converged</a> : bool,
    <a href="#fld-gmmparams.niter">nIter</a> : int,
    <a href="#fld-gmmparams.lowerbound">lowerBound</a> : real
  }
  val <a href="#val-fromgmmspec">fromGmmSpec</a> : {
    <a href="#fld-fromgmmspec.weights">weights</a> : Tensor.f64,
    <a href="#fld-fromgmmspec.means">means</a> : Tensor.f64,
    <a href="#fld-fromgmmspec.covariances">covariances</a> : Tensor.f64,
    <a href="#fld-fromgmmspec.covtype">covType</a> : cov_type
  } -&gt; gmm_model
  val <a href="#val-fitbgmm">fitBgmm</a> : bgmm_config -&gt; Tensor.f64 -&gt; bgmm_model
  val <a href="#val-predictbgmm">predictBgmm</a> : bgmm_model -&gt; Tensor.f64 -&gt; Tensor.i64
  val <a href="#val-predictprobabgmm">predictProbaBgmm</a> : bgmm_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-bgmmparams">bgmmParams</a> : bgmm_model -&gt; {
    <a href="#fld-bgmmparams.weights">weights</a> : Tensor.f64,
    <a href="#fld-bgmmparams.means">means</a> : Tensor.f64,
    <a href="#fld-bgmmparams.covariances">covariances</a> : Tensor.f64,
    <a href="#fld-bgmmparams.covtype">covType</a> : cov_type,
    <a href="#fld-bgmmparams.weightconcentration">weightConcentration</a> : Tensor.f64,
    <a href="#fld-bgmmparams.converged">converged</a> : bool,
    <a href="#fld-bgmmparams.niter">nIter</a> : int,
    <a href="#fld-bgmmparams.lowerbound">lowerBound</a> : real
  }
  val <a href="#val-fitspectral">fitSpectral</a> : spectral_config -&gt; Tensor.f64 -&gt; spectral_result
  val <a href="#val-spectrallabels">spectralLabels</a> : spectral_result -&gt; Tensor.i64
  val <a href="#val-spectralaffinitymatrix">spectralAffinityMatrix</a> : spectral_result -&gt; SparseLinAlg.csr_mat
  val <a href="#val-estimatebandwidth">estimateBandwidth</a> : {<a href="#fld-estimatebandwidth.quantile">quantile</a> : real, <a href="#fld-estimatebandwidth.nsamples">nSamples</a> : int option, <a href="#fld-estimatebandwidth.seed">seed</a> : Word64.word} -&gt; Tensor.f64 -&gt; real
  val <a href="#val-fitmeanshift">fitMeanShift</a> : meanshift_config -&gt; Tensor.f64 -&gt; meanshift_model
  val <a href="#val-predictmeanshift">predictMeanShift</a> : meanshift_model -&gt; Tensor.f64 -&gt; Tensor.i64
  val <a href="#val-meanshiftinfo">meanShiftInfo</a> : meanshift_model -&gt; {<a href="#fld-meanshiftinfo.clustercenters">clusterCenters</a> : Tensor.f64, <a href="#fld-meanshiftinfo.labels">labels</a> : Tensor.i64, <a href="#fld-meanshiftinfo.niter">nIter</a> : int}
  val <a href="#val-fitaffinityprop">fitAffinityProp</a> : affinity_prop_config -&gt; Tensor.f64 -&gt; affinity_prop_model
  val <a href="#val-predictaffinityprop">predictAffinityProp</a> : affinity_prop_model -&gt; Tensor.f64 -&gt; Tensor.i64
  val <a href="#val-affinitypropinfo">affinityPropInfo</a> : affinity_prop_model -&gt; {<a href="#fld-affinitypropinfo.clustercentersindices">clusterCentersIndices</a> : Tensor.i64, <a href="#fld-affinitypropinfo.clustercenters">clusterCenters</a> : Tensor.f64, <a href="#fld-affinitypropinfo.labels">labels</a> : Tensor.i64, <a href="#fld-affinitypropinfo.niter">nIter</a> : int}
  val <a href="#val-fitbirch">fitBirch</a> : birch_config -&gt; Tensor.f64 -&gt; birch_model
  val <a href="#val-predictbirch">predictBirch</a> : birch_model -&gt; Tensor.f64 -&gt; Tensor.i64
  val <a href="#val-transformbirch">transformBirch</a> : birch_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-birchinfo">birchInfo</a> : birch_model -&gt; {<a href="#fld-birchinfo.subclustercenters">subclusterCenters</a> : Tensor.f64, <a href="#fld-birchinfo.subclusterlabels">subclusterLabels</a> : Tensor.i64, <a href="#fld-birchinfo.labels">labels</a> : Tensor.i64}
  val <a href="#val-askmeans">asKMeans</a> : kmeans_config -&gt; MlPipe.clusterer_spec
  val <a href="#val-asminibatchkmeans">asMiniBatchKMeans</a> : minibatch_config -&gt; MlPipe.clusterer_spec
  val <a href="#val-askmedoids">asKMedoids</a> : kmedoids_config -&gt; MlPipe.clusterer_spec
  val <a href="#val-asdbscan">asDbscan</a> : dbscan_config -&gt; MlPipe.clusterer_spec
  val <a href="#val-asoptics">asOptics</a> : optics_config -&gt; MlPipe.clusterer_spec
  val <a href="#val-ashdbscan">asHdbscan</a> : hdbscan_config -&gt; MlPipe.clusterer_spec
  val <a href="#val-asagglomerative">asAgglomerative</a> : agglomerative_config -&gt; MlPipe.clusterer_spec
  val <a href="#val-asgmm">asGmm</a> : gmm_config -&gt; MlPipe.clusterer_spec
  val <a href="#val-asbgmm">asBgmm</a> : bgmm_config -&gt; MlPipe.clusterer_spec
  val <a href="#val-asspectral">asSpectral</a> : spectral_config -&gt; MlPipe.clusterer_spec
  val <a href="#val-asmeanshift">asMeanShift</a> : meanshift_config -&gt; MlPipe.clusterer_spec
  val <a href="#val-asaffinityprop">asAffinityProp</a> : affinity_prop_config -&gt; MlPipe.clusterer_spec
  val <a href="#val-asbirch">asBirch</a> : birch_config -&gt; MlPipe.clusterer_spec
end
</pre>

### <a name="type-kmeans_init"></a>`kmeans_init`

```sml
datatype kmeans_init =
    KMeansPlusPlus
  | RandomInit
```

Initialization strategy for `KMeans`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-kmeansplusplus"></a>`KMeansPlusPlus` |  | Arthur-Vassilvitskii D^2-weighted probabilistic seeding. |
| <a name="con-randominit"></a>`RandomInit` |  | Uniform random selection of `nClusters` distinct training samples. |

### <a name="type-kmeans_algo"></a>`kmeans_algo`

```sml
datatype kmeans_algo =
    Lloyd
  | Elkan
```

Exact assignment algorithm for `KMeans`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-lloyd"></a>`Lloyd` |  | Standard expectation-maximization alternating assignment and centroid update. |
| <a name="con-elkan"></a>`Elkan` |  | Triangle-inequality accelerated exact K-Means yielding identical results to [`Lloyd`](#con-lloyd). |

### <a name="type-kmedoids_init"></a>`kmedoids_init`

```sml
datatype kmedoids_init =
    KMedoidsPlusPlus
  | BuildInit
  | RandomMedoids
```

Initialization strategy for `KMedoids`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-kmedoidsplusplus"></a>`KMedoidsPlusPlus` |  | D^2-weighted medoid++ seeding. |
| <a name="con-buildinit"></a>`BuildInit` |  | Greedy Kaufman-Rousseeuw PAM BUILD initialization. |
| <a name="con-randommedoids"></a>`RandomMedoids` |  | Uniform random selection of `nClusters` distinct medoid indices. |

### <a name="type-hdbscan_select"></a>`hdbscan_select`

```sml
datatype hdbscan_select =
    EomSelect
  | LeafSelect
```

Cluster extraction criterion for `Hdbscan`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-eomselect"></a>`EomSelect` |  | Excess of Mass stability maximization over the condensed tree. |
| <a name="con-leafselect"></a>`LeafSelect` |  | Select all leaf clusters of the condensed cluster tree. |

### <a name="type-linkage_method"></a>`linkage_method`

```sml
datatype linkage_method =
    SingleLinkage
  | CompleteLinkage
  | AverageLinkage
  | WardLinkage
```

Linkage criterion for `AgglomerativeClustering`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-singlelinkage"></a>`SingleLinkage` |  | Minimum pairwise distance between cluster members. |
| <a name="con-completelinkage"></a>`CompleteLinkage` |  | Maximum pairwise distance between cluster members. |
| <a name="con-averagelinkage"></a>`AverageLinkage` |  | Unweighted Pair Group Method with Arithmetic Mean (UPGMA). |
| <a name="con-wardlinkage"></a>`WardLinkage` |  | Minimum within-cluster variance increase (requires Euclidean metric). |

### <a name="type-cov_type"></a>`cov_type`

```sml
datatype cov_type =
    FullCov
  | TiedCov
  | DiagCov
  | SphericalCov
```

Covariance parameterization for `GaussianMixture` and `BayesianGaussianMixture`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-fullcov"></a>`FullCov` |  | Separate unconstrained `[p, p]` covariance matrix per component. |
| <a name="con-tiedcov"></a>`TiedCov` |  | Single shared `[p, p]` covariance matrix across all components. |
| <a name="con-diagcov"></a>`DiagCov` |  | Diagonal variance vector `[p]` per component. |
| <a name="con-sphericalcov"></a>`SphericalCov` |  | Single scalar isotropic variance per component. |

### <a name="type-spectral_affinity"></a>`spectral_affinity`

```sml
datatype spectral_affinity =
    RbfAffinity of real
  | NearestNeighborsAffinity of int
```

Affinity graph construction mode for `SpectralClustering`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-rbfaffinity"></a>`RbfAffinity` | `real` | Dense Gaussian RBF similarity `exp(-gamma * \|\|x - y\|\|^2)`. |
| <a name="con-nearestneighborsaffinity"></a>`NearestNeighborsAffinity` | `int` | Symmetrized `k`\-nearest-neighbor connectivity graph. |

### <a name="type-kmeans_config"></a>`kmeans_config`

```sml
type kmeans_config = {
  nClusters : int,
  init : kmeans_init,
  algo : kmeans_algo,
  nInit : int,
  maxIter : int,
  tol : real,
  seed : Word64.word
}
```

Configuration for [`fitKMeans`](#val-fitkmeans).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-kmeans_config.nclusters"></a>`nClusters` | `int` |  |
| <a name="fld-kmeans_config.init"></a>`init` | `kmeans_init` |  |
| <a name="fld-kmeans_config.algo"></a>`algo` | `kmeans_algo` |  |
| <a name="fld-kmeans_config.ninit"></a>`nInit` | `int` |  |
| <a name="fld-kmeans_config.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-kmeans_config.tol"></a>`tol` | `real` |  |
| <a name="fld-kmeans_config.seed"></a>`seed` | `Word64.word` |  |

### <a name="type-minibatch_config"></a>`minibatch_config`

```sml
type minibatch_config = {
  nClusters : int,
  batchSize : int,
  maxIter : int,
  tol : real,
  maxNoImprovement : int,
  reassignmentRatio : real,
  seed : Word64.word
}
```

Configuration for [`fitMiniBatchKMeans`](#val-fitminibatchkmeans) and [`partialFitMiniBatchKMeans`](#val-partialfitminibatchkmeans).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-minibatch_config.nclusters"></a>`nClusters` | `int` |  |
| <a name="fld-minibatch_config.batchsize"></a>`batchSize` | `int` |  |
| <a name="fld-minibatch_config.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-minibatch_config.tol"></a>`tol` | `real` |  |
| <a name="fld-minibatch_config.maxnoimprovement"></a>`maxNoImprovement` | `int` |  |
| <a name="fld-minibatch_config.reassignmentratio"></a>`reassignmentRatio` | `real` |  |
| <a name="fld-minibatch_config.seed"></a>`seed` | `Word64.word` |  |

### <a name="type-kmedoids_config"></a>`kmedoids_config`

```sml
type kmedoids_config = {
  nClusters : int,
  metric : Tensor.dist_metric,
  init : kmedoids_init,
  maxIter : int,
  seed : Word64.word
}
```

Configuration for [`fitKMedoids`](#val-fitkmedoids) (FasterPAM).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-kmedoids_config.nclusters"></a>`nClusters` | `int` |  |
| <a name="fld-kmedoids_config.metric"></a>`metric` | `Tensor.dist_metric` |  |
| <a name="fld-kmedoids_config.init"></a>`init` | `kmedoids_init` |  |
| <a name="fld-kmedoids_config.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-kmedoids_config.seed"></a>`seed` | `Word64.word` |  |

### <a name="type-dbscan_config"></a>`dbscan_config`

```sml
type dbscan_config = {
  eps : real,
  minSamples : int,
  metric : MlNeighbors.distance_metric,
  algo : MlNeighbors.neighbor_algo,
  leafSize : int
}
```

Configuration for [`fitDbscan`](#val-fitdbscan).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dbscan_config.eps"></a>`eps` | `real` |  |
| <a name="fld-dbscan_config.minsamples"></a>`minSamples` | `int` |  |
| <a name="fld-dbscan_config.metric"></a>`metric` | `MlNeighbors.distance_metric` |  |
| <a name="fld-dbscan_config.algo"></a>`algo` | `MlNeighbors.neighbor_algo` |  |
| <a name="fld-dbscan_config.leafsize"></a>`leafSize` | `int` |  |

### <a name="type-optics_config"></a>`optics_config`

```sml
type optics_config = {
  minSamples : int,
  maxEps : real option,
  metric : MlNeighbors.distance_metric,
  xi : real,
  minClusterSize : int option
}
```

Configuration for [`fitOptics`](#val-fitoptics).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-optics_config.minsamples"></a>`minSamples` | `int` |  |
| <a name="fld-optics_config.maxeps"></a>`maxEps` | `real option` |  |
| <a name="fld-optics_config.metric"></a>`metric` | `MlNeighbors.distance_metric` |  |
| <a name="fld-optics_config.xi"></a>`xi` | `real` |  |
| <a name="fld-optics_config.minclustersize"></a>`minClusterSize` | `int option` |  |

### <a name="type-hdbscan_config"></a>`hdbscan_config`

```sml
type hdbscan_config = {
  minClusterSize : int,
  minSamples : int option,
  metric : MlNeighbors.distance_metric,
  clusterSelection : hdbscan_select,
  clusterSelectionEpsilon : real,
  allowSingleCluster : bool
}
```

Configuration for [`fitHdbscan`](#val-fithdbscan).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hdbscan_config.minclustersize"></a>`minClusterSize` | `int` |  |
| <a name="fld-hdbscan_config.minsamples"></a>`minSamples` | `int option` |  |
| <a name="fld-hdbscan_config.metric"></a>`metric` | `MlNeighbors.distance_metric` |  |
| <a name="fld-hdbscan_config.clusterselection"></a>`clusterSelection` | `hdbscan_select` |  |
| <a name="fld-hdbscan_config.clusterselectionepsilon"></a>`clusterSelectionEpsilon` | `real` |  |
| <a name="fld-hdbscan_config.allowsinglecluster"></a>`allowSingleCluster` | `bool` |  |

### <a name="type-condensed_node"></a>`condensed_node`

```sml
type condensed_node = {
  parent : int,
  child : int,
  lambdaVal : real,
  childSize : int
}
```

Edge in an HDBSCAN condensed cluster hierarchy tree.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-condensed_node.parent"></a>`parent` | `int` |  |
| <a name="fld-condensed_node.child"></a>`child` | `int` |  |
| <a name="fld-condensed_node.lambdaval"></a>`lambdaVal` | `real` |  |
| <a name="fld-condensed_node.childsize"></a>`childSize` | `int` |  |

### <a name="type-agglomerative_config"></a>`agglomerative_config`

```sml
type agglomerative_config = {
  nClusters : int option,
  distanceThreshold : real option,
  linkage : linkage_method,
  metric : Tensor.dist_metric
}
```

Configuration for [`fitAgglomerative`](#val-fitagglomerative).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-agglomerative_config.nclusters"></a>`nClusters` | `int option` |  |
| <a name="fld-agglomerative_config.distancethreshold"></a>`distanceThreshold` | `real option` |  |
| <a name="fld-agglomerative_config.linkage"></a>`linkage` | `linkage_method` |  |
| <a name="fld-agglomerative_config.metric"></a>`metric` | `Tensor.dist_metric` |  |

### <a name="type-gmm_config"></a>`gmm_config`

```sml
type gmm_config = {
  nComponents : int,
  covType : cov_type,
  regCovar : real,
  tol : real,
  maxIter : int,
  nInit : int,
  seed : Word64.word
}
```

Configuration for [`fitGmm`](#val-fitgmm).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gmm_config.ncomponents"></a>`nComponents` | `int` |  |
| <a name="fld-gmm_config.covtype"></a>`covType` | `cov_type` |  |
| <a name="fld-gmm_config.regcovar"></a>`regCovar` | `real` |  |
| <a name="fld-gmm_config.tol"></a>`tol` | `real` |  |
| <a name="fld-gmm_config.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-gmm_config.ninit"></a>`nInit` | `int` |  |
| <a name="fld-gmm_config.seed"></a>`seed` | `Word64.word` |  |

### <a name="type-bgmm_config"></a>`bgmm_config`

```sml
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
```

Configuration for [`fitBgmm`](#val-fitbgmm) (Variational Dirichlet Process GMM).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bgmm_config.ncomponents"></a>`nComponents` | `int` |  |
| <a name="fld-bgmm_config.covtype"></a>`covType` | `cov_type` |  |
| <a name="fld-bgmm_config.weightconcentrationprior"></a>`weightConcentrationPrior` | `real option` |  |
| <a name="fld-bgmm_config.regcovar"></a>`regCovar` | `real` |  |
| <a name="fld-bgmm_config.tol"></a>`tol` | `real` |  |
| <a name="fld-bgmm_config.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-bgmm_config.ninit"></a>`nInit` | `int` |  |
| <a name="fld-bgmm_config.seed"></a>`seed` | `Word64.word` |  |

### <a name="type-spectral_config"></a>`spectral_config`

```sml
type spectral_config = {
  nClusters : int,
  affinity : spectral_affinity,
  nInit : int,
  seed : Word64.word
}
```

Configuration for [`fitSpectral`](#val-fitspectral).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-spectral_config.nclusters"></a>`nClusters` | `int` |  |
| <a name="fld-spectral_config.affinity"></a>`affinity` | `spectral_affinity` |  |
| <a name="fld-spectral_config.ninit"></a>`nInit` | `int` |  |
| <a name="fld-spectral_config.seed"></a>`seed` | `Word64.word` |  |

### <a name="type-meanshift_config"></a>`meanshift_config`

```sml
type meanshift_config = {
  bandwidth : real option,
  binSeeding : bool,
  minBinFreq : int,
  clusterAll : bool,
  maxIter : int
}
```

Configuration for [`fitMeanShift`](#val-fitmeanshift).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-meanshift_config.bandwidth"></a>`bandwidth` | `real option` |  |
| <a name="fld-meanshift_config.binseeding"></a>`binSeeding` | `bool` |  |
| <a name="fld-meanshift_config.minbinfreq"></a>`minBinFreq` | `int` |  |
| <a name="fld-meanshift_config.clusterall"></a>`clusterAll` | `bool` |  |
| <a name="fld-meanshift_config.maxiter"></a>`maxIter` | `int` |  |

### <a name="type-affinity_prop_config"></a>`affinity_prop_config`

```sml
type affinity_prop_config = {
  damping : real,
  maxIter : int,
  convergenceIter : int,
  preference : real option
}
```

Configuration for [`fitAffinityProp`](#val-fitaffinityprop).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-affinity_prop_config.damping"></a>`damping` | `real` |  |
| <a name="fld-affinity_prop_config.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-affinity_prop_config.convergenceiter"></a>`convergenceIter` | `int` |  |
| <a name="fld-affinity_prop_config.preference"></a>`preference` | `real option` |  |

### <a name="type-birch_config"></a>`birch_config`

```sml
type birch_config = {
  threshold : real,
  branchingFactor : int,
  nClusters : int option
}
```

Configuration for [`fitBirch`](#val-fitbirch).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-birch_config.threshold"></a>`threshold` | `real` |  |
| <a name="fld-birch_config.branchingfactor"></a>`branchingFactor` | `int` |  |
| <a name="fld-birch_config.nclusters"></a>`nClusters` | `int option` |  |

### <a name="type-kmeans_model"></a>`kmeans_model`

```sml
type kmeans_model
```

Fitted `KMeans` or `MiniBatchKMeans` clustering model.

### <a name="type-kmedoids_model"></a>`kmedoids_model`

```sml
type kmedoids_model
```

Fitted `KMedoids` clustering model.

### <a name="type-dbscan_result"></a>`dbscan_result`

```sml
type dbscan_result
```

Fitted `Dbscan` clustering result.

### <a name="type-optics_result"></a>`optics_result`

```sml
type optics_result
```

Fitted `Optics` reachability ordering and cluster result.

### <a name="type-hdbscan_model"></a>`hdbscan_model`

```sml
type hdbscan_model
```

Fitted `Hdbscan` hierarchical density clustering model.

### <a name="type-agglomerative_model"></a>`agglomerative_model`

```sml
type agglomerative_model
```

Fitted `AgglomerativeClustering` model with SciPy-compatible linkage matrix.

### <a name="type-gmm_model"></a>`gmm_model`

```sml
type gmm_model
```

Fitted `GaussianMixture` EM model.

### <a name="type-bgmm_model"></a>`bgmm_model`

```sml
type bgmm_model
```

Fitted `BayesianGaussianMixture` variational Dirichlet process model.

### <a name="type-spectral_result"></a>`spectral_result`

```sml
type spectral_result
```

Fitted `SpectralClustering` result.

### <a name="type-meanshift_model"></a>`meanshift_model`

```sml
type meanshift_model
```

Fitted `MeanShift` mode-seeking clustering model.

### <a name="type-affinity_prop_model"></a>`affinity_prop_model`

```sml
type affinity_prop_model
```

Fitted `AffinityPropagation` exemplar clustering model.

### <a name="type-birch_model"></a>`birch_model`

```sml
type birch_model
```

Fitted `Birch` CF-tree clustering model.

### <a name="val-defaultkmeansconfig"></a>`defaultKMeansConfig`

```sml
val defaultKMeansConfig : kmeans_config
```

Default `KMeans` configuration (`nClusters = 8`, [`KMeansPlusPlus`](#con-kmeansplusplus), [`Elkan`](#con-elkan)).

### <a name="val-defaultminibatchconfig"></a>`defaultMiniBatchConfig`

```sml
val defaultMiniBatchConfig : minibatch_config
```

Default `MiniBatchKMeans` configuration (`nClusters = 8`, `batchSize = 256`).

### <a name="val-defaultkmedoidsconfig"></a>`defaultKMedoidsConfig`

```sml
val defaultKMedoidsConfig : kmedoids_config
```

Default `KMedoids` configuration (`nClusters = 8`, `DistEuclidean`, [`KMedoidsPlusPlus`](#con-kmedoidsplusplus)).

### <a name="val-defaultdbscanconfig"></a>`defaultDbscanConfig`

```sml
val defaultDbscanConfig : dbscan_config
```

Default `Dbscan` configuration (`eps = 0.5`, `minSamples = 5`, `MetricEuclidean`).

### <a name="val-defaultopticsconfig"></a>`defaultOpticsConfig`

```sml
val defaultOpticsConfig : optics_config
```

Default `Optics` configuration (`minSamples = 5`, `xi = 0.05`, `MetricEuclidean`).

### <a name="val-defaulthdbscanconfig"></a>`defaultHdbscanConfig`

```sml
val defaultHdbscanConfig : hdbscan_config
```

Default `Hdbscan` configuration (`minClusterSize = 5`, [`EomSelect`](#con-eomselect), `MetricEuclidean`).

### <a name="val-defaultagglomerativeconfig"></a>`defaultAgglomerativeConfig`

```sml
val defaultAgglomerativeConfig : agglomerative_config
```

Default `AgglomerativeClustering` configuration (`nClusters = SOME 2`, [`WardLinkage`](#con-wardlinkage)).

### <a name="val-defaultgmmconfig"></a>`defaultGmmConfig`

```sml
val defaultGmmConfig : gmm_config
```

Default `GaussianMixture` configuration (`nComponents = 1`, [`FullCov`](#con-fullcov), `regCovar = 1e~6`).

### <a name="val-defaultbgmmconfig"></a>`defaultBgmmConfig`

```sml
val defaultBgmmConfig : bgmm_config
```

Default `BayesianGaussianMixture` configuration (`nComponents = 1`, [`FullCov`](#con-fullcov)).

### <a name="val-defaultspectralconfig"></a>`defaultSpectralConfig`

```sml
val defaultSpectralConfig : spectral_config
```

Default `SpectralClustering` configuration (`nClusters = 8`, `RbfAffinity 1.0`).

### <a name="val-defaultmeanshiftconfig"></a>`defaultMeanShiftConfig`

```sml
val defaultMeanShiftConfig : meanshift_config
```

Default `MeanShift` configuration (`binSeeding = false`, `clusterAll = true`).

### <a name="val-defaultaffinitypropconfig"></a>`defaultAffinityPropConfig`

```sml
val defaultAffinityPropConfig : affinity_prop_config
```

Default `AffinityPropagation` configuration (`damping = 0.5`, `maxIter = 200`).

### <a name="val-defaultbirchconfig"></a>`defaultBirchConfig`

```sml
val defaultBirchConfig : birch_config
```

Default `Birch` configuration (`threshold = 0.5`, `branchingFactor = 50`, `nClusters = SOME 3`).

## K-Means &amp; MiniBatch K-Means

### <a name="val-fitkmeans"></a>`fitKMeans`

```sml
val fitKMeans : kmeans_config -> Tensor.f64 -> kmeans_model
```

`fitKMeans cfg x` fits K-Means clustering via [`Lloyd`](#con-lloyd) or [`Elkan`](#con-elkan) triangle-inequality acceleration.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid configuration, non-finite input, or fewer samples than `nClusters`.

### <a name="val-predictkmeans"></a>`predictKMeans`

```sml
val predictKMeans : kmeans_model -> Tensor.f64 -> Tensor.i64
```

`predictKMeans m x` assigns each row of `x` to its nearest cluster center index.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite input.

### <a name="val-transformkmeans"></a>`transformKMeans`

```sml
val transformKMeans : kmeans_model -> Tensor.f64 -> Tensor.f64
```

`transformKMeans m x` computes `[nSamples, nClusters]` Euclidean distances from `x` to cluster centers.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite input.

### <a name="val-kmeansinfo"></a>`kmeansInfo`

```sml
val kmeansInfo : kmeans_model -> {centers : Tensor.f64, labels : Tensor.i64, inertia : real, nIter : int}
```

`kmeansInfo m` returns `{centers, labels, inertia, nIter}` of fitted model `m`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-kmeansinfo.centers"></a>`centers` | `Tensor.f64` |  |
| <a name="fld-kmeansinfo.labels"></a>`labels` | `Tensor.i64` |  |
| <a name="fld-kmeansinfo.inertia"></a>`inertia` | `real` |  |
| <a name="fld-kmeansinfo.niter"></a>`nIter` | `int` |  |

### <a name="val-kmeanscenters"></a>`kmeansCenters`

```sml
val kmeansCenters : kmeans_model -> Tensor.f64
```

`kmeansCenters m` returns the `[nClusters, nFeatures]` centroid matrix of `m`.

### <a name="val-fromkmeansspec"></a>`fromKMeansSpec`

```sml
val fromKMeansSpec : {centers : Tensor.f64, labels : Tensor.i64, inertia : real, nIter : int} -> kmeans_model
```

`fromKMeansSpec spec` validates and reconstructs a [`kmeans_model`](#type-kmeans_model) from centers, labels, inertia, and `nIter`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid shapes, non-finite entries, or limit exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromkmeansspec.centers"></a>`centers` | `Tensor.f64` |  |
| <a name="fld-fromkmeansspec.labels"></a>`labels` | `Tensor.i64` |  |
| <a name="fld-fromkmeansspec.inertia"></a>`inertia` | `real` |  |
| <a name="fld-fromkmeansspec.niter"></a>`nIter` | `int` |  |

### <a name="val-fitminibatchkmeans"></a>`fitMiniBatchKMeans`

```sml
val fitMiniBatchKMeans : minibatch_config -> Tensor.f64 -> kmeans_model
```

`fitMiniBatchKMeans cfg x` fits mini-batch K-Means clustering on `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid configuration, non-finite input, or fewer samples than `nClusters`.

### <a name="val-partialfitminibatchkmeans"></a>`partialFitMiniBatchKMeans`

```sml
val partialFitMiniBatchKMeans : minibatch_config -> kmeans_model option -> Tensor.f64 -> kmeans_model
```

`partialFitMiniBatchKMeans cfg prevOpt x` updates a mini-batch K-Means model on batch `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid configuration, feature mismatch, or non-finite input.

## K-Medoids (FasterPAM)

### <a name="val-fitkmedoids"></a>`fitKMedoids`

```sml
val fitKMedoids : kmedoids_config -> Tensor.f64 -> kmedoids_model
```

`fitKMedoids cfg x` fits K-Medoids clustering on `x` using FasterPAM eager swap acceleration.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid configuration, non-finite input, or fewer samples than `nClusters`.

### <a name="val-predictkmedoids"></a>`predictKMedoids`

```sml
val predictKMedoids : kmedoids_model -> Tensor.f64 -> Tensor.i64
```

`predictKMedoids m x` assigns each row of `x` to its nearest medoid under the fitted metric.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite input.

### <a name="val-transformkmedoids"></a>`transformKMedoids`

```sml
val transformKMedoids : kmedoids_model -> Tensor.f64 -> Tensor.f64
```

`transformKMedoids m x` computes `[nSamples, nClusters]` distances from `x` to each medoid.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite input.

### <a name="val-kmedoidsinfo"></a>`kmedoidsInfo`

```sml
val kmedoidsInfo : kmedoids_model -> {medoidIndices : Tensor.i64, medoids : Tensor.f64, labels : Tensor.i64, inertia : real, nIter : int}
```

`kmedoidsInfo m` returns `{medoidIndices, medoids, labels, inertia, nIter}` of `m`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-kmedoidsinfo.medoidindices"></a>`medoidIndices` | `Tensor.i64` |  |
| <a name="fld-kmedoidsinfo.medoids"></a>`medoids` | `Tensor.f64` |  |
| <a name="fld-kmedoidsinfo.labels"></a>`labels` | `Tensor.i64` |  |
| <a name="fld-kmedoidsinfo.inertia"></a>`inertia` | `real` |  |
| <a name="fld-kmedoidsinfo.niter"></a>`nIter` | `int` |  |

## Density Clustering: DBSCAN, OPTICS, HDBSCAN

### <a name="val-fitdbscan"></a>`fitDbscan`

```sml
val fitDbscan : dbscan_config -> Tensor.f64 -> dbscan_result
```

`fitDbscan cfg x` clusters `x` via DBSCAN density-connectivity using [`MlNeighbors`](../str/MlNeighbors.md).

Noise samples receive label `~1`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid configuration or non-finite input.

### <a name="val-dbscanlabels"></a>`dbscanLabels`

```sml
val dbscanLabels : dbscan_result -> Tensor.i64
```

`dbscanLabels res` returns `[nSamples]` cluster labels (`~1` for noise).

### <a name="val-dbscancoresampleindices"></a>`dbscanCoreSampleIndices`

```sml
val dbscanCoreSampleIndices : dbscan_result -> Tensor.i64
```

`dbscanCoreSampleIndices res` returns 1-D `i64` indices of core samples in ascending order.

### <a name="val-dbscancomponents"></a>`dbscanComponents`

```sml
val dbscanComponents : dbscan_result -> Tensor.f64
```

`dbscanComponents res` returns a copy of the core sample feature rows `[nCore, nFeatures]`.

### <a name="val-fitoptics"></a>`fitOptics`

```sml
val fitOptics : optics_config -> Tensor.f64 -> optics_result
```

`fitOptics cfg x` computes the OPTICS reachability ordering and Xi cluster extraction on `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid configuration or non-finite input.

### <a name="val-opticsinfo"></a>`opticsInfo`

```sml
val opticsInfo : optics_result -> {labels : Tensor.i64, reachability : Tensor.f64, ordering : Tensor.i64, coreDistances : Tensor.f64, predecessor : Tensor.i64}
```

`opticsInfo res` returns `{labels, reachability, ordering, coreDistances, predecessor}`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-opticsinfo.labels"></a>`labels` | `Tensor.i64` |  |
| <a name="fld-opticsinfo.reachability"></a>`reachability` | `Tensor.f64` |  |
| <a name="fld-opticsinfo.ordering"></a>`ordering` | `Tensor.i64` |  |
| <a name="fld-opticsinfo.coredistances"></a>`coreDistances` | `Tensor.f64` |  |
| <a name="fld-opticsinfo.predecessor"></a>`predecessor` | `Tensor.i64` |  |

### <a name="val-opticslabels"></a>`opticsLabels`

```sml
val opticsLabels : optics_result -> Tensor.i64
```

`opticsLabels res` returns extracted `[nSamples]` cluster labels (`~1` for noise).

### <a name="val-fithdbscan"></a>`fitHdbscan`

```sml
val fitHdbscan : hdbscan_config -> Tensor.f64 -> hdbscan_model
```

`fitHdbscan cfg x` runs HDBSCAN via mutual-reachability MST, condensed tree, EOM/Leaf selection, and GLOSH.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid configuration or non-finite input.

### <a name="val-hdbscanlabels"></a>`hdbscanLabels`

```sml
val hdbscanLabels : hdbscan_model -> Tensor.i64
```

`hdbscanLabels m` returns `[nSamples]` cluster labels (`~1` for noise).

### <a name="val-hdbscanprobabilities"></a>`hdbscanProbabilities`

```sml
val hdbscanProbabilities : hdbscan_model -> Tensor.f64
```

`hdbscanProbabilities m` returns `[nSamples]` cluster membership strengths in `[0, 1]`.

### <a name="val-outlierscores"></a>`outlierScores`

```sml
val outlierScores : hdbscan_model -> Tensor.f64
```

`outlierScores m` returns `[nSamples]` GLOSH outlier scores in `[0, 1]`.

### <a name="val-condensedtree"></a>`condensedTree`

```sml
val condensedTree : hdbscan_model -> condensed_node vector
```

`condensedTree m` returns the condensed cluster hierarchy edges of `m`.

### <a name="val-hdbscansinglelinkage"></a>`hdbscanSingleLinkage`

```sml
val hdbscanSingleLinkage : hdbscan_model -> Tensor.f64
```

`hdbscanSingleLinkage m` returns the SciPy-compatible `[n - 1, 4]` mutual-reachability linkage matrix.

## Agglomerative Hierarchical Clustering &amp; Dendrogram

### <a name="val-fitagglomerative"></a>`fitAgglomerative`

```sml
val fitAgglomerative : agglomerative_config -> Tensor.f64 -> agglomerative_model
```

`fitAgglomerative cfg x` performs exact `O(n^2)` Benzecri NN-chain hierarchical clustering on `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid configuration, incompatible Ward metric, or non-finite input.

### <a name="val-agglomerativelabels"></a>`agglomerativeLabels`

```sml
val agglomerativeLabels : agglomerative_model -> Tensor.i64
```

`agglomerativeLabels m` returns `[nSamples]` flat cluster labels for `m`.

### <a name="val-agglomerativelinkage"></a>`agglomerativeLinkage`

```sml
val agglomerativeLinkage : agglomerative_model -> Tensor.f64
```

`agglomerativeLinkage m` returns the SciPy-compatible `[n - 1, 4]` linkage matrix `[c1, c2, dist, count]`.

### <a name="val-cuttree"></a>`cutTree`

```sml
val cutTree : Tensor.f64 * int -> Tensor.i64
```

`cutTree (linkage, k)` cuts a SciPy-compatible `[n - 1, 4]` linkage matrix into `k` clusters.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid linkage matrix shape/entries or `k` outside `[1, n]`.

## Gaussian Mixture &amp; Variational Bayesian GMM

### <a name="val-fitgmm"></a>`fitGmm`

```sml
val fitGmm : gmm_config -> Tensor.f64 -> gmm_model
```

`fitGmm cfg x` fits a Gaussian Mixture Model via EM with [`FullCov`](#con-fullcov), [`TiedCov`](#con-tiedcov), [`DiagCov`](#con-diagcov), or [`SphericalCov`](#con-sphericalcov).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid configuration, non-finite input, or singular covariance.

### <a name="val-predictgmm"></a>`predictGmm`

```sml
val predictGmm : gmm_model -> Tensor.f64 -> Tensor.i64
```

`predictGmm m x` predicts the most likely component index `[nSamples]` for rows of `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite input.

### <a name="val-predictprobagmm"></a>`predictProbaGmm`

```sml
val predictProbaGmm : gmm_model -> Tensor.f64 -> Tensor.f64
```

`predictProbaGmm m x` predicts posterior component responsibilities `[nSamples, nComponents]`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite input.

### <a name="val-scoresamplesgmm"></a>`scoreSamplesGmm`

```sml
val scoreSamplesGmm : gmm_model -> Tensor.f64 -> Tensor.f64
```

`scoreSamplesGmm m x` computes per-sample log-likelihood `ln p(x_i)` for rows of `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite input.

### <a name="val-scoregmm"></a>`scoreGmm`

```sml
val scoreGmm : gmm_model -> Tensor.f64 -> real
```

`scoreGmm m x` computes mean log-likelihood across all rows of `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite input.

### <a name="val-gmmbic"></a>`gmmBic`

```sml
val gmmBic : gmm_model -> Tensor.f64 -> real
```

`gmmBic m x` computes the Bayesian Information Criterion on `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite input.

### <a name="val-gmmaic"></a>`gmmAic`

```sml
val gmmAic : gmm_model -> Tensor.f64 -> real
```

`gmmAic m x` computes the Akaike Information Criterion on `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite input.

### <a name="val-samplegmm"></a>`sampleGmm`

```sml
val sampleGmm : gmm_model -> {nSamples : int, seed : Word64.word} -> Tensor.f64 * Tensor.i64
```

`sampleGmm m {nSamples, seed}` draws `nSamples` synthetic samples and component labels `(x, y)`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on `nSamples <= 0` or limit exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-samplegmm.nsamples"></a>`nSamples` | `int` |  |
| <a name="fld-samplegmm.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-gmmparams"></a>`gmmParams`

```sml
val gmmParams : gmm_model -> {
  weights : Tensor.f64,
  means : Tensor.f64,
  covariances : Tensor.f64,
  covType : cov_type,
  converged : bool,
  nIter : int,
  lowerBound : real
}
```

`gmmParams m` returns `{weights, means, covariances, covType, converged, nIter, lowerBound}`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gmmparams.weights"></a>`weights` | `Tensor.f64` |  |
| <a name="fld-gmmparams.means"></a>`means` | `Tensor.f64` |  |
| <a name="fld-gmmparams.covariances"></a>`covariances` | `Tensor.f64` |  |
| <a name="fld-gmmparams.covtype"></a>`covType` | `cov_type` |  |
| <a name="fld-gmmparams.converged"></a>`converged` | `bool` |  |
| <a name="fld-gmmparams.niter"></a>`nIter` | `int` |  |
| <a name="fld-gmmparams.lowerbound"></a>`lowerBound` | `real` |  |

### <a name="val-fromgmmspec"></a>`fromGmmSpec`

```sml
val fromGmmSpec : {
  weights : Tensor.f64,
  means : Tensor.f64,
  covariances : Tensor.f64,
  covType : cov_type
} -> gmm_model
```

`fromGmmSpec spec` validates and reconstructs a [`gmm_model`](#type-gmm_model) from weights, means, covariances, and `covType`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid shapes, non-finite entries, negative weights, or non-SPD covariance.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromgmmspec.weights"></a>`weights` | `Tensor.f64` |  |
| <a name="fld-fromgmmspec.means"></a>`means` | `Tensor.f64` |  |
| <a name="fld-fromgmmspec.covariances"></a>`covariances` | `Tensor.f64` |  |
| <a name="fld-fromgmmspec.covtype"></a>`covType` | `cov_type` |  |

### <a name="val-fitbgmm"></a>`fitBgmm`

```sml
val fitBgmm : bgmm_config -> Tensor.f64 -> bgmm_model
```

`fitBgmm cfg x` fits a Variational Dirichlet Process Gaussian Mixture Model via variational EM.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid configuration, non-finite input, or singular covariance.

### <a name="val-predictbgmm"></a>`predictBgmm`

```sml
val predictBgmm : bgmm_model -> Tensor.f64 -> Tensor.i64
```

`predictBgmm m x` predicts the most likely component index `[nSamples]` for rows of `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite input.

### <a name="val-predictprobabgmm"></a>`predictProbaBgmm`

```sml
val predictProbaBgmm : bgmm_model -> Tensor.f64 -> Tensor.f64
```

`predictProbaBgmm m x` predicts posterior component responsibilities `[nSamples, nComponents]`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite input.

### <a name="val-bgmmparams"></a>`bgmmParams`

```sml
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
```

`bgmmParams m` returns variational parameters `{weights, means, covariances, covType, weightConcentration, converged, nIter, lowerBound}`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bgmmparams.weights"></a>`weights` | `Tensor.f64` |  |
| <a name="fld-bgmmparams.means"></a>`means` | `Tensor.f64` |  |
| <a name="fld-bgmmparams.covariances"></a>`covariances` | `Tensor.f64` |  |
| <a name="fld-bgmmparams.covtype"></a>`covType` | `cov_type` |  |
| <a name="fld-bgmmparams.weightconcentration"></a>`weightConcentration` | `Tensor.f64` |  |
| <a name="fld-bgmmparams.converged"></a>`converged` | `bool` |  |
| <a name="fld-bgmmparams.niter"></a>`nIter` | `int` |  |
| <a name="fld-bgmmparams.lowerbound"></a>`lowerBound` | `real` |  |

## Spectral, MeanShift, AffinityPropagation &amp; BIRCH

### <a name="val-fitspectral"></a>`fitSpectral`

```sml
val fitSpectral : spectral_config -> Tensor.f64 -> spectral_result
```

`fitSpectral cfg x` clusters `x` via [`SparseLinAlg.symEigenSmallest`](../../math/float/sig/SPARSE_LIN_ALG.md#val-symeigensmallest) on the normalized graph Laplacian.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid configuration, non-finite input, or eigensolver failure.

### <a name="val-spectrallabels"></a>`spectralLabels`

```sml
val spectralLabels : spectral_result -> Tensor.i64
```

`spectralLabels res` returns `[nSamples]` cluster labels from spectral clustering.

### <a name="val-spectralaffinitymatrix"></a>`spectralAffinityMatrix`

```sml
val spectralAffinityMatrix : spectral_result -> SparseLinAlg.csr_mat
```

`spectralAffinityMatrix res` returns the symmetric sparse affinity matrix used by spectral clustering.

### <a name="val-estimatebandwidth"></a>`estimateBandwidth`

```sml
val estimateBandwidth : {quantile : real, nSamples : int option, seed : Word64.word} -> Tensor.f64 -> real
```

`estimateBandwidth {quantile, nSamples, seed} x` estimates MeanShift kernel bandwidth from pairwise k-NN quantiles.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `quantile` outside `(0, 1]`, empty/non-finite `x`, or invalid `nSamples`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-estimatebandwidth.quantile"></a>`quantile` | `real` |  |
| <a name="fld-estimatebandwidth.nsamples"></a>`nSamples` | `int option` |  |
| <a name="fld-estimatebandwidth.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-fitmeanshift"></a>`fitMeanShift`

```sml
val fitMeanShift : meanshift_config -> Tensor.f64 -> meanshift_model
```

`fitMeanShift cfg x` finds density modes of `x` via iterative kernel mean shift.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid configuration or non-finite input.

### <a name="val-predictmeanshift"></a>`predictMeanShift`

```sml
val predictMeanShift : meanshift_model -> Tensor.f64 -> Tensor.i64
```

`predictMeanShift m x` assigns each row of `x` to its nearest learned mode (or `~1` when `clusterAll = false`).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite input.

### <a name="val-meanshiftinfo"></a>`meanShiftInfo`

```sml
val meanShiftInfo : meanshift_model -> {clusterCenters : Tensor.f64, labels : Tensor.i64, nIter : int}
```

`meanShiftInfo m` returns `{clusterCenters, labels, nIter}` of fitted MeanShift model `m`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-meanshiftinfo.clustercenters"></a>`clusterCenters` | `Tensor.f64` |  |
| <a name="fld-meanshiftinfo.labels"></a>`labels` | `Tensor.i64` |  |
| <a name="fld-meanshiftinfo.niter"></a>`nIter` | `int` |  |

### <a name="val-fitaffinityprop"></a>`fitAffinityProp`

```sml
val fitAffinityProp : affinity_prop_config -> Tensor.f64 -> affinity_prop_model
```

`fitAffinityProp cfg x` clusters `x` by damped responsibility/availability message passing.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid configuration or non-finite input.

### <a name="val-predictaffinityprop"></a>`predictAffinityProp`

```sml
val predictAffinityProp : affinity_prop_model -> Tensor.f64 -> Tensor.i64
```

`predictAffinityProp m x` assigns each row of `x` to its nearest exemplar.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite input.

### <a name="val-affinitypropinfo"></a>`affinityPropInfo`

```sml
val affinityPropInfo : affinity_prop_model -> {clusterCentersIndices : Tensor.i64, clusterCenters : Tensor.f64, labels : Tensor.i64, nIter : int}
```

`affinityPropInfo m` returns `{clusterCentersIndices, clusterCenters, labels, nIter}`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-affinitypropinfo.clustercentersindices"></a>`clusterCentersIndices` | `Tensor.i64` |  |
| <a name="fld-affinitypropinfo.clustercenters"></a>`clusterCenters` | `Tensor.f64` |  |
| <a name="fld-affinitypropinfo.labels"></a>`labels` | `Tensor.i64` |  |
| <a name="fld-affinitypropinfo.niter"></a>`nIter` | `int` |  |

### <a name="val-fitbirch"></a>`fitBirch`

```sml
val fitBirch : birch_config -> Tensor.f64 -> birch_model
```

`fitBirch cfg x` incrementally summarizes `x` in a CF-tree and optionally merges subclusters.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid configuration or non-finite input.

### <a name="val-predictbirch"></a>`predictBirch`

```sml
val predictBirch : birch_model -> Tensor.f64 -> Tensor.i64
```

`predictBirch m x` assigns each row of `x` to the cluster of its nearest CF subcluster centroid.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite input.

### <a name="val-transformbirch"></a>`transformBirch`

```sml
val transformBirch : birch_model -> Tensor.f64 -> Tensor.f64
```

`transformBirch m x` computes `[nSamples, nSubclusters]` Euclidean distances from `x` to CF subclusters.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch or non-finite input.

### <a name="val-birchinfo"></a>`birchInfo`

```sml
val birchInfo : birch_model -> {subclusterCenters : Tensor.f64, subclusterLabels : Tensor.i64, labels : Tensor.i64}
```

`birchInfo m` returns `{subclusterCenters, subclusterLabels, labels}` of fitted BIRCH model `m`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-birchinfo.subclustercenters"></a>`subclusterCenters` | `Tensor.f64` |  |
| <a name="fld-birchinfo.subclusterlabels"></a>`subclusterLabels` | `Tensor.i64` |  |
| <a name="fld-birchinfo.labels"></a>`labels` | `Tensor.i64` |  |

## First-Class \`MlPipe\` Adapters

### <a name="val-askmeans"></a>`asKMeans`

```sml
val asKMeans : kmeans_config -> MlPipe.clusterer_spec
```

`asKMeans cfg` wraps `fitKMeans cfg` as a first-class [`MlPipe.clusterer_spec`](../sig/ML_PIPE.md#type-clusterer_spec).

### <a name="val-asminibatchkmeans"></a>`asMiniBatchKMeans`

```sml
val asMiniBatchKMeans : minibatch_config -> MlPipe.clusterer_spec
```

`asMiniBatchKMeans cfg` wraps `fitMiniBatchKMeans cfg` as a first-class [`MlPipe.clusterer_spec`](../sig/ML_PIPE.md#type-clusterer_spec).

### <a name="val-askmedoids"></a>`asKMedoids`

```sml
val asKMedoids : kmedoids_config -> MlPipe.clusterer_spec
```

`asKMedoids cfg` wraps `fitKMedoids cfg` as a first-class [`MlPipe.clusterer_spec`](../sig/ML_PIPE.md#type-clusterer_spec).

### <a name="val-asdbscan"></a>`asDbscan`

```sml
val asDbscan : dbscan_config -> MlPipe.clusterer_spec
```

`asDbscan cfg` wraps `fitDbscan cfg` as a first-class [`MlPipe.clusterer_spec`](../sig/ML_PIPE.md#type-clusterer_spec).

### <a name="val-asoptics"></a>`asOptics`

```sml
val asOptics : optics_config -> MlPipe.clusterer_spec
```

`asOptics cfg` wraps `fitOptics cfg` as a first-class [`MlPipe.clusterer_spec`](../sig/ML_PIPE.md#type-clusterer_spec).

### <a name="val-ashdbscan"></a>`asHdbscan`

```sml
val asHdbscan : hdbscan_config -> MlPipe.clusterer_spec
```

`asHdbscan cfg` wraps `fitHdbscan cfg` as a first-class [`MlPipe.clusterer_spec`](../sig/ML_PIPE.md#type-clusterer_spec).

### <a name="val-asagglomerative"></a>`asAgglomerative`

```sml
val asAgglomerative : agglomerative_config -> MlPipe.clusterer_spec
```

`asAgglomerative cfg` wraps `fitAgglomerative cfg` as a first-class [`MlPipe.clusterer_spec`](../sig/ML_PIPE.md#type-clusterer_spec).

### <a name="val-asgmm"></a>`asGmm`

```sml
val asGmm : gmm_config -> MlPipe.clusterer_spec
```

`asGmm cfg` wraps `fitGmm cfg` as a first-class [`MlPipe.clusterer_spec`](../sig/ML_PIPE.md#type-clusterer_spec).

### <a name="val-asbgmm"></a>`asBgmm`

```sml
val asBgmm : bgmm_config -> MlPipe.clusterer_spec
```

`asBgmm cfg` wraps `fitBgmm cfg` as a first-class [`MlPipe.clusterer_spec`](../sig/ML_PIPE.md#type-clusterer_spec).

### <a name="val-asspectral"></a>`asSpectral`

```sml
val asSpectral : spectral_config -> MlPipe.clusterer_spec
```

`asSpectral cfg` wraps `fitSpectral cfg` as a first-class [`MlPipe.clusterer_spec`](../sig/ML_PIPE.md#type-clusterer_spec).

### <a name="val-asmeanshift"></a>`asMeanShift`

```sml
val asMeanShift : meanshift_config -> MlPipe.clusterer_spec
```

`asMeanShift cfg` wraps `fitMeanShift cfg` as a first-class [`MlPipe.clusterer_spec`](../sig/ML_PIPE.md#type-clusterer_spec).

### <a name="val-asaffinityprop"></a>`asAffinityProp`

```sml
val asAffinityProp : affinity_prop_config -> MlPipe.clusterer_spec
```

`asAffinityProp cfg` wraps `fitAffinityProp cfg` as a first-class [`MlPipe.clusterer_spec`](../sig/ML_PIPE.md#type-clusterer_spec).

### <a name="val-asbirch"></a>`asBirch`

```sml
val asBirch : birch_config -> MlPipe.clusterer_spec
```

`asBirch cfg` wraps `fitBirch cfg` as a first-class [`MlPipe.clusterer_spec`](../sig/ML_PIPE.md#type-clusterer_spec).

---

<sub>Generated by runedoc from lib/ml/ml\_cluster\_sig.sml; do not edit.</sub>
