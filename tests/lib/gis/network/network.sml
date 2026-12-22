(* libraries: test/unit graph geom2d gis gis/io gis/network *)
(* Unit tests for GeoNetwork (OSM PBF/XML & LineString network construction,
   intersection splitting, speed/oneway profiles, turn restrictions, and spatial
   snapping) (docs/plans/lib/gis.md, M16). *)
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

  fun makeSampleOsmDoc () : Osm.document =
    let
      (* Grid intersection at node 2 (0.01, 0.0), plus side roads and a footway. *)
      val nodes : Osm.node list = [
        {id = IntInf.fromInt 1, lat = 0.0, lon = 0.0, tags = [], info = NONE},
        {id = IntInf.fromInt 2, lat = 0.0, lon = 0.01, tags = [], info = NONE},
        {id = IntInf.fromInt 3, lat = 0.0, lon = 0.02, tags = [], info = NONE},
        {id = IntInf.fromInt 4, lat = 0.01, lon = 0.01, tags = [], info = NONE},
        {id = IntInf.fromInt 5, lat = ~0.01, lon = 0.01, tags = [], info = NONE},
        {id = IntInf.fromInt 6, lat = 0.005, lon = 0.015, tags = [], info = NONE}
      ]
      val ways : Osm.way list = [
        (* Way 100: east-west primary road 1 -> 2 -> 3, splits at node 2 *)
        {id = IntInf.fromInt 100,
         refs = Vector.fromList [IntInf.fromInt 1, IntInf.fromInt 2, IntInf.fromInt 3],
         tags = [("highway", "primary"), ("name", "Main St"), ("maxspeed", "60")],
         info = NONE},
        (* Way 101: north-south oneway 5 -> 2 -> 4, splits at node 2 *)
        {id = IntInf.fromInt 101,
         refs = Vector.fromList [IntInf.fromInt 5, IntInf.fromInt 2, IntInf.fromInt 4],
         tags = [("highway", "secondary"), ("name", "Cross Ave"), ("oneway", "yes"), ("maxspeed", "30 mph")],
         info = NONE},
        (* Way 102: pedestrian footway 2 -> 6 (excluded in Drive, included in Foot) *)
        {id = IntInf.fromInt 102,
         refs = Vector.fromList [IntInf.fromInt 2, IntInf.fromInt 6],
         tags = [("highway", "footway"), ("name", "Park Path")],
         info = NONE}
      ]
      (* Turn restriction: no_left_turn from way 100 via node 2 onto way 101 *)
      val rels : Osm.relation list = [
        {id = IntInf.fromInt 900,
         members = [
           {memberType = Osm.WayMember, refId = IntInf.fromInt 100, role = "from"},
           {memberType = Osm.NodeMember, refId = IntInf.fromInt 2, role = "via"},
           {memberType = Osm.WayMember, refId = IntInf.fromInt 101, role = "to"}
         ],
         tags = [("type", "restriction"), ("restriction", "no_left_turn")],
         info = NONE}
      ]
    in
      {header = NONE, nodes = nodes, ways = ways, relations = rels, changesets = []}
    end

  fun testOsmDriveAndFootProfiles () =
    let
      val doc = makeSampleOsmDoc ()
      val netDrive = GN.fromOsm doc
      val footOpts : GN.build_options = {
        profile = GN.Foot,
        defaultSpeedKmh = 5.0,
        splitAtIntersections = true,
        maxSpeedClampKmh = 150.0
      }
      val netFoot = GN.fromOsmWith footOpts doc
      val g = GN.graph netDrive
      val dg = GN.distanceGraph netDrive
    in
      (* Drive excludes node 6 (footway only): 5 nodes, way 100 -> 4 directed edges, way 101 -> 2 oneway edges = 6 *)
      check ("drive node count = 5", GN.nodeCount netDrive = 5);
      check ("drive edge count = 6", GN.edgeCount netDrive = 6);
      check ("CSR node/edge count matches",
        GraphCsr.nodeCount g = 5 andalso GraphCsr.edgeCount g = 6
        andalso GraphCsr.nodeCount dg = 5 andalso GraphCsr.edgeCount dg = 6);
      (* Foot includes footway and ignores car oneway: 6 nodes, 5 bidirectional segments = 10 edges *)
      check ("foot node count = 6", GN.nodeCount netFoot = 6);
      check ("foot edge count = 10", GN.edgeCount netFoot = 10);
      (* Check mph conversion: 30 mph = 48.28032 km/h *)
      let
        val secEdges = List.filter (fn eid =>
          #roadClass (GN.edgeInfo (netDrive, eid)) = SOME "secondary")
          (List.tabulate (GN.edgeCount netDrive, fn i => i))
      in
        check ("secondary way split into 2 oneway edges", length secEdges = 2);
        check ("30 mph parsed accurately",
          List.all (fn eid => approx 1.0e~3 (#maxSpeedKmh (GN.edgeInfo (netDrive, eid)), 48.28032)) secEdges)
      end;
      (* Check turn restriction extraction: way 100 has 2 edges arriving at node 2 (from 1->2 and from 3->2) *)
      let
        val trs = GN.turnRestrictions netDrive
      in
        check ("turn restrictions extracted", length trs = 2);
        check ("isTurnAllowed blocks restricted turn",
          List.all (fn tr =>
            not (GN.isTurnAllowed (netDrive, #fromEdge tr, #viaNode tr, #toEdge tr))) trs)
      end
    end

  fun testOsmPbfAndXmlRoundtrip () =
    let
      val doc = makeSampleOsmDoc ()
      val pbfBytes = Osm.encodePbf doc
      val xmlText = Osm.encodeXml doc
      val netPbf = GN.fromOsmPbf pbfBytes
      val netXml = GN.fromOsmXml xmlText
    in
      check ("PBF node/edge count matches", GN.nodeCount netPbf = 5 andalso GN.edgeCount netPbf = 6);
      check ("XML node/edge count matches", GN.nodeCount netXml = 5 andalso GN.edgeCount netXml = 6);
      check ("PBF turn restrictions match", length (GN.turnRestrictions netPbf) = 2);
      check ("XML turn restrictions match", length (GN.turnRestrictions netXml) = 2)
    end

  fun testWaterwayAndReverseOneway () =
    let
      val xml =
        "<osm version=\"0.6\">" ^
        "  <node id=\"1\" lat=\"0.0\" lon=\"0.0\"/>" ^
        "  <node id=\"2\" lat=\"0.0\" lon=\"0.01\"/>" ^
        "  <node id=\"3\" lat=\"0.01\" lon=\"0.01\"/>" ^
        "  <way id=\"10\"><nd ref=\"1\"/><nd ref=\"2\"/><tag k=\"waterway\" v=\"river\"/></way>" ^
        "  <way id=\"11\"><nd ref=\"2\"/><nd ref=\"3\"/><tag k=\"highway\" v=\"residential\"/><tag k=\"oneway\" v=\"-1\"/></way>" ^
        "</osm>"
      val boatOpts : GN.build_options = {
        profile = GN.Boat, defaultSpeedKmh = 15.0, splitAtIntersections = true, maxSpeedClampKmh = 100.0
      }
      val netBoat = GN.fromOsmXmlWith boatOpts xml
      val netDrive = GN.fromOsmXml xml
      val e0 = GN.edgeInfo (netDrive, 0)
      val n0 = GN.nodeCoord (netDrive, #src e0)
      val n1 = GN.nodeCoord (netDrive, #dst e0)
    in
      check ("boat profile extracts river way", GN.nodeCount netBoat = 2 andalso GN.edgeCount netBoat = 2);
      check ("drive profile extracts reverse oneway", GN.nodeCount netDrive = 2 andalso GN.edgeCount netDrive = 2 - 1);
      check ("reverse oneway direction flipped (3 -> 2)", #y n0 > #y n1)
    end

  fun testGeomsIntersectionAndBridgeLayers () =
    let
      (* Two crossing lines at (0.01, 0.0) should split into 5 nodes, 8 directed edges *)
      val l1 = G.lineString (Vector.fromList [G.xy (0.0, 0.0), G.xy (0.02, 0.0)])
      val l2 = G.lineString (Vector.fromList [G.xy (0.01, ~0.01), G.xy (0.01, 0.01)])
      val netSplit = GN.fromGeoms [(l1, GN.defaultEdgeAttrs), (l2, GN.defaultEdgeAttrs)]

      (* Bridge at layer=1 crossing road at layer=0 should NOT split at crossing *)
      val bridgeAttrs : GN.edge_attrs = {
        name = SOME "Overpass",
        roadClass = SOME "primary",
        oneway = false,
        maxSpeedKmh = SOME 80.0,
        access = true,
        tags = [("bridge", "yes"), ("layer", "1")]
      }
      val netBridge = GN.fromGeoms [(l1, GN.defaultEdgeAttrs), (l2, bridgeAttrs)]
    in
      check ("planar crossing splits into 5 nodes, 8 edges",
        GN.nodeCount netSplit = 5 andalso GN.edgeCount netSplit = 8);
      check ("bridge crossing keeps 4 nodes, 4 edges (disconnected layers)",
        GN.nodeCount netBridge = 4 andalso GN.edgeCount netBridge = 4)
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
      [Test.it "osm-drive-and-foot-profiles" testOsmDriveAndFootProfiles,
       Test.it "osm-pbf-and-xml-roundtrip" testOsmPbfAndXmlRoundtrip,
       Test.it "waterway-and-reverse-oneway" testWaterwayAndReverseOneway,
       Test.it "geoms-intersection-and-bridge-layers" testGeomsIntersectionAndBridgeLayers,
       Test.it "spatial-snapping-and-errors" testSpatialSnappingAndErrors]
end

structure GisNetworkMain = Main (struct val name = "gis/network/network" val tests = GisNetworkTests.tests end)
val () = GisNetworkMain.main ()
