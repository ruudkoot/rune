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

  (* Linear constraint `lower <= sum_j coeff_j * x_j <= upper` used by solver callbacks. *)
  type lin_con = {
    name : string,              (* Human-readable constraint name. *)
    coeffs : (int * real) list, (* Sparse `(varIdx, coeff)` linear terms. *)
    lower : real,               (* Lower bound (`Real.negInf` if unbounded below). *)
    upper : real                (* Upper bound (`Real.posInf` if unbounded above). *)
  }

  (* Indicator constraint `x[indicatorVar] = (if activateOnZero then 0 else 1) => lower <= coeffs^T x <= upper`. *)
  type indicator_con = {
    name : string,              (* Human-readable indicator constraint name. *)
    indicatorVar : int,         (* Index of binary indicator variable (`0..n-1`). *)
    activateOnZero : bool,      (* If `true`, activates when `x[indicatorVar] = 0`; else when `= 1`. *)
    coeffs : (int * real) list, (* Sparse `(varIdx, coeff)` terms of the implied linear constraint. *)
    lower : real,               (* Implied linear lower bound (`Real.negInf` if unbounded below). *)
    upper : real                (* Implied linear upper bound (`Real.posInf` if unbounded above). *)
  }

  (* Special Ordered Set (`SOS1` or `SOS2`) constraint over ordered variables and distinct weights. *)
  type sos_con = {
    name : string,        (* Human-readable SOS constraint name. *)
    vars : int vector,    (* Variable indices belonging to the SOS set. *)
    weights : real vector (* Distinct ordering weights (empty for default `1.0, 2.0, ...`). *)
  }

  (* Solver event delivered to a pure functional MIP callback during branch-and-cut. *)
  datatype callback_event =
      MipSolution of {x : RealVector.vector, objVal : real}            (* Candidate feasible integer solution. *)
    | MipNode of {xRelax : RealVector.vector, bound : real, depth : int} (* Solved branch-and-bound node relaxation. *)
    | SolverMessage of string                                          (* Diagnostic solver progress message. *)

  (* Algebraic action returned by a pure functional MIP callback to steer branch-and-cut. *)
  datatype callback_action =
      Continue                          (* Accept the current event and continue search normally. *)
    | AddLazyConstraints of lin_con list (* Add globally valid lazy constraints that may cut off integer points. *)
    | AddUserCuts of lin_con list       (* Add globally valid user cutting planes strengthening LP relaxations. *)
    | AddHint of RealVector.vector      (* Supply a candidate primal vector to test as an incumbent. *)
    | Terminate                         (* Stop branch-and-cut early and return the best solution found. *)

  (* Default MILP options (`PseudocostStrong`, cuts and heuristics enabled, `tolGap = 1e~6`, `maxNodes = 10000`). *)
  val defaultOptions : options

  (* `solve opts prob` solves sparse MILP `prob` via presolve, cutting planes, heuristics, and branch-and-bound.

     Equivalents: NAG `h02bk` (`nag_mip_ilp_sparse`); SciPy `scipy.optimize.milp` (`HiGHS`).

     Raises: `OptError.Error` (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`). *)
  val solve : options -> problem -> solution

  (* `solveExtended opts spec` solves a MILP extended with indicators, SOS1/SOS2, primal hints, and callbacks.

     Handles indicator constraints via tight implied big-M or direct indicator branching when unbounded,
     SOS1 and SOS2 via weighted-average SOS branching, and functional callbacks for lazy constraints,
     user cuts, primal hints, and early termination.

     Equivalents: Google OR-Tools `MathOpt` MIP solver; Gurobi / SCIP branch-and-cut callbacks.

     Raises: `OptError.Error` (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`). *)
  val solveExtended : options -> {
    base : problem,
    indicators : indicator_con list,
    sos1 : sos_con list,
    sos2 : sos_con list,
    hint : RealVector.vector option,
    callback : (callback_event -> callback_action) option
  } -> solution
end
