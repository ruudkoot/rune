# signature FFT

[Fast Fourier Transforms, Harmonic Analysis, Exact NTT, NUFFT, and Wavelets](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **FFT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 43 of 43 entries documented |
| Tests | not listed |
| Source | [lib/fft/fft\_sig.sml](../../../../lib/fft/fft_sig.sml) |

## Synopsis

```sml
signature FFT
structure Fft :> FFT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Fft`](../str/Fft.md) | High-level N-dimensional Fourier transforms ([`fft`](#val-fft), [`ifft`](#val-ifft), [`fft2`](#val-fft2), [`fftn`](#val-fftn), [`rfft`](#val-rfft), [`irfft`](#val-irfft), [`hfft`](#val-hfft), [`ihfft`](#val-ihfft)), frequency grids, and spectrum shifts over `F64`/`C128` and `F32`/`C64` tensors. | [lib/fft/fft.sml](../../../../lib/fft/fft.sml) |

High-level N-dimensional Fourier transforms ([`fft`](#val-fft), [`ifft`](#val-ifft), [`fft2`](#val-fft2), [`fftn`](#val-fftn),
[`rfft`](#val-rfft), [`irfft`](#val-irfft), [`hfft`](#val-hfft), [`ihfft`](#val-ihfft)), frequency grids, and spectrum shifts over
`F64`/`C128` and `F32`/`C64` tensors.

**Equivalents** `numpy.fft`, `scipy.fft`, PyTorch `torch.fft`, FFTW
`fftw_plan_dft` / `fftw_plan_dft_r2c`, and Julia `AbstractFFTs.jl`.

## Contents

[Complex-to-Complex (\`C128\` and \`C64\`)](#complex-to-complex-c128-and-c64) &middot;
[Real-to-Complex &amp; Complex-to-Real (\`F64 \<-\> C128\` and \`F32 \<-\> C64\`)](#real-to-complex--complex-to-real-f64---c128-and-f32---c64) &middot;
[Hermitian-Symmetric Transforms](#hermitian-symmetric-transforms) &middot;
[Frequency Grids, Shifts &amp; Fast Lengths](#frequency-grids-shifts--fast-lengths)

## Interface

<pre>
signature FFT =
sig
  datatype <a href="#type-norm">norm</a> = datatype FftPlan.norm
  type <a href="#type-opts1d">opts1d</a> = {
    <a href="#fld-opts1d.n">n</a> : int option,
    <a href="#fld-opts1d.axis">axis</a> : int,
    <a href="#fld-opts1d.norm">norm</a> : norm,
    <a href="#fld-opts1d.limits">limits</a> : FftError.limits
  }
  type <a href="#type-optsnd">optsNd</a> = {
    <a href="#fld-optsnd.s">s</a> : int list option,
    <a href="#fld-optsnd.axes">axes</a> : int list option,
    <a href="#fld-optsnd.norm">norm</a> : norm,
    <a href="#fld-optsnd.limits">limits</a> : FftError.limits
  }
  val <a href="#val-defaultopts1d">defaultOpts1d</a> : opts1d
  val <a href="#val-defaultoptsnd">defaultOptsNd</a> : optsNd
  val <a href="#val-fft">fft</a> : Tensor.c128 -&gt; Tensor.c128
  val <a href="#val-ifft">ifft</a> : Tensor.c128 -&gt; Tensor.c128
  val <a href="#val-fftopts">fftOpts</a> : opts1d -&gt; Tensor.c128 -&gt; Tensor.c128
  val <a href="#val-ifftopts">ifftOpts</a> : opts1d -&gt; Tensor.c128 -&gt; Tensor.c128
  val <a href="#val-fft2">fft2</a> : Tensor.c128 -&gt; Tensor.c128
  val <a href="#val-ifft2">ifft2</a> : Tensor.c128 -&gt; Tensor.c128
  val <a href="#val-fftn">fftn</a> : optsNd -&gt; Tensor.c128 -&gt; Tensor.c128
  val <a href="#val-ifftn">ifftn</a> : optsNd -&gt; Tensor.c128 -&gt; Tensor.c128
  val <a href="#val-fftc64">fftC64</a> : Tensor.c64 -&gt; Tensor.c64
  val <a href="#val-ifftc64">ifftC64</a> : Tensor.c64 -&gt; Tensor.c64
  val <a href="#val-fftoptsc64">fftOptsC64</a> : opts1d -&gt; Tensor.c64 -&gt; Tensor.c64
  val <a href="#val-ifftoptsc64">ifftOptsC64</a> : opts1d -&gt; Tensor.c64 -&gt; Tensor.c64
  val <a href="#val-fftnc64">fftnC64</a> : optsNd -&gt; Tensor.c64 -&gt; Tensor.c64
  val <a href="#val-ifftnc64">ifftnC64</a> : optsNd -&gt; Tensor.c64 -&gt; Tensor.c64
  val <a href="#val-rfft">rfft</a> : Tensor.f64 -&gt; Tensor.c128
  val <a href="#val-irfft">irfft</a> : int option -&gt; Tensor.c128 -&gt; Tensor.f64
  val <a href="#val-rfftopts">rfftOpts</a> : opts1d -&gt; Tensor.f64 -&gt; Tensor.c128
  val <a href="#val-irfftopts">irfftOpts</a> : opts1d -&gt; Tensor.c128 -&gt; Tensor.f64
  val <a href="#val-rfft2">rfft2</a> : Tensor.f64 -&gt; Tensor.c128
  val <a href="#val-irfft2">irfft2</a> : (int * int) option -&gt; Tensor.c128 -&gt; Tensor.f64
  val <a href="#val-rfftn">rfftn</a> : optsNd -&gt; Tensor.f64 -&gt; Tensor.c128
  val <a href="#val-irfftn">irfftn</a> : optsNd -&gt; Tensor.c128 -&gt; Tensor.f64
  val <a href="#val-rfftf32">rfftF32</a> : Tensor.f32 -&gt; Tensor.c64
  val <a href="#val-irfftf32">irfftF32</a> : int option -&gt; Tensor.c64 -&gt; Tensor.f32
  val <a href="#val-rfftoptsf32">rfftOptsF32</a> : opts1d -&gt; Tensor.f32 -&gt; Tensor.c64
  val <a href="#val-irfftoptsf32">irfftOptsF32</a> : opts1d -&gt; Tensor.c64 -&gt; Tensor.f32
  val <a href="#val-rfftnf32">rfftnF32</a> : optsNd -&gt; Tensor.f32 -&gt; Tensor.c64
  val <a href="#val-irfftnf32">irfftnF32</a> : optsNd -&gt; Tensor.c64 -&gt; Tensor.f32
  val <a href="#val-hfft">hfft</a> : opts1d -&gt; Tensor.c128 -&gt; Tensor.f64
  val <a href="#val-ihfft">ihfft</a> : opts1d -&gt; Tensor.f64 -&gt; Tensor.c128
  val <a href="#val-hfftc64">hfftC64</a> : opts1d -&gt; Tensor.c64 -&gt; Tensor.f32
  val <a href="#val-ihfftf32">ihfftF32</a> : opts1d -&gt; Tensor.f32 -&gt; Tensor.c64
  val <a href="#val-fftfreq">fftfreq</a> : {<a href="#fld-fftfreq.n">n</a> : int, <a href="#fld-fftfreq.d">d</a> : real} -&gt; Tensor.f64
  val <a href="#val-rfftfreq">rfftfreq</a> : {<a href="#fld-rfftfreq.n">n</a> : int, <a href="#fld-rfftfreq.d">d</a> : real} -&gt; Tensor.f64
  val <a href="#val-fftshift">fftshift</a> : int list option -&gt; 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-ifftshift">ifftshift</a> : int list option -&gt; 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-nextfastlen">nextFastLen</a> : int -&gt; int
  val <a href="#val-prevfastlen">prevFastLen</a> : int -&gt; int
end
</pre>

### <a name="type-norm"></a>`norm`

```sml
datatype norm = datatype FftPlan.norm
```

Normalization convention shared with [`FftPlan.norm`](../sig/FFT_PLAN.md#type-norm).

### <a name="type-opts1d"></a>`opts1d`

```sml
type opts1d = {
  n : int option,
  axis : int,
  norm : norm,
  limits : FftError.limits
}
```

Options for 1-D transforms specifying optional length `n`, `axis`, [`norm`](#type-norm), and `limits`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-opts1d.n"></a>`n` | `int option` |  |
| <a name="fld-opts1d.axis"></a>`axis` | `int` |  |
| <a name="fld-opts1d.norm"></a>`norm` | `norm` |  |
| <a name="fld-opts1d.limits"></a>`limits` | `FftError.limits` |  |

### <a name="type-optsnd"></a>`optsNd`

```sml
type optsNd = {
  s : int list option,
  axes : int list option,
  norm : norm,
  limits : FftError.limits
}
```

Options for N-D transforms specifying optional lengths `s`, `axes`, [`norm`](#type-norm), and `limits`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-optsnd.s"></a>`s` | `int list option` |  |
| <a name="fld-optsnd.axes"></a>`axes` | `int list option` |  |
| <a name="fld-optsnd.norm"></a>`norm` | `norm` |  |
| <a name="fld-optsnd.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-defaultopts1d"></a>`defaultOpts1d`

```sml
val defaultOpts1d : opts1d
```

Default 1-D transform options (`n = NONE`, `axis = ~1`, `norm = Backward`, `limits = FftError.defaultLimits`).

**Example** `#axis defaultOpts1d = ~1`

### <a name="val-defaultoptsnd"></a>`defaultOptsNd`

```sml
val defaultOptsNd : optsNd
```

Default N-D transform options (`s = NONE`, `axes = NONE`, `norm = Backward`, `limits = FftError.defaultLimits`).

**Example** `#norm defaultOptsNd = Backward`

## Complex-to-Complex (\`C128\` and \`C64\`)

### <a name="val-fft"></a>`fft`

```sml
val fft : Tensor.c128 -> Tensor.c128
```

`fft x` computes the 1-D forward DFT along the last axis of `x` with `Backward` normalization.

**Equivalents** `numpy.fft.fft`, `scipy.fft.fft`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-ifft"></a>`ifft`

```sml
val ifft : Tensor.c128 -> Tensor.c128
```

`ifft x` computes the 1-D inverse DFT along the last axis of `x` with `Backward` normalization.

**Equivalents** `numpy.fft.ifft`, `scipy.fft.ifft`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-fftopts"></a>`fftOpts`

```sml
val fftOpts : opts1d -> Tensor.c128 -> Tensor.c128
```

`fftOpts opts x` computes the 1-D forward DFT of `x` using options `opts`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-ifftopts"></a>`ifftOpts`

```sml
val ifftOpts : opts1d -> Tensor.c128 -> Tensor.c128
```

`ifftOpts opts x` computes the 1-D inverse DFT of `x` using options `opts`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-fft2"></a>`fft2`

```sml
val fft2 : Tensor.c128 -> Tensor.c128
```

`fft2 x` computes the 2-D forward DFT over the last two axes of `x`.

**Equivalents** `numpy.fft.fft2`, `scipy.fft.fft2`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-ifft2"></a>`ifft2`

```sml
val ifft2 : Tensor.c128 -> Tensor.c128
```

`ifft2 x` computes the 2-D inverse DFT over the last two axes of `x`.

**Equivalents** `numpy.fft.ifft2`, `scipy.fft.ifft2`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-fftn"></a>`fftn`

```sml
val fftn : optsNd -> Tensor.c128 -> Tensor.c128
```

`fftn opts x` computes the N-D forward DFT of `x` over `axes` and target sizes `s` in `opts`.

**Equivalents** `numpy.fft.fftn`, `scipy.fft.fftn`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-ifftn"></a>`ifftn`

```sml
val ifftn : optsNd -> Tensor.c128 -> Tensor.c128
```

`ifftn opts x` computes the N-D inverse DFT of `x` over `axes` and target sizes `s` in `opts`.

**Equivalents** `numpy.fft.ifftn`, `scipy.fft.ifftn`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-fftc64"></a>`fftC64`

```sml
val fftC64 : Tensor.c64 -> Tensor.c64
```

`fftC64 x` computes the 1-D forward DFT of single-precision complex tensor `x` along its last axis.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-ifftc64"></a>`ifftC64`

```sml
val ifftC64 : Tensor.c64 -> Tensor.c64
```

`ifftC64 x` computes the 1-D inverse DFT of single-precision complex tensor `x` along its last axis.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-fftoptsc64"></a>`fftOptsC64`

```sml
val fftOptsC64 : opts1d -> Tensor.c64 -> Tensor.c64
```

`fftOptsC64 opts x` computes the 1-D forward DFT of `x` using options `opts`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-ifftoptsc64"></a>`ifftOptsC64`

```sml
val ifftOptsC64 : opts1d -> Tensor.c64 -> Tensor.c64
```

`ifftOptsC64 opts x` computes the 1-D inverse DFT of `x` using options `opts`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-fftnc64"></a>`fftnC64`

```sml
val fftnC64 : optsNd -> Tensor.c64 -> Tensor.c64
```

`fftnC64 opts x` computes the N-D forward DFT of `x` using options `opts`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-ifftnc64"></a>`ifftnC64`

```sml
val ifftnC64 : optsNd -> Tensor.c64 -> Tensor.c64
```

`ifftnC64 opts x` computes the N-D inverse DFT of `x` using options `opts`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

## Real-to-Complex &amp; Complex-to-Real (\`F64 \<-\> C128\` and \`F32 \<-\> C64\`)

### <a name="val-rfft"></a>`rfft`

```sml
val rfft : Tensor.f64 -> Tensor.c128
```

`rfft x` computes the 1-D real-to-complex forward DFT along the last axis of `x`.

**Equivalents** `numpy.fft.rfft`, `scipy.fft.rfft`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-irfft"></a>`irfft`

```sml
val irfft : int option -> Tensor.c128 -> Tensor.f64
```

`irfft nOpt z` computes the 1-D complex-to-real inverse DFT along the last axis, defaulting to length `2 * (m - 1)`.

**Equivalents** `numpy.fft.irfft`, `scipy.fft.irfft`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-rfftopts"></a>`rfftOpts`

```sml
val rfftOpts : opts1d -> Tensor.f64 -> Tensor.c128
```

`rfftOpts opts x` computes the 1-D real-to-complex DFT of `x` using options `opts`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-irfftopts"></a>`irfftOpts`

```sml
val irfftOpts : opts1d -> Tensor.c128 -> Tensor.f64
```

`irfftOpts opts z` computes the 1-D complex-to-real inverse DFT of `z` using options `opts`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-rfft2"></a>`rfft2`

```sml
val rfft2 : Tensor.f64 -> Tensor.c128
```

`rfft2 x` computes the 2-D real-to-complex DFT over the last two axes of `x`.

**Equivalents** `numpy.fft.rfft2`, `scipy.fft.rfft2`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-irfft2"></a>`irfft2`

```sml
val irfft2 : (int * int) option -> Tensor.c128 -> Tensor.f64
```

`irfft2 sOpt z` computes the 2-D complex-to-real inverse DFT over the last two axes of `z`.

**Equivalents** `numpy.fft.irfft2`, `scipy.fft.irfft2`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-rfftn"></a>`rfftn`

```sml
val rfftn : optsNd -> Tensor.f64 -> Tensor.c128
```

`rfftn opts x` computes the N-D real-to-complex DFT of `x` over `axes` and target sizes `s` in `opts`.

**Equivalents** `numpy.fft.rfftn`, `scipy.fft.rfftn`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-irfftn"></a>`irfftn`

```sml
val irfftn : optsNd -> Tensor.c128 -> Tensor.f64
```

`irfftn opts z` computes the N-D complex-to-real inverse DFT of `z` over `axes` and target sizes `s` in `opts`.

**Equivalents** `numpy.fft.irfftn`, `scipy.fft.irfftn`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-rfftf32"></a>`rfftF32`

```sml
val rfftF32 : Tensor.f32 -> Tensor.c64
```

`rfftF32 x` computes the 1-D real-to-complex forward DFT of single-precision tensor `x`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-irfftf32"></a>`irfftF32`

```sml
val irfftF32 : int option -> Tensor.c64 -> Tensor.f32
```

`irfftF32 nOpt z` computes the 1-D complex-to-real inverse DFT of `z` returning [`Tensor.f32`](../../tensor/sig/TENSOR.md#type-f32).

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-rfftoptsf32"></a>`rfftOptsF32`

```sml
val rfftOptsF32 : opts1d -> Tensor.f32 -> Tensor.c64
```

`rfftOptsF32 opts x` computes the 1-D real-to-complex DFT of `x` using options `opts`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-irfftoptsf32"></a>`irfftOptsF32`

```sml
val irfftOptsF32 : opts1d -> Tensor.c64 -> Tensor.f32
```

`irfftOptsF32 opts z` computes the 1-D complex-to-real inverse DFT of `z` using options `opts`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-rfftnf32"></a>`rfftnF32`

```sml
val rfftnF32 : optsNd -> Tensor.f32 -> Tensor.c64
```

`rfftnF32 opts x` computes the N-D real-to-complex DFT of `x` using options `opts`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-irfftnf32"></a>`irfftnF32`

```sml
val irfftnF32 : optsNd -> Tensor.c64 -> Tensor.f32
```

`irfftnF32 opts z` computes the N-D complex-to-real inverse DFT of `z` using options `opts`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

## Hermitian-Symmetric Transforms

### <a name="val-hfft"></a>`hfft`

```sml
val hfft : opts1d -> Tensor.c128 -> Tensor.f64
```

`hfft opts z` computes the real DFT of a Hermitian-symmetric complex spectrum `z`.

**Equivalents** `numpy.fft.hfft`, `scipy.fft.hfft`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-ihfft"></a>`ihfft`

```sml
val ihfft : opts1d -> Tensor.f64 -> Tensor.c128
```

`ihfft opts x` computes the inverse transform of [`hfft`](#val-hfft) returning a Hermitian-symmetric spectrum.

**Equivalents** `numpy.fft.ihfft`, `scipy.fft.ihfft`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-hfftc64"></a>`hfftC64`

```sml
val hfftC64 : opts1d -> Tensor.c64 -> Tensor.f32
```

`hfftC64 opts z` computes the single-precision real DFT of Hermitian-symmetric spectrum `z`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-ihfftf32"></a>`ihfftF32`

```sml
val ihfftF32 : opts1d -> Tensor.f32 -> Tensor.c64
```

`ihfftF32 opts x` computes the single-precision inverse of [`hfftC64`](#val-hfftc64) returning [`Tensor.c64`](../../tensor/sig/TENSOR.md#type-c64).

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../sig/FFT_ERROR.md#con-limitexceeded)).

## Frequency Grids, Shifts &amp; Fast Lengths

### <a name="val-fftfreq"></a>`fftfreq`

```sml
val fftfreq : {n : int, d : real} -> Tensor.f64
```

`fftfreq {n, d}` returns the 1-D DFT sample frequencies of length `n` and sample spacing `d`.

**Equivalents** `numpy.fft.fftfreq`, `scipy.fft.fftfreq`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength) if `n <= 0`, [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument) if `d = 0.0` or non-finite).

**Example** `Tensor.shape (fftfreq {n = 4, d = 1.0}) = [4]`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fftfreq.n"></a>`n` | `int` |  |
| <a name="fld-fftfreq.d"></a>`d` | `real` |  |

### <a name="val-rfftfreq"></a>`rfftfreq`

```sml
val rfftfreq : {n : int, d : real} -> Tensor.f64
```

`rfftfreq {n, d}` returns the 1-D non-negative [`rfft`](#val-rfft) sample frequencies of length `n div 2 + 1`.

**Equivalents** `numpy.fft.rfftfreq`, `scipy.fft.rfftfreq`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength) if `n <= 0`, [`FftError.InvalidArgument`](../sig/FFT_ERROR.md#con-invalidargument) if `d = 0.0` or non-finite).

**Example** `Tensor.shape (rfftfreq {n = 4, d = 1.0}) = [3]`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rfftfreq.n"></a>`n` | `int` |  |
| <a name="fld-rfftfreq.d"></a>`d` | `real` |  |

### <a name="val-fftshift"></a>`fftshift`

```sml
val fftshift : int list option -> 'a Tensor.t -> 'a Tensor.t
```

`fftshift axesOpt x` shifts zero-frequency components to the center along `axesOpt` (or all axes if `NONE`).

**Equivalents** `numpy.fft.fftshift`, `scipy.fft.fftshift`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis)).

**Example** `Tensor.toList (fftshift NONE (Tensor.fromList TensorDtype.i64 ([4], [0, 1, 2, 3]))) = [2, 3, 0, 1]`

### <a name="val-ifftshift"></a>`ifftshift`

```sml
val ifftshift : int list option -> 'a Tensor.t -> 'a Tensor.t
```

`ifftshift axesOpt x` inverts [`fftshift`](#val-fftshift) along `axesOpt` (or all axes if `NONE`).

**Equivalents** `numpy.fft.ifftshift`, `scipy.fft.ifftshift`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidAxis`](../sig/FFT_ERROR.md#con-invalidaxis)).

**Example** `Tensor.toList (ifftshift NONE (Tensor.fromList TensorDtype.i64 ([5], [3, 4, 0, 1, 2]))) = [0, 1, 2, 3, 4]`

### <a name="val-nextfastlen"></a>`nextFastLen`

```sml
val nextFastLen : int -> int
```

`nextFastLen n` returns the smallest 5-smooth integer `>= n` for efficient FFT padding.

**Equivalents** `scipy.fft.next_fast_len`

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength)) if `n < 0`.

**Example** `nextFastLen 7 = 8`

### <a name="val-prevfastlen"></a>`prevFastLen`

```sml
val prevFastLen : int -> int
```

`prevFastLen n` returns the largest 5-smooth integer `<= n`.

**Raises** [`FftError.FftError`](../sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidLength`](../sig/FFT_ERROR.md#con-invalidlength)) if `n <= 0`.

**Example** `prevFastLen 7 = 6`

---

<sub>Generated by runedoc from lib/fft/fft\_sig.sml; do not edit.</sub>
