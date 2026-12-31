# signature ORTOOLS_ROUTING

[Google OR-Tools Routing Compatibility](../README.md) &rsaquo; Mathematics &rsaquo; **ORTOOLS_ROUTING**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 50 of 50 entries documented |
| Tests | not listed |
| Source | [lib/compat/ortools/routing/ortools\_routing\_sig.sml](../../../../../lib/compat/ortools/routing/ortools_routing_sig.sml) |

## Synopsis

```sml
signature ORTOOLS_ROUTING
structure OrToolsRouting :> ORTOOLS_ROUTING
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OrToolsRouting`](../str/OrToolsRouting.md) | Shallow vendor-isolated Google OR-Tools v10.0 vehicle routing facade delegating 100% of logic to `lib/math/routing` and `lib/math/routing/io`. | [lib/compat/ortools/routing/ortools\_routing.sml](../../../../../lib/compat/ortools/routing/ortools_routing.sml) |

Shallow vendor-isolated Google OR-Tools v10.0 vehicle routing facade.

Provides pure immutable handle-passing adapters mirroring OR-Tools
`RoutingIndexManager`, [`RoutingModel`](../../../math/routing/str/RoutingModel.md), `RoutingSearchParameters`,
`DefaultRoutingSearchParameters`, `SolveWithParameters`, and `Assignment`,
delegating 100% of search and serialization to `lib/math/routing`.

**Equivalents** Google OR-Tools v10.0 `ortools/routing/routing.h`,
`ortools.constraint_solver.pywrapcp` (`RoutingIndexManager`, [`RoutingModel`](../../../math/routing/str/RoutingModel.md),
`DefaultRoutingSearchParameters`).

## Contents

[Types and enums](#types-and-enums) &middot;
[RoutingIndexManager](#routingindexmanager) &middot;
[RoutingModel construction](#routingmodel-construction) &middot;
[Parameters and solving](#parameters-and-solving) &middot;
[Assignment inspection](#assignment-inspection)

## Interface

<pre>
signature ORTOOLS_ROUTING =
sig
  type <a href="#type-index_manager">index_manager</a> = RoutingIndex.t
  type <a href="#type-routing_model">routing_model</a>
  eqtype <a href="#type-transit_callback_id">transit_callback_id</a>
  type <a href="#type-search_parameters">search_parameters</a> = RoutingSolver.search_parameters
  type <a href="#type-assignment">assignment</a>
  datatype <a href="#type-status">status</a> = datatype RoutingSolver.status
  datatype <a href="#type-first_solution_strategy">first_solution_strategy</a> = datatype RoutingSolver.first_solution_strategy
  datatype <a href="#type-local_search_metaheuristic">local_search_metaheuristic</a> = datatype RoutingSolver.metaheuristic
  datatype <a href="#type-pickup_and_delivery_policy">pickup_and_delivery_policy</a> = datatype RoutingModel.pd_policy
  val <a href="#val-createindexmanager">createIndexManager</a> : {<a href="#fld-createindexmanager.numnodes">numNodes</a> : int, <a href="#fld-createindexmanager.numvehicles">numVehicles</a> : int, <a href="#fld-createindexmanager.depot">depot</a> : int} -&gt; index_manager
  val <a href="#val-createindexmanagerwithdepots">createIndexManagerWithDepots</a> : {
    <a href="#fld-createindexmanagerwithdepots.numnodes">numNodes</a> : int,
    <a href="#fld-createindexmanagerwithdepots.numvehicles">numVehicles</a> : int,
    <a href="#fld-createindexmanagerwithdepots.starts">starts</a> : int vector,
    <a href="#fld-createindexmanagerwithdepots.ends">ends</a> : int vector
  } -&gt; index_manager
  val <a href="#val-nodetoindex">nodeToIndex</a> : index_manager * int -&gt; int option
  val <a href="#val-indextonode">indexToNode</a> : index_manager * int -&gt; int
  val <a href="#val-startofvehicle">startOfVehicle</a> : index_manager * int -&gt; int
  val <a href="#val-endofvehicle">endOfVehicle</a> : index_manager * int -&gt; int
  val <a href="#val-createmodel">createModel</a> : index_manager -&gt; routing_model
  val <a href="#val-registertransitcallback">registerTransitCallback</a> : (int * int -&gt; IntInf.int) -&gt; routing_model -&gt; transit_callback_id * routing_model
  val <a href="#val-registerunarytransitcallback">registerUnaryTransitCallback</a> : (int -&gt; IntInf.int) -&gt; routing_model -&gt; transit_callback_id * routing_model
  val <a href="#val-setarccostevaluatorofallvehicles">setArcCostEvaluatorOfAllVehicles</a> : transit_callback_id -&gt; routing_model -&gt; routing_model
  val <a href="#val-setarccostevaluatorofvehicle">setArcCostEvaluatorOfVehicle</a> : transit_callback_id * int -&gt; routing_model -&gt; routing_model
  val <a href="#val-setfixedcostofallvehicles">setFixedCostOfAllVehicles</a> : IntInf.int -&gt; routing_model -&gt; routing_model
  val <a href="#val-setfixedcostofvehicle">setFixedCostOfVehicle</a> : IntInf.int * int -&gt; routing_model -&gt; routing_model
  val <a href="#val-adddimension">addDimension</a> : {
    <a href="#fld-adddimension.callback">callback</a> : transit_callback_id,
    <a href="#fld-adddimension.slackmax">slackMax</a> : IntInf.int,
    <a href="#fld-adddimension.capacity">capacity</a> : IntInf.int,
    <a href="#fld-adddimension.fixstartcumultozero">fixStartCumulToZero</a> : bool,
    <a href="#fld-adddimension.name">name</a> : string
  } -&gt; routing_model -&gt; routing_model
  val <a href="#val-adddimensionwithvehiclecapacity">addDimensionWithVehicleCapacity</a> : {
    <a href="#fld-adddimensionwithvehiclecapacity.callback">callback</a> : transit_callback_id,
    <a href="#fld-adddimensionwithvehiclecapacity.slackmax">slackMax</a> : IntInf.int,
    <a href="#fld-adddimensionwithvehiclecapacity.capacities">capacities</a> : IntInf.int vector,
    <a href="#fld-adddimensionwithvehiclecapacity.fixstartcumultozero">fixStartCumulToZero</a> : bool,
    <a href="#fld-adddimensionwithvehiclecapacity.name">name</a> : string
  } -&gt; routing_model -&gt; routing_model
  val <a href="#val-setcumulrange">setCumulRange</a> : string * int * IntInf.int * IntInf.int -&gt; routing_model -&gt; routing_model
  val <a href="#val-setcumulsoftlowerbound">setCumulSoftLowerBound</a> : string * int * IntInf.int * IntInf.int -&gt; routing_model -&gt; routing_model
  val <a href="#val-setcumulsoftupperbound">setCumulSoftUpperBound</a> : string * int * IntInf.int * IntInf.int -&gt; routing_model -&gt; routing_model
  val <a href="#val-setspanupperboundforvehicle">setSpanUpperBoundForVehicle</a> : string * IntInf.int * int -&gt; routing_model -&gt; routing_model
  val <a href="#val-setspancostcoefficientforvehicle">setSpanCostCoefficientForVehicle</a> : string * IntInf.int * int -&gt; routing_model -&gt; routing_model
  val <a href="#val-setspancostcoefficientforallvehicles">setSpanCostCoefficientForAllVehicles</a> : string * IntInf.int -&gt; routing_model -&gt; routing_model
  val <a href="#val-setglobalspancostcoefficient">setGlobalSpanCostCoefficient</a> : string * IntInf.int -&gt; routing_model -&gt; routing_model
  val <a href="#val-setbreakintervalsofvehicle">setBreakIntervalsOfVehicle</a> : string * RoutingModel.break_interval list * int -&gt; routing_model -&gt; routing_model
  val <a href="#val-addpickupanddelivery">addPickupAndDelivery</a> : int * int -&gt; routing_model -&gt; routing_model
  val <a href="#val-setpickupanddeliverypolicyofallvehicles">setPickupAndDeliveryPolicyOfAllVehicles</a> : pickup_and_delivery_policy -&gt; routing_model -&gt; routing_model
  val <a href="#val-adddisjunction">addDisjunction</a> : {
    <a href="#fld-adddisjunction.indices">indices</a> : int list,
    <a href="#fld-adddisjunction.penalty">penalty</a> : IntInf.int option,
    <a href="#fld-adddisjunction.maxcardinality">maxCardinality</a> : int
  } -&gt; routing_model -&gt; routing_model
  val <a href="#val-setallowedvehiclesforindex">setAllowedVehiclesForIndex</a> : int list * int -&gt; routing_model -&gt; routing_model
  val <a href="#val-underlyingmodel">underlyingModel</a> : routing_model -&gt; RoutingModel.t
  val <a href="#val-defaultroutingsearchparameters">defaultRoutingSearchParameters</a> : unit -&gt; search_parameters
  val <a href="#val-solvewithparameters">solveWithParameters</a> : search_parameters -&gt; routing_model -&gt; assignment
  val <a href="#val-solvefromrouteswithparameters">solveFromRoutesWithParameters</a> : search_parameters -&gt; routing_model * int list vector -&gt; assignment
  val <a href="#val-encodesearchparameters">encodeSearchParameters</a> : search_parameters -&gt; Word8Vector.vector
  val <a href="#val-decodesearchparameters">decodeSearchParameters</a> : Word8Vector.vector -&gt; search_parameters
  val <a href="#val-status">status</a> : assignment -&gt; status
  val <a href="#val-objectivevalue">objectiveValue</a> : assignment -&gt; IntInf.int
  val <a href="#val-isend">isEnd</a> : assignment * int -&gt; bool
  val <a href="#val-nextvarvalue">nextVarValue</a> : assignment * int -&gt; int
  val <a href="#val-routes">routes</a> : assignment -&gt; int list vector
  val <a href="#val-routenodes">routeNodes</a> : assignment * int -&gt; int list
  val <a href="#val-unperformed">unperformed</a> : assignment -&gt; int list
  val <a href="#val-underlyingsolution">underlyingSolution</a> : assignment -&gt; RoutingSolver.solution
end
</pre>

## Types and enums

### <a name="type-index_manager"></a>`index_manager`

```sml
type index_manager = RoutingIndex.t
```

Multi-depot node-to-index manager aliasing [`RoutingIndex.t`](../../../math/routing/sig/ROUTING_INDEX.md#type-t).

### <a name="type-routing_model"></a>`routing_model`

```sml
type routing_model
```

Pure immutable OR-Tools routing model handle carrying registered transit callbacks.

### <a name="type-transit_callback_id"></a>`transit_callback_id`

```sml
eqtype transit_callback_id
```

Opaque handle identifying a transit callback registered on a [`routing_model`](#type-routing_model).

### <a name="type-search_parameters"></a>`search_parameters`

```sml
type search_parameters = RoutingSolver.search_parameters
```

Search parameters aliasing [`RoutingSolver.search_parameters`](../../../math/routing/sig/ROUTING_SOLVER.md#type-search_parameters).

### <a name="type-assignment"></a>`assignment`

```sml
type assignment
```

Solved routing assignment handle mirroring OR-Tools `Assignment`.

### <a name="type-status"></a>`status`

```sml
datatype status = datatype RoutingSolver.status
```

Search termination outcome replicated from [`RoutingSolver.status`](../../../math/routing/sig/ROUTING_SOLVER.md#type-status).

### <a name="type-first_solution_strategy"></a>`first_solution_strategy`

```sml
datatype first_solution_strategy = datatype RoutingSolver.first_solution_strategy
```

First-solution heuristic replicated from [`RoutingSolver.first_solution_strategy`](../../../math/routing/sig/ROUTING_SOLVER.md#type-first_solution_strategy).

### <a name="type-local_search_metaheuristic"></a>`local_search_metaheuristic`

```sml
datatype local_search_metaheuristic = datatype RoutingSolver.metaheuristic
```

Local search metaheuristic replicated from [`RoutingSolver.metaheuristic`](../../../math/routing/sig/ROUTING_SOLVER.md#type-metaheuristic).

### <a name="type-pickup_and_delivery_policy"></a>`pickup_and_delivery_policy`

```sml
datatype pickup_and_delivery_policy = datatype RoutingModel.pd_policy
```

Pickup-and-delivery ordering policy replicated from [`RoutingModel.pd_policy`](../../../math/routing/sig/ROUTING_MODEL.md#type-pd_policy).

## RoutingIndexManager

### <a name="val-createindexmanager"></a>`createIndexManager`

```sml
val createIndexManager : {numNodes : int, numVehicles : int, depot : int} -> index_manager
```

`createIndexManager {numNodes, numVehicles, depot}` builds a single-depot `RoutingIndexManager`.

**Raises** [`RoutingError.Error`](../../../math/routing/sig/ROUTING_ERROR.md#exn-error) on invalid node/vehicle counts or out-of-range depot.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-createindexmanager.numnodes"></a>`numNodes` | `int` |  |
| <a name="fld-createindexmanager.numvehicles"></a>`numVehicles` | `int` |  |
| <a name="fld-createindexmanager.depot"></a>`depot` | `int` |  |

### <a name="val-createindexmanagerwithdepots"></a>`createIndexManagerWithDepots`

```sml
val createIndexManagerWithDepots : {
  numNodes : int,
  numVehicles : int,
  starts : int vector,
  ends : int vector
} -> index_manager
```

`createIndexManagerWithDepots spec` builds a multi-depot `RoutingIndexManager`.

**Raises** [`RoutingError.Error`](../../../math/routing/sig/ROUTING_ERROR.md#exn-error) on invalid counts or out-of-range start/end depots.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-createindexmanagerwithdepots.numnodes"></a>`numNodes` | `int` |  |
| <a name="fld-createindexmanagerwithdepots.numvehicles"></a>`numVehicles` | `int` |  |
| <a name="fld-createindexmanagerwithdepots.starts"></a>`starts` | `int vector` |  |
| <a name="fld-createindexmanagerwithdepots.ends"></a>`ends` | `int vector` |  |

### <a name="val-nodetoindex"></a>`nodeToIndex`

```sml
val nodeToIndex : index_manager * int -> int option
```

`nodeToIndex (mgr, node)` maps user node `node` to its internal variable index, if any.

**Raises** [`RoutingError.Error`](../../../math/routing/sig/ROUTING_ERROR.md#exn-error) if `node` is out of range.

### <a name="val-indextonode"></a>`indexToNode`

```sml
val indexToNode : index_manager * int -> int
```

`indexToNode (mgr, idx)` maps internal variable index `idx` back to its user node.

**Raises** [`RoutingError.Error`](../../../math/routing/sig/ROUTING_ERROR.md#exn-error) if `idx` is out of range.

### <a name="val-startofvehicle"></a>`startOfVehicle`

```sml
val startOfVehicle : index_manager * int -> int
```

`startOfVehicle (mgr, v)` returns the start variable index of vehicle `v`.

**Raises** [`RoutingError.Error`](../../../math/routing/sig/ROUTING_ERROR.md#exn-error) if `v` is out of range.

### <a name="val-endofvehicle"></a>`endOfVehicle`

```sml
val endOfVehicle : index_manager * int -> int
```

`endOfVehicle (mgr, v)` returns the end variable index of vehicle `v`.

**Raises** [`RoutingError.Error`](../../../math/routing/sig/ROUTING_ERROR.md#exn-error) if `v` is out of range.

## RoutingModel construction

### <a name="val-createmodel"></a>`createModel`

```sml
val createModel : index_manager -> routing_model
```

`createModel mgr` constructs a fresh immutable [`RoutingModel`](../../../math/routing/str/RoutingModel.md) over `mgr`.

### <a name="val-registertransitcallback"></a>`registerTransitCallback`

```sml
val registerTransitCallback : (int * int -> IntInf.int) -> routing_model -> transit_callback_id * routing_model
```

`registerTransitCallback f m` registers arc transit callback `f` and returns `(id, m')`.

### <a name="val-registerunarytransitcallback"></a>`registerUnaryTransitCallback`

```sml
val registerUnaryTransitCallback : (int -> IntInf.int) -> routing_model -> transit_callback_id * routing_model
```

`registerUnaryTransitCallback f m` registers unary node transit callback `f` and returns `(id, m')`.

### <a name="val-setarccostevaluatorofallvehicles"></a>`setArcCostEvaluatorOfAllVehicles`

```sml
val setArcCostEvaluatorOfAllVehicles : transit_callback_id -> routing_model -> routing_model
```

`setArcCostEvaluatorOfAllVehicles cb m` sets registered callback `cb` as arc cost for all vehicles.

**Raises** [`RoutingError.Error`](../../../math/routing/sig/ROUTING_ERROR.md#exn-error) with `InvalidModel` if `cb` is not registered on `m`.

### <a name="val-setarccostevaluatorofvehicle"></a>`setArcCostEvaluatorOfVehicle`

```sml
val setArcCostEvaluatorOfVehicle : transit_callback_id * int -> routing_model -> routing_model
```

`setArcCostEvaluatorOfVehicle (cb, v) m` sets registered callback `cb` as arc cost for vehicle `v`.

**Raises** [`RoutingError.Error`](../../../math/routing/sig/ROUTING_ERROR.md#exn-error) on unknown `cb` or out-of-range `v`.

### <a name="val-setfixedcostofallvehicles"></a>`setFixedCostOfAllVehicles`

```sml
val setFixedCostOfAllVehicles : IntInf.int -> routing_model -> routing_model
```

`setFixedCostOfAllVehicles cost m` sets the fixed activation cost of every vehicle in `m`.

### <a name="val-setfixedcostofvehicle"></a>`setFixedCostOfVehicle`

```sml
val setFixedCostOfVehicle : IntInf.int * int -> routing_model -> routing_model
```

`setFixedCostOfVehicle (cost, v) m` sets the fixed activation cost of vehicle `v` in `m`.

**Raises** [`RoutingError.Error`](../../../math/routing/sig/ROUTING_ERROR.md#exn-error) if `v` is out of range.

### <a name="val-adddimension"></a>`addDimension`

```sml
val addDimension : {
  callback : transit_callback_id,
  slackMax : IntInf.int,
  capacity : IntInf.int,
  fixStartCumulToZero : bool,
  name : string
} -> routing_model -> routing_model
```

`addDimension spec m` adds a homogeneous cumulative dimension backed by registered callback `callback`.

**Raises** [`RoutingError.Error`](../../../math/routing/sig/ROUTING_ERROR.md#exn-error) on unknown callback, duplicate dimension name, or invalid bounds.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-adddimension.callback"></a>`callback` | `transit_callback_id` |  |
| <a name="fld-adddimension.slackmax"></a>`slackMax` | `IntInf.int` |  |
| <a name="fld-adddimension.capacity"></a>`capacity` | `IntInf.int` |  |
| <a name="fld-adddimension.fixstartcumultozero"></a>`fixStartCumulToZero` | `bool` |  |
| <a name="fld-adddimension.name"></a>`name` | `string` |  |

### <a name="val-adddimensionwithvehiclecapacity"></a>`addDimensionWithVehicleCapacity`

```sml
val addDimensionWithVehicleCapacity : {
  callback : transit_callback_id,
  slackMax : IntInf.int,
  capacities : IntInf.int vector,
  fixStartCumulToZero : bool,
  name : string
} -> routing_model -> routing_model
```

`addDimensionWithVehicleCapacity spec m` adds a dimension with per-vehicle capacity vector.

**Raises** [`RoutingError.Error`](../../../math/routing/sig/ROUTING_ERROR.md#exn-error) on unknown callback, duplicate name, or invalid capacities.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-adddimensionwithvehiclecapacity.callback"></a>`callback` | `transit_callback_id` |  |
| <a name="fld-adddimensionwithvehiclecapacity.slackmax"></a>`slackMax` | `IntInf.int` |  |
| <a name="fld-adddimensionwithvehiclecapacity.capacities"></a>`capacities` | `IntInf.int vector` |  |
| <a name="fld-adddimensionwithvehiclecapacity.fixstartcumultozero"></a>`fixStartCumulToZero` | `bool` |  |
| <a name="fld-adddimensionwithvehiclecapacity.name"></a>`name` | `string` |  |

### <a name="val-setcumulrange"></a>`setCumulRange`

```sml
val setCumulRange : string * int * IntInf.int * IntInf.int -> routing_model -> routing_model
```

`setCumulRange (dimName, idx, lo, hi) m` tightens the cumulative window `[lo, hi]` at `idx`.

**Raises** [`RoutingError.Error`](../../../math/routing/sig/ROUTING_ERROR.md#exn-error) on unknown dimension, invalid index, or `lo > hi`.

### <a name="val-setcumulsoftlowerbound"></a>`setCumulSoftLowerBound`

```sml
val setCumulSoftLowerBound : string * int * IntInf.int * IntInf.int -> routing_model -> routing_model
```

`setCumulSoftLowerBound (dimName, idx, bound, coeff) m` sets a soft lower bound on `dimName`.

**Raises** [`RoutingError.Error`](../../../math/routing/sig/ROUTING_ERROR.md#exn-error) on unknown dimension, invalid index, or negative `coeff`.

### <a name="val-setcumulsoftupperbound"></a>`setCumulSoftUpperBound`

```sml
val setCumulSoftUpperBound : string * int * IntInf.int * IntInf.int -> routing_model -> routing_model
```

`setCumulSoftUpperBound (dimName, idx, bound, coeff) m` sets a soft upper bound on `dimName`.

**Raises** [`RoutingError.Error`](../../../math/routing/sig/ROUTING_ERROR.md#exn-error) on unknown dimension, invalid index, or negative `coeff`.

### <a name="val-setspanupperboundforvehicle"></a>`setSpanUpperBoundForVehicle`

```sml
val setSpanUpperBoundForVehicle : string * IntInf.int * int -> routing_model -> routing_model
```

`setSpanUpperBoundForVehicle (dimName, ub, v) m` caps vehicle `v`'s span on `dimName` at `ub`.

**Raises** [`RoutingError.Error`](../../../math/routing/sig/ROUTING_ERROR.md#exn-error) on unknown dimension, invalid vehicle, or negative `ub`.

### <a name="val-setspancostcoefficientforvehicle"></a>`setSpanCostCoefficientForVehicle`

```sml
val setSpanCostCoefficientForVehicle : string * IntInf.int * int -> routing_model -> routing_model
```

`setSpanCostCoefficientForVehicle (dimName, coeff, v) m` sets vehicle `v`'s span cost coefficient.

**Raises** [`RoutingError.Error`](../../../math/routing/sig/ROUTING_ERROR.md#exn-error) on unknown dimension, invalid vehicle, or negative `coeff`.

### <a name="val-setspancostcoefficientforallvehicles"></a>`setSpanCostCoefficientForAllVehicles`

```sml
val setSpanCostCoefficientForAllVehicles : string * IntInf.int -> routing_model -> routing_model
```

`setSpanCostCoefficientForAllVehicles (dimName, coeff) m` sets the span cost coefficient for all vehicles.

**Raises** [`RoutingError.Error`](../../../math/routing/sig/ROUTING_ERROR.md#exn-error) on unknown dimension or negative `coeff`.

### <a name="val-setglobalspancostcoefficient"></a>`setGlobalSpanCostCoefficient`

```sml
val setGlobalSpanCostCoefficient : string * IntInf.int -> routing_model -> routing_model
```

`setGlobalSpanCostCoefficient (dimName, coeff) m` sets the global span cost coefficient on `dimName`.

**Raises** [`RoutingError.Error`](../../../math/routing/sig/ROUTING_ERROR.md#exn-error) on unknown dimension or negative `coeff`.

### <a name="val-setbreakintervalsofvehicle"></a>`setBreakIntervalsOfVehicle`

```sml
val setBreakIntervalsOfVehicle : string * RoutingModel.break_interval list * int -> routing_model -> routing_model
```

`setBreakIntervalsOfVehicle (dimName, breaks, v) m` attaches driver breaks for vehicle `v`.

**Raises** [`RoutingError.Error`](../../../math/routing/sig/ROUTING_ERROR.md#exn-error) on unknown dimension, invalid vehicle, or malformed break interval.

### <a name="val-addpickupanddelivery"></a>`addPickupAndDelivery`

```sml
val addPickupAndDelivery : int * int -> routing_model -> routing_model
```

`addPickupAndDelivery (pickup, delivery) m` posts a same-vehicle pickup-before-delivery constraint.

**Raises** [`RoutingError.Error`](../../../math/routing/sig/ROUTING_ERROR.md#exn-error) if indices are not distinct visit indices.

### <a name="val-setpickupanddeliverypolicyofallvehicles"></a>`setPickupAndDeliveryPolicyOfAllVehicles`

```sml
val setPickupAndDeliveryPolicyOfAllVehicles : pickup_and_delivery_policy -> routing_model -> routing_model
```

`setPickupAndDeliveryPolicyOfAllVehicles policy m` sets the P&amp;D ordering policy on all vehicles.

### <a name="val-adddisjunction"></a>`addDisjunction`

```sml
val addDisjunction : {
  indices : int list,
  penalty : IntInf.int option,
  maxCardinality : int
} -> routing_model -> routing_model
```

`addDisjunction spec m` posts an optional or cardinality-bounded disjunction constraint on `m`.

**Raises** [`RoutingError.Error`](../../../math/routing/sig/ROUTING_ERROR.md#exn-error) on malformed disjunction parameters.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-adddisjunction.indices"></a>`indices` | `int list` |  |
| <a name="fld-adddisjunction.penalty"></a>`penalty` | `IntInf.int option` |  |
| <a name="fld-adddisjunction.maxcardinality"></a>`maxCardinality` | `int` |  |

### <a name="val-setallowedvehiclesforindex"></a>`setAllowedVehiclesForIndex`

```sml
val setAllowedVehiclesForIndex : int list * int -> routing_model -> routing_model
```

`setAllowedVehiclesForIndex (vehicles, idx) m` restricts visit `idx` to vehicles in `vehicles`.

**Raises** [`RoutingError.Error`](../../../math/routing/sig/ROUTING_ERROR.md#exn-error) on invalid index, empty list, or out-of-range vehicle.

### <a name="val-underlyingmodel"></a>`underlyingModel`

```sml
val underlyingModel : routing_model -> RoutingModel.t
```

`underlyingModel m` extracts the Layer 1 [`RoutingModel.t`](../../../math/routing/sig/ROUTING_MODEL.md#type-t) backed by `m`.

## Parameters and solving

### <a name="val-defaultroutingsearchparameters"></a>`defaultRoutingSearchParameters`

```sml
val defaultRoutingSearchParameters : unit -> search_parameters
```

`defaultRoutingSearchParameters ()` returns OR-Tools default search parameters.

### <a name="val-solvewithparameters"></a>`solveWithParameters`

```sml
val solveWithParameters : search_parameters -> routing_model -> assignment
```

`solveWithParameters params m` solves `m` under `params` by delegating to [`RoutingSolver.solve`](../../../math/routing/sig/ROUTING_SOLVER.md#val-solve).

**Raises** [`RoutingError.Error`](../../../math/routing/sig/ROUTING_ERROR.md#exn-error) on invalid parameter limits.

### <a name="val-solvefromrouteswithparameters"></a>`solveFromRoutesWithParameters`

```sml
val solveFromRoutesWithParameters : search_parameters -> routing_model * int list vector -> assignment
```

`solveFromRoutesWithParameters params (m, initRoutes)` improves `initRoutes` via [`RoutingSolver.solveFromRoutes`](../../../math/routing/sig/ROUTING_SOLVER.md#val-solvefromroutes).

**Raises** [`RoutingError.Error`](../../../math/routing/sig/ROUTING_ERROR.md#exn-error) on invalid parameter limits.

### <a name="val-encodesearchparameters"></a>`encodeSearchParameters`

```sml
val encodeSearchParameters : search_parameters -> Word8Vector.vector
```

`encodeSearchParameters params` encodes `params` to OR-Tools Protobuf wire bytes via [`RoutingProto`](../../../math/routing-io/str/RoutingProto.md).

**Raises** [`RoutingError.Error`](../../../math/routing/sig/ROUTING_ERROR.md#exn-error) on codec or limit errors.

### <a name="val-decodesearchparameters"></a>`decodeSearchParameters`

```sml
val decodeSearchParameters : Word8Vector.vector -> search_parameters
```

`decodeSearchParameters bytes` decodes OR-Tools Protobuf `RoutingSearchParameters` under default limits.

**Raises** [`RoutingError.Error`](../../../math/routing/sig/ROUTING_ERROR.md#exn-error) on codec or limit errors.

## Assignment inspection

### <a name="val-status"></a>`status`

```sml
val status : assignment -> status
```

`status a` returns the solver termination status of assignment `a`.

### <a name="val-objectivevalue"></a>`objectiveValue`

```sml
val objectiveValue : assignment -> IntInf.int
```

`objectiveValue a` returns the exact total objective value of assignment `a`.

### <a name="val-isend"></a>`isEnd`

```sml
val isEnd : assignment * int -> bool
```

`isEnd (a, idx)` returns `true` iff internal index `idx` is a vehicle end index.

**Raises** [`RoutingError.Error`](../../../math/routing/sig/ROUTING_ERROR.md#exn-error) if `idx` is out of range.

### <a name="val-nextvarvalue"></a>`nextVarValue`

```sml
val nextVarValue : assignment * int -> int
```

`nextVarValue (a, idx)` returns `NextVar(idx)` in `a` (next index on route, or `idx` if unperformed/end).

**Raises** [`RoutingError.Error`](../../../math/routing/sig/ROUTING_ERROR.md#exn-error) if `idx` is out of range.

### <a name="val-routes"></a>`routes`

```sml
val routes : assignment -> int list vector
```

`routes a` returns the per-vehicle visit index lists of assignment `a`.

### <a name="val-routenodes"></a>`routeNodes`

```sml
val routeNodes : assignment * int -> int list
```

`routeNodes (a, v)` returns the full user-node sequence `[startNode, ..., endNode]` of vehicle `v`.

**Raises** [`RoutingError.Error`](../../../math/routing/sig/ROUTING_ERROR.md#exn-error) if `v` is out of range.

### <a name="val-unperformed"></a>`unperformed`

```sml
val unperformed : assignment -> int list
```

`unperformed a` returns the sorted list of unperformed visit indices in assignment `a`.

### <a name="val-underlyingsolution"></a>`underlyingSolution`

```sml
val underlyingSolution : assignment -> RoutingSolver.solution
```

`underlyingSolution a` extracts the underlying Layer 1 [`RoutingSolver.solution`](../../../math/routing/sig/ROUTING_SOLVER.md#type-solution).

## See also

`ROUTING_INDEX`, `ROUTING_MODEL`, `ROUTING_SOLVER`, `ROUTING_PROTO`

---

<sub>Generated by runedoc from lib/compat/ortools/routing/ortools\_routing\_sig.sml; do not edit.</sub>
