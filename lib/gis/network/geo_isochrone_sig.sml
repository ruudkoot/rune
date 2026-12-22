(* Travel-time and travel-distance reachability isochrone polygon extraction
   via bounded Dijkstra, edge interpolation, and concave-hull buffering for
   `lib/gis/network`.

   Area: Geospatial and GIS

   See also: `GEO_NETWORK`, `GEO_ROUTE`, `GEO_TOPO`, `GEO_BUFFER` *)
signature GEO_ISOCHRONE =
sig
  (* Configuration for bounded-Dijkstra reachability and polygon extraction. *)
  type options = {
    costMode : GeoRoute.cost_mode,
    respectTurnRestrictions : bool,
    concavity : real,
    bufferMeters : real,
    maxSnapDistMeters : real
  }

  (* Default options (`TravelTime`, `respectTurnRestrictions = true`, `concavity = 0.35`, `bufferMeters = 25.0`).

     Example: `Real.== (#bufferMeters defaultOptions, 25.0)` *)
  val defaultOptions : options

  (* `isochrone net opts origin cutoffs` builds nested valid `GeoGeom.Polygon` reachability bands.

     Cutoffs are sorted ascending; each `(cutoff, polygon)` strictly encloses all reachable
     network nodes and interpolated edge frontiers within `cutoff`.

     Raises: `GisError.GisError` with `InvalidGeometry` on non-finite or non-positive cutoffs or options.

     Example: `let val l = GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (0.01, 0.0), GeoGeom.xy (0.01, 0.01)]) val net = GeoNetwork.fromGeoms [(l, GeoNetwork.defaultEdgeAttrs)] val bands = isochrone net defaultOptions (GeoGeom.xy (0.0, 0.0)) [30.0, 120.0] in length bands = 2 andalso GeoValid.isValid (#2 (hd bands)) end` *)
  val isochrone : GeoNetwork.t -> options -> GeoGeom.coord -> real list -> (real * GeoGeom.t) list

  (* `isochroneNodes net opts originNode cutoffs` builds nested valid `GeoGeom.Polygon` bands from `originNode`.

     Raises: `GisError.GisError` with `InvalidGeometry` on invalid node ID, cutoffs, or options. *)
  val isochroneNodes : GeoNetwork.t -> options -> GeoNetwork.node_id -> real list -> (real * GeoGeom.t) list

  (* `reachableNodes net opts origin cutoff` returns all `(node, cost)` pairs reachable within `cutoff`.

     Raises: `GisError.GisError` with `InvalidGeometry` on invalid coordinate, cutoff, or options.

     Example: `let val l = GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (0.005, 0.0)]) val net = GeoNetwork.fromGeoms [(l, GeoNetwork.defaultEdgeAttrs)] in length (reachableNodes net defaultOptions (GeoGeom.xy (0.0, 0.0)) 120.0) = 2 end` *)
  val reachableNodes : GeoNetwork.t -> options -> GeoGeom.coord -> real -> (GeoNetwork.node_id * real) list
end
