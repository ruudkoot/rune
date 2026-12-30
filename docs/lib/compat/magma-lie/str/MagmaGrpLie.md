# structure MagmaGrpLie

[Magma V2.30 Lie Theory and Reductive Groups Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaGrpLie**

|  |  |
| --- | --- |
| Signature | [`MAGMA_GRP_LIE`](../sig/MAGMA_GRP_LIE.md) |
| Status | required |
| Members | 29 |
| Tests | not listed |
| Source | [lib/compat/magma/lie/magma\_grp\_lie.sml](../../../../../lib/compat/magma/lie/magma_grp_lie.sml) |

## Synopsis

```sml
structure MagmaGrpLie :> MAGMA_GRP_LIE where type root_dtm = RootDatum.t and type weyl_grp = CoxeterGroup.t and type 'k grp = 'k GroupOfLieType.t and type 'k elt = 'k GroupOfLieType.elt and type ('g, 'k) grp_rep = ('g, 'k) GrpRep.t
```

Typed Magma V2.30 group of Lie type compatibility facade (`H113`:
[`MagmaGrpLie`](MagmaGrpLie.md)), dispatching directly to [`GroupOfLieType`](../sig/MAGMA_GRP_LIE.md#val-groupoflietype).

## Members

What each means is on [`MAGMA_GRP_LIE`](../sig/MAGMA_GRP_LIE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`bruhat_form`](../sig/MAGMA_GRP_LIE.md#type-bruhat_form) | `{h : 'a vector, u1 : {param : 'a, rootIdx : int} list, u2 : {param : 'a, rootIdx : int} list, w : int vector}` |
| type | [`budget`](../sig/MAGMA_GRP_LIE.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxKlLength : int, maxKmHeight : int, maxLieDim : int, maxPbwDegree : int, maxRoots : int, maxWeightDim : int, maxWeylOrder : int}` |
| type | [`elt`](../sig/MAGMA_GRP_LIE.md#type-elt) | `'a GroupOfLieType.elt` |
| type | [`grp`](../sig/MAGMA_GRP_LIE.md#type-grp) | `'a GroupOfLieType.t` |
| type | [`grp_rep`](../sig/MAGMA_GRP_LIE.md#type-grp_rep) | `('a, 'b) GrpRep.t` |
| type | [`root_dtm`](../sig/MAGMA_GRP_LIE.md#type-root_dtm) | `RootDatum.t` |
| type | [`weyl_grp`](../sig/MAGMA_GRP_LIE.md#type-weyl_grp) | `CoxeterGroup.t` |
| val | [`AdjointRepresentation`](../sig/MAGMA_GRP_LIE.md#val-adjointrepresentation) | `budget -> 'a GroupOfLieType.t -> ('a GroupOfLieType.elt, 'a) GrpRep.t` |
| val | [`BaseRing`](../sig/MAGMA_GRP_LIE.md#val-basering) | `'a GroupOfLieType.t -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}` |
| val | [`Bruhat`](../sig/MAGMA_GRP_LIE.md#val-bruhat) | `'a GroupOfLieType.t * 'a GroupOfLieType.elt -> 'a bruhat_form` |
| val | [`DefaultBudget`](../sig/MAGMA_GRP_LIE.md#val-defaultbudget) | `budget` |
| val | [`FactoredOrder`](../sig/MAGMA_GRP_LIE.md#val-factoredorder) | `'a GroupOfLieType.t * IntInf.int -> (IntInf.int * int) list` |
| val | [`FrobeniusMap`](../sig/MAGMA_GRP_LIE.md#val-frobeniusmap) | `'a GroupOfLieType.t * ('a -> 'a) -> {imageGensOpt : 'a GroupOfLieType.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a GroupOfLieType.elt list option, kind : MathMap.hom_kind, map : {applyOpt : 'a GroupOfLieType.elt -> 'a GroupOfLieType.elt option, codomainName : string, domainName : string, preimageOpt : ('a GroupOfLieType.elt -> 'a GroupOfLieType.elt option) option}}` |
| val | [`GraphAutomorphism`](../sig/MAGMA_GRP_LIE.md#val-graphautomorphism) | `'a GroupOfLieType.t * Perm.t -> {imageGensOpt : 'a GroupOfLieType.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a GroupOfLieType.elt list option, kind : MathMap.hom_kind, map : {applyOpt : 'a GroupOfLieType.elt -> 'a GroupOfLieType.elt option, codomainName : string, domainName : string, preimageOpt : ('a GroupOfLieType.elt -> 'a GroupOfLieType.elt option) option}}` |
| val | [`GroupOfLieType`](../sig/MAGMA_GRP_LIE.md#val-groupoflietype) | `budget -> RootDatum.t * {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a GroupOfLieType.t` |
| val | [`GroupOfLieTypeByName`](../sig/MAGMA_GRP_LIE.md#val-groupoflietypebyname) | `budget -> string * {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a GroupOfLieType.t` |
| val | [`GroupOfLieTypeFinite`](../sig/MAGMA_GRP_LIE.md#val-groupoflietypefinite) | `budget -> RootDatum.t * {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> 'a GroupOfLieType.t` |
| val | [`HighestWeightRepresentation`](../sig/MAGMA_GRP_LIE.md#val-highestweightrepresentation) | `budget -> 'a GroupOfLieType.t * IntInf.int vector -> (('a GroupOfLieType.elt, 'a) GrpRep.t, int) MathError.decision` |
| val | [`Identity`](../sig/MAGMA_GRP_LIE.md#val-identity) | `'a GroupOfLieType.t -> 'a GroupOfLieType.elt` |
| val | [`Inv`](../sig/MAGMA_GRP_LIE.md#val-inv) | `budget -> 'a GroupOfLieType.t * 'a GroupOfLieType.elt -> 'a GroupOfLieType.elt` |
| val | [`Mul`](../sig/MAGMA_GRP_LIE.md#val-mul) | `budget -> 'a GroupOfLieType.t * 'a GroupOfLieType.elt * 'a GroupOfLieType.elt -> 'a GroupOfLieType.elt` |
| val | [`Order`](../sig/MAGMA_GRP_LIE.md#val-order) | `'a GroupOfLieType.t * IntInf.int -> IntInf.int` |
| val | [`RootDatum`](../sig/MAGMA_GRP_LIE.md#val-rootdatum) | `'a GroupOfLieType.t -> RootDatum.t` |
| val | [`RootSubgroupElement`](../sig/MAGMA_GRP_LIE.md#val-rootsubgroupelement) | `'a GroupOfLieType.t * int * 'a -> 'a GroupOfLieType.elt` |
| val | [`StandardRepresentation`](../sig/MAGMA_GRP_LIE.md#val-standardrepresentation) | `budget -> 'a GroupOfLieType.t -> ('a GroupOfLieType.elt, 'a) GrpRep.t` |
| val | [`TorusElement`](../sig/MAGMA_GRP_LIE.md#val-toruselement) | `'a GroupOfLieType.t * 'a vector -> 'a GroupOfLieType.elt` |
| val | [`TwistedGroupOfLieType`](../sig/MAGMA_GRP_LIE.md#val-twistedgroupoflietype) | `budget -> RootDatum.t * {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * ('a -> 'a) * int -> 'a GroupOfLieType.t` |
| val | [`WeylElement`](../sig/MAGMA_GRP_LIE.md#val-weylelement) | `'a GroupOfLieType.t * int vector -> 'a GroupOfLieType.elt` |
| val | [`WeylGroup`](../sig/MAGMA_GRP_LIE.md#val-weylgroup) | `'a GroupOfLieType.t -> CoxeterGroup.t` |

---

<sub>Generated by runedoc from lib/compat/magma/lie/magma\_grp\_lie.sml; do not edit.</sub>
