# structure MbTiles

[Geospatial SQLite Containers and PROJ Database](../README.md) &rsaquo; Geospatial and GIS &rsaquo; [Structures](../structures.md) &rsaquo; **MbTiles**

|  |  |
| --- | --- |
| Signature | [`MB_TILES`](../sig/MB_TILES.md) |
| Status | required |
| Members | 37 |
| Tests | not listed |
| Source | [lib/gis/sqlite/mbtiles.sml](../../../../lib/gis/sqlite/mbtiles.sml) |

## Synopsis

```sml
structure MbTiles :> MB_TILES
```

MBTiles 1.3 SQLite tile archive reader and writer built over lib/sqlite
and lib/gis (docs/plans/lib/gis.md, M12).

## Members

What each means is on [`MB_TILES`](../sig/MB_TILES.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`center`](../sig/MB_TILES.md#type-center) | `{lat : real, lon : real, zoom : int}` |
| datatype | [`layer_type`](../sig/MB_TILES.md#type-layer_type) | `LayerOverlay` &#124; `LayerBaselayer` |
| type | [`metadata`](../sig/MB_TILES.md#type-metadata) | `{attribution : string option, bounds : {maxX : real, maxY : real, minX : real, minY : real} option, center : center option, description : string option, extra : (string * string) list, format : tile_format option, layerType : layer_type option, maxzoom : int option, minzoom : int option, name : string option, tileJson : Json.value option, version : string option}` |
| type | [`t`](../sig/MB_TILES.md#type-t) | *a type of its own* |
| datatype | [`tile_format`](../sig/MB_TILES.md#type-tile_format) | `FormatPbf` &#124; `FormatPng` &#124; `FormatJpg` &#124; `FormatWebp` &#124; `FormatOther` |
| val | [`allMetadata`](../sig/MB_TILES.md#val-allmetadata) | `t -> (string * string) list` |
| val | [`applicationId`](../sig/MB_TILES.md#val-applicationid) | `int` |
| val | [`close`](../sig/MB_TILES.md#val-close) | `t -> unit` |
| val | [`create`](../sig/MB_TILES.md#val-create) | `string -> t` |
| val | [`createWithLimits`](../sig/MB_TILES.md#val-createwithlimits) | `{maxBufferSegments : int, maxCoords : int, maxGridCells : int, maxInputBytes : IntInf.int, maxNestingDepth : int, maxOverlayNodes : int, maxParts : int, maxRings : int} -> string -> t` |
| val | [`db`](../sig/MB_TILES.md#val-db) | `t -> Sqlite.db` |
| val | [`deleteTile`](../sig/MB_TILES.md#val-deletetile) | `t * {x : int, y : int, z : int} -> unit` |
| val | [`deleteTileXyz`](../sig/MB_TILES.md#val-deletetilexyz) | `t * {x : int, y : int, z : int} -> unit` |
| val | [`emptyMetadata`](../sig/MB_TILES.md#val-emptymetadata) | `metadata` |
| val | [`foldTiles`](../sig/MB_TILES.md#val-foldtiles) | `t * ({data : Word8Vector.vector, tile : {x : int, y : int, z : int}} * 'a -> 'a) * 'a -> 'a` |
| val | [`foldTilesXyz`](../sig/MB_TILES.md#val-foldtilesxyz) | `t * ({data : Word8Vector.vector, tile : {x : int, y : int, z : int}} * 'a -> 'a) * 'a -> 'a` |
| val | [`formatFromString`](../sig/MB_TILES.md#val-formatfromstring) | `string -> tile_format` |
| val | [`formatToString`](../sig/MB_TILES.md#val-formattostring) | `tile_format -> string` |
| val | [`fromDb`](../sig/MB_TILES.md#val-fromdb) | `Sqlite.db -> t` |
| val | [`fromDbWithLimits`](../sig/MB_TILES.md#val-fromdbwithlimits) | `{maxBufferSegments : int, maxCoords : int, maxGridCells : int, maxInputBytes : IntInf.int, maxNestingDepth : int, maxOverlayNodes : int, maxParts : int, maxRings : int} -> Sqlite.db -> t` |
| val | [`getMetadata`](../sig/MB_TILES.md#val-getmetadata) | `t -> metadata` |
| val | [`getMetadataValue`](../sig/MB_TILES.md#val-getmetadatavalue) | `t * string -> string option` |
| val | [`getTile`](../sig/MB_TILES.md#val-gettile) | `t * {x : int, y : int, z : int} -> Word8Vector.vector option` |
| val | [`getTileXyz`](../sig/MB_TILES.md#val-gettilexyz) | `t * {x : int, y : int, z : int} -> Word8Vector.vector option` |
| val | [`limits`](../sig/MB_TILES.md#val-limits) | `t -> {maxBufferSegments : int, maxCoords : int, maxGridCells : int, maxInputBytes : IntInf.int, maxNestingDepth : int, maxOverlayNodes : int, maxParts : int, maxRings : int}` |
| val | [`openFile`](../sig/MB_TILES.md#val-openfile) | `string -> t` |
| val | [`openFileReadOnly`](../sig/MB_TILES.md#val-openfilereadonly) | `string -> t` |
| val | [`openMemory`](../sig/MB_TILES.md#val-openmemory) | `unit -> t` |
| val | [`openWithLimits`](../sig/MB_TILES.md#val-openwithlimits) | `{maxBufferSegments : int, maxCoords : int, maxGridCells : int, maxInputBytes : IntInf.int, maxNestingDepth : int, maxOverlayNodes : int, maxParts : int, maxRings : int} -> {path : string, readOnly : bool} -> t` |
| val | [`putTile`](../sig/MB_TILES.md#val-puttile) | `t * {x : int, y : int, z : int} * Word8Vector.vector -> unit` |
| val | [`putTileXyz`](../sig/MB_TILES.md#val-puttilexyz) | `t * {x : int, y : int, z : int} * Word8Vector.vector -> unit` |
| val | [`setMetadata`](../sig/MB_TILES.md#val-setmetadata) | `t * metadata -> unit` |
| val | [`setMetadataValue`](../sig/MB_TILES.md#val-setmetadatavalue) | `t * string * string -> unit` |
| val | [`tileCount`](../sig/MB_TILES.md#val-tilecount) | `t -> int` |
| val | [`withFile`](../sig/MB_TILES.md#val-withfile) | `string -> (t -> 'a) -> 'a` |
| val | [`withMemory`](../sig/MB_TILES.md#val-withmemory) | `(t -> 'a) -> 'a` |
| val | [`zoomLevels`](../sig/MB_TILES.md#val-zoomlevels) | `t -> int list` |

---

<sub>Generated by runedoc from lib/gis/sqlite/mbtiles.sml; do not edit.</sub>
