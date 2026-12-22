(* Mapbox Vector Tiles (MVT) v2.1 encoder, decoder, and tile feature clipper
   for `lib/gis/io`.

   Area: Geospatial and GIS

   See also: `TILE_GRID`, `GEO_GEOM`, `GEO_OVERLAY`, `GEO_VALID`, `GIS_LIMITS` *)
signature MVT =
sig
  (* Typed attribute value stored in an MVT layer's deduplicated value table. *)
  datatype prop_value =
      StringVal of string
    | FloatVal of real
    | DoubleVal of real
    | IntVal of IntInf.int
    | UintVal of IntInf.int
    | SintVal of IntInf.int
    | BoolVal of bool

  (* MVT feature geometry classification (vector_tile.proto GeomType). *)
  datatype geom_type =
      UnknownGeom
    | PointGeom
    | LineStringGeom
    | PolygonGeom

  (* Decoded MVT integer tile-grid geometry payload.

     Polygon exterior rings have positive shoelace area (CW in Y-down tile space)
     and interior holes have negative shoelace area (CCW in Y-down tile space). *)
  datatype geometry =
      UnknownData of (int * int) vector
    | Points of (int * int) vector
    | Lines of (int * int) vector vector
    | Polygons of {exterior : (int * int) vector, holes : (int * int) vector vector} vector

  (* A single feature inside an MVT layer with optional numeric ID and typed tags. *)
  type feature = {
    id : IntInf.int option,
    tags : (string * prop_value) list,
    geomType : geom_type,
    geometry : geometry
  }

  (* Named MVT layer with version (v2.1 = `2`), coordinate extent (default `4096`), and features. *)
  type layer = {
    version : int,
    name : string,
    extent : int,
    features : feature list
  }

  (* Complete Mapbox Vector Tile consisting of zero or more named layers. *)
  type tile = {
    layers : layer list
  }

  (* Options controlling MVT Protobuf decoding and resource caps. *)
  type decode_options = {
    limits : GisLimits.limits
  }

  (* Options controlling vector feature clipping, simplification, and quantization into MVT layers. *)
  type encode_options = {
    extent : int,
    buffer : int,
    simplifyTolerance : real option,
    version : int
  }

  (* Default decoder options enforcing `GisLimits.defaults`.

     Example: `#maxNestingDepth (#limits Mvt.defaultDecodeOptions) = 64` *)
  val defaultDecodeOptions : decode_options

  (* Default MVT v2.1 encoder options (`extent = 4096`, `buffer = 64`, `simplifyTolerance = SOME 0.5`, `version = 2`).

     Example: `#extent Mvt.defaultEncodeOptions = 4096 andalso #version Mvt.defaultEncodeOptions = 2` *)
  val defaultEncodeOptions : encode_options

  (* Empty MVT tile with no layers.

     Example: `length (#layers Mvt.emptyTile) = 0` *)
  val emptyTile : tile

  (* `propValueEqual (a, b)` tests equality of two MVT property values using `Real.==` for floats.

     Example: `Mvt.propValueEqual (Mvt.DoubleVal 1.5, Mvt.DoubleVal 1.5)` *)
  val propValueEqual : prop_value * prop_value -> bool

  (* `decode bytes` decodes raw MVT Protobuf bytes using `defaultDecodeOptions`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`.

     Example: `let val l : Mvt.layer = {version = 2, name = "pts", extent = 4096, features = [{id = SOME (IntInf.fromInt 1), tags = [("name", Mvt.StringVal "A")], geomType = Mvt.PointGeom, geometry = Mvt.Points (Vector.fromList [(100, 200)])}]} val t = Mvt.decode (Mvt.encode {layers = [l]}) in length (#layers t) = 1 end` *)
  val decode : Word8Vector.vector -> tile

  (* `decodeWith opts bytes` decodes raw MVT Protobuf bytes enforcing `opts`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`. *)
  val decodeWith : decode_options -> Word8Vector.vector -> tile

  (* `encode tile` encodes `tile` to MVT v2.1 Protobuf bytes with deduplicated key/value tables.

     Raises: `GisError.GisError` with `FormatError` on invalid extents, negative tag values, or non-finite floats. *)
  val encode : tile -> Word8Vector.vector

  (* `fromFeatures opts xyz layers` clips, simplifies, and quantizes `GeoGeom.feature` lists onto tile `xyz`.

     Accepts WGS 84 (`NONE` / `SOME 4326`) or Web Mercator (`SOME 3857`) geometries.

     Raises: `GisError.GisError` with `InvalidGridCell`, `InvalidCrs`, or `FormatError`.

     Example: `let val f : GeoGeom.feature = {id = SOME "1", geometry = SOME (GeoGeom.point (GeoGeom.xy (0.0, 0.0))), props = [("k", "v")]} val t = Mvt.fromFeatures Mvt.defaultEncodeOptions {z = 0, x = 0, y = 0} [("world", [f])] in length (#layers t) = 1 end` *)
  val fromFeatures : encode_options -> TileGrid.tile -> (string * GeoGeom.feature list) list -> tile

  (* `toFeatures xyz layer` unprojects an MVT `layer` at tile `xyz` into WGS 84 (`srid = SOME 4326`) `GeoGeom.feature list`.

     Raises: `GisError.GisError` with `InvalidGridCell` or `FormatError`. *)
  val toFeatures : TileGrid.tile -> layer -> GeoGeom.feature list

  (* `toFeaturesInCrs srid xyz layer` unprojects an MVT `layer` into `GeoGeom.feature list` in EPSG `4326` or `3857`.

     Raises: `GisError.GisError` with `InvalidGridCell`, `InvalidCrs`, or `FormatError`. *)
  val toFeaturesInCrs : int -> TileGrid.tile -> layer -> GeoGeom.feature list
end
