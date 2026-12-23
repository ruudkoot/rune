# structure FftPretty

[Fast Fourier Transforms, Harmonic Analysis, Exact NTT, NUFFT, and Wavelets](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; [Structures](../structures.md) &rsaquo; **FftPretty**

|  |  |
| --- | --- |
| Signature | [`FFT_PRETTY`](../sig/FFT_PRETTY.md) |
| Status | required |
| Members | 57 |
| Tests | not listed |
| Source | [lib/fft/fft\_pretty.sml](../../../../lib/fft/fft_pretty.sml) |

## Synopsis

```sml
structure FftPretty :> FFT_PRETTY
```

Structured `lib/pretty` layout formatters and string summaries for FFT
plans, resource limits, backend descriptors, NTT moduli, window metrics,
wavelet families and packet trees, streaming state, and spectral peak
tables.

## Members

What each means is on [`FFT_PRETTY`](../sig/FFT_PRETTY.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`print_options`](../sig/FFT_PRETTY.md#type-print_options) | `{lineWidth : int, maxRows : int, precision : int, unicode : bool}` |
| type | [`spectral_peak`](../sig/FFT_PRETTY.md#type-spectral_peak) | `{bin : int, frequency : real, magnitude : real, powerDb : real}` |
| type | [`window_metrics`](../sig/FFT_PRETTY.md#type-window_metrics) | `{coherentGain : real, cola : bool option, enbw : real, length : int, name : string, nola : bool option, processingGainDb : real, scallopingLossDb : real}` |
| val | [`algorithmToString`](../sig/FFT_PRETTY.md#val-algorithmtostring) | `FftPlan.algorithm -> string` |
| val | [`borderModeToString`](../sig/FFT_PRETTY.md#val-bordermodetostring) | `Wavelet.border_mode -> string` |
| val | [`computeWindowMetrics`](../sig/FFT_PRETTY.md#val-computewindowmetrics) | `{kind : SpectralWindow.window_kind, n : int, noverlap : int option, sym : SpectralWindow.symmetry} -> window_metrics` |
| val | [`defaultOptions`](../sig/FFT_PRETTY.md#val-defaultoptions) | `print_options` |
| val | [`docBackend`](../sig/FFT_PRETTY.md#val-docbackend) | `print_options -> {dctF64 : ({dctType : int, dst : RealArray.array, dstOff : int, n : int, src : RealVector.vector, srcOff : int} -> unit) option, dstF64 : ({dst : RealArray.array, dstOff : int, dstType : int, n : int, src : RealVector.vector, srcOff : int} -> unit) option, fftC128 : ({dir : FftBackend.direction, dst : RealArray.array, dstOff : int, n : int, src : RealVector.vector, srcOff : int} -> unit) option, fftC64 : ({dir : FftBackend.direction, dst : Word8Array.array, dstOff : int, n : int, src : Word8Vector.vector, srcOff : int} -> unit) option, irfftF32 : ({dst : Word8Array.array, dstOff : int, n : int, src : Word8Vector.vector, srcOff : int} -> unit) option, irfftF64 : ({dst : RealArray.array, dstOff : int, n : int, src : RealVector.vector, srcOff : int} -> unit) option, minSize : int, name : string, rfftF32 : ({dst : Word8Array.array, dstOff : int, n : int, src : Word8Vector.vector, srcOff : int} -> unit) option, rfftF64 : ({dst : RealArray.array, dstOff : int, n : int, src : RealVector.vector, srcOff : int} -> unit) option} -> unit Pretty.doc` |
| val | [`docC128Plan`](../sig/FFT_PRETTY.md#val-docc128plan) | `print_options -> FftPlan.c128_plan -> unit Pretty.doc` |
| val | [`docCztPlan`](../sig/FFT_PRETTY.md#val-doccztplan) | `print_options -> Harmonic.czt_plan -> unit Pretty.doc` |
| val | [`docErrorCode`](../sig/FFT_PRETTY.md#val-docerrorcode) | `FftError.error_code -> unit Pretty.doc` |
| val | [`docLimits`](../sig/FFT_PRETTY.md#val-doclimits) | `print_options -> {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int} -> unit Pretty.doc` |
| val | [`docNttModulus`](../sig/FFT_PRETTY.md#val-docnttmodulus) | `print_options -> Ntt.modulus -> unit Pretty.doc` |
| val | [`docNufftPlan1d`](../sig/FFT_PRETTY.md#val-docnufftplan1d) | `print_options -> Nufft.plan1d -> unit Pretty.doc` |
| val | [`docNufftPlan2d`](../sig/FFT_PRETTY.md#val-docnufftplan2d) | `print_options -> Nufft.plan2d -> unit Pretty.doc` |
| val | [`docNufftPlan3d`](../sig/FFT_PRETTY.md#val-docnufftplan3d) | `print_options -> Nufft.plan3d -> unit Pretty.doc` |
| val | [`docPartitionedConv`](../sig/FFT_PRETTY.md#val-docpartitionedconv) | `print_options -> FftConv.PartitionedConv.state -> unit Pretty.doc` |
| val | [`docPeakTable`](../sig/FFT_PRETTY.md#val-docpeaktable) | `print_options -> spectral_peak list -> unit Pretty.doc` |
| val | [`docPlanInfo`](../sig/FFT_PRETTY.md#val-docplaninfo) | `print_options -> {algorithm : FftPlan.algorithm, estimatedBytes : int, factors : int list, length : int} -> unit Pretty.doc` |
| val | [`docRfftPlan`](../sig/FFT_PRETTY.md#val-docrfftplan) | `print_options -> FftPlan.rfft_plan -> unit Pretty.doc` |
| val | [`docSpectrumPeaks`](../sig/FFT_PRETTY.md#val-docspectrumpeaks) | `print_options -> {freqs : real Tensor.t, isPower : bool, maxPeaks : int, minDb : real option, spectrum : real Tensor.t} -> unit Pretty.doc` |
| val | [`docStftAnalyzer`](../sig/FFT_PRETTY.md#val-docstftanalyzer) | `print_options -> Stft.StftStream.analyzer -> unit Pretty.doc` |
| val | [`docStftSynthesizer`](../sig/FFT_PRETTY.md#val-docstftsynthesizer) | `print_options -> Stft.StftStream.synthesizer -> unit Pretty.doc` |
| val | [`docWaveletFamily`](../sig/FFT_PRETTY.md#val-docwaveletfamily) | `print_options -> Wavelet.family -> unit Pretty.doc` |
| val | [`docWindowComparison`](../sig/FFT_PRETTY.md#val-docwindowcomparison) | `print_options -> window_metrics list -> unit Pretty.doc` |
| val | [`docWindowMetrics`](../sig/FFT_PRETTY.md#val-docwindowmetrics) | `print_options -> window_metrics -> unit Pretty.doc` |
| val | [`docWindowSummary`](../sig/FFT_PRETTY.md#val-docwindowsummary) | `print_options -> {kind : SpectralWindow.window_kind, n : int, sym : SpectralWindow.symmetry} -> unit Pretty.doc` |
| val | [`docWpTree`](../sig/FFT_PRETTY.md#val-docwptree) | `print_options -> Wavelet.wp_tree -> unit Pretty.doc` |
| val | [`extractPeaks`](../sig/FFT_PRETTY.md#val-extractpeaks) | `{freqs : real Tensor.t, isPower : bool, maxPeaks : int, minDb : real option, spectrum : real Tensor.t} -> spectral_peak list` |
| val | [`formatBackend`](../sig/FFT_PRETTY.md#val-formatbackend) | `{dctF64 : ({dctType : int, dst : RealArray.array, dstOff : int, n : int, src : RealVector.vector, srcOff : int} -> unit) option, dstF64 : ({dst : RealArray.array, dstOff : int, dstType : int, n : int, src : RealVector.vector, srcOff : int} -> unit) option, fftC128 : ({dir : FftBackend.direction, dst : RealArray.array, dstOff : int, n : int, src : RealVector.vector, srcOff : int} -> unit) option, fftC64 : ({dir : FftBackend.direction, dst : Word8Array.array, dstOff : int, n : int, src : Word8Vector.vector, srcOff : int} -> unit) option, irfftF32 : ({dst : Word8Array.array, dstOff : int, n : int, src : Word8Vector.vector, srcOff : int} -> unit) option, irfftF64 : ({dst : RealArray.array, dstOff : int, n : int, src : RealVector.vector, srcOff : int} -> unit) option, minSize : int, name : string, rfftF32 : ({dst : Word8Array.array, dstOff : int, n : int, src : Word8Vector.vector, srcOff : int} -> unit) option, rfftF64 : ({dst : RealArray.array, dstOff : int, n : int, src : RealVector.vector, srcOff : int} -> unit) option} -> string` |
| val | [`formatC128Plan`](../sig/FFT_PRETTY.md#val-formatc128plan) | `FftPlan.c128_plan -> string` |
| val | [`formatCztPlan`](../sig/FFT_PRETTY.md#val-formatcztplan) | `Harmonic.czt_plan -> string` |
| val | [`formatErrorCode`](../sig/FFT_PRETTY.md#val-formaterrorcode) | `FftError.error_code -> string` |
| val | [`formatLimits`](../sig/FFT_PRETTY.md#val-formatlimits) | `{maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int} -> string` |
| val | [`formatNttModulus`](../sig/FFT_PRETTY.md#val-formatnttmodulus) | `Ntt.modulus -> string` |
| val | [`formatNufftPlan1d`](../sig/FFT_PRETTY.md#val-formatnufftplan1d) | `Nufft.plan1d -> string` |
| val | [`formatNufftPlan2d`](../sig/FFT_PRETTY.md#val-formatnufftplan2d) | `Nufft.plan2d -> string` |
| val | [`formatNufftPlan3d`](../sig/FFT_PRETTY.md#val-formatnufftplan3d) | `Nufft.plan3d -> string` |
| val | [`formatPartitionedConv`](../sig/FFT_PRETTY.md#val-formatpartitionedconv) | `FftConv.PartitionedConv.state -> string` |
| val | [`formatPeakTable`](../sig/FFT_PRETTY.md#val-formatpeaktable) | `spectral_peak list -> string` |
| val | [`formatPlanInfo`](../sig/FFT_PRETTY.md#val-formatplaninfo) | `{algorithm : FftPlan.algorithm, estimatedBytes : int, factors : int list, length : int} -> string` |
| val | [`formatRfftPlan`](../sig/FFT_PRETTY.md#val-formatrfftplan) | `FftPlan.rfft_plan -> string` |
| val | [`formatSpectrumPeaks`](../sig/FFT_PRETTY.md#val-formatspectrumpeaks) | `{freqs : real Tensor.t, isPower : bool, maxPeaks : int, minDb : real option, spectrum : real Tensor.t} -> string` |
| val | [`formatStftAnalyzer`](../sig/FFT_PRETTY.md#val-formatstftanalyzer) | `Stft.StftStream.analyzer -> string` |
| val | [`formatStftSynthesizer`](../sig/FFT_PRETTY.md#val-formatstftsynthesizer) | `Stft.StftStream.synthesizer -> string` |
| val | [`formatWaveletFamily`](../sig/FFT_PRETTY.md#val-formatwaveletfamily) | `Wavelet.family -> string` |
| val | [`formatWindowComparison`](../sig/FFT_PRETTY.md#val-formatwindowcomparison) | `window_metrics list -> string` |
| val | [`formatWindowMetrics`](../sig/FFT_PRETTY.md#val-formatwindowmetrics) | `window_metrics -> string` |
| val | [`formatWindowSummary`](../sig/FFT_PRETTY.md#val-formatwindowsummary) | `{kind : SpectralWindow.window_kind, n : int, sym : SpectralWindow.symmetry} -> string` |
| val | [`formatWpTree`](../sig/FFT_PRETTY.md#val-formatwptree) | `Wavelet.wp_tree -> string` |
| val | [`normToString`](../sig/FFT_PRETTY.md#val-normtostring) | `Dct.norm -> string` |
| val | [`render`](../sig/FFT_PRETTY.md#val-render) | `int -> unit Pretty.doc -> string` |
| val | [`renderWith`](../sig/FFT_PRETTY.md#val-renderwith) | `print_options -> unit Pretty.doc -> string` |
| val | [`symmetryToString`](../sig/FFT_PRETTY.md#val-symmetrytostring) | `SpectralWindow.symmetry -> string` |
| val | [`waveletFamilyToString`](../sig/FFT_PRETTY.md#val-waveletfamilytostring) | `Wavelet.family -> string` |
| val | [`windowKindToString`](../sig/FFT_PRETTY.md#val-windowkindtostring) | `SpectralWindow.window_kind -> string` |
| val | [`windowMetricsFromTensor`](../sig/FFT_PRETTY.md#val-windowmetricsfromtensor) | `{name : string, noverlap : int option, window : real Tensor.t} -> window_metrics` |

---

<sub>Generated by runedoc from lib/fft/fft\_pretty.sml; do not edit.</sub>
