(* Instrumental-variables estimation (2SLS, LIML, Fuller, 2-step/iterated/CUE
   GMM, weak-IV & overidentification diagnostics), SUR/3SLS systems, and panel
   models (multi-way FE, Swamy-Arora/Nerlove RE, FD, Between, Arellano-Bond).

   Area: Numerical computing and statistics *)
signature ECONOMETRICS =
sig
  (* GMM estimator variant for linear instrumental-variables models. *)
  datatype gmm_mode =
      GmmTwoStep                                   (* Two-step optimal GMM using first-step 2SLS residuals. *)
    | GmmIterated of {maxIter : int, tol : real}   (* Iterated GMM updating weighting matrix until convergence. *)
    | GmmCue                                       (* Hansen-Heaton-Yaron continuous-updating GMM estimator. *)

  (* Variance-component estimator for random-effects panel models (`fitPanelRe`). *)
  datatype re_method =
      ReSwamyArora (* Swamy-Arora (1971) / Baltagi-Chang unbalanced variance components. *)
    | ReNerlove    (* Nerlove (1971) variance components from within-entity fixed effects. *)

  (* Single equation specification (`y`, `x`, and optional feature names) for SUR and 3SLS systems. *)
  type equation_spec = {
    y : Tensor.f64,
    x : Tensor.f64,
    featureNames : string vector option
  }

  (* Fitted instrumental-variables model (`2SLS`, `LIML`, `Fuller`, or `GMM`). *)
  type iv_fit

  (* Fitted multi-equation system (`SUR` or `3SLS`). *)
  type system_fit

  (* Fitted static panel model (`FE`, `RE`, `FD`, or `Between`). *)
  type panel_fit

  (* Fitted Arellano-Bond dynamic panel GMM model. *)
  type ab_fit

  (* ---- Instrumental Variables & GMM ---- *)

  (* `fitIv2sls spec` fits two-stage least squares regression of `y` on `[xExog, xEndog]` using `[xExog, zExcl]` as instruments.

     Raises: `StatsError.Error` on empty/non-finite inputs, shape mismatch, failed order condition, or invalid options.

     Example: `let val y = Tensor.fromRealVector ([4], RealVector.fromList [1.0, 2.0, 3.0, 4.0]) val xe = Tensor.fromRealVector ([4, 1], RealVector.fromList [1.0, 1.0, 1.0, 1.0]) val xd = Tensor.fromRealVector ([4, 1], RealVector.fromList [0.0, 1.0, 2.0, 3.0]) val z = Tensor.fromRealVector ([4, 1], RealVector.fromList [0.0, 1.0, 2.0, 3.0]) val fit = fitIv2sls {y = y, xExog = SOME xe, xEndog = xd, zExcl = z, weights = NONE, featureNames = NONE, covType = Regression.CovClassical, alpha = 0.05} in Real.abs (Tensor.get (params fit, [1]) - 1.0) < 1.0e~10 end` *)
  val fitIv2sls : {
    y : Tensor.f64,
    xExog : Tensor.f64 option,
    xEndog : Tensor.f64,
    zExcl : Tensor.f64,
    weights : Tensor.f64 option,
    featureNames : string vector option,
    covType : Regression.cov_type,
    alpha : real
  } -> iv_fit

  (* `fitLiml spec` fits Limited Information Maximum Likelihood via generalized symmetric eigendecomposition (`Lapack.eighGen`).

     Raises: `StatsError.Error` on empty/non-finite inputs, shape mismatch, failed order condition, or singular system. *)
  val fitLiml : {
    y : Tensor.f64,
    xExog : Tensor.f64 option,
    xEndog : Tensor.f64,
    zExcl : Tensor.f64,
    weights : Tensor.f64 option,
    featureNames : string vector option,
    covType : Regression.cov_type,
    alpha : real
  } -> iv_fit

  (* `fitFuller spec` fits Fuller's modified LIML with `k = kLiml - fullerAlpha / (n - L)`.

     Raises: `StatsError.Error` on negative `fullerAlpha`, insufficient residual degrees of freedom, or invalid inputs. *)
  val fitFuller : {
    y : Tensor.f64,
    xExog : Tensor.f64 option,
    xEndog : Tensor.f64,
    zExcl : Tensor.f64,
    fullerAlpha : real,
    weights : Tensor.f64 option,
    featureNames : string vector option,
    covType : Regression.cov_type,
    alpha : real
  } -> iv_fit

  (* `fitGmm spec` fits two-step, iterated, or continuous-updating (CUE) linear IV-GMM using `covType` moment covariance.

     Raises: `StatsError.Error` on invalid configuration, non-finite/empty inputs, failed order condition, or convergence failure. *)
  val fitGmm : {
    mode : gmm_mode,
    y : Tensor.f64,
    xExog : Tensor.f64 option,
    xEndog : Tensor.f64,
    zExcl : Tensor.f64,
    weights : Tensor.f64 option,
    featureNames : string vector option,
    covType : Regression.cov_type,
    alpha : real
  } -> iv_fit

  (* `withIvCovType cov fit` recomputes the parameter covariance and inference table of `fit` using `cov`.

     Raises: `StatsError.Error` if `cov` has mismatched cluster/time dimensions or invalid HAC parameters. *)
  val withIvCovType : Regression.cov_type -> iv_fit -> iv_fit

  (* `weakIvDiagnostics fit` computes per-endogenous first-stage F-statistics, Cragg-Donald F, and Kleibergen-Paap rk Wald F.

     Raises: `StatsError.Error` if residual degrees of freedom are insufficient or first-stage covariances are singular. *)
  val weakIvDiagnostics : iv_fit -> {
    firstStageF : RealVector.vector,
    firstStagePValues : RealVector.vector,
    craggDonaldF : real,
    kleibergenPaapF : real
  }

  (* `hansenJ fit` computes the Sargan / Hansen J overidentification test statistic and chi-square p-value.

     Raises: `StatsError.Error` if moment covariance inversion fails. *)
  val hansenJ : iv_fit -> {stat : real, df : int, pValue : real}

  (* `hausmanTest fit` runs the Durbin-Wu-Hausman regression-based endogeneity test on `xEndog`.

     Raises: `StatsError.Error` if residual degrees of freedom are insufficient or covariance is singular. *)
  val hausmanTest : iv_fit -> {stat : real, df : int, pValue : real}

  (* `coefTable fit` returns coefficient estimates, standard errors, test statistics, p-values, and CIs for `fit`. *)
  val coefTable : iv_fit -> Regression.coef_row vector

  (* `params fit` returns the `[p]` parameter estimate tensor (`[xExog, xEndog]` order). *)
  val params : iv_fit -> Tensor.f64

  (* `covParams fit` returns the `[p, p]` parameter covariance matrix of `fit`. *)
  val covParams : iv_fit -> Tensor.f64

  (* `fittedValues fit` returns the `[n]` vector of fitted values `X * beta`. *)
  val fittedValues : iv_fit -> Tensor.f64

  (* `residuals fit` returns the `[n]` vector of structural residuals `y - X * beta`. *)
  val residuals : iv_fit -> Tensor.f64

  (* `summary fit` returns sample size, rank, instrument count, `kClass`, R-squared, F-test, and sigma for `fit`. *)
  val summary : iv_fit -> {
    method : string,
    n : int,
    rank : int,
    nInstruments : int,
    dfResid : int,
    kClass : real option,
    rSquared : real,
    adjRSquared : real,
    fStat : real,
    fPValue : real,
    sigma : real
  }

  (* `predict fit xNew` computes predicted values and standard errors at design matrix `xNew` (`[m, p]`).

     Raises: `StatsError.Error` if `xNew` has wrong shape or contains non-finite values. *)
  val predict : iv_fit -> Tensor.f64 -> {mean : Tensor.f64, se : Tensor.f64}

  (* ---- Systems of Equations (SUR & 3SLS) ---- *)

  (* `fitSur spec` fits Zellner's Seemingly Unrelated Regressions (or iterated SUR when `iterated = true`).

     Raises: `StatsError.Error` on empty/mismatched equations, non-finite inputs, singular residual covariance, or failed convergence. *)
  val fitSur : {
    equations : equation_spec list,
    iterated : bool,
    maxIter : int,
    tol : real,
    alpha : real
  } -> system_fit

  (* `fitThreeSls spec` fits Three-Stage Least Squares across `equations` using common `instruments`.

     Raises: `StatsError.Error` on empty/mismatched equations, failed order condition, singular covariances, or failed convergence. *)
  val fitThreeSls : {
    equations : equation_spec list,
    instruments : Tensor.f64,
    iterated : bool,
    maxIter : int,
    tol : real,
    alpha : real
  } -> system_fit

  (* `systemCoefTable fit` returns coefficient inference rows stacked across all equations in `fit`. *)
  val systemCoefTable : system_fit -> Regression.coef_row vector

  (* `systemEquationCoefTable eqIdx fit` returns coefficient inference rows for 0-based equation `eqIdx`.

     Raises: `StatsError.Error` if `eqIdx` is out of range. *)
  val systemEquationCoefTable : int -> system_fit -> Regression.coef_row vector

  (* `systemParams fit` returns the stacked `[sum p_m]` parameter estimate tensor. *)
  val systemParams : system_fit -> Tensor.f64

  (* `systemCovParams fit` returns the stacked `[sum p_m, sum p_m]` system covariance matrix. *)
  val systemCovParams : system_fit -> Tensor.f64

  (* `systemResidualCov fit` returns the `[M, M]` cross-equation disturbance covariance matrix. *)
  val systemResidualCov : system_fit -> Tensor.f64

  (* `systemFittedValues fit` returns a vector of `[n]` fitted vectors, one per equation. *)
  val systemFittedValues : system_fit -> Tensor.f64 vector

  (* `systemResiduals fit` returns a vector of `[n]` residual vectors, one per equation. *)
  val systemResiduals : system_fit -> Tensor.f64 vector

  (* `systemSummary fit` returns equation count, sample size, system McElroy R-squared, Breusch-Pagan test, and iteration status. *)
  val systemSummary : system_fit -> {
    method : string,
    n : int,
    nEquations : int,
    dfResid : int,
    systemRSquared : real,
    bpStat : real,
    bpDf : int,
    bpPValue : real,
    iterations : int,
    converged : bool
  }

  (* `systemPredict eqIdx fit xNew` computes predicted values and standard errors for equation `eqIdx` at `xNew`.

     Raises: `StatsError.Error` if `eqIdx` is out of bounds or `xNew` has wrong shape or non-finite values. *)
  val systemPredict : int -> system_fit -> Tensor.f64 -> {mean : Tensor.f64, se : Tensor.f64}

  (* ---- Static & Dynamic Panel Econometrics ---- *)

  (* `fitPanelFe spec` fits 1-way or multi-way high-dimensional fixed effects via Correia symmetric Kaczmarz projections.

     Absorbed fixed-effect degrees of freedom are computed via connected-component graph counting across `feIds`.

     Raises: `StatsError.Error` on empty/non-finite inputs, shape mismatch, invalid weights/FE factors, or convergence failure. *)
  val fitPanelFe : {
    y : Tensor.f64,
    x : Tensor.f64,
    feIds : Tensor.i64 vector,
    weights : Tensor.f64 option,
    featureNames : string vector option,
    covType : Regression.cov_type,
    alpha : real,
    maxIter : int,
    tol : real
  } -> panel_fit

  (* `fitPanelRe spec` fits a one-way random-effects panel model using Swamy-Arora or Nerlove variance components.

     Raises: `StatsError.Error` on empty/non-finite inputs, shape mismatch, single-group panel, or invalid `covType`. *)
  val fitPanelRe : {
    y : Tensor.f64,
    x : Tensor.f64,
    entityIds : Tensor.i64,
    method : re_method,
    featureNames : string vector option,
    covType : Regression.cov_type,
    alpha : real
  } -> panel_fit

  (* `fitPanelFd spec` fits a first-difference panel regression sorted by `(entityIds, timeIds)`.

     Raises: `StatsError.Error` on empty/non-finite inputs, duplicate `(entity, time)` observations, or insufficient differences. *)
  val fitPanelFd : {
    y : Tensor.f64,
    x : Tensor.f64,
    entityIds : Tensor.i64,
    timeIds : Tensor.i64,
    featureNames : string vector option,
    covType : Regression.cov_type,
    alpha : real
  } -> panel_fit

  (* `fitPanelBetween spec` fits the between-entity OLS regression on entity-level group means.

     Raises: `StatsError.Error` on empty/non-finite inputs, shape mismatch, or insufficient entities. *)
  val fitPanelBetween : {
    y : Tensor.f64,
    x : Tensor.f64,
    entityIds : Tensor.i64,
    featureNames : string vector option,
    covType : Regression.cov_type,
    alpha : real
  } -> panel_fit

  (* `withPanelCovType cov fit` recomputes parameter covariance and inference rows of `fit` using `cov`.

     Raises: `StatsError.Error` if `cov` has mismatched cluster/time dimensions or invalid HAC parameters. *)
  val withPanelCovType : Regression.cov_type -> panel_fit -> panel_fit

  (* `panelCoefTable fit` returns coefficient estimates, SEs, test statistics, p-values, and CIs for `fit`. *)
  val panelCoefTable : panel_fit -> Regression.coef_row vector

  (* `panelParams fit` returns the `[p]` slope parameter estimate tensor (`0.0` for absorbed/aliased columns). *)
  val panelParams : panel_fit -> Tensor.f64

  (* `panelCovParams fit` returns the `[p, p]` parameter covariance matrix of `fit`. *)
  val panelCovParams : panel_fit -> Tensor.f64

  (* `panelFittedValues fit` returns the vector of fitted values (`X * beta` plus FE shifts when present). *)
  val panelFittedValues : panel_fit -> Tensor.f64

  (* `panelResiduals fit` returns the idiosyncratic or transformed residuals of `fit`. *)
  val panelResiduals : panel_fit -> Tensor.f64

  (* `panelFixedEffects fit` returns estimated fixed-effect vectors (one per FE dimension) for `fitPanelFe`, else empty. *)
  val panelFixedEffects : panel_fit -> Tensor.f64 vector

  (* `panelSummary fit` returns observations, rank, absorbed df, within/overall R-squared, and variance components. *)
  val panelSummary : panel_fit -> {
    method : string,
    n : int,
    nEntities : int,
    rank : int,
    dfAbsorbed : int,
    dfResid : int,
    rSquared : real,
    rSquaredWithin : real,
    fStat : real,
    fPValue : real,
    sigma : real,
    sigmaU : real option,
    sigmaA : real option,
    rho : real option
  }

  (* `panelPredict fit xNew` computes linear index predictions `xNew * beta` and standard errors.

     Raises: `StatsError.Error` if `xNew` has wrong shape or contains non-finite values. *)
  val panelPredict : panel_fit -> Tensor.f64 -> {mean : Tensor.f64, se : Tensor.f64}

  (* `mundlakTest spec` runs Mundlak's correlated random-effects Wald test on entity means of time-varying covariates.

     Raises: `StatsError.Error` if no time-varying regressors exist, inputs are invalid, or covariance is singular. *)
  val mundlakTest : {
    y : Tensor.f64,
    x : Tensor.f64,
    entityIds : Tensor.i64,
    covType : Regression.cov_type
  } -> {stat : real, df : int, pValue : real}

  (* `hausmanFeRe (feFit, reFit)` computes the Hausman specification test comparing fixed-effects and random-effects slopes.

     Raises: `StatsError.Error` if fits have mismatched dimensions or no common non-aliased time-varying coefficients. *)
  val hausmanFeRe : panel_fit * panel_fit -> {stat : real, df : int, pValue : real}

  (* `fitArellanoBond spec` fits 1-step or 2-step Windmeijer-corrected Arellano-Bond dynamic panel GMM.

     Raises: `StatsError.Error` on invalid `arLags`/`maxInstrLags`, duplicate panel keys, insufficient lags, or singular matrices. *)
  val fitArellanoBond : {
    y : Tensor.f64,
    xExog : Tensor.f64 option,
    entityIds : Tensor.i64,
    timeIds : Tensor.i64,
    arLags : int,
    maxInstrLags : int option,
    collapse : bool,
    twoStep : bool,
    alpha : real
  } -> ab_fit

  (* `abCoefTable fit` returns dynamic lag and exogenous coefficient rows with Windmeijer-corrected SEs when `twoStep = true`. *)
  val abCoefTable : ab_fit -> Regression.coef_row vector

  (* `abParams fit` returns the `[p]` dynamic panel parameter vector (`y_L1 .. y_Lp` followed by `xExog`). *)
  val abParams : ab_fit -> Tensor.f64

  (* `abCovParams fit` returns the `[p, p]` dynamic panel parameter covariance matrix. *)
  val abCovParams : ab_fit -> Tensor.f64

  (* `abSummary fit` returns differenced sample size, entity count, instrument count, and step mode. *)
  val abSummary : ab_fit -> {
    nObs : int,
    nEntities : int,
    nInstruments : int,
    arLags : int,
    twoStep : bool,
    sigma : real
  }

  (* `abDiagnostics fit` returns the Sargan/Hansen overidentification test and Arellano-Bond AR(1) and AR(2) tests. *)
  val abDiagnostics : ab_fit -> {
    hansen : {stat : real, df : int, pValue : real},
    ar1 : {zStat : real, pValue : real},
    ar2 : {zStat : real, pValue : real}
  }
end
