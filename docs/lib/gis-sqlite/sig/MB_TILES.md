# signature MB_TILES

[Geospatial SQLite Containers and PROJ Database](../README.md) &rsaquo; Geospatial and GIS &rsaquo; **MB_TILES**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 37 of 37 entries documented |
| Tests | not listed |
| Source | [lib/gis/sqlite/mbtiles\_sig.sml](../../../../lib/gis/sqlite/mbtiles_sig.sml) |

## Synopsis

```sml
signature MB_TILES
structure MbTiles :> MB_TILES
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MbTiles`](../str/MbTiles.md) | MBTiles 1.3 SQLite tile archive reader and writer built over lib/sqlite and lib/gis (docs/plans/lib/gis.md, M12). | [lib/gis/sqlite/mbtiles.sml](../../../../lib/gis/sqlite/mbtiles.sml) |

MBTiles 1.3 SQLite tile archive reader and writer supporting vector (`pbf`)
and raster (`png`/`jpg`/`webp`) tiles, TMS row-flipping, and TileJSON metadata.

## Contents

[Constants and lifecycle](#constants-and-lifecycle) &middot;
[Metadata](#metadata) &middot;
[Tiles (TMS and XYZ coordinates)](#tiles-tms-and-xyz-coordinates)

## Interface

<pre>
signature MB_TILES =
sig
  type <a href="#type-t">t</a>
  datatype <a href="#type-tile_format">tile_format</a> =
      <a href="#con-formatpbf">FormatPbf</a>
    | <a href="#con-formatpng">FormatPng</a>
    | <a href="#con-formatjpg">FormatJpg</a>
    | <a href="#con-formatwebp">FormatWebp</a>
    | <a href="#con-formatother">FormatOther</a> of string
  datatype <a href="#type-layer_type">layer_type</a> =
      <a href="#con-layeroverlay">LayerOverlay</a>
    | <a href="#con-layerbaselayer">LayerBaselayer</a>
  type <a href="#type-center">center</a> = {
    <a href="#fld-center.lon">lon</a> : real,
    <a href="#fld-center.lat">lat</a> : real,
    <a href="#fld-center.zoom">zoom</a> : int
  }
  type <a href="#type-metadata">metadata</a> = {
    <a href="#fld-metadata.name">name</a> : string option,
    <a href="#fld-metadata.format">format</a> : tile_format option,
    <a href="#fld-metadata.bounds">bounds</a> : GeoGeom.bbox option,
    <a href="#fld-metadata.center">center</a> : center option,
    <a href="#fld-metadata.minzoom">minzoom</a> : int option,
    <a href="#fld-metadata.maxzoom">maxzoom</a> : int option,
    <a href="#fld-metadata.attribution">attribution</a> : string option,
    <a href="#fld-metadata.description">description</a> : string option,
    <a href="#fld-metadata.layertype">layerType</a> : layer_type option,
    <a href="#fld-metadata.version">version</a> : string option,
    <a href="#fld-metadata.tilejson">tileJson</a> : Json.value option,
    <a href="#fld-metadata.extra">extra</a> : (string * string) list
  }
  val <a href="#val-applicationid">applicationId</a> : int
  val <a href="#val-emptymetadata">emptyMetadata</a> : metadata
  val <a href="#val-formattostring">formatToString</a> : tile_format -&gt; string
  val <a href="#val-formatfromstring">formatFromString</a> : string -&gt; tile_format
  val <a href="#val-create">create</a> : string -&gt; t
  val <a href="#val-createwithlimits">createWithLimits</a> : GisLimits.limits -&gt; string -&gt; t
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
  val <a href="#val-withmemory">withMemory</a> : (t -&gt; 'a) -&gt; 'a
  val <a href="#val-setmetadata">setMetadata</a> : t * metadata -&gt; unit
  val <a href="#val-getmetadata">getMetadata</a> : t -&gt; metadata
  val <a href="#val-setmetadatavalue">setMetadataValue</a> : t * string * string -&gt; unit
  val <a href="#val-getmetadatavalue">getMetadataValue</a> : t * string -&gt; string option
  val <a href="#val-allmetadata">allMetadata</a> : t -&gt; (string * string) list
  val <a href="#val-puttile">putTile</a> : t * TileGrid.tile * Word8Vector.vector -&gt; unit
  val <a href="#val-gettile">getTile</a> : t * TileGrid.tile -&gt; Word8Vector.vector option
  val <a href="#val-puttilexyz">putTileXyz</a> : t * TileGrid.tile * Word8Vector.vector -&gt; unit
  val <a href="#val-gettilexyz">getTileXyz</a> : t * TileGrid.tile -&gt; Word8Vector.vector option
  val <a href="#val-deletetile">deleteTile</a> : t * TileGrid.tile -&gt; unit
  val <a href="#val-deletetilexyz">deleteTileXyz</a> : t * TileGrid.tile -&gt; unit
  val <a href="#val-tilecount">tileCount</a> : t -&gt; int
  val <a href="#val-zoomlevels">zoomLevels</a> : t -&gt; int list
  val <a href="#val-foldtiles">foldTiles</a> : t * ({<a href="#fld-foldtiles.tile">tile</a> : TileGrid.tile, <a href="#fld-foldtiles.data">data</a> : Word8Vector.vector} * 'a -&gt; 'a) * 'a -&gt; 'a
  val <a href="#val-foldtilesxyz">foldTilesXyz</a> : t * ({<a href="#fld-foldtilesxyz.tile">tile</a> : TileGrid.tile, <a href="#fld-foldtilesxyz.data">data</a> : Word8Vector.vector} * 'a -&gt; 'a) * 'a -&gt; 'a
end
</pre>

### <a name="type-t"></a>`t`

```sml
type t
```

An open MBTiles 1.3 database handle.

### <a name="type-tile_format"></a>`tile_format`

```sml
datatype tile_format =
    FormatPbf
  | FormatPng
  | FormatJpg
  | FormatWebp
  | FormatOther of string
```

Standard MBTiles 1.3 tile payload formats.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-formatpbf"></a>`FormatPbf` |  |  |
| <a name="con-formatpng"></a>`FormatPng` |  |  |
| <a name="con-formatjpg"></a>`FormatJpg` |  |  |
| <a name="con-formatwebp"></a>`FormatWebp` |  |  |
| <a name="con-formatother"></a>`FormatOther` | `string` |  |

### <a name="type-layer_type"></a>`layer_type`

```sml
datatype layer_type =
    LayerOverlay
  | LayerBaselayer
```

Standard MBTiles 1.3 layer display role.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-layeroverlay"></a>`LayerOverlay` |  |  |
| <a name="con-layerbaselayer"></a>`LayerBaselayer` |  |  |

### <a name="type-center"></a>`center`

```sml
type center = {
  lon : real,
  lat : real,
  zoom : int
}
```

Default map viewport `{lon, lat, zoom}` in WGS 84 degrees.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-center.lon"></a>`lon` | `real` |  |
| <a name="fld-center.lat"></a>`lat` | `real` |  |
| <a name="fld-center.zoom"></a>`zoom` | `int` |  |

### <a name="type-metadata"></a>`metadata`

```sml
type metadata = {
  name : string option,
  format : tile_format option,
  bounds : GeoGeom.bbox option,
  center : center option,
  minzoom : int option,
  maxzoom : int option,
  attribution : string option,
  description : string option,
  layerType : layer_type option,
  version : string option,
  tileJson : Json.value option,
  extra : (string * string) list
}
```

Typed view of the MBTiles 1.3 [`metadata`](#type-metadata) table.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-metadata.name"></a>`name` | `string option` |  |
| <a name="fld-metadata.format"></a>`format` | `tile_format option` |  |
| <a name="fld-metadata.bounds"></a>`bounds` | `GeoGeom.bbox option` |  |
| <a name="fld-metadata.center"></a>`center` | `center option` |  |
| <a name="fld-metadata.minzoom"></a>`minzoom` | `int option` |  |
| <a name="fld-metadata.maxzoom"></a>`maxzoom` | `int option` |  |
| <a name="fld-metadata.attribution"></a>`attribution` | `string option` |  |
| <a name="fld-metadata.description"></a>`description` | `string option` |  |
| <a name="fld-metadata.layertype"></a>`layerType` | `layer_type option` |  |
| <a name="fld-metadata.version"></a>`version` | `string option` |  |
| <a name="fld-metadata.tilejson"></a>`tileJson` | `Json.value option` |  |
| <a name="fld-metadata.extra"></a>`extra` | `(string * string) list` |  |

## Constants and lifecycle

### <a name="val-applicationid"></a>`applicationId`

```sml
val applicationId : int
```

SQLite `application_id` for MBTiles (`0x4D504258`, `"MPBX"`).

**Example** `MbTiles.applicationId = 0x4D504258`

### <a name="val-emptymetadata"></a>`emptyMetadata`

```sml
val emptyMetadata : metadata
```

Empty metadata record with all fields unset.

**Example** `not (isSome (#name MbTiles.emptyMetadata))`

### <a name="val-formattostring"></a>`formatToString`

```sml
val formatToString : tile_format -> string
```

`formatToString fmt` converts `fmt` to its MBTiles metadata string (e.g. `"pbf"`, `"png"`).

**Example** `MbTiles.formatToString MbTiles.FormatPbf = "pbf"`

### <a name="val-formatfromstring"></a>`formatFromString`

```sml
val formatFromString : string -> tile_format
```

`formatFromString s` parses an MBTiles format string into [`tile_format`](#type-tile_format).

**Example** `MbTiles.formatFromString "webp" = MbTiles.FormatWebp`

### <a name="val-create"></a>`create`

```sml
val create : string -> t
```

`create path` creates a new MBTiles 1.3 database at `path`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) or [`Sqlite.SqliteError`](../../sqlite/sig/SQLITE.md#exn-sqliteerror) on I/O or schema errors.

### <a name="val-createwithlimits"></a>`createWithLimits`

```sml
val createWithLimits : GisLimits.limits -> string -> t
```

`createWithLimits lim path` creates a new MBTiles 1.3 database at `path` enforcing `lim`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) or [`Sqlite.SqliteError`](../../sqlite/sig/SQLITE.md#exn-sqliteerror) on invalid limits or I/O errors.

### <a name="val-openfile"></a>`openFile`

```sml
val openFile : string -> t
```

`openFile path` opens an existing MBTiles database at `path` for reading and writing.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) on invalid schema or header; [`Sqlite.SqliteError`](../../sqlite/sig/SQLITE.md#exn-sqliteerror) on open errors.

### <a name="val-openfilereadonly"></a>`openFileReadOnly`

```sml
val openFileReadOnly : string -> t
```

`openFileReadOnly path` opens an existing MBTiles database at `path` in read-only mode.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) or [`Sqlite.SqliteError`](../../sqlite/sig/SQLITE.md#exn-sqliteerror) on open or schema errors.

### <a name="val-openwithlimits"></a>`openWithLimits`

```sml
val openWithLimits : GisLimits.limits -> {path : string, readOnly : bool} -> t
```

`openWithLimits lim {path, readOnly}` opens an existing MBTiles database under explicit `lim`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) or [`Sqlite.SqliteError`](../../sqlite/sig/SQLITE.md#exn-sqliteerror) on invalid limits, schema, or I/O errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-openwithlimits.path"></a>`path` | `string` |  |
| <a name="fld-openwithlimits.readonly"></a>`readOnly` | `bool` |  |

### <a name="val-openmemory"></a>`openMemory`

```sml
val openMemory : unit -> t
```

`openMemory ()` creates an in-memory MBTiles 1.3 database.

**Example** `let val m = MbTiles.openMemory () val n = MbTiles.tileCount m in MbTiles.close m; n = 0 end`

### <a name="val-fromdb"></a>`fromDb`

```sml
val fromDb : Sqlite.db -> t
```

`fromDb conn` wraps an open [`Sqlite.db`](../../sqlite/sig/SQLITE.md#type-db) connection as an MBTiles handle.

### <a name="val-fromdbwithlimits"></a>`fromDbWithLimits`

```sml
val fromDbWithLimits : GisLimits.limits -> Sqlite.db -> t
```

`fromDbWithLimits lim conn` wraps `conn` as an MBTiles handle under explicit `lim`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) on invalid limits.

### <a name="val-db"></a>`db`

```sml
val db : t -> Sqlite.db
```

`db mbt` returns the underlying [`Sqlite.db`](../../sqlite/sig/SQLITE.md#type-db) connection.

### <a name="val-limits"></a>`limits`

```sml
val limits : t -> GisLimits.limits
```

`limits mbt` returns the [`GisLimits.limits`](../../gis/sig/GIS_LIMITS.md#type-limits) configured on `mbt`.

### <a name="val-close"></a>`close`

```sml
val close : t -> unit
```

`close mbt` closes the underlying SQLite connection if owned by this handle.

### <a name="val-withfile"></a>`withFile`

```sml
val withFile : string -> (t -> 'a) -> 'a
```

`withFile path f` opens `path`, runs `f mbt`, and closes `mbt` on exit.

### <a name="val-withmemory"></a>`withMemory`

```sml
val withMemory : (t -> 'a) -> 'a
```

`withMemory f` creates an in-memory MBTiles database, runs `f mbt`, and closes it on exit.

## Metadata

### <a name="val-setmetadata"></a>`setMetadata`

```sml
val setMetadata : t * metadata -> unit
```

`setMetadata (mbt, meta)` writes all present fields of `meta` into the [`metadata`](#type-metadata) table.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) or [`Sqlite.SqliteError`](../../sqlite/sig/SQLITE.md#exn-sqliteerror) on invalid values or SQL errors.

### <a name="val-getmetadata"></a>`getMetadata`

```sml
val getMetadata : t -> metadata
```

`getMetadata mbt` reads and parses the [`metadata`](#type-metadata) table into a typed [`metadata`](#type-metadata) record.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` on malformed `bounds`, [`center`](#type-center), zoom, or `json` fields.

### <a name="val-setmetadatavalue"></a>`setMetadataValue`

```sml
val setMetadataValue : t * string * string -> unit
```

`setMetadataValue (mbt, key, value)` inserts or updates a single `(key, value)` row in [`metadata`](#type-metadata).

### <a name="val-getmetadatavalue"></a>`getMetadataValue`

```sml
val getMetadataValue : t * string -> string option
```

`getMetadataValue (mbt, key)` looks up `key` in the [`metadata`](#type-metadata) table.

### <a name="val-allmetadata"></a>`allMetadata`

```sml
val allMetadata : t -> (string * string) list
```

`allMetadata mbt` returns all `(name, value)` pairs from [`metadata`](#type-metadata) ordered by name.

## Tiles (TMS and XYZ coordinates)

### <a name="val-puttile"></a>`putTile`

```sml
val putTile : t * TileGrid.tile * Word8Vector.vector -> unit
```

`putTile (mbt, tile, data)` stores tile `data` at native MBTiles TMS coordinate `tile`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) on invalid `tile` coordinates or oversized `data`.

### <a name="val-gettile"></a>`getTile`

```sml
val getTile : t * TileGrid.tile -> Word8Vector.vector option
```

`getTile (mbt, tile)` reads tile bytes at native MBTiles TMS coordinate `tile`, if present.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) on invalid `tile` coordinates or oversized blob.

### <a name="val-puttilexyz"></a>`putTileXyz`

```sml
val putTileXyz : t * TileGrid.tile * Word8Vector.vector -> unit
```

`putTileXyz (mbt, tile, data)` flips XYZ `tile` to TMS row order and stores `data`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) on invalid `tile` coordinates or oversized `data`.

### <a name="val-gettilexyz"></a>`getTileXyz`

```sml
val getTileXyz : t * TileGrid.tile -> Word8Vector.vector option
```

`getTileXyz (mbt, tile)` flips XYZ `tile` to TMS row order and reads tile bytes, if present.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) on invalid `tile` coordinates or oversized blob.

### <a name="val-deletetile"></a>`deleteTile`

```sml
val deleteTile : t * TileGrid.tile -> unit
```

`deleteTile (mbt, tile)` deletes the tile at native TMS coordinate `tile`.

### <a name="val-deletetilexyz"></a>`deleteTileXyz`

```sml
val deleteTileXyz : t * TileGrid.tile -> unit
```

`deleteTileXyz (mbt, tile)` deletes the tile at XYZ coordinate `tile` (via TMS flip).

### <a name="val-tilecount"></a>`tileCount`

```sml
val tileCount : t -> int
```

`tileCount mbt` returns the total number of tiles in the `tiles` table.

### <a name="val-zoomlevels"></a>`zoomLevels`

```sml
val zoomLevels : t -> int list
```

`zoomLevels mbt` returns all distinct `zoom_level` values present in `tiles` in ascending order.

### <a name="val-foldtiles"></a>`foldTiles`

```sml
val foldTiles : t * ({tile : TileGrid.tile, data : Word8Vector.vector} * 'a -> 'a) * 'a -> 'a
```

`foldTiles (mbt, f, init)` streams all tiles (in TMS coordinates) through `f` in `O(1)` memory.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) on invalid tile coordinates or oversized tile payloads.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-foldtiles.tile"></a>`tile` | `TileGrid.tile` |  |
| <a name="fld-foldtiles.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="val-foldtilesxyz"></a>`foldTilesXyz`

```sml
val foldTilesXyz : t * ({tile : TileGrid.tile, data : Word8Vector.vector} * 'a -> 'a) * 'a -> 'a
```

`foldTilesXyz (mbt, f, init)` streams all tiles converted to XYZ coordinates through `f`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) on invalid tile coordinates or oversized tile payloads.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-foldtilesxyz.tile"></a>`tile` | `TileGrid.tile` |  |
| <a name="fld-foldtilesxyz.data"></a>`data` | `Word8Vector.vector` |  |

## See also

`TILE_GRID`, [`GEO_PACKAGE`](../sig/GEO_PACKAGE.md), `GIS_LIMITS`

---

<sub>Generated by runedoc from lib/gis/sqlite/mbtiles\_sig.sml; do not edit.</sub>
