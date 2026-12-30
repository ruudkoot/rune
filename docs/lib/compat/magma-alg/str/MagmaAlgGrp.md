# structure MagmaAlgGrp

[Magma V2.30 Algebra Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaAlgGrp**

|  |  |
| --- | --- |
| Signature | [`MAGMA_ALG_GRP`](../sig/MAGMA_ALG_GRP.md) |
| Status | required |
| Members | 17 |
| Tests | not listed |
| Source | [lib/compat/magma/alg/magma\_alg\_grp.sml](../../../../../lib/compat/magma/alg/magma_alg_grp.sml) |

## Synopsis

```sml
structure MagmaAlgGrp :> MAGMA_ALG_GRP where type ('r, 'g) alg = ('r, 'g) GroupAlg.t and type ('r, 'g) elt = ('r, 'g) GroupAlg.elt
```

Typed Magma V2.30 group algebra compatibility facade (`H93`: `AlgGrp`),
dispatching directly to [`GroupAlg`](../../../math/ncalg/str/GroupAlg.md).

## Members

What each means is on [`MAGMA_ALG_GRP`](../sig/MAGMA_ALG_GRP.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`alg`](../sig/MAGMA_ALG_GRP.md#type-alg) | `('a, 'b) GroupAlg.t` |
| type | [`budget`](../sig/MAGMA_ALG_GRP.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxAlgDim : int, maxCliffordDim : int, maxGbDegree : int, maxGbOverlaps : int, maxGbPolys : int, maxGroupOrder : int, maxResolutionDeg : int}` |
| type | [`elt`](../sig/MAGMA_ALG_GRP.md#type-elt) | `('a, 'b) GroupAlg.elt` |
| val | [`Augmentation`](../sig/MAGMA_ALG_GRP.md#val-augmentation) | `('a, 'b) GroupAlg.t * ('a, 'b) GroupAlg.elt -> 'a` |
| val | [`AugmentationIdeal`](../sig/MAGMA_ALG_GRP.md#val-augmentationideal) | `('a, 'b) GroupAlg.t -> ('a, 'b) GroupAlg.elt list` |
| val | [`CentralIdempotents`](../sig/MAGMA_ALG_GRP.md#val-centralidempotents) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> ('a vector -> ('a vector * int) list) -> ('a, 'b) GroupAlg.t -> ('a, 'b) GroupAlg.elt list` |
| val | [`CentreBasis`](../sig/MAGMA_ALG_GRP.md#val-centrebasis) | `('a, 'b) GroupAlg.t -> ('a, 'b) GroupAlg.elt vector` |
| val | [`FromTerms`](../sig/MAGMA_ALG_GRP.md#val-fromterms) | `('a, 'b) GroupAlg.t * ('b * 'a) list -> ('a, 'b) GroupAlg.elt` |
| val | [`GroupAlgebraPerm`](../sig/MAGMA_ALG_GRP.md#val-groupalgebraperm) | `budget -> {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} * Perm.t list -> ('a, Perm.t) GroupAlg.t` |
| val | [`GroupAlgebraTerms`](../sig/MAGMA_ALG_GRP.md#val-groupalgebraterms) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} * {compare : 'b * 'b -> order, equal : 'b * 'b -> bool, identity : 'b, inv : 'b -> 'b, isAbelian : bool, isIdentity : 'b -> bool, mul : 'b * 'b -> 'b, name : string, orderOpt : IntInf.int option, pow : 'b * IntInf.int -> 'b, randomOpt : (Random.gen -> 'b * Random.gen) option, toString : 'b -> string} -> ('a, 'b) GroupAlg.t` |
| val | [`GroupAlgebraVector`](../sig/MAGMA_ALG_GRP.md#val-groupalgebravector) | `budget -> {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} * {compare : 'b * 'b -> order, equal : 'b * 'b -> bool, identity : 'b, inv : 'b -> 'b, isAbelian : bool, isIdentity : 'b -> bool, mul : 'b * 'b -> 'b, name : string, orderOpt : IntInf.int option, pow : 'b * IntInf.int -> 'b, randomOpt : (Random.gen -> 'b * Random.gen) option, toString : 'b -> string} * 'b vector -> ('a, 'b) GroupAlg.t` |
| val | [`Involution`](../sig/MAGMA_ALG_GRP.md#val-involution) | `('a, 'b) GroupAlg.t * ('a, 'b) GroupAlg.elt -> ('a, 'b) GroupAlg.elt` |
| val | [`IsSemisimple`](../sig/MAGMA_ALG_GRP.md#val-issemisimple) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> ('a, 'b) GroupAlg.t -> bool` |
| val | [`Mul`](../sig/MAGMA_ALG_GRP.md#val-mul) | `('a, 'b) GroupAlg.t * ('a, 'b) GroupAlg.elt * ('a, 'b) GroupAlg.elt -> ('a, 'b) GroupAlg.elt` |
| val | [`Support`](../sig/MAGMA_ALG_GRP.md#val-support) | `('a, 'b) GroupAlg.t * ('a, 'b) GroupAlg.elt -> 'b list` |
| val | [`Terms`](../sig/MAGMA_ALG_GRP.md#val-terms) | `('a, 'b) GroupAlg.t * ('a, 'b) GroupAlg.elt -> ('b * 'a) list` |
| val | [`Trace`](../sig/MAGMA_ALG_GRP.md#val-trace) | `('a, 'b) GroupAlg.t * ('a, 'b) GroupAlg.elt -> 'a` |

---

<sub>Generated by runedoc from lib/compat/magma/alg/magma\_alg\_grp.sml; do not edit.</sub>
