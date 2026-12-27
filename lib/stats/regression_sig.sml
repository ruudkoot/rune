(* Inferential linear regression (`OLS`/`WLS`/`GLS`), classical and sandwich
   covariances (`HC0`--`HC4`, Newey-West HAC, 1-/2-way Cluster, Driscoll-Kraay),
   regression diagnostics and specification tests, robust M/MM estimators, and
   Portnoy-Koenker Frisch-Newton quantile regression.

   Area: Numerical computing and statistics *)
signature REGRESSION =
sig
  (* Covariance matrix estimator for linear regression inference. *)
  datatype cov_type =
      CovClassical                                                 (* Classical homoskedastic OLS/GLS covariance `sigma^2 (X^T X)^{-1}`. *)
    | CovHC0                                                       (* White (1980) heteroskedasticity-consistent sandwich covariance. *)
    | CovHC1                                                       (* Degrees-of-freedom-adjusted `n / (n - rank)` HC1 sandwich covariance. *)
    | CovHC2                                                       (* Leverage-weighted `(1 - h_i)^{-1}` HC2 sandwich covariance. *)
    | CovHC3                                                       (* Jackknife-approximating `(1 - h_i)^{-2}` HC3 sandwich covariance. *)
    | CovHC4                                                       (* Cribari-Neto (2004) high-leverage HC4 sandwich covariance. *)
    | CovHAC of {maxLag : int option, kernel : string}             (* Newey-West HAC covariance (`"bartlett"`, `"parzen"`, or `"qs"`). *)
    | CovCluster1 of Tensor.i64                                    (* One-way cluster-robust sandwich covariance over group IDs. *)
    | CovCluster2 of Tensor.i64 * Tensor.i64                       (* Cameron-Gelbach-Miller two-way cluster-robust covariance. *)
    | CovDriscollKraay of {timeIdx : Tensor.i64, maxLag : int option} (* Driscoll-Kraay (1998) spatial and temporal HAC covariance. *)

  (* Loss/influence weight function family for robust M-estimation. *)
  datatype robust_norm =
      NormHuber of real                 (* Huber M-estimator with tuning constant `k > 0` (typically `1.345`). *)
    | NormTukey of real                 (* Tukey bisquare redescending estimator with cutoff `c > 0` (typically `4.685`). *)
    | NormAndrews of real               (* Andrews sine estimator with tuning constant `a > 0` (typically `1.339`). *)
    | NormHampel of real * real * real  (* Hampel three-part redescending estimator with `0 < a <= b < c`. *)

  (* Single coefficient inference row with test statistic and confidence interval. *)
  type coef_row = {
    name : string,
    estimate : real,
    se : real,
    stat : real,
    pValue : real,
    ciLo : real,
    ciHi : real,
    aliased : bool
  }

  (* Fitted OLS, WLS, or GLS linear regression model. *)
  type ols_fit

  (* Fitted robust M or MM regression model. *)
  type robust_fit

  (* Fitted linear quantile regression model. *)
  type quantile_fit

  (* ---- OLS, WLS & GLS Estimation ---- *)

  (* `fitOls spec` fits OLS (or WLS when `weights` is `SOME`) via rank-revealing column-pivoted QR.

     Raises: `StatsError.Error` on empty/non-finite inputs, shape mismatch, invalid weights/`alpha`, or invalid `covType`. *)
  val fitOls : {
    x : Tensor.f64,
    y : Tensor.f64,
    weights : Tensor.f64 option,
    featureNames : string vector option,
    covType : cov_type,
    alpha : real
  } -> ols_fit

  (* `fitGls spec` fits generalized least squares `(X^T Sigma^{-1} X)^{-1} X^T Sigma^{-1} y` via Cholesky whitening.

     Raises: `StatsError.Error` on empty/non-finite inputs, shape mismatch, invalid `alpha`, or non-SPD `sigma`. *)
  val fitGls : {
    x : Tensor.f64,
    y : Tensor.f64,
    sigma : Tensor.f64,
    featureNames : string vector option,
    alpha : real
  } -> ols_fit

  (* `withCovType cov fit` recomputes the parameter covariance and inference table of `fit` using `cov`.

     Raises: `StatsError.Error` if `cov` has mismatched cluster/time dimensions or invalid HAC parameters. *)
  val withCovType : cov_type -> ols_fit -> ols_fit

  (* `coefTable fit` returns per-feature estimates, standard errors, t-statistics, p-values, and CIs. *)
  val coefTable : ols_fit -> coef_row vector

  (* `params fit` returns the 1-D `[p]` parameter estimate tensor (`0.0` for aliased columns). *)
  val params : ols_fit -> Tensor.f64

  (* `covParams fit` returns the `[p, p]` parameter covariance matrix under `fit`'s covariance estimator. *)
  val covParams : ols_fit -> Tensor.f64

  (* `fittedValues fit` returns the 1-D `[n]` vector of fitted values `X * beta`. *)
  val fittedValues : ols_fit -> Tensor.f64

  (* `residuals fit` returns the 1-D `[n]` vector of response residuals `y - X * beta`. *)
  val residuals : ols_fit -> Tensor.f64

  (* `summary fit` returns goodness-of-fit, degrees-of-freedom, F-test, and information criteria for `fit`. *)
  val summary : ols_fit -> {
    n : int,
    rank : int,
    dfModel : int,
    dfResid : int,
    rSquared : real,
    adjRSquared : real,
    fStat : real,
    fPValue : real,
    logLik : real,
    aic : real,
    aicc : real,
    bic : real,
    sigma : real
  }

  (* `predict fit spec` computes predictions, `1 - alpha` mean confidence intervals, and prediction intervals at `xNew`.

     Raises: `StatsError.Error` if `xNew` has wrong shape, non-finite values, or `alpha` is outside `(0, 1)`. *)
  val predict : ols_fit -> {xNew : Tensor.f64, alpha : real} -> {
    mean : Tensor.f64,
    seMean : Tensor.f64,
    ciLo : Tensor.f64,
    ciHi : Tensor.f64,
    piLo : Tensor.f64,
    piHi : Tensor.f64
  }

  (* ---- Regression Diagnostics & Specification Tests ---- *)

  (* `diagnostics fit` computes hat leverages, Cook's distances, DFFITS, externally studentized residuals, VIFs, and Durbin-Watson.

     Raises: `StatsError.Error` if residual degrees of freedom are insufficient for influence statistics. *)
  val diagnostics : ols_fit -> {
    leverage : Tensor.f64,
    cooksD : Tensor.f64,
    dffits : Tensor.f64,
    studentizedResid : Tensor.f64,
    vif : Tensor.f64,
    durbinWatson : real
  }

  (* `breuschPagan fit` performs the Koenker studentized Breusch-Pagan test for heteroskedasticity.

     Raises: `StatsError.Error` if sample size is insufficient for the auxiliary regression. *)
  val breuschPagan : ols_fit -> {stat : real, df : int, pValue : real}

  (* `whiteTest fit` performs White's general heteroskedasticity test with squared and cross-product terms.

     Raises: `StatsError.Error` if sample size is insufficient for the auxiliary regression. *)
  val whiteTest : ols_fit -> {stat : real, df : int, pValue : real}

  (* `ramseyReset spec fit` performs Ramsey's RESET F-test for functional-form misspecification up to `power >= 2`.

     Raises: `StatsError.Error` if `power < 2`, `power` exceeds limits, or residual degrees of freedom are insufficient. *)
  val ramseyReset : {power : int} -> ols_fit -> {fStat : real, df1 : int, df2 : int, pValue : real}

  (* `breuschGodfrey spec fit` performs the Breusch-Godfrey LM test for serial correlation up to `lags >= 1`.

     Raises: `StatsError.Error` if `lags < 1`, `lags` exceeds limits, or sample size is insufficient. *)
  val breuschGodfrey : {lags : int} -> ols_fit -> {stat : real, df : int, pValue : real}

  (* `waldLinear spec fit` tests the linear restriction `R * beta = q` via Wald chi-square using `fit`'s covariance.

     Raises: `StatsError.Error` on shape mismatch, non-finite inputs, restrictions on aliased terms, or singular covariance. *)
  val waldLinear : {rMat : Tensor.f64, qVec : Tensor.f64} -> ols_fit -> {stat : real, df : int, pValue : real}

  (* ---- Robust M/MM & Quantile Regression ---- *)

  (* `fitRobustM cfg data` fits a robust M-estimator by IRLS with `norm` and MAD scale updates.

     Raises: `StatsError.Error` on invalid `norm`/`maxIter`/`tol`, non-finite/empty inputs, or shape mismatch. *)
  val fitRobustM : {norm : robust_norm, maxIter : int, tol : real} -> {
    x : Tensor.f64,
    y : Tensor.f64,
    featureNames : string vector option
  } -> robust_fit

  (* `fitRobustMm cfg data` fits a high-breakdown Yohai MM-estimator initialized by Fast-S with deterministic `seed`.

     Raises: `StatsError.Error` on non-finite/empty inputs, shape mismatch, or insufficient data. *)
  val fitRobustMm : {seed : Word64.word} -> {
    x : Tensor.f64,
    y : Tensor.f64,
    featureNames : string vector option
  } -> robust_fit

  (* `robustCoefTable fit` returns coefficient inference rows for robust regression `fit`. *)
  val robustCoefTable : robust_fit -> coef_row vector

  (* `fitQuantile cfg data` fits linear quantile regression at `tau in (0, 1)` via Portnoy-Koenker Frisch-Newton IPM.

     Supports `"nid"` (Hendricks-Koenker sparsity), `"ker"` (Powell kernel), and `"boot"` (xy-pair bootstrap) standard errors.

     Raises: `StatsError.Error` on invalid `tau`/`seMethod`/`alpha`/`bootstrapReps`, non-finite/empty data, or convergence failure. *)
  val fitQuantile : {
    tau : real,
    seMethod : string,
    bootstrapReps : int,
    seed : Word64.word,
    alpha : real
  } -> {
    x : Tensor.f64,
    y : Tensor.f64,
    featureNames : string vector option
  } -> quantile_fit

  (* `quantileCoefTable fit` returns coefficient inference rows with `(1 - alpha)` CIs for quantile regression `fit`. *)
  val quantileCoefTable : quantile_fit -> coef_row vector

  (* `quantilePredict fit xNew` predicts conditional `tau`-quantiles at design matrix `xNew`.

     Raises: `StatsError.Error` on shape mismatch or non-finite values in `xNew`. *)
  val quantilePredict : quantile_fit -> Tensor.f64 -> Tensor.f64

  (* `quantileDualityGap fit` returns the primal-dual objective gap `|P(beta) - D(d)|` certifying IPM optimality. *)
  val quantileDualityGap : quantile_fit -> real
end
