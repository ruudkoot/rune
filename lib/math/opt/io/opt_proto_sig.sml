(* Bounded pure-SML binary Protobuf wire codecs for Google OR-Tools linear,
   mixed-integer, quadratic, conic, Glop, PDLP, and MathOpt messages.

   Matches official OR-Tools v10.0 proto2 and proto3 field numbers, wire types,
   packed repeated encodings, and default semantics for `MPModelProto`,
   `MPModelRequest`, `MPSolutionResponse`, `GlopParameters`,
   `PrimalDualHybridGradientParams`, and MathOpt `ModelProto`,
   `ModelUpdateProto`, `SolveResultProto`, and
   `ComputeInfeasibleSubsystemResultProto`, enforcing `#maxBytes`, `#maxVars`,
   `#maxCons`, and `#maxNnz` of `OptLimits.t` pre-allocation.

   Area: Numerical computing and statistics

   Equivalents: Google OR-Tools v10.0 `ortools/linear_solver/linear_solver.proto`,
   `ortools/glop/parameters.proto`, `ortools/pdlp/solvers.proto`,
   `ortools/math_opt/model.proto`, `ortools/math_opt/model_update.proto`,
   `ortools/math_opt/result.proto`, `ortools/math_opt/solution.proto`,
   `ortools/math_opt/infeasible_subsystem.proto`,
   `ortools/math_opt/sparse_containers.proto`.

   See also: `OPT_IO`, `OPT_MODEL`, `OPT_IIS`, `OPT_LP`, `OPT_PDLP`, `OPT_LIMITS`, `OPT_ERROR`, `PROTO_WIRE` *)
signature OPT_PROTO =
sig
  (* Solver backend selector matching OR-Tools `MPModelRequest::SolverType`. *)
  datatype solver_type =
      SolverGlop  (* `GLOP_LINEAR_PROGRAMMING` (`2`). *)
    | SolverPdlp  (* `PDLP_LINEAR_PROGRAMMING` (`8`). *)
    | SolverSat   (* `SAT_INTEGER_PROGRAMMING` (`14`). *)
    | SolverScip  (* `SCIP_MIXED_INTEGER_PROGRAMMING` (`3`). *)
    | SolverHighs (* `HIGHS_LINEAR_PROGRAMMING` (`15`). *)

  (* ---- MPModelProto & MPModelRequest ---- *)

  (* `encodeMpModel model` encodes an LP, MILP, QP, or MIQP `OptModel.t` as an OR-Tools `MPModelProto` wire payload.

     Encodes variables, bounds, integrality flags, linear objective coefficients,
     objective offset, maximization flag, linear constraints, and optional
     symmetric quadratic objective Hessian (`0.5 x^T Q x` converted to
     `MPQuadraticObjective` terms).

     Raises: `OptError.Error` (`UnsupportedProblemClass` or `NonFiniteInput`). *)
  val encodeMpModel : OptModel.t -> Word8Vector.vector

  (* `decodeMpModel lim bytes` decodes an OR-Tools `MPModelProto` wire payload into `OptModel.t` enforcing `lim`.

     Enforces `#maxBytes`, `#maxVars`, `#maxCons`, and `#maxNnz` of `lim`,
     applies proto2 defaults (`-inf`/`+inf` bounds), and accepts both packed
     and unpacked repeated fields.

     Raises: `OptError.Error` (`CodecError`, `LimitExceeded`, `InvalidModel`, or `NonFiniteInput`). *)
  val decodeMpModel : OptLimits.t -> Word8Vector.vector -> OptModel.t

  (* `encodeMpModelRequest req` encodes an OR-Tools `MPModelRequest` wrapping `model` and solver metadata.

     Raises: `OptError.Error` (`UnsupportedProblemClass` or `NonFiniteInput`). *)
  val encodeMpModelRequest : {
    model : OptModel.t,
    solverType : solver_type,
    timeLimitSec : real option,
    enableOutput : bool,
    solverSpecificParams : string
  } -> Word8Vector.vector

  (* `decodeMpModelRequest lim bytes` decodes an OR-Tools `MPModelRequest` wire payload enforcing `lim`.

     Raises: `OptError.Error` (`CodecError`, `LimitExceeded`, `InvalidModel`, or `NonFiniteInput`). *)
  val decodeMpModelRequest : OptLimits.t -> Word8Vector.vector -> {
    model : OptModel.t,
    solverType : solver_type,
    timeLimitSec : real option,
    enableOutput : bool,
    solverSpecificParams : string
  }

  (* ---- MPSolutionResponse ---- *)

  (* `encodeMpSolution sol` encodes an `OptLp.solution` as an OR-Tools `MPSolutionResponse` wire payload.

     Raises: `OptError.Error` (`NonFiniteInput`) if any primal, dual, reduced-cost, or objective entry is NaN. *)
  val encodeMpSolution : OptLp.solution -> Word8Vector.vector

  (* `decodeMpSolution lim bytes` decodes an OR-Tools `MPSolutionResponse` payload enforcing `lim`.

     Enforces `#maxBytes`, `#maxVars` (on primal and reduced-cost vectors), and
     `#maxCons` (on dual vector) of `lim`.

     Raises: `OptError.Error` (`CodecError`, `LimitExceeded`, or `NonFiniteInput`). *)
  val decodeMpSolution : OptLimits.t -> Word8Vector.vector -> {
    status : OptLp.status,
    objVal : real,
    x : RealVector.vector,
    y : RealVector.vector,
    z : RealVector.vector
  }

  (* ---- PDLP PrimalDualHybridGradientParams ---- *)

  (* `encodePdlpParams opts` encodes `OptPdlp.options` as an OR-Tools `PrimalDualHybridGradientParams` payload.

     Raises: `OptError.Error` (`InvalidConfig` or `NonFiniteInput`) if any parameter is invalid or non-finite. *)
  val encodePdlpParams : OptPdlp.options -> Word8Vector.vector

  (* `decodePdlpParams lim bytes` decodes an OR-Tools `PrimalDualHybridGradientParams` payload enforcing `lim`.

     Supports both `SimpleOptimalityCriteria` and `DetailedOptimalityCriteria`,
     attaching `lim` as the returned options record's `#limits` field.

     Raises: `OptError.Error` (`CodecError`, `LimitExceeded`, `InvalidConfig`, or `NonFiniteInput`). *)
  val decodePdlpParams : OptLimits.t -> Word8Vector.vector -> OptPdlp.options

  (* ---- Glop GlopParameters ---- *)

  (* `encodeGlopParams opts` encodes `OptLp.options` as an OR-Tools `GlopParameters` wire payload.

     Raises: `OptError.Error` (`InvalidConfig` or `NonFiniteInput`) if any tolerance or limit is invalid. *)
  val encodeGlopParams : OptLp.options -> Word8Vector.vector

  (* `decodeGlopParams lim bytes` decodes an OR-Tools `GlopParameters` wire payload enforcing `lim`.

     Attaches `lim` as the returned options record's `#limits` field.

     Raises: `OptError.Error` (`CodecError`, `LimitExceeded`, `InvalidConfig`, or `NonFiniteInput`). *)
  val decodeGlopParams : OptLimits.t -> Word8Vector.vector -> OptLp.options

  (* ---- MathOpt Proto3 Types ---- *)

  (* Feasibility claim matching MathOpt `FeasibilityStatusProto` and `SolutionStatusProto`. *)
  datatype mathopt_feasibility =
      FeasUnspecified   (* Guard value representing no feasibility claim (`0`). *)
    | FeasUndetermined  (* Solver does not claim feasibility or infeasibility (`1`). *)
    | FeasFeasible      (* Solver claims the problem or solution is feasible (`2`). *)
    | FeasInfeasible    (* Solver claims the problem or solution is infeasible (`3`). *)

  (* Early termination limit matching MathOpt `LimitProto`. *)
  datatype mathopt_limit =
      LimitUnspecified   (* Terminated without hitting a configured limit (`0`). *)
    | LimitUndetermined  (* Underlying solver did not identify which limit fired (`1`). *)
    | LimitIteration     (* Maximum simplex, barrier, or first-order iterations reached (`2`). *)
    | LimitTime          (* Wall-clock time limit reached (`3`). *)
    | LimitNode          (* Maximum branch-and-bound tree nodes reached (`4`). *)
    | LimitSolution      (* Maximum solution count limit reached (`5`). *)
    | LimitMemory        (* Memory budget exhausted (`6`). *)
    | LimitObjective     (* Target objective or best-bound limit reached (`7`). *)
    | LimitNorm          (* Iterate norm limit exceeded (`8`). *)
    | LimitInterrupted   (* Interrupted by user signal or callback action (`9`). *)
    | LimitSlowProgress  (* Solver stalled with insufficient progress (`10`). *)
    | LimitOther         (* Solver-specific limit not covered by standard variants (`11`). *)
    | LimitCutoff        (* Objective cutoff threshold reached (`12`). *)

  (* Newly added decision variable in MathOpt `ModelUpdateProto`. *)
  type mathopt_new_var = {
    id : int,                (* Non-negative monotonic variable ID strictly above prior IDs. *)
    name : string,           (* Optional human-readable variable name (empty if unnamed). *)
    lower : real,            (* Variable lower bound in `[-inf, inf)`. *)
    upper : real,            (* Variable upper bound in `(-inf, inf]`. *)
    kind : OptModel.var_kind (* Integrality classification (`Continuous`, `Integer`, or `Binary`). *)
  }

  (* Newly added linear constraint header in MathOpt `ModelUpdateProto`. *)
  type mathopt_new_lin_con = {
    id : int,      (* Non-negative monotonic linear constraint ID strictly above prior IDs. *)
    name : string, (* Optional human-readable constraint name (empty if unnamed). *)
    lower : real,  (* Constraint lower bound in `[-inf, inf)`. *)
    upper : real   (* Constraint upper bound in `(-inf, inf]`. *)
  }

  (* Raw sparse quadratic constraint payload matching MathOpt `QuadraticConstraintProto`. *)
  type mathopt_quad_con_raw = {
    name : string,                   (* Human-readable quadratic constraint name. *)
    lower : real,                    (* Lower bound in `[-inf, inf)`. *)
    upper : real,                    (* Upper bound in `(-inf, inf]`. *)
    lin : (int * real) list,         (* Sparse `(varId, coeff)` linear terms. *)
    quad : (int * int * real) list   (* Upper-triangular `(rowVarId, colVarId, coeff)` quadratic terms. *)
  }

  (* Raw sparse second-order cone constraint matching MathOpt `SecondOrderConeConstraintProto`. *)
  type mathopt_soc_con_raw = {
    name : string,                              (* Human-readable SOC constraint name. *)
    upperBound : (int * real) list * real,      (* Affine upper-bound expression `(terms, offset)`. *)
    args : ((int * real) list * real) list      (* Affine expressions passed to the Euclidean norm. *)
  }

  (* In-place update to an existing auxiliary objective matching MathOpt `ObjectiveUpdatesProto`. *)
  type mathopt_aux_obj_update = {
    senseUpdate : OptModel.sense option, (* Optional updated optimization direction. *)
    offsetUpdate : real option,          (* Optional updated finite constant offset. *)
    linUpdates : (int * real) list,      (* Sparse `(varId, coeff)` linear updates (`0.0` removes term). *)
    priorityUpdate : int option          (* Optional updated non-negative objective priority. *)
  }

  (* Complete incremental model diff matching MathOpt `ModelUpdateProto`. *)
  type mathopt_update = {
    deletedVars : int list,                                   (* Strictly increasing deleted variable IDs. *)
    deletedLinCons : int list,                                (* Strictly increasing deleted linear constraint IDs. *)
    varLowerUpdates : (int * real) list,                      (* Sparse `(varId, lower)` updates on existing variables. *)
    varUpperUpdates : (int * real) list,                      (* Sparse `(varId, upper)` updates on existing variables. *)
    varIntUpdates : (int * bool) list,                        (* Sparse `(varId, isInteger)` updates on existing variables. *)
    linConLowerUpdates : (int * real) list,                   (* Sparse `(conId, lower)` updates on existing linear constraints. *)
    linConUpperUpdates : (int * real) list,                   (* Sparse `(conId, upper)` updates on existing linear constraints. *)
    newVars : mathopt_new_var list,                           (* New variables appended with strictly increasing IDs. *)
    newLinCons : mathopt_new_lin_con list,                    (* New linear constraints appended with strictly increasing IDs. *)
    objSenseUpdate : OptModel.sense option,                   (* Optional update to primary objective direction. *)
    objOffsetUpdate : real option,                            (* Optional update to primary objective constant offset. *)
    objLinUpdates : (int * real) list,                        (* Sparse `(varId, coeff)` primary linear objective updates. *)
    objQuadUpdates : (int * int * real) list,                 (* Upper-triangular `(rowId, colId, coeff)` primary quadratic updates. *)
    objPriorityUpdate : int option,                           (* Optional update to primary objective priority. *)
    matrixUpdates : (int * int * real) list,                  (* Row-major `(conId, varId, coeff)` constraint matrix updates. *)
    deletedQuadCons : int list,                               (* Strictly increasing deleted quadratic constraint IDs. *)
    newQuadCons : (int * mathopt_quad_con_raw) list,          (* Newly added `(id, constraint)` quadratic constraints. *)
    deletedSocCons : int list,                                (* Strictly increasing deleted SOC constraint IDs. *)
    newSocCons : (int * mathopt_soc_con_raw) list,            (* Newly added `(id, constraint)` second-order cone constraints. *)
    deletedSos1Cons : int list,                               (* Strictly increasing deleted SOS1 constraint IDs. *)
    newSos1Cons : (int * OptModel.sos_con) list,              (* Newly added `(id, constraint)` SOS1 constraints. *)
    deletedSos2Cons : int list,                               (* Strictly increasing deleted SOS2 constraint IDs. *)
    newSos2Cons : (int * OptModel.sos_con) list,              (* Newly added `(id, constraint)` SOS2 constraints. *)
    deletedIndicatorCons : int list,                          (* Strictly increasing deleted indicator constraint IDs. *)
    newIndicatorCons : (int * OptModel.indicator_con) list,   (* Newly added `(id, constraint)` indicator constraints. *)
    deletedAuxObjs : int list,                                (* Strictly increasing deleted auxiliary objective IDs. *)
    newAuxObjs : (int * OptModel.aux_objective) list,         (* Newly added `(id, objective)` auxiliary objectives. *)
    auxObjUpdates : (int * mathopt_aux_obj_update) list       (* In-place `(id, update)` auxiliary objective updates. *)
  }

  (* Primal assignment matching MathOpt `PrimalSolutionProto`. *)
  type mathopt_primal_solution = {
    variableValues : (int * real) list,     (* Sparse `(varId, value)` primal variable assignment. *)
    objectiveValue : real,                  (* Finite primal objective value reported by the solver. *)
    auxObjectiveValues : (int * real) list, (* Auxiliary objective `(objId, value)` evaluations. *)
    feasibilityStatus : mathopt_feasibility (* Solver feasibility claim for this primal point. *)
  }

  (* Dual assignment matching MathOpt `DualSolutionProto`. *)
  type mathopt_dual_solution = {
    dualValues : (int * real) list,         (* Sparse `(linConId, dual)` linear constraint multipliers. *)
    reducedCosts : (int * real) list,       (* Sparse `(varId, reducedCost)` variable bound multipliers. *)
    quadDualValues : (int * real) list,     (* Sparse `(quadConId, dual)` quadratic constraint multipliers. *)
    objectiveValue : real option,           (* Optional dual objective value reported by the solver. *)
    feasibilityStatus : mathopt_feasibility (* Solver feasibility claim for this dual point. *)
  }

  (* Simplex vertex basis matching MathOpt `BasisProto`. *)
  type mathopt_basis = {
    constraintStatus : (int * OptLp.basis_status) list, (* Sparse `(linConId, status)` linear constraint statuses. *)
    variableStatus : (int * OptLp.basis_status) list,   (* Sparse `(varId, status)` variable basis statuses. *)
    basicDualFeasibility : mathopt_feasibility          (* Dual feasibility status of the basic solution. *)
  }

  (* Bundled primal, dual, and basis entry matching MathOpt `SolutionProto`. *)
  type mathopt_solution = {
    primal : mathopt_primal_solution option, (* Optional primal solution payload. *)
    dual : mathopt_dual_solution option,     (* Optional dual solution payload. *)
    basis : mathopt_basis option             (* Optional simplex basis payload. *)
  }

  (* Dual infeasibility certificate matching MathOpt `DualRayProto`. *)
  type mathopt_dual_ray = {
    dualValues : (int * real) list,  (* Sparse `(linConId, value)` Farkas dual ray on linear constraints. *)
    reducedCosts : (int * real) list (* Sparse `(varId, value)` reduced-cost ray on decision variables. *)
  }

  (* Complete MathOpt `SolveResultProto` payload interoperable with `OptModel.solution`. *)
  type mathopt_result = {
    status : OptModel.status,               (* Termination status mapped to `OptModel.status`. *)
    limit : mathopt_limit,                  (* Early stopping limit when terminated before optimality. *)
    detail : string,                        (* Optional solver-specific termination detail string. *)
    primalStatus : mathopt_feasibility,     (* Claimed feasibility status of the primal problem. *)
    dualStatus : mathopt_feasibility,       (* Claimed feasibility status of the dual problem. *)
    primalOrDualInfeasible : bool,          (* `true` when primal or dual is infeasible without distinguishing which. *)
    primalBound : real,                     (* Best primal objective bound (may be infinite, never NaN). *)
    dualBound : real,                       (* Best dual objective bound (may be infinite, never NaN). *)
    solutions : mathopt_solution list,      (* Ordered list of returned primal, dual, and basis solutions. *)
    primalRays : ((int * real) list) list,  (* Primal recession rays certifying unboundedness. *)
    dualRays : mathopt_dual_ray list,       (* Dual Farkas rays certifying primal infeasibility. *)
    solveTimeSec : real,                    (* Elapsed solve wall-clock time in seconds (`>= 0.0`). *)
    simplexIterations : int,                (* Simplex pivot count (`>= 0`). *)
    barrierIterations : int,                (* Interior-point barrier iteration count (`>= 0`). *)
    firstOrderIterations : int,             (* First-order PDLP iteration count (`>= 0`). *)
    nodeCount : int                         (* Branch-and-bound tree node count (`>= 0`). *)
  }

  (* Constraint and variable-bound subset matching MathOpt `ModelSubsetProto`. *)
  type mathopt_model_subset = {
    varBounds : (int * OptIis.bound_side) list, (* Sorted `(varId, side)` variable bounds in the subset. *)
    varIntegrality : int list,                  (* Strictly increasing variable IDs whose integrality is included. *)
    linCons : (int * OptIis.bound_side) list,   (* Sorted `(linConId, side)` linear constraint bounds in the subset. *)
    quadCons : (int * OptIis.bound_side) list,  (* Sorted `(quadConId, side)` quadratic constraint bounds in the subset. *)
    socCons : int list,                         (* Strictly increasing second-order cone constraint IDs. *)
    sos1Cons : int list,                        (* Strictly increasing SOS1 constraint IDs. *)
    sos2Cons : int list,                        (* Strictly increasing SOS2 constraint IDs. *)
    indicatorCons : int list                    (* Strictly increasing indicator constraint IDs. *)
  }

  (* Full MathOpt `ComputeInfeasibleSubsystemResultProto` payload. *)
  type mathopt_iis = {
    feasibility : mathopt_feasibility, (* Primal feasibility claim of the input model. *)
    subset : mathopt_model_subset,     (* Identified infeasible subsystem when infeasible. *)
    isMinimal : bool                   (* `true` iff the solver certified the subsystem minimal. *)
  }

  (* Empty `mathopt_update` with no deletions, additions, or modifications. *)
  val emptyMathOptUpdate : mathopt_update

  (* ---- MathOpt ModelProto ---- *)

  (* `encodeMathOptModel model` encodes `model` as an OR-Tools MathOpt `ModelProto` wire payload.

     Encodes variables, bounds, integrality, linear and quadratic objectives,
     prioritized auxiliary objectives, linear constraints and matrix, quadratic
     constraints, second-order cones, SOS1/SOS2 constraints, and indicators.

     Equivalents: Google OR-Tools `MathOpt` (`ModelProto`).

     Raises: `OptError.Error` (`UnsupportedProblemClass` or `NonFiniteInput`). *)
  val encodeMathOptModel : OptModel.t -> Word8Vector.vector

  (* `decodeMathOptModel lim bytes` decodes a MathOpt `ModelProto` wire payload into `OptModel.t` enforcing `lim`.

     Enforces `#maxBytes`, `#maxVars`, `#maxCons`, and `#maxNnz` of `lim`,
     maps strictly-increasing variable and constraint IDs compactly, accepts
     packed and unpacked repeated fields, and skips unknown fields.

     Equivalents: Google OR-Tools `MathOpt` (`ModelProto`).

     Raises: `OptError.Error` (`CodecError`, `LimitExceeded`, `InvalidModel`, `UnsupportedProblemClass`, or `NonFiniteInput`). *)
  val decodeMathOptModel : OptLimits.t -> Word8Vector.vector -> OptModel.t

  (* ---- MathOpt ModelUpdateProto ---- *)

  (* `encodeMathOptUpdate (baseModel, edits)` encodes `edits` against `baseModel` as a MathOpt `ModelUpdateProto`.

     Assigns monotonic IDs above `baseModel` for newly added variables and
     constraints, folds edits on newly added entities into `new_variables` and
     `new_linear_constraints`, and strips deleted IDs from update sections.

     Equivalents: Google OR-Tools `MathOpt` (`ModelUpdateProto`).

     Raises: `OptError.Error` (`ShapeMismatch`, `InvalidModel`, or `NonFiniteInput`). *)
  val encodeMathOptUpdate : OptModel.t * OptModel.model_edit list -> Word8Vector.vector

  (* `decodeMathOptUpdate lim baseModel bytes` decodes a MathOpt `ModelUpdateProto` into `OptModel.model_edit list`.

     Resolves single-sided bound updates against `baseModel`, folds new-row
     matrix entries into `OptModel.AddLinConEdit`, and enforces `lim`.

     Equivalents: Google OR-Tools `MathOpt` (`ModelUpdateProto`).

     Raises: `OptError.Error` (`CodecError`, `LimitExceeded`, `InvalidModel`, `UnsupportedProblemClass`, or `NonFiniteInput`). *)
  val decodeMathOptUpdate : OptLimits.t -> OptModel.t -> Word8Vector.vector -> OptModel.model_edit list

  (* `encodeMathOptUpdateRaw upd` encodes full `mathopt_update` `upd` as a MathOpt `ModelUpdateProto` wire payload.

     Equivalents: Google OR-Tools `MathOpt` (`ModelUpdateProto`).

     Raises: `OptError.Error` (`InvalidModel` or `NonFiniteInput`). *)
  val encodeMathOptUpdateRaw : mathopt_update -> Word8Vector.vector

  (* `decodeMathOptUpdateRaw lim bytes` decodes a MathOpt `ModelUpdateProto` payload into `mathopt_update` enforcing `lim`.

     Equivalents: Google OR-Tools `MathOpt` (`ModelUpdateProto`).

     Raises: `OptError.Error` (`CodecError`, `LimitExceeded`, `InvalidModel`, `UnsupportedProblemClass`, or `NonFiniteInput`). *)
  val decodeMathOptUpdateRaw : OptLimits.t -> Word8Vector.vector -> mathopt_update

  (* `applyMathOptUpdate upd model` applies full `mathopt_update` `upd` directly to `model`, returning a new model.

     Applies variable, linear, objective, quadratic, SOC, SOS1, SOS2, indicator,
     and auxiliary-objective additions and modifications while preserving IDs.

     Raises: `OptError.Error` (`CodecError`, `ShapeMismatch`, `InvalidModel`, `UnsupportedProblemClass`, `NonFiniteInput`, or `LimitExceeded`). *)
  val applyMathOptUpdate : mathopt_update -> OptModel.t -> OptModel.t

  (* ---- MathOpt SolveResultProto ---- *)

  (* `mathOptResultFromSolution sol` converts an `OptModel.solution` into a `mathopt_result` record. *)
  val mathOptResultFromSolution : OptModel.solution -> mathopt_result

  (* `mathOptResultToSolution {numVars, numLinCons, problemClass} res` projects `res` into an `OptModel.solution`.

     Raises: `OptError.Error` (`ShapeMismatch`) if dimensions are negative or solution indices exceed bounds. *)
  val mathOptResultToSolution : {
    numVars : int,
    numLinCons : int,
    problemClass : OptModel.problem_class
  } -> mathopt_result -> OptModel.solution

  (* `encodeMathOptResult res` encodes `res` as an OR-Tools MathOpt `SolveResultProto` wire payload.

     Equivalents: Google OR-Tools `MathOpt` (`SolveResultProto`, `SolutionProto`).

     Raises: `OptError.Error` (`InvalidModel` or `NonFiniteInput`). *)
  val encodeMathOptResult : mathopt_result -> Word8Vector.vector

  (* `decodeMathOptResult lim bytes` decodes a MathOpt `SolveResultProto` wire payload enforcing `lim`.

     Enforces `#maxBytes`, `#maxVars`, `#maxCons`, and `#maxNnz` of `lim`
     across termination bounds, solutions, basis vectors, rays, and stats.

     Equivalents: Google OR-Tools `MathOpt` (`SolveResultProto`, `SolutionProto`).

     Raises: `OptError.Error` (`CodecError`, `LimitExceeded`, or `NonFiniteInput`). *)
  val decodeMathOptResult : OptLimits.t -> Word8Vector.vector -> mathopt_result

  (* ---- MathOpt ComputeInfeasibleSubsystemResultProto ---- *)

  (* `encodeMathOptIis iis` encodes `OptIis.iis` as a MathOpt `ComputeInfeasibleSubsystemResultProto` payload.

     Equivalents: Google OR-Tools `MathOpt` (`ComputeInfeasibleSubsystemResultProto`).

     Raises: `OptError.Error` (`InvalidModel`) if any ID in `iis` is negative. *)
  val encodeMathOptIis : OptIis.iis -> Word8Vector.vector

  (* `decodeMathOptIis lim bytes` decodes a MathOpt `ComputeInfeasibleSubsystemResultProto` into `OptIis.iis`.

     Enforces `#maxBytes`, `#maxVars`, and `#maxCons` of `lim` and validates
     all `ModelSubsetProto` fields.

     Equivalents: Google OR-Tools `MathOpt` (`ComputeInfeasibleSubsystemResultProto`).

     Raises: `OptError.Error` (`CodecError` or `LimitExceeded`). *)
  val decodeMathOptIis : OptLimits.t -> Word8Vector.vector -> OptIis.iis

  (* `encodeMathOptIisFull iis` encodes full `mathopt_iis` as a MathOpt `ComputeInfeasibleSubsystemResultProto` payload.

     Equivalents: Google OR-Tools `MathOpt` (`ComputeInfeasibleSubsystemResultProto`, `ModelSubsetProto`).

     Raises: `OptError.Error` (`InvalidModel`) if any ID in `iis` is negative. *)
  val encodeMathOptIisFull : mathopt_iis -> Word8Vector.vector

  (* `decodeMathOptIisFull lim bytes` decodes a MathOpt `ComputeInfeasibleSubsystemResultProto` into `mathopt_iis`.

     Equivalents: Google OR-Tools `MathOpt` (`ComputeInfeasibleSubsystemResultProto`, `ModelSubsetProto`).

     Raises: `OptError.Error` (`CodecError` or `LimitExceeded`). *)
  val decodeMathOptIisFull : OptLimits.t -> Word8Vector.vector -> mathopt_iis
end
