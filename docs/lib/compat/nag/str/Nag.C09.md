# structure Nag.C09

[NAG Mark 31.1 Compatibility Facade](../README.md) &rsaquo; [Structures](../structures.md) &rsaquo; **Nag.C09**

|  |  |
| --- | --- |
| Signatures | none: [`NAG`](../sig/NAG.md) specifies it inside [`Nag`](../str/Nag.md) |
| Status | required |
| Members | 60 |
| Tests | not listed |
| Source | [lib/compat/nag/nag.sml](../../../../../lib/compat/nag/nag.sml) |

## Members

The types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | `border_mode` | `Wavelet.border_mode` |
| type | `cwt_wavelet` | `Wavelet.cwt_wavelet` |
| type | `detail2` | `{cD : real Tensor.t, cH : real Tensor.t, cV : real Tensor.t}` |
| type | `detail3` | `{aad : 'a Tensor.t, ada : 'a Tensor.t, add : 'a Tensor.t, daa : 'a Tensor.t, dad : 'a Tensor.t, dda : 'a Tensor.t, ddd : 'a Tensor.t}` |
| type | `dwt2_coeffs` | `{cA : real Tensor.t, cD : real Tensor.t, cH : real Tensor.t, cV : real Tensor.t}` |
| type | `dwt3_coeffs` | `{aaa : 'a Tensor.t, aad : 'a Tensor.t, ada : 'a Tensor.t, add : 'a Tensor.t, daa : 'a Tensor.t, dad : 'a Tensor.t, dda : 'a Tensor.t, ddd : 'a Tensor.t}` |
| type | `entropy_kind` | `Wavelet.entropy_kind` |
| type | `family` | `Wavelet.family` |
| type | `filter_bank` | `{decHi : real vector, decLo : real vector, name : string, recHi : real vector, recLo : real vector}` |
| type | `wp2_tree` | `Wavelet.wp2_tree` |
| val | `c09aa` | `Wavelet.family -> filter_bank` |
| val | `c09ba` | `{dt : real, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, scales : real Tensor.t, wavelet : Wavelet.cwt_wavelet} -> real Tensor.t -> {coeffs : {im : real, re : real} Tensor.t, coi : real Tensor.t, frequencies : real Tensor.t}` |
| val | `c09ca` | `{limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, mode : Wavelet.border_mode, wavelet : Wavelet.family} -> real Tensor.t -> {cA : real Tensor.t, cD : real Tensor.t}` |
| val | `c09cb` | `{limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, mode : Wavelet.border_mode, wavelet : Wavelet.family} -> {cA : real Tensor.t option, cD : real Tensor.t option} -> real Tensor.t` |
| val | `c09cc` | `{level : int option, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, mode : Wavelet.border_mode, wavelet : Wavelet.family} -> real Tensor.t -> real Tensor.t list` |
| val | `c09cd` | `{limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, mode : Wavelet.border_mode, wavelet : Wavelet.family} -> real Tensor.t list -> real Tensor.t` |
| val | `c09da` | `{level : int option, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, wavelet : Wavelet.family} -> real Tensor.t -> {cA : real Tensor.t, details : real Tensor.t list}` |
| val | `c09db` | `{limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, wavelet : Wavelet.family} -> {cA : real Tensor.t, details : real Tensor.t list} -> real Tensor.t` |
| val | `c09ea` | `{limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, mode : Wavelet.border_mode, wavelet : Wavelet.family} -> real Tensor.t -> dwt2_coeffs` |
| val | `c09eb` | `{limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, mode : Wavelet.border_mode, wavelet : Wavelet.family} -> {cA : real Tensor.t option, cD : real Tensor.t option, cH : real Tensor.t option, cV : real Tensor.t option} -> real Tensor.t` |
| val | `c09ec` | `{level : int option, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, mode : Wavelet.border_mode, wavelet : Wavelet.family} -> real Tensor.t -> {cA : real Tensor.t, details : detail2 list}` |
| val | `c09ed` | `{limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, mode : Wavelet.border_mode, wavelet : Wavelet.family} -> {cA : real Tensor.t, details : detail2 list} -> real Tensor.t` |
| val | `c09ee` | `{level : int option, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, wavelet : Wavelet.family} -> real Tensor.t -> {cA : real Tensor.t, details : detail2 list}` |
| val | `c09ef` | `{limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, wavelet : Wavelet.family} -> {cA : real Tensor.t, details : detail2 list} -> real Tensor.t` |
| val | `c09fa` | `{limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, mode : Wavelet.border_mode, wavelet : Wavelet.family} -> 'a Tensor.t -> 'a dwt3_coeffs` |
| val | `c09fb` | `{limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, mode : Wavelet.border_mode, wavelet : Wavelet.family} -> {aaa : 'a Tensor.t option, aad : 'a Tensor.t option, ada : 'a Tensor.t option, add : 'a Tensor.t option, daa : 'a Tensor.t option, dad : 'a Tensor.t option, dda : 'a Tensor.t option, ddd : 'a Tensor.t option} -> 'a Tensor.t` |
| val | `c09fc` | `{level : int option, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, mode : Wavelet.border_mode, wavelet : Wavelet.family} -> 'a Tensor.t -> {aaa : 'a Tensor.t, details : 'a detail3 list}` |
| val | `c09fd` | `{limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, mode : Wavelet.border_mode, wavelet : Wavelet.family} -> {aaa : 'a Tensor.t, details : 'a detail3 list} -> 'a Tensor.t` |
| val | `c09ga` | `{limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, maxLevel : int option, mode : Wavelet.border_mode, wavelet : Wavelet.family} -> real Tensor.t -> Wavelet.wp2_tree` |
| val | `c09gb` | `Wavelet.wp2_tree -> real Tensor.t` |
| val | `c09gc` | `Wavelet.wp2_tree -> Wavelet.entropy_kind -> string list` |
| val | `c09ha` | `Int64.int Tensor.t -> {approx : Int64.int Tensor.t, detail : Int64.int Tensor.t}` |
| val | `c09hb` | `{approx : Int64.int Tensor.t, detail : Int64.int Tensor.t} -> Int64.int Tensor.t` |
| val | `c09hc` | `Int64.int Tensor.t -> {approx : Int64.int Tensor.t, detail : Int64.int Tensor.t}` |
| val | `c09hd` | `{approx : Int64.int Tensor.t, detail : Int64.int Tensor.t} -> Int64.int Tensor.t` |
| val | `nag_cwt_1d` | `{dt : real, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, scales : real Tensor.t, wavelet : Wavelet.cwt_wavelet} -> real Tensor.t -> {coeffs : {im : real, re : real} Tensor.t, coi : real Tensor.t, frequencies : real Tensor.t}` |
| val | `nag_dwt_1d` | `{limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, mode : Wavelet.border_mode, wavelet : Wavelet.family} -> real Tensor.t -> {cA : real Tensor.t, cD : real Tensor.t}` |
| val | `nag_dwt_2d` | `{limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, mode : Wavelet.border_mode, wavelet : Wavelet.family} -> real Tensor.t -> dwt2_coeffs` |
| val | `nag_dwt_3d` | `{limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, mode : Wavelet.border_mode, wavelet : Wavelet.family} -> 'a Tensor.t -> 'a dwt3_coeffs` |
| val | `nag_idwt_1d` | `{limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, mode : Wavelet.border_mode, wavelet : Wavelet.family} -> {cA : real Tensor.t option, cD : real Tensor.t option} -> real Tensor.t` |
| val | `nag_idwt_2d` | `{limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, mode : Wavelet.border_mode, wavelet : Wavelet.family} -> {cA : real Tensor.t option, cD : real Tensor.t option, cH : real Tensor.t option, cV : real Tensor.t option} -> real Tensor.t` |
| val | `nag_idwt_3d` | `{limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, mode : Wavelet.border_mode, wavelet : Wavelet.family} -> {aaa : 'a Tensor.t option, aad : 'a Tensor.t option, ada : 'a Tensor.t option, add : 'a Tensor.t option, daa : 'a Tensor.t option, dad : 'a Tensor.t option, dda : 'a Tensor.t option, ddd : 'a Tensor.t option} -> 'a Tensor.t` |
| val | `nag_imodwt_1d` | `{limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, wavelet : Wavelet.family} -> {cA : real Tensor.t, details : real Tensor.t list} -> real Tensor.t` |
| val | `nag_imodwt_2d` | `{limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, wavelet : Wavelet.family} -> {cA : real Tensor.t, details : detail2 list} -> real Tensor.t` |
| val | `nag_lifting_forward_53` | `Int64.int Tensor.t -> {approx : Int64.int Tensor.t, detail : Int64.int Tensor.t}` |
| val | `nag_lifting_forward_97` | `Int64.int Tensor.t -> {approx : Int64.int Tensor.t, detail : Int64.int Tensor.t}` |
| val | `nag_lifting_inverse_53` | `{approx : Int64.int Tensor.t, detail : Int64.int Tensor.t} -> Int64.int Tensor.t` |
| val | `nag_lifting_inverse_97` | `{approx : Int64.int Tensor.t, detail : Int64.int Tensor.t} -> Int64.int Tensor.t` |
| val | `nag_modwt_1d` | `{level : int option, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, wavelet : Wavelet.family} -> real Tensor.t -> {cA : real Tensor.t, details : real Tensor.t list}` |
| val | `nag_modwt_2d` | `{level : int option, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, wavelet : Wavelet.family} -> real Tensor.t -> {cA : real Tensor.t, details : detail2 list}` |
| val | `nag_wavedec_1d` | `{level : int option, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, mode : Wavelet.border_mode, wavelet : Wavelet.family} -> real Tensor.t -> real Tensor.t list` |
| val | `nag_wavedec_2d` | `{level : int option, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, mode : Wavelet.border_mode, wavelet : Wavelet.family} -> real Tensor.t -> {cA : real Tensor.t, details : detail2 list}` |
| val | `nag_wavedec_3d` | `{level : int option, limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, mode : Wavelet.border_mode, wavelet : Wavelet.family} -> 'a Tensor.t -> {aaa : 'a Tensor.t, details : 'a detail3 list}` |
| val | `nag_wavelet_filters` | `Wavelet.family -> filter_bank` |
| val | `nag_waverec_1d` | `{limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, mode : Wavelet.border_mode, wavelet : Wavelet.family} -> real Tensor.t list -> real Tensor.t` |
| val | `nag_waverec_2d` | `{limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, mode : Wavelet.border_mode, wavelet : Wavelet.family} -> {cA : real Tensor.t, details : detail2 list} -> real Tensor.t` |
| val | `nag_waverec_3d` | `{limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, mode : Wavelet.border_mode, wavelet : Wavelet.family} -> {aaa : 'a Tensor.t, details : 'a detail3 list} -> 'a Tensor.t` |
| val | `nag_wp_best_basis_2d` | `Wavelet.wp2_tree -> Wavelet.entropy_kind -> string list` |
| val | `nag_wpdec_2d` | `{limits : {maxElements : IntInf.int, maxNufftGrid : IntInf.int, maxPlanBytes : IntInf.int, maxRank : int, maxSegments : int, maxWaveletLevel : int}, maxLevel : int option, mode : Wavelet.border_mode, wavelet : Wavelet.family} -> real Tensor.t -> Wavelet.wp2_tree` |
| val | `nag_wprec_2d` | `Wavelet.wp2_tree -> real Tensor.t` |

---

<sub>Generated by runedoc from lib/compat/nag/nag.sml; do not edit.</sub>
