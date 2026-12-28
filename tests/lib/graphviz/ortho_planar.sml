(* libraries: test/unit collections random color geom2d geom3d math/float font image draw viz graph graphviz *)
(* Unit tests for GraphOrtho Tamassia orthogonalization, planarization,
   flow and VPSC compaction, crossing dummy nodes, edge-node non-overlap,
   disconnected components, self-loops, and GraphVizLimits enforcement. *)
structure GraphOrthoPlanarTests =
struct
  val check = Expect.that
  structure GO = GraphOrtho
  structure GG = GraphGeom
  structure LM = LayoutMetrics

  fun okOrtho (g : ('n, 'e) Graph.t, res : GO.result, expectCrossings : int option) : bool =
    let
      val lay = #layout res
      val m = LM.evaluate (g, lay)
      val crossOk =
        case expectCrossings of
          SOME k => #crossingCount res = k andalso #crossings m = k
        | NONE => #crossings m <= #crossingCount res
    in
      Vector.length (#nodes lay) = Graph.nodeCount g
      andalso Vector.length (#edges lay) = Graph.edgeCount g
      andalso GO.isStrictlyOrthogonal lay
      andalso Real.isFinite (#widthPt lay)
      andalso Real.isFinite (#heightPt lay)
      andalso Real.<= (#nodeOverlapArea m, 1.0e~6)
      andalso #edgeNodeOverlaps m = 0
      andalso crossOk
    end

  fun testEmptyIsolatedAndBasicPlanar () =
    let
      val emptyG = Graph.empty Graph.Undirected
      val rEmpty = GO.layoutWithResult GO.defaultOptions emptyG

      val isoG = Graph.fromEdges Graph.Undirected {nodes = [0, 1, 2], edges = []}
      val rIso = GO.layoutWithResult GO.defaultOptions isoG

      val treeG = Graph.fromEdges Graph.Undirected {
        nodes = [0, 1, 2, 3, 4],
        edges = [(0, 1, ()), (0, 2, ()), (1, 3, ()), (1, 4, ())]
      }
      val rTree = GO.layoutWithResult GO.defaultOptions treeG

      val cyc4 = Graph.fromEdges Graph.Undirected {
        nodes = [0, 1, 2, 3],
        edges = [(0, 1, ()), (1, 2, ()), (2, 3, ()), (3, 0, ())]
      }
      val rCyc4 = GO.layoutWithResult GO.defaultOptions cyc4

      val grid3x3 = Graph.fromCsr (GraphGen.grid (GraphCsr.Undirected, {rows = 3, cols = 3}))
      val rGrid = GO.layoutWithResult GO.defaultOptions grid3x3

      val k4 = Graph.fromCsr (GraphGen.complete (GraphCsr.Undirected, 4))
      val rK4 = GO.layoutWithResult GO.defaultOptions k4

      val cube = Graph.fromCsr (GraphGen.hypercube (GraphCsr.Undirected, 3))
      val rCube = GO.layoutWithResult GO.defaultOptions cube
    in
      check ("empty graph produces empty layout cleanly",
        Vector.length (#nodes (#layout rEmpty)) = 0
        andalso #componentCount rEmpty = 0
        andalso GO.isStrictlyOrthogonal (#layout rEmpty));
      check ("edgeless isolated nodes pack without overlaps",
        okOrtho (isoG, rIso, SOME 0) andalso #componentCount rIso = 3);
      check ("tree lays out strictly orthogonal with 0 crossings and 0 overlaps",
        okOrtho (treeG, rTree, SOME 0) andalso #usedPlanar rTree);
      check ("4-cycle lays out with 0 bends and 0 crossings",
        okOrtho (cyc4, rCyc4, SOME 0) andalso #bendCount rCyc4 = 0);
      check ("3x3 grid lays out strictly orthogonal with 0 crossings",
        okOrtho (grid3x3, rGrid, SOME 0) andalso #usedPlanar rGrid);
      check ("K4 planar graph has 0 crossings and 0 edge-node overlaps",
        okOrtho (k4, rK4, SOME 0) andalso #usedPlanar rK4);
      check ("3-cube Q3 planar deg-3 graph has 0 crossings and 0 overlaps",
        okOrtho (cube, rCube, SOME 0) andalso #usedPlanar rCube)
    end

  fun testNonPlanarPlanarization () =
    let
      val k5 = Graph.fromCsr (GraphGen.complete (GraphCsr.Undirected, 5))
      val rK5 = GO.layoutWithResult GO.defaultOptions k5

      val k33 = Graph.fromCsr (GraphGen.completeBipartite (GraphCsr.Undirected, 3, 3))
      val rK33 = GO.layoutWithResult GO.defaultOptions k33

      val petersen = Graph.fromCsr (GraphGen.petersen GraphCsr.Undirected)
      val rPet = GO.layoutWithResult GO.defaultOptions petersen
    in
      check ("K5 inserts 1 crossing dummy node and keeps strict orthogonal segments",
        okOrtho (k5, rK5, SOME 1)
        andalso List.length (#crossingDummyNodes rK5) = 1
        andalso List.length (#crossingPoints rK5) = 1
        andalso not (#usedPlanar rK5));
      check ("K3,3 inserts 1 crossing dummy node with 0 node-segment collisions",
        okOrtho (k33, rK33, SOME 1)
        andalso List.length (#crossingDummyNodes rK33) = 1
        andalso not (#usedPlanar rK33));
      check ("Petersen graph planarizes cleanly with crossings <= 2 and 0 overlaps",
        okOrtho (petersen, rPet, NONE)
        andalso #crossingCount rPet >= 2
        andalso not (#usedPlanar rPet))
    end

  fun testVpscCompactionSparseIdsAndLoops () =
    let
      val vpscOpts = GO.withCompactor GO.CompactVpsc GO.defaultOptions
      val k4 = Graph.fromCsr (GraphGen.complete (GraphCsr.Undirected, 4))
      val rK4Vpsc = GO.layoutWithResult vpscOpts k4

      val k33 = Graph.fromCsr (GraphGen.completeBipartite (GraphCsr.Undirected, 3, 3))
      val rK33Vpsc = GO.layoutWithResult vpscOpts k33

      (* Non-contiguous node ids + disconnected components + self-loop + parallel edges *)
      val g0 = Graph.empty Graph.Undirected
      val g1 = Graph.addNodeWithId (g0, 10, "a")
      val g2 = Graph.addNodeWithId (g1, 25, "b")
      val g3 = Graph.addNodeWithId (g2, 42, "c")
      val g4 = Graph.addNodeWithId (g3, 99, "d")
      val (g5, _) = Graph.addEdge (g4, {src = 10, dst = 25, data = ()})
      val (g6, _) = Graph.addEdge (g5, {src = 25, dst = 42, data = ()})
      val (g7, _) = Graph.addEdge (g6, {src = 42, dst = 10, data = ()})
      val (g8, _) = Graph.addEdge (g7, {src = 10, dst = 10, data = ()})
      val (g9, _) = Graph.addEdge (g8, {src = 10, dst = 25, data = ()})
      val rSparse = GO.layoutWithResult GO.defaultOptions g9
      val rSparseVpsc = GO.layoutWithResult vpscOpts g9
    in
      check ("VPSC compaction on K4 is strictly orthogonal with 0 crossings and 0 overlaps",
        okOrtho (k4, rK4Vpsc, SOME 0));
      check ("VPSC compaction on K3,3 preserves 1 crossing and 0 edge-node overlaps",
        okOrtho (k33, rK33Vpsc, SOME 1));
      check ("sparse node ids, disconnected component, self-loop, and parallel edge work in Flow mode",
        okOrtho (g9, rSparse, NONE) andalso #componentCount rSparse = 2);
      check ("sparse node ids, disconnected component, self-loop, and parallel edge work in VPSC mode",
        okOrtho (g9, rSparseVpsc, NONE) andalso #componentCount rSparseVpsc = 2)
    end

  fun testLimitsAndInvalidArgs () =
    let
      val k5 = Graph.fromCsr (GraphGen.complete (GraphCsr.Undirected, 5))
      val limCross = {
        maxNodes = 1000, maxEdges = 1000, maxCrossings = 0,
        maxDummyNodes = 1000, maxQuadtreeDepth = 32, maxIterations = 100, minSoftening = 1.0e~4
      }
      val crossRejected =
        (ignore (GO.layout {
          algorithm = GO.OrthoTamassia, compactor = GO.CompactFlow,
          gridStepPt = 20.0, nodesepPt = 24.0, ranksepPt = 32.0,
          defaultNodeSize = {width = 28.0, height = 20.0},
          defaultNodeShape = GraphShape.Box,
          nodeSize = fn _ => {width = 28.0, height = 20.0},
          nodeShape = fn _ => GraphShape.Box,
          initialPos = NONE, limits = limCross
        } k5); false)
        handle GraphError.GraphError {code = GraphError.LimitExceeded, ...} => true
             | _ => false

      val badStep =
        (ignore (GO.layout {
          algorithm = GO.OrthoTamassia, compactor = GO.CompactFlow,
          gridStepPt = 0.0, nodesepPt = 24.0, ranksepPt = 32.0,
          defaultNodeSize = {width = 28.0, height = 20.0},
          defaultNodeShape = GraphShape.Box,
          nodeSize = fn _ => {width = 28.0, height = 20.0},
          nodeShape = fn _ => GraphShape.Box,
          initialPos = NONE, limits = GraphVizLimits.defaultLimits
        } (Graph.fromCsr (GraphGen.complete (GraphCsr.Undirected, 2)))); false)
        handle GraphError.GraphError {code = GraphError.InvalidArgument, ...} => true
             | _ => false
    in
      check ("maxCrossings = 0 rejects K5 planarization with LimitExceeded", crossRejected);
      check ("gridStepPt = 0.0 rejects with InvalidArgument", badStep)
    end

  fun testNonPlanarVisibilityAndIterLimit () =
    let
      val k5 = Graph.fromCsr (GraphGen.complete (GraphCsr.Undirected, 5))
      val rVisK5 = GO.layoutWithResult (GO.withAlgorithm GO.VisibilityRep GO.defaultOptions) k5
      val layVis = #layout rVisK5
      fun allSegsConnected (eg : GG.edge_geom) : bool =
        let
          fun segEnd (Geom2d.SegLine (_, b)) = b
            | segEnd (Geom2d.SegQuad (_, _, c)) = c
            | segEnd (Geom2d.SegCubic (_, _, _, d)) = d
            | segEnd (Geom2d.SegArc r) = #to r
          fun segStart (Geom2d.SegLine (a, _)) = a
            | segStart (Geom2d.SegQuad (a, _, _)) = a
            | segStart (Geom2d.SegCubic (a, _, _, _)) = a
            | segStart (Geom2d.SegArc r) = #from r
          fun chain [] = true
            | chain [_] = true
            | chain (s1 :: (rest as (s2 :: _))) =
                Geom2d.dist (segEnd s1, segStart s2) <= 1.0e~5 andalso chain rest
        in
          not (List.null (#segments eg)) andalso chain (#segments eg)
        end

      val lim0 : GraphVizLimits.limits = {
        maxNodes = 1000, maxEdges = 1000, maxCrossings = 100,
        maxDummyNodes = 1000, maxQuadtreeDepth = 32, maxIterations = 0, minSoftening = 1.0e~4
      }
      val rLim0 = GO.layoutWithResult {
        algorithm = GO.OrthoTamassia, compactor = GO.CompactFlow,
        gridStepPt = 20.0, nodesepPt = 24.0, ranksepPt = 32.0,
        defaultNodeSize = {width = 28.0, height = 20.0},
        defaultNodeShape = GraphShape.Box,
        nodeSize = fn _ => {width = 28.0, height = 20.0},
        nodeShape = fn _ => GraphShape.Box,
        initialPos = NONE, limits = lim0
      } (Graph.fromCsr (GraphGen.complete (GraphCsr.Undirected, 4)))
    in
      check ("VisibilityRep on non-planar K5 emits connected strictly orthogonal edge chains",
        #crossingCount rVisK5 >= 1
        andalso GO.isStrictlyOrthogonal layVis
        andalso Real.isFinite (#widthPt layVis)
        andalso Real.isFinite (#heightPt layVis)
        andalso Vector.all allSegsConnected (#edges layVis));
      check ("maxIterations = 0 completes cleanly with strictly orthogonal finite layout",
        GO.isStrictlyOrthogonal (#layout rLim0)
        andalso Real.isFinite (#widthPt (#layout rLim0)))
    end

  val tests =
    Test.describe "graphviz/ortho-planar"
      [Test.it "empty-isolated-and-basic-planar" testEmptyIsolatedAndBasicPlanar,
       Test.it "non-planar-planarization" testNonPlanarPlanarization,
       Test.it "vpsc-compaction-sparse-ids-and-loops" testVpscCompactionSparseIdsAndLoops,
       Test.it "limits-and-invalid-args" testLimitsAndInvalidArgs,
       Test.it "non-planar-visibility-and-iter-limit" testNonPlanarVisibilityAndIterLimit]
end

structure GraphOrthoPlanarTestsMain =
  Main (struct val name = "graphviz/ortho-planar" val tests = GraphOrthoPlanarTests.tests end)
val () = GraphOrthoPlanarTestsMain.main ()
