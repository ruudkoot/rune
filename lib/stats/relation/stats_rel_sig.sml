(* Relational DataFrame bridge between `lib/relation` (`Rel.t`),
   `lib/calendar` (`CalendarSeries`), and `lib/stats`: Wilkinson formula
   materialization, chronological time-series extraction, formula-driven
   model wrappers, and `broom`-style `tidy`, `glance`, and `augment` tables.

   External equivalents: R `stats::model.matrix` + `broom::{tidy,glance,augment}`,
   Python patsy / formulaic on pandas DataFrame, Julia StatsModels.jl.

   Area: Mathematics, time, and finance *)
signature STATS_REL =
sig
  (* ---- Missing-Value Policy ---- *)

  (* Missing-value handling policy for formula materialization and extraction. *)
  datatype na_action =
      DropNa (* Drop rows with missing (`NULL`) or `NaN` entries in any referenced column. *)
    | FailNa (* Raise `StatsError.Error` when any referenced column contains missing or `NaN` entries. *)

  (* ---- Formula Materialization & Specialized Extractors ---- *)

  (* `modelMatrix spec rel` materializes a Wilkinson formula over `rel` into response, design matrix, and offset tensors.

     Supports numeric (`KInt`, `KInt64`, `KReal`, `KBool`) and categorical
     (`KString`) columns, `StatsFormula.contrast_kind`, interactions (`:`, `*`,
     `/`, `^`), `- 1` / `+ 0`, `.`, `poly`, `bs`, `ns`, `I`, and `offset`, using
     a zero-copy `RelCol.toRealVector` fast path where applicable.

     Raises: `StatsError.Error` on missing columns, invalid formulas, empty data, non-finite inputs, or resource limit violations.

     Example: `let val r = Rel.fromColumns [RelCol.fromList (RelCol.real "y") [1.0, 2.0, 3.0], RelCol.fromList (RelCol.real "x") [0.0, 1.0, 2.0]] val mm = modelMatrix {formula = StatsFormula.parse "y ~ x", contrasts = [], naAction = DropNa} r in Tensor.shape (#x mm) = [3, 2] end` *)
  val modelMatrix : {
    formula : StatsFormula.formula,
    contrasts : (string * StatsFormula.contrast_kind) list,
    naAction : na_action
  } -> Rel.t -> {
    y : Tensor.f64 option,
    x : Tensor.f64,
    offset : Tensor.f64 option,
    featureNames : string vector,
    keptRows : Tensor.i64
  }

  (* `mixedModelData spec rel` extracts fixed-effect and `lme4`-style random-effect design inputs from `rel`.

     Raises: `StatsError.Error` on missing columns, invalid formulas, missing data, or limit violations. *)
  val mixedModelData : {
    formula : StatsFormula.formula,
    contrasts : (string * StatsFormula.contrast_kind) list,
    naAction : na_action
  } -> Rel.t -> {
    y : Tensor.f64 option,
    x : Tensor.f64,
    offset : Tensor.f64 option,
    random : MixedEffects.random_spec list,
    featureNames : string vector,
    keptRows : Tensor.i64
  }

  (* `survivalData spec rel` extracts survival times, event indicators, and covariate matrix from `rel`.

     Requires a `Surv(time, event)` or `Surv(start, stop, event)` formula left-hand side.

     Raises: `StatsError.Error` on missing `Surv(...)` LHS, missing columns, empty data, or non-finite inputs. *)
  val survivalData : {
    formula : StatsFormula.formula,
    contrasts : (string * StatsFormula.contrast_kind) list,
    naAction : na_action
  } -> Rel.t -> {
    startTime : Tensor.f64 option,
    time : Tensor.f64,
    event : Tensor.i64,
    x : Tensor.f64,
    offset : Tensor.f64 option,
    featureNames : string vector,
    keptRows : Tensor.i64
  }

  (* `panelData spec rel` extracts panel response, regressors, entity IDs, and optional time IDs from `rel`.

     Raises: `StatsError.Error` on missing columns, invalid formulas, empty data, or non-finite inputs. *)
  val panelData : {
    formula : StatsFormula.formula,
    entityCol : string,
    timeCol : string option,
    contrasts : (string * StatsFormula.contrast_kind) list,
    naAction : na_action
  } -> Rel.t -> {
    y : Tensor.f64 option,
    x : Tensor.f64,
    entityIds : Tensor.i64,
    timeIds : Tensor.i64 option,
    entityLabels : string vector,
    featureNames : string vector,
    keptRows : Tensor.i64
  }

  (* `timeSeriesColumn spec rel` orders `valueCol` by a `KDate`, `KInstant`, `KInt`, `KInt64`, or `KReal` column.

     For `KDate` and `KInstant` time columns, also returns a chronologically
     ordered `real CalendarSeries.timed vector` for calendar resampling.

     Raises: `StatsError.Error` on missing columns, unsupported time column kind, empty data, or non-finite inputs. *)
  val timeSeriesColumn : {
    timeCol : string,
    valueCol : string,
    naAction : na_action
  } -> Rel.t -> {
    values : Tensor.f64,
    order : Tensor.i64,
    timed : real CalendarSeries.timed vector option
  }

  (* `fromCalendarTimed cols xs` builds a `Rel.t` with `KDate` and `KReal` columns from `CalendarSeries.timed` observations.

     Raises: `StatsError.Error` on duplicate column names or non-finite values. *)
  val fromCalendarTimed : {
    dateCol : string,
    valueCol : string
  } -> real CalendarSeries.timed vector -> Rel.t

  (* ---- Formula-Driven Model Wrappers ---- *)

  (* `lmRel spec rel` fits an OLS or WLS linear model specified by `#formula spec` over `rel`.

     Raises: `StatsError.Error` on missing response, invalid formula/weights, or estimation failure. *)
  val lmRel : {
    formula : StatsFormula.formula,
    contrasts : (string * StatsFormula.contrast_kind) list,
    naAction : na_action,
    weights : string option,
    covType : Regression.cov_type,
    alpha : real
  } -> Rel.t -> Regression.ols_fit

  (* `glmRel spec rel` fits a generalized linear model specified by `#formula spec` over `rel`.

     Raises: `StatsError.Error` on missing response, invalid family/link/trials/weights, or estimation failure. *)
  val glmRel : {
    formula : StatsFormula.formula,
    family : Glm.family,
    link : Glm.link,
    contrasts : (string * StatsFormula.contrast_kind) list,
    naAction : na_action,
    trials : string option,
    weights : string option,
    covType : Regression.cov_type,
    maxIter : int,
    tol : real,
    alpha : real
  } -> Rel.t -> Glm.glm_fit

  (* `gamRel spec rel` fits a penalized spline generalized additive model specified by `#formula spec` over `rel`.

     Raises: `StatsError.Error` on missing response, absent smooth terms, invalid columns, or estimation failure. *)
  val gamRel : {
    formula : StatsFormula.formula,
    family : Glm.family,
    link : Glm.link,
    contrasts : (string * StatsFormula.contrast_kind) list,
    naAction : na_action,
    weights : string option,
    criterion : Gam.criterion,
    maxIter : int,
    tol : real,
    alpha : real
  } -> Rel.t -> Gam.gam_fit

  (* `lmerRel spec rel` fits a linear mixed-effects model specified by `#formula spec` over `rel`.

     Raises: `StatsError.Error` on missing response or random-effect terms, invalid data, or estimation failure. *)
  val lmerRel : {
    formula : StatsFormula.formula,
    contrasts : (string * StatsFormula.contrast_kind) list,
    naAction : na_action,
    reml : bool,
    weights : string option,
    maxIter : int,
    tol : real,
    alpha : real
  } -> Rel.t -> MixedEffects.lmer_fit

  (* `glmerRel spec rel` fits a generalized linear mixed-effects model specified by `#formula spec` over `rel`.

     Raises: `StatsError.Error` on missing response or random-effect terms, invalid options, or estimation failure. *)
  val glmerRel : {
    formula : StatsFormula.formula,
    family : Glm.family,
    link : Glm.link,
    nAgq : int,
    contrasts : (string * StatsFormula.contrast_kind) list,
    naAction : na_action,
    trials : string option,
    weights : string option,
    maxIter : int,
    tol : real,
    alpha : real
  } -> Rel.t -> MixedEffects.glmer_fit

  (* `coxPhRel spec rel` fits a Cox proportional hazards model specified by `Surv(...)` formula `#formula spec`.

     Raises: `StatsError.Error` on invalid `Surv(...)` formula, zero covariates, invalid options, or estimation failure. *)
  val coxPhRel : {
    formula : StatsFormula.formula,
    contrasts : (string * StatsFormula.contrast_kind) list,
    naAction : na_action,
    strata : string option,
    weights : string option,
    cluster : string option,
    robust : bool,
    tieMethod : Survival.tie_method,
    ridge : real,
    alpha : real,
    maxIter : int,
    tol : real
  } -> Rel.t -> Survival.cox_fit

  (* `kmRel spec rel` fits overall or group-stratified Kaplan-Meier survival curves from `Surv(...)` formula `#formula spec`.

     Raises: `StatsError.Error` on invalid `Surv(...)` formula, invalid options, or empty strata. *)
  val kmRel : {
    formula : StatsFormula.formula,
    naAction : na_action,
    weights : string option,
    confLevel : real
  } -> Rel.t -> (string * Survival.km_fit) vector

  (* ---- `broom`-Style Tidy Coefficient Tables ---- *)

  (* `tidyOls fit` converts OLS regression coefficients and inference statistics into a typed `Rel.t` table. *)
  val tidyOls : Regression.ols_fit -> Rel.t

  (* `tidyGlm fit` converts GLM coefficients and inference statistics into a typed `Rel.t` table. *)
  val tidyGlm : Glm.glm_fit -> Rel.t

  (* `tidyGam fit` converts GAM parametric and smooth term summaries into a typed `Rel.t` table. *)
  val tidyGam : Gam.gam_fit -> Rel.t

  (* `tidyLmer dfMethod fit` converts mixed-model fixed effects and variance components into a typed `Rel.t` table.

     Raises: `StatsError.Error` if degrees-of-freedom covariance computation fails. *)
  val tidyLmer : MixedEffects.df_method -> MixedEffects.lmer_fit -> Rel.t

  (* `tidyCoxPh fit` converts Cox PH log-hazard coefficients and hazard ratios into a typed `Rel.t` table. *)
  val tidyCoxPh : Survival.cox_fit -> Rel.t

  (* `tidyAft fit` converts parametric AFT coefficients and inference statistics into a typed `Rel.t` table. *)
  val tidyAft : Survival.aft_fit -> Rel.t

  (* `tidyArima fit` converts ARIMA parameter estimates and standard errors into a typed `Rel.t` table. *)
  val tidyArima : TimeSeries.arima_fit -> Rel.t

  (* `tidyGarch fit` converts GARCH parameter estimates, classical SEs, and QML SEs into a typed `Rel.t` table. *)
  val tidyGarch : TimeSeries.garch_fit -> Rel.t

  (* `tidyMcmc opts idata` summarizes posterior MCMC draws into a typed `Rel.t` table with HDI, ESS, and split-R-hat.

     Raises: `StatsError.Error` if `hdiProb` is outside `(0, 1)` or `idata` has invalid draws. *)
  val tidyMcmc : {hdiProb : real} -> Mcmc.inference_data -> Rel.t

  (* ---- `broom`-Style Glance Model Summaries ---- *)

  (* `glanceOls fit` returns a single-row `Rel.t` summary of OLS goodness-of-fit and information criteria. *)
  val glanceOls : Regression.ols_fit -> Rel.t

  (* `glanceGlm fit` returns a single-row `Rel.t` summary of GLM deviance, dispersion, and information criteria. *)
  val glanceGlm : Glm.glm_fit -> Rel.t

  (* `glanceGam fit` returns a single-row `Rel.t` summary of GAM effective df, deviance, and REML/GCV scores. *)
  val glanceGam : Gam.gam_fit -> Rel.t

  (* `glanceLmer fit` returns a single-row `Rel.t` summary of mixed-model REML/ML criterion and dimensions. *)
  val glanceLmer : MixedEffects.lmer_fit -> Rel.t

  (* `glanceCoxPh fit` returns a single-row `Rel.t` summary of Cox PH likelihood tests and concordance. *)
  val glanceCoxPh : Survival.cox_fit -> Rel.t

  (* `glanceAft fit` returns a single-row `Rel.t` summary of parametric AFT scale, likelihood, and criteria. *)
  val glanceAft : Survival.aft_fit -> Rel.t

  (* `glanceArima fit` returns a single-row `Rel.t` summary of ARIMA orders, variance, and information criteria. *)
  val glanceArima : TimeSeries.arima_fit -> Rel.t

  (* `glanceGarch fit` returns a single-row `Rel.t` summary of GARCH orders, persistence, and information criteria. *)
  val glanceGarch : TimeSeries.garch_fit -> Rel.t

  (* ---- `broom`-Style Augment Observation Columns ---- *)

  (* `augmentOls fit rel` attaches `.fitted`, `.resid`, and influence columns onto `rel`.

     Raises: `StatsError.Error` on row count mismatch. *)
  val augmentOls : Regression.ols_fit -> Rel.t -> Rel.t

  (* `augmentGlm fit rel` attaches `.resid`, `.pearson_resid`, `.deviance_resid`, and `.working_resid` onto `rel`.

     Raises: `StatsError.Error` on row count mismatch. *)
  val augmentGlm : Glm.glm_fit -> Rel.t -> Rel.t

  (* `augmentLmer fit rel` attaches conditional `.fitted` and `.resid` columns onto `rel`.

     Raises: `StatsError.Error` on row count mismatch. *)
  val augmentLmer : MixedEffects.lmer_fit -> Rel.t -> Rel.t
end
