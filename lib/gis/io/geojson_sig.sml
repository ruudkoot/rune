(* RFC 7946 GeoJSON and RFC 8142 GeoJSON Text Sequences / NDJSON streaming codec.

   Area: Geospatial and GIS

   See also: `GEO_GEOM`, `GEO_OVERLAY`, `GIS_LIMITS` *)
signature GEO_JSON =
sig
  (* Feature identifier allowed by RFC 7946 (string or JSON number). *)
  datatype feature_id =
      StringId of string
    | NumberId of string

  (* A GeoJSON Feature with optional identifier, geometry, properties, bbox, and foreign members. *)
  type feature = {
    id : feature_id option,
    geometry : GeoGeom.t option,
    properties : (string * Json.value) list,
    bbox : GeoGeom.bbox option,
    foreign : (string * Json.value) list
  }

  (* A GeoJSON FeatureCollection with optional bbox and foreign members. *)
  type feature_collection = {
    features : feature list,
    bbox : GeoGeom.bbox option,
    foreign : (string * Json.value) list
  }

  (* Top-level GeoJSON object: Geometry, Feature, or FeatureCollection. *)
  datatype object =
      GeomObject of {
        geometry : GeoGeom.t,
        bbox : GeoGeom.bbox option,
        foreign : (string * Json.value) list
      }
    | FeatureObject of feature
    | FeatureCollectionObject of feature_collection

  (* Streaming line/record framing mode for GeoJSON feature sequences. *)
  datatype seq_format =
      GeoJsonSeq  (* RFC 8142 `0x1E` RS-delimited GeoJSON Text Sequences. *)
    | Ndjson      (* Newline-delimited GeoJSON Lines. *)

  (* Options controlling coordinate limits, RFC 7946 winding/antimeridian normalization, and emission. *)
  type options = {
    limits : GisLimits.limits,
    normalizeWinding : bool,
    splitAntimeridian : bool,
    emitBbox : bool,
    precision : int option
  }

  (* Default options using `GisLimits.defaults` without mutating ring winding or antimeridian geometry.

     Example: `not (#normalizeWinding GeoJson.defaultOptions)` *)
  val defaultOptions : options

  (* Strict RFC 7946 preset enabling right-hand-rule ring winding and antimeridian splitting.

     Example: `#normalizeWinding GeoJson.strictRfc7946Options andalso #splitAntimeridian GeoJson.strictRfc7946Options` *)
  val strictRfc7946Options : options

  (* ---- Feature and object helpers ---- *)

  (* `makeFeature (geomOpt, props)` constructs a `feature` with no id, bbox, or foreign members.

     Example: `length (#properties (GeoJson.makeFeature (NONE, [("k", Json.String "v")]))) = 1` *)
  val makeFeature : GeoGeom.t option * (string * Json.value) list -> feature

  (* `makeFeatureCollection features` constructs a `feature_collection` with no bbox or foreign members. *)
  val makeFeatureCollection : feature list -> feature_collection

  (* `toGeoGeomFeature f` converts a GeoJSON `feature` into a string-property `GeoGeom.feature`. *)
  val toGeoGeomFeature : feature -> GeoGeom.feature

  (* `fromGeoGeomFeature f` converts a `GeoGeom.feature` into a GeoJSON `feature`. *)
  val fromGeoGeomFeature : GeoGeom.feature -> feature

  (* ---- JSON value conversion ---- *)

  (* `fromJson opts v` decodes a `Json.value` into a GeoJSON `object` under `opts`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`. *)
  val fromJson : options -> Json.value -> object

  (* `toJson opts obj` encodes a GeoJSON `object` into a `Json.value` under `opts`.

     Raises: `GisError.GisError` with `InvalidGeometry` or `FormatError` on non-finite coordinates. *)
  val toJson : options -> object -> Json.value

  (* `geomFromJson opts v` decodes a GeoJSON geometry `Json.value` into `GeoGeom.t`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`. *)
  val geomFromJson : options -> Json.value -> GeoGeom.t

  (* `geomToJson opts g` encodes a `GeoGeom.t` into a GeoJSON geometry `Json.value`.

     Raises: `GisError.GisError` with `InvalidGeometry` on non-finite coordinates. *)
  val geomToJson : options -> GeoGeom.t -> Json.value

  (* ---- Whole-document decoding and encoding ---- *)

  (* `decode s` parses RFC 7946 GeoJSON text `s` using `defaultOptions`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`.

     Example: `case GeoJson.decode "{\"type\":\"Point\",\"coordinates\":[1,2]}" of GeoJson.GeomObject {geometry, ...} => GeoGeom.geomTypeName geometry = "Point" | _ => false` *)
  val decode : string -> object

  (* `decodeWith opts s` parses GeoJSON text `s` under explicit `opts`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`. *)
  val decodeWith : options -> string -> object

  (* `decodeGeom s` parses any GeoJSON geometry, feature, or collection into a single `GeoGeom.t`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`.

     Example: `GeoGeom.geomTypeName (GeoJson.decodeGeom "{\"type\":\"Point\",\"coordinates\":[3,4]}") = "Point"` *)
  val decodeGeom : string -> GeoGeom.t

  (* `decodeGeomWith opts s` parses GeoJSON `s` into `GeoGeom.t` under `opts`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`. *)
  val decodeGeomWith : options -> string -> GeoGeom.t

  (* `decodeFeatures s` parses a Feature, FeatureCollection, or Geometry into a `feature list`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`. *)
  val decodeFeatures : string -> feature list

  (* `decodeFeaturesWith opts s` parses features from `s` under `opts`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`. *)
  val decodeFeaturesWith : options -> string -> feature list

  (* `encode obj` serializes `obj` as compact GeoJSON text using `defaultOptions`.

     Example: `String.isSubstring "\"Point\"" (GeoJson.encode (GeoJson.GeomObject {geometry = GeoGeom.point (GeoGeom.xy (1.0, 2.0)), bbox = NONE, foreign = []}))` *)
  val encode : object -> string

  (* `encodeWith opts obj` serializes `obj` as compact GeoJSON text under `opts`. *)
  val encodeWith : options -> object -> string

  (* `encodePretty indent obj` serializes `obj` as indented GeoJSON text with `indent` spaces per level. *)
  val encodePretty : int -> object -> string

  (* `encodeGeom g` serializes `g` as compact GeoJSON geometry text using `defaultOptions`.

     Example: `GeoGeom.equalsExact 1.0e~12 (GeoJson.decodeGeom (GeoJson.encodeGeom (GeoGeom.point (GeoGeom.xy (1.0, 2.0)))), GeoGeom.point (GeoGeom.xy (1.0, 2.0)))` *)
  val encodeGeom : GeoGeom.t -> string

  (* `encodeGeomWith opts g` serializes `g` as compact GeoJSON geometry text under `opts`. *)
  val encodeGeomWith : options -> GeoGeom.t -> string

  (* `encodeFeatures fs` serializes `fs` as a compact GeoJSON FeatureCollection. *)
  val encodeFeatures : feature list -> string

  (* `encodeFeaturesWith opts fs` serializes `fs` as a compact GeoJSON FeatureCollection under `opts`. *)
  val encodeFeaturesWith : options -> feature list -> string

  (* ---- RFC 8142 GeoJSON Text Sequences and NDJSON ---- *)

  (* `decodeSeq s` parses an RFC 8142 `0x1E`-delimited GeoJSON Text Sequence string.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`. *)
  val decodeSeq : string -> feature list

  (* `decodeSeqWith opts s` parses an RFC 8142 GeoJSON Text Sequence under `opts`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`. *)
  val decodeSeqWith : options -> string -> feature list

  (* `encodeSeq fs` encodes features `fs` as an RFC 8142 `0x1E` GeoJSON Text Sequence.

     Example: `length (GeoJson.decodeSeq (GeoJson.encodeSeq [GeoJson.makeFeature (SOME (GeoGeom.point (GeoGeom.xy (1.0, 2.0))), [])])) = 1` *)
  val encodeSeq : feature list -> string

  (* `encodeSeqWith opts fs` encodes `fs` as an RFC 8142 GeoJSON Text Sequence under `opts`. *)
  val encodeSeqWith : options -> feature list -> string

  (* `decodeNdjson s` parses newline-delimited GeoJSON lines into a `feature list`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`. *)
  val decodeNdjson : string -> feature list

  (* `decodeNdjsonWith opts s` parses NDJSON GeoJSON lines under `opts`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`. *)
  val decodeNdjsonWith : options -> string -> feature list

  (* `encodeNdjson fs` encodes features `fs` as newline-delimited NDJSON.

     Example: `length (GeoJson.decodeNdjson (GeoJson.encodeNdjson [GeoJson.makeFeature (SOME (GeoGeom.point (GeoGeom.xy (1.0, 2.0))), [])])) = 1` *)
  val encodeNdjson : feature list -> string

  (* `encodeNdjsonWith opts fs` encodes `fs` as NDJSON under `opts`. *)
  val encodeNdjsonWith : options -> feature list -> string

  (* ---- O(1)-memory streaming reader and writer ---- *)

  (* Pull-based constant-memory GeoJSON feature stream reader. *)
  type stream_reader

  (* Push-based constant-memory GeoJSON feature sequence writer. *)
  type stream_writer

  (* `openStreamReader {format, options} src` opens an O(1)-memory streaming reader over `GeoJsonSeq` or `Ndjson`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`. *)
  val openStreamReader : {format : seq_format, options : options} -> ByteSource.source -> stream_reader

  (* `openFeatureCollectionReader opts src` streams features one-by-one from a GeoJSON FeatureCollection in O(1) memory.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`. *)
  val openFeatureCollectionReader : options -> ByteSource.source -> stream_reader

  (* `nextFeature r` pulls and decodes the next `feature` from `r`, or `NONE` at EOF.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`. *)
  val nextFeature : stream_reader -> feature option

  (* `foldStreamFeatures spec src f init` folds `f` left-to-right over every streamed feature in `src`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`. *)
  val foldStreamFeatures : {format : seq_format, options : options} -> ByteSource.source -> (feature * 'a -> 'a) -> 'a -> 'a

  (* `appStreamFeatures spec src f` applies `f` to every streamed feature in `src`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`. *)
  val appStreamFeatures : {format : seq_format, options : options} -> ByteSource.source -> (feature -> unit) -> unit

  (* `closeStreamReader r` marks `r` closed and releases underlying state (idempotent). *)
  val closeStreamReader : stream_reader -> unit

  (* `openStreamWriter {format, options} sink` opens an O(1)-memory streaming writer targeting `sink`. *)
  val openStreamWriter : {format : seq_format, options : options} -> ByteSink.sink -> stream_writer

  (* `writeFeature (w, feat)` encodes and writes a single feature record to `w`.

     Raises: `GisError.GisError` if `w` is already closed or `feat` contains non-finite coordinates. *)
  val writeFeature : stream_writer * feature -> unit

  (* `closeStreamWriter w` flushes and closes `w` without closing the caller's underlying sink. *)
  val closeStreamWriter : stream_writer -> unit
end
