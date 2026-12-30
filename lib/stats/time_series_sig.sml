(* Time series diagnostics, seasonal decomposition, ARIMA/SARIMAX/autoArima/ETS
   forecasting, VAR/SVAR/IRF/FEVD/Johansen/VECM multivariate analysis, and
   ARCH-LM, GARCH/EGARCH/GJR-GARCH/APARCH, and DCC-GARCH volatility models.

   Area: Numerical computing and statistics *)
signature TIME_SERIES =
sig
  (* Deterministic trend specification for unit-root tests and VAR/VECM models. *)
  datatype trend_spec =
      TrendNone       (* No intercept or linear time trend. *)
    | TrendConst      (* Intercept (constant drift) only. *)
    | TrendConstTrend (* Intercept and linear time trend. *)

  (* Classical seasonal decomposition mode. *)
  datatype decomp_kind =
      Additive       (* `y = trend + seasonal + resid`. *)
    | Multiplicative (* `y = trend * seasonal * resid` for positive series. *)

  (* Non-seasonal ARIMA order `(p, d, q)`. *)
  type arima_order = {p : int, d : int, q : int}

  (* Seasonal ARIMA order `(P, D, Q)_s`. *)
  type seasonal_order = {P : int, D : int, Q : int, s : int}

  (* Fitted `ARIMA` or `SARIMAX` model estimated by CSS initialization and exact Kalman MLE. *)
  type arima_fit

  (* Error component specification for exponential smoothing (`ETS`) state-space models. *)
  datatype ets_error =
      EtsAdd (* Additive observation errors. *)
    | EtsMul (* Multiplicative observation errors requiring strictly positive data. *)

  (* Trend component specification for exponential smoothing (`ETS`) state-space models. *)
  datatype ets_trend =
      EtsTrendNone      (* No trend component. *)
    | EtsTrendAdd       (* Additive linear trend component. *)
    | EtsTrendAddDamped (* Damped additive linear trend component. *)

  (* Seasonal component specification for exponential smoothing (`ETS`) state-space models. *)
  datatype ets_seasonal =
      EtsSeasNone (* No seasonal component. *)
    | EtsSeasAdd  (* Additive seasonal component. *)
    | EtsSeasMul  (* Multiplicative seasonal component requiring strictly positive data. *)

  (* Fitted exponential smoothing (`ETS`) state-space model. *)
  type ets_fit

  (* Fitted vector autoregression (`VAR` or `VARX`) model. *)
  type var_fit

  (* Structural VAR identification scheme. *)
  datatype svar_kind =
      ShortRun (* Contemporaneous structural restrictions `A u_t = B e_t`. *)
    | LongRun  (* Blanchard-Quah long-run cumulative impact restrictions. *)

  (* Fitted structural vector autoregression (`SVAR`) model. *)
  type svar_fit

  (* Fitted vector error-correction model (`VECM`). *)
  type vecm_fit

  (* Conditional heteroskedasticity model family. *)
  datatype garch_model =
      Garch    (* Standard symmetric GARCH(p, q). *)
    | Egarch   (* Nelson exponential EGARCH(p, q) in log-variance. *)
    | GjrGarch (* Glosten-Jagannathan-Runkle asymmetric GJR-GARCH(p, q). *)
    | Aparch   (* Ding-Granger-Engle asymmetric power APARCH(p, q). *)

  (* Conditional innovation distribution for univariate and multivariate GARCH models. *)
  datatype garch_dist =
      InnovNormal   (* Standard Gaussian innovations. *)
    | InnovStudentT (* Standardized Student's t innovations (`df > 2`). *)
    | InnovSkewT    (* Hansen standardized skewed Student's t innovations (`df > 2`, `lambda in (-1, 1)`). *)
    | InnovGed      (* Standardized Generalized Error Distribution innovations (`nu > 0`). *)

  (* Fitted univariate GARCH-family volatility model with classical and QML covariances. *)
  type garch_fit

  (* Fitted Engle dynamic conditional correlation (`DCC-GARCH`) multivariate volatility model. *)
  type dcc_garch_fit

  (* ---- Diagnostics, Unit-Root Tests & Decomposition ---- *)

  (* `acf opts y` computes sample autocorrelations at lags `0 .. maxLag` with Bartlett standard errors and confidence bands.

     Raises: `StatsError.Error` if `y` is non-finite, constant, or too short, or if `opts` is invalid.

     Example: `Tensor.shape (#acf (acf {maxLag = 5, alpha = 0.05} (Tensor.fromRealVector ([20], RealVector.tabulate (20, fn i => Real.fromInt i))))) = [6]` *)
  val acf : {maxLag : int, alpha : real} -> Tensor.f64 -> {
    acf : Tensor.f64,
    se : Tensor.f64,
    ciLo : Tensor.f64,
    ciHi : Tensor.f64
  }

  (* `pacf opts y` computes sample partial autocorrelations at lags `1 .. maxLag` using `"yw"` (Durbin-Levinson) or `"ols"`.

     Raises: `StatsError.Error` if `y` is non-finite, constant, or too short, or if `opts` is invalid.

     Example: `Tensor.shape (#pacf (pacf {maxLag = 4, alpha = 0.05, method = "yw"} (Tensor.fromRealVector ([20], RealVector.tabulate (20, fn i => Math.sin (Real.fromInt i)))))) = [4]` *)
  val pacf : {maxLag : int, alpha : real, method : string} -> Tensor.f64 -> {
    pacf : Tensor.f64,
    se : Tensor.f64,
    ciLo : Tensor.f64,
    ciHi : Tensor.f64
  }

  (* `ccf opts (x, y)` computes sample cross-correlations `Corr(x[t+k], y[t])` for lags `-maxLag .. +maxLag`.

     Raises: `StatsError.Error` if `x` and `y` differ in length, are non-finite or constant, or if `opts` is invalid.

     Example: `Tensor.shape (#ccf (ccf {maxLag = 3, alpha = 0.05} (Tensor.arange {start = 0.0, stop = 20.0, step = 1.0}, Tensor.arange {start = 1.0, stop = 21.0, step = 1.0}))) = [7]` *)
  val ccf : {maxLag : int, alpha : real} -> Tensor.f64 * Tensor.f64 -> {
    lags : Tensor.i64,
    ccf : Tensor.f64,
    ciLo : Tensor.f64,
    ciHi : Tensor.f64
  }

  (* `ljungBox opts y` computes Ljung-Box portmanteau Q-statistics and chi-square p-values at the specified `lags`.

     Raises: `StatsError.Error` if `y` is non-finite or too short, or if `lags` or `fitDf` is invalid. *)
  val ljungBox : {lags : int list, fitDf : int} -> Tensor.f64 -> {
    lags : Tensor.i64,
    stats : Tensor.f64,
    pValues : Tensor.f64
  }

  (* `adfTest opts y` runs the Augmented Dickey-Fuller unit-root test with MacKinnon critical values and p-value.

     Raises: `StatsError.Error` if `y` is non-finite, too short, or `maxLag` is invalid. *)
  val adfTest : {maxLag : int option, trend : trend_spec} -> Tensor.f64 -> {
    stat : real,
    pValue : real,
    usedLag : int,
    nObs : int,
    crit1 : real,
    crit5 : real,
    crit10 : real
  }

  (* `kpssTest opts y` runs the KPSS stationarity test using a Bartlett Newey-West long-run variance estimator.

     Raises: `StatsError.Error` if `y` is non-finite or too short, or if `trend = TrendNone` or `lags` is invalid. *)
  val kpssTest : {trend : trend_spec, lags : int option} -> Tensor.f64 -> {
    stat : real,
    pValue : real,
    usedLag : int,
    crit1 : real,
    crit5 : real,
    crit10 : real
  }

  (* `phillipsPerron opts y` runs the Phillips-Perron Z_tau unit-root test with Newey-West variance correction.

     Raises: `StatsError.Error` if `y` is non-finite, too short, or `lags` is invalid. *)
  val phillipsPerron : {trend : trend_spec, lags : int option} -> Tensor.f64 -> {
    stat : real,
    pValue : real,
    usedLag : int,
    crit1 : real,
    crit5 : real,
    crit10 : real
  }

  (* `zivotAndrews opts y` runs the Zivot-Andrews unit-root test allowing an endogenous structural break.

     Raises: `StatsError.Error` if `y` is non-finite or too short, or if `trim` or `maxLag` is invalid. *)
  val zivotAndrews : {trend : trend_spec, trim : real, maxLag : int option} -> Tensor.f64 -> {
    stat : real,
    breakIdx : int,
    usedLag : int,
    pValue : real,
    crit1 : real,
    crit5 : real,
    crit10 : real
  }

  (* `grangerCausality opts data` tests whether `x` Granger-causes `y` at lags `1 .. maxLag` via F and LR tests.

     Raises: `StatsError.Error` if `x` and `y` differ in length, are non-finite or too short, or if `maxLag < 1`. *)
  val grangerCausality : {maxLag : int} -> {x : Tensor.f64, y : Tensor.f64} -> {
    lags : Tensor.i64,
    fStats : Tensor.f64,
    pValues : Tensor.f64,
    lrStats : Tensor.f64,
    lrPValues : Tensor.f64
  }

  (* `decompose opts y` performs classical additive or multiplicative moving-average seasonal decomposition.

     Raises: `StatsError.Error` if `y` is non-finite, shorter than `2 * period`, non-positive for `Multiplicative`, or `period < 2`. *)
  val decompose : {period : int, kind : decomp_kind} -> Tensor.f64 -> {
    observed : Tensor.f64,
    trend : Tensor.f64,
    seasonal : Tensor.f64,
    resid : Tensor.f64
  }

  (* `stl opts y` performs Cleveland (1990) seasonal-trend LOESS decomposition with low-pass filtering and robustness weights.

     Raises: `StatsError.Error` if `y` is non-finite or too short, or if window/degree/iteration options are invalid. *)
  val stl : {
    period : int,
    sWindow : int option,
    tWindow : int option,
    lWindow : int option,
    sDegree : int,
    tDegree : int,
    lDegree : int,
    inner : int,
    outer : int,
    robust : bool
  } -> Tensor.f64 -> {
    observed : Tensor.f64,
    trend : Tensor.f64,
    seasonal : Tensor.f64,
    resid : Tensor.f64,
    weights : Tensor.f64
  }

  (* `hpFilter opts y` extracts the Hodrick-Prescott trend and cyclical components in O(n) via pentadiagonal solve.

     Raises: `StatsError.Error` if `y` is non-finite, shorter than `3`, or if `lambda <= 0.0`.

     Example: `Tensor.shape (#trend (hpFilter {lambda = 1600.0} (Tensor.arange {start = 1.0, stop = 21.0, step = 1.0}))) = [20]` *)
  val hpFilter : {lambda : real} -> Tensor.f64 -> {
    trend : Tensor.f64,
    cycle : Tensor.f64
  }

  (* `periodogram opts y` computes the one-sided FFT periodogram power spectral density via `Spectral.periodogram` (`lib/fft`).

     Raises: `StatsError.Error` if `y` is empty, non-finite, or uses an unsupported window name. *)
  val periodogram : {detrend : bool, window : string option} -> Tensor.f64 -> {
    freqs : Tensor.f64,
    power : Tensor.f64
  }

  (* `welchPsd opts y` computes Welch's averaged modified periodogram power spectral density via `Spectral.welch` (`lib/fft`).

     Raises: `StatsError.Error` if `y` is non-finite or shorter than `nPerSeg`, or if segment/window options are invalid. *)
  val welchPsd : {nPerSeg : int, nOverlap : int option, window : string} -> Tensor.f64 -> {
    freqs : Tensor.f64,
    power : Tensor.f64
  }

  (* ---- Univariate Forecasting (`ARIMA`, `SARIMAX`, `autoArima`, `ETS`) ---- *)

  (* `fitArima opts y` fits an `ARIMA(p, d, q)` model via CSS initialization and exact Kalman MLE.

     Raises: `StatsError.Error` if `y` is non-finite or too short, `order` is invalid, or estimation fails. *)
  val fitArima : {order : arima_order, trend : bool} -> Tensor.f64 -> arima_fit

  (* `fitSarimax opts y` fits a seasonal `SARIMAX(p, d, q)(P, D, Q)_s` model with optional exogenous regressors.

     Uses Jones/Monahan unconstrained PACF parameterization and `StateSpace.kalmanFilter` exact likelihood.

     Raises: `StatsError.Error` if `y` or `exog` is non-finite, shapes mismatch, orders are invalid, or estimation fails. *)
  val fitSarimax : {
    order : arima_order,
    seasonal : seasonal_order,
    exog : Tensor.f64 option,
    trend : bool,
    enforceStationarity : bool,
    enforceInvertibility : bool
  } -> Tensor.f64 -> arima_fit

  (* `autoArima opts y` selects a SARIMAX model via Hyndman-Khandakar KPSS/OCSB differencing and stepwise search.

     Raises: `StatsError.Error` if `y` or `exog` is non-finite, shapes mismatch, or bounds/`ic` are invalid. *)
  val autoArima : {
    maxP : int,
    maxD : int,
    maxQ : int,
    maxSP : int,
    maxSD : int,
    maxSQ : int,
    period : int,
    exog : Tensor.f64 option,
    seasonal : bool,
    stepwise : bool,
    ic : string
  } -> Tensor.f64 -> arima_fit

  (* `forecastArima opts fit` computes `horizon`-step ahead forecasts, standard errors, and `1 - alpha` intervals.

     Raises: `StatsError.Error` if `horizon < 1`, `alpha` is outside `(0, 1)`, or `exogFuture` is missing or mismatched. *)
  val forecastArima : {horizon : int, alpha : real, exogFuture : Tensor.f64 option} -> arima_fit -> {
    mean : Tensor.f64,
    se : Tensor.f64,
    ciLo : Tensor.f64,
    ciHi : Tensor.f64
  }

  (* `arimaSummary fit` returns order, sample count, innovation variance, log-likelihood, and information criteria. *)
  val arimaSummary : arima_fit -> {
    order : arima_order,
    seasonal : seasonal_order,
    n : int,
    nEff : int,
    sigma2 : real,
    logLik : real,
    aic : real,
    aicc : real,
    bic : real,
    converged : bool
  }

  (* `arimaCoefTable fit` returns estimated parameter rows with Hessian standard errors, z-statistics, and p-values. *)
  val arimaCoefTable : arima_fit -> Regression.coef_row vector

  (* `arimaParams fit` returns the fitted AR, MA, seasonal AR, seasonal MA, trend, and exogenous coefficients. *)
  val arimaParams : arima_fit -> {
    ar : Tensor.f64,
    ma : Tensor.f64,
    sar : Tensor.f64,
    sma : Tensor.f64,
    trend : real option,
    exog : Tensor.f64 option
  }

  (* `arimaResiduals fit` returns the 1-D vector of Kalman innovation residuals. *)
  val arimaResiduals : arima_fit -> Tensor.f64

  (* `arimaFitted fit` returns the 1-D vector of one-step-ahead in-sample fitted values. *)
  val arimaFitted : arima_fit -> Tensor.f64

  (* `fitEts opts y` fits an exponential smoothing (`ETS`) state-space model with optional automatic AICc selection.

     Raises: `StatsError.Error` if `y` is non-finite or too short, non-positive for multiplicative modes, or options are invalid. *)
  val fitEts : {
    error : ets_error option,
    trend : ets_trend option,
    seasonal : ets_seasonal option,
    period : int,
    damped : bool option
  } -> Tensor.f64 -> ets_fit

  (* `forecastEts opts fit` computes `horizon`-step ahead ETS forecasts, standard errors, and `1 - alpha` intervals.

     Raises: `StatsError.Error` if `horizon < 1` or `alpha` is outside `(0, 1)`. *)
  val forecastEts : {horizon : int, alpha : real} -> ets_fit -> {
    mean : Tensor.f64,
    se : Tensor.f64,
    ciLo : Tensor.f64,
    ciHi : Tensor.f64
  }

  (* `etsSummary fit` returns the selected ETS specification, smoothing parameters, and fit statistics. *)
  val etsSummary : ets_fit -> {
    error : ets_error,
    trend : ets_trend,
    seasonal : ets_seasonal,
    period : int,
    alpha : real,
    beta : real option,
    gamma : real option,
    phi : real option,
    sigma2 : real,
    logLik : real,
    aic : real,
    aicc : real,
    bic : real,
    converged : bool
  }

  (* `etsFitted fit` returns the 1-D vector of in-sample one-step-ahead ETS fitted values. *)
  val etsFitted : ets_fit -> Tensor.f64

  (* `etsResiduals fit` returns the 1-D vector of in-sample ETS residuals (`y - mu`). *)
  val etsResiduals : ets_fit -> Tensor.f64

  (* ---- Multivariate Time Series (`VAR`, `SVAR`, `IRF`, `FEVD`, `Johansen`, `VECM`) ---- *)

  (* `fitVar opts y` fits a `VAR(p)` or `VARX(p)` model on `[n, k]` matrix `y` with optional IC lag selection.

     Raises: `StatsError.Error` if `y` or `exog` is non-finite, shapes mismatch, sample size is insufficient, or `opts` is invalid. *)
  val fitVar : {
    lags : int option,
    maxLag : int,
    ic : string,
    trend : trend_spec,
    exog : Tensor.f64 option
  } -> Tensor.f64 -> var_fit

  (* `varSummary fit` returns lag order, variable count, effective sample size, information criteria, and stability flag. *)
  val varSummary : var_fit -> {
    lags : int,
    k : int,
    nObs : int,
    logLik : real,
    aic : real,
    bic : real,
    hqic : real,
    fpe : real,
    isStable : bool
  }

  (* `varCoefs fit` returns the `[lags, k, k]` lag coefficient tensor `A_1 .. A_p` and `[k, k]` residual covariance. *)
  val varCoefs : var_fit -> {
    coefs : Tensor.f64,
    intercept : Tensor.f64 option,
    cov : Tensor.f64
  }

  (* `varResiduals fit` returns the `[nObs, k]` matrix of VAR residuals. *)
  val varResiduals : var_fit -> Tensor.f64

  (* `forecastVar opts fit` computes `horizon`-step ahead VAR forecasts and `1 - alpha` forecast intervals.

     Raises: `StatsError.Error` if `horizon < 1`, `alpha` is outside `(0, 1)`, or `exogFuture` is invalid. *)
  val forecastVar : {horizon : int, alpha : real, exogFuture : Tensor.f64 option} -> var_fit -> {
    mean : Tensor.f64,
    se : Tensor.f64,
    ciLo : Tensor.f64,
    ciHi : Tensor.f64
  }

  (* `fitSvar opts fit` identifies a structural VAR (`ShortRun` or Blanchard-Quah `LongRun`) from reduced-form `fit`.

     Mask tensors use `0.0` for zero restrictions and non-zero for free/diagonal elements.

     Raises: `StatsError.Error` if masks have wrong shape or non-finite entries, or if structural identification fails. *)
  val fitSvar : {
    kind : svar_kind,
    aMask : Tensor.f64 option,
    bMask : Tensor.f64 option
  } -> var_fit -> svar_fit

  (* `svarMats fit` returns the identified `[k, k]` structural matrices `A`, `B`, and `A^{-1} B`. *)
  val svarMats : svar_fit -> {
    aMat : Tensor.f64,
    bMat : Tensor.f64,
    impact : Tensor.f64,
    logLik : real
  }

  (* `irf opts fit` computes reduced-form or Cholesky-orthogonalized impulse responses `[horizon + 1, k, k]` with bootstrap CIs.

     Raises: `StatsError.Error` if `horizon < 0`, `bootstrapReps < 0`, or `alpha` is outside `(0, 1)`. *)
  val irf : {
    horizon : int,
    orthogonalized : bool,
    cumulative : bool,
    bootstrapReps : int,
    alpha : real,
    seed : Word64.word
  } -> var_fit -> {
    irf : Tensor.f64,
    ciLo : Tensor.f64,
    ciHi : Tensor.f64
  }

  (* `svarIrf opts fit` computes structural impulse responses `[horizon + 1, k, k]` with bootstrap confidence bands.

     Raises: `StatsError.Error` if `horizon < 0`, `bootstrapReps < 0`, or `alpha` is outside `(0, 1)`. *)
  val svarIrf : {
    horizon : int,
    cumulative : bool,
    bootstrapReps : int,
    alpha : real,
    seed : Word64.word
  } -> svar_fit -> {
    irf : Tensor.f64,
    ciLo : Tensor.f64,
    ciHi : Tensor.f64
  }

  (* `fevd opts fit` computes the `[horizon, k, k]` forecast error variance decomposition of `fit`.

     Raises: `StatsError.Error` if `horizon < 1` or `horizon` exceeds `maxOrder`. *)
  val fevd : {horizon : int} -> var_fit -> Tensor.f64

  (* `johansenTest opts y` performs Johansen's trace and max-eigenvalue cointegration tests via `Lapack.eighGen`.

     `detOrder` selects deterministic terms: `~1` (none), `0` (restricted const), `1` (unrestricted const), `2` (restricted trend), `3` (unrestricted trend).

     Raises: `StatsError.Error` if `y` is non-finite or too short, or if `lags < 1` or `detOrder` is invalid. *)
  val johansenTest : {lags : int, detOrder : int} -> Tensor.f64 -> {
    eigenvalues : Tensor.f64,
    eigenvectors : Tensor.f64,
    traceStats : Tensor.f64,
    maxEigStats : Tensor.f64,
    traceCrit90 : Tensor.f64,
    traceCrit95 : Tensor.f64,
    traceCrit99 : Tensor.f64,
    maxEigCrit90 : Tensor.f64,
    maxEigCrit95 : Tensor.f64,
    maxEigCrit99 : Tensor.f64,
    tracePValues : Tensor.f64,
    maxEigPValues : Tensor.f64,
    rank95 : int
  }

  (* `fitVecm opts y` fits a rank-`rank` vector error-correction model on `[n, k]` matrix `y` via Johansen ML.

     Raises: `StatsError.Error` if `y` is non-finite or too short, or if `lags`, `rank`, or `detOrder` is invalid. *)
  val fitVecm : {lags : int, rank : int, detOrder : int} -> Tensor.f64 -> vecm_fit

  (* `vecmSummary fit` returns cointegration rank, lag order, adjustment `alpha`, cointegrating `beta`, short-run `gamma`, and `cov`. *)
  val vecmSummary : vecm_fit -> {
    rank : int,
    lags : int,
    k : int,
    nObs : int,
    alpha : Tensor.f64,
    beta : Tensor.f64,
    gamma : Tensor.f64,
    cov : Tensor.f64,
    logLik : real,
    aic : real,
    bic : real
  }

  (* `forecastVecm opts fit` computes `horizon`-step ahead VECM forecasts and `1 - alpha` intervals.

     Raises: `StatsError.Error` if `horizon < 1` or `alpha` is outside `(0, 1)`. *)
  val forecastVecm : {horizon : int, alpha : real} -> vecm_fit -> {
    mean : Tensor.f64,
    se : Tensor.f64,
    ciLo : Tensor.f64,
    ciHi : Tensor.f64
  }

  (* ---- Volatility Econometrics (`ARCH-LM`, `GARCH`, `EGARCH`, `GJR`, `APARCH`, `DCC`) ---- *)

  (* `archLmTest opts resid` performs Engle's ARCH-LM test for conditional heteroskedasticity up to `lags`.

     Raises: `StatsError.Error` if `resid` is non-finite or too short, or if `lags < 1` or exceeds limits. *)
  val archLmTest : {lags : int} -> Tensor.f64 -> {
    stat : real,
    df : int,
    pValue : real
  }

  (* `fitGarch opts y` fits a univariate `GARCH`/`EGARCH`/`GJR-GARCH`/`APARCH` model by MLE with QML sandwich SEs.

     Raises: `StatsError.Error` if `y` is non-finite or too short, `(p, q, meanOrder)` is invalid, or estimation fails. *)
  val fitGarch : {
    model : garch_model,
    dist : garch_dist,
    p : int,
    q : int,
    meanOrder : int,
    includeMean : bool
  } -> Tensor.f64 -> garch_fit

  (* `garchSummary fit` returns model specification, log-likelihood, information criteria, and convergence status. *)
  val garchSummary : garch_fit -> {
    model : garch_model,
    dist : garch_dist,
    p : int,
    q : int,
    n : int,
    logLik : real,
    aic : real,
    bic : real,
    persistence : real,
    converged : bool
  }

  (* `garchCoefTable fit` returns parameter estimates with Hessian-based standard errors, z-statistics, and p-values. *)
  val garchCoefTable : garch_fit -> Regression.coef_row vector

  (* `garchQmlCoefTable fit` returns parameter estimates with Bollerslev-Wooldridge QML sandwich standard errors. *)
  val garchQmlCoefTable : garch_fit -> Regression.coef_row vector

  (* `garchVolatility fit` returns the 1-D vector of estimated conditional standard deviations `sigma_t`. *)
  val garchVolatility : garch_fit -> Tensor.f64

  (* `garchResiduals fit` returns the 1-D vector of mean-equation innovations `eps_t`. *)
  val garchResiduals : garch_fit -> Tensor.f64

  (* `garchStdResiduals fit` returns the 1-D vector of standardized innovations `eps_t / sigma_t`. *)
  val garchStdResiduals : garch_fit -> Tensor.f64

  (* `forecastGarch opts fit` computes `horizon`-step ahead conditional mean, variance, and volatility forecasts.

     Raises: `StatsError.Error` if `horizon < 1` or exceeds limits. *)
  val forecastGarch : {horizon : int} -> garch_fit -> {
    mean : Tensor.f64,
    variance : Tensor.f64,
    volatility : Tensor.f64
  }

  (* `fitDccGarch opts y` fits a two-step Engle DCC-GARCH multivariate volatility model on `[n, k]` returns `y`.

     Raises: `StatsError.Error` if `y` is non-finite or too short, `k < 2`, or DCC estimation fails. *)
  val fitDccGarch : {
    univariateModel : garch_model,
    dist : garch_dist,
    p : int,
    q : int,
    dccA : int,
    dccB : int
  } -> Tensor.f64 -> dcc_garch_fit

  (* `dccSummary fit` returns DCC parameters, persistence, log-likelihood, information criteria, and convergence flag. *)
  val dccSummary : dcc_garch_fit -> {
    k : int,
    n : int,
    dccAlpha : Tensor.f64,
    dccBeta : Tensor.f64,
    logLik : real,
    aic : real,
    bic : real,
    converged : bool
  }

  (* `dccCorrelations fit` returns the `[n, k, k]` dynamic conditional correlation matrices `R_t`. *)
  val dccCorrelations : dcc_garch_fit -> Tensor.f64

  (* `dccCovariances fit` returns the `[n, k, k]` dynamic conditional covariance matrices `H_t`. *)
  val dccCovariances : dcc_garch_fit -> Tensor.f64

  (* `forecastDccGarch opts fit` forecasts `horizon`-step ahead `[horizon, k, k]` conditional correlation and covariance matrices.

     Raises: `StatsError.Error` if `horizon < 1` or exceeds limits. *)
  val forecastDccGarch : {horizon : int} -> dcc_garch_fit -> {
    correlations : Tensor.f64,
    covariances : Tensor.f64
  }

  (* ---- VARMA, Transfer Functions / Pre-Whitening, BEKK/CCC-GARCH & Inhomogeneous EMA (`G13`) ---- *)

  (* Fitted multivariate `VARMA(p, q)` model estimated via Hannan-Rissanen initialization and exact state-space Gaussian MLE. *)
  type varma_fit = {
    p : int,
    q : int,
    k : int,
    nObs : int,
    mean : Tensor.f64,
    ar : Tensor.f64,
    ma : Tensor.f64,
    cov : Tensor.f64,
    residuals : Tensor.f64,
    lastY : Tensor.f64,
    lastEps : Tensor.f64,
    logLik : real,
    aic : real,
    bic : real,
    converged : bool
  }

  (* Fitted Box-Jenkins rational transfer-function / ARMAX model (`g13b*`). *)
  type transfer_fit = {
    delay : int,
    intercept : real,
    omega : RealVector.vector,
    delta : RealVector.vector,
    ar : RealVector.vector,
    ma : RealVector.vector,
    sigma2 : real,
    fitted : Tensor.f64,
    residuals : Tensor.f64,
    logLik : real,
    aic : real,
    bic : real,
    converged : bool
  }

  (* Fitted Bollerslev Constant Conditional Correlation (`CCC-GARCH`) multivariate volatility model. *)
  type ccc_garch_fit = {
    k : int,
    n : int,
    corr : Tensor.f64,
    volatilities : Tensor.f64,
    covariances : Tensor.f64,
    logLik : real,
    aic : real,
    bic : real
  }

  (* Fitted Engle-Kroner `BEKK(1, 1)` multivariate GARCH model (`H_t = C C^T + A e e^T A^T + B H B^T`). *)
  type bekk_garch_fit = {
    k : int,
    n : int,
    diagonal : bool,
    cMat : Tensor.f64,
    aMat : Tensor.f64,
    bMat : Tensor.f64,
    covariances : Tensor.f64,
    logLik : real,
    aic : real,
    bic : real,
    converged : bool
  }

  (* Interpolation mode for Muller inhomogeneous time-series iterated EMA operators (`g13me`/`g13mf`). *)
  datatype inhomo_interp =
      InterpPrevious (* Piece-wise constant previous observation interpolation. *)
    | InterpLinear   (* Linear interpolation between consecutive irregular timestamps. *)
    | InterpNext     (* Piece-wise constant next observation interpolation. *)

  (* `fitVarma opts y` fits a multivariate `VARMA(p, q)` model on `[n, k]` series `y` via exact state-space Kalman log-likelihood and L-BFGS.

     Raises: `StatsError.Error` on shape mismatch, non-finite inputs, invalid orders, or limit violation.

     Equivalents: NAG `g13dd`, `g13dc`, `g13dj`. *)
  val fitVarma : {
    limits : StatsLimits.t,
    p : int,
    q : int,
    maxIter : int
  } -> Tensor.f64 -> varma_fit

  (* `forecastVarma opts fit` computes `horizon`-step ahead VARMA point forecasts `[horizon, k]` and forecast MSE covariances `[horizon, k, k]`.

     Raises: `StatsError.Error` if `horizon < 1` or exceeds limits. *)
  val forecastVarma : {horizon : int} -> varma_fit -> {
    mean : Tensor.f64,
    cov : Tensor.f64
  }

  (* `prewhiten opts (x, y)` fits an `AR(arOrder)` filter to input `x`, applies it to both `x` and `y`, and returns whitened series and cross-correlations.

     Raises: `StatsError.Error` on length mismatch, insufficient data, or invalid `arOrder`/`maxLag`.

     Equivalents: NAG `g13ba`, `g13bb`; Box & Jenkins (1976). *)
  val prewhiten : {arOrder : int, maxLag : int, alpha : real} -> Tensor.f64 * Tensor.f64 -> {
    arFilter : RealVector.vector,
    alphaX : Tensor.f64,
    betaY : Tensor.f64,
    lags : Tensor.i64,
    ccf : Tensor.f64
  }

  (* `fitTransferFunction opts {x, y}` fits a Box-Jenkins transfer-function / ARMAX model `y_t = c + (omega(B) / delta(B)) x_{t-delay} + (theta(B) / phi(B)) a_t`.

     Raises: `StatsError.Error` on length mismatch, invalid orders/delay, non-finite inputs, or limit violation.

     Equivalents: NAG `g13be`, `g13bj`. *)
  val fitTransferFunction : {
    limits : StatsLimits.t,
    delay : int,
    bOrder : int,
    rOrder : int,
    arOrder : int,
    maOrder : int,
    maxIter : int
  } -> {x : Tensor.f64, y : Tensor.f64} -> transfer_fit

  (* `fitCccGarch opts y` fits a Bollerslev Constant Conditional Correlation (`CCC-GARCH`) model on `[n, k]` returns `y`.

     Raises: `StatsError.Error` on `k < 2`, insufficient observations, non-finite inputs, or invalid `(p, q)`.

     Equivalents: NAG `g13f*`; Bollerslev (1990). *)
  val fitCccGarch : {p : int, q : int} -> Tensor.f64 -> ccc_garch_fit

  (* `fitBekkGarch opts y` fits a PSD-guaranteed Engle-Kroner `BEKK(1, 1)` multivariate GARCH model (`diagonal = true` or full) on `[n, k]` returns `y`.

     Raises: `StatsError.Error` on `k < 2`, insufficient observations, non-finite inputs, or limit violation.

     Equivalents: NAG `g13f*`; Engle & Kroner (1995). *)
  val fitBekkGarch : {
    limits : StatsLimits.t,
    diagonal : bool,
    maxIter : int
  } -> Tensor.f64 -> bekk_garch_fit

  (* `inhomogeneousEma opts {times, values}` computes Muller's iterated EMA and realized volatility on irregularly spaced timestamps.

     Raises: `StatsError.Error` on non-increasing timestamps, length mismatch, `tau <= 0`, `order < 1`, or non-finite inputs.

     Equivalents: NAG `g13me`, `g13mf`; Zumbach & Muller (2001). *)
  val inhomogeneousEma : {
    tau : real,
    order : int,
    interp : inhomo_interp
  } -> {
    times : RealVector.vector,
    values : RealVector.vector
  } -> {
    ema : RealVector.vector,
    emaStages : Tensor.f64,
    volatility : RealVector.vector
  }
end
