(* OGC GML 3.2 Simple Features Profile (Level 0/1) XML geometry and
   `FeatureCollection` reader/writer for `lib/gis/io`.

   Named `GeoGml` to avoid colliding with `lib/graphio`'s `Gml`.

   Area: Geospatial and GIS

   See also: `GEO_GEOM`, `CRS`, `GPX`, `KML` *)
signature GEO_GML =
sig
  (* Axis ordering policy when mapping GML coordinates to `GeoGeom` `(x, y)` order. *)
  datatype axis_order_mode =
      AuthorityOrder  (* Respect `Crs.isLatLonOrder` on `srsName` (e.g. swap EPSG:4326 lat/lon). *)
    | ForceLonLat     (* Always read and write coordinates as `(x, y)` / `(lon, lat)`. *)

  (* Canonical `srsName` formatting style used when serializing SRIDs. *)
  datatype srs_format =
      UrnOgc     (* `"urn:ogc:def:crs:EPSG::4326"`. *)
    | HttpOgc    (* `"http://www.opengis.net/def/crs/EPSG/0/4326"`. *)
    | ShortEpsg  (* `"EPSG:4326"`. *)

  (* Decoded `srsName` metadata pairing optional `Crs.t`, numeric SRID, and axis-swap flag. *)
  type srs_info = {
    crs : Crs.t option,
    srid : int option,
    swapAxes : bool
  }

  (* Options controlling GML XML parsing, axis order, curve linearization, and resource bounds. *)
  type parse_options = {
    limits : GisLimits.limits,
    axisOrder : axis_order_mode,
    arcSegments : int,
    arcTolerance : real option
  }

  (* Options controlling GML 3.2 serialization. *)
  type write_options = {
    pretty : bool,
    writeXmlDecl : bool,
    axisOrder : axis_order_mode,
    srsFormat : srs_format,
    emitBoundedBy : bool,
    idPrefix : string
  }

  (* GML `FeatureCollection` container with optional identifier, CRS, envelope, and features. *)
  type feature_collection = {
    id : string option,
    srid : int option,
    bounds : GeoGeom.bbox option,
    features : GeoGeom.feature list
  }

  (* Default parser options (`GisLimits.defaults`, `AuthorityOrder`, `16` arc segments per quadrant).

     Example: `#axisOrder defaultParseOptions = AuthorityOrder` *)
  val defaultParseOptions : parse_options

  (* Default writer options (compact XML, `AuthorityOrder`, `UrnOgc` `srsName`).

     Example: `#srsFormat defaultWriteOptions = UrnOgc` *)
  val defaultWriteOptions : write_options

  (* `parseSrsName srs` resolves an EPSG/URN/HTTP/CRS84 `srsName` string to `{crs, srid, swapAxes}`.

     Example: `#srid (parseSrsName "urn:ogc:def:crs:EPSG::4326") = SOME 4326 andalso #swapAxes (parseSrsName "urn:ogc:def:crs:EPSG::4326")` *)
  val parseSrsName : string -> srs_info

  (* `formatSrsName fmt srid` formats `srid` using `fmt`.

     Example: `formatSrsName UrnOgc 4326 = "urn:ogc:def:crs:EPSG::4326"` *)
  val formatSrsName : srs_format -> int -> string

  (* `parseGeom xml` parses a GML 3.2/3.1 geometry element using `defaultParseOptions`.

     Raises: `GisError.GisError` with `FormatError`, `InvalidCrs`, or `LimitExceeded`.

     Example: `GeoGeom.geomTypeName (parseGeom "<gml:Point xmlns:gml=\"http://www.opengis.net/gml/3.2\" srsName=\"CRS:84\"><gml:pos>10 20</gml:pos></gml:Point>") = "Point"` *)
  val parseGeom : string -> GeoGeom.t

  (* `parseGeomWith opts xml` parses a GML geometry element under `opts`.

     Raises: `GisError.GisError` with `FormatError`, `InvalidCrs`, or `LimitExceeded`. *)
  val parseGeomWith : parse_options -> string -> GeoGeom.t

  (* `geomFromXmlElem opts elem` decodes a GML geometry from a parsed `Xml.element`.

     Raises: `GisError.GisError` with `FormatError`, `InvalidCrs`, or `LimitExceeded`. *)
  val geomFromXmlElem : parse_options -> Xml.element -> GeoGeom.t

  (* `toGeomXmlElem opts geom` serializes `geom` to a GML 3.2 `Xml.element`.

     Raises: `GisError.GisError` with `InvalidGeometry` or `FormatError`. *)
  val toGeomXmlElem : write_options -> GeoGeom.t -> Xml.element

  (* `toGeomString geom` serializes `geom` to a standalone GML 3.2 XML string using `defaultWriteOptions`.

     Example: `String.isSubstring "gml:Point" (toGeomString (GeoGeom.point (GeoGeom.xy (1.0, 2.0))))` *)
  val toGeomString : GeoGeom.t -> string

  (* `toGeomStringWith opts geom` serializes `geom` to a GML 3.2 XML string according to `opts`. *)
  val toGeomStringWith : write_options -> GeoGeom.t -> string

  (* `parseFeatureCollection xml` parses a GML 3.2/3.1 `FeatureCollection` XML string using `defaultParseOptions`.

     Raises: `GisError.GisError` with `FormatError`, `InvalidCrs`, or `LimitExceeded`. *)
  val parseFeatureCollection : string -> feature_collection

  (* `parseFeatureCollectionWith opts xml` parses a GML `FeatureCollection` XML string under `opts`.

     Raises: `GisError.GisError` with `FormatError`, `InvalidCrs`, or `LimitExceeded`. *)
  val parseFeatureCollectionWith : parse_options -> string -> feature_collection

  (* `parseFile path` reads and parses a GML `FeatureCollection` file from `path` under `defaultParseOptions`.

     Raises: `GisError.GisError` on malformed XML/GML or exceeded limits, or `IO.Io` on file error. *)
  val parseFile : string -> feature_collection

  (* `parseFileWith opts path` reads and parses a GML `FeatureCollection` file from `path` under `opts`.

     Raises: `GisError.GisError` on malformed XML/GML or exceeded limits, or `IO.Io` on file error. *)
  val parseFileWith : parse_options -> string -> feature_collection

  (* `toFeatureCollectionXmlDoc opts fc` serializes `fc` into a GML 3.2 `Xml.document`. *)
  val toFeatureCollectionXmlDoc : write_options -> feature_collection -> Xml.document

  (* `toFeatureCollectionString fc` serializes `fc` to a GML 3.2 XML string using `defaultWriteOptions`.

     Example: `String.isSubstring "FeatureCollection" (toFeatureCollectionString {id = NONE, srid = SOME 4326, bounds = NONE, features = []})` *)
  val toFeatureCollectionString : feature_collection -> string

  (* `toFeatureCollectionStringWith opts fc` serializes `fc` to a GML 3.2 XML string according to `opts`. *)
  val toFeatureCollectionStringWith : write_options -> feature_collection -> string

  (* `writeFile path fc` atomically writes `toFeatureCollectionString fc` to `path`. *)
  val writeFile : string -> feature_collection -> unit

  (* `writeFileWith opts path fc` atomically writes `toFeatureCollectionStringWith opts fc` to `path`. *)
  val writeFileWith : write_options -> string -> feature_collection -> unit
end
