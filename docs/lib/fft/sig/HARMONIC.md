# signature HARMONIC

[Fast Fourier Transforms, Harmonic Analysis, Exact NTT, NUFFT, and Wavelets](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **HARMONIC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 35 of 35 entries documented |
| Tests | not listed |
| Source | [lib/fft/harmonic\_sig.sml](../../../../lib/fft/harmonic_sig.sml) |

## Synopsis

```sml
signature HARMONIC
structure Harmonic :> HARMONIC
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Harmonic`](../str/Harmonic.md) | Generalized harmonic transforms: Chirp-Z Transform ([`czt`](#val-czt), [`cztPlan`](#val-cztplan), [`zoomFft`](#val-zoomfft)), Discrete Hartley Transform ([`dht`](#val-dht), [`idht`](#val-idht), [`dht2`](#val-dht2), [`dhtn`](#val-dhtn)), Fast Walsh-Hadamard Transform ([`fwht`](#val-fwht), [`ifwht`](#val-ifwht), [`fwhtI64`](#val-fwhti64), [`fwhtIntInf`](#val-fwhtintinf)), and Hamilton's FFTLog Fast Hankel Transform ([`fhtLog`](#val-fhtlog), [`ifhtLog`](#val-ifhtlog), [`fhtOffset`](#val-fhtoffset)). | [lib/fft/harmonic.sml](../../../../lib/fft/harmonic.sml) |

Generalized harmonic transforms: Chirp-Z Transform ([`czt`](#val-czt), [`cztPlan`](#val-cztplan),
[`zoomFft`](#val-zoomfft)), Discrete Hartley Transform ([`dht`](#val-dht), [`idht`](#val-idht), [`dht2`](#val-dht2), [`dhtn`](#val-dhtn)),
Fast Walsh-Hadamard Transform ([`fwht`](#val-fwht), [`ifwht`](#val-ifwht), [`fwhtI64`](#val-fwhti64), [`fwhtIntInf`](#val-fwhtintinf)),
and Hamilton's FFTLog Fast Hankel Transform ([`fhtLog`](#val-fhtlog), [`ifhtLog`](#val-ifhtlog),
[`fhtOffset`](#val-fhtoffset)).

**Equivalents** `scipy.signal.CZT`, `scipy.signal.zoom_fft`,
`scipy.signal.czt_points`, FFTW `FFTW_DHT`, `sympy.fwht`, `sympy.ifwht`,
`scipy.fft.fht`, `scipy.fft.ifht`, and `scipy.fft.fhtoffset`.

## Contents

[Chirp-Z Transform &amp; Zoom FFT](#chirp-z-transform--zoom-fft) &middot;
[Discrete Hartley Transform](#discrete-hartley-transform) &middot;
[Fast Walsh-Hadamard Transform](#fast-walsh-hadamard-transform) &middot;
[Hamilton FFTLog Fast Hankel Transform](#hamilton-fftlog-fast-hankel-transform)

## Interface

<pre>
signature HARMONIC =
sig
  datatype <a href="#type-fwht_order">fwht_order</a> =
      <a href="#con-natural">Natural</a>
    | <a href="#con-sequency">Sequency</a>
    | <a href="#con-dyadic">Dyadic</a>
  type <a href="#type-czt_plan">czt_plan</a>
  type <a href="#type-czt_opts">czt_opts</a> = {
    <a href="#fld-czt_opts.m">m</a> : int option,
    <a href="#fld-czt_opts.w">w</a> : Complex.t option,
    <a href="#fld-czt_opts.a">a</a> : Complex.t,
    <a href="#fld-czt_opts.axis">axis</a> : int,
    <a href="#fld-czt_opts.limits">limits</a> : FftError.limits
  }
  type <a href="#type-zoom_opts">zoom_opts</a> = {
    <a href="#fld-zoom_opts.f1">f1</a> : real,
    <a href="#fld-zoom_opts.f2">f2</a> : real,
    <a href="#fld-zoom_opts.m">m</a> : int option,
    <a href="#fld-zoom_opts.fs">fs</a> : real,
    <a href="#fld-zoom_opts.endpoint">endpoint</a> : bool,
    <a href="#fld-zoom_opts.axis">axis</a> : int,
    <a href="#fld-zoom_opts.limits">limits</a> : FftError.limits
  }
  type <a href="#type-fht_opts">fht_opts</a> = {
    <a href="#fld-fht_opts.dln">dln</a> : real,
    <a href="#fld-fht_opts.mu">mu</a> : real,
    <a href="#fld-fht_opts.offset">offset</a> : real,
    <a href="#fld-fht_opts.bias">bias</a> : real,
    <a href="#fld-fht_opts.axis">axis</a> : int,
    <a href="#fld-fht_opts.limits">limits</a> : FftError.limits
  }
  val <a href="#val-defaultcztopts">defaultCztOpts</a> : czt_opts
  val <a href="#val-defaultzoomopts">defaultZoomOpts</a> : zoom_opts
  val <a href="#val-defaultfhtopts">defaultFhtOpts</a> : {<a href="#fld-defaultfhtopts.dln">dln</a> : real, <a href="#fld-defaultfhtopts.mu">mu</a> : real} -&gt; fht_opts
  val <a href="#val-cztplan">cztPlan</a> : {
    <a href="#fld-cztplan.n">n</a> : int,
    <a href="#fld-cztplan.m">m</a> : int option,
    <a href="#fld-cztplan.w">w</a> : Complex.t option,
    <a href="#fld-cztplan.a">a</a> : Complex.t,
    <a href="#fld-cztplan.limits">limits</a> : FftError.limits
  } -&gt; czt_plan
  val <a href="#val-cztplaninfo">cztPlanInfo</a> : czt_plan -&gt; {
    <a href="#fld-cztplaninfo.n">n</a> : int,
    <a href="#fld-cztplaninfo.m">m</a> : int,
    <a href="#fld-cztplaninfo.fftlen">fftLen</a> : int,
    <a href="#fld-cztplaninfo.a">a</a> : Complex.t,
    <a href="#fld-cztplaninfo.w">w</a> : Complex.t
  }
  val <a href="#val-execcztplan">execCztPlan</a> : czt_plan -&gt; {<a href="#fld-execcztplan.axis">axis</a> : int} -&gt; Tensor.c128 -&gt; Tensor.c128
  val <a href="#val-execcztplanf64">execCztPlanF64</a> : czt_plan -&gt; {<a href="#fld-execcztplanf64.axis">axis</a> : int} -&gt; Tensor.f64 -&gt; Tensor.c128
  val <a href="#val-czt">czt</a> : czt_opts -&gt; Tensor.c128 -&gt; Tensor.c128
  val <a href="#val-cztf64">cztF64</a> : czt_opts -&gt; Tensor.f64 -&gt; Tensor.c128
  val <a href="#val-cztpoints">cztPoints</a> : {<a href="#fld-cztpoints.m">m</a> : int, <a href="#fld-cztpoints.w">w</a> : Complex.t option, <a href="#fld-cztpoints.a">a</a> : Complex.t} -&gt; Tensor.c128
  val <a href="#val-zoomfft">zoomFft</a> : zoom_opts -&gt; Tensor.c128 -&gt; Tensor.c128
  val <a href="#val-zoomfftf64">zoomFftF64</a> : zoom_opts -&gt; Tensor.f64 -&gt; Tensor.c128
  val <a href="#val-zoomfftpoints">zoomFftPoints</a> : {<a href="#fld-zoomfftpoints.f1">f1</a> : real, <a href="#fld-zoomfftpoints.f2">f2</a> : real, <a href="#fld-zoomfftpoints.m">m</a> : int, <a href="#fld-zoomfftpoints.fs">fs</a> : real, <a href="#fld-zoomfftpoints.endpoint">endpoint</a> : bool} -&gt; Tensor.c128
  val <a href="#val-dht">dht</a> : Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-idht">idht</a> : Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-dhtopts">dhtOpts</a> : Fft.opts1d -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-idhtopts">idhtOpts</a> : Fft.opts1d -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-dht2">dht2</a> : Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-idht2">idht2</a> : Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-dhtn">dhtn</a> : Fft.optsNd -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-idhtn">idhtn</a> : Fft.optsNd -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-fwht">fwht</a> : fwht_order -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-ifwht">ifwht</a> : fwht_order -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-fwhtopts">fwhtOpts</a> : fwht_order -&gt; Fft.opts1d -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-ifwhtopts">ifwhtOpts</a> : fwht_order -&gt; Fft.opts1d -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-fwhti64">fwhtI64</a> : fwht_order -&gt; Int64.int vector -&gt; Int64.int vector
  val <a href="#val-fwhtintinf">fwhtIntInf</a> : fwht_order -&gt; IntInf.int vector -&gt; IntInf.int vector
  val <a href="#val-fhtlog">fhtLog</a> : fht_opts -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-ifhtlog">ifhtLog</a> : fht_opts -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-fhtoffset">fhtOffset</a> : {<a href="#fld-fhtoffset.dln">dln</a> : real, <a href="#fld-fhtoffset.mu">mu</a> : real, <a href="#fld-fhtoffset.initial">initial</a> : real, <a href="#fld-fhtoffset.bias">bias</a> : real} -&gt; real
end
</pre>

### <a name="type-fwht_order"></a>`fwht_order`

```sml
datatype fwht_order =
    Natural
  | Sequency
  | Dyadic
```

Walsh-Hadamard basis row ordering for power-of-two transforms.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-natural"></a>`Natural` |  | Sylvester/Hadamard natural order (`H_1 = [1]`, `H_{2k} = [[H_k, H_k], [H_k, -H_k]]`). |
| <a name="con-sequency"></a>`Sequency` |  | Walsh sequency order with rows sorted by increasing sign-change count `0 .. n - 1`. |
| <a name="con-dyadic"></a>`Dyadic` |  | Paley dyadic order obtained by bit-reversing natural-order indices. |

### <a name="type-czt_plan"></a>`czt_plan`

```sml
type czt_plan
```

Opaque reusable plan for 1-D Chirp-Z Transforms over fixed length `n`, output count `m`, and spiral `(a, w)`.

### <a name="type-czt_opts"></a>`czt_opts`

```sml
type czt_opts = {
  m : int option,
  w : Complex.t option,
  a : Complex.t,
  axis : int,
  limits : FftError.limits
}
```

Options for Chirp-Z Transform [`czt`](#val-czt) and [`cztF64`](#val-cztf64).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-czt_opts.m"></a>`m` | `int option` |  |
| <a name="fld-czt_opts.w"></a>`w` | `Complex.t option` |  |
| <a name="fld-czt_opts.a"></a>`a` | `Complex.t` |  |
| <a name="fld-czt_opts.axis"></a>`axis` | `int` |  |
| <a name="fld-czt_opts.limits"></a>`limits` | `FftError.limits` |  |

### <a name="type-zoom_opts"></a>`zoom_opts`

```sml
type zoom_opts = {
  f1 : real,
  f2 : real,
  m : int option,
  fs : real,
  endpoint : bool,
  axis : int,
  limits : FftError.limits
}
```

Options for [`zoomFft`](#val-zoomfft) and [`zoomFftF64`](#val-zoomfftf64) evaluating the DFT on `[f1, f2]` at sampling rate `fs`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-zoom_opts.f1"></a>`f1` | `real` |  |
| <a name="fld-zoom_opts.f2"></a>`f2` | `real` |  |
| <a name="fld-zoom_opts.m"></a>`m` | `int option` |  |
| <a name="fld-zoom_opts.fs"></a>`fs` | `real` |  |
| <a name="fld-zoom_opts.endpoint"></a>`endpoint` | `bool` |  |
| <a name="fld-zoom_opts.axis"></a>`axis` | `int` |  |
| <a name="fld-zoom_opts.limits"></a>`limits` | `FftError.limits` |  |

### <a name="type-fht_opts"></a>`fht_opts`

```sml
type fht_opts = {
  dln : real,
  mu : real,
  offset : real,
  bias : real,
  axis : int,
  limits : FftError.limits
}
```

Options for Hamilton's FFTLog Fast Hankel Transform [`fhtLog`](#val-fhtlog) and [`ifhtLog`](#val-ifhtlog).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fht_opts.dln"></a>`dln` | `real` |  |
| <a name="fld-fht_opts.mu"></a>`mu` | `real` |  |
| <a name="fld-fht_opts.offset"></a>`offset` | `real` |  |
| <a name="fld-fht_opts.bias"></a>`bias` | `real` |  |
| <a name="fld-fht_opts.axis"></a>`axis` | `int` |  |
| <a name="fld-fht_opts.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-defaultcztopts"></a>`defaultCztOpts`

```sml
val defaultCztOpts : czt_opts
```

Default Chirp-Z Transform options (`m = NONE`, `w = NONE`, `a = 1 + 0i`, `axis = ~1`, `limits = FftError.defaultLimits`).

**Example** `#axis defaultCztOpts = ~1`

### <a name="val-defaultzoomopts"></a>`defaultZoomOpts`

```sml
val defaultZoomOpts : zoom_opts
```

Default Zoom-FFT options (`f1 = 0.0`, `f2 = 2.0`, `m = NONE`, `fs = 2.0`, `endpoint = false`, `axis = ~1`, `limits = FftError.defaultLimits`).

**Example** `Real.== (#fs defaultZoomOpts, 2.0)`

### <a name="val-defaultfhtopts"></a>`defaultFhtOpts`

```sml
val defaultFhtOpts : {dln : real, mu : real} -> fht_opts
```

`defaultFhtOpts {dln, mu}` constructs FFTLog options with `offset = 0.0`, `bias = 0.0`, `axis = ~1`, and [`FftError.defaultLimits`](../sig/FFT_ERROR.md#val-defaultlimits).

**Example** `Real.== (#bias (defaultFhtOpts {dln = 0.1, mu = 0.0}), 0.0)`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-defaultfhtopts.dln"></a>`dln` | `real` |  |
| <a name="fld-defaultfhtopts.mu"></a>`mu` | `real` |  |

## Chirp-Z Transform &amp; Zoom FFT

### <a name="val-cztplan"></a>`cztPlan`

```sml
val cztPlan : {
  n : int,
  m : int option,
  w : Complex.t option,
  a : Complex.t,
  limits : FftError.limits
} -> czt_plan
```

`cztPlan cfg` precomputes a reusable Bluestein Chirp-Z Transform plan for length `n`, output count `m`, and spiral `(a, w)`.

**Equivalents** `scipy.signal.CZT`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cztplan.n"></a>`n` | `int` |  |
| <a name="fld-cztplan.m"></a>`m` | `int option` |  |
| <a name="fld-cztplan.w"></a>`w` | `Complex.t option` |  |
| <a name="fld-cztplan.a"></a>`a` | `Complex.t` |  |
| <a name="fld-cztplan.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-cztplaninfo"></a>`cztPlanInfo`

```sml
val cztPlanInfo : czt_plan -> {
  n : int,
  m : int,
  fftLen : int,
  a : Complex.t,
  w : Complex.t
}
```

`cztPlanInfo plan` returns the input length `n`, output length `m`, padded Bluestein `fftLen`, starting point `a`, and step `w`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cztplaninfo.n"></a>`n` | `int` |  |
| <a name="fld-cztplaninfo.m"></a>`m` | `int` |  |
| <a name="fld-cztplaninfo.fftlen"></a>`fftLen` | `int` |  |
| <a name="fld-cztplaninfo.a"></a>`a` | `Complex.t` |  |
| <a name="fld-cztplaninfo.w"></a>`w` | `Complex.t` |  |

### <a name="val-execcztplan"></a>`execCztPlan`

```sml
val execCztPlan : czt_plan -> {axis : int} -> Tensor.c128 -> Tensor.c128
```

`execCztPlan plan {axis} x` applies precomputed `plan` along `axis` of complex tensor `x`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), or [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-execcztplan.axis"></a>`axis` | `int` |  |

### <a name="val-execcztplanf64"></a>`execCztPlanF64`

```sml
val execCztPlanF64 : czt_plan -> {axis : int} -> Tensor.f64 -> Tensor.c128
```

`execCztPlanF64 plan {axis} x` applies precomputed `plan` along `axis` of real tensor `x`, returning [`Tensor.c128`](../../tensor/sig/TENSOR.md#type-c128).

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), or [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-execcztplanf64.axis"></a>`axis` | `int` |  |

### <a name="val-czt"></a>`czt`

```sml
val czt : czt_opts -> Tensor.c128 -> Tensor.c128
```

`czt opts x` computes the Chirp-Z Transform `X_k = sum_{n=0}^{N-1} x_n * a^(-n) * w^(n*k)` along `axis` of `x`.

**Equivalents** `scipy.signal.czt`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-cztf64"></a>`cztF64`

```sml
val cztF64 : czt_opts -> Tensor.f64 -> Tensor.c128
```

`cztF64 opts x` computes the Chirp-Z Transform along `axis` of real tensor `x`, returning [`Tensor.c128`](../../tensor/sig/TENSOR.md#type-c128).

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-cztpoints"></a>`cztPoints`

```sml
val cztPoints : {m : int, w : Complex.t option, a : Complex.t} -> Tensor.c128
```

`cztPoints {m, w, a}` returns the `m` Z-plane evaluation points `a * w^(-k)` (or unit-circle roots when `w = NONE`).

**Equivalents** `scipy.signal.czt_points`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength) or [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument)).

**Example** `Tensor.shape (cztPoints {m = 8, w = NONE, a = Complex.one}) = [8]`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cztpoints.m"></a>`m` | `int` |  |
| <a name="fld-cztpoints.w"></a>`w` | `Complex.t option` |  |
| <a name="fld-cztpoints.a"></a>`a` | `Complex.t` |  |

### <a name="val-zoomfft"></a>`zoomFft`

```sml
val zoomFft : zoom_opts -> Tensor.c128 -> Tensor.c128
```

`zoomFft opts x` computes the partial DFT of `x` on the frequency band `[f1, f2]` at sampling rate `fs`.

**Equivalents** `scipy.signal.zoom_fft`, `scipy.signal.ZoomFFT`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-zoomfftf64"></a>`zoomFftF64`

```sml
val zoomFftF64 : zoom_opts -> Tensor.f64 -> Tensor.c128
```

`zoomFftF64 opts x` computes the partial DFT of real tensor `x` on `[f1, f2]` at sampling rate `fs`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-zoomfftpoints"></a>`zoomFftPoints`

```sml
val zoomFftPoints : {f1 : real, f2 : real, m : int, fs : real, endpoint : bool} -> Tensor.c128
```

`zoomFftPoints {f1, f2, m, fs, endpoint}` returns the `m` unit-circle points `exp(2*pi*i * f_k / fs)` sampled by [`zoomFft`](#val-zoomfft).

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength) or [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument)).

**Example** `Tensor.shape (zoomFftPoints {f1 = 0.0, f2 = 2.0, m = 8, fs = 2.0, endpoint = false}) = [8]`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-zoomfftpoints.f1"></a>`f1` | `real` |  |
| <a name="fld-zoomfftpoints.f2"></a>`f2` | `real` |  |
| <a name="fld-zoomfftpoints.m"></a>`m` | `int` |  |
| <a name="fld-zoomfftpoints.fs"></a>`fs` | `real` |  |
| <a name="fld-zoomfftpoints.endpoint"></a>`endpoint` | `bool` |  |

## Discrete Hartley Transform

### <a name="val-dht"></a>`dht`

```sml
val dht : Tensor.f64 -> Tensor.f64
```

`dht x` computes the 1-D unnormalized Discrete Hartley Transform `Re(X_k) - Im(X_k)` along the last axis of `x`.

**Equivalents** FFTW `FFTW_DHT`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-idht"></a>`idht`

```sml
val idht : Tensor.f64 -> Tensor.f64
```

`idht x` computes the 1-D inverse Discrete Hartley Transform (`dht(x) / n`) along the last axis of `x`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-dhtopts"></a>`dhtOpts`

```sml
val dhtOpts : Fft.opts1d -> Tensor.f64 -> Tensor.f64
```

`dhtOpts opts x` computes the 1-D forward Discrete Hartley Transform of `x` with `opts`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-idhtopts"></a>`idhtOpts`

```sml
val idhtOpts : Fft.opts1d -> Tensor.f64 -> Tensor.f64
```

`idhtOpts opts x` computes the 1-D inverse Discrete Hartley Transform of `x` with `opts`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-dht2"></a>`dht2`

```sml
val dht2 : Tensor.f64 -> Tensor.f64
```

`dht2 x` computes the 2-D separable forward Discrete Hartley Transform over the last two axes of `x`.

**Equivalents** FFTW 2-D `FFTW_DHT`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-idht2"></a>`idht2`

```sml
val idht2 : Tensor.f64 -> Tensor.f64
```

`idht2 x` computes the 2-D separable inverse Discrete Hartley Transform over the last two axes of `x`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-dhtn"></a>`dhtn`

```sml
val dhtn : Fft.optsNd -> Tensor.f64 -> Tensor.f64
```

`dhtn opts x` computes the N-D separable forward Discrete Hartley Transform of `x` with `opts`.

**Equivalents** FFTW N-D `FFTW_DHT`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-idhtn"></a>`idhtn`

```sml
val idhtn : Fft.optsNd -> Tensor.f64 -> Tensor.f64
```

`idhtn opts x` computes the N-D separable inverse Discrete Hartley Transform of `x` with `opts`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

## Fast Walsh-Hadamard Transform

### <a name="val-fwht"></a>`fwht`

```sml
val fwht : fwht_order -> Tensor.f64 -> Tensor.f64
```

`fwht order x` computes the 1-D unnormalized Fast Walsh-Hadamard Transform along the last power-of-two axis of `x`.

**Equivalents** `sympy.fwht` (for [`Natural`](#con-natural) order)

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-ifwht"></a>`ifwht`

```sml
val ifwht : fwht_order -> Tensor.f64 -> Tensor.f64
```

`ifwht order x` computes the 1-D inverse Fast Walsh-Hadamard Transform (`H^T / n`) along the last power-of-two axis of `x`.

**Equivalents** `sympy.ifwht` (for [`Natural`](#con-natural) order)

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-fwhtopts"></a>`fwhtOpts`

```sml
val fwhtOpts : fwht_order -> Fft.opts1d -> Tensor.f64 -> Tensor.f64
```

`fwhtOpts order opts x` computes the 1-D forward Fast Walsh-Hadamard Transform of `x` using options `opts`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-ifwhtopts"></a>`ifwhtOpts`

```sml
val ifwhtOpts : fwht_order -> Fft.opts1d -> Tensor.f64 -> Tensor.f64
```

`ifwhtOpts order opts x` computes the 1-D inverse Fast Walsh-Hadamard Transform of `x` using options `opts`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-fwhti64"></a>`fwhtI64`

```sml
val fwhtI64 : fwht_order -> Int64.int vector -> Int64.int vector
```

`fwhtI64 order v` computes the exact unnormalized 64-bit integer Walsh-Hadamard Transform of power-of-two vector `v`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength) if `Vector.length v` is not a positive power of two, or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

**Example** `fwhtI64 Natural (Vector.fromList [1, 2, 3, 4]) = Vector.fromList [10, ~2, ~4, 0]`

### <a name="val-fwhtintinf"></a>`fwhtIntInf`

```sml
val fwhtIntInf : fwht_order -> IntInf.int vector -> IntInf.int vector
```

`fwhtIntInf order v` computes the exact arbitrary-precision integer Walsh-Hadamard Transform of power-of-two vector `v`.

**Equivalents** `sympy.fwht` (for [`Natural`](#con-natural) order)

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength) if `Vector.length v` is not a positive power of two, or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

**Example** `fwhtIntInf Natural (Vector.fromList [IntInf.fromInt 1, IntInf.fromInt 2]) = Vector.fromList [IntInf.fromInt 3, IntInf.fromInt ~1]`

## Hamilton FFTLog Fast Hankel Transform

### <a name="val-fhtlog"></a>`fhtLog`

```sml
val fhtLog : fht_opts -> Tensor.f64 -> Tensor.f64
```

`fhtLog opts a` computes Hamilton's FFTLog discrete Hankel transform of `a` along `axis`.

**Equivalents** `scipy.fft.fht`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-ifhtlog"></a>`ifhtLog`

```sml
val ifhtLog : fht_opts -> Tensor.f64 -> Tensor.f64
```

`ifhtLog opts A` computes the inverse FFTLog discrete Hankel transform of `A` along `axis`.

**Equivalents** `scipy.fft.ifht`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-fhtoffset"></a>`fhtOffset`

```sml
val fhtOffset : {dln : real, mu : real, initial : real, bias : real} -> real
```

`fhtOffset {dln, mu, initial, bias}` returns the low-ringing logarithmic offset closest to `initial`.

**Equivalents** `scipy.fft.fhtoffset`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument) if `dln <= 0.0` or any parameter is non-finite).

**Example** `Real.abs (fhtOffset {dln = 0.1, mu = 0.0, initial = 0.0, bias = 0.0}) < 0.05`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fhtoffset.dln"></a>`dln` | `real` |  |
| <a name="fld-fhtoffset.mu"></a>`mu` | `real` |  |
| <a name="fld-fhtoffset.initial"></a>`initial` | `real` |  |
| <a name="fld-fhtoffset.bias"></a>`bias` | `real` |  |

---

<sub>Generated by runedoc from lib/fft/harmonic\_sig.sml; do not edit.</sub>
