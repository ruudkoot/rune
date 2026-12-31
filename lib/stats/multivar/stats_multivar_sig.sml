(* Shared pure-SML classical multivariate statistics and regularized linear
   modeling core (`lib/stats/multivar`).

   Consumed by both `lib/stats` and `lib/ml` so PCA, Factor Analysis + factor
   rotations, Canonical Correlation Analysis, MDS, Procrustes, LDA/QDA,
   K-Means / Hierarchical / GMM clustering, Nearest Correlation Matrix, and
   Ridge / Lasso / LARS / ElasticNet share one zero-duplication kernel suite
   under `StatsError.Error` and `StatsLimits.t`.

   Area: Numerical computing and statistics

   Equivalents: NAG Mark 31.1 `G02` (`g02aa`..`g02ap`, `g02ka`, `g02ma`),
   `G03` (`g03aa`..`g03ga`); R `stats` (`prcomp`, `factanal`, `cancor`,
   `cmdscale`, `kmeans`, `hclust`), `MASS` (`lda`, `qda`), `glmnet`, `lars`;
   scikit-learn `decomposition`, `cluster`, `discriminant_analysis`, `linear_model`. *)
signature STATS_MULTIVAR =
sig
  (* ---- Principal Component Analysis & Factor Analysis (`G03`) ---- *)

  (* Orthogonal or oblique factor loading rotation rule. *)
  datatype rotation =
      NoRotation        (* Retain unrotated principal loadings. *)
    | Varimax           (* Kaiser orthogonal Varimax rotation maximizing squared-loading column variance. *)
    | Quartimax         (* Orthogonal Quartimax rotation simplifying row loadings. *)
    | Equamax           (* Orthogonal Equamax compromise between Varimax and Quartimax. *)
    | Promax of real    (* Hendrickson-White oblique Promax rotation with target power `kappa > 1.0`. *)
    | Oblimin of real   (* Jennrich-Sampson oblique Direct Oblimin rotation with parameter `gamma`. *)

  (* Fitted Principal Component Analysis model. *)
  type pca_result = {
    mean : Tensor.f64,
    components : Tensor.f64,
    explainedVariance : Tensor.f64,
    explainedVarianceRatio : Tensor.f64,
    singularValues : Tensor.f64,
    scores : Tensor.f64
  }

  (* Fitted Factor Analysis model with optional rotation. *)
  type factor_result = {
    loadings : Tensor.f64,
    uniquenesses : Tensor.f64,
    rotationMatrix : Tensor.f64,
    factorCorr : Tensor.f64,
    logLik : real,
    chiSqStat : real,
    df : int,
    converged : bool
  }

  (* `pca {limits, data, nComponents, standardize}` fits exact SVD-based PCA on `(n x p)` matrix `data`.

     Raises: `StatsError.Error` on invalid shape, non-finite values, or limit violation.

     Equivalents: NAG `g03aa` (`nag_mv_prin_comp`); R `prcomp`. *)
  val pca : {
    limits : StatsLimits.t,
    data : Tensor.f64,
    nComponents : int option,
    standardize : bool
  } -> pca_result

  (* `factorAnalysis {limits, data, nFactors, rotation, maxIter, tol}` fits maximum-likelihood factor analysis with optional Kaiser/oblique rotation.

     Raises: `StatsError.Error` on invalid configuration, rank deficiency, or limit violation.

     Equivalents: NAG `g03ca`, `g03ba`; R `factanal`. *)
  val factorAnalysis : {
    limits : StatsLimits.t,
    data : Tensor.f64,
    nFactors : int,
    rotation : rotation,
    maxIter : int,
    tol : real
  } -> factor_result

  (* `rotateLoadings {loadings, rotation, kaiserNormalize, maxIter, tol}` applies orthogonal or oblique rotation to a `(p x k)` loading matrix.

     Raises: `StatsError.Error` on invalid shape, non-finite values, or invalid rotation parameters.

     Equivalents: NAG `g03ba` (`nag_mv_orthog_rot`), `g03bb`. *)
  val rotateLoadings : {
    loadings : Tensor.f64,
    rotation : rotation,
    kaiserNormalize : bool,
    maxIter : int,
    tol : real
  } -> {rotated : Tensor.f64, transform : Tensor.f64, factorCorr : Tensor.f64, converged : bool}

  (* ---- Canonical Correlation, MDS, Procrustes & Discriminant Analysis ---- *)

  (* Fitted Canonical Correlation Analysis model between blocks `X` and `Y`. *)
  type cca_result = {
    correlations : Tensor.f64,
    xWeights : Tensor.f64,
    yWeights : Tensor.f64,
    xScores : Tensor.f64,
    yScores : Tensor.f64,
    wilksLambda : Tensor.f64,
    pValues : Tensor.f64
  }

  (* `cca {limits, x, y}` computes Canonical Correlation Analysis and Bartlett/Wilks significance tests.

     Raises: `StatsError.Error` on row mismatch, insufficient observations, or limit violation.

     Equivalents: NAG `g03ad` (`nag_mv_canon_corr`); R `cancor`. *)
  val cca : {limits : StatsLimits.t, x : Tensor.f64, y : Tensor.f64} -> cca_result

  (* `mdsClassical {limits, distMatrix, nComponents}` performs Torgerson-Gower classical metric multidimensional scaling.

     Raises: `StatsError.Error` on non-square/non-symmetric distance matrix or limit violation.

     Equivalents: NAG `g03fa` (`nag_mv_mds`); R `cmdscale`. *)
  val mdsClassical : {
    limits : StatsLimits.t,
    distMatrix : Tensor.f64,
    nComponents : int
  } -> {coords : Tensor.f64, eigenvalues : Tensor.f64, goodnessOfFit : real}

  (* `procrustes {target, source, allowScaling, allowReflection}` finds the optimal orthogonal/similarity alignment of `source` onto `target`.

     Raises: `StatsError.Error` on shape mismatch or non-finite inputs.

     Equivalents: NAG `g03bc` (`nag_mv_proc_rot`); SciPy `scipy.spatial.procrustes`. *)
  val procrustes : {
    target : Tensor.f64,
    source : Tensor.f64,
    allowScaling : bool,
    allowReflection : bool
  } -> {aligned : Tensor.f64, rotation : Tensor.f64, scale : real, translation : Tensor.f64, residualNorm : real}

  (* ---- Nearest Correlation Matrix (`G02`) ---- *)

  (* Result of Qi-Sun / Higham nearest correlation matrix projection. *)
  type nearest_corr_result = {
    matrix : Tensor.f64,
    frobError : real,
    iterations : int,
    converged : bool
  }

  (* `nearestCorrelation {limits, matrix, weights, minEigenvalue, tol, maxIter}` computes the nearest valid correlation matrix via Qi-Sun semismooth Newton.

     Raises: `StatsError.Error` on non-square matrix, invalid weights, or limit violation.

     Equivalents: NAG `g02aa`, `g02ab`, `g02aj` (`nag_correg_corrmat_nearest`); Higham (2002) / Qi-Sun (2006). *)
  val nearestCorrelation : {
    limits : StatsLimits.t,
    matrix : Tensor.f64,
    weights : Tensor.f64 option,
    minEigenvalue : real,
    tol : real,
    maxIter : int
  } -> nearest_corr_result

  (* ---- Clustering, Discriminant Analysis & Regularized Linear Models ---- *)

  (* Agglomerative hierarchical linkage criterion. *)
  datatype linkage = Single | Complete | Average | Ward | Centroid | Median

  (* `kmeans {limits, data, k, maxIter, tol, nInit, rng}` partitions `data` into `k` clusters using K-Means++ initialization and Elkan/Lloyd refinement.

     Raises: `StatsError.Error` on invalid `k`, empty data, or limit violation.

     Equivalents: NAG `g03ef` (`nag_mv_kmeans_cluster_analysis`); R `kmeans`. *)
  val kmeans : {
    limits : StatsLimits.t,
    data : Tensor.f64,
    k : int,
    maxIter : int,
    tol : real,
    nInit : int,
    rng : Random.gen
  } -> {centers : Tensor.f64, labels : int vector, inertia : real, iterations : int, rng : Random.gen}

  (* `hierarchicalCluster {limits, distMatrix, linkage}` computes an agglomerative dendrogram via nearest-neighbor chain / Lance-Williams updates.

     Raises: `StatsError.Error` on invalid distance matrix or limit violation.

     Equivalents: NAG `g03ec` (`nag_mv_hierar_cluster_analysis`); R `hclust`. *)
  val hierarchicalCluster : {
    limits : StatsLimits.t,
    distMatrix : Tensor.f64,
    linkage : linkage
  } -> {merges : (int * int) vector, heights : RealVector.vector, sizes : int vector}

  (* `larsPath {limits, x, y, lassoMode, maxSteps}` computes the exact LARS or LASSO piecewise-linear regularization path.

     Raises: `StatsError.Error` on shape mismatch, non-finite values, or limit violation.

     Equivalents: NAG `g02ma`, `g02mb` (`nag_correg_lars`); R `lars::lars`; scikit-learn `lars_path`. *)
  val larsPath : {
    limits : StatsLimits.t,
    x : Tensor.f64,
    y : Tensor.f64,
    lassoMode : bool,
    maxSteps : int option
  } -> {alphas : RealVector.vector, coefPath : Tensor.f64, activeOrder : int vector}

  (* `ridgeFit {limits, x, y, lambda, fitIntercept}` fits L2-penalized Ridge regression via SVD with optional GCV score.

     Raises: `StatsError.Error` on negative `lambda`, shape mismatch, or limit violation.

     Equivalents: NAG `g02ka`, `g02kb` (`nag_correg_ridge`); scikit-learn `Ridge`. *)
  val ridgeFit : {
    limits : StatsLimits.t,
    x : Tensor.f64,
    y : Tensor.f64,
    lambda : real,
    fitIntercept : bool
  } -> {coef : Tensor.f64, intercept : real, dfEff : real, gcv : real}

  (* ---- Extended Nearest Correlation Matrix (`G02AK`, `G02AP`) ---- *)

  (* Result of fixed-rank or factor-structure nearest correlation matrix projection (`g02ak`). *)
  type fixed_rank_corr_result = {
    matrix : Tensor.f64,
    factors : Tensor.f64,
    frobError : real,
    iterations : int,
    converged : bool
  }

  (* `nearestCorrelationFixedRank spec` computes the nearest fixed-rank or factor-structure correlation matrix (Borsdorf-Higham).

     When `strictRank = false`, solves `X = diag(1 - diag(F F^T)) + F F^T` with `diag >= minDiag`; when `strictRank = true`, enforces exact rank `<= rank` (`X = F F^T`).

     Raises: `StatsError.Error` on non-square matrix, invalid `rank` or `minDiag`, non-finite values, or limit violation.

     Equivalents: NAG `g02ak` (`nag_correg_corrmat_nearest_rank`); Borsdorf-Higham-Raydan (2010). *)
  val nearestCorrelationFixedRank : {
    limits : StatsLimits.t,
    matrix : Tensor.f64,
    rank : int,
    strictRank : bool,
    minDiag : real,
    tol : real,
    maxIter : int
  } -> fixed_rank_corr_result

  (* `nearestCorrelationTarget spec` computes the nearest valid correlation matrix holding entries where `fixedMask` is `true` equal to the symmetrized entries of `matrix`.

     Raises: `StatsError.Error` on non-square matrix, mask shape mismatch, invalid `minEigenvalue`, infeasible fixed submatrix, or limit violation.

     Equivalents: NAG `g02ap` (`nag_correg_corrmat_nearest_bounded`). *)
  val nearestCorrelationTarget : {
    limits : StatsLimits.t,
    matrix : Tensor.f64,
    fixedMask : Tensor.mask,
    minEigenvalue : real,
    tol : real,
    maxIter : int
  } -> nearest_corr_result

  (* ---- Partial Correlation & Fast-MCD Robust Covariance (`G02`) ---- *)

  (* Full partial correlation matrix and two-sided Student-t p-values controlling for all remaining variables. *)
  type partial_corr_result = {
    partialCorr : Tensor.f64,
    tStats : Tensor.f64,
    pValues : Tensor.f64,
    df : int
  }

  (* `partialCorrelation {limits, data}` computes the all-pairs partial correlation matrix and significance tests via precision-matrix inversion.

     Raises: `StatsError.Error` on insufficient observations (`n <= p + 1`), singular covariance, non-finite inputs, or limit violation.

     Equivalents: NAG `g02by` (`nag_correg_coeffs_pearson_partial`); R `ppcor::pcor`. *)
  val partialCorrelation : {limits : StatsLimits.t, data : Tensor.f64} -> partial_corr_result

  (* `partialCorrPair {limits, x, y, z}` computes the partial correlation between vectors `x` and `y` controlling for columns of matrix `z`.

     Raises: `StatsError.Error` on length mismatch, insufficient degrees of freedom, zero residual variance, or limit violation.

     Equivalents: NAG `g02by`; R `ppcor::pcor.test`. *)
  val partialCorrPair : {
    limits : StatsLimits.t,
    x : Tensor.f64,
    y : Tensor.f64,
    z : Tensor.f64
  } -> {r : real, tStat : real, df : int, pValue : real}

  (* Reweighted Fast-MCD robust multivariate location, covariance, and correlation estimate. *)
  type mcd_result = {
    location : Tensor.f64,
    covariance : Tensor.f64,
    correlation : Tensor.f64,
    mahalanobis : Tensor.f64,
    inlierMask : bool vector,
    supportSize : int,
    rawLogDet : real,
    rng : Random.gen
  }

  (* `mcdRobustCov spec` computes Rousseeuw-Van Driessen reweighted Fast-MCD robust location, scatter, and correlation matrices.

     Raises: `StatsError.Error` on invalid `alpha` (must lie in `[0.5, 1.0]`), insufficient data, singular subsets, or limit violation.

     Equivalents: NAG `g02hl` (`nag_robust_cov_mcd`); R `MASS::cov.mcd`; scikit-learn `MinCovDet`. *)
  val mcdRobustCov : {
    limits : StatsLimits.t,
    data : Tensor.f64,
    alpha : real,
    nTrials : int,
    rng : Random.gen
  } -> mcd_result

  (* ---- MANOVA, Hotelling T^2 & Box's M (`G03`) ---- *)

  (* Single multivariate test statistic with its approximate or exact F transformation and p-value. *)
  type manova_stat = {
    statistic : real,
    fStat : real,
    df1 : real,
    df2 : real,
    pValue : real
  }

  (* One-way MANOVA result reporting Wilks' Lambda, Pillai's trace, Hotelling-Lawley trace, and Roy's largest root. *)
  type manova_result = {
    wilks : manova_stat,
    pillai : manova_stat,
    hotellingLawley : manova_stat,
    roy : manova_stat,
    eigenvalues : Tensor.f64,
    hMatrix : Tensor.f64,
    eMatrix : Tensor.f64,
    dfHyp : int,
    dfErr : int,
    groupLabels : Tensor.i64
  }

  (* `manova {limits, data, groups}` performs one-way multivariate analysis of variance with all four classical test criteria and Rao/Pillai/Roy F p-values.

     Raises: `StatsError.Error` on fewer than 2 groups, row mismatch, singular error SSCP `E`, non-finite values, or limit violation.

     Equivalents: NAG `g03ac` (`nag_mv_canon_var`); R `stats::manova`. *)
  val manova : {limits : StatsLimits.t, data : Tensor.f64, groups : Tensor.i64} -> manova_result

  (* `hotellingT2 {limits, x, y}` performs Hotelling's two-sample `T^2` test of equal multivariate mean vectors under pooled covariance.

     Raises: `StatsError.Error` on feature mismatch, insufficient samples (`n1 + n2 <= p + 1`), singular pooled covariance, or limit violation.

     Equivalents: R `Hotelling::hotelling.test`. *)
  val hotellingT2 : {limits : StatsLimits.t, x : Tensor.f64, y : Tensor.f64} -> {
    t2 : real,
    fStat : real,
    df1 : real,
    df2 : real,
    pValue : real,
    meanDiff : Tensor.f64,
    pooledCov : Tensor.f64
  }

  (* `boxM {limits, data, groups}` performs Box's M test for homogeneity of covariance matrices across two or more groups.

     Raises: `StatsError.Error` on fewer than 2 groups, any group with `n_i <= p`, singular group covariance, or limit violation.

     Equivalents: R `biotools::boxM` / `heplots::boxM`. *)
  val boxM : {limits : StatsLimits.t, data : Tensor.f64, groups : Tensor.i64} -> {
    mStat : real,
    chiSqStat : real,
    df : real,
    pValue : real,
    fStat : real,
    fDf1 : real,
    fDf2 : real,
    fPValue : real
  }

  (* ---- Correspondence Analysis (`G03`) ---- *)

  (* Simple two-way Correspondence Analysis SVD inertia decomposition. *)
  type ca_result = {
    singularValues : Tensor.f64,
    inertias : Tensor.f64,
    inertiaRatio : Tensor.f64,
    totalInertia : real,
    chiSqStat : real,
    df : int,
    pValue : real,
    rowMasses : Tensor.f64,
    colMasses : Tensor.f64,
    rowCoords : Tensor.f64,
    colCoords : Tensor.f64,
    rowStdCoords : Tensor.f64,
    colStdCoords : Tensor.f64
  }

  (* Multiple Correspondence Analysis (MCA) indicator-matrix decomposition. *)
  type mca_result = {
    singularValues : Tensor.f64,
    inertias : Tensor.f64,
    inertiaRatio : Tensor.f64,
    totalInertia : real,
    rowCoords : Tensor.f64,
    categoryCoords : Tensor.f64,
    categoryCounts : int vector,
    nCategories : int
  }

  (* `correspondenceAnalysis {limits, table, nComponents}` decomposes a two-way non-negative contingency table via chi-square SVD.

     Raises: `StatsError.Error` on negative entries, zero row/column totals, table smaller than `2 x 2`, or limit violation.

     Equivalents: NAG `g03ea`; R `MASS::corresp` / `ca::ca`. *)
  val correspondenceAnalysis : {
    limits : StatsLimits.t,
    table : Tensor.f64,
    nComponents : int option
  } -> ca_result

  (* `multipleCorrespondenceAnalysis {limits, categories, nComponents}` computes multi-way MCA over an `[n, q]` integer-coded categorical matrix.

     Raises: `StatsError.Error` on fewer than 2 variables, empty/constant columns, or limit violation.

     Equivalents: R `MASS::mca` / `FactoMineR::MCA`. *)
  val multipleCorrespondenceAnalysis : {
    limits : StatsLimits.t,
    categories : Tensor.i64,
    nComponents : int option
  } -> mca_result

  (* ---- Partial Least Squares (PLS) & Principal Component Regression (PCR) (`G02`) ---- *)

  (* Algorithmic variant for Partial Least Squares regression. *)
  datatype pls_method =
      PlsNipals (* Iterative Wold NIPALS deflation algorithm. *)
    | PlsSimpls (* De Jong (1993) direct cross-covariance SIMPLS algorithm. *)

  (* Fitted Partial Least Squares regression model supporting multi-response `Y`. *)
  type pls_result = {
    xWeights : Tensor.f64,
    yWeights : Tensor.f64,
    xLoadings : Tensor.f64,
    yLoadings : Tensor.f64,
    xScores : Tensor.f64,
    yScores : Tensor.f64,
    coef : Tensor.f64,
    intercept : Tensor.f64,
    xMean : Tensor.f64,
    yMean : Tensor.f64,
    explainedVarX : Tensor.f64,
    explainedVarY : Tensor.f64
  }

  (* Fitted Principal Component Regression model supporting multi-response `Y`. *)
  type pcr_result = {
    coef : Tensor.f64,
    intercept : Tensor.f64,
    xMean : Tensor.f64,
    yMean : Tensor.f64,
    components : Tensor.f64,
    scores : Tensor.f64,
    explainedVarX : Tensor.f64,
    rSquared : Tensor.f64
  }

  (* `plsFit spec` fits a multi-response PLS regression model (`PlsNipals` or `PlsSimpls`) with `nComponents` latent factors.

     Raises: `StatsError.Error` on row mismatch, invalid `nComponents`, non-finite values, or limit violation.

     Equivalents: NAG `g02la`, `g02lb` (`nag_correg_pls_orth_scores`); R `pls::plsr`; scikit-learn `PLSRegression`. *)
  val plsFit : {
    limits : StatsLimits.t,
    x : Tensor.f64,
    y : Tensor.f64,
    nComponents : int,
    method : pls_method,
    scale : bool
  } -> pls_result

  (* `pcrFit spec` fits Principal Component Regression projecting `X` onto its top `nComponents` principal components.

     Raises: `StatsError.Error` on row mismatch, invalid `nComponents`, non-finite values, or limit violation.

     Equivalents: R `pls::pcr`. *)
  val pcrFit : {
    limits : StatsLimits.t,
    x : Tensor.f64,
    y : Tensor.f64,
    nComponents : int,
    standardize : bool
  } -> pcr_result

  (* ---- Furnival-Wilson Best-Subsets & Stepwise Regression (`G02`) ---- *)

  (* Model-selection criterion for best-subsets and stepwise regression. *)
  datatype subset_criterion =
      SubsetAic   (* Akaike Information Criterion `n * ln(RSS / n) + 2 * k`. *)
    | SubsetBic   (* Schwarz Bayesian Information Criterion `n * ln(RSS / n) + k * ln(n)`. *)
    | SubsetCp    (* Mallows' `C_p = RSS / s_full^2 - n + 2 * k`. *)
    | SubsetAdjR2 (* Adjusted coefficient of determination `1 - (1 - R^2) * (n - 1) / (n - k)`. *)

  (* Summary record for one evaluated predictor subset. *)
  type subset_entry = {
    size : int,
    features : int vector,
    rss : real,
    rSquared : real,
    adjRSquared : real,
    cp : real,
    aic : real,
    bic : real,
    coef : Tensor.f64,
    intercept : real
  }

  (* Result of Furnival-Wilson Leaps-and-Bounds best-subsets search. *)
  type best_subsets_result = {
    bestBySize : subset_entry vector,
    overallBest : subset_entry,
    nodesVisited : int,
    nodesPruned : int
  }

  (* Search direction for stepwise linear regression. *)
  datatype stepwise_direction =
      StepForward  (* Forward selection starting from intercept-only model. *)
    | StepBackward (* Backward elimination starting from full model. *)
    | StepBoth     (* Bidirectional forward/backward stepwise selection. *)

  (* Single trace entry recording one feature addition or removal during stepwise search. *)
  type stepwise_step = {
    step : int,
    added : bool,
    feature : int,
    score : real,
    rss : real
  }

  (* Fitted stepwise regression result with full selection trace. *)
  type stepwise_result = {
    selected : int vector,
    trace : stepwise_step vector,
    coef : Tensor.f64,
    intercept : real,
    rss : real,
    rSquared : real,
    adjRSquared : real,
    cp : real,
    aic : real,
    bic : real
  }

  (* `bestSubsets spec` finds the globally optimal predictor subsets of every size `1..maxSize` via Furnival-Wilson branch-and-bound.

     Raises: `StatsError.Error` on shape mismatch, insufficient observations, `maxSize` out of range, or limit violation.

     Equivalents: NAG `g02ef` (`nag_correg_linregs_all`); R `leaps::regsubsets`; Furnival & Wilson (1974). *)
  val bestSubsets : {
    limits : StatsLimits.t,
    x : Tensor.f64,
    y : Tensor.f64,
    maxSize : int option,
    criterion : subset_criterion
  } -> best_subsets_result

  (* `stepwiseRegression spec` performs forward, backward, or bidirectional stepwise regression optimizing `criterion`.

     Raises: `StatsError.Error` on shape mismatch, insufficient observations, non-finite inputs, or limit violation.

     Equivalents: NAG `g02ee` (`nag_correg_linregm_fit_stepwise`); R `stats::step`. *)
  val stepwiseRegression : {
    limits : StatsLimits.t,
    x : Tensor.f64,
    y : Tensor.f64,
    direction : stepwise_direction,
    criterion : subset_criterion,
    maxSteps : int option
  } -> stepwise_result
end
