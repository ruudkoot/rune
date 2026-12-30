# structure GroupAlg

[Non-Commutative &amp; Finite-Dimensional Algebras](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **GroupAlg**

|  |  |
| --- | --- |
| Signature | [`GROUP_ALG`](../sig/GROUP_ALG.md) |
| Status | required |
| Members | 47 |
| Tests | not listed |
| Source | [lib/math/ncalg/group\_alg.sml](../../../../../lib/math/ncalg/group_alg.sml) |

## Synopsis

```sml
structure GroupAlg :> GROUP_ALG
```

## Members

What each means is on [`GROUP_ALG`](../sig/GROUP_ALG.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/GROUP_ALG.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxAlgDim : int, maxCliffordDim : int, maxGbDegree : int, maxGbOverlaps : int, maxGbPolys : int, maxGroupOrder : int, maxResolutionDeg : int}` |
| type | [`central_idempotent`](../sig/GROUP_ALG.md#type-central_idempotent) | `{classCoeffs : 'a vector, degree : int, idempotent : ('a, 'b) elt}` |
| type | [`conj_class`](../sig/GROUP_ALG.md#type-conj_class) | `{elements : 'a vector, rep : 'a, size : int}` |
| type | [`elt`](../sig/GROUP_ALG.md#type-elt) | *a type of its own* |
| datatype | [`rep_mode`](../sig/GROUP_ALG.md#type-rep_mode) | `VectorRep` &#124; `SparseRep` |
| type | [`t`](../sig/GROUP_ALG.md#type-t) | *a type of its own* |
| val | [`add`](../sig/GROUP_ALG.md#val-add) | `('a, 'b) t * ('a, 'b) elt * ('a, 'b) elt -> ('a, 'b) elt` |
| val | [`algebraCtx`](../sig/GROUP_ALG.md#val-algebractx) | `('a, 'b) t -> {dimOpt : int option, isAssociative : bool, isCommutative : bool, moduleCtx : {add : ('a, 'b) elt * ('a, 'b) elt -> ('a, 'b) elt, compare : ('a, 'b) elt * ('a, 'b) elt -> order, equal : ('a, 'b) elt * ('a, 'b) elt -> bool, isFree : bool, isZero : ('a, 'b) elt -> bool, name : string, neg : ('a, 'b) elt -> ('a, 'b) elt, rankOpt : int option, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}, scale : 'a * ('a, 'b) elt -> ('a, 'b) elt, sub : ('a, 'b) elt * ('a, 'b) elt -> ('a, 'b) elt, toString : ('a, 'b) elt -> string, zero : ('a, 'b) elt}, mul : ('a, 'b) elt * ('a, 'b) elt -> ('a, 'b) elt, oneOpt : ('a, 'b) elt option}` |
| val | [`augmentation`](../sig/GROUP_ALG.md#val-augmentation) | `('a, 'b) t * ('a, 'b) elt -> 'a` |
| val | [`augmentationIdealBasis`](../sig/GROUP_ALG.md#val-augmentationidealbasis) | `('a, 'b) t -> ('a, 'b) elt list` |
| val | [`centralIdempotentFromChar`](../sig/GROUP_ALG.md#val-centralidempotentfromchar) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> ('a, 'b) t * int * ('b -> 'a) -> ('a, 'b) elt` |
| val | [`centralPrimitiveIdempotents`](../sig/GROUP_ALG.md#val-centralprimitiveidempotents) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> ('a vector -> ('a vector * int) list) -> ('a, 'b) t -> ('a, 'b) central_idempotent list` |
| val | [`classMultiplicationMatrix`](../sig/GROUP_ALG.md#val-classmultiplicationmatrix) | `('a, 'b) t * int -> IntInf.int vector vector` |
| val | [`classSums`](../sig/GROUP_ALG.md#val-classsums) | `('a, 'b) t -> ('a, 'b) elt vector` |
| val | [`coeff`](../sig/GROUP_ALG.md#val-coeff) | `('a, 'b) t * ('a, 'b) elt * 'b -> 'a` |
| val | [`conjugacyClasses`](../sig/GROUP_ALG.md#val-conjugacyclasses) | `('a, 'b) t -> 'b conj_class vector` |
| val | [`equal`](../sig/GROUP_ALG.md#val-equal) | `('a, 'b) t * ('a, 'b) elt * ('a, 'b) elt -> bool` |
| val | [`fromGroupElt`](../sig/GROUP_ALG.md#val-fromgroupelt) | `('a, 'b) t * 'b -> ('a, 'b) elt` |
| val | [`fromGroupGenerators`](../sig/GROUP_ALG.md#val-fromgroupgenerators) | `budget -> {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} * {compare : 'b * 'b -> order, equal : 'b * 'b -> bool, identity : 'b, inv : 'b -> 'b, isAbelian : bool, isIdentity : 'b -> bool, mul : 'b * 'b -> 'b, name : string, orderOpt : IntInf.int option, pow : 'b * IntInf.int -> 'b, randomOpt : (Random.gen -> 'b * Random.gen) option, toString : 'b -> string} * 'b list -> (('a, 'b) t, 'b list) MathError.decision` |
| val | [`fromScalar`](../sig/GROUP_ALG.md#val-fromscalar) | `('a, 'b) t * 'a -> ('a, 'b) elt` |
| val | [`fromTerms`](../sig/GROUP_ALG.md#val-fromterms) | `('a, 'b) t * ('b * 'a) list -> ('a, 'b) elt` |
| val | [`fromVector`](../sig/GROUP_ALG.md#val-fromvector) | `('a, 'b) t * 'a vector -> ('a, 'b) elt` |
| val | [`groupCtx`](../sig/GROUP_ALG.md#val-groupctx) | `('a, 'b) t -> {compare : 'b * 'b -> order, equal : 'b * 'b -> bool, identity : 'b, inv : 'b -> 'b, isAbelian : bool, isIdentity : 'b -> bool, mul : 'b * 'b -> 'b, name : string, orderOpt : IntInf.int option, pow : 'b * IntInf.int -> 'b, randomOpt : (Random.gen -> 'b * Random.gen) option, toString : 'b -> string}` |
| val | [`groupElementsOpt`](../sig/GROUP_ALG.md#val-groupelementsopt) | `('a, 'b) t -> 'b vector option` |
| val | [`groupOrderOpt`](../sig/GROUP_ALG.md#val-grouporderopt) | `('a, 'b) t -> IntInf.int option` |
| val | [`involution`](../sig/GROUP_ALG.md#val-involution) | `('a, 'b) t * ('a, 'b) elt -> ('a, 'b) elt` |
| val | [`isSemisimple`](../sig/GROUP_ALG.md#val-issemisimple) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> ('a, 'b) t -> bool` |
| val | [`isZero`](../sig/GROUP_ALG.md#val-iszero) | `('a, 'b) t * ('a, 'b) elt -> bool` |
| val | [`mul`](../sig/GROUP_ALG.md#val-mul) | `('a, 'b) t * ('a, 'b) elt * ('a, 'b) elt -> ('a, 'b) elt` |
| val | [`neg`](../sig/GROUP_ALG.md#val-neg) | `('a, 'b) t * ('a, 'b) elt -> ('a, 'b) elt` |
| val | [`one`](../sig/GROUP_ALG.md#val-one) | `('a, 'b) t -> ('a, 'b) elt` |
| val | [`permGroupAlgebra`](../sig/GROUP_ALG.md#val-permgroupalgebra) | `budget -> {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} * Perm.t list -> ('a, Perm.t) t` |
| val | [`pow`](../sig/GROUP_ALG.md#val-pow) | `('a, 'b) t * ('a, 'b) elt * IntInf.int -> ('a, 'b) elt` |
| val | [`repMode`](../sig/GROUP_ALG.md#val-repmode) | `('a, 'b) t -> rep_mode` |
| val | [`rightMulMatrix`](../sig/GROUP_ALG.md#val-rightmulmatrix) | `('a, 'b) t * ('a, 'b) elt -> 'a vector vector` |
| val | [`ringCtx`](../sig/GROUP_ALG.md#val-ringctx) | `('a, 'b) t -> {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}` |
| val | [`scale`](../sig/GROUP_ALG.md#val-scale) | `('a, 'b) t * 'a * ('a, 'b) elt -> ('a, 'b) elt` |
| val | [`sparseGroupAlgebra`](../sig/GROUP_ALG.md#val-sparsegroupalgebra) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} * {compare : 'b * 'b -> order, equal : 'b * 'b -> bool, identity : 'b, inv : 'b -> 'b, isAbelian : bool, isIdentity : 'b -> bool, mul : 'b * 'b -> 'b, name : string, orderOpt : IntInf.int option, pow : 'b * IntInf.int -> 'b, randomOpt : (Random.gen -> 'b * Random.gen) option, toString : 'b -> string} -> ('a, 'b) t` |
| val | [`sub`](../sig/GROUP_ALG.md#val-sub) | `('a, 'b) t * ('a, 'b) elt * ('a, 'b) elt -> ('a, 'b) elt` |
| val | [`support`](../sig/GROUP_ALG.md#val-support) | `('a, 'b) t * ('a, 'b) elt -> 'b list` |
| val | [`toMulTables`](../sig/GROUP_ALG.md#val-tomultables) | `('a, 'b) t -> 'a vector vector vector` |
| val | [`toString`](../sig/GROUP_ALG.md#val-tostring) | `('a, 'b) t * ('a, 'b) elt -> string` |
| val | [`toTerms`](../sig/GROUP_ALG.md#val-toterms) | `('a, 'b) t * ('a, 'b) elt -> ('b * 'a) list` |
| val | [`toVectorOpt`](../sig/GROUP_ALG.md#val-tovectoropt) | `('a, 'b) t * ('a, 'b) elt -> 'a vector option` |
| val | [`trace`](../sig/GROUP_ALG.md#val-trace) | `('a, 'b) t * ('a, 'b) elt -> 'a` |
| val | [`vectorGroupAlgebra`](../sig/GROUP_ALG.md#val-vectorgroupalgebra) | `budget -> {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} * {compare : 'b * 'b -> order, equal : 'b * 'b -> bool, identity : 'b, inv : 'b -> 'b, isAbelian : bool, isIdentity : 'b -> bool, mul : 'b * 'b -> 'b, name : string, orderOpt : IntInf.int option, pow : 'b * IntInf.int -> 'b, randomOpt : (Random.gen -> 'b * Random.gen) option, toString : 'b -> string} * 'b vector -> ('a, 'b) t` |
| val | [`zero`](../sig/GROUP_ALG.md#val-zero) | `('a, 'b) t -> ('a, 'b) elt` |

---

<sub>Generated by runedoc from lib/math/ncalg/group\_alg.sml; do not edit.</sub>
