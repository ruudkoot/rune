(* libraries: test/unit collections random color geom2d geom3d math/float font image draw viz graph graphviz *)
(* Unit tests for GraphRoute Holten hierarchical edge bundling and FDEB
   force-directed edge bundling. *)
structure GraphRouteBundlingTests =
struct
  val check = Expect.that
  structure G = Geom2d
  structure GG = GraphGeom
  structure GR = GraphRoute

  fun mkNode (id, cx, cy) : GG.node_geom = {
    node = id,
    box = {minX = cx - 10.0, minY = cy - 10.0, maxX = cx + 10.0, maxY = cy + 10.0},
    center = G.pt (cx, cy),
    shape = GraphShape.Circle
  }

  fun midpointOfEdge (eg : GG.edge_geom) : G.point =
    let
      val segs = #segments eg
      val midSeg = List.nth (segs, List.length segs div 2)
    in
      G.evalSegment (midSeg, 0.5)
    end

  fun testHoltenHierarchicalBundling () =
    let
      val g = Graph.fromEdges Graph.Directed {
        nodes = [0, 1, 2, 3, 4, 5],
        edges = [(0, 3, ()), (1, 4, ()), (2, 5, ()), (0, 0, ())]
      }
      val h = GraphHierarchy.fromTree {
        root = 0,
        children = fn 0 => [1, 2] | _ => [],
        nodeCluster = fn u => if u < 3 then 1 else 2,
        clusterCount = 3,
        nodeCount = 6
      }
      val lay0 = GG.makeLayout {
        nodes = Vector.fromList [
          mkNode (0, 30.0, 20.0), mkNode (1, 30.0, 80.0), mkNode (2, 30.0, 140.0),
          mkNode (3, 250.0, 20.0), mkNode (4, 250.0, 80.0), mkNode (5, 250.0, 140.0)
        ],
        ports = Vector.fromList [],
        clusters = Vector.fromList [
          {cluster = 0, box = {minX = 130.0, minY = 70.0, maxX = 150.0, maxY = 90.0}, labelPos = NONE},
          {cluster = 1, box = {minX = 75.0, minY = 65.0, maxX = 95.0, maxY = 95.0}, labelPos = NONE},
          {cluster = 2, box = {minX = 185.0, minY = 65.0, maxX = 205.0, maxY = 95.0}, labelPos = NONE}
        ],
        edges = Vector.fromList [],
        labels = Vector.fromList []
      }
      val layBeta0 = GR.bundleHierarchical {beta = 0.0, samples = 16, clusterCenterOverride = []} (g, h, lay0)
      val layBeta9 = GR.bundleHierarchical {beta = 0.92, samples = 20, clusterCenterOverride = []} (g, h, lay0)
      val m0_0 = midpointOfEdge (valOf (GG.findEdge (layBeta0, 0)))
      val m2_0 = midpointOfEdge (valOf (GG.findEdge (layBeta0, 2)))
      val m0_9 = midpointOfEdge (valOf (GG.findEdge (layBeta9, 0)))
      val m2_9 = midpointOfEdge (valOf (GG.findEdge (layBeta9, 2)))
      val eLoop = valOf (GG.findEdge (layBeta9, 3))
    in
      check ("Holten bundling pulls distant edges significantly closer at midpoint as beta increases",
        G.dist (m0_9, m2_9) < 0.4 * G.dist (m0_0, m2_0));
      check ("Holten bundling routes self-loops cleanly",
        List.length (#segments eLoop) >= 2 andalso Vector.length (#edges layBeta9) = 4)
    end

  fun testForceDirectedEdgeBundling () =
    let
      (* Two parallel horizontal bundles of crossing/close edges that attract each other. *)
      val g = Graph.fromEdges Graph.Undirected {
        nodes = [0, 1, 2, 3, 4, 5],
        edges = [(0, 3, ()), (1, 4, ()), (2, 5, ()), (0, 0, ())]
      }
      val lay0 = GG.makeLayout {
        nodes = Vector.fromList [
          mkNode (0, 20.0, 20.0), mkNode (1, 20.0, 50.0), mkNode (2, 20.0, 80.0),
          mkNode (3, 220.0, 20.0), mkNode (4, 220.0, 50.0), mkNode (5, 220.0, 80.0)
        ],
        ports = Vector.fromList [],
        clusters = Vector.fromList [],
        edges = Vector.fromList [],
        labels = Vector.fromList []
      }
      val layBundled = GR.bundleForceDirected GR.defaultFdeb (g, lay0)
      val m0 = midpointOfEdge (valOf (GG.findEdge (layBundled, 0)))
      val m2 = midpointOfEdge (valOf (GG.findEdge (layBundled, 2)))
      val e0 = valOf (GG.findEdge (layBundled, 0))
    in
      check ("FDEB converges compatible parallel edges closer at midpoint (< 60 pt initial span)",
        G.dist (m0, m2) < 48.0);
      check ("FDEB clips endpoints onto circle radius 10 around node centers",
        Real.abs (G.dist (G.segmentStart (List.hd (#segments e0)), G.pt (20.0, 20.0)) - 10.0) < 0.5)
    end

  fun testValidation () =
    let
      val g = Graph.empty Graph.Directed
      val h = GraphHierarchy.empty ()
      val badBeta =
        (ignore (GR.bundleHierarchical {beta = 1.5, samples = 10, clusterCenterOverride = []} (g, h, GG.emptyLayout)); false)
        handle GraphError.GraphError {code = GraphError.InvalidArgument, ...} => true
             | _ => false
      val badCycles =
        (ignore (GR.bundleForceDirected {cycles = ~1, initialSteps = 10, stepSize = 0.04,
                                          compatibilityThreshold = 0.5, springConstant = 0.1,
                                          initialSubdivisions = 1} (g, GG.emptyLayout)); false)
        handle GraphError.GraphError {code = GraphError.InvalidArgument, ...} => true
             | _ => false
    in
      check ("Holten rejects beta > 1.0 with InvalidArgument", badBeta);
      check ("FDEB rejects negative cycles with InvalidArgument", badCycles)
    end

  fun testSecurityCapsAndCoincident () =
    let
      val gEmpty = Graph.empty Graph.Directed
      val hEmpty = GraphHierarchy.empty ()
      val hugeSamples =
        (ignore (GR.bundleHierarchical {beta = 0.8, samples = 5000, clusterCenterOverride = []}
                  (gEmpty, hEmpty, GG.emptyLayout)); false)
        handle GraphError.GraphError {code = GraphError.LimitExceeded, ...} => true
             | _ => false
      val hugeCycles =
        (ignore (GR.bundleForceDirected {cycles = 30, initialSteps = 10, stepSize = 0.04,
                                          compatibilityThreshold = 0.5, springConstant = 0.1,
                                          initialSubdivisions = 1} (gEmpty, GG.emptyLayout)); false)
        handle GraphError.GraphError {code = GraphError.LimitExceeded, ...} => true
             | _ => false
      val negSpring =
        (ignore (GR.bundleForceDirected {cycles = 2, initialSteps = 10, stepSize = 0.04,
                                          compatibilityThreshold = 0.5, springConstant = ~0.5,
                                          initialSubdivisions = 1} (gEmpty, GG.emptyLayout)); false)
        handle GraphError.GraphError {code = GraphError.InvalidArgument, ...} => true
             | _ => false

      val gCoinc = Graph.fromEdges Graph.Undirected {
        nodes = [0, 1],
        edges = [(0, 1, ())]
      }
      val hCoinc = GraphHierarchy.flat 2
      val layCoinc = GG.makeLayout {
        nodes = Vector.fromList [mkNode (0, 50.0, 50.0), mkNode (1, 50.0, 50.0)],
        ports = Vector.fromList [], clusters = Vector.fromList [],
        edges = Vector.fromList [], labels = Vector.fromList []
      }
      val holCoinc = GR.bundleHierarchical GR.defaultHolten (gCoinc, hCoinc, layCoinc)
      val fdebCoinc = GR.bundleForceDirected GR.defaultFdeb (gCoinc, layCoinc)
      fun allEdgesFinite (lay : GG.layout) : bool =
        Vector.length (#edges lay) = 1
        andalso Vector.all (fn eg : GG.edge_geom =>
          not (List.null (#segments eg))
          andalso List.all (fn s =>
            G.isFinitePoint (G.segmentStart s) andalso G.isFinitePoint (G.segmentEnd s)) (#segments eg)) (#edges lay)
    in
      check ("Holten rejects samples > 4096 and FDEB rejects cycles > 16 with LimitExceeded",
        hugeSamples andalso hugeCycles);
      check ("FDEB rejects negative springConstant with InvalidArgument", negSpring);
      check ("Holten and FDEB handle coincident distinct endpoints with finite segments",
        allEdgesFinite holCoinc andalso allEdgesFinite fdebCoinc)
    end

  val tests =
    Test.describe "graphviz/bundling"
      [Test.it "holten-hierarchical-bundling" testHoltenHierarchicalBundling,
       Test.it "force-directed-edge-bundling" testForceDirectedEdgeBundling,
       Test.it "validation" testValidation,
       Test.it "security-caps-and-coincident" testSecurityCapsAndCoincident]
end

structure GraphRouteBundlingTestsMain =
  Main (struct val name = "graphviz/bundling" val tests = GraphRouteBundlingTests.tests end)
val () = GraphRouteBundlingTestsMain.main ()
