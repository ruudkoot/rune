# structure MagmaAlgMat

[Magma V2.30 Algebra Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaAlgMat**

|  |  |
| --- | --- |
| Signature | [`MAGMA_ALG_MAT`](../sig/MAGMA_ALG_MAT.md) |
| Status | required |
| Members | 18 |
| Tests | not listed |
| Source | [lib/compat/magma/alg/magma\_alg\_mat.sml](../../../../../lib/compat/magma/alg/magma_alg_mat.sml) |

## Synopsis

```sml
structure MagmaAlgMat :> MAGMA_ALG_MAT where type 'k alg = 'k MatAlg.t
```

Typed Magma V2.30 matrix algebra compatibility facade (`H92`: `AlgMat`),
dispatching directly to [`MatAlg`](../../../math/ncalg/str/MatAlg.md).

## Members

What each means is on [`MAGMA_ALG_MAT`](../sig/MAGMA_ALG_MAT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`alg`](../sig/MAGMA_ALG_MAT.md#type-alg) | `'a MatAlg.t` |
| type | [`budget`](../sig/MAGMA_ALG_MAT.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxAlgDim : int, maxCliffordDim : int, maxGbDegree : int, maxGbOverlaps : int, maxGbPolys : int, maxGroupOrder : int, maxResolutionDeg : int}` |
| type | [`wedderburn_block`](../sig/MAGMA_ALG_MAT.md#type-wedderburn_block) | `{basis : 'a vector vector vector, dim : int, fieldDeg : int, idempotent : 'a vector vector, matrixDeg : int}` |
| type | [`wedderburn_decomp`](../sig/MAGMA_ALG_MAT.md#type-wedderburn_decomp) | `{blocks : 'a wedderburn_block list, isSemisimple : bool, radicalBasis : 'a vector vector vector}` |
| val | [`Basis`](../sig/MAGMA_ALG_MAT.md#val-basis) | `'a MatAlg.t -> 'a vector vector vector` |
| val | [`CentralIdempotents`](../sig/MAGMA_ALG_MAT.md#val-centralidempotents) | `budget -> ('a vector -> ('a vector * int) list) -> 'a MatAlg.t -> 'a vector vector list` |
| val | [`Centralizer`](../sig/MAGMA_ALG_MAT.md#val-centralizer) | `budget -> 'a MatAlg.t -> 'a MatAlg.t` |
| val | [`Centre`](../sig/MAGMA_ALG_MAT.md#val-centre) | `budget -> 'a MatAlg.t -> 'a MatAlg.t` |
| val | [`CharacteristicPolynomial`](../sig/MAGMA_ALG_MAT.md#val-characteristicpolynomial) | `'a MatAlg.t * 'a vector vector -> 'a vector` |
| val | [`Degree`](../sig/MAGMA_ALG_MAT.md#val-degree) | `'a MatAlg.t -> int` |
| val | [`Dimension`](../sig/MAGMA_ALG_MAT.md#val-dimension) | `'a MatAlg.t -> int` |
| val | [`IsMember`](../sig/MAGMA_ALG_MAT.md#val-ismember) | `'a vector vector * 'a MatAlg.t -> bool` |
| val | [`JacobsonRadical`](../sig/MAGMA_ALG_MAT.md#val-jacobsonradical) | `budget -> 'a MatAlg.t -> 'a vector vector vector` |
| val | [`MatrixAlgebra`](../sig/MAGMA_ALG_MAT.md#val-matrixalgebra) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int -> 'a MatAlg.t` |
| val | [`MatrixSubalgebra`](../sig/MAGMA_ALG_MAT.md#val-matrixsubalgebra) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int * 'a vector vector list -> 'a MatAlg.t` |
| val | [`MinimalPolynomial`](../sig/MAGMA_ALG_MAT.md#val-minimalpolynomial) | `'a MatAlg.t * 'a vector vector -> 'a vector` |
| val | [`PrimitiveIdempotentsFinite`](../sig/MAGMA_ALG_MAT.md#val-primitiveidempotentsfinite) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> Random.gen * 'a MatAlg.t -> 'a vector vector list * Random.gen` |
| val | [`WedderburnDecompositionFinite`](../sig/MAGMA_ALG_MAT.md#val-wedderburndecompositionfinite) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> Random.gen * 'a MatAlg.t -> 'a wedderburn_decomp * Random.gen` |

---

<sub>Generated by runedoc from lib/compat/magma/alg/magma\_alg\_mat.sml; do not edit.</sub>
