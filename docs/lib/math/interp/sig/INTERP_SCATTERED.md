# signature INTERP_SCATTERED

[Multivariate Interpolation &amp; Curve/Surface Fitting](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **INTERP_SCATTERED**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 18 of 18 entries documented |
| Tests | not listed |
| Source | [lib/math/interp/interp\_scattered\_sig.sml](../../../../../lib/math/interp/interp_scattered_sig.sml) |

## Synopsis

```sml
signature INTERP_SCATTERED
structure InterpScattered :> INTERP_SCATTERED
```

| Implementation |  | Source |
| --- | --- | --- |
| [`InterpScattered`](../str/InterpScattered.md) | Scattered 2D, 3D, and n-dimensional interpolation backed by an immutable balanced KD-tree: Renka modified quadratic and cubic Shepard, polynomial- augmented Radial Basis Functions, 2D/3D Delaunay piecewise-linear, 2D C1 Clough-Tocher macro-elements, and 2D Sibson natural-neighbor interpolation. | [lib/math/interp/interp\_scattered.sml](../../../../../lib/math/interp/interp_scattered.sml) |

Scattered 2D, 3D, and n-dimensional interpolation backed by a pure KD-tree
spatial index: Renka modified quadratic and cubic Shepard, polynomial-augmented
Radial Basis Functions (thin-plate spline, multiquadric, inverse multiquadric,
Gaussian, polyharmonic, Wendland C2/C4), 2D/3D Delaunay linear, 2D C1
Clough-Tocher macro-elements, and 2D Sibson natural-neighbor interpolation.

**Equivalents** NAG Mark 31.1 `E01` (`e01sa`, `e01sb`, `e01sg`, `e01sh`,
`e01tg`, `e01th`, `e01zg`, `e01zh`, `e01zm`); SciPy
`scipy.interpolate.RBFInterpolator`, `LinearNDInterpolator`,
`CloughTocher2DInterpolator`.

## Contents

[KD-tree spatial index](#kd-tree-spatial-index) &middot;
[Scattered interpolant constructors](#scattered-interpolant-constructors) &middot;
[Metadata and evaluation](#metadata-and-evaluation)

## Interface

<pre>
signature INTERP_SCATTERED =
sig
  type <a href="#type-t">t</a>
  type <a href="#type-kdtree">kdtree</a>
  datatype <a href="#type-shepard_order">shepard_order</a> =
      <a href="#con-shepardquadratic">ShepardQuadratic</a>
    | <a href="#con-shepardcubic">ShepardCubic</a>
  datatype <a href="#type-rbf_kernel">rbf_kernel</a> =
      <a href="#con-thinplatespline">ThinPlateSpline</a>
    | <a href="#con-multiquadric">Multiquadric</a> of real
    | <a href="#con-inversemultiquadric">InverseMultiquadric</a> of real
    | <a href="#con-gaussian">Gaussian</a> of real
    | <a href="#con-polyharmonic">Polyharmonic</a> of int
    | <a href="#con-wendlandc2">WendlandC2</a> of real
    | <a href="#con-wendlandc4">WendlandC4</a> of real
  val <a href="#val-buildkdtree">buildKdTree</a> : {
    <a href="#fld-buildkdtree.points">points</a> : Tensor.f64,
    <a href="#fld-buildkdtree.limits">limits</a> : InterpLimits.t option
  } -&gt; kdtree
  val <a href="#val-knn">knn</a> : kdtree * RealVector.vector * int -&gt; (int * real) vector
  val <a href="#val-radiussearch">radiusSearch</a> : kdtree * RealVector.vector * real -&gt; (int * real) vector
  val <a href="#val-shepard">shepard</a> : {
    <a href="#fld-shepard.points">points</a> : Tensor.f64,
    <a href="#fld-shepard.values">values</a> : RealVector.vector,
    <a href="#fld-shepard.order">order</a> : shepard_order,
    <a href="#fld-shepard.nq">nq</a> : int option,
    <a href="#fld-shepard.nw">nw</a> : int option,
    <a href="#fld-shepard.limits">limits</a> : InterpLimits.t option
  } -&gt; t
  val <a href="#val-rbf">rbf</a> : {
    <a href="#fld-rbf.points">points</a> : Tensor.f64,
    <a href="#fld-rbf.values">values</a> : RealVector.vector,
    <a href="#fld-rbf.kernel">kernel</a> : rbf_kernel,
    <a href="#fld-rbf.polydegree">polyDegree</a> : int option,
    <a href="#fld-rbf.smoothing">smoothing</a> : real,
    <a href="#fld-rbf.limits">limits</a> : InterpLimits.t option
  } -&gt; t
  val <a href="#val-delaunaylinear">delaunayLinear</a> : {
    <a href="#fld-delaunaylinear.points">points</a> : Tensor.f64,
    <a href="#fld-delaunaylinear.values">values</a> : RealVector.vector,
    <a href="#fld-delaunaylinear.fillvalue">fillValue</a> : real option,
    <a href="#fld-delaunaylinear.limits">limits</a> : InterpLimits.t option
  } -&gt; t
  val <a href="#val-cloughtocher2d">cloughTocher2d</a> : {
    <a href="#fld-cloughtocher2d.points">points</a> : Tensor.f64,
    <a href="#fld-cloughtocher2d.values">values</a> : RealVector.vector,
    <a href="#fld-cloughtocher2d.grads">grads</a> : Tensor.f64 option,
    <a href="#fld-cloughtocher2d.fillvalue">fillValue</a> : real option,
    <a href="#fld-cloughtocher2d.limits">limits</a> : InterpLimits.t option
  } -&gt; t
  val <a href="#val-naturalneighbor2d">naturalNeighbor2d</a> : {
    <a href="#fld-naturalneighbor2d.points">points</a> : Tensor.f64,
    <a href="#fld-naturalneighbor2d.values">values</a> : RealVector.vector,
    <a href="#fld-naturalneighbor2d.fillvalue">fillValue</a> : real option,
    <a href="#fld-naturalneighbor2d.limits">limits</a> : InterpLimits.t option
  } -&gt; t
  val <a href="#val-dim">dim</a> : t -&gt; int
  val <a href="#val-numpoints">numPoints</a> : t -&gt; int
  val <a href="#val-methodname">methodName</a> : t -&gt; string
  val <a href="#val-eval">eval</a> : t * RealVector.vector -&gt; real
  val <a href="#val-evalbatch">evalBatch</a> : t * Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-grad">grad</a> : t * RealVector.vector -&gt; RealVector.vector
end
</pre>

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable scattered-data interpolant handle.

### <a name="type-kdtree"></a>`kdtree`

```sml
type kdtree
```

Immutable balanced KD-tree spatial index over n-dimensional points.

### <a name="type-shepard_order"></a>`shepard_order`

```sml
datatype shepard_order =
    ShepardQuadratic
  | ShepardCubic
```

Local nodal Taylor polynomial degree for Renka modified Shepard interpolation.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-shepardquadratic"></a>`ShepardQuadratic` |  | Degree-2 local weighted least-squares nodal polynomials (`e01sg`/`tg`/`zg`). |
| <a name="con-shepardcubic"></a>`ShepardCubic` |  | Degree-3 local weighted least-squares nodal polynomials. |

### <a name="type-rbf_kernel"></a>`rbf_kernel`

```sml
datatype rbf_kernel =
    ThinPlateSpline
  | Multiquadric of real
  | InverseMultiquadric of real
  | Gaussian of real
  | Polyharmonic of int
  | WendlandC2 of real
  | WendlandC4 of real
```

Radial basis function kernel family for [`rbf`](#val-rbf) (`e01zm`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-thinplatespline"></a>`ThinPlateSpline` |  | Thin-plate spline `r^2 * ln(r)` (zero at `r = 0`). |
| <a name="con-multiquadric"></a>`Multiquadric` | `real` | Multiquadric `sqrt(r^2 + c^2)` with shape `c > 0`. |
| <a name="con-inversemultiquadric"></a>`InverseMultiquadric` | `real` | Inverse multiquadric `1 / sqrt(r^2 + c^2)` with shape `c > 0`. |
| <a name="con-gaussian"></a>`Gaussian` | `real` | Gaussian `exp(-(r / c)^2)` with length scale `c > 0`. |
| <a name="con-polyharmonic"></a>`Polyharmonic` | `int` | Polyharmonic spline `r^m` (odd `m >= 1`) or `r^m * ln(r)` (even `m >= 2`). |
| <a name="con-wendlandc2"></a>`WendlandC2` | `real` | Compactly supported Wendland C2 `(1 - r/rho)_+^4 * (4*r/rho + 1)` for `rho > 0`. |
| <a name="con-wendlandc4"></a>`WendlandC4` | `real` | Compactly supported Wendland C4 `(1 - r/rho)_+^6 * (35*(r/rho)^2 + 18*r/rho + 3) / 3`. |

## KD-tree spatial index

### <a name="val-buildkdtree"></a>`buildKdTree`

```sml
val buildKdTree : {
  points : Tensor.f64,
  limits : InterpLimits.t option
} -> kdtree
```

`buildKdTree {points, limits}` constructs an immutable balanced KD-tree over `[n, d]` matrix `points`.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) on invalid shape, empty points, non-finite inputs, or exceeded limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-buildkdtree.points"></a>`points` | `Tensor.f64` |  |
| <a name="fld-buildkdtree.limits"></a>`limits` | `InterpLimits.t option` |  |

### <a name="val-knn"></a>`knn`

```sml
val knn : kdtree * RealVector.vector * int -> (int * real) vector
```

`knn (tree, query, k)` returns up to `k` nearest `(siteIndex, sqDist)` pairs ordered by ascending distance.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) on dimension mismatch, negative `k`, or non-finite query.

### <a name="val-radiussearch"></a>`radiusSearch`

```sml
val radiusSearch : kdtree * RealVector.vector * real -> (int * real) vector
```

`radiusSearch (tree, query, radius)` returns all `(siteIndex, sqDist)` pairs within Euclidean `radius`.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) on dimension mismatch, negative or non-finite `radius`, or non-finite query.

## Scattered interpolant constructors

### <a name="val-shepard"></a>`shepard`

```sml
val shepard : {
  points : Tensor.f64,
  values : RealVector.vector,
  order : shepard_order,
  nq : int option,
  nw : int option,
  limits : InterpLimits.t option
} -> t
```

`shepard cfg` builds a Renka modified quadratic or cubic Shepard interpolant in 2D, 3D, or nD.

Uses local weighted least-squares nodal polynomials over `nq` neighbors blended by compact Franke-Little weights over `nw` neighbors.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) on shape mismatch, duplicate sites, insufficient data, non-finite inputs, or exceeded limits.

**Equivalents** NAG `e01sg`, `e01tg`, `e01zg`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-shepard.points"></a>`points` | `Tensor.f64` |  |
| <a name="fld-shepard.values"></a>`values` | `RealVector.vector` |  |
| <a name="fld-shepard.order"></a>`order` | `shepard_order` |  |
| <a name="fld-shepard.nq"></a>`nq` | `int option` |  |
| <a name="fld-shepard.nw"></a>`nw` | `int option` |  |
| <a name="fld-shepard.limits"></a>`limits` | `InterpLimits.t option` |  |

### <a name="val-rbf"></a>`rbf`

```sml
val rbf : {
  points : Tensor.f64,
  values : RealVector.vector,
  kernel : rbf_kernel,
  polyDegree : int option,
  smoothing : real,
  limits : InterpLimits.t option
} -> t
```

`rbf cfg` builds a polynomial-augmented radial basis function interpolant via symmetric indefinite factorization.

When `polyDegree` is `NONE`, selects the minimal polynomial degree needed for conditional positive definiteness; `SOME ~1` disables polynomial terms.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) on invalid parameters, duplicate or collinear/singular sites, non-finite inputs, or exceeded limits.

**Equivalents** NAG `e01zm`; SciPy `RBFInterpolator`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rbf.points"></a>`points` | `Tensor.f64` |  |
| <a name="fld-rbf.values"></a>`values` | `RealVector.vector` |  |
| <a name="fld-rbf.kernel"></a>`kernel` | `rbf_kernel` |  |
| <a name="fld-rbf.polydegree"></a>`polyDegree` | `int option` |  |
| <a name="fld-rbf.smoothing"></a>`smoothing` | `real` |  |
| <a name="fld-rbf.limits"></a>`limits` | `InterpLimits.t option` |  |

### <a name="val-delaunaylinear"></a>`delaunayLinear`

```sml
val delaunayLinear : {
  points : Tensor.f64,
  values : RealVector.vector,
  fillValue : real option,
  limits : InterpLimits.t option
} -> t
```

`delaunayLinear cfg` builds a piecewise-linear interpolant over a 2D Delaunay triangulation or 3D Delaunay tetrahedralization.

Queries outside the convex hull return `fillValue` (`NaN` by default).

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) on unsupported dimension (other than 2 or 3), duplicate/degenerate sites, insufficient data, or exceeded limits.

**Equivalents** SciPy `LinearNDInterpolator`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-delaunaylinear.points"></a>`points` | `Tensor.f64` |  |
| <a name="fld-delaunaylinear.values"></a>`values` | `RealVector.vector` |  |
| <a name="fld-delaunaylinear.fillvalue"></a>`fillValue` | `real option` |  |
| <a name="fld-delaunaylinear.limits"></a>`limits` | `InterpLimits.t option` |  |

### <a name="val-cloughtocher2d"></a>`cloughTocher2d`

```sml
val cloughTocher2d : {
  points : Tensor.f64,
  values : RealVector.vector,
  grads : Tensor.f64 option,
  fillValue : real option,
  limits : InterpLimits.t option
} -> t
```

`cloughTocher2d cfg` builds a C1 Clough-Tocher macro-element cubic 2D interpolant over Delaunay triangles.

Estimates vertex gradients by local weighted quadratic fitting when `grads` is `NONE`, and returns `fillValue` (`NaN` by default) outside the convex hull.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) on non-2D inputs, duplicate/collinear sites, mismatched `grads`, or exceeded limits.

**Equivalents** NAG `e01sa`; SciPy `CloughTocher2DInterpolator`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cloughtocher2d.points"></a>`points` | `Tensor.f64` |  |
| <a name="fld-cloughtocher2d.values"></a>`values` | `RealVector.vector` |  |
| <a name="fld-cloughtocher2d.grads"></a>`grads` | `Tensor.f64 option` |  |
| <a name="fld-cloughtocher2d.fillvalue"></a>`fillValue` | `real option` |  |
| <a name="fld-cloughtocher2d.limits"></a>`limits` | `InterpLimits.t option` |  |

### <a name="val-naturalneighbor2d"></a>`naturalNeighbor2d`

```sml
val naturalNeighbor2d : {
  points : Tensor.f64,
  values : RealVector.vector,
  fillValue : real option,
  limits : InterpLimits.t option
} -> t
```

`naturalNeighbor2d cfg` builds a Sibson natural-neighbor 2D interpolant over clipped Voronoi cells.

Returns `fillValue` (`NaN` by default) outside the convex hull.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) on non-2D inputs, duplicate/collinear sites, insufficient data, or exceeded limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-naturalneighbor2d.points"></a>`points` | `Tensor.f64` |  |
| <a name="fld-naturalneighbor2d.values"></a>`values` | `RealVector.vector` |  |
| <a name="fld-naturalneighbor2d.fillvalue"></a>`fillValue` | `real option` |  |
| <a name="fld-naturalneighbor2d.limits"></a>`limits` | `InterpLimits.t option` |  |

## Metadata and evaluation

### <a name="val-dim"></a>`dim`

```sml
val dim : t -> int
```

`dim s` returns the spatial dimension of `s`.

### <a name="val-numpoints"></a>`numPoints`

```sml
val numPoints : t -> int
```

`numPoints s` returns the number of scattered data sites in `s`.

### <a name="val-methodname"></a>`methodName`

```sml
val methodName : t -> string
```

`methodName s` returns a short descriptive method tag for `s`.

### <a name="val-eval"></a>`eval`

```sml
val eval : t * RealVector.vector -> real
```

`eval (s, point)` evaluates `s` at `d`\-dimensional coordinate vector `point`.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) on dimension mismatch or non-finite coordinates.

**Equivalents** NAG `e01sb`, `e01sh`, `e01th`, `e01zh`.

### <a name="val-evalbatch"></a>`evalBatch`

```sml
val evalBatch : t * Tensor.f64 -> Tensor.f64
```

`evalBatch (s, points)` evaluates `s` over batch tensor `points` of shape `[..., d]`, returning shape `[...]`.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) on trailing dimension mismatch or non-finite coordinates.

### <a name="val-grad"></a>`grad`

```sml
val grad : t * RealVector.vector -> RealVector.vector
```

`grad (s, point)` evaluates the gradient vector of `s` at `d`\-dimensional `point`.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) on dimension mismatch or non-finite coordinates.

**Equivalents** NAG `e01sh`, `e01th`, `e01zh`.

---

<sub>Generated by runedoc from lib/math/interp/interp\_scattered\_sig.sml; do not edit.</sub>
