(* TopoJSON v1 parser, serializer, quantizer, shared-arc topology builder,
   and client topology operations (`neighbors`, `merge`, `mesh`).

   Area: Geospatial and GIS

   See also: `GEO_JSON`, `GEO_GEOM`, `GIS_LIMITS` *)
signature TOPO_JSON =
sig
  (* Affine quantization transform mapping integer grid coordinates to world coordinates. *)
  type transform = {
    scale : real * real,
    translate : real * real
  }

  (* Geometry payload of a TopoJSON object referencing shared arcs. *)
  datatype geom_data =
      NullGeom
    | Point of GeoGeom.coord
    | MultiPoint of GeoGeom.coord vector
    | LineString of int list
    | MultiLineString of int list list
    | Polygon of int list list
    | MultiPolygon of int list list list
    | GeometryCollection of geom_obj list

  (* A named or nested TopoJSON geometry object with optional metadata and foreign members. *)
  and geom_obj = GeomObj of {
    id : GeoJson.feature_id option,
    properties : (string * Json.value) list,
    bbox : GeoGeom.bbox option,
    foreign : (string * Json.value) list,
    geom : geom_data
  }

  (* Complete TopoJSON v1 Topology container. *)
  type topology = {
    transform : transform option,
    arcs : GeoGeom.coord vector vector,
    objects : (string * geom_obj) list,
    bbox : GeoGeom.bbox option,
    foreign : (string * Json.value) list
  }

  (* Options for constructing a TopoJSON topology from GeoJSON or features. *)
  type build_options = {
    quantize : int option,
    limits : GisLimits.limits
  }

  (* Default topology builder options with `quantize = SOME 10000` and `GisLimits.defaults`.

     Example: `#quantize TopoJson.defaultBuildOptions = SOME 10000` *)
  val defaultBuildOptions : build_options

  (* Topology builder options preserving exact floating-point coordinates (`quantize = NONE`).

     Example: `#quantize TopoJson.unquantizedBuildOptions = NONE` *)
  val unquantizedBuildOptions : build_options

  (* ---- JSON decoding and encoding ---- *)

  (* `fromJson lim v` decodes a TopoJSON `Json.value` under resource limits `lim`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`. *)
  val fromJson : GisLimits.limits -> Json.value -> topology

  (* `toJson topo` encodes `topo` into a TopoJSON v1 `Json.value` (delta-quantized if `transform` is `SOME _`).

     Raises: `GisError.GisError` with `FormatError` or `InvalidGeometry` on invalid arcs or coordinates. *)
  val toJson : topology -> Json.value

  (* `decode s` parses TopoJSON v1 text `s` using `GisLimits.defaults`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`.

     Example: `length (#objects (TopoJson.decode "{\"type\":\"Topology\",\"objects\":{\"p\":{\"type\":\"Point\",\"coordinates\":[1,2]}},\"arcs\":[]}")) = 1` *)
  val decode : string -> topology

  (* `decodeWith lim s` parses TopoJSON v1 text `s` under explicit resource limits `lim`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`. *)
  val decodeWith : GisLimits.limits -> string -> topology

  (* `encode topo` serializes `topo` as compact TopoJSON v1 text.

     Example: `String.isSubstring "\"Topology\"" (TopoJson.encode (TopoJson.fromGeoJson [("p", GeoJson.GeomObject {geometry = GeoGeom.point (GeoGeom.xy (1.0, 2.0)), bbox = NONE, foreign = []})]))` *)
  val encode : topology -> string

  (* `encodePretty indent topo` serializes `topo` as indented TopoJSON v1 text with `indent` spaces per level. *)
  val encodePretty : int -> topology -> string

  (* ---- Shared-arc topology construction and GeoJSON conversion ---- *)

  (* `fromGeoJsonWith opts namedObjs` builds a shared-arc `topology` from named GeoJSON objects under `opts`.

     Raises: `GisError.GisError` with `FormatError`, `InvalidGeometry`, or `LimitExceeded`. *)
  val fromGeoJsonWith : build_options -> (string * GeoJson.object) list -> topology

  (* `fromGeoJson namedObjs` builds a quantized shared-arc `topology` using `defaultBuildOptions`.

     Example: `Vector.length (#arcs (TopoJson.fromGeoJson [("fc", GeoJson.FeatureCollectionObject (GeoJson.makeFeatureCollection [GeoJson.makeFeature (SOME (GeoGeom.polygon {exterior = Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (1.0, 0.0), GeoGeom.xy (1.0, 1.0), GeoGeom.xy (0.0, 1.0), GeoGeom.xy (0.0, 0.0)], holes = Vector.fromList []}), []), GeoJson.makeFeature (SOME (GeoGeom.polygon {exterior = Vector.fromList [GeoGeom.xy (1.0, 0.0), GeoGeom.xy (2.0, 0.0), GeoGeom.xy (2.0, 1.0), GeoGeom.xy (1.0, 1.0), GeoGeom.xy (1.0, 0.0)], holes = Vector.fromList []}), [])]))])) = 3` *)
  val fromGeoJson : (string * GeoJson.object) list -> topology

  (* `fromFeaturesWith opts name feats` builds a shared-arc `topology` with object `name` from GeoJSON features.

     Raises: `GisError.GisError` with `FormatError`, `InvalidGeometry`, or `LimitExceeded`. *)
  val fromFeaturesWith : build_options -> string -> GeoJson.feature list -> topology

  (* `fromFeatures name feats` builds a quantized `topology` with object `name` from GeoJSON features. *)
  val fromFeatures : string -> GeoJson.feature list -> topology

  (* `toGeoJson (topo, objectName)` converts named object `objectName` in `topo` to a `GeoJson.object`.

     Raises: `GisError.GisError` with `FormatError` if `objectName` is absent or arc indices are invalid.

     Example: `case TopoJson.toGeoJson (TopoJson.fromGeoJson [("p", GeoJson.GeomObject {geometry = GeoGeom.point (GeoGeom.xy (3.0, 4.0)), bbox = NONE, foreign = []})], "p") of GeoJson.GeomObject {geometry, ...} => GeoGeom.geomTypeName geometry = "Point" | _ => false` *)
  val toGeoJson : topology * string -> GeoJson.object

  (* `objectToGeoGeom (topo, obj)` extracts `obj` in `topo` as a planar `GeoGeom.t`.

     Raises: `GisError.GisError` with `FormatError` if an arc index is out of bounds. *)
  val objectToGeoGeom : topology * geom_obj -> GeoGeom.t

  (* ---- Client topology operations ---- *)

  (* `neighbors (topo, objs)` returns for each object `i` in `objs` the sorted indices of other objects sharing an arc.

     Example: `let val t = TopoJson.fromFeatures "s" [GeoJson.makeFeature (SOME (GeoGeom.polygon {exterior = Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (1.0, 0.0), GeoGeom.xy (1.0, 1.0), GeoGeom.xy (0.0, 1.0), GeoGeom.xy (0.0, 0.0)], holes = Vector.fromList []}), []), GeoJson.makeFeature (SOME (GeoGeom.polygon {exterior = Vector.fromList [GeoGeom.xy (1.0, 0.0), GeoGeom.xy (2.0, 0.0), GeoGeom.xy (2.0, 1.0), GeoGeom.xy (1.0, 1.0), GeoGeom.xy (1.0, 0.0)], holes = Vector.fromList []}), [])] in case List.find (fn (k, _) => k = "s") (#objects t) of SOME (_, TopoJson.GeomObj {geom = TopoJson.GeometryCollection gs, ...}) => TopoJson.neighbors (t, gs) = [[1], [0]] | _ => false end` *)
  val neighbors : topology * geom_obj list -> int list list

  (* `merge (topo, objs)` merges polygon objects `objs` by canceling shared internal arcs and stitching outer rings.

     Raises: `GisError.GisError` with `FormatError` if an arc index is out of bounds.

     Example: `let val t = TopoJson.fromFeatures "s" [GeoJson.makeFeature (SOME (GeoGeom.polygon {exterior = Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (1.0, 0.0), GeoGeom.xy (1.0, 1.0), GeoGeom.xy (0.0, 1.0), GeoGeom.xy (0.0, 0.0)], holes = Vector.fromList []}), []), GeoJson.makeFeature (SOME (GeoGeom.polygon {exterior = Vector.fromList [GeoGeom.xy (1.0, 0.0), GeoGeom.xy (2.0, 0.0), GeoGeom.xy (2.0, 1.0), GeoGeom.xy (1.0, 1.0), GeoGeom.xy (1.0, 0.0)], holes = Vector.fromList []}), [])] in case List.find (fn (k, _) => k = "s") (#objects t) of SOME (_, TopoJson.GeomObj {geom = TopoJson.GeometryCollection gs, ...}) => Real.abs (GeoTopo.area (TopoJson.merge (t, gs)) - 2.0) < 1.0e~3 | _ => false end` *)
  val merge : topology * geom_obj list -> GeoGeom.t

  (* `mesh (topo, obj)` extracts all unique arcs referenced by `obj` as a `GeoGeom.MultiLineString`.

     Raises: `GisError.GisError` with `FormatError` if an arc index is out of bounds. *)
  val mesh : topology * geom_obj -> GeoGeom.t

  (* `meshInterior (topo, obj)` extracts only arcs shared between distinct geometry objects inside `obj`.

     Raises: `GisError.GisError` with `FormatError` if an arc index is out of bounds. *)
  val meshInterior : topology * geom_obj -> GeoGeom.t

  (* `meshExterior (topo, obj)` extracts only unshared exterior boundary arcs inside `obj`.

     Raises: `GisError.GisError` with `FormatError` if an arc index is out of bounds. *)
  val meshExterior : topology * geom_obj -> GeoGeom.t

  (* `meshFilter pred (topo, obj)` extracts arcs inside `obj` satisfying `pred {same, a, b}`.

     Raises: `GisError.GisError` with `FormatError` if an arc index is out of bounds. *)
  val meshFilter : ({same : bool, a : geom_obj, b : geom_obj} -> bool) -> topology * geom_obj -> GeoGeom.t
end
