# structure Divisor

[Function Fields](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **Divisor**

|  |  |
| --- | --- |
| Signature | [`DIVISOR`](../sig/DIVISOR.md) |
| Status | required |
| Members | 51 |
| Tests | not listed |
| Source | [lib/math/funfield/divisor.sml](../../../../../lib/math/funfield/divisor.sml) |

## Synopsis

```sml
structure Divisor :> DIVISOR
```

## Members

What each means is on [`DIVISOR`](../sig/DIVISOR.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`differential`](../sig/DIVISOR.md#type-differential) | *a type of its own* |
| type | [`divisor`](../sig/DIVISOR.md#type-divisor) | *a type of its own* |
| val | [`add`](../sig/DIVISOR.md#val-add) | `'a divisor * 'a divisor -> 'a divisor` |
| val | [`canonicalDivisor`](../sig/DIVISOR.md#val-canonicaldivisor) | `'a AlgFunField.field -> 'a divisor` |
| val | [`cartier`](../sig/DIVISOR.md#val-cartier) | `'a differential -> 'a differential` |
| val | [`cartierPower`](../sig/DIVISOR.md#val-cartierpower) | `'a differential * int -> 'a differential` |
| val | [`compare`](../sig/DIVISOR.md#val-compare) | `'a divisor * 'a divisor -> order` |
| val | [`degree`](../sig/DIVISOR.md#val-degree) | `'a divisor -> int` |
| val | [`degreeOverBase`](../sig/DIVISOR.md#val-degreeoverbase) | `'a divisor -> int` |
| val | [`differentDivisor`](../sig/DIVISOR.md#val-differentdivisor) | `'a AlgFunField.field -> 'a divisor` |
| val | [`differential`](../sig/DIVISOR.md#val-differential) | `'a AlgFunField.field * 'a AlgFunField.elt -> 'a differential` |
| val | [`differentialAdd`](../sig/DIVISOR.md#val-differentialadd) | `'a differential * 'a differential -> 'a differential` |
| val | [`differentialCoeff`](../sig/DIVISOR.md#val-differentialcoeff) | `'a differential -> 'a AlgFunField.elt` |
| val | [`differentialEqual`](../sig/DIVISOR.md#val-differentialequal) | `'a differential * 'a differential -> bool` |
| val | [`differentialField`](../sig/DIVISOR.md#val-differentialfield) | `'a differential -> 'a AlgFunField.field` |
| val | [`differentialFromPair`](../sig/DIVISOR.md#val-differentialfrompair) | `'a AlgFunField.field * 'a AlgFunField.elt * 'a AlgFunField.elt -> 'a differential` |
| val | [`differentialIsZero`](../sig/DIVISOR.md#val-differentialiszero) | `'a differential -> bool` |
| val | [`differentialNeg`](../sig/DIVISOR.md#val-differentialneg) | `'a differential -> 'a differential` |
| val | [`differentialRatio`](../sig/DIVISOR.md#val-differentialratio) | `'a differential * 'a differential -> 'a AlgFunField.elt` |
| val | [`differentialScale`](../sig/DIVISOR.md#val-differentialscale) | `'a AlgFunField.elt * 'a differential -> 'a differential` |
| val | [`differentialSub`](../sig/DIVISOR.md#val-differentialsub) | `'a differential * 'a differential -> 'a differential` |
| val | [`differentialValuation`](../sig/DIVISOR.md#val-differentialvaluation) | `'a differential * 'a Places.place -> int` |
| val | [`divisorFromIdeals`](../sig/DIVISOR.md#val-divisorfromideals) | `'a AlgFunField.field * 'a FunOrder.ideal * 'a FunOrder.ideal -> 'a divisor` |
| val | [`divisorOfDifferential`](../sig/DIVISOR.md#val-divisorofdifferential) | `'a differential -> 'a divisor` |
| val | [`effectivePart`](../sig/DIVISOR.md#val-effectivepart) | `'a divisor -> 'a divisor` |
| val | [`equal`](../sig/DIVISOR.md#val-equal) | `'a divisor * 'a divisor -> bool` |
| val | [`exactDifferential`](../sig/DIVISOR.md#val-exactdifferential) | `'a AlgFunField.field * 'a AlgFunField.elt -> 'a differential` |
| val | [`field`](../sig/DIVISOR.md#val-field) | `'a divisor -> 'a AlgFunField.field` |
| val | [`finitePart`](../sig/DIVISOR.md#val-finitepart) | `'a divisor -> 'a divisor` |
| val | [`fromList`](../sig/DIVISOR.md#val-fromlist) | `'a AlgFunField.field * ('a Places.place * int) list -> 'a divisor` |
| val | [`fromPlace`](../sig/DIVISOR.md#val-fromplace) | `'a Places.place -> 'a divisor` |
| val | [`gcd`](../sig/DIVISOR.md#val-gcd) | `'a divisor * 'a divisor -> 'a divisor` |
| val | [`infinitePart`](../sig/DIVISOR.md#val-infinitepart) | `'a divisor -> 'a divisor` |
| val | [`isEffective`](../sig/DIVISOR.md#val-iseffective) | `'a divisor -> bool` |
| val | [`isZero`](../sig/DIVISOR.md#val-iszero) | `'a divisor -> bool` |
| val | [`lcm`](../sig/DIVISOR.md#val-lcm) | `'a divisor * 'a divisor -> 'a divisor` |
| val | [`leq`](../sig/DIVISOR.md#val-leq) | `'a divisor * 'a divisor -> bool` |
| val | [`neg`](../sig/DIVISOR.md#val-neg) | `'a divisor -> 'a divisor` |
| val | [`poleDivisor`](../sig/DIVISOR.md#val-poledivisor) | `'a AlgFunField.field * 'a AlgFunField.elt -> 'a divisor` |
| val | [`polePart`](../sig/DIVISOR.md#val-polepart) | `'a divisor -> 'a divisor` |
| val | [`principalDivisor`](../sig/DIVISOR.md#val-principaldivisor) | `'a AlgFunField.field * 'a AlgFunField.elt -> 'a divisor` |
| val | [`residue`](../sig/DIVISOR.md#val-residue) | `'a differential * 'a Places.place -> 'a Places.res_elt` |
| val | [`residueTrace`](../sig/DIVISOR.md#val-residuetrace) | `'a differential * 'a Places.place -> 'a` |
| val | [`scale`](../sig/DIVISOR.md#val-scale) | `int * 'a divisor -> 'a divisor` |
| val | [`sub`](../sig/DIVISOR.md#val-sub) | `'a divisor * 'a divisor -> 'a divisor` |
| val | [`support`](../sig/DIVISOR.md#val-support) | `'a divisor -> 'a Places.place list` |
| val | [`toList`](../sig/DIVISOR.md#val-tolist) | `'a divisor -> ('a Places.place * int) list` |
| val | [`toString`](../sig/DIVISOR.md#val-tostring) | `'a divisor -> string` |
| val | [`valuation`](../sig/DIVISOR.md#val-valuation) | `'a divisor * 'a Places.place -> int` |
| val | [`zero`](../sig/DIVISOR.md#val-zero) | `'a AlgFunField.field -> 'a divisor` |
| val | [`zeroDivisor`](../sig/DIVISOR.md#val-zerodivisor) | `'a AlgFunField.field * 'a AlgFunField.elt -> 'a divisor` |

---

<sub>Generated by runedoc from lib/math/funfield/divisor.sml; do not edit.</sub>
