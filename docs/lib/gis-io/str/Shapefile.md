# structure Shapefile

[Geospatial Format Codecs](../README.md) &rsaquo; Geospatial and GIS &rsaquo; [Structures](../structures.md) &rsaquo; **Shapefile**

|  |  |
| --- | --- |
| Signature | [`SHAPEFILE`](../sig/SHAPEFILE.md) |
| Status | required |
| Members | 33 |
| Tests | not listed |
| Source | [lib/gis/io/shapefile.sml](../../../../lib/gis/io/shapefile.sml) |

## Synopsis

```sml
structure Shapefile :> SHAPEFILE
```

ESRI Shapefile (`.shp`, `.shx`, `.dbf`, `.prj`, `.cpg`, and `.shp.zip`)
reader, O(1)-memory streaming iterator, and writer.

## Members

What each means is on [`SHAPEFILE`](../sig/SHAPEFILE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`dataset`](../sig/SHAPEFILE.md#type-dataset) | `{features : feature list, header : header}` |
| type | [`feature`](../sig/SHAPEFILE.md#type-feature) | `{attributes : (string * Dbf.value) list, fid : int, geometry : {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} option, multiPatch : multipatch_part vector option}` |
| type | [`header`](../sig/SHAPEFILE.md#type-header) | `{bounds : shp_bounds, crs : Crs.t option, encoding : Encoding.scheme, fields : {decimals : int, fieldType : Dbf.field_type, length : int, name : string} vector, fileLengthBytes : IntInf.int, recordCount : int option, shapeType : shape_type}` |
| type | [`multipatch_part`](../sig/SHAPEFILE.md#type-multipatch_part) | `{coords : {m : real option, x : real, y : real, z : real option} vector, partType : multipatch_part_type}` |
| datatype | [`multipatch_part_type`](../sig/SHAPEFILE.md#type-multipatch_part_type) | `TriangleStrip` &#124; `TriangleFan` &#124; `OuterRing` &#124; `InnerRing` &#124; `FirstRing` &#124; `Ring` |
| type | [`read_options`](../sig/SHAPEFILE.md#type-read_options) | `{defaultEncoding : Encoding.scheme, includeDeleted : bool, limits : {maxBufferSegments : int, maxCoords : int, maxGridCells : int, maxInputBytes : IntInf.int, maxNestingDepth : int, maxOverlayNodes : int, maxParts : int, maxRings : int}}` |
| type | [`read_sources`](../sig/SHAPEFILE.md#type-read_sources) | `{cpg : string option, dbf : ByteSource.source option, dbt : ByteSource.source option, prj : string option, shp : ByteSource.source, shx : ByteSource.source option}` |
| type | [`reader`](../sig/SHAPEFILE.md#type-reader) | *a type of its own* |
| datatype | [`shape_type`](../sig/SHAPEFILE.md#type-shape_type) | `NullShape` &#124; `PointShape` &#124; `PolyLineShape` &#124; `PolygonShape` &#124; `MultiPointShape` &#124; `PointZShape` &#124; `PolyLineZShape` &#124; `PolygonZShape` &#124; `MultiPointZShape` &#124; `PointMShape` &#124; `PolyLineMShape` &#124; `PolygonMShape` &#124; `MultiPointMShape` &#124; `MultiPatchShape` |
| type | [`shp_bounds`](../sig/SHAPEFILE.md#type-shp_bounds) | `{maxM : real option, maxX : real, maxY : real, maxZ : real option, minM : real option, minX : real, minY : real, minZ : real option}` |
| type | [`write_options`](../sig/SHAPEFILE.md#type-write_options) | `{crs : Crs.t option, encoding : Encoding.scheme, fields : {decimals : int, fieldType : Dbf.field_type, length : int, name : string} vector option, layerName : string, shapeType : shape_type option}` |
| type | [`write_sinks`](../sig/SHAPEFILE.md#type-write_sinks) | `{cpg : (string -> unit) option, dbf : ByteSink.sink option, dbt : ByteSink.sink option, prj : (string -> unit) option, shp : ByteSink.sink, shx : ByteSink.sink option}` |
| val | [`closeReader`](../sig/SHAPEFILE.md#val-closereader) | `reader -> unit` |
| val | [`defaultReadOptions`](../sig/SHAPEFILE.md#val-defaultreadoptions) | `read_options` |
| val | [`defaultWriteOptions`](../sig/SHAPEFILE.md#val-defaultwriteoptions) | `write_options` |
| val | [`foldFeatures`](../sig/SHAPEFILE.md#val-foldfeatures) | `read_options -> read_sources -> (feature * 'a -> 'a) -> 'a -> 'a` |
| val | [`multiPatchToGeoGeom`](../sig/SHAPEFILE.md#val-multipatchtogeogeom) | `multipatch_part vector -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}` |
| val | [`nextFeature`](../sig/SHAPEFILE.md#val-nextfeature) | `reader -> feature option` |
| val | [`openReader`](../sig/SHAPEFILE.md#val-openreader) | `read_options -> read_sources -> reader` |
| val | [`readFeatureAt`](../sig/SHAPEFILE.md#val-readfeatureat) | `reader * int -> feature` |
| val | [`readFile`](../sig/SHAPEFILE.md#val-readfile) | `string -> dataset` |
| val | [`readFileWith`](../sig/SHAPEFILE.md#val-readfilewith) | `read_options -> string -> dataset` |
| val | [`readSources`](../sig/SHAPEFILE.md#val-readsources) | `read_options -> read_sources -> dataset` |
| val | [`readZipBytes`](../sig/SHAPEFILE.md#val-readzipbytes) | `Word8Vector.vector -> dataset` |
| val | [`readZipBytesWith`](../sig/SHAPEFILE.md#val-readzipbyteswith) | `read_options -> Word8Vector.vector -> dataset` |
| val | [`readZipSource`](../sig/SHAPEFILE.md#val-readzipsource) | `read_options -> ByteSource.source -> dataset` |
| val | [`readerHeader`](../sig/SHAPEFILE.md#val-readerheader) | `reader -> header` |
| val | [`shapeTypeCode`](../sig/SHAPEFILE.md#val-shapetypecode) | `shape_type -> int` |
| val | [`shapeTypeFromCode`](../sig/SHAPEFILE.md#val-shapetypefromcode) | `int -> shape_type option` |
| val | [`writeFile`](../sig/SHAPEFILE.md#val-writefile) | `write_options -> string -> feature list -> unit` |
| val | [`writeSinks`](../sig/SHAPEFILE.md#val-writesinks) | `write_options -> write_sinks -> feature list -> unit` |
| val | [`writeZipBytes`](../sig/SHAPEFILE.md#val-writezipbytes) | `write_options -> feature list -> Word8Vector.vector` |
| val | [`writeZipSink`](../sig/SHAPEFILE.md#val-writezipsink) | `write_options -> ByteSink.sink -> feature list -> unit` |

---

<sub>Generated by runedoc from lib/gis/io/shapefile.sml; do not edit.</sub>
