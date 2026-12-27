(* Newson & Krumm (2009) Hidden Markov Model (HMM) Viterbi GPS map-matching
   for noisy coordinate sequences over `GeoNetwork` for `lib/gis/network`.

   Area: Geospatial and GIS

   Equivalents: `Valhalla` Meili HMM map matcher; `GraphHopper` map-matching; `OSRM` `match`.

   See also: `GEO_NETWORK`, `GEO_ROUTE` *)
signature GEO_MAP_MATCH =
sig
  (* Configuration for HMM Viterbi map-matching. *)
  type match_options = {
    sigmaZMeters : real,
    betaMeters : real,
    candidateRadiusMeters : real,
    maxCandidates : int,
    breakOnUnreachable : bool,
    respectTurnRestrictions : bool
  }

  (* Single snapped GPS observation produced by map-matching. *)
  type matched_point = {
    obsIndex : int,
    rawCoord : GeoGeom.coord,
    snappedCoord : GeoGeom.coord,
    edge : GeoNetwork.edge_id,
    fraction : real,
    distMeters : real
  }

  (* Continuous matched road-network sub-trace between connectivity breaks. *)
  type matched_segment = {
    startIndex : int,
    endIndex : int,
    points : matched_point list,
    edges : GeoNetwork.edge_id list,
    nodes : GeoNetwork.node_id list,
    geom : GeoGeom.t,
    distanceMeters : real,
    logProbability : real
  }

  (* Complete HMM map-matching result across all continuous matched segments. *)
  type match_result = {
    segments : matched_segment list,
    unmatchedIndices : int list,
    totalDistanceMeters : real,
    logProbability : real
  }

  (* Default Newson & Krumm (2009) parameters (`sigmaZ = 4.07` m, `beta = 6.0` m, radius `50.0` m).

     Example: `Real.== (#sigmaZMeters defaultOptions, 4.07)` *)
  val defaultOptions : match_options

  (* `matchCoords net opts coords` snaps noisy WGS 84 GPS coordinates onto `net` via HMM Viterbi.

     Raises: `GisError.GisError` with `InvalidGeometry` on non-finite coordinates or invalid `opts`.

     Example: `let val l = GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (0.01, 0.0)]) val net = GeoNetwork.fromGeoms [(l, GeoNetwork.defaultEdgeAttrs)] val res = matchCoords net defaultOptions (Vector.fromList [GeoGeom.xy (0.002, 0.00005), GeoGeom.xy (0.008, 0.00005)]) in length (#segments res) = 1 end` *)
  val matchCoords : GeoNetwork.t -> match_options -> GeoGeom.coord vector -> match_result
end
