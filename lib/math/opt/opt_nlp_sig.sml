(* Smooth nonlinear programming (NLP) solvers supporting general equality,
   inequality, linear, and box constraints:
   - IPOPT-class filter-line-search primal-dual interior-point method (`Ipm`)
     over `SparseLdlt` with exact Sylvester inertia regularization,
     second-order corrections, and feasibility restoration,
   - SNOPT-class active-set sequential quadratic programming (`Sqp`) with
     Powell-damped BFGS or exact Lagrangian Hessian, elastic-mode QP
     subproblems over `OptQp`, and L1 merit line search,
   - Powell-Hestenes-Rockafellar augmented Lagrangian (`Alm`),
   - Trust-Region Newton-CG (Steihaug-Toint) and SR1 (`TrustRegion`), and
   - First-order active-set box-constrained L-BFGS-B (`Foas`, `e04kf`).

   Sign convention for `Minimize`: the Lagrangian is
   `L(x, yCon, yLin, zLower, zUpper) = f(x) + yCon^T c(x) + yLin^T (A x) - zLower^T (x - colLower) + zUpper^T (colUpper - x)`
   with `zLower >= 0`, `zUpper >= 0`, `y_i >= 0` at active upper bounds,
   `y_i <= 0` at active lower bounds, and stationarity
   `grad f(x) + J(x)^T yCon + A^T yLin - zLower + zUpper = 0`.

   Area: Numerical computing and statistics

   Equivalents: NAG Mark 31.1 `E04` (`e04st` IPOPT, `e04sr`/`e04wd`/`e04uc`/
   `e04uf` SQP, `e04kf` FOAS); `IPOPT`; `SNOPT`; SciPy
   `scipy.optimize.minimize` (`trust-constr`, `SLSQP`, `L-BFGS-B`, `trust-ncg`).

   See also: `OPT_ERROR`, `OPT_LIMITS`, `OPT_QP`, `OPT_AUTOGRAD`, `SPARSE_LDLT` *)
signature OPT_NLP =
sig
  (* Solver termination outcome shared with `OptLp.status`. *)
  datatype status = datatype OptLp.status

  (* Optimization direction shared with `OptLp.sense`. *)
  datatype sense = datatype OptLp.sense

  (* Nonlinear programming solver algorithm selector. *)
  datatype method =
      Ipm          (* IPOPT-class filter-line-search primal-dual interior-point method over `SparseLdlt`. *)
    | Sqp          (* SNOPT-class active-set sequential quadratic programming over `OptQp`. *)
    | Alm          (* Powell-Hestenes-Rockafellar augmented Lagrangian with box-constrained subproblems. *)
    | TrustRegion  (* Trust-Region Newton-CG (Steihaug-Toint) and SR1 solver. *)
    | Foas         (* First-order active-set box-constrained solver (`e04kf`, L-BFGS-B). *)
    | Auto         (* Automatically selects `Foas`, `Ipm`, or `Sqp` based on problem structure. *)

  (* Hessian approximation or exact Lagrangian Hessian mode. *)
  datatype hessian_mode =
      ExactHessian (* Use analytic `evalHessLag` callback when provided, falling back to `Lbfgs`. *)
    | Lbfgs        (* Powell-damped BFGS / limited-memory BFGS Hessian approximation. *)
    | Sr1          (* Symmetric Rank-1 quasi-Newton approximation supporting negative curvature. *)
    | FiniteDiff   (* Central finite-difference approximation of the Lagrangian Hessian. *)

  (* Smooth nonlinear programming problem specification.

     `sense f(x)` subject to `conLower <= c(x) <= conUpper`,
     `linLower <= linA x <= linUpper`, and `colLower <= x <= colUpper`. *)
  type problem = {
    sense : sense,                                                    (* Optimization direction (`Minimize` or `Maximize`). *)
    n : int,                                                          (* Number of decision variables (`>= 0`). *)
    m : int,                                                          (* Number of nonlinear constraints `c(x)` (`>= 0`). *)
    x0 : RealVector.vector,                                           (* Starting point of length `n`. *)
    colLower : RealVector.vector,                                     (* Variable lower bounds of length `n`. *)
    colUpper : RealVector.vector,                                     (* Variable upper bounds of length `n`. *)
    conLower : RealVector.vector,                                     (* Nonlinear constraint lower bounds of length `m`. *)
    conUpper : RealVector.vector,                                     (* Nonlinear constraint upper bounds of length `m`. *)
    evalObj : RealVector.vector -> real,                              (* Objective function `f(x)`. *)
    evalGrad : (RealVector.vector -> RealVector.vector) option,       (* Optional analytic gradient `grad f(x)`. *)
    evalCon : (RealVector.vector -> RealVector.vector) option,        (* Nonlinear constraint map `c(x)` (required when `m > 0`). *)
    evalJac : (RealVector.vector -> SparseMat.f64) option,            (* Optional sparse `[m, n]` Jacobian callback `J(x)`. *)
    evalHessLag : (RealVector.vector * real * RealVector.vector -> SparseMat.f64) option,
                                                                      (* Optional sparse `[n, n]` Hessian `sigma * H_f(x) + sum_i lam_i H_{c_i}(x)`. *)
    linA : SparseMat.f64 option,                                      (* Optional sparse `[mLin, n]` linear constraint matrix. *)
    linLower : RealVector.vector option,                              (* Optional lower bounds of length `mLin` for `linA x`. *)
    linUpper : RealVector.vector option                               (* Optional upper bounds of length `mLin` for `linA x`. *)
  }

  (* Configuration options for nonlinear programming solvers. *)
  type options = {
    method : method,            (* Solver engine (`Ipm`, `Sqp`, `Alm`, `TrustRegion`, `Foas`, or `Auto`). *)
    hessianMode : hessian_mode, (* Hessian computation strategy (`ExactHessian`, `Lbfgs`, `Sr1`, or `FiniteDiff`). *)
    tolFeas : real,             (* Primal constraint/bound feasibility tolerance (`> 0.0`). *)
    tolOpt : real,              (* KKT dual stationarity tolerance (`> 0.0`). *)
    tolComp : real,             (* KKT complementarity tolerance (`> 0.0`). *)
    maxIter : int,              (* Maximum major iterations (`> 0`). *)
    maxFuncEvals : int,         (* Maximum objective/constraint evaluations (`> 0`). *)
    initMu : real,              (* Initial log-barrier parameter for `Ipm` (`> 0.0`). *)
    initTrustRadius : real,     (* Initial trust-region radius for `TrustRegion` (`> 0.0`). *)
    limits : OptLimits.t        (* Pre-allocation dimension, nonzero, iteration, and evaluation limits. *)
  }

  (* Primal-dual NLP solution record with exact KKT stationarity and complementarity diagnostics. *)
  type solution = {
    status : status,           (* Solver termination outcome. *)
    objVal : real,             (* Objective value `f(x)` at returned iterate `x`. *)
    x : RealVector.vector,     (* Decision vector of length `n`. *)
    yCon : RealVector.vector,  (* Lagrange multipliers for nonlinear constraints `c(x)` (length `m`). *)
    yLin : RealVector.vector,  (* Lagrange multipliers for linear constraints `linA x` (length `mLin`). *)
    zLower : RealVector.vector,(* Nonnegative lower-bound multipliers for `x >= colLower` (length `n`). *)
    zUpper : RealVector.vector,(* Nonnegative upper-bound multipliers for `x <= colUpper` (length `n`). *)
    primalRes : real,          (* Maximum primal bound or constraint violation. *)
    dualRes : real,            (* Maximum KKT stationarity residual `||grad L||_inf`. *)
    compRes : real,            (* Maximum KKT complementarity residual. *)
    iterations : int,          (* Major iterations performed. *)
    funcEvals : int            (* Total objective function evaluations performed. *)
  }

  (* Default NLP options (`Auto`, `ExactHessian`, tolerances `1e~7`, `maxIter = 500`, `maxFuncEvals = 10000`). *)
  val defaultOptions : options

  (* `solve opts prob` solves nonlinear program `prob` using the engine selected in `opts`.

     Equivalents: NAG `e04st` / `e04sr` / `e04wd` / `e04uc` / `e04kf`; SciPy `scipy.optimize.minimize`.

     Raises: `OptError.Error` (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`,
     `NonFiniteInput`, `UnsupportedProblemClass`, or `LimitExceeded`). *)
  val solve : options -> problem -> solution

  (* `ipm opts prob` solves `prob` using the IPOPT-class filter-line-search interior-point method.

     Equivalents: NAG `e04st` (`nag_opt_handle_solve_ipopt`); `IPOPT`.

     Raises: `OptError.Error` on invalid configuration, model, non-finite inputs, or limits. *)
  val ipm : options -> problem -> solution

  (* `sqp opts prob` solves `prob` using SNOPT-class active-set sequential quadratic programming.

     Equivalents: NAG `e04sr` / `e04wd` / `e04uc` / `e04uf`; `SNOPT`.

     Raises: `OptError.Error` on invalid configuration, model, non-finite inputs, or limits. *)
  val sqp : options -> problem -> solution

  (* `alm opts prob` solves `prob` using the Powell-Hestenes-Rockafellar augmented Lagrangian method.

     Raises: `OptError.Error` on invalid configuration, model, non-finite inputs, or limits. *)
  val alm : options -> problem -> solution

  (* `trustRegion opts prob` solves `prob` using Trust-Region Newton-CG (Steihaug-Toint) or SR1.

     Equivalents: SciPy `scipy.optimize.minimize` (`trust-ncg` / `trust-exact`).

     Raises: `OptError.Error` on invalid configuration, model, non-finite inputs, or limits. *)
  val trustRegion : options -> problem -> solution

  (* `foas opts prob` solves box-constrained `prob` using first-order active-set L-BFGS-B.

     Equivalents: NAG `e04kf` (`nag_opt_handle_solve_bounds_foas`); SciPy `L-BFGS-B`.

     Raises: `OptError.Error` (`UnsupportedProblemClass` if general constraints are present, or validation errors). *)
  val foas : options -> problem -> solution
end
