(* GPX track and route adapters for `GeoMapMatch` HMM Viterbi GPS map-matching
   in `lib/gis/network/io`.

   Area: Geospatial and GIS

   Equivalents: `Valhalla` Meili GPX matcher; `GraphHopper` GPX map-matching.

   See also: `GEO_MAP_MATCH`, `GEO_NETWORK_IO`, `GPX` *)
signature GEO_MAP_MATCH_IO =
sig
  (* `matchGpxTrack net opts track` map-matches all track points across segments of `track`.

     Raises: `GisError.GisError` with `InvalidGeometry` on invalid coordinates or options. *)
  val matchGpxTrack : GeoNetwork.t -> GeoMapMatch.match_options -> Gpx.track -> GeoMapMatch.match_result

  (* `matchGpxRoute net opts rte` map-matches the ordered waypoints of `rte`.

     Raises: `GisError.GisError` with `InvalidGeometry` on invalid coordinates or options. *)
  val matchGpxRoute : GeoNetwork.t -> GeoMapMatch.match_options -> Gpx.route -> GeoMapMatch.match_result

  (* `matchGpx net opts gpx` map-matches every track and route in `gpx`.

     Raises: `GisError.GisError` with `InvalidGeometry` on invalid coordinates or options.

     Example: `List.null (matchGpx (GeoNetworkIo.fromOsm Osm.empty) GeoMapMatch.defaultOptions (Gpx.empty "test"))` *)
  val matchGpx : GeoNetwork.t -> GeoMapMatch.match_options -> Gpx.t -> GeoMapMatch.match_result list
end
