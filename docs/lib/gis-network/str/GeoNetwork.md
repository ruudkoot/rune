# structure GeoNetwork

[Geospatial Network Routing and Map-Matching](../README.md) &rsaquo; Geospatial and GIS &rsaquo; [Structures](../structures.md) &rsaquo; **GeoNetwork**

|  |  |
| --- | --- |
| Signature | [`GEO_NETWORK`](../sig/GEO_NETWORK.md) |
| Status | required |
| Members | 43 |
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
| type | [`snap_result`](../sig/GEO_NETWORK.md#type-snap_result) | `{coord : {m : real option, x : real, y : real, z : real option}, distMeters : real, edge : int, fraction : real, nearestNode : int}` |
| type | [`t`](../sig/GEO_NETWORK.md#type-t) | *a type of its own* |
| type | [`turn_restriction`](../sig/GEO_NETWORK.md#type-turn_restriction) | `{fromEdge : int, kind : restriction_kind, toEdge : int, viaNode : int}` |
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
| val | [`fromOsm`](../sig/GEO_NETWORK.md#val-fromosm) | `{changesets : {closedAt : DateTime.instant option, commentsCount : int option, createdAt : DateTime.instant option, id : IntInf.int, maxLat : real option, maxLon : real option, minLat : real option, minLon : real option, numChanges : int option, openFlag : bool option, tags : (string * string) list, uid : int option, user : string option} list, header : {bbox : {bottom : real, left : real, right : real, top : real} option, optionalFeatures : string list, osmosisReplicationBaseUrl : string option, osmosisReplicationSeqNum : IntInf.int option, osmosisReplicationTimestamp : IntInf.int option, requiredFeatures : string list, source : string option, writingProgram : string option} option, nodes : {id : IntInf.int, info : {changeset : IntInf.int option, timestamp : DateTime.instant option, uid : int option, user : string option, version : int option, visible : bool option} option, lat : real, lon : real, tags : (string * string) list} list, relations : {id : IntInf.int, info : {changeset : IntInf.int option, timestamp : DateTime.instant option, uid : int option, user : string option, version : int option, visible : bool option} option, members : {memberType : Osm.member_type, refId : IntInf.int, role : string} list, tags : (string * string) list} list, ways : {id : IntInf.int, info : {changeset : IntInf.int option, timestamp : DateTime.instant option, uid : int option, user : string option, version : int option, visible : bool option} option, refs : IntInf.int vector, tags : (string * string) list} list} -> t` |
| val | [`fromOsmFile`](../sig/GEO_NETWORK.md#val-fromosmfile) | `Osm.format * string -> t` |
| val | [`fromOsmFileWith`](../sig/GEO_NETWORK.md#val-fromosmfilewith) | `build_options -> Osm.format * string -> t` |
| val | [`fromOsmPbf`](../sig/GEO_NETWORK.md#val-fromosmpbf) | `Word8Vector.vector -> t` |
| val | [`fromOsmPbfWith`](../sig/GEO_NETWORK.md#val-fromosmpbfwith) | `build_options -> Word8Vector.vector -> t` |
| val | [`fromOsmWith`](../sig/GEO_NETWORK.md#val-fromosmwith) | `build_options -> {changesets : {closedAt : DateTime.instant option, commentsCount : int option, createdAt : DateTime.instant option, id : IntInf.int, maxLat : real option, maxLon : real option, minLat : real option, minLon : real option, numChanges : int option, openFlag : bool option, tags : (string * string) list, uid : int option, user : string option} list, header : {bbox : {bottom : real, left : real, right : real, top : real} option, optionalFeatures : string list, osmosisReplicationBaseUrl : string option, osmosisReplicationSeqNum : IntInf.int option, osmosisReplicationTimestamp : IntInf.int option, requiredFeatures : string list, source : string option, writingProgram : string option} option, nodes : {id : IntInf.int, info : {changeset : IntInf.int option, timestamp : DateTime.instant option, uid : int option, user : string option, version : int option, visible : bool option} option, lat : real, lon : real, tags : (string * string) list} list, relations : {id : IntInf.int, info : {changeset : IntInf.int option, timestamp : DateTime.instant option, uid : int option, user : string option, version : int option, visible : bool option} option, members : {memberType : Osm.member_type, refId : IntInf.int, role : string} list, tags : (string * string) list} list, ways : {id : IntInf.int, info : {changeset : IntInf.int option, timestamp : DateTime.instant option, uid : int option, user : string option, version : int option, visible : bool option} option, refs : IntInf.int vector, tags : (string * string) list} list} -> t` |
| val | [`fromOsmXml`](../sig/GEO_NETWORK.md#val-fromosmxml) | `string -> t` |
| val | [`fromOsmXmlWith`](../sig/GEO_NETWORK.md#val-fromosmxmlwith) | `build_options -> string -> t` |
| val | [`graph`](../sig/GEO_NETWORK.md#val-graph) | `t -> GraphCsr.t` |
| val | [`isTurnAllowed`](../sig/GEO_NETWORK.md#val-isturnallowed) | `t * int * int * int -> bool` |
| val | [`maxSpeedMps`](../sig/GEO_NETWORK.md#val-maxspeedmps) | `t -> real` |
| val | [`nearestEdge`](../sig/GEO_NETWORK.md#val-nearestedge) | `t * {m : real option, x : real, y : real, z : real option} -> snap_result option` |
| val | [`nearestEdges`](../sig/GEO_NETWORK.md#val-nearestedges) | `t * {m : real option, x : real, y : real, z : real option} * real -> snap_result list` |
| val | [`nearestNode`](../sig/GEO_NETWORK.md#val-nearestnode) | `t * {m : real option, x : real, y : real, z : real option} -> {coord : {m : real option, x : real, y : real, z : real option}, distMeters : real, node : int} option` |
| val | [`nodeCoord`](../sig/GEO_NETWORK.md#val-nodecoord) | `t * int -> {m : real option, x : real, y : real, z : real option}` |
| val | [`nodeCount`](../sig/GEO_NETWORK.md#val-nodecount) | `t -> int` |
| val | [`nodeIndex`](../sig/GEO_NETWORK.md#val-nodeindex) | `t -> int GeoIndex.t` |
| val | [`restrictionsFrom`](../sig/GEO_NETWORK.md#val-restrictionsfrom) | `t * int -> turn_restriction list` |
| val | [`turnRestrictions`](../sig/GEO_NETWORK.md#val-turnrestrictions) | `t -> turn_restriction list` |

---

<sub>Generated by runedoc from lib/gis/network/geo\_network.sml; do not edit.</sub>
