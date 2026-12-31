# structure RoutingIo

[Vehicle Routing File I/O and Protobuf Codecs](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **RoutingIo**

|  |  |
| --- | --- |
| Signature | [`ROUTING_IO`](../sig/ROUTING_IO.md) |
| Status | required |
| Members | 11 |
| Tests | not listed |
| Source | [lib/math/routing/io/routing\_io.sml](../../../../../lib/math/routing/io/routing_io.sml) |

## Synopsis

```sml
structure RoutingIo :> ROUTING_IO
```

Bounded plain and Gzip-compressed file readers and atomic writers for
routing benchmarks, solutions, and Protobuf search parameters.

## Members

What each means is on [`ROUTING_IO`](../sig/ROUTING_IO.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| val | [`readCarp`](../sig/ROUTING_IO.md#val-readcarp) | `{maxBytes : IntInf.int, maxDimensions : int, maxDisjunctions : int, maxIlsIters : int, maxLsSteps : int, maxNodes : int, maxSolutions : int, maxVehicles : int} -> string -> RoutingModel.t` |
| val | [`readCvrplib`](../sig/ROUTING_IO.md#val-readcvrplib) | `{maxBytes : IntInf.int, maxDimensions : int, maxDisjunctions : int, maxIlsIters : int, maxLsSteps : int, maxNodes : int, maxSolutions : int, maxVehicles : int} -> int option -> string -> RoutingModel.t` |
| val | [`readLiLim`](../sig/ROUTING_IO.md#val-readlilim) | `{maxBytes : IntInf.int, maxDimensions : int, maxDisjunctions : int, maxIlsIters : int, maxLsSteps : int, maxNodes : int, maxSolutions : int, maxVehicles : int} -> string -> RoutingModel.t` |
| val | [`readPdtsp`](../sig/ROUTING_IO.md#val-readpdtsp) | `{maxBytes : IntInf.int, maxDimensions : int, maxDisjunctions : int, maxIlsIters : int, maxLsSteps : int, maxNodes : int, maxSolutions : int, maxVehicles : int} -> string -> RoutingModel.t` |
| val | [`readSearchParameters`](../sig/ROUTING_IO.md#val-readsearchparameters) | `{maxBytes : IntInf.int, maxDimensions : int, maxDisjunctions : int, maxIlsIters : int, maxLsSteps : int, maxNodes : int, maxSolutions : int, maxVehicles : int} -> string -> {christofidesUseMinMatching : bool, firstSolution : RoutingSolver.first_solution_strategy, glsLambda : real, glsResetOnNewBest : bool, ils : {acceptance : RoutingSolver.ils_acceptance, improvePerturbed : bool, maxIterations : int, recreate : RoutingSolver.ils_recreate, ruinStrategies : RoutingSolver.ils_ruin list} option, limits : {maxBytes : IntInf.int, maxDimensions : int, maxDisjunctions : int, maxIlsIters : int, maxLsSteps : int, maxNodes : int, maxSolutions : int, maxVehicles : int}, maxLsSteps : int, maxSolutions : int, metaheuristic : RoutingSolver.metaheuristic, operators : {cross : bool, exchange : bool, exchangePair : bool, exchangeSubtrip : bool, extendedSwapActive : bool, fullPathLns : bool, globalCheapestInsertionLns : bool, inactiveLns : bool, insertionLns : bool, lightRelocatePair : bool, linKernighan : bool, makeActive : bool, makeChainInactive : bool, makeInactive : bool, orOpt : bool, pathLns : bool, relocate : bool, relocateAndMakeActive : bool, relocateExpensiveChain : bool, relocateNeighbors : bool, relocatePair : bool, relocateSubtrip : bool, swapActive : bool, swapActiveChain : bool, tspOpt : bool, twoOpt : bool}, saFinalTemp : real, saInitialTemp : real, seed : Word64.word, tabuTenure : int, useCpSat : bool}` |
| val | [`readSolomon`](../sig/ROUTING_IO.md#val-readsolomon) | `{maxBytes : IntInf.int, maxDimensions : int, maxDisjunctions : int, maxIlsIters : int, maxLsSteps : int, maxNodes : int, maxSolutions : int, maxVehicles : int} -> string -> RoutingModel.t` |
| val | [`readSolution`](../sig/ROUTING_IO.md#val-readsolution) | `{maxBytes : IntInf.int, maxDimensions : int, maxDisjunctions : int, maxIlsIters : int, maxLsSteps : int, maxNodes : int, maxSolutions : int, maxVehicles : int} -> RoutingIndex.t -> string -> {reportedCost : IntInf.int option, routes : int list vector}` |
| val | [`readTsplib`](../sig/ROUTING_IO.md#val-readtsplib) | `{maxBytes : IntInf.int, maxDimensions : int, maxDisjunctions : int, maxIlsIters : int, maxLsSteps : int, maxNodes : int, maxSolutions : int, maxVehicles : int} -> string -> RoutingModel.t` |
| val | [`readTsptw`](../sig/ROUTING_IO.md#val-readtsptw) | `{maxBytes : IntInf.int, maxDimensions : int, maxDisjunctions : int, maxIlsIters : int, maxLsSteps : int, maxNodes : int, maxSolutions : int, maxVehicles : int} -> string -> RoutingModel.t` |
| val | [`writeSearchParameters`](../sig/ROUTING_IO.md#val-writesearchparameters) | `{compress : bool} -> string * {christofidesUseMinMatching : bool, firstSolution : RoutingSolver.first_solution_strategy, glsLambda : real, glsResetOnNewBest : bool, ils : {acceptance : RoutingSolver.ils_acceptance, improvePerturbed : bool, maxIterations : int, recreate : RoutingSolver.ils_recreate, ruinStrategies : RoutingSolver.ils_ruin list} option, limits : {maxBytes : IntInf.int, maxDimensions : int, maxDisjunctions : int, maxIlsIters : int, maxLsSteps : int, maxNodes : int, maxSolutions : int, maxVehicles : int}, maxLsSteps : int, maxSolutions : int, metaheuristic : RoutingSolver.metaheuristic, operators : {cross : bool, exchange : bool, exchangePair : bool, exchangeSubtrip : bool, extendedSwapActive : bool, fullPathLns : bool, globalCheapestInsertionLns : bool, inactiveLns : bool, insertionLns : bool, lightRelocatePair : bool, linKernighan : bool, makeActive : bool, makeChainInactive : bool, makeInactive : bool, orOpt : bool, pathLns : bool, relocate : bool, relocateAndMakeActive : bool, relocateExpensiveChain : bool, relocateNeighbors : bool, relocatePair : bool, relocateSubtrip : bool, swapActive : bool, swapActiveChain : bool, tspOpt : bool, twoOpt : bool}, saFinalTemp : real, saInitialTemp : real, seed : Word64.word, tabuTenure : int, useCpSat : bool} -> unit` |
| val | [`writeSolution`](../sig/ROUTING_IO.md#val-writesolution) | `{compress : bool} -> string * RoutingModel.t * {costs : {arcCost : IntInf.int, disjunctionPenalty : IntInf.int, fixedCost : IntInf.int, globalSpanCost : IntInf.int, piecewiseCost : IntInf.int, softBoundCost : IntInf.int, spanCost : IntInf.int, totalCost : IntInf.int}, lsSteps : int, routes : int list vector, schedules : {breakStarts : IntInf.int list vector, cumuls : IntInf.int vector vector, dimension : string} list, solutionsFound : int, status : RoutingSolver.status, totalCost : IntInf.int, unperformed : int list} -> unit` |

---

<sub>Generated by runedoc from lib/math/routing/io/routing\_io.sml; do not edit.</sub>
