(* Bound-constrained nonlinear least squares (`bxnl`, `e04gg`: Trust-Region
   Reflective Coleman-Li and Dogbox with dense, sparse, or graph-colored
   Jacobians) and general constrained robust data fitting (`dataFit`, `e04gn`)
   supporting `L2`, `L1`, `LInf`, `Huber`, `SoftL1`, `Cauchy`, `Arctan`, and
   `ElasticNet` losses with box, linear, and nonlinear constraints.

   Area: Numerical computing and statistics

   Equivalents: NAG Mark 31.1 `E04` (`e04gg` BXNL, `e04gn` robust data
   fitting); SciPy `scipy.optimize.least_squares` (`trf`, `dogbox`).

   See also: `OPT_ERROR`, `OPT_LIMITS`, `OPT_NLP`, `OPT_AUTOGRAD` *)
signature OPT_NLS =
sig
  (* Solver termination outcome shared with `OptLp.status`. *)
  datatype status = datatype OptLp.status

  (* Bound-constrained nonlinear least-squares algorithm selector. *)
  datatype method =
      Trf     (* Coleman-Li Trust-Region Reflective affine-scaling Gauss-Newton (`e04gg`). *)
    | Dogbox  (* Rectangular trust-region dogleg method. *)
    | Auto    (* Automatically selects `Trf` for general box-constrained NLLS. *)

  (* Robust loss function and regularization selector for `dataFit` (`e04gn`). *)
  datatype loss =
      L2                                    (* Standard least squares `0.5 * sum r_i^2`. *)
    | L1                                    (* Exact robust L1 norm `sum |r_i|`. *)
    | LInf                                  (* Exact Chebyshev minimax norm `max_i |r_i|`. *)
    | Huber of real                         (* Huber M-estimator with threshold `delta > 0`. *)
    | SoftL1 of real                        (* Smooth L1 loss `c^2 * (sqrt(1 + (r/c)^2) - 1)` with scale `c > 0`. *)
    | Cauchy of real                        (* Lorentzian / Cauchy loss `0.5 * c^2 * ln(1 + (r/c)^2)` with scale `c > 0`. *)
    | Arctan of real                        (* Redescending arctan loss `0.5 * c^2 * atan((r/c)^2)` with scale `c > 0`. *)
    | ElasticNet of {l1 : real, l2 : real}  (* `0.5 * ||r||_2^2 + l1 * ||x||_1 + 0.5 * l2 * ||x||_2^2`. *)

  (* Bound-constrained nonlinear least-squares problem `min 0.5 ||r(x)||_2^2` s.t. `colLower <= x <= colUpper`. *)
  type problem = {
    n : int,                                                 (* Number of parameters (`>= 0`). *)
    m : int,                                                 (* Number of residual components (`>= 0`). *)
    x0 : RealVector.vector,                                  (* Initial parameter vector of length `n`. *)
    colLower : RealVector.vector,                            (* Parameter lower bounds of length `n`. *)
    colUpper : RealVector.vector,                            (* Parameter upper bounds of length `n`. *)
    evalRes : RealVector.vector -> RealVector.vector,        (* Residual vector callback `r(x)` of length `m`. *)
    evalJac : (RealVector.vector -> Tensor.f64) option,      (* Optional dense `[m, n]` Jacobian callback `J(x)`. *)
    evalJacSparse : (RealVector.vector -> SparseMat.f64) option, (* Optional sparse `[m, n]` Jacobian callback `J(x)`. *)
    jacPattern : (int * int) list option                     (* Optional sparsity pattern for CPR colored FD Jacobian. *)
  }

  (* General constrained robust data-fitting problem (`e04gn`). *)
  type data_fit_problem = {
    n : int,                                                 (* Number of parameters (`>= 0`). *)
    m : int,                                                 (* Number of residual observations (`>= 0`). *)
    x0 : RealVector.vector,                                  (* Initial parameter vector of length `n`. *)
    colLower : RealVector.vector,                            (* Parameter lower bounds of length `n`. *)
    colUpper : RealVector.vector,                            (* Parameter upper bounds of length `n`. *)
    evalRes : RealVector.vector -> RealVector.vector,        (* Residual vector callback `r(x)` of length `m`. *)
    evalJac : (RealVector.vector -> Tensor.f64) option,      (* Optional dense `[m, n]` Jacobian callback `J(x)`. *)
    loss : loss,                                             (* Loss function (`L2`, `L1`, `LInf`, `Huber`, `SoftL1`, `Cauchy`, `Arctan`, `ElasticNet`). *)
    linA : SparseMat.f64 option,                             (* Optional `[mLin, n]` linear constraint matrix. *)
    linLower : RealVector.vector option,                     (* Optional linear constraint lower bounds. *)
    linUpper : RealVector.vector option,                     (* Optional linear constraint upper bounds. *)
    mCon : int,                                              (* Number of nonlinear constraints `c(x)` (`>= 0`). *)
    conLower : RealVector.vector,                            (* Nonlinear constraint lower bounds of length `mCon`. *)
    conUpper : RealVector.vector,                            (* Nonlinear constraint upper bounds of length `mCon`. *)
    evalCon : (RealVector.vector -> RealVector.vector) option, (* Optional nonlinear constraint map `c(x)`. *)
    evalConJac : (RealVector.vector -> SparseMat.f64) option (* Optional sparse `[mCon, n]` constraint Jacobian. *)
  }

  (* Configuration options for nonlinear least-squares and robust data-fitting solvers. *)
  type options = {
    method : method,         (* Box-constrained NLLS engine (`Trf`, `Dogbox`, or `Auto`). *)
    tolGrad : real,          (* Projected / Coleman-Li gradient optimality tolerance (`> 0.0`). *)
    tolStep : real,          (* Relative step-length convergence tolerance (`> 0.0`). *)
    tolCost : real,          (* Relative cost-decrease convergence tolerance (`> 0.0`). *)
    maxIter : int,           (* Maximum trust-region or NLP iterations (`> 0`). *)
    maxFuncEvals : int,      (* Maximum residual evaluations (`> 0`). *)
    initTrustRadius : real,  (* Initial trust-region radius (`> 0.0`). *)
    limits : OptLimits.t     (* Pre-allocation dimension, nonzero, iteration, and evaluation limits. *)
  }

  (* Solution record returned by `bxnl` and `dataFit`. *)
  type solution = {
    status : status,              (* Solver termination status. *)
    cost : real,                  (* Final scalar loss value at `x` (`0.5 * ||r||_2^2` for `L2`). *)
    x : RealVector.vector,        (* Optimal parameter vector of length `n`. *)
    residuals : RealVector.vector,(* Residual vector `r(x)` of length `m`. *)
    gradNorm : real,              (* Final projected / scaled gradient infinity-norm optimality measure. *)
    primalRes : real,             (* Maximum bound or general constraint violation. *)
    iterations : int,             (* Total iterations performed. *)
    funcEvals : int               (* Total residual evaluations performed. *)
  }

  (* Default NLLS options (`Auto`, tolerances `1e~8`, `maxIter = 500`, `maxFuncEvals = 10000`, `initTrustRadius = 1.0`). *)
  val defaultOptions : options

  (* `bxnl opts prob` solves bound-constrained nonlinear least squares `prob` via TRF or Dogbox.

     Equivalents: NAG `e04gg` (`nag_opt_handle_solve_bxnl`); SciPy `scipy.optimize.least_squares`.

     Raises: `OptError.Error` (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`). *)
  val bxnl : options -> problem -> solution

  (* `dataFit opts prob` solves general constrained robust data fitting `prob` under the configured loss.

     Equivalents: NAG `e04gn` (`nag_opt_handle_solve_nldf`); SciPy `scipy.optimize.least_squares(loss=...)`.

     Raises: `OptError.Error` (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`). *)
  val dataFit : options -> data_fit_problem -> solution
end
