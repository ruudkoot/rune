(* Shared pure-SML Gaussian Mixture Models (`GMM`) with EM estimation plus
   unified access to K-Means and Agglomerative Hierarchical clustering.

   Area: Numerical computing and statistics

   Equivalents: NAG Mark 31.1 `G03` (`g03ec`, `g03ef`); R `mclust::Mclust`,
   `stats::kmeans`, `stats::hclust`; scikit-learn `GaussianMixture`, `KMeans`,
   `AgglomerativeClustering`. *)
signature STATS_CLUSTER =
sig
  (* Covariance structure shared or per-component in a Gaussian Mixture Model. *)
  datatype cov_type =
      FullCov      (* Unrestricted per-component `[p, p]` SPD covariance matrices. *)
    | TiedCov      (* Single `[p, p]` SPD covariance matrix shared across all components. *)
    | DiagCov      (* Per-component diagonal covariance matrices. *)
    | SphericalCov (* Per-component isotropic variance `sigma_k^2 * I`. *)

  (* Immutable fitted Gaussian Mixture Model. *)
  type gmm_fit

  (* `fitGmm spec` fits a `k`-component Gaussian Mixture Model via K-Means++ initialization and regularized EM.

     Raises: `StatsError.Error` on invalid `k`, `regCovar`, `tol`, `maxIter`, `nInit`, non-finite input, or limit violation.

     Equivalents: R `mclust::Mclust`; scikit-learn `GaussianMixture`. *)
  val fitGmm : {
    limits : StatsLimits.t,
    data : Tensor.f64,
    k : int,
    covType : cov_type,
    regCovar : real,
    maxIter : int,
    tol : real,
    nInit : int,
    rng : Random.gen
  } -> gmm_fit * Random.gen

  (* `predictGmm fit xNew` assigns each row of `xNew` to its highest-responsibility Gaussian component `0..k-1`.

     Raises: `StatsError.Error` on feature dimension mismatch or non-finite input. *)
  val predictGmm : gmm_fit -> Tensor.f64 -> int vector

  (* `predictProbaGmm fit xNew` returns the `[m, k]` posterior responsibility matrix for rows of `xNew`.

     Raises: `StatsError.Error` on feature dimension mismatch or non-finite input. *)
  val predictProbaGmm : gmm_fit -> Tensor.f64 -> Tensor.f64

  (* `scoreSamplesGmm fit xNew` evaluates the per-row log-density `ln p(x_i)` of `xNew` under `fit`.

     Raises: `StatsError.Error` on feature dimension mismatch or non-finite input. *)
  val scoreSamplesGmm : gmm_fit -> Tensor.f64 -> Tensor.f64

  (* `sampleGmm fit (n, rng)` draws `n` synthetic observations and component labels from `fit`.

     Raises: `StatsError.Error` on `n < 0` or `n` exceeding `#maxSamples StatsLimits.default`. *)
  val sampleGmm : gmm_fit -> int * Random.gen -> {samples : Tensor.f64, labels : int vector, rng : Random.gen}

  (* `gmmSummary fit` returns mixture weights `[k]`, means `[k, p]`, covariances `[k, p, p]`, log-likelihood, AIC, BIC, and convergence diagnostics. *)
  val gmmSummary : gmm_fit -> {
    k : int,
    nSamples : int,
    nFeatures : int,
    covType : cov_type,
    weights : Tensor.f64,
    means : Tensor.f64,
    covariances : Tensor.f64,
    logLik : real,
    aic : real,
    bic : real,
    iterations : int,
    converged : bool
  }

  (* `kmeans spec` delegates K-Means++ / Lloyd clustering to `StatsMultivar.kmeans`.

     Raises: `StatsError.Error` on invalid `k`, empty data, or limit violation. *)
  val kmeans : {
    limits : StatsLimits.t,
    data : Tensor.f64,
    k : int,
    maxIter : int,
    tol : real,
    nInit : int,
    rng : Random.gen
  } -> {centers : Tensor.f64, labels : int vector, inertia : real, iterations : int, rng : Random.gen}

  (* `hierarchicalCluster spec` delegates agglomerative clustering to `StatsMultivar.hierarchicalCluster`.

     Raises: `StatsError.Error` on invalid distance matrix or limit violation. *)
  val hierarchicalCluster : {
    limits : StatsLimits.t,
    distMatrix : Tensor.f64,
    linkage : StatsMultivar.linkage
  } -> {merges : (int * int) vector, heights : RealVector.vector, sizes : int vector}
end
