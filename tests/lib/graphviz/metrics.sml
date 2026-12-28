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

  fun testNonFiniteCoincidentAndExtremeScale () =
    let
      val nan : real = 0.0 / 0.0
      val posInf : real = 1.0 / 0.0
      val gBad = Graph.fromEdges Graph.Undirected {
        nodes = [0, 1, 2],
        edges = [(0, 1, ()), (1, 2, ())]
      }
      val badLay = GG.makeLayout {
        nodes = Vector.fromList [
          mkNode (0, nan, 0.0, 10.0, 10.0),
          mkNode (1, 50.0, posInf, 10.0, 10.0),
          mkNode (2, 100.0, 0.0, 10.0, 10.0)
        ],
        ports = Vector.fromList [],
        clusters = Vector.fromList [],
        edges = Vector.fromList [
          {edge = 0, segments = [G.SegLine (G.pt (nan, 0.0), G.pt (50.0, 0.0))],
           bendPoints = [], junctionPoints = [], srcPort = NONE, dstPort = NONE},
          {edge = 1, segments = [G.SegLine (G.pt (50.0, 0.0), G.pt (100.0, posInf))],
           bendPoints = [], junctionPoints = [], srcPort = NONE, dstPort = NONE}
        ],
        labels = Vector.fromList [
          {owner = GG.LabelNode 0, text = "bad", box = {minX = nan, minY = 0.0, maxX = 10.0, maxY = 10.0},
           anchor = G.pt (nan, 5.0), angleRad = nan, followPath = NONE}
        ]
      }
      val mBad = LM.evaluate (gBad, badLay)
      val allBadFinite =
        Real.isFinite (#nodeOverlapArea mBad)
        andalso Real.isFinite (#totalEdgeLength mBad)
        andalso Real.isFinite (#meanEdgeLength mBad)
        andalso Real.isFinite (#edgeLengthVariance mBad)
        andalso Real.isFinite (#edgeLengthCv mBad)
        andalso Real.isFinite (#normalizedStress mBad)
        andalso Real.isFinite (#minAngularResolutionDeg mBad)
        andalso Real.isFinite (#bboxArea mBad)
        andalso Real.isFinite (#aspectRatio mBad)
        andalso Real.isFinite (#symmetryScore mBad)

      val gCoinc = Graph.fromEdges Graph.Undirected {
        nodes = [0, 1, 2],
        edges = [(0, 1, ()), (1, 2, ())]
      }
      val coincLay = GG.makeLayout {
        nodes = Vector.fromList [
          mkNode (0, 10.0, 10.0, 8.0, 8.0),
          mkNode (1, 10.0, 10.0, 8.0, 8.0),
          mkNode (2, 10.0, 10.0, 8.0, 8.0)
        ],
        ports = Vector.fromList [], clusters = Vector.fromList [],
        edges = Vector.fromList [], labels = Vector.fromList []
      }

      val s = 1.0e150
      val r = 1.0e148
      val gHuge = Graph.fromEdges Graph.Undirected {
        nodes = [0, 1, 2, 3],
        edges = [(0, 1, ()), (1, 2, ()), (2, 3, ()), (3, 0, ())]
      }
      val hugeLay = GG.makeLayout {
        nodes = Vector.fromList [
          mkNode (0, 0.0, 0.0, r, r),
          mkNode (1, s, 0.0, r, r),
          mkNode (2, s, s, r, r),
          mkNode (3, 0.0, s, r, r)
        ],
        ports = Vector.fromList [], clusters = Vector.fromList [],
        edges = Vector.fromList [
          {edge = 0, segments = [G.SegLine (G.pt (r, 0.0), G.pt (s - r, 0.0))], bendPoints = [], junctionPoints = [], srcPort = NONE, dstPort = NONE},
          {edge = 1, segments = [G.SegLine (G.pt (s, r), G.pt (s, s - r))], bendPoints = [], junctionPoints = [], srcPort = NONE, dstPort = NONE},
          {edge = 2, segments = [G.SegLine (G.pt (s - r, s), G.pt (r, s))], bendPoints = [], junctionPoints = [], srcPort = NONE, dstPort = NONE},
          {edge = 3, segments = [G.SegLine (G.pt (0.0, s - r), G.pt (0.0, r))], bendPoints = [], junctionPoints = [], srcPort = NONE, dstPort = NONE}
        ],
        labels = Vector.fromList []
      }
      val mHuge = LM.evaluate (gHuge, hugeLay)

      val gThin = Graph.fromEdges Graph.Undirected {
        nodes = [0, 1, 2],
        edges = [(0, 1, ())]
      }
      val thinHitLay = GG.makeLayout {
        nodes = Vector.fromList [
          mkNode (0, 0.0, 0.0, 4.0, 4.0),
          mkNode (1, 100.0, 0.0, 4.0, 4.0),
          mkNode (2, 50.0, 0.0, 10.0, 1.0e~3)
        ],
        ports = Vector.fromList [], clusters = Vector.fromList [],
        edges = Vector.fromList [
          {edge = 0, segments = [G.SegLine (G.pt (2.0, ~2.0), G.pt (98.0, 2.0))], bendPoints = [], junctionPoints = [], srcPort = NONE, dstPort = NONE}
        ],
        labels = Vector.fromList []
      }
      val thinSkipLay = GG.makeLayout {
        nodes = Vector.fromList [
          mkNode (0, 0.0, 0.0, 4.0, 4.0),
          mkNode (1, 100.0, 0.0, 4.0, 4.0),
          mkNode (2, 50.0, 0.0, 10.0, 1.0e~4)
        ],
        ports = Vector.fromList [], clusters = Vector.fromList [],
        edges = Vector.fromList [
          {edge = 0, segments = [G.SegLine (G.pt (2.0, ~2.0), G.pt (98.0, 2.0))], bendPoints = [], junctionPoints = [], srcPort = NONE, dstPort = NONE}
        ],
        labels = Vector.fromList []
      }
    in
      check ("non-finite coordinates and segments produce finite metrics without Unordered",
        allBadFinite);
      check ("coincident nodes yield well-defined finite stress and symmetry",
        approx (1.0e~6, LM.normalizedStress (gCoinc, coincLay), 1.0)
        andalso approx (1.0e~6, LM.symmetryScore coincLay, 1.0));
      check ("extreme 1e150 square preserves scale-invariant CV, stress, symmetry, and angle resolution",
        approx (1.0e~6, #edgeLengthCv mHuge, 0.0)
        andalso #normalizedStress mHuge < 0.05
        andalso #symmetryScore mHuge > 0.99
        andalso approx (1.0e~6, #minAngularResolutionDeg mHuge, 90.0));
      check ("thin box interior threshold matches padBox consistently",
        LM.edgeNodeOverlaps (gThin, thinHitLay) = 1
        andalso LM.edgeNodeOverlaps (gThin, thinSkipLay) = 0)
    end

  val tests =
    Test.describe "graphviz/metrics"
      [Test.it "empty-and-symmetric-square" testEmptyAndSymmetricSquare,
       Test.it "crossings-overlaps-bends-and-stress" testCrossingsOverlapsBendsAndStress,
       Test.it "nonfinite-coincident-and-extreme-scale" testNonFiniteCoincidentAndExtremeScale]
end

structure LayoutMetricsTestsMain =
  Main (struct val name = "graphviz/metrics" val tests = LayoutMetricsTests.tests end)
val () = LayoutMetricsTestsMain.main ()
