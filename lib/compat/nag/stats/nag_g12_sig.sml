(* NAG Mark 31.1 Chapter `G12` compatibility facade: actuarial life tables,
   Kaplan-Meier, Nelson-Aalen, Turnbull EM, Aalen-Johansen, log-rank tests,
   Cox proportional hazards, Fine-Gray, and parametric AFT survival models.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `G12` (`g12aa`, `g12ab`, `g12ac`, `g12ad`,
   `g12ba`, `g12za`); `Survival`. *)
signature NAG_G12 =
sig
  (* `g12aa spec` tabulates raw survival data into an actuarial life table (`Survival.lifeTable`).

     Equivalents: NAG `g12aa` (`nag_surviv_life_table`). *)
  val g12aa : {
    time : Tensor.f64,
    event : Tensor.i64,
    breaks : RealVector.vector,
    confLevel : real
  } -> Survival.life_table_fit

  (* `nag_surviv_life_table spec` constructs an actuarial life table from raw data (`g12aa`). *)
  val nag_surviv_life_table : {
    time : Tensor.f64,
    event : Tensor.i64,
    breaks : RealVector.vector,
    confLevel : real
  } -> Survival.life_table_fit

  (* `g12ab spec` constructs an actuarial life table from interval counts (`Survival.lifeTableFromCounts`).

     Equivalents: NAG `g12aa` (`nag_surviv_life_table_counts`). *)
  val g12ab : {
    breaks : RealVector.vector,
    nEnter0 : real,
    nWithdraw : RealVector.vector,
    nDeath : RealVector.vector,
    confLevel : real
  } -> Survival.life_table_fit

  (* `nag_surviv_life_table_counts spec` constructs a life table from grouped counts (`g12ab`). *)
  val nag_surviv_life_table_counts : {
    breaks : RealVector.vector,
    nEnter0 : real,
    nWithdraw : RealVector.vector,
    nDeath : RealVector.vector,
    confLevel : real
  } -> Survival.life_table_fit

  (* `g12ac spec` computes the Kaplan-Meier survival curve estimator (`Survival.kaplanMeier`).

     Equivalents: NAG `g12aa`/`g12ac` (`nag_surviv_kaplan_meier`). *)
  val g12ac : {
    time : Tensor.f64,
    event : Tensor.i64,
    entry : Tensor.f64 option,
    weights : Tensor.f64 option,
    confLevel : real
  } -> Survival.km_fit

  (* `nag_surviv_kaplan_meier spec` computes the Kaplan-Meier estimator (`g12ac`). *)
  val nag_surviv_kaplan_meier : {
    time : Tensor.f64,
    event : Tensor.i64,
    entry : Tensor.f64 option,
    weights : Tensor.f64 option,
    confLevel : real
  } -> Survival.km_fit

  (* `g12ad spec` computes the Nelson-Aalen cumulative hazard estimator (`Survival.nelsonAalen`). *)
  val g12ad : {
    time : Tensor.f64,
    event : Tensor.i64,
    entry : Tensor.f64 option,
    weights : Tensor.f64 option,
    confLevel : real
  } -> Survival.nelson_aalen_fit

  (* `nag_surviv_nelson_aalen spec` computes the Nelson-Aalen estimator (`g12ad`). *)
  val nag_surviv_nelson_aalen : {
    time : Tensor.f64,
    event : Tensor.i64,
    entry : Tensor.f64 option,
    weights : Tensor.f64 option,
    confLevel : real
  } -> Survival.nelson_aalen_fit

  (* `g12ae spec` tests multi-group survival curve equality via weighted log-rank tests (`Survival.survDiff`). *)
  val g12ae : {
    time : Tensor.f64,
    event : Tensor.i64,
    group : Tensor.i64,
    strata : Tensor.i64 option,
    weight : Survival.diff_weight
  } -> Survival.surv_diff_result

  (* `nag_surviv_logrank spec` performs a weighted log-rank survival test (`g12ae`). *)
  val nag_surviv_logrank : {
    time : Tensor.f64,
    event : Tensor.i64,
    group : Tensor.i64,
    strata : Tensor.i64 option,
    weight : Survival.diff_weight
  } -> Survival.surv_diff_result

  (* `g12ba spec` fits a Cox proportional hazards regression model (`Survival.fitCoxPh`).

     Equivalents: NAG `g12ba` (`nag_surviv_cox_model`). *)
  val g12ba : {
    time : Tensor.f64,
    event : Tensor.i64,
    x : Tensor.f64,
    startTime : Tensor.f64 option,
    strata : Tensor.i64 option,
    offset : Tensor.f64 option,
    weights : Tensor.f64 option,
    cluster : Tensor.i64 option,
    robust : bool,
    tieMethod : Survival.tie_method,
    ridge : real,
    featureNames : string vector option,
    alpha : real,
    maxIter : int,
    tol : real
  } -> Survival.cox_fit

  (* `nag_surviv_cox_model spec` fits a Cox proportional hazards model (`g12ba`). *)
  val nag_surviv_cox_model : {
    time : Tensor.f64,
    event : Tensor.i64,
    x : Tensor.f64,
    startTime : Tensor.f64 option,
    strata : Tensor.i64 option,
    offset : Tensor.f64 option,
    weights : Tensor.f64 option,
    cluster : Tensor.i64 option,
    robust : bool,
    tieMethod : Survival.tie_method,
    ridge : real,
    featureNames : string vector option,
    alpha : real,
    maxIter : int,
    tol : real
  } -> Survival.cox_fit

  (* `g12za spec` fits a parametric accelerated failure time (AFT) model (`Survival.fitAft`).

     Equivalents: NAG `g12za` (`nag_surviv_aft_model`). *)
  val g12za : {
    dist : Survival.aft_dist,
    time : Tensor.f64,
    event : Tensor.i64,
    x : Tensor.f64,
    offset : Tensor.f64 option,
    weights : Tensor.f64 option,
    featureNames : string vector option,
    alpha : real,
    maxIter : int,
    tol : real
  } -> Survival.aft_fit

  (* `nag_surviv_aft_model spec` fits a parametric AFT survival model (`g12za`). *)
  val nag_surviv_aft_model : {
    dist : Survival.aft_dist,
    time : Tensor.f64,
    event : Tensor.i64,
    x : Tensor.f64,
    offset : Tensor.f64 option,
    weights : Tensor.f64 option,
    featureNames : string vector option,
    alpha : real,
    maxIter : int,
    tol : real
  } -> Survival.aft_fit
end
