# signature SPATIA_LITE

[Geospatial SQLite Containers and PROJ Database](../README.md) &rsaquo; Geospatial and GIS &rsaquo; **SPATIA_LITE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 26 of 26 entries documented |
| Tests | not listed |
| Source | [lib/gis/sqlite/spatialite\_sig.sml](../../../../lib/gis/sqlite/spatialite_sig.sml) |

## Synopsis

```sml
signature SPATIA_LITE
structure SpatiaLite :> SPATIA_LITE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SpatiaLite`](../str/SpatiaLite.md) | SpatiaLite binary geometry BLOB codec and idx\_\* SqliteRtree spatial query interop built over lib/sqlite and lib/gis (docs/plans/lib/gis.md, M12). | [lib/gis/sqlite/spatialite.sml](../../../../lib/gis/sqlite/spatialite.sml) |

SpatiaLite binary geometry BLOB codec and `idx_*` [`SqliteRtree`](../../sqlite/str/SqliteRtree.md) spatial
query interop built over `lib/sqlite` and `lib/gis`.

## Contents

[SpatiaLite binary geometry BLOB codec](#spatialite-binary-geometry-blob-codec) &middot;
[Database lifecycle and metadata](#database-lifecycle-and-metadata)

## Interface

<pre>
signature SPATIA_LITE =
sig
  type <a href="#type-t">t</a>
  type <a href="#type-decoded_blob">decoded_blob</a> = {
    <a href="#fld-decoded_blob.srid">srid</a> : int,
    <a href="#fld-decoded_blob.mbr">mbr</a> : GeoGeom.bbox,
    <a href="#fld-decoded_blob.compressed">compressed</a> : bool,
    <a href="#fld-decoded_blob.geom">geom</a> : GeoGeom.t
  }
  type <a href="#type-geometry_column">geometry_column</a> = {
    <a href="#fld-geometry_column.tablename">tableName</a> : string,
    <a href="#fld-geometry_column.columnname">columnName</a> : string,
    <a href="#fld-geometry_column.geometrytype">geometryType</a> : int,
    <a href="#fld-geometry_column.coorddim">coordDim</a> : GeoGeom.dim,
    <a href="#fld-geometry_column.srid">srid</a> : int,
    <a href="#fld-geometry_column.spatialindexenabled">spatialIndexEnabled</a> : int
  }
  type <a href="#type-row">row</a> = {
    <a href="#fld-row.pkid">pkid</a> : Int64.int,
    <a href="#fld-row.geometry">geometry</a> : GeoGeom.t option,
    <a href="#fld-row.properties">properties</a> : (string * SqliteValue.value) list
  }
  val <a href="#val-isspatialiteblob">isSpatiaLiteBlob</a> : Word8Vector.vector -&gt; bool
  val <a href="#val-iscompressedblob">isCompressedBlob</a> : Word8Vector.vector -&gt; bool
  val <a href="#val-decodeblob">decodeBlob</a> : Word8Vector.vector -&gt; GeoGeom.t
  val <a href="#val-decodeblobwith">decodeBlobWith</a> : GisLimits.limits -&gt; Word8Vector.vector -&gt; decoded_blob
  val <a href="#val-encodeblob">encodeBlob</a> : Binary.order -&gt; GeoGeom.t -&gt; Word8Vector.vector
  val <a href="#val-openfile">openFile</a> : string -&gt; t
  val <a href="#val-openfilereadonly">openFileReadOnly</a> : string -&gt; t
  val <a href="#val-openwithlimits">openWithLimits</a> : GisLimits.limits -&gt; {<a href="#fld-openwithlimits.path">path</a> : string, <a href="#fld-openwithlimits.readonly">readOnly</a> : bool} -&gt; t
  val <a href="#val-openmemory">openMemory</a> : unit -&gt; t
  val <a href="#val-fromdb">fromDb</a> : Sqlite.db -&gt; t
  val <a href="#val-fromdbwithlimits">fromDbWithLimits</a> : GisLimits.limits -&gt; Sqlite.db -&gt; t
  val <a href="#val-db">db</a> : t -&gt; Sqlite.db
  val <a href="#val-limits">limits</a> : t -&gt; GisLimits.limits
  val <a href="#val-close">close</a> : t -&gt; unit
  val <a href="#val-withfile">withFile</a> : string -&gt; (t -&gt; 'a) -&gt; 'a
  val <a href="#val-initmetadata">initMetadata</a> : t -&gt; unit
  val <a href="#val-registergeometrycolumn">registerGeometryColumn</a> : t * {
    <a href="#fld-registergeometrycolumn.tablename">tableName</a> : string,
    <a href="#fld-registergeometrycolumn.columnname">columnName</a> : string,
    <a href="#fld-registergeometrycolumn.geometrytype">geometryType</a> : int,
    <a href="#fld-registergeometrycolumn.coorddim">coordDim</a> : GeoGeom.dim,
    <a href="#fld-registergeometrycolumn.srid">srid</a> : int,
    <a href="#fld-registergeometrycolumn.creatertree">createRtree</a> : bool
  } -&gt; unit
  val <a href="#val-listgeometrycolumns">listGeometryColumns</a> : t -&gt; geometry_column list
  val <a href="#val-hasspatialindex">hasSpatialIndex</a> : t * string * string -&gt; bool
  val <a href="#val-rebuildspatialindex">rebuildSpatialIndex</a> : t * {
    <a href="#fld-rebuildspatialindex.tablename">tableName</a> : string,
    <a href="#fld-rebuildspatialindex.pkcolumn">pkColumn</a> : string,
    <a href="#fld-rebuildspatialindex.geomcolumn">geomColumn</a> : string
  } -&gt; unit
  val <a href="#val-querybbox">queryBbox</a> : t * {
    <a href="#fld-querybbox.tablename">tableName</a> : string,
    <a href="#fld-querybbox.pkcolumn">pkColumn</a> : string,
    <a href="#fld-querybbox.geomcolumn">geomColumn</a> : string,
    <a href="#fld-querybbox.bbox">bbox</a> : GeoGeom.bbox
  } -&gt; row list
  val <a href="#val-queryall">queryAll</a> : t * {
    <a href="#fld-queryall.tablename">tableName</a> : string,
    <a href="#fld-queryall.pkcolumn">pkColumn</a> : string,
    <a href="#fld-queryall.geomcolumn">geomColumn</a> : string
  } -&gt; row list
end
</pre>

### <a name="type-t"></a>`t`

```sml
type t
```

An open SpatiaLite-compatible SQLite connection handle.

### <a name="type-decoded_blob"></a>`decoded_blob`

```sml
type decoded_blob = {
  srid : int,
  mbr : GeoGeom.bbox,
  compressed : bool,
  geom : GeoGeom.t
}
```

Decoded SpatiaLite binary geometry BLOB with header MBR and SRID metadata.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decoded_blob.srid"></a>`srid` | `int` |  |
| <a name="fld-decoded_blob.mbr"></a>`mbr` | `GeoGeom.bbox` |  |
| <a name="fld-decoded_blob.compressed"></a>`compressed` | `bool` |  |
| <a name="fld-decoded_blob.geom"></a>`geom` | `GeoGeom.t` |  |

### <a name="type-geometry_column"></a>`geometry_column`

```sml
type geometry_column = {
  tableName : string,
  columnName : string,
  geometryType : int,
  coordDim : GeoGeom.dim,
  srid : int,
  spatialIndexEnabled : int
}
```

Entry from the SpatiaLite `geometry_columns` metadata table.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-geometry_column.tablename"></a>`tableName` | `string` |  |
| <a name="fld-geometry_column.columnname"></a>`columnName` | `string` |  |
| <a name="fld-geometry_column.geometrytype"></a>`geometryType` | `int` |  |
| <a name="fld-geometry_column.coorddim"></a>`coordDim` | `GeoGeom.dim` |  |
| <a name="fld-geometry_column.srid"></a>`srid` | `int` |  |
| <a name="fld-geometry_column.spatialindexenabled"></a>`spatialIndexEnabled` | `int` |  |

### <a name="type-row"></a>`row`

```sml
type row = {
  pkid : Int64.int,
  geometry : GeoGeom.t option,
  properties : (string * SqliteValue.value) list
}
```

Feature row decoded from a SpatiaLite spatial table.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-row.pkid"></a>`pkid` | `Int64.int` |  |
| <a name="fld-row.geometry"></a>`geometry` | `GeoGeom.t option` |  |
| <a name="fld-row.properties"></a>`properties` | `(string * SqliteValue.value) list` |  |

## SpatiaLite binary geometry BLOB codec

### <a name="val-isspatialiteblob"></a>`isSpatiaLiteBlob`

```sml
val isSpatiaLiteBlob : Word8Vector.vector -> bool
```

`isSpatiaLiteBlob bytes` returns `true` iff `bytes` carries SpatiaLite's `0x00`/`0x7C`/`0xFE` framing.

**Example** `SpatiaLite.isSpatiaLiteBlob (SpatiaLite.encodeBlob Binary.LittleEndian (GeoGeom.point (GeoGeom.xy (1.0, 2.0))))`

### <a name="val-iscompressedblob"></a>`isCompressedBlob`

```sml
val isCompressedBlob : Word8Vector.vector -> bool
```

`isCompressedBlob bytes` returns `true` if `bytes` has a SpatiaLite header whose geometry type has the compressed flag set.

**Example** `not (SpatiaLite.isCompressedBlob (SpatiaLite.encodeBlob Binary.LittleEndian (GeoGeom.point (GeoGeom.xy (1.0, 2.0)))))`

### <a name="val-decodeblob"></a>`decodeBlob`

```sml
val decodeBlob : Word8Vector.vector -> GeoGeom.t
```

`decodeBlob bytes` decodes an uncompressed SpatiaLite binary geometry BLOB using [`GisLimits.defaults`](../../gis/sig/GIS_LIMITS.md#val-defaults).

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) on malformed framing, compressed blobs, truncation, or exceeded limits.

**Example** `GeoGeom.geomTypeName (SpatiaLite.decodeBlob (SpatiaLite.encodeBlob Binary.LittleEndian (GeoGeom.point (GeoGeom.xy (3.0, 4.0))))) = "Point"`

### <a name="val-decodeblobwith"></a>`decodeBlobWith`

```sml
val decodeBlobWith : GisLimits.limits -> Word8Vector.vector -> decoded_blob
```

`decodeBlobWith lim bytes` decodes a SpatiaLite binary geometry BLOB under explicit resource limits `lim`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) on malformed framing, compressed blobs, truncation, or exceeded limits.

### <a name="val-encodeblob"></a>`encodeBlob`

```sml
val encodeBlob : Binary.order -> GeoGeom.t -> Word8Vector.vector
```

`encodeBlob order g` encodes `g` as an uncompressed SpatiaLite binary geometry BLOB in byte order `order`.

**Example** `Word8Vector.sub (SpatiaLite.encodeBlob Binary.LittleEndian (GeoGeom.point (GeoGeom.xy (1.0, 2.0))), 0) = 0wx00`

## Database lifecycle and metadata

### <a name="val-openfile"></a>`openFile`

```sml
val openFile : string -> t
```

`openFile path` opens an existing SpatiaLite SQLite database at `path` for reading and writing.

**Raises** [`Sqlite.SqliteError`](../../sqlite/sig/SQLITE.md#exn-sqliteerror) on open errors.

### <a name="val-openfilereadonly"></a>`openFileReadOnly`

```sml
val openFileReadOnly : string -> t
```

`openFileReadOnly path` opens an existing SpatiaLite SQLite database at `path` in read-only mode.

**Raises** [`Sqlite.SqliteError`](../../sqlite/sig/SQLITE.md#exn-sqliteerror) on open errors.

### <a name="val-openwithlimits"></a>`openWithLimits`

```sml
val openWithLimits : GisLimits.limits -> {path : string, readOnly : bool} -> t
```

`openWithLimits lim {path, readOnly}` opens an existing SpatiaLite database under explicit `lim`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) or [`Sqlite.SqliteError`](../../sqlite/sig/SQLITE.md#exn-sqliteerror) on invalid limits or open errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-openwithlimits.path"></a>`path` | `string` |  |
| <a name="fld-openwithlimits.readonly"></a>`readOnly` | `bool` |  |

### <a name="val-openmemory"></a>`openMemory`

```sml
val openMemory : unit -> t
```

`openMemory ()` creates an in-memory SpatiaLite-compatible database with `spatial_ref_sys` and `geometry_columns`.

**Example** `let val s = SpatiaLite.openMemory () val cols = SpatiaLite.listGeometryColumns s in SpatiaLite.close s; null cols end`

### <a name="val-fromdb"></a>`fromDb`

```sml
val fromDb : Sqlite.db -> t
```

`fromDb conn` wraps an existing [`Sqlite.db`](../../sqlite/sig/SQLITE.md#type-db) handle as a SpatiaLite handle.

### <a name="val-fromdbwithlimits"></a>`fromDbWithLimits`

```sml
val fromDbWithLimits : GisLimits.limits -> Sqlite.db -> t
```

`fromDbWithLimits lim conn` wraps `conn` as a SpatiaLite handle under explicit `lim`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) on invalid limits.

### <a name="val-db"></a>`db`

```sml
val db : t -> Sqlite.db
```

`db sp` returns the underlying [`Sqlite.db`](../../sqlite/sig/SQLITE.md#type-db) handle.

### <a name="val-limits"></a>`limits`

```sml
val limits : t -> GisLimits.limits
```

`limits sp` returns the [`GisLimits.limits`](../../gis/sig/GIS_LIMITS.md#type-limits) configured on `sp`.

### <a name="val-close"></a>`close`

```sml
val close : t -> unit
```

`close sp` closes the underlying SQLite connection if owned by this handle.

### <a name="val-withfile"></a>`withFile`

```sml
val withFile : string -> (t -> 'a) -> 'a
```

`withFile path f` opens `path`, runs `f sp`, and closes `sp` on exit.

### <a name="val-initmetadata"></a>`initMetadata`

```sml
val initMetadata : t -> unit
```

`initMetadata sp` ensures `spatial_ref_sys` and `geometry_columns` metadata tables exist on `sp`.

### <a name="val-registergeometrycolumn"></a>`registerGeometryColumn`

```sml
val registerGeometryColumn : t * {
  tableName : string,
  columnName : string,
  geometryType : int,
  coordDim : GeoGeom.dim,
  srid : int,
  createRtree : bool
} -> unit
```

`registerGeometryColumn (sp, spec)` registers a geometry column and optionally creates its `idx_*` R-tree table.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) or [`Sqlite.SqliteError`](../../sqlite/sig/SQLITE.md#exn-sqliteerror) on invalid identifiers or SQL errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-registergeometrycolumn.tablename"></a>`tableName` | `string` |  |
| <a name="fld-registergeometrycolumn.columnname"></a>`columnName` | `string` |  |
| <a name="fld-registergeometrycolumn.geometrytype"></a>`geometryType` | `int` |  |
| <a name="fld-registergeometrycolumn.coorddim"></a>`coordDim` | `GeoGeom.dim` |  |
| <a name="fld-registergeometrycolumn.srid"></a>`srid` | `int` |  |
| <a name="fld-registergeometrycolumn.creatertree"></a>`createRtree` | `bool` |  |

### <a name="val-listgeometrycolumns"></a>`listGeometryColumns`

```sml
val listGeometryColumns : t -> geometry_column list
```

`listGeometryColumns sp` returns all registered geometry columns from `geometry_columns`.

### <a name="val-hasspatialindex"></a>`hasSpatialIndex`

```sml
val hasSpatialIndex : t * string * string -> bool
```

`hasSpatialIndex (sp, tableName, geomColumn)` returns `true` iff `idx_<table>_<geom>` exists.

### <a name="val-rebuildspatialindex"></a>`rebuildSpatialIndex`

```sml
val rebuildSpatialIndex : t * {
  tableName : string,
  pkColumn : string,
  geomColumn : string
} -> unit
```

`rebuildSpatialIndex (sp, spec)` creates/repopulates the `idx_<table>_<geom>` [`SqliteRtree`](../../sqlite/str/SqliteRtree.md) from table rows.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) or [`Sqlite.SqliteError`](../../sqlite/sig/SQLITE.md#exn-sqliteerror) on invalid blobs or SQL errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rebuildspatialindex.tablename"></a>`tableName` | `string` |  |
| <a name="fld-rebuildspatialindex.pkcolumn"></a>`pkColumn` | `string` |  |
| <a name="fld-rebuildspatialindex.geomcolumn"></a>`geomColumn` | `string` |  |

### <a name="val-querybbox"></a>`queryBbox`

```sml
val queryBbox : t * {
  tableName : string,
  pkColumn : string,
  geomColumn : string,
  bbox : GeoGeom.bbox
} -> row list
```

`queryBbox (sp, spec)` queries rows intersecting `bbox`, accelerating via `idx_<table>_<geom>` when present.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) or [`Sqlite.SqliteError`](../../sqlite/sig/SQLITE.md#exn-sqliteerror) on invalid blobs, limits, or SQL errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-querybbox.tablename"></a>`tableName` | `string` |  |
| <a name="fld-querybbox.pkcolumn"></a>`pkColumn` | `string` |  |
| <a name="fld-querybbox.geomcolumn"></a>`geomColumn` | `string` |  |
| <a name="fld-querybbox.bbox"></a>`bbox` | `GeoGeom.bbox` |  |

### <a name="val-queryall"></a>`queryAll`

```sml
val queryAll : t * {
  tableName : string,
  pkColumn : string,
  geomColumn : string
} -> row list
```

`queryAll (sp, spec)` reads and decodes all rows from `tableName`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) or [`Sqlite.SqliteError`](../../sqlite/sig/SQLITE.md#exn-sqliteerror) on invalid blobs, limits, or SQL errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-queryall.tablename"></a>`tableName` | `string` |  |
| <a name="fld-queryall.pkcolumn"></a>`pkColumn` | `string` |  |
| <a name="fld-queryall.geomcolumn"></a>`geomColumn` | `string` |  |

## See also

[`GEO_PACKAGE`](../sig/GEO_PACKAGE.md), `WKB`, `GEO_GEOM`

---

<sub>Generated by runedoc from lib/gis/sqlite/spatialite\_sig.sml; do not edit.</sub>
