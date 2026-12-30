# structure Places

[Function Fields](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **Places**

|  |  |
| --- | --- |
| Signature | [`PLACES`](../sig/PLACES.md) |
| Status | required |
| Members | 41 |
| Tests | not listed |
| Source | [lib/math/funfield/places.sml](../../../../../lib/math/funfield/places.sml) |

## Synopsis

```sml
structure Places :> PLACES
```

## Members

What each means is on [`PLACES`](../sig/PLACES.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`place`](../sig/PLACES.md#type-place) | *a type of its own* |
| type | [`res_elt`](../sig/PLACES.md#type-res_elt) | *a type of its own* |
| val | [`basePoly`](../sig/PLACES.md#val-basepoly) | `'a place -> 'a vector` |
| val | [`compare`](../sig/PLACES.md#val-compare) | `'a place * 'a place -> order` |
| val | [`decomposition`](../sig/PLACES.md#val-decomposition) | `'a AlgFunField.field * 'a vector option -> ('a place * int) list` |
| val | [`degree`](../sig/PLACES.md#val-degree) | `'a place -> int` |
| val | [`degreeOverBase`](../sig/PLACES.md#val-degreeoverbase) | `'a place -> int` |
| val | [`equal`](../sig/PLACES.md#val-equal) | `'a place * 'a place -> bool` |
| val | [`evaluate`](../sig/PLACES.md#val-evaluate) | `'a place * 'a AlgFunField.elt -> 'a res_elt` |
| val | [`evaluateOpt`](../sig/PLACES.md#val-evaluateopt) | `'a place * 'a AlgFunField.elt -> 'a res_elt option` |
| val | [`expandAtPlace`](../sig/PLACES.md#val-expandatplace) | `'a place * 'a AlgFunField.elt * int -> 'a res_elt PowerSeries.ser` |
| val | [`expandAtPlacePuiseux`](../sig/PLACES.md#val-expandatplacepuiseux) | `'a place * 'a AlgFunField.elt * int -> 'a res_elt PuiseuxSeries.pser` |
| val | [`field`](../sig/PLACES.md#val-field) | `'a place -> 'a AlgFunField.field` |
| val | [`inertiaDegree`](../sig/PLACES.md#val-inertiadegree) | `'a place -> int` |
| val | [`infinitePlaces`](../sig/PLACES.md#val-infiniteplaces) | `'a AlgFunField.field -> 'a place list` |
| val | [`isFinite`](../sig/PLACES.md#val-isfinite) | `'a place -> bool` |
| val | [`isInfinite`](../sig/PLACES.md#val-isinfinite) | `'a place -> bool` |
| val | [`order`](../sig/PLACES.md#val-order) | `'a place -> 'a FunOrder.order` |
| val | [`placesAbove`](../sig/PLACES.md#val-placesabove) | `'a AlgFunField.field * 'a vector -> 'a place list` |
| val | [`placesAboveLinear`](../sig/PLACES.md#val-placesabovelinear) | `'a AlgFunField.field * 'a -> 'a place list` |
| val | [`placesOfDegree`](../sig/PLACES.md#val-placesofdegree) | `'a AlgFunField.field * int -> 'a place list` |
| val | [`poles`](../sig/PLACES.md#val-poles) | `'a AlgFunField.field * 'a AlgFunField.elt -> ('a place * int) list` |
| val | [`primeIdeal`](../sig/PLACES.md#val-primeideal) | `'a place -> 'a FunOrder.ideal` |
| val | [`ramificationIndex`](../sig/PLACES.md#val-ramificationindex) | `'a place -> int` |
| val | [`rationalPlaces`](../sig/PLACES.md#val-rationalplaces) | `'a AlgFunField.field -> 'a place list` |
| val | [`residueDegree`](../sig/PLACES.md#val-residuedegree) | `'a place -> int` |
| val | [`residueFieldCtx`](../sig/PLACES.md#val-residuefieldctx) | `'a place -> {divF : 'a res_elt * 'a res_elt -> 'a res_elt, fromRational : Rational.t -> 'a res_elt, inv : 'a res_elt -> 'a res_elt, ring : {add : 'a res_elt * 'a res_elt -> 'a res_elt, characteristic : IntInf.int, compare : 'a res_elt * 'a res_elt -> order, equal : 'a res_elt * 'a res_elt -> bool, fromInt : IntInf.int -> 'a res_elt, invOpt : 'a res_elt -> 'a res_elt option, isCommutative : bool, isZero : 'a res_elt -> bool, mul : 'a res_elt * 'a res_elt -> 'a res_elt, name : string, neg : 'a res_elt -> 'a res_elt, one : 'a res_elt, sub : 'a res_elt * 'a res_elt -> 'a res_elt, toString : 'a res_elt -> string, zero : 'a res_elt}}` |
| val | [`residueFromBase`](../sig/PLACES.md#val-residuefrombase) | `'a place * 'a -> 'a res_elt` |
| val | [`residueFromCoords`](../sig/PLACES.md#val-residuefromcoords) | `'a place * 'a vector -> 'a res_elt` |
| val | [`residueLift`](../sig/PLACES.md#val-residuelift) | `'a place * 'a res_elt -> 'a AlgFunField.elt` |
| val | [`residueMinPoly`](../sig/PLACES.md#val-residueminpoly) | `'a place * 'a res_elt -> 'a vector` |
| val | [`residueNorm`](../sig/PLACES.md#val-residuenorm) | `'a place * 'a res_elt -> 'a` |
| val | [`residueToBaseOpt`](../sig/PLACES.md#val-residuetobaseopt) | `'a place * 'a res_elt -> 'a option` |
| val | [`residueToCoords`](../sig/PLACES.md#val-residuetocoords) | `'a place * 'a res_elt -> 'a vector` |
| val | [`residueTrace`](../sig/PLACES.md#val-residuetrace) | `'a place * 'a res_elt -> 'a` |
| val | [`supportOfElement`](../sig/PLACES.md#val-supportofelement) | `'a AlgFunField.field * 'a AlgFunField.elt -> ('a place * int) list` |
| val | [`toString`](../sig/PLACES.md#val-tostring) | `'a place -> string` |
| val | [`uniformizer`](../sig/PLACES.md#val-uniformizer) | `'a place -> 'a AlgFunField.elt` |
| val | [`valuation`](../sig/PLACES.md#val-valuation) | `'a place * 'a AlgFunField.elt -> int` |
| val | [`valuationOpt`](../sig/PLACES.md#val-valuationopt) | `'a place * 'a AlgFunField.elt -> int option` |
| val | [`zeros`](../sig/PLACES.md#val-zeros) | `'a AlgFunField.field * 'a AlgFunField.elt -> ('a place * int) list` |

---

<sub>Generated by runedoc from lib/math/funfield/places.sml; do not edit.</sub>
