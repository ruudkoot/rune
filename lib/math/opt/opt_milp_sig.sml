(* Sparse Branch-and-Cut Mixed-Integer Linear Programming (MILP) solver over
   `OptLp` featuring domain-propagation presolve, Gomory Mixed-Integer (GMI),
   Mixed-Integer Rounding (MIR), and knapsack cover cutting planes, pseudocost
   and strong branching, best-bound + diving node selection, primal rounding
   and feasibility-pump heuristics, and strict `maxBbNodes` limits in `OptLimits.t`.

   Area: Numerical computing and statistics

   Equivalents: NAG Mark 31.1 `H` (`h02bk` sparse MILP); SciPy
   `scipy.optimize.milp` (`HiGHS`); COIN-OR `CBC`.

   See also: `OPT_ERROR`, `OPT_LIMITS`, `OPT_LP`, `OPT_MINLP`, `OPT_MODEL` *)
signature OPT_MILP =
sig
  (* Solver termination outcome shared with `OptLp.status`. *)
  datatype status = datatype OptLp.status

  (* Optimization direction shared with `OptLp.sense`. *)
  datatype sense = datatype OptLp.sense

  (* Integrality classification of a decision variable. *)
  datatype var_kind =
      Continuous  (* Real-valued continuous decision variable. *)
    | Integer     (* Integer-valued decision variable (`x_j in Z`). *)
    | Binary      (* Binary decision variable (`x_j in {0, 1}`). *)

  (* Branching variable selection strategy. *)
  datatype branch_rule =
      MostFractional     (* Branch on the integer variable closest to 0.5. *)
    | StrongBranch       (* Evaluate candidate fractional variables via dual bound probing. *)
    | PseudocostStrong   (* Hybrid strong branching initialization followed by pseudocost product scoring. *)

  (* Sparse two-sided bounded MILP specification. *)
  type problem = {
    sense : sense,                (* Optimization direction (`Minimize` or `Maximize`). *)
    c : RealVector.vector,        (* Linear objective coefficients of length `n`. *)
    objOffset : real,             (* Constant additive objective offset. *)
    a : SparseMat.f64,            (* Sparse `[m, n]` linear constraint matrix. *)
    rowLower : RealVector.vector, (* Row lower bounds of length `m`. *)
    rowUpper : RealVector.vector, (* Row upper bounds of length `m`. *)
    colLower : RealVector.vector, (* Variable lower bounds of length `n`. *)
    colUpper : RealVector.vector, (* Variable upper bounds of length `n`. *)
    varKinds : var_kind vector    (* Integrality kind of each variable (`0..n-1`). *)
  }

  (* Configuration options for the branch-and-cut MILP solver. *)
  type options = {
    branchRule : branch_rule, (* Variable branching strategy (default `PseudocostStrong`). *)
    enableCuts : bool,        (* Enable root GMI, MIR, and knapsack cover cutting planes. *)
    maxCutRounds : int,       (* Maximum cutting-plane separation rounds at the root (`>= 0`). *)
    enableHeuristics : bool,  (* Enable primal rounding and feasibility-pump heuristics. *)
    tolInt : real,            (* Integrality feasibility tolerance (`> 0.0`, default `1e~6`). *)
    tolFeas : real,           (* Linear constraint/bound feasibility tolerance (`> 0.0`). *)
    tolGap : real,            (* Relative optimality gap stopping tolerance (`>= 0.0`, default `1e~6`). *)
    tolAbsGap : real,         (* Absolute optimality gap stopping tolerance (`>= 0.0`, default `1e~7`). *)
    maxNodes : int,           (* Maximum branch-and-bound tree nodes (`> 0`, further capped by `limits.maxBbNodes`). *)
    limits : OptLimits.t      (* Pre-allocation dimension, nonzero, iteration, and B&B node limits. *)
  }

  (* MILP solution record carrying incumbent, proven dual bound, relative gap, and search statistics. *)
  type solution = {
    status : status,       (* Solver termination status (`Optimal`, `Infeasible`, `Unbounded`, `MaxNodes`, ...). *)
    bestObj : real,        (* Objective value of best integer-feasible incumbent (`posInf`/`negInf` if none). *)
    bestBound : real,      (* Proven dual optimality bound from the branch-and-cut tree. *)
    gap : real,            (* Relative optimality gap `|bestObj - bestBound| / max(1.0, |bestObj|)`. *)
    x : RealVector.vector, (* Best integer-feasible primal vector of length `n` (zeros if none found). *)
    primalRes : real,      (* Maximum linear constraint, bound, or integrality violation at `x`. *)
    nodesExplored : int,   (* Total branch-and-bound nodes evaluated. *)
    cutsAdded : int,       (* Total cutting planes (GMI, MIR, cover) added to the root LP. *)
    lpIterations : int     (* Aggregate LP simplex iterations across all relaxation solves. *)
  }

  (* Default MILP options (`PseudocostStrong`, cuts and heuristics enabled, `tolGap = 1e~6`, `maxNodes = 10000`). *)
  val defaultOptions : options

  (* `solve opts prob` solves sparse MILP `prob` via presolve, cutting planes, heuristics, and branch-and-bound.

     Equivalents: NAG `h02bk` (`nag_mip_ilp_sparse`); SciPy `scipy.optimize.milp` (`HiGHS`).

     Raises: `OptError.Error` (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`). *)
  val solve : options -> problem -> solution
end
