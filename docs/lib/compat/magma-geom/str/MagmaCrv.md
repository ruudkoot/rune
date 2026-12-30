# structure MagmaCrv

[Magma Geometry, Algebraic Geometry, Polytopes, and Topology Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaCrv**

|  |  |
| --- | --- |
| Signature | [`MAGMA_CRV`](../sig/MAGMA_CRV.md) |
| Status | required |
| Members | 23 |
| Tests | not listed |
| Source | [lib/compat/magma/geom/magma\_crv.sml](../../../../../lib/compat/magma/geom/magma_crv.sml) |

## Synopsis

```sml
structure MagmaCrv :> MAGMA_CRV where type 'a amb = 'a Scheme.ambient and type 'a crv = 'a AlgCurve.curve and type 'a map_sch = 'a SchemeMap.scheme_map
```

Typed Magma V2.30 algebraic curve facade (`H124`: `Crv`), dispatching
directly to [`AlgCurve`](../../../math/scheme/str/AlgCurve.md).

## Members

What each means is on [`MAGMA_CRV`](../sig/MAGMA_CRV.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`amb`](../sig/MAGMA_CRV.md#type-amb) | `'a Scheme.ambient` |
| type | [`budget`](../sig/MAGMA_CRV.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxAmbientDim : int, maxBasisSize : int, maxBlowupSteps : int, maxDegree : int, maxFanCones : int, maxPoints : int, maxPrecisionBits : int, maxQuadratureNodes : int, maxTwistRange : int}` |
| type | [`crv`](../sig/MAGMA_CRV.md#type-crv) | `'a AlgCurve.curve` |
| type | [`map_sch`](../sig/MAGMA_CRV.md#type-map_sch) | `'a SchemeMap.scheme_map` |
| type | [`sing_pt`](../sig/MAGMA_CRV.md#type-sing_pt) | `{deltaInvariant : int, isCusp : bool, isNode : bool, multiplicity : int, point : 'a vector}` |
| type | [`weierstrass_pt`](../sig/MAGMA_CRV.md#type-weierstrass_pt) | `{gaps : int list, place : 'a Places.place, weight : int}` |
| val | [`ArithmeticGenus`](../sig/MAGMA_CRV.md#val-arithmeticgenus) | `budget * 'a AlgCurve.curve -> (int, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`AutomorphismGroup`](../sig/MAGMA_CRV.md#val-automorphismgroup) | `budget * 'a AlgCurve.curve -> (IntInf.int * Perm.t list * 'a SchemeMap.scheme_map list, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`CanonicalImage`](../sig/MAGMA_CRV.md#val-canonicalimage) | `budget * 'a AlgCurve.curve -> ('a AlgCurve.curve * 'a SchemeMap.scheme_map, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`CanonicalMap`](../sig/MAGMA_CRV.md#val-canonicalmap) | `budget * 'a AlgCurve.curve -> ('a SchemeMap.scheme_map, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`Curve`](../sig/MAGMA_CRV.md#val-curve) | `'a Scheme.ambient * 'a MPoly.mpoly -> 'a AlgCurve.curve` |
| val | [`Degree`](../sig/MAGMA_CRV.md#val-degree) | `budget * 'a AlgCurve.curve -> (IntInf.int, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`FunctionField`](../sig/MAGMA_CRV.md#val-functionfield) | `budget * 'a AlgCurve.curve -> ('a AlgFunField.field, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`Genus`](../sig/MAGMA_CRV.md#val-genus) | `budget * 'a AlgCurve.curve -> (int, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`IsHyperelliptic`](../sig/MAGMA_CRV.md#val-ishyperelliptic) | `budget * 'a AlgCurve.curve -> (bool * ('a AlgCurve.curve * 'a SchemeMap.scheme_map) option, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`IsIsomorphic`](../sig/MAGMA_CRV.md#val-isisomorphic) | `budget * 'a AlgCurve.curve * 'a AlgCurve.curve -> (bool * 'a SchemeMap.scheme_map option, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`LPolynomial`](../sig/MAGMA_CRV.md#val-lpolynomial) | `budget * {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * 'a AlgCurve.curve -> (IntPoly.t, 'a vector list) MathError.decision` |
| val | [`Parametrization`](../sig/MAGMA_CRV.md#val-parametrization) | `budget * 'a AlgCurve.curve * 'a vector option -> ('a SchemeMap.scheme_map option, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`Places`](../sig/MAGMA_CRV.md#val-places) | `budget * 'a AlgCurve.curve * int -> ('a Places.place list, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`RationalPoints`](../sig/MAGMA_CRV.md#val-rationalpoints) | `budget * {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * 'a AlgCurve.curve -> ('a vector list, 'a vector list) MathError.decision` |
| val | [`RiemannRochSpace`](../sig/MAGMA_CRV.md#val-riemannrochspace) | `budget * 'a AlgCurve.curve * 'a Divisor.divisor -> (int * 'a AlgFunField.elt vector * {imageGensOpt : 'a AlgFunField.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a vector list option, kind : MathMap.hom_kind, map : {applyOpt : 'a vector -> 'a AlgFunField.elt option, codomainName : string, domainName : string, preimageOpt : ('a AlgFunField.elt -> 'a vector option) option}}, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`SingularPoints`](../sig/MAGMA_CRV.md#val-singularpoints) | `budget * ('a vector -> 'a * ('a vector * int) list) * 'a AlgCurve.curve -> ('a sing_pt list, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`WeierstrassPoints`](../sig/MAGMA_CRV.md#val-weierstrasspoints) | `budget * 'a AlgCurve.curve -> ('a weierstrass_pt list, 'a GroebnerCtx.poly list) MathError.decision` |

---

<sub>Generated by runedoc from lib/compat/magma/geom/magma\_crv.sml; do not edit.</sub>
