# signature GRAD_FFT

[Differentiable Spectral and Wavelet Transforms](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **GRAD_FFT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 72 of 72 entries documented |
| Tests | not listed |
| Source | [lib/fft/autograd/grad\_fft\_sig.sml](../../../../lib/fft/autograd/grad_fft_sig.sml) |

## Synopsis

```sml
signature GRAD_FFT
structure GradFft :> GRAD_FFT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GradFft`](../str/GradFft.md) | Differentiable Fourier, trigonometric, STFT, Mel, FFT convolution, and wavelet primitives over native complex and real `lib/autograd` variables. | [lib/fft/autograd/grad\_fft.sml](../../../../lib/fft/autograd/grad_fft.sml) |

Differentiable Fourier, trigonometric, STFT, Mel, FFT convolution, and
wavelet primitives over native complex and real `lib/autograd` variables.

Supports both first-order and higher-order (`withCreateGraph true`, `hvp`,
`hessian`) conjugate-Wirtinger reverse-mode differentiation via
[`Autograd.customVjpHigherOrder`](../../autograd/sig/AUTOGRAD.md#val-customvjphigherorder).

**Equivalents** `torch.fft`, `jax.numpy.fft`, `ChainRules.jl`

## Contents

[Complex-to-Complex Differentiable FFTs (\`C128\` and \`C64\`)](#complex-to-complex-differentiable-ffts-c128-and-c64) &middot;
[Real-to-Complex &amp; Complex-to-Real Differentiable FFTs](#real-to-complex--complex-to-real-differentiable-ffts) &middot;
[Differentiable Hermitian-Symmetric Transforms](#differentiable-hermitian-symmetric-transforms) &middot;
[Differentiable Discrete Cosine &amp; Sine Transforms (\`F64\` and \`F32\`)](#differentiable-discrete-cosine--sine-transforms-f64-and-f32) &middot;
[Differentiable STFT, ISTFT &amp; Mel Spectrograms](#differentiable-stft-istft--mel-spectrograms) &middot;
[Differentiable FFT Convolution](#differentiable-fft-convolution) &middot;
[Differentiable Discrete Wavelet Transforms](#differentiable-discrete-wavelet-transforms)

## Interface

<pre>
signature GRAD_FFT =
sig
  type <a href="#type-log_mel_opts">log_mel_opts</a> = {
    <a href="#fld-log_mel_opts.mel">mel</a> : Stft.mel_spectrogram_opts,
    <a href="#fld-log_mel_opts.refval">refVal</a> : real,
    <a href="#fld-log_mel_opts.amin">amin</a> : real,
    <a href="#fld-log_mel_opts.topdb">topDb</a> : real option
  }
  val <a href="#val-defaultlogmelopts">defaultLogMelOpts</a> : log_mel_opts
  val <a href="#val-fft">fft</a> : Autograd.c128 -&gt; Autograd.c128
  val <a href="#val-ifft">ifft</a> : Autograd.c128 -&gt; Autograd.c128
  val <a href="#val-fftopts">fftOpts</a> : Fft.opts1d -&gt; Autograd.c128 -&gt; Autograd.c128
  val <a href="#val-ifftopts">ifftOpts</a> : Fft.opts1d -&gt; Autograd.c128 -&gt; Autograd.c128
  val <a href="#val-fft2">fft2</a> : Autograd.c128 -&gt; Autograd.c128
  val <a href="#val-ifft2">ifft2</a> : Autograd.c128 -&gt; Autograd.c128
  val <a href="#val-fftn">fftn</a> : Fft.optsNd -&gt; Autograd.c128 -&gt; Autograd.c128
  val <a href="#val-ifftn">ifftn</a> : Fft.optsNd -&gt; Autograd.c128 -&gt; Autograd.c128
  val <a href="#val-fftc64">fftC64</a> : Autograd.c64 -&gt; Autograd.c64
  val <a href="#val-ifftc64">ifftC64</a> : Autograd.c64 -&gt; Autograd.c64
  val <a href="#val-fftoptsc64">fftOptsC64</a> : Fft.opts1d -&gt; Autograd.c64 -&gt; Autograd.c64
  val <a href="#val-ifftoptsc64">ifftOptsC64</a> : Fft.opts1d -&gt; Autograd.c64 -&gt; Autograd.c64
  val <a href="#val-fftnc64">fftnC64</a> : Fft.optsNd -&gt; Autograd.c64 -&gt; Autograd.c64
  val <a href="#val-ifftnc64">ifftnC64</a> : Fft.optsNd -&gt; Autograd.c64 -&gt; Autograd.c64
  val <a href="#val-rfft">rfft</a> : Autograd.f64 -&gt; Autograd.c128
  val <a href="#val-irfft">irfft</a> : int option -&gt; Autograd.c128 -&gt; Autograd.f64
  val <a href="#val-rfftopts">rfftOpts</a> : Fft.opts1d -&gt; Autograd.f64 -&gt; Autograd.c128
  val <a href="#val-irfftopts">irfftOpts</a> : Fft.opts1d -&gt; Autograd.c128 -&gt; Autograd.f64
  val <a href="#val-rfft2">rfft2</a> : Autograd.f64 -&gt; Autograd.c128
  val <a href="#val-irfft2">irfft2</a> : (int * int) option -&gt; Autograd.c128 -&gt; Autograd.f64
  val <a href="#val-rfftn">rfftn</a> : Fft.optsNd -&gt; Autograd.f64 -&gt; Autograd.c128
  val <a href="#val-irfftn">irfftn</a> : Fft.optsNd -&gt; Autograd.c128 -&gt; Autograd.f64
  val <a href="#val-rfftf32">rfftF32</a> : Autograd.f32 -&gt; Autograd.c64
  val <a href="#val-irfftf32">irfftF32</a> : int option -&gt; Autograd.c64 -&gt; Autograd.f32
  val <a href="#val-rfftoptsf32">rfftOptsF32</a> : Fft.opts1d -&gt; Autograd.f32 -&gt; Autograd.c64
  val <a href="#val-irfftoptsf32">irfftOptsF32</a> : Fft.opts1d -&gt; Autograd.c64 -&gt; Autograd.f32
  val <a href="#val-rfftnf32">rfftnF32</a> : Fft.optsNd -&gt; Autograd.f32 -&gt; Autograd.c64
  val <a href="#val-irfftnf32">irfftnF32</a> : Fft.optsNd -&gt; Autograd.c64 -&gt; Autograd.f32
  val <a href="#val-hfft">hfft</a> : Fft.opts1d -&gt; Autograd.c128 -&gt; Autograd.f64
  val <a href="#val-ihfft">ihfft</a> : Fft.opts1d -&gt; Autograd.f64 -&gt; Autograd.c128
  val <a href="#val-hfftc64">hfftC64</a> : Fft.opts1d -&gt; Autograd.c64 -&gt; Autograd.f32
  val <a href="#val-ihfftf32">ihfftF32</a> : Fft.opts1d -&gt; Autograd.f32 -&gt; Autograd.c64
  val <a href="#val-dct">dct</a> : Autograd.f64 -&gt; Autograd.f64
  val <a href="#val-idct">idct</a> : Autograd.f64 -&gt; Autograd.f64
  val <a href="#val-dctopts">dctOpts</a> : Dct.opts1d -&gt; Autograd.f64 -&gt; Autograd.f64
  val <a href="#val-idctopts">idctOpts</a> : Dct.opts1d -&gt; Autograd.f64 -&gt; Autograd.f64
  val <a href="#val-dct2">dct2</a> : Autograd.f64 -&gt; Autograd.f64
  val <a href="#val-idct2">idct2</a> : Autograd.f64 -&gt; Autograd.f64
  val <a href="#val-dctn">dctn</a> : Dct.optsNd -&gt; Autograd.f64 -&gt; Autograd.f64
  val <a href="#val-idctn">idctn</a> : Dct.optsNd -&gt; Autograd.f64 -&gt; Autograd.f64
  val <a href="#val-dctf32">dctF32</a> : Autograd.f32 -&gt; Autograd.f32
  val <a href="#val-idctf32">idctF32</a> : Autograd.f32 -&gt; Autograd.f32
  val <a href="#val-dctoptsf32">dctOptsF32</a> : Dct.opts1d -&gt; Autograd.f32 -&gt; Autograd.f32
  val <a href="#val-idctoptsf32">idctOptsF32</a> : Dct.opts1d -&gt; Autograd.f32 -&gt; Autograd.f32
  val <a href="#val-dctnf32">dctnF32</a> : Dct.optsNd -&gt; Autograd.f32 -&gt; Autograd.f32
  val <a href="#val-idctnf32">idctnF32</a> : Dct.optsNd -&gt; Autograd.f32 -&gt; Autograd.f32
  val <a href="#val-dst">dst</a> : Autograd.f64 -&gt; Autograd.f64
  val <a href="#val-idst">idst</a> : Autograd.f64 -&gt; Autograd.f64
  val <a href="#val-dstopts">dstOpts</a> : Dct.opts1d -&gt; Autograd.f64 -&gt; Autograd.f64
  val <a href="#val-idstopts">idstOpts</a> : Dct.opts1d -&gt; Autograd.f64 -&gt; Autograd.f64
  val <a href="#val-dst2">dst2</a> : Autograd.f64 -&gt; Autograd.f64
  val <a href="#val-idst2">idst2</a> : Autograd.f64 -&gt; Autograd.f64
  val <a href="#val-dstn">dstn</a> : Dct.optsNd -&gt; Autograd.f64 -&gt; Autograd.f64
  val <a href="#val-idstn">idstn</a> : Dct.optsNd -&gt; Autograd.f64 -&gt; Autograd.f64
  val <a href="#val-dstf32">dstF32</a> : Autograd.f32 -&gt; Autograd.f32
  val <a href="#val-idstf32">idstF32</a> : Autograd.f32 -&gt; Autograd.f32
  val <a href="#val-dstoptsf32">dstOptsF32</a> : Dct.opts1d -&gt; Autograd.f32 -&gt; Autograd.f32
  val <a href="#val-idstoptsf32">idstOptsF32</a> : Dct.opts1d -&gt; Autograd.f32 -&gt; Autograd.f32
  val <a href="#val-dstnf32">dstnF32</a> : Dct.optsNd -&gt; Autograd.f32 -&gt; Autograd.f32
  val <a href="#val-idstnf32">idstnF32</a> : Dct.optsNd -&gt; Autograd.f32 -&gt; Autograd.f32
  val <a href="#val-stft">stft</a> : Stft.stft_opts -&gt; Autograd.f64 -&gt; Autograd.c128
  val <a href="#val-istft">istft</a> : Stft.istft_opts -&gt; Autograd.c128 -&gt; Autograd.f64
  val <a href="#val-melspectrogram">melSpectrogram</a> : Stft.mel_spectrogram_opts -&gt; Autograd.f64 -&gt; Autograd.f64
  val <a href="#val-logmelspectrogram">logMelSpectrogram</a> : log_mel_opts -&gt; Autograd.f64 -&gt; Autograd.f64
  val <a href="#val-fftconvolve">fftConvolve</a> : FftConv.conv_mode -&gt; Autograd.f64 * Autograd.f64 -&gt; Autograd.f64
  val <a href="#val-fftconvolve2d">fftConvolve2d</a> : FftConv.conv_mode -&gt; Autograd.f64 * Autograd.f64 -&gt; Autograd.f64
  val <a href="#val-dwt">dwt</a> : {<a href="#fld-dwt.wavelet">wavelet</a> : Wavelet.family, <a href="#fld-dwt.mode">mode</a> : Wavelet.border_mode, <a href="#fld-dwt.limits">limits</a> : FftError.limits}
            -&gt; Autograd.f64 -&gt; {cA : Autograd.f64, cD : Autograd.f64}
  val <a href="#val-idwt">idwt</a> : {<a href="#fld-idwt.wavelet">wavelet</a> : Wavelet.family, <a href="#fld-idwt.mode">mode</a> : Wavelet.border_mode, <a href="#fld-idwt.limits">limits</a> : FftError.limits}
             -&gt; {cA : Autograd.f64 option, cD : Autograd.f64 option} -&gt; Autograd.f64
  val <a href="#val-wavedec">wavedec</a> : {<a href="#fld-wavedec.wavelet">wavelet</a> : Wavelet.family, <a href="#fld-wavedec.mode">mode</a> : Wavelet.border_mode, <a href="#fld-wavedec.level">level</a> : int option, <a href="#fld-wavedec.limits">limits</a> : FftError.limits}
                -&gt; Autograd.f64 -&gt; Autograd.f64 list
  val <a href="#val-waverec">waverec</a> : {<a href="#fld-waverec.wavelet">wavelet</a> : Wavelet.family, <a href="#fld-waverec.mode">mode</a> : Wavelet.border_mode, <a href="#fld-waverec.limits">limits</a> : FftError.limits}
                -&gt; Autograd.f64 list -&gt; Autograd.f64
end
</pre>

### <a name="type-log_mel_opts"></a>`log_mel_opts`

```sml
type log_mel_opts = {
  mel : Stft.mel_spectrogram_opts,
  refVal : real,
  amin : real,
  topDb : real option
}
```

Configuration for [`logMelSpectrogram`](#val-logmelspectrogram) specifying Mel spectrogram options, reference power, floor, and dynamic-range clamp.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-log_mel_opts.mel"></a>`mel` | `Stft.mel_spectrogram_opts` |  |
| <a name="fld-log_mel_opts.refval"></a>`refVal` | `real` |  |
| <a name="fld-log_mel_opts.amin"></a>`amin` | `real` |  |
| <a name="fld-log_mel_opts.topdb"></a>`topDb` | `real option` |  |

### <a name="val-defaultlogmelopts"></a>`defaultLogMelOpts`

```sml
val defaultLogMelOpts : log_mel_opts
```

Default [`logMelSpectrogram`](#val-logmelspectrogram) options (`refVal = 1.0`, `amin = 1.0e~10`, `topDb = SOME 80.0`).

**Example** `#amin defaultLogMelOpts > 0.0`

## Complex-to-Complex Differentiable FFTs (\`C128\` and \`C64\`)

### <a name="val-fft"></a>`fft`

```sml
val fft : Autograd.c128 -> Autograd.c128
```

`fft x` computes the differentiable 1-D forward DFT along the last axis of `x` (`Backward` norm).

**Equivalents** `torch.fft.fft`, `jax.numpy.fft.fft`

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

**Example** `Tensor.shape (Autograd.primal (fft (Autograd.const (Tensor.zeros TensorDtype.c128 [4])))) = [4]`

### <a name="val-ifft"></a>`ifft`

```sml
val ifft : Autograd.c128 -> Autograd.c128
```

`ifft x` computes the differentiable 1-D inverse DFT along the last axis of `x` (`Backward` norm).

**Equivalents** `torch.fft.ifft`, `jax.numpy.fft.ifft`

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-fftopts"></a>`fftOpts`

```sml
val fftOpts : Fft.opts1d -> Autograd.c128 -> Autograd.c128
```

`fftOpts opts x` computes the differentiable 1-D forward DFT of `x` using `opts`.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../../fft/sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-ifftopts"></a>`ifftOpts`

```sml
val ifftOpts : Fft.opts1d -> Autograd.c128 -> Autograd.c128
```

`ifftOpts opts x` computes the differentiable 1-D inverse DFT of `x` using `opts`.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../../fft/sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-fft2"></a>`fft2`

```sml
val fft2 : Autograd.c128 -> Autograd.c128
```

`fft2 x` computes the differentiable 2-D forward DFT over the last two axes of `x`.

**Equivalents** `torch.fft.fft2`, `jax.numpy.fft.fft2`

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-ifft2"></a>`ifft2`

```sml
val ifft2 : Autograd.c128 -> Autograd.c128
```

`ifft2 x` computes the differentiable 2-D inverse DFT over the last two axes of `x`.

**Equivalents** `torch.fft.ifft2`, `jax.numpy.fft.ifft2`

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-fftn"></a>`fftn`

```sml
val fftn : Fft.optsNd -> Autograd.c128 -> Autograd.c128
```

`fftn opts x` computes the differentiable N-D forward DFT of `x` over `axes` and `s` in `opts`.

**Equivalents** `torch.fft.fftn`, `jax.numpy.fft.fftn`

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../../fft/sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../../fft/sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-ifftn"></a>`ifftn`

```sml
val ifftn : Fft.optsNd -> Autograd.c128 -> Autograd.c128
```

`ifftn opts x` computes the differentiable N-D inverse DFT of `x` over `axes` and `s` in `opts`.

**Equivalents** `torch.fft.ifftn`, `jax.numpy.fft.ifftn`

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../../fft/sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../../fft/sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-fftc64"></a>`fftC64`

```sml
val fftC64 : Autograd.c64 -> Autograd.c64
```

`fftC64 x` computes the differentiable 1-D forward DFT of `c64` variable `x` along its last axis.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-ifftc64"></a>`ifftC64`

```sml
val ifftC64 : Autograd.c64 -> Autograd.c64
```

`ifftC64 x` computes the differentiable 1-D inverse DFT of `c64` variable `x` along its last axis.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-fftoptsc64"></a>`fftOptsC64`

```sml
val fftOptsC64 : Fft.opts1d -> Autograd.c64 -> Autograd.c64
```

`fftOptsC64 opts x` computes the differentiable 1-D forward DFT of `c64` variable `x` using `opts`.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../../fft/sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-ifftoptsc64"></a>`ifftOptsC64`

```sml
val ifftOptsC64 : Fft.opts1d -> Autograd.c64 -> Autograd.c64
```

`ifftOptsC64 opts x` computes the differentiable 1-D inverse DFT of `c64` variable `x` using `opts`.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../../fft/sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-fftnc64"></a>`fftnC64`

```sml
val fftnC64 : Fft.optsNd -> Autograd.c64 -> Autograd.c64
```

`fftnC64 opts x` computes the differentiable N-D forward DFT of `c64` variable `x` using `opts`.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../../fft/sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../../fft/sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-ifftnc64"></a>`ifftnC64`

```sml
val ifftnC64 : Fft.optsNd -> Autograd.c64 -> Autograd.c64
```

`ifftnC64 opts x` computes the differentiable N-D inverse DFT of `c64` variable `x` using `opts`.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../../fft/sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../../fft/sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

## Real-to-Complex &amp; Complex-to-Real Differentiable FFTs

### <a name="val-rfft"></a>`rfft`

```sml
val rfft : Autograd.f64 -> Autograd.c128
```

`rfft x` computes the differentiable 1-D real-to-complex forward DFT along the last axis of `x`.

**Equivalents** `torch.fft.rfft`, `jax.numpy.fft.rfft`

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

**Example** `Tensor.shape (Autograd.primal (rfft (Autograd.const (Tensor.zeros TensorDtype.f64 [6])))) = [4]`

### <a name="val-irfft"></a>`irfft`

```sml
val irfft : int option -> Autograd.c128 -> Autograd.f64
```

`irfft nOpt z` computes the differentiable 1-D complex-to-real inverse DFT along the last axis of `z`.

**Equivalents** `torch.fft.irfft`, `jax.numpy.fft.irfft`

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-rfftopts"></a>`rfftOpts`

```sml
val rfftOpts : Fft.opts1d -> Autograd.f64 -> Autograd.c128
```

`rfftOpts opts x` computes the differentiable 1-D real-to-complex DFT of `x` using `opts`.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../../fft/sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-irfftopts"></a>`irfftOpts`

```sml
val irfftOpts : Fft.opts1d -> Autograd.c128 -> Autograd.f64
```

`irfftOpts opts z` computes the differentiable 1-D complex-to-real inverse DFT of `z` using `opts`.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../../fft/sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-rfft2"></a>`rfft2`

```sml
val rfft2 : Autograd.f64 -> Autograd.c128
```

`rfft2 x` computes the differentiable 2-D real-to-complex DFT over the last two axes of `x`.

**Equivalents** `torch.fft.rfft2`, `jax.numpy.fft.rfft2`

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-irfft2"></a>`irfft2`

```sml
val irfft2 : (int * int) option -> Autograd.c128 -> Autograd.f64
```

`irfft2 sOpt z` computes the differentiable 2-D complex-to-real inverse DFT over the last two axes of `z`.

**Equivalents** `torch.fft.irfft2`, `jax.numpy.fft.irfft2`

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-rfftn"></a>`rfftn`

```sml
val rfftn : Fft.optsNd -> Autograd.f64 -> Autograd.c128
```

`rfftn opts x` computes the differentiable N-D real-to-complex DFT of `x` using `opts`.

**Equivalents** `torch.fft.rfftn`, `jax.numpy.fft.rfftn`

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../../fft/sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../../fft/sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-irfftn"></a>`irfftn`

```sml
val irfftn : Fft.optsNd -> Autograd.c128 -> Autograd.f64
```

`irfftn opts z` computes the differentiable N-D complex-to-real inverse DFT of `z` using `opts`.

**Equivalents** `torch.fft.irfftn`, `jax.numpy.fft.irfftn`

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../../fft/sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../../fft/sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-rfftf32"></a>`rfftF32`

```sml
val rfftF32 : Autograd.f32 -> Autograd.c64
```

`rfftF32 x` computes the differentiable 1-D real-to-complex DFT of `f32` variable `x`.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-irfftf32"></a>`irfftF32`

```sml
val irfftF32 : int option -> Autograd.c64 -> Autograd.f32
```

`irfftF32 nOpt z` computes the differentiable 1-D complex-to-real inverse DFT of `c64` variable `z`.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-rfftoptsf32"></a>`rfftOptsF32`

```sml
val rfftOptsF32 : Fft.opts1d -> Autograd.f32 -> Autograd.c64
```

`rfftOptsF32 opts x` computes the differentiable 1-D real-to-complex DFT of `f32` variable `x` using `opts`.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../../fft/sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-irfftoptsf32"></a>`irfftOptsF32`

```sml
val irfftOptsF32 : Fft.opts1d -> Autograd.c64 -> Autograd.f32
```

`irfftOptsF32 opts z` computes the differentiable 1-D complex-to-real inverse DFT of `c64` variable `z` using `opts`.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../../fft/sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-rfftnf32"></a>`rfftnF32`

```sml
val rfftnF32 : Fft.optsNd -> Autograd.f32 -> Autograd.c64
```

`rfftnF32 opts x` computes the differentiable N-D real-to-complex DFT of `f32` variable `x` using `opts`.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../../fft/sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../../fft/sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-irfftnf32"></a>`irfftnF32`

```sml
val irfftnF32 : Fft.optsNd -> Autograd.c64 -> Autograd.f32
```

`irfftnF32 opts z` computes the differentiable N-D complex-to-real inverse DFT of `c64` variable `z` using `opts`.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../../fft/sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../../fft/sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

## Differentiable Hermitian-Symmetric Transforms

### <a name="val-hfft"></a>`hfft`

```sml
val hfft : Fft.opts1d -> Autograd.c128 -> Autograd.f64
```

`hfft opts z` computes the differentiable real DFT of Hermitian-symmetric `c128` spectrum `z`.

**Equivalents** `torch.fft.hfft`, `jax.numpy.fft.hfft`

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../../fft/sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-ihfft"></a>`ihfft`

```sml
val ihfft : Fft.opts1d -> Autograd.f64 -> Autograd.c128
```

`ihfft opts x` computes the differentiable inverse of [`hfft`](#val-hfft) returning a Hermitian-symmetric spectrum.

**Equivalents** `torch.fft.ihfft`, `jax.numpy.fft.ihfft`

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../../fft/sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-hfftc64"></a>`hfftC64`

```sml
val hfftC64 : Fft.opts1d -> Autograd.c64 -> Autograd.f32
```

`hfftC64 opts z` computes the differentiable single-precision real DFT of Hermitian-symmetric `c64` spectrum `z`.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../../fft/sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-ihfftf32"></a>`ihfftF32`

```sml
val ihfftF32 : Fft.opts1d -> Autograd.f32 -> Autograd.c64
```

`ihfftF32 opts x` computes the differentiable single-precision inverse of [`hfftC64`](#val-hfftc64).

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../../fft/sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

## Differentiable Discrete Cosine &amp; Sine Transforms (\`F64\` and \`F32\`)

### <a name="val-dct"></a>`dct`

```sml
val dct : Autograd.f64 -> Autograd.f64
```

`dct x` computes the differentiable 1-D Type-II forward DCT along the last axis of `x`.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

**Example** `Tensor.shape (Autograd.primal (dct (Autograd.const (Tensor.ones TensorDtype.f64 [4])))) = [4]`

### <a name="val-idct"></a>`idct`

```sml
val idct : Autograd.f64 -> Autograd.f64
```

`idct x` computes the differentiable 1-D Type-II inverse DCT along the last axis of `x`.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-dctopts"></a>`dctOpts`

```sml
val dctOpts : Dct.opts1d -> Autograd.f64 -> Autograd.f64
```

`dctOpts opts x` computes the differentiable 1-D forward DCT (Types I-IV) of `x` using `opts`.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../../fft/sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-idctopts"></a>`idctOpts`

```sml
val idctOpts : Dct.opts1d -> Autograd.f64 -> Autograd.f64
```

`idctOpts opts x` computes the differentiable 1-D inverse DCT (Types I-IV) of `x` using `opts`.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../../fft/sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-dct2"></a>`dct2`

```sml
val dct2 : Autograd.f64 -> Autograd.f64
```

`dct2 x` computes the differentiable 2-D Type-II forward DCT over the last two axes of `x`.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-idct2"></a>`idct2`

```sml
val idct2 : Autograd.f64 -> Autograd.f64
```

`idct2 x` computes the differentiable 2-D Type-II inverse DCT over the last two axes of `x`.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-dctn"></a>`dctn`

```sml
val dctn : Dct.optsNd -> Autograd.f64 -> Autograd.f64
```

`dctn opts x` computes the differentiable N-D forward DCT of `x` using `opts`.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../../fft/sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../../fft/sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-idctn"></a>`idctn`

```sml
val idctn : Dct.optsNd -> Autograd.f64 -> Autograd.f64
```

`idctn opts x` computes the differentiable N-D inverse DCT of `x` using `opts`.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../../fft/sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../../fft/sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-dctf32"></a>`dctF32`

```sml
val dctF32 : Autograd.f32 -> Autograd.f32
```

`dctF32 x` computes the differentiable 1-D Type-II forward DCT of `f32` variable `x`.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-idctf32"></a>`idctF32`

```sml
val idctF32 : Autograd.f32 -> Autograd.f32
```

`idctF32 x` computes the differentiable 1-D Type-II inverse DCT of `f32` variable `x`.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-dctoptsf32"></a>`dctOptsF32`

```sml
val dctOptsF32 : Dct.opts1d -> Autograd.f32 -> Autograd.f32
```

`dctOptsF32 opts x` computes the differentiable 1-D forward DCT of `f32` variable `x` using `opts`.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../../fft/sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-idctoptsf32"></a>`idctOptsF32`

```sml
val idctOptsF32 : Dct.opts1d -> Autograd.f32 -> Autograd.f32
```

`idctOptsF32 opts x` computes the differentiable 1-D inverse DCT of `f32` variable `x` using `opts`.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../../fft/sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-dctnf32"></a>`dctnF32`

```sml
val dctnF32 : Dct.optsNd -> Autograd.f32 -> Autograd.f32
```

`dctnF32 opts x` computes the differentiable N-D forward DCT of `f32` variable `x` using `opts`.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../../fft/sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../../fft/sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-idctnf32"></a>`idctnF32`

```sml
val idctnF32 : Dct.optsNd -> Autograd.f32 -> Autograd.f32
```

`idctnF32 opts x` computes the differentiable N-D inverse DCT of `f32` variable `x` using `opts`.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../../fft/sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../../fft/sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-dst"></a>`dst`

```sml
val dst : Autograd.f64 -> Autograd.f64
```

`dst x` computes the differentiable 1-D Type-II forward DST along the last axis of `x`.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

**Example** `Tensor.shape (Autograd.primal (dst (Autograd.const (Tensor.ones TensorDtype.f64 [4])))) = [4]`

### <a name="val-idst"></a>`idst`

```sml
val idst : Autograd.f64 -> Autograd.f64
```

`idst x` computes the differentiable 1-D Type-II inverse DST along the last axis of `x`.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-dstopts"></a>`dstOpts`

```sml
val dstOpts : Dct.opts1d -> Autograd.f64 -> Autograd.f64
```

`dstOpts opts x` computes the differentiable 1-D forward DST (Types I-IV) of `x` using `opts`.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../../fft/sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-idstopts"></a>`idstOpts`

```sml
val idstOpts : Dct.opts1d -> Autograd.f64 -> Autograd.f64
```

`idstOpts opts x` computes the differentiable 1-D inverse DST (Types I-IV) of `x` using `opts`.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../../fft/sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-dst2"></a>`dst2`

```sml
val dst2 : Autograd.f64 -> Autograd.f64
```

`dst2 x` computes the differentiable 2-D Type-II forward DST over the last two axes of `x`.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-idst2"></a>`idst2`

```sml
val idst2 : Autograd.f64 -> Autograd.f64
```

`idst2 x` computes the differentiable 2-D Type-II inverse DST over the last two axes of `x`.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-dstn"></a>`dstn`

```sml
val dstn : Dct.optsNd -> Autograd.f64 -> Autograd.f64
```

`dstn opts x` computes the differentiable N-D forward DST of `x` using `opts`.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../../fft/sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../../fft/sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-idstn"></a>`idstn`

```sml
val idstn : Dct.optsNd -> Autograd.f64 -> Autograd.f64
```

`idstn opts x` computes the differentiable N-D inverse DST of `x` using `opts`.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../../fft/sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../../fft/sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-dstf32"></a>`dstF32`

```sml
val dstF32 : Autograd.f32 -> Autograd.f32
```

`dstF32 x` computes the differentiable 1-D Type-II forward DST of `f32` variable `x`.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-idstf32"></a>`idstF32`

```sml
val idstF32 : Autograd.f32 -> Autograd.f32
```

`idstF32 x` computes the differentiable 1-D Type-II inverse DST of `f32` variable `x`.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-dstoptsf32"></a>`dstOptsF32`

```sml
val dstOptsF32 : Dct.opts1d -> Autograd.f32 -> Autograd.f32
```

`dstOptsF32 opts x` computes the differentiable 1-D forward DST of `f32` variable `x` using `opts`.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../../fft/sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-idstoptsf32"></a>`idstOptsF32`

```sml
val idstOptsF32 : Dct.opts1d -> Autograd.f32 -> Autograd.f32
```

`idstOptsF32 opts x` computes the differentiable 1-D inverse DST of `f32` variable `x` using `opts`.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../../fft/sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-dstnf32"></a>`dstnF32`

```sml
val dstnF32 : Dct.optsNd -> Autograd.f32 -> Autograd.f32
```

`dstnF32 opts x` computes the differentiable N-D forward DST of `f32` variable `x` using `opts`.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../../fft/sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../../fft/sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-idstnf32"></a>`idstnF32`

```sml
val idstnF32 : Dct.optsNd -> Autograd.f32 -> Autograd.f32
```

`idstnF32 opts x` computes the differentiable N-D inverse DST of `f32` variable `x` using `opts`.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidAxis`](../../fft/sig/FFT_ERROR.md#con-invalidaxis), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../../fft/sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

## Differentiable STFT, ISTFT &amp; Mel Spectrograms

### <a name="val-stft"></a>`stft`

```sml
val stft : Stft.stft_opts -> Autograd.f64 -> Autograd.c128
```

`stft opts x` computes the differentiable Short-Time Fourier Transform of `x` (`[..., L] -> [..., nBins, numFrames]`).

**Equivalents** `torch.stft`, `jax.scipy.signal.stft`

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../../fft/sig/FFT_ERROR.md#con-invalidargument), [`FftError.NonFiniteInput`](../../fft/sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-istft"></a>`istft`

```sml
val istft : Stft.istft_opts -> Autograd.c128 -> Autograd.f64
```

`istft opts z` computes the differentiable inverse Short-Time Fourier Transform of `z` (`[..., nBins, numFrames] -> [..., L]`).

**Equivalents** `torch.istft`, `jax.scipy.signal.istft`

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../../fft/sig/FFT_ERROR.md#con-invalidargument), [`FftError.ShapeMismatch`](../../fft/sig/FFT_ERROR.md#con-shapemismatch), [`FftError.NonFiniteInput`](../../fft/sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-melspectrogram"></a>`melSpectrogram`

```sml
val melSpectrogram : Stft.mel_spectrogram_opts -> Autograd.f64 -> Autograd.f64
```

`melSpectrogram opts x` computes the differentiable Mel spectrogram `[..., nMels, numFrames]` of `x`.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../../fft/sig/FFT_ERROR.md#con-invalidargument), [`FftError.NonFiniteInput`](../../fft/sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

### <a name="val-logmelspectrogram"></a>`logMelSpectrogram`

```sml
val logMelSpectrogram : log_mel_opts -> Autograd.f64 -> Autograd.f64
```

`logMelSpectrogram opts x` computes the differentiable log-decibel Mel spectrogram `[..., nMels, numFrames]` of `x`.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../../fft/sig/FFT_ERROR.md#con-invalidargument), [`FftError.NonFiniteInput`](../../fft/sig/FFT_ERROR.md#con-nonfiniteinput), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

## Differentiable FFT Convolution

### <a name="val-fftconvolve"></a>`fftConvolve`

```sml
val fftConvolve : FftConv.conv_mode -> Autograd.f64 * Autograd.f64 -> Autograd.f64
```

`fftConvolve mode (a, b)` computes the differentiable N-D FFT convolution of `a` and `b` under `mode`.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../../fft/sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

**Example** `Tensor.shape (Autograd.primal (fftConvolve FftConv.Full (Autograd.const (Tensor.ones TensorDtype.f64 [3]), Autograd.const (Tensor.ones TensorDtype.f64 [2])))) = [4]`

### <a name="val-fftconvolve2d"></a>`fftConvolve2d`

```sml
val fftConvolve2d : FftConv.conv_mode -> Autograd.f64 * Autograd.f64 -> Autograd.f64
```

`fftConvolve2d mode (a, b)` computes the differentiable 2-D FFT convolution of `a` and `b` under `mode`.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), [`FftError.ShapeMismatch`](../../fft/sig/FFT_ERROR.md#con-shapemismatch), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

## Differentiable Discrete Wavelet Transforms

### <a name="val-dwt"></a>`dwt`

```sml
val dwt : {wavelet : Wavelet.family, mode : Wavelet.border_mode, limits : FftError.limits}
          -> Autograd.f64 -> {cA : Autograd.f64, cD : Autograd.f64}
```

`dwt opts x` computes the differentiable single-level 1-D DWT along the last axis of `x`.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), [`FftError.UnsupportedWavelet`](../../fft/sig/FFT_ERROR.md#con-unsupportedwavelet), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dwt.wavelet"></a>`wavelet` | `Wavelet.family` |  |
| <a name="fld-dwt.mode"></a>`mode` | `Wavelet.border_mode` |  |
| <a name="fld-dwt.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-idwt"></a>`idwt`

```sml
val idwt : {wavelet : Wavelet.family, mode : Wavelet.border_mode, limits : FftError.limits}
           -> {cA : Autograd.f64 option, cD : Autograd.f64 option} -> Autograd.f64
```

`idwt opts {cA, cD}` computes the differentiable single-level 1-D inverse DWT from `cA` and `cD`.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidArgument`](../../fft/sig/FFT_ERROR.md#con-invalidargument), [`FftError.ShapeMismatch`](../../fft/sig/FFT_ERROR.md#con-shapemismatch), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), [`FftError.UnsupportedWavelet`](../../fft/sig/FFT_ERROR.md#con-unsupportedwavelet), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-idwt.wavelet"></a>`wavelet` | `Wavelet.family` |  |
| <a name="fld-idwt.mode"></a>`mode` | `Wavelet.border_mode` |  |
| <a name="fld-idwt.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-wavedec"></a>`wavedec`

```sml
val wavedec : {wavelet : Wavelet.family, mode : Wavelet.border_mode, level : int option, limits : FftError.limits}
              -> Autograd.f64 -> Autograd.f64 list
```

`wavedec opts x` computes the differentiable multilevel 1-D DWT returning `[cA_n, cD_n, ..., cD_1]`.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidShape`](../../fft/sig/FFT_ERROR.md#con-invalidshape), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), [`FftError.InvalidArgument`](../../fft/sig/FFT_ERROR.md#con-invalidargument), [`FftError.UnsupportedWavelet`](../../fft/sig/FFT_ERROR.md#con-unsupportedwavelet), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-wavedec.wavelet"></a>`wavelet` | `Wavelet.family` |  |
| <a name="fld-wavedec.mode"></a>`mode` | `Wavelet.border_mode` |  |
| <a name="fld-wavedec.level"></a>`level` | `int option` |  |
| <a name="fld-wavedec.limits"></a>`limits` | `FftError.limits` |  |

### <a name="val-waverec"></a>`waverec`

```sml
val waverec : {wavelet : Wavelet.family, mode : Wavelet.border_mode, limits : FftError.limits}
              -> Autograd.f64 list -> Autograd.f64
```

`waverec opts coeffs` computes the differentiable multilevel 1-D inverse DWT from `[cA_n, cD_n, ..., cD_1]`.

**Raises** [`FftError.FftError`](../../fft/sig/FFT_ERROR.md#exn-ffterror) ([`FftError.InvalidArgument`](../../fft/sig/FFT_ERROR.md#con-invalidargument), [`FftError.ShapeMismatch`](../../fft/sig/FFT_ERROR.md#con-shapemismatch), [`FftError.InvalidLength`](../../fft/sig/FFT_ERROR.md#con-invalidlength), [`FftError.UnsupportedWavelet`](../../fft/sig/FFT_ERROR.md#con-unsupportedwavelet), or [`FftError.LimitExceeded`](../../fft/sig/FFT_ERROR.md#con-limitexceeded)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-waverec.wavelet"></a>`wavelet` | `Wavelet.family` |  |
| <a name="fld-waverec.mode"></a>`mode` | `Wavelet.border_mode` |  |
| <a name="fld-waverec.limits"></a>`limits` | `FftError.limits` |  |

---

<sub>Generated by runedoc from lib/fft/autograd/grad\_fft\_sig.sml; do not edit.</sub>
