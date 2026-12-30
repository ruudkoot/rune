# structure ToricVar

[Algebraic Geometry and Schemes](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **ToricVar**

|  |  |
| --- | --- |
| Signature | [`TORIC_VAR`](../sig/TORIC_VAR.md) |
| Status | required |
| Members | 72 |
| Tests | not listed |
| Source | [lib/math/scheme/toric\_var.sml](../../../../../lib/math/scheme/toric_var.sml) |

## Synopsis

```sml
structure ToricVar :> TORIC_VAR where type 'a scheme = 'a Scheme.scheme
```

## Members

What each means is on [`TORIC_VAR`](../sig/TORIC_VAR.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/TORIC_VAR.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxAmbientDim : int, maxBasisSize : int, maxBlowupSteps : int, maxDegree : int, maxFanCones : int, maxPoints : int, maxPrecisionBits : int, maxQuadratureNodes : int, maxTwistRange : int}` |
| type | [`cox_ring_data`](../sig/TORIC_VAR.md#type-cox_ring_data) | `{divisorClassGroup : {freeRank : int, invariants : IntInf.int list}, gradingMatrix : IntMat.t, irrelevantIdealGens : int list list, ringSpec : {vars : string vector}}` |
| type | [`lattice_pair`](../sig/TORIC_VAR.md#type-lattice_pair) | `{dim : int, mName : string, nName : string}` |
| type | [`picard_info`](../sig/TORIC_VAR.md#type-picard_info) | `{classGroup : {freeRank : int, invariants : IntInf.int list}, classRank : int, picardGroup : {freeRank : int, invariants : IntInf.int list}, picardRank : int}` |
| type | [`scheme`](../sig/TORIC_VAR.md#type-scheme) | `'a Scheme.scheme` |
| type | [`toric_divisor`](../sig/TORIC_VAR.md#type-toric_divisor) | *a type of its own* |
| type | [`toric_map`](../sig/TORIC_VAR.md#type-toric_map) | *a type of its own* |
| type | [`toric_var`](../sig/TORIC_VAR.md#type-toric_var) | *a type of its own* |
| val | [`addDivisor`](../sig/TORIC_VAR.md#val-adddivisor) | `toric_divisor * toric_divisor -> toric_divisor` |
| val | [`anticanonicalDivisor`](../sig/TORIC_VAR.md#val-anticanonicaldivisor) | `toric_var -> toric_divisor` |
| val | [`bettiNumbers`](../sig/TORIC_VAR.md#val-bettinumbers) | `toric_var -> int list` |
| val | [`blowupRay`](../sig/TORIC_VAR.md#val-blowupray) | `budget -> toric_var * IntInf.int vector -> toric_var * toric_map` |
| val | [`canonicalDivisor`](../sig/TORIC_VAR.md#val-canonicaldivisor) | `toric_var -> toric_divisor` |
| val | [`cartierIndex`](../sig/TORIC_VAR.md#val-cartierindex) | `toric_divisor -> IntInf.int option` |
| val | [`composeToricMap`](../sig/TORIC_VAR.md#val-composetoricmap) | `toric_map * toric_map -> toric_map` |
| val | [`coxRing`](../sig/TORIC_VAR.md#val-coxring) | `toric_var -> cox_ring_data` |
| val | [`coxVarNames`](../sig/TORIC_VAR.md#val-coxvarnames) | `toric_var -> string vector` |
| val | [`dimension`](../sig/TORIC_VAR.md#val-dimension) | `toric_var -> int` |
| val | [`divisorClassGroup`](../sig/TORIC_VAR.md#val-divisorclassgroup) | `toric_var -> {freeRank : int, invariants : IntInf.int list}` |
| val | [`divisorCoeffs`](../sig/TORIC_VAR.md#val-divisorcoeffs) | `toric_divisor -> IntInf.int vector` |
| val | [`divisorFromCoeffs`](../sig/TORIC_VAR.md#val-divisorfromcoeffs) | `toric_var * IntInf.int vector -> toric_divisor` |
| val | [`dualLattices`](../sig/TORIC_VAR.md#val-duallattices) | `toric_var -> lattice_pair` |
| val | [`effectiveCone`](../sig/TORIC_VAR.md#val-effectivecone) | `budget -> toric_var -> Cone.t` |
| val | [`eulerCharacteristic`](../sig/TORIC_VAR.md#val-eulercharacteristic) | `toric_var -> int` |
| val | [`fan`](../sig/TORIC_VAR.md#val-fan) | `toric_var -> Cone.fan` |
| val | [`fromCone`](../sig/TORIC_VAR.md#val-fromcone) | `Cone.t * string vector -> toric_var` |
| val | [`fromFan`](../sig/TORIC_VAR.md#val-fromfan) | `Cone.fan * string vector -> toric_var` |
| val | [`fromFanoPolytope`](../sig/TORIC_VAR.md#val-fromfanopolytope) | `Polytope.t * string vector -> toric_var` |
| val | [`fromPolytope`](../sig/TORIC_VAR.md#val-frompolytope) | `Polytope.t * string vector -> toric_var` |
| val | [`fromPolytopeHook`](../sig/TORIC_VAR.md#val-frompolytopehook) | `(int * int -> IntInf.int vector vector option) -> int * int -> toric_var option` |
| val | [`hirzebruchSurface`](../sig/TORIC_VAR.md#val-hirzebruchsurface) | `int -> toric_var` |
| val | [`isAffine`](../sig/TORIC_VAR.md#val-isaffine) | `toric_var -> bool` |
| val | [`isAmple`](../sig/TORIC_VAR.md#val-isample) | `budget -> toric_divisor -> bool` |
| val | [`isBirationalMap`](../sig/TORIC_VAR.md#val-isbirationalmap) | `toric_map -> bool` |
| val | [`isCartier`](../sig/TORIC_VAR.md#val-iscartier) | `toric_divisor -> bool` |
| val | [`isComplete`](../sig/TORIC_VAR.md#val-iscomplete) | `toric_var -> bool` |
| val | [`isEffective`](../sig/TORIC_VAR.md#val-iseffective) | `toric_divisor -> bool` |
| val | [`isFano`](../sig/TORIC_VAR.md#val-isfano) | `budget -> toric_var -> bool` |
| val | [`isGorenstein`](../sig/TORIC_VAR.md#val-isgorenstein) | `toric_var -> bool` |
| val | [`isLinearlyEquivalent`](../sig/TORIC_VAR.md#val-islinearlyequivalent) | `toric_divisor * toric_divisor -> IntInf.int vector option` |
| val | [`isNef`](../sig/TORIC_VAR.md#val-isnef) | `budget -> toric_divisor -> bool` |
| val | [`isProjective`](../sig/TORIC_VAR.md#val-isprojective) | `budget -> toric_var -> bool` |
| val | [`isProperMap`](../sig/TORIC_VAR.md#val-ispropermap) | `toric_map -> bool` |
| val | [`isQCartier`](../sig/TORIC_VAR.md#val-isqcartier) | `toric_divisor -> bool` |
| val | [`isSimplicial`](../sig/TORIC_VAR.md#val-issimplicial) | `toric_var -> bool` |
| val | [`isSmooth`](../sig/TORIC_VAR.md#val-issmooth) | `toric_var -> bool` |
| val | [`isWeakFano`](../sig/TORIC_VAR.md#val-isweakfano) | `budget -> toric_var -> bool` |
| val | [`mapMatrix`](../sig/TORIC_VAR.md#val-mapmatrix) | `toric_map -> IntMat.t` |
| val | [`mapSource`](../sig/TORIC_VAR.md#val-mapsource) | `toric_map -> toric_var` |
| val | [`mapTarget`](../sig/TORIC_VAR.md#val-maptarget) | `toric_map -> toric_var` |
| val | [`maximalCones`](../sig/TORIC_VAR.md#val-maximalcones) | `toric_var -> Cone.t list` |
| val | [`moriCone`](../sig/TORIC_VAR.md#val-moricone) | `budget -> toric_var -> Cone.t` |
| val | [`nefCone`](../sig/TORIC_VAR.md#val-nefcone) | `budget -> toric_var -> Cone.t` |
| val | [`picardGroup`](../sig/TORIC_VAR.md#val-picardgroup) | `toric_var -> {freeRank : int, invariants : IntInf.int list}` |
| val | [`picardInfo`](../sig/TORIC_VAR.md#val-picardinfo) | `toric_var -> picard_info` |
| val | [`product`](../sig/TORIC_VAR.md#val-product) | `toric_var * toric_var -> toric_var` |
| val | [`projectiveSpace`](../sig/TORIC_VAR.md#val-projectivespace) | `int -> toric_var` |
| val | [`pullbackDivisor`](../sig/TORIC_VAR.md#val-pullbackdivisor) | `toric_map * toric_divisor -> toric_divisor` |
| val | [`rayDivisor`](../sig/TORIC_VAR.md#val-raydivisor) | `toric_var * int -> toric_divisor` |
| val | [`rays`](../sig/TORIC_VAR.md#val-rays) | `toric_var -> IntInf.int vector list` |
| val | [`resolution`](../sig/TORIC_VAR.md#val-resolution) | `budget -> toric_var -> toric_var * toric_map` |
| val | [`riemannRochBasis`](../sig/TORIC_VAR.md#val-riemannrochbasis) | `budget -> toric_divisor -> IntInf.int vector list` |
| val | [`riemannRochDim`](../sig/TORIC_VAR.md#val-riemannrochdim) | `budget -> toric_divisor -> int` |
| val | [`scaleDivisor`](../sig/TORIC_VAR.md#val-scaledivisor) | `IntInf.int * toric_divisor -> toric_divisor` |
| val | [`sectionPolytope`](../sig/TORIC_VAR.md#val-sectionpolytope) | `budget -> toric_divisor -> Polytope.t` |
| val | [`selfIntersection`](../sig/TORIC_VAR.md#val-selfintersection) | `budget -> toric_divisor -> Rational.t` |
| val | [`subDivisor`](../sig/TORIC_VAR.md#val-subdivisor) | `toric_divisor * toric_divisor -> toric_divisor` |
| val | [`toProjectiveScheme`](../sig/TORIC_VAR.md#val-toprojectivescheme) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> toric_divisor -> ('a Scheme.scheme, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`toricMap`](../sig/TORIC_VAR.md#val-toricmap) | `toric_var * toric_var * IntMat.t -> toric_map` |
| val | [`varietyOfDivisor`](../sig/TORIC_VAR.md#val-varietyofdivisor) | `toric_divisor -> toric_var` |
| val | [`weightedProjectiveSpace`](../sig/TORIC_VAR.md#val-weightedprojectivespace) | `int vector -> toric_var` |
| val | [`zeroDivisor`](../sig/TORIC_VAR.md#val-zerodivisor) | `toric_var -> toric_divisor` |

---

<sub>Generated by runedoc from lib/math/scheme/toric\_var.sml; do not edit.</sub>
