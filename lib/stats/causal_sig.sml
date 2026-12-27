(* Causal inference estimators: 2x2 DiD, TWFE event studies, Callaway-Sant'Anna
   staggered DiD with Rademacher uniform bands, propensity matching, IPW, AIPW,
   sharp/fuzzy local-linear RDD with IK/CCT & McCrary, and synthetic control.

   Area: Numerical computing and statistics *)
signature CAUSAL =
sig
  (* Control group selector for Callaway-Sant'Anna staggered difference-in-differences. *)
  datatype cs_control =
      NeverTreated  (* Compare cohort `g` solely against never-treated units. *)
    | NotYetTreated (* Compare cohort `g` at time `t` against units not yet treated by `max(g, t)`. *)

  (* Causal treatment-effect estimand for observational estimators. *)
  datatype estimand =
      ATE (* Average treatment effect across the full population. *)
    | ATT (* Average treatment effect on the treated subpopulation. *)

  (* Standard-error method for propensity-score nearest-neighbor matching. *)
  datatype match_se_method =
      MatchAbadieImbens (* Abadie-Imbens (2006) analytical variance estimator. *)
    | MatchBootstrap    (* Deterministic pair-bootstrap standard error. *)

  (* Kernel function for local-linear regression discontinuity estimation. *)
  datatype rdd_kernel =
      KernelTriangular   (* Triangular edge-optimal kernel `1 - |u|` on `[-1, 1]`. *)
    | KernelEpanechnikov (* Epanechnikov parabolic kernel `0.75 * (1 - u^2)` on `[-1, 1]`. *)
    | KernelUniform      (* Uniform boxcar kernel `0.5` on `[-1, 1]`. *)

  (* Bandwidth selection strategy for local-linear regression discontinuity estimation. *)
  datatype rdd_bw =
      BwIk           (* Imbens-Kalyanaraman (2012) MSE-optimal bandwidth. *)
    | BwCct          (* Calonico-Cattaneo-Titiunik (2014) MSE-optimal and bias bandwidths. *)
    | BwFixed of real (* User-specified positive bandwidth `h > 0`. *)

  (* Result of a 2x2 difference-in-differences regression. *)
  type did2x2_result = {
    att : real,
    se : real,
    stat : real,
    pValue : real,
    ciLo : real,
    ciHi : real,
    n : int,
    nTreatedPre : int,
    nTreatedPost : int,
    nControlPre : int,
    nControlPost : int
  }

  (* Result of a two-way fixed-effects dynamic event-study regression. *)
  type event_study_result = {
    periods : int vector,
    estimates : RealVector.vector,
    ses : RealVector.vector,
    ciLo : RealVector.vector,
    ciHi : RealVector.vector,
    pValues : RealVector.vector,
    preTrendTest : {stat : real, df : int, pValue : real},
    refPeriod : int,
    n : int
  }

  (* Single cohort-time ATT(g, t) estimate with pointwise and uniform simultaneous CIs. *)
  type cs_gt_row = {
    group : Int64.int,
    time : Int64.int,
    att : real,
    se : real,
    ciLo : real,
    ciHi : real,
    uniformBandLo : real,
    uniformBandHi : real,
    pValue : real
  }

  (* Dynamic event-time aggregated ATT row from Callaway-Sant'Anna. *)
  type cs_event_row = {
    relTime : int,
    att : real,
    se : real,
    ciLo : real,
    ciHi : real,
    uniformBandLo : real,
    uniformBandHi : real
  }

  (* Full result of Callaway-Sant'Anna staggered difference-in-differences estimation. *)
  type cs_result = {
    attGt : cs_gt_row vector,
    overallAtt : real,
    overallSe : real,
    overallCiLo : real,
    overallCiHi : real,
    overallPValue : real,
    dynamicAtt : cs_event_row vector,
    uniformCritVal : real,
    nUnits : int
  }

  (* Result of IPW or doubly-robust AIPW treatment-effect estimation. *)
  type treatment_effect = {
    estimand : estimand,
    estimate : real,
    se : real,
    stat : real,
    pValue : real,
    ciLo : real,
    ciHi : real,
    n : int,
    nTreated : int,
    nControl : int
  }

  (* Result of propensity-score nearest-neighbor / caliper matching. *)
  type match_result = {
    estimand : estimand,
    estimate : real,
    se : real,
    stat : real,
    pValue : real,
    ciLo : real,
    ciHi : real,
    nMatched : int,
    nUnmatched : int,
    propensityScores : Tensor.f64
  }

  (* Result of sharp or fuzzy local-linear RDD with bias-corrected robust inference. *)
  type rdd_result = {
    estimate : real,
    se : real,
    stat : real,
    pValue : real,
    ciLo : real,
    ciHi : real,
    bcEstimate : real,
    robustSe : real,
    robustStat : real,
    robustPValue : real,
    robustCiLo : real,
    robustCiHi : real,
    bandwidth : real,
    biasBandwidth : real,
    nLeft : int,
    nRight : int,
    nEffLeft : int,
    nEffRight : int
  }

  (* Result of McCrary (2008) running-variable density continuity test at the cutoff. *)
  type mccrary_result = {
    theta : real,
    se : real,
    zStat : real,
    pValue : real,
    binSize : real,
    bandwidth : real,
    nLeft : int,
    nRight : int
  }

  (* Result of Abadie-Diamond-Hainmueller synthetic control estimation and placebo inference. *)
  type synth_result = {
    weights : Tensor.f64,
    vWeights : Tensor.f64,
    preTreated : Tensor.f64,
    preSynth : Tensor.f64,
    postTreated : Tensor.f64,
    postSynth : Tensor.f64,
    effects : Tensor.f64,
    avgPostEffect : real,
    preRmspe : real,
    postRmspe : real,
    rmspeRatio : real,
    placeboPValue : real option,
    periodPValues : Tensor.f64 option,
    converged : bool
  }

  (* ---- Difference-in-Differences & Event Studies ---- *)

  (* `did2x2 spec` estimates the canonical 2x2 difference-in-differences ATT with optional covariates and clustering.

     `treated` and `post` must be binary `0`/`1` indicators.

     Raises: `StatsError.Error` on empty/non-finite inputs, missing 2x2 cells, shape mismatch, or invalid options.

     Example: `let val y = Tensor.fromRealVector ([4], RealVector.fromList [1.0, 2.0, 1.0, 5.0]) val tr = Tensor.fromList TensorDtype.i64 ([4], [0, 0, 1, 1]) val po = Tensor.fromList TensorDtype.i64 ([4], [0, 1, 0, 1]) val r = did2x2 {y = y, treated = tr, post = po, covariates = NONE, cluster = NONE, alpha = 0.05} in Real.abs (#att r - 3.0) < 1.0e~12 end` *)
  val did2x2 : {
    y : Tensor.f64,
    treated : Tensor.i64,
    post : Tensor.i64,
    covariates : Tensor.f64 option,
    cluster : Tensor.i64 option,
    alpha : real
  } -> did2x2_result

  (* `eventStudy spec` fits a two-way fixed-effects dynamic event study with reference period `refPeriod`.

     `treated` is a `0`/`1` ever-treated indicator; for treated units (`treated = 1`), `treatTime` gives cohort adoption time.

     Raises: `StatsError.Error` on empty/non-finite inputs, duplicate `(unit, time)` keys, or invalid options. *)
  val eventStudy : {
    y : Tensor.f64,
    unitIds : Tensor.i64,
    timeIds : Tensor.i64,
    treated : Tensor.i64,
    treatTime : Tensor.i64,
    covariates : Tensor.f64 option,
    refPeriod : int,
    minRelTime : int option,
    maxRelTime : int option,
    cluster : Tensor.i64 option,
    alpha : real
  } -> event_study_result

  (* `callawaySantAnna spec` estimates doubly-robust `ATT(g, t)` and Rademacher multiplier-bootstrap uniform simultaneous bands.

     Uses universal base period `g - 1` and compares cohort `g` against `NeverTreated` or `NotYetTreated` units.

     Raises: `StatsError.Error` on empty/non-finite inputs, insufficient cohorts/periods, or invalid options. *)
  val callawaySantAnna : {
    y : Tensor.f64,
    unitIds : Tensor.i64,
    timeIds : Tensor.i64,
    treated : Tensor.i64,
    treatTime : Tensor.i64,
    covariates : Tensor.f64 option,
    controlGroup : cs_control,
    nBootstrap : int,
    seed : Word64.word,
    alpha : real
  } -> cs_result

  (* ---- Matching, IPW & Doubly-Robust AIPW ---- *)

  (* `propensityMatch spec` performs nearest-neighbor / caliper propensity-score matching with Abadie-Imbens or bootstrap SEs.

     `treat` must be a binary `0`/`1` indicator; `caliper` bounds propensity-score distance when `SOME`.

     Raises: `StatsError.Error` on invalid inputs, extreme lack of overlap, or insufficient matches. *)
  val propensityMatch : {
    y : Tensor.f64,
    treat : Tensor.i64,
    x : Tensor.f64,
    estimand : estimand,
    nNeighbors : int,
    caliper : real option,
    replace : bool,
    seMethod : match_se_method,
    nBootstrap : int,
    seed : Word64.word,
    alpha : real
  } -> match_result

  (* `ipw spec` estimates ATE or ATT via inverse probability weighting (`normalized = true` uses Hajek weights).

     Raises: `StatsError.Error` on empty/non-finite inputs, invalid `treat`/`trimTol`/`alpha`, or singular propensity fit. *)
  val ipw : {
    y : Tensor.f64,
    treat : Tensor.i64,
    x : Tensor.f64,
    estimand : estimand,
    normalized : bool,
    trimTol : real,
    alpha : real
  } -> treatment_effect

  (* `aipw spec` estimates doubly-robust ATE or ATT via augmented inverse probability weighting and optional K-fold cross-fitting.

     Raises: `StatsError.Error` on empty/non-finite inputs, invalid `treat`/`trimTol`/`crossFitFolds`, or singular fits. *)
  val aipw : {
    y : Tensor.f64,
    treat : Tensor.i64,
    x : Tensor.f64,
    estimand : estimand,
    trimTol : real,
    crossFitFolds : int option,
    seed : Word64.word,
    alpha : real
  } -> treatment_effect

  (* ---- Regression Discontinuity & McCrary Density Test ---- *)

  (* `rddSharp spec` estimates a sharp regression discontinuity via local-linear regression and IK/CCT bias-corrected CIs.

     Raises: `StatsError.Error` on non-finite/empty inputs, invalid bandwidth, or insufficient observations near `cutoff`. *)
  val rddSharp : {
    y : Tensor.f64,
    running : Tensor.f64,
    cutoff : real,
    kernel : rdd_kernel,
    bandwidth : rdd_bw,
    alpha : real
  } -> rdd_result

  (* `rddFuzzy spec` estimates a fuzzy regression discontinuity via local-linear 2SLS and IK/CCT bias-corrected CIs.

     Raises: `StatsError.Error` on non-finite/empty inputs, zero first-stage jump, or insufficient observations near `cutoff`. *)
  val rddFuzzy : {
    y : Tensor.f64,
    treat : Tensor.f64,
    running : Tensor.f64,
    cutoff : real,
    kernel : rdd_kernel,
    bandwidth : rdd_bw,
    alpha : real
  } -> rdd_result

  (* `mccraryDensityTest spec` tests continuity of the running-variable density at `cutoff` via McCrary's local-linear log-density test.

     Raises: `StatsError.Error` on non-finite/empty inputs, invalid `binSize`/`bandwidth`, or insufficient mass around `cutoff`. *)
  val mccraryDensityTest : {
    running : Tensor.f64,
    cutoff : real,
    binSize : real option,
    bandwidth : real option
  } -> mccrary_result

  (* ---- Synthetic Control ---- *)

  (* `syntheticControl spec` solves simplex weight optimization `min_{w in Delta^J} (X1 - X0 w)^T V (X1 - X0 w)` with optional placebo p-values.

     Uses exact Duchi simplex projection with projected gradient / Frank-Wolfe and optional nested V optimization.

     Raises: `StatsError.Error` on non-finite/empty inputs, shape mismatch, invalid `vWeights`, or convergence failure. *)
  val syntheticControl : {
    yPreTreated : Tensor.f64,
    yPostTreated : Tensor.f64,
    yPreControl : Tensor.f64,
    yPostControl : Tensor.f64,
    xTreated : Tensor.f64 option,
    xControl : Tensor.f64 option,
    vWeights : Tensor.f64 option,
    runPlacebo : bool,
    maxIter : int,
    tol : real
  } -> synth_result
end
