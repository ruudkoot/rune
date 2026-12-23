# signature FFT_CONV

[Fast Fourier Transforms, Harmonic Analysis, Exact NTT, NUFFT, and Wavelets](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **FFT_CONV**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 38 of 38 entries documented |
| Tests | not listed |
| Source | [lib/fft/fft\_conv\_sig.sml](../../../../lib/fft/fft_conv_sig.sml) |

## Synopsis

```sml
signature FFT_CONV
structure FftConv :> FFT_CONV
```

| Implementation |  | Source |
| --- | --- | --- |
| [`FftConv`](../str/FftConv.md) | 1-D, 2-D, and N-D FFT convolution, cross-correlation, autocorrelation, Overlap-Add, Overlap-Save, O(1)-memory streaming uniformly partitioned convolution, and frequency-domain Wiener and Tikhonov deconvolution. | [lib/fft/fft\_conv.sml](../../../../lib/fft/fft_conv.sml) |

1-D, 2-D, and N-D FFT convolution, cross-correlation, autocorrelation,
Overlap-Add ([`oaConvolve`](#val-oaconvolve)), Overlap-Save ([`osConvolve`](#val-osconvolve)), O(1)-memory
streaming uniformly partitioned convolution ([`PartitionedConv`](#str-partitionedconv)), and
frequency-domain Wiener and Tikhonov deconvolution.

**Equivalents** `scipy.signal.fftconvolve`, `scipy.signal.oaconvolve`,
`scipy.signal.correlate`, `zita-convolver`, `MATLAB.deconvwnr`.

## Contents

[1-D, 2-D, and N-D FFT Convolution (\`F64\`, \`C128\`, \`F32\`, \`C64\`)](#1-d-2-d-and-n-d-fft-convolution-f64-c128-f32-c64) &middot;
[Cross-Correlation &amp; Autocorrelation](#cross-correlation--autocorrelation) &middot;
[Overlap-Add &amp; Overlap-Save Block Convolution](#overlap-add--overlap-save-block-convolution) &middot;
[O(1)-Memory Streaming Uniformly Partitioned Convolution](#o1-memory-streaming-uniformly-partitioned-convolution) &middot;
[Frequency-Domain Wiener &amp; Tikhonov Deconvolution](#frequency-domain-wiener--tikhonov-deconvolution)

## Interface

<pre>
signature FFT_CONV =
sig
  datatype <a href="#type-conv_mode">conv_mode</a> =
      <a href="#con-full">Full</a>
    | <a href="#con-same">Same</a>
    | <a href="#con-valid">Valid</a>
    | <a href="#con-circular">Circular</a>
  val <a href="#val-convolve">convolve</a> : conv_mode -&gt; Tensor.f64 * Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-convolve2d">convolve2d</a> : conv_mode -&gt; Tensor.f64 * Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-convolvend">convolveNd</a> : {<a href="#fld-convolvend.mode">mode</a> : conv_mode, <a href="#fld-convolvend.axes">axes</a> : int list option, <a href="#fld-convolvend.limits">limits</a> : FftError.limits} -&gt; Tensor.f64 * Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-convolvec128">convolveC128</a> : conv_mode -&gt; Tensor.c128 * Tensor.c128 -&gt; Tensor.c128
  val <a href="#val-convolve2dc128">convolve2dC128</a> : conv_mode -&gt; Tensor.c128 * Tensor.c128 -&gt; Tensor.c128
  val <a href="#val-convolvendc128">convolveNdC128</a> : {<a href="#fld-convolvendc128.mode">mode</a> : conv_mode, <a href="#fld-convolvendc128.axes">axes</a> : int list option, <a href="#fld-convolvendc128.limits">limits</a> : FftError.limits} -&gt; Tensor.c128 * Tensor.c128 -&gt; Tensor.c128
  val <a href="#val-convolvef32">convolveF32</a> : conv_mode -&gt; Tensor.f32 * Tensor.f32 -&gt; Tensor.f32
  val <a href="#val-convolve2df32">convolve2dF32</a> : conv_mode -&gt; Tensor.f32 * Tensor.f32 -&gt; Tensor.f32
  val <a href="#val-convolvendf32">convolveNdF32</a> : {<a href="#fld-convolvendf32.mode">mode</a> : conv_mode, <a href="#fld-convolvendf32.axes">axes</a> : int list option, <a href="#fld-convolvendf32.limits">limits</a> : FftError.limits} -&gt; Tensor.f32 * Tensor.f32 -&gt; Tensor.f32
  val <a href="#val-convolvec64">convolveC64</a> : conv_mode -&gt; Tensor.c64 * Tensor.c64 -&gt; Tensor.c64
  val <a href="#val-convolve2dc64">convolve2dC64</a> : conv_mode -&gt; Tensor.c64 * Tensor.c64 -&gt; Tensor.c64
  val <a href="#val-convolvendc64">convolveNdC64</a> : {<a href="#fld-convolvendc64.mode">mode</a> : conv_mode, <a href="#fld-convolvendc64.axes">axes</a> : int list option, <a href="#fld-convolvendc64.limits">limits</a> : FftError.limits} -&gt; Tensor.c64 * Tensor.c64 -&gt; Tensor.c64
  val <a href="#val-correlate">correlate</a> : conv_mode -&gt; Tensor.f64 * Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-correlate2d">correlate2d</a> : conv_mode -&gt; Tensor.f64 * Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-correlatend">correlateNd</a> : {<a href="#fld-correlatend.mode">mode</a> : conv_mode, <a href="#fld-correlatend.axes">axes</a> : int list option, <a href="#fld-correlatend.limits">limits</a> : FftError.limits} -&gt; Tensor.f64 * Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-correlatec128">correlateC128</a> : conv_mode -&gt; Tensor.c128 * Tensor.c128 -&gt; Tensor.c128
  val <a href="#val-correlate2dc128">correlate2dC128</a> : conv_mode -&gt; Tensor.c128 * Tensor.c128 -&gt; Tensor.c128
  val <a href="#val-correlatendc128">correlateNdC128</a> : {<a href="#fld-correlatendc128.mode">mode</a> : conv_mode, <a href="#fld-correlatendc128.axes">axes</a> : int list option, <a href="#fld-correlatendc128.limits">limits</a> : FftError.limits} -&gt; Tensor.c128 * Tensor.c128 -&gt; Tensor.c128
  val <a href="#val-correlatef32">correlateF32</a> : conv_mode -&gt; Tensor.f32 * Tensor.f32 -&gt; Tensor.f32
  val <a href="#val-correlatec64">correlateC64</a> : conv_mode -&gt; Tensor.c64 * Tensor.c64 -&gt; Tensor.c64
  val <a href="#val-autocorr">autocorr</a> : {<a href="#fld-autocorr.maxlag">maxLag</a> : int option, <a href="#fld-autocorr.unbiased">unbiased</a> : bool, <a href="#fld-autocorr.normalize">normalize</a> : bool} -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-xcorr">xcorr</a> : {<a href="#fld-xcorr.maxlag">maxLag</a> : int option, <a href="#fld-xcorr.normalize">normalize</a> : bool} -&gt; Tensor.f64 * Tensor.f64 -&gt; {lags : Tensor.i64, values : Tensor.f64}
  val <a href="#val-oaconvolve">oaConvolve</a> : conv_mode -&gt; Tensor.f64 * Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-oaconvolveopts">oaConvolveOpts</a> : {<a href="#fld-oaconvolveopts.mode">mode</a> : conv_mode, <a href="#fld-oaconvolveopts.axes">axes</a> : int list option, <a href="#fld-oaconvolveopts.blocksize">blockSize</a> : int option, <a href="#fld-oaconvolveopts.limits">limits</a> : FftError.limits} -&gt; Tensor.f64 * Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-oaconvolvec128">oaConvolveC128</a> : conv_mode -&gt; Tensor.c128 * Tensor.c128 -&gt; Tensor.c128
  val <a href="#val-osconvolve">osConvolve</a> : conv_mode -&gt; Tensor.f64 * Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-osconvolveopts">osConvolveOpts</a> : {<a href="#fld-osconvolveopts.mode">mode</a> : conv_mode, <a href="#fld-osconvolveopts.axes">axes</a> : int list option, <a href="#fld-osconvolveopts.blocksize">blockSize</a> : int option, <a href="#fld-osconvolveopts.limits">limits</a> : FftError.limits} -&gt; Tensor.f64 * Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-osconvolvec128">osConvolveC128</a> : conv_mode -&gt; Tensor.c128 * Tensor.c128 -&gt; Tensor.c128
  structure <a href="#str-partitionedconv">PartitionedConv</a> :
  sig
    type <a href="#type-partitionedconv.state">state</a>
    val <a href="#val-partitionedconv.init">init</a> : {<a href="#fld-partitionedconv.init.ir">ir</a> : Tensor.f64, <a href="#fld-partitionedconv.init.blocksize">blockSize</a> : int, <a href="#fld-partitionedconv.init.limits">limits</a> : FftError.limits} -&gt; state
    val <a href="#val-partitionedconv.processblock">processBlock</a> : state -&gt; Tensor.f64 -&gt; Tensor.f64
    val <a href="#val-partitionedconv.flush">flush</a> : state -&gt; Tensor.f64
    val <a href="#val-partitionedconv.reset">reset</a> : state -&gt; unit
  end
  val <a href="#val-wienerdeconvolve">wienerDeconvolve</a> : {<a href="#fld-wienerdeconvolve.signal">signal</a> : Tensor.f64, <a href="#fld-wienerdeconvolve.psf">psf</a> : Tensor.f64, <a href="#fld-wienerdeconvolve.nsr">nsr</a> : real} -&gt; Tensor.f64
  val <a href="#val-wienerdeconvolve2d">wienerDeconvolve2d</a> : {<a href="#fld-wienerdeconvolve2d.image">image</a> : Tensor.f64, <a href="#fld-wienerdeconvolve2d.psf">psf</a> : Tensor.f64, <a href="#fld-wienerdeconvolve2d.nsr">nsr</a> : real} -&gt; Tensor.f64
  val <a href="#val-tikhonovdeconvolve">tikhonovDeconvolve</a> : {<a href="#fld-tikhonovdeconvolve.signal">signal</a> : Tensor.f64, <a href="#fld-tikhonovdeconvolve.psf">psf</a> : Tensor.f64, <a href="#fld-tikhonovdeconvolve.lambda">lambda</a> : real} -&gt; Tensor.f64
end
</pre>

### <a name="type-conv_mode"></a>`conv_mode`

```sml
datatype conv_mode =
    Full
  | Same
  | Valid
  | Circular
```

Output extent and boundary convention for FFT convolution and correlation.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-full"></a>`Full` |  | Full linear output of length `n1 + n2 - 1` along each transformed axis. |
| <a name="con-same"></a>`Same` |  | Centered slice of [`Full`](#con-full) matching the first input's dimensions along transformed axes. |
| <a name="con-valid"></a>`Valid` |  | Unpadded overlap region where one input is at least as large as the other on every axis. |
| <a name="con-circular"></a>`Circular` |  | Periodic circular convolution or correlation requiring equal lengths on transformed axes. |

## 1-D, 2-D, and N-D FFT Convolution (\`F64\`, \`C128\`, \`F32\`, \`C64\`)

### <a name="val-convolve"></a>`convolve`

```sml
val convolve : conv_mode -> Tensor.f64 * Tensor.f64 -> Tensor.f64
```

`convolve mode (a, b)` computes the N-D FFT convolution of `a` and `b` under `mode`.

**Equivalents** `scipy.signal.fftconvolve`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

**Example** `Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (convolve Full (Tensor.fromList TensorDtype.f64 ([3], [1.0, 2.0, 3.0]), Tensor.fromList TensorDtype.f64 ([2], [4.0, 5.0])), Tensor.fromList TensorDtype.f64 ([4], [4.0, 13.0, 22.0, 15.0]))`

### <a name="val-convolve2d"></a>`convolve2d`

```sml
val convolve2d : conv_mode -> Tensor.f64 * Tensor.f64 -> Tensor.f64
```

`convolve2d mode (a, b)` computes the 2-D FFT convolution of matrices `a` and `b` under `mode`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-convolvend"></a>`convolveNd`

```sml
val convolveNd : {mode : conv_mode, axes : int list option, limits : FftError.limits} -> Tensor.f64 * Tensor.f64 -> Tensor.f64
```

`convolveNd opts (a, b)` computes the N-D FFT convolution of `a` and `b` along `axes` under `mode` and `limits`.

Non-transformed batch axes are broadcast using NumPy broadcasting rules when `axes` is specified.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-convolvend.mode"></a>`mode` | `conv_mode` |  |
| <a name="fld-convolvend.axes"></a>`axes` | `int list option` |  |
| <a name="fld-convolvend.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-convolvec128"></a>`convolveC128`

```sml
val convolveC128 : conv_mode -> Tensor.c128 * Tensor.c128 -> Tensor.c128
```

`convolveC128 mode (a, b)` computes the N-D complex FFT convolution of `a` and `b` under `mode`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-convolve2dc128"></a>`convolve2dC128`

```sml
val convolve2dC128 : conv_mode -> Tensor.c128 * Tensor.c128 -> Tensor.c128
```

`convolve2dC128 mode (a, b)` computes the 2-D complex FFT convolution of `a` and `b` under `mode`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-convolvendc128"></a>`convolveNdC128`

```sml
val convolveNdC128 : {mode : conv_mode, axes : int list option, limits : FftError.limits} -> Tensor.c128 * Tensor.c128 -> Tensor.c128
```

`convolveNdC128 opts (a, b)` computes the N-D complex FFT convolution of `a` and `b` along `axes` under `mode` and `limits`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-convolvendc128.mode"></a>`mode` | `conv_mode` |  |
| <a name="fld-convolvendc128.axes"></a>`axes` | `int list option` |  |
| <a name="fld-convolvendc128.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-convolvef32"></a>`convolveF32`

```sml
val convolveF32 : conv_mode -> Tensor.f32 * Tensor.f32 -> Tensor.f32
```

`convolveF32 mode (a, b)` computes the N-D single-precision FFT convolution of `a` and `b` under `mode`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-convolve2df32"></a>`convolve2dF32`

```sml
val convolve2dF32 : conv_mode -> Tensor.f32 * Tensor.f32 -> Tensor.f32
```

`convolve2dF32 mode (a, b)` computes the 2-D single-precision FFT convolution of `a` and `b` under `mode`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-convolvendf32"></a>`convolveNdF32`

```sml
val convolveNdF32 : {mode : conv_mode, axes : int list option, limits : FftError.limits} -> Tensor.f32 * Tensor.f32 -> Tensor.f32
```

`convolveNdF32 opts (a, b)` computes the N-D single-precision FFT convolution of `a` and `b` along `axes`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-convolvendf32.mode"></a>`mode` | `conv_mode` |  |
| <a name="fld-convolvendf32.axes"></a>`axes` | `int list option` |  |
| <a name="fld-convolvendf32.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-convolvec64"></a>`convolveC64`

```sml
val convolveC64 : conv_mode -> Tensor.c64 * Tensor.c64 -> Tensor.c64
```

`convolveC64 mode (a, b)` computes the N-D single-precision complex FFT convolution of `a` and `b` under `mode`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-convolve2dc64"></a>`convolve2dC64`

```sml
val convolve2dC64 : conv_mode -> Tensor.c64 * Tensor.c64 -> Tensor.c64
```

`convolve2dC64 mode (a, b)` computes the 2-D single-precision complex FFT convolution of `a` and `b` under `mode`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-convolvendc64"></a>`convolveNdC64`

```sml
val convolveNdC64 : {mode : conv_mode, axes : int list option, limits : FftError.limits} -> Tensor.c64 * Tensor.c64 -> Tensor.c64
```

`convolveNdC64 opts (a, b)` computes the N-D single-precision complex FFT convolution of `a` and `b` along `axes`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-convolvendc64.mode"></a>`mode` | `conv_mode` |  |
| <a name="fld-convolvendc64.axes"></a>`axes` | `int list option` |  |
| <a name="fld-convolvendc64.limits"></a>`limits` | `FftError.limits` |  |

## Cross-Correlation &amp; Autocorrelation

### <a name="val-correlate"></a>`correlate`

```sml
val correlate : conv_mode -> Tensor.f64 * Tensor.f64 -> Tensor.f64
```

`correlate mode (a, b)` computes the N-D cross-correlation of `a` and `b` under `mode`.

**Equivalents** `scipy.signal.correlate`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

**Example** `Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (correlate Full (Tensor.fromList TensorDtype.f64 ([3], [1.0, 2.0, 3.0]), Tensor.fromList TensorDtype.f64 ([2], [4.0, 5.0])), Tensor.fromList TensorDtype.f64 ([4], [5.0, 14.0, 23.0, 12.0]))`

### <a name="val-correlate2d"></a>`correlate2d`

```sml
val correlate2d : conv_mode -> Tensor.f64 * Tensor.f64 -> Tensor.f64
```

`correlate2d mode (a, b)` computes the 2-D cross-correlation of matrices `a` and `b` under `mode`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-correlatend"></a>`correlateNd`

```sml
val correlateNd : {mode : conv_mode, axes : int list option, limits : FftError.limits} -> Tensor.f64 * Tensor.f64 -> Tensor.f64
```

`correlateNd opts (a, b)` computes the N-D cross-correlation of `a` and `b` along `axes` under `mode` and `limits`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-correlatend.mode"></a>`mode` | `conv_mode` |  |
| <a name="fld-correlatend.axes"></a>`axes` | `int list option` |  |
| <a name="fld-correlatend.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-correlatec128"></a>`correlateC128`

```sml
val correlateC128 : conv_mode -> Tensor.c128 * Tensor.c128 -> Tensor.c128
```

`correlateC128 mode (a, b)` computes the N-D complex cross-correlation of `a` and `b`, conjugating `b`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-correlate2dc128"></a>`correlate2dC128`

```sml
val correlate2dC128 : conv_mode -> Tensor.c128 * Tensor.c128 -> Tensor.c128
```

`correlate2dC128 mode (a, b)` computes the 2-D complex cross-correlation of `a` and `b`, conjugating `b`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-correlatendc128"></a>`correlateNdC128`

```sml
val correlateNdC128 : {mode : conv_mode, axes : int list option, limits : FftError.limits} -> Tensor.c128 * Tensor.c128 -> Tensor.c128
```

`correlateNdC128 opts (a, b)` computes the N-D complex cross-correlation of `a` and `b` along `axes`, conjugating `b`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-correlatendc128.mode"></a>`mode` | `conv_mode` |  |
| <a name="fld-correlatendc128.axes"></a>`axes` | `int list option` |  |
| <a name="fld-correlatendc128.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-correlatef32"></a>`correlateF32`

```sml
val correlateF32 : conv_mode -> Tensor.f32 * Tensor.f32 -> Tensor.f32
```

`correlateF32 mode (a, b)` computes the N-D single-precision cross-correlation of `a` and `b`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-correlatec64"></a>`correlateC64`

```sml
val correlateC64 : conv_mode -> Tensor.c64 * Tensor.c64 -> Tensor.c64
```

`correlateC64 mode (a, b)` computes the N-D single-precision complex cross-correlation of `a` and `b`, conjugating `b`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-autocorr"></a>`autocorr`

```sml
val autocorr : {maxLag : int option, unbiased : bool, normalize : bool} -> Tensor.f64 -> Tensor.f64
```

`autocorr opts x` computes the 1-D autocorrelation of `x` for non-negative lags `0 .. maxLag`.

When `unbiased` is `true`, divides lag `k` by `n - k` instead of `1` (or `n` when normalized); when `normalize` is `true`, scales so lag `0` equals `1.0` for non-zero signals.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

**Example** `Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (autocorr {maxLag = SOME 1, unbiased = false, normalize = true} (Tensor.fromList TensorDtype.f64 ([3], [1.0, 2.0, 1.0])), Tensor.fromList TensorDtype.f64 ([2], [1.0, 4.0 / 6.0]))`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-autocorr.maxlag"></a>`maxLag` | `int option` |  |
| <a name="fld-autocorr.unbiased"></a>`unbiased` | `bool` |  |
| <a name="fld-autocorr.normalize"></a>`normalize` | `bool` |  |

### <a name="val-xcorr"></a>`xcorr`

```sml
val xcorr : {maxLag : int option, normalize : bool} -> Tensor.f64 * Tensor.f64 -> {lags : Tensor.i64, values : Tensor.f64}
```

`xcorr opts (x, y)` computes the 1-D cross-correlation of `x` and `y` across symmetric lags `-maxLag .. +maxLag`.

Returns `{lags, values}` matching MATLAB [`xcorr`](#val-xcorr) lag convention; when `normalize` is `true`, divides by `||x||_2 * ||y||_2`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-xcorr.maxlag"></a>`maxLag` | `int option` |  |
| <a name="fld-xcorr.normalize"></a>`normalize` | `bool` |  |

## Overlap-Add &amp; Overlap-Save Block Convolution

### <a name="val-oaconvolve"></a>`oaConvolve`

```sml
val oaConvolve : conv_mode -> Tensor.f64 * Tensor.f64 -> Tensor.f64
```

`oaConvolve mode (a, b)` computes N-D convolution using the Overlap-Add blocked FFT method.

**Equivalents** `scipy.signal.oaconvolve`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-oaconvolveopts"></a>`oaConvolveOpts`

```sml
val oaConvolveOpts : {mode : conv_mode, axes : int list option, blockSize : int option, limits : FftError.limits} -> Tensor.f64 * Tensor.f64 -> Tensor.f64
```

`oaConvolveOpts opts (a, b)` computes N-D Overlap-Add convolution with explicit `axes`, `blockSize`, and `limits`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-oaconvolveopts.mode"></a>`mode` | `conv_mode` |  |
| <a name="fld-oaconvolveopts.axes"></a>`axes` | `int list option` |  |
| <a name="fld-oaconvolveopts.blocksize"></a>`blockSize` | `int option` |  |
| <a name="fld-oaconvolveopts.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-oaconvolvec128"></a>`oaConvolveC128`

```sml
val oaConvolveC128 : conv_mode -> Tensor.c128 * Tensor.c128 -> Tensor.c128
```

`oaConvolveC128 mode (a, b)` computes N-D complex convolution using the Overlap-Add blocked FFT method.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-osconvolve"></a>`osConvolve`

```sml
val osConvolve : conv_mode -> Tensor.f64 * Tensor.f64 -> Tensor.f64
```

`osConvolve mode (a, b)` computes N-D convolution using the Overlap-Save blocked FFT method.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-osconvolveopts"></a>`osConvolveOpts`

```sml
val osConvolveOpts : {mode : conv_mode, axes : int list option, blockSize : int option, limits : FftError.limits} -> Tensor.f64 * Tensor.f64 -> Tensor.f64
```

`osConvolveOpts opts (a, b)` computes N-D Overlap-Save convolution with explicit `axes`, `blockSize`, and `limits`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-osconvolveopts.mode"></a>`mode` | `conv_mode` |  |
| <a name="fld-osconvolveopts.axes"></a>`axes` | `int list option` |  |
| <a name="fld-osconvolveopts.blocksize"></a>`blockSize` | `int option` |  |
| <a name="fld-osconvolveopts.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-osconvolvec128"></a>`osConvolveC128`

```sml
val osConvolveC128 : conv_mode -> Tensor.c128 * Tensor.c128 -> Tensor.c128
```

`osConvolveC128 mode (a, b)` computes N-D complex convolution using the Overlap-Save blocked FFT method.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

## O(1)-Memory Streaming Uniformly Partitioned Convolution

### <a name="str-partitionedconv"></a>`PartitionedConv`

Stateful uniformly partitioned Frequency-Domain Delay Line (FDL) streaming convolver.

Splits an impulse response of length `L` into `ceil(L / B)` partitions of FFT size `2 * B` with fixed preallocated circular buffers for O(1) per-block heap growth.

**Equivalents** `zita-convolver`

#### <a name="type-partitionedconv.state"></a>`state`

```sml
type state
```

Opaque mutable state holding preallocated FDL ring buffers, plans, and scratch workspaces.

#### <a name="val-partitionedconv.init"></a>`init`

```sml
val init : {ir : Tensor.f64, blockSize : int, limits : FftError.limits} -> state
```

`init {ir, blockSize, limits}` preallocates a partitioned convolver for 1-D impulse response `ir` and block size `blockSize`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-partitionedconv.init.ir"></a>`ir` | `Tensor.f64` |  |
| <a name="fld-partitionedconv.init.blocksize"></a>`blockSize` | `int` |  |
| <a name="fld-partitionedconv.init.limits"></a>`limits` | `FftError.limits` |  |

#### <a name="val-partitionedconv.processblock"></a>`processBlock`

```sml
val processBlock : state -> Tensor.f64 -> Tensor.f64
```

`processBlock st block` filters 1-D input chunk `block` and returns an output tensor of equal length.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape)).

#### <a name="val-partitionedconv.flush"></a>`flush`

```sml
val flush : state -> Tensor.f64
```

`flush st` drains the remaining `L - 1` linear-convolution tail samples and resets `st`.

#### <a name="val-partitionedconv.reset"></a>`reset`

```sml
val reset : state -> unit
```

`reset st` zeros the FDL delay line and internal buffers so `st` can process a fresh stream.

## Frequency-Domain Wiener &amp; Tikhonov Deconvolution

### <a name="val-wienerdeconvolve"></a>`wienerDeconvolve`

```sml
val wienerDeconvolve : {signal : Tensor.f64, psf : Tensor.f64, nsr : real} -> Tensor.f64
```

`wienerDeconvolve {signal, psf, nsr}` performs 1-D FFT Wiener deconvolution with noise-to-signal ratio `nsr`.

Centers `psf` when strictly shorter than `signal` (matching [`Same`](#con-same) blur) and keeps index-0 alignment when lengths match ([`Circular`](#con-circular)).

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-wienerdeconvolve.signal"></a>`signal` | `Tensor.f64` |  |
| <a name="fld-wienerdeconvolve.psf"></a>`psf` | `Tensor.f64` |  |
| <a name="fld-wienerdeconvolve.nsr"></a>`nsr` | `real` |  |

### <a name="val-wienerdeconvolve2d"></a>`wienerDeconvolve2d`

```sml
val wienerDeconvolve2d : {image : Tensor.f64, psf : Tensor.f64, nsr : real} -> Tensor.f64
```

`wienerDeconvolve2d {image, psf, nsr}` performs 2-D FFT Wiener deconvolution of `image` with `psf` and noise-to-signal ratio `nsr`.

**Equivalents** `MATLAB.deconvwnr`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-wienerdeconvolve2d.image"></a>`image` | `Tensor.f64` |  |
| <a name="fld-wienerdeconvolve2d.psf"></a>`psf` | `Tensor.f64` |  |
| <a name="fld-wienerdeconvolve2d.nsr"></a>`nsr` | `real` |  |

### <a name="val-tikhonovdeconvolve"></a>`tikhonovDeconvolve`

```sml
val tikhonovDeconvolve : {signal : Tensor.f64, psf : Tensor.f64, lambda : real} -> Tensor.f64
```

`tikhonovDeconvolve {signal, psf, lambda}` performs N-D FFT Tikhonov regularized deconvolution with penalty `lambda`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument), [`FftError.NonFiniteInput`](../sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tikhonovdeconvolve.signal"></a>`signal` | `Tensor.f64` |  |
| <a name="fld-tikhonovdeconvolve.psf"></a>`psf` | `Tensor.f64` |  |
| <a name="fld-tikhonovdeconvolve.lambda"></a>`lambda` | `real` |  |

---

<sub>Generated by runedoc from lib/fft/fft\_conv\_sig.sml; do not edit.</sub>
