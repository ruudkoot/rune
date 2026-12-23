(* Central finite-difference gradient and Hessian verification utilities for
   `'a Autograd.var` functions across `F64`, `F32`, `F16`, and `BF16`.

   External equivalents: PyTorch torch.autograd.gradcheck / gradgradcheck,
   JAX jax.test_util.check_grads.

   Area: Mathematics, time, and finance *)
signature GRAD_CHECK =
sig
  (* Finite-difference perturbation step and comparison tolerances. *)
  type opts = {
    eps : real,       (* Central-difference step size `h`. *)
    rtol : real,      (* Relative error tolerance. *)
    atol : real,      (* Absolute error tolerance. *)
    nondetTol : real  (* Tolerance for checking deterministic function evaluation. *)
  }

  (* Default first-order verification options (`eps = 1e-6`, `rtol = 1e-4`, `atol = 1e-5`). *)
  val defaultOpts : opts

  (* Default second-order verification options (`eps = 1e-4`, `rtol = 1e-3`, `atol = 1e-4`). *)
  val defaultSecondOrderOpts : opts

  (* `check opts f xs` verifies analytic `Autograd.valueAndGradList` against central finite differences.

     Raises: `AutogradError` on unsupported dtypes, dtype mismatches, or non-scalar outputs. *)
  val check :
    opts -> ('a Autograd.var list -> 'a Autograd.var) -> 'a Tensor.t list
    -> {ok : bool, maxAbsErr : real, maxRelErr : real,
        analytic : 'a Tensor.t list, numeric : 'a Tensor.t list}

  (* `checkExn opts f xs` runs `check opts f xs` and raises `AutogradError` on failure.

     Raises: `AutogradError` with `GradCheckFailed` if tolerances are exceeded. *)
  val checkExn : opts -> ('a Autograd.var list -> 'a Autograd.var) -> 'a Tensor.t list -> unit

  (* `checkSecondOrder opts f x` verifies `Autograd.hessian` and `Autograd.hvp` against 2nd-order finite differences.

     Raises: `AutogradError` on non-scalar outputs or invalid inputs. *)
  val checkSecondOrder :
    opts -> (Autograd.f64 -> Autograd.f64) -> Tensor.f64
    -> {ok : bool, maxAbsErr : real, maxRelErr : real}
end
