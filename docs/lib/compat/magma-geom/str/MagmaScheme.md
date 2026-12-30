# structure MagmaScheme

[Magma Geometry, Algebraic Geometry, Polytopes, and Topology Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaScheme**

|  |  |
| --- | --- |
| Signature | [`MAGMA_SCHEME`](../sig/MAGMA_SCHEME.md) |
| Status | required |
| Members | 40 |
| Tests | not listed |
| Source | [lib/compat/magma/geom/magma\_scheme.sml](../../../../../lib/compat/magma/geom/magma_scheme.sml) |

## Synopsis

```sml
structure MagmaScheme :> MAGMA_SCHEME where type 'a amb = 'a Scheme.ambient and type 'a sch = 'a Scheme.scheme and type 'a map_sch = 'a SchemeMap.scheme_map and type 'a lin_sys = 'a LinearSystem.linear_system
```

Typed Magma V2.30 schemes, scheme maps, and linear systems facade (`H122`),
dispatching directly to [`Scheme`](../sig/MAGMA_SCHEME.md#val-scheme), [`SchemeMap`](../../../math/scheme/str/SchemeMap.md), and [`LinearSystem`](../sig/MAGMA_SCHEME.md#val-linearsystem).

## Members

What each means is on [`MAGMA_SCHEME`](../sig/MAGMA_SCHEME.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`amb`](../sig/MAGMA_SCHEME.md#type-amb) | `'a Scheme.ambient` |
| type | [`blowup_data`](../sig/MAGMA_SCHEME.md#type-blowup_data) | `{ambient : 'a Scheme.ambient, blownUp : 'a Scheme.scheme, center : 'a Scheme.scheme, exceptionalDivisor : 'a Scheme.scheme}` |
| type | [`budget`](../sig/MAGMA_SCHEME.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxAmbientDim : int, maxBasisSize : int, maxBlowupSteps : int, maxDegree : int, maxFanCones : int, maxPoints : int, maxPrecisionBits : int, maxQuadratureNodes : int, maxTwistRange : int}` |
| type | [`lin_sys`](../sig/MAGMA_SCHEME.md#type-lin_sys) | `'a LinearSystem.linear_system` |
| type | [`map_sch`](../sig/MAGMA_SCHEME.md#type-map_sch) | `'a SchemeMap.scheme_map` |
| type | [`sch`](../sig/MAGMA_SCHEME.md#type-sch) | `'a Scheme.scheme` |
| val | [`AffineSpace`](../sig/MAGMA_SCHEME.md#val-affinespace) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * string vector -> 'a Scheme.ambient` |
| val | [`AmbientSpace`](../sig/MAGMA_SCHEME.md#val-ambientspace) | `'a Scheme.scheme -> 'a Scheme.ambient` |
| val | [`ArithmeticGenus`](../sig/MAGMA_SCHEME.md#val-arithmeticgenus) | `budget * 'a Scheme.scheme -> (int, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`BaseScheme`](../sig/MAGMA_SCHEME.md#val-basescheme) | `budget * 'a SchemeMap.scheme_map -> ('a Scheme.scheme, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`Blowup`](../sig/MAGMA_SCHEME.md#val-blowup) | `budget * 'a Scheme.scheme * 'a Scheme.scheme -> ('a blowup_data, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`Compose`](../sig/MAGMA_SCHEME.md#val-compose) | `'a SchemeMap.scheme_map * 'a SchemeMap.scheme_map -> 'a SchemeMap.scheme_map` |
| val | [`DefiningEquations`](../sig/MAGMA_SCHEME.md#val-definingequations) | `'a Scheme.scheme -> 'a MPoly.mpoly list` |
| val | [`Degree`](../sig/MAGMA_SCHEME.md#val-degree) | `budget * 'a Scheme.scheme -> (IntInf.int, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`Difference`](../sig/MAGMA_SCHEME.md#val-difference) | `budget * 'a Scheme.scheme * 'a Scheme.scheme -> ('a Scheme.scheme, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`Dimension`](../sig/MAGMA_SCHEME.md#val-dimension) | `budget * 'a Scheme.scheme -> (int, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`Evaluate`](../sig/MAGMA_SCHEME.md#val-evaluate) | `'a SchemeMap.scheme_map * 'a vector -> 'a vector option` |
| val | [`Graph`](../sig/MAGMA_SCHEME.md#val-graph) | `budget * 'a SchemeMap.scheme_map -> ('a Scheme.scheme, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`Image`](../sig/MAGMA_SCHEME.md#val-image) | `budget * 'a SchemeMap.scheme_map -> ('a Scheme.scheme, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`IrreducibleComponents`](../sig/MAGMA_SCHEME.md#val-irreduciblecomponents) | `budget * ('a vector -> 'a * ('a vector * int) list) * 'a Scheme.scheme -> ('a Scheme.scheme list, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`IsInvertible`](../sig/MAGMA_SCHEME.md#val-isinvertible) | `budget * 'a SchemeMap.scheme_map -> (bool * 'a SchemeMap.scheme_map option, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`IsIrreducible`](../sig/MAGMA_SCHEME.md#val-isirreducible) | `budget * ('a vector -> 'a * ('a vector * int) list) * 'a Scheme.scheme -> bool` |
| val | [`IsNonsingular`](../sig/MAGMA_SCHEME.md#val-isnonsingular) | `budget * 'a Scheme.scheme -> bool` |
| val | [`IsReduced`](../sig/MAGMA_SCHEME.md#val-isreduced) | `budget * ('a vector -> 'a * ('a vector * int) list) * 'a Scheme.scheme -> bool` |
| val | [`Join`](../sig/MAGMA_SCHEME.md#val-join) | `budget * 'a Scheme.scheme * 'a Scheme.scheme -> ('a Scheme.scheme, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`LinearSystem`](../sig/MAGMA_SCHEME.md#val-linearsystem) | `'a Scheme.ambient * int -> 'a LinearSystem.linear_system` |
| val | [`LinearSystemMap`](../sig/MAGMA_SCHEME.md#val-linearsystemmap) | `'a LinearSystem.linear_system * 'a Scheme.scheme -> 'a SchemeMap.scheme_map` |
| val | [`LinearSystemThroughPoints`](../sig/MAGMA_SCHEME.md#val-linearsystemthroughpoints) | `'a LinearSystem.linear_system * ('a vector * int) list -> 'a LinearSystem.linear_system` |
| val | [`Map`](../sig/MAGMA_SCHEME.md#val-map) | `'a Scheme.scheme * 'a Scheme.scheme * 'a MPoly.mpoly vector -> 'a SchemeMap.scheme_map` |
| val | [`Meet`](../sig/MAGMA_SCHEME.md#val-meet) | `budget * 'a Scheme.scheme * 'a Scheme.scheme -> ('a Scheme.scheme, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`PointSearch`](../sig/MAGMA_SCHEME.md#val-pointsearch) | `budget * IntInf.int * Rational.t Scheme.scheme -> (Rational.t vector list, Rational.t vector list) MathError.decision` |
| val | [`PointsOverAlgebraicClosure`](../sig/MAGMA_SCHEME.md#val-pointsoveralgebraicclosure) | `budget * 'a AlgClosure.closure * 'a Scheme.scheme -> ('a AlgClosure.closure * 'a AlgClosure.elt vector list, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`ProductProjectiveSpace`](../sig/MAGMA_SCHEME.md#val-productprojectivespace) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * string vector * int vector -> 'a Scheme.ambient` |
| val | [`ProjectiveSpace`](../sig/MAGMA_SCHEME.md#val-projectivespace) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * string vector -> 'a Scheme.ambient` |
| val | [`Pullback`](../sig/MAGMA_SCHEME.md#val-pullback) | `budget * 'a SchemeMap.scheme_map * 'a Scheme.scheme -> ('a Scheme.scheme, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`RationalPoints`](../sig/MAGMA_SCHEME.md#val-rationalpoints) | `budget * {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * 'a Scheme.scheme -> ('a vector list, 'a vector list) MathError.decision` |
| val | [`Scheme`](../sig/MAGMA_SCHEME.md#val-scheme) | `'a Scheme.ambient * 'a MPoly.mpoly list -> 'a Scheme.scheme` |
| val | [`Sections`](../sig/MAGMA_SCHEME.md#val-sections) | `'a LinearSystem.linear_system -> 'a MPoly.mpoly vector` |
| val | [`SingularSubscheme`](../sig/MAGMA_SCHEME.md#val-singularsubscheme) | `budget * 'a Scheme.scheme -> ('a Scheme.scheme, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`WeightedProjectiveSpace`](../sig/MAGMA_SCHEME.md#val-weightedprojectivespace) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * string vector * int vector -> 'a Scheme.ambient` |

---

<sub>Generated by runedoc from lib/compat/magma/geom/magma\_scheme.sml; do not edit.</sub>
