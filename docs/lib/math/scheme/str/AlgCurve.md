# structure AlgCurve

[Algebraic Geometry and Schemes](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **AlgCurve**

|  |  |
| --- | --- |
| Signature | [`ALG_CURVE`](../sig/ALG_CURVE.md) |
| Status | required |
| Members | 49 |
| Tests | not listed |
| Source | [lib/math/scheme/alg\_curve.sml](../../../../../lib/math/scheme/alg_curve.sml) |

## Synopsis

```sml
structure AlgCurve :> ALG_CURVE where type 'a ambient = 'a Scheme.ambient where type 'a scheme = 'a Scheme.scheme where type 'a scheme_map = 'a SchemeMap.scheme_map where type 'a linear_system = 'a LinearSystem.linear_system
```

## Members

What each means is on [`ALG_CURVE`](../sig/ALG_CURVE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`ambient`](../sig/ALG_CURVE.md#type-ambient) | `'a Scheme.ambient` |
| type | [`aut_group_info`](../sig/ALG_CURVE.md#type-aut_group_info) | `{generators : 'a curve_aut list, order : IntInf.int, permAction : Perm.t list}` |
| type | [`budget`](../sig/ALG_CURVE.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxAmbientDim : int, maxBasisSize : int, maxBlowupSteps : int, maxDegree : int, maxFanCones : int, maxPoints : int, maxPrecisionBits : int, maxQuadratureNodes : int, maxTwistRange : int}` |
| type | [`curve`](../sig/ALG_CURVE.md#type-curve) | *a type of its own* |
| type | [`curve_aut`](../sig/ALG_CURVE.md#type-curve_aut) | `{orderOpt : int option, schemeMap : 'a SchemeMap.scheme_map}` |
| type | [`divisor_group`](../sig/ALG_CURVE.md#type-divisor_group) | `{canonicalDivisor : 'a Divisor.divisor, curve : 'a curve, funField : 'a AlgFunField.field}` |
| type | [`hyperelliptic_info`](../sig/ALG_CURVE.md#type-hyperelliptic_info) | `{isHyperelliptic : bool, isomorphism : 'a SchemeMap.scheme_map option, weierstrassModel : 'a curve option}` |
| type | [`linear_system`](../sig/ALG_CURVE.md#type-linear_system) | `'a LinearSystem.linear_system` |
| type | [`point`](../sig/ALG_CURVE.md#type-point) | `'a vector` |
| type | [`rr_space`](../sig/ALG_CURVE.md#type-rr_space) | `{basis : 'a AlgFunField.elt vector, dim : int, divisor : 'a Divisor.divisor, map : {imageGensOpt : 'a AlgFunField.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a vector list option, kind : MathMap.hom_kind, map : {applyOpt : 'a vector -> 'a AlgFunField.elt option, codomainName : string, domainName : string, preimageOpt : ('a AlgFunField.elt -> 'a vector option) option}}}` |
| type | [`scheme`](../sig/ALG_CURVE.md#type-scheme) | `'a Scheme.scheme` |
| type | [`scheme_map`](../sig/ALG_CURVE.md#type-scheme_map) | `'a SchemeMap.scheme_map` |
| type | [`singular_point`](../sig/ALG_CURVE.md#type-singular_point) | `{deltaInvariant : int, isCusp : bool, isNode : bool, multiplicity : int, point : 'a vector}` |
| type | [`weierstrass_point`](../sig/ALG_CURVE.md#type-weierstrass_point) | `{gaps : int list, place : 'a Places.place, weight : int}` |
| val | [`adjointLinearSystem`](../sig/ALG_CURVE.md#val-adjointlinearsystem) | `budget -> 'a curve * int -> ('a LinearSystem.linear_system, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`affinePlaneCurve`](../sig/ALG_CURVE.md#val-affineplanecurve) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * string vector * 'a MPoly.mpoly -> 'a curve` |
| val | [`ambientOf`](../sig/ALG_CURVE.md#val-ambientof) | `'a curve -> 'a Scheme.ambient` |
| val | [`arithmeticGenus`](../sig/ALG_CURVE.md#val-arithmeticgenus) | `budget -> 'a curve -> (int, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`automorphismGroup`](../sig/ALG_CURVE.md#val-automorphismgroup) | `budget -> 'a curve -> ('a aut_group_info, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`canonicalImage`](../sig/ALG_CURVE.md#val-canonicalimage) | `budget -> 'a curve -> ('a curve * 'a SchemeMap.scheme_map, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`canonicalMap`](../sig/ALG_CURVE.md#val-canonicalmap) | `budget -> 'a curve -> ('a SchemeMap.scheme_map, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`definingPolyOpt`](../sig/ALG_CURVE.md#val-definingpolyopt) | `'a curve -> 'a MPoly.mpoly option` |
| val | [`degree`](../sig/ALG_CURVE.md#val-degree) | `budget -> 'a curve -> (IntInf.int, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`divisorFromPlaces`](../sig/ALG_CURVE.md#val-divisorfromplaces) | `'a divisor_group * ('a Places.place * int) list -> 'a Divisor.divisor` |
| val | [`divisorGroup`](../sig/ALG_CURVE.md#val-divisorgroup) | `budget -> 'a curve -> ('a divisor_group, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`fromFunctionField`](../sig/ALG_CURVE.md#val-fromfunctionfield) | `budget -> 'a AlgFunField.field -> ('a curve, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`fromScheme`](../sig/ALG_CURVE.md#val-fromscheme) | `budget -> 'a Scheme.scheme -> ('a curve, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`functionField`](../sig/ALG_CURVE.md#val-functionfield) | `budget -> 'a curve -> ('a AlgFunField.field, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`geometricGenus`](../sig/ALG_CURVE.md#val-geometricgenus) | `budget -> 'a curve -> (int, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`intersectionNumber`](../sig/ALG_CURVE.md#val-intersectionnumber) | `budget -> 'a curve * 'a curve * 'a vector -> (int, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`isGeometricallyIrreducible`](../sig/ALG_CURVE.md#val-isgeometricallyirreducible) | `budget -> ('a vector -> 'a * ('a vector * int) list) -> 'a curve -> bool` |
| val | [`isHyperelliptic`](../sig/ALG_CURVE.md#val-ishyperelliptic) | `budget -> 'a curve -> ('a hyperelliptic_info, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`isIsomorphic`](../sig/ALG_CURVE.md#val-isisomorphic) | `budget -> 'a curve * 'a curve -> (bool * 'a SchemeMap.scheme_map option, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`isNonsingular`](../sig/ALG_CURVE.md#val-isnonsingular) | `budget -> 'a curve -> bool` |
| val | [`isPlaneCurve`](../sig/ALG_CURVE.md#val-isplanecurve) | `'a curve -> bool` |
| val | [`multiplicityAt`](../sig/ALG_CURVE.md#val-multiplicityat) | `'a curve * 'a vector -> int` |
| val | [`parametrizeRational`](../sig/ALG_CURVE.md#val-parametrizerational) | `budget -> 'a curve * 'a vector option -> ('a SchemeMap.scheme_map option, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`places`](../sig/ALG_CURVE.md#val-places) | `budget -> 'a curve * int -> ('a Places.place list, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`placesAtPoint`](../sig/ALG_CURVE.md#val-placesatpoint) | `budget -> 'a curve * 'a vector -> ('a Places.place list, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`planeCurve`](../sig/ALG_CURVE.md#val-planecurve) | `'a Scheme.ambient * 'a MPoly.mpoly -> 'a curve` |
| val | [`principalDivisor`](../sig/ALG_CURVE.md#val-principaldivisor) | `'a divisor_group * 'a AlgFunField.elt -> 'a Divisor.divisor` |
| val | [`projectivePlaneCurve`](../sig/ALG_CURVE.md#val-projectiveplanecurve) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * string vector * 'a MPoly.mpoly -> 'a curve` |
| val | [`rationalPoints`](../sig/ALG_CURVE.md#val-rationalpoints) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> 'a curve -> ('a vector list, 'a vector list) MathError.decision` |
| val | [`riemannRochSpace`](../sig/ALG_CURVE.md#val-riemannrochspace) | `budget -> 'a curve * 'a Divisor.divisor -> ('a rr_space, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`singularPoints`](../sig/ALG_CURVE.md#val-singularpoints) | `budget -> ('a vector -> 'a * ('a vector * int) list) -> 'a curve -> ('a singular_point list, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`tangentCone`](../sig/ALG_CURVE.md#val-tangentcone) | `'a curve * 'a vector -> 'a MPoly.mpoly` |
| val | [`toScheme`](../sig/ALG_CURVE.md#val-toscheme) | `'a curve -> 'a Scheme.scheme` |
| val | [`weierstrassPoints`](../sig/ALG_CURVE.md#val-weierstrasspoints) | `budget -> 'a curve -> ('a weierstrass_point list, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`zetaNumerator`](../sig/ALG_CURVE.md#val-zetanumerator) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> 'a curve -> (IntPoly.t, 'a vector list) MathError.decision` |

---

<sub>Generated by runedoc from lib/math/scheme/alg\_curve.sml; do not edit.</sub>
