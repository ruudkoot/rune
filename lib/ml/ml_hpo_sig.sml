(* Hyperparameter optimization over `MlPipe` specs and `MlSelect` CV splits:
   grid search, random search, successive halving, and GP-surrogate Bayesian
   optimization with `Optimize.lbfgsBTensor` acquisition maximization.

   External equivalents: scikit-learn `GridSearchCV` / `RandomizedSearchCV` /
   `HalvingGridSearchCV` / `HalvingRandomSearchCV`, scikit-optimize
   `BayesSearchCV`, Optuna, Julia MLJTuning.jl.

   Area: Machine learning, NLP, and vision *)
signature ML_HPO =
sig
  (* ---- Hyperparameter & Search Space Types ---- *)

  (* Typed scalar hyperparameter value passed to estimator builders. *)
  datatype param_value =
      ParamInt of int     (* Integer-valued hyperparameter. *)
    | ParamReal of real   (* Floating-point hyperparameter. *)
    | ParamBool of bool   (* Boolean hyperparameter flag. *)
    | ParamStr of string  (* String-valued hyperparameter option. *)

  (* Prior distribution or discrete set for a single hyperparameter. *)
  datatype param_dist =
      Choice of param_value list (* Uniform selection from a non-empty list of values. *)
    | IntRange of int * int      (* Uniform integer interval `[lo, hi]` inclusive. *)
    | Uniform of real * real     (* Uniform continuous interval `[lo, hi]`. *)
    | LogUniform of real * real  (* Log-uniform continuous interval `[lo, hi]` with `lo > 0`. *)

  (* Concrete hyperparameter assignment associating parameter names with values. *)
  type param_row = (string * param_value) list

  (* Acquisition function for GP-surrogate Bayesian hyperparameter optimization. *)
  datatype acquisition =
      AcqEi              (* Expected Improvement over the best observed CV score. *)
    | AcqUcb of real     (* Upper Confidence Bound `mean + kappa * std` with `kappa >= 0`. *)
    | AcqPi              (* Probability of Improvement over the best observed CV score. *)

  (* Per-candidate cross-validation summary row ordered or ranked by mean score. *)
  type cv_result_row = {
    params : param_row,
    meanScore : real,
    stdScore : real,
    rank : int
  }

  (* Aggregated result of a hyperparameter search run. *)
  type hpo_result = {
    bestParams : param_row,
    bestScore : real,
    cvResults : cv_result_row list
  }

  (* ---- Exhaustive Grid & Random Search ---- *)

  (* `gridSearchClass spec` exhaustively evaluates every Cartesian combination in `paramGrid` via CV.

     Raises: `MlError.MlError` on invalid `paramGrid`, invalid inputs, invalid `cv`, or estimator failure. *)
  val gridSearchClass : {
    buildEstimator : param_row -> MlPipe.classifier_spec,
    paramGrid : (string * param_value list) list,
    x : Tensor.f64,
    y : Tensor.i64,
    sampleWeight : Tensor.f64 option,
    cv : MlSelect.split_indices vector,
    scorer : MlMetrics.class_scorer
  } -> hpo_result

  (* `gridSearchReg spec` exhaustively evaluates every Cartesian combination in `paramGrid` for regression.

     Raises: `MlError.MlError` on invalid `paramGrid`, invalid inputs, invalid `cv`, or estimator failure. *)
  val gridSearchReg : {
    buildEstimator : param_row -> MlPipe.regressor_spec,
    paramGrid : (string * param_value list) list,
    x : Tensor.f64,
    y : Tensor.f64,
    sampleWeight : Tensor.f64 option,
    cv : MlSelect.split_indices vector,
    scorer : MlMetrics.reg_scorer
  } -> hpo_result

  (* `randomSearchClass spec` samples `nIter` hyperparameter configurations from `paramDists` and scores via CV.

     Raises: `MlError.MlError` on invalid `paramDists`, `nIter < 1`, invalid inputs, or estimator failure. *)
  val randomSearchClass : {
    buildEstimator : param_row -> MlPipe.classifier_spec,
    paramDists : (string * param_dist) list,
    nIter : int,
    x : Tensor.f64,
    y : Tensor.i64,
    sampleWeight : Tensor.f64 option,
    cv : MlSelect.split_indices vector,
    scorer : MlMetrics.class_scorer,
    seed : Word64.word
  } -> hpo_result

  (* `randomSearchReg spec` samples `nIter` hyperparameter configurations from `paramDists` for regression CV.

     Raises: `MlError.MlError` on invalid `paramDists`, `nIter < 1`, invalid inputs, or estimator failure. *)
  val randomSearchReg : {
    buildEstimator : param_row -> MlPipe.regressor_spec,
    paramDists : (string * param_dist) list,
    nIter : int,
    x : Tensor.f64,
    y : Tensor.f64,
    sampleWeight : Tensor.f64 option,
    cv : MlSelect.split_indices vector,
    scorer : MlMetrics.reg_scorer,
    seed : Word64.word
  } -> hpo_result

  (* ---- Successive Halving Search ---- *)

  (* `halvingGridSearchClass spec` runs multi-fidelity successive halving over `paramGrid` for classification.

     Raises: `MlError.MlError` on invalid `paramGrid`, `factor <= 1.0`, `minResources`, or estimator failure. *)
  val halvingGridSearchClass : {
    buildEstimator : param_row -> MlPipe.classifier_spec,
    paramGrid : (string * param_value list) list,
    x : Tensor.f64,
    y : Tensor.i64,
    sampleWeight : Tensor.f64 option,
    cv : MlSelect.split_indices vector,
    scorer : MlMetrics.class_scorer,
    factor : real,
    minResources : int option,
    seed : Word64.word
  } -> hpo_result

  (* `halvingRandomSearchClass spec` runs successive halving over `nCandidates` sampled from `paramDists`.

     Raises: `MlError.MlError` on invalid `paramDists`, `nCandidates < 1`, `factor <= 1.0`, or estimator failure. *)
  val halvingRandomSearchClass : {
    buildEstimator : param_row -> MlPipe.classifier_spec,
    paramDists : (string * param_dist) list,
    nCandidates : int,
    x : Tensor.f64,
    y : Tensor.i64,
    sampleWeight : Tensor.f64 option,
    cv : MlSelect.split_indices vector,
    scorer : MlMetrics.class_scorer,
    factor : real,
    minResources : int option,
    seed : Word64.word
  } -> hpo_result

  (* `halvingGridSearchReg spec` runs multi-fidelity successive halving over `paramGrid` for regression.

     Raises: `MlError.MlError` on invalid `paramGrid`, `factor <= 1.0`, `minResources`, or estimator failure. *)
  val halvingGridSearchReg : {
    buildEstimator : param_row -> MlPipe.regressor_spec,
    paramGrid : (string * param_value list) list,
    x : Tensor.f64,
    y : Tensor.f64,
    sampleWeight : Tensor.f64 option,
    cv : MlSelect.split_indices vector,
    scorer : MlMetrics.reg_scorer,
    factor : real,
    minResources : int option,
    seed : Word64.word
  } -> hpo_result

  (* `halvingRandomSearchReg spec` runs successive halving over `nCandidates` sampled from `paramDists` for regression.

     Raises: `MlError.MlError` on invalid `paramDists`, `nCandidates < 1`, `factor <= 1.0`, or estimator failure. *)
  val halvingRandomSearchReg : {
    buildEstimator : param_row -> MlPipe.regressor_spec,
    paramDists : (string * param_dist) list,
    nCandidates : int,
    x : Tensor.f64,
    y : Tensor.f64,
    sampleWeight : Tensor.f64 option,
    cv : MlSelect.split_indices vector,
    scorer : MlMetrics.reg_scorer,
    factor : real,
    minResources : int option,
    seed : Word64.word
  } -> hpo_result

  (* ---- Gaussian-Process Surrogate Bayesian Optimization ---- *)

  (* `bayesSearchClass spec` optimizes classification hyperparameters using a Matern-5/2 ARD GP surrogate.

     Encodes parameters in `[0, 1]^d` and maximizes `acq` via Sobol/random candidates and `Optimize.lbfgsBTensor`.

     Raises: `MlError.MlError` on invalid `paramDists`, `nIter < 1`, `nInitialPoints < 1`, negative UCB `kappa`, or fit failure. *)
  val bayesSearchClass : {
    buildEstimator : param_row -> MlPipe.classifier_spec,
    paramDists : (string * param_dist) list,
    nIter : int,
    nInitialPoints : int,
    acq : acquisition,
    x : Tensor.f64,
    y : Tensor.i64,
    sampleWeight : Tensor.f64 option,
    cv : MlSelect.split_indices vector,
    scorer : MlMetrics.class_scorer,
    seed : Word64.word
  } -> hpo_result

  (* `bayesSearchReg spec` optimizes regression hyperparameters using a Matern-5/2 ARD GP surrogate.

     Encodes parameters in `[0, 1]^d` and maximizes `acq` via Sobol/random candidates and `Optimize.lbfgsBTensor`.

     Raises: `MlError.MlError` on invalid `paramDists`, `nIter < 1`, `nInitialPoints < 1`, negative UCB `kappa`, or fit failure. *)
  val bayesSearchReg : {
    buildEstimator : param_row -> MlPipe.regressor_spec,
    paramDists : (string * param_dist) list,
    nIter : int,
    nInitialPoints : int,
    acq : acquisition,
    x : Tensor.f64,
    y : Tensor.f64,
    sampleWeight : Tensor.f64 option,
    cv : MlSelect.split_indices vector,
    scorer : MlMetrics.reg_scorer,
    seed : Word64.word
  } -> hpo_result
end
