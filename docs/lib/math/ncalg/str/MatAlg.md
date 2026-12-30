# structure MatAlg

[Non-Commutative &amp; Finite-Dimensional Algebras](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MatAlg**

|  |  |
| --- | --- |
| Signature | [`MAT_ALG`](../sig/MAT_ALG.md) |
| Status | required |
| Members | 44 |
| Tests | not listed |
| Source | [lib/math/ncalg/mat\_alg.sml](../../../../../lib/math/ncalg/mat_alg.sml) |

## Synopsis

```sml
structure MatAlg :> MAT_ALG
```

## Members

What each means is on [`MAT_ALG`](../sig/MAT_ALG.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/MAT_ALG.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxAlgDim : int, maxCliffordDim : int, maxGbDegree : int, maxGbOverlaps : int, maxGbPolys : int, maxGroupOrder : int, maxResolutionDeg : int}` |
| type | [`t`](../sig/MAT_ALG.md#type-t) | *a type of its own* |
| type | [`wedderburn_block`](../sig/MAT_ALG.md#type-wedderburn_block) | `{basis : 'a vector vector vector, dim : int, fieldDeg : int, idempotent : 'a vector vector, matrixDeg : int}` |
| type | [`wedderburn_decomp`](../sig/MAT_ALG.md#type-wedderburn_decomp) | `{blocks : 'a wedderburn_block list, isSemisimple : bool, radicalBasis : 'a vector vector vector}` |
| val | [`add`](../sig/MAT_ALG.md#val-add) | `'a t * 'a vector vector * 'a vector vector -> 'a vector vector` |
| val | [`algebraCtx`](../sig/MAT_ALG.md#val-algebractx) | `'a t -> {dimOpt : int option, isAssociative : bool, isCommutative : bool, moduleCtx : {add : 'a vector vector * 'a vector vector -> 'a vector vector, compare : 'a vector vector * 'a vector vector -> order, equal : 'a vector vector * 'a vector vector -> bool, isFree : bool, isZero : 'a vector vector -> bool, name : string, neg : 'a vector vector -> 'a vector vector, rankOpt : int option, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}, scale : 'a * 'a vector vector -> 'a vector vector, sub : 'a vector vector * 'a vector vector -> 'a vector vector, toString : 'a vector vector -> string, zero : 'a vector vector}, mul : 'a vector vector * 'a vector vector -> 'a vector vector, oneOpt : 'a vector vector option}` |
| val | [`basis`](../sig/MAT_ALG.md#val-basis) | `'a t -> 'a vector vector vector` |
| val | [`center`](../sig/MAT_ALG.md#val-center) | `budget -> 'a t -> 'a t` |
| val | [`centralPrimitiveIdempotents`](../sig/MAT_ALG.md#val-centralprimitiveidempotents) | `budget -> ('a vector -> ('a vector * int) list) -> 'a t -> 'a vector vector list` |
| val | [`centralPrimitiveIdempotentsFinite`](../sig/MAT_ALG.md#val-centralprimitiveidempotentsfinite) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> 'a t -> 'a vector vector list` |
| val | [`centralizer`](../sig/MAT_ALG.md#val-centralizer) | `budget -> 'a t -> 'a t` |
| val | [`centralizerOfMatrices`](../sig/MAT_ALG.md#val-centralizerofmatrices) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int * 'a vector vector list -> 'a t` |
| val | [`charPoly`](../sig/MAT_ALG.md#val-charpoly) | `'a t * 'a vector vector -> 'a vector` |
| val | [`coordinatesOpt`](../sig/MAT_ALG.md#val-coordinatesopt) | `'a t * 'a vector vector -> 'a vector option` |
| val | [`degree`](../sig/MAT_ALG.md#val-degree) | `'a t -> int` |
| val | [`det`](../sig/MAT_ALG.md#val-det) | `'a t * 'a vector vector -> 'a` |
| val | [`dim`](../sig/MAT_ALG.md#val-dim) | `'a t -> int` |
| val | [`evalPoly`](../sig/MAT_ALG.md#val-evalpoly) | `'a t * 'a vector * 'a vector vector -> 'a vector vector` |
| val | [`field`](../sig/MAT_ALG.md#val-field) | `'a t -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}` |
| val | [`fromGenerators`](../sig/MAT_ALG.md#val-fromgenerators) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int * 'a vector vector list -> 'a t` |
| val | [`fromGeneratorsNonUnital`](../sig/MAT_ALG.md#val-fromgeneratorsnonunital) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int * 'a vector vector list -> 'a t` |
| val | [`fullMatrixAlgebra`](../sig/MAT_ALG.md#val-fullmatrixalgebra) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int -> 'a t` |
| val | [`generators`](../sig/MAT_ALG.md#val-generators) | `'a t -> 'a vector vector list` |
| val | [`identity`](../sig/MAT_ALG.md#val-identity) | `'a t -> 'a vector vector` |
| val | [`invOpt`](../sig/MAT_ALG.md#val-invopt) | `'a t * 'a vector vector -> 'a vector vector option` |
| val | [`isCommutative`](../sig/MAT_ALG.md#val-iscommutative) | `'a t -> bool` |
| val | [`isSemisimple`](../sig/MAT_ALG.md#val-issemisimple) | `budget -> 'a t -> bool` |
| val | [`isSimple`](../sig/MAT_ALG.md#val-issimple) | `budget -> 'a t -> bool` |
| val | [`isUnit`](../sig/MAT_ALG.md#val-isunit) | `'a t * 'a vector vector -> bool` |
| val | [`jacobsonRadical`](../sig/MAT_ALG.md#val-jacobsonradical) | `budget -> 'a t -> 'a vector vector vector` |
| val | [`member`](../sig/MAT_ALG.md#val-member) | `'a t * 'a vector vector -> bool` |
| val | [`minPoly`](../sig/MAT_ALG.md#val-minpoly) | `'a t * 'a vector vector -> 'a vector` |
| val | [`mul`](../sig/MAT_ALG.md#val-mul) | `'a t * 'a vector vector * 'a vector vector -> 'a vector vector` |
| val | [`naturalAction`](../sig/MAT_ALG.md#val-naturalaction) | `'a t -> {dim : int, gens : 'a vector vector list}` |
| val | [`neg`](../sig/MAT_ALG.md#val-neg) | `'a t * 'a vector vector -> 'a vector vector` |
| val | [`pow`](../sig/MAT_ALG.md#val-pow) | `'a t * 'a vector vector * IntInf.int -> 'a vector vector` |
| val | [`primitiveIdempotentsFinite`](../sig/MAT_ALG.md#val-primitiveidempotentsfinite) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> Random.gen * 'a t -> 'a vector vector list * Random.gen` |
| val | [`scale`](../sig/MAT_ALG.md#val-scale) | `'a t * 'a * 'a vector vector -> 'a vector vector` |
| val | [`sub`](../sig/MAT_ALG.md#val-sub) | `'a t * 'a vector vector * 'a vector vector -> 'a vector vector` |
| val | [`subalgebra`](../sig/MAT_ALG.md#val-subalgebra) | `budget -> 'a t * 'a vector vector list -> 'a t` |
| val | [`toMulTables`](../sig/MAT_ALG.md#val-tomultables) | `'a t -> 'a vector vector vector` |
| val | [`trace`](../sig/MAT_ALG.md#val-trace) | `'a t * 'a vector vector -> 'a` |
| val | [`wedderburnDecompositionFinite`](../sig/MAT_ALG.md#val-wedderburndecompositionfinite) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> Random.gen * 'a t -> 'a wedderburn_decomp * Random.gen` |
| val | [`zero`](../sig/MAT_ALG.md#val-zero) | `'a t -> 'a vector vector` |

---

<sub>Generated by runedoc from lib/math/ncalg/mat\_alg.sml; do not edit.</sub>
