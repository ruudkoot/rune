# structure Z4Code

[Coding Theory](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **Z4Code**

|  |  |
| --- | --- |
| Signature | [`Z4_CODE`](../sig/Z4_CODE.md) |
| Status | required |
| Members | 41 |
| Tests | not listed |
| Source | [lib/math/code/z4\_code.sml](../../../../../lib/math/code/z4_code.sml) |

## Synopsis

```sml
structure Z4Code :> Z4_CODE
```

Linear codes over `Z_4 = Z/4Z`: type `(k1, k2)` standard form, dual codes,
exact Gray map isometry `Z_4^n -> F_2^(2n)`, Lee/Euclidean/symmetrized
weight enumerators, Octacode (Nordstrom-Robinson), Kerdock, Preparata,
`Z_4`\-Reed-Muller, and `Z_4`\-Hadamard constructions, and nauty automorphism
groups (Magma V2.30 Chapter `H169`).

## Members

What each means is on [`Z4_CODE`](../sig/Z4_CODE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`aut_group`](../sig/Z4_CODE.md#type-aut_group) | `{generators : Perm.t list, orbits : int list list, order : IntInf.int}` |
| type | [`codeword`](../sig/Z4_CODE.md#type-codeword) | `int vector` |
| type | [`standard_form`](../sig/Z4_CODE.md#type-standard_form) | `{code : t, generator : IntMat.t, k1 : int, k2 : int, perm : Perm.t}` |
| type | [`swe_term`](../sig/Z4_CODE.md#type-swe_term) | `{count : IntInf.int, n0 : int, n13 : int, n2 : int}` |
| type | [`t`](../sig/Z4_CODE.md#type-t) | *a type of its own* |
| type | [`weight_dist`](../sig/Z4_CODE.md#type-weight_dist) | `(int * IntInf.int) list` |
| val | [`cardinality`](../sig/Z4_CODE.md#val-cardinality) | `t -> IntInf.int` |
| val | [`codewords`](../sig/Z4_CODE.md#val-codewords) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> t -> codeword list` |
| val | [`dual`](../sig/Z4_CODE.md#val-dual) | `t -> t` |
| val | [`equal`](../sig/Z4_CODE.md#val-equal) | `t * t -> bool` |
| val | [`euclideanWeight`](../sig/Z4_CODE.md#val-euclideanweight) | `codeword -> int` |
| val | [`euclideanWeightDistribution`](../sig/Z4_CODE.md#val-euclideanweightdistribution) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> t -> weight_dist` |
| val | [`fromGeneratorMatrix`](../sig/Z4_CODE.md#val-fromgeneratormatrix) | `IntMat.t -> t` |
| val | [`fromParityCheckMatrix`](../sig/Z4_CODE.md#val-fromparitycheckmatrix) | `IntMat.t -> t` |
| val | [`generatorMatrix`](../sig/Z4_CODE.md#val-generatormatrix) | `t -> IntMat.t` |
| val | [`grayImage`](../sig/Z4_CODE.md#val-grayimage) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> t -> bool vector list` |
| val | [`grayInverse`](../sig/Z4_CODE.md#val-grayinverse) | `bool vector -> codeword` |
| val | [`grayMap`](../sig/Z4_CODE.md#val-graymap) | `codeword -> bool vector` |
| val | [`hadamardZ4`](../sig/Z4_CODE.md#val-hadamardz4) | `int * int -> t` |
| val | [`hasLinearGrayImage`](../sig/Z4_CODE.md#val-haslineargrayimage) | `t -> bool` |
| val | [`isSelfDual`](../sig/Z4_CODE.md#val-isselfdual) | `t -> bool` |
| val | [`isSelfOrthogonal`](../sig/Z4_CODE.md#val-isselforthogonal) | `t -> bool` |
| val | [`kerdockCode`](../sig/Z4_CODE.md#val-kerdockcode) | `int -> t` |
| val | [`leeDistance`](../sig/Z4_CODE.md#val-leedistance) | `codeword * codeword -> int` |
| val | [`leeWeight`](../sig/Z4_CODE.md#val-leeweight) | `codeword -> int` |
| val | [`leeWeightDistribution`](../sig/Z4_CODE.md#val-leeweightdistribution) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> t -> weight_dist` |
| val | [`leeWeightEnumerator`](../sig/Z4_CODE.md#val-leeweightenumerator) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> t -> IntPoly.t` |
| val | [`length`](../sig/Z4_CODE.md#val-length) | `t -> int` |
| val | [`macWilliamsLee`](../sig/Z4_CODE.md#val-macwilliamslee) | `{card : IntInf.int, leeDist : weight_dist, length : int} -> weight_dist` |
| val | [`member`](../sig/Z4_CODE.md#val-member) | `t * codeword -> bool` |
| val | [`minimumEuclideanWeight`](../sig/Z4_CODE.md#val-minimumeuclideanweight) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> t -> int` |
| val | [`minimumLeeWeight`](../sig/Z4_CODE.md#val-minimumleeweight) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> t -> int` |
| val | [`monomialAutomorphismGroup`](../sig/Z4_CODE.md#val-monomialautomorphismgroup) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> t -> aut_group` |
| val | [`octacode`](../sig/Z4_CODE.md#val-octacode) | `unit -> t` |
| val | [`parityCheckMatrix`](../sig/Z4_CODE.md#val-paritycheckmatrix) | `t -> IntMat.t` |
| val | [`permutationAutomorphismGroup`](../sig/Z4_CODE.md#val-permutationautomorphismgroup) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> t -> aut_group` |
| val | [`preparataCode`](../sig/Z4_CODE.md#val-preparatacode) | `int -> t` |
| val | [`reedMullerZ4`](../sig/Z4_CODE.md#val-reedmullerz4) | `int * int -> t` |
| val | [`standardForm`](../sig/Z4_CODE.md#val-standardform) | `t -> standard_form` |
| val | [`symmetrizedWeightEnumerator`](../sig/Z4_CODE.md#val-symmetrizedweightenumerator) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> t -> swe_term list` |
| val | [`z4Type`](../sig/Z4_CODE.md#val-z4type) | `t -> int * int` |

---

<sub>Generated by runedoc from lib/math/code/z4\_code.sml; do not edit.</sub>
