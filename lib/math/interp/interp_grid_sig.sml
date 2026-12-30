(* Arbitrary-dimension regular-grid interpolation supporting nearest-neighbor,
   multilinear, Catmull-Rom cubic convolution, C2 bicubic/nD cubic splines,
   and arbitrary-degree tensor-product B-splines with exact gradients and
   axis-aligned box integration.

   Area: Numerical computing and statistics

   Equivalents: NAG Mark 31.1 `E01` (`e01da`); SciPy
   `scipy.interpolate.RegularGridInterpolator`, `RectBivariateSpline`. *)
signature INTERP_GRID =
sig
  (* Immutable fitted regular-grid interpolant handle. *)
  type t

  (* Separable interpolation kernel applied along every grid axis. *)
  datatype method =
      Nearest              (* Nearest grid sample along each axis. *)
    | Linear               (* Multilinear interpolation over enclosing hypercube corners. *)
    | CatmullRom           (* Local C1 Catmull-Rom / Keys cubic convolution along each axis. *)
    | CubicSpline          (* Exact C2 tensor-product not-a-knot cubic spline (`e01da`). *)
    | TensorBSpline of int (* Arbitrary-degree tensor-product interpolating B-spline. *)

  (* Out-of-bounds query handling outside the grid domain box. *)
  datatype bounds_mode =
      BoundsError       (* Raise `InterpError.Error` (`InvalidInput`) on out-of-bounds queries. *)
    | BoundsClamp       (* Clamp query coordinates to axis endpoints before evaluation. *)
    | BoundsExtrap      (* Extrapolate smoothly using boundary pieces. *)
    | BoundsFill of real (* Return the supplied constant fill value outside the grid box. *)

  (* ---- Constructors ---- *)

  (* `create {axes, values, method, bounds, limits}` builds an n-dimensional regular-grid interpolant.

     Each axis in `axes` must be strictly increasing; `values` must have shape matching the axis lengths.

     Raises: `InterpError.Error` on shape mismatch, unsorted axes, non-finite inputs, or exceeded limits. *)
  val create : {
    axes : RealVector.vector vector,
    values : Tensor.f64,
    method : method,
    bounds : bounds_mode,
    limits : InterpLimits.t option
  } -> t

  (* `bicubic {xs, ys, zs, bounds, limits}` builds a 2D C2 bicubic spline interpolant on `[xs] x [ys]`.

     Raises: `InterpError.Error` on shape mismatch, unsorted axes, non-finite inputs, or exceeded limits.

     Equivalents: NAG `e01da`; SciPy `RectBivariateSpline`. *)
  val bicubic : {
    xs : RealVector.vector,
    ys : RealVector.vector,
    zs : Tensor.f64,
    bounds : bounds_mode,
    limits : InterpLimits.t option
  } -> t

  (* ---- Metadata ---- *)

  (* `dim g` returns the number of spatial dimensions of `g`. *)
  val dim : t -> int

  (* `shape g` returns the grid extents along each axis of `g`. *)
  val shape : t -> int list

  (* `axes g` returns the strictly increasing coordinate vectors of `g`. *)
  val axes : t -> RealVector.vector vector

  (* `methodName g` returns a short descriptive name of `g`'s interpolation method. *)
  val methodName : t -> string

  (* ---- Evaluation, derivatives, and box integration ---- *)

  (* `eval (g, point)` evaluates `g` at `d`-dimensional coordinate vector `point`.

     Raises: `InterpError.Error` on dimension mismatch, non-finite coordinates, or out-of-bounds under `BoundsError`. *)
  val eval : t * RealVector.vector -> real

  (* `evalBatch (g, points)` evaluates `g` at batch tensor `points` of shape `[..., d]`, returning shape `[...]`.

     Raises: `InterpError.Error` on trailing dimension mismatch, non-finite coordinates, or out-of-bounds under `BoundsError`. *)
  val evalBatch : t * Tensor.f64 -> Tensor.f64

  (* `grad (g, point)` computes the analytical gradient vector `(df/dx_0, ..., df/dx_{d-1})` at `point`.

     Raises: `InterpError.Error` on dimension mismatch, non-finite coordinates, or out-of-bounds under `BoundsError`. *)
  val grad : t * RealVector.vector -> RealVector.vector

  (* `partialDeriv (g, orders, point)` computes the mixed partial derivative specified by per-axis derivative `orders`.

     Raises: `InterpError.Error` on dimension mismatch, negative orders, non-finite coordinates, or out-of-bounds under `BoundsError`. *)
  val partialDeriv : t * int vector * RealVector.vector -> real

  (* `integrate (g, lo, hi)` computes the exact definite integral of `g` over axis-aligned box `[lo, hi]`.

     Raises: `InterpError.Error` on dimension mismatch, non-finite bounds, or out-of-bounds under `BoundsError`. *)
  val integrate : t * RealVector.vector * RealVector.vector -> real
end
