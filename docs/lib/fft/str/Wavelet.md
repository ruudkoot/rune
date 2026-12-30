# structure Wavelet

[Fast Fourier Transforms, Harmonic Analysis, NUFFT, and Wavelets](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **Wavelet**

|  |  |
| --- | --- |
| Signature | [`WAVELET`](../sig/WAVELET.md) |
| Status | required |
| Members | 64 |
| Tests | not listed |
| Source | [lib/fft/wavelet.sml](../../../../lib/fft/wavelet.sml) |

## Synopsis

```sml
structure Wavelet :> WAVELET
```

1-D and 2-D discrete, stationary, packet, and FFT-accelerated continuous
wavelet transforms, shrinkage denoising, and Torrence-Compo Cone-of-Influence.

## Members

What each means is on [`WAVELET`](../sig/WAVELET.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`border_mode`](../sig/WAVELET.md#type-border_mode) | `Zero` &#124; `Constant` &#124; `Symmetric` &#124; `Reflect` &#124; `Periodic` &#124; `Periodization` &#124; `Smooth` |
| datatype | [`coeff_part`](../sig/WAVELET.md#type-coeff_part) | `Approx` &#124; `Detail` |
| datatype | [`cwt_wavelet`](../sig/WAVELET.md#type-cwt_wavelet) | `Morlet` &#124; `ComplexMorlet` &#124; `Ricker` &#124; `Paul` &#124; `Dog` &#124; `Shannon` |
| type | [`detail2`](../sig/WAVELET.md#type-detail2) | `{cD : real Tensor.t, cH : real Tensor.t, cV : real Tensor.t}` |
| type | [`detail3`](../sig/WAVELET.md#type-detail3) | `{aad : 'a Tensor.t, ada : 'a Tensor.t, add : 'a Tensor.t, daa : 'a Tensor.t, dad : 'a Tensor.t, dda : 'a Tensor.t, ddd : 'a Tensor.t}` |
| type | [`dwt2_coeffs`](../sig/WAVELET.md#type-dwt2_coeffs) | `{cA : real Tensor.t, cD : real Tensor.t, cH : real Tensor.t, cV : real Tensor.t}` |
| type | [`dwt3_coeffs`](../sig/WAVELET.md#type-dwt3_coeffs) | `{aaa : 'a Tensor.t, aad : 'a Tensor.t, ada : 'a Tensor.t, add : 'a Tensor.t, daa : 'a Tensor.t, dad : 'a Tensor.t, dda : 'a Tensor.t, ddd : 'a Tensor.t}` |
| datatype | [`entropy_kind`](../sig/WAVELET.md#type-entropy_kind) | `ShannonEntropy` &#124; `LogEnergyEntropy` &#124; `ThresholdEntropy` &#124; `NormEntropy` |
| datatype | [`family`](../sig/WAVELET.md#type-family) | `Haar` &#124; `Db` &#124; `Sym` &#124; `Coif` &#124; `Bior` &#124; `Rbio` &#124; `Dmey` &#124; `Beylkin` &#124; `CustomBank` |
| type | [`filter_bank`](../sig/WAVELET.md#type-filter_bank) | `{decHi : real vector, decLo : real vector, name : string, recHi : real vector, recLo : real vector}` |
| datatype | [`threshold_mode`](../sig/WAVELET.md#type-threshold_mode) | `Soft` &#124; `Hard` |
| datatype | [`threshold_rule`](../sig/WAVELET.md#type-threshold_rule) | `VisuShrink` &#124; `BayesShrink` &#124; `SureShrink` &#124; `FixedThreshold` |
| type | [`wp2_tree`](../sig/WAVELET.md#type-wp2_tree) | *a type of its own* |
| type | [`wp_tree`](../sig/WAVELET.md#type-wp_tree) | *a type of its own* |
| val | [`coi`](../sig/WAVELET.md#val-coi) | `{dt : real, n : int, wavelet : cwt_wavelet} -> real Tensor.t` |
| val | [`cwt`](../sig/WAVELET.md#val-cwt) | `{dt : real, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, scales : real Tensor.t, wavelet : cwt_wavelet} -> real Tensor.t -> {coeffs : {im : real, re : real} Tensor.t, coi : real Tensor.t, frequencies : real Tensor.t}` |
| val | [`denoise1d`](../sig/WAVELET.md#val-denoise1d) | `{level : int option, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, mode : border_mode, rule : threshold_rule, threshMode : threshold_mode, wavelet : family} -> real Tensor.t -> real Tensor.t` |
| val | [`denoise2d`](../sig/WAVELET.md#val-denoise2d) | `{level : int option, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, mode : border_mode, rule : threshold_rule, threshMode : threshold_mode, wavelet : family} -> real Tensor.t -> real Tensor.t` |
| val | [`dwt`](../sig/WAVELET.md#val-dwt) | `{limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, mode : border_mode, wavelet : family} -> real Tensor.t -> {cA : real Tensor.t, cD : real Tensor.t}` |
| val | [`dwt2`](../sig/WAVELET.md#val-dwt2) | `{limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, mode : border_mode, wavelet : family} -> real Tensor.t -> dwt2_coeffs` |
| val | [`dwt3d`](../sig/WAVELET.md#val-dwt3d) | `{limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, mode : border_mode, wavelet : family} -> 'a Tensor.t -> 'a dwt3_coeffs` |
| val | [`dwtMaxLevel`](../sig/WAVELET.md#val-dwtmaxlevel) | `{dataLen : int, wavelet : family} -> int` |
| val | [`filterLength`](../sig/WAVELET.md#val-filterlength) | `family -> int` |
| val | [`filters`](../sig/WAVELET.md#val-filters) | `family -> filter_bank` |
| val | [`idwt`](../sig/WAVELET.md#val-idwt) | `{limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, mode : border_mode, wavelet : family} -> {cA : real Tensor.t option, cD : real Tensor.t option} -> real Tensor.t` |
| val | [`idwt2`](../sig/WAVELET.md#val-idwt2) | `{limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, mode : border_mode, wavelet : family} -> {cA : real Tensor.t option, cD : real Tensor.t option, cH : real Tensor.t option, cV : real Tensor.t option} -> real Tensor.t` |
| val | [`idwt3d`](../sig/WAVELET.md#val-idwt3d) | `{limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, mode : border_mode, wavelet : family} -> {aaa : 'a Tensor.t option, aad : 'a Tensor.t option, ada : 'a Tensor.t option, add : 'a Tensor.t option, daa : 'a Tensor.t option, dad : 'a Tensor.t option, dda : 'a Tensor.t option, ddd : 'a Tensor.t option} -> 'a Tensor.t` |
| val | [`imodwt1d`](../sig/WAVELET.md#val-imodwt1d) | `{limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, wavelet : family} -> {cA : real Tensor.t, details : real Tensor.t list} -> real Tensor.t` |
| val | [`imodwt2d`](../sig/WAVELET.md#val-imodwt2d) | `{limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, wavelet : family} -> {cA : real Tensor.t, details : detail2 list} -> real Tensor.t` |
| val | [`iswt`](../sig/WAVELET.md#val-iswt) | `{limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, wavelet : family} -> {cA : real Tensor.t, cD : real Tensor.t} list -> real Tensor.t` |
| val | [`iswt2`](../sig/WAVELET.md#val-iswt2) | `{limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, wavelet : family} -> dwt2_coeffs list -> real Tensor.t` |
| val | [`liftingForward53`](../sig/WAVELET.md#val-liftingforward53) | `Int64.int Tensor.t -> {approx : Int64.int Tensor.t, detail : Int64.int Tensor.t}` |
| val | [`liftingForward97`](../sig/WAVELET.md#val-liftingforward97) | `Int64.int Tensor.t -> {approx : Int64.int Tensor.t, detail : Int64.int Tensor.t}` |
| val | [`liftingForward97F64`](../sig/WAVELET.md#val-liftingforward97f64) | `real Tensor.t -> {approx : real Tensor.t, detail : real Tensor.t}` |
| val | [`liftingInverse53`](../sig/WAVELET.md#val-liftinginverse53) | `{approx : Int64.int Tensor.t, detail : Int64.int Tensor.t} -> Int64.int Tensor.t` |
| val | [`liftingInverse97`](../sig/WAVELET.md#val-liftinginverse97) | `{approx : Int64.int Tensor.t, detail : Int64.int Tensor.t} -> Int64.int Tensor.t` |
| val | [`liftingInverse97F64`](../sig/WAVELET.md#val-liftinginverse97f64) | `{approx : real Tensor.t, detail : real Tensor.t} -> real Tensor.t` |
| val | [`modwt1d`](../sig/WAVELET.md#val-modwt1d) | `{level : int option, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, wavelet : family} -> real Tensor.t -> {cA : real Tensor.t, details : real Tensor.t list}` |
| val | [`modwt2d`](../sig/WAVELET.md#val-modwt2d) | `{level : int option, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, wavelet : family} -> real Tensor.t -> {cA : real Tensor.t, details : detail2 list}` |
| val | [`scaleToFrequency`](../sig/WAVELET.md#val-scaletofrequency) | `{dt : real, scales : real Tensor.t, wavelet : cwt_wavelet} -> real Tensor.t` |
| val | [`swt`](../sig/WAVELET.md#val-swt) | `{level : int option, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, startLevel : int, wavelet : family} -> real Tensor.t -> {cA : real Tensor.t, cD : real Tensor.t} list` |
| val | [`swt2`](../sig/WAVELET.md#val-swt2) | `{level : int option, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, startLevel : int, wavelet : family} -> real Tensor.t -> dwt2_coeffs list` |
| val | [`threshold`](../sig/WAVELET.md#val-threshold) | `threshold_mode -> real -> real Tensor.t -> real Tensor.t` |
| val | [`upcoef`](../sig/WAVELET.md#val-upcoef) | `{level : int, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, part : coeff_part, take : int option, wavelet : family} -> real Tensor.t -> real Tensor.t` |
| val | [`wavedec`](../sig/WAVELET.md#val-wavedec) | `{level : int option, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, mode : border_mode, wavelet : family} -> real Tensor.t -> real Tensor.t list` |
| val | [`wavedec2`](../sig/WAVELET.md#val-wavedec2) | `{level : int option, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, mode : border_mode, wavelet : family} -> real Tensor.t -> {cA : real Tensor.t, details : detail2 list}` |
| val | [`wavedec3`](../sig/WAVELET.md#val-wavedec3) | `{level : int option, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, mode : border_mode, wavelet : family} -> 'a Tensor.t -> {aaa : 'a Tensor.t, details : 'a detail3 list}` |
| val | [`waverec`](../sig/WAVELET.md#val-waverec) | `{limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, mode : border_mode, wavelet : family} -> real Tensor.t list -> real Tensor.t` |
| val | [`waverec2`](../sig/WAVELET.md#val-waverec2) | `{limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, mode : border_mode, wavelet : family} -> {cA : real Tensor.t, details : detail2 list} -> real Tensor.t` |
| val | [`waverec3`](../sig/WAVELET.md#val-waverec3) | `{limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, mode : border_mode, wavelet : family} -> {aaa : 'a Tensor.t, details : 'a detail3 list} -> 'a Tensor.t` |
| val | [`wpBestBasis`](../sig/WAVELET.md#val-wpbestbasis) | `wp_tree -> entropy_kind -> string list` |
| val | [`wpBestBasis2`](../sig/WAVELET.md#val-wpbestbasis2) | `wp2_tree -> entropy_kind -> string list` |
| val | [`wpLevel`](../sig/WAVELET.md#val-wplevel) | `wp_tree -> int` |
| val | [`wpLevel2`](../sig/WAVELET.md#val-wplevel2) | `wp2_tree -> int` |
| val | [`wpNode`](../sig/WAVELET.md#val-wpnode) | `wp_tree -> string -> real Tensor.t` |
| val | [`wpNode2`](../sig/WAVELET.md#val-wpnode2) | `wp2_tree -> string -> real Tensor.t` |
| val | [`wpPaths`](../sig/WAVELET.md#val-wppaths) | `wp_tree -> int -> string list` |
| val | [`wpPaths2`](../sig/WAVELET.md#val-wppaths2) | `wp2_tree -> int -> string list` |
| val | [`wpReconstructFrom`](../sig/WAVELET.md#val-wpreconstructfrom) | `wp_tree -> (string * real Tensor.t) list -> real Tensor.t` |
| val | [`wpReconstructFrom2`](../sig/WAVELET.md#val-wpreconstructfrom2) | `wp2_tree -> (string * real Tensor.t) list -> real Tensor.t` |
| val | [`wpdec`](../sig/WAVELET.md#val-wpdec) | `{limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, maxLevel : int option, mode : border_mode, wavelet : family} -> real Tensor.t -> wp_tree` |
| val | [`wpdec2`](../sig/WAVELET.md#val-wpdec2) | `{limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, maxLevel : int option, mode : border_mode, wavelet : family} -> real Tensor.t -> wp2_tree` |
| val | [`wprec`](../sig/WAVELET.md#val-wprec) | `wp_tree -> real Tensor.t` |
| val | [`wprec2`](../sig/WAVELET.md#val-wprec2) | `wp2_tree -> real Tensor.t` |

---

<sub>Generated by runedoc from lib/fft/wavelet.sml; do not edit.</sub>
