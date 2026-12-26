(* Topological road and waterway network builder backed by `GraphCsr`,
   `GeoIndex`, and turn-restriction tables for `lib/gis/network`.

   Area: Geospatial and GIS

   Equivalents: `osmnx` graph model; `pgRouting` topology; `GraphHopper` `Graph`.

   See also: `GEO_ROUTE`, `GEO_ISOCHRONE`, `GEO_MAP_MATCH`, `GRAPH_CSR` *)
signature GEO_NETWORK =
sig
  (* Dense 0-based vertex identifier shared with `GraphCsr`. *)
  type node_id = GraphCsr.node_id

  (* Dense 0-based directed edge identifier shared with `GraphCsr`. *)
  type edge_id = GraphCsr.edge_id

  (* Modal profile controlling way filtering, speed defaults, and oneway rules. *)
  datatype access_mode =
      Drive     (* Motorized road network honoring oneway and access tags. *)
    | Bike      (* Cycle-accessible roads and cycleways. *)
    | Foot      (* Pedestrian roads, footways, and paths. *)
    | Boat      (* Navigable rivers, canals, and ferry routes. *)
    | AllModes  (* All traversable highway and waterway segments. *)

  (* OSM turn-restriction relation constraint types. *)
  datatype restriction_kind =
      NoLeftTurn      (* Forbidden left turn from `fromEdge` via `viaNode` to `toEdge`. *)
    | NoRightTurn     (* Forbidden right turn from `fromEdge` via `viaNode` to `toEdge`. *)
    | NoUTurn         (* Forbidden U-turn from `fromEdge` via `viaNode` to `toEdge`. *)
    | NoStraightOn    (* Forbidden straight movement from `fromEdge` via `viaNode` to `toEdge`. *)
    | OnlyStraightOn  (* Mandatory straight movement onto `toEdge` when arriving on `fromEdge`. *)
    | OnlyLeftTurn    (* Mandatory left turn onto `toEdge` when arriving on `fromEdge`. *)
    | OnlyRightTurn   (* Mandatory right turn onto `toEdge` when arriving on `fromEdge`. *)

  (* Directed edge-to-edge turn restriction anchored at an intersection node. *)
  type turn_restriction = {
    fromEdge : edge_id,
    viaNode : node_id,
    toEdge : edge_id,
    kind : restriction_kind
  }

  (* Attributes supplied when building a network from `GeoGeom.LineString` features. *)
  type edge_attrs = {
    name : string option,
    roadClass : string option,
    oneway : bool,
    maxSpeedKmh : real option,
    access : bool,
    tags : (string * string) list
  }

  (* Metadata and geometry associated with a single directed network edge. *)
  type edge_info = {
    id : edge_id,
    src : node_id,
    dst : node_id,
    lengthMeters : real,
    travelTimeSec : real,
    maxSpeedKmh : real,
    roadClass : string option,
    name : string option,
    geom : GeoGeom.t,
    reverseEdge : edge_id option,
    tags : (string * string) list
  }

  (* Result of projecting a WGS 84 coordinate onto a network edge. *)
  type snap_result = {
    edge : edge_id,
    nearestNode : node_id,
    coord : GeoGeom.coord,
    fraction : real,
    distMeters : real
  }

  (* Configuration for constructing a network from linework or external importers. *)
  type build_options = {
    profile : access_mode,
    defaultSpeedKmh : real,
    splitAtIntersections : bool,
    maxSpeedClampKmh : real
  }

  (* Pre-noded segment specification for external network importers such as `GeoNetworkIo`. *)
  type segment_spec = {
    src : node_id,
    dst : node_id,
    coords : GeoGeom.coord vector,
    forward : bool,
    reverse : bool,
    speedKmh : real,
    roadClass : string option,
    name : string option,
    tags : (string * string) list,
    wayId : IntInf.int option
  }

  (* External way-level turn restriction referencing way IDs and a resolved via node. *)
  type way_restriction = {
    fromWay : IntInf.int,
    viaNode : node_id,
    toWay : IntInf.int,
    kind : restriction_kind
  }

  (* Immutable geospatial network combining CSR adjacency, edge geometries, and spatial indexes. *)
  type t

  (* Default build options (`Drive`, `50.0` km/h fallback, `splitAtIntersections = true`).

     Example: `#defaultSpeedKmh defaultBuildOptions > 0.0` *)
  val defaultBuildOptions : build_options

  (* Default attributes for generic `LineString` network edges (bidirectional, 50 km/h).

     Example: `not (#oneway defaultEdgeAttrs) andalso #access defaultEdgeAttrs` *)
  val defaultEdgeAttrs : edge_attrs

  (* ---- Network builders ---- *)

  (* `fromGeoms lines` builds a network from `(LineString, edge_attrs)` pairs using `defaultBuildOptions`.

     Splits lines at shared intersection nodes and same-layer crossings.

     Example: `let val l1 = GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (0.02, 0.0)]) val l2 = GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.01, ~0.01), GeoGeom.xy (0.01, 0.01)]) in nodeCount (fromGeoms [(l1, defaultEdgeAttrs), (l2, defaultEdgeAttrs)]) = 5 end` *)
  val fromGeoms : (GeoGeom.t * edge_attrs) list -> t

  (* `fromGeomsWith opts lines` builds a network from `lines` under explicit `opts`.

     Raises: `GisError.GisError` with `InvalidGeometry` on non-finite coordinates or options. *)
  val fromGeomsWith : build_options -> (GeoGeom.t * edge_attrs) list -> t

  (* `fromSegments spec` builds a network from pre-noded vertices, segments, and way restrictions.

     Raises: `GisError.GisError` with `InvalidGeometry` on invalid indices, coordinates, or speeds. *)
  val fromSegments : {
    nodes : GeoGeom.coord vector,
    segments : segment_spec list,
    wayRestrictions : way_restriction list
  } -> t

  (* `resolveSpeedKmh (opts, tags, roadClass)` computes a clamped speed in km/h from tags or road class.

     Raises: `GisError.GisError` with `InvalidGeometry` if `opts` has invalid speeds. *)
  val resolveSpeedKmh : build_options * (string * string) list * string option -> real

  (* `addTurnRestriction (net, tr)` returns `net` with turn restriction `tr` added.

     Raises: `GisError.GisError` with `InvalidGeometry` if node or edge identifiers are out of range. *)
  val addTurnRestriction : t * turn_restriction -> t

  (* `addTurnRestrictions (net, trs)` returns `net` with all turn restrictions in `trs` added.

     Raises: `GisError.GisError` with `InvalidGeometry` if any identifier is out of range. *)
  val addTurnRestrictions : t * turn_restriction list -> t

  (* ---- Graph, topology, and spatial accessors ---- *)

  (* `graph net` returns the directed `GraphCsr.t` weighted by travel time in seconds. *)
  val graph : t -> GraphCsr.t

  (* `distanceGraph net` returns the directed `GraphCsr.t` weighted by edge length in meters. *)
  val distanceGraph : t -> GraphCsr.t

  (* `nodeCount net` returns the number of intersection/endpoint nodes in `net`. *)
  val nodeCount : t -> int

  (* `edgeCount net` returns the number of directed edges in `net`. *)
  val edgeCount : t -> int

  (* `nodeCoord (net, u)` returns the WGS 84 coordinate `(lon, lat)` of node `u`.

     Raises: `GisError.GisError` with `InvalidGeometry` if `u` is out of range. *)
  val nodeCoord : t * node_id -> GeoGeom.coord

  (* `edgeInfo (net, e)` returns the full `edge_info` record for directed edge `e`.

     Raises: `GisError.GisError` with `InvalidGeometry` if `e` is out of range. *)
  val edgeInfo : t * edge_id -> edge_info

  (* `edgeGeom (net, e)` returns the `GeoGeom.LineString` geometry of directed edge `e`.

     Raises: `GisError.GisError` with `InvalidGeometry` if `e` is out of range. *)
  val edgeGeom : t * edge_id -> GeoGeom.t

  (* `edgeLengthMeters (net, e)` returns the geodesic length of edge `e` in meters.

     Raises: `GisError.GisError` with `InvalidGeometry` if `e` is out of range. *)
  val edgeLengthMeters : t * edge_id -> real

  (* `edgeTravelTimeSec (net, e)` returns the travel time of edge `e` in seconds.

     Raises: `GisError.GisError` with `InvalidGeometry` if `e` is out of range. *)
  val edgeTravelTimeSec : t * edge_id -> real

  (* `edgeReverse (net, e)` returns the opposite-direction edge ID if `e` is bidirectional.

     Raises: `GisError.GisError` with `InvalidGeometry` if `e` is out of range. *)
  val edgeReverse : t * edge_id -> edge_id option

  (* `maxSpeedMps net` returns the maximum edge speed across `net` in meters per second. *)
  val maxSpeedMps : t -> real

  (* `turnRestrictions net` returns all turn restrictions registered on `net`. *)
  val turnRestrictions : t -> turn_restriction list

  (* `restrictionsFrom (net, e)` returns all turn restrictions whose `fromEdge` is `e`. *)
  val restrictionsFrom : t * edge_id -> turn_restriction list

  (* `isTurnAllowed (net, fromE, viaU, toE)` returns `true` iff traversing `fromE -> viaU -> toE` is permitted. *)
  val isTurnAllowed : t * edge_id * node_id * edge_id -> bool

  (* `edgeIndex net` returns the `GeoIndex.t` spatial R-tree mapping bounding boxes to `edge_id`s. *)
  val edgeIndex : t -> edge_id GeoIndex.t

  (* `nodeIndex net` returns the `GeoIndex.t` spatial R-tree mapping coordinates to `node_id`s. *)
  val nodeIndex : t -> node_id GeoIndex.t

  (* `nearestNode (net, coord)` finds the closest network node to `coord` by geodesic distance. *)
  val nearestNode : t * GeoGeom.coord -> {node : node_id, coord : GeoGeom.coord, distMeters : real} option

  (* `nearestEdge (net, coord)` projects `coord` onto the closest edge geometry in `net`. *)
  val nearestEdge : t * GeoGeom.coord -> snap_result option

  (* `nearestEdges (net, coord, maxDistMeters)` returns all edges within `maxDistMeters` of `coord`, sorted nearest first. *)
  val nearestEdges : t * GeoGeom.coord * real -> snap_result list
end
