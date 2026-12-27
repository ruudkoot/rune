(* libraries: test/unit graph geom2d gis gis/io gis/network gis/network/io *)
(* Unit tests for lib/gis/network/io (GeoNetworkIo OSM PBF/XML & GeoJSON
   importers, route GeoJSON export, and GeoMapMatchIo GPX track/route matching). *)
structure GisNetworkIoTests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure E = GisError
  structure G = GeoGeom
  structure GN = GeoNetwork
  structure GR = GeoRoute
  structure GNI = GeoNetworkIo
  structure GMI = GeoMapMatchIo

  fun isCode code (E.GisError {code = c, ...}) = c = code
    | isCode _ _ = false

  fun approx (eps : real) (a : real, b : real) : bool = Real.abs (a - b) <= eps

  fun makeSampleOsmDoc () : Osm.document =
    let
      val nodes : Osm.node list = [
        {id = IntInf.fromInt 1, lat = 0.0, lon = 0.0, tags = [], info = NONE},
        {id = IntInf.fromInt 2, lat = 0.0, lon = 0.01, tags = [], info = NONE},
        {id = IntInf.fromInt 3, lat = 0.0, lon = 0.02, tags = [], info = NONE},
        {id = IntInf.fromInt 4, lat = 0.01, lon = 0.01, tags = [], info = NONE},
        {id = IntInf.fromInt 5, lat = ~0.01, lon = 0.01, tags = [], info = NONE},
        {id = IntInf.fromInt 6, lat = 0.005, lon = 0.015, tags = [], info = NONE}
      ]
      val ways : Osm.way list = [
        {id = IntInf.fromInt 100,
         refs = Vector.fromList [IntInf.fromInt 1, IntInf.fromInt 2, IntInf.fromInt 3],
         tags = [("highway", "primary"), ("name", "Main St"), ("maxspeed", "60")],
         info = NONE},
        {id = IntInf.fromInt 101,
         refs = Vector.fromList [IntInf.fromInt 5, IntInf.fromInt 2, IntInf.fromInt 4],
         tags = [("highway", "secondary"), ("name", "Cross Ave"), ("oneway", "yes"), ("maxspeed", "30 mph")],
         info = NONE},
        {id = IntInf.fromInt 102,
         refs = Vector.fromList [IntInf.fromInt 2, IntInf.fromInt 6],
         tags = [("highway", "footway"), ("name", "Park Path")],
         info = NONE}
      ]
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

  fun testOsmDriveFootAndPbfXml () =
    let
      val doc = makeSampleOsmDoc ()
      val netDrive = GNI.fromOsm doc
      val footOpts : GN.build_options = {
        profile = GN.Foot, defaultSpeedKmh = 5.0,
        splitAtIntersections = true, maxSpeedClampKmh = 150.0
      }
      val netFoot = GNI.fromOsmWith footOpts doc
      val pbfBytes = Osm.encodePbf doc
      val xmlText = Osm.encodeXml doc
      val netPbf = GNI.fromOsmPbf pbfBytes
      val netXml = GNI.fromOsmXml xmlText
      val secEdges = List.filter (fn eid =>
        #roadClass (GN.edgeInfo (netDrive, eid)) = SOME "secondary")
        (List.tabulate (GN.edgeCount netDrive, fn i => i))
      val trs = GN.turnRestrictions netDrive
    in
      check ("drive node count = 5", GN.nodeCount netDrive = 5);
      check ("drive edge count = 6", GN.edgeCount netDrive = 6);
      check ("foot node count = 6", GN.nodeCount netFoot = 6);
      check ("foot edge count = 10", GN.edgeCount netFoot = 10);
      check ("30 mph parsed accurately",
        List.all (fn eid => approx 1.0e~3 (#maxSpeedKmh (GN.edgeInfo (netDrive, eid)), 48.28032)) secEdges);
      check ("turn restrictions extracted", length trs = 2);
      check ("isTurnAllowed blocks restricted turn",
        List.all (fn tr =>
          not (GN.isTurnAllowed (netDrive, #fromEdge tr, #viaNode tr, #toEdge tr))) trs);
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
      val netBoat = GNI.fromOsmXmlWith boatOpts xml
      val netDrive = GNI.fromOsmXml xml
      val e0 = GN.edgeInfo (netDrive, 0)
      val n0 = GN.nodeCoord (netDrive, #src e0)
      val n1 = GN.nodeCoord (netDrive, #dst e0)
    in
      check ("boat profile extracts river way", GN.nodeCount netBoat = 2 andalso GN.edgeCount netBoat = 2);
      check ("drive profile extracts reverse oneway", GN.nodeCount netDrive = 2 andalso GN.edgeCount netDrive = 1);
      check ("reverse oneway direction flipped (3 -> 2)", #y n0 > #y n1)
    end

  fun testOsmRestrictionRouting () =
    let
      val xmlNoLeft =
        "<osm version=\"0.6\">" ^
        "  <node id=\"2\" lat=\"0.00\" lon=\"0.01\"/>" ^
        "  <node id=\"4\" lat=\"0.01\" lon=\"0.00\"/>" ^
        "  <node id=\"5\" lat=\"0.01\" lon=\"0.01\"/>" ^
        "  <node id=\"6\" lat=\"0.01\" lon=\"0.02\"/>" ^
        "  <node id=\"8\" lat=\"0.02\" lon=\"0.01\"/>" ^
        "  <node id=\"9\" lat=\"0.02\" lon=\"0.02\"/>" ^
        "  <way id=\"10\"><nd ref=\"4\"/><nd ref=\"5\"/><nd ref=\"6\"/><tag k=\"highway\" v=\"primary\"/><tag k=\"name\" v=\"Oak Ave\"/></way>" ^
        "  <way id=\"11\"><nd ref=\"2\"/><nd ref=\"5\"/><nd ref=\"8\"/><tag k=\"highway\" v=\"primary\"/><tag k=\"name\" v=\"Pine St\"/></way>" ^
        "  <way id=\"12\"><nd ref=\"6\"/><nd ref=\"9\"/><nd ref=\"8\"/><tag k=\"highway\" v=\"residential\"/><tag k=\"name\" v=\"Loop Rd\"/></way>" ^
        "  <relation id=\"100\">" ^
        "    <member type=\"way\" ref=\"10\" role=\"from\"/>" ^
        "    <member type=\"node\" ref=\"5\" role=\"via\"/>" ^
        "    <member type=\"way\" ref=\"11\" role=\"to\"/>" ^
        "    <tag k=\"type\" v=\"restriction\"/>" ^
        "    <tag k=\"restriction\" v=\"no_left_turn\"/>" ^
        "  </relation>" ^
        "</osm>"
      val net = GNI.fromOsmXml xmlNoLeft
      fun nodeAt (lon, lat) = #node (Option.valOf (GN.nearestNode (net, G.xy (lon, lat))))
      val nWest = nodeAt (0.00, 0.01)
      val nEast = nodeAt (0.02, 0.01)
      val nNorth = nodeAt (0.01, 0.02)
      val optsRestr : GR.route_options = {
        costMode = GR.Distance, algorithm = GR.AStar,
        respectTurnRestrictions = true, turnPenalties = NONE, maxSnapDistMeters = 500.0
      }
      val optsFree : GR.route_options = {
        costMode = GR.Distance, algorithm = GR.AStar,
        respectTurnRestrictions = false, turnPenalties = NONE, maxSnapDistMeters = 500.0
      }
      val rRestr = Option.valOf (GR.routeNodes net optsRestr (nWest, nNorth))
      val rFree = Option.valOf (GR.routeNodes net optsFree (nWest, nNorth))
    in
      check ("OSM no_left_turn detours through east block",
        #cost rRestr > #cost rFree * 1.5 andalso List.exists (fn u => u = nEast) (#nodes rRestr))
    end

  fun testGeoJsonAndGpxAdapters () =
    let
      val gjStr =
        "{\"type\":\"FeatureCollection\",\"features\":[" ^
        "{\"type\":\"Feature\",\"properties\":{\"name\":\"Ave A\",\"highway\":\"primary\",\"maxspeed\":60,\"oneway\":true}," ^
        "\"geometry\":{\"type\":\"LineString\",\"coordinates\":[[0.0,0.0],[0.01,0.0]]}}," ^
        "{\"type\":\"Feature\",\"properties\":{\"name\":\"Ave B\",\"highway\":\"residential\",\"maxspeed\":30}," ^
        "\"geometry\":{\"type\":\"LineString\",\"coordinates\":[[0.01,0.0],[0.01,0.01]]}}" ^
        "]}"
      val net = GNI.fromGeoJson (GeoJson.decode gjStr)
      val r = Option.valOf (GR.routeNodes net GR.defaultOptions (0, 2))
      val rGj = GNI.routeToGeoJson r
      val wpts = [
        Gpx.makeWaypoint (0.00003, 0.002),
        Gpx.makeWaypoint (0.00002, 0.008),
        Gpx.makeWaypoint (0.005, 0.01003),
        Gpx.makeWaypoint (0.009, 0.00998)
      ]
      val trk : Gpx.track = {
        name = SOME "GeoJSON Drive", cmt = NONE, desc = NONE, src = NONE,
        links = [], number = NONE, trkType = NONE, extensions = [],
        segments = [{points = wpts, extensions = []}]
      }
      val rte : Gpx.route = {
        name = SOME "Route", cmt = NONE, desc = NONE, src = NONE,
        links = [], number = NONE, rteType = NONE, points = wpts, extensions = []
      }
      val gpxDoc : Gpx.t = {
        version = Gpx.V1_1, creator = "test", metadata = NONE,
        waypoints = [], routes = [rte], tracks = [trk], extensions = []
      }
      val mmRes = GMI.matchGpx net GeoMapMatch.defaultOptions gpxDoc
    in
      check ("GeoJSON network has 3 nodes, 3 directed edges (oneway + bidir)",
        GN.nodeCount net = 3 andalso GN.edgeCount net = 3);
      check ("routeToGeoJson produces FeatureObject with LineString",
        case rGj of
          GeoJson.FeatureObject {geometry = SOME g, ...} => G.geomTypeName g = "LineString"
        | _ => false);
      check ("GeoMapMatchIo.matchGpx matches track and route",
        length mmRes = 2 andalso List.all (fn m => length (#segments m) = 1 andalso null (#unmatchedIndices m)) mmRes)
    end

  val tests =
    Test.describe "gis/network/io/network_io"
      [Test.it "osm-drive-foot-and-pbf-xml" testOsmDriveFootAndPbfXml,
       Test.it "waterway-and-reverse-oneway" testWaterwayAndReverseOneway,
       Test.it "osm-restriction-routing" testOsmRestrictionRouting,
       Test.it "geojson-and-gpx-adapters" testGeoJsonAndGpxAdapters]
end

structure GisNetworkIoMain = Main (struct val name = "gis/network/io/network_io" val tests = GisNetworkIoTests.tests end)
val () = GisNetworkIoMain.main ()
