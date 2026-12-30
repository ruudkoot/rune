# structure MagmaCodeZ4

[Magma V2.30 Discrete Mathematics, Linear Algebra, Lattices, Combinatorics, Coding Theory, and Optimization Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaCodeZ4**

|  |  |
| --- | --- |
| Signature | [`MAGMA_CODE_Z4`](../sig/MAGMA_CODE_Z4.md) |
| Status | required |
| Members | 41 |
| Tests | not listed |
| Source | [lib/compat/magma/discrete/magma\_code\_lp.sml](../../../../../lib/compat/magma/discrete/magma_code_lp.sml) |

## Synopsis

```sml
structure MagmaCodeZ4 :> MAGMA_CODE_Z4 where type code = Z4Code.t
```

Magma V2.30 typed Linear Codes over Z\_4 compatibility facade (`H169`).

## Members

What each means is on [`MAGMA_CODE_Z4`](../sig/MAGMA_CODE_Z4.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`aut_group`](../sig/MAGMA_CODE_Z4.md#type-aut_group) | `{generators : Perm.t list, orbits : int list list, order : IntInf.int}` |
| type | [`code`](../sig/MAGMA_CODE_Z4.md#type-code) | `Z4Code.t` |
| type | [`codeword`](../sig/MAGMA_CODE_Z4.md#type-codeword) | `int vector` |
| type | [`standard_form`](../sig/MAGMA_CODE_Z4.md#type-standard_form) | `{code : Z4Code.t, generator : IntMat.t, k1 : int, k2 : int, perm : Perm.t}` |
| type | [`swe_term`](../sig/MAGMA_CODE_Z4.md#type-swe_term) | `{count : IntInf.int, n0 : int, n13 : int, n2 : int}` |
| type | [`weight_dist`](../sig/MAGMA_CODE_Z4.md#type-weight_dist) | `(int * IntInf.int) list` |
| val | [`AutomorphismGroup`](../sig/MAGMA_CODE_Z4.md#val-automorphismgroup) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> Z4Code.t -> aut_group` |
| val | [`Cardinality`](../sig/MAGMA_CODE_Z4.md#val-cardinality) | `Z4Code.t -> IntInf.int` |
| val | [`Codewords`](../sig/MAGMA_CODE_Z4.md#val-codewords) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> Z4Code.t -> codeword list` |
| val | [`Dual`](../sig/MAGMA_CODE_Z4.md#val-dual) | `Z4Code.t -> Z4Code.t` |
| val | [`Equal`](../sig/MAGMA_CODE_Z4.md#val-equal) | `Z4Code.t * Z4Code.t -> bool` |
| val | [`EuclideanWeight`](../sig/MAGMA_CODE_Z4.md#val-euclideanweight) | `codeword -> int` |
| val | [`EuclideanWeightDistribution`](../sig/MAGMA_CODE_Z4.md#val-euclideanweightdistribution) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> Z4Code.t -> weight_dist` |
| val | [`FromParityCheck`](../sig/MAGMA_CODE_Z4.md#val-fromparitycheck) | `IntMat.t -> Z4Code.t` |
| val | [`GeneratorMatrix`](../sig/MAGMA_CODE_Z4.md#val-generatormatrix) | `Z4Code.t -> IntMat.t` |
| val | [`GrayInverse`](../sig/MAGMA_CODE_Z4.md#val-grayinverse) | `bool vector -> codeword` |
| val | [`GrayMap`](../sig/MAGMA_CODE_Z4.md#val-graymap) | `codeword -> bool vector` |
| val | [`GrayMapImage`](../sig/MAGMA_CODE_Z4.md#val-graymapimage) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> Z4Code.t -> bool vector list` |
| val | [`HadamardCodeZ4`](../sig/MAGMA_CODE_Z4.md#val-hadamardcodez4) | `int * int -> Z4Code.t` |
| val | [`HasLinearGrayMapImage`](../sig/MAGMA_CODE_Z4.md#val-haslineargraymapimage) | `Z4Code.t -> bool` |
| val | [`IsSelfDual`](../sig/MAGMA_CODE_Z4.md#val-isselfdual) | `Z4Code.t -> bool` |
| val | [`IsSelfOrthogonal`](../sig/MAGMA_CODE_Z4.md#val-isselforthogonal) | `Z4Code.t -> bool` |
| val | [`KerdockCode`](../sig/MAGMA_CODE_Z4.md#val-kerdockcode) | `int -> Z4Code.t` |
| val | [`LeeDistance`](../sig/MAGMA_CODE_Z4.md#val-leedistance) | `codeword * codeword -> int` |
| val | [`LeeWeight`](../sig/MAGMA_CODE_Z4.md#val-leeweight) | `codeword -> int` |
| val | [`LeeWeightDistribution`](../sig/MAGMA_CODE_Z4.md#val-leeweightdistribution) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> Z4Code.t -> weight_dist` |
| val | [`LeeWeightEnumerator`](../sig/MAGMA_CODE_Z4.md#val-leeweightenumerator) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> Z4Code.t -> IntPoly.t` |
| val | [`Length`](../sig/MAGMA_CODE_Z4.md#val-length) | `Z4Code.t -> int` |
| val | [`LinearCode`](../sig/MAGMA_CODE_Z4.md#val-linearcode) | `IntMat.t -> Z4Code.t` |
| val | [`MacWilliamsLee`](../sig/MAGMA_CODE_Z4.md#val-macwilliamslee) | `{card : IntInf.int, leeDist : weight_dist, length : int} -> weight_dist` |
| val | [`Member`](../sig/MAGMA_CODE_Z4.md#val-member) | `Z4Code.t * codeword -> bool` |
| val | [`MinimumEuclideanWeight`](../sig/MAGMA_CODE_Z4.md#val-minimumeuclideanweight) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> Z4Code.t -> int` |
| val | [`MinimumLeeWeight`](../sig/MAGMA_CODE_Z4.md#val-minimumleeweight) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> Z4Code.t -> int` |
| val | [`Octacode`](../sig/MAGMA_CODE_Z4.md#val-octacode) | `unit -> Z4Code.t` |
| val | [`ParityCheckMatrix`](../sig/MAGMA_CODE_Z4.md#val-paritycheckmatrix) | `Z4Code.t -> IntMat.t` |
| val | [`PermutationGroup`](../sig/MAGMA_CODE_Z4.md#val-permutationgroup) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> Z4Code.t -> aut_group` |
| val | [`PreparataCode`](../sig/MAGMA_CODE_Z4.md#val-preparatacode) | `int -> Z4Code.t` |
| val | [`ReedMullerCodeZ4`](../sig/MAGMA_CODE_Z4.md#val-reedmullercodez4) | `int * int -> Z4Code.t` |
| val | [`StandardForm`](../sig/MAGMA_CODE_Z4.md#val-standardform) | `Z4Code.t -> standard_form` |
| val | [`SymmetrizedWeightEnumerator`](../sig/MAGMA_CODE_Z4.md#val-symmetrizedweightenumerator) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> Z4Code.t -> swe_term list` |
| val | [`Z4Type`](../sig/MAGMA_CODE_Z4.md#val-z4type) | `Z4Code.t -> int * int` |

---

<sub>Generated by runedoc from lib/compat/magma/discrete/magma\_code\_lp.sml; do not edit.</sub>
