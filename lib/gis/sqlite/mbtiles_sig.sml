(* MBTiles 1.3 SQLite tile archive reader and writer supporting vector (`pbf`)
   and raster (`png`/`jpg`/`webp`) tiles, TMS row-flipping, and TileJSON metadata.

   Area: Geospatial and GIS

   See also: `TILE_GRID`, `GEO_PACKAGE`, `GIS_LIMITS` *)
signature MB_TILES =
sig
  (* An open MBTiles 1.3 database handle. *)
  type t

  (* Standard MBTiles 1.3 tile payload formats. *)
  datatype tile_format =
      FormatPbf
    | FormatPng
    | FormatJpg
    | FormatWebp
    | FormatOther of string

  (* Standard MBTiles 1.3 layer display role. *)
  datatype layer_type =
      LayerOverlay
    | LayerBaselayer

  (* Default map viewport `{lon, lat, zoom}` in WGS 84 degrees. *)
  type center = {
    lon : real,
    lat : real,
    zoom : int
  }

  (* Typed view of the MBTiles 1.3 `metadata` table. *)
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

  (* ---- Constants and lifecycle ---- *)

  (* SQLite `application_id` for MBTiles (`0x4D504258`, `"MPBX"`).

     Example: `MbTiles.applicationId = 0x4D504258` *)
  val applicationId : int

  (* Empty metadata record with all fields unset.

     Example: `not (isSome (#name MbTiles.emptyMetadata))` *)
  val emptyMetadata : metadata

  (* `formatToString fmt` converts `fmt` to its MBTiles metadata string (e.g. `"pbf"`, `"png"`).

     Example: `MbTiles.formatToString MbTiles.FormatPbf = "pbf"` *)
  val formatToString : tile_format -> string

  (* `formatFromString s` parses an MBTiles format string into `tile_format`.

     Example: `MbTiles.formatFromString "webp" = MbTiles.FormatWebp` *)
  val formatFromString : string -> tile_format

  (* `create path` creates a new MBTiles 1.3 database at `path`.

     Raises: `GisError.GisError` or `Sqlite.SqliteError` on I/O or schema errors. *)
  val create : string -> t

  (* `createWithLimits lim path` creates a new MBTiles 1.3 database at `path` enforcing `lim`.

     Raises: `GisError.GisError` or `Sqlite.SqliteError` on invalid limits or I/O errors. *)
  val createWithLimits : GisLimits.limits -> string -> t

  (* `openFile path` opens an existing MBTiles database at `path` for reading and writing.

     Raises: `GisError.GisError` on invalid schema or header; `Sqlite.SqliteError` on open errors. *)
  val openFile : string -> t

  (* `openFileReadOnly path` opens an existing MBTiles database at `path` in read-only mode.

     Raises: `GisError.GisError` or `Sqlite.SqliteError` on open or schema errors. *)
  val openFileReadOnly : string -> t

  (* `openWithLimits lim {path, readOnly}` opens an existing MBTiles database under explicit `lim`.

     Raises: `GisError.GisError` or `Sqlite.SqliteError` on invalid limits, schema, or I/O errors. *)
  val openWithLimits : GisLimits.limits -> {path : string, readOnly : bool} -> t

  (* `openMemory ()` creates an in-memory MBTiles 1.3 database.

     Example: `let val m = MbTiles.openMemory () val n = MbTiles.tileCount m in MbTiles.close m; n = 0 end` *)
  val openMemory : unit -> t

  (* `fromDb conn` wraps an open `Sqlite.db` connection as an MBTiles handle. *)
  val fromDb : Sqlite.db -> t

  (* `fromDbWithLimits lim conn` wraps `conn` as an MBTiles handle under explicit `lim`.

     Raises: `GisError.GisError` on invalid limits. *)
  val fromDbWithLimits : GisLimits.limits -> Sqlite.db -> t

  (* `db mbt` returns the underlying `Sqlite.db` connection. *)
  val db : t -> Sqlite.db

  (* `limits mbt` returns the `GisLimits.limits` configured on `mbt`. *)
  val limits : t -> GisLimits.limits

  (* `close mbt` closes the underlying SQLite connection if owned by this handle. *)
  val close : t -> unit

  (* `withFile path f` opens `path`, runs `f mbt`, and closes `mbt` on exit. *)
  val withFile : string -> (t -> 'a) -> 'a

  (* `withMemory f` creates an in-memory MBTiles database, runs `f mbt`, and closes it on exit. *)
  val withMemory : (t -> 'a) -> 'a

  (* ---- Metadata ---- *)

  (* `setMetadata (mbt, meta)` writes all present fields of `meta` into the `metadata` table.

     Raises: `GisError.GisError` or `Sqlite.SqliteError` on invalid values or SQL errors. *)
  val setMetadata : t * metadata -> unit

  (* `getMetadata mbt` reads and parses the `metadata` table into a typed `metadata` record.

     Raises: `GisError.GisError` with `FormatError` on malformed `bounds`, `center`, zoom, or `json` fields. *)
  val getMetadata : t -> metadata

  (* `setMetadataValue (mbt, key, value)` inserts or updates a single `(key, value)` row in `metadata`. *)
  val setMetadataValue : t * string * string -> unit

  (* `getMetadataValue (mbt, key)` looks up `key` in the `metadata` table. *)
  val getMetadataValue : t * string -> string option

  (* `allMetadata mbt` returns all `(name, value)` pairs from `metadata` ordered by name. *)
  val allMetadata : t -> (string * string) list

  (* ---- Tiles (TMS and XYZ coordinates) ---- *)

  (* `putTile (mbt, tile, data)` stores tile `data` at native MBTiles TMS coordinate `tile`.

     Raises: `GisError.GisError` on invalid `tile` coordinates or oversized `data`. *)
  val putTile : t * TileGrid.tile * Word8Vector.vector -> unit

  (* `getTile (mbt, tile)` reads tile bytes at native MBTiles TMS coordinate `tile`, if present.

     Raises: `GisError.GisError` on invalid `tile` coordinates or oversized blob. *)
  val getTile : t * TileGrid.tile -> Word8Vector.vector option

  (* `putTileXyz (mbt, tile, data)` flips XYZ `tile` to TMS row order and stores `data`.

     Raises: `GisError.GisError` on invalid `tile` coordinates or oversized `data`. *)
  val putTileXyz : t * TileGrid.tile * Word8Vector.vector -> unit

  (* `getTileXyz (mbt, tile)` flips XYZ `tile` to TMS row order and reads tile bytes, if present.

     Raises: `GisError.GisError` on invalid `tile` coordinates or oversized blob. *)
  val getTileXyz : t * TileGrid.tile -> Word8Vector.vector option

  (* `deleteTile (mbt, tile)` deletes the tile at native TMS coordinate `tile`. *)
  val deleteTile : t * TileGrid.tile -> unit

  (* `deleteTileXyz (mbt, tile)` deletes the tile at XYZ coordinate `tile` (via TMS flip). *)
  val deleteTileXyz : t * TileGrid.tile -> unit

  (* `tileCount mbt` returns the total number of tiles in the `tiles` table. *)
  val tileCount : t -> int

  (* `zoomLevels mbt` returns all distinct `zoom_level` values present in `tiles` in ascending order. *)
  val zoomLevels : t -> int list

  (* `foldTiles (mbt, f, init)` streams all tiles (in TMS coordinates) through `f` in `O(1)` memory.

     Raises: `GisError.GisError` on invalid tile coordinates or oversized tile payloads. *)
  val foldTiles : t * ({tile : TileGrid.tile, data : Word8Vector.vector} * 'a -> 'a) * 'a -> 'a

  (* `foldTilesXyz (mbt, f, init)` streams all tiles converted to XYZ coordinates through `f`.

     Raises: `GisError.GisError` on invalid tile coordinates or oversized tile payloads. *)
  val foldTilesXyz : t * ({tile : TileGrid.tile, data : Word8Vector.vector} * 'a -> 'a) * 'a -> 'a
end
