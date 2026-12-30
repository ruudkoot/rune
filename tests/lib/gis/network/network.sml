(* libraries: test/unit graph geom2d gis gis/network *)
(* Unit tests for core GeoNetwork (LineString & pre-noded segment network
   construction, intersection splitting, bridge/tunnel layers, turn restrictions,
   and spatial snapping) without gis/io dependencies. *)
structure GisNetworkTests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure E = GisError
  structure G = GeoGeom
  structure GN = GeoNetwork

  fun isCode code (E.GisError {code = c, ...}) = c = code
    | isCode _ _ = false

  fun approx (eps : real) (a : real, b : real) : bool = Real.abs (a - b) <= eps

  fun testFromSegmentsAndRestrictions () =
    let
      (* Nodes: 0:(0.0, 0.0), 1:(0.01, 0.0), 2:(0.02, 0.0), 3:(0.01, 0.01), 4:(0.01, -0.01) *)
      val nodes = Vector.fromList [
        G.xy (0.0, 0.0),
        G.xy (0.01, 0.0),
        G.xy (0.02, 0.0),
        G.xy (0.01, 0.01),
        G.xy (0.01, ~0.01)
      ]
      val spd100 = GN.resolveSpeedKmh (GN.defaultBuildOptions, [("maxspeed", "60")], SOME "primary")
      val spd101 = GN.resolveSpeedKmh (GN.defaultBuildOptions, [("maxspeed", "30 mph")], SOME "secondary")
      val segs : GN.segment_spec list = [
        {src = 0, dst = 1, coords = Vector.fromList [G.xy (0.0, 0.0), G.xy (0.01, 0.0)],
         forward = true, reverse = true, speedKmh = spd100, roadClass = SOME "primary",
         name = SOME "Main St", tags = [("highway", "primary")], wayId = SOME (IntInf.fromInt 100)},
        {src = 1, dst = 2, coords = Vector.fromList [G.xy (0.01, 0.0), G.xy (0.02, 0.0)],
         forward = true, reverse = true, speedKmh = spd100, roadClass = SOME "primary",
         name = SOME "Main St", tags = [("highway", "primary")], wayId = SOME (IntInf.fromInt 100)},
        {src = 4, dst = 1, coords = Vector.fromList [G.xy (0.01, ~0.01), G.xy (0.01, 0.0)],
         forward = true, reverse = false, speedKmh = spd101, roadClass = SOME "secondary",
         name = SOME "Cross Ave", tags = [("highway", "secondary"), ("oneway", "yes")], wayId = SOME (IntInf.fromInt 101)},
        {src = 1, dst = 3, coords = Vector.fromList [G.xy (0.01, 0.0), G.xy (0.01, 0.01)],
         forward = true, reverse = false, speedKmh = spd101, roadClass = SOME "secondary",
         name = SOME "Cross Ave", tags = [("highway", "secondary"), ("oneway", "yes")], wayId = SOME (IntInf.fromInt 101)}
      ]
      val net = GN.fromSegments {
        nodes = nodes,
        segments = segs,
        wayRestrictions = [
          {fromWay = IntInf.fromInt 100, viaNode = 1, toWay = IntInf.fromInt 101, kind = GN.NoLeftTurn}
        ]
      }
      val g = GN.graph net
      val dg = GN.distanceGraph net
      val secEdges = List.filter (fn eid =>
        #roadClass (GN.edgeInfo (net, eid)) = SOME "secondary")
        (List.tabulate (GN.edgeCount net, fn i => i))
      val trs = GN.turnRestrictions net
    in
      check ("node count = 5", GN.nodeCount net = 5);
      check ("edge count = 6", GN.edgeCount net = 6);
      check ("CSR node/edge count matches",
        GraphCsr.nodeCount g = 5 andalso GraphCsr.edgeCount g = 6
        andalso GraphCsr.nodeCount dg = 5 andalso GraphCsr.edgeCount dg = 6);
      check ("secondary way has 2 oneway edges", length secEdges = 2);
      check ("30 mph parsed accurately",
        List.all (fn eid => approx 1.0e~3 (#maxSpeedKmh (GN.edgeInfo (net, eid)), 48.28032)) secEdges);
      check ("turn restrictions resolved across way edges", length trs = 2);
      check ("isTurnAllowed blocks restricted turn",
        List.all (fn tr =>
          not (GN.isTurnAllowed (net, #fromEdge tr, #viaNode tr, #toEdge tr))) trs)
    end

  fun testGeomsIntersectionAndBridgeLayers () =
    let
      val l1 = G.lineString (Vector.fromList [G.xy (0.0, 0.0), G.xy (0.02, 0.0)])
      val l2 = G.lineString (Vector.fromList [G.xy (0.01, ~0.01), G.xy (0.01, 0.01)])
      val netSplit = GN.fromGeoms [(l1, GN.defaultEdgeAttrs), (l2, GN.defaultEdgeAttrs)]

      val bridgeAttrs : GN.edge_attrs = {
        name = SOME "Overpass",
        roadClass = SOME "primary",
        oneway = false,
        maxSpeedKmh = SOME 80.0,
        access = true,
        tags = [("bridge", "yes"), ("layer", "1")]
      }
      val netBridge = GN.fromGeoms [(l1, GN.defaultEdgeAttrs), (l2, bridgeAttrs)]

      (* 3-way crossing at the exact same point (0.01, 0.0) must not emit zero-length self-loops *)
      val l3 = G.lineString (Vector.fromList [G.xy (0.00, ~0.01), G.xy (0.02, 0.01)])
      val net3Way = GN.fromGeoms [(l1, GN.defaultEdgeAttrs), (l2, GN.defaultEdgeAttrs), (l3, GN.defaultEdgeAttrs)]
      val allNonSelfLoop =
        List.all (fn eid =>
          let val info = GN.edgeInfo (net3Way, eid)
          in #src info <> #dst info end) (List.tabulate (GN.edgeCount net3Way, fn i => i))
      val lowClampSpd = GN.resolveSpeedKmh ({
        profile = GN.Foot, defaultSpeedKmh = 5.0, splitAtIntersections = true, maxSpeedClampKmh = 0.5
      }, [], NONE)
    in
      check ("planar crossing splits into 5 nodes, 8 edges",
        GN.nodeCount netSplit = 5 andalso GN.edgeCount netSplit = 8);
      check ("bridge crossing keeps 4 nodes, 4 edges (disconnected layers)",
        GN.nodeCount netBridge = 4 andalso GN.edgeCount netBridge = 4);
      check ("3-way coincident crossing creates 7 nodes, 12 edges, no self-loops",
        GN.nodeCount net3Way = 7 andalso GN.edgeCount net3Way = 12 andalso allNonSelfLoop);
      check ("maxSpeedClampKmh < 1.0 is honored", approx 1.0e~9 (lowClampSpd, 0.5))
    end

  fun testSpatialSnappingAndErrors () =
    let
      val l = G.lineString (Vector.fromList [
        G.xy (0.0, 0.0),
        G.xy (0.01, 0.0),
        G.xy (0.01, 0.01)
      ])
      val net = GN.fromGeoms [(l, GN.defaultEdgeAttrs)]
      val q = G.xy (0.005, 0.0005)
      val snapOpt = GN.nearestEdge (net, q)
      val nearList = GN.nearestEdges (net, q, 200.0)
      val nodeOpt = GN.nearestNode (net, G.xy (0.0098, 0.0098))
    in
      check ("nearestEdge snaps close to (0.005, 0.0)",
        case snapOpt of
          SOME sr => approx 1.0e~4 (#x (#coord sr), 0.005) andalso approx 1.0e~4 (#y (#coord sr), 0.0)
                     andalso #distMeters sr < 60.0
        | NONE => false);
      check ("nearestEdges returns bidirectional pair within 200m", length nearList = 2);
      check ("nearestNode finds endpoint (0.01, 0.01)",
        case nodeOpt of
          SOME r => approx 1.0e~6 (#y (#coord r), 0.01) andalso #distMeters r < 40.0
        | NONE => false);
      raises ("nodeCoord out of range raises InvalidGeometry", isCode E.InvalidGeometry, fn () =>
        ignore (GN.nodeCoord (net, 99)));
      raises ("edgeInfo out of range raises InvalidGeometry", isCode E.InvalidGeometry, fn () =>
        ignore (GN.edgeInfo (net, ~1)));
      raises ("non-finite query raises InvalidGeometry", isCode E.InvalidGeometry, fn () =>
        ignore (GN.nearestEdge (net, G.xy (0.0 / 0.0, 0.0))))
    end

  val tests =
    Test.describe "gis/network/network"
      [Test.it "from-segments-and-restrictions" testFromSegmentsAndRestrictions,
       Test.it "geoms-intersection-and-bridge-layers" testGeomsIntersectionAndBridgeLayers,
       Test.it "spatial-snapping-and-errors" testSpatialSnappingAndErrors]
end

structure GisNetworkMain = Main (struct val name = "gis/network/network" val tests = GisNetworkTests.tests end)
val () = GisNetworkMain.main ()
