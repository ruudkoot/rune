# structure GeoNetwork

[Geospatial Network Routing and Map-Matching](../README.md) &rsaquo; Geospatial and GIS &rsaquo; [Structures](../structures.md) &rsaquo; **GeoNetwork**

|  |  |
| --- | --- |
| Signature | [`GEO_NETWORK`](../sig/GEO_NETWORK.md) |
| Status | required |
| Members | 39 |
| Tests | not listed |
| Source | [lib/gis/network/geo\_network.sml](../../../../lib/gis/network/geo_network.sml) |

## Synopsis

```sml
structure GeoNetwork :> GEO_NETWORK
```

Topological road and waterway network builder backed by [`GraphCsr`](../../graph/str/GraphCsr.md),
[`GeoIndex`](../../gis/str/GeoIndex.md), and OSM turn-restriction tables (docs/plans/lib/gis.md, M16).

## Members

What each means is on [`GEO_NETWORK`](../sig/GEO_NETWORK.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`access_mode`](../sig/GEO_NETWORK.md#type-access_mode) | `Drive` &#124; `Bike` &#124; `Foot` &#124; `Boat` &#124; `AllModes` |
| type | [`build_options`](../sig/GEO_NETWORK.md#type-build_options) | `{defaultSpeedKmh : real, maxSpeedClampKmh : real, profile : access_mode, splitAtIntersections : bool}` |
| type | [`edge_attrs`](../sig/GEO_NETWORK.md#type-edge_attrs) | `{access : bool, maxSpeedKmh : real option, name : string option, oneway : bool, roadClass : string option, tags : (string * string) list}` |
| type | [`edge_id`](../sig/GEO_NETWORK.md#type-edge_id) | `int` |
| type | [`edge_info`](../sig/GEO_NETWORK.md#type-edge_info) | `{dst : int, geom : {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}, id : int, lengthMeters : real, maxSpeedKmh : real, name : string option, reverseEdge : int option, roadClass : string option, src : int, tags : (string * string) list, travelTimeSec : real}` |
| type | [`node_id`](../sig/GEO_NETWORK.md#type-node_id) | `int` |
| datatype | [`restriction_kind`](../sig/GEO_NETWORK.md#type-restriction_kind) | `NoLeftTurn` &#124; `NoRightTurn` &#124; `NoUTurn` &#124; `NoStraightOn` &#124; `OnlyStraightOn` &#124; `OnlyLeftTurn` &#124; `OnlyRightTurn` |
| type | [`segment_spec`](../sig/GEO_NETWORK.md#type-segment_spec) | `{coords : {m : real option, x : real, y : real, z : real option} vector, dst : int, forward : bool, name : string option, reverse : bool, roadClass : string option, speedKmh : real, src : int, tags : (string * string) list, wayId : IntInf.int option}` |
| type | [`snap_result`](../sig/GEO_NETWORK.md#type-snap_result) | `{coord : {m : real option, x : real, y : real, z : real option}, distMeters : real, edge : int, fraction : real, nearestNode : int}` |
| type | [`t`](../sig/GEO_NETWORK.md#type-t) | *a type of its own* |
| type | [`turn_restriction`](../sig/GEO_NETWORK.md#type-turn_restriction) | `{fromEdge : int, kind : restriction_kind, toEdge : int, viaNode : int}` |
| type | [`way_restriction`](../sig/GEO_NETWORK.md#type-way_restriction) | `{fromWay : IntInf.int, kind : restriction_kind, toWay : IntInf.int, viaNode : int}` |
| val | [`addTurnRestriction`](../sig/GEO_NETWORK.md#val-addturnrestriction) | `t * turn_restriction -> t` |
| val | [`addTurnRestrictions`](../sig/GEO_NETWORK.md#val-addturnrestrictions) | `t * turn_restriction list -> t` |
| val | [`defaultBuildOptions`](../sig/GEO_NETWORK.md#val-defaultbuildoptions) | `build_options` |
| val | [`defaultEdgeAttrs`](../sig/GEO_NETWORK.md#val-defaultedgeattrs) | `edge_attrs` |
| val | [`distanceGraph`](../sig/GEO_NETWORK.md#val-distancegraph) | `t -> GraphCsr.t` |
| val | [`edgeCount`](../sig/GEO_NETWORK.md#val-edgecount) | `t -> int` |
| val | [`edgeGeom`](../sig/GEO_NETWORK.md#val-edgegeom) | `t * int -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}` |
| val | [`edgeIndex`](../sig/GEO_NETWORK.md#val-edgeindex) | `t -> int GeoIndex.t` |
| val | [`edgeInfo`](../sig/GEO_NETWORK.md#val-edgeinfo) | `t * int -> edge_info` |
| val | [`edgeLengthMeters`](../sig/GEO_NETWORK.md#val-edgelengthmeters) | `t * int -> real` |
| val | [`edgeReverse`](../sig/GEO_NETWORK.md#val-edgereverse) | `t * int -> int option` |
| val | [`edgeTravelTimeSec`](../sig/GEO_NETWORK.md#val-edgetraveltimesec) | `t * int -> real` |
| val | [`fromGeoms`](../sig/GEO_NETWORK.md#val-fromgeoms) | `({dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} * edge_attrs) list -> t` |
| val | [`fromGeomsWith`](../sig/GEO_NETWORK.md#val-fromgeomswith) | `build_options -> ({dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} * edge_attrs) list -> t` |
| val | [`fromSegments`](../sig/GEO_NETWORK.md#val-fromsegments) | `{nodes : {m : real option, x : real, y : real, z : real option} vector, segments : segment_spec list, wayRestrictions : way_restriction list} -> t` |
| val | [`graph`](../sig/GEO_NETWORK.md#val-graph) | `t -> GraphCsr.t` |
| val | [`isTurnAllowed`](../sig/GEO_NETWORK.md#val-isturnallowed) | `t * int * int * int -> bool` |
| val | [`maxSpeedMps`](../sig/GEO_NETWORK.md#val-maxspeedmps) | `t -> real` |
| val | [`nearestEdge`](../sig/GEO_NETWORK.md#val-nearestedge) | `t * {m : real option, x : real, y : real, z : real option} -> snap_result option` |
| val | [`nearestEdges`](../sig/GEO_NETWORK.md#val-nearestedges) | `t * {m : real option, x : real, y : real, z : real option} * real -> snap_result list` |
| val | [`nearestNode`](../sig/GEO_NETWORK.md#val-nearestnode) | `t * {m : real option, x : real, y : real, z : real option} -> {coord : {m : real option, x : real, y : real, z : real option}, distMeters : real, node : int} option` |
| val | [`nodeCoord`](../sig/GEO_NETWORK.md#val-nodecoord) | `t * int -> {m : real option, x : real, y : real, z : real option}` |
| val | [`nodeCount`](../sig/GEO_NETWORK.md#val-nodecount) | `t -> int` |
| val | [`nodeIndex`](../sig/GEO_NETWORK.md#val-nodeindex) | `t -> int GeoIndex.t` |
| val | [`resolveSpeedKmh`](../sig/GEO_NETWORK.md#val-resolvespeedkmh) | `build_options * (string * string) list * string option -> real` |
| val | [`restrictionsFrom`](../sig/GEO_NETWORK.md#val-restrictionsfrom) | `t * int -> turn_restriction list` |
| val | [`turnRestrictions`](../sig/GEO_NETWORK.md#val-turnrestrictions) | `t -> turn_restriction list` |

---

<sub>Generated by runedoc from lib/gis/network/geo\_network.sml; do not edit.</sub>
