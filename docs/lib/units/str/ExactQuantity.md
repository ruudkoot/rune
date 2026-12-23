# structure ExactQuantity

[Physical Units and Dimensional Analysis](../README.md) &rsaquo; Science and engineering &rsaquo; [Structures](../structures.md) &rsaquo; **ExactQuantity**

|  |  |
| --- | --- |
| Signature | [`QUANTITY_POLY`](../sig/QUANTITY_POLY.md) |
| Status | required |
| Members | 55 |
| Tests | not listed |
| Source | [lib/units/exact\_quantity.sml](../../../../lib/units/exact_quantity.sml) |

## Synopsis

```sml
structure ExactQuantity :> QUANTITY_POLY
```

Arbitrary-precision exact rational physical quantities ([`QuantityFn`](../fun/QuantityFn.md)
instantiated over [`Rational.t`](../../rational/sig/RATIONAL.md#type-t) with exact conversion enforcement).

## Members

What each means is on [`QUANTITY_POLY`](../sig/QUANTITY_POLY.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`point`](../sig/QUANTITY_POLY.md#type-point) | *a type of its own* |
| type | [`scalar`](../sig/QUANTITY_POLY.md#type-scalar) | `Rational.t` |
| type | [`t`](../sig/QUANTITY_POLY.md#type-t) | *a type of its own* |
| val | [`abs`](../sig/QUANTITY_POLY.md#val-abs) | `t -> t` |
| val | [`acos`](../sig/QUANTITY_POLY.md#val-acos) | `t -> t` |
| val | [`add`](../sig/QUANTITY_POLY.md#val-add) | `t * t -> t` |
| val | [`asin`](../sig/QUANTITY_POLY.md#val-asin) | `t -> t` |
| val | [`atan`](../sig/QUANTITY_POLY.md#val-atan) | `t -> t` |
| val | [`atan2`](../sig/QUANTITY_POLY.md#val-atan2) | `t * t -> t` |
| val | [`castKind`](../sig/QUANTITY_POLY.md#val-castkind) | `Dimension.quantity_kind * t -> t` |
| val | [`cbrt`](../sig/QUANTITY_POLY.md#val-cbrt) | `t -> t` |
| val | [`close`](../sig/QUANTITY_POLY.md#val-close) | `{absTol : real, relTol : real} -> t * t -> bool` |
| val | [`compare`](../sig/QUANTITY_POLY.md#val-compare) | `t * t -> order` |
| val | [`compose`](../sig/QUANTITY_POLY.md#val-compose) | `t list * Unit.t -> t` |
| val | [`cos`](../sig/QUANTITY_POLY.md#val-cos) | `t -> t` |
| val | [`decompose`](../sig/QUANTITY_POLY.md#val-decompose) | `t * Unit.t list -> t list` |
| val | [`dimension`](../sig/QUANTITY_POLY.md#val-dimension) | `t -> Dimension.t` |
| val | [`divOp`](../sig/QUANTITY_POLY.md#val-divop) | `t * t -> t` |
| val | [`equal`](../sig/QUANTITY_POLY.md#val-equal) | `t * t -> bool` |
| val | [`exp`](../sig/QUANTITY_POLY.md#val-exp) | `t -> t` |
| val | [`inSystem`](../sig/QUANTITY_POLY.md#val-insystem) | `UnitRegistry.t * UnitRegistry.system * t -> t` |
| val | [`inv`](../sig/QUANTITY_POLY.md#val-inv) | `t -> t` |
| val | [`ln`](../sig/QUANTITY_POLY.md#val-ln) | `t -> t` |
| val | [`log10`](../sig/QUANTITY_POLY.md#val-log10) | `t -> t` |
| val | [`make`](../sig/QUANTITY_POLY.md#val-make) | `Rational.t * Unit.t -> t` |
| val | [`max`](../sig/QUANTITY_POLY.md#val-max) | `t * t -> t` |
| val | [`min`](../sig/QUANTITY_POLY.md#val-min) | `t * t -> t` |
| val | [`mul`](../sig/QUANTITY_POLY.md#val-mul) | `t * t -> t` |
| val | [`neg`](../sig/QUANTITY_POLY.md#val-neg) | `t -> t` |
| val | [`point`](../sig/QUANTITY_POLY.md#val-point) | `Rational.t * Unit.t -> point` |
| val | [`pointAdd`](../sig/QUANTITY_POLY.md#val-pointadd) | `point * t -> point` |
| val | [`pointCompare`](../sig/QUANTITY_POLY.md#val-pointcompare) | `point * point -> order` |
| val | [`pointSub`](../sig/QUANTITY_POLY.md#val-pointsub) | `point * point -> t` |
| val | [`pointTo`](../sig/QUANTITY_POLY.md#val-pointto) | `point * Unit.t -> point` |
| val | [`pointToLinear`](../sig/QUANTITY_POLY.md#val-pointtolinear) | `point -> t` |
| val | [`pointUnit`](../sig/QUANTITY_POLY.md#val-pointunit) | `point -> Unit.t` |
| val | [`pointValue`](../sig/QUANTITY_POLY.md#val-pointvalue) | `point -> Rational.t` |
| val | [`pow`](../sig/QUANTITY_POLY.md#val-pow) | `t * int -> t` |
| val | [`powRat`](../sig/QUANTITY_POLY.md#val-powrat) | `t * Rational.t -> t` |
| val | [`scalar`](../sig/QUANTITY_POLY.md#val-scalar) | `Rational.t -> t` |
| val | [`scale`](../sig/QUANTITY_POLY.md#val-scale) | `Rational.t * t -> t` |
| val | [`sin`](../sig/QUANTITY_POLY.md#val-sin) | `t -> t` |
| val | [`sqrt`](../sig/QUANTITY_POLY.md#val-sqrt) | `t -> t` |
| val | [`stripKind`](../sig/QUANTITY_POLY.md#val-stripkind) | `t -> t` |
| val | [`sub`](../sig/QUANTITY_POLY.md#val-sub) | `t * t -> t` |
| val | [`tan`](../sig/QUANTITY_POLY.md#val-tan) | `t -> t` |
| val | [`to`](../sig/QUANTITY_POLY.md#val-to) | `t * Unit.t -> t` |
| val | [`toBase`](../sig/QUANTITY_POLY.md#val-tobase) | `UnitRegistry.t * t -> t` |
| val | [`toCompact`](../sig/QUANTITY_POLY.md#val-tocompact) | `{binary : bool} -> t -> t` |
| val | [`toPreferred`](../sig/QUANTITY_POLY.md#val-topreferred) | `UnitRegistry.t * t -> t` |
| val | [`toReduced`](../sig/QUANTITY_POLY.md#val-toreduced) | `t -> t` |
| val | [`toWith`](../sig/QUANTITY_POLY.md#val-towith) | `{context : UnitRegistry.context option, kindPolicy : Dimension.kind_policy} -> t * Unit.t -> t` |
| val | [`unit`](../sig/QUANTITY_POLY.md#val-unit) | `t -> Unit.t` |
| val | [`value`](../sig/QUANTITY_POLY.md#val-value) | `t -> Rational.t` |
| val | [`valueIn`](../sig/QUANTITY_POLY.md#val-valuein) | `t * Unit.t -> Rational.t` |

---

<sub>Generated by runedoc from lib/units/exact\_quantity.sml; do not edit.</sub>
