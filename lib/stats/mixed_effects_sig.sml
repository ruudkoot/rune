(* Linear and generalized linear mixed-effects models (`lmer` via sparse-Cholesky
   profiled REML/ML, `glmer` via PIRLS with Laplace and Adaptive Gauss-Hermite
   Quadrature) and Generalized Estimating Equations (`fitGee`).

   Area: Numerical computing and statistics *)
signature MIXED_EFFECTS =
sig
  (* Covariance structure for multi-dimensional random effects within a grouping factor. *)
  datatype cov_struct =
      CovUnstructured (* General symmetric positive-semidefinite covariance matrix. *)
    | CovDiag         (* Independent diagonal random-effect variances with zero covariances. *)
    | CovCompoundSym  (* Compound symmetry with common variance and constant off-diagonal correlation. *)
    | CovAr1          (* First-order autoregressive covariance `tau^2 * rho^|i - j|`. *)

  (* Random-effects term specification supporting intercepts, slopes, nested, and crossed grouping. *)
  datatype random_spec =
      RandomIntercept of {
        name : string,      (* Term label for summaries and extracted random effects. *)
        group : Tensor.i64  (* 1-D `[n]` grouping factor IDs. *)
      }
    | RandomSlope of {
        name : string,                    (* Term label for summaries and extracted random effects. *)
        group : Tensor.i64,               (* 1-D `[n]` grouping factor IDs. *)
        z : Tensor.f64,                   (* `[n, q]` random-effect design columns (e.g., `[1.0, x]`). *)
        covStruct : cov_struct,           (* Covariance structure across the `q` random columns. *)
        slopeNames : string vector option (* Optional length-`q` names for the random-effect columns. *)
      }
    | Nested of {
        name : string,                    (* Base term label for the nested hierarchy. *)
        groups : Tensor.i64 list,         (* Outer-to-inner `[n]` grouping tensors `[g1, g2, ...]`. *)
        z : Tensor.f64 option,            (* Optional `[n, q]` random-effect design (`NONE` => intercept only). *)
        covStruct : cov_struct,           (* Covariance structure at each nested level. *)
        slopeNames : string vector option (* Optional length-`q` names for the random-effect columns. *)
      }
    | Crossed of random_spec list (* Explicit grouping of crossed random-effect terms. *)

  (* Degrees-of-freedom approximation method for linear mixed-model fixed-effect tests. *)
  datatype df_method =
      DfAsymptotic    (* Asymptotic normal Wald z-test with `df = NONE`. *)
    | DfSatterthwaite (* Satterthwaite (1996) denominator df via variance-component Hessian. *)
    | DfKenwardRoger  (* Kenward-Roger (1997) bias-adjusted covariance and F-df. *)

  (* Working correlation structure for Generalized Estimating Equations (`fitGee`). *)
  datatype gee_corr =
      Indep    (* Independence working correlation `I`. *)
    | Exch     (* Exchangeable (equicorrelated) working correlation. *)
    | Ar1      (* First-order autoregressive working correlation `alpha^|t_i - t_j|`. *)
    | Unstruct (* Unstructured symmetric working correlation across cluster positions. *)

  (* Fixed-effect inference table row for linear and generalized mixed models. *)
  type fixed_effect_row = {
    name : string,
    estimate : real,
    se : real,
    df : real option,
    stat : real,
    pValue : real,
    ciLo : real,
    ciHi : real
  }

  (* Variance-component estimate row for a random term or residual variance. *)
  type var_comp_row = {
    termName : string,
    colNames : string vector,
    cov : Tensor.f64,
    corr : Tensor.f64,
    sd : Tensor.f64
  }

  (* Best linear unbiased predictions (BLUPs) and conditional posterior variances for one random term. *)
  type random_effect_block = {
    termName : string,
    groupLabels : Tensor.i64,
    colNames : string vector,
    estimates : Tensor.f64,
    condVar : Tensor.f64
  }

  (* Fitted linear mixed-effects model (`fitLmer`). *)
  type lmer_fit

  (* Fitted generalized linear mixed-effects model (`fitGlmer`). *)
  type glmer_fit

  (* Fitted generalized estimating equations model (`fitGee`). *)
  type gee_fit

  (* ---- Linear Mixed-Effects Models (`lmer`) ---- *)

  (* `fitLmer spec` fits a linear mixed-effects model by sparse-Cholesky profiled REML or ML.

     Raises: `StatsError.Error` on non-finite/empty inputs, shape mismatch, rank-deficient `x`, invalid config, or convergence failure.

     Example: `let val d = StatsDataset.makeMixedData {nGroups = 6, nPerGroup = 5, nFeatures = 2, randomSlope = false, tau0 = 1.0, tau1 = 0.0, sigma = 0.5, seed = 0w1} val f = fitLmer {reml = true, x = #x d, y = #y d, random = [RandomIntercept {name = "grp", group = #group d}], weights = NONE, offset = NONE, featureNames = NONE, maxIter = 200, tol = 1.0e~8, alpha = 0.05} in #converged (summaryLmer f) end` *)
  val fitLmer : {
    reml : bool,
    x : Tensor.f64,
    y : Tensor.f64,
    random : random_spec list,
    weights : Tensor.f64 option,
    offset : Tensor.f64 option,
    featureNames : string vector option,
    maxIter : int,
    tol : real,
    alpha : real
  } -> lmer_fit

  (* `fixedEffects method fit` returns fixed-effect estimates, SEs, df, statistics, p-values, and CIs.

     Raises: `StatsError.Error` if degrees-of-freedom covariance computation fails numerically. *)
  val fixedEffects : df_method -> lmer_fit -> fixed_effect_row vector

  (* `randomEffects fit` returns conditional modes (BLUPs) and posterior variances for each random term. *)
  val randomEffects : lmer_fit -> random_effect_block vector

  (* `varianceComponents fit` returns estimated covariance, correlation, and SD matrices for each term and residual. *)
  val varianceComponents : lmer_fit -> var_comp_row vector

  (* `icc fit` computes adjusted (conditional) and unadjusted (marginal) intraclass correlation coefficients. *)
  val icc : lmer_fit -> {adjusted : real, unadjusted : real}

  (* `remlGradientNorm fit` returns the infinity norm of the profiled REML/ML gradient at the fitted `theta`. *)
  val remlGradientNorm : lmer_fit -> real

  (* `lrtLmer (fit1, fit2)` compares two nested linear mixed-effects models by chi-square likelihood ratio test.

     Raises: `StatsError.Error` if sample sizes differ or parameter counts are equal. *)
  val lrtLmer : lmer_fit * lmer_fit -> {stat : real, df : int, pValue : real}

  (* `bootstrapLrtLmer cfg pair` runs a parametric bootstrap LRT simulating under `nullFit` and refitting both models.

     Raises: `StatsError.Error` if `nBoot <= 0`, `nBoot` exceeds limits, or models differ in sample size. *)
  val bootstrapLrtLmer : {nBoot : int, seed : Word64.word} -> {
    nullFit : lmer_fit,
    altFit : lmer_fit
  } -> {observedStat : real, pValue : real, bootStats : Tensor.f64}

  (* `predictLmer fit spec` predicts marginal (`fixedOnly`) and conditional (`mean`) responses with fixed-effect SEs.

     Raises: `StatsError.Error` on shape mismatch, non-finite inputs, or unseen group levels when `allowNewLevels = false`. *)
  val predictLmer : lmer_fit -> {
    xNew : Tensor.f64,
    randomNew : random_spec list option,
    allowNewLevels : bool,
    offsetNew : Tensor.f64 option
  } -> {mean : Tensor.f64, fixedOnly : Tensor.f64, seFixed : Tensor.f64}

  (* `summaryLmer fit` returns sample counts, residual SD, log-likelihood/REML criterion, AIC/BIC, and convergence info. *)
  val summaryLmer : lmer_fit -> {
    n : int,
    p : int,
    q : int,
    nGroups : int vector,
    reml : bool,
    sigma : real,
    logLik : real,
    deviance : real,
    aic : real,
    bic : real,
    remlGradientNorm : real,
    iterations : int,
    converged : bool
  }

  (* `lmerParams fit` returns the 1-D `[p]` vector of fixed-effect parameter estimates. *)
  val lmerParams : lmer_fit -> Tensor.f64

  (* `lmerCovParams method fit` returns the `[p, p]` fixed-effect covariance matrix under `method`.

     Raises: `StatsError.Error` if Kenward-Roger covariance adjustment fails numerically. *)
  val lmerCovParams : df_method -> lmer_fit -> Tensor.f64

  (* `lmerFitted fit` returns the 1-D `[n]` vector of conditional fitted values `X * beta + Z * b + offset`. *)
  val lmerFitted : lmer_fit -> Tensor.f64

  (* `lmerResiduals fit` returns the 1-D `[n]` vector of conditional response residuals `y - fitted`. *)
  val lmerResiduals : lmer_fit -> Tensor.f64

  (* ---- Generalized Linear Mixed-Effects Models (`glmer`) ---- *)

  (* `fitGlmer spec` fits a generalized linear mixed model via inner PIRLS and outer Laplace or AGHQ.

     Raises: `StatsError.Error` on invalid family/link/`nAgq`, non-finite inputs, shape mismatch, or convergence failure.

     Example: `let val x = Tensor.fromList TensorDtype.f64 ([6, 2], [1.0, 0.0, 1.0, 1.0, 1.0, 0.0, 1.0, 1.0, 1.0, 0.0, 1.0, 1.0]) val y = Tensor.fromList TensorDtype.f64 ([6], [0.0, 1.0, 0.0, 1.0, 1.0, 1.0]) val g = Tensor.fromList TensorDtype.i64 ([6], [0, 0, 1, 1, 2, 2]) val f = fitGlmer {family = Glm.FamBinomial, link = Glm.LinkCanonical, nAgq = 1, x = x, y = y, trials = NONE, weights = NONE, offset = NONE, random = [RandomIntercept {name = "g", group = g}], featureNames = NONE, maxIter = 100, tol = 1.0e~6, alpha = 0.05} in #n (glmerSummary f) = 6 end` *)
  val fitGlmer : {
    family : Glm.family,
    link : Glm.link,
    nAgq : int,
    x : Tensor.f64,
    y : Tensor.f64,
    trials : Tensor.f64 option,
    weights : Tensor.f64 option,
    offset : Tensor.f64 option,
    random : random_spec list,
    featureNames : string vector option,
    maxIter : int,
    tol : real,
    alpha : real
  } -> glmer_fit

  (* `glmerFixedEffects fit` returns asymptotic fixed-effect estimates, SEs, z-statistics, p-values, and CIs. *)
  val glmerFixedEffects : glmer_fit -> fixed_effect_row vector

  (* `glmerRandomEffects fit` returns conditional modes (BLUPs) and posterior variances for each random term. *)
  val glmerRandomEffects : glmer_fit -> random_effect_block vector

  (* `glmerVarianceComponents fit` returns random-effect covariance, correlation, and SD matrices. *)
  val glmerVarianceComponents : glmer_fit -> var_comp_row vector

  (* `glmerSummary fit` returns sample counts, quadrature order `nAgq`, dispersion, log-likelihood, AIC/BIC, and status. *)
  val glmerSummary : glmer_fit -> {
    n : int,
    p : int,
    q : int,
    nGroups : int vector,
    nAgq : int,
    dispersion : real,
    logLik : real,
    deviance : real,
    aic : real,
    bic : real,
    iterations : int,
    converged : bool
  }

  (* `predictGlmer fit spec` predicts marginal (`fixedOnly`) and conditional (`value`) responses or link predictors.

     Raises: `StatsError.Error` on invalid `kind`, shape mismatch, non-finite inputs, or unseen groups. *)
  val predictGlmer : glmer_fit -> {
    xNew : Tensor.f64,
    randomNew : random_spec list option,
    allowNewLevels : bool,
    offsetNew : Tensor.f64 option,
    kind : string
  } -> {value : Tensor.f64, fixedOnly : Tensor.f64, seFixed : Tensor.f64}

  (* ---- Generalized Estimating Equations (`gee`) ---- *)

  (* `fitGee spec` fits marginal GEE regression with working correlation `corrStruct` and Liang-Zeger sandwich SEs.

     Raises: `StatsError.Error` on invalid config, non-finite/empty inputs, shape mismatch, or convergence failure.

     Example: `let val x = Tensor.fromList TensorDtype.f64 ([6, 2], [1.0, 0.0, 1.0, 1.0, 1.0, 0.0, 1.0, 1.0, 1.0, 0.0, 1.0, 1.0]) val y = Tensor.fromList TensorDtype.f64 ([6], [1.0, 2.0, 1.5, 2.5, 1.2, 2.2]) val g = Tensor.fromList TensorDtype.i64 ([6], [0, 0, 1, 1, 2, 2]) val f = fitGee {family = Glm.FamGaussian, link = Glm.LinkCanonical, corrStruct = Exch, x = x, y = y, group = g, time = NONE, trials = NONE, weights = NONE, offset = NONE, featureNames = NONE, maxIter = 50, tol = 1.0e~8, alpha = 0.05} in #converged (geeSummary f) end` *)
  val fitGee : {
    family : Glm.family,
    link : Glm.link,
    corrStruct : gee_corr,
    x : Tensor.f64,
    y : Tensor.f64,
    group : Tensor.i64,
    time : Tensor.i64 option,
    trials : Tensor.f64 option,
    weights : Tensor.f64 option,
    offset : Tensor.f64 option,
    featureNames : string vector option,
    maxIter : int,
    tol : real,
    alpha : real
  } -> gee_fit

  (* `geeCoefTable fit` returns parameter estimates, Liang-Zeger sandwich SEs, z-statistics, p-values, and CIs. *)
  val geeCoefTable : gee_fit -> Regression.coef_row vector

  (* `geeNaiveCov fit` returns the `[p, p]` model-based (naive) parameter covariance matrix. *)
  val geeNaiveCov : gee_fit -> Tensor.f64

  (* `geeRobustCov fit` returns the `[p, p]` Liang-Zeger cluster-robust sandwich covariance matrix. *)
  val geeRobustCov : gee_fit -> Tensor.f64

  (* `geeWorkingCorr fit` returns the estimated `[mMax, mMax]` working correlation matrix. *)
  val geeWorkingCorr : gee_fit -> Tensor.f64

  (* `qic fit` returns Pan's (2001) QIC, QICu, independence quasi-likelihood, and trace penalty term. *)
  val qic : gee_fit -> {qic : real, qicu : real, quasiLik : real, traceTerm : real}

  (* `geeSummary fit` returns cluster counts, scale parameter, estimated correlation parameter, QIC/QICu, and status. *)
  val geeSummary : gee_fit -> {
    n : int,
    nClusters : int,
    minClusterSize : int,
    maxClusterSize : int,
    p : int,
    scale : real,
    alphaCorr : real option,
    qic : real,
    qicu : real,
    iterations : int,
    converged : bool
  }

  (* `predictGee fit spec` computes marginal `"response"` or `"link"` predictions and Liang-Zeger sandwich SEs.

     Raises: `StatsError.Error` on invalid `kind`, shape mismatch, or non-finite inputs. *)
  val predictGee : gee_fit -> {
    xNew : Tensor.f64,
    offsetNew : Tensor.f64 option,
    kind : string
  } -> {value : Tensor.f64, se : Tensor.f64}
end
