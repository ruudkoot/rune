(* OGC KML 2.2 and compressed KMZ reader, writer, and `GeoGeom` converter for `lib/gis/io`.

   Area: Geospatial and GIS

   See also: `GEO_GEOM`, `GPX`, `GEO_GML`, `GIS_LIMITS` *)
signature KML =
sig
  (* KML stroke style for linear geometries and polygon outlines. *)
  type style_line = {
    color : string option,
    width : real option
  }

  (* KML fill and outline style for polygon geometries. *)
  type style_poly = {
    color : string option,
    fill : bool option,
    outline : bool option
  }

  (* KML icon style for point placemarks. *)
  type style_icon = {
    color : string option,
    scale : real option,
    href : string option
  }

  (* Named or inline KML style definition. *)
  type style = {
    id : string option,
    lineStyle : style_line option,
    polyStyle : style_poly option,
    iconStyle : style_icon option
  }

  (* StyleMap mapping normal and highlight states to style URLs. *)
  type style_map = {
    id : string option,
    normalUrl : string option,
    highlightUrl : string option
  }

  (* KML altitude interpretation mode. *)
  datatype altitude_mode =
      ClampToGround       (* Ignore altitude and drape geometry onto terrain. *)
    | RelativeToGround    (* Interpret altitude relative to ground elevation. *)
    | Absolute            (* Interpret altitude relative to sea level / EGM96. *)
    | ClampToSeaFloor     (* Drape geometry onto the sea floor (`gx:altitudeMode`). *)
    | RelativeToSeaFloor  (* Interpret altitude relative to the sea floor (`gx:altitudeMode`). *)

  (* KML geometry node (`Point`, `LineString`, `Polygon`, or `MultiGeometry`). *)
  datatype kml_geom =
      KmlPoint of {
        coord : GeoGeom.coord,
        extrude : bool,
        altitudeMode : altitude_mode option
      }
    | KmlLineString of {
        coords : GeoGeom.coord vector,
        extrude : bool,
        tessellate : bool,
        altitudeMode : altitude_mode option
      }
    | KmlPolygon of {
        outer : GeoGeom.coord vector,
        inner : GeoGeom.coord vector vector,
        extrude : bool,
        tessellate : bool,
        altitudeMode : altitude_mode option
      }
    | KmlMultiGeometry of kml_geom list

  (* Typed `SimpleData` entry inside a KML `SchemaData` block. *)
  type simple_data = {
    name : string,
    value : string
  }

  (* Untyped `Data` entry inside a KML `ExtendedData` block. *)
  type data_entry = {
    name : string,
    displayName : string option,
    value : string
  }

  (* Structured `ExtendedData` attribute payload on a KML placemark. *)
  type extended_data = {
    data : data_entry list,
    schemaData : (string * simple_data list) list
  }

  (* A KML `Placemark` feature with optional geometry, style, and attributes. *)
  type placemark = {
    id : string option,
    name : string option,
    description : string option,
    visibility : bool option,
    styleUrl : string option,
    inlineStyle : style option,
    extendedData : extended_data option,
    geometry : kml_geom option
  }

  (* Hierarchical KML feature container or leaf placemark. *)
  datatype feature =
      Placemark of placemark
    | Folder of {
        id : string option,
        name : string option,
        description : string option,
        visibility : bool option,
        openFolder : bool option,
        styles : style list,
        styleMaps : style_map list,
        features : feature list
      }
    | Document of {
        id : string option,
        name : string option,
        description : string option,
        styles : style list,
        styleMaps : style_map list,
        features : feature list
      }

  (* Complete parsed KML document. *)
  type t = {
    styles : style list,
    styleMaps : style_map list,
    features : feature list
  }

  (* Options controlling KML/KMZ parsing and resource limits. *)
  type parse_options = {
    limits : GisLimits.limits
  }

  (* Options controlling KML XML serialization. *)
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

  (* Empty KML document.

     Example: `length (#features empty) = 0` *)
  val empty : t

  (* `parse xml` parses an OGC KML 2.2 XML string using `defaultParseOptions`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`.

     Example: `length (#features (parse "<kml xmlns=\"http://www.opengis.net/kml/2.2\"><Document/></kml>")) = 1` *)
  val parse : string -> t

  (* `parseWith opts xml` parses a KML XML string under `opts`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`. *)
  val parseWith : parse_options -> string -> t

  (* `parseFile path` reads and parses a `.kml` file from `path` under `defaultParseOptions`.

     Raises: `GisError.GisError` on malformed XML or exceeded limits, or `IO.Io` on file error. *)
  val parseFile : string -> t

  (* `parseFileWith opts path` reads and parses a `.kml` file from `path` under `opts`.

     Raises: `GisError.GisError` on malformed XML or exceeded limits, or `IO.Io` on file error. *)
  val parseFileWith : parse_options -> string -> t

  (* `fromXmlDoc opts doc` decodes a KML document from a parsed `Xml.document`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`. *)
  val fromXmlDoc : parse_options -> Xml.document -> t

  (* `toXmlDoc opts kml` serializes `kml` into an `Xml.document`.

     Raises: `GisError.GisError` with `FormatError` on invalid coordinates. *)
  val toXmlDoc : write_options -> t -> Xml.document

  (* `toString kml` serializes `kml` to KML 2.2 XML text using `defaultWriteOptions`.

     Example: `String.isSubstring "<kml" (toString empty)` *)
  val toString : t -> string

  (* `toStringWith opts kml` serializes `kml` to KML 2.2 XML text according to `opts`.

     Raises: `GisError.GisError` with `FormatError` on invalid coordinates. *)
  val toStringWith : write_options -> t -> string

  (* `writeFile path kml` atomically writes `toString kml` to `path`. *)
  val writeFile : string -> t -> unit

  (* `writeFileWith opts path kml` atomically writes `toStringWith opts kml` to `path`. *)
  val writeFileWith : write_options -> string -> t -> unit

  (* `fromKmzBytes bytes` extracts the root `.kml` entry from a compressed `.kmz` archive under `defaultParseOptions`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded` on invalid KMZ or zip bombs. *)
  val fromKmzBytes : Word8Vector.vector -> t

  (* `fromKmzBytesWith opts bytes` extracts and parses the root `.kml` entry from `.kmz` bytes under `opts`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`. *)
  val fromKmzBytesWith : parse_options -> Word8Vector.vector -> t

  (* `fromKmzFile path` reads and parses a `.kmz` archive from `path` under `defaultParseOptions`.

     Raises: `GisError.GisError` on invalid KMZ/KML or exceeded limits, or `IO.Io` on file error. *)
  val fromKmzFile : string -> t

  (* `fromKmzFileWith opts path` reads and parses a `.kmz` archive from `path` under `opts`.

     Raises: `GisError.GisError` on invalid KMZ/KML or exceeded limits, or `IO.Io` on file error. *)
  val fromKmzFileWith : parse_options -> string -> t

  (* `toKmzBytes kml` packages `kml` as "doc.kml" inside a compressed `.kmz` ZIP archive.

     Example: `length (#features (fromKmzBytes (toKmzBytes (fromGeoGeom {name = SOME "p"} (GeoGeom.point (GeoGeom.xy (1.0, 2.0))))))) = 1` *)
  val toKmzBytes : t -> Word8Vector.vector

  (* `toKmzFile path kml` atomically writes `toKmzBytes kml` to `path`. *)
  val toKmzFile : string -> t -> unit

  (* `kmlGeomToGeoGeom kg` converts a KML geometry node to `GeoGeom.t` with `srid = SOME 4326`. *)
  val kmlGeomToGeoGeom : kml_geom -> GeoGeom.t

  (* `geoGeomToKmlGeom g` converts a `GeoGeom.t` to a `kml_geom` node.

     Raises: `GisError.GisError` with `InvalidGeometry` or `FormatError` on empty or non-finite geometries. *)
  val geoGeomToKmlGeom : GeoGeom.t -> kml_geom

  (* `toGeoGeom kml` flattens all placemark geometries in `kml` into a `GeoGeom.t` (`srid = SOME 4326`). *)
  val toGeoGeom : t -> GeoGeom.t

  (* `fromGeoGeom {name} g` wraps `g` into a single-placemark KML document.

     Raises: `GisError.GisError` with `InvalidGeometry` or `FormatError` on empty or invalid coordinates. *)
  val fromGeoGeom : {name : string option} -> GeoGeom.t -> t

  (* `toFeatures kml` flattens all placemarks in `kml` into `GeoGeom.feature list` (`srid = SOME 4326`). *)
  val toFeatures : t -> GeoGeom.feature list

  (* `fromFeatures {name} fs` builds a KML `Document` containing placemarks for each feature in `fs`.

     Raises: `GisError.GisError` with `FormatError` on invalid coordinates. *)
  val fromFeatures : {name : string option} -> GeoGeom.feature list -> t
end
