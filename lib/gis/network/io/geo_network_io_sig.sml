(* OpenStreetMap and GeoJSON network adapters for `GeoNetwork` and `GeoRoute`
   in `lib/gis/network/io`.

   Area: Geospatial and GIS

   Equivalents: `osmnx.graph_from_xml`; `osrm-extract`; `geojson-path-finder`.

   See also: `GEO_NETWORK`, `GEO_ROUTE`, `OSM`, `GEO_JSON` *)
signature GEO_NETWORK_IO =
sig
  (* `fromOsm doc` builds a driving network from an `Osm.document` using `GeoNetwork.defaultBuildOptions`.

     Example: `GeoNetwork.nodeCount (fromOsm Osm.empty) = 0` *)
  val fromOsm : Osm.document -> GeoNetwork.t

  (* `fromOsmWith opts doc` builds a network from `doc` using explicit `opts`.

     Raises: `GisError.GisError` on invalid coordinates or build options. *)
  val fromOsmWith : GeoNetwork.build_options -> Osm.document -> GeoNetwork.t

  (* `fromOsmPbf bytes` decodes `.osm.pbf` bytes and builds a network using `GeoNetwork.defaultBuildOptions`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`. *)
  val fromOsmPbf : Word8Vector.vector -> GeoNetwork.t

  (* `fromOsmPbfWith opts bytes` decodes `.osm.pbf` bytes and builds a network under `opts`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`. *)
  val fromOsmPbfWith : GeoNetwork.build_options -> Word8Vector.vector -> GeoNetwork.t

  (* `fromOsmXml xml` parses `.osm` XML text and builds a network using `GeoNetwork.defaultBuildOptions`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`.

     Example: `GeoNetwork.edgeCount (fromOsmXml "<osm version=\"0.6\"><node id=\"1\" lat=\"0.0\" lon=\"0.0\"/><node id=\"2\" lat=\"0.0\" lon=\"0.001\"/><way id=\"10\"><nd ref=\"1\"/><nd ref=\"2\"/><tag k=\"highway\" v=\"residential\"/></way></osm>") = 2` *)
  val fromOsmXml : string -> GeoNetwork.t

  (* `fromOsmXmlWith opts xml` parses `.osm` XML text and builds a network under `opts`.

     Raises: `GisError.GisError` with `FormatError` or `LimitExceeded`. *)
  val fromOsmXmlWith : GeoNetwork.build_options -> string -> GeoNetwork.t

  (* `fromOsmFile (fmt, path)` reads an `.osm.pbf` or `.osm` file and builds a network.

     Raises: `GisError.GisError` or `IO.Io` on read or format failure. *)
  val fromOsmFile : Osm.format * string -> GeoNetwork.t

  (* `fromOsmFileWith opts (fmt, path)` reads an `.osm.pbf` or `.osm` file under `opts`.

     Raises: `GisError.GisError` or `IO.Io` on read or format failure. *)
  val fromOsmFileWith : GeoNetwork.build_options -> Osm.format * string -> GeoNetwork.t

  (* `fromGeoJson obj` builds a network from a `GeoJson.object` using `GeoNetwork.defaultBuildOptions`.

     Raises: `GisError.GisError` with `InvalidGeometry` on non-finite coordinates.

     Example: `GeoNetwork.nodeCount (fromGeoJson (GeoJson.FeatureCollectionObject (GeoJson.makeFeatureCollection []))) = 0` *)
  val fromGeoJson : GeoJson.object -> GeoNetwork.t

  (* `fromGeoJsonWith opts obj` builds a network from `obj` using explicit `opts`.

     Raises: `GisError.GisError` with `InvalidGeometry` on invalid coordinates or options. *)
  val fromGeoJsonWith : GeoNetwork.build_options -> GeoJson.object -> GeoNetwork.t

  (* `routeToGeoJson res` converts a `GeoRoute.route_result` into a `GeoJson.FeatureObject`. *)
  val routeToGeoJson : GeoRoute.route_result -> GeoJson.object
end
