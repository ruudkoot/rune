# structure GeoNetworkIo

[Geospatial Network I/O](../README.md) &rsaquo; Geospatial and GIS &rsaquo; [Structures](../structures.md) &rsaquo; **GeoNetworkIo**

|  |  |
| --- | --- |
| Signature | [`GEO_NETWORK_IO`](../sig/GEO_NETWORK_IO.md) |
| Status | required |
| Members | 11 |
| Tests | not listed |
| Source | [lib/gis/network/io/geo\_network\_io.sml](../../../../lib/gis/network/io/geo_network_io.sml) |

## Synopsis

```sml
structure GeoNetworkIo :> GEO_NETWORK_IO
```

OpenStreetMap and GeoJSON network adapters for [`GeoNetwork`](../../gis-network/str/GeoNetwork.md) and [`GeoRoute`](../../gis-network/str/GeoRoute.md).

## Members

What each means is on [`GEO_NETWORK_IO`](../sig/GEO_NETWORK_IO.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| val | [`fromGeoJson`](../sig/GEO_NETWORK_IO.md#val-fromgeojson) | `GeoJson.object -> GeoNetwork.t` |
| val | [`fromGeoJsonWith`](../sig/GEO_NETWORK_IO.md#val-fromgeojsonwith) | `{defaultSpeedKmh : real, maxSpeedClampKmh : real, profile : GeoNetwork.access_mode, splitAtIntersections : bool} -> GeoJson.object -> GeoNetwork.t` |
| val | [`fromOsm`](../sig/GEO_NETWORK_IO.md#val-fromosm) | `{changesets : {closedAt : DateTime.instant option, commentsCount : int option, createdAt : DateTime.instant option, id : IntInf.int, maxLat : real option, maxLon : real option, minLat : real option, minLon : real option, numChanges : int option, openFlag : bool option, tags : (string * string) list, uid : int option, user : string option} list, header : {bbox : {bottom : real, left : real, right : real, top : real} option, optionalFeatures : string list, osmosisReplicationBaseUrl : string option, osmosisReplicationSeqNum : IntInf.int option, osmosisReplicationTimestamp : IntInf.int option, requiredFeatures : string list, source : string option, writingProgram : string option} option, nodes : {id : IntInf.int, info : {changeset : IntInf.int option, timestamp : DateTime.instant option, uid : int option, user : string option, version : int option, visible : bool option} option, lat : real, lon : real, tags : (string * string) list} list, relations : {id : IntInf.int, info : {changeset : IntInf.int option, timestamp : DateTime.instant option, uid : int option, user : string option, version : int option, visible : bool option} option, members : {memberType : Osm.member_type, refId : IntInf.int, role : string} list, tags : (string * string) list} list, ways : {id : IntInf.int, info : {changeset : IntInf.int option, timestamp : DateTime.instant option, uid : int option, user : string option, version : int option, visible : bool option} option, refs : IntInf.int vector, tags : (string * string) list} list} -> GeoNetwork.t` |
| val | [`fromOsmFile`](../sig/GEO_NETWORK_IO.md#val-fromosmfile) | `Osm.format * string -> GeoNetwork.t` |
| val | [`fromOsmFileWith`](../sig/GEO_NETWORK_IO.md#val-fromosmfilewith) | `{defaultSpeedKmh : real, maxSpeedClampKmh : real, profile : GeoNetwork.access_mode, splitAtIntersections : bool} -> Osm.format * string -> GeoNetwork.t` |
| val | [`fromOsmPbf`](../sig/GEO_NETWORK_IO.md#val-fromosmpbf) | `Word8Vector.vector -> GeoNetwork.t` |
| val | [`fromOsmPbfWith`](../sig/GEO_NETWORK_IO.md#val-fromosmpbfwith) | `{defaultSpeedKmh : real, maxSpeedClampKmh : real, profile : GeoNetwork.access_mode, splitAtIntersections : bool} -> Word8Vector.vector -> GeoNetwork.t` |
| val | [`fromOsmWith`](../sig/GEO_NETWORK_IO.md#val-fromosmwith) | `{defaultSpeedKmh : real, maxSpeedClampKmh : real, profile : GeoNetwork.access_mode, splitAtIntersections : bool} -> {changesets : {closedAt : DateTime.instant option, commentsCount : int option, createdAt : DateTime.instant option, id : IntInf.int, maxLat : real option, maxLon : real option, minLat : real option, minLon : real option, numChanges : int option, openFlag : bool option, tags : (string * string) list, uid : int option, user : string option} list, header : {bbox : {bottom : real, left : real, right : real, top : real} option, optionalFeatures : string list, osmosisReplicationBaseUrl : string option, osmosisReplicationSeqNum : IntInf.int option, osmosisReplicationTimestamp : IntInf.int option, requiredFeatures : string list, source : string option, writingProgram : string option} option, nodes : {id : IntInf.int, info : {changeset : IntInf.int option, timestamp : DateTime.instant option, uid : int option, user : string option, version : int option, visible : bool option} option, lat : real, lon : real, tags : (string * string) list} list, relations : {id : IntInf.int, info : {changeset : IntInf.int option, timestamp : DateTime.instant option, uid : int option, user : string option, version : int option, visible : bool option} option, members : {memberType : Osm.member_type, refId : IntInf.int, role : string} list, tags : (string * string) list} list, ways : {id : IntInf.int, info : {changeset : IntInf.int option, timestamp : DateTime.instant option, uid : int option, user : string option, version : int option, visible : bool option} option, refs : IntInf.int vector, tags : (string * string) list} list} -> GeoNetwork.t` |
| val | [`fromOsmXml`](../sig/GEO_NETWORK_IO.md#val-fromosmxml) | `string -> GeoNetwork.t` |
| val | [`fromOsmXmlWith`](../sig/GEO_NETWORK_IO.md#val-fromosmxmlwith) | `{defaultSpeedKmh : real, maxSpeedClampKmh : real, profile : GeoNetwork.access_mode, splitAtIntersections : bool} -> string -> GeoNetwork.t` |
| val | [`routeToGeoJson`](../sig/GEO_NETWORK_IO.md#val-routetogeojson) | `{cost : real, distanceMeters : real, durationSec : real, edges : int list, exploredCount : int, geom : {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}, maneuvers : {bearingDeg : real, coord : {m : real option, x : real, y : real, z : real option}, direction : GeoRoute.turn_direction, distanceMeters : real, durationSec : real, instruction : string, roadName : string option} list, nodes : int list} -> GeoJson.object` |

---

<sub>Generated by runedoc from lib/gis/network/io/geo\_network\_io.sml; do not edit.</sub>
