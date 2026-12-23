(* ESRI Shapefile (`.shp`, `.shx`, `.dbf`, `.prj`, `.cpg`, and `.shp.zip`)
   reader, O(1)-memory streaming iterator, and writer.

   Area: Geospatial and GIS

   See also: `DBF`, `GEO_GEOM`, `CRS`, `GIS_LIMITS` *)
signature SHAPEFILE =
sig
  (* ESRI Shapefile shape type identifier. *)
  datatype shape_type =
      NullShape
    | PointShape
    | PolyLineShape
    | PolygonShape
    | MultiPointShape
    | PointZShape
    | PolyLineZShape
    | PolygonZShape
    | MultiPointZShape
    | PointMShape
    | PolyLineMShape
    | PolygonMShape
    | MultiPointMShape
    | MultiPatchShape

  (* MultiPatch surface part type (`shape_type = MultiPatchShape`). *)
  datatype multipatch_part_type =
      TriangleStrip
    | TriangleFan
    | OuterRing
    | InnerRing
    | FirstRing
    | Ring

  (* One typed vertex-sequence part of a `MultiPatchShape` record. *)
  type multipatch_part = {
    partType : multipatch_part_type,
    coords : GeoGeom.coord vector
  }

  (* Bounding box header extracted from a `.shp` main file header. *)
  type shp_bounds = {
    minX : real,
    minY : real,
    maxX : real,
    maxY : real,
    minZ : real option,
    maxZ : real option,
    minM : real option,
    maxM : real option
  }

  (* Header metadata of an open or decoded Shapefile dataset. *)
  type header = {
    shapeType : shape_type,
    fileLengthBytes : IntInf.int,
    bounds : shp_bounds,
    crs : Crs.t option,
    fields : Dbf.field_desc vector,
    encoding : Encoding.scheme,
    recordCount : int option
  }

  (* One decoded Shapefile feature combining geometry, optional MultiPatch parts, and DBF attributes. *)
  type feature = {
    fid : int,
    geometry : GeoGeom.t option,
    multiPatch : multipatch_part vector option,
    attributes : (string * Dbf.value) list
  }

  (* Complete in-memory Shapefile dataset. *)
  type dataset = {
    header : header,
    features : feature list
  }

  (* Input sources for reading a multi-file Shapefile dataset. *)
  type read_sources = {
    shp : ByteSource.source,
    shx : ByteSource.source option,
    dbf : ByteSource.source option,
    prj : string option,
    cpg : string option,
    dbt : ByteSource.source option
  }

  (* Options for reading Shapefiles and `.shp.zip` archives. *)
  type read_options = {
    limits : GisLimits.limits,
    defaultEncoding : Encoding.scheme,
    includeDeleted : bool
  }

  (* Options for writing Shapefiles and `.shp.zip` archives. *)
  type write_options = {
    shapeType : shape_type option,
    crs : Crs.t option,
    encoding : Encoding.scheme,
    fields : Dbf.field_desc vector option,
    layerName : string
  }

  (* Output sinks for writing a multi-file Shapefile dataset. *)
  type write_sinks = {
    shp : ByteSink.sink,
    shx : ByteSink.sink option,
    dbf : ByteSink.sink option,
    prj : (string -> unit) option,
    cpg : (string -> unit) option,
    dbt : ByteSink.sink option
  }

  (* Default read options using `GisLimits.defaults` and `Encoding.Windows1252` fallback.

     Example: `not (#includeDeleted Shapefile.defaultReadOptions)` *)
  val defaultReadOptions : read_options

  (* Default write options inferring `shapeType` and `fields`, using `Encoding.Utf8`.

     Example: `#layerName Shapefile.defaultWriteOptions = "layer"` *)
  val defaultWriteOptions : write_options

  (* ---- Shape type helpers ---- *)

  (* `shapeTypeCode st` returns the ESRI numeric integer code (`0`, `1`, `3`, `5`, `8`, `11`, ..., `31`).

     Example: `Shapefile.shapeTypeCode Shapefile.PolygonShape = 5` *)
  val shapeTypeCode : shape_type -> int

  (* `shapeTypeFromCode code` parses an ESRI numeric shape type code, or `NONE` if unknown.

     Example: `Shapefile.shapeTypeFromCode 31 = SOME Shapefile.MultiPatchShape` *)
  val shapeTypeFromCode : int -> shape_type option

  (* `multiPatchToGeoGeom parts` converts MultiPatch parts into a `GeoGeom.t`. *)
  val multiPatchToGeoGeom : multipatch_part vector -> GeoGeom.t

  (* ---- Whole-dataset reading and writing ---- *)

  (* `readSources opts srcs` reads an entire Shapefile dataset from `srcs` under `opts`.

     Raises: `GisError.GisError` with `FormatError`, `LimitExceeded`, or `InvalidCrs`. *)
  val readSources : read_options -> read_sources -> dataset

  (* `readFile path` reads a Shapefile dataset from disk (`path` with or without `.shp` extension).

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`. *)
  val readFile : string -> dataset

  (* `readFileWith opts path` reads a Shapefile dataset from disk under explicit `opts`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`. *)
  val readFileWith : read_options -> string -> dataset

  (* `readZipBytes bytes` reads a `.shp.zip` archive from memory using `defaultReadOptions`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`.

     Example: `let val f = {fid = 1, geometry = SOME (GeoGeom.point (GeoGeom.xy (10.0, 20.0))), multiPatch = NONE, attributes = [("NAME", Dbf.DbfString "A")]} val z = Shapefile.writeZipBytes Shapefile.defaultWriteOptions [f] val ds = Shapefile.readZipBytes z in length (#features ds) = 1 end` *)
  val readZipBytes : Word8Vector.vector -> dataset

  (* `readZipBytesWith opts bytes` reads a `.shp.zip` archive from memory under `opts`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`. *)
  val readZipBytesWith : read_options -> Word8Vector.vector -> dataset

  (* `readZipSource opts src` reads a `.shp.zip` archive from `ByteSource.source` `src` under `opts`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`. *)
  val readZipSource : read_options -> ByteSource.source -> dataset

  (* `writeSinks opts sinks features` writes `features` across the configured output sinks.

     Raises: `GisError.GisError` with `FormatError` or `InvalidGeometry`. *)
  val writeSinks : write_options -> write_sinks -> feature list -> unit

  (* `writeFile opts path features` writes `.shp`, `.shx`, `.dbf`, and optional `.prj`/`.cpg` files to disk.

     Raises: `GisError.GisError` with `FormatError` or `InvalidGeometry`. *)
  val writeFile : write_options -> string -> feature list -> unit

  (* `writeZipBytes opts features` creates an in-memory `.shp.zip` archive containing `.shp`, `.shx`, `.dbf`, and `.prj`/`.cpg`.

     Raises: `GisError.GisError` with `FormatError` or `InvalidGeometry`. *)
  val writeZipBytes : write_options -> feature list -> Word8Vector.vector

  (* `writeZipSink opts sink features` writes a `.shp.zip` archive directly to `ByteSink.sink` `sink`.

     Raises: `GisError.GisError` with `FormatError` or `InvalidGeometry`. *)
  val writeZipSink : write_options -> ByteSink.sink -> feature list -> unit

  (* ---- O(1)-memory streaming reader and random-access lookup ---- *)

  (* Pull-based constant-memory Shapefile feature reader. *)
  type reader

  (* `openReader opts srcs` validates `.shp` (and optional `.shx`/`.dbf`/`.prj`/`.cpg`) headers for streaming.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`. *)
  val openReader : read_options -> read_sources -> reader

  (* `readerHeader r` returns the parsed Shapefile header metadata of `r`. *)
  val readerHeader : reader -> header

  (* `nextFeature r` reads and decodes the next feature from `r`, or `NONE` at EOF.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`. *)
  val nextFeature : reader -> feature option

  (* `readFeatureAt (r, index)` uses `.shx` to seek directly to 0-based record `index` and decode it.

     Raises: `GisError.GisError` with `FormatError` if `.shx` is absent, `index` is out of range, or `r` is closed. *)
  val readFeatureAt : reader * int -> feature

  (* `foldFeatures opts srcs f init` folds `f` left-to-right over every feature in `srcs` in O(1) memory.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`. *)
  val foldFeatures : read_options -> read_sources -> (feature * 'a -> 'a) -> 'a -> 'a

  (* `closeReader r` marks `r` closed (idempotent). *)
  val closeReader : reader -> unit
end
