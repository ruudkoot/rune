(* High-order 1D numerical differentiation, multivariate Richardson derivatives,
   complex-step differentiation, and Savitzky-Golay polynomial filters.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `D04` (`d04aa`); SciPy `scipy.signal.savgol_coeffs`
   / `savgol_filter`; Lyness-Moler (1966) Neville extrapolation. *)
signature NUM_DIFF =
sig
  (* ---- Result types ---- *)

  (* High-order 1D derivative table returned by `derivHighOrder` (`derivs[k-1] = f^(k)(x)`). *)
  type deriv_result = {
    derivs : RealVector.vector,
    errors : RealVector.vector,
    evaluations : int
  }

  (* Scalar derivative estimate with error bound and evaluation count. *)
  type scalar_deriv = {
    value : real,
    absError : real,
    evaluations : int
  }

  (* Gradient estimate with componentwise error bounds and evaluation count. *)
  type grad_result = {
    value : RealVector.vector,
    absError : RealVector.vector,
    evaluations : int
  }

  (* Row-major Jacobian or Hessian estimate with elementwise error bounds and evaluation count. *)
  type matrix_deriv = {
    value : RealVector.vector vector,
    absError : RealVector.vector vector,
    evaluations : int
  }

  (* ---- High-order 1D differentiation (`D04AA`) ---- *)

  (* `derivHighOrder spec` computes derivatives `f'(x)` through `f^(maxOrder)(x)` (`1 <= maxOrder <= 14`) via Lyness-Moler Neville extrapolation.

     Parameter `step > 0.0` sets the half-width of the symmetric smooth neighborhood `[x - step, x + step]` around `x`.

     Raises: `MathError.Error` with `MathError.Domain` if `maxOrder < 1`, `maxOrder > 14`, `step <= 0.0`, `x` is non-finite, or `f` returns non-finite values.

     Equivalents: NAG `d04aa` (`nag_deriv_1d_high_order`); Lyness-Moler (1966). *)
  val derivHighOrder : {
    f : real -> real,
    x : real,
    maxOrder : int,
    step : real
  } -> deriv_result

  (* `deriv1d spec` computes the 1st or 2nd derivative (`order = 1` or `2`) of `f` at `x` via Richardson-extrapolated central differences.

     Uses automatic optimal step scaling when `step = NONE`.

     Raises: `MathError.Error` with `MathError.Domain` if `order` is not `1` or `2`, `x` or `step` is invalid, or `f` returns non-finite values. *)
  val deriv1d : {
    f : real -> real,
    x : real,
    step : real option,
    order : int
  } -> scalar_deriv

  (* ---- Multivariate Richardson differentiation ---- *)

  (* `gradient spec` computes the gradient of scalar `f` at `x` via Richardson-extrapolated central differences with automatic step scaling.

     Raises: `MathError.Error` with `MathError.Domain` if `x` is empty or non-finite, `step` is non-positive/non-finite, or `f` returns non-finite values. *)
  val gradient : {
    f : RealVector.vector -> real,
    x : RealVector.vector,
    step : real option
  } -> grad_result

  (* `jacobian spec` computes the row-major Jacobian `J[i][j] = dF_i/dx_j` of `f` at `x` via Richardson-extrapolated central differences.

     Raises: `MathError.Error` with `MathError.Domain` or `MathError.DimensionMismatch` on empty/non-finite `x`, invalid `step`, or inconsistent output lengths. *)
  val jacobian : {
    f : RealVector.vector -> RealVector.vector,
    x : RealVector.vector,
    step : real option
  } -> matrix_deriv

  (* `hessian spec` computes the symmetric Hessian matrix `H[i][j] = d^2f/(dx_i dx_j)` of `f` at `x` via Richardson-extrapolated central differences.

     Raises: `MathError.Error` with `MathError.Domain` if `x` is empty or non-finite, `step` is invalid, or `f` returns non-finite values. *)
  val hessian : {
    f : RealVector.vector -> real,
    x : RealVector.vector,
    step : real option
  } -> matrix_deriv

  (* ---- Complex-step differentiation ---- *)

  (* `complexStepDeriv spec` computes `f'(x) = Im(f(x + i * h)) / h` without subtractive cancellation error.

     Defaults to `h = 1.0e~30 * max(|x|, 1.0)` when `step = NONE`.

     Raises: `MathError.Error` with `MathError.Domain` if `x` is non-finite, `step` is non-positive/non-finite, or `f` returns a non-finite result. *)
  val complexStepDeriv : {
    f : Complex.t -> Complex.t,
    x : real,
    step : real option
  } -> real

  (* ---- Savitzky-Golay weights and filtering ---- *)

  (* `savitzkyGolayWeights spec` computes local polynomial smoothing or derivative weights at `evalAt` over arbitrary distinct `nodes`.

     Solves the shifted Vandermonde least-squares system via Householder QR for `0 <= derivOrder <= polyOrder < length nodes`.

     Raises: `MathError.Error` with `MathError.Domain` or `MathError.Singular` on invalid orders, non-finite inputs, or degenerate nodes.

     Equivalents: SciPy `scipy.signal.savgol_coeffs` (generalized to non-uniform grids). *)
  val savitzkyGolayWeights : {
    nodes : RealVector.vector,
    evalAt : real,
    polyOrder : int,
    derivOrder : int
  } -> RealVector.vector

  (* `savitzkyGolay spec` applies a uniform-grid Savitzky-Golay polynomial smoothing or derivative filter of odd `windowLength` and spacing `delta`.

     Boundary samples use exact polynomial interpolation on the first and last windows (matching `mode="interp"`).

     Raises: `MathError.Error` with `MathError.Domain` if `windowLength` is even or out of range, `delta <= 0.0`, orders are invalid, or `ys` is non-finite.

     Equivalents: SciPy `scipy.signal.savgol_filter`. *)
  val savitzkyGolay : {
    ys : RealVector.vector,
    windowLength : int,
    polyOrder : int,
    derivOrder : int,
    delta : real
  } -> RealVector.vector

  (* `savitzkyGolayNonUniform spec` applies a moving-window Savitzky-Golay filter on strictly monotonic non-uniform abscissae `xs`.

     Raises: `MathError.Error` with `MathError.Domain`, `MathError.DimensionMismatch`, or `MathError.Singular` on invalid grid, window, or polynomial orders. *)
  val savitzkyGolayNonUniform : {
    xs : RealVector.vector,
    ys : RealVector.vector,
    windowLength : int,
    polyOrder : int,
    derivOrder : int
  } -> RealVector.vector
end
