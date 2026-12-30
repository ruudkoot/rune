(* Discrete L1 and L-infinity linear fitting (Barrodale-Roberts / Barrodale-Phillips
   simplex with optional `FloatSimplex` optimality certification) and continuous
   Chebyshev minimax polynomial approximation via the second Remez exchange
   algorithm with exact equioscillation certificates.

   Area: Numerical computing and statistics

   Equivalents: NAG Mark 31.1 `E02` (`e02al`, `e02ga`, `e02gc`); Barrodale-Roberts
   ACM TOMS 478; Barrodale-Phillips ACM TOMS 495. *)
signature MINIMAX_FIT =
sig
  (* Result of a discrete L1 linear regression `min ||A x - y||_1`. *)
  type l1_result = {
    coeffs : RealVector.vector,
    l1Norm : real,
    residuals : RealVector.vector,
    rank : int,
    iterations : int
  }

  (* Result of a discrete L-infinity linear regression `min ||A x - y||_inf`. *)
  type linf_result = {
    coeffs : RealVector.vector,
    maxError : real,
    residuals : RealVector.vector,
    rank : int,
    iterations : int
  }

  (* Result of a discrete L-infinity polynomial fit in Chebyshev basis. *)
  type linf_poly_result = {
    poly : ChebFit.poly1d,
    maxError : real,
    residuals : RealVector.vector,
    iterations : int
  }

  (* Result and equioscillation certificate from the continuous second Remez exchange algorithm. *)
  type remez_result = {
    poly : ChebFit.poly1d,
    maxError : real,
    levelError : real,
    referenceNodes : RealVector.vector,
    referenceErrors : RealVector.vector,
    iterations : int,
    converged : bool
  }

  (* `fitL1 {design, rhs, limits}` solves the overdetermined discrete L1 linear fit `min_x ||design @ x - rhs||_1`.

     Raises: `InterpError.Error` on shape mismatch, non-finite inputs, non-convergence, or exceeded limits.

     Equivalents: NAG `e02ga`. *)
  val fitL1 : {
    design : Tensor.f64,
    rhs : RealVector.vector,
    limits : InterpLimits.t option
  } -> l1_result

  (* `fitLinf {design, rhs, limits}` solves the overdetermined discrete L-infinity linear fit `min_x ||design @ x - rhs||_inf`.

     Raises: `InterpError.Error` on shape mismatch, non-finite inputs, non-convergence, or exceeded limits.

     Equivalents: NAG `e02gc`. *)
  val fitLinf : {
    design : Tensor.f64,
    rhs : RealVector.vector,
    limits : InterpLimits.t option
  } -> linf_result

  (* `fitLinfPoly cfg` fits a degree-`degree` Chebyshev polynomial minimizing `max_i |y_i - p(x_i)|` over discrete nodes.

     Raises: `InterpError.Error` on invalid degree, mismatched lengths, insufficient data, non-finite inputs, or exceeded limits.

     Equivalents: NAG `e02al`. *)
  val fitLinfPoly : {
    xs : RealVector.vector,
    ys : RealVector.vector,
    degree : int,
    domain : (real * real) option,
    limits : InterpLimits.t option
  } -> linf_poly_result

  (* `remez cfg` computes the best uniform (minimax) polynomial approximation of degree `degree` to `f` on `[a, b]`.

     Executes the second Remez exchange algorithm and returns an equioscillation certificate with `degree + 2` alternating extrema where `levelError <= trueError <= maxError`.

     Raises: `InterpError.Error` on invalid interval/degree, non-finite function values, singular exchange, or exceeded limits.

     Equivalents: NAG `e02al`. *)
  val remez : {
    f : real -> real,
    a : real,
    b : real,
    degree : int,
    tol : real option,
    maxIter : int option,
    limits : InterpLimits.t option
  } -> remez_result

  (* `verifyOptimumL1 {design, rhs}` computes the exact LP lower bound for `min ||design @ x - rhs||_1` via `FloatSimplex`.

     Raises: `InterpError.Error` on shape mismatch, non-finite inputs, or simplex budget exhaustion. *)
  val verifyOptimumL1 : {
    design : Tensor.f64,
    rhs : RealVector.vector
  } -> real

  (* `verifyOptimumLinf {design, rhs}` computes the exact LP lower bound for `min ||design @ x - rhs||_inf` via `FloatSimplex`.

     Raises: `InterpError.Error` on shape mismatch, non-finite inputs, or simplex budget exhaustion. *)
  val verifyOptimumLinf : {
    design : Tensor.f64,
    rhs : RealVector.vector
  } -> real
end
