# structure PolarisedVar

[Algebraic Geometry and Schemes](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **PolarisedVar**

|  |  |
| --- | --- |
| Signature | [`POLARISED_VAR`](../sig/POLARISED_VAR.md) |
| Status | required |
| Members | 40 |
| Tests | not listed |
| Source | [lib/math/scheme/polarised\_var.sml](../../../../../lib/math/scheme/polarised_var.sml) |

## Synopsis

```sml
structure PolarisedVar :> POLARISED_VAR
```

## Members

What each means is on [`POLARISED_VAR`](../sig/POLARISED_VAR.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`basket`](../sig/POLARISED_VAR.md#type-basket) | `{curves : curve_sing list, points : quotient_sing list}` |
| type | [`budget`](../sig/POLARISED_VAR.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxAmbientDim : int, maxBasisSize : int, maxBlowupSteps : int, maxDegree : int, maxFanCones : int, maxPoints : int, maxPrecisionBits : int, maxQuadratureNodes : int, maxTwistRange : int}` |
| type | [`curve_sing`](../sig/POLARISED_VAR.md#type-curve_sing) | `{degree : Rational.t, index : int, normalNum : int, weights : int list}` |
| type | [`graded_ring_family`](../sig/POLARISED_VAR.md#type-graded_ring_family) | `{basket : basket, codimension : int, equationDegrees : int list, family : variety_family, hilbert : hilbert_series, name : string, weights : int list}` |
| type | [`hilbert_series`](../sig/POLARISED_VAR.md#type-hilbert_series) | `{numerator : IntPoly.t, weights : int list}` |
| type | [`polarised_var`](../sig/POLARISED_VAR.md#type-polarised_var) | *a type of its own* |
| type | [`quotient_sing`](../sig/POLARISED_VAR.md#type-quotient_sing) | `{index : int, multiplicity : int, weights : int list}` |
| datatype | [`variety_family`](../sig/POLARISED_VAR.md#type-variety_family) | `K3Surface` &#124; `FanoThreefold` &#124; `CalabiYauThreefold` &#124; `CanonicalCurve` &#124; `GeneralPolarised` |
| val | [`basketAddCurve`](../sig/POLARISED_VAR.md#val-basketaddcurve) | `basket * curve_sing -> basket` |
| val | [`basketAddPoint`](../sig/POLARISED_VAR.md#val-basketaddpoint) | `basket * quotient_sing -> basket` |
| val | [`basketFromPoints`](../sig/POLARISED_VAR.md#val-basketfrompoints) | `(int * int list) list -> basket` |
| val | [`basketIndex`](../sig/POLARISED_VAR.md#val-basketindex) | `basket -> int` |
| val | [`basketOf`](../sig/POLARISED_VAR.md#val-basketof) | `polarised_var -> basket` |
| val | [`calabiYauFamilies`](../sig/POLARISED_VAR.md#val-calabiyaufamilies) | `budget -> {maxCodimension : int} -> graded_ring_family list` |
| val | [`calabiYauThreefoldHilbertSeries`](../sig/POLARISED_VAR.md#val-calabiyauthreefoldhilbertseries) | `budget -> {basket : basket, c2DotD : Rational.t, degree : Rational.t, h0 : int} -> hilbert_series` |
| val | [`canonicalWeight`](../sig/POLARISED_VAR.md#val-canonicalweight) | `polarised_var -> int` |
| val | [`checkHilbertConsistency`](../sig/POLARISED_VAR.md#val-checkhilbertconsistency) | `budget -> polarised_var * int -> bool` |
| val | [`codimension`](../sig/POLARISED_VAR.md#val-codimension) | `polarised_var -> int` |
| val | [`create`](../sig/POLARISED_VAR.md#val-create) | `budget -> {basket : basket, canonicalWeight : int, dim : int, family : variety_family, hilbert : hilbert_series, weights : int list} -> polarised_var` |
| val | [`degree`](../sig/POLARISED_VAR.md#val-degree) | `polarised_var -> Rational.t` |
| val | [`dimension`](../sig/POLARISED_VAR.md#val-dimension) | `polarised_var -> int` |
| val | [`emptyBasket`](../sig/POLARISED_VAR.md#val-emptybasket) | `basket` |
| val | [`expectedEquationDegrees`](../sig/POLARISED_VAR.md#val-expectedequationdegrees) | `polarised_var -> int list` |
| val | [`familyOf`](../sig/POLARISED_VAR.md#val-familyof) | `polarised_var -> variety_family` |
| val | [`fanoThreefoldFamilies`](../sig/POLARISED_VAR.md#val-fanothreefoldfamilies) | `budget -> {fanoIndex : int, maxCodimension : int} -> graded_ring_family list` |
| val | [`fanoThreefoldHilbertSeries`](../sig/POLARISED_VAR.md#val-fanothreefoldhilbertseries) | `budget -> {basket : basket, fanoIndex : int, initialGenera : IntInf.int list} -> hilbert_series` |
| val | [`findFirstGenerators`](../sig/POLARISED_VAR.md#val-findfirstgenerators) | `budget -> hilbert_series * int -> int list` |
| val | [`hilbertCoeffs`](../sig/POLARISED_VAR.md#val-hilbertcoeffs) | `budget -> hilbert_series * int -> IntInf.int vector` |
| val | [`hilbertNumerator`](../sig/POLARISED_VAR.md#val-hilbertnumerator) | `hilbert_series * int list -> IntPoly.t` |
| val | [`hilbertOf`](../sig/POLARISED_VAR.md#val-hilbertof) | `polarised_var -> hilbert_series` |
| val | [`hilbertSeriesFromData`](../sig/POLARISED_VAR.md#val-hilbertseriesfromdata) | `budget -> {basket : basket, canonicalWeight : int, dim : int, initialGenera : IntInf.int list} -> hilbert_series` |
| val | [`isCanonicalPoint`](../sig/POLARISED_VAR.md#val-iscanonicalpoint) | `quotient_sing -> bool` |
| val | [`isGorensteinBasket`](../sig/POLARISED_VAR.md#val-isgorensteinbasket) | `basket -> bool` |
| val | [`isGorensteinSeries`](../sig/POLARISED_VAR.md#val-isgorensteinseries) | `hilbert_series -> bool` |
| val | [`isTerminalPoint`](../sig/POLARISED_VAR.md#val-isterminalpoint) | `quotient_sing -> bool` |
| val | [`k3Families`](../sig/POLARISED_VAR.md#val-k3families) | `budget -> {maxCodimension : int, maxGenus : int} -> graded_ring_family list` |
| val | [`k3HilbertSeries`](../sig/POLARISED_VAR.md#val-k3hilbertseries) | `budget -> {basket : basket, genus : int} -> hilbert_series` |
| val | [`orbifoldCorrection`](../sig/POLARISED_VAR.md#val-orbifoldcorrection) | `quotient_sing * int * int -> Rational.t` |
| val | [`pointSingularity`](../sig/POLARISED_VAR.md#val-pointsingularity) | `int * int list -> quotient_sing` |
| val | [`weights`](../sig/POLARISED_VAR.md#val-weights) | `polarised_var -> int list` |

---

<sub>Generated by runedoc from lib/math/scheme/polarised\_var.sml; do not edit.</sub>
