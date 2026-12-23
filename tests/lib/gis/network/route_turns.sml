(* libraries: test/unit graph geom2d gis gis/io gis/network *)
(* Unit tests for GeoRoute (geodesic A* vs Dijkstra optimality and exploredCount,
   edge-expanded turn restrictions, configurable turn penalties, snapped routing,
   maneuvers, and OD matrices) (docs/plans/lib/gis.md, M16). *)
structure GisRouteTurnsTests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure E = GisError
  structure G = GeoGeom
  structure GN = GeoNetwork
  structure GR = GeoRoute

  fun isCode code (E.GisError {code = c, ...}) = c = code
    | isCode _ _ = false

  fun approx (eps : real) (a : real, b : real) : bool = Real.abs (a - b) <= eps

  (* Build an n x n planar grid network from horizontal and vertical LineStrings. *)
  fun makeGridNetwork (n : int, stepDeg : real) : GN.t =
    let
      val maxD = Real.fromInt (n - 1) * stepDeg
      val hLines = List.tabulate (n, fn r =>
        let
          val y = Real.fromInt r * stepDeg
          val g = G.lineString (Vector.fromList [G.xy (0.0, y), G.xy (maxD, y)])
          val attrs : GN.edge_attrs = {
            name = SOME ("Row-" ^ Int.toString r),
            roadClass = SOME "residential",
            oneway = false,
            maxSpeedKmh = SOME 40.0,
            access = true,
            tags = []
          }
        in
          (g, attrs)
        end)
      val vLines = List.tabulate (n, fn c =>
        let
          val x = Real.fromInt c * stepDeg
          val g = G.lineString (Vector.fromList [G.xy (x, 0.0), G.xy (x, maxD)])
          val attrs : GN.edge_attrs = {
            name = SOME ("Col-" ^ Int.toString c),
            roadClass = SOME "residential",
            oneway = false,
            maxSpeedKmh = SOME 40.0,
            access = true,
            tags = []
          }
        in
          (g, attrs)
        end)
    in
      GN.fromGeoms (hLines @ vLines)
    end

  fun nodeAt (net : GN.t, lon : real, lat : real) : GN.node_id =
    case GN.nearestNode (net, G.xy (lon, lat)) of
      SOME r => #node r
    | NONE => Expect.fail "expected node"

  fun testAStarVsDijkstra () =
    let
      val net = makeGridNetwork (12, 0.002)
      val src = nodeAt (net, 0.004, 0.004)
      val dst = nodeAt (net, 0.020, 0.018)
      val optsAStarDist : GR.route_options = {
        costMode = GR.Distance, algorithm = GR.AStar,
        respectTurnRestrictions = false, turnPenalties = NONE, maxSnapDistMeters = 500.0
      }
      val optsDijkDist : GR.route_options = {
        costMode = GR.Distance, algorithm = GR.Dijkstra,
        respectTurnRestrictions = false, turnPenalties = NONE, maxSnapDistMeters = 500.0
      }
      val optsAStarTime : GR.route_options = {
        costMode = GR.TravelTime, algorithm = GR.AStar,
        respectTurnRestrictions = false, turnPenalties = NONE, maxSnapDistMeters = 500.0
      }
      val optsDijkTime : GR.route_options = {
        costMode = GR.TravelTime, algorithm = GR.Dijkstra,
        respectTurnRestrictions = false, turnPenalties = NONE, maxSnapDistMeters = 500.0
      }
    in
      case (GR.routeNodes net optsAStarDist (src, dst),
            GR.routeNodes net optsDijkDist (src, dst),
            GR.routeNodes net optsAStarTime (src, dst),
            GR.routeNodes net optsDijkTime (src, dst)) of
        (SOME raD, SOME rdD, SOME raT, SOME rdT) =>
          (check ("Distance A* matches Dijkstra cost", approx 1.0e~6 (#cost raD, #cost rdD));
           check ("Distance A* explores strictly fewer nodes than Dijkstra",
             #exploredCount raD < #exploredCount rdD);
           check ("TravelTime A* matches Dijkstra cost", approx 1.0e~6 (#cost raT, #cost rdT));
           check ("TravelTime A* explores strictly fewer nodes than Dijkstra",
             #exploredCount raT < #exploredCount rdT))
      | _ => Expect.fail "expected valid routes on 12x12 grid"
    end

  fun testTurnRestrictionsNoLeftAndOnlyStraight () =
    let
      (* Build a 3x3 city block around center (0.01, 0.01) via OSM XML.
         Intersection node 5 at (0.01, 0.01):
           West 4 (0.00, 0.01) -> Center 5 -> North 8 (0.01, 0.02)
           Detour around east block: 5 -> East 6 (0.02, 0.01) -> NE 9 (0.02, 0.02) -> North 8 (0.01, 0.02)
           And South 2 (0.01, 0.00) -> 5. *)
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
      val net = GN.fromOsmXml xmlNoLeft
      val nWest = nodeAt (net, 0.00, 0.01)
      val nCenter = nodeAt (net, 0.01, 0.01)
      val nEast = nodeAt (net, 0.02, 0.01)
      val nNorth = nodeAt (net, 0.01, 0.02)
      val optsRestr : GR.route_options = {
        costMode = GR.Distance, algorithm = GR.AStar,
        respectTurnRestrictions = true, turnPenalties = NONE, maxSnapDistMeters = 500.0
      }
      val optsFree : GR.route_options = {
        costMode = GR.Distance, algorithm = GR.AStar,
        respectTurnRestrictions = false, turnPenalties = NONE, maxSnapDistMeters = 500.0
      }
      val rRestr = GR.routeNodes net optsRestr (nWest, nNorth)
      val rFree = GR.routeNodes net optsFree (nWest, nNorth)

      (* Also test only_straight_on on an intersection with no alternative detour -> NONE *)
      val xmlOnlyStraight =
        "<osm version=\"0.6\">" ^
        "  <node id=\"1\" lat=\"0.00\" lon=\"0.00\"/>" ^
        "  <node id=\"2\" lat=\"0.00\" lon=\"0.01\"/>" ^
        "  <node id=\"3\" lat=\"0.00\" lon=\"0.02\"/>" ^
        "  <node id=\"4\" lat=\"0.01\" lon=\"0.01\"/>" ^
        "  <way id=\"10\"><nd ref=\"1\"/><nd ref=\"2\"/><tag k=\"highway\" v=\"primary\"/></way>" ^
        "  <way id=\"11\"><nd ref=\"2\"/><nd ref=\"3\"/><tag k=\"highway\" v=\"primary\"/><tag k=\"oneway\" v=\"yes\"/></way>" ^
        "  <way id=\"12\"><nd ref=\"2\"/><nd ref=\"4\"/><tag k=\"highway\" v=\"primary\"/></way>" ^
        "  <relation id=\"200\">" ^
        "    <member type=\"way\" ref=\"10\" role=\"from\"/>" ^
        "    <member type=\"node\" ref=\"2\" role=\"via\"/>" ^
        "    <member type=\"way\" ref=\"11\" role=\"to\"/>" ^
        "    <tag k=\"type\" v=\"restriction\"/>" ^
        "    <tag k=\"restriction\" v=\"only_straight_on\"/>" ^
        "  </relation>" ^
        "</osm>"
      val netOnly = GN.fromOsmXml xmlOnlyStraight
      val m1 = nodeAt (netOnly, 0.00, 0.00)
      val m3 = nodeAt (netOnly, 0.02, 0.00)
      val m4 = nodeAt (netOnly, 0.01, 0.01)
    in
      case (rRestr, rFree) of
        (SOME rr, SOME rf) =>
          (check ("unrestricted takes direct left turn (3 nodes)", #nodes rf = [nWest, nCenter, nNorth]);
           check ("no_left_turn forces detour through east block",
             #cost rr > #cost rf * 1.5 andalso List.exists (fn u => u = nEast) (#nodes rr)))
      | _ => Expect.fail "expected restricted and free routes";
      check ("only_straight_on allows straight path 1 -> 2 -> 3",
        isSome (GR.routeNodes netOnly optsRestr (m1, m3)));
      check ("only_straight_on blocks left turn 1 -> 2 -> 4",
        not (isSome (GR.routeNodes netOnly optsRestr (m1, m4))));
      check ("disabling restrictions allows 1 -> 2 -> 4",
        isSome (GR.routeNodes netOnly optsFree (m1, m4)))
    end

  fun testTurnPenaltiesAndNoUTurn () =
    let
      (* Two routes from SW (0, 0) to NE (0.01, 0.01) in a 2x2 grid:
         Both have 1 turn (90 deg):
         - Bottom then right (SW -> SE -> NE): LEFT turn at SE!
         - Up then right (SW -> NW -> NE): RIGHT turn at NW!
         With heavy leftTurnSec=100 vs rightTurnSec=5, TravelTime picks SW -> NW -> NE! *)
      val net = makeGridNetwork (2, 0.01)
      val sw = nodeAt (net, 0.0, 0.0)
      val se = nodeAt (net, 0.01, 0.0)
      val nw = nodeAt (net, 0.0, 0.01)
      val ne = nodeAt (net, 0.01, 0.01)
      val optsPen : GR.route_options = {
        costMode = GR.TravelTime,
        algorithm = GR.AStar,
        respectTurnRestrictions = true,
        turnPenalties = SOME {leftTurnSec = 100.0, rightTurnSec = 5.0, uTurnSec = 200.0, straightSec = 0.0},
        maxSnapDistMeters = 500.0
      }
      val optsNoPen : GR.route_options = {
        costMode = GR.TravelTime,
        algorithm = GR.AStar,
        respectTurnRestrictions = true,
        turnPenalties = NONE,
        maxSnapDistMeters = 500.0
      }
    in
      case (GR.routeNodes net optsPen (sw, ne), GR.routeNodes net optsNoPen (sw, ne)) of
        (SOME rp, SOME rn) =>
          (check ("turn penalty favors right turn via NW over left turn via SE",
             List.exists (fn u => u = nw) (#nodes rp) andalso not (List.exists (fn u => u = se) (#nodes rp)));
           check ("turn penalty adds 5.0s right-turn cost",
             approx 0.5 (#cost rp, #cost rn + 5.0)))
      | _ => Expect.fail "expected routes on 2x2 grid"
    end

  fun testSnappedRoutingManeuversAndOdMatrix () =
    let
      val net = makeGridNetwork (3, 0.01)
      val srcC = G.xy (0.002, 0.0002)   (* mid-edge near south row *)
      val dstC = G.xy (0.0202, 0.018)   (* mid-edge near east column *)
      val rOpt = GR.route net GR.defaultOptions (srcC, dstC)
      val multiOpt = GR.routeCoords net GR.defaultOptions
        (Vector.fromList [G.xy (0.002, 0.0), G.xy (0.015, 0.01), G.xy (0.02, 0.02)])

      val n0 = nodeAt (net, 0.0, 0.0)
      val n1 = nodeAt (net, 0.01, 0.0)
      val n2 = nodeAt (net, 0.02, 0.02)
      val odN = GR.odMatrixNodes net GR.defaultOptions
        (Vector.fromList [n0, n1], Vector.fromList [n0, n1, n2])
      val odC = GR.odMatrix net GR.defaultOptions
        (Vector.fromList [srcC], Vector.fromList [dstC, G.xy (5.0, 5.0)])
    in
      case rOpt of
        NONE => Expect.fail "expected snapped route"
      | SOME r =>
          (check ("snapped route geom is LineString", G.geomTypeName (#geom r) = "LineString");
           check ("snapped route distanceMeters > 2000m", #distanceMeters r > 2000.0);
           check ("maneuvers start with Depart and end with Arrive",
             case (#maneuvers r, List.last (#maneuvers r)) of
               (m0 :: _, mLast) => #direction m0 = GR.Depart andalso #direction mLast = GR.Arrive
             | _ => false));
      check ("multi-waypoint routeCoords succeeds", isSome multiOpt);
      check ("OD diagonal is 0.0", approx 1.0e~9 (GR.odCost (odN, 0, 0), 0.0));
      check ("OD cost matches routeNodes cost",
        case GR.routeNodes net GR.defaultOptions (n0, n2) of
          SOME rr => approx 1.0e~6 (GR.odCost (odN, 0, 2), #cost rr)
        | NONE => false);
      check ("OD snapped matches route cost and out-of-snap is +inf",
        case rOpt of
          SOME rr => approx 1.0e~6 (GR.odCost (odC, 0, 0), #cost rr)
                     andalso not (Real.isFinite (GR.odCost (odC, 0, 1)))
        | NONE => false);
      raises ("odCost out of bounds raises InvalidGeometry", isCode E.InvalidGeometry, fn () =>
        ignore (GR.odCost (odN, 9, 0)))
    end

  val tests =
    Test.describe "gis/network/route_turns"
      [Test.it "astar-vs-dijkstra" testAStarVsDijkstra,
       Test.it "turn-restrictions" testTurnRestrictionsNoLeftAndOnlyStraight,
       Test.it "turn-penalties" testTurnPenaltiesAndNoUTurn,
       Test.it "snapped-routing-maneuvers-and-od-matrix" testSnappedRoutingManeuversAndOdMatrix]
end

structure GisRouteTurnsMain = Main (struct val name = "gis/network/route_turns" val tests = GisRouteTurnsTests.tests end)
val () = GisRouteTurnsMain.main ()
