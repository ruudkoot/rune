(* Derivative-free optimization (DFO) solvers requiring zero derivatives:
   - Powell `newuoa` (unconstrained quadratic-interpolation trust region),
   - Powell `bobyqa` (`e04jd`/`e04je`, bound-constrained quadratic-interpolation
     trust region with TRSBOX active-set trust-region subproblem),
   - Powell `cobyla` (linear-interpolation trust region for nonlinearly
     constrained derivative-free optimization),
   - Cartis-Fiala-Marten-Roberts `dfoLs` (`e04ff`/`e04fg`, derivative-free
     Gauss-Newton trust region for bound-constrained nonlinear least squares),
   - Nelder-Mead simplex search (`nelderMead`, `e04cb`).

   Area: Numerical computing and statistics

   Equivalents: NAG Mark 31.1 `E04` (`e04jd`/`e04je` BOBYQA, `e04ff`/`e04fg`
   DFO-LS, `e04cb` Nelder-Mead); Powell `NEWUOA`, `BOBYQA`, `COBYLA`;
   `DFO-LS`; SciPy `scipy.optimize.minimize` (`COBYLA`, `Nelder-Mead`).

   See also: `OPT_ERROR`, `OPT_LIMITS`, `OPT_NLS`, `OPT_SOCP` *)
signature OPT_DFO =
sig
  (* Solver termination outcome shared with `OptLp.status`. *)
  datatype status = datatype OptLp.status

  (* Optimization direction shared with `OptLp.sense`. *)
  datatype sense = datatype OptLp.sense

  (* Configuration options shared across derivative-free trust-region and simplex solvers. *)
  type options = {
    rhoBeg : real,        (* Initial trust-region radius or simplex step size (`> rhoEnd > 0.0`). *)
    rhoEnd : real,        (* Final termination trust-region radius (`> 0.0`). *)
    numInterp : int option, (* Optional interpolation point count for `newuoa`/`bobyqa` (defaults to `2*n + 1`). *)
    maxFuncEvals : int,   (* Maximum objective or residual evaluations (`> 0`). *)
    limits : OptLimits.t  (* Pre-allocation dimension and evaluation limits. *)
  }

  (* Solution record returned by `newuoa`, `bobyqa`, `cobyla`, and `nelderMead`. *)
  type solution = {
    status : status,       (* Solver termination status. *)
    objVal : real,         (* Best objective value found at `x`. *)
    x : RealVector.vector, (* Best parameter vector of length `n`. *)
    primalRes : real,      (* Maximum bound or nonlinear constraint violation at `x`. *)
    funcEvals : int,       (* Total objective evaluations performed. *)
    iterations : int       (* Total trust-region or simplex iterations performed. *)
  }

  (* Solution record returned by derivative-free Gauss-Newton `dfoLs`. *)
  type ls_solution = {
    status : status,              (* Solver termination status. *)
    cost : real,                  (* Final least-squares cost `0.5 * ||r(x)||_2^2`. *)
    x : RealVector.vector,        (* Optimal parameter vector of length `n`. *)
    residuals : RealVector.vector,(* Residual vector `r(x)` of length `m`. *)
    primalRes : real,             (* Maximum bound violation at `x`. *)
    funcEvals : int,              (* Total residual vector evaluations performed. *)
    iterations : int              (* Total trust-region iterations performed. *)
  }

  (* Default DFO options (`rhoBeg = 0.5`, `rhoEnd = 1e~6`, `numInterp = NONE`, `maxFuncEvals = 5000`). *)
  val defaultOptions : options

  (* `newuoa opts prob` minimizes or maximizes smooth unconstrained `prob` via Powell's NEWUOA.

     Equivalents: Powell (2006) `NEWUOA`.

     Raises: `OptError.Error` (`InvalidConfig`, `InvalidModel`, `NonFiniteInput`, or `LimitExceeded`). *)
  val newuoa : options -> {
    sense : sense,
    x0 : RealVector.vector,
    evalObj : RealVector.vector -> real
  } -> solution

  (* `bobyqa opts prob` solves bound-constrained derivative-free `prob` via Powell's BOBYQA.

     Equivalents: NAG `e04jd` / `e04je` (`nag_opt_handle_solve_dfno`); Powell (2009) `BOBYQA`.

     Raises: `OptError.Error` (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`). *)
  val bobyqa : options -> {
    sense : sense,
    x0 : RealVector.vector,
    colLower : RealVector.vector,
    colUpper : RealVector.vector,
    evalObj : RealVector.vector -> real
  } -> solution

  (* `cobyla opts prob` solves nonlinearly constrained derivative-free `prob` via Powell's COBYLA.

     Equivalents: Powell (1994) `COBYLA`; SciPy `scipy.optimize.minimize(method="COBYLA")`.

     Raises: `OptError.Error` (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`). *)
  val cobyla : options -> {
    sense : sense,
    x0 : RealVector.vector,
    colLower : RealVector.vector,
    colUpper : RealVector.vector,
    conLower : RealVector.vector,
    conUpper : RealVector.vector,
    evalObj : RealVector.vector -> real,
    evalCon : RealVector.vector -> RealVector.vector
  } -> solution

  (* `dfoLs opts prob` solves bound-constrained derivative-free NLLS `min 0.5 ||r(x)||_2^2` via DFO-LS.

     Equivalents: NAG `e04ff` / `e04fg` (`nag_opt_handle_solve_dfo_ls`); Cartis et al. (2019) `DFO-LS`.

     Raises: `OptError.Error` (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`). *)
  val dfoLs : options -> {
    x0 : RealVector.vector,
    colLower : RealVector.vector,
    colUpper : RealVector.vector,
    m : int,
    evalRes : RealVector.vector -> RealVector.vector
  } -> ls_solution

  (* `nelderMead opts prob` solves unconstrained derivative-free `prob` via Nelder-Mead simplex search.

     Equivalents: NAG `e04cb` (`nag_opt_simplex`); SciPy `scipy.optimize.minimize(method="Nelder-Mead")`.

     Raises: `OptError.Error` (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`). *)
  val nelderMead : options -> {
    sense : sense,
    x0 : RealVector.vector,
    step : RealVector.vector option,
    evalObj : RealVector.vector -> real
  } -> solution
end
