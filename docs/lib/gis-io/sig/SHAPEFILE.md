# signature SHAPEFILE

[Geospatial Format Codecs](../README.md) &rsaquo; Geospatial and GIS &rsaquo; **SHAPEFILE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 33 of 33 entries documented |
| Tests | not listed |
| Source | [lib/gis/io/shapefile\_sig.sml](../../../../lib/gis/io/shapefile_sig.sml) |

## Synopsis

```sml
signature SHAPEFILE
structure Shapefile :> SHAPEFILE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Shapefile`](../str/Shapefile.md) | ESRI Shapefile (`.shp`, `.shx`, `.dbf`, `.prj`, `.cpg`, and `.shp.zip`) reader, O(1)-memory streaming iterator, and writer. | [lib/gis/io/shapefile.sml](../../../../lib/gis/io/shapefile.sml) |

ESRI Shapefile (`.shp`, `.shx`, `.dbf`, `.prj`, `.cpg`, and `.shp.zip`)
reader, O(1)-memory streaming iterator, and writer.

## Contents

[Shape type helpers](#shape-type-helpers) &middot;
[Whole-dataset reading and writing](#whole-dataset-reading-and-writing) &middot;
[O(1)-memory streaming reader and random-access lookup](#o1-memory-streaming-reader-and-random-access-lookup)

## Interface

<pre>
signature SHAPEFILE =
sig
  datatype <a href="#type-shape_type">shape_type</a> =
      <a href="#con-nullshape">NullShape</a>
    | <a href="#con-pointshape">PointShape</a>
    | <a href="#con-polylineshape">PolyLineShape</a>
    | <a href="#con-polygonshape">PolygonShape</a>
    | <a href="#con-multipointshape">MultiPointShape</a>
    | <a href="#con-pointzshape">PointZShape</a>
    | <a href="#con-polylinezshape">PolyLineZShape</a>
    | <a href="#con-polygonzshape">PolygonZShape</a>
    | <a href="#con-multipointzshape">MultiPointZShape</a>
    | <a href="#con-pointmshape">PointMShape</a>
    | <a href="#con-polylinemshape">PolyLineMShape</a>
    | <a href="#con-polygonmshape">PolygonMShape</a>
    | <a href="#con-multipointmshape">MultiPointMShape</a>
    | <a href="#con-multipatchshape">MultiPatchShape</a>
  datatype <a href="#type-multipatch_part_type">multipatch_part_type</a> =
      <a href="#con-trianglestrip">TriangleStrip</a>
    | <a href="#con-trianglefan">TriangleFan</a>
    | <a href="#con-outerring">OuterRing</a>
    | <a href="#con-innerring">InnerRing</a>
    | <a href="#con-firstring">FirstRing</a>
    | <a href="#con-ring">Ring</a>
  type <a href="#type-multipatch_part">multipatch_part</a> = {
    <a href="#fld-multipatch_part.parttype">partType</a> : multipatch_part_type,
    <a href="#fld-multipatch_part.coords">coords</a> : GeoGeom.coord vector
  }
  type <a href="#type-shp_bounds">shp_bounds</a> = {
    <a href="#fld-shp_bounds.minx">minX</a> : real,
    <a href="#fld-shp_bounds.miny">minY</a> : real,
    <a href="#fld-shp_bounds.maxx">maxX</a> : real,
    <a href="#fld-shp_bounds.maxy">maxY</a> : real,
    <a href="#fld-shp_bounds.minz">minZ</a> : real option,
    <a href="#fld-shp_bounds.maxz">maxZ</a> : real option,
    <a href="#fld-shp_bounds.minm">minM</a> : real option,
    <a href="#fld-shp_bounds.maxm">maxM</a> : real option
  }
  type <a href="#type-header">header</a> = {
    <a href="#fld-header.shapetype">shapeType</a> : shape_type,
    <a href="#fld-header.filelengthbytes">fileLengthBytes</a> : IntInf.int,
    <a href="#fld-header.bounds">bounds</a> : shp_bounds,
    <a href="#fld-header.crs">crs</a> : Crs.t option,
    <a href="#fld-header.fields">fields</a> : Dbf.field_desc vector,
    <a href="#fld-header.encoding">encoding</a> : Encoding.scheme,
    <a href="#fld-header.recordcount">recordCount</a> : int option
  }
  type <a href="#type-feature">feature</a> = {
    <a href="#fld-feature.fid">fid</a> : int,
    <a href="#fld-feature.geometry">geometry</a> : GeoGeom.t option,
    <a href="#fld-feature.multipatch">multiPatch</a> : multipatch_part vector option,
    <a href="#fld-feature.attributes">attributes</a> : (string * Dbf.value) list
  }
  type <a href="#type-dataset">dataset</a> = {
    <a href="#fld-dataset.header">header</a> : header,
    <a href="#fld-dataset.features">features</a> : feature list
  }
  type <a href="#type-read_sources">read_sources</a> = {
    <a href="#fld-read_sources.shp">shp</a> : ByteSource.source,
    <a href="#fld-read_sources.shx">shx</a> : ByteSource.source option,
    <a href="#fld-read_sources.dbf">dbf</a> : ByteSource.source option,
    <a href="#fld-read_sources.prj">prj</a> : string option,
    <a href="#fld-read_sources.cpg">cpg</a> : string option,
    <a href="#fld-read_sources.dbt">dbt</a> : ByteSource.source option
  }
  type <a href="#type-read_options">read_options</a> = {
    <a href="#fld-read_options.limits">limits</a> : GisLimits.limits,
    <a href="#fld-read_options.defaultencoding">defaultEncoding</a> : Encoding.scheme,
    <a href="#fld-read_options.includedeleted">includeDeleted</a> : bool
  }
  type <a href="#type-write_options">write_options</a> = {
    <a href="#fld-write_options.shapetype">shapeType</a> : shape_type option,
    <a href="#fld-write_options.crs">crs</a> : Crs.t option,
    <a href="#fld-write_options.encoding">encoding</a> : Encoding.scheme,
    <a href="#fld-write_options.fields">fields</a> : Dbf.field_desc vector option,
    <a href="#fld-write_options.layername">layerName</a> : string
  }
  type <a href="#type-write_sinks">write_sinks</a> = {
    <a href="#fld-write_sinks.shp">shp</a> : ByteSink.sink,
    <a href="#fld-write_sinks.shx">shx</a> : ByteSink.sink option,
    <a href="#fld-write_sinks.dbf">dbf</a> : ByteSink.sink option,
    <a href="#fld-write_sinks.prj">prj</a> : (string -&gt; unit) option,
    <a href="#fld-write_sinks.cpg">cpg</a> : (string -&gt; unit) option,
    <a href="#fld-write_sinks.dbt">dbt</a> : ByteSink.sink option
  }
  val <a href="#val-defaultreadoptions">defaultReadOptions</a> : read_options
  val <a href="#val-defaultwriteoptions">defaultWriteOptions</a> : write_options
  val <a href="#val-shapetypecode">shapeTypeCode</a> : shape_type -&gt; int
  val <a href="#val-shapetypefromcode">shapeTypeFromCode</a> : int -&gt; shape_type option
  val <a href="#val-multipatchtogeogeom">multiPatchToGeoGeom</a> : multipatch_part vector -&gt; GeoGeom.t
  val <a href="#val-readsources">readSources</a> : read_options -&gt; read_sources -&gt; dataset
  val <a href="#val-readfile">readFile</a> : string -&gt; dataset
  val <a href="#val-readfilewith">readFileWith</a> : read_options -&gt; string -&gt; dataset
  val <a href="#val-readzipbytes">readZipBytes</a> : Word8Vector.vector -&gt; dataset
  val <a href="#val-readzipbyteswith">readZipBytesWith</a> : read_options -&gt; Word8Vector.vector -&gt; dataset
  val <a href="#val-readzipsource">readZipSource</a> : read_options -&gt; ByteSource.source -&gt; dataset
  val <a href="#val-writesinks">writeSinks</a> : write_options -&gt; write_sinks -&gt; feature list -&gt; unit
  val <a href="#val-writefile">writeFile</a> : write_options -&gt; string -&gt; feature list -&gt; unit
  val <a href="#val-writezipbytes">writeZipBytes</a> : write_options -&gt; feature list -&gt; Word8Vector.vector
  val <a href="#val-writezipsink">writeZipSink</a> : write_options -&gt; ByteSink.sink -&gt; feature list -&gt; unit
  type <a href="#type-reader">reader</a>
  val <a href="#val-openreader">openReader</a> : read_options -&gt; read_sources -&gt; reader
  val <a href="#val-readerheader">readerHeader</a> : reader -&gt; header
  val <a href="#val-nextfeature">nextFeature</a> : reader -&gt; feature option
  val <a href="#val-readfeatureat">readFeatureAt</a> : reader * int -&gt; feature
  val <a href="#val-foldfeatures">foldFeatures</a> : read_options -&gt; read_sources -&gt; (feature * 'a -&gt; 'a) -&gt; 'a -&gt; 'a
  val <a href="#val-closereader">closeReader</a> : reader -&gt; unit
end
</pre>

### <a name="type-shape_type"></a>`shape_type`

```sml
datatype shape_type =
    NullShape
  | PointShape
  | PolyLineShape
  | PolygonShape
  | MultiPointShape
  | PointZShape
  | PolyLineZShape
  | PolygonZShape
  | MultiPointZShape
  | PointMShape
  | PolyLineMShape
  | PolygonMShape
  | MultiPointMShape
  | MultiPatchShape
```

ESRI Shapefile shape type identifier.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-nullshape"></a>`NullShape` |  |  |
| <a name="con-pointshape"></a>`PointShape` |  |  |
| <a name="con-polylineshape"></a>`PolyLineShape` |  |  |
| <a name="con-polygonshape"></a>`PolygonShape` |  |  |
| <a name="con-multipointshape"></a>`MultiPointShape` |  |  |
| <a name="con-pointzshape"></a>`PointZShape` |  |  |
| <a name="con-polylinezshape"></a>`PolyLineZShape` |  |  |
| <a name="con-polygonzshape"></a>`PolygonZShape` |  |  |
| <a name="con-multipointzshape"></a>`MultiPointZShape` |  |  |
| <a name="con-pointmshape"></a>`PointMShape` |  |  |
| <a name="con-polylinemshape"></a>`PolyLineMShape` |  |  |
| <a name="con-polygonmshape"></a>`PolygonMShape` |  |  |
| <a name="con-multipointmshape"></a>`MultiPointMShape` |  |  |
| <a name="con-multipatchshape"></a>`MultiPatchShape` |  |  |

### <a name="type-multipatch_part_type"></a>`multipatch_part_type`

```sml
datatype multipatch_part_type =
    TriangleStrip
  | TriangleFan
  | OuterRing
  | InnerRing
  | FirstRing
  | Ring
```

MultiPatch surface part type (`shape_type = MultiPatchShape`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-trianglestrip"></a>`TriangleStrip` |  |  |
| <a name="con-trianglefan"></a>`TriangleFan` |  |  |
| <a name="con-outerring"></a>`OuterRing` |  |  |
| <a name="con-innerring"></a>`InnerRing` |  |  |
| <a name="con-firstring"></a>`FirstRing` |  |  |
| <a name="con-ring"></a>`Ring` |  |  |

### <a name="type-multipatch_part"></a>`multipatch_part`

```sml
type multipatch_part = {
  partType : multipatch_part_type,
  coords : GeoGeom.coord vector
}
```

One typed vertex-sequence part of a [`MultiPatchShape`](#con-multipatchshape) record.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-multipatch_part.parttype"></a>`partType` | `multipatch_part_type` |  |
| <a name="fld-multipatch_part.coords"></a>`coords` | `GeoGeom.coord vector` |  |

### <a name="type-shp_bounds"></a>`shp_bounds`

```sml
type shp_bounds = {
  minX : real,
  minY : real,
  maxX : real,
  maxY : real,
  minZ : real option,
  maxZ : real option,
  minM : real option,
  maxM : real option
}
```

Bounding box header extracted from a `.shp` main file header.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-shp_bounds.minx"></a>`minX` | `real` |  |
| <a name="fld-shp_bounds.miny"></a>`minY` | `real` |  |
| <a name="fld-shp_bounds.maxx"></a>`maxX` | `real` |  |
| <a name="fld-shp_bounds.maxy"></a>`maxY` | `real` |  |
| <a name="fld-shp_bounds.minz"></a>`minZ` | `real option` |  |
| <a name="fld-shp_bounds.maxz"></a>`maxZ` | `real option` |  |
| <a name="fld-shp_bounds.minm"></a>`minM` | `real option` |  |
| <a name="fld-shp_bounds.maxm"></a>`maxM` | `real option` |  |

### <a name="type-header"></a>`header`

```sml
type header = {
  shapeType : shape_type,
  fileLengthBytes : IntInf.int,
  bounds : shp_bounds,
  crs : Crs.t option,
  fields : Dbf.field_desc vector,
  encoding : Encoding.scheme,
  recordCount : int option
}
```

Header metadata of an open or decoded Shapefile dataset.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-header.shapetype"></a>`shapeType` | `shape_type` |  |
| <a name="fld-header.filelengthbytes"></a>`fileLengthBytes` | `IntInf.int` |  |
| <a name="fld-header.bounds"></a>`bounds` | `shp_bounds` |  |
| <a name="fld-header.crs"></a>`crs` | `Crs.t option` |  |
| <a name="fld-header.fields"></a>`fields` | `Dbf.field_desc vector` |  |
| <a name="fld-header.encoding"></a>`encoding` | `Encoding.scheme` |  |
| <a name="fld-header.recordcount"></a>`recordCount` | `int option` |  |

### <a name="type-feature"></a>`feature`

```sml
type feature = {
  fid : int,
  geometry : GeoGeom.t option,
  multiPatch : multipatch_part vector option,
  attributes : (string * Dbf.value) list
}
```

One decoded Shapefile feature combining geometry, optional MultiPatch parts, and DBF attributes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-feature.fid"></a>`fid` | `int` |  |
| <a name="fld-feature.geometry"></a>`geometry` | `GeoGeom.t option` |  |
| <a name="fld-feature.multipatch"></a>`multiPatch` | `multipatch_part vector option` |  |
| <a name="fld-feature.attributes"></a>`attributes` | `(string * Dbf.value) list` |  |

### <a name="type-dataset"></a>`dataset`

```sml
type dataset = {
  header : header,
  features : feature list
}
```

Complete in-memory Shapefile dataset.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dataset.header"></a>`header` | `header` |  |
| <a name="fld-dataset.features"></a>`features` | `feature list` |  |

### <a name="type-read_sources"></a>`read_sources`

```sml
type read_sources = {
  shp : ByteSource.source,
  shx : ByteSource.source option,
  dbf : ByteSource.source option,
  prj : string option,
  cpg : string option,
  dbt : ByteSource.source option
}
```

Input sources for reading a multi-file Shapefile dataset.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-read_sources.shp"></a>`shp` | `ByteSource.source` |  |
| <a name="fld-read_sources.shx"></a>`shx` | `ByteSource.source option` |  |
| <a name="fld-read_sources.dbf"></a>`dbf` | `ByteSource.source option` |  |
| <a name="fld-read_sources.prj"></a>`prj` | `string option` |  |
| <a name="fld-read_sources.cpg"></a>`cpg` | `string option` |  |
| <a name="fld-read_sources.dbt"></a>`dbt` | `ByteSource.source option` |  |

### <a name="type-read_options"></a>`read_options`

```sml
type read_options = {
  limits : GisLimits.limits,
  defaultEncoding : Encoding.scheme,
  includeDeleted : bool
}
```

Options for reading Shapefiles and `.shp.zip` archives.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-read_options.limits"></a>`limits` | `GisLimits.limits` |  |
| <a name="fld-read_options.defaultencoding"></a>`defaultEncoding` | `Encoding.scheme` |  |
| <a name="fld-read_options.includedeleted"></a>`includeDeleted` | `bool` |  |

### <a name="type-write_options"></a>`write_options`

```sml
type write_options = {
  shapeType : shape_type option,
  crs : Crs.t option,
  encoding : Encoding.scheme,
  fields : Dbf.field_desc vector option,
  layerName : string
}
```

Options for writing Shapefiles and `.shp.zip` archives.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-write_options.shapetype"></a>`shapeType` | `shape_type option` |  |
| <a name="fld-write_options.crs"></a>`crs` | `Crs.t option` |  |
| <a name="fld-write_options.encoding"></a>`encoding` | `Encoding.scheme` |  |
| <a name="fld-write_options.fields"></a>`fields` | `Dbf.field_desc vector option` |  |
| <a name="fld-write_options.layername"></a>`layerName` | `string` |  |

### <a name="type-write_sinks"></a>`write_sinks`

```sml
type write_sinks = {
  shp : ByteSink.sink,
  shx : ByteSink.sink option,
  dbf : ByteSink.sink option,
  prj : (string -> unit) option,
  cpg : (string -> unit) option,
  dbt : ByteSink.sink option
}
```

Output sinks for writing a multi-file Shapefile dataset.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-write_sinks.shp"></a>`shp` | `ByteSink.sink` |  |
| <a name="fld-write_sinks.shx"></a>`shx` | `ByteSink.sink option` |  |
| <a name="fld-write_sinks.dbf"></a>`dbf` | `ByteSink.sink option` |  |
| <a name="fld-write_sinks.prj"></a>`prj` | `(string -> unit) option` |  |
| <a name="fld-write_sinks.cpg"></a>`cpg` | `(string -> unit) option` |  |
| <a name="fld-write_sinks.dbt"></a>`dbt` | `ByteSink.sink option` |  |

### <a name="val-defaultreadoptions"></a>`defaultReadOptions`

```sml
val defaultReadOptions : read_options
```

Default read options using [`GisLimits.defaults`](../../gis/sig/GIS_LIMITS.md#val-defaults) and [`Encoding.Windows1252`](../../encoding/sig/ENCODING.md#con-windows1252) fallback.

**Example** `not (#includeDeleted Shapefile.defaultReadOptions)`

### <a name="val-defaultwriteoptions"></a>`defaultWriteOptions`

```sml
val defaultWriteOptions : write_options
```

Default write options inferring `shapeType` and `fields`, using [`Encoding.Utf8`](../../encoding/sig/ENCODING.md#con-utf8).

**Example** `#layerName Shapefile.defaultWriteOptions = "layer"`

## Shape type helpers

### <a name="val-shapetypecode"></a>`shapeTypeCode`

```sml
val shapeTypeCode : shape_type -> int
```

`shapeTypeCode st` returns the ESRI numeric integer code (`0`, `1`, `3`, `5`, `8`, `11`, ..., `31`).

**Example** `Shapefile.shapeTypeCode Shapefile.PolygonShape = 5`

### <a name="val-shapetypefromcode"></a>`shapeTypeFromCode`

```sml
val shapeTypeFromCode : int -> shape_type option
```

`shapeTypeFromCode code` parses an ESRI numeric shape type code, or `NONE` if unknown.

**Example** `Shapefile.shapeTypeFromCode 31 = SOME Shapefile.MultiPatchShape`

### <a name="val-multipatchtogeogeom"></a>`multiPatchToGeoGeom`

```sml
val multiPatchToGeoGeom : multipatch_part vector -> GeoGeom.t
```

`multiPatchToGeoGeom parts` converts MultiPatch parts into a [`GeoGeom.t`](../../gis/sig/GEO_GEOM.md#type-t).

## Whole-dataset reading and writing

### <a name="val-readsources"></a>`readSources`

```sml
val readSources : read_options -> read_sources -> dataset
```

`readSources opts srcs` reads an entire Shapefile dataset from `srcs` under `opts`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError`, `LimitExceeded`, or `InvalidCrs`.

### <a name="val-readfile"></a>`readFile`

```sml
val readFile : string -> dataset
```

`readFile path` reads a Shapefile dataset from disk (`path` with or without `.shp` extension).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

### <a name="val-readfilewith"></a>`readFileWith`

```sml
val readFileWith : read_options -> string -> dataset
```

`readFileWith opts path` reads a Shapefile dataset from disk under explicit `opts`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

### <a name="val-readzipbytes"></a>`readZipBytes`

```sml
val readZipBytes : Word8Vector.vector -> dataset
```

`readZipBytes bytes` reads a `.shp.zip` archive from memory using [`defaultReadOptions`](#val-defaultreadoptions).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

**Example** `let val f = {fid = 1, geometry = SOME (GeoGeom.point (GeoGeom.xy (10.0, 20.0))), multiPatch = NONE, attributes = [("NAME", Dbf.DbfString "A")]} val z = Shapefile.writeZipBytes Shapefile.defaultWriteOptions [f] val ds = Shapefile.readZipBytes z in length (#features ds) = 1 end`

### <a name="val-readzipbyteswith"></a>`readZipBytesWith`

```sml
val readZipBytesWith : read_options -> Word8Vector.vector -> dataset
```

`readZipBytesWith opts bytes` reads a `.shp.zip` archive from memory under `opts`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

### <a name="val-readzipsource"></a>`readZipSource`

```sml
val readZipSource : read_options -> ByteSource.source -> dataset
```

`readZipSource opts src` reads a `.shp.zip` archive from [`ByteSource.source`](../../io/sig/BYTE_SOURCE.md#type-source) `src` under `opts`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

### <a name="val-writesinks"></a>`writeSinks`

```sml
val writeSinks : write_options -> write_sinks -> feature list -> unit
```

`writeSinks opts sinks features` writes `features` across the configured output sinks.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `InvalidGeometry`.

### <a name="val-writefile"></a>`writeFile`

```sml
val writeFile : write_options -> string -> feature list -> unit
```

`writeFile opts path features` writes `.shp`, `.shx`, `.dbf`, and optional `.prj`/`.cpg` files to disk.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `InvalidGeometry`.

### <a name="val-writezipbytes"></a>`writeZipBytes`

```sml
val writeZipBytes : write_options -> feature list -> Word8Vector.vector
```

`writeZipBytes opts features` creates an in-memory `.shp.zip` archive containing `.shp`, `.shx`, `.dbf`, and `.prj`/`.cpg`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `InvalidGeometry`.

### <a name="val-writezipsink"></a>`writeZipSink`

```sml
val writeZipSink : write_options -> ByteSink.sink -> feature list -> unit
```

`writeZipSink opts sink features` writes a `.shp.zip` archive directly to [`ByteSink.sink`](../../io/sig/BYTE_SINK.md#type-sink) `sink`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `InvalidGeometry`.

## O(1)-memory streaming reader and random-access lookup

### <a name="type-reader"></a>`reader`

```sml
type reader
```

Pull-based constant-memory Shapefile feature reader.

### <a name="val-openreader"></a>`openReader`

```sml
val openReader : read_options -> read_sources -> reader
```

`openReader opts srcs` validates `.shp` (and optional `.shx`/`.dbf`/`.prj`/`.cpg`) headers for streaming.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

### <a name="val-readerheader"></a>`readerHeader`

```sml
val readerHeader : reader -> header
```

`readerHeader r` returns the parsed Shapefile header metadata of `r`.

### <a name="val-nextfeature"></a>`nextFeature`

```sml
val nextFeature : reader -> feature option
```

`nextFeature r` reads and decodes the next feature from `r`, or `NONE` at EOF.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

### <a name="val-readfeatureat"></a>`readFeatureAt`

```sml
val readFeatureAt : reader * int -> feature
```

`readFeatureAt (r, index)` uses `.shx` to seek directly to 0-based record `index` and decode it.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` if `.shx` is absent, `index` is out of range, or `r` is closed.

### <a name="val-foldfeatures"></a>`foldFeatures`

```sml
val foldFeatures : read_options -> read_sources -> (feature * 'a -> 'a) -> 'a -> 'a
```

`foldFeatures opts srcs f init` folds `f` left-to-right over every feature in `srcs` in O(1) memory.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

### <a name="val-closereader"></a>`closeReader`

```sml
val closeReader : reader -> unit
```

`closeReader r` marks `r` closed (idempotent).

## See also

[`DBF`](../sig/DBF.md), `GEO_GEOM`, `CRS`, `GIS_LIMITS`

---

<sub>Generated by runedoc from lib/gis/io/shapefile\_sig.sml; do not edit.</sub>
