# signature NUFFT

[Fast Fourier Transforms, Harmonic Analysis, Exact NTT, NUFFT, and Wavelets](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **NUFFT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 25 of 25 entries documented |
| Tests | not listed |
| Source | [lib/fft/nufft\_sig.sml](../../../../lib/fft/nufft_sig.sml) |

## Synopsis

```sml
signature NUFFT
structure Nufft :> NUFFT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Nufft`](../str/Nufft.md) | 1-D, 2-D, and 3-D Non-Uniform Fast Fourier Transforms (Types 1, 2, and 3) using the FINUFFT Exponential-of-Semicircle (`ES`) spreading kernel and Gauss-Legendre Fourier deconvolution over unboxed `C128` and `F64` tensors. | [lib/fft/nufft.sml](../../../../lib/fft/nufft.sml) |

1-D, 2-D, and 3-D Non-Uniform Fast Fourier Transforms (Types 1, 2, and 3)
using the FINUFFT Exponential-of-Semicircle (`ES`) spreading kernel and
Gauss-Legendre Fourier deconvolution over unboxed `C128` and `F64` tensors.

Type 1 (NU -\> U): `f[k] = sum_j c[j] * exp(+-i * k . x[j])` for
`k_r in [-floor(N_r / 2), ceil(N_r / 2) - 1]`.

Type 2 (U -\> NU): `c[j] = sum_k f[k] * exp(+-i * k . x[j])`.

Type 3 (NU -\> NU): `f[m] = sum_j c[j] * exp(+-i * s[m] . x[j])`.

**Equivalents** `FINUFFT` (`finufft1d1`..`3`, `finufft2d1`..`3`,
`finufft3d1`..`3`), `NFFT3`, `pynufft`, and `FINUFFT.jl`.

## Contents

[Reusable Plans (Type 1 &amp; Type 2, Single and Batched)](#reusable-plans-type-1--type-2-single-and-batched) &middot;
[Direct 1-D Transforms](#direct-1-d-transforms) &middot;
[Direct 2-D Transforms](#direct-2-d-transforms) &middot;
[Direct 3-D Transforms](#direct-3-d-transforms)

## Interface

<pre>
signature NUFFT =
sig
  datatype <a href="#type-sign">sign</a> =
      <a href="#con-negi">NegI</a>
    | <a href="#con-posi">PosI</a>
  type <a href="#type-config">config</a> = {
    <a href="#fld-config.tol">tol</a> : real,
    <a href="#fld-config.sign">sign</a> : sign,
    <a href="#fld-config.upsampfac">upsampFac</a> : real,
    <a href="#fld-config.limits">limits</a> : FftError.limits
  }
  val <a href="#val-defaultconfig">defaultConfig</a> : config
  val <a href="#val-configwithtol">configWithTol</a> : real -&gt; config
  type <a href="#type-plan1d">plan1d</a>
  type <a href="#type-plan2d">plan2d</a>
  type <a href="#type-plan3d">plan3d</a>
  val <a href="#val-makeplan1d">makePlan1d</a> : config -&gt; {<a href="#fld-makeplan1d.x">x</a> : Tensor.f64, <a href="#fld-makeplan1d.n">n</a> : int} -&gt; plan1d
  val <a href="#val-makeplan2d">makePlan2d</a> : config -&gt; {<a href="#fld-makeplan2d.x">x</a> : Tensor.f64, <a href="#fld-makeplan2d.y">y</a> : Tensor.f64, <a href="#fld-makeplan2d.nx">nx</a> : int, <a href="#fld-makeplan2d.ny">ny</a> : int} -&gt; plan2d
  val <a href="#val-makeplan3d">makePlan3d</a> : config -&gt; {<a href="#fld-makeplan3d.x">x</a> : Tensor.f64, <a href="#fld-makeplan3d.y">y</a> : Tensor.f64, <a href="#fld-makeplan3d.z">z</a> : Tensor.f64, <a href="#fld-makeplan3d.nx">nx</a> : int, <a href="#fld-makeplan3d.ny">ny</a> : int, <a href="#fld-makeplan3d.nz">nz</a> : int} -&gt; plan3d
  val <a href="#val-execplan1d1">execPlan1d1</a> : plan1d -&gt; Tensor.c128 -&gt; Tensor.c128
  val <a href="#val-execplan1d2">execPlan1d2</a> : plan1d -&gt; Tensor.c128 -&gt; Tensor.c128
  val <a href="#val-execplan2d1">execPlan2d1</a> : plan2d -&gt; Tensor.c128 -&gt; Tensor.c128
  val <a href="#val-execplan2d2">execPlan2d2</a> : plan2d -&gt; Tensor.c128 -&gt; Tensor.c128
  val <a href="#val-execplan3d1">execPlan3d1</a> : plan3d -&gt; Tensor.c128 -&gt; Tensor.c128
  val <a href="#val-execplan3d2">execPlan3d2</a> : plan3d -&gt; Tensor.c128 -&gt; Tensor.c128
  val <a href="#val-nufft1d1">nufft1d1</a> : config -&gt; {<a href="#fld-nufft1d1.x">x</a> : Tensor.f64, <a href="#fld-nufft1d1.c">c</a> : Tensor.c128, <a href="#fld-nufft1d1.n">n</a> : int} -&gt; Tensor.c128
  val <a href="#val-nufft1d2">nufft1d2</a> : config -&gt; {<a href="#fld-nufft1d2.x">x</a> : Tensor.f64, <a href="#fld-nufft1d2.f">f</a> : Tensor.c128} -&gt; Tensor.c128
  val <a href="#val-nufft1d3">nufft1d3</a> : config -&gt; {<a href="#fld-nufft1d3.x">x</a> : Tensor.f64, <a href="#fld-nufft1d3.c">c</a> : Tensor.c128, <a href="#fld-nufft1d3.s">s</a> : Tensor.f64} -&gt; Tensor.c128
  val <a href="#val-nufft2d1">nufft2d1</a> : config -&gt; {<a href="#fld-nufft2d1.x">x</a> : Tensor.f64, <a href="#fld-nufft2d1.y">y</a> : Tensor.f64, <a href="#fld-nufft2d1.c">c</a> : Tensor.c128, <a href="#fld-nufft2d1.nx">nx</a> : int, <a href="#fld-nufft2d1.ny">ny</a> : int} -&gt; Tensor.c128
  val <a href="#val-nufft2d2">nufft2d2</a> : config -&gt; {<a href="#fld-nufft2d2.x">x</a> : Tensor.f64, <a href="#fld-nufft2d2.y">y</a> : Tensor.f64, <a href="#fld-nufft2d2.f">f</a> : Tensor.c128} -&gt; Tensor.c128
  val <a href="#val-nufft2d3">nufft2d3</a> : config -&gt; {<a href="#fld-nufft2d3.x">x</a> : Tensor.f64, <a href="#fld-nufft2d3.y">y</a> : Tensor.f64, <a href="#fld-nufft2d3.c">c</a> : Tensor.c128, <a href="#fld-nufft2d3.s">s</a> : Tensor.f64, <a href="#fld-nufft2d3.t">t</a> : Tensor.f64} -&gt; Tensor.c128
  val <a href="#val-nufft3d1">nufft3d1</a> : config -&gt; {<a href="#fld-nufft3d1.x">x</a> : Tensor.f64, <a href="#fld-nufft3d1.y">y</a> : Tensor.f64, <a href="#fld-nufft3d1.z">z</a> : Tensor.f64, <a href="#fld-nufft3d1.c">c</a> : Tensor.c128, <a href="#fld-nufft3d1.nx">nx</a> : int, <a href="#fld-nufft3d1.ny">ny</a> : int, <a href="#fld-nufft3d1.nz">nz</a> : int} -&gt; Tensor.c128
  val <a href="#val-nufft3d2">nufft3d2</a> : config -&gt; {<a href="#fld-nufft3d2.x">x</a> : Tensor.f64, <a href="#fld-nufft3d2.y">y</a> : Tensor.f64, <a href="#fld-nufft3d2.z">z</a> : Tensor.f64, <a href="#fld-nufft3d2.f">f</a> : Tensor.c128} -&gt; Tensor.c128
  val <a href="#val-nufft3d3">nufft3d3</a> : config -&gt; {<a href="#fld-nufft3d3.x">x</a> : Tensor.f64, <a href="#fld-nufft3d3.y">y</a> : Tensor.f64, <a href="#fld-nufft3d3.z">z</a> : Tensor.f64, <a href="#fld-nufft3d3.c">c</a> : Tensor.c128, <a href="#fld-nufft3d3.s">s</a> : Tensor.f64, <a href="#fld-nufft3d3.t">t</a> : Tensor.f64, <a href="#fld-nufft3d3.u">u</a> : Tensor.f64} -&gt; Tensor.c128
end
</pre>

### <a name="type-sign"></a>`sign`

```sml
datatype sign =
    NegI
  | PosI
```

Complex exponential sign convention shared across Types 1, 2, and 3.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-negi"></a>`NegI` |  | Negative exponential `exp(-i * k . x)` (FINUFFT `isign = -1`). |
| <a name="con-posi"></a>`PosI` |  | Positive exponential `exp(+i * k . x)` (FINUFFT `isign = +1`). |

### <a name="type-config"></a>`config`

```sml
type config = {
  tol : real,
  sign : sign,
  upsampFac : real,
  limits : FftError.limits
}
```

Configuration record controlling target accuracy, exponential sign, grid upsampling, and resource caps.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-config.tol"></a>`tol` | `real` |  |
| <a name="fld-config.sign"></a>`sign` | `sign` |  |
| <a name="fld-config.upsampfac"></a>`upsampFac` | `real` |  |
| <a name="fld-config.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-defaultconfig"></a>`defaultConfig`

```sml
val defaultConfig : config
```

Default configuration (`tol = 1.0e~9`, `sign = PosI`, `upsampFac = 2.0`, `limits = FftError.defaultLimits`).

**Example** `#sign defaultConfig = PosI andalso Real.== (#upsampFac defaultConfig, 2.0)`

### <a name="val-configwithtol"></a>`configWithTol`

```sml
val configWithTol : real -> config
```

`configWithTol tol` constructs a configuration with target relative tolerance `tol`, [`PosI`](#con-posi) sign, and `upsampFac = 2.0`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument) or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)) if `tol` is non-finite or outside `[1e~15, 1e~1]`.

**Example** `Real.== (#tol (configWithTol 1.0e~6), 1.0e~6)`

### <a name="type-plan1d"></a>`plan1d`

```sml
type plan1d
```

Opaque reusable plan for 1-D Type 1 and Type 2 NUFFT transforms over fixed non-uniform points `x` and mode count `n`.

### <a name="type-plan2d"></a>`plan2d`

```sml
type plan2d
```

Opaque reusable plan for 2-D Type 1 and Type 2 NUFFT transforms over fixed non-uniform points `(x, y)` and grid `(nx, ny)`.

### <a name="type-plan3d"></a>`plan3d`

```sml
type plan3d
```

Opaque reusable plan for 3-D Type 1 and Type 2 NUFFT transforms over fixed non-uniform points `(x, y, z)` and grid `(nx, ny, nz)`.

## Reusable Plans (Type 1 &amp; Type 2, Single and Batched)

### <a name="val-makeplan1d"></a>`makePlan1d`

```sml
val makePlan1d : config -> {x : Tensor.f64, n : int} -> plan1d
```

`makePlan1d cfg {x, n}` precomputes oversampled FFT plans, deconvolution weights, and kernel weights for 1-D grid size `n`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makeplan1d.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-makeplan1d.n"></a>`n` | `int` |  |

### <a name="val-makeplan2d"></a>`makePlan2d`

```sml
val makePlan2d : config -> {x : Tensor.f64, y : Tensor.f64, nx : int, ny : int} -> plan2d
```

`makePlan2d cfg {x, y, nx, ny}` precomputes oversampled FFT plans, deconvolution weights, and kernel weights for 2-D grid `(nx, ny)`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makeplan2d.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-makeplan2d.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-makeplan2d.nx"></a>`nx` | `int` |  |
| <a name="fld-makeplan2d.ny"></a>`ny` | `int` |  |

### <a name="val-makeplan3d"></a>`makePlan3d`

```sml
val makePlan3d : config -> {x : Tensor.f64, y : Tensor.f64, z : Tensor.f64, nx : int, ny : int, nz : int} -> plan3d
```

`makePlan3d cfg {x, y, z, nx, ny, nz}` precomputes oversampled FFT plans, deconvolution weights, and kernel weights for 3-D grid `(nx, ny, nz)`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makeplan3d.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-makeplan3d.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-makeplan3d.z"></a>`z` | `Tensor.f64` |  |
| <a name="fld-makeplan3d.nx"></a>`nx` | `int` |  |
| <a name="fld-makeplan3d.ny"></a>`ny` | `int` |  |
| <a name="fld-makeplan3d.nz"></a>`nz` | `int` |  |

### <a name="val-execplan1d1"></a>`execPlan1d1`

```sml
val execPlan1d1 : plan1d -> Tensor.c128 -> Tensor.c128
```

`execPlan1d1 plan c` executes 1-D Type 1 NUFFT for strengths `c` of shape `[M]` or `[..., M]`, returning shape `[n]` or `[..., n]`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-execplan1d2"></a>`execPlan1d2`

```sml
val execPlan1d2 : plan1d -> Tensor.c128 -> Tensor.c128
```

`execPlan1d2 plan f` executes 1-D Type 2 NUFFT for uniform modes `f` of shape `[n]` or `[..., n]`, returning shape `[M]` or `[..., M]`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-execplan2d1"></a>`execPlan2d1`

```sml
val execPlan2d1 : plan2d -> Tensor.c128 -> Tensor.c128
```

`execPlan2d1 plan c` executes 2-D Type 1 NUFFT for strengths `c` of shape `[M]` or `[..., M]`, returning shape `[nx, ny]` or `[..., nx, ny]`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-execplan2d2"></a>`execPlan2d2`

```sml
val execPlan2d2 : plan2d -> Tensor.c128 -> Tensor.c128
```

`execPlan2d2 plan f` executes 2-D Type 2 NUFFT for uniform modes `f` of shape `[nx, ny]` or `[..., nx, ny]`, returning shape `[M]` or `[..., M]`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-execplan3d1"></a>`execPlan3d1`

```sml
val execPlan3d1 : plan3d -> Tensor.c128 -> Tensor.c128
```

`execPlan3d1 plan c` executes 3-D Type 1 NUFFT for strengths `c` of shape `[M]` or `[..., M]`, returning shape `[nx, ny, nz]` or `[..., nx, ny, nz]`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-execplan3d2"></a>`execPlan3d2`

```sml
val execPlan3d2 : plan3d -> Tensor.c128 -> Tensor.c128
```

`execPlan3d2 plan f` executes 3-D Type 2 NUFFT for uniform modes `f` of shape `[nx, ny, nz]` or `[..., nx, ny, nz]`, returning shape `[M]` or `[..., M]`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

## Direct 1-D Transforms

### <a name="val-nufft1d1"></a>`nufft1d1`

```sml
val nufft1d1 : config -> {x : Tensor.f64, c : Tensor.c128, n : int} -> Tensor.c128
```

`nufft1d1 cfg {x, c, n}` computes the 1-D Type 1 NUFFT of strengths `c` at points `x` onto `n` uniform modes.

**Equivalents** `finufft.nufft1d1`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nufft1d1.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-nufft1d1.c"></a>`c` | `Tensor.c128` |  |
| <a name="fld-nufft1d1.n"></a>`n` | `int` |  |

### <a name="val-nufft1d2"></a>`nufft1d2`

```sml
val nufft1d2 : config -> {x : Tensor.f64, f : Tensor.c128} -> Tensor.c128
```

`nufft1d2 cfg {x, f}` evaluates the 1-D Type 2 NUFFT of uniform modes `f` at non-uniform points `x`.

**Equivalents** `finufft.nufft1d2`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nufft1d2.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-nufft1d2.f"></a>`f` | `Tensor.c128` |  |

### <a name="val-nufft1d3"></a>`nufft1d3`

```sml
val nufft1d3 : config -> {x : Tensor.f64, c : Tensor.c128, s : Tensor.f64} -> Tensor.c128
```

`nufft1d3 cfg {x, c, s}` computes the 1-D Type 3 NUFFT from non-uniform sources `x` with strengths `c` to targets `s`.

**Equivalents** `finufft.nufft1d3`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nufft1d3.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-nufft1d3.c"></a>`c` | `Tensor.c128` |  |
| <a name="fld-nufft1d3.s"></a>`s` | `Tensor.f64` |  |

## Direct 2-D Transforms

### <a name="val-nufft2d1"></a>`nufft2d1`

```sml
val nufft2d1 : config -> {x : Tensor.f64, y : Tensor.f64, c : Tensor.c128, nx : int, ny : int} -> Tensor.c128
```

`nufft2d1 cfg {x, y, c, nx, ny}` computes the 2-D Type 1 NUFFT of strengths `c` at points `(x, y)` onto `(nx, ny)` uniform modes.

**Equivalents** `finufft.nufft2d1`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nufft2d1.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-nufft2d1.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-nufft2d1.c"></a>`c` | `Tensor.c128` |  |
| <a name="fld-nufft2d1.nx"></a>`nx` | `int` |  |
| <a name="fld-nufft2d1.ny"></a>`ny` | `int` |  |

### <a name="val-nufft2d2"></a>`nufft2d2`

```sml
val nufft2d2 : config -> {x : Tensor.f64, y : Tensor.f64, f : Tensor.c128} -> Tensor.c128
```

`nufft2d2 cfg {x, y, f}` evaluates the 2-D Type 2 NUFFT of uniform modes `f` at non-uniform points `(x, y)`.

**Equivalents** `finufft.nufft2d2`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nufft2d2.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-nufft2d2.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-nufft2d2.f"></a>`f` | `Tensor.c128` |  |

### <a name="val-nufft2d3"></a>`nufft2d3`

```sml
val nufft2d3 : config -> {x : Tensor.f64, y : Tensor.f64, c : Tensor.c128, s : Tensor.f64, t : Tensor.f64} -> Tensor.c128
```

`nufft2d3 cfg {x, y, c, s, t}` computes the 2-D Type 3 NUFFT from non-uniform `(x, y)` with strengths `c` to targets `(s, t)`.

**Equivalents** `finufft.nufft2d3`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nufft2d3.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-nufft2d3.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-nufft2d3.c"></a>`c` | `Tensor.c128` |  |
| <a name="fld-nufft2d3.s"></a>`s` | `Tensor.f64` |  |
| <a name="fld-nufft2d3.t"></a>`t` | `Tensor.f64` |  |

## Direct 3-D Transforms

### <a name="val-nufft3d1"></a>`nufft3d1`

```sml
val nufft3d1 : config -> {x : Tensor.f64, y : Tensor.f64, z : Tensor.f64, c : Tensor.c128, nx : int, ny : int, nz : int} -> Tensor.c128
```

`nufft3d1 cfg {x, y, z, c, nx, ny, nz}` computes the 3-D Type 1 NUFFT of strengths `c` at points `(x, y, z)` onto `(nx, ny, nz)` modes.

**Equivalents** `finufft.nufft3d1`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nufft3d1.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-nufft3d1.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-nufft3d1.z"></a>`z` | `Tensor.f64` |  |
| <a name="fld-nufft3d1.c"></a>`c` | `Tensor.c128` |  |
| <a name="fld-nufft3d1.nx"></a>`nx` | `int` |  |
| <a name="fld-nufft3d1.ny"></a>`ny` | `int` |  |
| <a name="fld-nufft3d1.nz"></a>`nz` | `int` |  |

### <a name="val-nufft3d2"></a>`nufft3d2`

```sml
val nufft3d2 : config -> {x : Tensor.f64, y : Tensor.f64, z : Tensor.f64, f : Tensor.c128} -> Tensor.c128
```

`nufft3d2 cfg {x, y, z, f}` evaluates the 3-D Type 2 NUFFT of uniform modes `f` at non-uniform points `(x, y, z)`.

**Equivalents** `finufft.nufft3d2`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nufft3d2.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-nufft3d2.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-nufft3d2.z"></a>`z` | `Tensor.f64` |  |
| <a name="fld-nufft3d2.f"></a>`f` | `Tensor.c128` |  |

### <a name="val-nufft3d3"></a>`nufft3d3`

```sml
val nufft3d3 : config -> {x : Tensor.f64, y : Tensor.f64, z : Tensor.f64, c : Tensor.c128, s : Tensor.f64, t : Tensor.f64, u : Tensor.f64} -> Tensor.c128
```

`nufft3d3 cfg {x, y, z, c, s, t, u}` computes the 3-D Type 3 NUFFT from non-uniform `(x, y, z)` with strengths `c` to targets `(s, t, u)`.

**Equivalents** `finufft.nufft3d3`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nufft3d3.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-nufft3d3.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-nufft3d3.z"></a>`z` | `Tensor.f64` |  |
| <a name="fld-nufft3d3.c"></a>`c` | `Tensor.c128` |  |
| <a name="fld-nufft3d3.s"></a>`s` | `Tensor.f64` |  |
| <a name="fld-nufft3d3.t"></a>`t` | `Tensor.f64` |  |
| <a name="fld-nufft3d3.u"></a>`u` | `Tensor.f64` |  |

---

<sub>Generated by runedoc from lib/fft/nufft\_sig.sml; do not edit.</sub>
