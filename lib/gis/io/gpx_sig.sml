(* GPX 1.0 and 1.1 reader, writer, and `GeoGeom` converter for `lib/gis/io`.

   Area: Geospatial and GIS

   See also: `GEO_GEOM`, `KML`, `GEO_GML`, `GIS_LIMITS` *)
signature GPX =
sig
  (* GPX schema version (`1.0` or `1.1`). *)
  datatype version =
      V1_0  (* GPX 1.0 (`http://www.topografix.com/GPX/1/0`). *)
    | V1_1  (* GPX 1.1 (`http://www.topografix.com/GPX/1/1`). *)

  (* Geographic bounding box in WGS 84 degrees. *)
  type bounds = {
    minLat : real,
    minLon : real,
    maxLat : real,
    maxLon : real
  }

  (* External hyperlink attached to GPX metadata, waypoints, routes, or tracks. *)
  type link = {
    href : string,
    text : string option,
    linkType : string option
  }

  (* Author or contact person metadata. *)
  type person = {
    name : string option,
    email : string option,
    link : link option
  }

  (* Copyright attribution metadata. *)
  type copyright = {
    author : string,
    year : int option,
    license : string option
  }

  (* Document-level GPX metadata. *)
  type metadata = {
    name : string option,
    desc : string option,
    author : person option,
    copyright : copyright option,
    links : link list,
    time : DateTime.instant option,
    keywords : string option,
    bounds : bounds option,
    extensions : Xml.element list
  }

  (* Waypoint, route point, or track point (`wpt`, `rtept`, `trkpt`). *)
  type waypoint = {
    lat : real,
    lon : real,
    ele : real option,
    time : DateTime.instant option,
    magVar : real option,
    geoidHeight : real option,
    name : string option,
    cmt : string option,
    desc : string option,
    src : string option,
    links : link list,
    sym : string option,
    wptType : string option,
    fix : string option,
    sat : int option,
    hdop : real option,
    vdop : real option,
    pdop : real option,
    ageOfDgpsData : real option,
    dgpsId : int option,
    extensions : Xml.element list
  }

  (* Ordered sequence of route waypoints (`rte`). *)
  type route = {
    name : string option,
    cmt : string option,
    desc : string option,
    src : string option,
    links : link list,
    number : int option,
    rteType : string option,
    extensions : Xml.element list,
    points : waypoint list
  }

  (* Continuous track segment (`trkseg`). *)
  type track_segment = {
    points : waypoint list,
    extensions : Xml.element list
  }

  (* Track composed of ordered track segments (`trk`). *)
  type track = {
    name : string option,
    cmt : string option,
    desc : string option,
    src : string option,
    links : link list,
    number : int option,
    trkType : string option,
    extensions : Xml.element list,
    segments : track_segment list
  }

  (* Complete parsed GPX document. *)
  type t = {
    version : version,
    creator : string,
    metadata : metadata option,
    waypoints : waypoint list,
    routes : route list,
    tracks : track list,
    extensions : Xml.element list
  }

  (* Options controlling GPX XML parsing and resource bounds. *)
  type parse_options = {
    limits : GisLimits.limits
  }

  (* Options controlling GPX XML serialization. *)
  type write_options = {
    pretty : bool,
    writeXmlDecl : bool
  }

  (* Default parser options enforcing `GisLimits.defaults`.

     Example: `#maxNestingDepth (#limits defaultParseOptions) = 64` *)
  val defaultParseOptions : parse_options

  (* Default writer options emitting compact XML with an XML declaration.

     Example: `#writeXmlDecl defaultWriteOptions` *)
  val defaultWriteOptions : write_options

  (* `makeWaypoint (lat, lon)` constructs a minimal waypoint at `(lat, lon)`.

     Example: `Real.== (#lat (makeWaypoint (37.77, ~122.41)), 37.77)` *)
  val makeWaypoint : real * real -> waypoint

  (* `empty creator` constructs an empty GPX 1.1 document with the given `creator` string.

     Example: `length (#waypoints (empty "rune")) = 0` *)
  val empty : string -> t

  (* `parse xml` parses a GPX 1.0 or 1.1 XML string using `defaultParseOptions`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`.

     Example: `#creator (parse "<gpx version=\"1.1\" creator=\"test\"/>") = "test"` *)
  val parse : string -> t

  (* `parseWith opts xml` parses a GPX 1.0 or 1.1 XML string under `opts`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`. *)
  val parseWith : parse_options -> string -> t

  (* `parseFile path` reads and parses a GPX file from `path` under `defaultParseOptions`.

     Raises: `GisError.GisError` on malformed XML or exceeded limits, or `IO.Io` on file error. *)
  val parseFile : string -> t

  (* `parseFileWith opts path` reads and parses a GPX file from `path` under `opts`.

     Raises: `GisError.GisError` on malformed XML or exceeded limits, or `IO.Io` on file error. *)
  val parseFileWith : parse_options -> string -> t

  (* `fromXmlDoc opts doc` decodes a GPX document from a parsed `Xml.document`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`. *)
  val fromXmlDoc : parse_options -> Xml.document -> t

  (* `toXmlDoc opts gpx` serializes `gpx` into an `Xml.document`.

     Raises: `GisError.GisError` with `FormatError` on invalid coordinates. *)
  val toXmlDoc : write_options -> t -> Xml.document

  (* `toString gpx` serializes `gpx` to XML text using `defaultWriteOptions`.

     Example: `String.isSubstring "<gpx" (toString (empty "rune"))` *)
  val toString : t -> string

  (* `toStringWith opts gpx` serializes `gpx` to XML text according to `opts`.

     Raises: `GisError.GisError` with `FormatError` on invalid coordinates. *)
  val toStringWith : write_options -> t -> string

  (* `writeFile path gpx` atomically writes `toString gpx` to `path`. *)
  val writeFile : string -> t -> unit

  (* `writeFileWith opts path gpx` atomically writes `toStringWith opts gpx` to `path`. *)
  val writeFileWith : write_options -> string -> t -> unit

  (* `waypointToCoord wpt` converts `wpt` to a `GeoGeom.coord` (`x = lon`, `y = lat`, `z = ele`, `m = epochSec`). *)
  val waypointToCoord : waypoint -> GeoGeom.coord

  (* `waypointToGeom wpt` converts `wpt` to a `GeoGeom.Point` with `srid = SOME 4326`.

     Example: `#srid (waypointToGeom (makeWaypoint (10.0, 20.0))) = SOME 4326` *)
  val waypointToGeom : waypoint -> GeoGeom.t

  (* `routeToGeom rte` converts `rte` to a `GeoGeom.LineString` with `srid = SOME 4326`. *)
  val routeToGeom : route -> GeoGeom.t

  (* `trackToGeom trk` converts `trk` to a `GeoGeom.LineString` (1 segment) or `GeoGeom.MultiLineString` with `srid = SOME 4326`. *)
  val trackToGeom : track -> GeoGeom.t

  (* `toGeoGeom gpx` converts all waypoints, routes, and tracks of `gpx` into a single `GeoGeom.t` (`srid = SOME 4326`). *)
  val toGeoGeom : t -> GeoGeom.t

  (* `fromGeoGeom {creator, name} geom` converts a `GeoGeom.t` into a GPX 1.1 document of waypoints and tracks.

     Raises: `GisError.GisError` with `FormatError` on non-finite or out-of-range WGS 84 coordinates. *)
  val fromGeoGeom : {creator : string, name : string option} -> GeoGeom.t -> t

  (* `toFeatures gpx` extracts waypoints, routes, and tracks as `GeoGeom.feature list` with `srid = SOME 4326`. *)
  val toFeatures : t -> GeoGeom.feature list

  (* `fromFeatures {creator} fs` builds a GPX 1.1 document from `GeoGeom.feature list`.

     Raises: `GisError.GisError` with `FormatError` on invalid coordinates. *)
  val fromFeatures : {creator : string} -> GeoGeom.feature list -> t
end
