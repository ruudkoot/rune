(* Piecewise cubic interpolants and Cox-de Boor B-spline / natural cubic regression bases.

   Provides natural, clamped, not-a-knot, Fritsch-Carlson monotone PCHIP, and
   Akima cubic splines alongside B-spline and natural cubic regression bases
   shared by `lib/stats` (`StatsFormula`, `Gam`) and `lib/ml` (`MlPreproc`),
   unified on `MathError.Error`.

   Area: Mathematics

   Equivalents: SciPy `scipy.interpolate` (`CubicSpline`, `PchipInterpolator`,
   `Akima1DInterpolator`, `BSpline.design_matrix`); R `splines::bs`, `splines::ns`. *)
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
    | MonotonePchip                (* Shape-preserving Fritsch-Carlson monotone piecewise cubic Hermite interpolant. *)
    | Akima                        (* Akima local-slope piecewise cubic interpolant resistant to outliers. *)

  (* `fit kind (xs, ys)` fits a piecewise cubic spline through strictly increasing knots `xs` and values `ys`.

     Raises: `MathError.Error` with `MathError.Domain` or `MathError.DimensionMismatch` on invalid knots.

     Example: `Real.abs (eval (fit NaturalCubic (Vector.fromList [0.0, 1.0, 2.0], Vector.fromList [0.0, 1.0, 4.0]), 1.0) - 1.0) < 1.0e~14` *)
  val fit : kind -> real vector * real vector -> t

  (* `domain s` returns the endpoint knot interval `(xMin, xMax)` of `s`. *)
  val domain : t -> real * real

  (* `eval (s, x)` evaluates `s` at `x` (extrapolating smoothly via the boundary cubic outside `domain s`). *)
  val eval : t * real -> real

  (* `deriv (s, x)` evaluates the exact first derivative `s'(x)` at `x`. *)
  val deriv : t * real -> real

  (* `secondDeriv (s, x)` evaluates the exact second derivative `s''(x)` at `x`. *)
  val secondDeriv : t * real -> real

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

     Raises: `MathError.Error` with `MathError.Domain` on negative degree, `lo >= hi`, or unsorted knots.

     Example: `Vector.length (clampedKnotVector {interiorKnots = Vector.fromList [0.5], degree = 3, lo = 0.0, hi = 1.0}) = 9` *)
  val clampedKnotVector : {
    interiorKnots : real vector,
    degree : int,
    lo : real,
    hi : real
  } -> real vector

  (* `bsplineBasis {knots, degree, extrap} x` evaluates all `nBasis = length knots - degree - 1` B-spline basis functions at `x` via Cox-de Boor recursion.

     Raises: `MathError.Error` with `MathError.Domain` on invalid knots, degree, or non-finite `x`.

     Example: `let val ks = clampedKnotVector {interiorKnots = Vector.fromList [0.5], degree = 3, lo = 0.0, hi = 1.0} val b = bsplineBasis {knots = ks, degree = 3, extrap = ExtrapZero} 0.3 in Real.abs (Vector.foldl op+ 0.0 b - 1.0) < 1.0e~14 end`

     Equivalents: R `splines::bs`; SciPy `BSpline.design_matrix`; scikit-learn `SplineTransformer`. *)
  val bsplineBasis : {
    knots : real vector,
    degree : int,
    extrap : extrap_mode
  } -> real -> real vector

  (* `bsplineBasisAndDerivs {knots, degree, maxDeriv, extrap} x` evaluates B-spline basis values and derivatives up to order `maxDeriv` at `x`.

     Returns a vector of length `maxDeriv + 1` where entry `d` holds the `d`-th derivative vector across all basis functions.

     Raises: `MathError.Error` with `MathError.Domain` on invalid knots, degree, `maxDeriv < 0`, or non-finite `x`. *)
  val bsplineBasisAndDerivs : {
    knots : real vector,
    degree : int,
    maxDeriv : int,
    extrap : extrap_mode
  } -> real -> real vector vector

  (* `naturalCubicBasis {knots, includeIntercept} x` evaluates the R `splines::ns` natural cubic regression spline basis at `x`.

     Extrapolates linearly outside the boundary knots with zero second derivatives.

     Raises: `MathError.Error` with `MathError.Domain` if `knots` has fewer than 2 strictly increasing entries or `x` is non-finite.

     Example: `Vector.length (naturalCubicBasis {knots = Vector.fromList [0.0, 0.5, 1.0], includeIntercept = false} 0.25) = 2`

     Equivalents: R `splines::ns`; Patsy `cr`. *)
  val naturalCubicBasis : {
    knots : real vector,
    includeIntercept : bool
  } -> real -> real vector
end
