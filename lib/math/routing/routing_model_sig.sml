(* Immutable exact-`IntInf.int` vehicle routing model builder and inspector.

   Supports per-vehicle arc cost evaluators, fixed vehicle costs, cumulative
   dimensions (capacity, time windows, slack, soft linear and piecewise-linear
   penalties, span and global-span costs, driver breaks), pickup-and-delivery
   pairs (no-order, LIFO, FIFO), disjunctions with drop penalties, and
   allowed-vehicle masks with zero exposed mutable state.

   Area: Numerical computing and statistics

   Equivalents: Google OR-Tools v10.0 `ortools/routing/routing.h`
   (`RoutingModel`, `RoutingDimension`).

   See also: `ROUTING_INDEX`, `ROUTING_CHECKER`, `ROUTING_SOLVER` *)
signature ROUTING_MODEL =
sig
  (* Immutable vehicle routing model handle (zero mutable references). *)
  type t

  (* Precedence ordering discipline for active pickup-and-delivery pairs. *)
  datatype pd_policy =
      PdNoOrder (* Any interleaving where each pickup precedes its delivery on the same vehicle. *)
    | PdLifo    (* Deliveries must follow last-in first-out order relative to their pickups. *)
    | PdFifo    (* Deliveries must follow first-in first-out order relative to their pickups. *)

  (* Driver break time window and duration on a cumulative dimension. *)
  type break_interval = {
    name : string,          (* Human-readable break label. *)
    startMin : IntInf.int,  (* Earliest allowed break start value. *)
    startMax : IntInf.int,  (* Latest allowed break start value (`>= startMin`). *)
    duration : IntInf.int,  (* Non-negative break duration. *)
    isOptional : bool       (* When `true`, the break may be skipped without penalty. *)
  }

  (* Pickup-and-delivery request linking two distinct visit indices. *)
  type pickup_delivery = {
    pickup : int,      (* Internal visit index of the pickup stop. *)
    delivery : int,    (* Internal visit index of the delivery stop. *)
    policy : pd_policy (* Precedence ordering policy enforced on this pair. *)
  }

  (* Optional-visit or mutually exclusive visit disjunction constraint. *)
  type disjunction = {
    indices : int list,          (* Non-empty list of visit indices in the disjunction. *)
    penalty : IntInf.int option, (* `SOME p` allows dropping all visits at cost `p >= 0`; `NONE` requires >= 1 visit. *)
    maxCardinality : int         (* Maximum number of visits in `indices` that may be performed (`>= 1`). *)
  }

  (* Read-only snapshot of one cumulative routing dimension. *)
  type dimension_view = {
    name : string,                                     (* Unique dimension name. *)
    transits : (int * int -> IntInf.int) vector,       (* Per-vehicle transit callbacks `(fromIdx, toIdx) -> delta`. *)
    vehicleCapacities : IntInf.int vector,             (* Per-vehicle upper capacity limits. *)
    slackMax : IntInf.int,                             (* Default maximum waiting slack per node. *)
    fixStartCumulToZero : bool,                        (* Whether every vehicle start cumul is fixed to zero. *)
    cumulWindows : (IntInf.int * IntInf.int) vector,   (* Per-index `(minCumul, maxCumul)` hard windows. *)
    slackWindows : (IntInf.int * IntInf.int) vector,   (* Per-index `(minSlack, maxSlack)` hard bounds. *)
    softLowerBounds : (IntInf.int * IntInf.int) option vector, (* Per-index optional `(bound, coeff)` soft lower penalty. *)
    softUpperBounds : (IntInf.int * IntInf.int) option vector, (* Per-index optional `(bound, coeff)` soft upper penalty. *)
    piecewiseCosts : PiecewiseLinear.t option vector,  (* Per-index optional convex piecewise-linear cumul cost. *)
    spanUpperBounds : IntInf.int option vector,        (* Per-vehicle optional upper bound on `cumul(end) - cumul(start)`. *)
    spanCostCoeffs : IntInf.int vector,                (* Per-vehicle linear cost coefficient on route span. *)
    globalSpanCostCoeff : IntInf.int,                  (* Linear cost coefficient on fleet-wide `max end - min start`. *)
    breaks : break_interval list vector                (* Per-vehicle driver break intervals. *)
  }

  (* Read-only structural snapshot of an entire `RoutingModel.t`. *)
  type model_view = {
    name : string,                                     (* Model name. *)
    index : RoutingIndex.t,                            (* Underlying multi-depot index manager. *)
    limits : RoutingLimits.t,                          (* Active resource limits. *)
    arcEvaluators : (int * int -> IntInf.int) vector,  (* Per-vehicle arc cost evaluators. *)
    firstSolutionEvaluator : (int * int -> IntInf.int) option, (* Optional evaluator for `EvaluatorStrategy`. *)
    coordinates : (real * real) vector option,         (* Optional 2D node coordinates indexed by user node. *)
    vehicleFixedCosts : IntInf.int vector,             (* Per-vehicle fixed activation costs. *)
    dimensions : dimension_view vector,                (* Cumulative dimensions in insertion order. *)
    pickupDeliveries : pickup_delivery vector,         (* Pickup-and-delivery pairs in insertion order. *)
    vehiclePdPolicies : pd_policy vector,              (* Per-vehicle default pickup-and-delivery policy. *)
    disjunctions : disjunction vector,                 (* Disjunction constraints in insertion order. *)
    allowedVehicles : int list option vector           (* Per-index optional sorted list of permitted vehicle IDs. *)
  }

  (* Compact structural counts summarizing a `RoutingModel.t`. *)
  type summary = {
    name : string,             (* Model name. *)
    numNodes : int,            (* Number of user nodes. *)
    numVehicles : int,         (* Number of fleet vehicles. *)
    numIndices : int,          (* Number of internal variable indices. *)
    numVisits : int,           (* Number of non-start, non-end visit indices. *)
    numDimensions : int,       (* Number of cumulative dimensions. *)
    numPickupDeliveries : int, (* Number of pickup-and-delivery pairs. *)
    numDisjunctions : int,     (* Number of disjunction constraints. *)
    hasBreaks : bool           (* `true` iff at least one vehicle has a driver break interval. *)
  }

  (* ---- Construction and metadata ---- *)

  (* `empty idx` constructs an empty routing model over `idx` with `RoutingLimits.default`. *)
  val empty : RoutingIndex.t -> t

  (* `emptyWithLimits lim idx` constructs an empty routing model over `idx` enforcing `lim`.

     Raises: `RoutingError.Error` with `LimitExceeded` if `lim` is invalid or `idx` exceeds `lim`. *)
  val emptyWithLimits : RoutingLimits.t -> RoutingIndex.t -> t

  (* `withName (name, m)` returns a copy of `m` with model name set to `name`. *)
  val withName : string * t -> t

  (* `withLimits (lim, m)` validates `lim` and returns a copy of `m` enforcing `lim`.

     Raises: `RoutingError.Error` with `LimitExceeded` if `lim` is invalid or `m` exceeds `lim`. *)
  val withLimits : RoutingLimits.t * t -> t

  (* ---- Arc costs, coordinates, and vehicle fixed costs ---- *)

  (* `setArcCostEvaluatorOfAllVehicles f m` sets arc cost callback `f` for every vehicle in `m`. *)
  val setArcCostEvaluatorOfAllVehicles : (int * int -> IntInf.int) -> t -> t

  (* `setArcCostEvaluatorOfVehicle (v, f) m` sets arc cost callback `f` for vehicle `v` in `m`.

     Raises: `RoutingError.Error` with `InvalidVehicle` if `v` is out of range. *)
  val setArcCostEvaluatorOfVehicle : int * (int * int -> IntInf.int) -> t -> t

  (* `setFirstSolutionEvaluator f m` registers `f` for the `EvaluatorStrategy` first-solution heuristic. *)
  val setFirstSolutionEvaluator : (int * int -> IntInf.int) -> t -> t

  (* `setCoordinates coords m` attaches 2D coordinates indexed by user node (`0 .. numNodes - 1`).

     Raises: `RoutingError.Error` with `InvalidModel` if length differs from `numNodes` or any coordinate is non-finite. *)
  val setCoordinates : (real * real) vector -> t -> t

  (* `setVehicleFixedCost (v, cost) m` sets the fixed activation cost of vehicle `v` in `m`.

     Raises: `RoutingError.Error` with `InvalidVehicle` if `v` is out of range. *)
  val setVehicleFixedCost : int * IntInf.int -> t -> t

  (* `setFixedCostOfAllVehicles cost m` sets the fixed activation cost of every vehicle in `m`. *)
  val setFixedCostOfAllVehicles : IntInf.int -> t -> t

  (* ---- Cumulative dimensions ---- *)

  (* `addDimension spec m` adds a homogeneous-fleet cumulative dimension to `m`.

     Raises: `RoutingError.Error` on duplicate name, negative slack/capacity, or exceeded `maxDimensions`. *)
  val addDimension : {
    name : string,
    transit : int * int -> IntInf.int,
    slackMax : IntInf.int,
    capacity : IntInf.int,
    fixStartCumulToZero : bool
  } -> t -> t

  (* `addDimensionWithVehicleCapacity spec m` adds a dimension with per-vehicle capacities to `m`.

     Raises: `RoutingError.Error` on duplicate name, mismatched vector length, negative bounds, or exceeded limits. *)
  val addDimensionWithVehicleCapacity : {
    name : string,
    transit : int * int -> IntInf.int,
    slackMax : IntInf.int,
    capacities : IntInf.int vector,
    fixStartCumulToZero : bool
  } -> t -> t

  (* `addDimensionWithVehicleTransits spec m` adds a dimension with per-vehicle transits and capacities.

     Raises: `RoutingError.Error` on duplicate name, mismatched lengths, negative bounds, or exceeded limits. *)
  val addDimensionWithVehicleTransits : {
    name : string,
    transits : (int * int -> IntInf.int) vector,
    slackMax : IntInf.int,
    capacities : IntInf.int vector,
    fixStartCumulToZero : bool
  } -> t -> t

  (* `setCumulRange (dimName, idx, lo, hi) m` sets the hard cumulative window `[lo, hi]` for `idx`.

     Raises: `RoutingError.Error` on unknown dimension, invalid index, or `lo > hi`. *)
  val setCumulRange : string * int * IntInf.int * IntInf.int -> t -> t

  (* `setSlackRange (dimName, idx, lo, hi) m` sets the hard slack bounds `[lo, hi]` for `idx`.

     Raises: `RoutingError.Error` on unknown dimension, invalid index, `lo < 0`, or `lo > hi`. *)
  val setSlackRange : string * int * IntInf.int * IntInf.int -> t -> t

  (* `setCumulSoftLowerBound (dimName, idx, bound, coeff) m` sets a linear soft lower-bound penalty.

     Adds `coeff * max(0, bound - cumul(idx))` to the objective.

     Raises: `RoutingError.Error` on unknown dimension, invalid index, or `coeff < 0`. *)
  val setCumulSoftLowerBound : string * int * IntInf.int * IntInf.int -> t -> t

  (* `setCumulSoftUpperBound (dimName, idx, bound, coeff) m` sets a linear soft upper-bound penalty.

     Adds `coeff * max(0, cumul(idx) - bound)` to the objective.

     Raises: `RoutingError.Error` on unknown dimension, invalid index, or `coeff < 0`. *)
  val setCumulSoftUpperBound : string * int * IntInf.int * IntInf.int -> t -> t

  (* `setCumulPiecewiseCost (dimName, idx, pwl) m` attaches a convex piecewise-linear cumul cost at `idx`.

     Raises: `RoutingError.Error` on unknown dimension, invalid index, or non-convex `pwl`. *)
  val setCumulPiecewiseCost : string * int * PiecewiseLinear.t -> t -> t

  (* `setSpanUpperBoundForVehicle (dimName, v, ub) m` caps `cumul(end(v)) - cumul(start(v)) <= ub`.

     Raises: `RoutingError.Error` on unknown dimension, invalid vehicle, or `ub < 0`. *)
  val setSpanUpperBoundForVehicle : string * int * IntInf.int -> t -> t

  (* `setSpanCostCoefficientForVehicle (dimName, v, coeff) m` sets the linear span cost coefficient for `v`.

     Raises: `RoutingError.Error` on unknown dimension, invalid vehicle, or `coeff < 0`. *)
  val setSpanCostCoefficientForVehicle : string * int * IntInf.int -> t -> t

  (* `setSpanCostCoefficientForAllVehicles (dimName, coeff) m` sets the linear span cost coefficient for all vehicles.

     Raises: `RoutingError.Error` on unknown dimension or `coeff < 0`. *)
  val setSpanCostCoefficientForAllVehicles : string * IntInf.int -> t -> t

  (* `setGlobalSpanCostCoefficient (dimName, coeff) m` sets the fleet global-span cost coefficient.

     Adds `coeff * (max_v cumul(end(v)) - min_v cumul(start(v)))` over active vehicles.

     Raises: `RoutingError.Error` on unknown dimension or `coeff < 0`. *)
  val setGlobalSpanCostCoefficient : string * IntInf.int -> t -> t

  (* `setBreaksOfVehicle (dimName, v, breaks) m` sets driver break intervals for vehicle `v` on `dimName`.

     Raises: `RoutingError.Error` on unknown dimension, invalid vehicle, or malformed break window/duration. *)
  val setBreaksOfVehicle : string * int * break_interval list -> t -> t

  (* ---- Pickup-and-delivery, disjunctions, and vehicle masks ---- *)

  (* `addPickupAndDelivery req m` adds a same-vehicle pickup-before-delivery pair to `m`.

     Raises: `RoutingError.Error` if `pickup` or `delivery` is not a distinct visit index. *)
  val addPickupAndDelivery : pickup_delivery -> t -> t

  (* `setPickupAndDeliveryPolicyOfAllVehicles policy m` sets the default P&D policy of every vehicle. *)
  val setPickupAndDeliveryPolicyOfAllVehicles : pd_policy -> t -> t

  (* `setPickupAndDeliveryPolicyOfVehicle (v, policy) m` sets the default P&D policy of vehicle `v`.

     Raises: `RoutingError.Error` with `InvalidVehicle` if `v` is out of range. *)
  val setPickupAndDeliveryPolicyOfVehicle : int * pd_policy -> t -> t

  (* `addDisjunction disj m` adds an optional or bounded-cardinality disjunction constraint to `m`.

     Raises: `RoutingError.Error` on empty/non-visit indices, negative penalty, invalid cardinality, or exceeded limits. *)
  val addDisjunction : disjunction -> t -> t

  (* `setAllowedVehiclesForIndex (idx, vehicles) m` restricts visit `idx` to the vehicle IDs in `vehicles`.

     Raises: `RoutingError.Error` on invalid index, empty vehicle list, or out-of-range vehicle ID. *)
  val setAllowedVehiclesForIndex : int * int list -> t -> t

  (* ---- Inspection ---- *)

  (* `index m` returns the underlying `RoutingIndex.t` of `m`. *)
  val index : t -> RoutingIndex.t

  (* `arcCost (m, v, fromIdx, toIdx)` evaluates the arc cost for vehicle `v` from `fromIdx` to `toIdx`.

     Raises: `RoutingError.Error` on out-of-range vehicle or index. *)
  val arcCost : t * int * int * int -> IntInf.int

  (* `summary m` returns compact structural counts summarizing `m`. *)
  val summary : t -> summary

  (* `inspect m` returns a complete read-only `model_view` snapshot of `m`. *)
  val inspect : t -> model_view
end
