(* Embedded NIST StRD certified regression and ANOVA benchmarks, classic
   survival, time-series, and hierarchical datasets, and deterministic synthetic
   data generators.

   Area: Numerical computing and statistics *)
signature STATS_DATASET =
sig
  (* Certified NIST StRD linear/polynomial regression benchmark dataset and reference values. *)
  type nist_reg = {
    name : string,
    x : Tensor.f64,
    y : Tensor.f64,
    featureNames : string vector,
    beta : real vector,
    se : real vector,
    residualSd : real,
    residualSS : real,
    rSquared : real,
    fStat : real
  }

  (* Certified NIST StRD one-way ANOVA benchmark dataset and reference values. *)
  type nist_anova = {
    name : string,
    groups : RealVector.vector vector,
    y : Tensor.f64,
    group : Tensor.i64,
    betweenDF : int,
    withinDF : int,
    betweenSS : real,
    withinSS : real,
    betweenMS : real,
    withinMS : real,
    fStat : real,
    rSquared : real,
    residualSd : real
  }

  (* `nistNorris ()` returns the 36-observation NIST StRD Norris ozone calibration linear benchmark.

     Example: `Tensor.shape (#x (nistNorris ())) = [36, 2]` *)
  val nistNorris : unit -> nist_reg

  (* `nistPontius ()` returns the 40-observation NIST StRD Pontius load-cell quadratic benchmark.

     Example: `Tensor.shape (#x (nistPontius ())) = [40, 3]` *)
  val nistPontius : unit -> nist_reg

  (* `nistLongley ()` returns the 16-observation NIST StRD Longley multicollinearity macroeconomic benchmark.

     Example: `Tensor.shape (#x (nistLongley ())) = [16, 7]` *)
  val nistLongley : unit -> nist_reg

  (* `nistFilip ()` returns the 82-observation NIST StRD Filip degree-10 ill-conditioned polynomial benchmark.

     Example: `Tensor.shape (#x (nistFilip ())) = [82, 11]` *)
  val nistFilip : unit -> nist_reg

  (* `nistWampler1 ()` returns the 21-observation NIST StRD Wampler1 noiseless degree-5 polynomial benchmark.

     Example: `Tensor.shape (#x (nistWampler1 ())) = [21, 6]` *)
  val nistWampler1 : unit -> nist_reg

  (* `nistAtmWtAg ()` returns the 48-observation NIST StRD silver atomic-weight balanced one-way ANOVA benchmark.

     Example: `Vector.length (#groups (nistAtmWtAg ())) = 2` *)
  val nistAtmWtAg : unit -> nist_anova

  (* `anscombe ()` returns all four 11-point Anscombe quartet regression pairs.

     Example: `Vector.length (#quartets (anscombe ())) = 4` *)
  val anscombe : unit -> {quartets : {x : Tensor.f64, y : Tensor.f64} vector}

  (* `lungSurvival ()` returns the 228-patient NCCTG advanced lung cancer survival dataset (`event = 1` dead, `0` censored).

     Example: `Tensor.shape (#time (lungSurvival ())) = [228]` *)
  val lungSurvival : unit -> {
    time : Tensor.f64,
    event : Tensor.i64,
    age : Tensor.f64,
    sex : Tensor.i64,
    phEcog : real option vector,
    phKarno : real option vector,
    patKarno : real option vector,
    mealCal : real option vector,
    wtLoss : real option vector
  }

  (* `veteranSurvival ()` returns the 137-patient VA lung cancer clinical trial survival dataset (`event = 1` dead, `0` censored).

     Example: `Tensor.shape (#time (veteranSurvival ())) = [137]` *)
  val veteranSurvival : unit -> {
    trt : Tensor.i64,
    celltype : string vector,
    time : Tensor.f64,
    event : Tensor.i64,
    karno : Tensor.f64,
    diagtime : Tensor.f64,
    age : Tensor.f64,
    prior : Tensor.i64
  }

  (* `airPassengers ()` returns the 144 monthly Box-Jenkins airline passenger totals (`1949`--`1960`, `freq = 12`).

     Example: `Tensor.shape (#values (airPassengers ())) = [144]` *)
  val airPassengers : unit -> {values : Tensor.f64, startYear : int, freq : int}

  (* `nileFlow ()` returns the 100 annual Aswan Nile river flow measurements (`1871`--`1970`).

     Example: `Tensor.shape (#values (nileFlow ())) = [100]` *)
  val nileFlow : unit -> {values : Tensor.f64, startYear : int}

  (* `eightSchools ()` returns Rubin's (1981) SAT coaching hierarchical meta-analysis dataset (`8` schools).

     Example: `Tensor.shape (#y (eightSchools ())) = [8]` *)
  val eightSchools : unit -> {y : Tensor.f64, sigma : Tensor.f64, names : string vector}

  (* `radonSubset ()` returns a 50-observation, 10-county Minnesota hierarchical radon subset.

     Example: `Tensor.shape (#logRadon (radonSubset ())) = [50]` *)
  val radonSubset : unit -> {
    logRadon : Tensor.f64,
    floor : Tensor.f64,
    uranium : Tensor.f64,
    countyIdx : Tensor.i64,
    countyNames : string vector
  }

  (* `makeLinearInference spec` generates a correlated Gaussian linear-model dataset with true `beta` and noise `sigma`.

     Raises: `StatsError.Error` if dimensions, `noiseStd`, or `colinear` are invalid or exceed limits.

     Example: `Tensor.shape (#x (makeLinearInference {nSamples = 20, nFeatures = 3, noiseStd = 0.5, colinear = 0.2, seed = 0w1})) = [20, 3]` *)
  val makeLinearInference : {
    nSamples : int,
    nFeatures : int,
    noiseStd : real,
    colinear : real,
    seed : Word64.word
  } -> {x : Tensor.f64, y : Tensor.f64, beta : Tensor.f64, sigma : real}

  (* `makeGlmData spec` generates synthetic generalized linear model data for `"gaussian"`, `"binomial"`, `"poisson"`, `"gamma"`, or `"negbin"`.

     Raises: `StatsError.Error` if `family` is unsupported or counts are invalid or exceed limits. *)
  val makeGlmData : {
    family : string,
    nSamples : int,
    nFeatures : int,
    seed : Word64.word
  } -> {x : Tensor.f64, y : Tensor.f64, beta : Tensor.f64, dispersion : real}

  (* `makeMixedData spec` generates balanced hierarchical grouped data with random intercepts and optional random slopes.

     Raises: `StatsError.Error` if group/sample/variance parameters are invalid or exceed limits. *)
  val makeMixedData : {
    nGroups : int,
    nPerGroup : int,
    nFeatures : int,
    randomSlope : bool,
    tau0 : real,
    tau1 : real,
    sigma : real,
    seed : Word64.word
  } -> {x : Tensor.f64, y : Tensor.f64, group : Tensor.i64, beta : Tensor.f64, bTrue : Tensor.f64}

  (* `makeSurvivalData spec` generates right-censored Weibull proportional-hazards survival times and covariates.

     Raises: `StatsError.Error` if dimensions, `censorRate`, or Weibull baseline parameters are invalid or exceed limits. *)
  val makeSurvivalData : {
    nSamples : int,
    nFeatures : int,
    censorRate : real,
    baselineRate : real,
    baselineShape : real,
    seed : Word64.word
  } -> {x : Tensor.f64, time : Tensor.f64, event : Tensor.i64, beta : Tensor.f64}

  (* `makeArimaSeries spec` generates a synthetic `ARIMA(p, d, q)` series with Gaussian innovations.

     Raises: `StatsError.Error` if `n <= 0`, `d < 0`, `sigma <= 0`, orders exceed limits, or AR/MA polynomials are invalid. *)
  val makeArimaSeries : {
    n : int,
    ar : real vector,
    ma : real vector,
    d : int,
    sigma : real,
    mean : real,
    seed : Word64.word
  } -> {y : Tensor.f64, innovations : Tensor.f64}

  (* `makeGarchSeries spec` generates a stationary `GARCH(p, q)` return series and conditional standard deviations.

     Raises: `StatsError.Error` if `n <= 0`, parameters are non-positive/negative, or `sum alpha + sum beta >= 1`. *)
  val makeGarchSeries : {
    n : int,
    omega : real,
    alpha : real vector,
    beta : real vector,
    mu : real,
    seed : Word64.word
  } -> {y : Tensor.f64, sigma : Tensor.f64}

  (* `makeVarSeries spec` generates a stationary `VAR(p)` multivariate time series along with true coefficient matrices and covariance.

     Raises: `StatsError.Error` if `n <= 0`, `nVars <= 0`, `lags <= 0`, or dimensions exceed limits. *)
  val makeVarSeries : {
    n : int,
    nVars : int,
    lags : int,
    seed : Word64.word
  } -> {y : Tensor.f64, coefs : Tensor.f64 list, cov : Tensor.f64}
end
