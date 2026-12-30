(* Piecewise cubic interpolants and Cox-de Boor B-spline / natural cubic regression bases.

   Unboxed `RealVector.vector` zero-tensor API shared by `lib/stats`, `lib/ml`,
   `lib/finance`, and `lib/math/interp`, unified on `MathError.Error`.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `E01` (`e01ba`, `e01be`, `e01bf`, `e01bg`, `e01bh`),
   `E02` (`e02bb`, `e02bc`, `e02bd`); SciPy `scipy.interpolate` (`CubicSpline`,
   `PchipInterpolator`, `Akima1DInterpolator`, `BSpline.design_matrix`); R `splines::bs`, `splines::ns`. *)
signature SPLINE =
sig
  (* ---- Interpolating splines ---- *)

  (* A fitted one-dimensional piecewise cubic spline interpolant. *)
  type t

  (* Spline boundary condition and slope-estimation strategy. *)
  datatype kind =
      NaturalCubic                 (* Zero second derivatives at both endpoints. *)
    | ClampedCubic of real * real  (* Prescribed endpoint slopes `(dy0, dyn)`. *)
    | NotAKnotCubic                (* Continuous third derivatives at first and last interior knots. *)
    | PeriodicCubic                (* Periodic value, first, and second derivatives across endpoints. *)
    | MonotonePchip                (* Shape-preserving Fritsch-Carlson monotone piecewise cubic Hermite interpolant. *)
    | Akima                        (* Akima local-slope piecewise cubic interpolant resistant to outliers. *)

  (* `fit kind (xs, ys)` fits a piecewise cubic spline through strictly increasing knots `xs` and values `ys`.

     Raises: `MathError.Error` with `MathError.Domain` or `MathError.DimensionMismatch` on invalid knots.

     Equivalents: NAG `e01ba`, `e01be`; SciPy `CubicSpline`, `PchipInterpolator`, `Akima1DInterpolator`. *)
  val fit : kind -> RealVector.vector * RealVector.vector -> t

  (* `domain s` returns the endpoint knot interval `(xMin, xMax)` of `s`. *)
  val domain : t -> real * real

  (* `eval (s, x)` evaluates `s` at `x` (extrapolating smoothly via the boundary cubic outside `domain s`).

     Equivalents: NAG `e01bf`, `e02bb`. *)
  val eval : t * real -> real

  (* `deriv (s, x)` evaluates the exact first derivative `s'(x)` at `x`.

     Equivalents: NAG `e01bg`, `e02bc`. *)
  val deriv : t * real -> real

  (* `secondDeriv (s, x)` evaluates the exact second derivative `s''(x)` at `x`. *)
  val secondDeriv : t * real -> real

  (* `integrate (s, a, b)` computes the exact definite integral of `s` from `a` to `b`.

     Raises: `MathError.Error` with `MathError.Domain` if `a` or `b` is non-finite.

     Equivalents: NAG `e01bh`, `e02bd`; SciPy `CubicSpline.integrate`. *)
  val integrate : t * real * real -> real

  (* `sample (s, n)` evaluates `s` at `n` evenly spaced points across `domain s`.

     Raises: `MathError.Error` with `MathError.Domain` if `n < 1`. *)
  val sample : t * int -> (real * real) vector

  (* ---- B-spline and natural cubic regression bases ---- *)

  (* Extrapolation policy outside boundary knots `[t_k, t_{m-k-1}]`. *)
  datatype extrap_mode =
      ExtrapZero       (* Evaluate basis functions to `0.0` outside boundary knots. *)
    | ExtrapClamp      (* Clamp `x` to boundary knot interval before evaluation. *)
    | ExtrapLinear     (* Linear Taylor extrapolation using boundary values and first derivatives. *)
    | ExtrapPeriodic   (* Wrap `x` periodically modulo boundary knot span. *)

  (* `clampedKnotVector {interiorKnots, degree, lo, hi}` builds a `(degree + 1)`-clamped non-decreasing B-spline knot vector.

     Raises: `MathError.Error` with `MathError.Domain` on negative degree, `lo >= hi`, or unsorted knots. *)
  val clampedKnotVector : {
    interiorKnots : RealVector.vector,
    degree : int,
    lo : real,
    hi : real
  } -> RealVector.vector

  (* `bsplineBasis {knots, degree, extrap} x` evaluates all `nBasis = length knots - degree - 1` B-spline basis functions at `x` via Cox-de Boor recursion.

     Raises: `MathError.Error` with `MathError.Domain` on invalid knots, degree, or non-finite `x`.

     Equivalents: R `splines::bs`; SciPy `BSpline.design_matrix`; scikit-learn `SplineTransformer`. *)
  val bsplineBasis : {
    knots : RealVector.vector,
    degree : int,
    extrap : extrap_mode
  } -> real -> RealVector.vector

  (* `bsplineBasisAndDerivs {knots, degree, maxDeriv, extrap} x` evaluates B-spline basis values and derivatives up to order `maxDeriv` at `x`.

     Returns a vector of length `maxDeriv + 1` where entry `d` holds the `d`-th derivative vector across all basis functions.

     Raises: `MathError.Error` with `MathError.Domain` on invalid knots, degree, `maxDeriv < 0`, or non-finite `x`. *)
  val bsplineBasisAndDerivs : {
    knots : RealVector.vector,
    degree : int,
    maxDeriv : int,
    extrap : extrap_mode
  } -> real -> RealVector.vector vector

  (* `naturalCubicBasis {knots, includeIntercept} x` evaluates the R `splines::ns` natural cubic regression spline basis at `x`.

     Extrapolates linearly outside the boundary knots with zero second derivatives.

     Raises: `MathError.Error` with `MathError.Domain` if `knots` has fewer than 2 strictly increasing entries or `x` is non-finite.

     Equivalents: R `splines::ns`; Patsy `cr`. *)
  val naturalCubicBasis : {
    knots : RealVector.vector,
    includeIntercept : bool
  } -> real -> RealVector.vector
end
