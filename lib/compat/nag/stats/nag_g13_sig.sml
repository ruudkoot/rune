(* NAG Mark 31.1 Chapter `G13` compatibility facade: time series ACF/PACF,
   ARIMA/SARIMAX, transfer-function/ARMAX & pre-whitening, spectral estimation,
   VARMA, QR square-root / EKF / UKF / particle filters, GARCH / CCC / BEKK,
   inhomogeneous EMA, and PELT / Binary Segmentation changepoint detection.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `G13` (`g13ab`, `g13ac`, `g13af`, `g13aj`,
   `g13ba`, `g13be`, `g13ca`, `g13dd`, `g13dj`, `g13ea`, `g13eb`, `g13ec`,
   `g13ed`, `g13fa`, `g13fb`, `g13fc`, `g13me`, `g13na`, `g13nd`);
   `TimeSeries`, `StateSpace`, `Changepoint`. *)
signature NAG_G13 =
sig
  (* `g13ab opts y` computes sample autocorrelations and Bartlett bands (`TimeSeries.acf`).

     Equivalents: NAG `g13ab` (`nag_tsa_auto_corr`). *)
  val g13ab : {maxLag : int, alpha : real} -> Tensor.f64 -> {
    acf : Tensor.f64,
    se : Tensor.f64,
    ciLo : Tensor.f64,
    ciHi : Tensor.f64
  }

  (* `nag_tsa_auto_corr opts y` computes sample autocorrelations (`g13ab`). *)
  val nag_tsa_auto_corr : {maxLag : int, alpha : real} -> Tensor.f64 -> {
    acf : Tensor.f64,
    se : Tensor.f64,
    ciLo : Tensor.f64,
    ciHi : Tensor.f64
  }

  (* `g13ac opts y` computes sample partial autocorrelations (`TimeSeries.pacf`).

     Equivalents: NAG `g13ac` (`nag_tsa_auto_corr_part`). *)
  val g13ac : {maxLag : int, alpha : real, method : string} -> Tensor.f64 -> {
    pacf : Tensor.f64,
    se : Tensor.f64,
    ciLo : Tensor.f64,
    ciHi : Tensor.f64
  }

  (* `nag_tsa_auto_corr_part opts y` computes partial autocorrelations (`g13ac`). *)
  val nag_tsa_auto_corr_part : {maxLag : int, alpha : real, method : string} -> Tensor.f64 -> {
    pacf : Tensor.f64,
    se : Tensor.f64,
    ciLo : Tensor.f64,
    ciHi : Tensor.f64
  }

  (* `g13af opts y` fits an `ARIMA(p, d, q)` model (`TimeSeries.fitArima`).

     Equivalents: NAG `g13af` (`nag_tsa_uni_arima_fit`). *)
  val g13af : {order : TimeSeries.arima_order, trend : bool} -> Tensor.f64 -> TimeSeries.arima_fit

  (* `nag_tsa_uni_arima_fit opts y` fits a univariate ARIMA model (`g13af`). *)
  val nag_tsa_uni_arima_fit : {order : TimeSeries.arima_order, trend : bool} -> Tensor.f64 -> TimeSeries.arima_fit

  (* `g13aj opts fit` forecasts an ARIMA/SARIMAX fit (`TimeSeries.forecastArima`).

     Equivalents: NAG `g13aj` (`nag_tsa_uni_arima_forecast`). *)
  val g13aj : {horizon : int, alpha : real, exogFuture : Tensor.f64 option} -> TimeSeries.arima_fit -> {
    mean : Tensor.f64,
    se : Tensor.f64,
    ciLo : Tensor.f64,
    ciHi : Tensor.f64
  }

  (* `nag_tsa_uni_arima_forecast opts fit` forecasts a fitted ARIMA model (`g13aj`). *)
  val nag_tsa_uni_arima_forecast : {horizon : int, alpha : real, exogFuture : Tensor.f64 option} -> TimeSeries.arima_fit -> {
    mean : Tensor.f64,
    se : Tensor.f64,
    ciLo : Tensor.f64,
    ciHi : Tensor.f64
  }

  (* `g13ba opts pair` pre-whitens an input-output series pair (`TimeSeries.prewhiten`).

     Equivalents: NAG `g13ba` (`nag_tsa_prewhiten`). *)
  val g13ba : {arOrder : int, maxLag : int, alpha : real} -> Tensor.f64 * Tensor.f64 -> {
    arFilter : RealVector.vector,
    alphaX : Tensor.f64,
    betaY : Tensor.f64,
    lags : Tensor.i64,
    ccf : Tensor.f64
  }

  (* `nag_tsa_prewhiten opts pair` pre-whitens `(x, y)` and computes cross-correlations (`g13ba`). *)
  val nag_tsa_prewhiten : {arOrder : int, maxLag : int, alpha : real} -> Tensor.f64 * Tensor.f64 -> {
    arFilter : RealVector.vector,
    alphaX : Tensor.f64,
    betaY : Tensor.f64,
    lags : Tensor.i64,
    ccf : Tensor.f64
  }

  (* `g13be opts data` fits a Box-Jenkins transfer-function / ARMAX model (`TimeSeries.fitTransferFunction`).

     Equivalents: NAG `g13be` (`nag_tsa_transfer_fit`). *)
  val g13be : {
    limits : StatsLimits.t,
    delay : int,
    bOrder : int,
    rOrder : int,
    arOrder : int,
    maOrder : int,
    maxIter : int
  } -> {x : Tensor.f64, y : Tensor.f64} -> TimeSeries.transfer_fit

  (* `nag_tsa_transfer_fit opts data` fits a transfer-function / ARMAX model (`g13be`). *)
  val nag_tsa_transfer_fit : {
    limits : StatsLimits.t,
    delay : int,
    bOrder : int,
    rOrder : int,
    arOrder : int,
    maOrder : int,
    maxIter : int
  } -> {x : Tensor.f64, y : Tensor.f64} -> TimeSeries.transfer_fit

  (* `g13ca opts y` computes the FFT periodogram spectral density (`TimeSeries.periodogram`).

     Equivalents: NAG `g13ca` (`nag_tsa_spectrum_univar`). *)
  val g13ca : {detrend : bool, window : string option} -> Tensor.f64 -> {
    freqs : Tensor.f64,
    power : Tensor.f64
  }

  (* `nag_tsa_spectrum_univar opts y` computes the univariate periodogram (`g13ca`). *)
  val nag_tsa_spectrum_univar : {detrend : bool, window : string option} -> Tensor.f64 -> {
    freqs : Tensor.f64,
    power : Tensor.f64
  }

  (* `g13dd opts y` fits a multivariate `VARMA(p, q)` model (`TimeSeries.fitVarma`).

     Equivalents: NAG `g13dd` (`nag_tsa_multi_varma_fit`). *)
  val g13dd : {
    limits : StatsLimits.t,
    p : int,
    q : int,
    maxIter : int
  } -> Tensor.f64 -> TimeSeries.varma_fit

  (* `nag_tsa_multi_varma_fit opts y` fits a multivariate VARMA model (`g13dd`). *)
  val nag_tsa_multi_varma_fit : {
    limits : StatsLimits.t,
    p : int,
    q : int,
    maxIter : int
  } -> Tensor.f64 -> TimeSeries.varma_fit

  (* `g13dj opts fit` computes `horizon`-step ahead VARMA forecasts (`TimeSeries.forecastVarma`).

     Equivalents: NAG `g13dj` (`nag_tsa_multi_varma_forecast`). *)
  val g13dj : {horizon : int} -> TimeSeries.varma_fit -> {
    mean : Tensor.f64,
    cov : Tensor.f64
  }

  (* `nag_tsa_multi_varma_forecast opts fit` forecasts a fitted VARMA model (`g13dj`). *)
  val nag_tsa_multi_varma_forecast : {horizon : int} -> TimeSeries.varma_fit -> {
    mean : Tensor.f64,
    cov : Tensor.f64
  }

  (* `g13ea spec y` runs the QR Square-Root Kalman filter (`StateSpace.kalmanFilterSqrt`).

     Equivalents: NAG `g13ea` (`nag_tsa_kalman_sqrt`). *)
  val g13ea : StateSpace.ssm_spec -> Tensor.f64 -> StateSpace.sqrt_kalman_result

  (* `nag_tsa_kalman_sqrt spec y` runs the QR Square-Root Kalman filter (`g13ea`). *)
  val nag_tsa_kalman_sqrt : StateSpace.ssm_spec -> Tensor.f64 -> StateSpace.sqrt_kalman_result

  (* `g13eb spec y` runs the Extended Kalman Filter (`StateSpace.ekfFilter`).

     Equivalents: NAG `g13e*` (`nag_tsa_ekf`). *)
  val g13eb : {
    transFn : RealVector.vector * int -> RealVector.vector,
    obsFn : RealVector.vector * int -> RealVector.vector,
    transJac : (RealVector.vector * int -> Tensor.f64) option,
    obsJac : (RealVector.vector * int -> Tensor.f64) option,
    Q : Tensor.f64,
    H : Tensor.f64,
    a1 : Tensor.f64,
    P1 : Tensor.f64
  } -> Tensor.f64 -> StateSpace.nonlinear_filter_result

  (* `nag_tsa_ekf spec y` runs the Extended Kalman Filter (`g13eb`). *)
  val nag_tsa_ekf : {
    transFn : RealVector.vector * int -> RealVector.vector,
    obsFn : RealVector.vector * int -> RealVector.vector,
    transJac : (RealVector.vector * int -> Tensor.f64) option,
    obsJac : (RealVector.vector * int -> Tensor.f64) option,
    Q : Tensor.f64,
    H : Tensor.f64,
    a1 : Tensor.f64,
    P1 : Tensor.f64
  } -> Tensor.f64 -> StateSpace.nonlinear_filter_result

  (* `g13ec spec y` runs the Unscented Kalman Filter (`StateSpace.ukfFilter`).

     Equivalents: NAG `g13e*` (`nag_tsa_ukf`). *)
  val g13ec : {
    transFn : RealVector.vector * int -> RealVector.vector,
    obsFn : RealVector.vector * int -> RealVector.vector,
    Q : Tensor.f64,
    H : Tensor.f64,
    a1 : Tensor.f64,
    P1 : Tensor.f64,
    alpha : real,
    beta : real,
    kappa : real
  } -> Tensor.f64 -> StateSpace.nonlinear_filter_result

  (* `nag_tsa_ukf spec y` runs the Unscented Kalman Filter (`g13ec`). *)
  val nag_tsa_ukf : {
    transFn : RealVector.vector * int -> RealVector.vector,
    obsFn : RealVector.vector * int -> RealVector.vector,
    Q : Tensor.f64,
    H : Tensor.f64,
    a1 : Tensor.f64,
    P1 : Tensor.f64,
    alpha : real,
    beta : real,
    kappa : real
  } -> Tensor.f64 -> StateSpace.nonlinear_filter_result

  (* `g13ed spec y` runs the Bootstrap Particle Filter (`StateSpace.particleFilter`).

     Equivalents: NAG `g13e*` (`nag_tsa_particle_filter`). *)
  val g13ed : {
    limits : StatsLimits.t,
    stateDim : int,
    nParticles : int,
    essThreshold : real,
    initDraw : Random.gen -> RealVector.vector * Random.gen,
    stepState : RealVector.vector * int * Random.gen -> RealVector.vector * Random.gen,
    obsLogLik : RealVector.vector * RealVector.vector * int -> real,
    rng : Random.gen
  } -> Tensor.f64 -> StateSpace.particle_filter_result

  (* `nag_tsa_particle_filter spec y` runs the Bootstrap Particle Filter (`g13ed`). *)
  val nag_tsa_particle_filter : {
    limits : StatsLimits.t,
    stateDim : int,
    nParticles : int,
    essThreshold : real,
    initDraw : Random.gen -> RealVector.vector * Random.gen,
    stepState : RealVector.vector * int * Random.gen -> RealVector.vector * Random.gen,
    obsLogLik : RealVector.vector * RealVector.vector * int -> real,
    rng : Random.gen
  } -> Tensor.f64 -> StateSpace.particle_filter_result

  (* `g13fa opts y` fits a univariate GARCH-family model (`TimeSeries.fitGarch`).

     Equivalents: NAG `g13fa` (`nag_tsa_garch_fit`). *)
  val g13fa : {
    model : TimeSeries.garch_model,
    dist : TimeSeries.garch_dist,
    p : int,
    q : int,
    meanOrder : int,
    includeMean : bool
  } -> Tensor.f64 -> TimeSeries.garch_fit

  (* `nag_tsa_garch_fit opts y` fits a univariate GARCH model (`g13fa`). *)
  val nag_tsa_garch_fit : {
    model : TimeSeries.garch_model,
    dist : TimeSeries.garch_dist,
    p : int,
    q : int,
    meanOrder : int,
    includeMean : bool
  } -> Tensor.f64 -> TimeSeries.garch_fit

  (* `g13fb opts y` fits a multivariate CCC-GARCH model (`TimeSeries.fitCccGarch`).

     Equivalents: NAG `g13f*` (`nag_tsa_ccc_garch`). *)
  val g13fb : {p : int, q : int} -> Tensor.f64 -> TimeSeries.ccc_garch_fit

  (* `nag_tsa_ccc_garch opts y` fits a Bollerslev CCC-GARCH model (`g13fb`). *)
  val nag_tsa_ccc_garch : {p : int, q : int} -> Tensor.f64 -> TimeSeries.ccc_garch_fit

  (* `g13fc opts y` fits a multivariate BEKK(1, 1)-GARCH model (`TimeSeries.fitBekkGarch`).

     Equivalents: NAG `g13f*` (`nag_tsa_bekk_garch`). *)
  val g13fc : {
    limits : StatsLimits.t,
    diagonal : bool,
    maxIter : int
  } -> Tensor.f64 -> TimeSeries.bekk_garch_fit

  (* `nag_tsa_bekk_garch opts y` fits an Engle-Kroner BEKK-GARCH model (`g13fc`). *)
  val nag_tsa_bekk_garch : {
    limits : StatsLimits.t,
    diagonal : bool,
    maxIter : int
  } -> Tensor.f64 -> TimeSeries.bekk_garch_fit

  (* `g13me opts data` computes Muller's inhomogeneous iterated EMA and volatility (`TimeSeries.inhomogeneousEma`).

     Equivalents: NAG `g13me`, `g13mf` (`nag_tsa_inhomogeneous_ema`). *)
  val g13me : {
    tau : real,
    order : int,
    interp : TimeSeries.inhomo_interp
  } -> {
    times : RealVector.vector,
    values : RealVector.vector
  } -> {
    ema : RealVector.vector,
    emaStages : Tensor.f64,
    volatility : RealVector.vector
  }

  (* `nag_tsa_inhomogeneous_ema opts data` computes inhomogeneous iterated EMA (`g13me`). *)
  val nag_tsa_inhomogeneous_ema : {
    tau : real,
    order : int,
    interp : TimeSeries.inhomo_interp
  } -> {
    times : RealVector.vector,
    values : RealVector.vector
  } -> {
    ema : RealVector.vector,
    emaStages : Tensor.f64,
    volatility : RealVector.vector
  }

  (* `g13na spec y` detects exact changepoints via `O(n)` PELT (`Changepoint.pelt`).

     Equivalents: NAG `g13na` (`nag_tsa_cp_pelt`). *)
  val g13na : {
    limits : StatsLimits.t,
    cost : Changepoint.cost_model,
    penalty : Changepoint.penalty,
    minSegLen : int
  } -> RealVector.vector -> Changepoint.changepoint_result

  (* `nag_tsa_cp_pelt spec y` detects changepoints via PELT (`g13na`). *)
  val nag_tsa_cp_pelt : {
    limits : StatsLimits.t,
    cost : Changepoint.cost_model,
    penalty : Changepoint.penalty,
    minSegLen : int
  } -> RealVector.vector -> Changepoint.changepoint_result

  (* `g13nd spec y` detects changepoints via Binary Segmentation (`Changepoint.binSeg`).

     Equivalents: NAG `g13nd` (`nag_tsa_cp_binary`). *)
  val g13nd : {
    limits : StatsLimits.t,
    cost : Changepoint.cost_model,
    penalty : Changepoint.penalty,
    minSegLen : int,
    maxChangepoints : int
  } -> RealVector.vector -> Changepoint.changepoint_result

  (* `nag_tsa_cp_binary spec y` detects changepoints via Binary Segmentation (`g13nd`). *)
  val nag_tsa_cp_binary : {
    limits : StatsLimits.t,
    cost : Changepoint.cost_model,
    penalty : Changepoint.penalty,
    minSegLen : int,
    maxChangepoints : int
  } -> RealVector.vector -> Changepoint.changepoint_result
end
