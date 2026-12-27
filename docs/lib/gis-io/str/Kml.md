# structure Kml

[Geospatial Format Codecs](../README.md) &rsaquo; Geospatial and GIS &rsaquo; [Structures](../structures.md) &rsaquo; **Kml**

|  |  |
| --- | --- |
| Signature | [`KML`](../sig/KML.md) |
| Status | required |
| Members | 40 |
| Tests | not listed |
| Source | [lib/gis/io/kml.sml](../../../../lib/gis/io/kml.sml) |

## Synopsis

```sml
structure Kml :> KML
```

OGC KML 2.2 and compressed KMZ reader, writer, and GeoGeom converter (docs/plans/lib/gis.md, M10).

## Members

What each means is on [`KML`](../sig/KML.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`altitude_mode`](../sig/KML.md#type-altitude_mode) | `ClampToGround` &#124; `RelativeToGround` &#124; `Absolute` &#124; `ClampToSeaFloor` &#124; `RelativeToSeaFloor` |
| type | [`data_entry`](../sig/KML.md#type-data_entry) | `{displayName : string option, name : string, value : string}` |
| type | [`extended_data`](../sig/KML.md#type-extended_data) | `{data : data_entry list, schemaData : (string * simple_data list) list}` |
| datatype | [`feature`](../sig/KML.md#type-feature) | `Placemark` &#124; `Folder` &#124; `Document` |
| datatype | [`kml_geom`](../sig/KML.md#type-kml_geom) | `KmlPoint` &#124; `KmlLineString` &#124; `KmlPolygon` &#124; `KmlMultiGeometry` |
| type | [`parse_options`](../sig/KML.md#type-parse_options) | `{limits : {maxBufferSegments : int, maxCoords : int, maxGridCells : int, maxInputBytes : IntInf.int, maxNestingDepth : int, maxOverlayNodes : int, maxParts : int, maxRings : int}}` |
| type | [`placemark`](../sig/KML.md#type-placemark) | `{description : string option, extendedData : extended_data option, geometry : kml_geom option, id : string option, inlineStyle : style option, name : string option, styleUrl : string option, visibility : bool option}` |
| type | [`simple_data`](../sig/KML.md#type-simple_data) | `{name : string, value : string}` |
| type | [`style`](../sig/KML.md#type-style) | `{iconStyle : style_icon option, id : string option, lineStyle : style_line option, polyStyle : style_poly option}` |
| type | [`style_icon`](../sig/KML.md#type-style_icon) | `{color : string option, href : string option, scale : real option}` |
| type | [`style_line`](../sig/KML.md#type-style_line) | `{color : string option, width : real option}` |
| type | [`style_map`](../sig/KML.md#type-style_map) | `{highlightUrl : string option, id : string option, normalUrl : string option}` |
| type | [`style_poly`](../sig/KML.md#type-style_poly) | `{color : string option, fill : bool option, outline : bool option}` |
| type | [`t`](../sig/KML.md#type-t) | `{features : feature list, styleMaps : style_map list, styles : style list}` |
| type | [`write_options`](../sig/KML.md#type-write_options) | `{pretty : bool, writeXmlDecl : bool}` |
| val | [`defaultParseOptions`](../sig/KML.md#val-defaultparseoptions) | `parse_options` |
| val | [`defaultWriteOptions`](../sig/KML.md#val-defaultwriteoptions) | `write_options` |
| val | [`empty`](../sig/KML.md#val-empty) | `t` |
| val | [`fromFeatures`](../sig/KML.md#val-fromfeatures) | `{name : string option} -> {geometry : {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} option, id : string option, props : (string * string) list} list -> t` |
| val | [`fromGeoGeom`](../sig/KML.md#val-fromgeogeom) | `{name : string option} -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> t` |
| val | [`fromKmzBytes`](../sig/KML.md#val-fromkmzbytes) | `Word8Vector.vector -> t` |
| val | [`fromKmzBytesWith`](../sig/KML.md#val-fromkmzbyteswith) | `parse_options -> Word8Vector.vector -> t` |
| val | [`fromKmzFile`](../sig/KML.md#val-fromkmzfile) | `string -> t` |
| val | [`fromKmzFileWith`](../sig/KML.md#val-fromkmzfilewith) | `parse_options -> string -> t` |
| val | [`fromXmlDoc`](../sig/KML.md#val-fromxmldoc) | `parse_options -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} -> t` |
| val | [`geoGeomToKmlGeom`](../sig/KML.md#val-geogeomtokmlgeom) | `{dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> kml_geom` |
| val | [`kmlGeomToGeoGeom`](../sig/KML.md#val-kmlgeomtogeogeom) | `kml_geom -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}` |
| val | [`parse`](../sig/KML.md#val-parse) | `string -> t` |
| val | [`parseFile`](../sig/KML.md#val-parsefile) | `string -> t` |
| val | [`parseFileWith`](../sig/KML.md#val-parsefilewith) | `parse_options -> string -> t` |
| val | [`parseWith`](../sig/KML.md#val-parsewith) | `parse_options -> string -> t` |
| val | [`toFeatures`](../sig/KML.md#val-tofeatures) | `t -> {geometry : {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} option, id : string option, props : (string * string) list} list` |
| val | [`toGeoGeom`](../sig/KML.md#val-togeogeom) | `t -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}` |
| val | [`toKmzBytes`](../sig/KML.md#val-tokmzbytes) | `t -> Word8Vector.vector` |
| val | [`toKmzFile`](../sig/KML.md#val-tokmzfile) | `string -> t -> unit` |
| val | [`toString`](../sig/KML.md#val-tostring) | `t -> string` |
| val | [`toStringWith`](../sig/KML.md#val-tostringwith) | `write_options -> t -> string` |
| val | [`toXmlDoc`](../sig/KML.md#val-toxmldoc) | `write_options -> t -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version}` |
| val | [`writeFile`](../sig/KML.md#val-writefile) | `string -> t -> unit` |
| val | [`writeFileWith`](../sig/KML.md#val-writefilewith) | `write_options -> string -> t -> unit` |

---

<sub>Generated by runedoc from lib/gis/io/kml.sml; do not edit.</sub>
