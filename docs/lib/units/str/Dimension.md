# structure Dimension

[Physical Units and Dimensional Analysis](../README.md) &rsaquo; Science and engineering &rsaquo; [Structures](../structures.md) &rsaquo; **Dimension**

|  |  |
| --- | --- |
| Signature | [`DIMENSION`](../sig/DIMENSION.md) |
| Status | required |
| Members | 67 |
| Tests | not listed |
| Source | [lib/units/dimension.sml](../../../../lib/units/dimension.sml) |

## Synopsis

```sml
structure Dimension :> DIMENSION
```

Extensible physical dimensions over exact [`Rational.t`](../../rational/sig/RATIONAL.md#type-t) exponents paired
with safe-by-default ISO 80000 quantity-kind tags.

## Members

What each means is on [`DIMENSION`](../sig/DIMENSION.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`base_dim`](../sig/DIMENSION.md#type-base_dim) | `Length` &#124; `Mass` &#124; `Time` &#124; `Current` &#124; `Temperature` &#124; `Amount` &#124; `LuminousIntensity` &#124; `Information` &#124; `Custom` |
| datatype | [`kind_policy`](../sig/DIMENSION.md#type-kind_policy) | `StrictKinds` &#124; `IgnoreKinds` |
| datatype | [`quantity_kind`](../sig/DIMENSION.md#type-quantity_kind) | `KindPlain` &#124; `KindAngle` &#124; `KindSolidAngle` &#124; `KindTorque` &#124; `KindEnergy` &#124; `KindFrequency` &#124; `KindAngularVelocity` &#124; `KindActivity` &#124; `KindAbsorbedDose` &#124; `KindEquivalentDose` &#124; `KindLogRatio` &#124; `KindCustom` |
| type | [`t`](../sig/DIMENSION.md#type-t) | *a type of its own* |
| val | [`absorbedDose`](../sig/DIMENSION.md#val-absorbeddose) | `t` |
| val | [`acceleration`](../sig/DIMENSION.md#val-acceleration) | `t` |
| val | [`activity`](../sig/DIMENSION.md#val-activity) | `t` |
| val | [`amount`](../sig/DIMENSION.md#val-amount) | `t` |
| val | [`angle`](../sig/DIMENSION.md#val-angle) | `t` |
| val | [`angularVelocity`](../sig/DIMENSION.md#val-angularvelocity) | `t` |
| val | [`area`](../sig/DIMENSION.md#val-area) | `t` |
| val | [`base`](../sig/DIMENSION.md#val-base) | `base_dim -> t` |
| val | [`baseToString`](../sig/DIMENSION.md#val-basetostring) | `base_dim -> string` |
| val | [`capacitance`](../sig/DIMENSION.md#val-capacitance) | `t` |
| val | [`charge`](../sig/DIMENSION.md#val-charge) | `t` |
| val | [`compare`](../sig/DIMENSION.md#val-compare) | `t * t -> order` |
| val | [`compareBase`](../sig/DIMENSION.md#val-comparebase) | `base_dim * base_dim -> order` |
| val | [`compareKind`](../sig/DIMENSION.md#val-comparekind) | `quantity_kind * quantity_kind -> order` |
| val | [`compatible`](../sig/DIMENSION.md#val-compatible) | `t * t -> bool` |
| val | [`compatibleWith`](../sig/DIMENSION.md#val-compatiblewith) | `kind_policy -> t * t -> bool` |
| val | [`conductance`](../sig/DIMENSION.md#val-conductance) | `t` |
| val | [`current`](../sig/DIMENSION.md#val-current) | `t` |
| val | [`density`](../sig/DIMENSION.md#val-density) | `t` |
| val | [`divOp`](../sig/DIMENSION.md#val-divop) | `t * t -> t` |
| val | [`dynamicViscosity`](../sig/DIMENSION.md#val-dynamicviscosity) | `t` |
| val | [`energy`](../sig/DIMENSION.md#val-energy) | `t` |
| val | [`entropy`](../sig/DIMENSION.md#val-entropy) | `t` |
| val | [`equal`](../sig/DIMENSION.md#val-equal) | `t * t -> bool` |
| val | [`equivalentDose`](../sig/DIMENSION.md#val-equivalentdose) | `t` |
| val | [`exponentOf`](../sig/DIMENSION.md#val-exponentof) | `t * base_dim -> Rational.t` |
| val | [`exponents`](../sig/DIMENSION.md#val-exponents) | `t -> (base_dim * Rational.t) list` |
| val | [`force`](../sig/DIMENSION.md#val-force) | `t` |
| val | [`frequency`](../sig/DIMENSION.md#val-frequency) | `t` |
| val | [`fromExponents`](../sig/DIMENSION.md#val-fromexponents) | `(base_dim * Rational.t) list -> t` |
| val | [`inductance`](../sig/DIMENSION.md#val-inductance) | `t` |
| val | [`information`](../sig/DIMENSION.md#val-information) | `t` |
| val | [`inv`](../sig/DIMENSION.md#val-inv) | `t -> t` |
| val | [`isAngle`](../sig/DIMENSION.md#val-isangle) | `t -> bool` |
| val | [`isDimensionless`](../sig/DIMENSION.md#val-isdimensionless) | `t -> bool` |
| val | [`isPlainDimensionless`](../sig/DIMENSION.md#val-isplaindimensionless) | `t -> bool` |
| val | [`kind`](../sig/DIMENSION.md#val-kind) | `t -> quantity_kind` |
| val | [`kindToString`](../sig/DIMENSION.md#val-kindtostring) | `quantity_kind -> string` |
| val | [`length`](../sig/DIMENSION.md#val-length) | `t` |
| val | [`luminousIntensity`](../sig/DIMENSION.md#val-luminousintensity) | `t` |
| val | [`magneticField`](../sig/DIMENSION.md#val-magneticfield) | `t` |
| val | [`magneticFlux`](../sig/DIMENSION.md#val-magneticflux) | `t` |
| val | [`mass`](../sig/DIMENSION.md#val-mass) | `t` |
| val | [`momentum`](../sig/DIMENSION.md#val-momentum) | `t` |
| val | [`mul`](../sig/DIMENSION.md#val-mul) | `t * t -> t` |
| val | [`one`](../sig/DIMENSION.md#val-one) | `t` |
| val | [`pow`](../sig/DIMENSION.md#val-pow) | `t * int -> t` |
| val | [`powRat`](../sig/DIMENSION.md#val-powrat) | `t * Rational.t -> t` |
| val | [`powRatWith`](../sig/DIMENSION.md#val-powratwith) | `{maxDefinitionLines : int, maxDepth : int, maxExponentDen : int, maxExponentNum : int, maxFactorBits : int, maxInputBytes : int, maxPiVars : int, maxRegistryUnits : int, maxTerms : int, maxTokens : int, maxVecLen : int} -> t * Rational.t -> t` |
| val | [`power`](../sig/DIMENSION.md#val-power) | `t` |
| val | [`pressure`](../sig/DIMENSION.md#val-pressure) | `t` |
| val | [`resistance`](../sig/DIMENSION.md#val-resistance) | `t` |
| val | [`sameExponents`](../sig/DIMENSION.md#val-sameexponents) | `t * t -> bool` |
| val | [`solidAngle`](../sig/DIMENSION.md#val-solidangle) | `t` |
| val | [`stripKind`](../sig/DIMENSION.md#val-stripkind) | `t -> t` |
| val | [`temperature`](../sig/DIMENSION.md#val-temperature) | `t` |
| val | [`time`](../sig/DIMENSION.md#val-time) | `t` |
| val | [`toString`](../sig/DIMENSION.md#val-tostring) | `t -> string` |
| val | [`torque`](../sig/DIMENSION.md#val-torque) | `t` |
| val | [`velocity`](../sig/DIMENSION.md#val-velocity) | `t` |
| val | [`voltage`](../sig/DIMENSION.md#val-voltage) | `t` |
| val | [`volume`](../sig/DIMENSION.md#val-volume) | `t` |
| val | [`withKind`](../sig/DIMENSION.md#val-withkind) | `quantity_kind * t -> t` |

---

<sub>Generated by runedoc from lib/units/dimension.sml; do not edit.</sub>
