(* OGC WKT 1.2, ISO 13249-3, and PostGIS EWKT parser and pretty-printer for `lib/gis`.

   Area: Geospatial and GIS

   See also: `GEO_GEOM`, `GIS_LIMITS`, `WKB` *)
signature WKT =
sig
  (* Configuration options for WKT/EWKT parsing and ISO curve linearization. *)
  type parse_options = {
    limits : GisLimits.limits,
    arcSegments : int,
    arcTolerance : real option
  }

  (* Configuration options for WKT/EWKT formatting. *)
  type write_options = {
    precision : int,
    ewkt : bool,
    prettyWidth : int option
  }

  (* Default parser options using `GisLimits.defaults` and `16` arc segments per quadrant.

     Example: `#arcSegments Wkt.defaultParseOptions = 16` *)
  val defaultParseOptions : parse_options

  (* Default writer options with 15 significant digits, EWKT SRID prefix enabled, and compact single-line output.

     Example: `#precision Wkt.defaultWriteOptions = 15 andalso #ewkt Wkt.defaultWriteOptions` *)
  val defaultWriteOptions : write_options

  (* `fromString s` parses WKT/EWKT text `s` using `defaultParseOptions`.

     Raises: `GisError.GisError` on syntax errors, non-finite numbers, or limit violations.

     Example: `GeoGeom.geomTypeName (Wkt.fromString "POINT (1 2)") = "Point"` *)
  val fromString : string -> GeoGeom.t

  (* `fromStringWith opts s` parses WKT/EWKT text `s` under explicit `opts`.

     Raises: `GisError.GisError` on invalid WKT, non-finite numeric literals, or exceeded limits.

     Example: `#srid (Wkt.fromStringWith Wkt.defaultParseOptions "SRID=4326;POINT (10 20)") = SOME 4326` *)
  val fromStringWith : parse_options -> string -> GeoGeom.t

  (* `toString g` formats geometry `g` as compact WKT (or EWKT when `srid` is `SOME _`).

     Raises: `GisError.GisError` if `g` contains non-finite coordinates.

     Example: `Wkt.toString (GeoGeom.point (GeoGeom.xy (1.0, 2.0))) = "POINT (1 2)"` *)
  val toString : GeoGeom.t -> string

  (* `toStringWith opts g` formats `g` according to `opts`.

     Raises: `GisError.GisError` if `g` contains non-finite coordinates or invalid precision. *)
  val toStringWith : write_options -> GeoGeom.t -> string

  (* `toDoc opts g` builds a `Pretty.doc` representation of `g` for width-aware layout. *)
  val toDoc : write_options -> GeoGeom.t -> unit Pretty.doc

  (* `toPretty width g` formats `g` laid out to target column `width`.

     Example: `String.isPrefix "POLYGON" (Wkt.toPretty 24 (Wkt.fromString "POLYGON ((0 0, 10 0, 10 10, 0 10, 0 0))"))` *)
  val toPretty : int -> GeoGeom.t -> string
end
