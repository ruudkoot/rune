(* OGC PROJJSON 0.7 bidirectional codec (`Json.value <-> Crs.t`).

   Area: Geospatial and GIS

   See also: `CRS`, `PROJ`, `GEO_JSON` *)
signature PROJ_JSON =
sig
  (* `fromJson lim v` decodes a PROJJSON 0.7 `Json.value` into `Crs.t` under limits `lim`.

     Supports `GeographicCRS`, `GeodeticCRS`, `ProjectedCRS`, `VerticalCRS`,
     `EngineeringCRS`, `CompoundCRS`, and `BoundCRS` (Helmert 3/7/14 and grid shifts).

     Raises: `GisError.GisError` with `InvalidCrs`, `FormatError`, or `LimitExceeded`. *)
  val fromJson : GisLimits.limits -> Json.value -> Crs.t

  (* `toJson crs` encodes `crs` as an OGC PROJJSON 0.7 `Json.value`.

     Example: `Json.member ("type", ProjJson.toJson Crs.wgs84) = SOME (Json.String "GeographicCRS")` *)
  val toJson : Crs.t -> Json.value

  (* `fromString s` parses PROJJSON 0.7 text `s` into `Crs.t` using `GisLimits.defaults`.

     Raises: `GisError.GisError` with `InvalidCrs`, `FormatError`, or `LimitExceeded`.

     Example: `Crs.epsgCode (ProjJson.fromString (ProjJson.toString Crs.wgs84)) = SOME 4326` *)
  val fromString : string -> Crs.t

  (* `fromStringWith lim s` parses PROJJSON 0.7 text `s` under explicit resource limits `lim`.

     Raises: `GisError.GisError` with `InvalidCrs`, `FormatError`, or `LimitExceeded`. *)
  val fromStringWith : GisLimits.limits -> string -> Crs.t

  (* `toString crs` encodes `crs` as compact PROJJSON 0.7 text.

     Example: `String.isSubstring "\"ProjectedCRS\"" (ProjJson.toString Crs.webMercator)` *)
  val toString : Crs.t -> string

  (* `toPretty indent crs` encodes `crs` as indented PROJJSON 0.7 text with `indent` spaces per level. *)
  val toPretty : int -> Crs.t -> string
end
