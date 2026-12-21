# signature FLAT_GEOBUF

[Geospatial Format Codecs](../README.md) &rsaquo; Geospatial and GIS &rsaquo; **FLAT_GEOBUF**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 29 of 29 entries documented |
| Tests | not listed |
| Source | [lib/gis/io/flatgeobuf\_sig.sml](../../../../lib/gis/io/flatgeobuf_sig.sml) |

## Synopsis

```sml
signature FLAT_GEOBUF
structure FlatGeobuf :> FLAT_GEOBUF
```

| Implementation |  | Source |
| --- | --- | --- |
| [`FlatGeobuf`](../str/FlatGeobuf.md) | FlatGeobuf (.fgb) v3 streaming reader, writer, and O(log n + k) packed Hilbert R-tree spatial index query codec (docs/plans/lib/gis.md, M11). | [lib/gis/io/flatgeobuf.sml](../../../../lib/gis/io/flatgeobuf.sml) |

FlatGeobuf (`.fgb`) v3 streaming reader, writer, and O(log n + k) packed
Hilbert R-tree spatial index query codec for `lib/gis/io`.

## Contents

[Whole-buffer and file codecs](#whole-buffer-and-file-codecs) &middot;
[Random-access O(log n + k) spatial query and streaming reader](#random-access-olog-n--k-spatial-query-and-streaming-reader)

## Interface

<pre>
signature FLAT_GEOBUF =
sig
  datatype <a href="#type-geometry_type">geometry_type</a> =
      <a href="#con-unknown">Unknown</a>
    | <a href="#con-point">Point</a>
    | <a href="#con-linestring">LineString</a>
    | <a href="#con-polygon">Polygon</a>
    | <a href="#con-multipoint">MultiPoint</a>
    | <a href="#con-multilinestring">MultiLineString</a>
    | <a href="#con-multipolygon">MultiPolygon</a>
    | <a href="#con-geometrycollection">GeometryCollection</a>
    | <a href="#con-circularstring">CircularString</a>
    | <a href="#con-compoundcurve">CompoundCurve</a>
    | <a href="#con-curvepolygon">CurvePolygon</a>
    | <a href="#con-multicurve">MultiCurve</a>
    | <a href="#con-multisurface">MultiSurface</a>
    | <a href="#con-curve">Curve</a>
    | <a href="#con-surface">Surface</a>
    | <a href="#con-polyhedralsurface">PolyhedralSurface</a>
    | <a href="#con-tin">TIN</a>
    | <a href="#con-triangle">Triangle</a>
  datatype <a href="#type-column_type">column_type</a> =
      <a href="#con-byte">Byte</a>
    | <a href="#con-ubyte">UByte</a>
    | <a href="#con-bool">Bool</a>
    | <a href="#con-short">Short</a>
    | <a href="#con-ushort">UShort</a>
    | <a href="#con-int">Int</a>
    | <a href="#con-uint">UInt</a>
    | <a href="#con-long">Long</a>
    | <a href="#con-ulong">ULong</a>
    | <a href="#con-float">Float</a>
    | <a href="#con-double">Double</a>
    | <a href="#con-string">String</a>
    | <a href="#con-json">Json</a>
    | <a href="#con-datetime">DateTime</a>
    | <a href="#con-binary">Binary</a>
  datatype <a href="#type-prop_value">prop_value</a> =
      <a href="#con-propnull">PropNull</a>
    | <a href="#con-propbyte">PropByte</a> of int
    | <a href="#con-propubyte">PropUByte</a> of int
    | <a href="#con-propbool">PropBool</a> of bool
    | <a href="#con-propshort">PropShort</a> of int
    | <a href="#con-propushort">PropUShort</a> of int
    | <a href="#con-propint">PropInt</a> of Int32.int
    | <a href="#con-propuint">PropUInt</a> of Word32.word
    | <a href="#con-proplong">PropLong</a> of IntInf.int
    | <a href="#con-propulong">PropULong</a> of IntInf.int
    | <a href="#con-propfloat">PropFloat</a> of real
    | <a href="#con-propdouble">PropDouble</a> of real
    | <a href="#con-propstring">PropString</a> of string
    | <a href="#con-propjson">PropJson</a> of string
    | <a href="#con-propdatetime">PropDateTime</a> of string
    | <a href="#con-propbinary">PropBinary</a> of Word8Vector.vector
  type <a href="#type-column">column</a> = {
    <a href="#fld-column.name">name</a> : string,
    <a href="#fld-column.coltype">colType</a> : column_type,
    <a href="#fld-column.title">title</a> : string option,
    <a href="#fld-column.description">description</a> : string option,
    <a href="#fld-column.width">width</a> : int,
    <a href="#fld-column.precision">precision</a> : int,
    <a href="#fld-column.scale">scale</a> : int,
    <a href="#fld-column.nullable">nullable</a> : bool,
    <a href="#fld-column.unique">unique</a> : bool,
    <a href="#fld-column.primarykey">primaryKey</a> : bool,
    <a href="#fld-column.metadata">metadata</a> : string option
  }
  type <a href="#type-crs_info">crs_info</a> = {
    <a href="#fld-crs_info.org">org</a> : string option,
    <a href="#fld-crs_info.code">code</a> : int,
    <a href="#fld-crs_info.name">name</a> : string option,
    <a href="#fld-crs_info.description">description</a> : string option,
    <a href="#fld-crs_info.wkt">wkt</a> : string option,
    <a href="#fld-crs_info.codestring">codeString</a> : string option
  }
  type <a href="#type-header">header</a> = {
    <a href="#fld-header.name">name</a> : string option,
    <a href="#fld-header.envelope">envelope</a> : GeoGeom.bbox option,
    <a href="#fld-header.geometrytype">geometryType</a> : geometry_type,
    <a href="#fld-header.hasz">hasZ</a> : bool,
    <a href="#fld-header.hasm">hasM</a> : bool,
    <a href="#fld-header.hast">hasT</a> : bool,
    <a href="#fld-header.hastm">hasTm</a> : bool,
    <a href="#fld-header.columns">columns</a> : column vector,
    <a href="#fld-header.featurescount">featuresCount</a> : IntInf.int,
    <a href="#fld-header.indexnodesize">indexNodeSize</a> : int,
    <a href="#fld-header.crs">crs</a> : crs_info option,
    <a href="#fld-header.title">title</a> : string option,
    <a href="#fld-header.description">description</a> : string option,
    <a href="#fld-header.metadata">metadata</a> : string option
  }
  type <a href="#type-feature">feature</a> = {
    <a href="#fld-feature.geometry">geometry</a> : GeoGeom.t option,
    <a href="#fld-feature.properties">properties</a> : (string * prop_value) list
  }
  type <a href="#type-read_options">read_options</a> = {
    <a href="#fld-read_options.limits">limits</a> : GisLimits.limits
  }
  type <a href="#type-write_options">write_options</a> = {
    <a href="#fld-write_options.name">name</a> : string option,
    <a href="#fld-write_options.geometrytype">geometryType</a> : geometry_type option,
    <a href="#fld-write_options.indexnodesize">indexNodeSize</a> : int,
    <a href="#fld-write_options.crs">crs</a> : Crs.t option,
    <a href="#fld-write_options.title">title</a> : string option,
    <a href="#fld-write_options.description">description</a> : string option,
    <a href="#fld-write_options.metadata">metadata</a> : string option,
    <a href="#fld-write_options.columns">columns</a> : column vector option
  }
  val <a href="#val-defaultreadoptions">defaultReadOptions</a> : read_options
  val <a href="#val-defaultwriteoptions">defaultWriteOptions</a> : write_options
  val <a href="#val-makecolumn">makeColumn</a> : string * column_type -&gt; column
  val <a href="#val-propvalueequal">propValueEqual</a> : prop_value * prop_value -&gt; bool
  val <a href="#val-encode">encode</a> : write_options -&gt; feature list -&gt; Word8Vector.vector
  val <a href="#val-writetosink">writeToSink</a> : write_options -&gt; ByteSink.sink -&gt; feature list -&gt; unit
  val <a href="#val-writefile">writeFile</a> : write_options -&gt; string -&gt; feature list -&gt; unit
  val <a href="#val-decode">decode</a> : Word8Vector.vector -&gt; header * feature list
  val <a href="#val-decodewith">decodeWith</a> : read_options -&gt; Word8Vector.vector -&gt; header * feature list
  val <a href="#val-readfile">readFile</a> : string -&gt; header * feature list
  val <a href="#val-readfilewith">readFileWith</a> : read_options -&gt; string -&gt; header * feature list
  type <a href="#type-reader">reader</a>
  val <a href="#val-openreader">openReader</a> : read_options -&gt; ByteSource.source -&gt; reader
  val <a href="#val-openfile">openFile</a> : read_options -&gt; string -&gt; reader
  val <a href="#val-readerheader">readerHeader</a> : reader -&gt; header
  val <a href="#val-nextfeature">nextFeature</a> : reader -&gt; feature option
  val <a href="#val-readallfeatures">readAllFeatures</a> : reader -&gt; feature list
  val <a href="#val-querybbox">queryBbox</a> : reader -&gt; GeoGeom.bbox -&gt; feature list
  val <a href="#val-foldbbox">foldBbox</a> : reader -&gt; GeoGeom.bbox -&gt; (feature * 'a -&gt; 'a) -&gt; 'a -&gt; 'a
  val <a href="#val-closereader">closeReader</a> : reader -&gt; unit
end
</pre>

### <a name="type-geometry_type"></a>`geometry_type`

```sml
datatype geometry_type =
    Unknown
  | Point
  | LineString
  | Polygon
  | MultiPoint
  | MultiLineString
  | MultiPolygon
  | GeometryCollection
  | CircularString
  | CompoundCurve
  | CurvePolygon
  | MultiCurve
  | MultiSurface
  | Curve
  | Surface
  | PolyhedralSurface
  | TIN
  | Triangle
```

OGC/FlatGeobuf geometry type discriminator stored in headers and geometries.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-unknown"></a>`Unknown` |  |  |
| <a name="con-point"></a>`Point` |  |  |
| <a name="con-linestring"></a>`LineString` |  |  |
| <a name="con-polygon"></a>`Polygon` |  |  |
| <a name="con-multipoint"></a>`MultiPoint` |  |  |
| <a name="con-multilinestring"></a>`MultiLineString` |  |  |
| <a name="con-multipolygon"></a>`MultiPolygon` |  |  |
| <a name="con-geometrycollection"></a>`GeometryCollection` |  |  |
| <a name="con-circularstring"></a>`CircularString` |  |  |
| <a name="con-compoundcurve"></a>`CompoundCurve` |  |  |
| <a name="con-curvepolygon"></a>`CurvePolygon` |  |  |
| <a name="con-multicurve"></a>`MultiCurve` |  |  |
| <a name="con-multisurface"></a>`MultiSurface` |  |  |
| <a name="con-curve"></a>`Curve` |  |  |
| <a name="con-surface"></a>`Surface` |  |  |
| <a name="con-polyhedralsurface"></a>`PolyhedralSurface` |  |  |
| <a name="con-tin"></a>`TIN` |  |  |
| <a name="con-triangle"></a>`Triangle` |  |  |

### <a name="type-column_type"></a>`column_type`

```sml
datatype column_type =
    Byte
  | UByte
  | Bool
  | Short
  | UShort
  | Int
  | UInt
  | Long
  | ULong
  | Float
  | Double
  | String
  | Json
  | DateTime
  | Binary
```

FlatGeobuf column attribute data types (header.fbs ColumnType).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-byte"></a>`Byte` |  |  |
| <a name="con-ubyte"></a>`UByte` |  |  |
| <a name="con-bool"></a>`Bool` |  |  |
| <a name="con-short"></a>`Short` |  |  |
| <a name="con-ushort"></a>`UShort` |  |  |
| <a name="con-int"></a>`Int` |  |  |
| <a name="con-uint"></a>`UInt` |  |  |
| <a name="con-long"></a>`Long` |  |  |
| <a name="con-ulong"></a>`ULong` |  |  |
| <a name="con-float"></a>`Float` |  |  |
| <a name="con-double"></a>`Double` |  |  |
| <a name="con-string"></a>`String` |  |  |
| <a name="con-json"></a>`Json` |  |  |
| <a name="con-datetime"></a>`DateTime` |  |  |
| <a name="con-binary"></a>`Binary` |  |  |

### <a name="type-prop_value"></a>`prop_value`

```sml
datatype prop_value =
    PropNull
  | PropByte of int
  | PropUByte of int
  | PropBool of bool
  | PropShort of int
  | PropUShort of int
  | PropInt of Int32.int
  | PropUInt of Word32.word
  | PropLong of IntInf.int
  | PropULong of IntInf.int
  | PropFloat of real
  | PropDouble of real
  | PropString of string
  | PropJson of string
  | PropDateTime of string
  | PropBinary of Word8Vector.vector
```

Typed attribute value decoded from or encoded into a FlatGeobuf feature.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-propnull"></a>`PropNull` |  |  |
| <a name="con-propbyte"></a>`PropByte` | `int` |  |
| <a name="con-propubyte"></a>`PropUByte` | `int` |  |
| <a name="con-propbool"></a>`PropBool` | `bool` |  |
| <a name="con-propshort"></a>`PropShort` | `int` |  |
| <a name="con-propushort"></a>`PropUShort` | `int` |  |
| <a name="con-propint"></a>`PropInt` | `Int32.int` |  |
| <a name="con-propuint"></a>`PropUInt` | `Word32.word` |  |
| <a name="con-proplong"></a>`PropLong` | `IntInf.int` |  |
| <a name="con-propulong"></a>`PropULong` | `IntInf.int` |  |
| <a name="con-propfloat"></a>`PropFloat` | `real` |  |
| <a name="con-propdouble"></a>`PropDouble` | `real` |  |
| <a name="con-propstring"></a>`PropString` | `string` |  |
| <a name="con-propjson"></a>`PropJson` | `string` |  |
| <a name="con-propdatetime"></a>`PropDateTime` | `string` |  |
| <a name="con-propbinary"></a>`PropBinary` | `Word8Vector.vector` |  |

### <a name="type-column"></a>`column`

```sml
type column = {
  name : string,
  colType : column_type,
  title : string option,
  description : string option,
  width : int,
  precision : int,
  scale : int,
  nullable : bool,
  unique : bool,
  primaryKey : bool,
  metadata : string option
}
```

Schema descriptor for a single attribute column in a FlatGeobuf header.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-column.name"></a>`name` | `string` |  |
| <a name="fld-column.coltype"></a>`colType` | `column_type` |  |
| <a name="fld-column.title"></a>`title` | `string option` |  |
| <a name="fld-column.description"></a>`description` | `string option` |  |
| <a name="fld-column.width"></a>`width` | `int` |  |
| <a name="fld-column.precision"></a>`precision` | `int` |  |
| <a name="fld-column.scale"></a>`scale` | `int` |  |
| <a name="fld-column.nullable"></a>`nullable` | `bool` |  |
| <a name="fld-column.unique"></a>`unique` | `bool` |  |
| <a name="fld-column.primarykey"></a>`primaryKey` | `bool` |  |
| <a name="fld-column.metadata"></a>`metadata` | `string option` |  |

### <a name="type-crs_info"></a>`crs_info`

```sml
type crs_info = {
  org : string option,
  code : int,
  name : string option,
  description : string option,
  wkt : string option,
  codeString : string option
}
```

Spatial reference metadata embedded in a FlatGeobuf header.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-crs_info.org"></a>`org` | `string option` |  |
| <a name="fld-crs_info.code"></a>`code` | `int` |  |
| <a name="fld-crs_info.name"></a>`name` | `string option` |  |
| <a name="fld-crs_info.description"></a>`description` | `string option` |  |
| <a name="fld-crs_info.wkt"></a>`wkt` | `string option` |  |
| <a name="fld-crs_info.codestring"></a>`codeString` | `string option` |  |

### <a name="type-header"></a>`header`

```sml
type header = {
  name : string option,
  envelope : GeoGeom.bbox option,
  geometryType : geometry_type,
  hasZ : bool,
  hasM : bool,
  hasT : bool,
  hasTm : bool,
  columns : column vector,
  featuresCount : IntInf.int,
  indexNodeSize : int,
  crs : crs_info option,
  title : string option,
  description : string option,
  metadata : string option
}
```

FlatGeobuf file/stream header metadata.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-header.name"></a>`name` | `string option` |  |
| <a name="fld-header.envelope"></a>`envelope` | `GeoGeom.bbox option` |  |
| <a name="fld-header.geometrytype"></a>`geometryType` | `geometry_type` |  |
| <a name="fld-header.hasz"></a>`hasZ` | `bool` |  |
| <a name="fld-header.hasm"></a>`hasM` | `bool` |  |
| <a name="fld-header.hast"></a>`hasT` | `bool` |  |
| <a name="fld-header.hastm"></a>`hasTm` | `bool` |  |
| <a name="fld-header.columns"></a>`columns` | `column vector` |  |
| <a name="fld-header.featurescount"></a>`featuresCount` | `IntInf.int` |  |
| <a name="fld-header.indexnodesize"></a>`indexNodeSize` | `int` |  |
| <a name="fld-header.crs"></a>`crs` | `crs_info option` |  |
| <a name="fld-header.title"></a>`title` | `string option` |  |
| <a name="fld-header.description"></a>`description` | `string option` |  |
| <a name="fld-header.metadata"></a>`metadata` | `string option` |  |

### <a name="type-feature"></a>`feature`

```sml
type feature = {
  geometry : GeoGeom.t option,
  properties : (string * prop_value) list
}
```

A FlatGeobuf feature pairing optional [`GeoGeom.t`](../../gis/sig/GEO_GEOM.md#type-t) with typed column properties.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-feature.geometry"></a>`geometry` | `GeoGeom.t option` |  |
| <a name="fld-feature.properties"></a>`properties` | `(string * prop_value) list` |  |

### <a name="type-read_options"></a>`read_options`

```sml
type read_options = {
  limits : GisLimits.limits
}
```

Options controlling FlatGeobuf decoding and resource caps.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-read_options.limits"></a>`limits` | `GisLimits.limits` |  |

### <a name="type-write_options"></a>`write_options`

```sml
type write_options = {
  name : string option,
  geometryType : geometry_type option,
  indexNodeSize : int,
  crs : Crs.t option,
  title : string option,
  description : string option,
  metadata : string option,
  columns : column vector option
}
```

Options controlling FlatGeobuf encoding, spatial index node size, and schema.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-write_options.name"></a>`name` | `string option` |  |
| <a name="fld-write_options.geometrytype"></a>`geometryType` | `geometry_type option` |  |
| <a name="fld-write_options.indexnodesize"></a>`indexNodeSize` | `int` |  |
| <a name="fld-write_options.crs"></a>`crs` | `Crs.t option` |  |
| <a name="fld-write_options.title"></a>`title` | `string option` |  |
| <a name="fld-write_options.description"></a>`description` | `string option` |  |
| <a name="fld-write_options.metadata"></a>`metadata` | `string option` |  |
| <a name="fld-write_options.columns"></a>`columns` | `column vector option` |  |

### <a name="val-defaultreadoptions"></a>`defaultReadOptions`

```sml
val defaultReadOptions : read_options
```

Default reader options enforcing [`GisLimits.defaults`](../../gis/sig/GIS_LIMITS.md#val-defaults).

**Example** `#maxNestingDepth (#limits FlatGeobuf.defaultReadOptions) = 64`

### <a name="val-defaultwriteoptions"></a>`defaultWriteOptions`

```sml
val defaultWriteOptions : write_options
```

Default writer options enabling packed Hilbert R-tree indexing with `indexNodeSize = 16`.

**Example** `#indexNodeSize FlatGeobuf.defaultWriteOptions = 16`

### <a name="val-makecolumn"></a>`makeColumn`

```sml
val makeColumn : string * column_type -> column
```

`makeColumn (name, colType)` constructs a nullable [`column`](#type-column) descriptor with default widths.

**Example** `#name (FlatGeobuf.makeColumn ("city", FlatGeobuf.String)) = "city"`

### <a name="val-propvalueequal"></a>`propValueEqual`

```sml
val propValueEqual : prop_value * prop_value -> bool
```

`propValueEqual (a, b)` compares two FlatGeobuf property values using [`Real.==`](../../basis/sig/REAL.md#val-op-eq-eq) for floats.

**Example** `FlatGeobuf.propValueEqual (FlatGeobuf.PropDouble 2.5, FlatGeobuf.PropDouble 2.5)`

## Whole-buffer and file codecs

### <a name="val-encode"></a>`encode`

```sml
val encode : write_options -> feature list -> Word8Vector.vector
```

`encode opts features` encodes `features` into a complete FlatGeobuf v3 `.fgb` byte vector.

Builds a packed Hilbert R-tree spatial index when `#indexNodeSize opts > 0`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `InvalidGeometry`.

**Example** `let val f : FlatGeobuf.feature = {geometry = SOME (GeoGeom.point (GeoGeom.xy (1.0, 2.0))), properties = [("name", FlatGeobuf.PropString "A")]} val bytes = FlatGeobuf.encode FlatGeobuf.defaultWriteOptions [f] val (hdr, fs) = FlatGeobuf.decode bytes in IntInf.toInt (#featuresCount hdr) = 1 andalso length fs = 1 end`

### <a name="val-writetosink"></a>`writeToSink`

```sml
val writeToSink : write_options -> ByteSink.sink -> feature list -> unit
```

`writeToSink opts sink features` writes a FlatGeobuf v3 stream directly to [`ByteSink.sink`](../../io/sig/BYTE_SINK.md#type-sink) `sink`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `InvalidGeometry`.

### <a name="val-writefile"></a>`writeFile`

```sml
val writeFile : write_options -> string -> feature list -> unit
```

`writeFile opts path features` atomically writes a FlatGeobuf v3 file to `path`.

### <a name="val-decode"></a>`decode`

```sml
val decode : Word8Vector.vector -> header * feature list
```

`decode bytes` decodes a FlatGeobuf v3 `.fgb` byte vector using [`defaultReadOptions`](#val-defaultreadoptions).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

### <a name="val-decodewith"></a>`decodeWith`

```sml
val decodeWith : read_options -> Word8Vector.vector -> header * feature list
```

`decodeWith opts bytes` decodes a FlatGeobuf v3 `.fgb` byte vector enforcing `opts`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

### <a name="val-readfile"></a>`readFile`

```sml
val readFile : string -> header * feature list
```

`readFile path` reads and decodes a FlatGeobuf file from `path` using [`defaultReadOptions`](#val-defaultreadoptions).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) on malformed input or limit overflow, or [`IO.Io`](../../basis/sig/IO.md#exn-io) on file error.

### <a name="val-readfilewith"></a>`readFileWith`

```sml
val readFileWith : read_options -> string -> header * feature list
```

`readFileWith opts path` reads and decodes `path` enforcing `opts`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) on malformed input or limit overflow, or [`IO.Io`](../../basis/sig/IO.md#exn-io) on file error.

## Random-access O(log n + k) spatial query and streaming reader

### <a name="type-reader"></a>`reader`

```sml
type reader
```

Random-access FlatGeobuf reader over [`ByteSource.source`](../../io/sig/BYTE_SOURCE.md#type-source).

### <a name="val-openreader"></a>`openReader`

```sml
val openReader : read_options -> ByteSource.source -> reader
```

`openReader opts src` parses only the FlatGeobuf magic and Header from `src`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

### <a name="val-openfile"></a>`openFile`

```sml
val openFile : read_options -> string -> reader
```

`openFile opts path` opens a `.fgb` file for O(log n + k) spatial queries and streaming.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) or [`IO.Io`](../../basis/sig/IO.md#exn-io).

### <a name="val-readerheader"></a>`readerHeader`

```sml
val readerHeader : reader -> header
```

`readerHeader r` returns the decoded FlatGeobuf header of `r`.

### <a name="val-nextfeature"></a>`nextFeature`

```sml
val nextFeature : reader -> feature option
```

`nextFeature r` sequentially reads the next feature from `r`, or `NONE` at EOF.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

### <a name="val-readallfeatures"></a>`readAllFeatures`

```sml
val readAllFeatures : reader -> feature list
```

`readAllFeatures r` reads all remaining features from `r`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

### <a name="val-querybbox"></a>`queryBbox`

```sml
val queryBbox : reader -> GeoGeom.bbox -> feature list
```

`queryBbox r bbox` returns all features intersecting `bbox` using O(log n + k) Hilbert R-tree range reads.

Reads only intersecting index nodes and feature byte ranges over [`ByteSource.source`](../../io/sig/BYTE_SOURCE.md#type-source).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError`, `InvalidGeometry`, or `LimitExceeded`.

### <a name="val-foldbbox"></a>`foldBbox`

```sml
val foldBbox : reader -> GeoGeom.bbox -> (feature * 'a -> 'a) -> 'a -> 'a
```

`foldBbox r bbox f init` folds `f` over all features intersecting `bbox` without reading non-matching ranges.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError`, `InvalidGeometry`, or `LimitExceeded`.

### <a name="val-closereader"></a>`closeReader`

```sml
val closeReader : reader -> unit
```

`closeReader r` closes `r` and releases its underlying [`ByteSource.source`](../../io/sig/BYTE_SOURCE.md#type-source) (idempotent).

## See also

`GEO_GEOM`, `GEO_INDEX`, `CRS`, `GIS_LIMITS`

---

<sub>Generated by runedoc from lib/gis/io/flatgeobuf\_sig.sml; do not edit.</sub>
