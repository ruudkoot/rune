(* NAG Mark 31.1 Chapter `G03` compatibility facade: PCA, MANOVA, CCA, factor
   analysis and rotations, Procrustes, LDA/QDA, Hotelling `T^2`, Box's M,
   correspondence analysis, hierarchical/K-Means/GMM clustering, and MDS.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `G03` (`g03aa`, `g03ac`, `g03ad`, `g03ba`,
   `g03bc`, `g03ca`, `g03da`, `g03db`, `g03ea`, `g03ec`, `g03ef`, `g03fa`);
   `StatsMultivar`, `StatsDiscrim`, `StatsCluster`. *)
signature NAG_G03 =
sig
  (* `g03aa args` performs SVD Principal Component Analysis (`StatsMultivar.pca`).

     Equivalents: NAG `g03aa` (`nag_mv_prin_comp`). *)
  val g03aa : {limits : StatsLimits.t, data : Tensor.f64, nComponents : int option, standardize : bool} -> StatsMultivar.pca_result

  (* `nag_mv_prin_comp args` performs Principal Component Analysis (`g03aa`). *)
  val nag_mv_prin_comp : {limits : StatsLimits.t, data : Tensor.f64, nComponents : int option, standardize : bool} -> StatsMultivar.pca_result

  (* `g03ac args` performs one-way MANOVA (`StatsMultivar.manova`).

     Equivalents: NAG `g03ac` (`nag_mv_manova`). *)
  val g03ac : {limits : StatsLimits.t, data : Tensor.f64, groups : Tensor.i64} -> StatsMultivar.manova_result

  (* `nag_mv_manova args` performs one-way MANOVA (`g03ac`). *)
  val nag_mv_manova : {limits : StatsLimits.t, data : Tensor.f64, groups : Tensor.i64} -> StatsMultivar.manova_result

  (* `g03ad args` performs Canonical Correlation Analysis (`StatsMultivar.cca`).

     Equivalents: NAG `g03ad` (`nag_mv_canon_corr`). *)
  val g03ad : {limits : StatsLimits.t, x : Tensor.f64, y : Tensor.f64} -> StatsMultivar.cca_result

  (* `nag_mv_canon_corr args` performs Canonical Correlation Analysis (`g03ad`). *)
  val nag_mv_canon_corr : {limits : StatsLimits.t, x : Tensor.f64, y : Tensor.f64} -> StatsMultivar.cca_result

  (* `g03ba args` applies orthogonal or oblique factor loading rotation (`StatsMultivar.rotateLoadings`).

     Equivalents: NAG `g03ba` (`nag_mv_orthog_rot`). *)
  val g03ba : {
    loadings : Tensor.f64, rotation : StatsMultivar.rotation, kaiserNormalize : bool, maxIter : int, tol : real
  } -> {rotated : Tensor.f64, transform : Tensor.f64, factorCorr : Tensor.f64, converged : bool}

  (* `nag_mv_orthog_rot args` applies factor loading rotation (`g03ba`). *)
  val nag_mv_orthog_rot : {
    loadings : Tensor.f64, rotation : StatsMultivar.rotation, kaiserNormalize : bool, maxIter : int, tol : real
  } -> {rotated : Tensor.f64, transform : Tensor.f64, factorCorr : Tensor.f64, converged : bool}

  (* `g03bc args` computes orthogonal/similarity Procrustes alignment (`StatsMultivar.procrustes`).

     Equivalents: NAG `g03bc` (`nag_mv_proc_rot`). *)
  val g03bc : {
    target : Tensor.f64, source : Tensor.f64, allowScaling : bool, allowReflection : bool
  } -> {aligned : Tensor.f64, rotation : Tensor.f64, scale : real, translation : Tensor.f64, residualNorm : real}

  (* `nag_mv_proc_rot args` computes Procrustes alignment (`g03bc`). *)
  val nag_mv_proc_rot : {
    target : Tensor.f64, source : Tensor.f64, allowScaling : bool, allowReflection : bool
  } -> {aligned : Tensor.f64, rotation : Tensor.f64, scale : real, translation : Tensor.f64, residualNorm : real}

  (* `g03ca args` fits maximum-likelihood Factor Analysis (`StatsMultivar.factorAnalysis`).

     Equivalents: NAG `g03ca` (`nag_mv_factor`). *)
  val g03ca : {
    limits : StatsLimits.t, data : Tensor.f64, nFactors : int,
    rotation : StatsMultivar.rotation, maxIter : int, tol : real
  } -> StatsMultivar.factor_result

  (* `nag_mv_factor args` fits Factor Analysis (`g03ca`). *)
  val nag_mv_factor : {
    limits : StatsLimits.t, data : Tensor.f64, nFactors : int,
    rotation : StatsMultivar.rotation, maxIter : int, tol : real
  } -> StatsMultivar.factor_result

  (* `g03da args` fits Linear Discriminant Analysis (`StatsDiscrim.fitLda`).

     Equivalents: NAG `g03da` (`nag_mv_discrim_lda`). *)
  val g03da : {
    limits : StatsLimits.t, x : Tensor.f64, y : Tensor.i64,
    priors : RealVector.vector option, shrinkage : real option
  } -> StatsDiscrim.lda_fit

  (* `nag_mv_discrim_lda args` fits Linear Discriminant Analysis (`g03da`). *)
  val nag_mv_discrim_lda : {
    limits : StatsLimits.t, x : Tensor.f64, y : Tensor.i64,
    priors : RealVector.vector option, shrinkage : real option
  } -> StatsDiscrim.lda_fit

  (* `g03db args` fits Quadratic Discriminant Analysis (`StatsDiscrim.fitQda`).

     Equivalents: NAG `g03db` (`nag_mv_discrim_qda`). *)
  val g03db : {
    limits : StatsLimits.t, x : Tensor.f64, y : Tensor.i64,
    priors : RealVector.vector option, regParam : real
  } -> StatsDiscrim.qda_fit

  (* `nag_mv_discrim_qda args` fits Quadratic Discriminant Analysis (`g03db`). *)
  val nag_mv_discrim_qda : {
    limits : StatsLimits.t, x : Tensor.f64, y : Tensor.i64,
    priors : RealVector.vector option, regParam : real
  } -> StatsDiscrim.qda_fit

  (* `g03dc args` performs Hotelling's two-sample `T^2` test (`StatsMultivar.hotellingT2`). *)
  val g03dc : {limits : StatsLimits.t, x : Tensor.f64, y : Tensor.f64} -> {
    t2 : real, fStat : real, df1 : real, df2 : real, pValue : real, meanDiff : Tensor.f64, pooledCov : Tensor.f64
  }

  (* `nag_mv_discrim_hotelling_t2 args` performs Hotelling's two-sample `T^2` test (`g03dc`). *)
  val nag_mv_discrim_hotelling_t2 : {limits : StatsLimits.t, x : Tensor.f64, y : Tensor.f64} -> {
    t2 : real, fStat : real, df1 : real, df2 : real, pValue : real, meanDiff : Tensor.f64, pooledCov : Tensor.f64
  }

  (* `g03dd args` performs Box's M test of covariance homogeneity (`StatsMultivar.boxM`). *)
  val g03dd : {limits : StatsLimits.t, data : Tensor.f64, groups : Tensor.i64} -> {
    mStat : real, chiSqStat : real, df : real, pValue : real, fStat : real, fDf1 : real, fDf2 : real, fPValue : real
  }

  (* `nag_mv_box_m args` performs Box's M test (`g03dd`). *)
  val nag_mv_box_m : {limits : StatsLimits.t, data : Tensor.f64, groups : Tensor.i64} -> {
    mStat : real, chiSqStat : real, df : real, pValue : real, fStat : real, fDf1 : real, fDf2 : real, fPValue : real
  }

  (* `g03ea args` performs simple two-way Correspondence Analysis (`StatsMultivar.correspondenceAnalysis`).

     Equivalents: NAG `g03ea` (`nag_mv_corresp`). *)
  val g03ea : {limits : StatsLimits.t, table : Tensor.f64, nComponents : int option} -> StatsMultivar.ca_result

  (* `nag_mv_corresp args` performs Correspondence Analysis (`g03ea`). *)
  val nag_mv_corresp : {limits : StatsLimits.t, table : Tensor.f64, nComponents : int option} -> StatsMultivar.ca_result

  (* `g03eb args` performs Multiple Correspondence Analysis (`StatsMultivar.multipleCorrespondenceAnalysis`). *)
  val g03eb : {limits : StatsLimits.t, categories : Tensor.i64, nComponents : int option} -> StatsMultivar.mca_result

  (* `nag_mv_mca args` performs Multiple Correspondence Analysis (`g03eb`). *)
  val nag_mv_mca : {limits : StatsLimits.t, categories : Tensor.i64, nComponents : int option} -> StatsMultivar.mca_result

  (* `g03ec args` computes agglomerative hierarchical clustering (`StatsMultivar.hierarchicalCluster`).

     Equivalents: NAG `g03ec` (`nag_mv_hierar_cluster_analysis`). *)
  val g03ec : {
    limits : StatsLimits.t, distMatrix : Tensor.f64, linkage : StatsMultivar.linkage
  } -> {merges : (int * int) vector, heights : RealVector.vector, sizes : int vector}

  (* `nag_mv_hierar_cluster_analysis args` computes hierarchical clustering (`g03ec`). *)
  val nag_mv_hierar_cluster_analysis : {
    limits : StatsLimits.t, distMatrix : Tensor.f64, linkage : StatsMultivar.linkage
  } -> {merges : (int * int) vector, heights : RealVector.vector, sizes : int vector}

  (* `g03ef args` performs K-Means++ clustering (`StatsMultivar.kmeans`).

     Equivalents: NAG `g03ef` (`nag_mv_kmeans_cluster_analysis`). *)
  val g03ef : {
    limits : StatsLimits.t, data : Tensor.f64, k : int,
    maxIter : int, tol : real, nInit : int, rng : Random.gen
  } -> {centers : Tensor.f64, labels : int vector, inertia : real, iterations : int, rng : Random.gen}

  (* `nag_mv_kmeans_cluster_analysis args` performs K-Means clustering (`g03ef`). *)
  val nag_mv_kmeans_cluster_analysis : {
    limits : StatsLimits.t, data : Tensor.f64, k : int,
    maxIter : int, tol : real, nInit : int, rng : Random.gen
  } -> {centers : Tensor.f64, labels : int vector, inertia : real, iterations : int, rng : Random.gen}

  (* `g03eg args` fits a Gaussian Mixture Model (`StatsCluster.fitGmm`). *)
  val g03eg : {
    limits : StatsLimits.t, data : Tensor.f64, k : int, covType : StatsCluster.cov_type,
    regCovar : real, maxIter : int, tol : real, nInit : int, rng : Random.gen
  } -> StatsCluster.gmm_fit * Random.gen

  (* `nag_mv_gmm_cluster args` fits a Gaussian Mixture Model (`g03eg`). *)
  val nag_mv_gmm_cluster : {
    limits : StatsLimits.t, data : Tensor.f64, k : int, covType : StatsCluster.cov_type,
    regCovar : real, maxIter : int, tol : real, nInit : int, rng : Random.gen
  } -> StatsCluster.gmm_fit * Random.gen

  (* `g03fa args` performs classical metric multidimensional scaling (`StatsMultivar.mdsClassical`).

     Equivalents: NAG `g03fa` (`nag_mv_mds`). *)
  val g03fa : {
    limits : StatsLimits.t, distMatrix : Tensor.f64, nComponents : int
  } -> {coords : Tensor.f64, eigenvalues : Tensor.f64, goodnessOfFit : real}

  (* `nag_mv_mds args` performs classical metric MDS (`g03fa`). *)
  val nag_mv_mds : {
    limits : StatsLimits.t, distMatrix : Tensor.f64, nComponents : int
  } -> {coords : Tensor.f64, eigenvalues : Tensor.f64, goodnessOfFit : real}
end
