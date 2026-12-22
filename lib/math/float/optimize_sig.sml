(* 1D root-finding and unconstrained nonlinear optimization: Brent, Levenberg-Marquardt,
   Nelder-Mead, L-BFGS, and Polak-Ribiere+ conjugate gradient.

   Area: Mathematics, time, and finance *)
signature OPTIMIZE =
sig
  (* Raised when a bracket is invalid, an objective returns NaN/Inf, or iteration fails to converge. *)
  exception OptimizationError of string

  (* Result of a safeguarded 1D root solve. *)
  type root_result = {
    root : real,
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

  (* `brent spec` finds a root of `f` inside the sign-changing bracket `[a, b]` using Brent's method.

     Raises: `OptimizationError` if `f a` and `f b` do not bracket a root or return non-finite values.

     Example: `Real.abs (#root (Optimize.brent {f = fn x => x * x - 2.0, a = 1.0, b = 2.0, tol = 1.0e~12, maxIter = 100}) - Math.sqrt 2.0) < 1.0e~11` *)
  val brent : {
    f : real -> real,
    a : real,
    b : real,
    tol : real,
    maxIter : int
  } -> root_result

  (* `levenbergMarquardt spec` minimizes `0.5 * ||residuals x||_2^2` via damped Gauss-Newton with central-difference Jacobian.

     Raises: `OptimizationError` on empty initial vector or non-finite residual evaluations. *)
  val levenbergMarquardt : {
    residuals : real vector -> real vector,
    initial : real vector,
    tol : real,
    maxIter : int
  } -> opt_result

  (* `nelderMead spec` minimizes scalar `objective` via derivative-free Nelder-Mead simplex search.

     Raises: `OptimizationError` on empty initial vector or non-finite objective evaluations. *)
  val nelderMead : {
    objective : real vector -> real,
    initial : real vector,
    step : real vector,
    tol : real,
    maxIter : int
  } -> opt_result

  (* `lbfgs spec` minimizes `objective` via limited-memory BFGS with analytic gradients and strong Wolfe line search.

     Uses Nocedal-Wright two-loop recursion with `historySize` curvature pairs and stops when `||g||_inf <= gradTol` or `||s||_inf <= stepTol`.

     Raises: `OptimizationError` on invalid parameters, empty initial vector, or non-finite objective/gradient values.

     Example: `#converged (Optimize.lbfgs {objective = fn v => let val x = Vector.sub (v, 0) - 2.0 in x * x end, grad = fn v => Vector.fromList [2.0 * (Vector.sub (v, 0) - 2.0)], initial = Vector.fromList [0.0], historySize = 5, gradTol = 1.0e~10, stepTol = 1.0e~12, maxIter = 50})` *)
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

     Raises: `OptimizationError` on invalid parameters, empty initial vector, or non-finite objective/gradient values.

     Example: `#converged (Optimize.conjugateGradient {objective = fn v => let val x = Vector.sub (v, 0) + 1.0 in x * x end, grad = fn v => Vector.fromList [2.0 * (Vector.sub (v, 0) + 1.0)], initial = Vector.fromList [3.0], gradTol = 1.0e~10, maxIter = 50})` *)
  val conjugateGradient : {
    objective : real vector -> real,
    grad : real vector -> real vector,
    initial : real vector,
    gradTol : real,
    maxIter : int
  } -> opt_result
end
