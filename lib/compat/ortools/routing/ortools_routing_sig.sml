(* Shallow vendor-isolated Google OR-Tools v10.0 vehicle routing facade.

   Provides pure immutable handle-passing adapters mirroring OR-Tools
   `RoutingIndexManager`, `RoutingModel`, `RoutingSearchParameters`,
   `DefaultRoutingSearchParameters`, `SolveWithParameters`, and `Assignment`,
   delegating 100% of search and serialization to `lib/math/routing`.

   Area: Mathematics

   Equivalents: Google OR-Tools v10.0 `ortools/routing/routing.h`,
   `ortools.constraint_solver.pywrapcp` (`RoutingIndexManager`, `RoutingModel`,
   `DefaultRoutingSearchParameters`).

   See also: `ROUTING_INDEX`, `ROUTING_MODEL`, `ROUTING_SOLVER`, `ROUTING_PROTO` *)
signature ORTOOLS_ROUTING =
sig
  (* ---- Types and enums ---- *)

  (* Multi-depot node-to-index manager aliasing `RoutingIndex.t`. *)
  type index_manager = RoutingIndex.t

  (* Pure immutable OR-Tools routing model handle carrying registered transit callbacks. *)
  type routing_model

  (* Opaque handle identifying a transit callback registered on a `routing_model`. *)
  eqtype transit_callback_id

  (* Search parameters aliasing `RoutingSolver.search_parameters`. *)
  type search_parameters = RoutingSolver.search_parameters

  (* Solved routing assignment handle mirroring OR-Tools `Assignment`. *)
  type assignment

  (* Search termination outcome replicated from `RoutingSolver.status`. *)
  datatype status = datatype RoutingSolver.status

  (* First-solution heuristic replicated from `RoutingSolver.first_solution_strategy`. *)
  datatype first_solution_strategy = datatype RoutingSolver.first_solution_strategy

  (* Local search metaheuristic replicated from `RoutingSolver.metaheuristic`. *)
  datatype local_search_metaheuristic = datatype RoutingSolver.metaheuristic

  (* Pickup-and-delivery ordering policy replicated from `RoutingModel.pd_policy`. *)
  datatype pickup_and_delivery_policy = datatype RoutingModel.pd_policy

  (* ---- RoutingIndexManager ---- *)

  (* `createIndexManager {numNodes, numVehicles, depot}` builds a single-depot `RoutingIndexManager`.

     Raises: `RoutingError.Error` on invalid node/vehicle counts or out-of-range depot. *)
  val createIndexManager : {numNodes : int, numVehicles : int, depot : int} -> index_manager

  (* `createIndexManagerWithDepots spec` builds a multi-depot `RoutingIndexManager`.

     Raises: `RoutingError.Error` on invalid counts or out-of-range start/end depots. *)
  val createIndexManagerWithDepots : {
    numNodes : int,
    numVehicles : int,
    starts : int vector,
    ends : int vector
  } -> index_manager

  (* `nodeToIndex (mgr, node)` maps user node `node` to its internal variable index, if any.

     Raises: `RoutingError.Error` if `node` is out of range. *)
  val nodeToIndex : index_manager * int -> int option

  (* `indexToNode (mgr, idx)` maps internal variable index `idx` back to its user node.

     Raises: `RoutingError.Error` if `idx` is out of range. *)
  val indexToNode : index_manager * int -> int

  (* `startOfVehicle (mgr, v)` returns the start variable index of vehicle `v`.

     Raises: `RoutingError.Error` if `v` is out of range. *)
  val startOfVehicle : index_manager * int -> int

  (* `endOfVehicle (mgr, v)` returns the end variable index of vehicle `v`.

     Raises: `RoutingError.Error` if `v` is out of range. *)
  val endOfVehicle : index_manager * int -> int

  (* ---- RoutingModel construction ---- *)

  (* `createModel mgr` constructs a fresh immutable `RoutingModel` over `mgr`. *)
  val createModel : index_manager -> routing_model

  (* `registerTransitCallback f m` registers arc transit callback `f` and returns `(id, m')`. *)
  val registerTransitCallback : (int * int -> IntInf.int) -> routing_model -> transit_callback_id * routing_model

  (* `registerUnaryTransitCallback f m` registers unary node transit callback `f` and returns `(id, m')`. *)
  val registerUnaryTransitCallback : (int -> IntInf.int) -> routing_model -> transit_callback_id * routing_model

  (* `setArcCostEvaluatorOfAllVehicles cb m` sets registered callback `cb` as arc cost for all vehicles.

     Raises: `RoutingError.Error` with `InvalidModel` if `cb` is not registered on `m`. *)
  val setArcCostEvaluatorOfAllVehicles : transit_callback_id -> routing_model -> routing_model

  (* `setArcCostEvaluatorOfVehicle (cb, v) m` sets registered callback `cb` as arc cost for vehicle `v`.

     Raises: `RoutingError.Error` on unknown `cb` or out-of-range `v`. *)
  val setArcCostEvaluatorOfVehicle : transit_callback_id * int -> routing_model -> routing_model

  (* `setFixedCostOfAllVehicles cost m` sets the fixed activation cost of every vehicle in `m`. *)
  val setFixedCostOfAllVehicles : IntInf.int -> routing_model -> routing_model

  (* `setFixedCostOfVehicle (cost, v) m` sets the fixed activation cost of vehicle `v` in `m`.

     Raises: `RoutingError.Error` if `v` is out of range. *)
  val setFixedCostOfVehicle : IntInf.int * int -> routing_model -> routing_model

  (* `addDimension spec m` adds a homogeneous cumulative dimension backed by registered callback `callback`.

     Raises: `RoutingError.Error` on unknown callback, duplicate dimension name, or invalid bounds. *)
  val addDimension : {
    callback : transit_callback_id,
    slackMax : IntInf.int,
    capacity : IntInf.int,
    fixStartCumulToZero : bool,
    name : string
  } -> routing_model -> routing_model

  (* `addDimensionWithVehicleCapacity spec m` adds a dimension with per-vehicle capacity vector.

     Raises: `RoutingError.Error` on unknown callback, duplicate name, or invalid capacities. *)
  val addDimensionWithVehicleCapacity : {
    callback : transit_callback_id,
    slackMax : IntInf.int,
    capacities : IntInf.int vector,
    fixStartCumulToZero : bool,
    name : string
  } -> routing_model -> routing_model

  (* `setCumulRange (dimName, idx, lo, hi) m` tightens the cumulative window `[lo, hi]` at `idx`.

     Raises: `RoutingError.Error` on unknown dimension, invalid index, or `lo > hi`. *)
  val setCumulRange : string * int * IntInf.int * IntInf.int -> routing_model -> routing_model

  (* `setCumulSoftLowerBound (dimName, idx, bound, coeff) m` sets a soft lower bound on `dimName`.

     Raises: `RoutingError.Error` on unknown dimension, invalid index, or negative `coeff`. *)
  val setCumulSoftLowerBound : string * int * IntInf.int * IntInf.int -> routing_model -> routing_model

  (* `setCumulSoftUpperBound (dimName, idx, bound, coeff) m` sets a soft upper bound on `dimName`.

     Raises: `RoutingError.Error` on unknown dimension, invalid index, or negative `coeff`. *)
  val setCumulSoftUpperBound : string * int * IntInf.int * IntInf.int -> routing_model -> routing_model

  (* `setSpanUpperBoundForVehicle (dimName, ub, v) m` caps vehicle `v`'s span on `dimName` at `ub`.

     Raises: `RoutingError.Error` on unknown dimension, invalid vehicle, or negative `ub`. *)
  val setSpanUpperBoundForVehicle : string * IntInf.int * int -> routing_model -> routing_model

  (* `setSpanCostCoefficientForVehicle (dimName, coeff, v) m` sets vehicle `v`'s span cost coefficient.

     Raises: `RoutingError.Error` on unknown dimension, invalid vehicle, or negative `coeff`. *)
  val setSpanCostCoefficientForVehicle : string * IntInf.int * int -> routing_model -> routing_model

  (* `setSpanCostCoefficientForAllVehicles (dimName, coeff) m` sets the span cost coefficient for all vehicles.

     Raises: `RoutingError.Error` on unknown dimension or negative `coeff`. *)
  val setSpanCostCoefficientForAllVehicles : string * IntInf.int -> routing_model -> routing_model

  (* `setGlobalSpanCostCoefficient (dimName, coeff) m` sets the global span cost coefficient on `dimName`.

     Raises: `RoutingError.Error` on unknown dimension or negative `coeff`. *)
  val setGlobalSpanCostCoefficient : string * IntInf.int -> routing_model -> routing_model

  (* `setBreakIntervalsOfVehicle (dimName, breaks, v) m` attaches driver breaks for vehicle `v`.

     Raises: `RoutingError.Error` on unknown dimension, invalid vehicle, or malformed break interval. *)
  val setBreakIntervalsOfVehicle : string * RoutingModel.break_interval list * int -> routing_model -> routing_model

  (* `addPickupAndDelivery (pickup, delivery) m` posts a same-vehicle pickup-before-delivery constraint.

     Raises: `RoutingError.Error` if indices are not distinct visit indices. *)
  val addPickupAndDelivery : int * int -> routing_model -> routing_model

  (* `setPickupAndDeliveryPolicyOfAllVehicles policy m` sets the P&D ordering policy on all vehicles. *)
  val setPickupAndDeliveryPolicyOfAllVehicles : pickup_and_delivery_policy -> routing_model -> routing_model

  (* `addDisjunction spec m` posts an optional or cardinality-bounded disjunction constraint on `m`.

     Raises: `RoutingError.Error` on malformed disjunction parameters. *)
  val addDisjunction : {
    indices : int list,
    penalty : IntInf.int option,
    maxCardinality : int
  } -> routing_model -> routing_model

  (* `setAllowedVehiclesForIndex (vehicles, idx) m` restricts visit `idx` to vehicles in `vehicles`.

     Raises: `RoutingError.Error` on invalid index, empty list, or out-of-range vehicle. *)
  val setAllowedVehiclesForIndex : int list * int -> routing_model -> routing_model

  (* `underlyingModel m` extracts the Layer 1 `RoutingModel.t` backed by `m`. *)
  val underlyingModel : routing_model -> RoutingModel.t

  (* ---- Parameters and solving ---- *)

  (* `defaultRoutingSearchParameters ()` returns OR-Tools default search parameters. *)
  val defaultRoutingSearchParameters : unit -> search_parameters

  (* `solveWithParameters params m` solves `m` under `params` by delegating to `RoutingSolver.solve`.

     Raises: `RoutingError.Error` on invalid parameter limits. *)
  val solveWithParameters : search_parameters -> routing_model -> assignment

  (* `solveFromRoutesWithParameters params (m, initRoutes)` improves `initRoutes` via `RoutingSolver.solveFromRoutes`.

     Raises: `RoutingError.Error` on invalid parameter limits. *)
  val solveFromRoutesWithParameters : search_parameters -> routing_model * int list vector -> assignment

  (* `encodeSearchParameters params` encodes `params` to OR-Tools Protobuf wire bytes via `RoutingProto`.

     Raises: `RoutingError.Error` on codec or limit errors. *)
  val encodeSearchParameters : search_parameters -> Word8Vector.vector

  (* `decodeSearchParameters bytes` decodes OR-Tools Protobuf `RoutingSearchParameters` under default limits.

     Raises: `RoutingError.Error` on codec or limit errors. *)
  val decodeSearchParameters : Word8Vector.vector -> search_parameters

  (* ---- Assignment inspection ---- *)

  (* `status a` returns the solver termination status of assignment `a`. *)
  val status : assignment -> status

  (* `objectiveValue a` returns the exact total objective value of assignment `a`. *)
  val objectiveValue : assignment -> IntInf.int

  (* `isEnd (a, idx)` returns `true` iff internal index `idx` is a vehicle end index.

     Raises: `RoutingError.Error` if `idx` is out of range. *)
  val isEnd : assignment * int -> bool

  (* `nextVarValue (a, idx)` returns `NextVar(idx)` in `a` (next index on route, or `idx` if unperformed/end).

     Raises: `RoutingError.Error` if `idx` is out of range. *)
  val nextVarValue : assignment * int -> int

  (* `routes a` returns the per-vehicle visit index lists of assignment `a`. *)
  val routes : assignment -> int list vector

  (* `routeNodes (a, v)` returns the full user-node sequence `[startNode, ..., endNode]` of vehicle `v`.

     Raises: `RoutingError.Error` if `v` is out of range. *)
  val routeNodes : assignment * int -> int list

  (* `unperformed a` returns the sorted list of unperformed visit indices in assignment `a`. *)
  val unperformed : assignment -> int list

  (* `underlyingSolution a` extracts the underlying Layer 1 `RoutingSolver.solution`. *)
  val underlyingSolution : assignment -> RoutingSolver.solution
end
