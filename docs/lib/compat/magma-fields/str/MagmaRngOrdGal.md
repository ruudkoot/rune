# structure MagmaRngOrdGal

[Magma V2.30 Fields, Local Rings, and Function Fields Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaRngOrdGal**

|  |  |
| --- | --- |
| Signature | [`MAGMA_RNG_ORD_GAL`](../sig/MAGMA_RNG_ORD_GAL.md) |
| Status | required |
| Members | 23 |
| Tests | not listed |
| Source | [lib/compat/magma/fields/magma\_rng\_ord.sml](../../../../../lib/compat/magma/fields/magma_rng_ord.sml) |

## Synopsis

```sml
structure MagmaRngOrdGal :> MAGMA_RNG_ORD_GAL where type gal_data = GaloisFk.t
```

Magma V2.30 typed Galois Groups and Automorphisms compatibility facade (`H40`).

## Members

What each means is on [`MAGMA_RNG_ORD_GAL`](../sig/MAGMA_RNG_ORD_GAL.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/MAGMA_RNG_ORD_GAL.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBacktrackNodes : int, maxCompTreeDepth : int, maxCosets : int, maxFsaStates : int, maxRewriteRules : int, maxSubgroups : int}` |
| type | [`funfield_galois_result`](../sig/MAGMA_RNG_ORD_GAL.md#type-funfield_galois_result) | `{basePoint : IntInf.int, degree : int, group : PermGroup.t, name : string, order : IntInf.int, transitiveId : (int * int) option}` |
| type | [`gal_data`](../sig/MAGMA_RNG_ORD_GAL.md#type-gal_data) | `GaloisFk.t` |
| type | [`nf_galois_result`](../sig/MAGMA_RNG_ORD_GAL.md#type-nf_galois_result) | `{degree : int, frobenius : Perm.t, group : PermGroup.t, name : string, order : IntInf.int, transitiveId : (int * int) option}` |
| type | [`subfield_entry`](../sig/MAGMA_RNG_ORD_GAL.md#type-subfield_entry) | `{blockSystem : int list list, degree : int, embedding : RatPoly.t, fixingSubgroup : PermGroup.t, poly : IntPoly.t}` |
| val | [`Automorphisms`](../sig/MAGMA_RNG_ORD_GAL.md#val-automorphisms) | `Nf.t -> {backward : {imageGensOpt : Nf.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : Nf.elt list option, kind : MathMap.hom_kind, map : {applyOpt : Nf.elt -> Nf.elt option, codomainName : string, domainName : string, preimageOpt : (Nf.elt -> Nf.elt option) option}}, forward : {imageGensOpt : Nf.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : Nf.elt list option, kind : MathMap.hom_kind, map : {applyOpt : Nf.elt -> Nf.elt option, codomainName : string, domainName : string, preimageOpt : (Nf.elt -> Nf.elt option) option}}} list` |
| val | [`DefaultBudget`](../sig/MAGMA_RNG_ORD_GAL.md#val-defaultbudget) | `budget` |
| val | [`FrobeniusPermutation`](../sig/MAGMA_RNG_ORD_GAL.md#val-frobeniuspermutation) | `GaloisFk.t -> Perm.t` |
| val | [`GaloisGroup`](../sig/MAGMA_RNG_ORD_GAL.md#val-galoisgroup) | `budget -> IntPoly.t -> PermGroup.t * PadicExt.elt vector * GaloisFk.t` |
| val | [`GaloisGroupFunField`](../sig/MAGMA_RNG_ORD_GAL.md#val-galoisgroupfunfield) | `budget -> Rational.t RatFunc.rfrac vector -> funfield_galois_result` |
| val | [`GaloisGroupFunFieldFF`](../sig/MAGMA_RNG_ORD_GAL.md#val-galoisgroupfunfieldff) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * 'a RatFunc.rfrac vector -> {degree : int, group : PermGroup.t, name : string, order : IntInf.int, transitiveId : (int * int) option}` |
| val | [`GaloisGroupNf`](../sig/MAGMA_RNG_ORD_GAL.md#val-galoisgroupnf) | `budget -> Nf.t * Nf.elt vector -> nf_galois_result` |
| val | [`GaloisGroupRat`](../sig/MAGMA_RNG_ORD_GAL.md#val-galoisgrouprat) | `budget -> RatPoly.t -> PermGroup.t * PadicExt.elt vector * GaloisFk.t` |
| val | [`GaloisName`](../sig/MAGMA_RNG_ORD_GAL.md#val-galoisname) | `GaloisFk.t -> string` |
| val | [`GaloisOrder`](../sig/MAGMA_RNG_ORD_GAL.md#val-galoisorder) | `GaloisFk.t -> IntInf.int` |
| val | [`GaloisSubfields`](../sig/MAGMA_RNG_ORD_GAL.md#val-galoissubfields) | `budget -> GaloisFk.t -> subfield_entry list` |
| val | [`GaloisSubgroup`](../sig/MAGMA_RNG_ORD_GAL.md#val-galoissubgroup) | `budget -> GaloisFk.t * PermGroup.t -> subfield_entry` |
| val | [`IsAbelian`](../sig/MAGMA_RNG_ORD_GAL.md#val-isabelian) | `GaloisFk.t -> bool` |
| val | [`IsPrimitive`](../sig/MAGMA_RNG_ORD_GAL.md#val-isprimitive) | `GaloisFk.t -> bool` |
| val | [`IsSoluble`](../sig/MAGMA_RNG_ORD_GAL.md#val-issoluble) | `budget -> GaloisFk.t -> bool` |
| val | [`Resolvent`](../sig/MAGMA_RNG_ORD_GAL.md#val-resolvent) | `IntPoly.t * int -> IntPoly.t` |
| val | [`Subcyclo`](../sig/MAGMA_RNG_ORD_GAL.md#val-subcyclo) | `ZnStar.group * {hnfRows : IntInf.int vector vector, index : IntInf.int option} -> IntPoly.t` |
| val | [`TransitiveIdentification`](../sig/MAGMA_RNG_ORD_GAL.md#val-transitiveidentification) | `GaloisFk.t -> (int * int) option` |

---

<sub>Generated by runedoc from lib/compat/magma/fields/magma\_rng\_ord.sml; do not edit.</sub>
