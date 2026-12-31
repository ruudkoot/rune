# signature INTERP_GRID

[Multivariate Interpolation &amp; Curve/Surface Fitting](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **INTERP_GRID**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 14 of 14 entries documented |
| Tests | not listed |
| Source | [lib/math/interp/interp\_grid\_sig.sml](../../../../../lib/math/interp/interp_grid_sig.sml) |

## Synopsis

```sml
signature INTERP_GRID
structure InterpGrid :> INTERP_GRID
```

| Implementation |  | Source |
| --- | --- | --- |
| [`InterpGrid`](../str/InterpGrid.md) | Arbitrary-dimension regular-grid interpolation (nearest, multilinear, Catmull-Rom cubic convolution, C2 bicubic/nD cubic splines, and tensor-product B-splines) with analytical gradients, mixed partial derivatives, and exact axis-aligned box integration. | [lib/math/interp/interp\_grid.sml](../../../../../lib/math/interp/interp_grid.sml) |

Arbitrary-dimension regular-grid interpolation supporting nearest-neighbor,
multilinear, Catmull-Rom cubic convolution, C2 bicubic/nD cubic splines,
and arbitrary-degree tensor-product B-splines with exact gradients and
axis-aligned box integration.

**Equivalents** NAG Mark 31.1 `E01` (`e01da`); SciPy
`scipy.interpolate.RegularGridInterpolator`, `RectBivariateSpline`.

## Contents

[Constructors](#constructors) &middot;
[Metadata](#metadata) &middot;
[Evaluation, derivatives, and box integration](#evaluation-derivatives-and-box-integration)

## Interface

<pre>
signature INTERP_GRID =
sig
  type <a href="#type-t">t</a>
  datatype <a href="#type-method">method</a> =
      <a href="#con-nearest">Nearest</a>
    | <a href="#con-linear">Linear</a>
    | <a href="#con-catmullrom">CatmullRom</a>
    | <a href="#con-cubicspline">CubicSpline</a>
    | <a href="#con-tensorbspline">TensorBSpline</a> of int
  datatype <a href="#type-bounds_mode">bounds_mode</a> =
      <a href="#con-boundserror">BoundsError</a>
    | <a href="#con-boundsclamp">BoundsClamp</a>
    | <a href="#con-boundsextrap">BoundsExtrap</a>
    | <a href="#con-boundsfill">BoundsFill</a> of real
  val <a href="#val-create">create</a> : {
    <a href="#fld-create.axes">axes</a> : RealVector.vector vector,
    <a href="#fld-create.values">values</a> : Tensor.f64,
    <a href="#fld-create.method">method</a> : method,
    <a href="#fld-create.bounds">bounds</a> : bounds_mode,
    <a href="#fld-create.limits">limits</a> : InterpLimits.t option
  } -&gt; t
  val <a href="#val-bicubic">bicubic</a> : {
    <a href="#fld-bicubic.xs">xs</a> : RealVector.vector,
    <a href="#fld-bicubic.ys">ys</a> : RealVector.vector,
    <a href="#fld-bicubic.zs">zs</a> : Tensor.f64,
    <a href="#fld-bicubic.bounds">bounds</a> : bounds_mode,
    <a href="#fld-bicubic.limits">limits</a> : InterpLimits.t option
  } -&gt; t
  val <a href="#val-dim">dim</a> : t -&gt; int
  val <a href="#val-shape">shape</a> : t -&gt; int list
  val <a href="#val-axes">axes</a> : t -&gt; RealVector.vector vector
  val <a href="#val-methodname">methodName</a> : t -&gt; string
  val <a href="#val-eval">eval</a> : t * RealVector.vector -&gt; real
  val <a href="#val-evalbatch">evalBatch</a> : t * Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-grad">grad</a> : t * RealVector.vector -&gt; RealVector.vector
  val <a href="#val-partialderiv">partialDeriv</a> : t * int vector * RealVector.vector -&gt; real
  val <a href="#val-integrate">integrate</a> : t * RealVector.vector * RealVector.vector -&gt; real
end
</pre>

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable fitted regular-grid interpolant handle.

### <a name="type-method"></a>`method`

```sml
datatype method =
    Nearest
  | Linear
  | CatmullRom
  | CubicSpline
  | TensorBSpline of int
```

Separable interpolation kernel applied along every grid axis.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-nearest"></a>`Nearest` |  | Nearest grid sample along each axis. |
| <a name="con-linear"></a>`Linear` |  | Multilinear interpolation over enclosing hypercube corners. |
| <a name="con-catmullrom"></a>`CatmullRom` |  | Local C1 Catmull-Rom / Keys cubic convolution along each axis. |
| <a name="con-cubicspline"></a>`CubicSpline` |  | Exact C2 tensor-product not-a-knot cubic spline (`e01da`). |
| <a name="con-tensorbspline"></a>`TensorBSpline` | `int` | Arbitrary-degree tensor-product interpolating B-spline. |

### <a name="type-bounds_mode"></a>`bounds_mode`

```sml
datatype bounds_mode =
    BoundsError
  | BoundsClamp
  | BoundsExtrap
  | BoundsFill of real
```

Out-of-bounds query handling outside the grid domain box.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-boundserror"></a>`BoundsError` |  | Raise [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) (`InvalidInput`) on out-of-bounds queries. |
| <a name="con-boundsclamp"></a>`BoundsClamp` |  | Clamp query coordinates to axis endpoints before evaluation. |
| <a name="con-boundsextrap"></a>`BoundsExtrap` |  | Extrapolate smoothly using boundary pieces. |
| <a name="con-boundsfill"></a>`BoundsFill` | `real` | Return the supplied constant fill value outside the grid box. |

## Constructors

### <a name="val-create"></a>`create`

```sml
val create : {
  axes : RealVector.vector vector,
  values : Tensor.f64,
  method : method,
  bounds : bounds_mode,
  limits : InterpLimits.t option
} -> t
```

`create {axes, values, method, bounds, limits}` builds an n-dimensional regular-grid interpolant.

Each axis in `axes` must be strictly increasing; `values` must have shape matching the axis lengths.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) on shape mismatch, unsorted axes, non-finite inputs, or exceeded limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-create.axes"></a>`axes` | `RealVector.vector vector` |  |
| <a name="fld-create.values"></a>`values` | `Tensor.f64` |  |
| <a name="fld-create.method"></a>`method` | `method` |  |
| <a name="fld-create.bounds"></a>`bounds` | `bounds_mode` |  |
| <a name="fld-create.limits"></a>`limits` | `InterpLimits.t option` |  |

### <a name="val-bicubic"></a>`bicubic`

```sml
val bicubic : {
  xs : RealVector.vector,
  ys : RealVector.vector,
  zs : Tensor.f64,
  bounds : bounds_mode,
  limits : InterpLimits.t option
} -> t
```

`bicubic {xs, ys, zs, bounds, limits}` builds a 2D C2 bicubic spline interpolant on `[xs] x [ys]`.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) on shape mismatch, unsorted axes, non-finite inputs, or exceeded limits.

**Equivalents** NAG `e01da`; SciPy `RectBivariateSpline`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bicubic.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-bicubic.ys"></a>`ys` | `RealVector.vector` |  |
| <a name="fld-bicubic.zs"></a>`zs` | `Tensor.f64` |  |
| <a name="fld-bicubic.bounds"></a>`bounds` | `bounds_mode` |  |
| <a name="fld-bicubic.limits"></a>`limits` | `InterpLimits.t option` |  |

## Metadata

### <a name="val-dim"></a>`dim`

```sml
val dim : t -> int
```

`dim g` returns the number of spatial dimensions of `g`.

### <a name="val-shape"></a>`shape`

```sml
val shape : t -> int list
```

`shape g` returns the grid extents along each axis of `g`.

### <a name="val-axes"></a>`axes`

```sml
val axes : t -> RealVector.vector vector
```

`axes g` returns the strictly increasing coordinate vectors of `g`.

### <a name="val-methodname"></a>`methodName`

```sml
val methodName : t -> string
```

`methodName g` returns a short descriptive name of `g`'s interpolation method.

## Evaluation, derivatives, and box integration

### <a name="val-eval"></a>`eval`

```sml
val eval : t * RealVector.vector -> real
```

`eval (g, point)` evaluates `g` at `d`\-dimensional coordinate vector `point`.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) on dimension mismatch, non-finite coordinates, or out-of-bounds under [`BoundsError`](#con-boundserror).

### <a name="val-evalbatch"></a>`evalBatch`

```sml
val evalBatch : t * Tensor.f64 -> Tensor.f64
```

`evalBatch (g, points)` evaluates `g` at batch tensor `points` of shape `[..., d]`, returning shape `[...]`.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) on trailing dimension mismatch, non-finite coordinates, or out-of-bounds under [`BoundsError`](#con-boundserror).

### <a name="val-grad"></a>`grad`

```sml
val grad : t * RealVector.vector -> RealVector.vector
```

`grad (g, point)` computes the analytical gradient vector `(df/dx_0, ..., df/dx_{d-1})` at `point`.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) on dimension mismatch, non-finite coordinates, or out-of-bounds under [`BoundsError`](#con-boundserror).

### <a name="val-partialderiv"></a>`partialDeriv`

```sml
val partialDeriv : t * int vector * RealVector.vector -> real
```

`partialDeriv (g, orders, point)` computes the mixed partial derivative specified by per-axis derivative `orders`.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) on dimension mismatch, negative orders, non-finite coordinates, or out-of-bounds under [`BoundsError`](#con-boundserror).

### <a name="val-integrate"></a>`integrate`

```sml
val integrate : t * RealVector.vector * RealVector.vector -> real
```

`integrate (g, lo, hi)` computes the exact definite integral of `g` over axis-aligned box `[lo, hi]`.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) on dimension mismatch, non-finite bounds, or out-of-bounds under [`BoundsError`](#con-boundserror).

---

<sub>Generated by runedoc from lib/math/interp/interp\_grid\_sig.sml; do not edit.</sub>
