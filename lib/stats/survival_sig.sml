(* Non-parametric survival estimators (Kaplan-Meier, Nelson-Aalen, Turnbull EM,
   Aalen-Johansen), log-rank and Gray tests, Cox PH and Fine-Gray models,
   parametric AFT, and shared Gamma frailty models.

   Area: Numerical computing and statistics *)
signature SURVIVAL =
sig
  (* Weighting scheme for non-parametric multi-group survival comparisons (`survDiff`). *)
  datatype diff_weight =
      LogRank                  (* Unweighted Mantel-Haenszel log-rank test (`w = 1`). *)
    | PetoPeto                 (* Peto-Peto modified survival weight `S_tilde(t)`. *)
    | GehanWilcoxon            (* Gehan-Breslow generalized Wilcoxon risk-set weight `Y(t)`. *)
    | TaroneWare               (* Tarone-Ware square-root risk-set weight `sqrt(Y(t))`. *)
    | FlemingHarrington of real (* Fleming-Harrington `G^rho` weight `S(t-)^rho`. *)

  (* Tie-handling approximation for the Cox proportional hazards partial likelihood. *)
  datatype tie_method =
      TieBreslow (* Breslow approximation for tied event times. *)
    | TieEfron   (* Efron approximation for tied event times (default in `survival::coxph`). *)
    | TieExact   (* Exact conditional logistic dynamic programming over tied risk sets. *)

  (* Residual family extracted from a fitted Cox proportional hazards model. *)
  datatype cox_residual =
      Martingale       (* Martingale residuals `delta_i - Lambda_i(t)`. *)
    | Deviance         (* Symmetric deviance residuals transformed from martingale residuals. *)
    | Score            (* `[n, p]` matrix of covariate score residuals. *)
    | Schoenfeld       (* `[nEvents, p]` matrix of Schoenfeld residuals at event times. *)
    | ScaledSchoenfeld (* `[nEvents, p]` matrix of scaled Schoenfeld residuals. *)

  (* Time transformation for the Grambsch-Therneau proportional hazards test (`coxZph`). *)
  datatype zph_transform =
      ZphKm       (* Kaplan-Meier `1 - S(t-)` transformation (default in `survival::cox.zph`). *)
    | ZphRank     (* Event-time rank transformation. *)
    | ZphIdentity (* Untransformed event time `t`. *)
    | ZphLog      (* Natural log event time `ln(t)`. *)

  (* Concordance index estimator family (`concordance`). *)
  datatype concordance_method =
      HarrellC            (* Harrell's C-index over all comparable pairs. *)
    | UnoC of real option (* Uno's IPCW C-index with optional truncation horizon `tau`. *)

  (* Parametric accelerated failure time (AFT) error family matching `survival::survreg`. *)
  datatype aft_dist =
      AftWeibull     (* Weibull AFT (`log T = X beta + sigma * eps`, extreme-value error). *)
    | AftExponential (* Exponential AFT (`AftWeibull` with fixed `sigma = 1`). *)
    | AftLogNormal   (* Log-normal AFT (`eps ~ N(0, 1)`). *)
    | AftLogLogistic (* Log-logistic AFT (`eps ~ Logistic(0, 1)`). *)
    | AftGenGamma    (* Prentice generalized gamma AFT with shape `Q`. *)

  (* Kaplan-Meier survival curve fit with Greenwood SEs, log-log CIs, and median survival. *)
  type km_fit = {
    times : Tensor.f64,
    nRisk : Tensor.f64,
    nEvent : Tensor.f64,
    nCensor : Tensor.f64,
    survival : Tensor.f64,
    se : Tensor.f64,
    ciLo : Tensor.f64,
    ciHi : Tensor.f64,
    median : real option,
    medianCi : real option * real option,
    nTotal : int,
    nEvents : int,
    confLevel : real
  }

  (* Nelson-Aalen cumulative hazard curve fit with Aalen SEs and log-transformed CIs. *)
  type nelson_aalen_fit = {
    times : Tensor.f64,
    nRisk : Tensor.f64,
    nEvent : Tensor.f64,
    cumHazard : Tensor.f64,
    variance : Tensor.f64,
    se : Tensor.f64,
    ciLo : Tensor.f64,
    ciHi : Tensor.f64,
    survival : Tensor.f64,
    nTotal : int,
    nEvents : int,
    confLevel : real
  }

  (* Turnbull self-consistent EM survival fit for arbitrary interval-censored lifetimes. *)
  type turnbull_fit = {
    intervals : (real * real) vector,
    mass : Tensor.f64,
    survival : Tensor.f64,
    logLik : real,
    iterations : int,
    converged : bool,
    nTotal : int
  }

  (* Aalen-Johansen competing-risks cumulative incidence fit across observed causes. *)
  type aalen_johansen_fit = {
    times : Tensor.f64,
    causes : Tensor.i64,
    nRisk : Tensor.f64,
    nEvent : Tensor.f64,
    overallSurvival : Tensor.f64,
    cif : Tensor.f64,
    variance : Tensor.f64,
    se : Tensor.f64,
    ciLo : Tensor.f64,
    ciHi : Tensor.f64,
    nTotal : int,
    confLevel : real
  }

  (* Stratified multi-group weighted survival comparison test result (`survDiff`). *)
  type surv_diff_result = {
    weight : diff_weight,
    groupLabels : Tensor.i64,
    n : Tensor.i64,
    observed : Tensor.f64,
    expected : Tensor.f64,
    statistic : real,
    df : int,
    pValue : real,
    zStat : real option
  }

  (* Gray's (1988) competing-risks subdistribution-hazard test result (`grayTest`). *)
  type gray_test_result = {
    cause : int,
    groupLabels : Tensor.i64,
    scores : Tensor.f64,
    cov : Tensor.f64,
    statistic : real,
    df : int,
    pValue : real
  }

  (* Grambsch-Therneau proportional hazards test row for one covariate or global test. *)
  type zph_row = {
    name : string,
    rho : real,
    chisq : real,
    df : int,
    pValue : real
  }

  (* Full Grambsch-Therneau proportional hazards test result (`coxZph`). *)
  type cox_zph_result = {
    rows : zph_row vector,
    global : zph_row,
    eventTimes : Tensor.f64,
    transformedTimes : Tensor.f64,
    scaledSchoenfeld : Tensor.f64
  }

  (* Concordance index result (`concordance`). *)
  type concordance_result = {
    cIndex : real,
    se : real,
    concordant : real,
    discordant : real,
    tiedRisk : real,
    tiedTime : real,
    nPairs : real
  }

  (* Breslow cumulative baseline hazard step function by stratum (`baselineHazard`). *)
  type baseline_hazard = {
    strata : Tensor.i64,
    times : Tensor.f64,
    cumHazard : Tensor.f64,
    survival : Tensor.f64
  }

  (* Fitted Cox proportional hazards model. *)
  type cox_fit

  (* Fitted Fine-Gray competing-risks subdistribution proportional hazards model. *)
  type fine_gray_fit

  (* Fitted parametric accelerated failure time (AFT) model. *)
  type aft_fit

  (* Fitted shared Gamma frailty Cox proportional hazards model. *)
  type frailty_fit

  (* ---- Non-Parametric Survival & Competing Risks ---- *)

  (* `kaplanMeier spec` fits a Kaplan-Meier survival curve with Greenwood SEs and log-log CIs.

     Supports right-censoring, left-truncation (`entry`), observation weights, and Brookmeyer-Crowley median CIs.

     Raises: `StatsError.Error` on empty/non-finite inputs, shape mismatch, invalid `event`/`entry`/`weights`, or invalid `confLevel`.

     Example: `let val t = Tensor.fromRealVector ([4], RealVector.fromList [1.0, 2.0, 3.0, 4.0]) val e = Tensor.fromList TensorDtype.i64 ([4], [1, 0, 1, 1]) val km = kaplanMeier {time = t, event = e, entry = NONE, weights = NONE, confLevel = 0.95} in Real.== (Option.valOf (#median km), 3.0) end` *)
  val kaplanMeier : {
    time : Tensor.f64,
    event : Tensor.i64,
    entry : Tensor.f64 option,
    weights : Tensor.f64 option,
    confLevel : real
  } -> km_fit

  (* `rmst opts km` computes restricted mean survival time up to horizon `#tau opts` with Greenwood SE and CI.

     Raises: `StatsError.Error` if `#tau opts` is non-finite or `<= 0`.

     Example: `let val t = Tensor.fromRealVector ([2], RealVector.fromList [2.0, 4.0]) val e = Tensor.fromList TensorDtype.i64 ([2], [1, 1]) val km = kaplanMeier {time = t, event = e, entry = NONE, weights = NONE, confLevel = 0.95} in Real.abs (#rmst (rmst {tau = 4.0} km) - 3.0) < 1.0e~12 end` *)
  val rmst : {tau : real} -> km_fit -> {rmst : real, se : real, ciLo : real, ciHi : real}

  (* `nelsonAalen spec` computes the Nelson-Aalen cumulative hazard estimator with Aalen variance and CIs.

     Raises: `StatsError.Error` on empty/non-finite inputs, shape mismatch, invalid `event`/`entry`/`weights`, or invalid `confLevel`.

     Example: `let val t = Tensor.fromRealVector ([2], RealVector.fromList [1.0, 2.0]) val e = Tensor.fromList TensorDtype.i64 ([2], [1, 1]) val na = nelsonAalen {time = t, event = e, entry = NONE, weights = NONE, confLevel = 0.95} in Real.abs (Tensor.get (#cumHazard na, [1]) - 1.5) < 1.0e~12 end` *)
  val nelsonAalen : {
    time : Tensor.f64,
    event : Tensor.i64,
    entry : Tensor.f64 option,
    weights : Tensor.f64 option,
    confLevel : real
  } -> nelson_aalen_fit

  (* `turnbullEm spec` fits Turnbull's self-consistent EM survival curve for `[left, right]` interval-censored lifetimes.

     Exact events satisfy `left = right` and right-censored observations use `right = Real.posInf`.

     Raises: `StatsError.Error` on empty/mismatched inputs, `NaN`, `Real.posInf` in `left`, `right < left`, or invalid `maxIter`/`tol`.

     Example: `let val l = Tensor.fromRealVector ([2], RealVector.fromList [1.0, 3.0]) val r = Tensor.fromRealVector ([2], RealVector.fromList [2.0, 4.0]) val tb = turnbullEm {left = l, right = r, maxIter = 200, tol = 1.0e~10} in #converged tb andalso Real.abs (Tensor.get (#mass tb, [0]) - 0.5) < 1.0e~8 end` *)
  val turnbullEm : {
    left : Tensor.f64,
    right : Tensor.f64,
    maxIter : int,
    tol : real
  } -> turnbull_fit

  (* `aalenJohansen spec` estimates competing-risks cumulative incidence functions and Aalen variances.

     `event = 0` denotes right-censoring and positive integers `>= 1` denote distinct event causes.

     Raises: `StatsError.Error` on empty/non-finite inputs, negative event codes, shape mismatch, or invalid `confLevel`.

     Example: `let val t = Tensor.fromRealVector ([2], RealVector.fromList [1.0, 2.0]) val e = Tensor.fromList TensorDtype.i64 ([2], [1, 2]) val aj = aalenJohansen {time = t, event = e, entry = NONE, weights = NONE, confLevel = 0.95} in Real.abs (Tensor.get (#cif aj, [1, 0]) - 0.5) < 1.0e~12 end` *)
  val aalenJohansen : {
    time : Tensor.f64,
    event : Tensor.i64,
    entry : Tensor.f64 option,
    weights : Tensor.f64 option,
    confLevel : real
  } -> aalen_johansen_fit

  (* ---- Non-Parametric Hypothesis Tests ---- *)

  (* `survDiff spec` tests equality of survival curves across groups using weighted log-rank or Fleming-Harrington statistics.

     Raises: `StatsError.Error` if inputs are non-finite/mismatched, fewer than 2 groups exist, no events occur, or `rho < 0`. *)
  val survDiff : {
    time : Tensor.f64,
    event : Tensor.i64,
    group : Tensor.i64,
    strata : Tensor.i64 option,
    weight : diff_weight
  } -> surv_diff_result

  (* `grayTest spec` performs Gray's (1988) K-sample test comparing cumulative incidence for `#cause spec` across groups.

     Raises: `StatsError.Error` if inputs are non-finite/mismatched, `#cause spec <= 0`, fewer than 2 groups exist, or no target events occur. *)
  val grayTest : {
    time : Tensor.f64,
    event : Tensor.i64,
    group : Tensor.i64,
    cause : int
  } -> gray_test_result

  (* ---- Semi-Parametric Cox PH & Fine-Gray Regression ---- *)

  (* `fitCoxPh spec` fits a Cox proportional hazards model by Newton-Raphson with step-halving.

     Supports Breslow/Efron/Exact ties, `(startTime, time, event)` intervals, stratification, L2 ridge, and robust/clustered SEs.

     Raises: `StatsError.Error` on empty/non-finite inputs, shape mismatch, invalid options, zero events, or convergence failure. *)
  val fitCoxPh : {
    time : Tensor.f64,
    event : Tensor.i64,
    x : Tensor.f64,
    startTime : Tensor.f64 option,
    strata : Tensor.i64 option,
    offset : Tensor.f64 option,
    weights : Tensor.f64 option,
    cluster : Tensor.i64 option,
    robust : bool,
    tieMethod : tie_method,
    ridge : real,
    featureNames : string vector option,
    alpha : real,
    maxIter : int,
    tol : real
  } -> cox_fit

  (* `coxCoefTable fit` returns per-covariate estimates, SEs, Wald z-statistics, p-values, and CIs for `fit`. *)
  val coxCoefTable : cox_fit -> Regression.coef_row vector

  (* `coxParams fit` returns the 1-D `[p]` log hazard ratio parameter vector of `fit`. *)
  val coxParams : cox_fit -> Tensor.f64

  (* `coxCovParams fit` returns the `[p, p]` parameter covariance matrix of `fit`. *)
  val coxCovParams : cox_fit -> Tensor.f64

  (* `coxSummary fit` returns likelihood, LRT, score, Wald, concordance, and convergence metrics for `fit`. *)
  val coxSummary : cox_fit -> {
    n : int,
    nEvents : int,
    rank : int,
    logLik : real,
    nullLogLik : real,
    lrtStat : real,
    lrtPValue : real,
    scoreStat : real,
    scorePValue : real,
    waldStat : real,
    waldPValue : real,
    concordance : real,
    concordanceSe : real,
    scoreNorm : real,
    iterations : int,
    converged : bool
  }

  (* `coxLinearPredictors fit` returns the centered 1-D `[n]` linear predictor vector of `fit`. *)
  val coxLinearPredictors : cox_fit -> Tensor.f64

  (* `coxPredict fit spec` computes centered linear predictors, relative risk scores, and SEs at `xNew`.

     Raises: `StatsError.Error` if `xNew` or `offsetNew` has wrong shape or non-finite entries. *)
  val coxPredict : cox_fit -> {xNew : Tensor.f64, offsetNew : Tensor.f64 option} -> {
    linearPredictor : Tensor.f64,
    riskScore : Tensor.f64,
    se : Tensor.f64
  }

  (* `coxResiduals kind fit` extracts martingale, deviance, score, Schoenfeld, or scaled Schoenfeld residuals from `fit`. *)
  val coxResiduals : cox_residual -> cox_fit -> Tensor.f64

  (* `coxZph opts fit` runs the Grambsch-Therneau proportional hazards test under `#transform opts`.

     Raises: `StatsError.Error` if `fit` has too few events or singular residual covariance. *)
  val coxZph : {transform : zph_transform} -> cox_fit -> cox_zph_result

  (* `baselineHazard fit` computes the Breslow cumulative baseline hazard and baseline survival by stratum. *)
  val baselineHazard : cox_fit -> baseline_hazard

  (* `concordance opts data` computes Harrell's C-index or Uno's IPCW C-index with standard error.

     Raises: `StatsError.Error` on empty/non-finite inputs, shape mismatch, invalid weights, or zero comparable pairs. *)
  val concordance : {
    method : concordance_method,
    strata : Tensor.i64 option,
    weights : Tensor.f64 option
  } -> {
    time : Tensor.f64,
    event : Tensor.i64,
    riskScore : Tensor.f64
  } -> concordance_result

  (* `fitFineGray spec` fits a Fine-Gray (1999) subdistribution hazard Cox model with IPCW censoring weights.

     Raises: `StatsError.Error` on empty/non-finite inputs, shape mismatch, invalid `cause`, zero target events, or convergence failure. *)
  val fitFineGray : {
    time : Tensor.f64,
    event : Tensor.i64,
    cause : int,
    x : Tensor.f64,
    strata : Tensor.i64 option,
    offset : Tensor.f64 option,
    featureNames : string vector option,
    alpha : real,
    maxIter : int,
    tol : real
  } -> fine_gray_fit

  (* `fineGrayCoefTable fit` returns per-covariate estimates, robust SEs, Wald z-statistics, p-values, and CIs. *)
  val fineGrayCoefTable : fine_gray_fit -> Regression.coef_row vector

  (* `fineGrayParams fit` returns the 1-D `[p]` subdistribution log hazard ratio vector of `fit`. *)
  val fineGrayParams : fine_gray_fit -> Tensor.f64

  (* `fineGrayCovParams fit` returns the `[p, p]` robust sandwich covariance matrix of `fit`. *)
  val fineGrayCovParams : fine_gray_fit -> Tensor.f64

  (* `fineGraySummary fit` returns event counts, partial log-likelihood, Wald test, and convergence diagnostics. *)
  val fineGraySummary : fine_gray_fit -> {
    n : int,
    nEventsCause : int,
    nEventsCompeting : int,
    nCensored : int,
    cause : int,
    logLik : real,
    nullLogLik : real,
    waldStat : real,
    waldPValue : real,
    scoreNorm : real,
    iterations : int,
    converged : bool
  }

  (* ---- Parametric AFT & Shared Gamma Frailty ---- *)

  (* `fitAft spec` fits a parametric AFT model matching `survival::survreg` (`log T = X beta + sigma * eps`).

     Raises: `StatsError.Error` on empty/non-finite inputs, `time <= 0`, shape mismatch, zero events, or convergence failure. *)
  val fitAft : {
    dist : aft_dist,
    time : Tensor.f64,
    event : Tensor.i64,
    x : Tensor.f64,
    offset : Tensor.f64 option,
    weights : Tensor.f64 option,
    featureNames : string vector option,
    alpha : real,
    maxIter : int,
    tol : real
  } -> aft_fit

  (* `aftCoefTable fit` returns covariate estimates, SEs, z-statistics, p-values, and CIs for `fit`. *)
  val aftCoefTable : aft_fit -> Regression.coef_row vector

  (* `aftParams fit` returns the 1-D `[p]` regression coefficient vector `beta` of `fit`. *)
  val aftParams : aft_fit -> Tensor.f64

  (* `aftScale fit` returns the estimated AFT scale parameter `sigma` (`1.0` for `AftExponential`). *)
  val aftScale : aft_fit -> real

  (* `aftShape fit` returns `SOME Q` for `AftGenGamma` and `NONE` for two-parameter AFT families. *)
  val aftShape : aft_fit -> real option

  (* `aftCovParams fit` returns the covariance matrix over `(beta, log sigma)` (or `(beta, log sigma, Q)`). *)
  val aftCovParams : aft_fit -> Tensor.f64

  (* `aftSummary fit` returns scale, log-likelihood, LRT against null intercept, AIC/BIC, and score norm. *)
  val aftSummary : aft_fit -> {
    dist : aft_dist,
    n : int,
    nEvents : int,
    scale : real,
    scaleSe : real,
    shape : real option,
    logLik : real,
    nullLogLik : real,
    lrtStat : real,
    lrtPValue : real,
    aic : real,
    bic : real,
    scoreNorm : real,
    iterations : int,
    converged : bool
  }

  (* `aftPredict fit spec` predicts linear predictors, median times, and `#p spec`-quantiles at `xNew`.

     Raises: `StatsError.Error` if `xNew` or `offsetNew` mismatches shape, has non-finite values, or `p` is outside `(0, 1)`. *)
  val aftPredict : aft_fit -> {xNew : Tensor.f64, offsetNew : Tensor.f64 option, p : real} -> {
    linearPredictor : Tensor.f64,
    medianTime : Tensor.f64,
    quantileTime : Tensor.f64
  }

  (* `fitGammaFrailty spec` fits a shared Gamma frailty Cox model via penalized partial likelihood EM.

     Raises: `StatsError.Error` on empty/non-finite inputs, shape mismatch, invalid options, or convergence failure. *)
  val fitGammaFrailty : {
    time : Tensor.f64,
    event : Tensor.i64,
    x : Tensor.f64,
    cluster : Tensor.i64,
    startTime : Tensor.f64 option,
    strata : Tensor.i64 option,
    offset : Tensor.f64 option,
    tieMethod : tie_method,
    featureNames : string vector option,
    alpha : real,
    maxIter : int,
    tol : real
  } -> frailty_fit

  (* `frailtyCoefTable fit` returns covariate estimates, SEs, z-statistics, p-values, and CIs for `fit`. *)
  val frailtyCoefTable : frailty_fit -> Regression.coef_row vector

  (* `frailtyParams fit` returns the 1-D `[p]` regression coefficient vector `beta` of `fit`. *)
  val frailtyParams : frailty_fit -> Tensor.f64

  (* `frailtyCovParams fit` returns the `[p, p]` frailty-adjusted parameter covariance matrix of `fit`. *)
  val frailtyCovParams : frailty_fit -> Tensor.f64

  (* `frailtySummary fit` returns frailty variance `theta`, effective df, marginal log-likelihood, and frailty LRT. *)
  val frailtySummary : frailty_fit -> {
    n : int,
    nEvents : int,
    nClusters : int,
    theta : real,
    thetaSe : real,
    logLik : real,
    marginalLogLik : real,
    lrtFrailtyStat : real,
    lrtFrailtyPValue : real,
    dfEff : real,
    iterations : int,
    converged : bool
  }

  (* `frailtyTerms fit` returns cluster IDs, posterior frailty means `z_c`, and log-frailties `log z_c`. *)
  val frailtyTerms : frailty_fit -> {
    clusterLabels : Tensor.i64,
    frailties : Tensor.f64,
    logFrailties : Tensor.f64
  }

  (* ---- Actuarial Life Tables (`G12AA`) ---- *)

  (* Single interval row of an actuarial life table (`[lo, hi)`). *)
  type life_table_row = {
    lower : real,
    upper : real,
    width : real,
    nEnter : real,
    nWithdraw : real,
    nDeath : real,
    nEffective : real,
    mortality : real,
    survivalProb : real,
    cumSurvival : real,
    se : real,
    ciLo : real,
    ciHi : real,
    density : real,
    hazard : real,
    hazardSe : real
  }

  (* Complete actuarial life table fit across interval boundaries `breaks`. *)
  type life_table_fit = {
    rows : life_table_row vector,
    nTotal : real,
    nDeaths : real,
    nWithdrawals : real,
    median : real option,
    confLevel : real
  }

  (* `lifeTableFromCounts spec` constructs an actuarial life table from interval boundaries `breaks` and interval death/withdrawal counts.

     Computes effective sample size `n_j - w_j / 2`, Greenwood survival SEs, log-log CIs, midpoint density, and Gehan hazard estimates.

     Raises: `StatsError.Error` on invalid `breaks`, negative counts, mismatched lengths, or invalid `confLevel`.

     Equivalents: NAG `g12aa` (`nag_surviv_life_table`); Gehan (1969). *)
  val lifeTableFromCounts : {
    breaks : RealVector.vector,
    nEnter0 : real,
    nWithdraw : RealVector.vector,
    nDeath : RealVector.vector,
    confLevel : real
  } -> life_table_fit

  (* `lifeTable spec` tabulates raw survival `(time, event)` observations into an actuarial life table across strictly increasing `breaks`.

     Raises: `StatsError.Error` on empty/non-finite inputs, invalid `breaks` or `event` codes, shape mismatch, or invalid `confLevel`.

     Equivalents: NAG `g12aa`. *)
  val lifeTable : {
    time : Tensor.f64,
    event : Tensor.i64,
    breaks : RealVector.vector,
    confLevel : real
  } -> life_table_fit
end
