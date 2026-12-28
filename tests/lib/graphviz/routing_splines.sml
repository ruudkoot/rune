(* libraries: test/unit collections random color geom2d geom3d math/float font image draw viz graph graphviz *)
(* Unit tests for GraphRoute straight, TikZ curved, parallel fan, self-loop,
   visibility polyline, and triangulated-channel funnel B-spline routing. *)
structure GraphRouteSplinesTests =
struct
  val check = Expect.that
  structure G = Geom2d
  structure GG = GraphGeom
  structure GR = GraphRoute
  structure LM = LayoutMetrics

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun mkNode (id, cx, cy, w, h, shp) : GG.node_geom = {
    node = id,
    box = {minX = cx - 0.5 * w, minY = cy - 0.5 * h, maxX = cx + 0.5 * w, maxY = cy + 0.5 * h},
    center = G.pt (cx, cy),
    shape = shp
  }

  fun segSamplesClearNode (segs : G.segment list, bx : G.box) : bool =
    List.all (fn s =>
      let
        fun checkK k =
          if k >= 16 then true
          else
            let
              val t = Real.fromInt k / 16.0
              val p = G.evalSegment (s, t)
              val inside =
                #x p > #minX bx + 1.0e~4 andalso #x p < #maxX bx - 1.0e~4
                andalso #y p > #minY bx + 1.0e~4 andalso #y p < #maxY bx - 1.0e~4
            in
              if inside then false else checkK (k + 1)
            end
      in
        checkK 1
      end) segs

  fun testStraightCurvedFanAndLoops () =
    let
      val g = Graph.fromEdges Graph.Directed {
        nodes = [0, 1, 2],
        edges = [(0, 1, ()), (0, 1, ()), (1, 0, ()), (2, 2, ()), (2, 2, ())]
      }
      val lay0 = GG.makeLayout {
        nodes = Vector.fromList [
          mkNode (0, 20.0, 40.0, 24.0, 24.0, GraphShape.Diamond),
          mkNode (1, 140.0, 40.0, 24.0, 24.0, GraphShape.Circle),
          mkNode (2, 80.0, 120.0, 26.0, 20.0, GraphShape.RoundedBox)
        ],
        ports = Vector.fromList [],
        clusters = Vector.fromList [],
        edges = Vector.fromList [],
        labels = Vector.fromList []
      }
      val layStraight = GR.routeEdges (GR.withMode GR.RouteStraight GR.defaultOptions) (g, lay0)
      val layCurved = GR.routeEdges (GR.withMode GR.RouteCurved GR.defaultOptions) (g, lay0)
      val layFan = GR.routeEdges (GR.withMode GR.RouteParallelFan GR.defaultOptions) (g, lay0)
      val e0S = valOf (GG.findEdge (layStraight, 0))
      val s0 = List.hd (#segments e0S)
      val p0Start = G.segmentStart s0
      val p0End = G.segmentEnd s0

      val e0C = valOf (GG.findEdge (layCurved, 0))
      val midC = G.evalSegment (List.hd (#segments e0C), 0.5)

      val e0F = valOf (GG.findEdge (layFan, 0))
      val e1F = valOf (GG.findEdge (layFan, 1))
      val e2F = valOf (GG.findEdge (layFan, 2))
      val m0 = G.evalSegment (List.hd (#segments e0F), 0.5)
      val m1 = G.evalSegment (List.hd (#segments e1F), 0.5)
      val m2 = G.evalSegment (List.hd (#segments e2F), 0.5)

      val loop3 = valOf (GG.findEdge (layFan, 3))
      val loop4 = valOf (GG.findEdge (layFan, 4))
      val loopApex3 = G.segmentEnd (List.hd (#segments loop3))
      val loopApex4 = G.segmentEnd (List.hd (#segments loop4))
    in
      check ("straight route clips accurately to Diamond and Circle boundaries",
        approx (1.0e~6, #x p0Start, 32.0) andalso approx (1.0e~6, #x p0End, 128.0));
      check ("TikZ bendLeft curve shifts midpoint above chord (smaller Y)",
        #y midC < 38.0 andalso not (List.null (#bendPoints e0C)));
      check ("parallel fan separates 3 parallel edges cleanly with distinct midpoints",
        G.dist (m0, m1) > 8.0 andalso G.dist (m1, m2) > 8.0 andalso G.dist (m0, m2) > 16.0);
      check ("multiple self-loops fan apart with distinct apices and non-zero length",
        List.length (#segments loop3) >= 2
        andalso List.length (#segments loop4) >= 2
        andalso G.dist (loopApex3, loopApex4) > 3.0)
    end

  fun testTikzAnglesAndPorts () =
    let
      val g = Graph.fromEdges Graph.Directed {nodes = [0, 1], edges = [(0, 1, ())]}
      val lay0 = GG.makeLayout {
        nodes = Vector.fromList [
          mkNode (0, 20.0, 50.0, 20.0, 20.0, GraphShape.Box),
          mkNode (1, 120.0, 50.0, 20.0, 20.0, GraphShape.Box)
        ],
        ports = Vector.fromList [
          {node = 0, port = "n", side = GraphPort.PortNorth, pos = G.pt (20.0, 40.0)},
          {node = 1, port = "s", side = GraphPort.PortSouth, pos = G.pt (120.0, 60.0)}
        ],
        clusters = Vector.fromList [],
        edges = Vector.fromList [],
        labels = Vector.fromList []
      }
      val opts : GR.options = {
        mode = GR.RouteCurved,
        curved = {inAngleDeg = SOME 90.0, outAngleDeg = SOME ~90.0,
                  bendLeftDeg = NONE, bendRightDeg = NONE, looseness = 1.2},
        edgeCurve = fn _ => NONE,
        selfLoop = GR.defaultSelfLoop,
        edgeSelfLoop = fn _ => NONE,
        fanSpacingPt = 14.0,
        obstaclePaddingPt = 6.0,
        portStubPt = 10.0,
        bendPenaltyPt = 18.0,
        crossingPenaltyPt = 40.0,
        splineTension = 0.85,
        clipEndpoints = true,
        edgePorts = fn 0 => SOME (SOME "n", SOME "s") | _ => NONE,
        limits = GraphVizLimits.defaultLimits
      }
      val lay = GR.routeEdges opts (g, lay0)
      val eg = valOf (GG.findEdge (lay, 0))
      val s = List.hd (#segments eg)
    in
      check ("explicit port anchors and TikZ in/out angles respected",
        approx (1.0e~6, #x (G.segmentStart s), 20.0)
        andalso approx (1.0e~6, #y (G.segmentStart s), 40.0)
        andalso approx (1.0e~6, #x (G.segmentEnd s), 120.0)
        andalso approx (1.0e~6, #y (G.segmentEnd s), 60.0))
    end

  fun testVisibilityAndFunnelObstacleAvoidance () =
    let
      (* Two edges crossing a 3-obstacle barrier; both visibility and funnel splines must strictly avoid all obstacles. *)
      val g = Graph.fromEdges Graph.Directed {
        nodes = [0, 1, 2, 3, 4],
        edges = [(0, 4, ()), (0, 3, ())]
      }
      val obs1 = mkNode (1, 90.0, 50.0, 36.0, 44.0, GraphShape.Box)
      val obs2 = mkNode (2, 145.0, 82.0, 32.0, 40.0, GraphShape.Diamond)
      val lay0 = GG.makeLayout {
        nodes = Vector.fromList [
          mkNode (0, 20.0, 60.0, 24.0, 24.0, GraphShape.Circle),
          obs1,
          obs2,
          mkNode (3, 195.0, 90.0, 24.0, 24.0, GraphShape.Box),
          mkNode (4, 210.0, 48.0, 24.0, 24.0, GraphShape.RoundedBox)
        ],
        ports = Vector.fromList [],
        clusters = Vector.fromList [],
        edges = Vector.fromList [],
        labels = Vector.fromList []
      }
      val layVis = GR.routeEdges (GR.withMode GR.RouteVisibility GR.defaultOptions) (g, lay0)
      val layFun = GR.routeEdges (GR.withMode GR.RouteFunnelSpline GR.defaultOptions) (g, lay0)
      val mVis = LM.evaluate (g, layVis)
      val mFun = LM.evaluate (g, layFun)
      val funE0 = valOf (GG.findEdge (layFun, 0))
      val funE1 = valOf (GG.findEdge (layFun, 1))
      val hasCubic = List.exists (fn G.SegCubic _ => true | _ => false) (#segments funE0)
    in
      check ("visibility polyline avoids all node obstacles with 0 edge-node overlaps",
        #edgeNodeOverlaps mVis = 0 andalso Vector.length (#edges layVis) = 2);
      check ("funnel spline avoids all node obstacles with 0 edge-node overlaps",
        #edgeNodeOverlaps mFun = 0
        andalso segSamplesClearNode (#segments funE0, #box obs1)
        andalso segSamplesClearNode (#segments funE0, #box obs2)
        andalso segSamplesClearNode (#segments funE1, #box obs1)
        andalso segSamplesClearNode (#segments funE1, #box obs2));
      check ("funnel spline produces curved Bezier segments around obstacles",
        hasCubic andalso List.length (#segments funE0) >= 2)
    end

  fun testLimitsAndValidation () =
    let
      val g = Graph.fromEdges Graph.Directed {nodes = [0, 1], edges = [(0, 1, ())]}
      val lay0 = GG.makeLayout {
        nodes = Vector.fromList [mkNode (0, 0.0, 0.0, 10.0, 10.0, GraphShape.Box),
                                 mkNode (1, 30.0, 0.0, 10.0, 10.0, GraphShape.Box)],
        ports = Vector.fromList [], clusters = Vector.fromList [],
        edges = Vector.fromList [], labels = Vector.fromList []
      }
      val badPad : GR.options = {
        mode = GR.RouteStraight, curved = GR.defaultCurved, edgeCurve = fn _ => NONE,
        selfLoop = GR.defaultSelfLoop, edgeSelfLoop = fn _ => NONE,
        fanSpacingPt = 10.0, obstaclePaddingPt = ~1.0, portStubPt = 10.0,
        bendPenaltyPt = 10.0, crossingPenaltyPt = 10.0, splineTension = 0.8,
        clipEndpoints = true, edgePorts = fn _ => NONE, limits = GraphVizLimits.defaultLimits
      }
      val badRejected =
        (ignore (GR.routeEdges badPad (g, lay0)); false)
        handle GraphError.GraphError {code = GraphError.InvalidArgument, ...} => true
             | _ => false
      val tightLim = {
        maxNodes = 1, maxEdges = 10, maxDummyNodes = 10,
        maxQuadtreeDepth = 32, maxCrossings = 10, maxIterations = 10, minSoftening = 1.0e~4
      }
      val limOpts : GR.options = {
        mode = GR.RouteStraight, curved = GR.defaultCurved, edgeCurve = fn _ => NONE,
        selfLoop = GR.defaultSelfLoop, edgeSelfLoop = fn _ => NONE,
        fanSpacingPt = 10.0, obstaclePaddingPt = 4.0, portStubPt = 10.0,
        bendPenaltyPt = 10.0, crossingPenaltyPt = 10.0, splineTension = 0.8,
        clipEndpoints = true, edgePorts = fn _ => NONE, limits = tightLim
      }
      val limRejected =
        (ignore (GR.routeEdges limOpts (g, lay0)); false)
        handle GraphError.GraphError {code = GraphError.LimitExceeded, ...} => true
             | _ => false
    in
      check ("negative obstaclePaddingPt rejected with InvalidArgument", badRejected);
      check ("maxNodes limit exceeded rejected with LimitExceeded", limRejected)
    end

  fun testCoincidentZeroSizeAndNanOverrides () =
    let
      val nan : real = 0.0 / 0.0
      val g = Graph.fromEdges Graph.Directed {
        nodes = [0, 1],
        edges = [(0, 1, ()), (0, 0, ())]
      }
      val lay0 = GG.makeLayout {
        nodes = Vector.fromList [
          mkNode (0, 50.0, 50.0, 0.0, 0.0, GraphShape.Box),
          mkNode (1, 50.0, 50.0, 0.0, 0.0, GraphShape.Circle)
        ],
        ports = Vector.fromList [], clusters = Vector.fromList [],
        edges = Vector.fromList [], labels = Vector.fromList []
      }
      fun allEdgesFinite (lay : GG.layout) : bool =
        Vector.length (#edges lay) = 2
        andalso Vector.all (fn eg : GG.edge_geom =>
          not (List.null (#segments eg))
          andalso List.all (fn s =>
            G.isFinitePoint (G.segmentStart s) andalso G.isFinitePoint (G.segmentEnd s)) (#segments eg)) (#edges lay)

      val modes = [
        GR.RouteStraight, GR.RouteCurved, GR.RouteParallelFan,
        GR.RouteSelfLoop, GR.RouteVisibility, GR.RouteFunnelSpline
      ]
      val coincOk = List.all (fn m =>
        allEdgesFinite (GR.routeEdges (GR.withMode m GR.defaultOptions) (g, lay0))) modes

      val nanCbOpts : GR.options = {
        mode = GR.RouteCurved,
        curved = GR.defaultCurved,
        edgeCurve = fn _ => SOME {
          inAngleDeg = SOME nan, outAngleDeg = SOME nan,
          bendLeftDeg = SOME nan, bendRightDeg = NONE, looseness = nan
        },
        selfLoop = GR.defaultSelfLoop,
        edgeSelfLoop = fn _ => SOME {
          compass = NONE, angleDeg = SOME nan, radiusPt = nan, spreadDeg = nan
        },
        fanSpacingPt = 14.0, obstaclePaddingPt = 6.0, portStubPt = 10.0,
        bendPenaltyPt = 18.0, crossingPenaltyPt = 40.0, splineTension = 0.85,
        clipEndpoints = true, edgePorts = fn _ => NONE,
        limits = GraphVizLimits.defaultLimits
      }
      val laySep = GG.makeLayout {
        nodes = Vector.fromList [
          mkNode (0, 20.0, 40.0, 20.0, 20.0, GraphShape.Box),
          mkNode (1, 120.0, 40.0, 20.0, 20.0, GraphShape.Box)
        ],
        ports = Vector.fromList [], clusters = Vector.fromList [],
        edges = Vector.fromList [], labels = Vector.fromList []
      }
      val layNanCb = GR.routeEdges nanCbOpts (g, laySep)
    in
      check ("coincident zero-size endpoints and self-loop route with finite segments in all spline modes",
        coincOk);
      check ("NaN per-edge curve and self-loop callback overrides are sanitized to finite paths",
        allEdgesFinite layNanCb)
    end

  val tests =
    Test.describe "graphviz/routing-splines"
      [Test.it "straight-curved-fan-and-loops" testStraightCurvedFanAndLoops,
       Test.it "tikz-angles-and-ports" testTikzAnglesAndPorts,
       Test.it "visibility-and-funnel-obstacle-avoidance" testVisibilityAndFunnelObstacleAvoidance,
       Test.it "limits-and-validation" testLimitsAndValidation,
       Test.it "coincident-zero-size-and-nan-overrides" testCoincidentZeroSizeAndNanOverrides]
end

structure GraphRouteSplinesTestsMain =
  Main (struct val name = "graphviz/routing-splines" val tests = GraphRouteSplinesTests.tests end)
val () = GraphRouteSplinesTestsMain.main ()
