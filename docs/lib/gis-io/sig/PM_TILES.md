# signature PM_TILES

[Geospatial Format Codecs](../README.md) &rsaquo; Geospatial and GIS &rsaquo; **PM_TILES**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 22 of 22 entries documented |
| Tests | not listed |
| Source | [lib/gis/io/pmtiles\_sig.sml](../../../../lib/gis/io/pmtiles_sig.sml) |

## Synopsis

```sml
signature PM_TILES
structure PmTiles :> PM_TILES
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PmTiles`](../str/PmTiles.md) | PMTiles v3 single-file cloud-native Hilbert-indexed tile archive reader and writer (docs/plans/lib/gis.md, M11). | [lib/gis/io/pmtiles.sml](../../../../lib/gis/io/pmtiles.sml) |

PMTiles v3 single-file cloud-native Hilbert-indexed tile archive reader and
writer for `lib/gis/io`.

## Contents

[PMTiles v3 Hilbert TileID mapping](#pmtiles-v3-hilbert-tileid-mapping) &middot;
[Archive writing](#archive-writing) &middot;
[Random-access O(log n) reader](#random-access-olog-n-reader)

## Interface

<pre>
signature PM_TILES =
sig
  datatype <a href="#type-compression">compression</a> =
      <a href="#con-unknowncompression">UnknownCompression</a>
    | <a href="#con-none">None</a>
    | <a href="#con-gzip">Gzip</a>
    | <a href="#con-brotli">Brotli</a>
    | <a href="#con-zstd">Zstd</a>
  datatype <a href="#type-tile_type">tile_type</a> =
      <a href="#con-unknowntype">UnknownType</a>
    | <a href="#con-mvt">Mvt</a>
    | <a href="#con-png">Png</a>
    | <a href="#con-jpeg">Jpeg</a>
    | <a href="#con-webp">Webp</a>
    | <a href="#con-avif">Avif</a>
  type <a href="#type-header">header</a> = {
    <a href="#fld-header.specversion">specVersion</a> : int,
    <a href="#fld-header.rootdiroffset">rootDirOffset</a> : IntInf.int,
    <a href="#fld-header.rootdirbytes">rootDirBytes</a> : IntInf.int,
    <a href="#fld-header.jsonmetadataoffset">jsonMetadataOffset</a> : IntInf.int,
    <a href="#fld-header.jsonmetadatabytes">jsonMetadataBytes</a> : IntInf.int,
    <a href="#fld-header.leafdirsoffset">leafDirsOffset</a> : IntInf.int,
    <a href="#fld-header.leafdirsbytes">leafDirsBytes</a> : IntInf.int,
    <a href="#fld-header.tiledataoffset">tileDataOffset</a> : IntInf.int,
    <a href="#fld-header.tiledatabytes">tileDataBytes</a> : IntInf.int,
    <a href="#fld-header.addressedtilescount">addressedTilesCount</a> : IntInf.int,
    <a href="#fld-header.tileentriescount">tileEntriesCount</a> : IntInf.int,
    <a href="#fld-header.tilecontentscount">tileContentsCount</a> : IntInf.int,
    <a href="#fld-header.clustered">clustered</a> : bool,
    <a href="#fld-header.internalcompression">internalCompression</a> : compression,
    <a href="#fld-header.tilecompression">tileCompression</a> : compression,
    <a href="#fld-header.tiletype">tileType</a> : tile_type,
    <a href="#fld-header.minzoom">minZoom</a> : int,
    <a href="#fld-header.maxzoom">maxZoom</a> : int,
    <a href="#fld-header.minlondeg">minLonDeg</a> : real,
    <a href="#fld-header.minlatdeg">minLatDeg</a> : real,
    <a href="#fld-header.maxlondeg">maxLonDeg</a> : real,
    <a href="#fld-header.maxlatdeg">maxLatDeg</a> : real,
    <a href="#fld-header.centerzoom">centerZoom</a> : int,
    <a href="#fld-header.centerlondeg">centerLonDeg</a> : real,
    <a href="#fld-header.centerlatdeg">centerLatDeg</a> : real
  }
  type <a href="#type-dir_entry">dir_entry</a> = {
    <a href="#fld-dir_entry.tileid">tileId</a> : Word64.word,
    <a href="#fld-dir_entry.offset">offset</a> : IntInf.int,
    <a href="#fld-dir_entry.length">length</a> : IntInf.int,
    <a href="#fld-dir_entry.runlength">runLength</a> : IntInf.int
  }
  type <a href="#type-read_options">read_options</a> = {
    <a href="#fld-read_options.limits">limits</a> : GisLimits.limits
  }
  type <a href="#type-write_options">write_options</a> = {
    <a href="#fld-write_options.internalcompression">internalCompression</a> : compression,
    <a href="#fld-write_options.tilecompression">tileCompression</a> : compression,
    <a href="#fld-write_options.tiletype">tileType</a> : tile_type,
    <a href="#fld-write_options.metadatajson">metadataJson</a> : string,
    <a href="#fld-write_options.clustered">clustered</a> : bool,
    <a href="#fld-write_options.maxrootdirbytes">maxRootDirBytes</a> : int,
    <a href="#fld-write_options.minzoom">minZoom</a> : int option,
    <a href="#fld-write_options.maxzoom">maxZoom</a> : int option,
    <a href="#fld-write_options.bounds">bounds</a> : GeoGeom.bbox option,
    <a href="#fld-write_options.center">center</a> : {zoom : int, lonDeg : real, latDeg : real} option
  }
  val <a href="#val-defaultreadoptions">defaultReadOptions</a> : read_options
  val <a href="#val-defaultwriteoptions">defaultWriteOptions</a> : write_options
  val <a href="#val-zxytotileid">zxyToTileId</a> : TileGrid.tile -&gt; Word64.word
  val <a href="#val-tileidtozxy">tileIdToZxy</a> : Word64.word -&gt; TileGrid.tile
  val <a href="#val-encode">encode</a> : write_options -&gt; (TileGrid.tile * Word8Vector.vector) list -&gt; Word8Vector.vector
  val <a href="#val-writetosink">writeToSink</a> : write_options -&gt; ByteSink.sink -&gt; (TileGrid.tile * Word8Vector.vector) list -&gt; unit
  val <a href="#val-writefile">writeFile</a> : write_options -&gt; string -&gt; (TileGrid.tile * Word8Vector.vector) list -&gt; unit
  type <a href="#type-reader">reader</a>
  val <a href="#val-openreader">openReader</a> : read_options -&gt; ByteSource.source -&gt; reader
  val <a href="#val-openfile">openFile</a> : read_options -&gt; string -&gt; reader
  val <a href="#val-readerheader">readerHeader</a> : reader -&gt; header
  val <a href="#val-readmetadata">readMetadata</a> : reader -&gt; string
  val <a href="#val-gettile">getTile</a> : reader * TileGrid.tile -&gt; Word8Vector.vector option
  val <a href="#val-gettilefromsource">getTileFromSource</a> : read_options -&gt; ByteSource.source -&gt; TileGrid.tile -&gt; Word8Vector.vector option
  val <a href="#val-foldtiles">foldTiles</a> : reader -&gt; ((TileGrid.tile * Word8Vector.vector) * 'a -&gt; 'a) -&gt; 'a -&gt; 'a
  val <a href="#val-closereader">closeReader</a> : reader -&gt; unit
end
</pre>

### <a name="type-compression"></a>`compression`

```sml
datatype compression =
    UnknownCompression
  | None
  | Gzip
  | Brotli
  | Zstd
```

Compression algorithm used for PMTiles internal metadata/directories or tile payloads.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-unknowncompression"></a>`UnknownCompression` |  |  |
| <a name="con-none"></a>`None` |  |  |
| <a name="con-gzip"></a>`Gzip` |  |  |
| <a name="con-brotli"></a>`Brotli` |  |  |
| <a name="con-zstd"></a>`Zstd` |  |  |

### <a name="type-tile_type"></a>`tile_type`

```sml
datatype tile_type =
    UnknownType
  | Mvt
  | Png
  | Jpeg
  | Webp
  | Avif
```

Tile payload media type declared in the PMTiles v3 header.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-unknowntype"></a>`UnknownType` |  |  |
| <a name="con-mvt"></a>`Mvt` |  |  |
| <a name="con-png"></a>`Png` |  |  |
| <a name="con-jpeg"></a>`Jpeg` |  |  |
| <a name="con-webp"></a>`Webp` |  |  |
| <a name="con-avif"></a>`Avif` |  |  |

### <a name="type-header"></a>`header`

```sml
type header = {
  specVersion : int,
  rootDirOffset : IntInf.int,
  rootDirBytes : IntInf.int,
  jsonMetadataOffset : IntInf.int,
  jsonMetadataBytes : IntInf.int,
  leafDirsOffset : IntInf.int,
  leafDirsBytes : IntInf.int,
  tileDataOffset : IntInf.int,
  tileDataBytes : IntInf.int,
  addressedTilesCount : IntInf.int,
  tileEntriesCount : IntInf.int,
  tileContentsCount : IntInf.int,
  clustered : bool,
  internalCompression : compression,
  tileCompression : compression,
  tileType : tile_type,
  minZoom : int,
  maxZoom : int,
  minLonDeg : real,
  minLatDeg : real,
  maxLonDeg : real,
  maxLatDeg : real,
  centerZoom : int,
  centerLonDeg : real,
  centerLatDeg : real
}
```

Parsed 127-byte PMTiles v3 archive header.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-header.specversion"></a>`specVersion` | `int` |  |
| <a name="fld-header.rootdiroffset"></a>`rootDirOffset` | `IntInf.int` |  |
| <a name="fld-header.rootdirbytes"></a>`rootDirBytes` | `IntInf.int` |  |
| <a name="fld-header.jsonmetadataoffset"></a>`jsonMetadataOffset` | `IntInf.int` |  |
| <a name="fld-header.jsonmetadatabytes"></a>`jsonMetadataBytes` | `IntInf.int` |  |
| <a name="fld-header.leafdirsoffset"></a>`leafDirsOffset` | `IntInf.int` |  |
| <a name="fld-header.leafdirsbytes"></a>`leafDirsBytes` | `IntInf.int` |  |
| <a name="fld-header.tiledataoffset"></a>`tileDataOffset` | `IntInf.int` |  |
| <a name="fld-header.tiledatabytes"></a>`tileDataBytes` | `IntInf.int` |  |
| <a name="fld-header.addressedtilescount"></a>`addressedTilesCount` | `IntInf.int` |  |
| <a name="fld-header.tileentriescount"></a>`tileEntriesCount` | `IntInf.int` |  |
| <a name="fld-header.tilecontentscount"></a>`tileContentsCount` | `IntInf.int` |  |
| <a name="fld-header.clustered"></a>`clustered` | `bool` |  |
| <a name="fld-header.internalcompression"></a>`internalCompression` | `compression` |  |
| <a name="fld-header.tilecompression"></a>`tileCompression` | `compression` |  |
| <a name="fld-header.tiletype"></a>`tileType` | `tile_type` |  |
| <a name="fld-header.minzoom"></a>`minZoom` | `int` |  |
| <a name="fld-header.maxzoom"></a>`maxZoom` | `int` |  |
| <a name="fld-header.minlondeg"></a>`minLonDeg` | `real` |  |
| <a name="fld-header.minlatdeg"></a>`minLatDeg` | `real` |  |
| <a name="fld-header.maxlondeg"></a>`maxLonDeg` | `real` |  |
| <a name="fld-header.maxlatdeg"></a>`maxLatDeg` | `real` |  |
| <a name="fld-header.centerzoom"></a>`centerZoom` | `int` |  |
| <a name="fld-header.centerlondeg"></a>`centerLonDeg` | `real` |  |
| <a name="fld-header.centerlatdeg"></a>`centerLatDeg` | `real` |  |

### <a name="type-dir_entry"></a>`dir_entry`

```sml
type dir_entry = {
  tileId : Word64.word,
  offset : IntInf.int,
  length : IntInf.int,
  runLength : IntInf.int
}
```

Single run-length encoded directory entry (`runLength = 0` denotes a leaf directory).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dir_entry.tileid"></a>`tileId` | `Word64.word` |  |
| <a name="fld-dir_entry.offset"></a>`offset` | `IntInf.int` |  |
| <a name="fld-dir_entry.length"></a>`length` | `IntInf.int` |  |
| <a name="fld-dir_entry.runlength"></a>`runLength` | `IntInf.int` |  |

### <a name="type-read_options"></a>`read_options`

```sml
type read_options = {
  limits : GisLimits.limits
}
```

Options controlling PMTiles reading and bomb-resistance limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-read_options.limits"></a>`limits` | `GisLimits.limits` |  |

### <a name="type-write_options"></a>`write_options`

```sml
type write_options = {
  internalCompression : compression,
  tileCompression : compression,
  tileType : tile_type,
  metadataJson : string,
  clustered : bool,
  maxRootDirBytes : int,
  minZoom : int option,
  maxZoom : int option,
  bounds : GeoGeom.bbox option,
  center : {zoom : int, lonDeg : real, latDeg : real} option
}
```

Options controlling PMTiles v3 archive creation and compression.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-write_options.internalcompression"></a>`internalCompression` | `compression` |  |
| <a name="fld-write_options.tilecompression"></a>`tileCompression` | `compression` |  |
| <a name="fld-write_options.tiletype"></a>`tileType` | `tile_type` |  |
| <a name="fld-write_options.metadatajson"></a>`metadataJson` | `string` |  |
| <a name="fld-write_options.clustered"></a>`clustered` | `bool` |  |
| <a name="fld-write_options.maxrootdirbytes"></a>`maxRootDirBytes` | `int` |  |
| <a name="fld-write_options.minzoom"></a>`minZoom` | `int option` |  |
| <a name="fld-write_options.maxzoom"></a>`maxZoom` | `int option` |  |
| <a name="fld-write_options.bounds"></a>`bounds` | `GeoGeom.bbox option` |  |
| <a name="fld-write_options.center"></a>`center` | `{zoom : int, lonDeg : real, latDeg : real} option` |  |

### <a name="val-defaultreadoptions"></a>`defaultReadOptions`

```sml
val defaultReadOptions : read_options
```

Default reader options enforcing [`GisLimits.defaults`](../../gis/sig/GIS_LIMITS.md#val-defaults).

**Example** `#maxInputBytes (#limits PmTiles.defaultReadOptions) = IntInf.fromInt 4194304`

### <a name="val-defaultwriteoptions"></a>`defaultWriteOptions`

```sml
val defaultWriteOptions : write_options
```

Default writer options using [`Gzip`](#con-gzip) internal and tile compression for [`Mvt`](#con-mvt) tiles.

**Example** `#tileCompression PmTiles.defaultWriteOptions = PmTiles.Gzip`

## PMTiles v3 Hilbert TileID mapping

### <a name="val-zxytotileid"></a>`zxyToTileId`

```sml
val zxyToTileId : TileGrid.tile -> Word64.word
```

`zxyToTileId tile` maps Web Mercator `{z, x, y}` (`0 <= z <= 29`) to its 64-bit Hilbert PMTiles v3 TileID.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` if `tile` is out of range.

**Example** `PmTiles.zxyToTileId {z = 0, x = 0, y = 0} = 0w0 andalso PmTiles.zxyToTileId {z = 1, x = 0, y = 0} = 0w1`

### <a name="val-tileidtozxy"></a>`tileIdToZxy`

```sml
val tileIdToZxy : Word64.word -> TileGrid.tile
```

`tileIdToZxy tileId` decodes a PMTiles v3 TileID back to `{z, x, y}`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` if `tileId` exceeds zoom 29.

**Example** `PmTiles.tileIdToZxy (PmTiles.zxyToTileId {z = 5, x = 17, y = 11}) = {z = 5, x = 17, y = 11}`

## Archive writing

### <a name="val-encode"></a>`encode`

```sml
val encode : write_options -> (TileGrid.tile * Word8Vector.vector) list -> Word8Vector.vector
```

`encode opts tiles` writes a complete PMTiles v3 archive into a [`Word8Vector.vector`](../../basis/sig/MONO_VECTOR.md#type-vector).

Deduplicates identical tile payloads and run-length encodes contiguous runs.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` or `FormatError`.

**Example** `let val data = PmTiles.encode PmTiles.defaultWriteOptions [({z = 0, x = 0, y = 0}, Byte.stringToBytes "mvt")] val r = PmTiles.openReader PmTiles.defaultReadOptions (ByteSource.fromBytes data) in PmTiles.getTile (r, {z = 0, x = 0, y = 0}) = SOME (Byte.stringToBytes "mvt") end`

### <a name="val-writetosink"></a>`writeToSink`

```sml
val writeToSink : write_options -> ByteSink.sink -> (TileGrid.tile * Word8Vector.vector) list -> unit
```

`writeToSink opts sink tiles` writes a PMTiles v3 archive directly to [`ByteSink.sink`](../../io/sig/BYTE_SINK.md#type-sink) `sink`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell` or `FormatError`.

### <a name="val-writefile"></a>`writeFile`

```sml
val writeFile : write_options -> string -> (TileGrid.tile * Word8Vector.vector) list -> unit
```

`writeFile opts path tiles` atomically writes a PMTiles v3 archive to `path`.

## Random-access O(log n) reader

### <a name="type-reader"></a>`reader`

```sml
type reader
```

Random-access PMTiles v3 archive reader over [`ByteSource.source`](../../io/sig/BYTE_SOURCE.md#type-source).

### <a name="val-openreader"></a>`openReader`

```sml
val openReader : read_options -> ByteSource.source -> reader
```

`openReader opts src` reads and validates the 127-byte header and root directory from `src`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

### <a name="val-openfile"></a>`openFile`

```sml
val openFile : read_options -> string -> reader
```

`openFile opts path` opens a `.pmtiles` file for O(log n) tile lookups.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) or [`IO.Io`](../../basis/sig/IO.md#exn-io).

### <a name="val-readerheader"></a>`readerHeader`

```sml
val readerHeader : reader -> header
```

`readerHeader r` returns the parsed 127-byte PMTiles v3 header of `r`.

### <a name="val-readmetadata"></a>`readMetadata`

```sml
val readMetadata : reader -> string
```

`readMetadata r` reads and decompresses the JSON metadata string from `r`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

### <a name="val-gettile"></a>`getTile`

```sml
val getTile : reader * TileGrid.tile -> Word8Vector.vector option
```

`getTile (r, xyz)` fetches and decompresses tile `xyz` via O(log n) directory/range reads, or `NONE` if absent.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell`, `FormatError`, or `LimitExceeded`.

### <a name="val-gettilefromsource"></a>`getTileFromSource`

```sml
val getTileFromSource : read_options -> ByteSource.source -> TileGrid.tile -> Word8Vector.vector option
```

`getTileFromSource opts src xyz` performs a one-shot O(log n) tile lookup directly over [`ByteSource.source`](../../io/sig/BYTE_SOURCE.md#type-source) `src`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGridCell`, `FormatError`, or `LimitExceeded`.

### <a name="val-foldtiles"></a>`foldTiles`

```sml
val foldTiles : reader -> ((TileGrid.tile * Word8Vector.vector) * 'a -> 'a) -> 'a -> 'a
```

`foldTiles r f init` folds `f ((xyz, bytes), acc)` over all addressed tiles in `r`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `FormatError` or `LimitExceeded`.

### <a name="val-closereader"></a>`closeReader`

```sml
val closeReader : reader -> unit
```

`closeReader r` closes `r` and releases any file-backed [`ByteSource.source`](../../io/sig/BYTE_SOURCE.md#type-source) (idempotent).

## See also

`TILE_GRID`, `GEO_INDEX`, [`MVT`](../sig/MVT.md), `GIS_LIMITS`

---

<sub>Generated by runedoc from lib/gis/io/pmtiles\_sig.sml; do not edit.</sub>
