(* Shallow vendor-isolated Google OR-Tools v10.0 `KnapsackSolver` facade.

   Provides pure immutable handle-passing adapters mirroring OR-Tools
   `KnapsackSolver` (`SolverType`, `Init`, `Solve`, `BestSolutionContains`,
   `IsSolutionOptimal`), delegating all solving to `Knapsack`.

   Area: Numerical computing and statistics

   Equivalents: Google OR-Tools v10.0 `ortools/algorithms/knapsack_solver.h`
   (`KnapsackSolver`).

   See also: `KNAPSACK`, `COMBOPT_LIMITS`, `COMBOPT_ERROR` *)
signature ORTOOLS_KNAPSACK =
sig
  (* Solver type enum mirroring OR-Tools `KnapsackSolver::SolverType`. *)
  datatype solver_type =
      KNAPSACK_BRUTE_FORCE_SOLVER                     (* 1D brute force (`n <= 30`). *)
    | KNAPSACK_64ITEMS_SOLVER                         (* 1D specialized 64-item B&B. *)
    | KNAPSACK_DYNAMIC_PROGRAMMING_SOLVER             (* 1D `O(n C)` table DP. *)
    | KNAPSACK_DIVIDE_AND_CONQUER_SOLVER              (* 1D linear-space Hirschberg DP. *)
    | KNAPSACK_MULTIDIMENSION_BRANCH_AND_BOUND_SOLVER (* Generic d-dimensional B&B. *)
    | KNAPSACK_MULTIDIMENSION_CP_SAT_SOLVER           (* d-dimensional CP-SAT backend. *)
    | KNAPSACK_MULTIDIMENSION_MILP_SOLVER             (* d-dimensional MILP backend. *)

  (* Pure immutable knapsack solver handle (zero mutable state). *)
  type solver

  (* Pure immutable solved knapsack result handle. *)
  type result

  (* `create (solverType, name)` creates a fresh immutable `KnapsackSolver` handle. *)
  val create : solver_type * string -> solver

  (* `withLimits (lim, s)` returns a copy of `s` enforcing resource limits `lim`.

     Raises: `CombOptError.Error` with `LimitExceeded` if `lim` is invalid. *)
  val withLimits : CombOptLimits.t * solver -> solver

  (* `setUseReduction (enabled, s)` enables or disables trivial capacity/item reduction on `s`. *)
  val setUseReduction : bool * solver -> solver

  (* `init {profits, weights, capacities} s` attaches a multi-dimensional knapsack problem to `s`.

     Raises: `CombOptError.Error` on invalid dimensions, negative entries, or exceeded limits. *)
  val init : {
    profits : IntInf.int vector,
    weights : IntInf.int vector vector,
    capacities : IntInf.int vector
  } -> solver -> solver

  (* `getName s` returns the user-provided name of solver `s`. *)
  val getName : solver -> string

  (* `solve s` solves the initialized problem in `s` via `Knapsack.solve`, returning a `result`.

     Raises: `CombOptError.Error` if `s` is uninitialized, unsupported for `solverType`, or exceeds limits. *)
  val solve : solver -> result

  (* `objectiveValue res` returns the exact total profit of `res`. *)
  val objectiveValue : result -> IntInf.int

  (* `bestSolutionContains (res, itemId)` returns `true` iff item `itemId` is packed in `res`.

     Raises: `CombOptError.Error` with `InvalidIndex` if `itemId` is out of range. *)
  val bestSolutionContains : result * int -> bool

  (* `isSolutionOptimal res` returns `true` iff `res` was proven optimal. *)
  val isSolutionOptimal : result -> bool

  (* `underlyingSolution res` extracts the underlying Layer 1 `Knapsack.solution`. *)
  val underlyingSolution : result -> Knapsack.solution
end
