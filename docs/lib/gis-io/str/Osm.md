# structure Osm

[Geospatial Format Codecs](../README.md) &rsaquo; Geospatial and GIS &rsaquo; [Structures](../structures.md) &rsaquo; **Osm**

|  |  |
| --- | --- |
| Signature | [`OSM`](../sig/OSM.md) |
| Status | required |
| Members | 48 |
| Tests | not listed |
| Source | [lib/gis/io/osm.sml](../../../../lib/gis/io/osm.sml) |

## Synopsis

```sml
structure Osm :> OSM
```

OpenStreetMap .osm.pbf and .osm XML streaming reader, writer, and geometry
assembler (docs/plans/lib/gis.md, M11).

## Members

What each means is on [`OSM`](../sig/OSM.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`changeset`](../sig/OSM.md#type-changeset) | `{closedAt : DateTime.instant option, commentsCount : int option, createdAt : DateTime.instant option, id : IntInf.int, maxLat : real option, maxLon : real option, minLat : real option, minLon : real option, numChanges : int option, openFlag : bool option, tags : (string * string) list, uid : int option, user : string option}` |
| datatype | [`compression`](../sig/OSM.md#type-compression) | `Raw` &#124; `Zlib` &#124; `Lz4` &#124; `Zstd` |
| type | [`document`](../sig/OSM.md#type-document) | `{changesets : changeset list, header : header option, nodes : node list, relations : relation list, ways : way list}` |
| datatype | [`element`](../sig/OSM.md#type-element) | `NodeElem` &#124; `WayElem` &#124; `RelationElem` &#124; `ChangesetElem` |
| datatype | [`format`](../sig/OSM.md#type-format) | `Pbf` &#124; `OsmXml` |
| type | [`header`](../sig/OSM.md#type-header) | `{bbox : header_bbox option, optionalFeatures : string list, osmosisReplicationBaseUrl : string option, osmosisReplicationSeqNum : IntInf.int option, osmosisReplicationTimestamp : IntInf.int option, requiredFeatures : string list, source : string option, writingProgram : string option}` |
| type | [`header_bbox`](../sig/OSM.md#type-header_bbox) | `{bottom : real, left : real, right : real, top : real}` |
| type | [`info`](../sig/OSM.md#type-info) | `{changeset : IntInf.int option, timestamp : DateTime.instant option, uid : int option, user : string option, version : int option, visible : bool option}` |
| datatype | [`member_type`](../sig/OSM.md#type-member_type) | `NodeMember` &#124; `WayMember` &#124; `RelationMember` |
| type | [`node`](../sig/OSM.md#type-node) | `{id : IntInf.int, info : info option, lat : real, lon : real, tags : (string * string) list}` |
| type | [`pbf_write_options`](../sig/OSM.md#type-pbf_write_options) | `{blockSize : int, compression : compression, dateGranularity : int, granularity : int, useDenseNodes : bool}` |
| type | [`read_options`](../sig/OSM.md#type-read_options) | `{includeInfo : bool, limits : {maxBufferSegments : int, maxCoords : int, maxGridCells : int, maxInputBytes : IntInf.int, maxNestingDepth : int, maxOverlayNodes : int, maxParts : int, maxRings : int}}` |
| type | [`relation`](../sig/OSM.md#type-relation) | `{id : IntInf.int, info : info option, members : relation_member list, tags : (string * string) list}` |
| type | [`relation_member`](../sig/OSM.md#type-relation_member) | `{memberType : member_type, refId : IntInf.int, role : string}` |
| type | [`stream_reader`](../sig/OSM.md#type-stream_reader) | *a type of its own* |
| type | [`stream_writer`](../sig/OSM.md#type-stream_writer) | *a type of its own* |
| type | [`way`](../sig/OSM.md#type-way) | `{id : IntInf.int, info : info option, refs : IntInf.int vector, tags : (string * string) list}` |
| type | [`xml_write_options`](../sig/OSM.md#type-xml_write_options) | `{generator : string, pretty : bool, writeXmlDecl : bool}` |
| val | [`appElements`](../sig/OSM.md#val-appelements) | `{format : format, options : read_options} -> ByteSource.source -> (element -> unit) -> unit` |
| val | [`assembleFeatures`](../sig/OSM.md#val-assemblefeatures) | `document -> {geometry : {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} option, id : string option, props : (string * string) list} list` |
| val | [`closeReader`](../sig/OSM.md#val-closereader) | `stream_reader -> unit` |
| val | [`closeWriter`](../sig/OSM.md#val-closewriter) | `stream_writer -> unit` |
| val | [`decodePbf`](../sig/OSM.md#val-decodepbf) | `Word8Vector.vector -> document` |
| val | [`decodePbfWith`](../sig/OSM.md#val-decodepbfwith) | `read_options -> Word8Vector.vector -> document` |
| val | [`decodeXml`](../sig/OSM.md#val-decodexml) | `string -> document` |
| val | [`decodeXmlWith`](../sig/OSM.md#val-decodexmlwith) | `read_options -> string -> document` |
| val | [`defaultPbfWriteOptions`](../sig/OSM.md#val-defaultpbfwriteoptions) | `pbf_write_options` |
| val | [`defaultReadOptions`](../sig/OSM.md#val-defaultreadoptions) | `read_options` |
| val | [`defaultXmlWriteOptions`](../sig/OSM.md#val-defaultxmlwriteoptions) | `xml_write_options` |
| val | [`empty`](../sig/OSM.md#val-empty) | `document` |
| val | [`encodePbf`](../sig/OSM.md#val-encodepbf) | `document -> Word8Vector.vector` |
| val | [`encodePbfWith`](../sig/OSM.md#val-encodepbfwith) | `pbf_write_options -> document -> Word8Vector.vector` |
| val | [`encodeXml`](../sig/OSM.md#val-encodexml) | `document -> string` |
| val | [`encodeXmlWith`](../sig/OSM.md#val-encodexmlwith) | `xml_write_options -> document -> string` |
| val | [`foldElements`](../sig/OSM.md#val-foldelements) | `{format : format, options : read_options} -> ByteSource.source -> (element * 'a -> 'a) -> 'a -> 'a` |
| val | [`nextElement`](../sig/OSM.md#val-nextelement) | `stream_reader -> element option` |
| val | [`openPbfWriter`](../sig/OSM.md#val-openpbfwriter) | `pbf_write_options -> header option -> ByteSink.sink -> stream_writer` |
| val | [`openReader`](../sig/OSM.md#val-openreader) | `{format : format, options : read_options} -> ByteSource.source -> stream_reader` |
| val | [`openXmlWriter`](../sig/OSM.md#val-openxmlwriter) | `xml_write_options -> header option -> ByteSink.sink -> stream_writer` |
| val | [`readFile`](../sig/OSM.md#val-readfile) | `format -> string -> document` |
| val | [`readFileWith`](../sig/OSM.md#val-readfilewith) | `format * read_options -> string -> document` |
| val | [`readerHeader`](../sig/OSM.md#val-readerheader) | `stream_reader -> header option` |
| val | [`relationToMultiPolygon`](../sig/OSM.md#val-relationtomultipolygon) | `(IntInf.int -> (real * real) option) * (IntInf.int -> way option) -> relation -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} option` |
| val | [`wayToLineString`](../sig/OSM.md#val-waytolinestring) | `(IntInf.int -> (real * real) option) -> way -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} option` |
| val | [`wayToPolygon`](../sig/OSM.md#val-waytopolygon) | `(IntInf.int -> (real * real) option) -> way -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} option` |
| val | [`writeElement`](../sig/OSM.md#val-writeelement) | `stream_writer * element -> unit` |
| val | [`writePbfFile`](../sig/OSM.md#val-writepbffile) | `pbf_write_options -> string -> document -> unit` |
| val | [`writeXmlFile`](../sig/OSM.md#val-writexmlfile) | `xml_write_options -> string -> document -> unit` |

---

<sub>Generated by runedoc from lib/gis/io/osm.sml; do not edit.</sub>
