(* Multi-depot mapping between user routing nodes and internal variable indices.

   Mirrors Google OR-Tools `RoutingIndexManager`, assigning each vehicle its own
   start and end variable index while mapping every non-depot node to a unique
   internal index.

   Area: Numerical computing and statistics

   Equivalents: Google OR-Tools v10.0 `ortools/routing/index_manager.h`
   (`RoutingIndexManager`).

   See also: `ROUTING_ERROR`, `ROUTING_LIMITS`, `ROUTING_MODEL` *)
signature ROUTING_INDEX =
sig
  (* Immutable node-to-index manager for a single- or multi-depot fleet. *)
  type t

  (* `create {numNodes, numVehicles, depot}` builds a single-depot index manager.

     Raises: `RoutingError.Error` on invalid counts, out-of-range `depot`, or exceeded default limits. *)
  val create : {numNodes : int, numVehicles : int, depot : int} -> t

  (* `createWithDepots {numNodes, numVehicles, starts, ends}` builds a multi-depot index manager.

     Raises: `RoutingError.Error` on invalid counts, mismatched vector lengths, or out-of-range depots. *)
  val createWithDepots : {
    numNodes : int,
    numVehicles : int,
    starts : int vector,
    ends : int vector
  } -> t

  (* `createWithLimits lim spec` builds a multi-depot index manager enforcing `lim`.

     Raises: `RoutingError.Error` on invalid limits, invalid counts, or out-of-range depots. *)
  val createWithLimits : RoutingLimits.t -> {
    numNodes : int,
    numVehicles : int,
    starts : int vector,
    ends : int vector
  } -> t

  (* `numNodes mgr` returns the total number of user nodes (`0 .. numNodes mgr - 1`). *)
  val numNodes : t -> int

  (* `numVehicles mgr` returns the number of vehicles (`0 .. numVehicles mgr - 1`). *)
  val numVehicles : t -> int

  (* `numIndices mgr` returns the total number of internal variable indices. *)
  val numIndices : t -> int

  (* `nodeToIndex (mgr, node)` returns the internal index for `node`, or `NONE` if `node` is an end-only depot.

     Raises: `RoutingError.Error` with `InvalidNode` if `node` is out of range. *)
  val nodeToIndex : t * int -> int option

  (* `indexToNode (mgr, idx)` returns the user node identifier corresponding to internal index `idx`.

     Raises: `RoutingError.Error` with `InvalidNode` if `idx` is out of range. *)
  val indexToNode : t * int -> int

  (* `startOfVehicle (mgr, v)` returns the unique start variable index for vehicle `v`.

     Raises: `RoutingError.Error` with `InvalidVehicle` if `v` is out of range. *)
  val startOfVehicle : t * int -> int

  (* `endOfVehicle (mgr, v)` returns the unique end variable index for vehicle `v`.

     Raises: `RoutingError.Error` with `InvalidVehicle` if `v` is out of range. *)
  val endOfVehicle : t * int -> int

  (* `isStart (mgr, idx)` returns `true` iff `idx` is a vehicle start index.

     Raises: `RoutingError.Error` with `InvalidNode` if `idx` is out of range. *)
  val isStart : t * int -> bool

  (* `isEnd (mgr, idx)` returns `true` iff `idx` is a vehicle end index.

     Raises: `RoutingError.Error` with `InvalidNode` if `idx` is out of range. *)
  val isEnd : t * int -> bool

  (* `isVisit (mgr, idx)` returns `true` iff `idx` is a regular visit index (neither start nor end).

     Raises: `RoutingError.Error` with `InvalidNode` if `idx` is out of range. *)
  val isVisit : t * int -> bool

  (* `visitIndices mgr` returns all non-start, non-end visit indices in ascending order. *)
  val visitIndices : t -> int vector

  (* `startVehicle (mgr, idx)` returns `SOME v` if `idx` is the start index of vehicle `v`, else `NONE`.

     Raises: `RoutingError.Error` with `InvalidNode` if `idx` is out of range. *)
  val startVehicle : t * int -> int option

  (* `endVehicle (mgr, idx)` returns `SOME v` if `idx` is the end index of vehicle `v`, else `NONE`.

     Raises: `RoutingError.Error` with `InvalidNode` if `idx` is out of range. *)
  val endVehicle : t * int -> int option
end
