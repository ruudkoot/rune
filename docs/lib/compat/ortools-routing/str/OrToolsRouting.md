# structure OrToolsRouting

[Google OR-Tools Routing Compatibility](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **OrToolsRouting**

|  |  |
| --- | --- |
| Signature | [`ORTOOLS_ROUTING`](../sig/ORTOOLS_ROUTING.md) |
| Status | required |
| Members | 50 |
| Tests | not listed |
| Source | [lib/compat/ortools/routing/ortools\_routing.sml](../../../../../lib/compat/ortools/routing/ortools_routing.sml) |

## Synopsis

```sml
structure OrToolsRouting :> ORTOOLS_ROUTING
```

Shallow vendor-isolated Google OR-Tools v10.0 vehicle routing facade
delegating 100% of logic to `lib/math/routing` and `lib/math/routing/io`.

## Members

What each means is on [`ORTOOLS_ROUTING`](../sig/ORTOOLS_ROUTING.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`assignment`](../sig/ORTOOLS_ROUTING.md#type-assignment) | *a type of its own* |
| datatype | [`first_solution_strategy`](../sig/ORTOOLS_ROUTING.md#type-first_solution_strategy) | `Automatic` &#124; `PathCheapestArc` &#124; `PathMostConstrainedArc` &#124; `EvaluatorStrategy` &#124; `Savings` &#124; `ParallelSavings` &#124; `Sweep` &#124; `Christofides` &#124; `AllUnperformed` &#124; `BestInsertion` &#124; `ParallelCheapestInsertion` &#124; `SequentialCheapestInsertion` &#124; `LocalCheapestInsertion` &#124; `LocalCheapestCostInsertion` &#124; `GlobalCheapestArc` &#124; `LocalCheapestArc` &#124; `FirstUnboundMinValue` |
| type | [`index_manager`](../sig/ORTOOLS_ROUTING.md#type-index_manager) | `RoutingIndex.t` |
| datatype | [`local_search_metaheuristic`](../sig/ORTOOLS_ROUTING.md#type-local_search_metaheuristic) | `MetaAutomatic` &#124; `GreedyDescent` &#124; `GuidedLocalSearch` &#124; `SimulatedAnnealing` &#124; `TabuSearch` &#124; `GenericTabuSearch` &#124; `IteratedLocalSearch` |
| datatype | [`pickup_and_delivery_policy`](../sig/ORTOOLS_ROUTING.md#type-pickup_and_delivery_policy) | `PdNoOrder` &#124; `PdLifo` &#124; `PdFifo` |
| type | [`routing_model`](../sig/ORTOOLS_ROUTING.md#type-routing_model) | *a type of its own* |
| type | [`search_parameters`](../sig/ORTOOLS_ROUTING.md#type-search_parameters) | `{christofidesUseMinMatching : bool, firstSolution : RoutingSolver.first_solution_strategy, glsLambda : real, glsResetOnNewBest : bool, ils : {acceptance : RoutingSolver.ils_acceptance, improvePerturbed : bool, maxIterations : int, recreate : RoutingSolver.ils_recreate, ruinStrategies : RoutingSolver.ils_ruin list} option, limits : {maxBytes : IntInf.int, maxDimensions : int, maxDisjunctions : int, maxIlsIters : int, maxLsSteps : int, maxNodes : int, maxSolutions : int, maxVehicles : int}, maxLsSteps : int, maxSolutions : int, metaheuristic : RoutingSolver.metaheuristic, operators : {cross : bool, exchange : bool, exchangePair : bool, exchangeSubtrip : bool, extendedSwapActive : bool, fullPathLns : bool, globalCheapestInsertionLns : bool, inactiveLns : bool, insertionLns : bool, lightRelocatePair : bool, linKernighan : bool, makeActive : bool, makeChainInactive : bool, makeInactive : bool, orOpt : bool, pathLns : bool, relocate : bool, relocateAndMakeActive : bool, relocateExpensiveChain : bool, relocateNeighbors : bool, relocatePair : bool, relocateSubtrip : bool, swapActive : bool, swapActiveChain : bool, tspOpt : bool, twoOpt : bool}, saFinalTemp : real, saInitialTemp : real, seed : Word64.word, tabuTenure : int, useCpSat : bool}` |
| datatype | [`status`](../sig/ORTOOLS_ROUTING.md#type-status) | `NotSolved` &#124; `Optimal` &#124; `Success` &#124; `PartialLocalOptNotReached` &#124; `Fail` &#124; `FailLimit` &#124; `Invalid` &#124; `Infeasible` |
| type | [`transit_callback_id`](../sig/ORTOOLS_ROUTING.md#type-transit_callback_id) | *a type of its own* |
| val | [`addDimension`](../sig/ORTOOLS_ROUTING.md#val-adddimension) | `{callback : transit_callback_id, capacity : IntInf.int, fixStartCumulToZero : bool, name : string, slackMax : IntInf.int} -> routing_model -> routing_model` |
| val | [`addDimensionWithVehicleCapacity`](../sig/ORTOOLS_ROUTING.md#val-adddimensionwithvehiclecapacity) | `{callback : transit_callback_id, capacities : IntInf.int vector, fixStartCumulToZero : bool, name : string, slackMax : IntInf.int} -> routing_model -> routing_model` |
| val | [`addDisjunction`](../sig/ORTOOLS_ROUTING.md#val-adddisjunction) | `{indices : int list, maxCardinality : int, penalty : IntInf.int option} -> routing_model -> routing_model` |
| val | [`addPickupAndDelivery`](../sig/ORTOOLS_ROUTING.md#val-addpickupanddelivery) | `int * int -> routing_model -> routing_model` |
| val | [`createIndexManager`](../sig/ORTOOLS_ROUTING.md#val-createindexmanager) | `{depot : int, numNodes : int, numVehicles : int} -> RoutingIndex.t` |
| val | [`createIndexManagerWithDepots`](../sig/ORTOOLS_ROUTING.md#val-createindexmanagerwithdepots) | `{ends : int vector, numNodes : int, numVehicles : int, starts : int vector} -> RoutingIndex.t` |
| val | [`createModel`](../sig/ORTOOLS_ROUTING.md#val-createmodel) | `RoutingIndex.t -> routing_model` |
| val | [`decodeSearchParameters`](../sig/ORTOOLS_ROUTING.md#val-decodesearchparameters) | `Word8Vector.vector -> search_parameters` |
| val | [`defaultRoutingSearchParameters`](../sig/ORTOOLS_ROUTING.md#val-defaultroutingsearchparameters) | `unit -> search_parameters` |
| val | [`encodeSearchParameters`](../sig/ORTOOLS_ROUTING.md#val-encodesearchparameters) | `search_parameters -> Word8Vector.vector` |
| val | [`endOfVehicle`](../sig/ORTOOLS_ROUTING.md#val-endofvehicle) | `RoutingIndex.t * int -> int` |
| val | [`indexToNode`](../sig/ORTOOLS_ROUTING.md#val-indextonode) | `RoutingIndex.t * int -> int` |
| val | [`isEnd`](../sig/ORTOOLS_ROUTING.md#val-isend) | `assignment * int -> bool` |
| val | [`nextVarValue`](../sig/ORTOOLS_ROUTING.md#val-nextvarvalue) | `assignment * int -> int` |
| val | [`nodeToIndex`](../sig/ORTOOLS_ROUTING.md#val-nodetoindex) | `RoutingIndex.t * int -> int option` |
| val | [`objectiveValue`](../sig/ORTOOLS_ROUTING.md#val-objectivevalue) | `assignment -> IntInf.int` |
| val | [`registerTransitCallback`](../sig/ORTOOLS_ROUTING.md#val-registertransitcallback) | `(int * int -> IntInf.int) -> routing_model -> transit_callback_id * routing_model` |
| val | [`registerUnaryTransitCallback`](../sig/ORTOOLS_ROUTING.md#val-registerunarytransitcallback) | `(int -> IntInf.int) -> routing_model -> transit_callback_id * routing_model` |
| val | [`routeNodes`](../sig/ORTOOLS_ROUTING.md#val-routenodes) | `assignment * int -> int list` |
| val | [`routes`](../sig/ORTOOLS_ROUTING.md#val-routes) | `assignment -> int list vector` |
| val | [`setAllowedVehiclesForIndex`](../sig/ORTOOLS_ROUTING.md#val-setallowedvehiclesforindex) | `int list * int -> routing_model -> routing_model` |
| val | [`setArcCostEvaluatorOfAllVehicles`](../sig/ORTOOLS_ROUTING.md#val-setarccostevaluatorofallvehicles) | `transit_callback_id -> routing_model -> routing_model` |
| val | [`setArcCostEvaluatorOfVehicle`](../sig/ORTOOLS_ROUTING.md#val-setarccostevaluatorofvehicle) | `transit_callback_id * int -> routing_model -> routing_model` |
| val | [`setBreakIntervalsOfVehicle`](../sig/ORTOOLS_ROUTING.md#val-setbreakintervalsofvehicle) | `string * {duration : IntInf.int, isOptional : bool, name : string, startMax : IntInf.int, startMin : IntInf.int} list * int -> routing_model -> routing_model` |
| val | [`setCumulRange`](../sig/ORTOOLS_ROUTING.md#val-setcumulrange) | `string * int * IntInf.int * IntInf.int -> routing_model -> routing_model` |
| val | [`setCumulSoftLowerBound`](../sig/ORTOOLS_ROUTING.md#val-setcumulsoftlowerbound) | `string * int * IntInf.int * IntInf.int -> routing_model -> routing_model` |
| val | [`setCumulSoftUpperBound`](../sig/ORTOOLS_ROUTING.md#val-setcumulsoftupperbound) | `string * int * IntInf.int * IntInf.int -> routing_model -> routing_model` |
| val | [`setFixedCostOfAllVehicles`](../sig/ORTOOLS_ROUTING.md#val-setfixedcostofallvehicles) | `IntInf.int -> routing_model -> routing_model` |
| val | [`setFixedCostOfVehicle`](../sig/ORTOOLS_ROUTING.md#val-setfixedcostofvehicle) | `IntInf.int * int -> routing_model -> routing_model` |
| val | [`setGlobalSpanCostCoefficient`](../sig/ORTOOLS_ROUTING.md#val-setglobalspancostcoefficient) | `string * IntInf.int -> routing_model -> routing_model` |
| val | [`setPickupAndDeliveryPolicyOfAllVehicles`](../sig/ORTOOLS_ROUTING.md#val-setpickupanddeliverypolicyofallvehicles) | `RoutingModel.pd_policy -> routing_model -> routing_model` |
| val | [`setSpanCostCoefficientForAllVehicles`](../sig/ORTOOLS_ROUTING.md#val-setspancostcoefficientforallvehicles) | `string * IntInf.int -> routing_model -> routing_model` |
| val | [`setSpanCostCoefficientForVehicle`](../sig/ORTOOLS_ROUTING.md#val-setspancostcoefficientforvehicle) | `string * IntInf.int * int -> routing_model -> routing_model` |
| val | [`setSpanUpperBoundForVehicle`](../sig/ORTOOLS_ROUTING.md#val-setspanupperboundforvehicle) | `string * IntInf.int * int -> routing_model -> routing_model` |
| val | [`solveFromRoutesWithParameters`](../sig/ORTOOLS_ROUTING.md#val-solvefromrouteswithparameters) | `search_parameters -> routing_model * int list vector -> assignment` |
| val | [`solveWithParameters`](../sig/ORTOOLS_ROUTING.md#val-solvewithparameters) | `search_parameters -> routing_model -> assignment` |
| val | [`startOfVehicle`](../sig/ORTOOLS_ROUTING.md#val-startofvehicle) | `RoutingIndex.t * int -> int` |
| val | [`status`](../sig/ORTOOLS_ROUTING.md#val-status) | `assignment -> RoutingSolver.status` |
| val | [`underlyingModel`](../sig/ORTOOLS_ROUTING.md#val-underlyingmodel) | `routing_model -> RoutingModel.t` |
| val | [`underlyingSolution`](../sig/ORTOOLS_ROUTING.md#val-underlyingsolution) | `assignment -> {costs : {arcCost : IntInf.int, disjunctionPenalty : IntInf.int, fixedCost : IntInf.int, globalSpanCost : IntInf.int, piecewiseCost : IntInf.int, softBoundCost : IntInf.int, spanCost : IntInf.int, totalCost : IntInf.int}, lsSteps : int, routes : int list vector, schedules : {breakStarts : IntInf.int list vector, cumuls : IntInf.int vector vector, dimension : string} list, solutionsFound : int, status : RoutingSolver.status, totalCost : IntInf.int, unperformed : int list}` |
| val | [`unperformed`](../sig/ORTOOLS_ROUTING.md#val-unperformed) | `assignment -> int list` |

---

<sub>Generated by runedoc from lib/compat/ortools/routing/ortools\_routing.sml; do not edit.</sub>
