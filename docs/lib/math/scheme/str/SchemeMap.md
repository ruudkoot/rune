# structure SchemeMap

[Algebraic Geometry and Schemes](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **SchemeMap**

|  |  |
| --- | --- |
| Signature | [`SCHEME_MAP`](../sig/SCHEME_MAP.md) |
| Status | required |
| Members | 32 |
| Tests | not listed |
| Source | [lib/math/scheme/scheme\_map.sml](../../../../../lib/math/scheme/scheme_map.sml) |

## Synopsis

```sml
structure SchemeMap :> SCHEME_MAP where type 'a scheme = 'a Scheme.scheme
```

## Members

What each means is on [`SCHEME_MAP`](../sig/SCHEME_MAP.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/SCHEME_MAP.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxAmbientDim : int, maxBasisSize : int, maxBlowupSteps : int, maxDegree : int, maxFanCones : int, maxPoints : int, maxPrecisionBits : int, maxQuadratureNodes : int, maxTwistRange : int}` |
| datatype | [`map_kind`](../sig/SCHEME_MAP.md#type-map_kind) | `Morphism` &#124; `RationalMap` &#124; `Isomorphism` &#124; `Automorphism` |
| type | [`point`](../sig/SCHEME_MAP.md#type-point) | `'a vector` |
| type | [`scheme`](../sig/SCHEME_MAP.md#type-scheme) | `'a Scheme.scheme` |
| type | [`scheme_map`](../sig/SCHEME_MAP.md#type-scheme_map) | *a type of its own* |
| val | [`allCharts`](../sig/SCHEME_MAP.md#val-allcharts) | `'a scheme_map -> 'a MPoly.mpoly vector list` |
| val | [`baseLocus`](../sig/SCHEME_MAP.md#val-baselocus) | `budget -> 'a scheme_map -> ('a Scheme.scheme, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`codomain`](../sig/SCHEME_MAP.md#val-codomain) | `'a scheme_map -> 'a Scheme.scheme` |
| val | [`compose`](../sig/SCHEME_MAP.md#val-compose) | `'a scheme_map * 'a scheme_map -> 'a scheme_map` |
| val | [`create`](../sig/SCHEME_MAP.md#val-create) | `'a Scheme.scheme * 'a Scheme.scheme * 'a MPoly.mpoly vector -> 'a scheme_map` |
| val | [`createWithCharts`](../sig/SCHEME_MAP.md#val-createwithcharts) | `'a Scheme.scheme * 'a Scheme.scheme * 'a MPoly.mpoly vector list -> 'a scheme_map` |
| val | [`createWithInverse`](../sig/SCHEME_MAP.md#val-createwithinverse) | `'a Scheme.scheme * 'a Scheme.scheme * 'a MPoly.mpoly vector * 'a MPoly.mpoly vector -> 'a scheme_map` |
| val | [`definingEquations`](../sig/SCHEME_MAP.md#val-definingequations) | `'a scheme_map -> 'a MPoly.mpoly vector` |
| val | [`domain`](../sig/SCHEME_MAP.md#val-domain) | `'a scheme_map -> 'a Scheme.scheme` |
| val | [`equal`](../sig/SCHEME_MAP.md#val-equal) | `budget -> 'a scheme_map * 'a scheme_map -> bool` |
| val | [`evaluate`](../sig/SCHEME_MAP.md#val-evaluate) | `'a scheme_map * 'a vector -> 'a vector option` |
| val | [`evaluateExn`](../sig/SCHEME_MAP.md#val-evaluateexn) | `'a scheme_map * 'a vector -> 'a vector` |
| val | [`extendCharts`](../sig/SCHEME_MAP.md#val-extendcharts) | `budget -> 'a scheme_map -> ('a scheme_map, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`graph`](../sig/SCHEME_MAP.md#val-graph) | `budget -> 'a scheme_map -> ('a Scheme.scheme, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`identity`](../sig/SCHEME_MAP.md#val-identity) | `'a Scheme.scheme -> 'a scheme_map` |
| val | [`image`](../sig/SCHEME_MAP.md#val-image) | `budget -> 'a scheme_map -> ('a Scheme.scheme, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`imageOfSubscheme`](../sig/SCHEME_MAP.md#val-imageofsubscheme) | `budget -> 'a scheme_map * 'a Scheme.scheme -> ('a Scheme.scheme, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`inclusion`](../sig/SCHEME_MAP.md#val-inclusion) | `'a Scheme.scheme * 'a Scheme.scheme -> 'a scheme_map` |
| val | [`inverseOpt`](../sig/SCHEME_MAP.md#val-inverseopt) | `budget -> 'a scheme_map -> ('a scheme_map option, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`isInvertible`](../sig/SCHEME_MAP.md#val-isinvertible) | `budget -> 'a scheme_map -> (bool * 'a scheme_map option, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`isRegular`](../sig/SCHEME_MAP.md#val-isregular) | `budget -> 'a scheme_map -> bool` |
| val | [`mapKind`](../sig/SCHEME_MAP.md#val-mapkind) | `'a scheme_map -> map_kind` |
| val | [`projection`](../sig/SCHEME_MAP.md#val-projection) | `'a Scheme.scheme * 'a Scheme.scheme * int vector -> 'a scheme_map` |
| val | [`pullback`](../sig/SCHEME_MAP.md#val-pullback) | `budget -> 'a scheme_map * 'a Scheme.scheme -> ('a Scheme.scheme, 'a GroebnerCtx.poly list) MathError.decision` |
| val | [`pullbackPoly`](../sig/SCHEME_MAP.md#val-pullbackpoly) | `'a scheme_map * 'a MPoly.mpoly -> 'a MPoly.mpoly` |
| val | [`restriction`](../sig/SCHEME_MAP.md#val-restriction) | `'a scheme_map * 'a Scheme.scheme * 'a Scheme.scheme -> 'a scheme_map` |
| val | [`toMathMap`](../sig/SCHEME_MAP.md#val-tomathmap) | `'a scheme_map -> {imageGensOpt : 'a vector list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a vector list option, kind : MathMap.hom_kind, map : {applyOpt : 'a vector -> 'a vector option, codomainName : string, domainName : string, preimageOpt : ('a vector -> 'a vector option) option}}` |

---

<sub>Generated by runedoc from lib/math/scheme/scheme\_map.sml; do not edit.</sub>
