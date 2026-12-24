# structure FftConv

[Fast Fourier Transforms, Harmonic Analysis, Exact NTT, NUFFT, and Wavelets](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; [Structures](../structures.md) &rsaquo; **FftConv**

|  |  |
| --- | --- |
| Signature | [`FFT_CONV`](../sig/FFT_CONV.md) |
| Status | required |
| Members | 33 |
| Tests | not listed |
| Source | [lib/fft/fft\_conv.sml](../../../../lib/fft/fft_conv.sml) |

## Synopsis

```sml
structure FftConv :> FFT_CONV
```

1-D, 2-D, and N-D FFT convolution, cross-correlation, autocorrelation,
Overlap-Add, Overlap-Save, O(1)-memory streaming uniformly partitioned
convolution, and frequency-domain Wiener and Tikhonov deconvolution.

## Members

What each means is on [`FFT_CONV`](../sig/FFT_CONV.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`conv_mode`](../sig/FFT_CONV.md#type-conv_mode) | `Full` &#124; `Same` &#124; `Valid` &#124; `Circular` |
| val | [`autocorr`](../sig/FFT_CONV.md#val-autocorr) | `{maxLag : int option, normalize : bool, unbiased : bool} -> real Tensor.t -> real Tensor.t` |
| val | [`convolve`](../sig/FFT_CONV.md#val-convolve) | `conv_mode -> real Tensor.t * real Tensor.t -> real Tensor.t` |
| val | [`convolve2d`](../sig/FFT_CONV.md#val-convolve2d) | `conv_mode -> real Tensor.t * real Tensor.t -> real Tensor.t` |
| val | [`convolve2dC128`](../sig/FFT_CONV.md#val-convolve2dc128) | `conv_mode -> {im : real, re : real} Tensor.t * {im : real, re : real} Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`convolve2dC64`](../sig/FFT_CONV.md#val-convolve2dc64) | `conv_mode -> {im : Real32.real, re : Real32.real} Tensor.t * {im : Real32.real, re : Real32.real} Tensor.t -> {im : Real32.real, re : Real32.real} Tensor.t` |
| val | [`convolve2dF32`](../sig/FFT_CONV.md#val-convolve2df32) | `conv_mode -> Real32.real Tensor.t * Real32.real Tensor.t -> Real32.real Tensor.t` |
| val | [`convolveC128`](../sig/FFT_CONV.md#val-convolvec128) | `conv_mode -> {im : real, re : real} Tensor.t * {im : real, re : real} Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`convolveC64`](../sig/FFT_CONV.md#val-convolvec64) | `conv_mode -> {im : Real32.real, re : Real32.real} Tensor.t * {im : Real32.real, re : Real32.real} Tensor.t -> {im : Real32.real, re : Real32.real} Tensor.t` |
| val | [`convolveF32`](../sig/FFT_CONV.md#val-convolvef32) | `conv_mode -> Real32.real Tensor.t * Real32.real Tensor.t -> Real32.real Tensor.t` |
| val | [`convolveNd`](../sig/FFT_CONV.md#val-convolvend) | `{axes : int list option, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, mode : conv_mode} -> real Tensor.t * real Tensor.t -> real Tensor.t` |
| val | [`convolveNdC128`](../sig/FFT_CONV.md#val-convolvendc128) | `{axes : int list option, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, mode : conv_mode} -> {im : real, re : real} Tensor.t * {im : real, re : real} Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`convolveNdC64`](../sig/FFT_CONV.md#val-convolvendc64) | `{axes : int list option, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, mode : conv_mode} -> {im : Real32.real, re : Real32.real} Tensor.t * {im : Real32.real, re : Real32.real} Tensor.t -> {im : Real32.real, re : Real32.real} Tensor.t` |
| val | [`convolveNdF32`](../sig/FFT_CONV.md#val-convolvendf32) | `{axes : int list option, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, mode : conv_mode} -> Real32.real Tensor.t * Real32.real Tensor.t -> Real32.real Tensor.t` |
| val | [`correlate`](../sig/FFT_CONV.md#val-correlate) | `conv_mode -> real Tensor.t * real Tensor.t -> real Tensor.t` |
| val | [`correlate2d`](../sig/FFT_CONV.md#val-correlate2d) | `conv_mode -> real Tensor.t * real Tensor.t -> real Tensor.t` |
| val | [`correlate2dC128`](../sig/FFT_CONV.md#val-correlate2dc128) | `conv_mode -> {im : real, re : real} Tensor.t * {im : real, re : real} Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`correlateC128`](../sig/FFT_CONV.md#val-correlatec128) | `conv_mode -> {im : real, re : real} Tensor.t * {im : real, re : real} Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`correlateC64`](../sig/FFT_CONV.md#val-correlatec64) | `conv_mode -> {im : Real32.real, re : Real32.real} Tensor.t * {im : Real32.real, re : Real32.real} Tensor.t -> {im : Real32.real, re : Real32.real} Tensor.t` |
| val | [`correlateF32`](../sig/FFT_CONV.md#val-correlatef32) | `conv_mode -> Real32.real Tensor.t * Real32.real Tensor.t -> Real32.real Tensor.t` |
| val | [`correlateNd`](../sig/FFT_CONV.md#val-correlatend) | `{axes : int list option, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, mode : conv_mode} -> real Tensor.t * real Tensor.t -> real Tensor.t` |
| val | [`correlateNdC128`](../sig/FFT_CONV.md#val-correlatendc128) | `{axes : int list option, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, mode : conv_mode} -> {im : real, re : real} Tensor.t * {im : real, re : real} Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`oaConvolve`](../sig/FFT_CONV.md#val-oaconvolve) | `conv_mode -> real Tensor.t * real Tensor.t -> real Tensor.t` |
| val | [`oaConvolveC128`](../sig/FFT_CONV.md#val-oaconvolvec128) | `conv_mode -> {im : real, re : real} Tensor.t * {im : real, re : real} Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`oaConvolveOpts`](../sig/FFT_CONV.md#val-oaconvolveopts) | `{axes : int list option, blockSize : int option, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, mode : conv_mode} -> real Tensor.t * real Tensor.t -> real Tensor.t` |
| val | [`osConvolve`](../sig/FFT_CONV.md#val-osconvolve) | `conv_mode -> real Tensor.t * real Tensor.t -> real Tensor.t` |
| val | [`osConvolveC128`](../sig/FFT_CONV.md#val-osconvolvec128) | `conv_mode -> {im : real, re : real} Tensor.t * {im : real, re : real} Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`osConvolveOpts`](../sig/FFT_CONV.md#val-osconvolveopts) | `{axes : int list option, blockSize : int option, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, mode : conv_mode} -> real Tensor.t * real Tensor.t -> real Tensor.t` |
| val | [`tikhonovDeconvolve`](../sig/FFT_CONV.md#val-tikhonovdeconvolve) | `{lambda : real, psf : real Tensor.t, signal : real Tensor.t} -> real Tensor.t` |
| val | [`wienerDeconvolve`](../sig/FFT_CONV.md#val-wienerdeconvolve) | `{nsr : real, psf : real Tensor.t, signal : real Tensor.t} -> real Tensor.t` |
| val | [`wienerDeconvolve2d`](../sig/FFT_CONV.md#val-wienerdeconvolve2d) | `{image : real Tensor.t, nsr : real, psf : real Tensor.t} -> real Tensor.t` |
| val | [`xcorr`](../sig/FFT_CONV.md#val-xcorr) | `{maxLag : int option, normalize : bool} -> real Tensor.t * real Tensor.t -> {lags : Int64.int Tensor.t, values : real Tensor.t}` |
| structure | [`PartitionedConv`](../str/FftConv.PartitionedConv.md) |  |

---

<sub>Generated by runedoc from lib/fft/fft\_conv.sml; do not edit.</sub>
