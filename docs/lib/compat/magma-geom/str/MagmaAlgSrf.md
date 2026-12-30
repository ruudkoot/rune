# structure MagmaAlgSrf

[Magma Geometry, Algebraic Geometry, Polytopes, and Topology Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaAlgSrf**

|  |  |
| --- | --- |
| Signature | [`MAGMA_ALG_SRF`](../sig/MAGMA_ALG_SRF.md) |
| Status | required |
| Members | 26 |
| Tests | not listed |
| Source | [lib/compat/magma/geom/magma\_alg\_srf.sml](../../../../../lib/compat/magma/geom/magma_alg_srf.sml) |

## Synopsis

```sml
structure MagmaAlgSrf :> MAGMA_ALG_SRF where type 'a sch = 'a Scheme.scheme and type 'a map_sch = 'a SchemeMap.scheme_map and type 'a lin_sys = 'a LinearSystem.linear_system and type 'a srf = 'a AlgSurface.surface and type 'a formal_desing = 'a AlgSurface.formal_desing
```

Typed Magma V2.30 algebraic surface facade (`H126`: `Srfc`), dispatching
directly to [`AlgSurface`](../../../math/scheme/str/AlgSurface.md).

## Members

What each means is on [`MAGMA_ALG_SRF`](../sig/MAGMA_ALG_SRF.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/MAGMA_ALG_SRF.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxAmbientDim : int, maxBasisSize : int, maxBlowupSteps : int, maxDegree : int, maxFanCones : int, maxPoints : int, maxPrecisionBits : int, maxQuadratureNodes : int, maxTwistRange : int}` |
| type | [`formal_desing`](../sig/MAGMA_ALG_SRF.md#type-formal_desing) | `{components : {canonicalOrder : int, centerIdeal : 'a MPoly.mpoly list, paramSeries : 'a PowerSeries.ser vector} list, isOnlySimpleSing : bool, surface : 'a AlgSurface.surface}` |
| datatype | [`kodaira_class`](../sig/MAGMA_ALG_SRF.md#type-kodaira_class) | `Rational` &#124; `Ruled` &#124; `K3` &#124; `Enriques` &#124; `Abelian` &#124; `Bielliptic` &#124; `ProperlyElliptic` &#124; `GeneralType` |
| type | [`lin_sys`](../sig/MAGMA_ALG_SRF.md#type-lin_sys) | `'a LinearSystem.linear_system` |
| type | [`map_sch`](../sig/MAGMA_ALG_SRF.md#type-map_sch) | `'a SchemeMap.scheme_map` |
| type | [`sch`](../sig/MAGMA_ALG_SRF.md#type-sch) | `'a Scheme.scheme` |
| type | [`srf`](../sig/MAGMA_ALG_SRF.md#type-srf) | `'a AlgSurface.surface` |
| type | [`srf_invariants`](../sig/MAGMA_ALG_SRF.md#type-srf_invariants) | `{canonicalSelfInt : int, classification : kodaira_class, eulerChar : int, geometricGenus : int, irregularity : int, isMinimal : bool, kodairaDimension : int}` |
| val | [`CanonicalMap`](../sig/MAGMA_ALG_SRF.md#val-canonicalmap) | `budget * 'a AlgSurface.surface -> ('a SchemeMap.scheme_map, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`CanonicalSelfIntersection`](../sig/MAGMA_ALG_SRF.md#val-canonicalselfintersection) | `budget * 'a AlgSurface.surface -> (int, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`DelPezzoLines`](../sig/MAGMA_ALG_SRF.md#val-delpezzolines) | `budget * 'a AlgClosure.closure * 'a AlgSurface.surface -> ('a AlgClosure.closure * 'a AlgClosure.elt MPoly.mpoly list list, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`DelPezzoSurface`](../sig/MAGMA_ALG_SRF.md#val-delpezzosurface) | `budget * {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int * 'a MPoly.mpoly list -> ('a AlgSurface.surface, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`GeometricGenus`](../sig/MAGMA_ALG_SRF.md#val-geometricgenus) | `budget * 'a AlgSurface.surface -> (int, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`HomAdjoints`](../sig/MAGMA_ALG_SRF.md#val-homadjoints) | `budget * 'a AlgSurface.surface * int * int -> ('a LinearSystem.linear_system, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`HypersurfaceP3`](../sig/MAGMA_ALG_SRF.md#val-hypersurfacep3) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * string vector * 'a MPoly.mpoly -> 'a AlgSurface.surface` |
| val | [`Irregularity`](../sig/MAGMA_ALG_SRF.md#val-irregularity) | `budget * 'a AlgSurface.surface -> (int, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`IsDelPezzo`](../sig/MAGMA_ALG_SRF.md#val-isdelpezzo) | `budget * 'a AlgSurface.surface -> (bool * int option, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`IsK3Surface`](../sig/MAGMA_ALG_SRF.md#val-isk3surface) | `budget * 'a AlgSurface.surface -> (bool, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`IsRational`](../sig/MAGMA_ALG_SRF.md#val-isrational) | `budget * 'a AlgSurface.surface -> (bool, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`K3Surface`](../sig/MAGMA_ALG_SRF.md#val-k3surface) | `budget * {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a MPoly.mpoly list -> ('a AlgSurface.surface, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`KodairaEnriquesType`](../sig/MAGMA_ALG_SRF.md#val-kodairaenriquestype) | `budget * 'a AlgSurface.surface -> (srf_invariants, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`MinimalModel`](../sig/MAGMA_ALG_SRF.md#val-minimalmodel) | `budget * 'a AlgSurface.surface -> ('a AlgSurface.surface * 'a SchemeMap.scheme_map, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`ParametrizeDelPezzo`](../sig/MAGMA_ALG_SRF.md#val-parametrizedelpezzo) | `budget * 'a AlgSurface.surface -> ('a SchemeMap.scheme_map option, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`Plurigenus`](../sig/MAGMA_ALG_SRF.md#val-plurigenus) | `budget * 'a AlgSurface.surface * int -> (int, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`ResolveSingFormal`](../sig/MAGMA_ALG_SRF.md#val-resolvesingformal) | `budget * 'a AlgSurface.surface -> ('a formal_desing, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`Surface`](../sig/MAGMA_ALG_SRF.md#val-surface) | `budget * 'a Scheme.scheme -> ('a AlgSurface.surface, 'a GroebnerCtx.poly list) MathError.decision` |

---

<sub>Generated by runedoc from lib/compat/magma/geom/magma\_alg\_srf.sml; do not edit.</sub>
