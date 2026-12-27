# structure Gpx

[Geospatial Format Codecs](../README.md) &rsaquo; Geospatial and GIS &rsaquo; [Structures](../structures.md) &rsaquo; **Gpx**

|  |  |
| --- | --- |
| Signature | [`GPX`](../sig/GPX.md) |
| Status | required |
| Members | 35 |
| Tests | not listed |
| Source | [lib/gis/io/gpx.sml](../../../../lib/gis/io/gpx.sml) |

## Synopsis

```sml
structure Gpx :> GPX
```

GPX 1.0 and 1.1 reader, writer, and GeoGeom converter (docs/plans/lib/gis.md, M10).

## Members

What each means is on [`GPX`](../sig/GPX.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`bounds`](../sig/GPX.md#type-bounds) | `{maxLat : real, maxLon : real, minLat : real, minLon : real}` |
| type | [`copyright`](../sig/GPX.md#type-copyright) | `{author : string, license : string option, year : int option}` |
| type | [`link`](../sig/GPX.md#type-link) | `{href : string, linkType : string option, text : string option}` |
| type | [`metadata`](../sig/GPX.md#type-metadata) | `{author : person option, bounds : bounds option, copyright : copyright option, desc : string option, extensions : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} list, keywords : string option, links : link list, name : string option, time : DateTime.instant option}` |
| type | [`parse_options`](../sig/GPX.md#type-parse_options) | `{limits : {maxBufferSegments : int, maxCoords : int, maxGridCells : int, maxInputBytes : IntInf.int, maxNestingDepth : int, maxOverlayNodes : int, maxParts : int, maxRings : int}}` |
| type | [`person`](../sig/GPX.md#type-person) | `{email : string option, link : link option, name : string option}` |
| type | [`route`](../sig/GPX.md#type-route) | `{cmt : string option, desc : string option, extensions : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} list, links : link list, name : string option, number : int option, points : waypoint list, rteType : string option, src : string option}` |
| type | [`t`](../sig/GPX.md#type-t) | `{creator : string, extensions : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} list, metadata : metadata option, routes : route list, tracks : track list, version : version, waypoints : waypoint list}` |
| type | [`track`](../sig/GPX.md#type-track) | `{cmt : string option, desc : string option, extensions : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} list, links : link list, name : string option, number : int option, segments : track_segment list, src : string option, trkType : string option}` |
| type | [`track_segment`](../sig/GPX.md#type-track_segment) | `{extensions : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} list, points : waypoint list}` |
| datatype | [`version`](../sig/GPX.md#type-version) | `V1_0` &#124; `V1_1` |
| type | [`waypoint`](../sig/GPX.md#type-waypoint) | `{ageOfDgpsData : real option, cmt : string option, desc : string option, dgpsId : int option, ele : real option, extensions : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} list, fix : string option, geoidHeight : real option, hdop : real option, lat : real, links : link list, lon : real, magVar : real option, name : string option, pdop : real option, sat : int option, src : string option, sym : string option, time : DateTime.instant option, vdop : real option, wptType : string option}` |
| type | [`write_options`](../sig/GPX.md#type-write_options) | `{pretty : bool, writeXmlDecl : bool}` |
| val | [`defaultParseOptions`](../sig/GPX.md#val-defaultparseoptions) | `parse_options` |
| val | [`defaultWriteOptions`](../sig/GPX.md#val-defaultwriteoptions) | `write_options` |
| val | [`empty`](../sig/GPX.md#val-empty) | `string -> t` |
| val | [`fromFeatures`](../sig/GPX.md#val-fromfeatures) | `{creator : string} -> {geometry : {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} option, id : string option, props : (string * string) list} list -> t` |
| val | [`fromGeoGeom`](../sig/GPX.md#val-fromgeogeom) | `{creator : string, name : string option} -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> t` |
| val | [`fromXmlDoc`](../sig/GPX.md#val-fromxmldoc) | `parse_options -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} -> t` |
| val | [`makeWaypoint`](../sig/GPX.md#val-makewaypoint) | `real * real -> waypoint` |
| val | [`parse`](../sig/GPX.md#val-parse) | `string -> t` |
| val | [`parseFile`](../sig/GPX.md#val-parsefile) | `string -> t` |
| val | [`parseFileWith`](../sig/GPX.md#val-parsefilewith) | `parse_options -> string -> t` |
| val | [`parseWith`](../sig/GPX.md#val-parsewith) | `parse_options -> string -> t` |
| val | [`routeToGeom`](../sig/GPX.md#val-routetogeom) | `route -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}` |
| val | [`toFeatures`](../sig/GPX.md#val-tofeatures) | `t -> {geometry : {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} option, id : string option, props : (string * string) list} list` |
| val | [`toGeoGeom`](../sig/GPX.md#val-togeogeom) | `t -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}` |
| val | [`toString`](../sig/GPX.md#val-tostring) | `t -> string` |
| val | [`toStringWith`](../sig/GPX.md#val-tostringwith) | `write_options -> t -> string` |
| val | [`toXmlDoc`](../sig/GPX.md#val-toxmldoc) | `write_options -> t -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version}` |
| val | [`trackToGeom`](../sig/GPX.md#val-tracktogeom) | `track -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}` |
| val | [`waypointToCoord`](../sig/GPX.md#val-waypointtocoord) | `waypoint -> {m : real option, x : real, y : real, z : real option}` |
| val | [`waypointToGeom`](../sig/GPX.md#val-waypointtogeom) | `waypoint -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}` |
| val | [`writeFile`](../sig/GPX.md#val-writefile) | `string -> t -> unit` |
| val | [`writeFileWith`](../sig/GPX.md#val-writefilewith) | `write_options -> string -> t -> unit` |

---

<sub>Generated by runedoc from lib/gis/io/gpx.sml; do not edit.</sub>
