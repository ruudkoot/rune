# signature NAG_E01

[NAG Compatibility: Interpolation &amp; Curve/Surface Fitting (E01-E02)](../README.md) &rsaquo; Mathematics &rsaquo; **NAG_E01**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 32 of 32 entries documented |
| Tests | not listed |
| Source | [lib/compat/nag/interp/nag\_e01\_sig.sml](../../../../../lib/compat/nag/interp/nag_e01_sig.sml) |

## Synopsis

```sml
signature NAG_E01
structure NagE01 :> NAG_E01
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NagE01`](../str/NagE01.md) | NAG Mark 31.1 Chapter E01 interpolation compatibility facade. | [lib/compat/nag/interp/nag\_e01.sml](../../../../../lib/compat/nag/interp/nag_e01.sml) |

NAG Mark 31.1 Chapter `E01` interpolation compatibility facade covering
1D Hermite, cubic, and monotone PCHIP splines, 2D bicubic grid splines,
2D/3D/nD Renka modified Shepard, Clough-Tocher C1 scattered interpolation,
and nD Radial Basis Functions.

**Equivalents** NAG Mark 31.1 `E01` ([`e01ae`](#val-e01ae), [`e01ba`](#val-e01ba), [`e01be`](#val-e01be), [`e01bf`](#val-e01bf),
[`e01bg`](#val-e01bg), [`e01bh`](#val-e01bh), [`e01da`](#val-e01da), [`e01sa`](#val-e01sa), [`e01sb`](#val-e01sb), [`e01sg`](#val-e01sg), [`e01sh`](#val-e01sh), [`e01tg`](#val-e01tg),
[`e01th`](#val-e01th), [`e01zg`](#val-e01zg), [`e01zh`](#val-e01zh), [`e01zm`](#val-e01zm)); [`Interp1d`](../../../math/interp/str/Interp1d.md), [`InterpGrid`](../../../math/interp/str/InterpGrid.md),
[`InterpScattered`](../../../math/interp/str/InterpScattered.md), [`Spline`](../../../math/float/str/Spline.md).

## Contents

[1D Interpolation](#1d-interpolation) &middot;
[2D Gridded Interpolation](#2d-gridded-interpolation) &middot;
[2D, 3D, and nD Scattered Interpolation](#2d-3d-and-nd-scattered-interpolation)

## Interface

<pre>
signature NAG_E01 =
sig
  val <a href="#val-e01ae">e01ae</a> : {<a href="#fld-e01ae.nodes">nodes</a> : {x : real, derivs : RealVector.vector} vector} -&gt; Interp1d.t
  val <a href="#val-nag_1d_hermite_interp">nag_1d_hermite_interp</a> : {<a href="#fld-nag_1d_hermite_interp.nodes">nodes</a> : {x : real, derivs : RealVector.vector} vector} -&gt; Interp1d.t
  val <a href="#val-e01ba">e01ba</a> : RealVector.vector * RealVector.vector -&gt; Spline.t
  val <a href="#val-nag_1d_spline_interpolant">nag_1d_spline_interpolant</a> : RealVector.vector * RealVector.vector -&gt; Spline.t
  val <a href="#val-e01be">e01be</a> : RealVector.vector * RealVector.vector -&gt; Spline.t
  val <a href="#val-nag_1d_monotonic_interpolant">nag_1d_monotonic_interpolant</a> : RealVector.vector * RealVector.vector -&gt; Spline.t
  val <a href="#val-e01bf">e01bf</a> : Spline.t * RealVector.vector -&gt; RealVector.vector
  val <a href="#val-nag_1d_monotonic_eval">nag_1d_monotonic_eval</a> : Spline.t * RealVector.vector -&gt; RealVector.vector
  val <a href="#val-e01bg">e01bg</a> : Spline.t * RealVector.vector -&gt; {<a href="#fld-e01bg.values">values</a> : RealVector.vector, <a href="#fld-e01bg.derivs">derivs</a> : RealVector.vector}
  val <a href="#val-nag_1d_monotonic_deriv">nag_1d_monotonic_deriv</a> : Spline.t * RealVector.vector -&gt; {<a href="#fld-nag_1d_monotonic_deriv.values">values</a> : RealVector.vector, <a href="#fld-nag_1d_monotonic_deriv.derivs">derivs</a> : RealVector.vector}
  val <a href="#val-e01bh">e01bh</a> : Spline.t * real * real -&gt; real
  val <a href="#val-nag_1d_monotonic_intg">nag_1d_monotonic_intg</a> : Spline.t * real * real -&gt; real
  val <a href="#val-e01da">e01da</a> : {<a href="#fld-e01da.xs">xs</a> : RealVector.vector, <a href="#fld-e01da.ys">ys</a> : RealVector.vector, <a href="#fld-e01da.zs">zs</a> : Tensor.f64} -&gt; InterpGrid.t
  val <a href="#val-nag_2d_spline_interpolant">nag_2d_spline_interpolant</a> : {<a href="#fld-nag_2d_spline_interpolant.xs">xs</a> : RealVector.vector, <a href="#fld-nag_2d_spline_interpolant.ys">ys</a> : RealVector.vector, <a href="#fld-nag_2d_spline_interpolant.zs">zs</a> : Tensor.f64} -&gt; InterpGrid.t
  val <a href="#val-e01sa">e01sa</a> : {<a href="#fld-e01sa.xs">xs</a> : RealVector.vector, <a href="#fld-e01sa.ys">ys</a> : RealVector.vector, <a href="#fld-e01sa.fs">fs</a> : RealVector.vector} -&gt; InterpScattered.t
  val <a href="#val-nag_2d_scat_interpolant">nag_2d_scat_interpolant</a> : {<a href="#fld-nag_2d_scat_interpolant.xs">xs</a> : RealVector.vector, <a href="#fld-nag_2d_scat_interpolant.ys">ys</a> : RealVector.vector, <a href="#fld-nag_2d_scat_interpolant.fs">fs</a> : RealVector.vector} -&gt; InterpScattered.t
  val <a href="#val-e01sb">e01sb</a> : InterpScattered.t * real * real -&gt; real
  val <a href="#val-nag_2d_scat_eval">nag_2d_scat_eval</a> : InterpScattered.t * real * real -&gt; real
  val <a href="#val-e01sg">e01sg</a> : {
    <a href="#fld-e01sg.xs">xs</a> : RealVector.vector,
    <a href="#fld-e01sg.ys">ys</a> : RealVector.vector,
    <a href="#fld-e01sg.fs">fs</a> : RealVector.vector,
    <a href="#fld-e01sg.nq">nq</a> : int option,
    <a href="#fld-e01sg.nw">nw</a> : int option
  } -&gt; InterpScattered.t
  val <a href="#val-nag_2d_shep_interp">nag_2d_shep_interp</a> : {
    <a href="#fld-nag_2d_shep_interp.xs">xs</a> : RealVector.vector,
    <a href="#fld-nag_2d_shep_interp.ys">ys</a> : RealVector.vector,
    <a href="#fld-nag_2d_shep_interp.fs">fs</a> : RealVector.vector,
    <a href="#fld-nag_2d_shep_interp.nq">nq</a> : int option,
    <a href="#fld-nag_2d_shep_interp.nw">nw</a> : int option
  } -&gt; InterpScattered.t
  val <a href="#val-e01sh">e01sh</a> : InterpScattered.t * real * real -&gt; {<a href="#fld-e01sh.value">value</a> : real, <a href="#fld-e01sh.qx">qx</a> : real, <a href="#fld-e01sh.qy">qy</a> : real}
  val <a href="#val-nag_2d_shep_eval">nag_2d_shep_eval</a> : InterpScattered.t * real * real -&gt; {<a href="#fld-nag_2d_shep_eval.value">value</a> : real, <a href="#fld-nag_2d_shep_eval.qx">qx</a> : real, <a href="#fld-nag_2d_shep_eval.qy">qy</a> : real}
  val <a href="#val-e01tg">e01tg</a> : {
    <a href="#fld-e01tg.xs">xs</a> : RealVector.vector,
    <a href="#fld-e01tg.ys">ys</a> : RealVector.vector,
    <a href="#fld-e01tg.zs">zs</a> : RealVector.vector,
    <a href="#fld-e01tg.fs">fs</a> : RealVector.vector,
    <a href="#fld-e01tg.nq">nq</a> : int option,
    <a href="#fld-e01tg.nw">nw</a> : int option
  } -&gt; InterpScattered.t
  val <a href="#val-nag_3d_shep_interp">nag_3d_shep_interp</a> : {
    <a href="#fld-nag_3d_shep_interp.xs">xs</a> : RealVector.vector,
    <a href="#fld-nag_3d_shep_interp.ys">ys</a> : RealVector.vector,
    <a href="#fld-nag_3d_shep_interp.zs">zs</a> : RealVector.vector,
    <a href="#fld-nag_3d_shep_interp.fs">fs</a> : RealVector.vector,
    <a href="#fld-nag_3d_shep_interp.nq">nq</a> : int option,
    <a href="#fld-nag_3d_shep_interp.nw">nw</a> : int option
  } -&gt; InterpScattered.t
  val <a href="#val-e01th">e01th</a> : InterpScattered.t * real * real * real -&gt; {<a href="#fld-e01th.value">value</a> : real, <a href="#fld-e01th.qx">qx</a> : real, <a href="#fld-e01th.qy">qy</a> : real, <a href="#fld-e01th.qz">qz</a> : real}
  val <a href="#val-nag_3d_shep_eval">nag_3d_shep_eval</a> : InterpScattered.t * real * real * real -&gt; {<a href="#fld-nag_3d_shep_eval.value">value</a> : real, <a href="#fld-nag_3d_shep_eval.qx">qx</a> : real, <a href="#fld-nag_3d_shep_eval.qy">qy</a> : real, <a href="#fld-nag_3d_shep_eval.qz">qz</a> : real}
  val <a href="#val-e01zg">e01zg</a> : {
    <a href="#fld-e01zg.points">points</a> : Tensor.f64,
    <a href="#fld-e01zg.values">values</a> : RealVector.vector,
    <a href="#fld-e01zg.nq">nq</a> : int option,
    <a href="#fld-e01zg.nw">nw</a> : int option
  } -&gt; InterpScattered.t
  val <a href="#val-nag_nd_shep_interp">nag_nd_shep_interp</a> : {
    <a href="#fld-nag_nd_shep_interp.points">points</a> : Tensor.f64,
    <a href="#fld-nag_nd_shep_interp.values">values</a> : RealVector.vector,
    <a href="#fld-nag_nd_shep_interp.nq">nq</a> : int option,
    <a href="#fld-nag_nd_shep_interp.nw">nw</a> : int option
  } -&gt; InterpScattered.t
  val <a href="#val-e01zh">e01zh</a> : InterpScattered.t * RealVector.vector -&gt; {<a href="#fld-e01zh.value">value</a> : real, <a href="#fld-e01zh.grad">grad</a> : RealVector.vector}
  val <a href="#val-nag_nd_shep_eval">nag_nd_shep_eval</a> : InterpScattered.t * RealVector.vector -&gt; {<a href="#fld-nag_nd_shep_eval.value">value</a> : real, <a href="#fld-nag_nd_shep_eval.grad">grad</a> : RealVector.vector}
  val <a href="#val-e01zm">e01zm</a> : {
    <a href="#fld-e01zm.points">points</a> : Tensor.f64,
    <a href="#fld-e01zm.values">values</a> : RealVector.vector,
    <a href="#fld-e01zm.kernel">kernel</a> : InterpScattered.rbf_kernel,
    <a href="#fld-e01zm.polydegree">polyDegree</a> : int option,
    <a href="#fld-e01zm.smoothing">smoothing</a> : real
  } -&gt; InterpScattered.t
  val <a href="#val-nag_nd_rbf_interp">nag_nd_rbf_interp</a> : {
    <a href="#fld-nag_nd_rbf_interp.points">points</a> : Tensor.f64,
    <a href="#fld-nag_nd_rbf_interp.values">values</a> : RealVector.vector,
    <a href="#fld-nag_nd_rbf_interp.kernel">kernel</a> : InterpScattered.rbf_kernel,
    <a href="#fld-nag_nd_rbf_interp.polydegree">polyDegree</a> : int option,
    <a href="#fld-nag_nd_rbf_interp.smoothing">smoothing</a> : real
  } -&gt; InterpScattered.t
end
</pre>

## 1D Interpolation

### <a name="val-e01ae"></a>`e01ae`

```sml
val e01ae : {nodes : {x : real, derivs : RealVector.vector} vector} -> Interp1d.t
```

`e01ae {nodes}` constructs an osculatory Newton-Hermite interpolant matching values and derivatives.

**Equivalents** NAG [`e01ae`](#val-e01ae) ([`nag_1d_hermite_interp`](#val-nag_1d_hermite_interp)); [`Interp1d.hermite`](../../../math/interp/sig/INTERP_1D.md#val-hermite).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-e01ae.nodes"></a>`nodes` | `{x : real, derivs : RealVector.vector} vector` |  |

### <a name="val-nag_1d_hermite_interp"></a>`nag_1d_hermite_interp`

```sml
val nag_1d_hermite_interp : {nodes : {x : real, derivs : RealVector.vector} vector} -> Interp1d.t
```

`nag_1d_hermite_interp args` constructs an osculatory Newton-Hermite interpolant ([`e01ae`](#val-e01ae)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_1d_hermite_interp.nodes"></a>`nodes` | `{x : real, derivs : RealVector.vector} vector` |  |

### <a name="val-e01ba"></a>`e01ba`

```sml
val e01ba : RealVector.vector * RealVector.vector -> Spline.t
```

`e01ba (xs, ys)` constructs a 1D not-a-knot cubic spline interpolant over strictly increasing `xs`.

**Equivalents** NAG [`e01ba`](#val-e01ba) ([`nag_1d_spline_interpolant`](#val-nag_1d_spline_interpolant)); [`Spline.fit`](../../../math/float/sig/SPLINE.md#val-fit).

### <a name="val-nag_1d_spline_interpolant"></a>`nag_1d_spline_interpolant`

```sml
val nag_1d_spline_interpolant : RealVector.vector * RealVector.vector -> Spline.t
```

`nag_1d_spline_interpolant (xs, ys)` constructs a 1D cubic spline interpolant ([`e01ba`](#val-e01ba)).

### <a name="val-e01be"></a>`e01be`

```sml
val e01be : RealVector.vector * RealVector.vector -> Spline.t
```

`e01be (xs, ys)` constructs a monotonicity-preserving PCHIP piecewise cubic Hermite interpolant.

**Equivalents** NAG [`e01be`](#val-e01be) ([`nag_1d_monotonic_interpolant`](#val-nag_1d_monotonic_interpolant)); [`Spline.fit`](../../../math/float/sig/SPLINE.md#val-fit).

### <a name="val-nag_1d_monotonic_interpolant"></a>`nag_1d_monotonic_interpolant`

```sml
val nag_1d_monotonic_interpolant : RealVector.vector * RealVector.vector -> Spline.t
```

`nag_1d_monotonic_interpolant (xs, ys)` constructs a monotone PCHIP interpolant ([`e01be`](#val-e01be)).

### <a name="val-e01bf"></a>`e01bf`

```sml
val e01bf : Spline.t * RealVector.vector -> RealVector.vector
```

`e01bf (s, xs)` evaluates 1D cubic/monotone spline `s` at every point in `xs`.

**Equivalents** NAG [`e01bf`](#val-e01bf) ([`nag_1d_monotonic_eval`](#val-nag_1d_monotonic_eval)); [`Spline.eval`](../../../math/float/sig/SPLINE.md#val-eval).

### <a name="val-nag_1d_monotonic_eval"></a>`nag_1d_monotonic_eval`

```sml
val nag_1d_monotonic_eval : Spline.t * RealVector.vector -> RealVector.vector
```

`nag_1d_monotonic_eval (s, xs)` evaluates 1D spline `s` across `xs` ([`e01bf`](#val-e01bf)).

### <a name="val-e01bg"></a>`e01bg`

```sml
val e01bg : Spline.t * RealVector.vector -> {values : RealVector.vector, derivs : RealVector.vector}
```

`e01bg (s, xs)` evaluates values and first derivatives of 1D spline `s` across `xs`.

**Equivalents** NAG [`e01bg`](#val-e01bg) ([`nag_1d_monotonic_deriv`](#val-nag_1d_monotonic_deriv)); [`Spline.eval`](../../../math/float/sig/SPLINE.md#val-eval), [`Spline.deriv`](../../../math/float/sig/SPLINE.md#val-deriv).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-e01bg.values"></a>`values` | `RealVector.vector` |  |
| <a name="fld-e01bg.derivs"></a>`derivs` | `RealVector.vector` |  |

### <a name="val-nag_1d_monotonic_deriv"></a>`nag_1d_monotonic_deriv`

```sml
val nag_1d_monotonic_deriv : Spline.t * RealVector.vector -> {values : RealVector.vector, derivs : RealVector.vector}
```

`nag_1d_monotonic_deriv (s, xs)` evaluates values and derivatives of `s` ([`e01bg`](#val-e01bg)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_1d_monotonic_deriv.values"></a>`values` | `RealVector.vector` |  |
| <a name="fld-nag_1d_monotonic_deriv.derivs"></a>`derivs` | `RealVector.vector` |  |

### <a name="val-e01bh"></a>`e01bh`

```sml
val e01bh : Spline.t * real * real -> real
```

`e01bh (s, a, b)` computes the exact definite integral of 1D spline `s` from `a` to `b`.

**Equivalents** NAG [`e01bh`](#val-e01bh) ([`nag_1d_monotonic_intg`](#val-nag_1d_monotonic_intg)); [`Spline.integrate`](../../../math/float/sig/SPLINE.md#val-integrate).

### <a name="val-nag_1d_monotonic_intg"></a>`nag_1d_monotonic_intg`

```sml
val nag_1d_monotonic_intg : Spline.t * real * real -> real
```

`nag_1d_monotonic_intg (s, a, b)` computes the definite integral of `s` ([`e01bh`](#val-e01bh)).

## 2D Gridded Interpolation

### <a name="val-e01da"></a>`e01da`

```sml
val e01da : {xs : RealVector.vector, ys : RealVector.vector, zs : Tensor.f64} -> InterpGrid.t
```

`e01da {xs, ys, zs}` constructs a 2D C2 bicubic spline interpolant on rectangular grid `xs x ys`.

**Equivalents** NAG [`e01da`](#val-e01da) ([`nag_2d_spline_interpolant`](#val-nag_2d_spline_interpolant)); [`InterpGrid.bicubic`](../../../math/interp/sig/INTERP_GRID.md#val-bicubic).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-e01da.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-e01da.ys"></a>`ys` | `RealVector.vector` |  |
| <a name="fld-e01da.zs"></a>`zs` | `Tensor.f64` |  |

### <a name="val-nag_2d_spline_interpolant"></a>`nag_2d_spline_interpolant`

```sml
val nag_2d_spline_interpolant : {xs : RealVector.vector, ys : RealVector.vector, zs : Tensor.f64} -> InterpGrid.t
```

`nag_2d_spline_interpolant args` constructs a 2D bicubic spline on a rectangular grid ([`e01da`](#val-e01da)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_2d_spline_interpolant.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-nag_2d_spline_interpolant.ys"></a>`ys` | `RealVector.vector` |  |
| <a name="fld-nag_2d_spline_interpolant.zs"></a>`zs` | `Tensor.f64` |  |

## 2D, 3D, and nD Scattered Interpolation

### <a name="val-e01sa"></a>`e01sa`

```sml
val e01sa : {xs : RealVector.vector, ys : RealVector.vector, fs : RealVector.vector} -> InterpScattered.t
```

`e01sa {xs, ys, fs}` constructs a 2D C1 triangulation-based Clough-Tocher interpolant on scattered data.

**Equivalents** NAG [`e01sa`](#val-e01sa) ([`nag_2d_scat_interpolant`](#val-nag_2d_scat_interpolant)); [`InterpScattered.cloughTocher2d`](../../../math/interp/sig/INTERP_SCATTERED.md#val-cloughtocher2d).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-e01sa.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-e01sa.ys"></a>`ys` | `RealVector.vector` |  |
| <a name="fld-e01sa.fs"></a>`fs` | `RealVector.vector` |  |

### <a name="val-nag_2d_scat_interpolant"></a>`nag_2d_scat_interpolant`

```sml
val nag_2d_scat_interpolant : {xs : RealVector.vector, ys : RealVector.vector, fs : RealVector.vector} -> InterpScattered.t
```

`nag_2d_scat_interpolant args` constructs a 2D C1 scattered interpolant ([`e01sa`](#val-e01sa)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_2d_scat_interpolant.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-nag_2d_scat_interpolant.ys"></a>`ys` | `RealVector.vector` |  |
| <a name="fld-nag_2d_scat_interpolant.fs"></a>`fs` | `RealVector.vector` |  |

### <a name="val-e01sb"></a>`e01sb`

```sml
val e01sb : InterpScattered.t * real * real -> real
```

`e01sb (s, x, y)` evaluates 2D scattered interpolant `s` at `(x, y)`.

**Equivalents** NAG [`e01sb`](#val-e01sb) ([`nag_2d_scat_eval`](#val-nag_2d_scat_eval)); [`InterpScattered.eval`](../../../math/interp/sig/INTERP_SCATTERED.md#val-eval).

### <a name="val-nag_2d_scat_eval"></a>`nag_2d_scat_eval`

```sml
val nag_2d_scat_eval : InterpScattered.t * real * real -> real
```

`nag_2d_scat_eval (s, x, y)` evaluates 2D scattered interpolant `s` at `(x, y)` ([`e01sb`](#val-e01sb)).

### <a name="val-e01sg"></a>`e01sg`

```sml
val e01sg : {
  xs : RealVector.vector,
  ys : RealVector.vector,
  fs : RealVector.vector,
  nq : int option,
  nw : int option
} -> InterpScattered.t
```

`e01sg {xs, ys, fs, nq, nw}` constructs a 2D Renka modified quadratic Shepard interpolant.

**Equivalents** NAG [`e01sg`](#val-e01sg) ([`nag_2d_shep_interp`](#val-nag_2d_shep_interp)); [`InterpScattered.shepard`](../../../math/interp/sig/INTERP_SCATTERED.md#val-shepard).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-e01sg.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-e01sg.ys"></a>`ys` | `RealVector.vector` |  |
| <a name="fld-e01sg.fs"></a>`fs` | `RealVector.vector` |  |
| <a name="fld-e01sg.nq"></a>`nq` | `int option` |  |
| <a name="fld-e01sg.nw"></a>`nw` | `int option` |  |

### <a name="val-nag_2d_shep_interp"></a>`nag_2d_shep_interp`

```sml
val nag_2d_shep_interp : {
  xs : RealVector.vector,
  ys : RealVector.vector,
  fs : RealVector.vector,
  nq : int option,
  nw : int option
} -> InterpScattered.t
```

`nag_2d_shep_interp args` constructs a 2D Renka modified Shepard interpolant ([`e01sg`](#val-e01sg)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_2d_shep_interp.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-nag_2d_shep_interp.ys"></a>`ys` | `RealVector.vector` |  |
| <a name="fld-nag_2d_shep_interp.fs"></a>`fs` | `RealVector.vector` |  |
| <a name="fld-nag_2d_shep_interp.nq"></a>`nq` | `int option` |  |
| <a name="fld-nag_2d_shep_interp.nw"></a>`nw` | `int option` |  |

### <a name="val-e01sh"></a>`e01sh`

```sml
val e01sh : InterpScattered.t * real * real -> {value : real, qx : real, qy : real}
```

`e01sh (s, x, y)` evaluates 2D Shepard interpolant `s` and its partial derivatives `(qx, qy)` at `(x, y)`.

**Equivalents** NAG [`e01sh`](#val-e01sh) ([`nag_2d_shep_eval`](#val-nag_2d_shep_eval)); [`InterpScattered.eval`](../../../math/interp/sig/INTERP_SCATTERED.md#val-eval), [`InterpScattered.grad`](../../../math/interp/sig/INTERP_SCATTERED.md#val-grad).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-e01sh.value"></a>`value` | `real` |  |
| <a name="fld-e01sh.qx"></a>`qx` | `real` |  |
| <a name="fld-e01sh.qy"></a>`qy` | `real` |  |

### <a name="val-nag_2d_shep_eval"></a>`nag_2d_shep_eval`

```sml
val nag_2d_shep_eval : InterpScattered.t * real * real -> {value : real, qx : real, qy : real}
```

`nag_2d_shep_eval (s, x, y)` evaluates 2D Shepard value and gradient ([`e01sh`](#val-e01sh)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_2d_shep_eval.value"></a>`value` | `real` |  |
| <a name="fld-nag_2d_shep_eval.qx"></a>`qx` | `real` |  |
| <a name="fld-nag_2d_shep_eval.qy"></a>`qy` | `real` |  |

### <a name="val-e01tg"></a>`e01tg`

```sml
val e01tg : {
  xs : RealVector.vector,
  ys : RealVector.vector,
  zs : RealVector.vector,
  fs : RealVector.vector,
  nq : int option,
  nw : int option
} -> InterpScattered.t
```

`e01tg {xs, ys, zs, fs, nq, nw}` constructs a 3D Renka modified quadratic Shepard interpolant.

**Equivalents** NAG [`e01tg`](#val-e01tg) ([`nag_3d_shep_interp`](#val-nag_3d_shep_interp)); [`InterpScattered.shepard`](../../../math/interp/sig/INTERP_SCATTERED.md#val-shepard).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-e01tg.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-e01tg.ys"></a>`ys` | `RealVector.vector` |  |
| <a name="fld-e01tg.zs"></a>`zs` | `RealVector.vector` |  |
| <a name="fld-e01tg.fs"></a>`fs` | `RealVector.vector` |  |
| <a name="fld-e01tg.nq"></a>`nq` | `int option` |  |
| <a name="fld-e01tg.nw"></a>`nw` | `int option` |  |

### <a name="val-nag_3d_shep_interp"></a>`nag_3d_shep_interp`

```sml
val nag_3d_shep_interp : {
  xs : RealVector.vector,
  ys : RealVector.vector,
  zs : RealVector.vector,
  fs : RealVector.vector,
  nq : int option,
  nw : int option
} -> InterpScattered.t
```

`nag_3d_shep_interp args` constructs a 3D Renka modified Shepard interpolant ([`e01tg`](#val-e01tg)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_3d_shep_interp.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-nag_3d_shep_interp.ys"></a>`ys` | `RealVector.vector` |  |
| <a name="fld-nag_3d_shep_interp.zs"></a>`zs` | `RealVector.vector` |  |
| <a name="fld-nag_3d_shep_interp.fs"></a>`fs` | `RealVector.vector` |  |
| <a name="fld-nag_3d_shep_interp.nq"></a>`nq` | `int option` |  |
| <a name="fld-nag_3d_shep_interp.nw"></a>`nw` | `int option` |  |

### <a name="val-e01th"></a>`e01th`

```sml
val e01th : InterpScattered.t * real * real * real -> {value : real, qx : real, qy : real, qz : real}
```

`e01th (s, x, y, z)` evaluates 3D Shepard interpolant `s` and its partial derivatives `(qx, qy, qz)` at `(x, y, z)`.

**Equivalents** NAG [`e01th`](#val-e01th) ([`nag_3d_shep_eval`](#val-nag_3d_shep_eval)); [`InterpScattered.eval`](../../../math/interp/sig/INTERP_SCATTERED.md#val-eval), [`InterpScattered.grad`](../../../math/interp/sig/INTERP_SCATTERED.md#val-grad).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-e01th.value"></a>`value` | `real` |  |
| <a name="fld-e01th.qx"></a>`qx` | `real` |  |
| <a name="fld-e01th.qy"></a>`qy` | `real` |  |
| <a name="fld-e01th.qz"></a>`qz` | `real` |  |

### <a name="val-nag_3d_shep_eval"></a>`nag_3d_shep_eval`

```sml
val nag_3d_shep_eval : InterpScattered.t * real * real * real -> {value : real, qx : real, qy : real, qz : real}
```

`nag_3d_shep_eval (s, x, y, z)` evaluates 3D Shepard value and gradient ([`e01th`](#val-e01th)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_3d_shep_eval.value"></a>`value` | `real` |  |
| <a name="fld-nag_3d_shep_eval.qx"></a>`qx` | `real` |  |
| <a name="fld-nag_3d_shep_eval.qy"></a>`qy` | `real` |  |
| <a name="fld-nag_3d_shep_eval.qz"></a>`qz` | `real` |  |

### <a name="val-e01zg"></a>`e01zg`

```sml
val e01zg : {
  points : Tensor.f64,
  values : RealVector.vector,
  nq : int option,
  nw : int option
} -> InterpScattered.t
```

`e01zg {points, values, nq, nw}` constructs an n-dimensional Renka modified quadratic Shepard interpolant.

**Equivalents** NAG [`e01zg`](#val-e01zg) ([`nag_nd_shep_interp`](#val-nag_nd_shep_interp)); [`InterpScattered.shepard`](../../../math/interp/sig/INTERP_SCATTERED.md#val-shepard).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-e01zg.points"></a>`points` | `Tensor.f64` |  |
| <a name="fld-e01zg.values"></a>`values` | `RealVector.vector` |  |
| <a name="fld-e01zg.nq"></a>`nq` | `int option` |  |
| <a name="fld-e01zg.nw"></a>`nw` | `int option` |  |

### <a name="val-nag_nd_shep_interp"></a>`nag_nd_shep_interp`

```sml
val nag_nd_shep_interp : {
  points : Tensor.f64,
  values : RealVector.vector,
  nq : int option,
  nw : int option
} -> InterpScattered.t
```

`nag_nd_shep_interp args` constructs an nD Renka modified Shepard interpolant ([`e01zg`](#val-e01zg)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_nd_shep_interp.points"></a>`points` | `Tensor.f64` |  |
| <a name="fld-nag_nd_shep_interp.values"></a>`values` | `RealVector.vector` |  |
| <a name="fld-nag_nd_shep_interp.nq"></a>`nq` | `int option` |  |
| <a name="fld-nag_nd_shep_interp.nw"></a>`nw` | `int option` |  |

### <a name="val-e01zh"></a>`e01zh`

```sml
val e01zh : InterpScattered.t * RealVector.vector -> {value : real, grad : RealVector.vector}
```

`e01zh (s, point)` evaluates nD Shepard interpolant `s` and its analytical gradient at `point`.

**Equivalents** NAG [`e01zh`](#val-e01zh) ([`nag_nd_shep_eval`](#val-nag_nd_shep_eval)); [`InterpScattered.eval`](../../../math/interp/sig/INTERP_SCATTERED.md#val-eval), [`InterpScattered.grad`](../../../math/interp/sig/INTERP_SCATTERED.md#val-grad).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-e01zh.value"></a>`value` | `real` |  |
| <a name="fld-e01zh.grad"></a>`grad` | `RealVector.vector` |  |

### <a name="val-nag_nd_shep_eval"></a>`nag_nd_shep_eval`

```sml
val nag_nd_shep_eval : InterpScattered.t * RealVector.vector -> {value : real, grad : RealVector.vector}
```

`nag_nd_shep_eval (s, point)` evaluates nD Shepard value and gradient ([`e01zh`](#val-e01zh)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_nd_shep_eval.value"></a>`value` | `real` |  |
| <a name="fld-nag_nd_shep_eval.grad"></a>`grad` | `RealVector.vector` |  |

### <a name="val-e01zm"></a>`e01zm`

```sml
val e01zm : {
  points : Tensor.f64,
  values : RealVector.vector,
  kernel : InterpScattered.rbf_kernel,
  polyDegree : int option,
  smoothing : real
} -> InterpScattered.t
```

`e01zm {points, values, kernel, polyDegree, smoothing}` constructs an nD Radial Basis Function interpolant.

**Equivalents** NAG [`e01zm`](#val-e01zm) ([`nag_nd_rbf_interp`](#val-nag_nd_rbf_interp)); [`InterpScattered.rbf`](../../../math/interp/sig/INTERP_SCATTERED.md#val-rbf).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-e01zm.points"></a>`points` | `Tensor.f64` |  |
| <a name="fld-e01zm.values"></a>`values` | `RealVector.vector` |  |
| <a name="fld-e01zm.kernel"></a>`kernel` | `InterpScattered.rbf_kernel` |  |
| <a name="fld-e01zm.polydegree"></a>`polyDegree` | `int option` |  |
| <a name="fld-e01zm.smoothing"></a>`smoothing` | `real` |  |

### <a name="val-nag_nd_rbf_interp"></a>`nag_nd_rbf_interp`

```sml
val nag_nd_rbf_interp : {
  points : Tensor.f64,
  values : RealVector.vector,
  kernel : InterpScattered.rbf_kernel,
  polyDegree : int option,
  smoothing : real
} -> InterpScattered.t
```

`nag_nd_rbf_interp args` constructs an nD RBF interpolant ([`e01zm`](#val-e01zm)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_nd_rbf_interp.points"></a>`points` | `Tensor.f64` |  |
| <a name="fld-nag_nd_rbf_interp.values"></a>`values` | `RealVector.vector` |  |
| <a name="fld-nag_nd_rbf_interp.kernel"></a>`kernel` | `InterpScattered.rbf_kernel` |  |
| <a name="fld-nag_nd_rbf_interp.polydegree"></a>`polyDegree` | `int option` |  |
| <a name="fld-nag_nd_rbf_interp.smoothing"></a>`smoothing` | `real` |  |

---

<sub>Generated by runedoc from lib/compat/nag/interp/nag\_e01\_sig.sml; do not edit.</sub>
