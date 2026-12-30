(* libraries: test/unit collections random color geom2d geom3d math/float font image draw viz graph graphviz *)
(* Unit tests for GraphRoute orthogonal channel A*, orthogonal shared-bus
   with junctionPoints, and strictly 45-degree-multiple octilinear routing. *)
structure GraphRouteOrthoBusTests =
struct
  val check = Expect.that
  structure G = Geom2d
  structure GG = GraphGeom
  structure GR = GraphRoute
  structure GO = GraphOrtho
  structure LM = LayoutMetrics

  fun mkNode (id, cx, cy, w, h, shp) : GG.node_geom = {
    node = id,
    box = {minX = cx - 0.5 * w, minY = cy - 0.5 * h, maxX = cx + 0.5 * w, maxY = cy + 0.5 * h},
    center = G.pt (cx, cy),
    shape = shp
  }

  fun testOrthoChannelObstacleAvoidanceAndPorts () =
    let
      val g = Graph.fromEdges Graph.Directed {
        nodes = [0, 1, 2, 3],
        edges = [(0, 2, ()), (0, 3, ()), (3, 3, ())]
      }
      val lay0 = GG.makeLayout {
        nodes = Vector.fromList [
          mkNode (0, 30.0, 60.0, 28.0, 24.0, GraphShape.Box),
          mkNode (1, 110.0, 60.0, 36.0, 48.0, GraphShape.Box),
          mkNode (2, 190.0, 60.0, 28.0, 24.0, GraphShape.Box),
          mkNode (3, 190.0, 130.0, 28.0, 24.0, GraphShape.Box)
        ],
        ports = Vector.fromList [
          {node = 0, port = "e", side = GraphPort.PortEast, pos = G.pt (44.0, 60.0)},
          {node = 2, port = "w", side = GraphPort.PortWest, pos = G.pt (176.0, 60.0)}
        ],
        clusters = Vector.fromList [],
        edges = Vector.fromList [],
        labels = Vector.fromList []
      }
      val opts : GR.options = {
        mode = GR.RouteOrthoChannel,
        curved = GR.defaultCurved,
        edgeCurve = fn _ => NONE,
        selfLoop = GR.defaultSelfLoop,
        edgeSelfLoop = fn _ => NONE,
        fanSpacingPt = 14.0,
        obstaclePaddingPt = 8.0,
        portStubPt = 10.0,
        bendPenaltyPt = 16.0,
        crossingPenaltyPt = 40.0,
        splineTension = 0.85,
        clipEndpoints = true,
        edgePorts = fn 0 => SOME (SOME "e", SOME "w") | _ => NONE,
        limits = GraphVizLimits.defaultLimits
      }
      val lay = GR.routeEdges opts (g, lay0)
      val e0 = valOf (GG.findEdge (lay, 0))
      val m = LM.evaluate (g, lay)
      (* Check only non-loop orthogonal edges for strict orthogonality; self-loop is smooth cubic. *)
      val nonLoopLay = GG.makeLayout {
        nodes = #nodes lay, ports = #ports lay, clusters = #clusters lay,
        edges = Vector.fromList [e0, valOf (GG.findEdge (lay, 1))],
        labels = Vector.fromList []
      }
    in
      check ("channel edges are strictly orthogonal with zero edge-node overlaps",
        GO.isStrictlyOrthogonal nonLoopLay andalso #edgeNodeOverlaps m = 0);
      check ("edge 0 routes around obstacle 1 with >= 2 bends and honors port anchors",
        List.length (#bendPoints e0) >= 2
        andalso Real.abs (#x (G.segmentStart (List.hd (#segments e0))) - 44.0) < 1.0e~6
        andalso Real.abs (#x (G.segmentEnd (List.last (#segments e0))) - 176.0) < 1.0e~6)
    end

  fun testOrthoBusSharedTrunkAndJunctions () =
    let
      val g = Graph.fromEdges Graph.Directed {
        nodes = [0, 1, 2, 3],
        edges = [(0, 1, ()), (0, 2, ()), (0, 3, ())]
      }
      val lay0 = GG.makeLayout {
        nodes = Vector.fromList [
          mkNode (0, 30.0, 90.0, 28.0, 24.0, GraphShape.Box),
          mkNode (1, 170.0, 30.0, 28.0, 22.0, GraphShape.Box),
          mkNode (2, 170.0, 90.0, 28.0, 22.0, GraphShape.Box),
          mkNode (3, 170.0, 150.0, 28.0, 22.0, GraphShape.Box)
        ],
        ports = Vector.fromList [],
        clusters = Vector.fromList [],
        edges = Vector.fromList [],
        labels = Vector.fromList []
      }
      val lay = GR.routeEdges (GR.withMode GR.RouteOrthoBus GR.defaultOptions) (g, lay0)
      val m = LM.evaluate (g, lay)
      val totalJns = Vector.foldl (fn (eg : GG.edge_geom, s) => s + List.length (#junctionPoints eg)) 0 (#edges lay)
    in
      check ("bus-routed edges are strictly orthogonal with 0 edge-node overlaps",
        GO.isStrictlyOrthogonal lay andalso #edgeNodeOverlaps m = 0);
      check ("bus router populates shared junctionPoints across fan-out branches",
        totalJns >= 3 andalso Vector.length (#edges lay) = 3)
    end

  fun testOctilinearRouter () =
    let
      val g = Graph.fromEdges Graph.Directed {
        nodes = [0, 1, 2, 3],
        edges = [(0, 2, ()), (0, 3, ())]
      }
      val lay0 = GG.makeLayout {
        nodes = Vector.fromList [
          mkNode (0, 24.0, 30.0, 24.0, 20.0, GraphShape.Box),
          mkNode (1, 90.0, 70.0, 32.0, 36.0, GraphShape.Box),
          mkNode (2, 164.0, 120.0, 24.0, 20.0, GraphShape.Box),
          mkNode (3, 164.0, 30.0, 24.0, 20.0, GraphShape.Box)
        ],
        ports = Vector.fromList [],
        clusters = Vector.fromList [],
        edges = Vector.fromList [],
        labels = Vector.fromList []
      }
      val lay = GR.routeEdges (GR.withMode GR.RouteOctilinear GR.defaultOptions) (g, lay0)
      val m = LM.evaluate (g, lay)
    in
      check ("octilinear router produces strictly 45-degree-multiple segments with 0 overlaps",
        GO.isStrictlyOctilinear lay
        andalso #edgeNodeOverlaps m = 0
        andalso Vector.length (#edges lay) = 2)
    end

  fun testLargeGridCapAndCoincident () =
    let
      (* 50 nodes -> raw Hanan grid would exceed 150x150; axis cap bounds memory and runtime. *)
      val g50 = Graph.fromEdges Graph.Directed {
        nodes = List.tabulate (50, fn i => i),
        edges = List.tabulate (12, fn k => (k, 49 - k, ()))
      }
      val lay50 = GG.makeLayout {
        nodes = Vector.tabulate (50, fn i =>
          mkNode (i, 30.0 + Real.fromInt (i mod 10) * 50.0,
                  30.0 + Real.fromInt (i div 10) * 50.0, 24.0, 20.0, GraphShape.Box)),
        ports = Vector.fromList [], clusters = Vector.fromList [],
        edges = Vector.fromList [], labels = Vector.fromList []
      }
      val routed50 = GR.routeEdges (GR.withMode GR.RouteOrthoChannel GR.defaultOptions) (g50, lay50)

      val gCoinc = Graph.fromEdges Graph.Directed {
        nodes = [0, 1],
        edges = [(0, 1, ())]
      }
      val layCoinc = GG.makeLayout {
        nodes = Vector.fromList [
          mkNode (0, 40.0, 40.0, 0.0, 0.0, GraphShape.Box),
          mkNode (1, 40.0, 40.0, 0.0, 0.0, GraphShape.Box)
        ],
        ports = Vector.fromList [], clusters = Vector.fromList [],
        edges = Vector.fromList [], labels = Vector.fromList []
      }
      fun allEdgesFinite (lay : GG.layout) : bool =
        Vector.all (fn eg : GG.edge_geom =>
          not (List.null (#segments eg))
          andalso List.all (fn s =>
            G.isFinitePoint (G.segmentStart s) andalso G.isFinitePoint (G.segmentEnd s)) (#segments eg)) (#edges lay)
      val coincModesOk = List.all (fn m =>
        let val l = GR.routeEdges (GR.withMode m GR.defaultOptions) (gCoinc, layCoinc)
        in Vector.length (#edges l) = 1 andalso allEdgesFinite l end)
        [GR.RouteOrthoChannel, GR.RouteOrthoBus, GR.RouteOctilinear]
    in
      check ("50-node ortho channel routing stays bounded, finite, and strictly orthogonal",
        Vector.length (#edges routed50) = 12
        andalso allEdgesFinite routed50
        andalso GO.isStrictlyOrthogonal routed50);
      check ("coincident zero-size endpoints route cleanly in ortho channel, bus, and octilinear modes",
        coincModesOk)
    end

  val tests =
    Test.describe "graphviz/routing-ortho-bus"
      [Test.it "ortho-channel-obstacle-avoidance-and-ports" testOrthoChannelObstacleAvoidanceAndPorts,
       Test.it "ortho-bus-shared-trunk-and-junctions" testOrthoBusSharedTrunkAndJunctions,
       Test.it "octilinear-router" testOctilinearRouter,
       Test.it "large-grid-cap-and-coincident" testLargeGridCapAndCoincident]
end

structure GraphRouteOrthoBusTestsMain =
  Main (struct val name = "graphviz/routing-ortho-bus" val tests = GraphRouteOrthoBusTests.tests end)
val () = GraphRouteOrthoBusTestsMain.main ()
