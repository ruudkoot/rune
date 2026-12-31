(* Pure 0-1 linear integer optimization portfolio (`Bop`) over LinearBooleanProblem.

   Solves binary integer linear programs and Boolean satisfiability problems
   through a deterministic interleaved portfolio combining `SatCore` and
   `SatPb`, `OptModel` LP relaxation with exact dual bounding and randomized
   rounding, Guided Local Search, Large Neighborhood Search, and complete
   `CpSolver` search.

   Area: Numerical computing and statistics

   Equivalents: Google OR-Tools v10.0 `ortools/bop` (`BopSolver`,
   `BopPortfolioOptimizer`, `BopCompleteLNSOptimizer`, `LinearBooleanProblem`).

   See also: `CP_MODEL`, `CP_SOLVER`, `CPSAT_LIMITS`, `CPSAT_ERROR` *)
signature BOP =
sig
  (* ---- Literals and Problem Schema ---- *)

  (* Signed 1-based Boolean literal: `+(v + 1)` for `x_v`, `~(v + 1)` for `not x_v`. *)
  type lit = int

  (* `posLit v` returns the positive literal `v + 1` for 0-based variable index `v`. *)
  val posLit : int -> lit

  (* `negLit v` returns the negated literal `~(v + 1)` for 0-based variable index `v`. *)
  val negLit : int -> lit

  (* `notLit l` returns the logical complement `~l` of signed literal `l`. *)
  val notLit : lit -> lit

  (* `litVar l` returns the 0-based variable index `abs l - 1` referenced by `l`.

     Raises: `CpSatError.Error` with `CpSatError.InvalidVar` if `l = 0`. *)
  val litVar : lit -> int

  (* `litIsPositive l` returns `true` iff `l > 0`. *)
  val litIsPositive : lit -> bool

  (* Bounded linear Boolean constraint `lowerBound <= sum coefficients[i] * literals[i] <= upperBound`. *)
  type constraint = {
    name : string,                  (* Optional human-readable constraint name. *)
    literals : lit vector,          (* Signed 1-based Boolean literals (no duplicate variable). *)
    coefficients : IntInf.int vector, (* Exact integer coefficients aligned with `literals`. *)
    lowerBound : IntInf.int option, (* Optional inclusive lower bound (`NONE` if unbounded below). *)
    upperBound : IntInf.int option  (* Optional inclusive upper bound (`NONE` if unbounded above). *)
  }

  (* Linear Boolean minimization objective with affine display scaling.

     Displayed objective is `scalingFactor * (innerObjective + offset)`, where
     `scalingFactor = 0.0` denotes `1.0` and negative `scalingFactor` displays
     maximization while minimizing the internal sum. *)
  type objective = {
    literals : lit vector,            (* Signed 1-based literals in the objective sum. *)
    coefficients : IntInf.int vector, (* Exact integer weights aligned with `literals`. *)
    offset : real,                    (* Additive display offset applied before scaling. *)
    scalingFactor : real              (* Display scale multiplier (`0.0` treated as `1.0`). *)
  }

  (* Immutable 0-1 linear optimization problem matching OR-Tools LinearBooleanProblem. *)
  type problem = {
    name : string,                    (* Problem name. *)
    numVars : int,                    (* Number of Boolean variables (`0..numVars - 1`). *)
    varNames : string vector,         (* Optional variable names (empty or length `numVars`). *)
    constraints : constraint list,    (* Linear Boolean constraints. *)
    objective : objective option,     (* Optional linear objective (`NONE` for pure feasibility). *)
    assignment : lit vector option,   (* Optional partial or complete initial literal assignment. *)
    originalNumVars : int option      (* Optional count of original variables before reformulation. *)
  }

  (* ---- Solver Configuration, Status, and Results ---- *)

  (* Termination status of the BOP 0-1 portfolio optimizer. *)
  datatype status =
      Optimal         (* Proven optimal solution (or feasible solution for satisfaction). *)
    | Feasible        (* Feasible solution found, but optimality was not proven within budget. *)
    | Infeasible      (* Proven that no feasible 0-1 assignment exists. *)
    | InvalidProblem  (* Problem failed structural validation (`info` explains the error). *)
    | Unknown         (* Search budget exhausted without finding a solution or proving infeasibility. *)

  (* Configuration options for the deterministic interleaved BOP portfolio. *)
  type options = {
    maxConflicts : int,     (* Maximum conflict budget across SAT/PB and complete search (`> 0`). *)
    maxIterations : int,    (* Maximum Guided Local Search steps (`> 0`). *)
    useSat : bool,          (* Enable `SatCore` and `SatPb` feasibility and PB subsolver. *)
    useLp : bool,           (* Enable `OptModel` LP relaxation, exact dual bound, and rounding. *)
    useLocalSearch : bool,  (* Enable Guided Local Search primal heuristic and repair. *)
    useLns : bool,          (* Enable Large Neighborhood Search incumbent improvement. *)
    useComplete : bool,     (* Enable complete `CpSolver` branch-and-bound proof fallback. *)
    randomSeed : Word64.word, (* Deterministic PRNG seed for rounding and LNS neighborhoods. *)
    limits : CpSatLimits.t  (* Resource and pre-allocation ceilings. *)
  }

  (* Default BOP portfolio options with all subsolvers enabled and `CpSatLimits.default`. *)
  val defaultOptions : options

  (* Per-subsolver diagnostic counters collected during a BOP solve. *)
  type stats = {
    satCalls : int,       (* Number of `SatPb` subsolver invocations. *)
    lpSolves : int,       (* Number of LP relaxation solves performed. *)
    lsSteps : int,        (* Total Guided Local Search variable flips evaluated. *)
    lnsRounds : int,      (* Number of LNS neighborhood solves attempted. *)
    completeNodes : int,  (* Branching decisions reported by complete search. *)
    conflicts : int       (* Total conflicts across SAT/PB, LNS, and complete search. *)
  }

  (* Complete result record returned by `solve`. *)
  type solution = {
    status : status,                      (* Termination status of the portfolio solve. *)
    assignment : bool vector,             (* Verified 0-1 assignment of length `numVars` (empty if none). *)
    innerObjective : IntInf.int option,   (* Exact internal minimization sum at `assignment`. *)
    objectiveValue : real,                (* Displayed objective value (`0.0` if no objective or solution). *)
    bestBound : real,                     (* Proven displayed dual bound (`0.0` if none). *)
    innerLowerBound : IntInf.int option,  (* Exact proven integer lower bound on internal objective. *)
    info : string,                        (* Diagnostic validation message or termination summary. *)
    stats : stats                         (* Detailed portfolio execution statistics. *)
  }

  (* ---- Problem Utilities and Solving ---- *)

  (* `statusToString st` returns the canonical uppercase name of `st`. *)
  val statusToString : status -> string

  (* `empty name` returns an empty 0-variable feasibility problem named `name`. *)
  val empty : string -> problem

  (* `validate prob` returns `NONE` if `prob` is structurally valid, or `SOME msg`. *)
  val validate : problem -> string option

  (* `innerObjectiveValue (prob, sol)` computes the exact internal objective sum at `sol`.

     Returns `0` when `prob` has no objective.

     Raises: `CpSatError.Error` with `CpSatError.InvalidModel` if `sol` length mismatches `numVars`. *)
  val innerObjectiveValue : problem * bool vector -> IntInf.int

  (* `objectiveValue (prob, sol)` computes the displayed scaled objective value of `prob` at `sol`.

     Returns `0.0` when `prob` has no objective.

     Raises: `CpSatError.Error` with `CpSatError.InvalidModel` if `sol` length mismatches `numVars`. *)
  val objectiveValue : problem * bool vector -> real

  (* `checkSolution (prob, sol)` returns `NONE` iff `sol` satisfies every constraint of `prob`. *)
  val checkSolution : problem * bool vector -> string option

  (* `toCpModel lim prob` translates `prob` into an equivalent immutable `CpModel.t` under `lim`.

     Raises: `CpSatError.Error` (`InvalidModel` or `LimitExceeded`) if `prob` is invalid or exceeds `lim`. *)
  val toCpModel : CpSatLimits.t -> problem -> CpModel.t

  (* `solve opts prob` validates and solves `prob` using the deterministic BOP portfolio under `opts`.

     Raises: `CpSatError.Error` (`InvalidConfig` or `LimitExceeded`) on invalid options or exceeded limits. *)
  val solve : options -> problem -> solution
end
