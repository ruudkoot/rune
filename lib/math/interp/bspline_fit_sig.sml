(* FITPACK-style 1D B-spline curve and 2D tensor-product B-spline surface
   fitting: fixed-knot weighted least squares via banded Givens QR with SVD
   fallback, Dierckx automatic-knot smoothing splines, exact evaluation,
   arbitrary-order partial derivatives, definite integrals, and
   shape-constrained B-spline fitting.

   Area: Numerical computing and statistics

   Equivalents: NAG Mark 31.1 `E02` (`e02ba`, `e02bb`, `e02bc`, `e02bd`,
   `e02be`, `e02bf`, `e02bg`, `e02da`, `e02db`, `e02dc`, `e02dd`, `e02de`,
   `e02df`); SciPy `scipy.interpolate.splrep`, `splev`, `splint`, `bisplrep`,
   `bisplev`. *)
signature BSPLINE_FIT =
sig
  (* Immutable 1D B-spline curve handle. *)
  type curve

  (* Immutable 2D tensor-product B-spline surface handle. *)
  type surface

  (* Linear or shape constraint applied to 1D B-spline coefficients in `fitCurveConstrained`. *)
  datatype shape_constraint =
      NonNegative                                    (* Enforce `s(x) >= 0` everywhere via `c_j >= 0`. *)
    | MonotoneIncreasing                             (* Enforce `s'(x) >= 0` everywhere via `c_{j+1} >= c_j`. *)
    | MonotoneDecreasing                             (* Enforce `s'(x) <= 0` everywhere via `c_{j+1} <= c_j`. *)
    | Convex                                         (* Enforce `s''(x) >= 0` everywhere for degree `>= 2`. *)
    | Concave                                        (* Enforce `s''(x) <= 0` everywhere for degree `>= 2`. *)
    | ClampLeft of {value : real, deriv : real option}  (* Fix left endpoint value and optional slope. *)
    | ClampRight of {value : real, deriv : real option} (* Fix right endpoint value and optional slope. *)
    | Bounds of {lower : real option, upper : real option} (* Enforce constant lower and/or upper control bounds. *)

  (* ---- 1D B-spline curves ---- *)

  (* `fromKnotsCoeffs cfg` wraps an existing validated knot vector and coefficient vector as a `curve`.

     Raises: `InterpError.Error` on invalid knots, degree, or coefficient length mismatch. *)
  val fromKnotsCoeffs : {
    knots : RealVector.vector,
    coeffs : RealVector.vector,
    degree : int,
    extrap : Spline.extrap_mode
  } -> curve

  (* `fitCurveLS cfg` fits a fixed-knot weighted least-squares 1D B-spline curve via banded Givens QR with SVD fallback.

     Raises: `InterpError.Error` on mismatched lengths, non-positive weights, invalid degree/knots, non-finite inputs, or exceeded limits.

     Equivalents: NAG `e02ba`; SciPy `LSQUnivariateSpline`. *)
  val fitCurveLS : {
    xs : RealVector.vector,
    ys : RealVector.vector,
    weights : RealVector.vector option,
    interiorKnots : RealVector.vector,
    degree : int,
    lo : real option,
    hi : real option,
    extrap : Spline.extrap_mode option,
    limits : InterpLimits.t option
  } -> curve

  (* `fitCurveSmooth cfg` computes a Dierckx FITPACK automatic-knot smoothing 1D B-spline with weighted residual at most `smoothing`.

     Selects interior knots adaptively and solves for the smoothing parameter by rational interpolation.

     Raises: `InterpError.Error` on negative `smoothing`, invalid inputs, insufficient data, non-convergence, or exceeded limits.

     Equivalents: NAG `e02be`; SciPy `splrep`, `UnivariateSpline`. *)
  val fitCurveSmooth : {
    xs : RealVector.vector,
    ys : RealVector.vector,
    weights : RealVector.vector option,
    degree : int,
    smoothing : real,
    lo : real option,
    hi : real option,
    maxInteriorKnots : int option,
    extrap : Spline.extrap_mode option,
    limits : InterpLimits.t option
  } -> curve

  (* `fitCurveConstrained cfg` fits a weighted least-squares 1D B-spline curve subject to `constraints` via active-set QP.

     Raises: `InterpError.Error` on infeasible constraints, invalid inputs, non-convergence, or exceeded limits. *)
  val fitCurveConstrained : {
    xs : RealVector.vector,
    ys : RealVector.vector,
    weights : RealVector.vector option,
    interiorKnots : RealVector.vector,
    degree : int,
    lo : real option,
    hi : real option,
    constraints : shape_constraint list,
    extrap : Spline.extrap_mode option,
    limits : InterpLimits.t option
  } -> curve

  (* `curveKnots c` returns the full clamped knot vector of `c`. *)
  val curveKnots : curve -> RealVector.vector

  (* `curveCoeffs c` returns the B-spline control coefficients of `c`. *)
  val curveCoeffs : curve -> RealVector.vector

  (* `curveDegree c` returns the polynomial degree `k` of `c`. *)
  val curveDegree : curve -> int

  (* `curveDomain c` returns the boundary knot interval `(tLo, tHi)` of `c`. *)
  val curveDomain : curve -> real * real

  (* `curveResidual c` returns the weighted squared residual sum of `c` at fit time (`0.0` for `fromKnotsCoeffs`). *)
  val curveResidual : curve -> real

  (* `evalCurve (c, x)` evaluates 1D B-spline `c` at `x`.

     Raises: `InterpError.Error` with `InterpError.NonFiniteInput` if `x` is non-finite.

     Equivalents: NAG `e02bb`; SciPy `splev`. *)
  val evalCurve : curve * real -> real

  (* `evalCurveBatch (c, xs)` evaluates `c` at every element of `f64` tensor `xs`, preserving shape.

     Raises: `InterpError.Error` with `InterpError.NonFiniteInput` if any element of `xs` is non-finite.

     Equivalents: NAG `e02bf`. *)
  val evalCurveBatch : curve * Tensor.f64 -> Tensor.f64

  (* `derivCurve (c, order, x)` evaluates the `order`-th derivative of `c` at `x`.

     Raises: `InterpError.Error` if `order < 0` or `x` is non-finite.

     Equivalents: NAG `e02bg`. *)
  val derivCurve : curve * int * real -> real

  (* `derivCurveAll (c, maxOrder, x)` evaluates derivatives of orders `0 .. maxOrder` of `c` at `x`.

     Raises: `InterpError.Error` if `maxOrder < 0` or `x` is non-finite.

     Equivalents: NAG `e02bc`. *)
  val derivCurveAll : curve * int * real -> RealVector.vector

  (* `integrateCurve (c, a, b)` computes the exact definite integral of `c` over `[a, b]`.

     Raises: `InterpError.Error` if `a` or `b` is non-finite.

     Equivalents: NAG `e02bd`; SciPy `splint`. *)
  val integrateCurve : curve * real * real -> real

  (* ---- 2D tensor-product B-spline surfaces ---- *)

  (* `surfaceFromKnotsCoeffs cfg` wraps validated 2D knot vectors and `[nx, ny]` coefficient matrix as a `surface`.

     Raises: `InterpError.Error` on invalid knots, degrees, or coefficient shape mismatch. *)
  val surfaceFromKnotsCoeffs : {
    knotsX : RealVector.vector,
    knotsY : RealVector.vector,
    coeffs : Tensor.f64,
    degreeX : int,
    degreeY : int,
    extrap : Spline.extrap_mode
  } -> surface

  (* `fitSurfaceLS cfg` fits a fixed-knot weighted least-squares 2D B-spline surface to scattered `(xs, ys, zs)` data.

     Raises: `InterpError.Error` on mismatched lengths, invalid knots/degrees, non-finite inputs, or exceeded limits.

     Equivalents: NAG `e02da`; SciPy `LSQBivariateSpline`. *)
  val fitSurfaceLS : {
    xs : RealVector.vector,
    ys : RealVector.vector,
    zs : RealVector.vector,
    weights : RealVector.vector option,
    interiorKnotsX : RealVector.vector,
    interiorKnotsY : RealVector.vector,
    degreeX : int,
    degreeY : int,
    xRange : (real * real) option,
    yRange : (real * real) option,
    extrap : Spline.extrap_mode option,
    limits : InterpLimits.t option
  } -> surface

  (* `fitSurfaceGridLS cfg` fits a fixed-knot weighted least-squares 2D B-spline surface on rectangular grid `xGrid x yGrid`.

     Raises: `InterpError.Error` on shape mismatch, unsorted grids, invalid knots/degrees, or exceeded limits.

     Equivalents: NAG `e02dc`. *)
  val fitSurfaceGridLS : {
    xGrid : RealVector.vector,
    yGrid : RealVector.vector,
    zGrid : Tensor.f64,
    weightsX : RealVector.vector option,
    weightsY : RealVector.vector option,
    interiorKnotsX : RealVector.vector,
    interiorKnotsY : RealVector.vector,
    degreeX : int,
    degreeY : int,
    extrap : Spline.extrap_mode option,
    limits : InterpLimits.t option
  } -> surface

  (* `fitSurfaceSmooth cfg` computes a Dierckx FITPACK automatic-knot smoothing 2D B-spline surface with weighted residual at most `smoothing`.

     Raises: `InterpError.Error` on negative `smoothing`, invalid inputs, insufficient data, or exceeded limits.

     Equivalents: NAG `e02dd`; SciPy `bisplrep`, `SmoothBivariateSpline`. *)
  val fitSurfaceSmooth : {
    xs : RealVector.vector,
    ys : RealVector.vector,
    zs : RealVector.vector,
    weights : RealVector.vector option,
    degreeX : int,
    degreeY : int,
    smoothing : real,
    xRange : (real * real) option,
    yRange : (real * real) option,
    maxInteriorKnotsX : int option,
    maxInteriorKnotsY : int option,
    extrap : Spline.extrap_mode option,
    limits : InterpLimits.t option
  } -> surface

  (* `surfaceKnotsX s` returns the X-axis full knot vector of `s`. *)
  val surfaceKnotsX : surface -> RealVector.vector

  (* `surfaceKnotsY s` returns the Y-axis full knot vector of `s`. *)
  val surfaceKnotsY : surface -> RealVector.vector

  (* `surfaceCoeffs s` returns the `[nx, ny]` B-spline coefficient tensor of `s`. *)
  val surfaceCoeffs : surface -> Tensor.f64

  (* `surfaceDegrees s` returns `(degreeX, degreeY)` of `s`. *)
  val surfaceDegrees : surface -> int * int

  (* `surfaceDomain s` returns `((xLo, xHi), (yLo, yHi))` of `s`. *)
  val surfaceDomain : surface -> (real * real) * (real * real)

  (* `surfaceResidual s` returns the weighted squared residual sum of `s` at fit time. *)
  val surfaceResidual : surface -> real

  (* `evalSurface (s, x, y)` evaluates 2D B-spline surface `s` at `(x, y)`.

     Raises: `InterpError.Error` with `InterpError.NonFiniteInput` if `x` or `y` is non-finite.

     Equivalents: NAG `e02db`; SciPy `bisplev`. *)
  val evalSurface : surface * real * real -> real

  (* `evalSurfaceBatch (s, points)` evaluates `s` over `[..., 2]` tensor `points`, returning shape `[...]`.

     Raises: `InterpError.Error` on shape mismatch or non-finite inputs.

     Equivalents: NAG `e02de`. *)
  val evalSurfaceBatch : surface * Tensor.f64 -> Tensor.f64

  (* `evalSurfaceGrid (s, xs, ys)` evaluates `s` on the separable grid `xs x ys`, returning shape `[length xs, length ys]`.

     Raises: `InterpError.Error` on non-finite grid coordinates.

     Equivalents: NAG `e02df`. *)
  val evalSurfaceGrid : surface * RealVector.vector * RealVector.vector -> Tensor.f64

  (* `derivSurface (s, {dx, dy}, (x, y))` evaluates the mixed partial derivative `d^(dx+dy) s / (dx^dx dy^dy)` at `(x, y)`.

     Raises: `InterpError.Error` if `dx < 0`, `dy < 0`, or `(x, y)` is non-finite. *)
  val derivSurface : surface * {dx : int, dy : int} * (real * real) -> real

  (* `gradSurface (s, (x, y))` returns the analytical gradient `(ds/dx, ds/dy)` at `(x, y)`.

     Raises: `InterpError.Error` if `x` or `y` is non-finite. *)
  val gradSurface : surface * (real * real) -> real * real

  (* `integrateSurface (s, {xLo, xHi, yLo, yHi})` computes the exact double integral of `s` over `[xLo, xHi] x [yLo, yHi]`.

     Raises: `InterpError.Error` on non-finite bounds. *)
  val integrateSurface : surface * {xLo : real, xHi : real, yLo : real, yHi : real} -> real
end
