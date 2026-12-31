(* 1D root-finding, bounded 1D minimization, and multivariate nonlinear optimization.

   Zero-tensor algorithms over `real` and unboxed `RealVector.vector` (zero-copy
   compatible with Tensor.f64), unified on `MathError.Error`.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `C05` (`c05ay`), `E04` (`e04ab`, `e04cb`,
   `e04dg`, `e04lb`, `e04fc`); SciPy `scipy.optimize` (`brentq`,
   `minimize_scalar`, `least_squares`, `minimize`); R `uniroot`, `optimize`, `optim`. *)
signature OPTIMIZE =
sig
  (* Result of a safeguarded 1D root solve. *)
  type root_result = {
    root : real,
    value : real,
    iterations : int,
    converged : bool
  }

  (* Result of a safeguarded 1D bounded scalar minimization. *)
  type min1d_result = {
    argMin : real,
    value : real,
    iterations : int,
    converged : bool
  }

  (* Result of a multivariate optimization solve over unboxed `RealVector.vector`. *)
  type opt_result = {
    params : RealVector.vector,
    objective : real,
    iterations : int,
    converged : bool
  }

  (* `brent spec` finds a root of `f` inside sign-changing bracket `[a, b]` using Brent's method.

     Raises: `MathError.Error` with `MathError.Domain` if `f a` and `f b` do not bracket a root or return non-finite values.

     Equivalents: NAG `c05ay` (`nag_zero_cont_func_bd_1`); SciPy `scipy.optimize.brentq`; R `uniroot`. *)
  val brent : {
    f : real -> real,
    a : real,
    b : real,
    tol : real,
    maxIter : int
  } -> root_result

  (* `brentMin spec` minimizes scalar `f` on closed interval `[a, b]` using Brent's golden-section / parabolic interpolation method (Brent 1973, Ch. 5).

     Raises: `MathError.Error` with `MathError.Domain` if `a >= b`, `tol <= 0.0`, `maxIter <= 0`, or `f` returns non-finite values.

     Equivalents: NAG `e04ab` (`nag_opt_one_var_no_deriv`); SciPy `scipy.optimize.minimize_scalar(method="bounded")`. *)
  val brentMin : {
    f : real -> real,
    a : real,
    b : real,
    tol : real,
    maxIter : int
  } -> min1d_result

  (* `levenbergMarquardt spec` minimizes `0.5 * ||residuals x||_2^2` via damped Gauss-Newton with central-difference Jacobian.

     Raises: `MathError.Error` on empty initial vector, inconsistent residual lengths, or non-finite residual evaluations.

     Equivalents: NAG `e04fc` (`nag_opt_lsq_no_deriv`); SciPy `scipy.optimize.least_squares(method="lm")`; MINPACK `lmdif`. *)
  val levenbergMarquardt : {
    residuals : RealVector.vector -> RealVector.vector,
    initial : RealVector.vector,
    tol : real,
    maxIter : int
  } -> opt_result

  (* `nelderMead spec` minimizes scalar `objective` via derivative-free Nelder-Mead simplex search.

     Raises: `MathError.Error` on empty initial vector, mismatched `step` length, or non-finite objective evaluations.

     Equivalents: NAG `e04cb` (`nag_opt_simplex`); SciPy `scipy.optimize.minimize(method="Nelder-Mead")`. *)
  val nelderMead : {
    objective : RealVector.vector -> real,
    initial : RealVector.vector,
    step : RealVector.vector,
    tol : real,
    maxIter : int
  } -> opt_result

  (* `lbfgs spec` minimizes `objective` via limited-memory BFGS with analytic gradients and strong Wolfe line search.

     Uses Nocedal-Wright two-loop recursion with `historySize` curvature pairs and stops when `||g||_inf <= gradTol` or `||s||_inf <= stepTol`.

     Raises: `MathError.Error` on invalid parameters, empty initial vector, mismatched gradient length, or non-finite objective/gradient values.

     Equivalents: SciPy `scipy.optimize.minimize(method="L-BFGS-B")`; Nocedal-Wright `L-BFGS`. *)
  val lbfgs : {
    objective : RealVector.vector -> real,
    grad : RealVector.vector -> RealVector.vector,
    initial : RealVector.vector,
    historySize : int,
    gradTol : real,
    stepTol : real,
    maxIter : int
  } -> opt_result

  (* `conjugateGradient spec` minimizes `objective` via Polak-Ribiere+ conjugate gradients and strong Wolfe line search.

     Applies automatic Powell orthogonality restarts and stops when `||g||_inf <= gradTol`.

     Raises: `MathError.Error` on invalid parameters, empty initial vector, mismatched gradient length, or non-finite objective/gradient values.

     Equivalents: NAG `e04dg` (`nag_opt_conj_grad`); SciPy `scipy.optimize.minimize(method="CG")`. *)
  val conjugateGradient : {
    objective : RealVector.vector -> real,
    grad : RealVector.vector -> RealVector.vector,
    initial : RealVector.vector,
    gradTol : real,
    maxIter : int
  } -> opt_result

  (* `lbfgsB spec` minimizes `objective` subject to box bounds `lower[i] <= x[i] <= upper[i]`.

     Uses Byrd-Lu-Nocedal-Zhu generalized Cauchy point and compact L-BFGS subspace minimization over the free variables.

     Raises: `MathError.Error` on invalid bounds, mismatched bound/gradient lengths, empty initial vector, or non-finite values.

     Equivalents: NAG `e04kf` (`nag_opt_handle_solve_bounds_foas`); SciPy `scipy.optimize.minimize(method="L-BFGS-B")`. *)
  val lbfgsB : {
    objective : RealVector.vector -> real,
    grad : RealVector.vector -> RealVector.vector,
    initial : RealVector.vector,
    lower : real option vector,
    upper : real option vector,
    historySize : int,
    gradTol : real,
    stepTol : real,
    maxIter : int
  } -> opt_result

  (* `owlqn spec` minimizes `objective x + sum_i l1Weights[i] * |x[i]|` via Orthant-Wise L-BFGS.

     Uses Andrew-Gao (2007) pseudo-gradients and orthant-projected backtracking line search.

     Raises: `MathError.Error` on negative or mismatched `l1Weights`, invalid parameters, or non-finite values.

     Equivalents: Andrew-Gao (2007) OWL-QN; `liblbfgs` orthant-wise mode. *)
  val owlqn : {
    objective : RealVector.vector -> real,
    grad : RealVector.vector -> RealVector.vector,
    initial : RealVector.vector,
    l1Weights : RealVector.vector,
    historySize : int,
    gradTol : real,
    stepTol : real,
    maxIter : int
  } -> opt_result
end
