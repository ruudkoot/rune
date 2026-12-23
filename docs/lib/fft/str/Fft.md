# structure Fft

[Fast Fourier Transforms, Harmonic Analysis, Exact NTT, NUFFT, and Wavelets](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; [Structures](../structures.md) &rsaquo; **Fft**

|  |  |
| --- | --- |
| Signature | [`FFT`](../sig/FFT.md) |
| Status | required |
| Members | 43 |
| Tests | not listed |
| Source | [lib/fft/fft.sml](../../../../lib/fft/fft.sml) |

## Synopsis

```sml
structure Fft :> FFT
```

High-level N-dimensional Fourier transforms ([`fft`](../sig/FFT.md#val-fft), [`ifft`](../sig/FFT.md#val-ifft), [`fft2`](../sig/FFT.md#val-fft2), [`fftn`](../sig/FFT.md#val-fftn),
[`rfft`](../sig/FFT.md#val-rfft), [`irfft`](../sig/FFT.md#val-irfft), [`hfft`](../sig/FFT.md#val-hfft), [`ihfft`](../sig/FFT.md#val-ihfft)), frequency grids, and spectrum shifts over
`F64`/`C128` and `F32`/`C64` tensors.

## Members

What each means is on [`FFT`](../sig/FFT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`norm`](../sig/FFT.md#type-norm) | `Backward` &#124; `Ortho` &#124; `Forward` &#124; `Unnormalized` |
| type | [`opts1d`](../sig/FFT.md#type-opts1d) | `{axis : int, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, n : int option, norm : Dct.norm}` |
| type | [`optsNd`](../sig/FFT.md#type-optsnd) | `{axes : int list option, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, norm : Dct.norm, s : int list option}` |
| val | [`defaultOpts1d`](../sig/FFT.md#val-defaultopts1d) | `opts1d` |
| val | [`defaultOptsNd`](../sig/FFT.md#val-defaultoptsnd) | `optsNd` |
| val | [`fft`](../sig/FFT.md#val-fft) | `{im : real, re : real} Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`fft2`](../sig/FFT.md#val-fft2) | `{im : real, re : real} Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`fftC64`](../sig/FFT.md#val-fftc64) | `{im : Real32.real, re : Real32.real} Tensor.t -> {im : Real32.real, re : Real32.real} Tensor.t` |
| val | [`fftOpts`](../sig/FFT.md#val-fftopts) | `opts1d -> {im : real, re : real} Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`fftOptsC64`](../sig/FFT.md#val-fftoptsc64) | `opts1d -> {im : Real32.real, re : Real32.real} Tensor.t -> {im : Real32.real, re : Real32.real} Tensor.t` |
| val | [`fftfreq`](../sig/FFT.md#val-fftfreq) | `{d : real, n : int} -> real Tensor.t` |
| val | [`fftn`](../sig/FFT.md#val-fftn) | `optsNd -> {im : real, re : real} Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`fftnC64`](../sig/FFT.md#val-fftnc64) | `optsNd -> {im : Real32.real, re : Real32.real} Tensor.t -> {im : Real32.real, re : Real32.real} Tensor.t` |
| val | [`fftshift`](../sig/FFT.md#val-fftshift) | `int list option -> 'a Tensor.t -> 'a Tensor.t` |
| val | [`hfft`](../sig/FFT.md#val-hfft) | `opts1d -> {im : real, re : real} Tensor.t -> real Tensor.t` |
| val | [`hfftC64`](../sig/FFT.md#val-hfftc64) | `opts1d -> {im : Real32.real, re : Real32.real} Tensor.t -> Real32.real Tensor.t` |
| val | [`ifft`](../sig/FFT.md#val-ifft) | `{im : real, re : real} Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`ifft2`](../sig/FFT.md#val-ifft2) | `{im : real, re : real} Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`ifftC64`](../sig/FFT.md#val-ifftc64) | `{im : Real32.real, re : Real32.real} Tensor.t -> {im : Real32.real, re : Real32.real} Tensor.t` |
| val | [`ifftOpts`](../sig/FFT.md#val-ifftopts) | `opts1d -> {im : real, re : real} Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`ifftOptsC64`](../sig/FFT.md#val-ifftoptsc64) | `opts1d -> {im : Real32.real, re : Real32.real} Tensor.t -> {im : Real32.real, re : Real32.real} Tensor.t` |
| val | [`ifftn`](../sig/FFT.md#val-ifftn) | `optsNd -> {im : real, re : real} Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`ifftnC64`](../sig/FFT.md#val-ifftnc64) | `optsNd -> {im : Real32.real, re : Real32.real} Tensor.t -> {im : Real32.real, re : Real32.real} Tensor.t` |
| val | [`ifftshift`](../sig/FFT.md#val-ifftshift) | `int list option -> 'a Tensor.t -> 'a Tensor.t` |
| val | [`ihfft`](../sig/FFT.md#val-ihfft) | `opts1d -> real Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`ihfftF32`](../sig/FFT.md#val-ihfftf32) | `opts1d -> Real32.real Tensor.t -> {im : Real32.real, re : Real32.real} Tensor.t` |
| val | [`irfft`](../sig/FFT.md#val-irfft) | `int option -> {im : real, re : real} Tensor.t -> real Tensor.t` |
| val | [`irfft2`](../sig/FFT.md#val-irfft2) | `(int * int) option -> {im : real, re : real} Tensor.t -> real Tensor.t` |
| val | [`irfftF32`](../sig/FFT.md#val-irfftf32) | `int option -> {im : Real32.real, re : Real32.real} Tensor.t -> Real32.real Tensor.t` |
| val | [`irfftOpts`](../sig/FFT.md#val-irfftopts) | `opts1d -> {im : real, re : real} Tensor.t -> real Tensor.t` |
| val | [`irfftOptsF32`](../sig/FFT.md#val-irfftoptsf32) | `opts1d -> {im : Real32.real, re : Real32.real} Tensor.t -> Real32.real Tensor.t` |
| val | [`irfftn`](../sig/FFT.md#val-irfftn) | `optsNd -> {im : real, re : real} Tensor.t -> real Tensor.t` |
| val | [`irfftnF32`](../sig/FFT.md#val-irfftnf32) | `optsNd -> {im : Real32.real, re : Real32.real} Tensor.t -> Real32.real Tensor.t` |
| val | [`nextFastLen`](../sig/FFT.md#val-nextfastlen) | `int -> int` |
| val | [`prevFastLen`](../sig/FFT.md#val-prevfastlen) | `int -> int` |
| val | [`rfft`](../sig/FFT.md#val-rfft) | `real Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`rfft2`](../sig/FFT.md#val-rfft2) | `real Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`rfftF32`](../sig/FFT.md#val-rfftf32) | `Real32.real Tensor.t -> {im : Real32.real, re : Real32.real} Tensor.t` |
| val | [`rfftOpts`](../sig/FFT.md#val-rfftopts) | `opts1d -> real Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`rfftOptsF32`](../sig/FFT.md#val-rfftoptsf32) | `opts1d -> Real32.real Tensor.t -> {im : Real32.real, re : Real32.real} Tensor.t` |
| val | [`rfftfreq`](../sig/FFT.md#val-rfftfreq) | `{d : real, n : int} -> real Tensor.t` |
| val | [`rfftn`](../sig/FFT.md#val-rfftn) | `optsNd -> real Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`rfftnF32`](../sig/FFT.md#val-rfftnf32) | `optsNd -> Real32.real Tensor.t -> {im : Real32.real, re : Real32.real} Tensor.t` |

---

<sub>Generated by runedoc from lib/fft/fft.sml; do not edit.</sub>
