(* 1D root-finding and unconstrained nonlinear optimization: Brent, Levenberg-Marquardt, and Nelder-Mead.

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
end
