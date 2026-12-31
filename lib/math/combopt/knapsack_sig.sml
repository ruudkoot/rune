(* Exact single- and multi-dimensional 0-1 integer knapsack solver over `IntInf.int`.

   Implements all six Google OR-Tools v10.0 knapsack algorithms: Brute Force,
   64-Item Branch-and-Bound, Dynamic Programming, Hirschberg linear-space
   Divide-and-Conquer DP, Multi-Dimensional Branch-and-Bound with single-dim
   and surrogate bounds, and CP-SAT / MILP dispatch, plus trivial capacity and
   item reduction and independent verification.

   Area: Numerical computing and statistics

   Equivalents: Google OR-Tools v10.0 `ortools/algorithms/knapsack_solver.h`
   (`KnapsackSolver`).

   See also: `COMBOPT_ERROR`, `COMBOPT_LIMITS`, `CP_SOLVER`, `OPT_MILP` *)
signature KNAPSACK =
sig
  (* Exact knapsack algorithm selector matching OR-Tools `KnapsackSolver::SolverType`. *)
  datatype algorithm =
      BruteForce             (* Exact 1D subset enumeration for up to 30 items. *)
    | BranchAndBound64       (* Specialized 1D branch-and-bound with Dantzig bound for up to 64 items. *)
    | DynamicProgramming     (* Exact 1D `O(n C)` table DP guarded by `maxCapacityDp`. *)
    | DivideAndConquer       (* Exact 1D linear-space `O(C + n)` Hirschberg DP. *)
    | MultiDimBranchAndBound (* Exact d-dimensional B&B with single-constraint and surrogate bounds. *)
    | CpSat                  (* Exact d-dimensional solve via `CpSolver`. *)
    | Milp                   (* Exact d-dimensional solve via `OptMilp`. *)
    | Auto                   (* Automatically picks the most suitable exact solver for `(n, d, C)`. *)

  (* Termination status of a knapsack solve. *)
  datatype status =
      Optimal      (* Proven exact optimal item subset found. *)
    | Feasible     (* Feasible subset found without proven optimality. *)
    | LimitReached (* Iteration or node ceiling reached before proving optimality. *)

  (* Exact arbitrary-precision d-dimensional 0-1 knapsack problem specification. *)
  type problem = {
    profits : IntInf.int vector,        (* Non-negative item profits of length `n`. *)
    weights : IntInf.int vector vector, (* `d` non-negative weight rows, each of length `n`. *)
    capacities : IntInf.int vector      (* `d` non-negative knapsack capacities. *)
  }

  (* Configuration options for `solve`. *)
  type options = {
    algorithm : algorithm,   (* Concrete algorithm or `Auto`. *)
    useReduction : bool,     (* Enable trivial capacity and item reduction prior to solving. *)
    maxNodes : int,          (* Maximum B&B nodes or enumerations (capped by `limits.maxIterations`). *)
    limits : CombOptLimits.t (* Pre-allocation and DP capacity ceilings. *)
  }

  (* Complete exact solution returned by `solve`. *)
  type solution = {
    status : status,           (* Termination outcome. *)
    profit : IntInf.int,       (* Exact total profit of selected items. *)
    upperBound : IntInf.int,   (* Exact proven upper bound on optimal profit. *)
    selected : bool vector,    (* Selection mask of length `n`. *)
    selectedItems : int list,  (* Sorted 0-based indices of selected items. *)
    algorithmUsed : algorithm, (* Concrete algorithm executed. *)
    nodesExplored : int        (* Search nodes or DP steps evaluated. *)
  }

  (* Independent feasibility and profit verification report returned by `checkSolution`. *)
  type check_report = {
    feasible : bool,                   (* `true` iff every capacity constraint is satisfied. *)
    profit : IntInf.int,               (* Exact recomputed profit of the selection. *)
    usedCapacities : IntInf.int vector, (* Exact total weight consumed in each dimension. *)
    violations : string list           (* Human-readable diagnostic messages if infeasible. *)
  }

  (* Default knapsack options (`Auto`, reduction enabled, `maxNodes = 200000`, `CombOptLimits.default`). *)
  val defaultOptions : options

  (* `algorithmToString alg` returns the canonical ASCII name of `alg`. *)
  val algorithmToString : algorithm -> string

  (* `statusToString st` returns the canonical ASCII name of `st`. *)
  val statusToString : status -> string

  (* `validateProblem lim prob` checks dimensions, non-negativity, and `lim` caps on `prob`.

     Raises: `CombOptError.Error` with `InvalidModel` or `LimitExceeded`. *)
  val validateProblem : CombOptLimits.t -> problem -> unit

  (* `solve opts prob` solves multi-dimensional 0-1 knapsack `prob` under options `opts`.

     Equivalents: Google OR-Tools `KnapsackSolver::Solve`.

     Raises: `CombOptError.Error` on invalid options, malformed models, unsupported dimensions, or exceeded limits. *)
  val solve : options -> problem -> solution

  (* `checkSolution (prob, selected)` independently verifies capacity feasibility and exact profit. *)
  val checkSolution : problem * bool vector -> check_report
end
