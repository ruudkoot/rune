(* NAG Mark 31.1 Chapter `D04` numerical differentiation compatibility facade.

   Shallow delegation over `NumDiff` exposing canonical NAG `D04` short name
   `d04aa` and descriptive long-name aliases for high-order Neville derivatives,
   Richardson gradient/Jacobian/Hessian, complex-step, and Savitzky-Golay.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `D04` (`d04aa`); `NumDiff`. *)
signature NAG_D04 =
sig
  (* ---- Re-exported result types ---- *)

  (* High-order 1D derivative table (`NumDiff.deriv_result`). *)
  type deriv_result = NumDiff.deriv_result

  (* Scalar derivative estimate (`NumDiff.scalar_deriv`). *)
  type scalar_deriv = NumDiff.scalar_deriv

  (* Gradient estimate (`NumDiff.grad_result`). *)
  type grad_result = NumDiff.grad_result

  (* Row-major Jacobian or Hessian estimate (`NumDiff.matrix_deriv`). *)
  type matrix_deriv = NumDiff.matrix_deriv

  (* ---- Canonical NAG D04 short name ---- *)

  (* `d04aa spec` computes 1D derivatives up to order `maxOrder <= 14` via Lyness-Moler Neville extrapolation.

     Raises: `MathError.Error` if `maxOrder` is outside `[1, 14]`, `step <= 0.0`, or values are non-finite.

     Equivalents: NAG `d04aa` (`nag_numdiff_1d_high_order`); `NumDiff.derivHighOrder`. *)
  val d04aa : {
    f : real -> real,
    x : real,
    maxOrder : int,
    step : real
  } -> deriv_result

  (* ---- Descriptive long-name aliases ---- *)

  (* `nag_numdiff_1d_high_order spec` computes high-order 1D derivatives up to order 14 (`d04aa`).

     Raises: `MathError.Error` on invalid order, step, or non-finite values.

     Equivalents: NAG `d04aa`; `NumDiff.derivHighOrder`. *)
  val nag_numdiff_1d_high_order : {
    f : real -> real,
    x : real,
    maxOrder : int,
    step : real
  } -> deriv_result

  (* `nag_numdiff_1d spec` computes the 1st or 2nd derivative via Richardson central differences.

     Raises: `MathError.Error` if `order` is not `1` or `2`, or inputs/values are invalid.

     Equivalents: `NumDiff.deriv1d`. *)
  val nag_numdiff_1d : {
    f : real -> real,
    x : real,
    step : real option,
    order : int
  } -> scalar_deriv

  (* `nag_numdiff_grad spec` computes the gradient of a scalar function via Richardson differences.

     Raises: `MathError.Error` on empty/non-finite `x`, invalid `step`, or non-finite values.

     Equivalents: `NumDiff.gradient`. *)
  val nag_numdiff_grad : {
    f : RealVector.vector -> real,
    x : RealVector.vector,
    step : real option
  } -> grad_result

  (* `nag_numdiff_jacobian spec` computes the row-major Jacobian via Richardson differences.

     Raises: `MathError.Error` on invalid `x`, invalid `step`, or inconsistent output lengths.

     Equivalents: `NumDiff.jacobian`. *)
  val nag_numdiff_jacobian : {
    f : RealVector.vector -> RealVector.vector,
    x : RealVector.vector,
    step : real option
  } -> matrix_deriv

  (* `nag_numdiff_hessian spec` computes the symmetric Hessian matrix via Richardson differences.

     Raises: `MathError.Error` on empty/non-finite `x`, invalid `step`, or non-finite values.

     Equivalents: `NumDiff.hessian`. *)
  val nag_numdiff_hessian : {
    f : RealVector.vector -> real,
    x : RealVector.vector,
    step : real option
  } -> matrix_deriv

  (* `nag_numdiff_complex_step spec` computes `f'(x)` via cancellation-free complex-step differentiation.

     Raises: `MathError.Error` on non-finite `x`, invalid `step`, or non-finite evaluations.

     Equivalents: `NumDiff.complexStepDeriv`. *)
  val nag_numdiff_complex_step : {
    f : Complex.t -> Complex.t,
    x : real,
    step : real option
  } -> real

  (* `nag_numdiff_savgol_weights spec` computes local Savitzky-Golay polynomial weights over `nodes`.

     Raises: `MathError.Error` on invalid orders, non-finite inputs, or degenerate nodes.

     Equivalents: `NumDiff.savitzkyGolayWeights`. *)
  val nag_numdiff_savgol_weights : {
    nodes : RealVector.vector,
    evalAt : real,
    polyOrder : int,
    derivOrder : int
  } -> RealVector.vector

  (* `nag_numdiff_savgol spec` applies a uniform-grid Savitzky-Golay smoothing or derivative filter.

     Raises: `MathError.Error` on invalid window length, `delta <= 0.0`, orders, or non-finite values.

     Equivalents: `NumDiff.savitzkyGolay`. *)
  val nag_numdiff_savgol : {
    ys : RealVector.vector,
    windowLength : int,
    polyOrder : int,
    derivOrder : int,
    delta : real
  } -> RealVector.vector

  (* `nag_numdiff_savgol_nonuniform spec` applies a Savitzky-Golay filter on non-uniform abscissae.

     Raises: `MathError.Error` on invalid grid, window, orders, or non-finite values.

     Equivalents: `NumDiff.savitzkyGolayNonUniform`. *)
  val nag_numdiff_savgol_nonuniform : {
    xs : RealVector.vector,
    ys : RealVector.vector,
    windowLength : int,
    polyOrder : int,
    derivOrder : int
  } -> RealVector.vector
end
