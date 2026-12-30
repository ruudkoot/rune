# structure PlaneQuartic

[Algebraic, Modular, and Shimura Curves](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **PlaneQuartic**

|  |  |
| --- | --- |
| Signature | [`PLANE_QUARTIC`](../sig/PLANE_QUARTIC.md) |
| Status | required |
| Members | 28 |
| Tests | not listed |
| Source | [lib/math/curve/plane\_quartic.sml](../../../../../lib/math/curve/plane_quartic.sml) |

## Synopsis

```sml
structure PlaneQuartic :> PLANE_QUARTIC
```

## Members

What each means is on [`PLANE_QUARTIC`](../sig/PLANE_QUARTIC.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`auto_group`](../sig/PLANE_QUARTIC.md#type-auto_group) | `{generators : 'a vector vector list, matrices : 'a vector vector list, order : int, permGroup : PermGroup.t}` |
| type | [`dixmier_ohno`](../sig/PLANE_QUARTIC.md#type-dixmier_ohno) | `{i12 : 'a, i15 : 'a, i18 : 'a, i21 : 'a, i27 : 'a, i3 : 'a, i6 : 'a, i9 : 'a, j12 : 'a, j15 : 'a, j18 : 'a, j21 : 'a, j9 : 'a}` |
| type | [`line`](../sig/PLANE_QUARTIC.md#type-line) | `'a * 'a * 'a` |
| type | [`quartic`](../sig/PLANE_QUARTIC.md#type-quartic) | `'a vector` |
| val | [`automorphismGroupFf`](../sig/PLANE_QUARTIC.md#val-automorphismgroupff) | `FiniteField.field * FiniteField.elt vector -> FiniteField.elt auto_group` |
| val | [`automorphismGroupQ`](../sig/PLANE_QUARTIC.md#val-automorphismgroupq) | `Rational.t vector -> Rational.t auto_group` |
| val | [`bitangentsFf`](../sig/PLANE_QUARTIC.md#val-bitangentsff) | `FiniteField.field * FiniteField.elt vector -> FiniteField.elt line list` |
| val | [`bitangentsQ`](../sig/PLANE_QUARTIC.md#val-bitangentsq) | `Rational.t vector -> Rational.t line list` |
| val | [`discriminant`](../sig/PLANE_QUARTIC.md#val-discriminant) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a vector -> 'a` |
| val | [`discriminantQ`](../sig/PLANE_QUARTIC.md#val-discriminantq) | `Rational.t vector -> Rational.t` |
| val | [`dixmierOhnoInvariants`](../sig/PLANE_QUARTIC.md#val-dixmierohnoinvariants) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a vector -> 'a dixmier_ohno` |
| val | [`dixmierOhnoInvariantsQ`](../sig/PLANE_QUARTIC.md#val-dixmierohnoinvariantsq) | `Rational.t vector -> Rational.t dixmier_ohno` |
| val | [`dixmierOhnoToList`](../sig/PLANE_QUARTIC.md#val-dixmierohnotolist) | `'a dixmier_ohno -> 'a list` |
| val | [`eval`](../sig/PLANE_QUARTIC.md#val-eval) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a vector * 'a line -> 'a` |
| val | [`fermat`](../sig/PLANE_QUARTIC.md#val-fermat) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a vector` |
| val | [`fromCoeffs`](../sig/PLANE_QUARTIC.md#val-fromcoeffs) | `'a vector -> 'a vector` |
| val | [`fromMPoly`](../sig/PLANE_QUARTIC.md#val-frommpoly) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a MPoly.mpoly -> 'a vector` |
| val | [`fromTerms`](../sig/PLANE_QUARTIC.md#val-fromterms) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> (int line * 'a) list -> 'a vector` |
| val | [`isBitangent`](../sig/PLANE_QUARTIC.md#val-isbitangent) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a vector * 'a line -> bool` |
| val | [`isIsomorphicGeometric`](../sig/PLANE_QUARTIC.md#val-isisomorphicgeometric) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a dixmier_ohno * 'a dixmier_ohno -> bool` |
| val | [`isNonsingular`](../sig/PLANE_QUARTIC.md#val-isnonsingular) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a vector -> bool` |
| val | [`klein`](../sig/PLANE_QUARTIC.md#val-klein) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a vector` |
| val | [`quadraticTwist`](../sig/PLANE_QUARTIC.md#val-quadratictwist) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a vector * 'a vector vector * 'a -> 'a vector` |
| val | [`reconstructFromDixmierOhnoFf`](../sig/PLANE_QUARTIC.md#val-reconstructfromdixmierohnoff) | `FiniteField.field * FiniteField.elt dixmier_ohno -> FiniteField.elt vector option` |
| val | [`reconstructFromDixmierOhnoQ`](../sig/PLANE_QUARTIC.md#val-reconstructfromdixmierohnoq) | `Rational.t dixmier_ohno -> Rational.t vector option` |
| val | [`toMPoly`](../sig/PLANE_QUARTIC.md#val-tompoly) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a vector -> 'a MPoly.mpoly` |
| val | [`transform`](../sig/PLANE_QUARTIC.md#val-transform) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a vector * 'a vector vector -> 'a vector` |
| val | [`twistsFf`](../sig/PLANE_QUARTIC.md#val-twistsff) | `FiniteField.field * FiniteField.elt vector -> FiniteField.elt vector list` |

---

<sub>Generated by runedoc from lib/math/curve/plane\_quartic.sml; do not edit.</sub>
