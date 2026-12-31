(* Immutable weighted and capacitated Set Cover modeling, heuristics, CFT, and exact solvers.

   Provides a CSR/CSC weighted set cover model with optional side capacity
   constraints, constructive and local search heuristics (Trivial, Random,
   Greedy, Lazy Element Degree, Element-Degree-Scaled Greedy, Steepest Search,
   Guided Local Search, Guided Tabu Search), Caprara-Fischetti-Toth (CFT)
   Lagrangian dual and core pricing, submodel solving, exact MILP/CP-SAT,
   redundant-subset pruning, and independent verification.

   Area: Numerical computing and statistics

   Equivalents: Google OR-Tools v10.0 `ortools/set_cover` (`SetCoverModel`,
   `CapacityModel`, `SetCoverHeuristics`, `SetCoverCft`, `SetCoverMip`).

   See also: `COMBOPT_ERROR`, `COMBOPT_LIMITS`, `OPT_MILP`, `CP_SOLVER` *)
signature SET_COVER =
sig
  (* Abstract immutable weighted and optionally capacitated set cover model. *)
  type model

  (* Single `(subset, element, weight)` term inside a capacity constraint. *)
  type capacity_term = {
    subset : int,      (* 0-based subset index. *)
    element : int,     (* 0-based element index. *)
    weight : IntInf.int (* Signed integer resource weight. *)
  }

  (* Side capacity constraint matching OR-Tools CapacityConstraintProto. *)
  type capacity_constraint = {
    terms : capacity_term vector,  (* Canonical `(subset, element, weight)` terms. *)
    minCapacity : IntInf.int option, (* Optional minimum total weight (`NONE` if unbounded below). *)
    maxCapacity : IntInf.int option  (* Optional maximum total weight (`NONE` if unbounded above). *)
  }

  (* Solver termination outcome aligned with OR-Tools SetCoverSolutionResponse status. *)
  datatype status =
      Undefined  (* Solver status unspecified. *)
    | Optimal    (* Proven optimal feasible cover found. *)
    | Feasible   (* Feasible cover found without optimality proof. *)
    | Infeasible (* No feasible cover exists (uncoverable element or violated capacities). *)
    | Invalid    (* Model failed structural validation. *)

  (* Set cover heuristic, Lagrangian dual, or exact solver selector. *)
  datatype solver_kind =
      Trivial                   (* Trivial sequential subset selection. *)
    | Random                    (* Randomized covering driven by explicit `Random.gen`. *)
    | Greedy                    (* Chvatal greedy minimizing cost per newly covered element. *)
    | LazyElementDegree         (* Lazy priority-queue greedy updating marginal gains on demand. *)
    | ElementDegreeScaledGreedy (* Greedy weighting elements by inverse cover frequency. *)
    | SteepestSearch            (* Steepest-descent 1-to-k swap local search. *)
    | GuidedLocalSearch         (* Guided Local Search (GLS) with adaptive subset cost penalties. *)
    | GuidedTabuSearch          (* Guided Tabu Search with aspiration and recency tenure. *)
    | Cft                       (* Caprara-Fischetti-Toth Lagrangian dual, core pricing, and primal greedy. *)
    | ExactMilp                 (* Exact branch-and-cut MILP solve via `OptMilp`. *)
    | ExactCpSat                (* Exact hybrid CP-SAT solve via `CpSolver`. *)

  (* Configuration parameters for the Caprara-Fischetti-Toth (`Cft`) solver. *)
  type cft_options = {
    maxSubgradientIters : int, (* Maximum subgradient ascent iterations per pricing phase. *)
    initialStepSize : real,    (* Initial Polyak step-size scaling factor (`> 0.0`). *)
    maxPricingRounds : int,    (* Maximum core pricing and column-fixing outer rounds (`>= 1`). *)
    maxCoreMultiplier : int    (* Target core size multiplier relative to `numElements` (`>= 1`). *)
  }

  (* Solver configuration options for `solve`, `solveWithRng`, and `solveSubmodel`. *)
  type options = {
    solver : solver_kind,    (* Selected heuristic or exact algorithm. *)
    maxIterations : int,     (* Maximum search iterations (capped by `limits.maxIterations`). *)
    glsLambda : real,        (* Guided Local Search penalty scaling coefficient (`>= 0.0`). *)
    tabuTenure : int,        (* Tabu tenure in iterations for `GuidedTabuSearch` (`>= 1`). *)
    pruneAfter : bool,       (* Run `pruneRedundant` on heuristic solutions before returning. *)
    cft : cft_options,       (* Caprara-Fischetti-Toth subgradient and pricing parameters. *)
    limits : CombOptLimits.t (* Pre-allocation and iteration resource limits. *)
  }

  (* Complete set cover solution carrying proven lower bound and diagnostics. *)
  type solution = {
    status : status,          (* Solver termination status. *)
    selected : bool vector,   (* Boolean subset selection vector of length `numSubsets`. *)
    selectedSubsets : int list, (* Sorted 0-based indices of selected subsets. *)
    cost : real,              (* Total cost of selected subsets. *)
    lowerBound : real,        (* Proven lower bound (`0.0` if none computed). *)
    isOptimal : bool,         (* `true` iff optimality was proven. *)
    isUnicost : bool,         (* `true` iff all subset costs equal `1.0`. *)
    cardinality : int,        (* Number of selected subsets. *)
    algorithmName : string,   (* Canonical name of the algorithm executed. *)
    iterations : int          (* Number of solver iterations performed. *)
  }

  (* Read-only structural snapshot of an immutable `SetCover.model`. *)
  type model_view = {
    name : string,                       (* Model name. *)
    numElements : int,                   (* Number of elements (rows). *)
    numSubsets : int,                    (* Number of subsets (columns). *)
    subsetCosts : real vector,           (* Non-negative cost of each subset. *)
    subsets : int vector vector,         (* CSC view: sorted element indices per subset. *)
    elementRows : int vector vector,     (* CSR view: sorted subset indices covering each element. *)
    capacities : capacity_constraint vector, (* Attached capacity side-constraints. *)
    isUnicost : bool,                    (* `true` iff all subset costs equal `1.0`. *)
    limits : CombOptLimits.t             (* Active resource limits. *)
  }

  (* Independent feasibility and cost verification report returned by `checkSolution`. *)
  type check_report = {
    feasible : bool,              (* `true` iff all elements are covered and all capacities hold. *)
    cost : real,                  (* Recomputed total cost of selected subsets. *)
    uncoveredElements : int list, (* Sorted 0-based indices of uncovered elements. *)
    violatedCapacities : int list, (* Sorted 0-based indices of violated capacity constraints. *)
    violations : string list      (* Human-readable violation messages. *)
  }

  (* Default Caprara-Fischetti-Toth parameters. *)
  val defaultCftOptions : cft_options

  (* Default set cover options (`Cft`, `pruneAfter = true`, `CombOptLimits.default`). *)
  val defaultOptions : options

  (* `statusToString st` returns the canonical uppercase status name of `st`. *)
  val statusToString : status -> string

  (* `solverToString k` returns the canonical ASCII name of solver kind `k`. *)
  val solverToString : solver_kind -> string

  (* `empty ()` creates an empty set cover model with `CombOptLimits.default`. *)
  val empty : unit -> model

  (* `withName (name, m)` returns a copy of `m` with model name set to `name`. *)
  val withName : string * model -> model

  (* `withLimits (lim, m)` validates `lim` and returns a copy of `m` enforcing `lim`.

     Raises: `CombOptError.Error` with `LimitExceeded` if `lim` is invalid or exceeded by `m`. *)
  val withLimits : CombOptLimits.t * model -> model

  (* `fromSubsets lim spec` builds an immutable CSR/CSC set cover model from subset list `spec`.

     Raises: `CombOptError.Error` on invalid costs, negative indices, or exceeded limits. *)
  val fromSubsets : CombOptLimits.t -> {
    name : string,
    numElements : int option,
    subsets : (real * int list) list,
    capacities : capacity_constraint list
  } -> model

  (* `addSubset {cost, elements} m` appends a subset to `m`, returning `(subsetIdx, m')`.

     Raises: `CombOptError.Error` on invalid cost, negative element, or exceeded limits. *)
  val addSubset : {cost : real, elements : int list} -> model -> int * model

  (* `addCapacityConstraint cap m` attaches capacity side-constraint `cap` to `m`.

     Raises: `CombOptError.Error` on invalid bounds, out-of-range subset/element, or duplicate terms. *)
  val addCapacityConstraint : capacity_constraint -> model -> model

  (* `numElements m` returns the number of elements (rows) in `m`. *)
  val numElements : model -> int

  (* `numSubsets m` returns the number of subsets (columns) in `m`. *)
  val numSubsets : model -> int

  (* `numNonzeros m` returns the total number of `(element, subset)` incidences in `m`. *)
  val numNonzeros : model -> int

  (* `isUnicost m` returns `true` iff every subset in `m` has cost `1.0`. *)
  val isUnicost : model -> bool

  (* `inspect m` returns a complete read-only `model_view` snapshot of `m`. *)
  val inspect : model -> model_view

  (* `reducedCosts (m, duals)` computes Lagrangian reduced costs `c_j - sum_{i in S_j} duals[i]`.

     Raises: `CombOptError.Error` with `InvalidModel` if `Vector.length duals <> numElements m`. *)
  val reducedCosts : model * real vector -> real vector

  (* `pruneRedundant (m, selected)` removes redundant subsets in decreasing cost order preserving feasibility.

     Raises: `CombOptError.Error` with `InvalidModel` if `Vector.length selected <> numSubsets m`. *)
  val pruneRedundant : model * bool vector -> bool vector

  (* `solve opts m` solves `m` deterministically using a fixed default RNG seed.

     Raises: `CombOptError.Error` on invalid options or exceeded limits. *)
  val solve : options -> model -> solution

  (* `solveWithRng opts rng m` solves `m` using explicit `rng` and returns `(solution, rng')`.

     Raises: `CombOptError.Error` on invalid options or exceeded limits. *)
  val solveWithRng : options -> Random.gen -> model -> solution * Random.gen

  (* `solveFromInitial opts rng (m, initSel)` improves or repairs initial selection `initSel` on `m`.

     Raises: `CombOptError.Error` on invalid options, mismatched selection length, or exceeded limits. *)
  val solveFromInitial : options -> Random.gen -> model * bool vector -> solution * Random.gen

  (* `solveSubmodel opts rng (m, focusSubsets, fixedSel)` optimizes only `focusSubsets` keeping other subsets fixed to `fixedSel`.

     Raises: `CombOptError.Error` on invalid options, out-of-range focus indices, or exceeded limits. *)
  val solveSubmodel : options -> Random.gen -> model * int vector * bool vector -> solution * Random.gen

  (* `checkSolution (m, selected)` independently verifies full element coverage, capacities, and total cost. *)
  val checkSolution : model * bool vector -> check_report
end
