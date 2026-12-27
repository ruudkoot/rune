(* Structured error codes and exceptions for `lib/gis`.

   Area: Geospatial and GIS

   See also: `GIS_LIMITS`, `GEO_GEOM` *)
signature GIS_ERROR =
sig
  (* Machine-readable classification of geospatial errors across `lib/gis`. *)
  datatype error_code =
      InvalidGeometry   (* Malformed, empty where disallowed, or topologically invalid geometry. *)
    | InvalidWkt        (* Syntax, token, or numeric error in WKT/EWKT text. *)
    | InvalidWkb        (* Truncated, malformed, or unsupported WKB/EWKB/GPKG binary payload. *)
    | InvalidCrs        (* Unknown, malformed, or mismatched coordinate reference system. *)
    | ProjectionDomain  (* Coordinate outside the valid mathematical domain of a projection. *)
    | DatumUnsupported  (* Unsupported datum transformation or shift grid. *)
    | InvalidGridCell   (* Malformed or out-of-range DGGS cell identifier or coordinate. *)
    | TopologyError     (* Planar or spherical topological operation failure. *)
    | LimitExceeded     (* Input or intermediate allocation exceeded `GisLimits.limits`. *)
    | FormatError       (* Malformed external format or polyline encoding. *)
    | InvalidConfig     (* Invalid limits or configuration parameter. *)
    | InvalidInput      (* Negative count or invalid scalar input argument. *)

  (* Structured diagnostic payload carried by `GisError`. *)
  type error = {
    code : error_code,
    message : string,
    detail : string option
  }

  (* Raised on geospatial parse, validation, projection, topology, or limit failures. *)
  exception GisError of error

  (* `codeName c` returns the canonical constructor name for `c`.

     Example: `GisError.codeName GisError.InvalidWkt = "InvalidWkt"` *)
  val codeName : error_code -> string

  (* `toString err` formats an error record `{code, message, detail}` as a single-line diagnostic.

     Example: `GisError.toString {code = GisError.InvalidWkb, message = "truncated", detail = NONE} = "InvalidWkb: truncated"` *)
  val toString : error -> string

  (* `exnToString ex` formats `ex` using `toString` for `GisError` and `General.exnMessage` otherwise.

     Example: `GisError.exnToString (GisError.GisError {code = GisError.FormatError, message = "bad", detail = SOME "offset 2"}) = "FormatError: bad (offset 2)"` *)
  val exnToString : exn -> string

  (* `fail (c, msg)` raises `GisError {code = c, message = msg, detail = NONE}`.

     Raises: `GisError` always. *)
  val fail : error_code * string -> 'a

  (* `failDetail (c, msg, det)` raises `GisError {code = c, message = msg, detail = SOME det}`.

     Raises: `GisError` always. *)
  val failDetail : error_code * string * string -> 'a
end
