# structure OrTools.Routing

[Google OR-Tools Compatibility](../README.md) &rsaquo; [Structures](../structures.md) &rsaquo; **OrTools.Routing**

|  |  |
| --- | --- |
| Signatures | none: [`ORTOOLS`](../sig/ORTOOLS.md) specifies it inside [`OrTools`](../str/OrTools.md) |
| Status | required |
| Members | 50 |
| Tests | not listed |
| Source | [lib/compat/ortools/ortools.sml](../../../../../lib/compat/ortools/ortools.sml) |

## Members

The types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | `assignment` | *a type of its own* |
| datatype | `first_solution_strategy` | `Automatic` &#124; `PathCheapestArc` &#124; `PathMostConstrainedArc` &#124; `EvaluatorStrategy` &#124; `Savings` &#124; `ParallelSavings` &#124; `Sweep` &#124; `Christofides` &#124; `AllUnperformed` &#124; `BestInsertion` &#124; `ParallelCheapestInsertion` &#124; `SequentialCheapestInsertion` &#124; `LocalCheapestInsertion` &#124; `LocalCheapestCostInsertion` &#124; `GlobalCheapestArc` &#124; `LocalCheapestArc` &#124; `FirstUnboundMinValue` |
| type | `index_manager` | `RoutingIndex.t` |
| datatype | `local_search_metaheuristic` | `MetaAutomatic` &#124; `GreedyDescent` &#124; `GuidedLocalSearch` &#124; `SimulatedAnnealing` &#124; `TabuSearch` &#124; `GenericTabuSearch` &#124; `IteratedLocalSearch` |
| datatype | `pickup_and_delivery_policy` | `PdNoOrder` &#124; `PdLifo` &#124; `PdFifo` |
| type | `routing_model` | *a type of its own* |
| type | `search_parameters` | `{christofidesUseMinMatching : bool, firstSolution : RoutingSolver.first_solution_strategy, glsLambda : real, glsResetOnNewBest : bool, ils : {acceptance : RoutingSolver.ils_acceptance, improvePerturbed : bool, maxIterations : int, recreate : RoutingSolver.ils_recreate, ruinStrategies : RoutingSolver.ils_ruin list} option, limits : {maxBytes : IntInf.int, maxDimensions : int, maxDisjunctions : int, maxIlsIters : int, maxLsSteps : int, maxNodes : int, maxSolutions : int, maxVehicles : int}, maxLsSteps : int, maxSolutions : int, metaheuristic : RoutingSolver.metaheuristic, operators : {cross : bool, exchange : bool, exchangePair : bool, exchangeSubtrip : bool, extendedSwapActive : bool, fullPathLns : bool, globalCheapestInsertionLns : bool, inactiveLns : bool, insertionLns : bool, lightRelocatePair : bool, linKernighan : bool, makeActive : bool, makeChainInactive : bool, makeInactive : bool, orOpt : bool, pathLns : bool, relocate : bool, relocateAndMakeActive : bool, relocateExpensiveChain : bool, relocateNeighbors : bool, relocatePair : bool, relocateSubtrip : bool, swapActive : bool, swapActiveChain : bool, tspOpt : bool, twoOpt : bool}, saFinalTemp : real, saInitialTemp : real, seed : Word64.word, tabuTenure : int, useCpSat : bool}` |
| datatype | `status` | `NotSolved` &#124; `Optimal` &#124; `Success` &#124; `PartialLocalOptNotReached` &#124; `Fail` &#124; `FailLimit` &#124; `Invalid` &#124; `Infeasible` |
| type | `transit_callback_id` | *a type of its own* |
| val | `addDimension` | `{callback : OrToolsRouting.transit_callback_id, capacity : IntInf.int, fixStartCumulToZero : bool, name : string, slackMax : IntInf.int} -> OrToolsRouting.routing_model -> OrToolsRouting.routing_model` |
| val | `addDimensionWithVehicleCapacity` | `{callback : OrToolsRouting.transit_callback_id, capacities : IntInf.int vector, fixStartCumulToZero : bool, name : string, slackMax : IntInf.int} -> OrToolsRouting.routing_model -> OrToolsRouting.routing_model` |
| val | `addDisjunction` | `{indices : int list, maxCardinality : int, penalty : IntInf.int option} -> OrToolsRouting.routing_model -> OrToolsRouting.routing_model` |
| val | `addPickupAndDelivery` | `int * int -> OrToolsRouting.routing_model -> OrToolsRouting.routing_model` |
| val | `createIndexManager` | `{depot : int, numNodes : int, numVehicles : int} -> RoutingIndex.t` |
| val | `createIndexManagerWithDepots` | `{ends : int vector, numNodes : int, numVehicles : int, starts : int vector} -> RoutingIndex.t` |
| val | `createModel` | `RoutingIndex.t -> OrToolsRouting.routing_model` |
| val | `decodeSearchParameters` | `Word8Vector.vector -> search_parameters` |
| val | `defaultRoutingSearchParameters` | `unit -> search_parameters` |
| val | `encodeSearchParameters` | `search_parameters -> Word8Vector.vector` |
| val | `endOfVehicle` | `RoutingIndex.t * int -> int` |
| val | `indexToNode` | `RoutingIndex.t * int -> int` |
| val | `isEnd` | `OrToolsRouting.assignment * int -> bool` |
| val | `nextVarValue` | `OrToolsRouting.assignment * int -> int` |
| val | `nodeToIndex` | `RoutingIndex.t * int -> int option` |
| val | `objectiveValue` | `OrToolsRouting.assignment -> IntInf.int` |
| val | `registerTransitCallback` | `(int * int -> IntInf.int) -> OrToolsRouting.routing_model -> OrToolsRouting.transit_callback_id * OrToolsRouting.routing_model` |
| val | `registerUnaryTransitCallback` | `(int -> IntInf.int) -> OrToolsRouting.routing_model -> OrToolsRouting.transit_callback_id * OrToolsRouting.routing_model` |
| val | `routeNodes` | `OrToolsRouting.assignment * int -> int list` |
| val | `routes` | `OrToolsRouting.assignment -> int list vector` |
| val | `setAllowedVehiclesForIndex` | `int list * int -> OrToolsRouting.routing_model -> OrToolsRouting.routing_model` |
| val | `setArcCostEvaluatorOfAllVehicles` | `OrToolsRouting.transit_callback_id -> OrToolsRouting.routing_model -> OrToolsRouting.routing_model` |
| val | `setArcCostEvaluatorOfVehicle` | `OrToolsRouting.transit_callback_id * int -> OrToolsRouting.routing_model -> OrToolsRouting.routing_model` |
| val | `setBreakIntervalsOfVehicle` | `string * {duration : IntInf.int, isOptional : bool, name : string, startMax : IntInf.int, startMin : IntInf.int} list * int -> OrToolsRouting.routing_model -> OrToolsRouting.routing_model` |
| val | `setCumulRange` | `string * int * IntInf.int * IntInf.int -> OrToolsRouting.routing_model -> OrToolsRouting.routing_model` |
| val | `setCumulSoftLowerBound` | `string * int * IntInf.int * IntInf.int -> OrToolsRouting.routing_model -> OrToolsRouting.routing_model` |
| val | `setCumulSoftUpperBound` | `string * int * IntInf.int * IntInf.int -> OrToolsRouting.routing_model -> OrToolsRouting.routing_model` |
| val | `setFixedCostOfAllVehicles` | `IntInf.int -> OrToolsRouting.routing_model -> OrToolsRouting.routing_model` |
| val | `setFixedCostOfVehicle` | `IntInf.int * int -> OrToolsRouting.routing_model -> OrToolsRouting.routing_model` |
| val | `setGlobalSpanCostCoefficient` | `string * IntInf.int -> OrToolsRouting.routing_model -> OrToolsRouting.routing_model` |
| val | `setPickupAndDeliveryPolicyOfAllVehicles` | `RoutingModel.pd_policy -> OrToolsRouting.routing_model -> OrToolsRouting.routing_model` |
| val | `setSpanCostCoefficientForAllVehicles` | `string * IntInf.int -> OrToolsRouting.routing_model -> OrToolsRouting.routing_model` |
| val | `setSpanCostCoefficientForVehicle` | `string * IntInf.int * int -> OrToolsRouting.routing_model -> OrToolsRouting.routing_model` |
| val | `setSpanUpperBoundForVehicle` | `string * IntInf.int * int -> OrToolsRouting.routing_model -> OrToolsRouting.routing_model` |
| val | `solveFromRoutesWithParameters` | `search_parameters -> OrToolsRouting.routing_model * int list vector -> OrToolsRouting.assignment` |
| val | `solveWithParameters` | `search_parameters -> OrToolsRouting.routing_model -> OrToolsRouting.assignment` |
| val | `startOfVehicle` | `RoutingIndex.t * int -> int` |
| val | `status` | `OrToolsRouting.assignment -> RoutingSolver.status` |
| val | `underlyingModel` | `OrToolsRouting.routing_model -> RoutingModel.t` |
| val | `underlyingSolution` | `OrToolsRouting.assignment -> {costs : {arcCost : IntInf.int, disjunctionPenalty : IntInf.int, fixedCost : IntInf.int, globalSpanCost : IntInf.int, piecewiseCost : IntInf.int, softBoundCost : IntInf.int, spanCost : IntInf.int, totalCost : IntInf.int}, lsSteps : int, routes : int list vector, schedules : {breakStarts : IntInf.int list vector, cumuls : IntInf.int vector vector, dimension : string} list, solutionsFound : int, status : RoutingSolver.status, totalCost : IntInf.int, unperformed : int list}` |
| val | `unperformed` | `OrToolsRouting.assignment -> int list` |

---

<sub>Generated by runedoc from lib/compat/ortools/ortools.sml; do not edit.</sub>
