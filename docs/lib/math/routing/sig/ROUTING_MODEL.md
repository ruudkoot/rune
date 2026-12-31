# signature ROUTING_MODEL

[Vehicle Routing and Local Search](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **ROUTING_MODEL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 40 of 40 entries documented |
| Tests | not listed |
| Source | [lib/math/routing/routing\_model\_sig.sml](../../../../../lib/math/routing/routing_model_sig.sml) |

## Synopsis

```sml
signature ROUTING_MODEL
structure RoutingModel :> ROUTING_MODEL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RoutingModel`](../str/RoutingModel.md) | Immutable exact-`IntInf.int` vehicle routing model builder and inspector. | [lib/math/routing/routing\_model.sml](../../../../../lib/math/routing/routing_model.sml) |

Immutable exact-[`IntInf.int`](../../../basis/sig/INTEGER.md#type-int) vehicle routing model builder and inspector.

Supports per-vehicle arc cost evaluators, fixed vehicle costs, cumulative
dimensions (capacity, time windows, slack, soft linear and piecewise-linear
penalties, span and global-span costs, driver breaks), pickup-and-delivery
pairs (no-order, LIFO, FIFO), disjunctions with drop penalties, and
allowed-vehicle masks with zero exposed mutable state.

**Equivalents** Google OR-Tools v10.0 `ortools/routing/routing.h`
([`RoutingModel`](../str/RoutingModel.md), `RoutingDimension`).

## Contents

[Construction and metadata](#construction-and-metadata) &middot;
[Arc costs, coordinates, and vehicle fixed costs](#arc-costs-coordinates-and-vehicle-fixed-costs) &middot;
[Cumulative dimensions](#cumulative-dimensions) &middot;
[Pickup-and-delivery, disjunctions, and vehicle masks](#pickup-and-delivery-disjunctions-and-vehicle-masks) &middot;
[Inspection](#inspection)

## Interface

<pre>
signature ROUTING_MODEL =
sig
  type <a href="#type-t">t</a>
  datatype <a href="#type-pd_policy">pd_policy</a> =
      <a href="#con-pdnoorder">PdNoOrder</a>
    | <a href="#con-pdlifo">PdLifo</a>
    | <a href="#con-pdfifo">PdFifo</a>
  type <a href="#type-break_interval">break_interval</a> = {
    <a href="#fld-break_interval.name">name</a> : string,
    <a href="#fld-break_interval.startmin">startMin</a> : IntInf.int,
    <a href="#fld-break_interval.startmax">startMax</a> : IntInf.int,
    <a href="#fld-break_interval.duration">duration</a> : IntInf.int,
    <a href="#fld-break_interval.isoptional">isOptional</a> : bool
  }
  type <a href="#type-pickup_delivery">pickup_delivery</a> = {
    <a href="#fld-pickup_delivery.pickup">pickup</a> : int,
    <a href="#fld-pickup_delivery.delivery">delivery</a> : int,
    <a href="#fld-pickup_delivery.policy">policy</a> : pd_policy
  }
  type <a href="#type-disjunction">disjunction</a> = {
    <a href="#fld-disjunction.indices">indices</a> : int list,
    <a href="#fld-disjunction.penalty">penalty</a> : IntInf.int option,
    <a href="#fld-disjunction.maxcardinality">maxCardinality</a> : int
  }
  type <a href="#type-dimension_view">dimension_view</a> = {
    <a href="#fld-dimension_view.name">name</a> : string,
    <a href="#fld-dimension_view.transits">transits</a> : (int * int -&gt; IntInf.int) vector,
    <a href="#fld-dimension_view.vehiclecapacities">vehicleCapacities</a> : IntInf.int vector,
    <a href="#fld-dimension_view.slackmax">slackMax</a> : IntInf.int,
    <a href="#fld-dimension_view.fixstartcumultozero">fixStartCumulToZero</a> : bool,
    <a href="#fld-dimension_view.cumulwindows">cumulWindows</a> : (IntInf.int * IntInf.int) vector,
    <a href="#fld-dimension_view.slackwindows">slackWindows</a> : (IntInf.int * IntInf.int) vector,
    <a href="#fld-dimension_view.softlowerbounds">softLowerBounds</a> : (IntInf.int * IntInf.int) option vector,
    <a href="#fld-dimension_view.softupperbounds">softUpperBounds</a> : (IntInf.int * IntInf.int) option vector,
    <a href="#fld-dimension_view.piecewisecosts">piecewiseCosts</a> : PiecewiseLinear.t option vector,
    <a href="#fld-dimension_view.spanupperbounds">spanUpperBounds</a> : IntInf.int option vector,
    <a href="#fld-dimension_view.spancostcoeffs">spanCostCoeffs</a> : IntInf.int vector,
    <a href="#fld-dimension_view.globalspancostcoeff">globalSpanCostCoeff</a> : IntInf.int,
    <a href="#fld-dimension_view.breaks">breaks</a> : break_interval list vector
  }
  type <a href="#type-model_view">model_view</a> = {
    <a href="#fld-model_view.name">name</a> : string,
    <a href="#fld-model_view.index">index</a> : RoutingIndex.t,
    <a href="#fld-model_view.limits">limits</a> : RoutingLimits.t,
    <a href="#fld-model_view.arcevaluators">arcEvaluators</a> : (int * int -&gt; IntInf.int) vector,
    <a href="#fld-model_view.firstsolutionevaluator">firstSolutionEvaluator</a> : (int * int -&gt; IntInf.int) option,
    <a href="#fld-model_view.coordinates">coordinates</a> : (real * real) vector option,
    <a href="#fld-model_view.vehiclefixedcosts">vehicleFixedCosts</a> : IntInf.int vector,
    <a href="#fld-model_view.dimensions">dimensions</a> : dimension_view vector,
    <a href="#fld-model_view.pickupdeliveries">pickupDeliveries</a> : pickup_delivery vector,
    <a href="#fld-model_view.vehiclepdpolicies">vehiclePdPolicies</a> : pd_policy vector,
    <a href="#fld-model_view.disjunctions">disjunctions</a> : disjunction vector,
    <a href="#fld-model_view.allowedvehicles">allowedVehicles</a> : int list option vector
  }
  type <a href="#type-summary">summary</a> = {
    <a href="#fld-summary.name">name</a> : string,
    <a href="#fld-summary.numnodes">numNodes</a> : int,
    <a href="#fld-summary.numvehicles">numVehicles</a> : int,
    <a href="#fld-summary.numindices">numIndices</a> : int,
    <a href="#fld-summary.numvisits">numVisits</a> : int,
    <a href="#fld-summary.numdimensions">numDimensions</a> : int,
    <a href="#fld-summary.numpickupdeliveries">numPickupDeliveries</a> : int,
    <a href="#fld-summary.numdisjunctions">numDisjunctions</a> : int,
    <a href="#fld-summary.hasbreaks">hasBreaks</a> : bool
  }
  val <a href="#val-empty">empty</a> : RoutingIndex.t -&gt; t
  val <a href="#val-emptywithlimits">emptyWithLimits</a> : RoutingLimits.t -&gt; RoutingIndex.t -&gt; t
  val <a href="#val-withname">withName</a> : string * t -&gt; t
  val <a href="#val-withlimits">withLimits</a> : RoutingLimits.t * t -&gt; t
  val <a href="#val-setarccostevaluatorofallvehicles">setArcCostEvaluatorOfAllVehicles</a> : (int * int -&gt; IntInf.int) -&gt; t -&gt; t
  val <a href="#val-setarccostevaluatorofvehicle">setArcCostEvaluatorOfVehicle</a> : int * (int * int -&gt; IntInf.int) -&gt; t -&gt; t
  val <a href="#val-setfirstsolutionevaluator">setFirstSolutionEvaluator</a> : (int * int -&gt; IntInf.int) -&gt; t -&gt; t
  val <a href="#val-setcoordinates">setCoordinates</a> : (real * real) vector -&gt; t -&gt; t
  val <a href="#val-setvehiclefixedcost">setVehicleFixedCost</a> : int * IntInf.int -&gt; t -&gt; t
  val <a href="#val-setfixedcostofallvehicles">setFixedCostOfAllVehicles</a> : IntInf.int -&gt; t -&gt; t
  val <a href="#val-adddimension">addDimension</a> : {
    <a href="#fld-adddimension.name">name</a> : string,
    <a href="#fld-adddimension.transit">transit</a> : int * int -&gt; IntInf.int,
    <a href="#fld-adddimension.slackmax">slackMax</a> : IntInf.int,
    <a href="#fld-adddimension.capacity">capacity</a> : IntInf.int,
    <a href="#fld-adddimension.fixstartcumultozero">fixStartCumulToZero</a> : bool
  } -&gt; t -&gt; t
  val <a href="#val-adddimensionwithvehiclecapacity">addDimensionWithVehicleCapacity</a> : {
    <a href="#fld-adddimensionwithvehiclecapacity.name">name</a> : string,
    <a href="#fld-adddimensionwithvehiclecapacity.transit">transit</a> : int * int -&gt; IntInf.int,
    <a href="#fld-adddimensionwithvehiclecapacity.slackmax">slackMax</a> : IntInf.int,
    <a href="#fld-adddimensionwithvehiclecapacity.capacities">capacities</a> : IntInf.int vector,
    <a href="#fld-adddimensionwithvehiclecapacity.fixstartcumultozero">fixStartCumulToZero</a> : bool
  } -&gt; t -&gt; t
  val <a href="#val-adddimensionwithvehicletransits">addDimensionWithVehicleTransits</a> : {
    <a href="#fld-adddimensionwithvehicletransits.name">name</a> : string,
    <a href="#fld-adddimensionwithvehicletransits.transits">transits</a> : (int * int -&gt; IntInf.int) vector,
    <a href="#fld-adddimensionwithvehicletransits.slackmax">slackMax</a> : IntInf.int,
    <a href="#fld-adddimensionwithvehicletransits.capacities">capacities</a> : IntInf.int vector,
    <a href="#fld-adddimensionwithvehicletransits.fixstartcumultozero">fixStartCumulToZero</a> : bool
  } -&gt; t -&gt; t
  val <a href="#val-setcumulrange">setCumulRange</a> : string * int * IntInf.int * IntInf.int -&gt; t -&gt; t
  val <a href="#val-setslackrange">setSlackRange</a> : string * int * IntInf.int * IntInf.int -&gt; t -&gt; t
  val <a href="#val-setcumulsoftlowerbound">setCumulSoftLowerBound</a> : string * int * IntInf.int * IntInf.int -&gt; t -&gt; t
  val <a href="#val-setcumulsoftupperbound">setCumulSoftUpperBound</a> : string * int * IntInf.int * IntInf.int -&gt; t -&gt; t
  val <a href="#val-setcumulpiecewisecost">setCumulPiecewiseCost</a> : string * int * PiecewiseLinear.t -&gt; t -&gt; t
  val <a href="#val-setspanupperboundforvehicle">setSpanUpperBoundForVehicle</a> : string * int * IntInf.int -&gt; t -&gt; t
  val <a href="#val-setspancostcoefficientforvehicle">setSpanCostCoefficientForVehicle</a> : string * int * IntInf.int -&gt; t -&gt; t
  val <a href="#val-setspancostcoefficientforallvehicles">setSpanCostCoefficientForAllVehicles</a> : string * IntInf.int -&gt; t -&gt; t
  val <a href="#val-setglobalspancostcoefficient">setGlobalSpanCostCoefficient</a> : string * IntInf.int -&gt; t -&gt; t
  val <a href="#val-setbreaksofvehicle">setBreaksOfVehicle</a> : string * int * break_interval list -&gt; t -&gt; t
  val <a href="#val-addpickupanddelivery">addPickupAndDelivery</a> : pickup_delivery -&gt; t -&gt; t
  val <a href="#val-setpickupanddeliverypolicyofallvehicles">setPickupAndDeliveryPolicyOfAllVehicles</a> : pd_policy -&gt; t -&gt; t
  val <a href="#val-setpickupanddeliverypolicyofvehicle">setPickupAndDeliveryPolicyOfVehicle</a> : int * pd_policy -&gt; t -&gt; t
  val <a href="#val-adddisjunction">addDisjunction</a> : disjunction -&gt; t -&gt; t
  val <a href="#val-setallowedvehiclesforindex">setAllowedVehiclesForIndex</a> : int * int list -&gt; t -&gt; t
  val <a href="#val-index">index</a> : t -&gt; RoutingIndex.t
  val <a href="#val-arccost">arcCost</a> : t * int * int * int -&gt; IntInf.int
  val <a href="#val-summary">summary</a> : t -&gt; summary
  val <a href="#val-inspect">inspect</a> : t -&gt; model_view
end
</pre>

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable vehicle routing model handle (zero mutable references).

### <a name="type-pd_policy"></a>`pd_policy`

```sml
datatype pd_policy =
    PdNoOrder
  | PdLifo
  | PdFifo
```

Precedence ordering discipline for active pickup-and-delivery pairs.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-pdnoorder"></a>`PdNoOrder` |  | Any interleaving where each pickup precedes its delivery on the same vehicle. |
| <a name="con-pdlifo"></a>`PdLifo` |  | Deliveries must follow last-in first-out order relative to their pickups. |
| <a name="con-pdfifo"></a>`PdFifo` |  | Deliveries must follow first-in first-out order relative to their pickups. |

### <a name="type-break_interval"></a>`break_interval`

```sml
type break_interval = {
  name : string,
  startMin : IntInf.int,
  startMax : IntInf.int,
  duration : IntInf.int,
  isOptional : bool
}
```

Driver break time window and duration on a cumulative dimension.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-break_interval.name"></a>`name` | `string` | Human-readable break label. |
| <a name="fld-break_interval.startmin"></a>`startMin` | `IntInf.int` | Earliest allowed break start value. |
| <a name="fld-break_interval.startmax"></a>`startMax` | `IntInf.int` | Latest allowed break start value (`>= startMin`). |
| <a name="fld-break_interval.duration"></a>`duration` | `IntInf.int` | Non-negative break duration. |
| <a name="fld-break_interval.isoptional"></a>`isOptional` | `bool` | When `true`, the break may be skipped without penalty. |

### <a name="type-pickup_delivery"></a>`pickup_delivery`

```sml
type pickup_delivery = {
  pickup : int,
  delivery : int,
  policy : pd_policy
}
```

Pickup-and-delivery request linking two distinct visit indices.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pickup_delivery.pickup"></a>`pickup` | `int` | Internal visit index of the pickup stop. |
| <a name="fld-pickup_delivery.delivery"></a>`delivery` | `int` | Internal visit index of the delivery stop. |
| <a name="fld-pickup_delivery.policy"></a>`policy` | `pd_policy` | Precedence ordering policy enforced on this pair. |

### <a name="type-disjunction"></a>`disjunction`

```sml
type disjunction = {
  indices : int list,
  penalty : IntInf.int option,
  maxCardinality : int
}
```

Optional-visit or mutually exclusive visit disjunction constraint.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-disjunction.indices"></a>`indices` | `int list` | Non-empty list of visit indices in the disjunction. |
| <a name="fld-disjunction.penalty"></a>`penalty` | `IntInf.int option` | `SOME p` allows dropping all visits at cost `p >= 0`; `NONE` requires \>= 1 visit. |
| <a name="fld-disjunction.maxcardinality"></a>`maxCardinality` | `int` | Maximum number of visits in `indices` that may be performed (`>= 1`). |

### <a name="type-dimension_view"></a>`dimension_view`

```sml
type dimension_view = {
  name : string,
  transits : (int * int -> IntInf.int) vector,
  vehicleCapacities : IntInf.int vector,
  slackMax : IntInf.int,
  fixStartCumulToZero : bool,
  cumulWindows : (IntInf.int * IntInf.int) vector,
  slackWindows : (IntInf.int * IntInf.int) vector,
  softLowerBounds : (IntInf.int * IntInf.int) option vector,
  softUpperBounds : (IntInf.int * IntInf.int) option vector,
  piecewiseCosts : PiecewiseLinear.t option vector,
  spanUpperBounds : IntInf.int option vector,
  spanCostCoeffs : IntInf.int vector,
  globalSpanCostCoeff : IntInf.int,
  breaks : break_interval list vector
}
```

Read-only snapshot of one cumulative routing dimension.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dimension_view.name"></a>`name` | `string` | Unique dimension name. |
| <a name="fld-dimension_view.transits"></a>`transits` | `(int * int -> IntInf.int) vector` | Per-vehicle transit callbacks `(fromIdx, toIdx) -> delta`. |
| <a name="fld-dimension_view.vehiclecapacities"></a>`vehicleCapacities` | `IntInf.int vector` | Per-vehicle upper capacity limits. |
| <a name="fld-dimension_view.slackmax"></a>`slackMax` | `IntInf.int` | Default maximum waiting slack per node. |
| <a name="fld-dimension_view.fixstartcumultozero"></a>`fixStartCumulToZero` | `bool` | Whether every vehicle start cumul is fixed to zero. |
| <a name="fld-dimension_view.cumulwindows"></a>`cumulWindows` | `(IntInf.int * IntInf.int) vector` | Per-index `(minCumul, maxCumul)` hard windows. |
| <a name="fld-dimension_view.slackwindows"></a>`slackWindows` | `(IntInf.int * IntInf.int) vector` | Per-index `(minSlack, maxSlack)` hard bounds. |
| <a name="fld-dimension_view.softlowerbounds"></a>`softLowerBounds` | `(IntInf.int * IntInf.int) option vector` | Per-index optional `(bound, coeff)` soft lower penalty. |
| <a name="fld-dimension_view.softupperbounds"></a>`softUpperBounds` | `(IntInf.int * IntInf.int) option vector` | Per-index optional `(bound, coeff)` soft upper penalty. |
| <a name="fld-dimension_view.piecewisecosts"></a>`piecewiseCosts` | `PiecewiseLinear.t option vector` | Per-index optional convex piecewise-linear cumul cost. |
| <a name="fld-dimension_view.spanupperbounds"></a>`spanUpperBounds` | `IntInf.int option vector` | Per-vehicle optional upper bound on `cumul(end) - cumul(start)`. |
| <a name="fld-dimension_view.spancostcoeffs"></a>`spanCostCoeffs` | `IntInf.int vector` | Per-vehicle linear cost coefficient on route span. |
| <a name="fld-dimension_view.globalspancostcoeff"></a>`globalSpanCostCoeff` | `IntInf.int` | Linear cost coefficient on fleet-wide `max end - min start`. |
| <a name="fld-dimension_view.breaks"></a>`breaks` | `break_interval list vector` | Per-vehicle driver break intervals. |

### <a name="type-model_view"></a>`model_view`

```sml
type model_view = {
  name : string,
  index : RoutingIndex.t,
  limits : RoutingLimits.t,
  arcEvaluators : (int * int -> IntInf.int) vector,
  firstSolutionEvaluator : (int * int -> IntInf.int) option,
  coordinates : (real * real) vector option,
  vehicleFixedCosts : IntInf.int vector,
  dimensions : dimension_view vector,
  pickupDeliveries : pickup_delivery vector,
  vehiclePdPolicies : pd_policy vector,
  disjunctions : disjunction vector,
  allowedVehicles : int list option vector
}
```

Read-only structural snapshot of an entire [`RoutingModel.t`](#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-model_view.name"></a>`name` | `string` | Model name. |
| <a name="fld-model_view.index"></a>`index` | `RoutingIndex.t` | Underlying multi-depot index manager. |
| <a name="fld-model_view.limits"></a>`limits` | `RoutingLimits.t` | Active resource limits. |
| <a name="fld-model_view.arcevaluators"></a>`arcEvaluators` | `(int * int -> IntInf.int) vector` | Per-vehicle arc cost evaluators. |
| <a name="fld-model_view.firstsolutionevaluator"></a>`firstSolutionEvaluator` | `(int * int -> IntInf.int) option` | Optional evaluator for `EvaluatorStrategy`. |
| <a name="fld-model_view.coordinates"></a>`coordinates` | `(real * real) vector option` | Optional 2D node coordinates indexed by user node. |
| <a name="fld-model_view.vehiclefixedcosts"></a>`vehicleFixedCosts` | `IntInf.int vector` | Per-vehicle fixed activation costs. |
| <a name="fld-model_view.dimensions"></a>`dimensions` | `dimension_view vector` | Cumulative dimensions in insertion order. |
| <a name="fld-model_view.pickupdeliveries"></a>`pickupDeliveries` | `pickup_delivery vector` | Pickup-and-delivery pairs in insertion order. |
| <a name="fld-model_view.vehiclepdpolicies"></a>`vehiclePdPolicies` | `pd_policy vector` | Per-vehicle default pickup-and-delivery policy. |
| <a name="fld-model_view.disjunctions"></a>`disjunctions` | `disjunction vector` | Disjunction constraints in insertion order. |
| <a name="fld-model_view.allowedvehicles"></a>`allowedVehicles` | `int list option vector` | Per-index optional sorted list of permitted vehicle IDs. |

### <a name="type-summary"></a>`summary`

```sml
type summary = {
  name : string,
  numNodes : int,
  numVehicles : int,
  numIndices : int,
  numVisits : int,
  numDimensions : int,
  numPickupDeliveries : int,
  numDisjunctions : int,
  hasBreaks : bool
}
```

Compact structural counts summarizing a [`RoutingModel.t`](#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-summary.name"></a>`name` | `string` | Model name. |
| <a name="fld-summary.numnodes"></a>`numNodes` | `int` | Number of user nodes. |
| <a name="fld-summary.numvehicles"></a>`numVehicles` | `int` | Number of fleet vehicles. |
| <a name="fld-summary.numindices"></a>`numIndices` | `int` | Number of internal variable indices. |
| <a name="fld-summary.numvisits"></a>`numVisits` | `int` | Number of non-start, non-end visit indices. |
| <a name="fld-summary.numdimensions"></a>`numDimensions` | `int` | Number of cumulative dimensions. |
| <a name="fld-summary.numpickupdeliveries"></a>`numPickupDeliveries` | `int` | Number of pickup-and-delivery pairs. |
| <a name="fld-summary.numdisjunctions"></a>`numDisjunctions` | `int` | Number of disjunction constraints. |
| <a name="fld-summary.hasbreaks"></a>`hasBreaks` | `bool` | `true` iff at least one vehicle has a driver break interval. |

## Construction and metadata

### <a name="val-empty"></a>`empty`

```sml
val empty : RoutingIndex.t -> t
```

`empty idx` constructs an empty routing model over `idx` with [`RoutingLimits.default`](../sig/ROUTING_LIMITS.md#val-default).

### <a name="val-emptywithlimits"></a>`emptyWithLimits`

```sml
val emptyWithLimits : RoutingLimits.t -> RoutingIndex.t -> t
```

`emptyWithLimits lim idx` constructs an empty routing model over `idx` enforcing `lim`.

**Raises** [`RoutingError.Error`](../sig/ROUTING_ERROR.md#exn-error) with `LimitExceeded` if `lim` is invalid or `idx` exceeds `lim`.

### <a name="val-withname"></a>`withName`

```sml
val withName : string * t -> t
```

`withName (name, m)` returns a copy of `m` with model name set to `name`.

### <a name="val-withlimits"></a>`withLimits`

```sml
val withLimits : RoutingLimits.t * t -> t
```

`withLimits (lim, m)` validates `lim` and returns a copy of `m` enforcing `lim`.

**Raises** [`RoutingError.Error`](../sig/ROUTING_ERROR.md#exn-error) with `LimitExceeded` if `lim` is invalid or `m` exceeds `lim`.

## Arc costs, coordinates, and vehicle fixed costs

### <a name="val-setarccostevaluatorofallvehicles"></a>`setArcCostEvaluatorOfAllVehicles`

```sml
val setArcCostEvaluatorOfAllVehicles : (int * int -> IntInf.int) -> t -> t
```

`setArcCostEvaluatorOfAllVehicles f m` sets arc cost callback `f` for every vehicle in `m`.

### <a name="val-setarccostevaluatorofvehicle"></a>`setArcCostEvaluatorOfVehicle`

```sml
val setArcCostEvaluatorOfVehicle : int * (int * int -> IntInf.int) -> t -> t
```

`setArcCostEvaluatorOfVehicle (v, f) m` sets arc cost callback `f` for vehicle `v` in `m`.

**Raises** [`RoutingError.Error`](../sig/ROUTING_ERROR.md#exn-error) with `InvalidVehicle` if `v` is out of range.

### <a name="val-setfirstsolutionevaluator"></a>`setFirstSolutionEvaluator`

```sml
val setFirstSolutionEvaluator : (int * int -> IntInf.int) -> t -> t
```

`setFirstSolutionEvaluator f m` registers `f` for the `EvaluatorStrategy` first-solution heuristic.

### <a name="val-setcoordinates"></a>`setCoordinates`

```sml
val setCoordinates : (real * real) vector -> t -> t
```

`setCoordinates coords m` attaches 2D coordinates indexed by user node (`0 .. numNodes - 1`).

**Raises** [`RoutingError.Error`](../sig/ROUTING_ERROR.md#exn-error) with `InvalidModel` if length differs from `numNodes` or any coordinate is non-finite.

### <a name="val-setvehiclefixedcost"></a>`setVehicleFixedCost`

```sml
val setVehicleFixedCost : int * IntInf.int -> t -> t
```

`setVehicleFixedCost (v, cost) m` sets the fixed activation cost of vehicle `v` in `m`.

**Raises** [`RoutingError.Error`](../sig/ROUTING_ERROR.md#exn-error) with `InvalidVehicle` if `v` is out of range.

### <a name="val-setfixedcostofallvehicles"></a>`setFixedCostOfAllVehicles`

```sml
val setFixedCostOfAllVehicles : IntInf.int -> t -> t
```

`setFixedCostOfAllVehicles cost m` sets the fixed activation cost of every vehicle in `m`.

## Cumulative dimensions

### <a name="val-adddimension"></a>`addDimension`

```sml
val addDimension : {
  name : string,
  transit : int * int -> IntInf.int,
  slackMax : IntInf.int,
  capacity : IntInf.int,
  fixStartCumulToZero : bool
} -> t -> t
```

`addDimension spec m` adds a homogeneous-fleet cumulative dimension to `m`.

**Raises** [`RoutingError.Error`](../sig/ROUTING_ERROR.md#exn-error) on duplicate name, negative slack/capacity, or exceeded `maxDimensions`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-adddimension.name"></a>`name` | `string` |  |
| <a name="fld-adddimension.transit"></a>`transit` | `int * int -> IntInf.int` |  |
| <a name="fld-adddimension.slackmax"></a>`slackMax` | `IntInf.int` |  |
| <a name="fld-adddimension.capacity"></a>`capacity` | `IntInf.int` |  |
| <a name="fld-adddimension.fixstartcumultozero"></a>`fixStartCumulToZero` | `bool` |  |

### <a name="val-adddimensionwithvehiclecapacity"></a>`addDimensionWithVehicleCapacity`

```sml
val addDimensionWithVehicleCapacity : {
  name : string,
  transit : int * int -> IntInf.int,
  slackMax : IntInf.int,
  capacities : IntInf.int vector,
  fixStartCumulToZero : bool
} -> t -> t
```

`addDimensionWithVehicleCapacity spec m` adds a dimension with per-vehicle capacities to `m`.

**Raises** [`RoutingError.Error`](../sig/ROUTING_ERROR.md#exn-error) on duplicate name, mismatched vector length, negative bounds, or exceeded limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-adddimensionwithvehiclecapacity.name"></a>`name` | `string` |  |
| <a name="fld-adddimensionwithvehiclecapacity.transit"></a>`transit` | `int * int -> IntInf.int` |  |
| <a name="fld-adddimensionwithvehiclecapacity.slackmax"></a>`slackMax` | `IntInf.int` |  |
| <a name="fld-adddimensionwithvehiclecapacity.capacities"></a>`capacities` | `IntInf.int vector` |  |
| <a name="fld-adddimensionwithvehiclecapacity.fixstartcumultozero"></a>`fixStartCumulToZero` | `bool` |  |

### <a name="val-adddimensionwithvehicletransits"></a>`addDimensionWithVehicleTransits`

```sml
val addDimensionWithVehicleTransits : {
  name : string,
  transits : (int * int -> IntInf.int) vector,
  slackMax : IntInf.int,
  capacities : IntInf.int vector,
  fixStartCumulToZero : bool
} -> t -> t
```

`addDimensionWithVehicleTransits spec m` adds a dimension with per-vehicle transits and capacities.

**Raises** [`RoutingError.Error`](../sig/ROUTING_ERROR.md#exn-error) on duplicate name, mismatched lengths, negative bounds, or exceeded limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-adddimensionwithvehicletransits.name"></a>`name` | `string` |  |
| <a name="fld-adddimensionwithvehicletransits.transits"></a>`transits` | `(int * int -> IntInf.int) vector` |  |
| <a name="fld-adddimensionwithvehicletransits.slackmax"></a>`slackMax` | `IntInf.int` |  |
| <a name="fld-adddimensionwithvehicletransits.capacities"></a>`capacities` | `IntInf.int vector` |  |
| <a name="fld-adddimensionwithvehicletransits.fixstartcumultozero"></a>`fixStartCumulToZero` | `bool` |  |

### <a name="val-setcumulrange"></a>`setCumulRange`

```sml
val setCumulRange : string * int * IntInf.int * IntInf.int -> t -> t
```

`setCumulRange (dimName, idx, lo, hi) m` sets the hard cumulative window `[lo, hi]` for `idx`.

**Raises** [`RoutingError.Error`](../sig/ROUTING_ERROR.md#exn-error) on unknown dimension, invalid index, or `lo > hi`.

### <a name="val-setslackrange"></a>`setSlackRange`

```sml
val setSlackRange : string * int * IntInf.int * IntInf.int -> t -> t
```

`setSlackRange (dimName, idx, lo, hi) m` sets the hard slack bounds `[lo, hi]` for `idx`.

**Raises** [`RoutingError.Error`](../sig/ROUTING_ERROR.md#exn-error) on unknown dimension, invalid index, `lo < 0`, or `lo > hi`.

### <a name="val-setcumulsoftlowerbound"></a>`setCumulSoftLowerBound`

```sml
val setCumulSoftLowerBound : string * int * IntInf.int * IntInf.int -> t -> t
```

`setCumulSoftLowerBound (dimName, idx, bound, coeff) m` sets a linear soft lower-bound penalty.

Adds `coeff * max(0, bound - cumul(idx))` to the objective.

**Raises** [`RoutingError.Error`](../sig/ROUTING_ERROR.md#exn-error) on unknown dimension, invalid index, or `coeff < 0`.

### <a name="val-setcumulsoftupperbound"></a>`setCumulSoftUpperBound`

```sml
val setCumulSoftUpperBound : string * int * IntInf.int * IntInf.int -> t -> t
```

`setCumulSoftUpperBound (dimName, idx, bound, coeff) m` sets a linear soft upper-bound penalty.

Adds `coeff * max(0, cumul(idx) - bound)` to the objective.

**Raises** [`RoutingError.Error`](../sig/ROUTING_ERROR.md#exn-error) on unknown dimension, invalid index, or `coeff < 0`.

### <a name="val-setcumulpiecewisecost"></a>`setCumulPiecewiseCost`

```sml
val setCumulPiecewiseCost : string * int * PiecewiseLinear.t -> t -> t
```

`setCumulPiecewiseCost (dimName, idx, pwl) m` attaches a convex piecewise-linear cumul cost at `idx`.

**Raises** [`RoutingError.Error`](../sig/ROUTING_ERROR.md#exn-error) on unknown dimension, invalid index, or non-convex `pwl`.

### <a name="val-setspanupperboundforvehicle"></a>`setSpanUpperBoundForVehicle`

```sml
val setSpanUpperBoundForVehicle : string * int * IntInf.int -> t -> t
```

`setSpanUpperBoundForVehicle (dimName, v, ub) m` caps `cumul(end(v)) - cumul(start(v)) <= ub`.

**Raises** [`RoutingError.Error`](../sig/ROUTING_ERROR.md#exn-error) on unknown dimension, invalid vehicle, or `ub < 0`.

### <a name="val-setspancostcoefficientforvehicle"></a>`setSpanCostCoefficientForVehicle`

```sml
val setSpanCostCoefficientForVehicle : string * int * IntInf.int -> t -> t
```

`setSpanCostCoefficientForVehicle (dimName, v, coeff) m` sets the linear span cost coefficient for `v`.

**Raises** [`RoutingError.Error`](../sig/ROUTING_ERROR.md#exn-error) on unknown dimension, invalid vehicle, or `coeff < 0`.

### <a name="val-setspancostcoefficientforallvehicles"></a>`setSpanCostCoefficientForAllVehicles`

```sml
val setSpanCostCoefficientForAllVehicles : string * IntInf.int -> t -> t
```

`setSpanCostCoefficientForAllVehicles (dimName, coeff) m` sets the linear span cost coefficient for all vehicles.

**Raises** [`RoutingError.Error`](../sig/ROUTING_ERROR.md#exn-error) on unknown dimension or `coeff < 0`.

### <a name="val-setglobalspancostcoefficient"></a>`setGlobalSpanCostCoefficient`

```sml
val setGlobalSpanCostCoefficient : string * IntInf.int -> t -> t
```

`setGlobalSpanCostCoefficient (dimName, coeff) m` sets the fleet global-span cost coefficient.

Adds `coeff * (max_v cumul(end(v)) - min_v cumul(start(v)))` over active vehicles.

**Raises** [`RoutingError.Error`](../sig/ROUTING_ERROR.md#exn-error) on unknown dimension or `coeff < 0`.

### <a name="val-setbreaksofvehicle"></a>`setBreaksOfVehicle`

```sml
val setBreaksOfVehicle : string * int * break_interval list -> t -> t
```

`setBreaksOfVehicle (dimName, v, breaks) m` sets driver break intervals for vehicle `v` on `dimName`.

**Raises** [`RoutingError.Error`](../sig/ROUTING_ERROR.md#exn-error) on unknown dimension, invalid vehicle, or malformed break window/duration.

## Pickup-and-delivery, disjunctions, and vehicle masks

### <a name="val-addpickupanddelivery"></a>`addPickupAndDelivery`

```sml
val addPickupAndDelivery : pickup_delivery -> t -> t
```

`addPickupAndDelivery req m` adds a same-vehicle pickup-before-delivery pair to `m`.

**Raises** [`RoutingError.Error`](../sig/ROUTING_ERROR.md#exn-error) if `pickup` or `delivery` is not a distinct visit index.

### <a name="val-setpickupanddeliverypolicyofallvehicles"></a>`setPickupAndDeliveryPolicyOfAllVehicles`

```sml
val setPickupAndDeliveryPolicyOfAllVehicles : pd_policy -> t -> t
```

`setPickupAndDeliveryPolicyOfAllVehicles policy m` sets the default P&amp;D policy of every vehicle.

### <a name="val-setpickupanddeliverypolicyofvehicle"></a>`setPickupAndDeliveryPolicyOfVehicle`

```sml
val setPickupAndDeliveryPolicyOfVehicle : int * pd_policy -> t -> t
```

`setPickupAndDeliveryPolicyOfVehicle (v, policy) m` sets the default P&amp;D policy of vehicle `v`.

**Raises** [`RoutingError.Error`](../sig/ROUTING_ERROR.md#exn-error) with `InvalidVehicle` if `v` is out of range.

### <a name="val-adddisjunction"></a>`addDisjunction`

```sml
val addDisjunction : disjunction -> t -> t
```

`addDisjunction disj m` adds an optional or bounded-cardinality disjunction constraint to `m`.

**Raises** [`RoutingError.Error`](../sig/ROUTING_ERROR.md#exn-error) on empty/non-visit indices, negative penalty, invalid cardinality, or exceeded limits.

### <a name="val-setallowedvehiclesforindex"></a>`setAllowedVehiclesForIndex`

```sml
val setAllowedVehiclesForIndex : int * int list -> t -> t
```

`setAllowedVehiclesForIndex (idx, vehicles) m` restricts visit `idx` to the vehicle IDs in `vehicles`.

**Raises** [`RoutingError.Error`](../sig/ROUTING_ERROR.md#exn-error) on invalid index, empty vehicle list, or out-of-range vehicle ID.

## Inspection

### <a name="val-index"></a>`index`

```sml
val index : t -> RoutingIndex.t
```

`index m` returns the underlying [`RoutingIndex.t`](../sig/ROUTING_INDEX.md#type-t) of `m`.

### <a name="val-arccost"></a>`arcCost`

```sml
val arcCost : t * int * int * int -> IntInf.int
```

`arcCost (m, v, fromIdx, toIdx)` evaluates the arc cost for vehicle `v` from `fromIdx` to `toIdx`.

**Raises** [`RoutingError.Error`](../sig/ROUTING_ERROR.md#exn-error) on out-of-range vehicle or index.

### <a name="val-summary"></a>`summary`

```sml
val summary : t -> summary
```

`summary m` returns compact structural counts summarizing `m`.

### <a name="val-inspect"></a>`inspect`

```sml
val inspect : t -> model_view
```

`inspect m` returns a complete read-only [`model_view`](#type-model_view) snapshot of `m`.

## See also

[`ROUTING_INDEX`](../sig/ROUTING_INDEX.md), [`ROUTING_CHECKER`](../sig/ROUTING_CHECKER.md), [`ROUTING_SOLVER`](../sig/ROUTING_SOLVER.md)

---

<sub>Generated by runedoc from lib/math/routing/routing\_model\_sig.sml; do not edit.</sub>
