(* Base32 and 64-bit integer Geohash spatial encoding, neighbors, hierarchy,
   and polygon covering for `lib/gis`.

   Area: Geospatial and GIS

   See also: `TILE_GRID`, `S2_CELL`, `H3`, `GEO_INDEX` *)
signature GEOHASH =
sig
  (* Cardinal and intercardinal neighbor directions on the Geohash grid. *)
  datatype direction =
      N
    | NE
    | E
    | SE
    | S
    | SW
    | W
    | NW

  (* Decoded Geohash cell center, half-extents, and bounding box in degrees. *)
  type decoded = {
    lonDeg : real,
    latDeg : real,
    lonErrDeg : real,
    latErrDeg : real,
    bbox : GeoGeom.bbox
  }

  (* Eight adjacent Geohash cells surrounding a cell. *)
  type neighbors_record = {
    n : string,
    ne : string,
    e : string,
    se : string,
    s : string,
    sw : string,
    w : string,
    nw : string
  }

  (* ---- Base32 Geohash encoding and decoding ---- *)

  (* `encode precision (lonDeg, latDeg)` encodes `(lonDeg, latDeg)` to a Base32 Geohash of length `precision`.

     Precision must be in `1..18`. Longitudes wrap into `[-180, 180]` and latitudes must be in `[-90, 90]`.

     Raises: `GisError.GisError` with `InvalidGridCell` on invalid precision or non-finite/out-of-range coordinates.

     Example: `encode 9 (~122.4194, 37.7749) = "9q8yyk8yt"` *)
  val encode : int -> real * real -> string

  (* `isValid hash` returns `true` iff `hash` is a non-empty valid Base32 Geohash of length at most `18`.

     Example: `isValid "u4pruydqqvj" andalso not (isValid "invalid!")` *)
  val isValid : string -> bool

  (* `bounds hash` returns the exact WGS84 degree bounding box `{minX, minY, maxX, maxY}` of `hash`.

     Raises: `GisError.GisError` with `InvalidGridCell` if `hash` is empty, too long, or contains invalid characters.

     Example: `let val b = bounds "ezs42" in #minX b < ~5.0 andalso #maxY b > 42.0 end` *)
  val bounds : string -> GeoGeom.bbox

  (* `decode hash` returns the center point, half-widths, and bounding box of `hash`.

     Raises: `GisError.GisError` with `InvalidGridCell` if `hash` is invalid.

     Example: `let val d = decode "ezs42" in Real.abs (#latDeg d - 42.605) < 0.01 andalso Real.abs (#lonDeg d + 5.603) < 0.01 end` *)
  val decode : string -> decoded

  (* `decodePoint hash` returns the center `(lonDeg, latDeg)` of `hash`.

     Raises: `GisError.GisError` with `InvalidGridCell` if `hash` is invalid.

     Example: `let val (lon, lat) = decodePoint "9q8yyk8yt" in Real.abs (lon + 122.4194) < 0.001 andalso Real.abs (lat - 37.7749) < 0.001 end` *)
  val decodePoint : string -> real * real

  (* ---- Hierarchy and neighbors ---- *)

  (* `parent hash` returns the prefix Geohash one precision level coarser than `hash`.

     Raises: `GisError.GisError` with `InvalidGridCell` if `hash` is invalid or has length `1`.

     Example: `parent "9q8yy" = "9q8y"` *)
  val parent : string -> string

  (* `children hash` returns all 32 Base32 child Geohashes of `hash` in canonical alphabet order.

     Raises: `GisError.GisError` with `InvalidGridCell` if `hash` is invalid or already at maximum length `18`.

     Example: `Vector.length (children "9q8y") = 32` *)
  val children : string -> string vector

  (* `neighbor (hash, dir)` returns the adjacent Geohash cell in direction `dir`.

     Wraps east/west across the antimeridian and reflects across the poles.

     Raises: `GisError.GisError` with `InvalidGridCell` if `hash` is invalid.

     Example: `neighbor ("ezs42", N) = "ezs48"` *)
  val neighbor : string * direction -> string

  (* `neighbors hash` returns all 8 adjacent Geohash cells around `hash`.

     Raises: `GisError.GisError` with `InvalidGridCell` if `hash` is invalid.

     Example: `#n (neighbors "ezs42") = "ezs48"` *)
  val neighbors : string -> neighbors_record

  (* ---- 64-bit integer Geohash ---- *)

  (* `encodeInt bitDepth (lonDeg, latDeg)` encodes `(lonDeg, latDeg)` into `bitDepth` interleaved bits in `Word64.word`.

     `bitDepth` must be in `1..64`. Longitude and latitude bits alternate MSB-first (longitude bit first).

     Raises: `GisError.GisError` with `InvalidGridCell` on invalid `bitDepth` or coordinates.

     Example: `encodeInt 45 (~122.4194, 37.7749) = toWord64 "9q8yyk8yt"` *)
  val encodeInt : int -> real * real -> Word64.word

  (* `boundsInt bitDepth code` decodes a `bitDepth`-bit integer Geohash to its degree bounding box.

     Raises: `GisError.GisError` with `InvalidGridCell` if `bitDepth` is outside `1..64`. *)
  val boundsInt : int -> Word64.word -> GeoGeom.bbox

  (* `decodeInt bitDepth code` decodes a `bitDepth`-bit integer Geohash to center, errors, and bounding box.

     Raises: `GisError.GisError` with `InvalidGridCell` if `bitDepth` is outside `1..64`. *)
  val decodeInt : int -> Word64.word -> decoded

  (* `decodeIntPoint bitDepth code` returns the center `(lonDeg, latDeg)` of a `bitDepth`-bit integer Geohash.

     Raises: `GisError.GisError` with `InvalidGridCell` if `bitDepth` is outside `1..64`. *)
  val decodeIntPoint : int -> Word64.word -> real * real

  (* `toWord64 hash` packs a Base32 Geohash of length `1..12` into a `Word64.word` (`5 * len` bits).

     Raises: `GisError.GisError` with `InvalidGridCell` if `hash` is invalid or longer than `12`.

     Example: `fromWord64 9 (toWord64 "9q8yyk8yt") = "9q8yyk8yt"` *)
  val toWord64 : string -> Word64.word

  (* `fromWord64 precision code` unpacks `5 * precision` bits from `code` into a Base32 Geohash (`1..12`).

     Raises: `GisError.GisError` with `InvalidGridCell` if `precision` is outside `1..12`. *)
  val fromWord64 : int -> Word64.word -> string

  (* ---- Polygon and bounding-box covering ---- *)

  (* `coverBbox precision bbox` returns all Geohashes of length `precision` intersecting `bbox`.

     Enforces `GisLimits.defaults` (`#maxGridCells`).

     Raises: `GisError.GisError` with `InvalidGridCell`, `InvalidGeometry`, or `LimitExceeded`.

     Example: `Vector.length (coverBbox 3 {minX = ~0.5, minY = 51.0, maxX = 0.5, maxY = 52.0}) >= 1` *)
  val coverBbox : int -> GeoGeom.bbox -> string vector

  (* `coverPolygon (precision, geom)` returns all Geohashes of length `precision` intersecting `geom`.

     Enforces `GisLimits.defaults` (`#maxGridCells`).

     Raises: `GisError.GisError` with `InvalidGridCell`, `InvalidGeometry`, or `LimitExceeded`.

     Example: `Vector.length (coverPolygon (4, Wkt.fromString "POLYGON ((0 0, 0.5 0, 0.5 0.5, 0 0.5, 0 0))")) >= 1` *)
  val coverPolygon : int * GeoGeom.t -> string vector

  (* `coverPolygonWith lim (precision, geom)` returns Geohashes covering `geom` under explicit limits `lim`.

     Raises: `GisError.GisError` with `InvalidGridCell`, `InvalidGeometry`, or `LimitExceeded`. *)
  val coverPolygonWith : GisLimits.limits -> int * GeoGeom.t -> string vector
end
