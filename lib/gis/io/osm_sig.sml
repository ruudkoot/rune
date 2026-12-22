(* OpenStreetMap `.osm.pbf` and `.osm` XML streaming reader, writer, and geometry
   assembler for `lib/gis/io`.

   Area: Geospatial and GIS

   See also: `GEO_GEOM`, `GPX`, `GIS_LIMITS` *)
signature OSM =
sig
  (* Wire format selector for OSM streams and files. *)
  datatype format =
      Pbf     (* Binary OpenStreetMap Protocolbuffer Binary Format (`.osm.pbf`). *)
    | OsmXml  (* OpenStreetMap XML 0.6 format (`.osm`). *)

  (* Payload compression codec used inside `.osm.pbf` Blob blocks. *)
  datatype compression =
      Raw   (* Uncompressed raw Protobuf bytes. *)
    | Zlib  (* RFC 1950 zlib compression. *)
    | Lz4   (* LZ4 block/frame compression. *)
    | Zstd  (* Zstandard compression. *)

  (* Target element kind referenced by an OSM relation member. *)
  datatype member_type =
      NodeMember
    | WayMember
    | RelationMember

  (* Optional OSM changeset and attribution metadata attached to primitives. *)
  type info = {
    version : int option,
    timestamp : DateTime.instant option,
    changeset : IntInf.int option,
    uid : int option,
    user : string option,
    visible : bool option
  }

  (* OSM point primitive (`node`) with WGS 84 latitude and longitude in degrees. *)
  type node = {
    id : IntInf.int,
    lat : real,
    lon : real,
    tags : (string * string) list,
    info : info option
  }

  (* OSM ordered polyline/area primitive (`way`) referencing node IDs. *)
  type way = {
    id : IntInf.int,
    refs : IntInf.int vector,
    tags : (string * string) list,
    info : info option
  }

  (* Single member reference inside an OSM relation. *)
  type relation_member = {
    memberType : member_type,
    refId : IntInf.int,
    role : string
  }

  (* OSM grouping primitive (`relation`) linking ordered typed members. *)
  type relation = {
    id : IntInf.int,
    members : relation_member list,
    tags : (string * string) list,
    info : info option
  }

  (* OSM changeset primitive summarizing an edit transaction. *)
  type changeset = {
    id : IntInf.int,
    uid : int option,
    user : string option,
    createdAt : DateTime.instant option,
    closedAt : DateTime.instant option,
    openFlag : bool option,
    minLat : real option,
    minLon : real option,
    maxLat : real option,
    maxLon : real option,
    numChanges : int option,
    commentsCount : int option,
    tags : (string * string) list
  }

  (* Geographic bounding box in WGS 84 degrees declared in an OSM header. *)
  type header_bbox = {
    left : real,
    right : real,
    top : real,
    bottom : real
  }

  (* File/stream header metadata from `OSMHeader` or `<osm>` attributes. *)
  type header = {
    bbox : header_bbox option,
    requiredFeatures : string list,
    optionalFeatures : string list,
    writingProgram : string option,
    source : string option,
    osmosisReplicationTimestamp : IntInf.int option,
    osmosisReplicationSeqNum : IntInf.int option,
    osmosisReplicationBaseUrl : string option
  }

  (* Sum type yielded by streaming OSM element readers. *)
  datatype element =
      NodeElem of node
    | WayElem of way
    | RelationElem of relation
    | ChangesetElem of changeset

  (* Complete in-memory OSM document with optional header and collected primitives. *)
  type document = {
    header : header option,
    nodes : node list,
    ways : way list,
    relations : relation list,
    changesets : changeset list
  }

  (* Options controlling OSM PBF/XML parsing limits and metadata extraction. *)
  type read_options = {
    limits : GisLimits.limits,
    includeInfo : bool
  }

  (* Options controlling `.osm.pbf` encoding, compression, and block sizing. *)
  type pbf_write_options = {
    compression : compression,
    useDenseNodes : bool,
    granularity : int,
    dateGranularity : int,
    blockSize : int
  }

  (* Options controlling `.osm` XML serialization. *)
  type xml_write_options = {
    pretty : bool,
    writeXmlDecl : bool,
    generator : string
  }

  (* Default reader options using `GisLimits.defaults` and `includeInfo = true`.

     Example: `#includeInfo Osm.defaultReadOptions` *)
  val defaultReadOptions : read_options

  (* Default PBF writer options using `Zlib`, `DenseNodes`, and 8000-element blocks.

     Example: `#compression Osm.defaultPbfWriteOptions = Osm.Zlib` *)
  val defaultPbfWriteOptions : pbf_write_options

  (* Default XML writer options emitting compact XML with an XML declaration.

     Example: `#writeXmlDecl Osm.defaultXmlWriteOptions` *)
  val defaultXmlWriteOptions : xml_write_options

  (* Empty OSM document with no header or primitives.

     Example: `length (#nodes Osm.empty) = 0` *)
  val empty : document

  (* ---- Whole-document codecs ---- *)

  (* `decodePbf bytes` decodes an `.osm.pbf` buffer using `defaultReadOptions`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`.

     Example: `let val n : Osm.node = {id = IntInf.fromInt 1, lat = 52.0, lon = 4.0, tags = [("name", "A")], info = NONE} val d = {header = NONE, nodes = [n], ways = [], relations = [], changesets = []} in length (#nodes (Osm.decodePbf (Osm.encodePbf d))) = 1 end` *)
  val decodePbf : Word8Vector.vector -> document

  (* `decodePbfWith opts bytes` decodes an `.osm.pbf` buffer enforcing `opts`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`. *)
  val decodePbfWith : read_options -> Word8Vector.vector -> document

  (* `encodePbf doc` encodes `doc` as `.osm.pbf` bytes using `defaultPbfWriteOptions`. *)
  val encodePbf : document -> Word8Vector.vector

  (* `encodePbfWith opts doc` encodes `doc` as `.osm.pbf` bytes according to `opts`.

     Raises: `GisError.GisError` with `FormatError` on invalid coordinates or block parameters. *)
  val encodePbfWith : pbf_write_options -> document -> Word8Vector.vector

  (* `decodeXml xml` decodes an `.osm` XML 0.6 document using `defaultReadOptions`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`.

     Example: `length (#nodes (Osm.decodeXml "<osm version=\"0.6\"><node id=\"1\" lat=\"10.0\" lon=\"20.0\"/></osm>")) = 1` *)
  val decodeXml : string -> document

  (* `decodeXmlWith opts xml` decodes an `.osm` XML document enforcing `opts`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`. *)
  val decodeXmlWith : read_options -> string -> document

  (* `encodeXml doc` serializes `doc` to `.osm` XML 0.6 text using `defaultXmlWriteOptions`.

     Example: `String.isSubstring "<osm" (Osm.encodeXml Osm.empty)` *)
  val encodeXml : document -> string

  (* `encodeXmlWith opts doc` serializes `doc` to `.osm` XML text according to `opts`. *)
  val encodeXmlWith : xml_write_options -> document -> string

  (* `readFile fmt path` reads and decodes an `.osm.pbf` or `.osm` file from `path`.

     Raises: `GisError.GisError` on malformed input or limit overflow, or `IO.Io` on file error. *)
  val readFile : format -> string -> document

  (* `readFileWith (fmt, opts) path` reads and decodes `path` under explicit `opts`.

     Raises: `GisError.GisError` on malformed input or limit overflow, or `IO.Io` on file error. *)
  val readFileWith : format * read_options -> string -> document

  (* `writePbfFile opts path doc` atomically writes `.osm.pbf` bytes of `doc` to `path`. *)
  val writePbfFile : pbf_write_options -> string -> document -> unit

  (* `writeXmlFile opts path doc` atomically writes `.osm` XML text of `doc` to `path`. *)
  val writeXmlFile : xml_write_options -> string -> document -> unit

  (* ---- Bounded-memory streaming reader and writer ---- *)

  (* Pull-based streaming reader over `.osm.pbf` or `.osm` XML sources. *)
  type stream_reader

  (* Push-based streaming writer targeting `.osm.pbf` or `.osm` XML sinks. *)
  type stream_writer

  (* `openReader {format, options} src` opens a streaming OSM reader over `ByteSource.source` `src`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`. *)
  val openReader : {format : format, options : read_options} -> ByteSource.source -> stream_reader

  (* `readerHeader r` returns the parsed OSM header metadata of `r`, if present. *)
  val readerHeader : stream_reader -> header option

  (* `nextElement r` pulls the next `element` from `r`, or `NONE` at EOF.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`. *)
  val nextElement : stream_reader -> element option

  (* `foldElements spec src f init` folds `f` left-to-right over every element in `src`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`. *)
  val foldElements : {format : format, options : read_options} -> ByteSource.source -> (element * 'a -> 'a) -> 'a -> 'a

  (* `appElements spec src f` applies `f` to every element in `src`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`. *)
  val appElements : {format : format, options : read_options} -> ByteSource.source -> (element -> unit) -> unit

  (* `closeReader r` marks `r` closed and releases buffered state (idempotent). *)
  val closeReader : stream_reader -> unit

  (* `openPbfWriter opts hdrOpt sink` opens a streaming `.osm.pbf` writer targeting `sink`. *)
  val openPbfWriter : pbf_write_options -> header option -> ByteSink.sink -> stream_writer

  (* `openXmlWriter opts hdrOpt sink` opens a streaming `.osm` XML writer targeting `sink`. *)
  val openXmlWriter : xml_write_options -> header option -> ByteSink.sink -> stream_writer

  (* `writeElement (w, elem)` encodes and writes `elem` to `w`.

     Raises: `GisError.GisError` if `w` is closed or `elem` is invalid. *)
  val writeElement : stream_writer * element -> unit

  (* `closeWriter w` flushes any buffered block/closing tag and seals `w` without closing `sink`. *)
  val closeWriter : stream_writer -> unit

  (* ---- Geometry assembly ---- *)

  (* `wayToLineString lookupNode way` resolves `way` node IDs into a WGS 84 `GeoGeom.LineString`. *)
  val wayToLineString : (IntInf.int -> (real * real) option) -> way -> GeoGeom.t option

  (* `wayToPolygon lookupNode way` resolves a closed `way` into a WGS 84 `GeoGeom.Polygon`. *)
  val wayToPolygon : (IntInf.int -> (real * real) option) -> way -> GeoGeom.t option

  (* `relationToMultiPolygon (lookupNode, lookupWay) rel` stitches outer and inner rings into a WGS 84 polygon or multipolygon. *)
  val relationToMultiPolygon :
    (IntInf.int -> (real * real) option) * (IntInf.int -> way option) -> relation -> GeoGeom.t option

  (* `assembleFeatures doc` resolves tagged nodes, ways, and multipolygon relations in `doc` into `GeoGeom.feature list`.

     Example: `let val n : Osm.node = {id = IntInf.fromInt 7, lat = 51.5, lon = ~0.1, tags = [("amenity", "cafe")], info = NONE} in length (Osm.assembleFeatures {header = NONE, nodes = [n], ways = [], relations = [], changesets = []}) = 1 end` *)
  val assembleFeatures : document -> GeoGeom.feature list
end
