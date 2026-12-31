# structure RoutingSolver

[Vehicle Routing and Local Search](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **RoutingSolver**

|  |  |
| --- | --- |
| Signature | [`ROUTING_SOLVER`](../sig/ROUTING_SOLVER.md) |
| Status | required |
| Members | 21 |
| Tests | not listed |
| Source | [lib/math/routing/routing\_solver.sml](../../../../../lib/math/routing/routing_solver.sml) |

## Synopsis

```sml
structure RoutingSolver :> ROUTING_SOLVER
```

Unified vehicle routing solver with 16 first-solution strategies, 26 local
search neighborhood operators, and 5 deterministic metaheuristics.

## Members

What each means is on [`ROUTING_SOLVER`](../sig/ROUTING_SOLVER.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`cooling_schedule`](../sig/ROUTING_SOLVER.md#type-cooling_schedule) | `ExponentialCooling` &#124; `LinearCooling` |
| datatype | [`first_solution_strategy`](../sig/ROUTING_SOLVER.md#type-first_solution_strategy) | `Automatic` &#124; `PathCheapestArc` &#124; `PathMostConstrainedArc` &#124; `EvaluatorStrategy` &#124; `Savings` &#124; `ParallelSavings` &#124; `Sweep` &#124; `Christofides` &#124; `AllUnperformed` &#124; `BestInsertion` &#124; `ParallelCheapestInsertion` &#124; `SequentialCheapestInsertion` &#124; `LocalCheapestInsertion` &#124; `LocalCheapestCostInsertion` &#124; `GlobalCheapestArc` &#124; `LocalCheapestArc` &#124; `FirstUnboundMinValue` |
| datatype | [`ils_acceptance`](../sig/ROUTING_SOLVER.md#type-ils_acceptance) | `GreedyAcceptance` &#124; `SimulatedAnnealingAcceptance` &#124; `ThresholdAcceptance` &#124; `RecordToRecordAcceptance` |
| type | [`ils_options`](../sig/ROUTING_SOLVER.md#type-ils_options) | `{acceptance : ils_acceptance, improvePerturbed : bool, maxIterations : int, recreate : ils_recreate, ruinStrategies : ils_ruin list}` |
| datatype | [`ils_recreate`](../sig/ROUTING_SOLVER.md#type-ils_recreate) | `BlinkInsertion` &#124; `RegretInsertion` &#124; `LocalCheapestRecreate` &#124; `GlobalCheapestRecreate` |
| datatype | [`ils_ruin`](../sig/ROUTING_SOLVER.md#type-ils_ruin) | `SisrRuin` &#124; `RandomWalkRuin` &#124; `SpatiallyCloseRoutesRuin` &#124; `WorstRemovalRuin` |
| type | [`ls_operators`](../sig/ROUTING_SOLVER.md#type-ls_operators) | `{cross : bool, exchange : bool, exchangePair : bool, exchangeSubtrip : bool, extendedSwapActive : bool, fullPathLns : bool, globalCheapestInsertionLns : bool, inactiveLns : bool, insertionLns : bool, lightRelocatePair : bool, linKernighan : bool, makeActive : bool, makeChainInactive : bool, makeInactive : bool, orOpt : bool, pathLns : bool, relocate : bool, relocateAndMakeActive : bool, relocateExpensiveChain : bool, relocateNeighbors : bool, relocatePair : bool, relocateSubtrip : bool, swapActive : bool, swapActiveChain : bool, tspOpt : bool, twoOpt : bool}` |
| datatype | [`metaheuristic`](../sig/ROUTING_SOLVER.md#type-metaheuristic) | `MetaAutomatic` &#124; `GreedyDescent` &#124; `GuidedLocalSearch` &#124; `SimulatedAnnealing` &#124; `TabuSearch` &#124; `GenericTabuSearch` &#124; `IteratedLocalSearch` |
| type | [`search_parameters`](../sig/ROUTING_SOLVER.md#type-search_parameters) | `{christofidesUseMinMatching : bool, firstSolution : first_solution_strategy, glsLambda : real, glsResetOnNewBest : bool, ils : ils_options option, limits : {maxBytes : IntInf.int, maxDimensions : int, maxDisjunctions : int, maxIlsIters : int, maxLsSteps : int, maxNodes : int, maxSolutions : int, maxVehicles : int}, maxLsSteps : int, maxSolutions : int, metaheuristic : metaheuristic, operators : ls_operators, saFinalTemp : real, saInitialTemp : real, seed : Word64.word, tabuTenure : int, useCpSat : bool}` |
| type | [`solution`](../sig/ROUTING_SOLVER.md#type-solution) | `{costs : {arcCost : IntInf.int, disjunctionPenalty : IntInf.int, fixedCost : IntInf.int, globalSpanCost : IntInf.int, piecewiseCost : IntInf.int, softBoundCost : IntInf.int, spanCost : IntInf.int, totalCost : IntInf.int}, lsSteps : int, routes : int list vector, schedules : {breakStarts : IntInf.int list vector, cumuls : IntInf.int vector vector, dimension : string} list, solutionsFound : int, status : status, totalCost : IntInf.int, unperformed : int list}` |
| datatype | [`status`](../sig/ROUTING_SOLVER.md#type-status) | `NotSolved` &#124; `Optimal` &#124; `Success` &#124; `PartialLocalOptNotReached` &#124; `Fail` &#124; `FailLimit` &#124; `Invalid` &#124; `Infeasible` |
| val | [`allOperatorsOff`](../sig/ROUTING_SOLVER.md#val-alloperatorsoff) | `ls_operators` |
| val | [`defaultIlsOptions`](../sig/ROUTING_SOLVER.md#val-defaultilsoptions) | `ils_options` |
| val | [`defaultOperators`](../sig/ROUTING_SOLVER.md#val-defaultoperators) | `ls_operators` |
| val | [`defaultParameters`](../sig/ROUTING_SOLVER.md#val-defaultparameters) | `search_parameters` |
| val | [`metaheuristicToString`](../sig/ROUTING_SOLVER.md#val-metaheuristictostring) | `metaheuristic -> string` |
| val | [`solve`](../sig/ROUTING_SOLVER.md#val-solve) | `search_parameters -> RoutingModel.t -> solution` |
| val | [`solveFromRoutes`](../sig/ROUTING_SOLVER.md#val-solvefromroutes) | `search_parameters -> RoutingModel.t * int list vector -> solution` |
| val | [`solveWithSat`](../sig/ROUTING_SOLVER.md#val-solvewithsat) | `(RoutingModel.t -> solution option) option -> search_parameters -> RoutingModel.t -> solution` |
| val | [`statusToString`](../sig/ROUTING_SOLVER.md#val-statustostring) | `status -> string` |
| val | [`strategyToString`](../sig/ROUTING_SOLVER.md#val-strategytostring) | `first_solution_strategy -> string` |

---

<sub>Generated by runedoc from lib/math/routing/routing\_solver.sml; do not edit.</sub>
