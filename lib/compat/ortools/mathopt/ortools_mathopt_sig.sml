(* Shallow vendor-isolated Google OR-Tools v10.0 MathOpt compatibility facade.

   Provides a pure immutable handle-passing `MathOpt` model and incremental
   solver API delegating 100% of algebraic modeling, multi-backend dispatch,
   IIS extraction, and `ModelProto`/`ModelUpdateProto`/`SolveResultProto` wire
   codecs to `OptModel`, `OptDispatch`, `OptIis`, and `OptProto`.

   Area: Numerical computing and statistics

   Equivalents: Google OR-Tools v10.0 `ortools/math_opt` (`Model`, `Solve`,
   `NewIncrementalSolver`, `ComputeInfeasibleSubsystem`, `ModelProto`,
   `ModelUpdateProto`, `SolveResultProto`).

   See also: `OPT_MODEL`, `OPT_DISPATCH`, `OPT_IIS`, `OPT_PROTO`, `ORTOOLS_LINEAR_SOLVER` *)
signature ORTOOLS_MATHOPT =
sig
  (* ---- Types ---- *)

  (* Pure immutable MathOpt optimization model backed directly by `OptModel.t`. *)
  type model

  (* Immutable incremental MathOpt solver session backed by `OptDispatch.session`. *)
  type incremental_solver

  (* 0-based stable decision variable identifier. *)
  type var_id = int

  (* 0-based stable constraint identifier within its constraint family. *)
  type con_id = int

  (* Solver termination outcome replicated from `OptLp.status`. *)
  datatype status = datatype OptLp.status

  (* Optimization direction replicated from `OptLp.sense`. *)
  datatype sense = datatype OptLp.sense

  (* Integrality kind replicated from `OptMilp.var_kind`. *)
  datatype var_kind = datatype OptMilp.var_kind

  (* Second-order cone geometry replicated from `OptModel.soc_kind`. *)
  datatype soc_kind = datatype OptModel.soc_kind

  (* Incremental model edit replicated from `OptModel.model_edit`. *)
  datatype model_edit = datatype OptModel.model_edit

  (* Variable bound side in an IIS replicated from `OptIis.bound_side`. *)
  datatype bound_side = datatype OptIis.bound_side

  (* Solver callback event replicated from `OptMilp.callback_event`. *)
  datatype callback_event = datatype OptMilp.callback_event

  (* Solver callback action replicated from `OptMilp.callback_action`. *)
  datatype callback_action = datatype OptMilp.callback_action

  (* OR-Tools MathOpt solver backend selector mapped onto `OptDispatch.backend`. *)
  datatype solver_type =
      Auto        (* Automatic classification and backend selection (`OptDispatch.BackendAuto`). *)
    | Glop        (* Revised simplex LP solver (`OptDispatch.BackendGlop`). *)
    | Pdlp        (* Matrix-free first-order PDLP solver (`OptDispatch.BackendPdlp`). *)
    | CpSat       (* LCG CP-SAT solver with native indicators (`OptDispatch.BackendCpSat`). *)
    | Highs       (* HiGHS-compatible LP/MILP branch-and-cut solver (`OptDispatch.BackendMilp`). *)
    | Gscip       (* SCIP-compatible LP/MILP branch-and-cut solver (`OptDispatch.BackendMilp`). *)
    | Milp        (* Native branch-and-cut MILP solver (`OptDispatch.BackendMilp`). *)
    | MinCostFlow (* Exact integer min-cost network flow LP solver (`OptDispatch.BackendMinCostFlow`). *)
    | Ipm         (* Mehrotra interior-point LP solver (`OptDispatch.BackendIpm`). *)
    | Bop         (* Pure 0-1 linear binary portfolio optimizer (`OptDispatch.BackendBop`). *)
    | Qp          (* Convex/indefinite QP solver (`OptDispatch.BackendQp`). *)
    | Socp        (* Second-order cone and QCQP solver (`OptDispatch.BackendSocp`). *)
    | Sdp         (* Semidefinite and BMI-SDP solver (`OptDispatch.BackendSdp`). *)
    | Nlp         (* Smooth nonlinear programming solver (`OptDispatch.BackendNlp`). *)
    | Minlp       (* Mixed-integer nonlinear and MIQP solver (`OptDispatch.BackendMinlp`). *)

  (* MathOpt solve parameters forwarded to `OptDispatch.options`. *)
  type solve_params = {
    limits : OptLimits.t,                                       (* Pre-allocation and iteration bounds for `lib/math/opt`. *)
    cpLimits : CpSatLimits.t,                                   (* Resource and search ceilings for `CpSolver` and `Bop`. *)
    maxTimeSteps : int,                                         (* Maximum solver iterations or IIS checks (`> 0`). *)
    maxConflicts : int,                                         (* Maximum CDCL/LCG conflicts for CP-SAT and BOP (`> 0`). *)
    scaleFactor : int,                                          (* Integer scaling factor for fractional CP-SAT/MCF terms (`> 0`). *)
    enableNetworkDetection : bool,                              (* Enable automatic network-flow LP detection under `Auto`. *)
    callback : (callback_event -> callback_action) option       (* Optional pure functional MIP/LP solver callback. *)
  }

  (* Unified MathOpt solve result (`OptModel.solution`). *)
  type solve_result = OptModel.solution

  (* Certified infeasible subsystem result (`OptIis.iis`). *)
  type iis_result = OptIis.iis

  (* Default MathOpt solve parameters matching `OptDispatch.defaultOptions`. *)
  val defaultSolveParams : solve_params

  (* `solverTypeToString st` returns the canonical uppercase MathOpt name of `st`. *)
  val solverTypeToString : solver_type -> string

  (* ---- Immutable Model Construction ---- *)

  (* `empty ()` creates an empty minimization MathOpt `model` with zero variables. *)
  val empty : unit -> model

  (* `withName (name, m)` returns a copy of `m` with model name set to `name`. *)
  val withName : string * model -> model

  (* `numVariables m` returns the number of decision variables in `m`. *)
  val numVariables : model -> int

  (* `numLinearConstraints m` returns the number of linear constraints in `m`. *)
  val numLinearConstraints : model -> int

  (* `addContinuousVariable {name, lower, upper} m` appends a continuous variable and returns `(varId, m')`.

     Raises: `OptError.Error` (`InvalidModel`, `NonFiniteInput`, or `LimitExceeded`). *)
  val addContinuousVariable : {name : string, lower : real, upper : real} -> model -> var_id * model

  (* `addIntegerVariable {name, lower, upper} m` appends an integer variable and returns `(varId, m')`.

     Raises: `OptError.Error` (`InvalidModel`, `NonFiniteInput`, or `LimitExceeded`). *)
  val addIntegerVariable : {name : string, lower : real, upper : real} -> model -> var_id * model

  (* `addBinaryVariable name m` appends a binary variable with bounds `[0, 1]` and returns `(varId, m')`.

     Raises: `OptError.Error` (`LimitExceeded`) if variable count exceeds `maxVars`. *)
  val addBinaryVariable : string -> model -> var_id * model

  (* `addLinearConstraint spec m` appends a two-sided linear constraint and returns `(conId, m')`.

     Raises: `OptError.Error` (`ShapeMismatch`, `InvalidModel`, `NonFiniteInput`, or `LimitExceeded`). *)
  val addLinearConstraint : {
    name : string,
    coeffs : (var_id * real) list,
    lower : real,
    upper : real
  } -> model -> con_id * model

  (* `addQuadraticConstraint spec m` appends a quadratic constraint and returns `(conId, m')`.

     Raises: `OptError.Error` (`ShapeMismatch`, `InvalidModel`, `NonFiniteInput`, or `LimitExceeded`). *)
  val addQuadraticConstraint : {
    name : string,
    q : SparseMat.f64,
    lin : (var_id * real) list,
    lower : real,
    upper : real
  } -> model -> con_id * model

  (* `addSocConstraint spec m` appends a second-order cone constraint and returns `(conId, m')`.

     Raises: `OptError.Error` (`ShapeMismatch`, `InvalidModel`, `NonFiniteInput`, or `LimitExceeded`). *)
  val addSocConstraint : {
    name : string,
    kind : soc_kind,
    a : SparseMat.f64,
    b : RealVector.vector
  } -> model -> con_id * model

  (* `addIndicatorConstraint spec m` appends an indicator constraint and returns `(conId, m')`.

     Raises: `OptError.Error` (`ShapeMismatch`, `InvalidModel`, `NonFiniteInput`, or `LimitExceeded`). *)
  val addIndicatorConstraint : {
    name : string,
    indicatorVar : var_id,
    activateOnZero : bool,
    coeffs : (var_id * real) list,
    lower : real,
    upper : real
  } -> model -> con_id * model

  (* `addSos1Constraint spec m` appends an SOS1 constraint and returns `(conId, m')`.

     Raises: `OptError.Error` (`ShapeMismatch`, `InvalidModel`, `NonFiniteInput`, or `LimitExceeded`). *)
  val addSos1Constraint : {
    name : string,
    vars : var_id vector,
    weights : real vector
  } -> model -> con_id * model

  (* `addSos2Constraint spec m` appends an SOS2 constraint and returns `(conId, m')`.

     Raises: `OptError.Error` (`ShapeMismatch`, `InvalidModel`, `NonFiniteInput`, or `LimitExceeded`). *)
  val addSos2Constraint : {
    name : string,
    vars : var_id vector,
    weights : real vector
  } -> model -> con_id * model

  (* `minimize {coeffs, offset} m` sets the primary linear minimization objective on `m`.

     Raises: `OptError.Error` (`ShapeMismatch` or `NonFiniteInput`). *)
  val minimize : {coeffs : (var_id * real) list, offset : real} -> model -> model

  (* `maximize {coeffs, offset} m` sets the primary linear maximization objective on `m`.

     Raises: `OptError.Error` (`ShapeMismatch` or `NonFiniteInput`). *)
  val maximize : {coeffs : (var_id * real) list, offset : real} -> model -> model

  (* `setQuadraticObjective q m` attaches symmetric `[n, n]` quadratic Hessian `q` (`0.5 x^T q x`) to `m`.

     Raises: `OptError.Error` (`ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`). *)
  val setQuadraticObjective : SparseMat.f64 -> model -> model

  (* `addAuxiliaryObjective obj m` appends a prioritized auxiliary objective for lexicographic solving.

     Raises: `OptError.Error` (`ShapeMismatch`, `InvalidModel`, or `NonFiniteInput`). *)
  val addAuxiliaryObjective : OptModel.aux_objective -> model -> model

  (* `setWarmStart hint m` attaches a primal solution hint and optional simplex basis to `m`.

     Raises: `OptError.Error` (`ShapeMismatch` or `NonFiniteInput`). *)
  val setWarmStart : OptModel.warm_hint -> model -> model

  (* `applyEdits edits m` applies incremental `edits` to `m` via `OptModel.applyEdits`.

     Raises: `OptError.Error` (`ShapeMismatch`, `InvalidModel`, `NonFiniteInput`, or `LimitExceeded`). *)
  val applyEdits : model_edit list -> model -> model

  (* ---- Solving, Incremental Sessions & IIS ---- *)

  (* `solve solverType params m` solves `m` on the backend selected by `solverType` via `OptDispatch.solve`.

     Equivalents: Google OR-Tools `MathOpt` (`Solve`).

     Raises: `OptError.Error` (`InvalidConfig`, `UnsupportedProblemClass`, `InvalidModel`, or `LimitExceeded`). *)
  val solve : solver_type -> solve_params -> model -> solve_result

  (* `newIncrementalSolver solverType params m` creates an immutable incremental solver session via `OptDispatch.newSession`.

     Equivalents: Google OR-Tools `MathOpt` (`NewIncrementalSolver`).

     Raises: `OptError.Error` (`InvalidConfig` or `LimitExceeded`) if `params` is invalid. *)
  val newIncrementalSolver : solver_type -> solve_params -> model -> incremental_solver

  (* `solveIncremental sess` solves the session's current model with warm-start reuse via `OptDispatch.solveSession`.

     Raises: `OptError.Error` on model validation, class mismatch, or limit failures. *)
  val solveIncremental : incremental_solver -> solve_result * incremental_solver

  (* `updateAndSolve (edits, sess)` applies `edits` and re-solves with warm-start reuse via `OptDispatch.updateAndSolve`.

     Raises: `OptError.Error` on invalid edits, model validation, class mismatch, or limit failures. *)
  val updateAndSolve : model_edit list * incremental_solver -> solve_result * incremental_solver

  (* `incrementalModel sess` returns the current immutable `model` held inside `sess`. *)
  val incrementalModel : incremental_solver -> model

  (* `computeInfeasibleSubsystem solverType params m` computes a certified IIS via `OptDispatch.computeIis`.

     Equivalents: Google OR-Tools `MathOpt` (`ComputeInfeasibleSubsystem`).

     Raises: `OptError.Error` (`InvalidConfig`, `UnsupportedProblemClass`, or `LimitExceeded`). *)
  val computeInfeasibleSubsystem : solver_type -> solve_params -> model -> iis_result

  (* ---- Protobuf Wire Codecs & Layer 1 Conversions ---- *)

  (* `exportModelProto m` encodes `m` as an OR-Tools MathOpt `ModelProto` via `OptProto.encodeMathOptModel`.

     Raises: `OptError.Error` (`UnsupportedProblemClass` or `NonFiniteInput`). *)
  val exportModelProto : model -> Word8Vector.vector

  (* `importModelProto lim bytes` decodes a MathOpt `ModelProto` payload into a `model` via `OptProto.decodeMathOptModel`.

     Raises: `OptError.Error` (`CodecError`, `LimitExceeded`, `InvalidModel`, `UnsupportedProblemClass`, or `NonFiniteInput`). *)
  val importModelProto : OptLimits.t -> Word8Vector.vector -> model

  (* `exportUpdateProto (baseModel, edits)` encodes `edits` as a MathOpt `ModelUpdateProto` via `OptProto.encodeMathOptUpdate`.

     Raises: `OptError.Error` (`ShapeMismatch`, `InvalidModel`, or `NonFiniteInput`). *)
  val exportUpdateProto : model * model_edit list -> Word8Vector.vector

  (* `importUpdateProto lim baseModel bytes` decodes a MathOpt `ModelUpdateProto` via `OptProto.decodeMathOptUpdate`.

     Raises: `OptError.Error` (`CodecError`, `LimitExceeded`, `InvalidModel`, `UnsupportedProblemClass`, or `NonFiniteInput`). *)
  val importUpdateProto : OptLimits.t -> model -> Word8Vector.vector -> model_edit list

  (* `exportResultProto res` encodes `res` as a MathOpt `SolveResultProto` via `OptProto.encodeMathOptResult`.

     Raises: `OptError.Error` (`InvalidModel` or `NonFiniteInput`). *)
  val exportResultProto : solve_result -> Word8Vector.vector

  (* `importResultProto lim m bytes` decodes a MathOpt `SolveResultProto` aligned with `m` via `OptProto.decodeMathOptResult`.

     Raises: `OptError.Error` (`CodecError`, `LimitExceeded`, `ShapeMismatch`, or `NonFiniteInput`). *)
  val importResultProto : OptLimits.t -> model -> Word8Vector.vector -> solve_result

  (* `exportIisProto iis` encodes `iis` as a MathOpt `ComputeInfeasibleSubsystemResultProto` via `OptProto.encodeMathOptIis`.

     Raises: `OptError.Error` (`InvalidModel`) if any ID in `iis` is negative. *)
  val exportIisProto : iis_result -> Word8Vector.vector

  (* `importIisProto lim bytes` decodes a MathOpt `ComputeInfeasibleSubsystemResultProto` via `OptProto.decodeMathOptIis`.

     Raises: `OptError.Error` (`CodecError` or `LimitExceeded`). *)
  val importIisProto : OptLimits.t -> Word8Vector.vector -> iis_result

  (* `toOptModel m` returns the underlying Layer 1 `OptModel.t` of `m`. *)
  val toOptModel : model -> OptModel.t

  (* `fromOptModel m` wraps a Layer 1 `OptModel.t` as an immutable MathOpt `model`. *)
  val fromOptModel : OptModel.t -> model
end
