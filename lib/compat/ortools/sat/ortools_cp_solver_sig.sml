(* Shallow vendor-isolated Google OR-Tools v10.0 `CpSolver` facade.

   Wraps `CpSolver` with OR-Tools-style solving, solution callbacks, full
   solution enumeration, variable/Boolean value inspection, objective bounds,
   and UNSAT assumption core retrieval.

   Area: Numerical computing and statistics

   Equivalents: Google OR-Tools v10.0 `ortools/sat/cp_model_solver.h`
   (`CpSolver`, `CpSolverResponse`, `SolutionIntegerValue`, `SolutionBooleanValue`).

   See also: `CP_SOLVER`, `ORTOOLS_CP_MODEL`, `ORTOOLS_CP_PROTO` *)
signature ORTOOLS_CP_SOLVER =
sig
  (* Termination status replicated from `CpSolver.status`. *)
  datatype status = datatype CpSolver.status

  (* Callback action directive replicated from `CpSolver.callback_action`. *)
  datatype callback_action = datatype CpSolver.callback_action

  (* Solver configuration options aliasing `CpSolver.options`. *)
  type parameters = CpSolver.options

  (* Complete CP-SAT solver response aliasing `CpSolver.response`. *)
  type response = CpSolver.response

  (* Default OR-Tools CP-SAT solver parameters (`CpSolver.defaultOptions`). *)
  val defaultParameters : parameters

  (* `solve params model` solves `model` under `params` via `CpSolver.solve`.

     Raises: `CpSatError.Error` on invalid options or exceeded resource limits. *)
  val solve : parameters -> OrToolsCpModel.t -> response

  (* `solveDefault model` solves `model` under `defaultParameters`.

     Raises: `CpSatError.Error` on exceeded resource limits. *)
  val solveDefault : OrToolsCpModel.t -> response

  (* `solveWithCallback params onSolution model` solves `model`, invoking `onSolution` on each improving solution.

     Raises: `CpSatError.Error` on invalid options or exceeded resource limits. *)
  val solveWithCallback :
    parameters -> (IntInf.int vector * real -> callback_action) -> OrToolsCpModel.t -> response

  (* `enumerateAllSolutions params onSolution model` enumerates feasible solutions of `model` via `CpSolver`.

     Raises: `CpSatError.Error` on invalid options or exceeded resource limits. *)
  val enumerateAllSolutions :
    parameters -> (IntInf.int vector -> callback_action) -> OrToolsCpModel.t -> response

  (* `value (resp, v)` returns the exact integer value of variable reference `v` in `resp`.

     Supports both non-negative and negated variable references.

     Raises: `CpSatError.Error` with `CpSatError.InvalidVar` if `resp` has no solution or `v` is out of range. *)
  val value : response * OrToolsCpModel.int_var -> IntInf.int

  (* `booleanValue (resp, b)` returns the Boolean value of literal `b` in `resp`.

     Raises: `CpSatError.Error` with `CpSatError.InvalidVar` if `resp` has no solution or `b` is out of range. *)
  val booleanValue : response * OrToolsCpModel.bool_var -> bool

  (* `objectiveValue resp` returns the displayed objective value of `resp`. *)
  val objectiveValue : response -> real

  (* `bestObjectiveBound resp` returns the proven dual objective bound of `resp`. *)
  val bestObjectiveBound : response -> real

  (* `statusName st` returns the canonical uppercase status name of `st`. *)
  val statusName : status -> string

  (* `sufficientAssumptionsForInfeasibility resp` returns the UNSAT assumption core literals of `resp`. *)
  val sufficientAssumptionsForInfeasibility : response -> OrToolsCpModel.bool_var list
end
