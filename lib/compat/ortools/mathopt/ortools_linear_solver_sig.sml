(* Shallow vendor-isolated Google OR-Tools v10.0 legacy `MPSolver` and
   `model_builder` compatibility facade.

   Provides pure immutable handle-passing `MPSolver` construction, coefficient
   and objective editing, solving, LP/MPS/MPModelProto export and import, and
   IIS computation delegating 100% to `OptModel`, `OptCodec`, `OptProto`,
   `OptDispatch`, and `OptIis`.

   Area: Numerical computing and statistics

   Equivalents: Google OR-Tools v10.0 `ortools/linear_solver` (`MPSolver`,
   `MPVariable`, `MPConstraint`, `MPObjective`, `MPModelProto`) and
   `ortools/model_builder` (`ModelBuilder`).

   See also: `OPT_MODEL`, `OPT_CODEC`, `OPT_PROTO`, `OPT_DISPATCH`, `OPT_IIS`, `ORTOOLS_MATHOPT` *)
signature ORTOOLS_LINEAR_SOLVER =
sig
  (* ---- Types ---- *)

  (* Pure immutable `MPSolver` handle wrapping a solver selector and `OptModel.t`. *)
  type solver

  (* 0-based decision variable identifier (`MPVariable` handle index). *)
  type var_id = int

  (* 0-based linear constraint identifier (`MPConstraint` handle index). *)
  type con_id = int

  (* Solver termination outcome replicated from `OptLp.status`. *)
  datatype status = datatype OptLp.status

  (* Legacy `MPSolver` backend identifier. *)
  datatype solver_id =
      Glop  (* Google Glop revised simplex LP solver (`"GLOP"`). *)
    | Pdlp  (* First-order Primal-Dual Hybrid Gradient LP solver (`"PDLP"`). *)
    | Scip  (* SCIP-compatible branch-and-cut LP/MILP solver (`"SCIP"`). *)
    | Highs (* HiGHS-compatible branch-and-cut LP/MILP solver (`"HIGHS"`). *)
    | Sat   (* CP-SAT integer programming solver (`"SAT"` / `"CP_SAT"`). *)
    | Bop   (* Pure 0-1 integer programming solver (`"BOP"`). *)
    | Cbc   (* CBC-compatible branch-and-cut MILP solver (`"CBC"`). *)
    | Clp   (* CLP-compatible simplex LP solver (`"CLP"`). *)
    | Auto  (* Automatic backend selection (`"AUTO"`). *)

  (* Complete solve result (`OptModel.solution`) queried via `MPSolver` accessors. *)
  type solution = OptModel.solution

  (* Certified infeasible subsystem (`OptIis.iis`). *)
  type iis_result = OptIis.iis

  (* ---- Solver Lifecycle & Introspection ---- *)

  (* `solverIdToString sid` returns the canonical uppercase `MPSolver` backend name for `sid`. *)
  val solverIdToString : solver_id -> string

  (* `solverIdFromString name` parses a case-insensitive `MPSolver` backend name into `SOME sid` or `NONE`. *)
  val solverIdFromString : string -> solver_id option

  (* `createSolver sid` creates an empty immutable `MPSolver` configured for backend `sid`.

     Equivalents: Google OR-Tools `MPSolver::CreateSolver`. *)
  val createSolver : solver_id -> solver

  (* `createSolverFromName name` creates an immutable `MPSolver` from backend string `name`.

     Raises: `OptError.Error` (`InvalidConfig`) if `name` is not a recognized backend identifier. *)
  val createSolverFromName : string -> solver

  (* `withName (name, s)` returns a copy of `s` with its underlying model name set to `name`. *)
  val withName : string * solver -> solver

  (* `solverId s` returns the configured `solver_id` of `s`. *)
  val solverId : solver -> solver_id

  (* `numVariables s` returns the number of decision variables created in `s`. *)
  val numVariables : solver -> int

  (* `numConstraints s` returns the number of linear constraints created in `s`. *)
  val numConstraints : solver -> int

  (* ---- Variables, Constraints & Objective ---- *)

  (* `makeNumVar {name, lower, upper} s` appends a continuous variable and returns `(varId, s')`.

     Equivalents: Google OR-Tools `MPSolver::MakeNumVar`.

     Raises: `OptError.Error` (`InvalidModel`, `NonFiniteInput`, or `LimitExceeded`). *)
  val makeNumVar : {name : string, lower : real, upper : real} -> solver -> var_id * solver

  (* `makeIntVar {name, lower, upper} s` appends an integer variable and returns `(varId, s')`.

     Equivalents: Google OR-Tools `MPSolver::MakeIntVar`.

     Raises: `OptError.Error` (`InvalidModel`, `NonFiniteInput`, or `LimitExceeded`). *)
  val makeIntVar : {name : string, lower : real, upper : real} -> solver -> var_id * solver

  (* `makeBoolVar name s` appends a binary variable with bounds `[0, 1]` and returns `(varId, s')`.

     Equivalents: Google OR-Tools `MPSolver::MakeBoolVar`.

     Raises: `OptError.Error` (`LimitExceeded`) if variable count exceeds `maxVars`. *)
  val makeBoolVar : string -> solver -> var_id * solver

  (* `setVariableBounds {var, lower, upper} s` replaces the bounds of variable `var`, returning a new solver.

     Raises: `OptError.Error` (`ShapeMismatch`, `InvalidModel`, or `NonFiniteInput`). *)
  val setVariableBounds : {var : var_id, lower : real, upper : real} -> solver -> solver

  (* `addConstraint {name, lower, upper} s` appends an empty linear constraint row and returns `(conId, s')`.

     Equivalents: Google OR-Tools `MPSolver::MakeRowConstraint`.

     Raises: `OptError.Error` (`InvalidModel`, `NonFiniteInput`, or `LimitExceeded`). *)
  val addConstraint : {name : string, lower : real, upper : real} -> solver -> con_id * solver

  (* `setConstraintBounds {con, lower, upper} s` replaces the bounds of constraint `con`, returning a new solver.

     Raises: `OptError.Error` (`ShapeMismatch`, `InvalidModel`, or `NonFiniteInput`). *)
  val setConstraintBounds : {con : con_id, lower : real, upper : real} -> solver -> solver

  (* `setCoefficient {con, var, coeff} s` sets linear constraint matrix entry `(con, var)` to `coeff`.

     Overwrites any prior entry for `(con, var)`; setting `coeff = 0.0` removes the entry.

     Equivalents: Google OR-Tools `MPConstraint::SetCoefficient`.

     Raises: `OptError.Error` (`ShapeMismatch`, `InvalidModel`, or `NonFiniteInput`). *)
  val setCoefficient : {con : con_id, var : var_id, coeff : real} -> solver -> solver

  (* `setObjectiveCoefficient {var, coeff} s` sets the linear objective coefficient of `var` to `coeff`.

     Equivalents: Google OR-Tools `MPObjective::SetCoefficient`.

     Raises: `OptError.Error` (`ShapeMismatch`, `InvalidModel`, or `NonFiniteInput`). *)
  val setObjectiveCoefficient : {var : var_id, coeff : real} -> solver -> solver

  (* `setObjectiveOffset offset s` sets the constant additive objective offset of `s`.

     Equivalents: Google OR-Tools `MPObjective::SetOffset`.

     Raises: `OptError.Error` (`NonFiniteInput`) if `offset` is non-finite. *)
  val setObjectiveOffset : real -> solver -> solver

  (* `setMinimization s` sets the optimization direction of `s` to `Minimize`.

     Equivalents: Google OR-Tools `MPObjective::SetMinimization`. *)
  val setMinimization : solver -> solver

  (* `setMaximization s` sets the optimization direction of `s` to `Maximize`.

     Equivalents: Google OR-Tools `MPObjective::SetMaximization`. *)
  val setMaximization : solver -> solver

  (* ---- Solving & Solution Accessors ---- *)

  (* `solve s` solves `s` via `OptDispatch.solve` using the backend selected by `solverId s`.

     Equivalents: Google OR-Tools `MPSolver::Solve`.

     Raises: `OptError.Error` on model validation, class mismatch, or limit failures. *)
  val solve : solver -> solution

  (* `solveWithLimits lim s` solves `s` enforcing resource limits `lim` via `OptDispatch.solve`.

     Raises: `OptError.Error` on invalid limits, model validation, class mismatch, or limit failures. *)
  val solveWithLimits : OptLimits.t -> solver -> solution

  (* `objectiveValue sol` returns the objective value reported by `sol`.

     Equivalents: Google OR-Tools `MPObjective::Value`. *)
  val objectiveValue : solution -> real

  (* `variableValue (sol, var)` returns the primal solution value of variable `var` in `sol`.

     Equivalents: Google OR-Tools `MPVariable::solution_value`.

     Raises: `OptError.Error` (`ShapeMismatch`) if `var` is out of range of `#x sol`. *)
  val variableValue : solution * var_id -> real

  (* `dualValue (sol, con)` returns the dual multiplier of linear constraint `con` in `sol`.

     Returns `0.0` when `sol` carries no LP dual vector (e.g., MIP solves).

     Equivalents: Google OR-Tools `MPConstraint::dual_value`.

     Raises: `OptError.Error` (`ShapeMismatch`) if `con` is negative or out of range of non-empty `#yLin sol`. *)
  val dualValue : solution * con_id -> real

  (* `reducedCost (sol, var)` returns the reduced cost of variable `var` in `sol`.

     Returns `0.0` when `sol` carries no LP reduced-cost vector.

     Equivalents: Google OR-Tools `MPVariable::reduced_cost`.

     Raises: `OptError.Error` (`ShapeMismatch`) if `var` is negative or out of range of non-empty `#zVars sol`. *)
  val reducedCost : solution * var_id -> real

  (* ---- LP/MPS Export, MPModelProto Interchange & IIS ---- *)

  (* `exportModelAsLpFormat s` formats `s` as CPLEX `.lp` text via `OptCodec.formatLp`.

     Equivalents: Google OR-Tools `MPSolver::ExportModelAsLpFormat`.

     Raises: `OptError.Error` (`UnsupportedProblemClass`) if `s` has quadratic constraints, conic, or nonlinear terms. *)
  val exportModelAsLpFormat : solver -> string

  (* `exportModelAsMpsFormat s` formats `s` as free-format MPS text via `OptCodec.formatMps`.

     Equivalents: Google OR-Tools `MPSolver::ExportModelAsMpsFormat`.

     Raises: `OptError.Error` (`CodecError` or `UnsupportedProblemClass`). *)
  val exportModelAsMpsFormat : solver -> string

  (* `exportModelToProto s` encodes `s` as an OR-Tools `MPModelProto` wire payload via `OptProto.encodeMpModel`.

     Equivalents: Google OR-Tools `MPSolver::ExportModelToProto`.

     Raises: `OptError.Error` (`UnsupportedProblemClass` or `NonFiniteInput`). *)
  val exportModelToProto : solver -> Word8Vector.vector

  (* `loadModelFromProto lim bytes s` decodes an `MPModelProto` payload via `OptProto.decodeMpModel` into `s`.

     Preserves `solverId s` and returns a new immutable `solver`.

     Equivalents: Google OR-Tools `MPSolver::LoadModelFromProto`.

     Raises: `OptError.Error` (`CodecError`, `LimitExceeded`, `InvalidModel`, or `NonFiniteInput`). *)
  val loadModelFromProto : OptLimits.t -> Word8Vector.vector -> solver -> solver

  (* `computeInfeasibleSubsystem s` extracts a certified IIS for `s` via `OptDispatch.computeIis`.

     Raises: `OptError.Error` (`UnsupportedProblemClass` or `LimitExceeded`). *)
  val computeInfeasibleSubsystem : solver -> iis_result

  (* `toOptModel s` returns the underlying Layer 1 `OptModel.t` of `s`. *)
  val toOptModel : solver -> OptModel.t

  (* `fromOptModel (sid, m)` wraps Layer 1 `OptModel.t` `m` inside an immutable `solver` targeting `sid`. *)
  val fromOptModel : solver_id * OptModel.t -> solver
end
