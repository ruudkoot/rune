# structure MagmaCrvEllFun

[Magma V2.30 Arithmetic Geometry, Quaternion Orders, and Modular Forms Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaCrvEllFun**

|  |  |
| --- | --- |
| Signature | [`MAGMA_CRV_ELL_FUN`](../sig/MAGMA_CRV_ELL_FUN.md) |
| Status | required |
| Members | 46 |
| Tests | not listed |
| Source | [lib/compat/magma/arith/magma\_crv\_ell.sml](../../../../../lib/compat/magma/arith/magma_crv_ell.sml) |

## Synopsis

```sml
structure MagmaCrvEllFun :> MAGMA_CRV_ELL_FUN where type 'a curve = 'a EllFun.curve and type 'a alg_curve = 'a EllFun.alg_curve
```

Magma V2.30 typed Elliptic Curves over Function Fields compatibility facade (`H134`).

## Members

What each means is on [`MAGMA_CRV_ELL_FUN`](../sig/MAGMA_CRV_ELL_FUN.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`alg_curve`](../sig/MAGMA_CRV_ELL_FUN.md#type-alg_curve) | `'a EllFun.alg_curve` |
| type | [`alg_local_info`](../sig/MAGMA_CRV_ELL_FUN.md#type-alg_local_info) | `{condExp : int, discVal : int, kodairaSymbol : EllFun.kodaira, place : 'a Places.place, reduction : EllFun.reduction_type, tamagawa : int}` |
| type | [`conductor_divisor`](../sig/MAGMA_CRV_ELL_FUN.md#type-conductor_divisor) | `{degree : int, terms : ('a EllFun.place * int) list}` |
| type | [`curve`](../sig/MAGMA_CRV_ELL_FUN.md#type-curve) | `'a EllFun.curve` |
| type | [`kodaira`](../sig/MAGMA_CRV_ELL_FUN.md#type-kodaira) | `EllFun.kodaira` |
| type | [`l_function`](../sig/MAGMA_CRV_ELL_FUN.md#type-l_function) | `{analyticRank : int, degree : int, functionalEqOk : bool, poly : IntPoly.t, rootNumber : int}` |
| type | [`local_info`](../sig/MAGMA_CRV_ELL_FUN.md#type-local_info) | `{c4Val : int option, c6Val : int option, change : {r : 'a RatFunField.uni_elt, s : 'a RatFunField.uni_elt, t : 'a RatFunField.uni_elt, u : 'a RatFunField.uni_elt}, condExp : int, discVal : int, kodairaSymbol : EllFun.kodaira, minimalModel : {a1 : 'a RatFunField.uni_elt, a2 : 'a RatFunField.uni_elt, a3 : 'a RatFunField.uni_elt, a4 : 'a RatFunField.uni_elt, a6 : 'a RatFunField.uni_elt}, place : 'a EllFun.place, reduction : EllFun.reduction_type, tamagawa : int}` |
| type | [`place`](../sig/MAGMA_CRV_ELL_FUN.md#type-place) | `'a EllFun.place` |
| type | [`reduction_type`](../sig/MAGMA_CRV_ELL_FUN.md#type-reduction_type) | `EllFun.reduction_type` |
| type | [`selmer_bound`](../sig/MAGMA_CRV_ELL_FUN.md#type-selmer_bound) | `{rankUpperBound : int, shiodaTateBound : int, twoSelmerRank : int, usedTwoIsogeny : bool}` |
| type | [`torsion_info`](../sig/MAGMA_CRV_ELL_FUN.md#type-torsion_info) | `{gens : 'a RatFunField.uni_elt Ell.point list, group : {freeRank : int, invariants : IntInf.int list}, points : 'a RatFunField.uni_elt Ell.point list}` |
| val | [`Add`](../sig/MAGMA_CRV_ELL_FUN.md#val-add) | `'a EllFun.curve * 'a RatFunField.uni_elt Ell.point * 'a RatFunField.uni_elt Ell.point -> 'a RatFunField.uni_elt Ell.point` |
| val | [`AlgAdd`](../sig/MAGMA_CRV_ELL_FUN.md#val-algadd) | `'a EllFun.alg_curve * 'a AlgFunField.elt Ell.point * 'a AlgFunField.elt Ell.point -> 'a AlgFunField.elt Ell.point` |
| val | [`AlgConductor`](../sig/MAGMA_CRV_ELL_FUN.md#val-algconductor) | `'a EllFun.alg_curve -> 'a Divisor.divisor` |
| val | [`AlgLocalInformation`](../sig/MAGMA_CRV_ELL_FUN.md#val-alglocalinformation) | `'a EllFun.alg_curve * 'a Places.place -> 'a alg_local_info` |
| val | [`AlgModel`](../sig/MAGMA_CRV_ELL_FUN.md#val-algmodel) | `'a EllFun.alg_curve -> {a1 : 'a AlgFunField.elt, a2 : 'a AlgFunField.elt, a3 : 'a AlgFunField.elt, a4 : 'a AlgFunField.elt, a6 : 'a AlgFunField.elt}` |
| val | [`BadPlaces`](../sig/MAGMA_CRV_ELL_FUN.md#val-badplaces) | `'a EllFun.curve -> 'a EllFun.place list` |
| val | [`BaseField`](../sig/MAGMA_CRV_ELL_FUN.md#val-basefield) | `'a EllFun.curve -> 'a RatFunField.uni_field` |
| val | [`ChangeCurve`](../sig/MAGMA_CRV_ELL_FUN.md#val-changecurve) | `'a EllFun.curve * {r : 'a RatFunField.uni_elt, s : 'a RatFunField.uni_elt, t : 'a RatFunField.uni_elt, u : 'a RatFunField.uni_elt} -> 'a EllFun.curve` |
| val | [`ChangePoint`](../sig/MAGMA_CRV_ELL_FUN.md#val-changepoint) | `'a EllFun.curve * 'a RatFunField.uni_elt Ell.point * {r : 'a RatFunField.uni_elt, s : 'a RatFunField.uni_elt, t : 'a RatFunField.uni_elt, u : 'a RatFunField.uni_elt} -> 'a RatFunField.uni_elt Ell.point` |
| val | [`Conductor`](../sig/MAGMA_CRV_ELL_FUN.md#val-conductor) | `'a EllFun.curve -> 'a conductor_divisor` |
| val | [`Discriminant`](../sig/MAGMA_CRV_ELL_FUN.md#val-discriminant) | `'a EllFun.curve -> 'a RatFunField.uni_elt` |
| val | [`EllipticCurveAlgFun`](../sig/MAGMA_CRV_ELL_FUN.md#val-ellipticcurvealgfun) | `'a AlgFunField.field * {a1 : 'a AlgFunField.elt, a2 : 'a AlgFunField.elt, a3 : 'a AlgFunField.elt, a4 : 'a AlgFunField.elt, a6 : 'a AlgFunField.elt} -> 'a EllFun.alg_curve` |
| val | [`EllipticCurveFF`](../sig/MAGMA_CRV_ELL_FUN.md#val-ellipticcurveff) | `FiniteField.field * FiniteField.elt RatFunField.uni_field * {a1 : FiniteField.elt RatFunField.uni_elt, a2 : FiniteField.elt RatFunField.uni_elt, a3 : FiniteField.elt RatFunField.uni_elt, a4 : FiniteField.elt RatFunField.uni_elt, a6 : FiniteField.elt RatFunField.uni_elt} -> FiniteField.elt EllFun.curve` |
| val | [`EllipticCurveQ`](../sig/MAGMA_CRV_ELL_FUN.md#val-ellipticcurveq) | `Rational.t RatFunField.uni_field * {a1 : Rational.t RatFunField.uni_elt, a2 : Rational.t RatFunField.uni_elt, a3 : Rational.t RatFunField.uni_elt, a4 : Rational.t RatFunField.uni_elt, a6 : Rational.t RatFunField.uni_elt} -> Rational.t EllFun.curve` |
| val | [`GeometricEulerCharacteristic`](../sig/MAGMA_CRV_ELL_FUN.md#val-geometriceulercharacteristic) | `'a EllFun.curve -> int` |
| val | [`Height`](../sig/MAGMA_CRV_ELL_FUN.md#val-height) | `'a EllFun.curve * 'a RatFunField.uni_elt Ell.point -> Rational.t` |
| val | [`HeightPairing`](../sig/MAGMA_CRV_ELL_FUN.md#val-heightpairing) | `'a EllFun.curve * 'a RatFunField.uni_elt Ell.point * 'a RatFunField.uni_elt Ell.point -> Rational.t` |
| val | [`IsConstantCurve`](../sig/MAGMA_CRV_ELL_FUN.md#val-isconstantcurve) | `'a EllFun.curve -> bool` |
| val | [`IsIsotrivial`](../sig/MAGMA_CRV_ELL_FUN.md#val-isisotrivial) | `'a EllFun.curve -> bool` |
| val | [`IsOnCurve`](../sig/MAGMA_CRV_ELL_FUN.md#val-isoncurve) | `'a EllFun.curve * 'a RatFunField.uni_elt Ell.point -> bool` |
| val | [`KodairaSymbol`](../sig/MAGMA_CRV_ELL_FUN.md#val-kodairasymbol) | `'a EllFun.curve * 'a EllFun.place -> EllFun.kodaira` |
| val | [`KodairaToString`](../sig/MAGMA_CRV_ELL_FUN.md#val-kodairatostring) | `EllFun.kodaira -> string` |
| val | [`LFunction`](../sig/MAGMA_CRV_ELL_FUN.md#val-lfunction) | `FiniteField.elt EllFun.curve -> l_function` |
| val | [`LocalInformation`](../sig/MAGMA_CRV_ELL_FUN.md#val-localinformation) | `'a EllFun.curve * 'a EllFun.place -> 'a local_info` |
| val | [`MinimalModel`](../sig/MAGMA_CRV_ELL_FUN.md#val-minimalmodel) | `'a EllFun.curve -> 'a EllFun.curve * {r : 'a RatFunField.uni_elt, s : 'a RatFunField.uni_elt, t : 'a RatFunField.uni_elt, u : 'a RatFunField.uni_elt}` |
| val | [`Neg`](../sig/MAGMA_CRV_ELL_FUN.md#val-neg) | `'a EllFun.curve * 'a RatFunField.uni_elt Ell.point -> 'a RatFunField.uni_elt Ell.point` |
| val | [`PlaceDegree`](../sig/MAGMA_CRV_ELL_FUN.md#val-placedegree) | `'a EllFun.place -> int` |
| val | [`PointEqual`](../sig/MAGMA_CRV_ELL_FUN.md#val-pointequal) | `'a EllFun.curve * 'a RatFunField.uni_elt Ell.point * 'a RatFunField.uni_elt Ell.point -> bool` |
| val | [`ScalarMul`](../sig/MAGMA_CRV_ELL_FUN.md#val-scalarmul) | `'a EllFun.curve * 'a RatFunField.uni_elt Ell.point * IntInf.int -> 'a RatFunField.uni_elt Ell.point` |
| val | [`Sub`](../sig/MAGMA_CRV_ELL_FUN.md#val-sub) | `'a EllFun.curve * 'a RatFunField.uni_elt Ell.point * 'a RatFunField.uni_elt Ell.point -> 'a RatFunField.uni_elt Ell.point` |
| val | [`TamagawaNumber`](../sig/MAGMA_CRV_ELL_FUN.md#val-tamagawanumber) | `'a EllFun.curve * 'a EllFun.place -> int` |
| val | [`TorsionSubgroup`](../sig/MAGMA_CRV_ELL_FUN.md#val-torsionsubgroup) | `'a EllFun.curve -> 'a torsion_info` |
| val | [`TwoSelmerGroup`](../sig/MAGMA_CRV_ELL_FUN.md#val-twoselmergroup) | `'a EllFun.curve -> selmer_bound` |
| val | [`WeierstrassModel`](../sig/MAGMA_CRV_ELL_FUN.md#val-weierstrassmodel) | `'a EllFun.curve -> {a1 : 'a RatFunField.uni_elt, a2 : 'a RatFunField.uni_elt, a3 : 'a RatFunField.uni_elt, a4 : 'a RatFunField.uni_elt, a6 : 'a RatFunField.uni_elt}` |
| val | [`jInvariant`](../sig/MAGMA_CRV_ELL_FUN.md#val-jinvariant) | `'a EllFun.curve -> 'a RatFunField.uni_elt` |

---

<sub>Generated by runedoc from lib/compat/magma/arith/magma\_crv\_ell.sml; do not edit.</sub>
