# structure AlgSurface

[Algebraic Geometry and Schemes](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **AlgSurface**

|  |  |
| --- | --- |
| Signature | [`ALG_SURFACE`](../sig/ALG_SURFACE.md) |
| Status | required |
| Members | 41 |
| Tests | not listed |
| Source | [lib/math/scheme/alg\_surface.sml](../../../../../lib/math/scheme/alg_surface.sml) |

## Synopsis

```sml
structure AlgSurface :> ALG_SURFACE where type 'a ambient = 'a Scheme.ambient where type 'a scheme = 'a Scheme.scheme where type 'a scheme_map = 'a SchemeMap.scheme_map where type 'a linear_system = 'a LinearSystem.linear_system
```

## Members

What each means is on [`ALG_SURFACE`](../sig/ALG_SURFACE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`ambient`](../sig/ALG_SURFACE.md#type-ambient) | `'a Scheme.ambient` |
| type | [`budget`](../sig/ALG_SURFACE.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxAmbientDim : int, maxBasisSize : int, maxBlowupSteps : int, maxDegree : int, maxFanCones : int, maxPoints : int, maxPrecisionBits : int, maxQuadratureNodes : int, maxTwistRange : int}` |
| type | [`del_pezzo_info`](../sig/ALG_SURFACE.md#type-del_pezzo_info) | `{anticanonicalMap : 'a SchemeMap.scheme_map, anticanonicalModel : 'a surface, degree : int, isSmooth : bool, lines : 'a Scheme.scheme list}` |
| type | [`formal_component`](../sig/ALG_SURFACE.md#type-formal_component) | `{canonicalOrder : int, centerIdeal : 'a MPoly.mpoly list, paramSeries : 'a PowerSeries.ser vector}` |
| type | [`formal_desing`](../sig/ALG_SURFACE.md#type-formal_desing) | `{components : 'a formal_component list, isOnlySimpleSing : bool, surface : 'a surface}` |
| datatype | [`kodaira_class`](../sig/ALG_SURFACE.md#type-kodaira_class) | `Rational` &#124; `Ruled` &#124; `K3` &#124; `Enriques` &#124; `Abelian` &#124; `Bielliptic` &#124; `ProperlyElliptic` &#124; `GeneralType` |
| type | [`linear_system`](../sig/ALG_SURFACE.md#type-linear_system) | `'a LinearSystem.linear_system` |
| type | [`minimal_model_result`](../sig/ALG_SURFACE.md#type-minimal_model_result) | `{contractedCurves : 'a Scheme.scheme list, contractionMap : 'a SchemeMap.scheme_map, minimalSurface : 'a surface}` |
| datatype | [`rational_param`](../sig/ALG_SURFACE.md#type-rational_param) | `P2Param` &#124; `ConicBundle` &#124; `DelPezzoReduction` |
| type | [`scheme`](../sig/ALG_SURFACE.md#type-scheme) | `'a Scheme.scheme` |
| type | [`scheme_map`](../sig/ALG_SURFACE.md#type-scheme_map) | `'a SchemeMap.scheme_map` |
| type | [`surface`](../sig/ALG_SURFACE.md#type-surface) | *a type of its own* |
| type | [`surface_invariants`](../sig/ALG_SURFACE.md#type-surface_invariants) | `{canonicalSelfInt : int, classification : kodaira_class, eulerChar : int, geometricGenus : int, irregularity : int, isMinimal : bool, kodairaDimension : int}` |
| val | [`adjointLinearSystem`](../sig/ALG_SURFACE.md#val-adjointlinearsystem) | `budget -> 'a surface * int * int -> ('a LinearSystem.linear_system, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`ambientOf`](../sig/ALG_SURFACE.md#val-ambientof) | `'a surface -> 'a Scheme.ambient` |
| val | [`canonicalMap`](../sig/ALG_SURFACE.md#val-canonicalmap) | `budget -> 'a surface -> ('a SchemeMap.scheme_map, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`canonicalSelfIntersection`](../sig/ALG_SURFACE.md#val-canonicalselfintersection) | `budget -> 'a surface -> (int, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`contractMinusOneCurves`](../sig/ALG_SURFACE.md#val-contractminusonecurves) | `budget -> 'a surface -> ('a minimal_model_result, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`degree`](../sig/ALG_SURFACE.md#val-degree) | `budget -> 'a surface -> (IntInf.int, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`delPezzo`](../sig/ALG_SURFACE.md#val-delpezzo) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int * 'a MPoly.mpoly list -> ('a surface, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`delPezzoAnalysis`](../sig/ALG_SURFACE.md#val-delpezzoanalysis) | `budget -> 'a surface -> ('a del_pezzo_info, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`delPezzoLines`](../sig/ALG_SURFACE.md#val-delpezzolines) | `budget -> 'a AlgClosure.closure * 'a surface -> ('a AlgClosure.closure * 'a AlgClosure.elt MPoly.mpoly list list, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`fromScheme`](../sig/ALG_SURFACE.md#val-fromscheme) | `budget -> 'a Scheme.scheme -> ('a surface, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`geometricGenus`](../sig/ALG_SURFACE.md#val-geometricgenus) | `budget -> 'a surface -> (int, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`holomorphicEulerChar`](../sig/ALG_SURFACE.md#val-holomorphiceulerchar) | `budget -> 'a surface -> (int, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`hypersurfaceP3`](../sig/ALG_SURFACE.md#val-hypersurfacep3) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * string vector * 'a MPoly.mpoly -> 'a surface` |
| val | [`invariants`](../sig/ALG_SURFACE.md#val-invariants) | `budget -> 'a surface -> (surface_invariants, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`irregularity`](../sig/ALG_SURFACE.md#val-irregularity) | `budget -> 'a surface -> (int, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`isDelPezzo`](../sig/ALG_SURFACE.md#val-isdelpezzo) | `budget -> 'a surface -> (bool * int option, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`isK3Surface`](../sig/ALG_SURFACE.md#val-isk3surface) | `budget -> 'a surface -> (bool, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`isNonsingular`](../sig/ALG_SURFACE.md#val-isnonsingular) | `budget -> 'a surface -> bool` |
| val | [`isOnlySimpleSingularities`](../sig/ALG_SURFACE.md#val-isonlysimplesingularities) | `budget -> 'a surface -> (bool * string list, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`isRational`](../sig/ALG_SURFACE.md#val-isrational) | `budget -> 'a surface -> (bool, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`k3Surface`](../sig/ALG_SURFACE.md#val-k3surface) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a MPoly.mpoly list -> ('a surface, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`kodairaEnriquesType`](../sig/ALG_SURFACE.md#val-kodairaenriquestype) | `budget -> 'a surface -> (kodaira_class * int, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`parametrizeDelPezzo`](../sig/ALG_SURFACE.md#val-parametrizedelpezzo) | `budget -> 'a surface -> ('a SchemeMap.scheme_map option, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`parametrizeRational`](../sig/ALG_SURFACE.md#val-parametrizerational) | `budget -> 'a surface -> ('a rational_param option, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`pluricanonicalMap`](../sig/ALG_SURFACE.md#val-pluricanonicalmap) | `budget -> 'a surface * int -> ('a SchemeMap.scheme_map, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`plurigenus`](../sig/ALG_SURFACE.md#val-plurigenus) | `budget -> 'a surface * int -> (int, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`resolveSing`](../sig/ALG_SURFACE.md#val-resolvesing) | `budget -> 'a surface -> ('a formal_desing, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`toScheme`](../sig/ALG_SURFACE.md#val-toscheme) | `'a surface -> 'a Scheme.scheme` |

---

<sub>Generated by runedoc from lib/math/scheme/alg\_surface.sml; do not edit.</sub>
