# signature GEO_ROUTE

[Geospatial Network Routing and Map-Matching](../README.md) &rsaquo; Geospatial and GIS &rsaquo; **GEO_ROUTE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 18 of 18 entries documented |
| Tests | not listed |
| Source | [lib/gis/network/geo\_route\_sig.sml](../../../../lib/gis/network/geo_route_sig.sml) |

## Synopsis

```sml
signature GEO_ROUTE
structure GeoRoute :> GEO_ROUTE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GeoRoute`](../str/GeoRoute.md) | Geodesic A\*, Dijkstra, edge-expanded turn-restricted routing, turn-by-turn maneuvers, and OD travel-time matrices (docs/plans/lib/gis.md, M16). | [lib/gis/network/geo\_route.sml](../../../../lib/gis/network/geo_route.sml) |

Geodesic A\*, Dijkstra, edge-expanded turn-restricted routing, turn-by-turn
maneuvers, and OD travel-time matrices for `lib/gis/network`.

## Interface

<pre>
signature GEO_ROUTE =
sig
  datatype <a href="#type-cost_mode">cost_mode</a> =
      <a href="#con-traveltime">TravelTime</a>
    | <a href="#con-distance">Distance</a>
  datatype <a href="#type-algorithm">algorithm</a> =
      <a href="#con-astar">AStar</a>
    | <a href="#con-dijkstra">Dijkstra</a>
  datatype <a href="#type-turn_direction">turn_direction</a> =
      <a href="#con-depart">Depart</a>
    | <a href="#con-straight">Straight</a>
    | <a href="#con-slightright">SlightRight</a>
    | <a href="#con-right">Right</a>
    | <a href="#con-sharpright">SharpRight</a>
    | <a href="#con-uturn">UTurn</a>
    | <a href="#con-sharpleft">SharpLeft</a>
    | <a href="#con-left">Left</a>
    | <a href="#con-slightleft">SlightLeft</a>
    | <a href="#con-arrive">Arrive</a>
  type <a href="#type-maneuver">maneuver</a> = {
    <a href="#fld-maneuver.direction">direction</a> : turn_direction,
    <a href="#fld-maneuver.coord">coord</a> : GeoGeom.coord,
    <a href="#fld-maneuver.instruction">instruction</a> : string,
    <a href="#fld-maneuver.roadname">roadName</a> : string option,
    <a href="#fld-maneuver.distancemeters">distanceMeters</a> : real,
    <a href="#fld-maneuver.durationsec">durationSec</a> : real,
    <a href="#fld-maneuver.bearingdeg">bearingDeg</a> : real
  }
  type <a href="#type-turn_penalties">turn_penalties</a> = {
    <a href="#fld-turn_penalties.leftturnsec">leftTurnSec</a> : real,
    <a href="#fld-turn_penalties.rightturnsec">rightTurnSec</a> : real,
    <a href="#fld-turn_penalties.uturnsec">uTurnSec</a> : real,
    <a href="#fld-turn_penalties.straightsec">straightSec</a> : real
  }
  type <a href="#type-route_options">route_options</a> = {
    <a href="#fld-route_options.costmode">costMode</a> : cost_mode,
    <a href="#fld-route_options.algorithm">algorithm</a> : algorithm,
    <a href="#fld-route_options.respectturnrestrictions">respectTurnRestrictions</a> : bool,
    <a href="#fld-route_options.turnpenalties">turnPenalties</a> : turn_penalties option,
    <a href="#fld-route_options.maxsnapdistmeters">maxSnapDistMeters</a> : real
  }
  type <a href="#type-route_result">route_result</a> = {
    <a href="#fld-route_result.nodes">nodes</a> : GeoNetwork.node_id list,
    <a href="#fld-route_result.edges">edges</a> : GeoNetwork.edge_id list,
    <a href="#fld-route_result.cost">cost</a> : real,
    <a href="#fld-route_result.distancemeters">distanceMeters</a> : real,
    <a href="#fld-route_result.durationsec">durationSec</a> : real,
    <a href="#fld-route_result.geom">geom</a> : GeoGeom.t,
    <a href="#fld-route_result.maneuvers">maneuvers</a> : maneuver list,
    <a href="#fld-route_result.exploredcount">exploredCount</a> : int
  }
  type <a href="#type-od_matrix">od_matrix</a> = {
    <a href="#fld-od_matrix.origins">origins</a> : int,
    <a href="#fld-od_matrix.destinations">destinations</a> : int,
    <a href="#fld-od_matrix.costs">costs</a> : real vector
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : route_options
  val <a href="#val-defaultturnpenalties">defaultTurnPenalties</a> : turn_penalties
  val <a href="#val-snapcoord">snapCoord</a> : GeoNetwork.t -&gt; real -&gt; GeoGeom.coord -&gt; GeoNetwork.snap_result option
  val <a href="#val-routenodes">routeNodes</a> : GeoNetwork.t -&gt; route_options -&gt; GeoNetwork.node_id * GeoNetwork.node_id -&gt; route_result option
  val <a href="#val-route">route</a> : GeoNetwork.t -&gt; route_options -&gt; GeoGeom.coord * GeoGeom.coord -&gt; route_result option
  val <a href="#val-routecoords">routeCoords</a> : GeoNetwork.t -&gt; route_options -&gt; GeoGeom.coord vector -&gt; route_result option
  val <a href="#val-odmatrixnodes">odMatrixNodes</a> : GeoNetwork.t -&gt; route_options -&gt; GeoNetwork.node_id vector * GeoNetwork.node_id vector -&gt; od_matrix
  val <a href="#val-odmatrix">odMatrix</a> : GeoNetwork.t -&gt; route_options -&gt; GeoGeom.coord vector * GeoGeom.coord vector -&gt; od_matrix
  val <a href="#val-odcost">odCost</a> : od_matrix * int * int -&gt; real
  val <a href="#val-turndirectionname">turnDirectionName</a> : turn_direction -&gt; string
end
</pre>

### <a name="type-cost_mode"></a>`cost_mode`

```sml
datatype cost_mode =
    TravelTime
  | Distance
```

Optimization objective for shortest-path routing.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-traveltime"></a>`TravelTime` |  | Minimize total travel time in seconds (including turn penalties). |
| <a name="con-distance"></a>`Distance` |  | Minimize total geodesic network distance in meters. |

### <a name="type-algorithm"></a>`algorithm`

```sml
datatype algorithm =
    AStar
  | Dijkstra
```

Shortest-path search strategy.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-astar"></a>`AStar` |  | Goal-directed A\* using an admissible great-circle heuristic. |
| <a name="con-dijkstra"></a>`Dijkstra` |  | Uninformed Dijkstra search. |

### <a name="type-turn_direction"></a>`turn_direction`

```sml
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
```

Turn maneuver classification for navigation instructions.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-depart"></a>`Depart` |  |  |
| <a name="con-straight"></a>`Straight` |  |  |
| <a name="con-slightright"></a>`SlightRight` |  |  |
| <a name="con-right"></a>`Right` |  |  |
| <a name="con-sharpright"></a>`SharpRight` |  |  |
| <a name="con-uturn"></a>`UTurn` |  |  |
| <a name="con-sharpleft"></a>`SharpLeft` |  |  |
| <a name="con-left"></a>`Left` |  |  |
| <a name="con-slightleft"></a>`SlightLeft` |  |  |
| <a name="con-arrive"></a>`Arrive` |  |  |

### <a name="type-maneuver"></a>`maneuver`

```sml
type maneuver = {
  direction : turn_direction,
  coord : GeoGeom.coord,
  instruction : string,
  roadName : string option,
  distanceMeters : real,
  durationSec : real,
  bearingDeg : real
}
```

A single turn-by-turn navigation instruction along a route.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-maneuver.direction"></a>`direction` | `turn_direction` |  |
| <a name="fld-maneuver.coord"></a>`coord` | `GeoGeom.coord` |  |
| <a name="fld-maneuver.instruction"></a>`instruction` | `string` |  |
| <a name="fld-maneuver.roadname"></a>`roadName` | `string option` |  |
| <a name="fld-maneuver.distancemeters"></a>`distanceMeters` | `real` |  |
| <a name="fld-maneuver.durationsec"></a>`durationSec` | `real` |  |
| <a name="fld-maneuver.bearingdeg"></a>`bearingDeg` | `real` |  |

### <a name="type-turn_penalties"></a>`turn_penalties`

```sml
type turn_penalties = {
  leftTurnSec : real,
  rightTurnSec : real,
  uTurnSec : real,
  straightSec : real
}
```

Configurable intersection turn penalties in seconds (applied in [`TravelTime`](#con-traveltime) mode).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-turn_penalties.leftturnsec"></a>`leftTurnSec` | `real` |  |
| <a name="fld-turn_penalties.rightturnsec"></a>`rightTurnSec` | `real` |  |
| <a name="fld-turn_penalties.uturnsec"></a>`uTurnSec` | `real` |  |
| <a name="fld-turn_penalties.straightsec"></a>`straightSec` | `real` |  |

### <a name="type-route_options"></a>`route_options`

```sml
type route_options = {
  costMode : cost_mode,
  algorithm : algorithm,
  respectTurnRestrictions : bool,
  turnPenalties : turn_penalties option,
  maxSnapDistMeters : real
}
```

Routing options controlling objective, solver, turn restrictions, and snapping.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-route_options.costmode"></a>`costMode` | `cost_mode` |  |
| <a name="fld-route_options.algorithm"></a>`algorithm` | `algorithm` |  |
| <a name="fld-route_options.respectturnrestrictions"></a>`respectTurnRestrictions` | `bool` |  |
| <a name="fld-route_options.turnpenalties"></a>`turnPenalties` | `turn_penalties option` |  |
| <a name="fld-route_options.maxsnapdistmeters"></a>`maxSnapDistMeters` | `real` |  |

### <a name="type-route_result"></a>`route_result`

```sml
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
```

Complete shortest-path result with geometry, metrics, maneuvers, and search work count.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-route_result.nodes"></a>`nodes` | `GeoNetwork.node_id list` |  |
| <a name="fld-route_result.edges"></a>`edges` | `GeoNetwork.edge_id list` |  |
| <a name="fld-route_result.cost"></a>`cost` | `real` |  |
| <a name="fld-route_result.distancemeters"></a>`distanceMeters` | `real` |  |
| <a name="fld-route_result.durationsec"></a>`durationSec` | `real` |  |
| <a name="fld-route_result.geom"></a>`geom` | `GeoGeom.t` |  |
| <a name="fld-route_result.maneuvers"></a>`maneuvers` | `maneuver list` |  |
| <a name="fld-route_result.exploredcount"></a>`exploredCount` | `int` |  |

### <a name="type-od_matrix"></a>`od_matrix`

```sml
type od_matrix = {
  origins : int,
  destinations : int,
  costs : real vector
}
```

Row-major origin-destination travel-cost matrix ([`Real.posInf`](../../basis/sig/REAL.md#val-posinf) when unreachable).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-od_matrix.origins"></a>`origins` | `int` |  |
| <a name="fld-od_matrix.destinations"></a>`destinations` | `int` |  |
| <a name="fld-od_matrix.costs"></a>`costs` | `real vector` |  |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : route_options
```

Default routing options ([`TravelTime`](#con-traveltime), [`AStar`](#con-astar), `respectTurnRestrictions = true`, `maxSnapDistMeters = 5000.0`).

**Example** `#respectTurnRestrictions defaultOptions`

### <a name="val-defaultturnpenalties"></a>`defaultTurnPenalties`

```sml
val defaultTurnPenalties : turn_penalties
```

Standard intersection turn penalties (`leftTurnSec = 10.0`, `rightTurnSec = 5.0`, `uTurnSec = 30.0`, `straightSec = 0.0`).

**Example** `Real.== (#uTurnSec defaultTurnPenalties, 30.0)`

### <a name="val-snapcoord"></a>`snapCoord`

```sml
val snapCoord : GeoNetwork.t -> real -> GeoGeom.coord -> GeoNetwork.snap_result option
```

`snapCoord net maxDistMeters coord` snaps `coord` to the nearest network edge within `maxDistMeters`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` if `coord` or `maxDistMeters` is invalid.

**Example** `let val l = GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (0.01, 0.0)]) val net = GeoNetwork.fromGeoms [(l, GeoNetwork.defaultEdgeAttrs)] in isSome (snapCoord net 500.0 (GeoGeom.xy (0.005, 0.001))) end`

### <a name="val-routenodes"></a>`routeNodes`

```sml
val routeNodes : GeoNetwork.t -> route_options -> GeoNetwork.node_id * GeoNetwork.node_id -> route_result option
```

`routeNodes net opts (src, dst)` computes a shortest path between network nodes `src` and `dst`.

Returns `NONE` if no valid path exists.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` if `src` or `dst` is out of range.

**Example** `let val l = GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (0.01, 0.0)]) val net = GeoNetwork.fromGeoms [(l, GeoNetwork.defaultEdgeAttrs)] in isSome (routeNodes net defaultOptions (0, 1)) end`

### <a name="val-route"></a>`route`

```sml
val route : GeoNetwork.t -> route_options -> GeoGeom.coord * GeoGeom.coord -> route_result option
```

`route net opts (srcCoord, dstCoord)` snaps `srcCoord` and `dstCoord` onto `net` and routes between them.

Returns `NONE` if either endpoint cannot be snapped within `maxSnapDistMeters` or no path exists.

### <a name="val-routecoords"></a>`routeCoords`

```sml
val routeCoords : GeoNetwork.t -> route_options -> GeoGeom.coord vector -> route_result option
```

`routeCoords net opts waypoints` computes a chained multi-stop route visiting `waypoints` in order.

Returns `NONE` if fewer than 2 waypoints are supplied or any leg is unreachable.

### <a name="val-odmatrixnodes"></a>`odMatrixNodes`

```sml
val odMatrixNodes : GeoNetwork.t -> route_options -> GeoNetwork.node_id vector * GeoNetwork.node_id vector -> od_matrix
```

`odMatrixNodes net opts (origins, dests)` computes all-pairs shortest costs from `origins` to `dests`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` if any node ID is out of range.

### <a name="val-odmatrix"></a>`odMatrix`

```sml
val odMatrix : GeoNetwork.t -> route_options -> GeoGeom.coord vector * GeoGeom.coord vector -> od_matrix
```

`odMatrix net opts (originCoords, destCoords)` snaps coordinates and computes the OD cost matrix.

### <a name="val-odcost"></a>`odCost`

```sml
val odCost : od_matrix * int * int -> real
```

`odCost (mat, i, j)` returns the matrix cost from origin `i` to destination `j`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` if `i` or `j` is out of bounds.

### <a name="val-turndirectionname"></a>`turnDirectionName`

```sml
val turnDirectionName : turn_direction -> string
```

`turnDirectionName dir` returns a human-readable label for turn direction `dir`.

**Example** `turnDirectionName Left = "Left"`

## See also

[`GEO_NETWORK`](../sig/GEO_NETWORK.md), [`GEO_ISOCHRONE`](../sig/GEO_ISOCHRONE.md), [`GEO_MAP_MATCH`](../sig/GEO_MAP_MATCH.md), `GEODESY`

---

<sub>Generated by runedoc from lib/gis/network/geo\_route\_sig.sml; do not edit.</sub>
