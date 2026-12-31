# structure RoutingModel

[Vehicle Routing and Local Search](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **RoutingModel**

|  |  |
| --- | --- |
| Signature | [`ROUTING_MODEL`](../sig/ROUTING_MODEL.md) |
| Status | required |
| Members | 40 |
| Tests | not listed |
| Source | [lib/math/routing/routing\_model.sml](../../../../../lib/math/routing/routing_model.sml) |

## Synopsis

```sml
structure RoutingModel :> ROUTING_MODEL
```

Immutable exact-[`IntInf.int`](../../../basis/sig/INTEGER.md#type-int) vehicle routing model builder and inspector.

## Members

What each means is on [`ROUTING_MODEL`](../sig/ROUTING_MODEL.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`break_interval`](../sig/ROUTING_MODEL.md#type-break_interval) | `{duration : IntInf.int, isOptional : bool, name : string, startMax : IntInf.int, startMin : IntInf.int}` |
| type | [`dimension_view`](../sig/ROUTING_MODEL.md#type-dimension_view) | `{breaks : break_interval list vector, cumulWindows : (IntInf.int * IntInf.int) vector, fixStartCumulToZero : bool, globalSpanCostCoeff : IntInf.int, name : string, piecewiseCosts : PiecewiseLinear.t option vector, slackMax : IntInf.int, slackWindows : (IntInf.int * IntInf.int) vector, softLowerBounds : (IntInf.int * IntInf.int) option vector, softUpperBounds : (IntInf.int * IntInf.int) option vector, spanCostCoeffs : IntInf.int vector, spanUpperBounds : IntInf.int option vector, transits : (int * int -> IntInf.int) vector, vehicleCapacities : IntInf.int vector}` |
| type | [`disjunction`](../sig/ROUTING_MODEL.md#type-disjunction) | `{indices : int list, maxCardinality : int, penalty : IntInf.int option}` |
| type | [`model_view`](../sig/ROUTING_MODEL.md#type-model_view) | `{allowedVehicles : int list option vector, arcEvaluators : (int * int -> IntInf.int) vector, coordinates : (real * real) vector option, dimensions : dimension_view vector, disjunctions : disjunction vector, firstSolutionEvaluator : (int * int -> IntInf.int) option, index : RoutingIndex.t, limits : {maxBytes : IntInf.int, maxDimensions : int, maxDisjunctions : int, maxIlsIters : int, maxLsSteps : int, maxNodes : int, maxSolutions : int, maxVehicles : int}, name : string, pickupDeliveries : pickup_delivery vector, vehicleFixedCosts : IntInf.int vector, vehiclePdPolicies : pd_policy vector}` |
| datatype | [`pd_policy`](../sig/ROUTING_MODEL.md#type-pd_policy) | `PdNoOrder` &#124; `PdLifo` &#124; `PdFifo` |
| type | [`pickup_delivery`](../sig/ROUTING_MODEL.md#type-pickup_delivery) | `{delivery : int, pickup : int, policy : pd_policy}` |
| type | [`summary`](../sig/ROUTING_MODEL.md#type-summary) | `{hasBreaks : bool, name : string, numDimensions : int, numDisjunctions : int, numIndices : int, numNodes : int, numPickupDeliveries : int, numVehicles : int, numVisits : int}` |
| type | [`t`](../sig/ROUTING_MODEL.md#type-t) | *a type of its own* |
| val | [`addDimension`](../sig/ROUTING_MODEL.md#val-adddimension) | `{capacity : IntInf.int, fixStartCumulToZero : bool, name : string, slackMax : IntInf.int, transit : int * int -> IntInf.int} -> t -> t` |
| val | [`addDimensionWithVehicleCapacity`](../sig/ROUTING_MODEL.md#val-adddimensionwithvehiclecapacity) | `{capacities : IntInf.int vector, fixStartCumulToZero : bool, name : string, slackMax : IntInf.int, transit : int * int -> IntInf.int} -> t -> t` |
| val | [`addDimensionWithVehicleTransits`](../sig/ROUTING_MODEL.md#val-adddimensionwithvehicletransits) | `{capacities : IntInf.int vector, fixStartCumulToZero : bool, name : string, slackMax : IntInf.int, transits : (int * int -> IntInf.int) vector} -> t -> t` |
| val | [`addDisjunction`](../sig/ROUTING_MODEL.md#val-adddisjunction) | `disjunction -> t -> t` |
| val | [`addPickupAndDelivery`](../sig/ROUTING_MODEL.md#val-addpickupanddelivery) | `pickup_delivery -> t -> t` |
| val | [`arcCost`](../sig/ROUTING_MODEL.md#val-arccost) | `t * int * int * int -> IntInf.int` |
| val | [`empty`](../sig/ROUTING_MODEL.md#val-empty) | `RoutingIndex.t -> t` |
| val | [`emptyWithLimits`](../sig/ROUTING_MODEL.md#val-emptywithlimits) | `{maxBytes : IntInf.int, maxDimensions : int, maxDisjunctions : int, maxIlsIters : int, maxLsSteps : int, maxNodes : int, maxSolutions : int, maxVehicles : int} -> RoutingIndex.t -> t` |
| val | [`index`](../sig/ROUTING_MODEL.md#val-index) | `t -> RoutingIndex.t` |
| val | [`inspect`](../sig/ROUTING_MODEL.md#val-inspect) | `t -> model_view` |
| val | [`setAllowedVehiclesForIndex`](../sig/ROUTING_MODEL.md#val-setallowedvehiclesforindex) | `int * int list -> t -> t` |
| val | [`setArcCostEvaluatorOfAllVehicles`](../sig/ROUTING_MODEL.md#val-setarccostevaluatorofallvehicles) | `(int * int -> IntInf.int) -> t -> t` |
| val | [`setArcCostEvaluatorOfVehicle`](../sig/ROUTING_MODEL.md#val-setarccostevaluatorofvehicle) | `int * (int * int -> IntInf.int) -> t -> t` |
| val | [`setBreaksOfVehicle`](../sig/ROUTING_MODEL.md#val-setbreaksofvehicle) | `string * int * break_interval list -> t -> t` |
| val | [`setCoordinates`](../sig/ROUTING_MODEL.md#val-setcoordinates) | `(real * real) vector -> t -> t` |
| val | [`setCumulPiecewiseCost`](../sig/ROUTING_MODEL.md#val-setcumulpiecewisecost) | `string * int * PiecewiseLinear.t -> t -> t` |
| val | [`setCumulRange`](../sig/ROUTING_MODEL.md#val-setcumulrange) | `string * int * IntInf.int * IntInf.int -> t -> t` |
| val | [`setCumulSoftLowerBound`](../sig/ROUTING_MODEL.md#val-setcumulsoftlowerbound) | `string * int * IntInf.int * IntInf.int -> t -> t` |
| val | [`setCumulSoftUpperBound`](../sig/ROUTING_MODEL.md#val-setcumulsoftupperbound) | `string * int * IntInf.int * IntInf.int -> t -> t` |
| val | [`setFirstSolutionEvaluator`](../sig/ROUTING_MODEL.md#val-setfirstsolutionevaluator) | `(int * int -> IntInf.int) -> t -> t` |
| val | [`setFixedCostOfAllVehicles`](../sig/ROUTING_MODEL.md#val-setfixedcostofallvehicles) | `IntInf.int -> t -> t` |
| val | [`setGlobalSpanCostCoefficient`](../sig/ROUTING_MODEL.md#val-setglobalspancostcoefficient) | `string * IntInf.int -> t -> t` |
| val | [`setPickupAndDeliveryPolicyOfAllVehicles`](../sig/ROUTING_MODEL.md#val-setpickupanddeliverypolicyofallvehicles) | `pd_policy -> t -> t` |
| val | [`setPickupAndDeliveryPolicyOfVehicle`](../sig/ROUTING_MODEL.md#val-setpickupanddeliverypolicyofvehicle) | `int * pd_policy -> t -> t` |
| val | [`setSlackRange`](../sig/ROUTING_MODEL.md#val-setslackrange) | `string * int * IntInf.int * IntInf.int -> t -> t` |
| val | [`setSpanCostCoefficientForAllVehicles`](../sig/ROUTING_MODEL.md#val-setspancostcoefficientforallvehicles) | `string * IntInf.int -> t -> t` |
| val | [`setSpanCostCoefficientForVehicle`](../sig/ROUTING_MODEL.md#val-setspancostcoefficientforvehicle) | `string * int * IntInf.int -> t -> t` |
| val | [`setSpanUpperBoundForVehicle`](../sig/ROUTING_MODEL.md#val-setspanupperboundforvehicle) | `string * int * IntInf.int -> t -> t` |
| val | [`setVehicleFixedCost`](../sig/ROUTING_MODEL.md#val-setvehiclefixedcost) | `int * IntInf.int -> t -> t` |
| val | [`summary`](../sig/ROUTING_MODEL.md#val-summary) | `t -> summary` |
| val | [`withLimits`](../sig/ROUTING_MODEL.md#val-withlimits) | `{maxBytes : IntInf.int, maxDimensions : int, maxDisjunctions : int, maxIlsIters : int, maxLsSteps : int, maxNodes : int, maxSolutions : int, maxVehicles : int} * t -> t` |
| val | [`withName`](../sig/ROUTING_MODEL.md#val-withname) | `string * t -> t` |

---

<sub>Generated by runedoc from lib/math/routing/routing\_model.sml; do not edit.</sub>
