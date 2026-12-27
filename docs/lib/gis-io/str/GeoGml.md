# structure GeoGml

[Geospatial Format Codecs](../README.md) &rsaquo; Geospatial and GIS &rsaquo; [Structures](../structures.md) &rsaquo; **GeoGml**

|  |  |
| --- | --- |
| Signature | [`GEO_GML`](../sig/GEO_GML.md) |
| Status | required |
| Members | 25 |
| Tests | not listed |
| Source | [lib/gis/io/geo\_gml.sml](../../../../lib/gis/io/geo_gml.sml) |

## Synopsis

```sml
structure GeoGml :> GEO_GML
```

OGC GML 3.2 Simple Features Profile (Level 0/1) XML geometry and
FeatureCollection reader/writer (docs/plans/lib/gis.md, M10).

## Members

What each means is on [`GEO_GML`](../sig/GEO_GML.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`axis_order_mode`](../sig/GEO_GML.md#type-axis_order_mode) | `AuthorityOrder` &#124; `ForceLonLat` |
| type | [`feature_collection`](../sig/GEO_GML.md#type-feature_collection) | `{bounds : {maxX : real, maxY : real, minX : real, minY : real} option, features : {geometry : {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} option, id : string option, props : (string * string) list} list, id : string option, srid : int option}` |
| type | [`parse_options`](../sig/GEO_GML.md#type-parse_options) | `{arcSegments : int, arcTolerance : real option, axisOrder : axis_order_mode, limits : {maxBufferSegments : int, maxCoords : int, maxGridCells : int, maxInputBytes : IntInf.int, maxNestingDepth : int, maxOverlayNodes : int, maxParts : int, maxRings : int}}` |
| datatype | [`srs_format`](../sig/GEO_GML.md#type-srs_format) | `UrnOgc` &#124; `HttpOgc` &#124; `ShortEpsg` |
| type | [`srs_info`](../sig/GEO_GML.md#type-srs_info) | `{crs : Crs.t option, srid : int option, swapAxes : bool}` |
| type | [`write_options`](../sig/GEO_GML.md#type-write_options) | `{axisOrder : axis_order_mode, emitBoundedBy : bool, idPrefix : string, pretty : bool, srsFormat : srs_format, writeXmlDecl : bool}` |
| val | [`defaultParseOptions`](../sig/GEO_GML.md#val-defaultparseoptions) | `parse_options` |
| val | [`defaultWriteOptions`](../sig/GEO_GML.md#val-defaultwriteoptions) | `write_options` |
| val | [`formatSrsName`](../sig/GEO_GML.md#val-formatsrsname) | `srs_format -> int -> string` |
| val | [`geomFromXmlElem`](../sig/GEO_GML.md#val-geomfromxmlelem) | `parse_options -> {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}` |
| val | [`parseFeatureCollection`](../sig/GEO_GML.md#val-parsefeaturecollection) | `string -> feature_collection` |
| val | [`parseFeatureCollectionWith`](../sig/GEO_GML.md#val-parsefeaturecollectionwith) | `parse_options -> string -> feature_collection` |
| val | [`parseFile`](../sig/GEO_GML.md#val-parsefile) | `string -> feature_collection` |
| val | [`parseFileWith`](../sig/GEO_GML.md#val-parsefilewith) | `parse_options -> string -> feature_collection` |
| val | [`parseGeom`](../sig/GEO_GML.md#val-parsegeom) | `string -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}` |
| val | [`parseGeomWith`](../sig/GEO_GML.md#val-parsegeomwith) | `parse_options -> string -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}` |
| val | [`parseSrsName`](../sig/GEO_GML.md#val-parsesrsname) | `string -> srs_info` |
| val | [`toFeatureCollectionString`](../sig/GEO_GML.md#val-tofeaturecollectionstring) | `feature_collection -> string` |
| val | [`toFeatureCollectionStringWith`](../sig/GEO_GML.md#val-tofeaturecollectionstringwith) | `write_options -> feature_collection -> string` |
| val | [`toFeatureCollectionXmlDoc`](../sig/GEO_GML.md#val-tofeaturecollectionxmldoc) | `write_options -> feature_collection -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version}` |
| val | [`toGeomString`](../sig/GEO_GML.md#val-togeomstring) | `{dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> string` |
| val | [`toGeomStringWith`](../sig/GEO_GML.md#val-togeomstringwith) | `write_options -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> string` |
| val | [`toGeomXmlElem`](../sig/GEO_GML.md#val-togeomxmlelem) | `write_options -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}` |
| val | [`writeFile`](../sig/GEO_GML.md#val-writefile) | `string -> feature_collection -> unit` |
| val | [`writeFileWith`](../sig/GEO_GML.md#val-writefilewith) | `write_options -> string -> feature_collection -> unit` |

---

<sub>Generated by runedoc from lib/gis/io/geo\_gml.sml; do not edit.</sub>
