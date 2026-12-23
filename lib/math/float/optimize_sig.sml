(* 1D root-finding and nonlinear optimization: Brent, Levenberg-Marquardt,
   Nelder-Mead, L-BFGS, L-BFGS-B, OWL-QN, conjugate gradient, and Tensor.f64 solvers.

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

  (* Result of a `Tensor.f64` optimization solve. *)
  type tensor_opt_result = {
    params : Tensor.f64,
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

  (* `lbfgsB spec` minimizes `objective` subject to box bounds `lower[i] <= x[i] <= upper[i]`.

     Uses Byrd-Lu-Nocedal-Zhu generalized Cauchy point and compact L-BFGS subspace minimization over the free variables.

     Raises: `OptimizationError` on invalid bounds, empty initial vector, or non-finite values. *)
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

     Raises: `OptimizationError` on negative or mismatched `l1Weights`, invalid parameters, or non-finite values. *)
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

  (* `lbfgsTensor spec` minimizes `objective` over unboxed `Tensor.f64` without boxing copies.

     Raises: `OptimizationError` on empty initial tensor, invalid parameters, or non-finite values. *)
  val lbfgsTensor : {
    objective : Tensor.f64 -> real,
    grad : Tensor.f64 -> Tensor.f64,
    initial : Tensor.f64,
    historySize : int,
    gradTol : real,
    stepTol : real,
    maxIter : int
  } -> tensor_opt_result

  (* `lbfgsBTensor spec` minimizes `objective` over `Tensor.f64` with optional box bounds.

     Negative infinity in `lower` and positive infinity in `upper` denote unbounded coordinates.

     Raises: `OptimizationError` on invalid bounds, shape mismatch, or non-finite values. *)
  val lbfgsBTensor : {
    objective : Tensor.f64 -> real,
    grad : Tensor.f64 -> Tensor.f64,
    initial : Tensor.f64,
    lower : Tensor.f64 option,
    upper : Tensor.f64 option,
    historySize : int,
    gradTol : real,
    stepTol : real,
    maxIter : int
  } -> tensor_opt_result

  (* `owlqnTensor spec` minimizes `objective x + sum_i l1Weights[i] * |x[i]|` over unboxed `Tensor.f64`.

     Raises: `OptimizationError` on negative or mismatched `l1Weights`, invalid parameters, or non-finite values. *)
  val owlqnTensor : {
    objective : Tensor.f64 -> real,
    grad : Tensor.f64 -> Tensor.f64,
    initial : Tensor.f64,
    l1Weights : Tensor.f64,
    historySize : int,
    gradTol : real,
    stepTol : real,
    maxIter : int
  } -> tensor_opt_result

  (* `conjugateGradientTensor spec` minimizes `objective` via Polak-Ribiere+ CG over unboxed `Tensor.f64`.

     Raises: `OptimizationError` on empty initial tensor, invalid parameters, or non-finite values. *)
  val conjugateGradientTensor : {
    objective : Tensor.f64 -> real,
    grad : Tensor.f64 -> Tensor.f64,
    initial : Tensor.f64,
    gradTol : real,
    maxIter : int
  } -> tensor_opt_result
end
