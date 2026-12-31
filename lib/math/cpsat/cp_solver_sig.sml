(* Lazy-Clause-Generation (LCG) hybrid CP-SAT solver over `CpModel.t`.

   Combines independent model validation (`CpModelChecker`), presolve and
   nauty symmetry breaking (`CpPresolve`), exact integer-trail LCG search
   with 1-UIP learning, LP relaxations and cutting planes via `OptModel`,
   solution callbacks, full enumeration, and assumption UNSAT cores.

   Area: Numerical computing and statistics

   Equivalents: Google OR-Tools v10.0 `ortools/sat/cp_model_solver.h`
   (`SolveCpModel`, `CpSolverResponse`).

   See also: `CP_MODEL`, `CP_MODEL_CHECKER`, `CP_PRESOLVE`, `CPSAT_LIMITS`, `CPSAT_ERROR` *)
signature CP_SOLVER =
sig
  (* Termination status aligned with CpSolverStatus in cp_model.proto. *)
  datatype status =
      Unknown       (* Search limit or callback stop reached without proving optimality or infeasibility. *)
    | ModelInvalid  (* Model failed structural validation (`solutionInfo` holds diagnostic message). *)
    | Feasible      (* Feasible solution found, but optimality or full enumeration was not proven. *)
    | Infeasible    (* Proven that no feasible assignment exists. *)
    | Optimal       (* Proven optimal solution (or feasible/all solutions for feasibility models). *)

  (* Search branching strategy selector. *)
  datatype search_branching =
      AutomaticSearch  (* Hybrid EVSIDS, solution hint, LP guidance, and smallest-domain branching. *)
    | FixedSearch      (* Strictly follow model `DecisionStrategy` specifications first. *)
    | PortfolioSearch  (* Single-threaded deterministic interleaved portfolio across five subsolvers. *)

  (* Directive returned by user solution callbacks. *)
  datatype callback_action =
      Continue  (* Continue searching for improving or additional solutions. *)
    | Stop      (* Terminate search immediately and return current best solution. *)

  (* Solver configuration options and resource limits. *)
  type options = {
    presolve : bool,                (* Enable `CpPresolve` reductions before LCG search. *)
    symmetry : bool,                (* Enable nauty symmetry detection and lex-leader breaking. *)
    probing : bool,                 (* Enable root literal probing and bound shaving in presolve. *)
    useLp : bool,                   (* Enable LP relaxation lower bounds and reduced-cost fixing. *)
    useCuts : bool,                 (* Enable MIR, CG, Zero-Half, cover, and dual-GMI cutting planes. *)
    maxCutRounds : int,             (* Maximum cutting-plane separation rounds at root (`>= 0`). *)
    searchBranching : search_branching, (* Branching heuristic selector. *)
    enumerateAllSolutions : bool,   (* Enumerate all feasible solutions for feasibility models. *)
    maxSolutions : int option,      (* Optional cap on enumerated solutions (`NONE` for unbounded). *)
    fillTightenedDomains : bool,    (* Populate `tightenedVariables` in the returned response. *)
    randomSeed : Word64.word,       (* Deterministic PRNG seed for randomized tie-breaking. *)
    limits : CpSatLimits.t          (* Resource and search step ceilings. *)
  }

  (* Default CP-SAT solver options with presolve, probing, symmetry, LP, and cuts enabled. *)
  val defaultOptions : options

  (* Configuration options for the single-threaded deterministic interleaved portfolio. *)
  type portfolio_options = {
    enableCoreGuided : bool,      (* Enable Core-Guided MaxSAT/OLL dual-bound worker. *)
    enableLbTree : bool,          (* Enable Objective-LB best-bound tree search worker. *)
    enableLns : bool,             (* Enable Large Neighborhood Search (random, graph, RINS, RENS, scheduling). *)
    enableFeasibilityPump : bool, (* Enable LP-guided Feasibility Pump primal heuristic. *)
    enableViolationLs : bool,     (* Enable constraint-violation local search primal heuristic. *)
    quantumConflicts : int,       (* Base deterministic conflict budget per worker quantum (`> 0`). *)
    maxRounds : int,              (* Maximum deterministic round-robin portfolio rounds (`> 0`). *)
    maxSolutionPool : int         (* Maximum distinct feasible solutions retained in `additionalSolutions` (`>= 0`). *)
  }

  (* Default deterministic portfolio options with all five subsolvers enabled. *)
  val defaultPortfolioOptions : portfolio_options

  (* Search and propagation statistics matching `CpSolverResponse` counters. *)
  type stats = {
    numIntegers : IntInf.int,           (* Number of integer variables in solved model. *)
    numBooleans : IntInf.int,           (* Number of SAT variables allocated during search. *)
    numFixedBooleans : IntInf.int,      (* Number of SAT variables fixed at decision level 0. *)
    numConflicts : IntInf.int,          (* Total CDCL/LCG conflicts analyzed. *)
    numBranches : IntInf.int,           (* Total branching decisions made. *)
    numBinaryPropagations : IntInf.int, (* Total SAT trail propagations. *)
    numIntegerPropagations : IntInf.int, (* Total integer bound tightenings. *)
    numRestarts : IntInf.int,           (* Total search restarts performed. *)
    numLpIterations : IntInf.int,       (* Total simplex iterations across LP solves. *)
    numCutsAdded : int                  (* Total globally valid exact cutting planes separated. *)
  }

  (* Complete CP-SAT solver response matching `CpSolverResponse`. *)
  type response = {
    status : status,                              (* Termination status (`Optimal`, `Feasible`, `Infeasible`, `ModelInvalid`, `Unknown`). *)
    solution : IntInf.int vector,                 (* Best verified assignment aligned with model variables (empty if none). *)
    objectiveValue : real,                        (* Displayed objective value of `solution` (`0.0` if none). *)
    bestObjectiveBound : real,                    (* Proven dual objective bound (`0.0` if no objective). *)
    innerObjectiveValue : IntInf.int option,      (* Exact unscaled inner integer objective of `solution`. *)
    innerObjectiveLowerBound : IntInf.int option, (* Exact proven lower bound on the inner integer objective. *)
    additionalSolutions : IntInf.int vector vector, (* Enumerated feasible solutions when enumeration is active. *)
    tightenedVariables : CpModel.int_var vector,  (* Optionally tightened variable domains at root. *)
    sufficientAssumptions : CpModel.lit vector,   (* Subset of model `assumptions` certifying `Infeasible`. *)
    solutionInfo : string,                        (* Diagnostic validation message or termination reason. *)
    stats : stats                                 (* Detailed search and LP counters. *)
  }

  (* `statusToString st` returns the canonical uppercase status name of `st`. *)
  val statusToString : status -> string

  (* `solve opts model` validates, presolves, and solves `model` under `opts`.

     Raises: `CpSatError.Error` (`InvalidConfig` or `LimitExceeded`) on invalid options or exceeded pre-allocation limits. *)
  val solve : options -> CpModel.t -> response

  (* `solveWithCallback opts onSolution model` solves `model`, invoking `onSolution (sol, objVal)` on each improving solution.

     Raises: `CpSatError.Error` (`InvalidConfig` or `LimitExceeded`) on invalid options or exceeded pre-allocation limits. *)
  val solveWithCallback :
    options -> (IntInf.int vector * real -> callback_action) -> CpModel.t -> response

  (* `enumerateAllSolutions opts onSolution model` enumerates feasible solutions of `model` until exhausted, capped, or stopped by `onSolution`.

     Raises: `CpSatError.Error` (`InvalidConfig` or `LimitExceeded`) on invalid options or exceeded pre-allocation limits. *)
  val enumerateAllSolutions :
    options -> (IntInf.int vector -> callback_action) -> CpModel.t -> response

  (* `solvePortfolio opts pOpts model` solves `model` via the deterministic portfolio under `opts` and `pOpts`.

     Raises: `CpSatError.Error` (`InvalidConfig` or `LimitExceeded`) on invalid options or exceeded pre-allocation limits. *)
  val solvePortfolio : options -> portfolio_options -> CpModel.t -> response

  (* `solvePortfolioWithCallback opts pOpts onSolution model` runs the portfolio, invoking `onSolution` per improving solution.

     Raises: `CpSatError.Error` (`InvalidConfig` or `LimitExceeded`) on invalid options or exceeded pre-allocation limits. *)
  val solvePortfolioWithCallback :
    options -> portfolio_options -> (IntInf.int vector * real -> callback_action) -> CpModel.t -> response
end
