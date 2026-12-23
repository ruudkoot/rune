# structure Dct

[Fast Fourier Transforms, Harmonic Analysis, Exact NTT, NUFFT, and Wavelets](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; [Structures](../structures.md) &rsaquo; **Dct**

|  |  |
| --- | --- |
| Signature | [`DCT`](../sig/DCT.md) |
| Status | required |
| Members | 39 |
| Tests | not listed |
| Source | [lib/fft/dct.sml](../../../../lib/fft/dct.sml) |

## Synopsis

```sml
structure Dct :> DCT
```

Discrete Cosine and Sine Transforms (DCT I-IV, DST I-IV) in 1-D, 2-D,
and N-D over `F64` and `F32` tensors, plus 50%-overlap TDAC Modified Discrete
Cosine Transform ([`mdct`](../sig/DCT.md#val-mdct), [`imdct`](../sig/DCT.md#val-imdct), [`mdctFrames`](../sig/DCT.md#val-mdctframes), [`imdctFrames`](../sig/DCT.md#val-imdctframes)).

## Members

What each means is on [`DCT`](../sig/DCT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`kind`](../sig/DCT.md#type-kind) | `Type1` &#124; `Type2` &#124; `Type3` &#124; `Type4` |
| datatype | [`mdct_window`](../sig/DCT.md#type-mdct_window) | `MdctSine` &#124; `MdctKbd` &#124; `MdctVorbis` &#124; `MdctCustom` |
| datatype | [`norm`](../sig/DCT.md#type-norm) | `Backward` &#124; `Ortho` &#124; `Forward` &#124; `Unnormalized` |
| type | [`opts1d`](../sig/DCT.md#type-opts1d) | `{axis : int, kind : kind, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, n : int option, norm : norm}` |
| type | [`optsNd`](../sig/DCT.md#type-optsnd) | `{axes : int list option, kind : kind, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, norm : norm, s : int list option}` |
| val | [`dct`](../sig/DCT.md#val-dct) | `real Tensor.t -> real Tensor.t` |
| val | [`dct2`](../sig/DCT.md#val-dct2) | `real Tensor.t -> real Tensor.t` |
| val | [`dctF32`](../sig/DCT.md#val-dctf32) | `Real32.real Tensor.t -> Real32.real Tensor.t` |
| val | [`dctOpts`](../sig/DCT.md#val-dctopts) | `opts1d -> real Tensor.t -> real Tensor.t` |
| val | [`dctOptsF32`](../sig/DCT.md#val-dctoptsf32) | `opts1d -> Real32.real Tensor.t -> Real32.real Tensor.t` |
| val | [`dctn`](../sig/DCT.md#val-dctn) | `optsNd -> real Tensor.t -> real Tensor.t` |
| val | [`dctnF32`](../sig/DCT.md#val-dctnf32) | `optsNd -> Real32.real Tensor.t -> Real32.real Tensor.t` |
| val | [`defaultOpts1d`](../sig/DCT.md#val-defaultopts1d) | `opts1d` |
| val | [`defaultOptsNd`](../sig/DCT.md#val-defaultoptsnd) | `optsNd` |
| val | [`dst`](../sig/DCT.md#val-dst) | `real Tensor.t -> real Tensor.t` |
| val | [`dst2`](../sig/DCT.md#val-dst2) | `real Tensor.t -> real Tensor.t` |
| val | [`dstF32`](../sig/DCT.md#val-dstf32) | `Real32.real Tensor.t -> Real32.real Tensor.t` |
| val | [`dstOpts`](../sig/DCT.md#val-dstopts) | `opts1d -> real Tensor.t -> real Tensor.t` |
| val | [`dstOptsF32`](../sig/DCT.md#val-dstoptsf32) | `opts1d -> Real32.real Tensor.t -> Real32.real Tensor.t` |
| val | [`dstn`](../sig/DCT.md#val-dstn) | `optsNd -> real Tensor.t -> real Tensor.t` |
| val | [`dstnF32`](../sig/DCT.md#val-dstnf32) | `optsNd -> Real32.real Tensor.t -> Real32.real Tensor.t` |
| val | [`idct`](../sig/DCT.md#val-idct) | `real Tensor.t -> real Tensor.t` |
| val | [`idct2`](../sig/DCT.md#val-idct2) | `real Tensor.t -> real Tensor.t` |
| val | [`idctF32`](../sig/DCT.md#val-idctf32) | `Real32.real Tensor.t -> Real32.real Tensor.t` |
| val | [`idctOpts`](../sig/DCT.md#val-idctopts) | `opts1d -> real Tensor.t -> real Tensor.t` |
| val | [`idctOptsF32`](../sig/DCT.md#val-idctoptsf32) | `opts1d -> Real32.real Tensor.t -> Real32.real Tensor.t` |
| val | [`idctn`](../sig/DCT.md#val-idctn) | `optsNd -> real Tensor.t -> real Tensor.t` |
| val | [`idctnF32`](../sig/DCT.md#val-idctnf32) | `optsNd -> Real32.real Tensor.t -> Real32.real Tensor.t` |
| val | [`idst`](../sig/DCT.md#val-idst) | `real Tensor.t -> real Tensor.t` |
| val | [`idst2`](../sig/DCT.md#val-idst2) | `real Tensor.t -> real Tensor.t` |
| val | [`idstF32`](../sig/DCT.md#val-idstf32) | `Real32.real Tensor.t -> Real32.real Tensor.t` |
| val | [`idstOpts`](../sig/DCT.md#val-idstopts) | `opts1d -> real Tensor.t -> real Tensor.t` |
| val | [`idstOptsF32`](../sig/DCT.md#val-idstoptsf32) | `opts1d -> Real32.real Tensor.t -> Real32.real Tensor.t` |
| val | [`idstn`](../sig/DCT.md#val-idstn) | `optsNd -> real Tensor.t -> real Tensor.t` |
| val | [`idstnF32`](../sig/DCT.md#val-idstnf32) | `optsNd -> Real32.real Tensor.t -> Real32.real Tensor.t` |
| val | [`imdct`](../sig/DCT.md#val-imdct) | `mdct_window -> real Tensor.t -> real Tensor.t` |
| val | [`imdctFrames`](../sig/DCT.md#val-imdctframes) | `mdct_window * int -> real Tensor.t -> real Tensor.t` |
| val | [`mdct`](../sig/DCT.md#val-mdct) | `mdct_window -> real Tensor.t -> real Tensor.t` |
| val | [`mdctFrames`](../sig/DCT.md#val-mdctframes) | `mdct_window * int -> real Tensor.t -> real Tensor.t` |

---

<sub>Generated by runedoc from lib/fft/dct.sml; do not edit.</sub>
