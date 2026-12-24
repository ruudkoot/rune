# structure Harmonic

[Fast Fourier Transforms, Harmonic Analysis, Exact NTT, NUFFT, and Wavelets](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; [Structures](../structures.md) &rsaquo; **Harmonic**

|  |  |
| --- | --- |
| Signature | [`HARMONIC`](../sig/HARMONIC.md) |
| Status | required |
| Members | 35 |
| Tests | not listed |
| Source | [lib/fft/harmonic.sml](../../../../lib/fft/harmonic.sml) |

## Synopsis

```sml
structure Harmonic :> HARMONIC
```

Generalized harmonic transforms: Chirp-Z Transform ([`czt`](../sig/HARMONIC.md#val-czt), [`cztPlan`](../sig/HARMONIC.md#val-cztplan),
[`zoomFft`](../sig/HARMONIC.md#val-zoomfft)), Discrete Hartley Transform ([`dht`](../sig/HARMONIC.md#val-dht), [`idht`](../sig/HARMONIC.md#val-idht), [`dht2`](../sig/HARMONIC.md#val-dht2), [`dhtn`](../sig/HARMONIC.md#val-dhtn)),
Fast Walsh-Hadamard Transform ([`fwht`](../sig/HARMONIC.md#val-fwht), [`ifwht`](../sig/HARMONIC.md#val-ifwht), [`fwhtI64`](../sig/HARMONIC.md#val-fwhti64), [`fwhtIntInf`](../sig/HARMONIC.md#val-fwhtintinf)),
and Hamilton's FFTLog Fast Hankel Transform ([`fhtLog`](../sig/HARMONIC.md#val-fhtlog), [`ifhtLog`](../sig/HARMONIC.md#val-ifhtlog),
[`fhtOffset`](../sig/HARMONIC.md#val-fhtoffset)).

## Members

What each means is on [`HARMONIC`](../sig/HARMONIC.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`czt_opts`](../sig/HARMONIC.md#type-czt_opts) | `{a : {im : real, re : real}, axis : int, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, m : int option, w : {im : real, re : real} option}` |
| type | [`czt_plan`](../sig/HARMONIC.md#type-czt_plan) | *a type of its own* |
| type | [`fht_opts`](../sig/HARMONIC.md#type-fht_opts) | `{axis : int, bias : real, dln : real, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, mu : real, offset : real}` |
| datatype | [`fwht_order`](../sig/HARMONIC.md#type-fwht_order) | `Natural` &#124; `Sequency` &#124; `Dyadic` |
| type | [`zoom_opts`](../sig/HARMONIC.md#type-zoom_opts) | `{axis : int, endpoint : bool, f1 : real, f2 : real, fs : real, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, m : int option}` |
| val | [`czt`](../sig/HARMONIC.md#val-czt) | `czt_opts -> {im : real, re : real} Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`cztF64`](../sig/HARMONIC.md#val-cztf64) | `czt_opts -> real Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`cztPlan`](../sig/HARMONIC.md#val-cztplan) | `{a : {im : real, re : real}, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, m : int option, n : int, w : {im : real, re : real} option} -> czt_plan` |
| val | [`cztPlanInfo`](../sig/HARMONIC.md#val-cztplaninfo) | `czt_plan -> {a : {im : real, re : real}, fftLen : int, m : int, n : int, w : {im : real, re : real}}` |
| val | [`cztPoints`](../sig/HARMONIC.md#val-cztpoints) | `{a : {im : real, re : real}, m : int, w : {im : real, re : real} option} -> {im : real, re : real} Tensor.t` |
| val | [`defaultCztOpts`](../sig/HARMONIC.md#val-defaultcztopts) | `czt_opts` |
| val | [`defaultFhtOpts`](../sig/HARMONIC.md#val-defaultfhtopts) | `{dln : real, mu : real} -> fht_opts` |
| val | [`defaultZoomOpts`](../sig/HARMONIC.md#val-defaultzoomopts) | `zoom_opts` |
| val | [`dht`](../sig/HARMONIC.md#val-dht) | `real Tensor.t -> real Tensor.t` |
| val | [`dht2`](../sig/HARMONIC.md#val-dht2) | `real Tensor.t -> real Tensor.t` |
| val | [`dhtOpts`](../sig/HARMONIC.md#val-dhtopts) | `{axis : int, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, n : int option, norm : Dct.norm} -> real Tensor.t -> real Tensor.t` |
| val | [`dhtn`](../sig/HARMONIC.md#val-dhtn) | `{axes : int list option, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, norm : Dct.norm, s : int list option} -> real Tensor.t -> real Tensor.t` |
| val | [`execCztPlan`](../sig/HARMONIC.md#val-execcztplan) | `czt_plan -> {axis : int} -> {im : real, re : real} Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`execCztPlanF64`](../sig/HARMONIC.md#val-execcztplanf64) | `czt_plan -> {axis : int} -> real Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`fhtLog`](../sig/HARMONIC.md#val-fhtlog) | `fht_opts -> real Tensor.t -> real Tensor.t` |
| val | [`fhtOffset`](../sig/HARMONIC.md#val-fhtoffset) | `{bias : real, dln : real, initial : real, mu : real} -> real` |
| val | [`fwht`](../sig/HARMONIC.md#val-fwht) | `fwht_order -> real Tensor.t -> real Tensor.t` |
| val | [`fwhtI64`](../sig/HARMONIC.md#val-fwhti64) | `fwht_order -> Int64.int vector -> Int64.int vector` |
| val | [`fwhtIntInf`](../sig/HARMONIC.md#val-fwhtintinf) | `fwht_order -> IntInf.int vector -> IntInf.int vector` |
| val | [`fwhtOpts`](../sig/HARMONIC.md#val-fwhtopts) | `fwht_order -> {axis : int, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, n : int option, norm : Dct.norm} -> real Tensor.t -> real Tensor.t` |
| val | [`idht`](../sig/HARMONIC.md#val-idht) | `real Tensor.t -> real Tensor.t` |
| val | [`idht2`](../sig/HARMONIC.md#val-idht2) | `real Tensor.t -> real Tensor.t` |
| val | [`idhtOpts`](../sig/HARMONIC.md#val-idhtopts) | `{axis : int, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, n : int option, norm : Dct.norm} -> real Tensor.t -> real Tensor.t` |
| val | [`idhtn`](../sig/HARMONIC.md#val-idhtn) | `{axes : int list option, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, norm : Dct.norm, s : int list option} -> real Tensor.t -> real Tensor.t` |
| val | [`ifhtLog`](../sig/HARMONIC.md#val-ifhtlog) | `fht_opts -> real Tensor.t -> real Tensor.t` |
| val | [`ifwht`](../sig/HARMONIC.md#val-ifwht) | `fwht_order -> real Tensor.t -> real Tensor.t` |
| val | [`ifwhtOpts`](../sig/HARMONIC.md#val-ifwhtopts) | `fwht_order -> {axis : int, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, n : int option, norm : Dct.norm} -> real Tensor.t -> real Tensor.t` |
| val | [`zoomFft`](../sig/HARMONIC.md#val-zoomfft) | `zoom_opts -> {im : real, re : real} Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`zoomFftF64`](../sig/HARMONIC.md#val-zoomfftf64) | `zoom_opts -> real Tensor.t -> {im : real, re : real} Tensor.t` |
| val | [`zoomFftPoints`](../sig/HARMONIC.md#val-zoomfftpoints) | `{endpoint : bool, f1 : real, f2 : real, fs : real, m : int} -> {im : real, re : real} Tensor.t` |

---

<sub>Generated by runedoc from lib/fft/harmonic.sml; do not edit.</sub>
