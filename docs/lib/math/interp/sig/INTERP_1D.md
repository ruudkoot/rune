# signature INTERP_1D

[Multivariate Interpolation &amp; Curve/Surface Fitting](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **INTERP_1D**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
| Tests | not listed |
| Source | [lib/math/interp/interp\_1d\_sig.sml](../../../../../lib/math/interp/interp_1d_sig.sml) |

## Synopsis

```sml
signature INTERP_1D
structure Interp1d :> INTERP_1D
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Interp1d`](../str/Interp1d.md) | One-dimensional advanced interpolation: Berrut-Trefethen barycentric Lagrange and Chebyshev, Floater-Hormann pole-free rational, osculatory Newton-Hermite, and arbitrary-degree banded B-spline interpolation. | [lib/math/interp/interp\_1d.sml](../../../../../lib/math/interp/interp_1d.sml) |

One-dimensional advanced interpolation: Berrut-Trefethen barycentric
Lagrange and Chebyshev interpolation, pole-free Floater-Hormann rational
interpolation, osculatory Newton-Hermite interpolation, and arbitrary-degree
banded interpolating B-splines.

**Equivalents** NAG Mark 31.1 `E01` (`e01ae`, `e01ba`, `e01be`, `e01bf`,
`e01bg`, `e01bh`); SciPy `scipy.interpolate.BarycentricInterpolator`,
`scipy.interpolate.make_interp_spline`.

## Contents

[Constructors](#constructors) &middot;
[Evaluation, derivatives, and integration](#evaluation-derivatives-and-integration)

## Interface

<pre>
signature INTERP_1D =
sig
  type <a href="#type-t">t</a>
  datatype <a href="#type-cheb_node_kind">cheb_node_kind</a> =
      <a href="#con-chebfirstkind">ChebFirstKind</a>
    | <a href="#con-chebsecondkind">ChebSecondKind</a>
  datatype <a href="#type-bspline_bc">bspline_bc</a> =
      <a href="#con-notaknot">NotAKnot</a>
    | <a href="#con-natural">Natural</a>
    | <a href="#con-clamped">Clamped</a> of real * real
    | <a href="#con-periodic">Periodic</a>
  val <a href="#val-chebyshevnodes">chebyshevNodes</a> : {
    <a href="#fld-chebyshevnodes.a">a</a> : real,
    <a href="#fld-chebyshevnodes.b">b</a> : real,
    <a href="#fld-chebyshevnodes.n">n</a> : int,
    <a href="#fld-chebyshevnodes.kind">kind</a> : cheb_node_kind
  } -&gt; RealVector.vector
  val <a href="#val-barycentriclagrange">barycentricLagrange</a> : {
    <a href="#fld-barycentriclagrange.xs">xs</a> : RealVector.vector,
    <a href="#fld-barycentriclagrange.ys">ys</a> : RealVector.vector,
    <a href="#fld-barycentriclagrange.limits">limits</a> : InterpLimits.t option
  } -&gt; t
  val <a href="#val-barycentricchebyshev">barycentricChebyshev</a> : {
    <a href="#fld-barycentricchebyshev.a">a</a> : real,
    <a href="#fld-barycentricchebyshev.b">b</a> : real,
    <a href="#fld-barycentricchebyshev.ys">ys</a> : RealVector.vector,
    <a href="#fld-barycentricchebyshev.kind">kind</a> : cheb_node_kind,
    <a href="#fld-barycentricchebyshev.limits">limits</a> : InterpLimits.t option
  } -&gt; t
  val <a href="#val-barycentricrational">barycentricRational</a> : {
    <a href="#fld-barycentricrational.xs">xs</a> : RealVector.vector,
    <a href="#fld-barycentricrational.ys">ys</a> : RealVector.vector,
    <a href="#fld-barycentricrational.order">order</a> : int,
    <a href="#fld-barycentricrational.limits">limits</a> : InterpLimits.t option
  } -&gt; t
  val <a href="#val-hermite">hermite</a> : {
    <a href="#fld-hermite.nodes">nodes</a> : {x : real, derivs : RealVector.vector} vector,
    <a href="#fld-hermite.limits">limits</a> : InterpLimits.t option
  } -&gt; t
  val <a href="#val-bsplineinterp">bsplineInterp</a> : {
    <a href="#fld-bsplineinterp.xs">xs</a> : RealVector.vector,
    <a href="#fld-bsplineinterp.ys">ys</a> : RealVector.vector,
    <a href="#fld-bsplineinterp.degree">degree</a> : int,
    <a href="#fld-bsplineinterp.bc">bc</a> : bspline_bc,
    <a href="#fld-bsplineinterp.limits">limits</a> : InterpLimits.t option
  } -&gt; t
  val <a href="#val-fromspline">fromSpline</a> : Spline.t -&gt; t
  val <a href="#val-domain">domain</a> : t -&gt; real * real
  val <a href="#val-kindname">kindName</a> : t -&gt; string
  val <a href="#val-eval">eval</a> : t * real -&gt; real
  val <a href="#val-evalbatch">evalBatch</a> : t * Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-deriv">deriv</a> : t * real -&gt; real
  val <a href="#val-derivorder">derivOrder</a> : t * int * real -&gt; real
  val <a href="#val-integrate">integrate</a> : t * real * real -&gt; real
end
</pre>

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable fitted one-dimensional interpolant handle.

### <a name="type-cheb_node_kind"></a>`cheb_node_kind`

```sml
datatype cheb_node_kind =
    ChebFirstKind
  | ChebSecondKind
```

Chebyshev node family for [`chebyshevNodes`](#val-chebyshevnodes) and [`barycentricChebyshev`](#val-barycentricchebyshev).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-chebfirstkind"></a>`ChebFirstKind` |  | Chebyshev roots `cos((2j + 1) * pi / (2n))` mapped to `[a, b]`. |
| <a name="con-chebsecondkind"></a>`ChebSecondKind` |  | Chebyshev-Lobatto extrema `cos(j * pi / (n - 1))` mapped to `[a, b]`. |

### <a name="type-bspline_bc"></a>`bspline_bc`

```sml
datatype bspline_bc =
    NotAKnot
  | Natural
  | Clamped of real * real
  | Periodic
```

Boundary condition for arbitrary-degree 1D interpolating B-splines.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-notaknot"></a>`NotAKnot` |  | Continuous highest derivative at boundary interior knots. |
| <a name="con-natural"></a>`Natural` |  | Vanishing even/higher derivatives at both endpoints. |
| <a name="con-clamped"></a>`Clamped` | `real * real` | Prescribed first derivatives `(dyLo, dyHi)` at endpoints. |
| <a name="con-periodic"></a>`Periodic` |  | Periodic value and derivatives across endpoints. |

## Constructors

### <a name="val-chebyshevnodes"></a>`chebyshevNodes`

```sml
val chebyshevNodes : {
  a : real,
  b : real,
  n : int,
  kind : cheb_node_kind
} -> RealVector.vector
```

`chebyshevNodes {a, b, n, kind}` generates `n` ascending Chebyshev nodes on `[a, b]`.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) if `a >= b`, bounds are non-finite, or `n < 1` (or `n < 2` for [`ChebSecondKind`](#con-chebsecondkind)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-chebyshevnodes.a"></a>`a` | `real` |  |
| <a name="fld-chebyshevnodes.b"></a>`b` | `real` |  |
| <a name="fld-chebyshevnodes.n"></a>`n` | `int` |  |
| <a name="fld-chebyshevnodes.kind"></a>`kind` | `cheb_node_kind` |  |

### <a name="val-barycentriclagrange"></a>`barycentricLagrange`

```sml
val barycentricLagrange : {
  xs : RealVector.vector,
  ys : RealVector.vector,
  limits : InterpLimits.t option
} -> t
```

`barycentricLagrange {xs, ys, limits}` builds a Berrut-Trefethen barycentric Lagrange interpolant.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) on mismatched lengths, duplicate or non-finite inputs, or exceeded limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-barycentriclagrange.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-barycentriclagrange.ys"></a>`ys` | `RealVector.vector` |  |
| <a name="fld-barycentriclagrange.limits"></a>`limits` | `InterpLimits.t option` |  |

### <a name="val-barycentricchebyshev"></a>`barycentricChebyshev`

```sml
val barycentricChebyshev : {
  a : real,
  b : real,
  ys : RealVector.vector,
  kind : cheb_node_kind,
  limits : InterpLimits.t option
} -> t
```

`barycentricChebyshev {a, b, ys, kind, limits}` builds an O(n)-weight Chebyshev barycentric interpolant on `[a, b]`.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) on invalid interval, empty `ys`, non-finite inputs, or exceeded limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-barycentricchebyshev.a"></a>`a` | `real` |  |
| <a name="fld-barycentricchebyshev.b"></a>`b` | `real` |  |
| <a name="fld-barycentricchebyshev.ys"></a>`ys` | `RealVector.vector` |  |
| <a name="fld-barycentricchebyshev.kind"></a>`kind` | `cheb_node_kind` |  |
| <a name="fld-barycentricchebyshev.limits"></a>`limits` | `InterpLimits.t option` |  |

### <a name="val-barycentricrational"></a>`barycentricRational`

```sml
val barycentricRational : {
  xs : RealVector.vector,
  ys : RealVector.vector,
  order : int,
  limits : InterpLimits.t option
} -> t
```

`barycentricRational {xs, ys, order, limits}` builds a pole-free Floater-Hormann rational interpolant of blending order `order`.

Nodes `xs` must be strictly increasing, with `0 <= order < length xs`.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) on unsorted/duplicate nodes, invalid `order`, non-finite inputs, or exceeded limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-barycentricrational.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-barycentricrational.ys"></a>`ys` | `RealVector.vector` |  |
| <a name="fld-barycentricrational.order"></a>`order` | `int` |  |
| <a name="fld-barycentricrational.limits"></a>`limits` | `InterpLimits.t option` |  |

### <a name="val-hermite"></a>`hermite`

```sml
val hermite : {
  nodes : {x : real, derivs : RealVector.vector} vector,
  limits : InterpLimits.t option
} -> t
```

`hermite {nodes, limits}` builds an osculatory Newton-Hermite polynomial matching arbitrary derivative orders at each node.

Each entry `{x, derivs}` supplies `f(x), f'(x), ..., f^(m-1)(x)` at distinct node `x`.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) on empty/duplicate nodes, empty `derivs`, non-finite inputs, or exceeded limits.

**Equivalents** NAG `e01ae`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hermite.nodes"></a>`nodes` | `{x : real, derivs : RealVector.vector} vector` |  |
| <a name="fld-hermite.limits"></a>`limits` | `InterpLimits.t option` |  |

### <a name="val-bsplineinterp"></a>`bsplineInterp`

```sml
val bsplineInterp : {
  xs : RealVector.vector,
  ys : RealVector.vector,
  degree : int,
  bc : bspline_bc,
  limits : InterpLimits.t option
} -> t
```

`bsplineInterp {xs, ys, degree, bc, limits}` builds a degree-`degree` interpolating B-spline via banded linear solve.

Nodes `xs` must be strictly increasing and satisfy `length xs >= degree + 1`.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) on invalid degree, unsorted/duplicate nodes, singular system, or exceeded limits.

**Equivalents** NAG `e01ba`; SciPy `make_interp_spline`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bsplineinterp.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-bsplineinterp.ys"></a>`ys` | `RealVector.vector` |  |
| <a name="fld-bsplineinterp.degree"></a>`degree` | `int` |  |
| <a name="fld-bsplineinterp.bc"></a>`bc` | `bspline_bc` |  |
| <a name="fld-bsplineinterp.limits"></a>`limits` | `InterpLimits.t option` |  |

### <a name="val-fromspline"></a>`fromSpline`

```sml
val fromSpline : Spline.t -> t
```

`fromSpline s` wraps a [`Spline`](../../float/str/Spline.md) cubic, PCHIP, or Akima interpolant as an [`Interp1d.t`](#type-t).

## Evaluation, derivatives, and integration

### <a name="val-domain"></a>`domain`

```sml
val domain : t -> real * real
```

`domain p` returns the bounding interval `(xMin, xMax)` of `p`.

### <a name="val-kindname"></a>`kindName`

```sml
val kindName : t -> string
```

`kindName p` returns a short descriptive method tag for `p`.

### <a name="val-eval"></a>`eval`

```sml
val eval : t * real -> real
```

`eval (p, x)` evaluates `p` at scalar point `x`.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) with [`InterpError.NonFiniteInput`](../sig/INTERP_ERROR.md#con-nonfiniteinput) if `x` is non-finite.

### <a name="val-evalbatch"></a>`evalBatch`

```sml
val evalBatch : t * Tensor.f64 -> Tensor.f64
```

`evalBatch (p, xs)` evaluates `p` at every element of `f64` tensor `xs`, preserving shape.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) with [`InterpError.NonFiniteInput`](../sig/INTERP_ERROR.md#con-nonfiniteinput) if any coordinate is non-finite.

### <a name="val-deriv"></a>`deriv`

```sml
val deriv : t * real -> real
```

`deriv (p, x)` evaluates the first derivative `p'(x)` at `x`.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) with [`InterpError.NonFiniteInput`](../sig/INTERP_ERROR.md#con-nonfiniteinput) if `x` is non-finite.

### <a name="val-derivorder"></a>`derivOrder`

```sml
val derivOrder : t * int * real -> real
```

`derivOrder (p, order, x)` evaluates the `order`\-th derivative of `p` at `x`.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) if `order < 0` or `x` is non-finite.

### <a name="val-integrate"></a>`integrate`

```sml
val integrate : t * real * real -> real
```

`integrate (p, a, b)` computes the definite integral of `p` over `[a, b]`.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) with [`InterpError.NonFiniteInput`](../sig/INTERP_ERROR.md#con-nonfiniteinput) if `a` or `b` is non-finite.

---

<sub>Generated by runedoc from lib/math/interp/interp\_1d\_sig.sml; do not edit.</sub>
