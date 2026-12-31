(* Quadratic Assignment Problem (QAP) exact linearizations and Robust Tabu Search.

   Solves QAPLIB instances minimizing `sum_{i,j} F[i,j] * D[p[i], p[j]]` over
   permutations `p` via exact Kaufman-Broeckx linearizations over `CpSolver`
   or `OptMilp`, deterministic steepest-descent 2-opt, and Taillard's Robust
   Tabu Search with exact O(n) swap delta evaluation and verification.

   Area: Numerical computing and statistics

   Equivalents: Google OR-Tools v10.0 `ortools/util/qap_reader.h` (`QapProblem`);
   QAPLIB benchmarks; Taillard Robust Tabu Search.

   See also: `COMBOPT_ERROR`, `COMBOPT_LIMITS`, `CP_SOLVER`, `OPT_MILP` *)
signature QAP =
sig
  (* Termination status of a QAP solve. *)
  datatype status =
      Optimal      (* Proven optimal facility-to-location permutation found. *)
    | Feasible     (* Valid permutation found without optimality proof. *)
    | Infeasible   (* Problem could not be solved validly. *)
    | LimitReached (* Iteration or solver budget exhausted before proving optimality. *)

  (* QAP exact or heuristic solver selector. *)
  datatype algorithm =
      ExactCpSat (* Exact Kaufman-Broeckx linearization solved via `CpSolver`. *)
    | ExactMilp  (* Exact Kaufman-Broeckx linearization solved via `OptMilp`. *)
    | RobustTabu (* Taillard's deterministic Robust Tabu Search with 2-opt moves. *)
    | TwoOpt     (* Deterministic steepest-descent 2-opt local search. *)
    | Auto       (* Selects `ExactCpSat` for small `n <= 7` and `RobustTabu` for larger `n`. *)

  (* Exact arbitrary-precision QAP instance aligned with QAPLIB. *)
  type problem = {
    name : string,                       (* Instance name. *)
    n : int,                             (* Number of facilities and locations (`n >= 0`). *)
    weights : IntInf.int vector vector,  (* `n x n` flow/weight matrix `F`. *)
    distances : IntInf.int vector vector, (* `n x n` distance matrix `D`. *)
    bestKnown : IntInf.int option        (* Optional published best known cost from QAPLIB. *)
  }

  (* Configuration options for `solve` and `solveWithRng`. *)
  type options = {
    algorithm : algorithm,   (* Concrete solver or `Auto`. *)
    maxIterations : int,     (* Maximum Tabu/2-opt/B&B iterations (capped by `limits.maxIterations`). *)
    tabuMinTenure : int,     (* Minimum tabu tenure (`0` uses `max(2, floor(0.9 n))`). *)
    tabuMaxTenure : int,     (* Maximum tabu tenure (`0` uses `max(3, ceil(1.1 n))`). *)
    numRestarts : int,       (* Number of deterministic multi-start runs for heuristic solvers (`>= 1`). *)
    limits : CombOptLimits.t (* Resource bounds including `maxQapN` and `maxIterations`. *)
  }

  (* QAP solution record carrying exact permutation and objective value. *)
  type solution = {
    status : status,             (* Solver termination status. *)
    permutation : int vector,    (* Bijection `p` mapping facility `i` to location `p[i]`. *)
    cost : IntInf.int,           (* Exact quadratic cost `sum_{i,j} F[i,j] * D[p[i], p[j]]`. *)
    lowerBound : IntInf.int option, (* Proven exact lower bound when available. *)
    algorithmUsed : algorithm,   (* Concrete algorithm executed. *)
    iterations : int             (* Total iterations or search steps performed. *)
  }

  (* Independent bijection and cost verification report returned by `checkSolution`. *)
  type check_report = {
    feasible : bool,         (* `true` iff `permutation` is a valid bijection on `0..n-1`. *)
    cost : IntInf.int,       (* Exact recomputed quadratic objective value. *)
    violations : string list (* Human-readable diagnostic messages if invalid. *)
  }

  (* Default QAP options (`Auto`, `maxIterations = 5000`, `numRestarts = 3`, `CombOptLimits.default`). *)
  val defaultOptions : options

  (* `statusToString st` returns the canonical uppercase status name of `st`. *)
  val statusToString : status -> string

  (* `algorithmToString alg` returns the canonical ASCII name of `alg`. *)
  val algorithmToString : algorithm -> string

  (* `validateProblem lim prob` checks matrix dimensions and `#maxQapN lim` on `prob`.

     Raises: `CombOptError.Error` with `InvalidModel` or `LimitExceeded`. *)
  val validateProblem : CombOptLimits.t -> problem -> unit

  (* `evaluate (prob, perm)` computes exact `sum_{i,j} F[i,j] * D[perm[i], perm[j]]`.

     Raises: `CombOptError.Error` with `InvalidIndex` if `perm` is not a valid bijection on `0..n-1`. *)
  val evaluate : problem * int vector -> IntInf.int

  (* `checkSolution (prob, perm)` independently verifies bijection validity and exact quadratic cost. *)
  val checkSolution : problem * int vector -> check_report

  (* `solve opts prob` solves QAP `prob` deterministically using a fixed default RNG seed.

     Raises: `CombOptError.Error` on invalid options, malformed models, or exceeded limits. *)
  val solve : options -> problem -> solution

  (* `solveWithRng opts rng prob` solves QAP `prob` using explicit `rng`, returning `(solution, rng')`.

     Raises: `CombOptError.Error` on invalid options, malformed models, or exceeded limits. *)
  val solveWithRng : options -> Random.gen -> problem -> solution * Random.gen
end
