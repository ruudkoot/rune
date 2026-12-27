# structure GeoJson

[Geospatial Format Codecs](../README.md) &rsaquo; Geospatial and GIS &rsaquo; [Structures](../structures.md) &rsaquo; **GeoJson**

|  |  |
| --- | --- |
| Signature | [`GEO_JSON`](../sig/GEO_JSON.md) |
| Status | required |
| Members | 48 |
| Tests | not listed |
| Source | [lib/gis/io/geojson.sml](../../../../lib/gis/io/geojson.sml) |

## Synopsis

```sml
structure GeoJson :> GEO_JSON
```

RFC 7946 GeoJSON and RFC 8142 GeoJSON Text Sequences / NDJSON streaming codec.

## Members

What each means is on [`GEO_JSON`](../sig/GEO_JSON.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`feature`](../sig/GEO_JSON.md#type-feature) | `{bbox : {maxX : real, maxY : real, minX : real, minY : real} option, foreign : (string * Json.value) list, geometry : {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} option, id : feature_id option, properties : (string * Json.value) list}` |
| type | [`feature_collection`](../sig/GEO_JSON.md#type-feature_collection) | `{bbox : {maxX : real, maxY : real, minX : real, minY : real} option, features : feature list, foreign : (string * Json.value) list}` |
| datatype | [`feature_id`](../sig/GEO_JSON.md#type-feature_id) | `StringId` &#124; `NumberId` |
| datatype | [`object`](../sig/GEO_JSON.md#type-object) | `GeomObject` &#124; `FeatureObject` &#124; `FeatureCollectionObject` |
| type | [`options`](../sig/GEO_JSON.md#type-options) | `{emitBbox : bool, limits : {maxBufferSegments : int, maxCoords : int, maxGridCells : int, maxInputBytes : IntInf.int, maxNestingDepth : int, maxOverlayNodes : int, maxParts : int, maxRings : int}, normalizeWinding : bool, precision : int option, splitAntimeridian : bool}` |
| datatype | [`seq_format`](../sig/GEO_JSON.md#type-seq_format) | `GeoJsonSeq` &#124; `Ndjson` |
| type | [`stream_reader`](../sig/GEO_JSON.md#type-stream_reader) | *a type of its own* |
| type | [`stream_writer`](../sig/GEO_JSON.md#type-stream_writer) | *a type of its own* |
| val | [`appStreamFeatures`](../sig/GEO_JSON.md#val-appstreamfeatures) | `{format : seq_format, options : options} -> ByteSource.source -> (feature -> unit) -> unit` |
| val | [`closeStreamReader`](../sig/GEO_JSON.md#val-closestreamreader) | `stream_reader -> unit` |
| val | [`closeStreamWriter`](../sig/GEO_JSON.md#val-closestreamwriter) | `stream_writer -> unit` |
| val | [`decode`](../sig/GEO_JSON.md#val-decode) | `string -> object` |
| val | [`decodeFeatures`](../sig/GEO_JSON.md#val-decodefeatures) | `string -> feature list` |
| val | [`decodeFeaturesWith`](../sig/GEO_JSON.md#val-decodefeatureswith) | `options -> string -> feature list` |
| val | [`decodeGeom`](../sig/GEO_JSON.md#val-decodegeom) | `string -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}` |
| val | [`decodeGeomWith`](../sig/GEO_JSON.md#val-decodegeomwith) | `options -> string -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}` |
| val | [`decodeNdjson`](../sig/GEO_JSON.md#val-decodendjson) | `string -> feature list` |
| val | [`decodeNdjsonWith`](../sig/GEO_JSON.md#val-decodendjsonwith) | `options -> string -> feature list` |
| val | [`decodeSeq`](../sig/GEO_JSON.md#val-decodeseq) | `string -> feature list` |
| val | [`decodeSeqWith`](../sig/GEO_JSON.md#val-decodeseqwith) | `options -> string -> feature list` |
| val | [`decodeWith`](../sig/GEO_JSON.md#val-decodewith) | `options -> string -> object` |
| val | [`defaultOptions`](../sig/GEO_JSON.md#val-defaultoptions) | `options` |
| val | [`encode`](../sig/GEO_JSON.md#val-encode) | `object -> string` |
| val | [`encodeFeatures`](../sig/GEO_JSON.md#val-encodefeatures) | `feature list -> string` |
| val | [`encodeFeaturesWith`](../sig/GEO_JSON.md#val-encodefeatureswith) | `options -> feature list -> string` |
| val | [`encodeGeom`](../sig/GEO_JSON.md#val-encodegeom) | `{dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> string` |
| val | [`encodeGeomWith`](../sig/GEO_JSON.md#val-encodegeomwith) | `options -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> string` |
| val | [`encodeNdjson`](../sig/GEO_JSON.md#val-encodendjson) | `feature list -> string` |
| val | [`encodeNdjsonWith`](../sig/GEO_JSON.md#val-encodendjsonwith) | `options -> feature list -> string` |
| val | [`encodePretty`](../sig/GEO_JSON.md#val-encodepretty) | `int -> object -> string` |
| val | [`encodeSeq`](../sig/GEO_JSON.md#val-encodeseq) | `feature list -> string` |
| val | [`encodeSeqWith`](../sig/GEO_JSON.md#val-encodeseqwith) | `options -> feature list -> string` |
| val | [`encodeWith`](../sig/GEO_JSON.md#val-encodewith) | `options -> object -> string` |
| val | [`foldStreamFeatures`](../sig/GEO_JSON.md#val-foldstreamfeatures) | `{format : seq_format, options : options} -> ByteSource.source -> (feature * 'a -> 'a) -> 'a -> 'a` |
| val | [`fromGeoGeomFeature`](../sig/GEO_JSON.md#val-fromgeogeomfeature) | `{geometry : {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} option, id : string option, props : (string * string) list} -> feature` |
| val | [`fromJson`](../sig/GEO_JSON.md#val-fromjson) | `options -> Json.value -> object` |
| val | [`geomFromJson`](../sig/GEO_JSON.md#val-geomfromjson) | `options -> Json.value -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}` |
| val | [`geomToJson`](../sig/GEO_JSON.md#val-geomtojson) | `options -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> Json.value` |
| val | [`makeFeature`](../sig/GEO_JSON.md#val-makefeature) | `{dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} option * (string * Json.value) list -> feature` |
| val | [`makeFeatureCollection`](../sig/GEO_JSON.md#val-makefeaturecollection) | `feature list -> feature_collection` |
| val | [`nextFeature`](../sig/GEO_JSON.md#val-nextfeature) | `stream_reader -> feature option` |
| val | [`openFeatureCollectionReader`](../sig/GEO_JSON.md#val-openfeaturecollectionreader) | `options -> ByteSource.source -> stream_reader` |
| val | [`openStreamReader`](../sig/GEO_JSON.md#val-openstreamreader) | `{format : seq_format, options : options} -> ByteSource.source -> stream_reader` |
| val | [`openStreamWriter`](../sig/GEO_JSON.md#val-openstreamwriter) | `{format : seq_format, options : options} -> ByteSink.sink -> stream_writer` |
| val | [`strictRfc7946Options`](../sig/GEO_JSON.md#val-strictrfc7946options) | `options` |
| val | [`toGeoGeomFeature`](../sig/GEO_JSON.md#val-togeogeomfeature) | `feature -> {geometry : {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} option, id : string option, props : (string * string) list}` |
| val | [`toJson`](../sig/GEO_JSON.md#val-tojson) | `options -> object -> Json.value` |
| val | [`writeFeature`](../sig/GEO_JSON.md#val-writefeature) | `stream_writer * feature -> unit` |

---

<sub>Generated by runedoc from lib/gis/io/geojson.sml; do not edit.</sub>
