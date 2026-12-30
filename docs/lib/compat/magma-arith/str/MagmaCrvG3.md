# structure MagmaCrvG3

[Magma V2.30 Arithmetic Geometry, Quaternion Orders, and Modular Forms Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaCrvG3**

|  |  |
| --- | --- |
| Signature | [`MAGMA_CRV_G3`](../sig/MAGMA_CRV_G3.md) |
| Status | required |
| Members | 28 |
| Tests | not listed |
| Source | [lib/compat/magma/arith/magma\_crv\_ell.sml](../../../../../lib/compat/magma/arith/magma_crv_ell.sml) |

## Synopsis

```sml
structure MagmaCrvG3 :> MAGMA_CRV_G3
```

Magma V2.30 typed Plane Quartics compatibility facade (`H136`).

## Members

What each means is on [`MAGMA_CRV_G3`](../sig/MAGMA_CRV_G3.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`auto_group`](../sig/MAGMA_CRV_G3.md#type-auto_group) | `{generators : 'a vector vector list, matrices : 'a vector vector list, order : int, permGroup : PermGroup.t}` |
| type | [`dixmier_ohno`](../sig/MAGMA_CRV_G3.md#type-dixmier_ohno) | `{i12 : 'a, i15 : 'a, i18 : 'a, i21 : 'a, i27 : 'a, i3 : 'a, i6 : 'a, i9 : 'a, j12 : 'a, j15 : 'a, j18 : 'a, j21 : 'a, j9 : 'a}` |
| type | [`line`](../sig/MAGMA_CRV_G3.md#type-line) | `'a * 'a * 'a` |
| type | [`quartic`](../sig/MAGMA_CRV_G3.md#type-quartic) | `'a vector` |
| val | [`AutomorphismGroupFF`](../sig/MAGMA_CRV_G3.md#val-automorphismgroupff) | `FiniteField.field * FiniteField.elt vector -> FiniteField.elt auto_group` |
| val | [`AutomorphismGroupQ`](../sig/MAGMA_CRV_G3.md#val-automorphismgroupq) | `Rational.t vector -> Rational.t auto_group` |
| val | [`BitangentsFF`](../sig/MAGMA_CRV_G3.md#val-bitangentsff) | `FiniteField.field * FiniteField.elt vector -> FiniteField.elt line list` |
| val | [`BitangentsQ`](../sig/MAGMA_CRV_G3.md#val-bitangentsq) | `Rational.t vector -> Rational.t line list` |
| val | [`Discriminant`](../sig/MAGMA_CRV_G3.md#val-discriminant) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a vector -> 'a` |
| val | [`DiscriminantQ`](../sig/MAGMA_CRV_G3.md#val-discriminantq) | `Rational.t vector -> Rational.t` |
| val | [`DixmierOhnoInvariants`](../sig/MAGMA_CRV_G3.md#val-dixmierohnoinvariants) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a vector -> 'a dixmier_ohno` |
| val | [`DixmierOhnoInvariantsEqual`](../sig/MAGMA_CRV_G3.md#val-dixmierohnoinvariantsequal) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a dixmier_ohno * 'a dixmier_ohno -> bool` |
| val | [`DixmierOhnoInvariantsQ`](../sig/MAGMA_CRV_G3.md#val-dixmierohnoinvariantsq) | `Rational.t vector -> Rational.t dixmier_ohno` |
| val | [`DixmierOhnoToList`](../sig/MAGMA_CRV_G3.md#val-dixmierohnotolist) | `'a dixmier_ohno -> 'a list` |
| val | [`Eval`](../sig/MAGMA_CRV_G3.md#val-eval) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a vector * 'a line -> 'a` |
| val | [`FermatQuartic`](../sig/MAGMA_CRV_G3.md#val-fermatquartic) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a vector` |
| val | [`FromMPoly`](../sig/MAGMA_CRV_G3.md#val-frommpoly) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a MPoly.mpoly -> 'a vector` |
| val | [`IsBitangent`](../sig/MAGMA_CRV_G3.md#val-isbitangent) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a vector * 'a line -> bool` |
| val | [`IsNonsingular`](../sig/MAGMA_CRV_G3.md#val-isnonsingular) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a vector -> bool` |
| val | [`KleinQuartic`](../sig/MAGMA_CRV_G3.md#val-kleinquartic) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a vector` |
| val | [`PlaneQuartic`](../sig/MAGMA_CRV_G3.md#val-planequartic) | `'a vector -> 'a vector` |
| val | [`PlaneQuarticFromDixmierOhnoInvariantsFF`](../sig/MAGMA_CRV_G3.md#val-planequarticfromdixmierohnoinvariantsff) | `FiniteField.field * FiniteField.elt dixmier_ohno -> FiniteField.elt vector option` |
| val | [`PlaneQuarticFromDixmierOhnoInvariantsQ`](../sig/MAGMA_CRV_G3.md#val-planequarticfromdixmierohnoinvariantsq) | `Rational.t dixmier_ohno -> Rational.t vector option` |
| val | [`PlaneQuarticFromTerms`](../sig/MAGMA_CRV_G3.md#val-planequarticfromterms) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> (int line * 'a) list -> 'a vector` |
| val | [`QuadraticTwist`](../sig/MAGMA_CRV_G3.md#val-quadratictwist) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a vector * 'a vector vector * 'a -> 'a vector` |
| val | [`ToMPoly`](../sig/MAGMA_CRV_G3.md#val-tompoly) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a vector -> 'a MPoly.mpoly` |
| val | [`Transform`](../sig/MAGMA_CRV_G3.md#val-transform) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a vector * 'a vector vector -> 'a vector` |
| val | [`TwistsFF`](../sig/MAGMA_CRV_G3.md#val-twistsff) | `FiniteField.field * FiniteField.elt vector -> FiniteField.elt vector list` |

---

<sub>Generated by runedoc from lib/compat/magma/arith/magma\_crv\_ell.sml; do not edit.</sub>
