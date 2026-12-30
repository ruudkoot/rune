# structure MagmaCodeRng

[Magma V2.30 Discrete Mathematics, Linear Algebra, Lattices, Combinatorics, Coding Theory, and Optimization Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaCodeRng**

|  |  |
| --- | --- |
| Signature | [`MAGMA_CODE_RNG`](../sig/MAGMA_CODE_RNG.md) |
| Status | required |
| Members | 36 |
| Tests | not listed |
| Source | [lib/compat/magma/discrete/magma\_code\_lp.sml](../../../../../lib/compat/magma/discrete/magma_code_lp.sml) |

## Synopsis

```sml
structure MagmaCodeRng :> MAGMA_CODE_RNG where type code = RingCode.t
```

Magma V2.30 typed Linear Codes over Finite Rings compatibility facade (`H168`).

## Members

What each means is on [`MAGMA_CODE_RNG`](../sig/MAGMA_CODE_RNG.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`code`](../sig/MAGMA_CODE_RNG.md#type-code) | `RingCode.t` |
| type | [`codeword`](../sig/MAGMA_CODE_RNG.md#type-codeword) | `RingCode.elem vector` |
| type | [`complete_weight_enum`](../sig/MAGMA_CODE_RNG.md#type-complete_weight_enum) | `{elements : codeword, terms : (int vector * IntInf.int) list}` |
| type | [`elem`](../sig/MAGMA_CODE_RNG.md#type-elem) | `RingCode.elem` |
| type | [`ring_kind`](../sig/MAGMA_CODE_RNG.md#type-ring_kind) | `RingCode.ring_kind` |
| type | [`weight_dist`](../sig/MAGMA_CODE_RNG.md#type-weight_dist) | `(int * IntInf.int) list` |
| val | [`AlphabetRing`](../sig/MAGMA_CODE_RNG.md#val-alphabetring) | `RingCode.t -> RingCode.ring_kind` |
| val | [`Cardinality`](../sig/MAGMA_CODE_RNG.md#val-cardinality) | `RingCode.t -> IntInf.int` |
| val | [`Codewords`](../sig/MAGMA_CODE_RNG.md#val-codewords) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> RingCode.t -> codeword list` |
| val | [`CompleteWeightEnumerator`](../sig/MAGMA_CODE_RNG.md#val-completeweightenumerator) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> RingCode.t -> complete_weight_enum` |
| val | [`Dual`](../sig/MAGMA_CODE_RNG.md#val-dual) | `RingCode.t -> RingCode.t` |
| val | [`Equal`](../sig/MAGMA_CODE_RNG.md#val-equal) | `RingCode.t * RingCode.t -> bool` |
| val | [`EuclideanWeight`](../sig/MAGMA_CODE_RNG.md#val-euclideanweight) | `RingCode.ring_kind * codeword -> int` |
| val | [`EuclideanWeightDistribution`](../sig/MAGMA_CODE_RNG.md#val-euclideanweightdistribution) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> RingCode.t -> weight_dist` |
| val | [`FromParityCheckGR`](../sig/MAGMA_CODE_RNG.md#val-fromparitycheckgr) | `GaloisRing.ring * GaloisRing.elt vector vector -> RingCode.t` |
| val | [`FromParityCheckZn`](../sig/MAGMA_CODE_RNG.md#val-fromparitycheckzn) | `Zn.ring * IntMat.t -> RingCode.t` |
| val | [`GeneratorMatrix`](../sig/MAGMA_CODE_RNG.md#val-generatormatrix) | `RingCode.t -> codeword vector` |
| val | [`HammingWeight`](../sig/MAGMA_CODE_RNG.md#val-hammingweight) | `codeword -> int` |
| val | [`IsSelfDual`](../sig/MAGMA_CODE_RNG.md#val-isselfdual) | `RingCode.t -> bool` |
| val | [`IsSelfOrthogonal`](../sig/MAGMA_CODE_RNG.md#val-isselforthogonal) | `RingCode.t -> bool` |
| val | [`IsSubcode`](../sig/MAGMA_CODE_RNG.md#val-issubcode) | `RingCode.t * RingCode.t -> bool` |
| val | [`LeeWeight`](../sig/MAGMA_CODE_RNG.md#val-leeweight) | `RingCode.ring_kind * codeword -> int` |
| val | [`LeeWeightDistribution`](../sig/MAGMA_CODE_RNG.md#val-leeweightdistribution) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> RingCode.t -> weight_dist` |
| val | [`Length`](../sig/MAGMA_CODE_RNG.md#val-length) | `RingCode.t -> int` |
| val | [`LinearCodeGR`](../sig/MAGMA_CODE_RNG.md#val-linearcodegr) | `GaloisRing.ring * GaloisRing.elt vector vector -> RingCode.t` |
| val | [`LinearCodeZn`](../sig/MAGMA_CODE_RNG.md#val-linearcodezn) | `Zn.ring * IntMat.t -> RingCode.t` |
| val | [`MacWilliamsTransform`](../sig/MAGMA_CODE_RNG.md#val-macwilliamstransform) | `{card : IntInf.int, length : int, ringOrder : IntInf.int, weightDist : weight_dist} -> weight_dist` |
| val | [`Member`](../sig/MAGMA_CODE_RNG.md#val-member) | `RingCode.t * codeword -> bool` |
| val | [`MinimumEuclideanWeight`](../sig/MAGMA_CODE_RNG.md#val-minimumeuclideanweight) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> RingCode.t -> int` |
| val | [`MinimumLeeWeight`](../sig/MAGMA_CODE_RNG.md#val-minimumleeweight) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> RingCode.t -> int` |
| val | [`MinimumWeight`](../sig/MAGMA_CODE_RNG.md#val-minimumweight) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> RingCode.t -> int` |
| val | [`NumberOfGenerators`](../sig/MAGMA_CODE_RNG.md#val-numberofgenerators) | `RingCode.t -> int` |
| val | [`ParityCheckMatrix`](../sig/MAGMA_CODE_RNG.md#val-paritycheckmatrix) | `RingCode.t -> codeword vector` |
| val | [`RingOrder`](../sig/MAGMA_CODE_RNG.md#val-ringorder) | `RingCode.t -> IntInf.int` |
| val | [`VerifyMacWilliamsComplete`](../sig/MAGMA_CODE_RNG.md#val-verifymacwilliamscomplete) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> RingCode.t * RingCode.t -> bool` |
| val | [`WeightDistribution`](../sig/MAGMA_CODE_RNG.md#val-weightdistribution) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> RingCode.t -> weight_dist` |

---

<sub>Generated by runedoc from lib/compat/magma/discrete/magma\_code\_lp.sml; do not edit.</sub>
