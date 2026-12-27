# structure FlatGeobuf

[Geospatial Format Codecs](../README.md) &rsaquo; Geospatial and GIS &rsaquo; [Structures](../structures.md) &rsaquo; **FlatGeobuf**

|  |  |
| --- | --- |
| Signature | [`FLAT_GEOBUF`](../sig/FLAT_GEOBUF.md) |
| Status | required |
| Members | 29 |
| Tests | not listed |
| Source | [lib/gis/io/flatgeobuf.sml](../../../../lib/gis/io/flatgeobuf.sml) |

## Synopsis

```sml
structure FlatGeobuf :> FLAT_GEOBUF
```

FlatGeobuf (.fgb) v3 streaming reader, writer, and O(log n + k) packed
Hilbert R-tree spatial index query codec (docs/plans/lib/gis.md, M11).

## Members

What each means is on [`FLAT_GEOBUF`](../sig/FLAT_GEOBUF.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`column`](../sig/FLAT_GEOBUF.md#type-column) | `{colType : column_type, description : string option, metadata : string option, name : string, nullable : bool, precision : int, primaryKey : bool, scale : int, title : string option, unique : bool, width : int}` |
| datatype | [`column_type`](../sig/FLAT_GEOBUF.md#type-column_type) | `Byte` &#124; `UByte` &#124; `Bool` &#124; `Short` &#124; `UShort` &#124; `Int` &#124; `UInt` &#124; `Long` &#124; `ULong` &#124; `Float` &#124; `Double` &#124; `String` &#124; `Json` &#124; `DateTime` &#124; `Binary` |
| type | [`crs_info`](../sig/FLAT_GEOBUF.md#type-crs_info) | `{code : int, codeString : string option, description : string option, name : string option, org : string option, wkt : string option}` |
| type | [`feature`](../sig/FLAT_GEOBUF.md#type-feature) | `{geometry : {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} option, properties : (string * prop_value) list}` |
| datatype | [`geometry_type`](../sig/FLAT_GEOBUF.md#type-geometry_type) | `Unknown` &#124; `Point` &#124; `LineString` &#124; `Polygon` &#124; `MultiPoint` &#124; `MultiLineString` &#124; `MultiPolygon` &#124; `GeometryCollection` &#124; `CircularString` &#124; `CompoundCurve` &#124; `CurvePolygon` &#124; `MultiCurve` &#124; `MultiSurface` &#124; `Curve` &#124; `Surface` &#124; `PolyhedralSurface` &#124; `TIN` &#124; `Triangle` |
| type | [`header`](../sig/FLAT_GEOBUF.md#type-header) | `{columns : column vector, crs : crs_info option, description : string option, envelope : {maxX : real, maxY : real, minX : real, minY : real} option, featuresCount : IntInf.int, geometryType : geometry_type, hasM : bool, hasT : bool, hasTm : bool, hasZ : bool, indexNodeSize : int, metadata : string option, name : string option, title : string option}` |
| datatype | [`prop_value`](../sig/FLAT_GEOBUF.md#type-prop_value) | `PropNull` &#124; `PropByte` &#124; `PropUByte` &#124; `PropBool` &#124; `PropShort` &#124; `PropUShort` &#124; `PropInt` &#124; `PropUInt` &#124; `PropLong` &#124; `PropULong` &#124; `PropFloat` &#124; `PropDouble` &#124; `PropString` &#124; `PropJson` &#124; `PropDateTime` &#124; `PropBinary` |
| type | [`read_options`](../sig/FLAT_GEOBUF.md#type-read_options) | `{limits : {maxBufferSegments : int, maxCoords : int, maxGridCells : int, maxInputBytes : IntInf.int, maxNestingDepth : int, maxOverlayNodes : int, maxParts : int, maxRings : int}}` |
| type | [`reader`](../sig/FLAT_GEOBUF.md#type-reader) | *a type of its own* |
| type | [`write_options`](../sig/FLAT_GEOBUF.md#type-write_options) | `{columns : column vector option, crs : Crs.t option, description : string option, geometryType : geometry_type option, indexNodeSize : int, metadata : string option, name : string option, title : string option}` |
| val | [`closeReader`](../sig/FLAT_GEOBUF.md#val-closereader) | `reader -> unit` |
| val | [`decode`](../sig/FLAT_GEOBUF.md#val-decode) | `Word8Vector.vector -> header * feature list` |
| val | [`decodeWith`](../sig/FLAT_GEOBUF.md#val-decodewith) | `read_options -> Word8Vector.vector -> header * feature list` |
| val | [`defaultReadOptions`](../sig/FLAT_GEOBUF.md#val-defaultreadoptions) | `read_options` |
| val | [`defaultWriteOptions`](../sig/FLAT_GEOBUF.md#val-defaultwriteoptions) | `write_options` |
| val | [`encode`](../sig/FLAT_GEOBUF.md#val-encode) | `write_options -> feature list -> Word8Vector.vector` |
| val | [`foldBbox`](../sig/FLAT_GEOBUF.md#val-foldbbox) | `reader -> {maxX : real, maxY : real, minX : real, minY : real} -> (feature * 'a -> 'a) -> 'a -> 'a` |
| val | [`makeColumn`](../sig/FLAT_GEOBUF.md#val-makecolumn) | `string * column_type -> column` |
| val | [`nextFeature`](../sig/FLAT_GEOBUF.md#val-nextfeature) | `reader -> feature option` |
| val | [`openFile`](../sig/FLAT_GEOBUF.md#val-openfile) | `read_options -> string -> reader` |
| val | [`openReader`](../sig/FLAT_GEOBUF.md#val-openreader) | `read_options -> ByteSource.source -> reader` |
| val | [`propValueEqual`](../sig/FLAT_GEOBUF.md#val-propvalueequal) | `prop_value * prop_value -> bool` |
| val | [`queryBbox`](../sig/FLAT_GEOBUF.md#val-querybbox) | `reader -> {maxX : real, maxY : real, minX : real, minY : real} -> feature list` |
| val | [`readAllFeatures`](../sig/FLAT_GEOBUF.md#val-readallfeatures) | `reader -> feature list` |
| val | [`readFile`](../sig/FLAT_GEOBUF.md#val-readfile) | `string -> header * feature list` |
| val | [`readFileWith`](../sig/FLAT_GEOBUF.md#val-readfilewith) | `read_options -> string -> header * feature list` |
| val | [`readerHeader`](../sig/FLAT_GEOBUF.md#val-readerheader) | `reader -> header` |
| val | [`writeFile`](../sig/FLAT_GEOBUF.md#val-writefile) | `write_options -> string -> feature list -> unit` |
| val | [`writeToSink`](../sig/FLAT_GEOBUF.md#val-writetosink) | `write_options -> ByteSink.sink -> feature list -> unit` |

---

<sub>Generated by runedoc from lib/gis/io/flatgeobuf.sml; do not edit.</sub>
