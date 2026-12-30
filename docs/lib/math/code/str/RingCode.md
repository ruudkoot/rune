# structure RingCode

[Coding Theory](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **RingCode**

|  |  |
| --- | --- |
| Signature | [`RING_CODE`](../sig/RING_CODE.md) |
| Status | required |
| Members | 36 |
| Tests | not listed |
| Source | [lib/math/code/ring\_code.sml](../../../../../lib/math/code/ring_code.sml) |

## Synopsis

```sml
structure RingCode :> RING_CODE
```

Linear codes over finite integer residue rings [`Zn`](../../algebra/str/Zn.md) (`Z/mZ`) and finite
Galois rings [`GaloisRing`](../../algebra/str/GaloisRing.md) (`GR(p^k, r)`), with canonical row-Howell normal
forms, exact cardinalities, dual codes, Hamming/Lee/Euclidean weight
distributions, complete weight enumerators, and MacWilliams identities
(Magma V2.30 Chapter `H168`).

## Members

What each means is on [`RING_CODE`](../sig/RING_CODE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`codeword`](../sig/RING_CODE.md#type-codeword) | `elem vector` |
| type | [`complete_weight_enum`](../sig/RING_CODE.md#type-complete_weight_enum) | `{elements : codeword, terms : (int vector * IntInf.int) list}` |
| datatype | [`elem`](../sig/RING_CODE.md#type-elem) | `ZnElem` &#124; `GRElem` |
| datatype | [`ring_kind`](../sig/RING_CODE.md#type-ring_kind) | `OverZn` &#124; `OverGR` |
| type | [`t`](../sig/RING_CODE.md#type-t) | *a type of its own* |
| type | [`weight_dist`](../sig/RING_CODE.md#type-weight_dist) | `(int * IntInf.int) list` |
| val | [`cardinality`](../sig/RING_CODE.md#val-cardinality) | `t -> IntInf.int` |
| val | [`codewords`](../sig/RING_CODE.md#val-codewords) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> t -> codeword list` |
| val | [`completeWeightEnumerator`](../sig/RING_CODE.md#val-completeweightenumerator) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> t -> complete_weight_enum` |
| val | [`dual`](../sig/RING_CODE.md#val-dual) | `t -> t` |
| val | [`equal`](../sig/RING_CODE.md#val-equal) | `t * t -> bool` |
| val | [`euclideanWeight`](../sig/RING_CODE.md#val-euclideanweight) | `ring_kind * codeword -> int` |
| val | [`euclideanWeightDistribution`](../sig/RING_CODE.md#val-euclideanweightdistribution) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> t -> weight_dist` |
| val | [`fromGRMatrix`](../sig/RING_CODE.md#val-fromgrmatrix) | `GaloisRing.ring * GaloisRing.elt vector vector -> t` |
| val | [`fromParityCheckGR`](../sig/RING_CODE.md#val-fromparitycheckgr) | `GaloisRing.ring * GaloisRing.elt vector vector -> t` |
| val | [`fromParityCheckZn`](../sig/RING_CODE.md#val-fromparitycheckzn) | `Zn.ring * IntMat.t -> t` |
| val | [`fromZnMatrix`](../sig/RING_CODE.md#val-fromznmatrix) | `Zn.ring * IntMat.t -> t` |
| val | [`hammingWeight`](../sig/RING_CODE.md#val-hammingweight) | `codeword -> int` |
| val | [`hammingWeightDistribution`](../sig/RING_CODE.md#val-hammingweightdistribution) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> t -> weight_dist` |
| val | [`howellMatrix`](../sig/RING_CODE.md#val-howellmatrix) | `t -> codeword vector` |
| val | [`isSelfDual`](../sig/RING_CODE.md#val-isselfdual) | `t -> bool` |
| val | [`isSelfOrthogonal`](../sig/RING_CODE.md#val-isselforthogonal) | `t -> bool` |
| val | [`isSubcode`](../sig/RING_CODE.md#val-issubcode) | `t * t -> bool` |
| val | [`leeWeight`](../sig/RING_CODE.md#val-leeweight) | `ring_kind * codeword -> int` |
| val | [`leeWeightDistribution`](../sig/RING_CODE.md#val-leeweightdistribution) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> t -> weight_dist` |
| val | [`length`](../sig/RING_CODE.md#val-length) | `t -> int` |
| val | [`macWilliamsHamming`](../sig/RING_CODE.md#val-macwilliamshamming) | `{card : IntInf.int, length : int, ringOrder : IntInf.int, weightDist : weight_dist} -> weight_dist` |
| val | [`member`](../sig/RING_CODE.md#val-member) | `t * codeword -> bool` |
| val | [`minimumEuclideanWeight`](../sig/RING_CODE.md#val-minimumeuclideanweight) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> t -> int` |
| val | [`minimumHammingWeight`](../sig/RING_CODE.md#val-minimumhammingweight) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> t -> int` |
| val | [`minimumLeeWeight`](../sig/RING_CODE.md#val-minimumleeweight) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> t -> int` |
| val | [`numGenerators`](../sig/RING_CODE.md#val-numgenerators) | `t -> int` |
| val | [`parityCheckMatrix`](../sig/RING_CODE.md#val-paritycheckmatrix) | `t -> codeword vector` |
| val | [`ring`](../sig/RING_CODE.md#val-ring) | `t -> ring_kind` |
| val | [`ringOrder`](../sig/RING_CODE.md#val-ringorder) | `t -> IntInf.int` |
| val | [`verifyMacWilliamsComplete`](../sig/RING_CODE.md#val-verifymacwilliamscomplete) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> t * t -> bool` |

---

<sub>Generated by runedoc from lib/math/code/ring\_code.sml; do not edit.</sub>
