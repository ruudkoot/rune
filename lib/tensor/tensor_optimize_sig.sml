(* Continuous nonlinear optimization over `Tensor.f64` parameter tensors:
   L-BFGS, box-constrained L-BFGS-B, orthant-wise L1-regularized OWL-QN, and
   Polak-Ribiere+ conjugate gradients, built over `lib/math/float` `Optimize`.

   Area: Numerical computing and statistics

   Equivalents: SciPy `scipy.optimize.minimize` (`L-BFGS-B`, `CG`);
   PyTorch `torch.optim.LBFGS`; Julia `Optim.jl`. *)
signature TENSOR_OPTIMIZE =
sig
  (* Outcome of a `Tensor.f64` optimization solve. *)
  type opt_result = {
    params : Tensor.f64,
    objective : real,
    iterations : int,
    converged : bool
  }

  (* `lbfgs spec` minimizes `objective` over `Tensor.f64` parameters via limited-memory BFGS with strong Wolfe line search.

     Raises: `TensorError.TensorError` on shape/finiteness mismatch or `MathError.Error` on invalid solver parameters. *)
  val lbfgs : {
    objective : Tensor.f64 -> real,
    grad : Tensor.f64 -> Tensor.f64,
    initial : Tensor.f64,
    historySize : int,
    gradTol : real,
    stepTol : real,
    maxIter : int
  } -> opt_result

  (* `lbfgsB spec` minimizes `objective` over `Tensor.f64` subject to elementwise box bounds `lower <= x <= upper`.

     Raises: `TensorError.TensorError` or `MathError.Error` on invalid bounds, shape mismatch, or non-finite values. *)
  val lbfgsB : {
    objective : Tensor.f64 -> real,
    grad : Tensor.f64 -> Tensor.f64,
    initial : Tensor.f64,
    lower : real option vector,
    upper : real option vector,
    historySize : int,
    gradTol : real,
    stepTol : real,
    maxIter : int
  } -> opt_result

  (* `owlqn spec` minimizes `objective x + sum_i l1Weights[i] * |x[i]|` over `Tensor.f64` via Orthant-Wise L-BFGS.

     Raises: `TensorError.TensorError` or `MathError.Error` on invalid weights, shape mismatch, or non-finite values. *)
  val owlqn : {
    objective : Tensor.f64 -> real,
    grad : Tensor.f64 -> Tensor.f64,
    initial : Tensor.f64,
    l1Weights : Tensor.f64,
    historySize : int,
    gradTol : real,
    stepTol : real,
    maxIter : int
  } -> opt_result

  (* `conjugateGradient spec` minimizes `objective` over `Tensor.f64` via Polak-Ribiere+ conjugate gradients with Powell restarts.

     Raises: `TensorError.TensorError` or `MathError.Error` on invalid parameters or non-finite values. *)
  val conjugateGradient : {
    objective : Tensor.f64 -> real,
    grad : Tensor.f64 -> Tensor.f64,
    initial : Tensor.f64,
    gradTol : real,
    maxIter : int
  } -> opt_result
end
