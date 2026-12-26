(* GPX track and route adapters for `GeoMapMatch` HMM Viterbi GPS map-matching.

   Implements: GEO_MAP_MATCH_IO *)
structure GeoMapMatchIo :> GEO_MAP_MATCH_IO =
struct
  fun matchGpxTrack (net : GeoNetwork.t) (opts : GeoMapMatch.match_options) (trk : Gpx.track)
                    : GeoMapMatch.match_result =
    let
      val pts = List.concat (List.map #points (#segments trk))
      val coords = Vector.fromList (List.map Gpx.waypointToCoord pts)
    in
      GeoMapMatch.matchCoords net opts coords
    end

  fun matchGpxRoute (net : GeoNetwork.t) (opts : GeoMapMatch.match_options) (rte : Gpx.route)
                    : GeoMapMatch.match_result =
    let
      val coords = Vector.fromList (List.map Gpx.waypointToCoord (#points rte))
    in
      GeoMapMatch.matchCoords net opts coords
    end

  fun matchGpx (net : GeoNetwork.t) (opts : GeoMapMatch.match_options) (gpx : Gpx.t)
               : GeoMapMatch.match_result list =
    let
      val trkRes = List.map (matchGpxTrack net opts) (#tracks gpx)
      val rteRes = List.map (matchGpxRoute net opts) (#routes gpx)
    in
      trkRes @ rteRes
    end
end
