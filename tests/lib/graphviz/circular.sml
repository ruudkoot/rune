(* libraries: test/unit collections random color geom2d geom3d math/float font image draw viz graph graphviz *)
(* Unit tests for GraphCircular: Baur-Brandes + circular-sifting crossing
   minimization, RCM/degree/BFS orderings, circo BC-tree biconnected ring
   placement, curved chord routing, and zero node overlaps. *)
structure GraphCircularTests =
struct
  val check = Expect.that
  structure G = Geom2d
  structure GC = GraphCircular
  structure GG = GraphGeom
  structure LM = LayoutMetrics

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun testEmptySingleAndIsolated () =
    let
      val eLay = GC.layout GC.defaultOptions (Graph.empty Graph.Undirected)
      val sG = Graph.fromEdges Graph.Undirected {nodes = [0], edges = []}
      val sRes = GC.layoutWithResult GC.defaultOptions sG
      val isoG = Graph.fromEdges Graph.Undirected {nodes = [0, 1, 2], edges = [(0, 1, ())]}
      val isoRes = GC.layoutWithResult GC.defaultCircoOptions isoG
    in
      check ("empty graph produces emptyLayout",
        Vector.length (#nodes eLay) = 0 andalso Vector.length (#edges eLay) = 0);
      check ("single vertex produces 1 ring and 0 crossings",
        Vector.length (#nodes (#layout sRes)) = 1
        andalso #crossings sRes = 0
        andalso List.length (#rings sRes) = 1);
      check ("circo handles disconnected isolated nodes cleanly with zero overlaps",
        Vector.length (#nodes (#layout isoRes)) = 3
        andalso #componentCount isoRes = 2
        andalso approx (1.0e~6, LM.nodeOverlapArea (#layout isoRes), 0.0))
    end

  fun testSingleCycleCrossingMinimization () =
    let
      (* Outerplanar 6-cycle with non-crossing diagonals if properly ordered,
         Wait: scramble node indices so OrderInput has crossings while
         OrderBaurBrandesSifting untangles it to 0 crossings! *)
      val g = Graph.fromEdges Graph.Undirected {
        nodes = [0, 1, 2, 3, 4, 5],
        edges = [
          (0, 3, ()), (3, 1, ()), (1, 4, ()), (4, 2, ()), (2, 5, ()), (5, 0, ()),
          (0, 1, ()), (1, 2, ())
        ]
      }
      fun optsWith (ord, route) : GC.options = {
        mode = GC.SingleCycle,
        orderMethod = ord,
        edgeRouting = route,
        root = NONE,
        nodeSepPt = 16.0,
        blockSepPt = 28.0,
        componentGapPt = 32.0,
        minRadiusPt = 40.0,
        startAngleDeg = ~90.0,
        clockwise = true,
        siftRounds = 6,
        defaultNodeSize = {width = 22.0, height = 22.0},
        defaultNodeShape = GraphShape.Circle,
        nodeSize = fn _ => {width = 22.0, height = 22.0},
        nodeShape = fn _ => GraphShape.Circle,
        limits = GraphVizLimits.defaultLimits
      }
      val rInput = GC.layoutWithResult (optsWith (GC.OrderInput, GC.RouteStraight)) g
      val rBbs = GC.layoutWithResult (optsWith (GC.OrderBaurBrandesSifting, GC.RouteStraight)) g
      val rSift = GC.layoutWithResult (optsWith (GC.OrderSifting, GC.RouteCurvedArc)) g
      val rRcm = GC.layoutWithResult (optsWith (GC.OrderRcm, GC.RouteRadialBundle)) g
    in
      check ("OrderInput on scrambled cycle has multiple crossings",
        #crossings rInput >= 2);
      check ("Baur-Brandes + Sifting reduces scrambled outerplanar cycle to 0 crossings",
        #crossings rBbs = 0 andalso approx (1.0e~6, LM.nodeOverlapArea (#layout rBbs), 0.0));
      check ("OrderSifting + curved arcs removes crossings cleanly",
        #crossings rSift = 0 andalso approx (1.0e~6, LM.nodeOverlapArea (#layout rSift), 0.0));
      check ("OrderRcm + radial bundling routes finite segments with zero overlap",
        Vector.length (#edges (#layout rRcm)) = 8
        andalso approx (1.0e~6, LM.nodeOverlapArea (#layout rRcm), 0.0))
    end

  fun testBiconnectedCircoBcTree () =
    let
      (* Two K4/C4-like blocks joined at cut vertices, plus a bridge leaf *)
      val g = Graph.fromEdges Graph.Undirected {
        nodes = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9],
        edges = [
          (* Block 0: 4-cycle 0-1-2-3-0 *)
          (0, 1, ()), (1, 2, ()), (2, 3, ()), (3, 0, ()),
          (* Block 1 attached at cut vertex 2: 2-4-5-6-2 *)
          (2, 4, ()), (4, 5, ()), (5, 6, ()), (6, 2, ()),
          (* Block 2 attached at cut vertex 0: 0-7-8-0 *)
          (0, 7, ()), (7, 8, ()), (8, 0, ()),
          (* Bridge attached at cut vertex 5: 5-9 *)
          (5, 9, ())
        ]
      }
      val rAuto = GC.layoutWithResult GC.defaultOptions g
      val rCirco = GC.layoutWithResult GC.defaultCircoOptions g
      val rSingle = GC.layoutWithResult GC.defaultSingleCycleOptions g
    in
      check ("Auto selects BiconnectedCirco when cut vertices exist",
        #blockCount rAuto = 4 andalso List.length (#rings rAuto) >= 3);
      check ("BiconnectedCirco places all 10 nodes across 4 blocks with zero node overlaps",
        Vector.length (#nodes (#layout rCirco)) = 10
        andalso Vector.length (#edges (#layout rCirco)) = 12
        andalso #blockCount rCirco = 4
        andalso approx (1.0e~6, LM.nodeOverlapArea (#layout rCirco), 0.0));
      check ("SingleCycle keeps all 10 nodes on one ring",
        List.length (#rings rSingle) = 1
        andalso List.length (List.hd (#rings rSingle)) = 10
        andalso approx (1.0e~6, LM.nodeOverlapArea (#layout rSingle), 0.0))
    end

  fun testChordCrossingUtility () =
    let
      val c1 = GC.circularCrossings ([0, 1, 2, 3], [(0, 2), (1, 3)])
      val c2 = GC.circularCrossings ([0, 2, 1, 3], [(0, 2), (1, 3)])
    in
      check ("circularCrossings counts alternating chords accurately",
        c1 = 1 andalso c2 = 0)
    end

  fun testBitCrossingsTriangleSiftingAndLimits () =
    let
      (* K6 has exactly C(6, 4) = 15 crossings on any circular order *)
      val k6Edges = List.concat (List.tabulate (6, fn i =>
        List.tabulate (6 - i - 1, fn d => (i, i + d + 1))))
      val cK6 = GC.circularCrossings ([0, 1, 2, 3, 4, 5], k6Edges)
      (* Parallel edges and self-loops in circularCrossings *)
      val cMulti = GC.circularCrossings ([0, 1, 2, 3], [(0, 0), (0, 2), (0, 2), (1, 3)])

      (* Triangulated outerplanar fan (many triangles exercising equal-rank inversion counting):
         scrambled vertex labels so OrderInput has crossings, OrderSifting must strictly reduce to 0. *)
      val triFan = Graph.fromEdges Graph.Undirected {
        nodes = [0, 1, 2, 3, 4, 5, 6],
        edges = [
          (0, 4, ()), (4, 1, ()), (1, 5, ()), (5, 2, ()), (2, 6, ()), (6, 3, ()), (3, 0, ()),
          (0, 1, ()), (0, 5, ()), (0, 2, ()), (0, 6, ())
        ]
      }
      fun mkOpts (ord, lim) : GC.options = {
        mode = GC.SingleCycle,
        orderMethod = ord,
        edgeRouting = GC.RouteStraight,
        root = NONE,
        nodeSepPt = 16.0, blockSepPt = 28.0, componentGapPt = 32.0,
        minRadiusPt = 40.0, startAngleDeg = ~90.0, clockwise = true,
        siftRounds = 8,
        defaultNodeSize = {width = 20.0, height = 20.0},
        defaultNodeShape = GraphShape.Circle,
        nodeSize = fn _ => {width = 20.0, height = 20.0},
        nodeShape = fn _ => GraphShape.Circle,
        limits = lim
      }
      val rIn = GC.layoutWithResult (mkOpts (GC.OrderInput, GraphVizLimits.defaultLimits)) triFan
      val rSift = GC.layoutWithResult (mkOpts (GC.OrderSifting, GraphVizLimits.defaultLimits)) triFan
      val rBb = GC.layoutWithResult (mkOpts (GC.OrderBaurBrandes, GraphVizLimits.defaultLimits)) triFan

      val badLim : GraphVizLimits.limits = {
        maxNodes = 100, maxEdges = 100, maxDummyNodes = 100,
        maxQuadtreeDepth = 32, maxCrossings = 100, maxIterations = 100,
        minSoftening = 0.0
      }
      val badLimRejected =
        (ignore (GC.layout (mkOpts (GC.OrderSifting, badLim)) triFan); false)
        handle GraphError.GraphError {code = GraphError.InvalidArgument, ...} => true
             | _ => false
    in
      check ("Fenwick-tree circularCrossings matches K6 = 15, parallel chords = 2, ignoring self-loops",
        cK6 = 15 andalso cMulti = 2);
      check ("circular sifting with triangles reduces scrambled outerplanar fan to 0 crossings",
        #crossings rIn > 0 andalso #crossings rSift = 0 andalso #crossings rBb <= #crossings rIn);
      check ("GraphCircular validates limits and rejects minSoftening = 0.0",
        badLimRejected)
    end

  val tests =
    Test.describe "graphviz/circular"
      [Test.it "empty-single-and-isolated" testEmptySingleAndIsolated,
       Test.it "single-cycle-crossing-minimization" testSingleCycleCrossingMinimization,
       Test.it "biconnected-circo-bc-tree" testBiconnectedCircoBcTree,
       Test.it "chord-crossing-utility" testChordCrossingUtility,
       Test.it "bit-crossings-triangle-sifting-and-limits" testBitCrossingsTriangleSiftingAndLimits]
end

structure GraphCircularTestsMain =
  Main (struct val name = "graphviz/circular" val tests = GraphCircularTests.tests end)
val () = GraphCircularTestsMain.main ()
