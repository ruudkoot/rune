(* Scattered 2D, 3D, and n-dimensional interpolation backed by a pure KD-tree
   spatial index: Renka modified quadratic and cubic Shepard, polynomial-augmented
   Radial Basis Functions (thin-plate spline, multiquadric, inverse multiquadric,
   Gaussian, polyharmonic, Wendland C2/C4), 2D/3D Delaunay linear, 2D C1
   Clough-Tocher macro-elements, and 2D Sibson natural-neighbor interpolation.

   Area: Numerical computing and statistics

   Equivalents: NAG Mark 31.1 `E01` (`e01sa`, `e01sb`, `e01sg`, `e01sh`,
   `e01tg`, `e01th`, `e01zg`, `e01zh`, `e01zm`); SciPy
   `scipy.interpolate.RBFInterpolator`, `LinearNDInterpolator`,
   `CloughTocher2DInterpolator`. *)
signature INTERP_SCATTERED =
sig
  (* Immutable scattered-data interpolant handle. *)
  type t

  (* Immutable balanced KD-tree spatial index over n-dimensional points. *)
  type kdtree

  (* Local nodal Taylor polynomial degree for Renka modified Shepard interpolation. *)
  datatype shepard_order =
      ShepardQuadratic (* Degree-2 local weighted least-squares nodal polynomials (`e01sg`/`tg`/`zg`). *)
    | ShepardCubic     (* Degree-3 local weighted least-squares nodal polynomials. *)

  (* Radial basis function kernel family for `rbf` (`e01zm`). *)
  datatype rbf_kernel =
      ThinPlateSpline             (* Thin-plate spline `r^2 * ln(r)` (zero at `r = 0`). *)
    | Multiquadric of real        (* Multiquadric `sqrt(r^2 + c^2)` with shape `c > 0`. *)
    | InverseMultiquadric of real (* Inverse multiquadric `1 / sqrt(r^2 + c^2)` with shape `c > 0`. *)
    | Gaussian of real            (* Gaussian `exp(-(r / c)^2)` with length scale `c > 0`. *)
    | Polyharmonic of int         (* Polyharmonic spline `r^m` (odd `m >= 1`) or `r^m * ln(r)` (even `m >= 2`). *)
    | WendlandC2 of real          (* Compactly supported Wendland C2 `(1 - r/rho)_+^4 * (4*r/rho + 1)` for `rho > 0`. *)
    | WendlandC4 of real          (* Compactly supported Wendland C4 `(1 - r/rho)_+^6 * (35*(r/rho)^2 + 18*r/rho + 3) / 3`. *)

  (* ---- KD-tree spatial index ---- *)

  (* `buildKdTree {points, limits}` constructs an immutable balanced KD-tree over `[n, d]` matrix `points`.

     Raises: `InterpError.Error` on invalid shape, empty points, non-finite inputs, or exceeded limits. *)
  val buildKdTree : {
    points : Tensor.f64,
    limits : InterpLimits.t option
  } -> kdtree

  (* `knn (tree, query, k)` returns up to `k` nearest `(siteIndex, sqDist)` pairs ordered by ascending distance.

     Raises: `InterpError.Error` on dimension mismatch, negative `k`, or non-finite query. *)
  val knn : kdtree * RealVector.vector * int -> (int * real) vector

  (* `radiusSearch (tree, query, radius)` returns all `(siteIndex, sqDist)` pairs within Euclidean `radius`.

     Raises: `InterpError.Error` on dimension mismatch, negative or non-finite `radius`, or non-finite query. *)
  val radiusSearch : kdtree * RealVector.vector * real -> (int * real) vector

  (* ---- Scattered interpolant constructors ---- *)

  (* `shepard cfg` builds a Renka modified quadratic or cubic Shepard interpolant in 2D, 3D, or nD.

     Uses local weighted least-squares nodal polynomials over `nq` neighbors blended by compact Franke-Little weights over `nw` neighbors.

     Raises: `InterpError.Error` on shape mismatch, duplicate sites, insufficient data, non-finite inputs, or exceeded limits.

     Equivalents: NAG `e01sg`, `e01tg`, `e01zg`. *)
  val shepard : {
    points : Tensor.f64,
    values : RealVector.vector,
    order : shepard_order,
    nq : int option,
    nw : int option,
    limits : InterpLimits.t option
  } -> t

  (* `rbf cfg` builds a polynomial-augmented radial basis function interpolant via symmetric indefinite factorization.

     When `polyDegree` is `NONE`, selects the minimal polynomial degree needed for conditional positive definiteness; `SOME ~1` disables polynomial terms.

     Raises: `InterpError.Error` on invalid parameters, duplicate or collinear/singular sites, non-finite inputs, or exceeded limits.

     Equivalents: NAG `e01zm`; SciPy `RBFInterpolator`. *)
  val rbf : {
    points : Tensor.f64,
    values : RealVector.vector,
    kernel : rbf_kernel,
    polyDegree : int option,
    smoothing : real,
    limits : InterpLimits.t option
  } -> t

  (* `delaunayLinear cfg` builds a piecewise-linear interpolant over a 2D Delaunay triangulation or 3D Delaunay tetrahedralization.

     Queries outside the convex hull return `fillValue` (`NaN` by default).

     Raises: `InterpError.Error` on unsupported dimension (other than 2 or 3), duplicate/degenerate sites, insufficient data, or exceeded limits.

     Equivalents: SciPy `LinearNDInterpolator`. *)
  val delaunayLinear : {
    points : Tensor.f64,
    values : RealVector.vector,
    fillValue : real option,
    limits : InterpLimits.t option
  } -> t

  (* `cloughTocher2d cfg` builds a C1 Clough-Tocher macro-element cubic 2D interpolant over Delaunay triangles.

     Estimates vertex gradients by local weighted quadratic fitting when `grads` is `NONE`, and returns `fillValue` (`NaN` by default) outside the convex hull.

     Raises: `InterpError.Error` on non-2D inputs, duplicate/collinear sites, mismatched `grads`, or exceeded limits.

     Equivalents: NAG `e01sa`; SciPy `CloughTocher2DInterpolator`. *)
  val cloughTocher2d : {
    points : Tensor.f64,
    values : RealVector.vector,
    grads : Tensor.f64 option,
    fillValue : real option,
    limits : InterpLimits.t option
  } -> t

  (* `naturalNeighbor2d cfg` builds a Sibson natural-neighbor 2D interpolant over clipped Voronoi cells.

     Returns `fillValue` (`NaN` by default) outside the convex hull.

     Raises: `InterpError.Error` on non-2D inputs, duplicate/collinear sites, insufficient data, or exceeded limits. *)
  val naturalNeighbor2d : {
    points : Tensor.f64,
    values : RealVector.vector,
    fillValue : real option,
    limits : InterpLimits.t option
  } -> t

  (* ---- Metadata and evaluation ---- *)

  (* `dim s` returns the spatial dimension of `s`. *)
  val dim : t -> int

  (* `numPoints s` returns the number of scattered data sites in `s`. *)
  val numPoints : t -> int

  (* `methodName s` returns a short descriptive method tag for `s`. *)
  val methodName : t -> string

  (* `eval (s, point)` evaluates `s` at `d`-dimensional coordinate vector `point`.

     Raises: `InterpError.Error` on dimension mismatch or non-finite coordinates.

     Equivalents: NAG `e01sb`, `e01sh`, `e01th`, `e01zh`. *)
  val eval : t * RealVector.vector -> real

  (* `evalBatch (s, points)` evaluates `s` over batch tensor `points` of shape `[..., d]`, returning shape `[...]`.

     Raises: `InterpError.Error` on trailing dimension mismatch or non-finite coordinates. *)
  val evalBatch : t * Tensor.f64 -> Tensor.f64

  (* `grad (s, point)` evaluates the gradient vector of `s` at `d`-dimensional `point`.

     Raises: `InterpError.Error` on dimension mismatch or non-finite coordinates.

     Equivalents: NAG `e01sh`, `e01th`, `e01zh`. *)
  val grad : t * RealVector.vector -> RealVector.vector
end
