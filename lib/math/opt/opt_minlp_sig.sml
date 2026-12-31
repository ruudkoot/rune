(* Mixed-Integer Nonlinear Programming (MINLP) solvers combining Duran-Grossmann
   Outer Approximation (`OuterApprox`, alternating `OptMilp` master problems and
   `OptNlp` continuous subproblems) with Nonlinear Branch-and-Bound
   (`BranchAndBound`, for general and non-convex MINLPs).

   Area: Numerical computing and statistics

   Equivalents: NAG Mark 31.1 `H` (`h02da` MINLP); `Bonmin` (`B-OA`, `B-BB`);
   Duran & Grossmann (1986).

   See also: `OPT_ERROR`, `OPT_LIMITS`, `OPT_MILP`, `OPT_NLP`, `OPT_MODEL` *)
signature OPT_MINLP =
sig
  (* Solver termination outcome shared with `OptLp.status`. *)
  datatype status = datatype OptLp.status

  (* Optimization direction shared with `OptLp.sense`. *)
  datatype sense = datatype OptLp.sense

  (* Variable integrality kind shared with `OptMilp.var_kind`. *)
  datatype var_kind = datatype OptMilp.var_kind

  (* MINLP solution algorithm selector. *)
  datatype method =
      OuterApprox     (* Duran-Grossmann Outer Approximation alternating `OptMilp` and `OptNlp`. *)
    | BranchAndBound  (* Nonlinear Branch-and-Bound over continuous `OptNlp` relaxations. *)
    | Auto            (* Automatically selects `OuterApprox` or `BranchAndBound`. *)

  (* Mixed-integer nonlinear programming problem specification. *)
  type problem = {
    sense : sense,                                              (* Optimization direction (`Minimize` or `Maximize`). *)
    n : int,                                                    (* Total number of variables (`>= 0`). *)
    m : int,                                                    (* Number of nonlinear constraints `c(x)` (`>= 0`). *)
    x0 : RealVector.vector,                                     (* Initial starting point of length `n`. *)
    colLower : RealVector.vector,                               (* Variable lower bounds of length `n`. *)
    colUpper : RealVector.vector,                               (* Variable upper bounds of length `n`. *)
    varKinds : var_kind vector,                                 (* Variable integrality kinds (`0..n-1`). *)
    conLower : RealVector.vector,                               (* Nonlinear constraint lower bounds of length `m`. *)
    conUpper : RealVector.vector,                               (* Nonlinear constraint upper bounds of length `m`. *)
    evalObj : RealVector.vector -> real,                        (* Objective function `f(x)`. *)
    evalGrad : (RealVector.vector -> RealVector.vector) option, (* Optional analytic gradient `grad f(x)`. *)
    evalCon : (RealVector.vector -> RealVector.vector) option,  (* Optional nonlinear constraint map `c(x)`. *)
    evalJac : (RealVector.vector -> SparseMat.f64) option,      (* Optional sparse `[m, n]` Jacobian `J(x)`. *)
    evalHessLag : (RealVector.vector * real * RealVector.vector -> SparseMat.f64) option,
                                                                (* Optional sparse `[n, n]` Lagrangian Hessian. *)
    linA : SparseMat.f64 option,                                (* Optional `[mLin, n]` linear constraints. *)
    linLower : RealVector.vector option,                        (* Optional linear constraint lower bounds. *)
    linUpper : RealVector.vector option                         (* Optional linear constraint upper bounds. *)
  }

  (* Configuration options for MINLP solvers. *)
  type options = {
    method : method,             (* Solver strategy (`OuterApprox`, `BranchAndBound`, or `Auto`). *)
    tolInt : real,               (* Integrality tolerance (`> 0.0`, default `1e~5`). *)
    tolFeas : real,              (* Primal constraint feasibility tolerance (`> 0.0`). *)
    tolGap : real,               (* Relative optimality gap tolerance (`>= 0.0`). *)
    maxNodes : int,              (* Maximum B&B nodes or OA major iterations (`> 0`, capped by `limits.maxBbNodes`). *)
    nlpOptions : OptNlp.options, (* Underlying continuous NLP solver configuration. *)
    milpOptions : OptMilp.options, (* Underlying MILP master solver configuration (for `OuterApprox`). *)
    limits : OptLimits.t         (* Pre-allocation dimension, iteration, and node limits. *)
  }

  (* MINLP solution record reporting incumbent, dual bound, relative gap, and subproblem counts. *)
  type solution = {
    status : status,       (* Solver termination status. *)
    bestObj : real,        (* Best integer-feasible objective value found. *)
    bestBound : real,      (* Best lower/upper dual bound from relaxations or OA master. *)
    gap : real,            (* Relative optimality gap `|bestObj - bestBound| / max(1.0, |bestObj|)`. *)
    x : RealVector.vector, (* Best integer-feasible solution vector of length `n`. *)
    primalRes : real,      (* Maximum constraint, bound, or integrality violation at `x`. *)
    nodesExplored : int,   (* Total B&B nodes or OA outer iterations executed. *)
    nlpSolves : int,       (* Total continuous `OptNlp` subproblems solved. *)
    milpSolves : int       (* Total `OptMilp` master problems solved. *)
  }

  (* Default MINLP options (`Auto`, `tolInt = 1e~5`, `tolFeas = 1e~6`, `tolGap = 1e~5`, `maxNodes = 500`). *)
  val defaultOptions : options

  (* `solve opts prob` solves MINLP `prob` via Outer Approximation or Nonlinear Branch-and-Bound.

     Equivalents: NAG `h02da` (`nag_mip_minlp`); `Bonmin`.

     Raises: `OptError.Error` (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`). *)
  val solve : options -> problem -> solution

  (* `outerApprox opts prob` solves convex MINLP `prob` via Duran-Grossmann Outer Approximation.

     Raises: `OptError.Error` on invalid configuration, model, non-finite inputs, or limits. *)
  val outerApprox : options -> problem -> solution

  (* `branchAndBound opts prob` solves general or non-convex MINLP `prob` via Nonlinear Branch-and-Bound.

     Raises: `OptError.Error` on invalid configuration, model, non-finite inputs, or limits. *)
  val branchAndBound : options -> problem -> solution
end
