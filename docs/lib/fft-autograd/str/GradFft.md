# structure GradFft

[Differentiable Spectral and Wavelet Transforms](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **GradFft**

|  |  |
| --- | --- |
| Signature | [`GRAD_FFT`](../sig/GRAD_FFT.md) |
| Status | required |
| Members | 72 |
| Tests | not listed |
| Source | [lib/fft/autograd/grad\_fft.sml](../../../../lib/fft/autograd/grad_fft.sml) |

## Synopsis

```sml
structure GradFft :> GRAD_FFT
```

Differentiable Fourier, trigonometric, STFT, Mel, FFT convolution, and
wavelet primitives over native complex and real `lib/autograd` variables.

## Members

What each means is on [`GRAD_FFT`](../sig/GRAD_FFT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`log_mel_opts`](../sig/GRAD_FFT.md#type-log_mel_opts) | `{amin : real, mel : {fmax : real option, fmin : real, fs : real, nMels : int, norm : Stft.mel_norm, power : real, scale : Stft.mel_scale, stft : {center : bool, hopLength : int, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, nFft : int, onesided : bool, padMode : Stft.pad_mode, winLength : int option, window : SpectralWindow.window_kind, windowSym : SpectralWindow.symmetry}}, refVal : real, topDb : real option}` |
| val | [`dct`](../sig/GRAD_FFT.md#val-dct) | `real Autograd.var -> real Autograd.var` |
| val | [`dct2`](../sig/GRAD_FFT.md#val-dct2) | `real Autograd.var -> real Autograd.var` |
| val | [`dctF32`](../sig/GRAD_FFT.md#val-dctf32) | `Real32.real Autograd.var -> Real32.real Autograd.var` |
| val | [`dctOpts`](../sig/GRAD_FFT.md#val-dctopts) | `{axis : int, kind : Dct.kind, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, n : int option, norm : Dct.norm} -> real Autograd.var -> real Autograd.var` |
| val | [`dctOptsF32`](../sig/GRAD_FFT.md#val-dctoptsf32) | `{axis : int, kind : Dct.kind, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, n : int option, norm : Dct.norm} -> Real32.real Autograd.var -> Real32.real Autograd.var` |
| val | [`dctn`](../sig/GRAD_FFT.md#val-dctn) | `{axes : int list option, kind : Dct.kind, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, norm : Dct.norm, s : int list option} -> real Autograd.var -> real Autograd.var` |
| val | [`dctnF32`](../sig/GRAD_FFT.md#val-dctnf32) | `{axes : int list option, kind : Dct.kind, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, norm : Dct.norm, s : int list option} -> Real32.real Autograd.var -> Real32.real Autograd.var` |
| val | [`defaultLogMelOpts`](../sig/GRAD_FFT.md#val-defaultlogmelopts) | `log_mel_opts` |
| val | [`dst`](../sig/GRAD_FFT.md#val-dst) | `real Autograd.var -> real Autograd.var` |
| val | [`dst2`](../sig/GRAD_FFT.md#val-dst2) | `real Autograd.var -> real Autograd.var` |
| val | [`dstF32`](../sig/GRAD_FFT.md#val-dstf32) | `Real32.real Autograd.var -> Real32.real Autograd.var` |
| val | [`dstOpts`](../sig/GRAD_FFT.md#val-dstopts) | `{axis : int, kind : Dct.kind, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, n : int option, norm : Dct.norm} -> real Autograd.var -> real Autograd.var` |
| val | [`dstOptsF32`](../sig/GRAD_FFT.md#val-dstoptsf32) | `{axis : int, kind : Dct.kind, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, n : int option, norm : Dct.norm} -> Real32.real Autograd.var -> Real32.real Autograd.var` |
| val | [`dstn`](../sig/GRAD_FFT.md#val-dstn) | `{axes : int list option, kind : Dct.kind, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, norm : Dct.norm, s : int list option} -> real Autograd.var -> real Autograd.var` |
| val | [`dstnF32`](../sig/GRAD_FFT.md#val-dstnf32) | `{axes : int list option, kind : Dct.kind, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, norm : Dct.norm, s : int list option} -> Real32.real Autograd.var -> Real32.real Autograd.var` |
| val | [`dwt`](../sig/GRAD_FFT.md#val-dwt) | `{limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, mode : Wavelet.border_mode, wavelet : Wavelet.family} -> real Autograd.var -> {cA : real Autograd.var, cD : real Autograd.var}` |
| val | [`fft`](../sig/GRAD_FFT.md#val-fft) | `{im : real, re : real} Autograd.var -> {im : real, re : real} Autograd.var` |
| val | [`fft2`](../sig/GRAD_FFT.md#val-fft2) | `{im : real, re : real} Autograd.var -> {im : real, re : real} Autograd.var` |
| val | [`fftC64`](../sig/GRAD_FFT.md#val-fftc64) | `{im : Real32.real, re : Real32.real} Autograd.var -> {im : Real32.real, re : Real32.real} Autograd.var` |
| val | [`fftConvolve`](../sig/GRAD_FFT.md#val-fftconvolve) | `FftConv.conv_mode -> real Autograd.var * real Autograd.var -> real Autograd.var` |
| val | [`fftConvolve2d`](../sig/GRAD_FFT.md#val-fftconvolve2d) | `FftConv.conv_mode -> real Autograd.var * real Autograd.var -> real Autograd.var` |
| val | [`fftOpts`](../sig/GRAD_FFT.md#val-fftopts) | `{axis : int, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, n : int option, norm : Dct.norm} -> {im : real, re : real} Autograd.var -> {im : real, re : real} Autograd.var` |
| val | [`fftOptsC64`](../sig/GRAD_FFT.md#val-fftoptsc64) | `{axis : int, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, n : int option, norm : Dct.norm} -> {im : Real32.real, re : Real32.real} Autograd.var -> {im : Real32.real, re : Real32.real} Autograd.var` |
| val | [`fftn`](../sig/GRAD_FFT.md#val-fftn) | `{axes : int list option, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, norm : Dct.norm, s : int list option} -> {im : real, re : real} Autograd.var -> {im : real, re : real} Autograd.var` |
| val | [`fftnC64`](../sig/GRAD_FFT.md#val-fftnc64) | `{axes : int list option, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, norm : Dct.norm, s : int list option} -> {im : Real32.real, re : Real32.real} Autograd.var -> {im : Real32.real, re : Real32.real} Autograd.var` |
| val | [`hfft`](../sig/GRAD_FFT.md#val-hfft) | `{axis : int, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, n : int option, norm : Dct.norm} -> {im : real, re : real} Autograd.var -> real Autograd.var` |
| val | [`hfftC64`](../sig/GRAD_FFT.md#val-hfftc64) | `{axis : int, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, n : int option, norm : Dct.norm} -> {im : Real32.real, re : Real32.real} Autograd.var -> Real32.real Autograd.var` |
| val | [`idct`](../sig/GRAD_FFT.md#val-idct) | `real Autograd.var -> real Autograd.var` |
| val | [`idct2`](../sig/GRAD_FFT.md#val-idct2) | `real Autograd.var -> real Autograd.var` |
| val | [`idctF32`](../sig/GRAD_FFT.md#val-idctf32) | `Real32.real Autograd.var -> Real32.real Autograd.var` |
| val | [`idctOpts`](../sig/GRAD_FFT.md#val-idctopts) | `{axis : int, kind : Dct.kind, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, n : int option, norm : Dct.norm} -> real Autograd.var -> real Autograd.var` |
| val | [`idctOptsF32`](../sig/GRAD_FFT.md#val-idctoptsf32) | `{axis : int, kind : Dct.kind, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, n : int option, norm : Dct.norm} -> Real32.real Autograd.var -> Real32.real Autograd.var` |
| val | [`idctn`](../sig/GRAD_FFT.md#val-idctn) | `{axes : int list option, kind : Dct.kind, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, norm : Dct.norm, s : int list option} -> real Autograd.var -> real Autograd.var` |
| val | [`idctnF32`](../sig/GRAD_FFT.md#val-idctnf32) | `{axes : int list option, kind : Dct.kind, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, norm : Dct.norm, s : int list option} -> Real32.real Autograd.var -> Real32.real Autograd.var` |
| val | [`idst`](../sig/GRAD_FFT.md#val-idst) | `real Autograd.var -> real Autograd.var` |
| val | [`idst2`](../sig/GRAD_FFT.md#val-idst2) | `real Autograd.var -> real Autograd.var` |
| val | [`idstF32`](../sig/GRAD_FFT.md#val-idstf32) | `Real32.real Autograd.var -> Real32.real Autograd.var` |
| val | [`idstOpts`](../sig/GRAD_FFT.md#val-idstopts) | `{axis : int, kind : Dct.kind, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, n : int option, norm : Dct.norm} -> real Autograd.var -> real Autograd.var` |
| val | [`idstOptsF32`](../sig/GRAD_FFT.md#val-idstoptsf32) | `{axis : int, kind : Dct.kind, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, n : int option, norm : Dct.norm} -> Real32.real Autograd.var -> Real32.real Autograd.var` |
| val | [`idstn`](../sig/GRAD_FFT.md#val-idstn) | `{axes : int list option, kind : Dct.kind, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, norm : Dct.norm, s : int list option} -> real Autograd.var -> real Autograd.var` |
| val | [`idstnF32`](../sig/GRAD_FFT.md#val-idstnf32) | `{axes : int list option, kind : Dct.kind, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, norm : Dct.norm, s : int list option} -> Real32.real Autograd.var -> Real32.real Autograd.var` |
| val | [`idwt`](../sig/GRAD_FFT.md#val-idwt) | `{limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, mode : Wavelet.border_mode, wavelet : Wavelet.family} -> {cA : real Autograd.var option, cD : real Autograd.var option} -> real Autograd.var` |
| val | [`ifft`](../sig/GRAD_FFT.md#val-ifft) | `{im : real, re : real} Autograd.var -> {im : real, re : real} Autograd.var` |
| val | [`ifft2`](../sig/GRAD_FFT.md#val-ifft2) | `{im : real, re : real} Autograd.var -> {im : real, re : real} Autograd.var` |
| val | [`ifftC64`](../sig/GRAD_FFT.md#val-ifftc64) | `{im : Real32.real, re : Real32.real} Autograd.var -> {im : Real32.real, re : Real32.real} Autograd.var` |
| val | [`ifftOpts`](../sig/GRAD_FFT.md#val-ifftopts) | `{axis : int, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, n : int option, norm : Dct.norm} -> {im : real, re : real} Autograd.var -> {im : real, re : real} Autograd.var` |
| val | [`ifftOptsC64`](../sig/GRAD_FFT.md#val-ifftoptsc64) | `{axis : int, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, n : int option, norm : Dct.norm} -> {im : Real32.real, re : Real32.real} Autograd.var -> {im : Real32.real, re : Real32.real} Autograd.var` |
| val | [`ifftn`](../sig/GRAD_FFT.md#val-ifftn) | `{axes : int list option, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, norm : Dct.norm, s : int list option} -> {im : real, re : real} Autograd.var -> {im : real, re : real} Autograd.var` |
| val | [`ifftnC64`](../sig/GRAD_FFT.md#val-ifftnc64) | `{axes : int list option, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, norm : Dct.norm, s : int list option} -> {im : Real32.real, re : Real32.real} Autograd.var -> {im : Real32.real, re : Real32.real} Autograd.var` |
| val | [`ihfft`](../sig/GRAD_FFT.md#val-ihfft) | `{axis : int, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, n : int option, norm : Dct.norm} -> real Autograd.var -> {im : real, re : real} Autograd.var` |
| val | [`ihfftF32`](../sig/GRAD_FFT.md#val-ihfftf32) | `{axis : int, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, n : int option, norm : Dct.norm} -> Real32.real Autograd.var -> {im : Real32.real, re : Real32.real} Autograd.var` |
| val | [`irfft`](../sig/GRAD_FFT.md#val-irfft) | `int option -> {im : real, re : real} Autograd.var -> real Autograd.var` |
| val | [`irfft2`](../sig/GRAD_FFT.md#val-irfft2) | `(int * int) option -> {im : real, re : real} Autograd.var -> real Autograd.var` |
| val | [`irfftF32`](../sig/GRAD_FFT.md#val-irfftf32) | `int option -> {im : Real32.real, re : Real32.real} Autograd.var -> Real32.real Autograd.var` |
| val | [`irfftOpts`](../sig/GRAD_FFT.md#val-irfftopts) | `{axis : int, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, n : int option, norm : Dct.norm} -> {im : real, re : real} Autograd.var -> real Autograd.var` |
| val | [`irfftOptsF32`](../sig/GRAD_FFT.md#val-irfftoptsf32) | `{axis : int, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, n : int option, norm : Dct.norm} -> {im : Real32.real, re : Real32.real} Autograd.var -> Real32.real Autograd.var` |
| val | [`irfftn`](../sig/GRAD_FFT.md#val-irfftn) | `{axes : int list option, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, norm : Dct.norm, s : int list option} -> {im : real, re : real} Autograd.var -> real Autograd.var` |
| val | [`irfftnF32`](../sig/GRAD_FFT.md#val-irfftnf32) | `{axes : int list option, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, norm : Dct.norm, s : int list option} -> {im : Real32.real, re : Real32.real} Autograd.var -> Real32.real Autograd.var` |
| val | [`istft`](../sig/GRAD_FFT.md#val-istft) | `{center : bool, hopLength : int, length : int option, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, nFft : int, nolaTol : real, onesided : bool, winLength : int option, window : SpectralWindow.window_kind, windowSym : SpectralWindow.symmetry} -> {im : real, re : real} Autograd.var -> real Autograd.var` |
| val | [`logMelSpectrogram`](../sig/GRAD_FFT.md#val-logmelspectrogram) | `log_mel_opts -> real Autograd.var -> real Autograd.var` |
| val | [`melSpectrogram`](../sig/GRAD_FFT.md#val-melspectrogram) | `{fmax : real option, fmin : real, fs : real, nMels : int, norm : Stft.mel_norm, power : real, scale : Stft.mel_scale, stft : {center : bool, hopLength : int, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, nFft : int, onesided : bool, padMode : Stft.pad_mode, winLength : int option, window : SpectralWindow.window_kind, windowSym : SpectralWindow.symmetry}} -> real Autograd.var -> real Autograd.var` |
| val | [`rfft`](../sig/GRAD_FFT.md#val-rfft) | `real Autograd.var -> {im : real, re : real} Autograd.var` |
| val | [`rfft2`](../sig/GRAD_FFT.md#val-rfft2) | `real Autograd.var -> {im : real, re : real} Autograd.var` |
| val | [`rfftF32`](../sig/GRAD_FFT.md#val-rfftf32) | `Real32.real Autograd.var -> {im : Real32.real, re : Real32.real} Autograd.var` |
| val | [`rfftOpts`](../sig/GRAD_FFT.md#val-rfftopts) | `{axis : int, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, n : int option, norm : Dct.norm} -> real Autograd.var -> {im : real, re : real} Autograd.var` |
| val | [`rfftOptsF32`](../sig/GRAD_FFT.md#val-rfftoptsf32) | `{axis : int, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, n : int option, norm : Dct.norm} -> Real32.real Autograd.var -> {im : Real32.real, re : Real32.real} Autograd.var` |
| val | [`rfftn`](../sig/GRAD_FFT.md#val-rfftn) | `{axes : int list option, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, norm : Dct.norm, s : int list option} -> real Autograd.var -> {im : real, re : real} Autograd.var` |
| val | [`rfftnF32`](../sig/GRAD_FFT.md#val-rfftnf32) | `{axes : int list option, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, norm : Dct.norm, s : int list option} -> Real32.real Autograd.var -> {im : Real32.real, re : Real32.real} Autograd.var` |
| val | [`stft`](../sig/GRAD_FFT.md#val-stft) | `{center : bool, hopLength : int, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, nFft : int, onesided : bool, padMode : Stft.pad_mode, winLength : int option, window : SpectralWindow.window_kind, windowSym : SpectralWindow.symmetry} -> real Autograd.var -> {im : real, re : real} Autograd.var` |
| val | [`wavedec`](../sig/GRAD_FFT.md#val-wavedec) | `{level : int option, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, mode : Wavelet.border_mode, wavelet : Wavelet.family} -> real Autograd.var -> real Autograd.var list` |
| val | [`waverec`](../sig/GRAD_FFT.md#val-waverec) | `{limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, mode : Wavelet.border_mode, wavelet : Wavelet.family} -> real Autograd.var list -> real Autograd.var` |

---

<sub>Generated by runedoc from lib/fft/autograd/grad\_fft.sml; do not edit.</sub>
