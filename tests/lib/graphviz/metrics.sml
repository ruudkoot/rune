(* libraries: test/unit color geom2d geom3d font image draw viz graph graphviz *)
(* Unit tests for LayoutMetrics: edge-edge crossings, edge-node overlaps,
   node-node overlap area, label overlaps, edge length stats, normalized stress,
   bend count, angular resolution, bounding-box area, aspect ratio, and symmetry. *)
structure LayoutMetricsTests =
struct
  val check = Expect.that
  structure G = Geom2d
  structure GG = GraphGeom
  structure LM = LayoutMetrics

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun mkNode (id, x, y, w, h) : GG.node_geom = {
    node = id,
    box = {minX = x - 0.5 * w, minY = y - 0.5 * h, maxX = x + 0.5 * w, maxY = y + 0.5 * h},
    center = G.pt (x, y),
    shape = GraphShape.Box
  }

  fun testEmptyAndSymmetricSquare () =
    let
      val em = LM.evaluateLayout GG.emptyLayout
      (* 4-cycle placed on a square: 0=(0,0), 1=(100,0), 2=(100,100), 3=(0,100). *)
      val g = Graph.fromEdges Graph.Undirected {
        nodes = [0, 1, 2, 3],
        edges = [(0, 1, ()), (1, 2, ()), (2, 3, ()), (3, 0, ())]
      }
      val nodes = Vector.fromList [
        mkNode (0, 0.0, 0.0, 10.0, 10.0),
        mkNode (1, 100.0, 0.0, 10.0, 10.0),
        mkNode (2, 100.0, 100.0, 10.0, 10.0),
        mkNode (3, 0.0, 100.0, 10.0, 10.0)
      ]
      val edges = Vector.fromList [
        {edge = 0, segments = [G.SegLine (G.pt (5.0, 0.0), G.pt (95.0, 0.0))], bendPoints = [], junctionPoints = [], srcPort = NONE, dstPort = NONE},
        {edge = 1, segments = [G.SegLine (G.pt (100.0, 5.0), G.pt (100.0, 95.0))], bendPoints = [], junctionPoints = [], srcPort = NONE, dstPort = NONE},
        {edge = 2, segments = [G.SegLine (G.pt (95.0, 100.0), G.pt (5.0, 100.0))], bendPoints = [], junctionPoints = [], srcPort = NONE, dstPort = NONE},
        {edge = 3, segments = [G.SegLine (G.pt (0.0, 95.0), G.pt (0.0, 5.0))], bendPoints = [], junctionPoints = [], srcPort = NONE, dstPort = NONE}
      ]
      val lay = GG.makeLayout {
        nodes = nodes,
        ports = Vector.fromList [],
        clusters = Vector.fromList [],
        edges = edges,
        labels = Vector.fromList []
      }
      val m = LM.evaluate (g, lay)
    in
      check ("empty layout metrics match defaults",
        #crossings em = 0 andalso #edgeNodeOverlaps em = 0
        andalso approx (1.0e~9, #nodeOverlapArea em, 0.0)
        andalso #labelOverlaps em = 0
        andalso approx (1.0e~9, #totalEdgeLength em, 0.0)
        andalso approx (1.0e~9, #minAngularResolutionDeg em, 180.0)
        andalso approx (1.0e~9, #symmetryScore em, 1.0));
      check ("unit square cycle has 0 crossings, 0 overlaps, 90 deg resolution, aspect 1, symmetry 1",
        #crossings m = 0
        andalso #edgeNodeOverlaps m = 0
        andalso approx (1.0e~9, #nodeOverlapArea m, 0.0)
        andalso approx (1.0e~9, #totalEdgeLength m, 360.0)
        andalso approx (1.0e~9, #meanEdgeLength m, 90.0)
        andalso approx (1.0e~9, #edgeLengthVariance m, 0.0)
        andalso approx (1.0e~9, #edgeLengthCv m, 0.0)
        andalso approx (1.0e~6, #minAngularResolutionDeg m, 90.0)
        andalso approx (1.0e~6, #aspectRatio m, 1.0)
        andalso approx (1.0e~6, #bboxArea m, 110.0 * 110.0)
        andalso #normalizedStress m < 0.05
        andalso #symmetryScore m > 0.99)
    end

  fun testCrossingsOverlapsBendsAndStress () =
    let
      (* K4 with diagonal crossing, node overlap, edge-node overlap, label overlap, and bends. *)
      val g = Graph.fromEdges Graph.Undirected {
        nodes = [0, 1, 2, 3, 4],
        edges = [(0, 2, ()), (1, 3, ()), (0, 1, ())]
      }
      (* Nodes 0=(0,0) and 4=(6,0) overlap by 4x10 = 40; node 4 is also squarely on edge (0, 1) from (0,0) to (100,0). *)
      val nodes = Vector.fromList [
        mkNode (0, 0.0, 0.0, 10.0, 10.0),
        mkNode (1, 100.0, 0.0, 10.0, 10.0),
        mkNode (2, 100.0, 100.0, 10.0, 10.0),
        mkNode (3, 0.0, 100.0, 10.0, 10.0),
        mkNode (4, 6.0, 0.0, 10.0, 10.0)
      ]
      val edges = Vector.fromList [
        {edge = 0, segments = [G.SegLine (G.pt (5.0, 5.0), G.pt (95.0, 95.0))], bendPoints = [], junctionPoints = [], srcPort = NONE, dstPort = NONE},
        {edge = 1, segments = [G.SegLine (G.pt (95.0, 5.0), G.pt (5.0, 95.0))], bendPoints = [], junctionPoints = [], srcPort = NONE, dstPort = NONE},
        {edge = 2,
         segments = [G.SegLine (G.pt (5.0, 0.0), G.pt (50.0, 0.0)), G.SegLine (G.pt (50.0, 0.0), G.pt (95.0, 0.0))],
         bendPoints = [G.pt (50.0, 0.0)],
         junctionPoints = [], srcPort = NONE, dstPort = NONE}
      ]
      val labels = Vector.fromList [
        {owner = GG.LabelNode 0, text = "A", box = {minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 10.0}, anchor = G.pt (10.0, 5.0), angleRad = 0.0, followPath = NONE},
        {owner = GG.LabelNode 1, text = "B", box = {minX = 15.0, minY = 5.0, maxX = 35.0, maxY = 15.0}, anchor = G.pt (25.0, 10.0), angleRad = 0.0, followPath = NONE},
        {owner = GG.LabelNode 2, text = "C", box = {minX = 80.0, minY = 80.0, maxX = 95.0, maxY = 90.0}, anchor = G.pt (87.5, 85.0), angleRad = 0.0, followPath = NONE}
      ]
      val lay = GG.makeLayout {
        nodes = nodes,
        ports = Vector.fromList [],
        clusters = Vector.fromList [],
        edges = edges,
        labels = labels
      }
      val m = LM.evaluate (g, lay)

      (* Asymmetric scatter has lower symmetryScore than regular square. *)
      val asymLay = GG.makeLayout {
        nodes = Vector.fromList [
          mkNode (0, 0.0, 0.0, 4.0, 4.0),
          mkNode (1, 12.0, 3.0, 4.0, 4.0),
          mkNode (2, 47.0, 19.0, 4.0, 4.0),
          mkNode (3, 95.0, 81.0, 4.0, 4.0)
        ],
        ports = Vector.fromList [], clusters = Vector.fromList [],
        edges = Vector.fromList [], labels = Vector.fromList []
      }
    in
      check ("diagonal edges produce 1 crossing", #crossings m = 1);
      check ("edge (0, 1) intersects non-incident node 4", #edgeNodeOverlaps m = 1);
      check ("overlapping node pair (0, 4) produces exact overlap area 40",
        approx (1.0e~6, #nodeOverlapArea m, 40.0));
      check ("overlapping labels (A, B) count as 1 label overlap", #labelOverlaps m = 1);
      check ("bendCount equals 1 and edgeLengthCv > 0",
        #bendCount m = 1 andalso #edgeLengthCv m > 0.0);
      check ("minimum angular resolution at node 0 is 45 degrees",
        approx (1.0e~5, #minAngularResolutionDeg m, 45.0));
      check ("asymmetric scatter has strictly lower symmetryScore than regular square",
        LM.symmetryScore asymLay < 0.90)
    end

  val tests =
    Test.describe "graphviz/metrics"
      [Test.it "empty-and-symmetric-square" testEmptyAndSymmetricSquare,
       Test.it "crossings-overlaps-bends-and-stress" testCrossingsOverlapsBendsAndStress]
end

structure LayoutMetricsTestsMain =
  Main (struct val name = "graphviz/metrics" val tests = LayoutMetricsTests.tests end)
val () = LayoutMetricsTestsMain.main ()
