(* Combinatorial operations research solvers covering NAG Chapter `H` routines:
   - `transportation` (`h03ab`) bridging `GraphFlow` network simplex,
   - `assignment` bridging `GraphMatch` Hungarian and Jonker-Volgenant solvers,
   - `tsp` (`h03bb`) bridging `GraphExact` exact TSP (small/medium) plus
     2-opt / 3-opt / Lin-Kernighan iterated local search (larger instances),
   - `bestSubset` (`h05aa`/`h05ab`) exact branch-and-bound best-k-subset
     selection over monotone user objectives,
   - `knapsack01` and `knapsackBounded` (exact dynamic programming and
     Horowitz-Sahni branch-and-bound).

   Area: Numerical computing and statistics

   Equivalents: NAG Mark 31.1 `H` (`h03ab` transportation, `h03bb` TSP,
   `h05aa`/`h05ab` best subset selection); `NetworkX`; SciPy
   `scipy.optimize.linear_sum_assignment`; `GraphFlow`, `GraphMatch`, `GraphExact`.

   See also: `OPT_ERROR`, `OPT_LIMITS`, `GRAPH_FLOW`, `GRAPH_MATCH`, `GRAPH_EXACT` *)
signature OPT_OR =
sig
  (* Solver termination outcome shared with `OptLp.status`. *)
  datatype status = datatype OptLp.status

  (* Optimization direction shared with `OptLp.sense`. *)
  datatype sense = datatype OptLp.sense

  (* Algorithm selector for linear sum assignment (`assignment`). *)
  datatype assign_method =
      Hungarian       (* Classic O(n^3) Kuhn-Munkres Hungarian method via `GraphMatch.hungarian`. *)
    | JonkerVolgenant (* Shortest augmenting path Jonker-Volgenant method via `GraphMatch.jonkerVolgenant`. *)
    | AssignAuto      (* Automatically selects `JonkerVolgenant`. *)

  (* Algorithm selector for the Traveling Salesman Problem (`tsp`, `h03bb`). *)
  datatype tsp_method =
      TspExact      (* Exact Hamiltonian tour via `GraphExact.exactTsp`. *)
    | TspHeuristic  (* Multi-start construction + 2-opt / 3-opt / double-bridge ILS heuristic. *)
    | TspAuto       (* Exact for `n <= 14`, heuristic for larger instances. *)

  (* Monotonicity property of the subset objective in `bestSubset` (`h05aa`/`h05ab`). *)
  datatype monotonicity =
      MonotoneDecreasing  (* Adding elements never increases score (`f(A) <= f(B)` for `B subseteq A`, e.g., RSS). *)
    | MonotoneIncreasing  (* Adding elements never decreases score (`f(A) >= f(B)` for `B subseteq A`). *)

  (* Transportation problem result returned by `transportation` (`h03ab`). *)
  type transport_result = {
    status : status,          (* Solver status (`Optimal` or `Infeasible`). *)
    totalCost : real,         (* Minimum total shipping cost `sum_{i,j} cost[i,j] * flow[i,j]`. *)
    flow : Tensor.f64,        (* Optimal `[m, n]` shipment matrix. *)
    uDual : RealVector.vector,(* Source dual potentials of length `m`. *)
    vDual : RealVector.vector (* Destination dual potentials of length `n`. *)
  }

  (* Linear sum assignment result returned by `assignment`. *)
  type assignment_result = {
    totalCost : real,              (* Optimal total assignment cost or weight. *)
    assignments : (int * int) list,(* Matched `(row, col)` pairs sorted by row. *)
    rowToCol : int option vector,  (* Assigned column index per row (`NONE` if unmatched). *)
    uDual : RealVector.vector,     (* Left dual variables. *)
    vDual : RealVector.vector      (* Right dual variables. *)
  }

  (* Traveling Salesman Problem result returned by `tsp` (`h03bb`). *)
  type tsp_result = {
    status : status,    (* Termination status (`Optimal`, `Suboptimal`, `Infeasible`, or `MaxNodes`). *)
    cost : real,        (* Total length of the returned Hamiltonian tour. *)
    tour : int list,    (* Ordered cyclic permutation of vertices `0 .. n-1`. *)
    isExact : bool      (* `true` iff global optimality was proven by exact solve. *)
  }

  (* Single ranked subset entry returned by `bestSubset` (`h05aa`/`h05ab`). *)
  type subset_entry = {
    indices : int list, (* Sorted 0-based feature indices of cardinality `k`. *)
    score : real        (* Objective score `eval indices`. *)
  }

  (* Best-k-subset branch-and-bound result returned by `bestSubset` (`h05aa`/`h05ab`). *)
  type subset_result = {
    status : status,           (* `Optimal` if exhaustive/pruned search completed, `MaxNodes` if capped. *)
    subsets : subset_entry list,(* Up to `numBest` best subsets ordered from best to worst. *)
    nodesExplored : int,       (* Branch-and-bound search tree nodes visited. *)
    funcEvals : int            (* Total calls to user callback `eval`. *)
  }

  (* Knapsack solution record returned by `knapsack01` and `knapsackBounded`. *)
  type knapsack_result = {
    status : status,      (* `Optimal` if exact optimum proven, else `MaxNodes`. *)
    totalValue : real,    (* Optimal total value `sum v_i * counts[i]`. *)
    totalWeight : real,   (* Total weight `sum w_i * counts[i] <= capacity`. *)
    counts : int vector,  (* Chosen multiplicity per item (`0` or `1` for `knapsack01`, `0..upper[i]` for bounded). *)
    nodesExplored : int   (* Branch-and-bound nodes visited (`0` when solved by exact DP). *)
  }

  (* `transportation spec` solves the transportation problem via `GraphFlow` network simplex.

     Handles balanced (`sum supply = sum demand`) and surplus-supply (`sum supply > sum demand`)
     problems automatically; returns `Infeasible` if `sum supply < sum demand`.

     Equivalents: NAG `h03ab` (`nag_mip_transportation`); `GraphFlow`.

     Raises: `OptError.Error` (`InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`). *)
  val transportation : {
    supply : RealVector.vector,
    demand : RealVector.vector,
    cost : Tensor.f64,
    limits : OptLimits.t option
  } -> transport_result

  (* `assignment spec` solves rectangular linear sum assignment via `GraphMatch`.

     Equivalents: SciPy `scipy.optimize.linear_sum_assignment`; `GraphMatch.jonkerVolgenant`.

     Raises: `OptError.Error` (`ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`). *)
  val assignment : {
    sense : sense,
    cost : Tensor.f64,
    method : assign_method option,
    limits : OptLimits.t option
  } -> assignment_result

  (* `tsp spec` solves symmetric or asymmetric TSP over `[n, n]` distance matrix `dist`.

     Equivalents: NAG `h03bb` (`nag_mip_tsp`); `GraphExact.exactTsp`.

     Raises: `OptError.Error` (`InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`). *)
  val tsp : {
    dist : Tensor.f64,
    method : tsp_method option,
    limits : OptLimits.t option
  } -> tsp_result

  (* `bestSubset spec` finds the `numBest` optimal subsets of size `k` from `{0..n-1}` via branch-and-bound.

     Equivalents: NAG `h05aa` / `h05ab` (`nag_mip_best_subset_given_size`); Furnival-Wilson / Narendra-Fukunaga.

     Raises: `OptError.Error` (`InvalidConfig`, `InvalidModel`, `NonFiniteInput`, or `LimitExceeded`). *)
  val bestSubset : {
    n : int,
    k : int,
    numBest : int,
    sense : sense,
    monotonicity : monotonicity,
    eval : int list -> real,
    limits : OptLimits.t option
  } -> subset_result

  (* `knapsack01 spec` solves the exact 0-1 knapsack problem via DP (integer weights) or Horowitz-Sahni B&B.

     Raises: `OptError.Error` (`InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`). *)
  val knapsack01 : {
    values : RealVector.vector,
    weights : RealVector.vector,
    capacity : real,
    limits : OptLimits.t option
  } -> knapsack_result

  (* `knapsackBounded spec` solves the exact bounded integer knapsack problem (`0 <= x_i <= upper[i]`).

     Raises: `OptError.Error` (`InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`). *)
  val knapsackBounded : {
    values : RealVector.vector,
    weights : RealVector.vector,
    upper : int vector,
    capacity : real,
    limits : OptLimits.t option
  } -> knapsack_result
end
