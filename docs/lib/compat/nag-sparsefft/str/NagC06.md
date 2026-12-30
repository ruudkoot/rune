# structure NagC06

[NAG Compatibility: Sparse Linear Algebra, FFT &amp; Wavelets](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **NagC06**

|  |  |
| --- | --- |
| Signature | [`NAG_C06`](../sig/NAG_C06.md) |
| Status | required |
| Members | 38 |
| Tests | not listed |
| Source | [lib/compat/nag/sparsefft/nag\_c06.sml](../../../../../lib/compat/nag/sparsefft/nag_c06.sml) |

## Synopsis

```sml
structure NagC06 :> NAG_C06
```

NAG Mark 31.1 Chapter C06 compatibility facade.

## Members

What each means is on [`NAG_C06`](../sig/NAG_C06.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`dct_opts1d`](../sig/NAG_C06.md#type-dct_opts1d) | `{axis : int, kind : Dct.kind, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, n : int option, norm : Dct.norm}` |
| type | [`fgt_options`](../sig/NAG_C06.md#type-fgt_options) | `{eps : real, h : real, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, maxClusters : int option, maxOrder : int option, method : Fgt.method}` |
| type | [`opts1d`](../sig/NAG_C06.md#type-opts1d) | `{axis : int, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, n : int option, norm : Dct.norm}` |
| type | [`optsNd`](../sig/NAG_C06.md#type-optsnd) | `{axes : int list option, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, norm : Dct.norm, s : int list option}` |
| val | [`c06fk`](../sig/NAG_C06.md#val-c06fk) | `real Tensor.t * real Tensor.t -> real Tensor.t` |
| val | [`c06fl`](../sig/NAG_C06.md#val-c06fl) | `real Tensor.t * real Tensor.t -> real Tensor.t` |
| val | [`c06ha`](../sig/NAG_C06.md#val-c06ha) | `dct_opts1d -> real Tensor.t -> real Tensor.t` |
| val | [`c06hb`](../sig/NAG_C06.md#val-c06hb) | `dct_opts1d -> real Tensor.t -> real Tensor.t` |
| val | [`c06hc`](../sig/NAG_C06.md#val-c06hc) | `real Tensor.t -> real Tensor.t` |
| val | [`c06hd`](../sig/NAG_C06.md#val-c06hd) | `real Tensor.t -> real Tensor.t` |
| val | [`c06pa`](../sig/NAG_C06.md#val-c06pa) | `real Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`c06pb`](../sig/NAG_C06.md#val-c06pb) | `int option -> {im : real, re : real} Tensor.t -> real Tensor.t` |
| val | [`c06pc`](../sig/NAG_C06.md#val-c06pc) | `{forward : bool} -> {im : real, re : real} Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`c06pe`](../sig/NAG_C06.md#val-c06pe) | `opts1d -> real Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`c06pf`](../sig/NAG_C06.md#val-c06pf) | `{forward : bool, opts : opts1d} -> {im : real, re : real} Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`c06pq`](../sig/NAG_C06.md#val-c06pq) | `{forward : bool} -> {im : real, re : real} Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`c06pu`](../sig/NAG_C06.md#val-c06pu) | `{forward : bool, opts : optsNd} -> {im : real, re : real} Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`c06pv`](../sig/NAG_C06.md#val-c06pv) | `optsNd -> real Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`c06pw`](../sig/NAG_C06.md#val-c06pw) | `optsNd -> {im : real, re : real} Tensor.t -> real Tensor.t` |
| val | [`c06sa`](../sig/NAG_C06.md#val-c06sa) | `fgt_options -> {sources : real Tensor.t, targets : real Tensor.t, weights : real Tensor.t} -> real Tensor.t` |
| val | [`c06sb`](../sig/NAG_C06.md#val-c06sb) | `{h : real, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}} -> {sources : real Tensor.t, targets : real Tensor.t, weights : real Tensor.t} -> real Tensor.t` |
| val | [`nag_circular_convolution`](../sig/NAG_C06.md#val-nag_circular_convolution) | `real Tensor.t * real Tensor.t -> real Tensor.t` |
| val | [`nag_circular_correlation`](../sig/NAG_C06.md#val-nag_circular_correlation) | `real Tensor.t * real Tensor.t -> real Tensor.t` |
| val | [`nag_dct_1d`](../sig/NAG_C06.md#val-nag_dct_1d) | `dct_opts1d -> real Tensor.t -> real Tensor.t` |
| val | [`nag_dst_1d`](../sig/NAG_C06.md#val-nag_dst_1d) | `dct_opts1d -> real Tensor.t -> real Tensor.t` |
| val | [`nag_fast_gauss_transform`](../sig/NAG_C06.md#val-nag_fast_gauss_transform) | `fgt_options -> {sources : real Tensor.t, targets : real Tensor.t, weights : real Tensor.t} -> real Tensor.t` |
| val | [`nag_fast_gauss_transform_direct`](../sig/NAG_C06.md#val-nag_fast_gauss_transform_direct) | `{h : real, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}} -> {sources : real Tensor.t, targets : real Tensor.t, weights : real Tensor.t} -> real Tensor.t` |
| val | [`nag_fft_complex_1d`](../sig/NAG_C06.md#val-nag_fft_complex_1d) | `{forward : bool} -> {im : real, re : real} Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`nag_fft_complex_2d`](../sig/NAG_C06.md#val-nag_fft_complex_2d) | `{forward : bool} -> {im : real, re : real} Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`nag_fft_complex_multi_1d`](../sig/NAG_C06.md#val-nag_fft_complex_multi_1d) | `{forward : bool, opts : opts1d} -> {im : real, re : real} Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`nag_fft_complex_nd`](../sig/NAG_C06.md#val-nag_fft_complex_nd) | `{forward : bool, opts : optsNd} -> {im : real, re : real} Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`nag_fft_real_1d`](../sig/NAG_C06.md#val-nag_fft_real_1d) | `real Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`nag_fft_real_multi_1d`](../sig/NAG_C06.md#val-nag_fft_real_multi_1d) | `opts1d -> real Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`nag_fft_real_nd`](../sig/NAG_C06.md#val-nag_fft_real_nd) | `optsNd -> real Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`nag_ifft_hermitian_1d`](../sig/NAG_C06.md#val-nag_ifft_hermitian_1d) | `int option -> {im : real, re : real} Tensor.t -> real Tensor.t` |
| val | [`nag_ifft_real_nd`](../sig/NAG_C06.md#val-nag_ifft_real_nd) | `optsNd -> {im : real, re : real} Tensor.t -> real Tensor.t` |
| val | [`nag_qwave_dct`](../sig/NAG_C06.md#val-nag_qwave_dct) | `real Tensor.t -> real Tensor.t` |
| val | [`nag_qwave_dst`](../sig/NAG_C06.md#val-nag_qwave_dst) | `real Tensor.t -> real Tensor.t` |

---

<sub>Generated by runedoc from lib/compat/nag/sparsefft/nag\_c06.sml; do not edit.</sub>
