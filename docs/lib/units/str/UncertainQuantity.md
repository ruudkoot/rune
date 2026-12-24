# structure UncertainQuantity

[Physical Units and Dimensional Analysis](../README.md) &rsaquo; Science and engineering &rsaquo; [Structures](../structures.md) &rsaquo; **UncertainQuantity**

|  |  |
| --- | --- |
| Signature | [`UNCERTAIN_QUANTITY`](../sig/UNCERTAIN_QUANTITY.md) |
| Status | required |
| Members | 52 |
| Tests | not listed |
| Source | [lib/units/uncertain\_quantity.sml](../../../../lib/units/uncertain_quantity.sml) |

## Synopsis

```sml
structure UncertainQuantity :> UNCERTAIN_QUANTITY
```

GUM (Guide to the Expression of Uncertainty in Measurement) linear Gaussian
uncertainty propagation for physical quantities with full correlation and
covariance tracking via unique independent variable sensitivities.

## Members

What each means is on [`UNCERTAIN_QUANTITY`](../sig/UNCERTAIN_QUANTITY.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`point`](../sig/UNCERTAIN_QUANTITY.md#type-point) | *a type of its own* |
| type | [`t`](../sig/UNCERTAIN_QUANTITY.md#type-t) | *a type of its own* |
| type | [`var_id`](../sig/UNCERTAIN_QUANTITY.md#type-var_id) | *a type of its own* |
| val | [`abs`](../sig/UNCERTAIN_QUANTITY.md#val-abs) | `t -> t` |
| val | [`add`](../sig/UNCERTAIN_QUANTITY.md#val-add) | `t * t -> t` |
| val | [`cbrt`](../sig/UNCERTAIN_QUANTITY.md#val-cbrt) | `t -> t` |
| val | [`contributions`](../sig/UNCERTAIN_QUANTITY.md#val-contributions) | `t -> (var_id * string option * real) list` |
| val | [`correlation`](../sig/UNCERTAIN_QUANTITY.md#val-correlation) | `t * t -> real option` |
| val | [`cos`](../sig/UNCERTAIN_QUANTITY.md#val-cos) | `t -> t` |
| val | [`covariance`](../sig/UNCERTAIN_QUANTITY.md#val-covariance) | `t * t -> real` |
| val | [`coverageInterval`](../sig/UNCERTAIN_QUANTITY.md#val-coverageinterval) | `{k : real} -> t -> real * real` |
| val | [`dimension`](../sig/UNCERTAIN_QUANTITY.md#val-dimension) | `t -> Dimension.t` |
| val | [`divOp`](../sig/UNCERTAIN_QUANTITY.md#val-divop) | `t * t -> t` |
| val | [`exact`](../sig/UNCERTAIN_QUANTITY.md#val-exact) | `real * Unit.t -> t` |
| val | [`exp`](../sig/UNCERTAIN_QUANTITY.md#val-exp) | `t -> t` |
| val | [`formatParen`](../sig/UNCERTAIN_QUANTITY.md#val-formatparen) | `{uncDigits : int} -> t -> string` |
| val | [`formatPlusMinus`](../sig/UNCERTAIN_QUANTITY.md#val-formatplusminus) | `{ascii : bool, sigDigits : int} -> t -> string` |
| val | [`fromCorrelated`](../sig/UNCERTAIN_QUANTITY.md#val-fromcorrelated) | `{covMatrix : real vector vector, means : real vector, tags : string option vector, units : Unit.t vector} -> t vector` |
| val | [`fromExact`](../sig/UNCERTAIN_QUANTITY.md#val-fromexact) | `ExactQuantity.t -> t` |
| val | [`fromQuantity`](../sig/UNCERTAIN_QUANTITY.md#val-fromquantity) | `Quantity.t -> t` |
| val | [`fromRelUnc`](../sig/UNCERTAIN_QUANTITY.md#val-fromrelunc) | `{relUnc : real, tag : string option, unit : Unit.t, value : real} -> t` |
| val | [`fromValUnc`](../sig/UNCERTAIN_QUANTITY.md#val-fromvalunc) | `{stdUnc : real, tag : string option, unit : Unit.t, value : real} -> t` |
| val | [`inv`](../sig/UNCERTAIN_QUANTITY.md#val-inv) | `t -> t` |
| val | [`isExact`](../sig/UNCERTAIN_QUANTITY.md#val-isexact) | `t -> bool` |
| val | [`ln`](../sig/UNCERTAIN_QUANTITY.md#val-ln) | `t -> t` |
| val | [`log10`](../sig/UNCERTAIN_QUANTITY.md#val-log10) | `t -> t` |
| val | [`mul`](../sig/UNCERTAIN_QUANTITY.md#val-mul) | `t * t -> t` |
| val | [`neg`](../sig/UNCERTAIN_QUANTITY.md#val-neg) | `t -> t` |
| val | [`point`](../sig/UNCERTAIN_QUANTITY.md#val-point) | `{stdUnc : real, tag : string option, unit : Unit.t, value : real} -> point` |
| val | [`pointAdd`](../sig/UNCERTAIN_QUANTITY.md#val-pointadd) | `point * t -> point` |
| val | [`pointStdUnc`](../sig/UNCERTAIN_QUANTITY.md#val-pointstdunc) | `point -> real` |
| val | [`pointSub`](../sig/UNCERTAIN_QUANTITY.md#val-pointsub) | `point * point -> t` |
| val | [`pointTo`](../sig/UNCERTAIN_QUANTITY.md#val-pointto) | `point * Unit.t -> point` |
| val | [`pointUnit`](../sig/UNCERTAIN_QUANTITY.md#val-pointunit) | `point -> Unit.t` |
| val | [`pointValue`](../sig/UNCERTAIN_QUANTITY.md#val-pointvalue) | `point -> real` |
| val | [`pow`](../sig/UNCERTAIN_QUANTITY.md#val-pow) | `t * int -> t` |
| val | [`powRat`](../sig/UNCERTAIN_QUANTITY.md#val-powrat) | `t * Rational.t -> t` |
| val | [`relUnc`](../sig/UNCERTAIN_QUANTITY.md#val-relunc) | `t -> real option` |
| val | [`scale`](../sig/UNCERTAIN_QUANTITY.md#val-scale) | `real * t -> t` |
| val | [`sin`](../sig/UNCERTAIN_QUANTITY.md#val-sin) | `t -> t` |
| val | [`sqrt`](../sig/UNCERTAIN_QUANTITY.md#val-sqrt) | `t -> t` |
| val | [`stdUnc`](../sig/UNCERTAIN_QUANTITY.md#val-stdunc) | `t -> real` |
| val | [`sub`](../sig/UNCERTAIN_QUANTITY.md#val-sub) | `t * t -> t` |
| val | [`tan`](../sig/UNCERTAIN_QUANTITY.md#val-tan) | `t -> t` |
| val | [`to`](../sig/UNCERTAIN_QUANTITY.md#val-to) | `t * Unit.t -> t` |
| val | [`toBase`](../sig/UNCERTAIN_QUANTITY.md#val-tobase) | `UnitRegistry.t * t -> t` |
| val | [`toCompact`](../sig/UNCERTAIN_QUANTITY.md#val-tocompact) | `{binary : bool} -> t -> t` |
| val | [`toQuantity`](../sig/UNCERTAIN_QUANTITY.md#val-toquantity) | `t -> Quantity.t` |
| val | [`toWith`](../sig/UNCERTAIN_QUANTITY.md#val-towith) | `{context : UnitRegistry.context option, kindPolicy : Dimension.kind_policy} -> t * Unit.t -> t` |
| val | [`unit`](../sig/UNCERTAIN_QUANTITY.md#val-unit) | `t -> Unit.t` |
| val | [`value`](../sig/UNCERTAIN_QUANTITY.md#val-value) | `t -> real` |
| val | [`variance`](../sig/UNCERTAIN_QUANTITY.md#val-variance) | `t -> real` |

---

<sub>Generated by runedoc from lib/units/uncertain\_quantity.sml; do not edit.</sub>
