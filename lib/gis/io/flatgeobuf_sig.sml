(* FlatGeobuf (`.fgb`) v3 streaming reader, writer, and O(log n + k) packed
   Hilbert R-tree spatial index query codec for `lib/gis/io`.

   Area: Geospatial and GIS

   See also: `GEO_GEOM`, `GEO_INDEX`, `CRS`, `GIS_LIMITS` *)
signature FLAT_GEOBUF =
sig
  (* OGC/FlatGeobuf geometry type discriminator stored in headers and geometries. *)
  datatype geometry_type =
      Unknown
    | Point
    | LineString
    | Polygon
    | MultiPoint
    | MultiLineString
    | MultiPolygon
    | GeometryCollection
    | CircularString
    | CompoundCurve
    | CurvePolygon
    | MultiCurve
    | MultiSurface
    | Curve
    | Surface
    | PolyhedralSurface
    | TIN
    | Triangle

  (* FlatGeobuf column attribute data types (header.fbs ColumnType). *)
  datatype column_type =
      Byte
    | UByte
    | Bool
    | Short
    | UShort
    | Int
    | UInt
    | Long
    | ULong
    | Float
    | Double
    | String
    | Json
    | DateTime
    | Binary

  (* Typed attribute value decoded from or encoded into a FlatGeobuf feature. *)
  datatype prop_value =
      PropNull
    | PropByte of int
    | PropUByte of int
    | PropBool of bool
    | PropShort of int
    | PropUShort of int
    | PropInt of Int32.int
    | PropUInt of Word32.word
    | PropLong of IntInf.int
    | PropULong of IntInf.int
    | PropFloat of real
    | PropDouble of real
    | PropString of string
    | PropJson of string
    | PropDateTime of string
    | PropBinary of Word8Vector.vector

  (* Schema descriptor for a single attribute column in a FlatGeobuf header. *)
  type column = {
    name : string,
    colType : column_type,
    title : string option,
    description : string option,
    width : int,
    precision : int,
    scale : int,
    nullable : bool,
    unique : bool,
    primaryKey : bool,
    metadata : string option
  }

  (* Spatial reference metadata embedded in a FlatGeobuf header. *)
  type crs_info = {
    org : string option,
    code : int,
    name : string option,
    description : string option,
    wkt : string option,
    codeString : string option
  }

  (* FlatGeobuf file/stream header metadata. *)
  type header = {
    name : string option,
    envelope : GeoGeom.bbox option,
    geometryType : geometry_type,
    hasZ : bool,
    hasM : bool,
    hasT : bool,
    hasTm : bool,
    columns : column vector,
    featuresCount : IntInf.int,
    indexNodeSize : int,
    crs : crs_info option,
    title : string option,
    description : string option,
    metadata : string option
  }

  (* A FlatGeobuf feature pairing optional `GeoGeom.t` with typed column properties. *)
  type feature = {
    geometry : GeoGeom.t option,
    properties : (string * prop_value) list
  }

  (* Options controlling FlatGeobuf decoding and resource caps. *)
  type read_options = {
    limits : GisLimits.limits
  }

  (* Options controlling FlatGeobuf encoding, spatial index node size, and schema. *)
  type write_options = {
    name : string option,
    geometryType : geometry_type option,
    indexNodeSize : int,
    crs : Crs.t option,
    title : string option,
    description : string option,
    metadata : string option,
    columns : column vector option
  }

  (* Default reader options enforcing `GisLimits.defaults`.

     Example: `#maxNestingDepth (#limits FlatGeobuf.defaultReadOptions) = 64` *)
  val defaultReadOptions : read_options

  (* Default writer options enabling packed Hilbert R-tree indexing with `indexNodeSize = 16`.

     Example: `#indexNodeSize FlatGeobuf.defaultWriteOptions = 16` *)
  val defaultWriteOptions : write_options

  (* `makeColumn (name, colType)` constructs a nullable `column` descriptor with default widths.

     Example: `#name (FlatGeobuf.makeColumn ("city", FlatGeobuf.String)) = "city"` *)
  val makeColumn : string * column_type -> column

  (* `propValueEqual (a, b)` compares two FlatGeobuf property values using `Real.==` for floats.

     Example: `FlatGeobuf.propValueEqual (FlatGeobuf.PropDouble 2.5, FlatGeobuf.PropDouble 2.5)` *)
  val propValueEqual : prop_value * prop_value -> bool

  (* ---- Whole-buffer and file codecs ---- *)

  (* `encode opts features` encodes `features` into a complete FlatGeobuf v3 `.fgb` byte vector.

     Builds a packed Hilbert R-tree spatial index when `#indexNodeSize opts > 0`.

     Raises: `GisError.GisError` with `FormatError` or `InvalidGeometry`.

     Example: `let val f : FlatGeobuf.feature = {geometry = SOME (GeoGeom.point (GeoGeom.xy (1.0, 2.0))), properties = [("name", FlatGeobuf.PropString "A")]} val bytes = FlatGeobuf.encode FlatGeobuf.defaultWriteOptions [f] val (hdr, fs) = FlatGeobuf.decode bytes in IntInf.toInt (#featuresCount hdr) = 1 andalso length fs = 1 end` *)
  val encode : write_options -> feature list -> Word8Vector.vector

  (* `writeToSink opts sink features` writes a FlatGeobuf v3 stream directly to `ByteSink.sink` `sink`.

     Raises: `GisError.GisError` with `FormatError` or `InvalidGeometry`. *)
  val writeToSink : write_options -> ByteSink.sink -> feature list -> unit

  (* `writeFile opts path features` atomically writes a FlatGeobuf v3 file to `path`. *)
  val writeFile : write_options -> string -> feature list -> unit

  (* `decode bytes` decodes a FlatGeobuf v3 `.fgb` byte vector using `defaultReadOptions`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`. *)
  val decode : Word8Vector.vector -> header * feature list

  (* `decodeWith opts bytes` decodes a FlatGeobuf v3 `.fgb` byte vector enforcing `opts`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`. *)
  val decodeWith : read_options -> Word8Vector.vector -> header * feature list

  (* `readFile path` reads and decodes a FlatGeobuf file from `path` using `defaultReadOptions`.

     Raises: `GisError.GisError` on malformed input or limit overflow, or `IO.Io` on file error. *)
  val readFile : string -> header * feature list

  (* `readFileWith opts path` reads and decodes `path` enforcing `opts`.

     Raises: `GisError.GisError` on malformed input or limit overflow, or `IO.Io` on file error. *)
  val readFileWith : read_options -> string -> header * feature list

  (* ---- Random-access O(log n + k) spatial query and streaming reader ---- *)

  (* Random-access FlatGeobuf reader over `ByteSource.source`. *)
  type reader

  (* `openReader opts src` parses only the FlatGeobuf magic and Header from `src`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`. *)
  val openReader : read_options -> ByteSource.source -> reader

  (* `openFile opts path` opens a `.fgb` file for O(log n + k) spatial queries and streaming.

     Raises: `GisError.GisError` or `IO.Io`. *)
  val openFile : read_options -> string -> reader

  (* `readerHeader r` returns the decoded FlatGeobuf header of `r`. *)
  val readerHeader : reader -> header

  (* `nextFeature r` sequentially reads the next feature from `r`, or `NONE` at EOF.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`. *)
  val nextFeature : reader -> feature option

  (* `readAllFeatures r` reads all remaining features from `r`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`. *)
  val readAllFeatures : reader -> feature list

  (* `queryBbox r bbox` returns all features intersecting `bbox` using O(log n + k) Hilbert R-tree range reads.

     Reads only intersecting index nodes and feature byte ranges over `ByteSource.source`.

     Raises: `GisError.GisError` with `FormatError`, `InvalidGeometry`, or `LimitExceeded`. *)
  val queryBbox : reader -> GeoGeom.bbox -> feature list

  (* `foldBbox r bbox f init` folds `f` over all features intersecting `bbox` without reading non-matching ranges.

     Raises: `GisError.GisError` with `FormatError`, `InvalidGeometry`, or `LimitExceeded`. *)
  val foldBbox : reader -> GeoGeom.bbox -> (feature * 'a -> 'a) -> 'a -> 'a

  (* `closeReader r` closes `r` and releases its underlying `ByteSource.source` (idempotent). *)
  val closeReader : reader -> unit
end
