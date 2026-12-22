(* SpatiaLite binary geometry BLOB codec and `idx_*` `SqliteRtree` spatial
   query interop built over `lib/sqlite` and `lib/gis`.

   Area: Geospatial and GIS

   See also: `GEO_PACKAGE`, `WKB`, `GEO_GEOM` *)
signature SPATIA_LITE =
sig
  (* An open SpatiaLite-compatible SQLite connection handle. *)
  type t

  (* Decoded SpatiaLite binary geometry BLOB with header MBR and SRID metadata. *)
  type decoded_blob = {
    srid : int,
    mbr : GeoGeom.bbox,
    compressed : bool,
    geom : GeoGeom.t
  }

  (* Entry from the SpatiaLite `geometry_columns` metadata table. *)
  type geometry_column = {
    tableName : string,
    columnName : string,
    geometryType : int,
    coordDim : GeoGeom.dim,
    srid : int,
    spatialIndexEnabled : int
  }

  (* Feature row decoded from a SpatiaLite spatial table. *)
  type row = {
    pkid : Int64.int,
    geometry : GeoGeom.t option,
    properties : (string * SqliteValue.value) list
  }

  (* ---- SpatiaLite binary geometry BLOB codec ---- *)

  (* `isSpatiaLiteBlob bytes` returns `true` iff `bytes` carries SpatiaLite's `0x00`/`0x7C`/`0xFE` framing.

     Example: `SpatiaLite.isSpatiaLiteBlob (SpatiaLite.encodeBlob Binary.LittleEndian (GeoGeom.point (GeoGeom.xy (1.0, 2.0))))` *)
  val isSpatiaLiteBlob : Word8Vector.vector -> bool

  (* `isCompressedBlob bytes` returns `true` if `bytes` has a SpatiaLite header whose geometry type has the compressed flag set.

     Example: `not (SpatiaLite.isCompressedBlob (SpatiaLite.encodeBlob Binary.LittleEndian (GeoGeom.point (GeoGeom.xy (1.0, 2.0)))))` *)
  val isCompressedBlob : Word8Vector.vector -> bool

  (* `decodeBlob bytes` decodes an uncompressed SpatiaLite binary geometry BLOB using `GisLimits.defaults`.

     Raises: `GisError.GisError` on malformed framing, compressed blobs, truncation, or exceeded limits.

     Example: `GeoGeom.geomTypeName (SpatiaLite.decodeBlob (SpatiaLite.encodeBlob Binary.LittleEndian (GeoGeom.point (GeoGeom.xy (3.0, 4.0))))) = "Point"` *)
  val decodeBlob : Word8Vector.vector -> GeoGeom.t

  (* `decodeBlobWith lim bytes` decodes a SpatiaLite binary geometry BLOB under explicit resource limits `lim`.

     Raises: `GisError.GisError` on malformed framing, compressed blobs, truncation, or exceeded limits. *)
  val decodeBlobWith : GisLimits.limits -> Word8Vector.vector -> decoded_blob

  (* `encodeBlob order g` encodes `g` as an uncompressed SpatiaLite binary geometry BLOB in byte order `order`.

     Example: `Word8Vector.sub (SpatiaLite.encodeBlob Binary.LittleEndian (GeoGeom.point (GeoGeom.xy (1.0, 2.0))), 0) = 0wx00` *)
  val encodeBlob : Binary.order -> GeoGeom.t -> Word8Vector.vector

  (* ---- Database lifecycle and metadata ---- *)

  (* `openFile path` opens an existing SpatiaLite SQLite database at `path` for reading and writing.

     Raises: `Sqlite.SqliteError` on open errors. *)
  val openFile : string -> t

  (* `openFileReadOnly path` opens an existing SpatiaLite SQLite database at `path` in read-only mode.

     Raises: `Sqlite.SqliteError` on open errors. *)
  val openFileReadOnly : string -> t

  (* `openWithLimits lim {path, readOnly}` opens an existing SpatiaLite database under explicit `lim`.

     Raises: `GisError.GisError` or `Sqlite.SqliteError` on invalid limits or open errors. *)
  val openWithLimits : GisLimits.limits -> {path : string, readOnly : bool} -> t

  (* `openMemory ()` creates an in-memory SpatiaLite-compatible database with `spatial_ref_sys` and `geometry_columns`.

     Example: `let val s = SpatiaLite.openMemory () val cols = SpatiaLite.listGeometryColumns s in SpatiaLite.close s; null cols end` *)
  val openMemory : unit -> t

  (* `fromDb conn` wraps an existing `Sqlite.db` handle as a SpatiaLite handle. *)
  val fromDb : Sqlite.db -> t

  (* `fromDbWithLimits lim conn` wraps `conn` as a SpatiaLite handle under explicit `lim`.

     Raises: `GisError.GisError` on invalid limits. *)
  val fromDbWithLimits : GisLimits.limits -> Sqlite.db -> t

  (* `db sp` returns the underlying `Sqlite.db` handle. *)
  val db : t -> Sqlite.db

  (* `limits sp` returns the `GisLimits.limits` configured on `sp`. *)
  val limits : t -> GisLimits.limits

  (* `close sp` closes the underlying SQLite connection if owned by this handle. *)
  val close : t -> unit

  (* `withFile path f` opens `path`, runs `f sp`, and closes `sp` on exit. *)
  val withFile : string -> (t -> 'a) -> 'a

  (* `initMetadata sp` ensures `spatial_ref_sys` and `geometry_columns` metadata tables exist on `sp`. *)
  val initMetadata : t -> unit

  (* `registerGeometryColumn (sp, spec)` registers a geometry column and optionally creates its `idx_*` R-tree table.

     Raises: `GisError.GisError` or `Sqlite.SqliteError` on invalid identifiers or SQL errors. *)
  val registerGeometryColumn : t * {
    tableName : string,
    columnName : string,
    geometryType : int,
    coordDim : GeoGeom.dim,
    srid : int,
    createRtree : bool
  } -> unit

  (* `listGeometryColumns sp` returns all registered geometry columns from `geometry_columns`. *)
  val listGeometryColumns : t -> geometry_column list

  (* `hasSpatialIndex (sp, tableName, geomColumn)` returns `true` iff `idx_<table>_<geom>` exists. *)
  val hasSpatialIndex : t * string * string -> bool

  (* `rebuildSpatialIndex (sp, spec)` creates/repopulates the `idx_<table>_<geom>` `SqliteRtree` from table rows.

     Raises: `GisError.GisError` or `Sqlite.SqliteError` on invalid blobs or SQL errors. *)
  val rebuildSpatialIndex : t * {
    tableName : string,
    pkColumn : string,
    geomColumn : string
  } -> unit

  (* `queryBbox (sp, spec)` queries rows intersecting `bbox`, accelerating via `idx_<table>_<geom>` when present.

     Raises: `GisError.GisError` or `Sqlite.SqliteError` on invalid blobs, limits, or SQL errors. *)
  val queryBbox : t * {
    tableName : string,
    pkColumn : string,
    geomColumn : string,
    bbox : GeoGeom.bbox
  } -> row list

  (* `queryAll (sp, spec)` reads and decodes all rows from `tableName`.

     Raises: `GisError.GisError` or `Sqlite.SqliteError` on invalid blobs, limits, or SQL errors. *)
  val queryAll : t * {
    tableName : string,
    pkColumn : string,
    geomColumn : string
  } -> row list
end
