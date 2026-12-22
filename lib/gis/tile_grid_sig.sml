(* Web Mercator Slippy Map (XYZ/TMS/Quadkey), Open Location Code (Plus Codes),
   and Military Grid Reference System (MGRS/UTM/UPS) for `lib/gis`.

   Area: Geospatial and GIS

   See also: `GEOHASH`, `PROJ`, `CRS`, `GEO_GEOM` *)
signature TILE_GRID =
sig
  (* ---- Web Mercator Slippy Map (XYZ / TMS / Quadkey) ---- *)

  (* Slippy Map tile coordinate `{z, x, y}` at zoom level `z` in `0..29`. *)
  type tile = {
    z : int,
    x : int,
    y : int
  }

  (* `lonLatToTile zoom (lonDeg, latDeg)` maps WGS84 degrees to the containing XYZ tile at `zoom`.

     Clamps latitude to Web Mercator bounds `+/-85.05112877980659` and wraps longitude into `[-180, 180)`.

     Raises: `GisError.GisError` with `InvalidGridCell` if `zoom` is outside `0..29` or coordinates are invalid.

     Example: `lonLatToTile 0 (0.0, 0.0) = {z = 0, x = 0, y = 0}` *)
  val lonLatToTile : int -> real * real -> tile

  (* `tileToBounds tile` returns the WGS84 degree bounding box `{minX, minY, maxX, maxY}` of `tile`.

     Raises: `GisError.GisError` with `InvalidGridCell` if `tile` indices are out of range for `z`.

     Example: `let val b = tileToBounds {z = 0, x = 0, y = 0} in Real.abs (#minX b + 180.0) < 1.0e~9 andalso Real.abs (#maxX b - 180.0) < 1.0e~9 end` *)
  val tileToBounds : tile -> GeoGeom.bbox

  (* `tileToPolygon tile` returns the WGS84 `SRID = SOME 4326` polygon boundary of `tile`.

     Raises: `GisError.GisError` with `InvalidGridCell` if `tile` is invalid.

     Example: `GeoGeom.geomTypeName (tileToPolygon {z = 1, x = 0, y = 0}) = "Polygon"` *)
  val tileToPolygon : tile -> GeoGeom.t

  (* `xyzToTms tile` converts an XYZ top-down tile coordinate to a TMS bottom-up tile coordinate.

     Raises: `GisError.GisError` with `InvalidGridCell` if `tile` is invalid.

     Example: `xyzToTms {z = 2, x = 1, y = 0} = {z = 2, x = 1, y = 3}` *)
  val xyzToTms : tile -> tile

  (* `tmsToXyz tile` converts a TMS bottom-up tile coordinate to an XYZ top-down tile coordinate.

     Raises: `GisError.GisError` with `InvalidGridCell` if `tile` is invalid.

     Example: `tmsToXyz {z = 2, x = 1, y = 3} = {z = 2, x = 1, y = 0}` *)
  val tmsToXyz : tile -> tile

  (* `tileToQuadkey tile` encodes an XYZ tile into a Bing Maps Quadkey string of length `z`.

     Raises: `GisError.GisError` with `InvalidGridCell` if `tile` is invalid.

     Example: `tileToQuadkey {z = 3, x = 3, y = 5} = "213"` *)
  val tileToQuadkey : tile -> string

  (* `quadkeyToTile qk` decodes a Bing Maps Quadkey string (digits `'0'..'3'`, length `0..29`) to an XYZ tile.

     Raises: `GisError.GisError` with `InvalidGridCell` if `qk` contains invalid characters or is too long.

     Example: `quadkeyToTile "213" = {z = 3, x = 3, y = 5}` *)
  val quadkeyToTile : string -> tile

  (* `tilesForBounds zoom bbox` returns all XYZ tiles at `zoom` intersecting `bbox`.

     Enforces `GisLimits.defaults` (`#maxGridCells`).

     Raises: `GisError.GisError` with `InvalidGridCell`, `InvalidGeometry`, or `LimitExceeded`.

     Example: `Vector.length (tilesForBounds 1 {minX = ~10.0, minY = ~10.0, maxX = 10.0, maxY = 10.0}) = 4` *)
  val tilesForBounds : int -> GeoGeom.bbox -> tile vector

  (* `tilesForBoundsWith lim zoom bbox` returns intersecting XYZ tiles under explicit limits `lim`.

     Raises: `GisError.GisError` with `InvalidGridCell`, `InvalidGeometry`, or `LimitExceeded`. *)
  val tilesForBoundsWith : GisLimits.limits -> int -> GeoGeom.bbox -> tile vector

  (* ---- Open Location Code (Plus Codes) ---- *)

  (* Decoded Open Location Code bounds, center, and code length. *)
  type olc_area = {
    lonDeg : real,
    latDeg : real,
    bbox : GeoGeom.bbox,
    codeLength : int
  }

  (* `encodeOlc codeLength (lonDeg, latDeg)` encodes WGS84 `(lonDeg, latDeg)` as an Open Location Code.

     `codeLength` must be `2`, `4`, `6`, `8`, `10`, or `11..15`.

     Raises: `GisError.GisError` with `InvalidGridCell` on invalid `codeLength` or coordinates.

     Example: `encodeOlc 10 (8.536111, 47.365590) = "8FVC9G8P+6C"` *)
  val encodeOlc : int -> real * real -> string

  (* `decodeOlc code` decodes a full Open Location Code into center, bounding box, and code length.

     Raises: `GisError.GisError` with `InvalidGridCell` if `code` is invalid or not a full code.

     Example: `let val a = decodeOlc "8FVC9G8F+6X" in Real.abs (#latDeg a - 47.3655) < 0.001 end` *)
  val decodeOlc : string -> olc_area

  (* `isValidOlc code` returns `true` iff `code` is syntactically a valid full or short Open Location Code.

     Example: `isValidOlc "8FVC9G8F+6X" andalso isValidOlc "9G8F+6X" andalso not (isValidOlc "INVALID")` *)
  val isValidOlc : string -> bool

  (* `isFullOlc code` returns `true` iff `code` is a valid full Open Location Code.

     Example: `isFullOlc "8FVC9G8F+6X" andalso not (isFullOlc "9G8F+6X")` *)
  val isFullOlc : string -> bool

  (* `isShortOlc code` returns `true` iff `code` is a valid shortened Open Location Code.

     Example: `isShortOlc "9G8F+6X" andalso not (isShortOlc "8FVC9G8F+6X")` *)
  val isShortOlc : string -> bool

  (* `shortenOlc (code, (refLonDeg, refLatDeg))` trims leading characters of a full OLC near `(refLonDeg, refLatDeg)`.

     Raises: `GisError.GisError` with `InvalidGridCell` if `code` is not a valid full non-padded OLC.

     Example: `shortenOlc ("8FVC9G8F+6X", (8.54, 47.37)) = "9G8F+6X"` *)
  val shortenOlc : string * (real * real) -> string

  (* `recoverNearestOlc (shortCode, (refLonDeg, refLatDeg))` recovers the full OLC nearest to `(refLonDeg, refLatDeg)`.

     Raises: `GisError.GisError` with `InvalidGridCell` if `shortCode` is invalid or reference coordinates are invalid.

     Example: `recoverNearestOlc ("9G8F+6X", (8.54, 47.37)) = "8FVC9G8F+6X"` *)
  val recoverNearestOlc : string * (real * real) -> string

  (* ---- Military Grid Reference System (MGRS / UTM / UPS) ---- *)

  (* UTM or UPS projected grid coordinate (`zone = 0` denotes UPS polar zones `A/B/Y/Z`). *)
  type utm_coord = {
    zone : int,
    isNorth : bool,
    band : char,
    easting : real,
    northing : real
  }

  (* Decoded MGRS cell center, approximate degree bounding box, and precision digits `0..5`. *)
  type mgrs_decoded = {
    lonDeg : real,
    latDeg : real,
    bbox : GeoGeom.bbox,
    precision : int
  }

  (* `encodeMgrs precision (lonDeg, latDeg)` encodes WGS84 `(lonDeg, latDeg)` into an MGRS grid string.

     `precision` is `0..5` (100 km down to 1 m). Handles Norway `32V`, Svalbard `31X/33X/35X/37X`, and UPS `A/B/Y/Z`.

     Raises: `GisError.GisError` with `InvalidGridCell` on invalid precision or coordinates.

     Example: `encodeMgrs 5 (0.0, 0.0) = "31NAA6602100000"` *)
  val encodeMgrs : int -> real * real -> string

  (* `decodeMgrs mgrs` decodes an MGRS string to its WGS84 center `(lonDeg, latDeg)`, bounding box, and precision.

     Raises: `GisError.GisError` with `InvalidGridCell` on malformed or out-of-domain MGRS strings.

     Example: `let val d = decodeMgrs "31NAA6602100000" in Real.abs (#lonDeg d) < 1.0e~4 andalso Real.abs (#latDeg d) < 1.0e~4 end` *)
  val decodeMgrs : string -> mgrs_decoded

  (* `fromUtm precision {zone, isNorth, easting, northing}` formats a UTM (`1..60`) or UPS (`0`) coordinate as MGRS.

     Raises: `GisError.GisError` with `InvalidGridCell` on invalid precision, zone, or coordinates.

     Example: `fromUtm 5 {zone = 31, isNorth = true, easting = 500000.0, northing = 0.0} = "31NEA0000000000"` *)
  val fromUtm : int -> {zone : int, isNorth : bool, easting : real, northing : real} -> string

  (* `toUtm mgrs` converts an MGRS string into UTM (`zone` `1..60`) or UPS (`zone = 0`) coordinates.

     Raises: `GisError.GisError` with `InvalidGridCell` on malformed MGRS strings.

     Example: `let val u = toUtm "31NEA0000000000" in #zone u = 31 andalso Real.abs (#easting u - 500000.0) < 1.0 end` *)
  val toUtm : string -> utm_coord
end
