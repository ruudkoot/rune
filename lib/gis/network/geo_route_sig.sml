(* Geodesic A*, Dijkstra, edge-expanded turn-restricted routing, turn-by-turn
   maneuvers, and OD travel-time matrices for `lib/gis/network`.

   Area: Geospatial and GIS

   See also: `GEO_NETWORK`, `GEO_ISOCHRONE`, `GEO_MAP_MATCH`, `GEODESY` *)
signature GEO_ROUTE =
sig
  (* Optimization objective for shortest-path routing. *)
  datatype cost_mode =
      TravelTime  (* Minimize total travel time in seconds (including turn penalties). *)
    | Distance    (* Minimize total geodesic network distance in meters. *)

  (* Shortest-path search strategy. *)
  datatype algorithm =
      AStar     (* Goal-directed A* using an admissible great-circle heuristic. *)
    | Dijkstra  (* Uninformed Dijkstra search. *)

  (* Turn maneuver classification for navigation instructions. *)
  datatype turn_direction =
      Depart
    | Straight
    | SlightRight
    | Right
    | SharpRight
    | UTurn
    | SharpLeft
    | Left
    | SlightLeft
    | Arrive

  (* A single turn-by-turn navigation instruction along a route. *)
  type maneuver = {
    direction : turn_direction,
    coord : GeoGeom.coord,
    instruction : string,
    roadName : string option,
    distanceMeters : real,
    durationSec : real,
    bearingDeg : real
  }

  (* Configurable intersection turn penalties in seconds (applied in `TravelTime` mode). *)
  type turn_penalties = {
    leftTurnSec : real,
    rightTurnSec : real,
    uTurnSec : real,
    straightSec : real
  }

  (* Routing options controlling objective, solver, turn restrictions, and snapping. *)
  type route_options = {
    costMode : cost_mode,
    algorithm : algorithm,
    respectTurnRestrictions : bool,
    turnPenalties : turn_penalties option,
    maxSnapDistMeters : real
  }

  (* Complete shortest-path result with geometry, metrics, maneuvers, and search work count. *)
  type route_result = {
    nodes : GeoNetwork.node_id list,
    edges : GeoNetwork.edge_id list,
    cost : real,
    distanceMeters : real,
    durationSec : real,
    geom : GeoGeom.t,
    maneuvers : maneuver list,
    exploredCount : int
  }

  (* Row-major origin-destination travel-cost matrix (`Real.posInf` when unreachable). *)
  type od_matrix = {
    origins : int,
    destinations : int,
    costs : real vector
  }

  (* Default routing options (`TravelTime`, `AStar`, `respectTurnRestrictions = true`, `maxSnapDistMeters = 5000.0`).

     Example: `#respectTurnRestrictions defaultOptions` *)
  val defaultOptions : route_options

  (* Standard intersection turn penalties (`leftTurnSec = 10.0`, `rightTurnSec = 5.0`, `uTurnSec = 30.0`, `straightSec = 0.0`).

     Example: `Real.== (#uTurnSec defaultTurnPenalties, 30.0)` *)
  val defaultTurnPenalties : turn_penalties

  (* `snapCoord net maxDistMeters coord` snaps `coord` to the nearest network edge within `maxDistMeters`.

     Raises: `GisError.GisError` with `InvalidGeometry` if `coord` or `maxDistMeters` is invalid.

     Example: `let val l = GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (0.01, 0.0)]) val net = GeoNetwork.fromGeoms [(l, GeoNetwork.defaultEdgeAttrs)] in isSome (snapCoord net 500.0 (GeoGeom.xy (0.005, 0.001))) end` *)
  val snapCoord : GeoNetwork.t -> real -> GeoGeom.coord -> GeoNetwork.snap_result option

  (* `routeNodes net opts (src, dst)` computes a shortest path between network nodes `src` and `dst`.

     Returns `NONE` if no valid path exists.

     Raises: `GisError.GisError` with `InvalidGeometry` if `src` or `dst` is out of range.

     Example: `let val l = GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (0.01, 0.0)]) val net = GeoNetwork.fromGeoms [(l, GeoNetwork.defaultEdgeAttrs)] in isSome (routeNodes net defaultOptions (0, 1)) end` *)
  val routeNodes : GeoNetwork.t -> route_options -> GeoNetwork.node_id * GeoNetwork.node_id -> route_result option

  (* `route net opts (srcCoord, dstCoord)` snaps `srcCoord` and `dstCoord` onto `net` and routes between them.

     Returns `NONE` if either endpoint cannot be snapped within `maxSnapDistMeters` or no path exists. *)
  val route : GeoNetwork.t -> route_options -> GeoGeom.coord * GeoGeom.coord -> route_result option

  (* `routeCoords net opts waypoints` computes a chained multi-stop route visiting `waypoints` in order.

     Returns `NONE` if fewer than 2 waypoints are supplied or any leg is unreachable. *)
  val routeCoords : GeoNetwork.t -> route_options -> GeoGeom.coord vector -> route_result option

  (* `odMatrixNodes net opts (origins, dests)` computes all-pairs shortest costs from `origins` to `dests`.

     Raises: `GisError.GisError` with `InvalidGeometry` if any node ID is out of range. *)
  val odMatrixNodes : GeoNetwork.t -> route_options -> GeoNetwork.node_id vector * GeoNetwork.node_id vector -> od_matrix

  (* `odMatrix net opts (originCoords, destCoords)` snaps coordinates and computes the OD cost matrix. *)
  val odMatrix : GeoNetwork.t -> route_options -> GeoGeom.coord vector * GeoGeom.coord vector -> od_matrix

  (* `odCost (mat, i, j)` returns the matrix cost from origin `i` to destination `j`.

     Raises: `GisError.GisError` with `InvalidGeometry` if `i` or `j` is out of bounds. *)
  val odCost : od_matrix * int * int -> real

  (* `turnDirectionName dir` returns a human-readable label for turn direction `dir`.

     Example: `turnDirectionName Left = "Left"` *)
  val turnDirectionName : turn_direction -> string
end
