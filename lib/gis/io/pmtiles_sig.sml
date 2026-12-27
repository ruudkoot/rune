(* PMTiles v3 single-file cloud-native Hilbert-indexed tile archive reader and
   writer for `lib/gis/io`.

   Area: Geospatial and GIS

   See also: `TILE_GRID`, `GEO_INDEX`, `MVT`, `GIS_LIMITS` *)
signature PM_TILES =
sig
  (* Compression algorithm used for PMTiles internal metadata/directories or tile payloads. *)
  datatype compression =
      UnknownCompression
    | None
    | Gzip
    | Brotli
    | Zstd

  (* Tile payload media type declared in the PMTiles v3 header. *)
  datatype tile_type =
      UnknownType
    | Mvt
    | Png
    | Jpeg
    | Webp
    | Avif

  (* Parsed 127-byte PMTiles v3 archive header. *)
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

  (* Single run-length encoded directory entry (`runLength = 0` denotes a leaf directory). *)
  type dir_entry = {
    tileId : Word64.word,
    offset : IntInf.int,
    length : IntInf.int,
    runLength : IntInf.int
  }

  (* Options controlling PMTiles reading and bomb-resistance limits. *)
  type read_options = {
    limits : GisLimits.limits
  }

  (* Options controlling PMTiles v3 archive creation and compression. *)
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

  (* Default reader options enforcing `GisLimits.defaults`.

     Example: `#maxInputBytes (#limits PmTiles.defaultReadOptions) = IntInf.fromInt 4194304` *)
  val defaultReadOptions : read_options

  (* Default writer options using `Gzip` internal and tile compression for `Mvt` tiles.

     Example: `#tileCompression PmTiles.defaultWriteOptions = PmTiles.Gzip` *)
  val defaultWriteOptions : write_options

  (* ---- PMTiles v3 Hilbert TileID mapping ---- *)

  (* `zxyToTileId tile` maps Web Mercator `{z, x, y}` (`0 <= z <= 29`) to its 64-bit Hilbert PMTiles v3 TileID.

     Raises: `GisError.GisError` with `InvalidGridCell` if `tile` is out of range.

     Example: `PmTiles.zxyToTileId {z = 0, x = 0, y = 0} = 0w0 andalso PmTiles.zxyToTileId {z = 1, x = 0, y = 0} = 0w1` *)
  val zxyToTileId : TileGrid.tile -> Word64.word

  (* `tileIdToZxy tileId` decodes a PMTiles v3 TileID back to `{z, x, y}`.

     Raises: `GisError.GisError` with `InvalidGridCell` if `tileId` exceeds zoom 29.

     Example: `PmTiles.tileIdToZxy (PmTiles.zxyToTileId {z = 5, x = 17, y = 11}) = {z = 5, x = 17, y = 11}` *)
  val tileIdToZxy : Word64.word -> TileGrid.tile

  (* ---- Archive writing ---- *)

  (* `encode opts tiles` writes a complete PMTiles v3 archive into a `Word8Vector.vector`.

     Deduplicates identical tile payloads and run-length encodes contiguous runs.

     Raises: `GisError.GisError` with `InvalidGridCell` or `FormatError`.

     Example: `let val data = PmTiles.encode PmTiles.defaultWriteOptions [({z = 0, x = 0, y = 0}, Byte.stringToBytes "mvt")] val r = PmTiles.openReader PmTiles.defaultReadOptions (ByteSource.fromBytes data) in PmTiles.getTile (r, {z = 0, x = 0, y = 0}) = SOME (Byte.stringToBytes "mvt") end` *)
  val encode : write_options -> (TileGrid.tile * Word8Vector.vector) list -> Word8Vector.vector

  (* `writeToSink opts sink tiles` writes a PMTiles v3 archive directly to `ByteSink.sink` `sink`.

     Raises: `GisError.GisError` with `InvalidGridCell` or `FormatError`. *)
  val writeToSink : write_options -> ByteSink.sink -> (TileGrid.tile * Word8Vector.vector) list -> unit

  (* `writeFile opts path tiles` atomically writes a PMTiles v3 archive to `path`. *)
  val writeFile : write_options -> string -> (TileGrid.tile * Word8Vector.vector) list -> unit

  (* ---- Random-access O(log n) reader ---- *)

  (* Random-access PMTiles v3 archive reader over `ByteSource.source`. *)
  type reader

  (* `openReader opts src` reads and validates the 127-byte header and root directory from `src`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`. *)
  val openReader : read_options -> ByteSource.source -> reader

  (* `openFile opts path` opens a `.pmtiles` file for O(log n) tile lookups.

     Raises: `GisError.GisError` or `IO.Io`. *)
  val openFile : read_options -> string -> reader

  (* `readerHeader r` returns the parsed 127-byte PMTiles v3 header of `r`. *)
  val readerHeader : reader -> header

  (* `readMetadata r` reads and decompresses the JSON metadata string from `r`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`. *)
  val readMetadata : reader -> string

  (* `getTile (r, xyz)` fetches and decompresses tile `xyz` via O(log n) directory/range reads, or `NONE` if absent.

     Raises: `GisError.GisError` with `InvalidGridCell`, `FormatError`, or `LimitExceeded`. *)
  val getTile : reader * TileGrid.tile -> Word8Vector.vector option

  (* `getTileFromSource opts src xyz` performs a one-shot O(log n) tile lookup directly over `ByteSource.source` `src`.

     Raises: `GisError.GisError` with `InvalidGridCell`, `FormatError`, or `LimitExceeded`. *)
  val getTileFromSource : read_options -> ByteSource.source -> TileGrid.tile -> Word8Vector.vector option

  (* `foldTiles r f init` folds `f ((xyz, bytes), acc)` over all addressed tiles in `r`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`. *)
  val foldTiles : reader -> ((TileGrid.tile * Word8Vector.vector) * 'a -> 'a) -> 'a -> 'a

  (* `closeReader r` closes `r` and releases any file-backed `ByteSource.source` (idempotent). *)
  val closeReader : reader -> unit
end
