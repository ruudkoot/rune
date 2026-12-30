(* 1D and 2D Chebyshev series representation, Clenshaw evaluation, Forsythe
   orthogonal polynomial weighted least-squares fitting, exact Chebyshev
   differentiation and integration recurrences, and monomial basis conversion.

   Series use the standard mathematical convention `p(x) = sum_{j=0}^d c_j T_j(u)`
   with normalized coordinate `u = (2*x - (a + b)) / (b - a)` on `[a, b]`.

   Area: Numerical computing and statistics

   Equivalents: NAG Mark 31.1 `E02` (`e02ad`, `e02ae`, `e02af`, `e02ag`,
   `e02ah`, `e02aj`, `e02ak`, `e02ca`, `e02cb`); NumPy
   `numpy.polynomial.chebyshev`. *)
signature CHEB_FIT =
sig
  (* Immutable 1D Chebyshev series on `[a, b]`. *)
  type poly1d

  (* Immutable 2D tensor-product Chebyshev series on `[aX, bX] x [aY, bY]`. *)
  type poly2d

  (* Summary returned by 1D Chebyshev least-squares fitting. *)
  type fit1d_result = {
    poly : poly1d,
    residualSumSq : real,
    rmsResidual : real
  }

  (* Summary returned by 2D Chebyshev least-squares fitting. *)
  type fit2d_result = {
    poly : poly2d,
    residualSumSq : real,
    rmsResidual : real
  }

  (* ---- 1D Chebyshev series ---- *)

  (* `fromCoeffs1d {coeffs, a, b}` constructs a 1D Chebyshev series from standard coefficients `c_0 .. c_d` on `[a, b]`.

     Raises: `InterpError.Error` on empty `coeffs`, `a >= b`, or non-finite inputs. *)
  val fromCoeffs1d : {
    coeffs : RealVector.vector,
    a : real,
    b : real
  } -> poly1d

  (* `coeffs1d p` returns the Chebyshev coefficient vector `[c_0, ..., c_d]` of `p`. *)
  val coeffs1d : poly1d -> RealVector.vector

  (* `domain1d p` returns the normalization interval `(a, b)` of `p`. *)
  val domain1d : poly1d -> real * real

  (* `degree1d p` returns the degree `d` of `p`. *)
  val degree1d : poly1d -> int

  (* `eval1d (p, x)` evaluates 1D Chebyshev series `p` at `x` via Clenshaw's recurrence.

     Raises: `InterpError.Error` with `InterpError.NonFiniteInput` if `x` is non-finite.

     Equivalents: NAG `e02ae`, `e02ak`; NumPy `chebval`. *)
  val eval1d : poly1d * real -> real

  (* `eval1dBatch (p, xs)` evaluates `p` across every element of `f64` tensor `xs`, preserving shape.

     Raises: `InterpError.Error` with `InterpError.NonFiniteInput` if any input is non-finite. *)
  val eval1dBatch : poly1d * Tensor.f64 -> Tensor.f64

  (* `fit1d cfg` fits a degree-`degree` weighted least-squares Chebyshev series via Forsythe three-term orthogonal polynomials.

     Raises: `InterpError.Error` on invalid degree, mismatched lengths, non-positive weights, non-finite inputs, or exceeded limits.

     Equivalents: NAG `e02ad`; NumPy `chebfit`. *)
  val fit1d : {
    xs : RealVector.vector,
    ys : RealVector.vector,
    weights : RealVector.vector option,
    degree : int,
    domain : (real * real) option,
    limits : InterpLimits.t option
  } -> fit1d_result

  (* `fit1dAllDegrees cfg` returns Forsythe weighted least-squares fits for every degree `0 .. maxDegree`.

     Raises: `InterpError.Error` on invalid degree, mismatched lengths, non-positive weights, non-finite inputs, or exceeded limits.

     Equivalents: NAG `e02ad`. *)
  val fit1dAllDegrees : {
    xs : RealVector.vector,
    ys : RealVector.vector,
    weights : RealVector.vector option,
    maxDegree : int,
    domain : (real * real) option,
    limits : InterpLimits.t option
  } -> fit1d_result vector

  (* `interp1d {f, a, b, degree}` builds the degree-`degree` Chebyshev-Lobatto interpolant of `f` on `[a, b]`.

     Raises: `InterpError.Error` on `degree < 0`, `a >= b`, or non-finite values.

     Equivalents: NAG `e02af`. *)
  val interp1d : {
    f : real -> real,
    a : real,
    b : real,
    degree : int
  } -> poly1d

  (* `deriv1d p` returns the exact derivative Chebyshev series `p'` on the same domain.

     Equivalents: NAG `e02ah`; NumPy `chebder`. *)
  val deriv1d : poly1d -> poly1d

  (* `antideriv1d (p, constAtA)` returns the exact antiderivative Chebyshev series `P` with `P(a) = constAtA`.

     Raises: `InterpError.Error` with `InterpError.NonFiniteInput` if `constAtA` is non-finite.

     Equivalents: NAG `e02aj`; NumPy `chebint`. *)
  val antideriv1d : poly1d * real -> poly1d

  (* `integrate1d (p, x0, x1)` computes the exact definite integral of `p` from `x0` to `x1`.

     Raises: `InterpError.Error` with `InterpError.NonFiniteInput` if `x0` or `x1` is non-finite. *)
  val integrate1d : poly1d * real * real -> real

  (* `toShiftedMonomial p` converts `p` into power-basis coefficients in normalized coordinate `u in [-1, 1]`.

     Equivalents: NumPy `cheb2poly`. *)
  val toShiftedMonomial : poly1d -> RealVector.vector

  (* `toMonomial p` converts `p` into standard power-basis coefficients `[a_0, ..., a_d]` in `x`. *)
  val toMonomial : poly1d -> RealVector.vector

  (* `fromMonomial {coeffs, a, b}` converts standard power-basis coefficients in `x` into a Chebyshev series on `[a, b]`.

     Raises: `InterpError.Error` on empty `coeffs`, `a >= b`, or non-finite inputs. *)
  val fromMonomial : {
    coeffs : RealVector.vector,
    a : real,
    b : real
  } -> poly1d

  (* ---- 2D Chebyshev series ---- *)

  (* `fromCoeffs2d cfg` constructs a 2D tensor-product Chebyshev series from `[dx+1, dy+1]` matrix `coeffs`.

     Raises: `InterpError.Error` on invalid shape, domains, or non-finite entries. *)
  val fromCoeffs2d : {
    coeffs : Tensor.f64,
    xRange : real * real,
    yRange : real * real
  } -> poly2d

  (* `coeffs2d p` returns the `[dx+1, dy+1]` Chebyshev coefficient matrix of `p`. *)
  val coeffs2d : poly2d -> Tensor.f64

  (* `domain2d p` returns `((aX, bX), (aY, bY))` of `p`. *)
  val domain2d : poly2d -> (real * real) * (real * real)

  (* `degrees2d p` returns `(degreeX, degreeY)` of `p`. *)
  val degrees2d : poly2d -> int * int

  (* `eval2d (p, (x, y))` evaluates 2D Chebyshev series `p` at `(x, y)` via nested Clenshaw recurrences.

     Raises: `InterpError.Error` with `InterpError.NonFiniteInput` if `x` or `y` is non-finite.

     Equivalents: NAG `e02cb`; NumPy `chebval2d`. *)
  val eval2d : poly2d * (real * real) -> real

  (* `eval2dBatch (p, points)` evaluates `p` over `[..., 2]` tensor `points`, returning shape `[...]`.

     Raises: `InterpError.Error` on trailing shape mismatch or non-finite inputs. *)
  val eval2dBatch : poly2d * Tensor.f64 -> Tensor.f64

  (* `fit2d cfg` fits a weighted least-squares 2D Chebyshev series to scattered `(xs, ys, zs)` samples.

     Raises: `InterpError.Error` on invalid degrees, mismatched lengths, non-positive weights, non-finite inputs, or exceeded limits.

     Equivalents: NAG `e02ca`. *)
  val fit2d : {
    xs : RealVector.vector,
    ys : RealVector.vector,
    zs : RealVector.vector,
    weights : RealVector.vector option,
    degreeX : int,
    degreeY : int,
    xRange : (real * real) option,
    yRange : (real * real) option,
    limits : InterpLimits.t option
  } -> fit2d_result

  (* `deriv2d (p, {dx, dy})` computes the exact mixed partial derivative Chebyshev series of order `(dx, dy)`.

     Raises: `InterpError.Error` if `dx < 0` or `dy < 0`. *)
  val deriv2d : poly2d * {dx : int, dy : int} -> poly2d

  (* `grad2d (p, (x, y))` computes the exact gradient `(dp/dx, dp/dy)` of `p` at `(x, y)`.

     Raises: `InterpError.Error` if `x` or `y` is non-finite. *)
  val grad2d : poly2d * (real * real) -> real * real

  (* `integrate2d (p, {xLo, xHi, yLo, yHi})` computes the exact double integral of `p` over `[xLo, xHi] x [yLo, yHi]`.

     Raises: `InterpError.Error` on non-finite bounds. *)
  val integrate2d : poly2d * {xLo : real, xHi : real, yLo : real, yHi : real} -> real
end
