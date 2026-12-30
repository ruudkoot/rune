# structure MagmaToric

[Magma Geometry, Algebraic Geometry, Polytopes, and Topology Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaToric**

|  |  |
| --- | --- |
| Signature | [`MAGMA_TORIC`](../sig/MAGMA_TORIC.md) |
| Status | required |
| Members | 35 |
| Tests | not listed |
| Source | [lib/compat/magma/geom/magma\_toric.sml](../../../../../lib/compat/magma/geom/magma_toric.sml) |

## Synopsis

```sml
structure MagmaToric :> MAGMA_TORIC where type tor_var = ToricVar.toric_var and type tor_div = ToricVar.toric_divisor and type tor_map = ToricVar.toric_map
```

Typed Magma V2.30 toric geometry facade (`H129`: `TorVar`), dispatching
directly to [`ToricVar`](../../../math/scheme/str/ToricVar.md) and [`MathTables.polytopeHook`](../../../math/data/sig/MATH_TABLES.md#val-polytopehook).

## Members

What each means is on [`MAGMA_TORIC`](../sig/MAGMA_TORIC.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/MAGMA_TORIC.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxAmbientDim : int, maxBasisSize : int, maxBlowupSteps : int, maxDegree : int, maxFanCones : int, maxPoints : int, maxPrecisionBits : int, maxQuadratureNodes : int, maxTwistRange : int}` |
| type | [`cox_ring`](../sig/MAGMA_TORIC.md#type-cox_ring) | `{divisorClassGroup : {freeRank : int, invariants : IntInf.int list}, gradingMatrix : IntMat.t, irrelevantIdealGens : int list list, ringSpec : {vars : string vector}}` |
| type | [`tor_div`](../sig/MAGMA_TORIC.md#type-tor_div) | `ToricVar.toric_divisor` |
| type | [`tor_map`](../sig/MAGMA_TORIC.md#type-tor_map) | `ToricVar.toric_map` |
| type | [`tor_var`](../sig/MAGMA_TORIC.md#type-tor_var) | `ToricVar.toric_var` |
| val | [`CanonicalDivisor`](../sig/MAGMA_TORIC.md#val-canonicaldivisor) | `ToricVar.toric_var -> ToricVar.toric_divisor` |
| val | [`CoxRing`](../sig/MAGMA_TORIC.md#val-coxring) | `ToricVar.toric_var -> cox_ring` |
| val | [`Dimension`](../sig/MAGMA_TORIC.md#val-dimension) | `ToricVar.toric_var -> int` |
| val | [`Divisor`](../sig/MAGMA_TORIC.md#val-divisor) | `ToricVar.toric_var * IntInf.int vector -> ToricVar.toric_divisor` |
| val | [`DivisorClassGroup`](../sig/MAGMA_TORIC.md#val-divisorclassgroup) | `ToricVar.toric_var -> {freeRank : int, invariants : IntInf.int list}` |
| val | [`Fan`](../sig/MAGMA_TORIC.md#val-fan) | `ToricVar.toric_var -> Cone.fan` |
| val | [`HirzebruchSurface`](../sig/MAGMA_TORIC.md#val-hirzebruchsurface) | `int -> ToricVar.toric_var` |
| val | [`IsAmple`](../sig/MAGMA_TORIC.md#val-isample) | `budget * ToricVar.toric_divisor -> bool` |
| val | [`IsCartier`](../sig/MAGMA_TORIC.md#val-iscartier) | `ToricVar.toric_divisor -> bool` |
| val | [`IsComplete`](../sig/MAGMA_TORIC.md#val-iscomplete) | `ToricVar.toric_var -> bool` |
| val | [`IsFano`](../sig/MAGMA_TORIC.md#val-isfano) | `budget * ToricVar.toric_var -> bool` |
| val | [`IsNef`](../sig/MAGMA_TORIC.md#val-isnef) | `budget * ToricVar.toric_divisor -> bool` |
| val | [`IsNonsingular`](../sig/MAGMA_TORIC.md#val-isnonsingular) | `ToricVar.toric_var -> bool` |
| val | [`IsProjective`](../sig/MAGMA_TORIC.md#val-isprojective) | `budget * ToricVar.toric_var -> bool` |
| val | [`IsQCartier`](../sig/MAGMA_TORIC.md#val-isqcartier) | `ToricVar.toric_divisor -> bool` |
| val | [`IsSimplicial`](../sig/MAGMA_TORIC.md#val-issimplicial) | `ToricVar.toric_var -> bool` |
| val | [`MoriCone`](../sig/MAGMA_TORIC.md#val-moricone) | `budget * ToricVar.toric_var -> Cone.t` |
| val | [`NefCone`](../sig/MAGMA_TORIC.md#val-nefcone) | `budget * ToricVar.toric_var -> Cone.t` |
| val | [`PicardGroup`](../sig/MAGMA_TORIC.md#val-picardgroup) | `ToricVar.toric_var -> {freeRank : int, invariants : IntInf.int list}` |
| val | [`Polyhedron`](../sig/MAGMA_TORIC.md#val-polyhedron) | `budget * ToricVar.toric_divisor -> Polytope.t` |
| val | [`ProjectiveSpace`](../sig/MAGMA_TORIC.md#val-projectivespace) | `int -> ToricVar.toric_var` |
| val | [`Rays`](../sig/MAGMA_TORIC.md#val-rays) | `ToricVar.toric_var -> IntInf.int vector list` |
| val | [`Resolution`](../sig/MAGMA_TORIC.md#val-resolution) | `budget * ToricVar.toric_var -> ToricVar.toric_var * ToricVar.toric_map` |
| val | [`RiemannRochBasis`](../sig/MAGMA_TORIC.md#val-riemannrochbasis) | `budget * ToricVar.toric_divisor -> IntInf.int vector list` |
| val | [`ToricMap`](../sig/MAGMA_TORIC.md#val-toricmap) | `ToricVar.toric_var * ToricVar.toric_var * IntMat.t -> ToricVar.toric_map` |
| val | [`ToricVariety`](../sig/MAGMA_TORIC.md#val-toricvariety) | `Cone.fan * string vector -> ToricVar.toric_var` |
| val | [`ToricVarietyFromDatabase`](../sig/MAGMA_TORIC.md#val-toricvarietyfromdatabase) | `{budget : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, dataDir : string option} * int * int -> ToricVar.toric_var option` |
| val | [`ToricVarietyFromFanoPolytope`](../sig/MAGMA_TORIC.md#val-toricvarietyfromfanopolytope) | `Polytope.t * string vector -> ToricVar.toric_var` |
| val | [`ToricVarietyFromPolytope`](../sig/MAGMA_TORIC.md#val-toricvarietyfrompolytope) | `Polytope.t * string vector -> ToricVar.toric_var` |
| val | [`WeightedProjectiveSpace`](../sig/MAGMA_TORIC.md#val-weightedprojectivespace) | `int vector -> ToricVar.toric_var` |

---

<sub>Generated by runedoc from lib/compat/magma/geom/magma\_toric.sml; do not edit.</sub>
