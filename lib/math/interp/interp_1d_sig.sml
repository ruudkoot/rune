(* One-dimensional advanced interpolation: Berrut-Trefethen barycentric
   Lagrange and Chebyshev interpolation, pole-free Floater-Hormann rational
   interpolation, osculatory Newton-Hermite interpolation, and arbitrary-degree
   banded interpolating B-splines.

   Area: Numerical computing and statistics

   Equivalents: NAG Mark 31.1 `E01` (`e01ae`, `e01ba`, `e01be`, `e01bf`,
   `e01bg`, `e01bh`); SciPy `scipy.interpolate.BarycentricInterpolator`,
   `scipy.interpolate.make_interp_spline`. *)
signature INTERP_1D =
sig
  (* Immutable fitted one-dimensional interpolant handle. *)
  type t

  (* Chebyshev node family for `chebyshevNodes` and `barycentricChebyshev`. *)
  datatype cheb_node_kind =
      ChebFirstKind   (* Chebyshev roots `cos((2j + 1) * pi / (2n))` mapped to `[a, b]`. *)
    | ChebSecondKind  (* Chebyshev-Lobatto extrema `cos(j * pi / (n - 1))` mapped to `[a, b]`. *)

  (* Boundary condition for arbitrary-degree 1D interpolating B-splines. *)
  datatype bspline_bc =
      NotAKnot                  (* Continuous highest derivative at boundary interior knots. *)
    | Natural                   (* Vanishing even/higher derivatives at both endpoints. *)
    | Clamped of real * real    (* Prescribed first derivatives `(dyLo, dyHi)` at endpoints. *)
    | Periodic                  (* Periodic value and derivatives across endpoints. *)

  (* ---- Constructors ---- *)

  (* `chebyshevNodes {a, b, n, kind}` generates `n` ascending Chebyshev nodes on `[a, b]`.

     Raises: `InterpError.Error` if `a >= b`, bounds are non-finite, or `n < 1` (or `n < 2` for `ChebSecondKind`). *)
  val chebyshevNodes : {
    a : real,
    b : real,
    n : int,
    kind : cheb_node_kind
  } -> RealVector.vector

  (* `barycentricLagrange {xs, ys, limits}` builds a Berrut-Trefethen barycentric Lagrange interpolant.

     Raises: `InterpError.Error` on mismatched lengths, duplicate or non-finite inputs, or exceeded limits. *)
  val barycentricLagrange : {
    xs : RealVector.vector,
    ys : RealVector.vector,
    limits : InterpLimits.t option
  } -> t

  (* `barycentricChebyshev {a, b, ys, kind, limits}` builds an O(n)-weight Chebyshev barycentric interpolant on `[a, b]`.

     Raises: `InterpError.Error` on invalid interval, empty `ys`, non-finite inputs, or exceeded limits. *)
  val barycentricChebyshev : {
    a : real,
    b : real,
    ys : RealVector.vector,
    kind : cheb_node_kind,
    limits : InterpLimits.t option
  } -> t

  (* `barycentricRational {xs, ys, order, limits}` builds a pole-free Floater-Hormann rational interpolant of blending order `order`.

     Nodes `xs` must be strictly increasing, with `0 <= order < length xs`.

     Raises: `InterpError.Error` on unsorted/duplicate nodes, invalid `order`, non-finite inputs, or exceeded limits. *)
  val barycentricRational : {
    xs : RealVector.vector,
    ys : RealVector.vector,
    order : int,
    limits : InterpLimits.t option
  } -> t

  (* `hermite {nodes, limits}` builds an osculatory Newton-Hermite polynomial matching arbitrary derivative orders at each node.

     Each entry `{x, derivs}` supplies `f(x), f'(x), ..., f^(m-1)(x)` at distinct node `x`.

     Raises: `InterpError.Error` on empty/duplicate nodes, empty `derivs`, non-finite inputs, or exceeded limits.

     Equivalents: NAG `e01ae`. *)
  val hermite : {
    nodes : {x : real, derivs : RealVector.vector} vector,
    limits : InterpLimits.t option
  } -> t

  (* `bsplineInterp {xs, ys, degree, bc, limits}` builds a degree-`degree` interpolating B-spline via banded linear solve.

     Nodes `xs` must be strictly increasing and satisfy `length xs >= degree + 1`.

     Raises: `InterpError.Error` on invalid degree, unsorted/duplicate nodes, singular system, or exceeded limits.

     Equivalents: NAG `e01ba`; SciPy `make_interp_spline`. *)
  val bsplineInterp : {
    xs : RealVector.vector,
    ys : RealVector.vector,
    degree : int,
    bc : bspline_bc,
    limits : InterpLimits.t option
  } -> t

  (* `fromSpline s` wraps a `Spline` cubic, PCHIP, or Akima interpolant as an `Interp1d.t`. *)
  val fromSpline : Spline.t -> t

  (* ---- Evaluation, derivatives, and integration ---- *)

  (* `domain p` returns the bounding interval `(xMin, xMax)` of `p`. *)
  val domain : t -> real * real

  (* `kindName p` returns a short descriptive method tag for `p`. *)
  val kindName : t -> string

  (* `eval (p, x)` evaluates `p` at scalar point `x`.

     Raises: `InterpError.Error` with `InterpError.NonFiniteInput` if `x` is non-finite. *)
  val eval : t * real -> real

  (* `evalBatch (p, xs)` evaluates `p` at every element of `f64` tensor `xs`, preserving shape.

     Raises: `InterpError.Error` with `InterpError.NonFiniteInput` if any coordinate is non-finite. *)
  val evalBatch : t * Tensor.f64 -> Tensor.f64

  (* `deriv (p, x)` evaluates the first derivative `p'(x)` at `x`.

     Raises: `InterpError.Error` with `InterpError.NonFiniteInput` if `x` is non-finite. *)
  val deriv : t * real -> real

  (* `derivOrder (p, order, x)` evaluates the `order`-th derivative of `p` at `x`.

     Raises: `InterpError.Error` if `order < 0` or `x` is non-finite. *)
  val derivOrder : t * int * real -> real

  (* `integrate (p, a, b)` computes the definite integral of `p` over `[a, b]`.

     Raises: `InterpError.Error` with `InterpError.NonFiniteInput` if `a` or `b` is non-finite. *)
  val integrate : t * real * real -> real
end
