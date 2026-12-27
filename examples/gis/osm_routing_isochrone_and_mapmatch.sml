(* Standalone Rune-only example: Ingest an OSM PBF road network with turn
   restrictions into GeoNetwork, compute turn-restricted A* routes, OD matrix,
   and travel-time GeoIsochrone polygons, snap a noisy GPX trace via HMM
   Viterbi GeoMapMatch, and render onto a GeoMap exported to SVG 2 & PNG.
   Supports optional --out DIR and -h/--help. *)
structure OsmRoutingIsochroneAndMapMatchExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("osm_routing_isochrone_and_mapmatch failed: " ^ msg)

  fun fmt2 (x : real) : string =
    if not (Real.isFinite x) then "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 2)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 2)) x

  fun writeBytes (path : string, bytes : Word8Vector.vector) : unit =
    let
      val outs = BinIO.openOut path
      val () = (BinIO.output (outs, bytes); BinIO.closeOut outs)
               handle ex => (BinIO.closeOut outs; raise ex)
    in () end

  fun writeText (path : string, text : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, text); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
    in () end

  fun withTempDir (f : string -> 'a) : 'a =
    let
      val base = OS.FileSys.tmpName ()
      val () = (OS.FileSys.remove base handle OS.SysErr _ => ())
      val () = OS.FileSys.mkDir base
      fun cleanup () =
        (let
           val ds = OS.FileSys.openDir base
           fun lp () =
             case OS.FileSys.readDir ds of
               NONE => ()
             | SOME nm =>
                 (if nm <> "." andalso nm <> ".." then
                    (OS.FileSys.remove (OS.Path.concat (base, nm))
                     handle OS.SysErr _ => ())
                  else ();
                  lp ())
           val () = (lp () handle ex => (OS.FileSys.closeDir ds; raise ex))
           val () = OS.FileSys.closeDir ds
         in
           OS.FileSys.rmDir base
         end)
        handle OS.SysErr _ => ()
    in
      (let val r = f base val () = cleanup () in r end)
      handle ex => (cleanup (); raise ex)
    end

  datatype cli_mode = Help | Run of string option

  fun parseArgs (args : string list) : cli_mode =
    let
      fun loop ([], outOpt) = Run outOpt
        | loop ("-h" :: _, _) = Help
        | loop ("--help" :: _, _) = Help
        | loop ("--out" :: dir :: rest, _) =
            if String.size dir = 0 then raise Fail "empty --out directory"
            else loop (rest, SOME dir)
        | loop (["--out"], _) = raise Fail "missing directory after --out"
        | loop (arg :: rest, outOpt) =
            if String.isPrefix "--out=" arg then
              let val dir = String.extract (arg, 6, NONE)
              in
                if String.size dir = 0 then raise Fail "empty --out directory"
                else loop (rest, SOME dir)
              end
            else raise Fail ("unknown argument: " ^ arg)
    in
      loop (args, NONE)
    end

  fun ensureDir (dir : string) : unit =
    let val exists = (OS.FileSys.isDir dir handle OS.SysErr _ => false)
    in
      if exists then ()
      else
        let
          val parent = OS.Path.dir dir
          val () =
            if String.size parent > 0 andalso parent <> dir andalso parent <> "." andalso parent <> "/" then
              ensureDir parent
            else ()
        in
          OS.FileSys.mkDir dir
        end
    end

  fun withOutputDir (outOpt : string option, f : string -> 'a) : 'a =
    case outOpt of
      NONE => withTempDir f
    | SOME dir => (ensureDir dir; f dir)

  fun memberInt (x : int, xs : int list) : bool =
    List.exists (fn y => y = x) xs

  fun uniqueSvgTagIds (sc : Draw.scene) : Draw.scene =
    let
      val seen : int list ref = ref []
      val nextFrag = ref 100000
      fun freshId (orig : int) : int =
        if not (memberInt (orig, !seen)) then
          (seen := orig :: !seen; orig)
        else
          let val k = !nextFrag in nextFrag := k + 1; k end
      fun walk (n : Draw.node) : Draw.node =
        case n of
          Draw.Tagged {id, role, child} =>
            Draw.Tagged {id = freshId id, role = role, child = walk child}
        | Draw.Group ns => Draw.Group (List.map walk ns)
        | Draw.Transform (m, c) => Draw.Transform (m, walk c)
        | Draw.Clip {contours, rule, child} =>
            Draw.Clip {contours = contours, rule = rule, child = walk child}
        | Draw.Mask {mode, mask, child} =>
            Draw.Mask {mode = mode, mask = walk mask, child = walk child}
        | Draw.Opacity (a, c) => Draw.Opacity (a, walk c)
        | Draw.Blend (bm, c) => Draw.Blend (bm, walk c)
        | Draw.DropShadow {dxPt, dyPt, blurRadiusPt, color, child} =>
            Draw.DropShadow {
              dxPt = dxPt, dyPt = dyPt, blurRadiusPt = blurRadiusPt,
              color = color, child = walk child
            }
        | leaf => leaf
    in
      {
        widthPt = #widthPt sc,
        heightPt = #heightPt sc,
        background = #background sc,
        root = walk (#root sc)
      }
    end

  fun runExample (outOpt : string option) : unit =
    withOutputDir (outOpt, fn dir =>
      let
        (* 1. Build synthetic 3x3 urban road grid in OSM + PBF encode/decode + turn restriction *)
        (* Grid nodes 1..9 at lon = 4.900 + c*0.004, lat = 52.360 + r*0.004 *)
        fun gridLon c = 4.900 + Real.fromInt c * 0.004
        fun gridLat r = 52.360 + Real.fromInt r * 0.004
        fun nodeId (r, c) = IntInf.fromInt (r * 3 + c + 1)
        val osmNodes : Osm.node list =
          List.concat (List.tabulate (3, fn r =>
            List.tabulate (3, fn c => {
              id = nodeId (r, c),
              lat = gridLat r,
              lon = gridLon c,
              tags = [],
              info = NONE
            })))

        fun mkWay (wid : int, a : IntInf.int, b : IntInf.int, name : string, spd : string, oneway : bool) : Osm.way = {
          id = IntInf.fromInt wid,
          refs = Vector.fromList [a, b],
          tags = [("highway", "residential"), ("name", name), ("maxspeed", spd)]
                 @ (if oneway then [("oneway", "yes")] else []),
          info = NONE
        }
        val osmWays : Osm.way list = [
          (* Horizontal streets: row 0 (1-2-3), row 1 (4-5-6), row 2 (7-8-9) *)
          mkWay (101, nodeId (0, 0), nodeId (0, 1), "South St W", "40", false),
          mkWay (102, nodeId (0, 1), nodeId (0, 2), "South St E", "40", false),
          mkWay (103, nodeId (1, 0), nodeId (1, 1), "Center Ave W", "50", false),
          mkWay (104, nodeId (1, 1), nodeId (1, 2), "Center Ave E", "50", false),
          mkWay (105, nodeId (2, 0), nodeId (2, 1), "North St W", "40", false),
          mkWay (106, nodeId (2, 1), nodeId (2, 2), "North St E", "40", false),
          (* Vertical avenues: col 0 (1-4-7, with 7->4 oneway), col 1 (2-5-8), col 2 (3-6-9) *)
          mkWay (107, nodeId (0, 0), nodeId (1, 0), "West Blvd S", "40", false),
          mkWay (108, nodeId (2, 0), nodeId (1, 0), "West Blvd N", "40", true),
          mkWay (109, nodeId (0, 1), nodeId (1, 1), "Main Blvd S", "50", false),
          mkWay (110, nodeId (1, 1), nodeId (2, 1), "Main Blvd N", "50", false),
          mkWay (111, nodeId (0, 2), nodeId (1, 2), "East Blvd S", "40", false),
          mkWay (112, nodeId (1, 2), nodeId (2, 2), "East Blvd N", "40", false)
        ]
        (* Forbid left turn at center intersection (node 5): Center Ave W (103) -> Main Blvd N (110) *)
        val osmRels : Osm.relation list = [{
          id = IntInf.fromInt 501,
          members = [
            {memberType = Osm.WayMember, refId = IntInf.fromInt 103, role = "from"},
            {memberType = Osm.NodeMember, refId = nodeId (1, 1), role = "via"},
            {memberType = Osm.WayMember, refId = IntInf.fromInt 110, role = "to"}
          ],
          tags = [("type", "restriction"), ("restriction", "no_left_turn")],
          info = NONE
        }]
        val osmDoc : Osm.document = {
          header = NONE,
          nodes = osmNodes,
          ways = osmWays,
          relations = osmRels,
          changesets = []
        }
        val pbfBytes = Osm.encodePbf osmDoc
        val net = GeoNetworkIo.fromOsmPbf pbfBytes
        val () = need (GeoNetwork.nodeCount net = 9 andalso GeoNetwork.edgeCount net = 23 andalso
                       not (List.null (GeoNetwork.turnRestrictions net)),
                       "expected 9 nodes, 23 directed edges, and turn restriction")

        (* 2. Turn-restricted A* vs unconstrained A* routing *)
        val srcCoord = GeoGeom.xy (gridLon 0, gridLat 1) (* node (1,0) = 4 *)
        val dstCoord = GeoGeom.xy (gridLon 1, gridLat 2) (* node (2,1) = 8 *)
        val optsRestricted = GeoRoute.defaultOptions
        val optsFree : GeoRoute.route_options = {
          costMode = GeoRoute.TravelTime,
          algorithm = GeoRoute.AStar,
          respectTurnRestrictions = false,
          turnPenalties = #turnPenalties GeoRoute.defaultOptions,
          maxSnapDistMeters = 500.0
        }
        val routeRestricted = Option.valOf (GeoRoute.route net optsRestricted (srcCoord, dstCoord))
        val routeFree = Option.valOf (GeoRoute.route net optsFree (srcCoord, dstCoord))
        val () = need (#distanceMeters routeRestricted > #distanceMeters routeFree andalso
                       List.length (#maneuvers routeRestricted) >= 3,
                       "turn-restricted route must detour around no_left_turn")

        val od = GeoRoute.odMatrix net optsRestricted
          (Vector.fromList [srcCoord, GeoGeom.xy (gridLon 0, gridLat 0)],
           Vector.fromList [dstCoord, GeoGeom.xy (gridLon 2, gridLat 2)])
        val () = need (Real.isFinite (GeoRoute.odCost (od, 0, 1)), "OD matrix entry unreachable")

        (* 3. Travel-time GeoIsochrone polygons from center intersection (node 5) *)
        val centerCoord = GeoGeom.xy (gridLon 1, gridLat 1)
        val isoOpts : GeoIsochrone.options = {
          costMode = GeoRoute.TravelTime,
          respectTurnRestrictions = true,
          concavity = 0.35,
          bufferMeters = 35.0,
          maxSnapDistMeters = 500.0
        }
        val isoBands = GeoIsochrone.isochrone net isoOpts centerCoord [25.0, 50.0]
        val () = need (List.length isoBands = 2 andalso
                       List.all (fn (_, g) => GeoValid.isValid g) isoBands,
                       "expected 2 valid isochrone polygons")
        val area25 = GeoTopo.area (#2 (List.nth (isoBands, 0)))
        val area50 = GeoTopo.area (#2 (List.nth (isoBands, 1)))
        val () = need (area50 >= area25 andalso area25 > 0.0,
                       "50s isochrone must be at least as large as 25s isochrone")

        (* 4. Noisy GPX trace + HMM Viterbi GeoMapMatch *)
        val rawPts = [
          (gridLon 0 + 0.00010, gridLat 0 + 0.00008),
          (gridLon 0 + 0.00200, gridLat 0 - 0.00009),
          (gridLon 1 - 0.00008, gridLat 0 + 0.00010),
          (gridLon 2 + 0.00009, gridLat 0 + 0.00005),
          (gridLon 2 - 0.00008, gridLat 1 + 0.00006),
          (gridLon 2 + 0.00010, gridLat 2 - 0.00007)
        ]
        val gpxTrack : Gpx.track = {
          name = SOME "NoisyBikeRide",
          cmt = NONE, desc = NONE, src = NONE, links = [],
          number = SOME 1, trkType = NONE, extensions = [],
          segments = [{
            points = List.map (fn (lo, la) => Gpx.makeWaypoint (la, lo)) rawPts,
            extensions = []
          }]
        }
        val gpxDoc : Gpx.t = {
          version = Gpx.V1_1, creator = "RuneGis", metadata = NONE,
          waypoints = [], routes = [], tracks = [gpxTrack], extensions = []
        }
        val gpxParsed = Gpx.parse (Gpx.toString gpxDoc)
        val matchRes = GeoMapMatchIo.matchGpxTrack net GeoMapMatch.defaultOptions
          (hd (#tracks gpxParsed))
        val () = need (List.length (#segments matchRes) = 1 andalso
                       List.null (#unmatchedIndices matchRes) andalso
                       #totalDistanceMeters matchRes > 1000.0,
                       "HMM map-matching failed to snap full GPX track")

        (* 5. Render network, isochrones, A* route, matched path, and GPS points onto GeoMap *)
        val roadGeoms = List.tabulate (GeoNetwork.edgeCount net, fn eid => {
          id = "e" ^ Int.toString eid,
          geometry = GeoNetwork.edgeGeom (net, eid),
          style = NONE
        })
        val isoFeats = List.map (fn (cutoff, poly) => {
          id = "iso_" ^ Int.toString (Real.round cutoff),
          geometry = poly,
          style = NONE
        }) (List.rev isoBands)
        val matchedLine = #geom (hd (#segments matchRes))
        val gpsFeatures = List.map (fn (lo, la) => {
          id = "gps",
          lonLat = (lo, la),
          style = NONE
        }) rawPts

        val map =
          GeoMap.withTitle "OSM Turn-Restricted A*, Isochrones & HMM Map-Match" (
            GeoMap.withSubtitle "Pure SML: GeoNetwork + GeoRoute + GeoIsochrone + GeoMapMatch" (
              GeoMap.withTheme VizTheme.publication (
                GeoMap.withSize (440.0, 340.0) (
                  GeoMap.withCrs Crs.webMercator (
                    GeoMap.withExtent {
                      minX = 4.8985, minY = 52.3585,
                      maxX = 4.9095, maxY = 52.3695
                    } (
                      GeoMap.withNorthArrow GeoMap.defaultNorthArrowOptions (
                        GeoMap.withScaleBar GeoMap.defaultScaleBarOptions (
                          GeoMap.addPoints {
                            id = "raw_gps",
                            features = gpsFeatures,
                            defaultStyle = {
                              marker = VizLegend.MarkerCross,
                              radiusPt = 3.5,
                              fill = Color.fromRgb8 (213, 94, 0),
                              stroke = SOME (Color.fromRgb8 (213, 94, 0)),
                              strokeWidthPt = 1.2
                            }
                          } (
                            GeoMap.addLines {
                              id = "matched_gpx",
                              features = [{id = "hmm_track", geometry = matchedLine, style = NONE}],
                              defaultStyle = {
                                color = Color.fromRgb8 (0, 158, 115),
                                widthPt = 2.6,
                                dash = [],
                                cap = DrawPath.CapRound,
                                join = DrawPath.JoinRound
                              }
                            } (
                              GeoMap.addLines {
                                id = "astar_route",
                                features = [{id = "detour", geometry = #geom routeRestricted, style = NONE}],
                                defaultStyle = {
                                  color = Color.fromRgb8 (0, 114, 178),
                                  widthPt = 2.8,
                                  dash = [5.0, 3.0],
                                  cap = DrawPath.CapRound,
                                  join = DrawPath.JoinRound
                                }
                              } (
                                GeoMap.addLines {
                                  id = "roads",
                                  features = roadGeoms,
                                  defaultStyle = {
                                    color = Color.fromRgb8 (130, 138, 148),
                                    widthPt = 1.1,
                                    dash = [],
                                    cap = DrawPath.CapRound,
                                    join = DrawPath.JoinRound
                                  }
                                } (
                                  GeoMap.addPolygons {
                                    id = "isochrones",
                                    features = isoFeats,
                                    defaultStyle = {
                                      fill = SOME (Color.withAlpha 0.18 (Color.fromRgb8 (86, 180, 233))),
                                      stroke = SOME (Color.fromRgb8 (86, 180, 233)),
                                      strokeWidthPt = 1.0,
                                      dash = []
                                    }
                                  } GeoMap.empty))))))))))))

        val book = FontBook.default ()
        val compiled = GeoMap.compile (GeoMap.withFontBook book map)
        val sc = GeoMap.scene compiled
        val svgDoc = SvgDraw.fromDraw (uniqueSvgTagIds sc)
        val svgDiags = SvgValidate.validate Svg.Svg2 svgDoc
        val () = need (SvgValidate.isValid Svg.Svg2 svgDoc andalso List.null svgDiags,
                       "route map SVG 2 validation failed")
        val svgText = Svg.toString svgDoc
        val img = GeoMap.toImage {widthPx = 440, heightPx = 340} map
        val pngBytes = Png.encode img

        val pSvg = OS.Path.concat (dir, "osm_routing_map.svg")
        val pPng = OS.Path.concat (dir, "osm_routing_map.png")
        val () = writeText (pSvg, svgText)
        val () = writeBytes (pPng, pngBytes)
      in
        print "OSM Routing, Isochrones & HMM Map-Matching Example\n";
        print ("  GeoNetwork: pbfBytes=" ^ Int.toString (Word8Vector.length pbfBytes) ^
               " nodes=" ^ Int.toString (GeoNetwork.nodeCount net) ^
               " edges=" ^ Int.toString (GeoNetwork.edgeCount net) ^ "\n");
        print ("  A* Route: free=" ^ fmt2 (#distanceMeters routeFree) ^ "m" ^
               " turnRestricted=" ^ fmt2 (#distanceMeters routeRestricted) ^ "m" ^
               " maneuvers=" ^ Int.toString (List.length (#maneuvers routeRestricted)) ^ "\n");
        print ("  Isochrone: bands=2 (25s, 50s) valid=true\n");
        print ("  MapMatch: matchedDist=" ^ fmt2 (#totalDistanceMeters matchRes) ^ "m" ^
               " unmatched=0\n");
        print ("  Render: svg2Bytes=" ^ Int.toString (String.size svgText) ^
               " pngBytes=" ^ Int.toString (Word8Vector.length pngBytes) ^
               " (" ^ Int.toString (Image.width img) ^ "x" ^ Int.toString (Image.height img) ^ ")\n");
        case outOpt of
          NONE => ()
        | SOME d => print ("  saved: " ^ d ^ " (osm_routing_map.{svg,png})\n")
      end)

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: osm_routing_isochrone_and_mapmatch [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = OsmRoutingIsochroneAndMapMatchExample.main ()
