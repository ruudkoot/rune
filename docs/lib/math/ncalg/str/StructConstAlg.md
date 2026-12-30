# structure StructConstAlg

[Non-Commutative &amp; Finite-Dimensional Algebras](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **StructConstAlg**

|  |  |
| --- | --- |
| Signature | [`STRUCT_CONST_ALG`](../sig/STRUCT_CONST_ALG.md) |
| Status | required |
| Members | 47 |
| Tests | not listed |
| Source | [lib/math/ncalg/struct\_const\_alg.sml](../../../../../lib/math/ncalg/struct_const_alg.sml) |

## Synopsis

```sml
structure StructConstAlg :> STRUCT_CONST_ALG where type 'k gen_alg = 'k GenAlg.t
```

## Members

What each means is on [`STRUCT_CONST_ALG`](../sig/STRUCT_CONST_ALG.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/STRUCT_CONST_ALG.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxAlgDim : int, maxCliffordDim : int, maxGbDegree : int, maxGbOverlaps : int, maxGbPolys : int, maxGroupOrder : int, maxResolutionDeg : int}` |
| type | [`elt`](../sig/STRUCT_CONST_ALG.md#type-elt) | `'a vector` |
| type | [`gen_alg`](../sig/STRUCT_CONST_ALG.md#type-gen_alg) | `'a GenAlg.t` |
| type | [`peirce_decomp`](../sig/STRUCT_CONST_ALG.md#type-peirce_decomp) | `{a00 : 'a VecSpace.t, a01 : 'a VecSpace.t, a10 : 'a VecSpace.t, a11 : 'a VecSpace.t, idempotent : 'a vector, isComplete : bool}` |
| datatype | [`rep_kind`](../sig/STRUCT_CONST_ALG.md#type-rep_kind) | `DenseTable` &#124; `SparseTable` |
| type | [`sparse_entry`](../sig/STRUCT_CONST_ALG.md#type-sparse_entry) | `int * int * int * 'a` |
| type | [`t`](../sig/STRUCT_CONST_ALG.md#type-t) | *a type of its own* |
| val | [`add`](../sig/STRUCT_CONST_ALG.md#val-add) | `'a t * 'a vector * 'a vector -> 'a vector` |
| val | [`algebraCtx`](../sig/STRUCT_CONST_ALG.md#val-algebractx) | `'a t -> {dimOpt : int option, isAssociative : bool, isCommutative : bool, moduleCtx : {add : 'a vector * 'a vector -> 'a vector, compare : 'a vector * 'a vector -> order, equal : 'a vector * 'a vector -> bool, isFree : bool, isZero : 'a vector -> bool, name : string, neg : 'a vector -> 'a vector, rankOpt : int option, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}, scale : 'a * 'a vector -> 'a vector, sub : 'a vector * 'a vector -> 'a vector, toString : 'a vector -> string, zero : 'a vector}, mul : 'a vector * 'a vector -> 'a vector, oneOpt : 'a vector option}` |
| val | [`basisElt`](../sig/STRUCT_CONST_ALG.md#val-basiselt) | `'a t * int -> 'a vector` |
| val | [`changeBasis`](../sig/STRUCT_CONST_ALG.md#val-changebasis) | `'a t * 'a vector vector -> 'a t` |
| val | [`charPoly`](../sig/STRUCT_CONST_ALG.md#val-charpoly) | `'a t * 'a vector -> 'a vector` |
| val | [`dim`](../sig/STRUCT_CONST_ALG.md#val-dim) | `'a t -> int` |
| val | [`directSum`](../sig/STRUCT_CONST_ALG.md#val-directsum) | `'a t * 'a t -> 'a t` |
| val | [`directSumDecomposition`](../sig/STRUCT_CONST_ALG.md#val-directsumdecomposition) | `('a vector -> ('a vector * int) list) -> 'a t -> {basisMatrices : 'a vector vector list, summands : 'a t list}` |
| val | [`field`](../sig/STRUCT_CONST_ALG.md#val-field) | `'a t -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}` |
| val | [`fromDense`](../sig/STRUCT_CONST_ALG.md#val-fromdense) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a vector vector vector -> 'a t` |
| val | [`fromGenAlg`](../sig/STRUCT_CONST_ALG.md#val-fromgenalg) | `'a GenAlg.t -> 'a t` |
| val | [`fromSparse`](../sig/STRUCT_CONST_ALG.md#val-fromsparse) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int * 'a sparse_entry list -> 'a t` |
| val | [`fromTabulate`](../sig/STRUCT_CONST_ALG.md#val-fromtabulate) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int * (int * int -> 'a vector) -> 'a t` |
| val | [`homFromImages`](../sig/STRUCT_CONST_ALG.md#val-homfromimages) | `'a t * 'a t * 'a vector list -> {imageGensOpt : 'a vector list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a vector list option, kind : MathMap.hom_kind, map : {applyOpt : 'a vector -> 'a vector option, codomainName : string, domainName : string, preimageOpt : ('a vector -> 'a vector option) option}}` |
| val | [`isAlgebraHom`](../sig/STRUCT_CONST_ALG.md#val-isalgebrahom) | `'a t * 'a t * 'a vector vector -> bool` |
| val | [`isAlternative`](../sig/STRUCT_CONST_ALG.md#val-isalternative) | `'a t -> bool` |
| val | [`isAnticommutative`](../sig/STRUCT_CONST_ALG.md#val-isanticommutative) | `'a t -> bool` |
| val | [`isAssociative`](../sig/STRUCT_CONST_ALG.md#val-isassociative) | `'a t -> bool` |
| val | [`isCommutative`](../sig/STRUCT_CONST_ALG.md#val-iscommutative) | `'a t -> bool` |
| val | [`isJordan`](../sig/STRUCT_CONST_ALG.md#val-isjordan) | `'a t -> bool` |
| val | [`isLie`](../sig/STRUCT_CONST_ALG.md#val-islie) | `'a t -> bool` |
| val | [`isNilpotent`](../sig/STRUCT_CONST_ALG.md#val-isnilpotent) | `'a t -> bool` |
| val | [`isSolvable`](../sig/STRUCT_CONST_ALG.md#val-issolvable) | `'a t -> bool` |
| val | [`isUnital`](../sig/STRUCT_CONST_ALG.md#val-isunital) | `'a t -> bool` |
| val | [`leftMulMatrix`](../sig/STRUCT_CONST_ALG.md#val-leftmulmatrix) | `'a t * 'a vector -> 'a vector vector` |
| val | [`minPoly`](../sig/STRUCT_CONST_ALG.md#val-minpoly) | `'a t * 'a vector -> 'a vector` |
| val | [`mul`](../sig/STRUCT_CONST_ALG.md#val-mul) | `'a t * 'a vector * 'a vector -> 'a vector` |
| val | [`neg`](../sig/STRUCT_CONST_ALG.md#val-neg) | `'a t * 'a vector -> 'a vector` |
| val | [`oneOpt`](../sig/STRUCT_CONST_ALG.md#val-oneopt) | `'a t -> 'a vector option` |
| val | [`peirceDecomposition`](../sig/STRUCT_CONST_ALG.md#val-peircedecomposition) | `'a t * 'a vector -> 'a peirce_decomp` |
| val | [`pow`](../sig/STRUCT_CONST_ALG.md#val-pow) | `'a t * 'a vector * int -> 'a vector` |
| val | [`repKind`](../sig/STRUCT_CONST_ALG.md#val-repkind) | `'a t -> rep_kind` |
| val | [`rightMulMatrix`](../sig/STRUCT_CONST_ALG.md#val-rightmulmatrix) | `'a t * 'a vector -> 'a vector vector` |
| val | [`scale`](../sig/STRUCT_CONST_ALG.md#val-scale) | `'a t * 'a * 'a vector -> 'a vector` |
| val | [`sub`](../sig/STRUCT_CONST_ALG.md#val-sub) | `'a t * 'a vector * 'a vector -> 'a vector` |
| val | [`toDenseTable`](../sig/STRUCT_CONST_ALG.md#val-todensetable) | `'a t -> 'a vector vector vector` |
| val | [`toGenAlg`](../sig/STRUCT_CONST_ALG.md#val-togenalg) | `'a t -> 'a GenAlg.t` |
| val | [`toSparseEntries`](../sig/STRUCT_CONST_ALG.md#val-tosparseentries) | `'a t -> 'a sparse_entry list` |
| val | [`traceForm`](../sig/STRUCT_CONST_ALG.md#val-traceform) | `'a t -> 'a vector vector` |
| val | [`zero`](../sig/STRUCT_CONST_ALG.md#val-zero) | `'a t -> 'a vector` |

---

<sub>Generated by runedoc from lib/math/ncalg/struct\_const\_alg.sml; do not edit.</sub>
