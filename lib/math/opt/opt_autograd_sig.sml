(* Automatic differentiation hooks bridging `Autograd` and `Dual` to
   optimization models, Curtis-Powell-Reid graph-colored sparse Jacobians and
   Hessians, and NAG `e04ya` derivative checking via central finite differences
   and complex-step differentiation.

   Area: Numerical computing and statistics

   Equivalents: NAG Mark 31.1 `E04` (`e04ya` derivative checker);
   SciPy `scipy.optimize.check_grad`; Curtis-Powell-Reid (1974) sparse
   Jacobian coloring; `Autograd` / `Dual`.

   See also: `OPT_ERROR`, `OPT_LIMITS`, `AUTOGRAD`, `DUAL` *)
signature OPT_AUTOGRAD =
sig
  (* Numerical differentiation scheme used by the derivative checker. *)
  datatype diff_method =
      CentralFd    (* Second-order central finite differences `(f(x+h) - f(x-h)) / (2h)`. *)
    | ComplexStep  (* Cancellation-free complex-step `Im(f(x + i*h)) / h` when complex callback is provided. *)

  (* Configuration options for `checkGrad`, `checkJacobian`, and `checkHessian`. *)
  type check_options = {
    step : real option,   (* Perturbation step size (`NONE` chooses automatic optimal scaling). *)
    rtol : real,          (* Relative error tolerance (`>= 0.0`). *)
    atol : real,          (* Absolute error tolerance (`>= 0.0`). *)
    method : diff_method  (* Numerical reference scheme (`CentralFd` or `ComplexStep`). *)
  }

  (* Per-entry diagnostic record comparing an analytic derivative to its numerical reference. *)
  type entry_diag = {
    row : int,      (* Row index (`0` for gradient entries). *)
    col : int,      (* Column / variable index. *)
    analytic : real,(* User-supplied or AD analytic derivative entry. *)
    numeric : real, (* Numerical reference derivative entry. *)
    absErr : real,  (* Absolute discrepancy `|analytic - numeric|`. *)
    relErr : real,  (* Relative discrepancy `|analytic - numeric| / max(1.0, |analytic|, |numeric|)`. *)
    ok : bool       (* `true` iff `absErr <= atol + rtol * max(|analytic|, |numeric|)`. *)
  }

  (* Aggregate derivative verification report produced by the `e04ya` checker. *)
  type check_report = {
    ok : bool,                    (* `true` iff every checked derivative entry passed tolerance. *)
    maxAbsErr : real,             (* Maximum absolute error across all checked entries. *)
    maxRelErr : real,             (* Maximum relative error across all checked entries. *)
    worstEntry : entry_diag option, (* Entry attaining the largest relative-weighted error. *)
    entries : entry_diag list     (* Complete per-entry verification table. *)
  }

  (* Default derivative checker options (`step = NONE`, `rtol = 1e~4`, `atol = 1e~5`, `method = CentralFd`). *)
  val defaultCheckOptions : check_options

  (* ---- Reverse-Mode & Forward-Mode Differentiation ---- *)

  (* `valueAndGrad f x` computes `(f(x), grad f(x))` via reverse-mode `Autograd` on `x`.

     Raises: `OptError.Error` (`NonFiniteInput` or `ShapeMismatch`) on invalid inputs or outputs. *)
  val valueAndGrad : (Autograd.f64 -> Autograd.f64) -> RealVector.vector -> real * RealVector.vector

  (* `grad f x` computes the exact reverse-mode gradient `grad f(x)` via `Autograd`.

     Raises: `OptError.Error` (`NonFiniteInput` or `ShapeMismatch`) on invalid inputs or outputs. *)
  val grad : (Autograd.f64 -> Autograd.f64) -> RealVector.vector -> RealVector.vector

  (* `valueAndGradDual f x` computes `(f(x), grad f(x))` via forward-mode dual numbers.

     Raises: `OptError.Error` (`NonFiniteInput`) if `x`, `f(x)`, or any partial derivative is non-finite. *)
  val valueAndGradDual : (Dual.t vector -> Dual.t) -> RealVector.vector -> real * RealVector.vector

  (* `jacobianDense f x` computes the dense `[m, n]` Jacobian of vector-valued `f` at `x` via reverse-mode AD.

     Raises: `OptError.Error` (`NonFiniteInput` or `ShapeMismatch`) on invalid inputs or non-1D outputs. *)
  val jacobianDense : (Autograd.f64 -> Autograd.f64) -> RealVector.vector -> Tensor.f64

  (* `hvp f (x, v)` computes the exact Hessian-vector product `H_f(x) v` via reverse-over-reverse AD.

     Raises: `OptError.Error` (`NonFiniteInput` or `ShapeMismatch`) if `x` and `v` differ in length or are non-finite. *)
  val hvp : (Autograd.f64 -> Autograd.f64) -> RealVector.vector * RealVector.vector -> RealVector.vector

  (* `hessian f x` computes the exact symmetric `[n, n]` Hessian `H_f(x)` via `Autograd`.

     Raises: `OptError.Error` (`NonFiniteInput` or `ShapeMismatch`) on invalid inputs or outputs. *)
  val hessian : (Autograd.f64 -> Autograd.f64) -> RealVector.vector -> Tensor.f64

  (* ---- Curtis-Powell-Reid Graph Coloring & Sparse Derivatives ---- *)

  (* `colorColumns spec` computes a greedy Welsh-Powell column coloring for sparsity `pattern`.

     Two columns share a conflict edge iff they both appear in the same row of `pattern`.

     Raises: `OptError.Error` (`ShapeMismatch`) if `rows < 0`, `cols < 0`, or any pattern coordinate is out of bounds. *)
  val colorColumns : {
    rows : int,
    cols : int,
    pattern : (int * int) list
  } -> {numColors : int, colors : int vector}

  (* `sparseJacobian spec x` evaluates the exact sparse Jacobian of `f` at `x` using CPR coloring over `Dual`.

     Requires only `numColors` forward passes of `f` instead of `n` passes.

     Raises: `OptError.Error` (`NonFiniteInput` or `ShapeMismatch`) on invalid inputs, pattern, or output dimensions. *)
  val sparseJacobian : {
    f : Dual.t vector -> Dual.t vector,
    rows : int,
    pattern : (int * int) list
  } -> RealVector.vector -> SparseMat.f64

  (* `sparseJacobianFd spec x` evaluates a sparse Jacobian using CPR column coloring and central finite differences.

     Raises: `OptError.Error` (`InvalidConfig`, `NonFiniteInput`, or `ShapeMismatch`) on invalid inputs or pattern. *)
  val sparseJacobianFd : {
    f : RealVector.vector -> RealVector.vector,
    rows : int,
    pattern : (int * int) list,
    step : real option
  } -> RealVector.vector -> SparseMat.f64

  (* `sparseHessian spec x` computes the exact sparse symmetric Hessian using column coloring and `hvp`.

     Raises: `OptError.Error` (`NonFiniteInput` or `ShapeMismatch`) on invalid inputs or pattern. *)
  val sparseHessian : {
    f : Autograd.f64 -> Autograd.f64,
    pattern : (int * int) list
  } -> RealVector.vector -> SparseMat.f64

  (* ---- NAG `e04ya` Derivative Checkers ---- *)

  (* `checkGrad opts spec x` verifies analytic gradient `grad` against central-FD or complex-step derivatives.

     Equivalents: NAG `e04ya` (`nag_opt_check_deriv`); SciPy `scipy.optimize.check_grad`.

     Raises: `OptError.Error` (`InvalidConfig`, `NonFiniteInput`, or `ShapeMismatch`) on invalid options or callbacks. *)
  val checkGrad : check_options -> {
    f : RealVector.vector -> real,
    grad : RealVector.vector -> RealVector.vector,
    fComplex : (Complex.t vector -> Complex.t) option
  } -> RealVector.vector -> check_report

  (* `checkJacobian opts spec x` verifies analytic dense `[m, n]` Jacobian `jac` against numerical derivatives.

     Equivalents: NAG `e04ya` (`nag_opt_check_deriv`).

     Raises: `OptError.Error` (`InvalidConfig`, `NonFiniteInput`, or `ShapeMismatch`) on invalid options or callbacks. *)
  val checkJacobian : check_options -> {
    f : RealVector.vector -> RealVector.vector,
    jac : RealVector.vector -> Tensor.f64,
    fComplex : (Complex.t vector -> Complex.t vector) option
  } -> RealVector.vector -> check_report

  (* `checkHessian opts spec x` verifies analytic dense `[n, n]` Hessian `hess` against derivatives of `grad`.

     Equivalents: NAG `e04ya` / `e04yb` second-derivative verification.

     Raises: `OptError.Error` (`InvalidConfig`, `NonFiniteInput`, or `ShapeMismatch`) on invalid options or callbacks. *)
  val checkHessian : check_options -> {
    grad : RealVector.vector -> RealVector.vector,
    hess : RealVector.vector -> Tensor.f64,
    gradComplex : (Complex.t vector -> Complex.t vector) option
  } -> RealVector.vector -> check_report
end
