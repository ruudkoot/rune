(* Linear Gaussian state-space models: Joseph-stabilized Kalman filter with exact
   missing-`NaN` projection and exact diffuse initialization, RTS state and
   disturbance smoothers, Durbin-Koopman simulation smoother, structural time
   series, and Hamilton-Kim Markov-switching autoregressive models.

   Area: Numerical computing and statistics *)
signature STATE_SPACE =
sig
  (* Time-invariant or time-varying parameter wrapper for state-space matrices and vectors. *)
  datatype 'a tv =
      TimeInvariant of 'a      (* Constant matrix or vector shared across all time steps. *)
    | TimeVarying of 'a vector (* Length-`n` vector of per-step matrices or vectors. *)

  (* Linear Gaussian state-space model specification in Durbin-Koopman form. *)
  type ssm_spec = {
    Z : Tensor.f64 tv,
    T : Tensor.f64 tv,
    R : Tensor.f64 tv,
    Q : Tensor.f64 tv,
    H : Tensor.f64 tv,
    d : Tensor.f64 tv option,
    c : Tensor.f64 tv option,
    a1 : Tensor.f64,
    P1 : Tensor.f64,
    diffuse : bool
  }

  (* Output of `kalmanFilter`: filtered and predicted states/covariances, innovations, and exact log-likelihood. *)
  type kalman_result = {
    filteredStates : Tensor.f64,
    filteredCov : Tensor.f64,
    predictedStates : Tensor.f64,
    predictedCov : Tensor.f64,
    predictedInfCov : Tensor.f64,
    innovations : Tensor.f64,
    innovationCov : Tensor.f64,
    obsMask : Tensor.mask,
    logLik : real,
    logLikTerms : Tensor.f64,
    diffuseSteps : int,
    forecastState : Tensor.f64,
    forecastCov : Tensor.f64
  }

  (* Output of `rtsSmooth`: smoothed states, state disturbances, observation disturbances, and covariances. *)
  type smooth_result = {
    filtered : kalman_result,
    smoothedStates : Tensor.f64,
    smoothedCov : Tensor.f64,
    smoothedEta : Tensor.f64,
    smoothedEtaCov : Tensor.f64,
    smoothedEps : Tensor.f64,
    smoothedEpsCov : Tensor.f64,
    logLik : real
  }

  (* Structural time-series model family. *)
  datatype structural_kind =
      LocalLevel          (* Random-walk level plus observation noise. *)
    | LocalLinearTrend    (* Random-walk level and slope plus observation noise. *)
    | BstsSeasonal of int (* Local linear trend plus dummy seasonal component of period `s >= 2`. *)

  (* Fitted structural time-series model with variance components and smoothed components. *)
  type structural_fit = {
    kind : structural_kind,
    spec : ssm_spec,
    filter : kalman_result,
    smooth : smooth_result,
    obsVar : real,
    levelVar : real,
    slopeVar : real option,
    seasonalVar : real option,
    level : Tensor.f64,
    slope : Tensor.f64 option,
    seasonal : Tensor.f64 option,
    residuals : Tensor.f64,
    logLik : real,
    aic : real,
    bic : real,
    converged : bool
  }

  (* Configuration for Hamilton-Kim Markov-switching autoregressive estimation. *)
  type markov_switching_spec = {
    kRegimes : int,
    arOrder : int,
    switchingVariance : bool,
    switchingAr : bool,
    maxIter : int,
    tol : real
  }

  (* Fitted `K`-regime Markov-switching autoregressive model with Hamilton filtered and Kim smoothed probabilities. *)
  type markov_switching_fit = {
    kRegimes : int,
    arOrder : int,
    regimeMeans : Tensor.f64,
    regimeAr : Tensor.f64,
    regimeVariances : Tensor.f64,
    transitionMatrix : Tensor.f64,
    stationaryProbs : Tensor.f64,
    filteredProbs : Tensor.f64,
    predictedProbs : Tensor.f64,
    smoothedProbs : Tensor.f64,
    logLik : real,
    aic : real,
    bic : real,
    converged : bool,
    iterations : int
  }

  (* ---- Filtering & Smoothing ---- *)

  (* `kalmanFilter spec y` runs the Joseph-stabilized Kalman filter with exact `NaN` projection and diffuse initialization.

     Raises: `StatsError.Error` on shape mismatches, non-finite system matrices, `Inf` in `y`, or singular innovation covariance.

     Example: `let val sp = {Z = TimeInvariant (Tensor.ones TensorDtype.f64 [1, 1]), T = TimeInvariant (Tensor.ones TensorDtype.f64 [1, 1]), R = TimeInvariant (Tensor.ones TensorDtype.f64 [1, 1]), Q = TimeInvariant (Tensor.ones TensorDtype.f64 [1, 1]), H = TimeInvariant (Tensor.ones TensorDtype.f64 [1, 1]), d = NONE, c = NONE, a1 = Tensor.zeros TensorDtype.f64 [1], P1 = Tensor.ones TensorDtype.f64 [1, 1], diffuse = false} val y = Tensor.fromRealVector ([3, 1], RealVector.fromList [1.0, 2.0, 3.0]) in Real.isFinite (#logLik (kalmanFilter sp y)) end` *)
  val kalmanFilter : ssm_spec -> Tensor.f64 -> kalman_result

  (* `rtsSmooth spec y` runs the Rauch-Tung-Striebel state smoother and Durbin-Koopman disturbance smoother on `y`.

     Raises: `StatsError.Error` on shape mismatches, non-finite system matrices, `Inf` in `y`, or singular covariances.

     Example: `let val sp = {Z = TimeInvariant (Tensor.ones TensorDtype.f64 [1, 1]), T = TimeInvariant (Tensor.ones TensorDtype.f64 [1, 1]), R = TimeInvariant (Tensor.ones TensorDtype.f64 [1, 1]), Q = TimeInvariant (Tensor.ones TensorDtype.f64 [1, 1]), H = TimeInvariant (Tensor.ones TensorDtype.f64 [1, 1]), d = NONE, c = NONE, a1 = Tensor.zeros TensorDtype.f64 [1], P1 = Tensor.ones TensorDtype.f64 [1, 1], diffuse = false} val y = Tensor.fromRealVector ([2, 1], RealVector.fromList [1.0, 2.0]) in Tensor.shape (#smoothedStates (rtsSmooth sp y)) = [2, 1] end` *)
  val rtsSmooth : ssm_spec -> Tensor.f64 -> smooth_result

  (* `simulationSmooth spec y (nDraws, gen)` draws `nDraws` posterior trajectories via Durbin-Koopman simulation smoothing.

     Raises: `StatsError.Error` on invalid `nDraws`, shape mismatches, non-finite system matrices, or singular covariances.

     Example: `let val sp = {Z = TimeInvariant (Tensor.ones TensorDtype.f64 [1, 1]), T = TimeInvariant (Tensor.ones TensorDtype.f64 [1, 1]), R = TimeInvariant (Tensor.ones TensorDtype.f64 [1, 1]), Q = TimeInvariant (Tensor.ones TensorDtype.f64 [1, 1]), H = TimeInvariant (Tensor.ones TensorDtype.f64 [1, 1]), d = NONE, c = NONE, a1 = Tensor.zeros TensorDtype.f64 [1], P1 = Tensor.ones TensorDtype.f64 [1, 1], diffuse = false} val y = Tensor.fromRealVector ([2, 1], RealVector.fromList [1.0, 2.0]) val (res, _) = simulationSmooth sp y (2, Random.fromSeed 0w1) in Tensor.shape (#states res) = [2, 2, 1] end` *)
  val simulationSmooth : ssm_spec -> Tensor.f64 -> int * Random.gen -> {
    states : Tensor.f64,
    eta : Tensor.f64,
    eps : Tensor.f64
  } * Random.gen

  (* ---- Structural Time Series & Forecasting ---- *)

  (* `fitStructural kind y` fits a diffuse structural state-space model (`LocalLevel`, `LocalLinearTrend`, or `BstsSeasonal`).

     Raises: `StatsError.Error` if `y` has insufficient non-missing data, `Inf` entries, invalid seasonal period, or optimization fails. *)
  val fitStructural : structural_kind -> Tensor.f64 -> structural_fit

  (* `forecastStructural fit horizon` computes `horizon`-step ahead out-of-sample forecast means, variances, and 95% intervals.

     Raises: `StatsError.Error` if `horizon < 0` or `horizon` exceeds `maxSamples`. *)
  val forecastStructural : structural_fit -> int -> {
    mean : Tensor.f64,
    variance : Tensor.f64,
    lower95 : Tensor.f64,
    upper95 : Tensor.f64
  }

  (* ---- Markov-Switching Autoregressive Models ---- *)

  (* `defaultMarkovSpec k` returns a default `K`-regime mean-variance Markov-switching specification (`arOrder = 0`).

     Raises: `StatsError.Error` if `k < 1` or `k` exceeds `maxOrder`.

     Example: `#kRegimes (defaultMarkovSpec 2) = 2` *)
  val defaultMarkovSpec : int -> markov_switching_spec

  (* `fitMarkovSwitching spec y` fits a `K`-regime Markov-switching autoregressive model via Hamilton filter and Kim smoother.

     Raises: `StatsError.Error` if `spec` is invalid, `y` is non-finite or too short, or estimation fails. *)
  val fitMarkovSwitching : markov_switching_spec -> Tensor.f64 -> markov_switching_fit
end
