(* Google Encoded Polyline (precision 5) and Valhalla/OSRM Polyline6 (precision 6)
   coordinate sequence codec for `lib/gis`.

   Coordinates use `(x = longitude, y = latitude)` in `GeoGeom.coord`, encoded
   on the wire in `(latitude, longitude)` order per the Google Polyline algorithm.

   Area: Geospatial and GIS

   See also: `GEO_GEOM`, `GIS_LIMITS` *)
signature POLYLINE =
sig
  (* `encode coords` encodes `coords` using Google Encoded Polyline precision `5`.

     Raises: `GisError.GisError` if any coordinate is non-finite.

     Example: `Polyline.encode (Vector.fromList [GeoGeom.xy (~120.2, 38.5), GeoGeom.xy (~120.95, 40.7), GeoGeom.xy (~126.453, 43.252)]) = "_p~iF~ps|U_ulLnnqC_mqNvxq\096@"` *)
  val encode : GeoGeom.coord vector -> string

  (* `decode s` decodes a Google Encoded Polyline (precision `5`) string into coordinates.

     Raises: `GisError.GisError` on malformed characters, truncated deltas, or exceeded limits.

     Example: `Vector.length (Polyline.decode "_p~iF~ps|U_ulLnnqC_mqNvxq\096@") = 3` *)
  val decode : string -> GeoGeom.coord vector

  (* `encodeWithPrecision p coords` encodes `coords` at decimal precision `p` (`0 <= p <= 8`).

     Raises: `GisError.GisError` if `p` is outside `[0, 8]` or any coordinate is non-finite.

     Example: `Polyline.encodeWithPrecision 6 (Vector.fromList [GeoGeom.xy (~120.2, 38.5)]) = "_izlhA~rlgdF"` *)
  val encodeWithPrecision : int -> GeoGeom.coord vector -> string

  (* `decodeWithPrecision p s` decodes a polyline string `s` encoded at precision `p` (`0 <= p <= 8`).

     Raises: `GisError.GisError` on invalid precision, malformed bytes, truncation, or exceeded limits. *)
  val decodeWithPrecision : int -> string -> GeoGeom.coord vector

  (* `decodeWith limits p s` decodes polyline `s` at precision `p` enforcing explicit `limits`.

     Raises: `GisError.GisError` with `LimitExceeded` or `FormatError` on invalid input. *)
  val decodeWith : GisLimits.limits -> int -> string -> GeoGeom.coord vector

  (* `encode6 coords` encodes `coords` in Valhalla/OSRM Polyline6 format (precision `6`). *)
  val encode6 : GeoGeom.coord vector -> string

  (* `decode6 s` decodes a Valhalla/OSRM Polyline6 string (precision `6`). *)
  val decode6 : string -> GeoGeom.coord vector

  (* `encodeGeom p g` encodes a `GeoGeom.LineString` geometry at precision `p`.

     Raises: `GisError.GisError` if `g` is not a `LineString` or contains non-finite coordinates. *)
  val encodeGeom : int -> GeoGeom.t -> string

  (* `decodeToGeom p s` decodes polyline string `s` at precision `p` into a `GeoGeom.LineString`. *)
  val decodeToGeom : int -> string -> GeoGeom.t
end
