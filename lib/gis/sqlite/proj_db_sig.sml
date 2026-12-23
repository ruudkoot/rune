(* Read-only query interface over standard PROJ proj.db SQLite catalogs,
   loading EPSG/ESRI/IAU CRSs into `Crs.t` and `Crs.registry`.

   Area: Geospatial and GIS

   See also: `CRS`, `PROJ`, `GEODESY` *)
signature PROJ_DB =
sig
  (* An open read-only PROJ proj.db catalog handle. *)
  type t

  (* Summary count of non-deprecated CRSs grouped by authority namespace. *)
  type authority_summary = {
    authority : string,
    crsCount : int
  }

  (* Lightweight catalog entry returned by `searchByName` and `listCrs`. *)
  type crs_record = {
    authority : string,
    code : int,
    name : string,
    crsType : string,
    deprecated : bool
  }

  (* ---- Lifecycle ---- *)

  (* `openFile path` opens an existing PROJ proj.db SQLite file at `path` in read-only mode.

     Raises: `GisError.GisError` if `path` lacks core PROJ tables; `Sqlite.SqliteError` on open errors. *)
  val openFile : string -> t

  (* `openWithLimits lim path` opens a PROJ proj.db file at `path` enforcing resource limits `lim`.

     Raises: `GisError.GisError` or `Sqlite.SqliteError` on invalid limits, missing tables, or I/O errors. *)
  val openWithLimits : GisLimits.limits -> string -> t

  (* `fromDb conn` wraps an already-open `Sqlite.db` containing a PROJ proj.db schema.

     Raises: `GisError.GisError` if required PROJ tables (`ellipsoid`, `geodetic_datum`, `geodetic_crs`, `projected_crs`) are absent. *)
  val fromDb : Sqlite.db -> t

  (* `fromDbWithLimits lim conn` wraps `conn` as a `ProjDb` handle under explicit `lim`.

     Raises: `GisError.GisError` on invalid limits or missing PROJ schema tables. *)
  val fromDbWithLimits : GisLimits.limits -> Sqlite.db -> t

  (* `db pdb` returns the underlying `Sqlite.db` connection. *)
  val db : t -> Sqlite.db

  (* `limits pdb` returns the `GisLimits.limits` configured on `pdb`. *)
  val limits : t -> GisLimits.limits

  (* `close pdb` closes the underlying SQLite connection if owned by this handle. *)
  val close : t -> unit

  (* `withFile path f` opens `path` read-only, runs `f pdb`, and closes `pdb` on exit. *)
  val withFile : string -> (t -> 'a) -> 'a

  (* ---- Catalog queries and CRS loading ---- *)

  (* `loadCrs (pdb, authority, code)` resolves `(authority, code)` (e.g. `("EPSG", 4326)`) into a `Crs.t`.

     Raises: `GisError.GisError` on malformed PROJ metadata; `Sqlite.SqliteError` on SQL errors. *)
  val loadCrs : t * string * int -> Crs.t option

  (* `loadEpsg (pdb, code)` is `loadCrs (pdb, "EPSG", code)`.

     Raises: `GisError.GisError` or `Sqlite.SqliteError` on malformed metadata or SQL errors. *)
  val loadEpsg : t * int -> Crs.t option

  (* `loadAllIntoRegistry (pdb, reg)` loads all non-deprecated CRSs from `pdb` and registers them in `reg`.

     Raises: `GisError.GisError` on exceeded limits or malformed metadata; `Sqlite.SqliteError` on SQL errors. *)
  val loadAllIntoRegistry : t * Crs.registry -> Crs.registry

  (* `loadAllWithOptions opts (pdb, reg)` loads matching CRSs from `pdb` into `reg` under `opts`.

     Raises: `GisError.GisError` or `Sqlite.SqliteError` on exceeded limits, malformed metadata, or SQL errors. *)
  val loadAllWithOptions : {
    includeDeprecated : bool,
    authorities : string list option
  } -> t * Crs.registry -> Crs.registry

  (* `listAuthorities pdb` returns distinct authority names and CRS counts from `pdb`. *)
  val listAuthorities : t -> authority_summary list

  (* `searchByName (pdb, substring)` performs a case-insensitive substring search over CRS names in `pdb`. *)
  val searchByName : t * string -> crs_record list

  (* `listCrs (pdb, opts)` lists CRS catalog summaries filtered by authority and deprecation flag. *)
  val listCrs : t * {
    authority : string option,
    includeDeprecated : bool,
    limit : int option
  } -> crs_record list
end
