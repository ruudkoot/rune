(* Zero-tensor 1D root-finding, bounded 1D scalar minimization, and multivariate
   nonlinear optimization over `real` and `real vector`, unified on `MathError.Error`.

   Area: Mathematics, time, and finance

   Equivalents: SciPy `scipy.optimize` (`brentq`, `minimize_scalar`, `least_squares`,
   `minimize`); GSL `gsl_root` / `gsl_min` / `gsl_multimin`; R `uniroot`, `optimize`, `optim`. *)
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

  (* Result of a multivariate optimization solve. *)
  type opt_result = {
    params : real vector,
    objective : real,
    iterations : int,
    converged : bool
  }

  (* `brent spec` finds a root of `f` inside sign-changing bracket `[a, b]` using Brent's method.

     Raises: `MathError.Error` with `MathError.Domain` if `f a` and `f b` do not bracket a root or return non-finite values.

     Example: `Real.abs (#root (brent {f = fn x => x * x - 2.0, a = 1.0, b = 2.0, tol = 1.0e~12, maxIter = 100}) - Math.sqrt 2.0) < 1.0e~11`

     Equivalents: SciPy `scipy.optimize.brentq`; R `uniroot`. *)
  val brent : {
    f : real -> real,
    a : real,
    b : real,
    tol : real,
    maxIter : int
  } -> root_result

  (* `brentMin spec` minimizes scalar `f` on closed interval `[a, b]` using Brent's golden-section / parabolic interpolation method (Brent 1973, Ch. 5).

     Raises: `MathError.Error` with `MathError.Domain` if `a >= b`, `tol <= 0.0`, `maxIter <= 0`, or `f` returns non-finite values.

     Example: `let val r = brentMin {f = fn x => (x - 1.5) * (x - 1.5), a = 0.0, b = 3.0, tol = 1.0e~12, maxIter = 100} in #converged r andalso Real.abs (#argMin r - 1.5) < 1.0e~10 end`

     Equivalents: SciPy `scipy.optimize.minimize_scalar(method="bounded")`; R `optimize`. *)
  val brentMin : {
    f : real -> real,
    a : real,
    b : real,
    tol : real,
    maxIter : int
  } -> min1d_result

  (* `levenbergMarquardt spec` minimizes `0.5 * ||residuals x||_2^2` via damped Gauss-Newton with central-difference Jacobian.

     Raises: `MathError.Error` on empty initial vector, inconsistent residual lengths, or non-finite residual evaluations.

     Equivalents: SciPy `scipy.optimize.least_squares(method="lm")`; MINPACK `lmdif`. *)
  val levenbergMarquardt : {
    residuals : real vector -> real vector,
    initial : real vector,
    tol : real,
    maxIter : int
  } -> opt_result

  (* `nelderMead spec` minimizes scalar `objective` via derivative-free Nelder-Mead simplex search.

     Raises: `MathError.Error` on empty initial vector, mismatched `step` length, or non-finite objective evaluations.

     Equivalents: SciPy `scipy.optimize.minimize(method="Nelder-Mead")`; R `optim(method="Nelder-Mead")`. *)
  val nelderMead : {
    objective : real vector -> real,
    initial : real vector,
    step : real vector,
    tol : real,
    maxIter : int
  } -> opt_result

  (* `lbfgs spec` minimizes `objective` via limited-memory BFGS with analytic gradients and strong Wolfe line search.

     Uses Nocedal-Wright two-loop recursion with `historySize` curvature pairs and stops when `||g||_inf <= gradTol` or `||s||_inf <= stepTol`.

     Raises: `MathError.Error` on invalid parameters, empty initial vector, mismatched gradient length, or non-finite objective/gradient values.

     Example: `#converged (lbfgs {objective = fn v => let val x = Vector.sub (v, 0) - 2.0 in x * x end, grad = fn v => Vector.fromList [2.0 * (Vector.sub (v, 0) - 2.0)], initial = Vector.fromList [0.0], historySize = 5, gradTol = 1.0e~10, stepTol = 1.0e~12, maxIter = 50})`

     Equivalents: SciPy `scipy.optimize.minimize(method="L-BFGS-B")`; Nocedal-Wright `L-BFGS`. *)
  val lbfgs : {
    objective : real vector -> real,
    grad : real vector -> real vector,
    initial : real vector,
    historySize : int,
    gradTol : real,
    stepTol : real,
    maxIter : int
  } -> opt_result

  (* `conjugateGradient spec` minimizes `objective` via Polak-Ribiere+ conjugate gradients and strong Wolfe line search.

     Applies automatic Powell orthogonality restarts and stops when `||g||_inf <= gradTol`.

     Raises: `MathError.Error` on invalid parameters, empty initial vector, mismatched gradient length, or non-finite objective/gradient values.

     Example: `#converged (conjugateGradient {objective = fn v => let val x = Vector.sub (v, 0) + 1.0 in x * x end, grad = fn v => Vector.fromList [2.0 * (Vector.sub (v, 0) + 1.0)], initial = Vector.fromList [3.0], gradTol = 1.0e~10, maxIter = 50})`

     Equivalents: SciPy `scipy.optimize.minimize(method="CG")`. *)
  val conjugateGradient : {
    objective : real vector -> real,
    grad : real vector -> real vector,
    initial : real vector,
    gradTol : real,
    maxIter : int
  } -> opt_result

  (* `lbfgsB spec` minimizes `objective` subject to box bounds `lower[i] <= x[i] <= upper[i]`.

     Uses Byrd-Lu-Nocedal-Zhu generalized Cauchy point and compact L-BFGS subspace minimization over the free variables.

     Raises: `MathError.Error` on invalid bounds, mismatched bound/gradient lengths, empty initial vector, or non-finite values.

     Equivalents: SciPy `scipy.optimize.minimize(method="L-BFGS-B")`. *)
  val lbfgsB : {
    objective : real vector -> real,
    grad : real vector -> real vector,
    initial : real vector,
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
    objective : real vector -> real,
    grad : real vector -> real vector,
    initial : real vector,
    l1Weights : real vector,
    historySize : int,
    gradTol : real,
    stepTol : real,
    maxIter : int
  } -> opt_result
end
