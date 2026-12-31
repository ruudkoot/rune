# structure RoutingSat

[Vehicle Routing and Local Search](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **RoutingSat**

|  |  |
| --- | --- |
| Signature | [`ROUTING_SAT`](../sig/ROUTING_SAT.md) |
| Status | required |
| Members | 11 |
| Tests | not listed |
| Source | [lib/math/routing/routing\_sat.sml](../../../../../lib/math/routing/routing_sat.sml) |

## Synopsis

```sml
structure RoutingSat :> ROUTING_SAT
```

Exact CP-SAT vehicle routing translator, global solver, and LNS subsolver.

## Members

What each means is on [`ROUTING_SAT`](../sig/ROUTING_SAT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`options`](../sig/ROUTING_SAT.md#type-options) | `{limits : {maxBytes : IntInf.int, maxDimensions : int, maxDisjunctions : int, maxIlsIters : int, maxLsSteps : int, maxNodes : int, maxSolutions : int, maxVehicles : int}, maxConflicts : int, maxTimeSteps : int}` |
| type | [`translation`](../sig/ROUTING_SAT.md#type-translation) | `{arcVars : (int * int * int * int) vector, breakVars : (string * int list vector) list, cumulVars : (string * int vector) list, model : CpModel.t, vehicleUsedVars : int vector, visitVars : int vector}` |
| val | [`decodeSolution`](../sig/ROUTING_SAT.md#val-decodesolution) | `RoutingModel.t * translation * IntInf.int vector -> {costs : {arcCost : IntInf.int, disjunctionPenalty : IntInf.int, fixedCost : IntInf.int, globalSpanCost : IntInf.int, piecewiseCost : IntInf.int, softBoundCost : IntInf.int, spanCost : IntInf.int, totalCost : IntInf.int}, lsSteps : int, routes : int list vector, schedules : {breakStarts : IntInf.int list vector, cumuls : IntInf.int vector vector, dimension : string} list, solutionsFound : int, status : RoutingSolver.status, totalCost : IntInf.int, unperformed : int list} option` |
| val | [`defaultOptions`](../sig/ROUTING_SAT.md#val-defaultoptions) | `options` |
| val | [`improveWithSat`](../sig/ROUTING_SAT.md#val-improvewithsat) | `options -> RoutingModel.t * {costs : {arcCost : IntInf.int, disjunctionPenalty : IntInf.int, fixedCost : IntInf.int, globalSpanCost : IntInf.int, piecewiseCost : IntInf.int, softBoundCost : IntInf.int, spanCost : IntInf.int, totalCost : IntInf.int}, lsSteps : int, routes : int list vector, schedules : {breakStarts : IntInf.int list vector, cumuls : IntInf.int vector vector, dimension : string} list, solutionsFound : int, status : RoutingSolver.status, totalCost : IntInf.int, unperformed : int list} -> {costs : {arcCost : IntInf.int, disjunctionPenalty : IntInf.int, fixedCost : IntInf.int, globalSpanCost : IntInf.int, piecewiseCost : IntInf.int, softBoundCost : IntInf.int, spanCost : IntInf.int, totalCost : IntInf.int}, lsSteps : int, routes : int list vector, schedules : {breakStarts : IntInf.int list vector, cumuls : IntInf.int vector vector, dimension : string} list, solutionsFound : int, status : RoutingSolver.status, totalCost : IntInf.int, unperformed : int list}` |
| val | [`optimizeSubproblem`](../sig/ROUTING_SAT.md#val-optimizesubproblem) | `options -> RoutingModel.t * {costs : {arcCost : IntInf.int, disjunctionPenalty : IntInf.int, fixedCost : IntInf.int, globalSpanCost : IntInf.int, piecewiseCost : IntInf.int, softBoundCost : IntInf.int, spanCost : IntInf.int, totalCost : IntInf.int}, lsSteps : int, routes : int list vector, schedules : {breakStarts : IntInf.int list vector, cumuls : IntInf.int vector vector, dimension : string} list, solutionsFound : int, status : RoutingSolver.status, totalCost : IntInf.int, unperformed : int list} * int list -> {costs : {arcCost : IntInf.int, disjunctionPenalty : IntInf.int, fixedCost : IntInf.int, globalSpanCost : IntInf.int, piecewiseCost : IntInf.int, softBoundCost : IntInf.int, spanCost : IntInf.int, totalCost : IntInf.int}, lsSteps : int, routes : int list vector, schedules : {breakStarts : IntInf.int list vector, cumuls : IntInf.int vector vector, dimension : string} list, solutionsFound : int, status : RoutingSolver.status, totalCost : IntInf.int, unperformed : int list}` |
| val | [`satCallback`](../sig/ROUTING_SAT.md#val-satcallback) | `options -> RoutingModel.t -> {costs : {arcCost : IntInf.int, disjunctionPenalty : IntInf.int, fixedCost : IntInf.int, globalSpanCost : IntInf.int, piecewiseCost : IntInf.int, softBoundCost : IntInf.int, spanCost : IntInf.int, totalCost : IntInf.int}, lsSteps : int, routes : int list vector, schedules : {breakStarts : IntInf.int list vector, cumuls : IntInf.int vector vector, dimension : string} list, solutionsFound : int, status : RoutingSolver.status, totalCost : IntInf.int, unperformed : int list} option` |
| val | [`solveExact`](../sig/ROUTING_SAT.md#val-solveexact) | `options -> RoutingModel.t -> {costs : {arcCost : IntInf.int, disjunctionPenalty : IntInf.int, fixedCost : IntInf.int, globalSpanCost : IntInf.int, piecewiseCost : IntInf.int, softBoundCost : IntInf.int, spanCost : IntInf.int, totalCost : IntInf.int}, lsSteps : int, routes : int list vector, schedules : {breakStarts : IntInf.int list vector, cumuls : IntInf.int vector vector, dimension : string} list, solutionsFound : int, status : RoutingSolver.status, totalCost : IntInf.int, unperformed : int list}` |
| val | [`strictOptions`](../sig/ROUTING_SAT.md#val-strictoptions) | `options` |
| val | [`toCpModel`](../sig/ROUTING_SAT.md#val-tocpmodel) | `RoutingModel.t -> translation` |
| val | [`toCpModelWithLimits`](../sig/ROUTING_SAT.md#val-tocpmodelwithlimits) | `{maxBytes : IntInf.int, maxDimensions : int, maxDisjunctions : int, maxIlsIters : int, maxLsSteps : int, maxNodes : int, maxSolutions : int, maxVehicles : int} -> RoutingModel.t -> translation` |

---

<sub>Generated by runedoc from lib/math/routing/routing\_sat.sml; do not edit.</sub>
