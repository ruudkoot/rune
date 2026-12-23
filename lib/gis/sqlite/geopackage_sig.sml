(* OGC GeoPackage 1.3/1.4 vector, spatial index, and tile pyramid container
   built over `lib/sqlite` and `lib/gis`.

   Area: Geospatial and GIS

   See also: `WKB`, `CRS`, `MB_TILES`, `SPATIA_LITE` *)
signature GEO_PACKAGE =
sig
  (* An open OGC GeoPackage database handle. *)
  type t

  (* Column types supported for user-defined GeoPackage feature attributes. *)
  datatype col_type =
      ColText
    | ColInteger
    | ColReal
    | ColBlob
    | ColBoolean

  (* Definition of a non-geometry attribute column on a feature table. *)
  type column_def = {
    name : string,
    colType : col_type,
    notNull : bool
  }

  (* Typed attribute value stored in or read from a GeoPackage feature row. *)
  datatype property_value =
      PropNull
    | PropText of string
    | PropInt of Int64.int
    | PropReal of real
    | PropBlob of Word8Vector.vector
    | PropBool of bool

  (* Entry in the `gpkg_spatial_ref_sys` catalog table. *)
  type srs_entry = {
    srsName : string,
    srsId : int,
    organization : string,
    organizationCoordsysId : int,
    definition : string,
    description : string option,
    definition12063 : string option
  }

  (* Entry in the `gpkg_contents` metadata table. *)
  type content_entry = {
    tableName : string,
    dataType : string,
    identifier : string option,
    description : string,
    lastChange : string,
    bounds : GeoGeom.bbox option,
    srsId : int option
  }

  (* Entry in the `gpkg_geometry_columns` catalog table. *)
  type geometry_column = {
    tableName : string,
    columnName : string,
    geometryTypeName : string,
    srsId : int,
    hasZ : bool,
    hasM : bool
  }

  (* Feature row decoded from a GeoPackage vector feature table. *)
  type feature = {
    fid : Int64.int,
    geometry : GeoGeom.t option,
    properties : (string * property_value) list
  }

  (* Specification for creating a GeoPackage vector feature table. *)
  type feature_table_spec = {
    tableName : string,
    fidColumn : string,
    geomColumn : string,
    geometryType : string,
    srsId : int,
    hasZ : bool,
    hasM : bool,
    columns : column_def list,
    spatialIndex : bool
  }

  (* Entry in `gpkg_tile_matrix_set` describing a tile pyramid extent. *)
  type tile_matrix_set = {
    tableName : string,
    srsId : int,
    bounds : GeoGeom.bbox
  }

  (* Entry in `gpkg_tile_matrix` describing a single zoom level grid. *)
  type tile_matrix = {
    tableName : string,
    zoomLevel : int,
    matrixWidth : int,
    matrixHeight : int,
    tileWidth : int,
    tileHeight : int,
    pixelXSize : real,
    pixelYSize : real
  }

  (* ---- Constants and lifecycle ---- *)

  (* SQLite `application_id` for OGC GeoPackage 1.2+ (`0x47504B47`, `"GPKG"`).

     Example: `GeoPackage.applicationId = 0x47504B47` *)
  val applicationId : int

  (* SQLite `user_version` for OGC GeoPackage 1.4 (`10400`).

     Example: `GeoPackage.userVersion14 = 10400` *)
  val userVersion14 : int

  (* `create path` creates a GeoPackage 1.4 database at `path` with core tables and OGC scalar functions.

     Raises: `GisError.GisError` or `Sqlite.SqliteError` on I/O or schema errors. *)
  val create : string -> t

  (* `createWithLimits lim path` creates a GeoPackage 1.4 database at `path` enforcing `lim`.

     Raises: `GisError.GisError` or `Sqlite.SqliteError` on invalid limits or I/O errors. *)
  val createWithLimits : GisLimits.limits -> string -> t

  (* `openFile path` opens an existing GeoPackage database at `path` for reading and writing.

     Registers the five OGC R-tree trigger functions (`ST_MinX`, `ST_MaxX`, `ST_MinY`, `ST_MaxY`, `ST_IsEmpty`).

     Raises: `GisError.GisError` on invalid GeoPackage headers or missing catalog tables; `Sqlite.SqliteError` on open errors. *)
  val openFile : string -> t

  (* `openFileReadOnly path` opens an existing GeoPackage database at `path` in read-only mode.

     Raises: `GisError.GisError` or `Sqlite.SqliteError` on open or format errors. *)
  val openFileReadOnly : string -> t

  (* `openWithLimits lim {path, readOnly}` opens an existing GeoPackage under explicit `lim`.

     Raises: `GisError.GisError` or `Sqlite.SqliteError` on invalid headers, limits, or I/O errors. *)
  val openWithLimits : GisLimits.limits -> {path : string, readOnly : bool} -> t

  (* `openMemory ()` creates an in-memory GeoPackage 1.4 database with core tables and OGC scalar functions.

     Example: `let val g = GeoPackage.openMemory () val ok = isSome (GeoPackage.getSrs (g, 4326)) in GeoPackage.close g; ok end` *)
  val openMemory : unit -> t

  (* `fromDb conn` wraps an open `Sqlite.db` handle as a GeoPackage and registers the OGC scalar functions.

     Raises: `GisError.GisError` if `conn` carries a non-GeoPackage non-zero `application_id`. *)
  val fromDb : Sqlite.db -> t

  (* `fromDbWithLimits lim conn` wraps `conn` as a GeoPackage under explicit `lim`.

     Raises: `GisError.GisError` on invalid limits or non-GeoPackage `application_id`. *)
  val fromDbWithLimits : GisLimits.limits -> Sqlite.db -> t

  (* `db gpkg` returns the underlying `Sqlite.db` connection. *)
  val db : t -> Sqlite.db

  (* `limits gpkg` returns the `GisLimits.limits` configured on `gpkg`. *)
  val limits : t -> GisLimits.limits

  (* `close gpkg` closes the underlying SQLite connection. *)
  val close : t -> unit

  (* `withFile path f` opens `path`, runs `f gpkg`, and closes `gpkg` on return or raise. *)
  val withFile : string -> (t -> 'a) -> 'a

  (* `withMemory f` creates an in-memory GeoPackage, runs `f gpkg`, and closes it on exit. *)
  val withMemory : (t -> 'a) -> 'a

  (* `registerOgcFunctions lim conn` registers `ST_MinX`, `ST_MaxX`, `ST_MinY`, `ST_MaxY`, and `ST_IsEmpty` on `conn`. *)
  val registerOgcFunctions : GisLimits.limits -> Sqlite.db -> unit

  (* ---- Spatial reference systems and metadata ---- *)

  (* `getSrs (gpkg, srsId)` looks up `srsId` in `gpkg_spatial_ref_sys`. *)
  val getSrs : t * int -> srs_entry option

  (* `upsertSrs (gpkg, entry)` inserts or updates `entry` in `gpkg_spatial_ref_sys`.

     Raises: `GisError.GisError` or `Sqlite.SqliteError` on constraint or write errors. *)
  val upsertSrs : t * srs_entry -> unit

  (* `ensureCrs (gpkg, crs)` ensures `crs` is recorded in `gpkg_spatial_ref_sys` and returns its `srs_id`.

     Raises: `GisError.GisError` or `Sqlite.SqliteError` on database write errors. *)
  val ensureCrs : t * Crs.t -> int

  (* `listContents gpkg` returns all rows from `gpkg_contents`. *)
  val listContents : t -> content_entry list

  (* `getContent (gpkg, tableName)` returns the `gpkg_contents` entry for `tableName`, if present. *)
  val getContent : t * string -> content_entry option

  (* `listGeometryColumns gpkg` returns all rows from `gpkg_geometry_columns`. *)
  val listGeometryColumns : t -> geometry_column list

  (* `hasSpatialIndex (gpkg, tableName, geomCol)` returns `true` iff an `rtree_<table>_<geom>` index is registered. *)
  val hasSpatialIndex : t * string * string -> bool

  (* ---- Vector feature tables ---- *)

  (* `createFeatureTable (gpkg, spec)` creates a feature table, registers metadata, and optionally creates an R-tree index.

     Raises: `GisError.GisError` or `Sqlite.SqliteError` on invalid identifiers or schema conflicts. *)
  val createFeatureTable : t * feature_table_spec -> unit

  (* `createSpatialIndex (gpkg, tableName, geomCol)` creates OGC 1.4 R-tree virtual table and triggers for `tableName`.

     Raises: `GisError.GisError` or `Sqlite.SqliteError` if the table or column is missing. *)
  val createSpatialIndex : t * string * string -> unit

  (* `insertFeature (gpkg, tableName, feat)` inserts one feature and returns its assigned `fid`.

     Raises: `GisError.GisError` on SRID mismatch or invalid data; `Sqlite.SqliteError` on SQL errors. *)
  val insertFeature : t * string * {
    geometry : GeoGeom.t option,
    properties : (string * property_value) list
  } -> Int64.int

  (* `insertFeatures (gpkg, tableName, feats)` inserts `feats` inside a transaction and returns assigned `fid`s.

     Raises: `GisError.GisError` or `Sqlite.SqliteError` on SRID mismatch or SQL errors. *)
  val insertFeatures : t * string * {
    geometry : GeoGeom.t option,
    properties : (string * property_value) list
  } list -> Int64.int list

  (* `updateFeature (gpkg, tableName, fid, feat)` updates geometry and properties for `fid`.

     Raises: `GisError.GisError` or `Sqlite.SqliteError` on SRID mismatch, missing row, or SQL errors. *)
  val updateFeature : t * string * Int64.int * {
    geometry : GeoGeom.t option,
    properties : (string * property_value) list
  } -> unit

  (* `deleteFeature (gpkg, tableName, fid)` deletes feature `fid` from `tableName`.

     Raises: `GisError.GisError` or `Sqlite.SqliteError` on missing table or SQL errors. *)
  val deleteFeature : t * string * Int64.int -> unit

  (* `getFeature (gpkg, tableName, fid)` retrieves a single feature by `fid`.

     Raises: `GisError.GisError` on corrupt geometry blobs or exceeded limits. *)
  val getFeature : t * string * Int64.int -> feature option

  (* `featureCount (gpkg, tableName)` returns the number of rows in `tableName`.

     Raises: `GisError.GisError` or `Sqlite.SqliteError` if `tableName` is not a registered feature table. *)
  val featureCount : t * string -> int

  (* `queryAll (gpkg, tableName)` decodes and returns all features from `tableName`.

     Raises: `GisError.GisError` on corrupt geometry blobs or exceeded limits. *)
  val queryAll : t * string -> feature list

  (* `queryBbox (gpkg, tableName, bbox)` returns features intersecting `bbox`, using `rtree_*` when present.

     Raises: `GisError.GisError` on corrupt geometry blobs or exceeded limits. *)
  val queryBbox : t * string * GeoGeom.bbox -> feature list

  (* `foldFeatures (gpkg, tableName, f, init)` folds over all features in `tableName` in `O(1)` memory.

     Raises: `GisError.GisError` on corrupt geometry blobs or exceeded limits. *)
  val foldFeatures : t * string * (feature * 'a -> 'a) * 'a -> 'a

  (* ---- Tile pyramid tables ---- *)

  (* `createTilePyramid (gpkg, spec)` creates a GeoPackage tile pyramid table and matrix metadata.

     Raises: `GisError.GisError` or `Sqlite.SqliteError` on invalid spec or schema conflicts. *)
  val createTilePyramid : t * {
    tableName : string,
    srsId : int,
    bounds : GeoGeom.bbox,
    tileWidth : int,
    tileHeight : int,
    matrices : {
      zoomLevel : int,
      matrixWidth : int,
      matrixHeight : int,
      pixelXSize : real,
      pixelYSize : real
    } list
  } -> unit

  (* `getTileMatrixSet (gpkg, tableName)` returns the `gpkg_tile_matrix_set` entry for `tableName`. *)
  val getTileMatrixSet : t * string -> tile_matrix_set option

  (* `listTileMatrices (gpkg, tableName)` returns all `gpkg_tile_matrix` entries for `tableName` ordered by zoom. *)
  val listTileMatrices : t * string -> tile_matrix list

  (* `listZoomLevels (gpkg, tableName)` returns sorted zoom levels configured for tile pyramid `tableName`. *)
  val listZoomLevels : t * string -> int list

  (* `putTile (gpkg, tableName, tile)` inserts or replaces tile bytes at `(zoom, col, row)`.

     Raises: `GisError.GisError` if tile bytes exceed `limits`; `Sqlite.SqliteError` on SQL errors. *)
  val putTile : t * string * {zoom : int, col : int, row : int, data : Word8Vector.vector} -> unit

  (* `getTile (gpkg, tableName, {zoom, col, row})` fetches tile bytes at `(zoom, col, row)`, if present.

     Raises: `GisError.GisError` if decoded tile exceeds `limits`. *)
  val getTile : t * string * {zoom : int, col : int, row : int} -> Word8Vector.vector option

  (* `deleteTile (gpkg, tableName, {zoom, col, row})` deletes the tile at `(zoom, col, row)`. *)
  val deleteTile : t * string * {zoom : int, col : int, row : int} -> unit
end
