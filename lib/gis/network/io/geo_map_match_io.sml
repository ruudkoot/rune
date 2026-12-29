(* GPX track and route adapters for `GeoMapMatch` HMM Viterbi GPS map-matching.

   Implements: GEO_MAP_MATCH_IO *)
structure GeoMapMatchIo :> GEO_MAP_MATCH_IO =
struct
  structure E = GisError

  fun validateWaypoint (w : Gpx.waypoint) : unit =
    let
      val lat = #lat w
      val lon = #lon w
      val eleOk =
        case #ele w of
          NONE => true
        | SOME z => Real.isFinite z
    in
      if Real.isFinite lat andalso Real.isFinite lon
         andalso lat >= ~90.0 andalso lat <= 90.0
         andalso lon >= ~180.0 andalso lon <= 180.0
         andalso eleOk
      then ()
      else E.fail (E.InvalidGeometry, "invalid GPX waypoint coordinate")
    end

  fun waypointsToCoords (pts : Gpx.waypoint list) : GeoGeom.coord vector =
    Vector.fromList (List.map (fn w => (validateWaypoint w; Gpx.waypointToCoord w)) pts)

  fun matchGpxTrack (net : GeoNetwork.t) (opts : GeoMapMatch.match_options) (trk : Gpx.track)
                    : GeoMapMatch.match_result =
    let
      val pts = List.concat (List.map #points (#segments trk))
      val coords = waypointsToCoords pts
    in
      GeoMapMatch.matchCoords net opts coords
    end

  fun matchGpxRoute (net : GeoNetwork.t) (opts : GeoMapMatch.match_options) (rte : Gpx.route)
                    : GeoMapMatch.match_result =
    let
      val coords = waypointsToCoords (#points rte)
    in
      GeoMapMatch.matchCoords net opts coords
    end

  fun matchGpx (net : GeoNetwork.t) (opts : GeoMapMatch.match_options) (gpx : Gpx.t)
               : GeoMapMatch.match_result list =
    let
      val _ = GeoMapMatch.matchCoords net opts (Vector.fromList [])
      val trkRes = List.map (matchGpxTrack net opts) (#tracks gpx)
      val rteRes = List.map (matchGpxRoute net opts) (#routes gpx)
    in
      trkRes @ rteRes
    end
end
