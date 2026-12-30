(* libraries: test/unit collections random color geom2d geom3d math/float font image draw viz graph graphviz *)
(* Unit tests for GraphTree: iterative O(n) Buchheim-Juenger-Leipert tidy
   trees with variable node sizes, orientations, dendrograms, radial twopi/tidy,
   phylograms, balloon, cactus, forests, cycles, and 10^5-deep stack safety. *)
structure GraphTreeTests =
struct
  val check = Expect.that
  structure G = Geom2d
  structure GT = GraphTree
  structure GG = GraphGeom
  structure LM = LayoutMetrics

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun centerOf (lay : GG.layout, u : Graph.node_id) : G.point =
    case GG.findNode (lay, u) of
      SOME ng => #center ng
    | NONE => G.origin

  fun testEmptyAndSingleNode () =
    let
      val eLay = GT.layout GT.defaultOptions (Graph.empty Graph.Directed)
      val sG = Graph.addNodeWithId (Graph.empty Graph.Undirected, 42, 42)
      val sRes = GT.layoutWithResult GT.defaultOptions sG
      val missingRoot =
        (ignore (GT.layout {
          mode = GT.TidyReingoldTilford, orientation = GT.TopDown,
          edgeRouting = GT.RouteStraight, nonTreePolicy = GT.SpanningBfs,
          root = SOME 999, compact = false, alignLeaves = true,
          siblingSepPt = 10.0, subtreeSepPt = 14.0, levelSepPt = 24.0,
          ringSepPt = 40.0, componentGapPt = 24.0, startAngleDeg = 0.0,
          sweepDeg = 360.0, defaultNodeSize = {width = 20.0, height = 20.0},
          defaultNodeShape = GraphShape.Box,
          nodeSize = fn _ => {width = 20.0, height = 20.0},
          nodeShape = fn _ => GraphShape.Box,
          edgeLength = fn _ => 1.0, nodeHeight = fn _ => NONE,
          limits = GraphVizLimits.defaultLimits
        } sG); false)
        handle GraphError.GraphError {code = GraphError.InvalidNode, ...} => true
             | _ => false
    in
      check ("empty graph produces emptyLayout",
        Vector.length (#nodes eLay) = 0 andalso Vector.length (#edges eLay) = 0);
      check ("single node graph yields 1 node and 1 component",
        Vector.length (#nodes (#layout sRes)) = 1
        andalso #componentCount sRes = 1
        andalso #roots sRes = [42]);
      check ("missing explicit root raises GraphError InvalidNode",
        missingRoot)
    end

  fun testTidyVariableSizesAndOrientations () =
    let
      val g = Graph.fromEdges Graph.Directed {
        nodes = [0, 1, 2, 3, 4, 5, 6],
        edges = [(0, 1, ()), (0, 2, ()), (1, 3, ()), (1, 4, ()), (2, 5, ()), (2, 6, ())]
      }
      fun varSize u =
        if u = 0 then {width = 80.0, height = 30.0}
        else if u = 1 orelse u = 5 then {width = 60.0, height = 24.0}
        else {width = 24.0, height = 18.0}
      fun mkOpts (orient, cmpct) : GT.options = {
        mode = GT.TidyReingoldTilford,
        orientation = orient,
        edgeRouting = GT.RouteCurved,
        nonTreePolicy = GT.SpanningBfs,
        root = SOME 0,
        compact = cmpct,
        alignLeaves = true,
        siblingSepPt = 12.0,
        subtreeSepPt = 18.0,
        levelSepPt = 30.0,
        ringSepPt = 40.0,
        componentGapPt = 30.0,
        startAngleDeg = ~90.0,
        sweepDeg = 360.0,
        defaultNodeSize = {width = 24.0, height = 18.0},
        defaultNodeShape = GraphShape.RoundedBox,
        nodeSize = varSize,
        nodeShape = fn _ => GraphShape.RoundedBox,
        edgeLength = fn _ => 1.0,
        nodeHeight = fn _ => NONE,
        limits = GraphVizLimits.defaultLimits
      }
      val lTD = GT.layout (mkOpts (GT.TopDown, false)) g
      val lBU = GT.layout (mkOpts (GT.BottomUp, false)) g
      val lLR = GT.layout (mkOpts (GT.LeftRight, false)) g
      val lRL = GT.layout (mkOpts (GT.RightLeft, false)) g
      val lCmp = GT.layout (mkOpts (GT.TopDown, true)) g
    in
      check ("tidy variable-size tree has zero node overlaps",
        approx (1.0e~6, LM.nodeOverlapArea lTD, 0.0)
        andalso approx (1.0e~6, LM.nodeOverlapArea lBU, 0.0)
        andalso approx (1.0e~6, LM.nodeOverlapArea lLR, 0.0)
        andalso approx (1.0e~6, LM.nodeOverlapArea lRL, 0.0)
        andalso approx (1.0e~6, LM.nodeOverlapArea lCmp, 0.0));
      check ("parent centered over children in TopDown",
        Real.abs (#x (centerOf (lTD, 0)) - 0.5 * (#x (centerOf (lTD, 1)) + #x (centerOf (lTD, 2)))) < 1.0e~6);
      check ("all four orientations place root monotonically vs leaves",
        #y (centerOf (lTD, 0)) < #y (centerOf (lTD, 1)) andalso #y (centerOf (lTD, 1)) < #y (centerOf (lTD, 3))
        andalso #y (centerOf (lBU, 0)) > #y (centerOf (lBU, 1)) andalso #y (centerOf (lBU, 1)) > #y (centerOf (lBU, 3))
        andalso #x (centerOf (lLR, 0)) < #x (centerOf (lLR, 1)) andalso #x (centerOf (lLR, 1)) < #x (centerOf (lLR, 3))
        andalso #x (centerOf (lRL, 0)) > #x (centerOf (lRL, 1)) andalso #x (centerOf (lRL, 1)) > #x (centerOf (lRL, 3)))
    end

  fun testDendrogramAndPhylograms () =
    let
      val h = GraphHierarchy.fromDendrogram {
        leafCount = 4,
        merges = [
          {left = 0, right = 1, height = 1.0},
          {left = 2, right = 3, height = 2.5},
          {left = 4, right = 5, height = 4.0}
        ]
      }
      val dLay = GT.layoutHierarchy GT.defaultDendrogramOptions h
      val leafYs = List.map (fn u => #y (centerOf (dLay, u))) [0, 1, 2, 3]
      val y0 = List.hd leafYs
      val aligned = List.all (fn y => approx (1.0e~6, y, y0)) leafYs

      val g = Graph.fromEdges Graph.Directed {
        nodes = [0, 1, 2, 3, 4],
        edges = [(0, 1, ()), (0, 2, ()), (1, 3, ()), (1, 4, ())]
      }
      fun mkPhyloOpts (m, rt, align) : GT.options = {
        mode = m, orientation = GT.LeftRight, edgeRouting = rt,
        nonTreePolicy = GT.SpanningBfs, root = SOME 0, compact = false,
        alignLeaves = align, siblingSepPt = 16.0, subtreeSepPt = 20.0,
        levelSepPt = 32.0, ringSepPt = 40.0, componentGapPt = 30.0,
        startAngleDeg = 0.0, sweepDeg = 300.0,
        defaultNodeSize = {width = 18.0, height = 18.0},
        defaultNodeShape = GraphShape.Circle,
        nodeSize = fn _ => {width = 18.0, height = 18.0},
        nodeShape = fn _ => GraphShape.Circle,
        edgeLength = fn eid => if eid = 0 then 1.0 else if eid = 1 then 3.0 else 1.5,
        nodeHeight = fn _ => NONE, limits = GraphVizLimits.defaultLimits
      }
      val pRect = GT.layout (mkPhyloOpts (GT.PhylogramRectangular, GT.RouteOrthogonalElbow, false)) g
      val pCirc = GT.layout (mkPhyloOpts (GT.PhylogramCircular, GT.RouteRadialArc, true)) g
    in
      check ("dendrogram aligns all leaves at identical depth and orders internal heights",
        aligned
        andalso #y (centerOf (dLay, 6)) < #y (centerOf (dLay, 5))
        andalso #y (centerOf (dLay, 5)) < #y (centerOf (dLay, 4))
        andalso approx (1.0e~6, LM.nodeOverlapArea dLay, 0.0));
      check ("rectangular phylogram reflects unequal edge lengths",
        #x (centerOf (pRect, 2)) > #x (centerOf (pRect, 1))
        andalso approx (1.0e~6, LM.nodeOverlapArea pRect, 0.0));
      check ("circular phylogram emits non-empty arc/spoke segments and zero overlaps",
        Vector.length (#nodes pCirc) = 5
        andalso Vector.all (fn eg => not (List.null (#segments eg))) (#edges pCirc)
        andalso approx (1.0e~6, LM.nodeOverlapArea pCirc, 0.0))
    end

  fun testRadialBalloonAndCactus () =
    let
      val g = Graph.fromEdges Graph.Directed {
        nodes = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9],
        edges = [(0, 1, ()), (0, 2, ()), (0, 3, ()),
                 (1, 4, ()), (1, 5, ()), (2, 6, ()),
                 (2, 7, ()), (3, 8, ()), (3, 9, ())]
      }
      val rTwopi = GT.layout GT.defaultRadialOptions g
      val rTidy = GT.layout {
        mode = GT.RadialTidy, orientation = GT.TopDown,
        edgeRouting = GT.RouteStraight, nonTreePolicy = GT.SpanningBfs,
        root = SOME 0, compact = false, alignLeaves = true,
        siblingSepPt = 16.0, subtreeSepPt = 20.0, levelSepPt = 36.0,
        ringSepPt = 44.0, componentGapPt = 30.0, startAngleDeg = 0.0,
        sweepDeg = 360.0, defaultNodeSize = {width = 24.0, height = 24.0},
        defaultNodeShape = GraphShape.Circle,
        nodeSize = fn _ => {width = 24.0, height = 24.0},
        nodeShape = fn _ => GraphShape.Circle,
        edgeLength = fn _ => 1.0, nodeHeight = fn _ => NONE,
        limits = GraphVizLimits.defaultLimits
      } g
      val bLay = GT.layout GT.defaultBalloonOptions g
      val cLay = GT.layout GT.defaultCactusOptions g

      fun dist2 (p : G.point, q : G.point) = G.dist (p, q)
      val rootC = centerOf (rTwopi, 0)
      val d1 = dist2 (rootC, centerOf (rTwopi, 1))
      val d4 = dist2 (rootC, centerOf (rTwopi, 4))
      fun circlesDisjoint (lay : GG.layout) : bool =
        let
          val ns = #nodes lay
          val k = Vector.length ns
          fun checkPair (i, j) =
            if i >= k then true
            else if j >= k then checkPair (i + 1, i + 2)
            else
              let
                val ni = Vector.sub (ns, i)
                val nj = Vector.sub (ns, j)
                val ri = 0.5 * (#maxX (#box ni) - #minX (#box ni))
                val rj = 0.5 * (#maxX (#box nj) - #minX (#box nj))
                val d = G.dist (#center ni, #center nj)
              in
                d + 1.0e~6 >= ri + rj andalso checkPair (i, j + 1)
              end
        in
          checkPair (0, 1)
        end
    in
      check ("radial twopi places depth-2 nodes on strictly larger ring than depth-1",
        d4 > d1 + 10.0 andalso approx (1.0e~6, LM.nodeOverlapArea rTwopi, 0.0));
      check ("radial tidy guarantees zero node overlap",
        approx (1.0e~6, LM.nodeOverlapArea rTidy, 0.0));
      check ("balloon tree places all 10 nodes with zero overlap",
        Vector.length (#nodes bLay) = 10 andalso approx (1.0e~6, LM.nodeOverlapArea bLay, 0.0));
      check ("cactus group tree places all 10 circular nodes with zero circle overlap",
        Vector.length (#nodes cLay) = 10 andalso circlesDisjoint cLay)
    end

  fun testForestAndCycles () =
    let
      (* Disconnected graph with a cycle in component 0 and a tree in component 1 *)
      val g = Graph.fromEdges Graph.Directed {
        nodes = [0, 1, 2, 3, 4, 5],
        edges = [(0, 1, ()), (1, 2, ()), (2, 0, ()), (3, 4, ()), (3, 5, ())]
      }
      val rBfs = GT.layoutWithResult GT.defaultOptions g
      val rDfs = GT.layoutWithResult {
        mode = GT.TidyReingoldTilford, orientation = GT.TopDown,
        edgeRouting = GT.RouteStraight, nonTreePolicy = GT.SpanningDfs,
        root = NONE, compact = false, alignLeaves = true,
        siblingSepPt = 14.0, subtreeSepPt = 18.0, levelSepPt = 28.0,
        ringSepPt = 40.0, componentGapPt = 32.0, startAngleDeg = 0.0,
        sweepDeg = 360.0, defaultNodeSize = {width = 24.0, height = 20.0},
        defaultNodeShape = GraphShape.Box,
        nodeSize = fn _ => {width = 24.0, height = 20.0},
        nodeShape = fn _ => GraphShape.Box,
        edgeLength = fn _ => 1.0, nodeHeight = fn _ => NONE,
        limits = GraphVizLimits.defaultLimits
      } g
      val strictRejected =
        (ignore (GT.layout {
          mode = GT.TidyReingoldTilford, orientation = GT.TopDown,
          edgeRouting = GT.RouteStraight, nonTreePolicy = GT.StrictTree,
          root = NONE, compact = false, alignLeaves = true,
          siblingSepPt = 14.0, subtreeSepPt = 18.0, levelSepPt = 28.0,
          ringSepPt = 40.0, componentGapPt = 32.0, startAngleDeg = 0.0,
          sweepDeg = 360.0, defaultNodeSize = {width = 24.0, height = 20.0},
          defaultNodeShape = GraphShape.Box,
          nodeSize = fn _ => {width = 24.0, height = 20.0},
          nodeShape = fn _ => GraphShape.Box,
          edgeLength = fn _ => 1.0, nodeHeight = fn _ => NONE,
          limits = GraphVizLimits.defaultLimits
        } g); false)
        handle GraphError.GraphError {code = GraphError.InvalidArgument, ...} => true
             | _ => false
    in
      check ("disconnected cyclic graph extracts 2 spanning components and routes all 5 edges",
        #componentCount rBfs = 2
        andalso List.length (#roots rBfs) = 2
        andalso List.length (#nonTreeEdges rBfs) = 1
        andalso Vector.length (#edges (#layout rBfs)) = 5
        andalso approx (1.0e~6, LM.nodeOverlapArea (#layout rBfs), 0.0));
      check ("SpanningDfs handles cycles and forests cleanly",
        #componentCount rDfs = 2
        andalso List.length (#nonTreeEdges rDfs) = 1
        andalso approx (1.0e~6, LM.nodeOverlapArea (#layout rDfs), 0.0));
      check ("StrictTree rejects cycle with InvalidArgument",
        strictRejected)
    end

  fun testDeepTree100k () =
    let
      (* Build a 100,000-node linear path tree to verify zero call-stack overflow *)
      val n = 100000
      val nodes = List.tabulate (n, fn i => i)
      val edges = List.tabulate (n - 1, fn i => (i, i + 1, ()))
      val g = Graph.fromEdges Graph.Directed {nodes = nodes, edges = edges}
      val res = GT.layoutWithResult GT.defaultOptions g
      val lay = #layout res
    in
      check ("100,000-deep tree lays out iteratively without stack overflow",
        Vector.length (#nodes lay) = n
        andalso Vector.length (#edges lay) = n - 1
        andalso #maxDepth res = n - 1
        andalso #y (centerOf (lay, n - 1)) > #y (centerOf (lay, 0)))
    end

  fun testTidyMultiChildDfsRadialArcAndHardening () =
    let
      (* 8-node 3-child tree where previous postorder firstWalk overlapped siblings 2 and 3 *)
      val g3 = Graph.fromEdges Graph.Directed {
        nodes = [0, 1, 2, 3, 4, 5, 6, 7],
        edges = [(0, 1, ()), (0, 2, ()), (0, 3, ()), (1, 4, ()), (1, 5, ()), (2, 6, ()), (2, 7, ())]
      }
      val lay3 = GT.layout GT.defaultOptions g3
      val x1 = #x (centerOf (lay3, 1))
      val x2 = #x (centerOf (lay3, 2))
      val x3 = #x (centerOf (lay3, 3))

      (* True DFS spanning tree on a triangle must reach depth 2 vs BFS depth 1 *)
      val tri = Graph.fromEdges Graph.Undirected {
        nodes = [0, 1, 2],
        edges = [(0, 1, ()), (0, 2, ()), (1, 2, ())]
      }
      val bfsTri = GT.layoutWithResult GT.defaultOptions tri
      val dfsTri = GT.layoutWithResult {
        mode = GT.TidyReingoldTilford, orientation = GT.TopDown,
        edgeRouting = GT.RouteStraight, nonTreePolicy = GT.SpanningDfs,
        root = SOME 0, compact = false, alignLeaves = true,
        siblingSepPt = 14.0, subtreeSepPt = 18.0, levelSepPt = 28.0,
        ringSepPt = 40.0, componentGapPt = 32.0, startAngleDeg = 0.0,
        sweepDeg = 360.0, defaultNodeSize = {width = 24.0, height = 20.0},
        defaultNodeShape = GraphShape.Box,
        nodeSize = fn _ => {width = 24.0, height = 20.0},
        nodeShape = fn _ => GraphShape.Box,
        edgeLength = fn _ => 1.0, nodeHeight = fn _ => NONE,
        limits = GraphVizLimits.defaultLimits
      } tri

      (* PhylogramCircular + RouteRadialArc with reversed child->parent edge orientation
         must connect segment endpoints continuously (no backward arc) and sanitize NaN nodeHeight *)
      val nan = Real.posInf - Real.posInf
      val revPhylo = Graph.fromEdges Graph.Undirected {
        nodes = [0, 1, 2, 3, 4],
        edges = [(0, 1, ()), (0, 2, ()), (3, 1, ()), (4, 1, ())]
      }
      val phyloOpts : GT.options = {
        mode = GT.PhylogramCircular, orientation = GT.TopDown,
        edgeRouting = GT.RouteRadialArc, nonTreePolicy = GT.SpanningBfs,
        root = SOME 0, compact = false, alignLeaves = true,
        siblingSepPt = 14.0, subtreeSepPt = 18.0, levelSepPt = 28.0,
        ringSepPt = 40.0, componentGapPt = 32.0, startAngleDeg = 0.0,
        sweepDeg = 360.0, defaultNodeSize = {width = 16.0, height = 16.0},
        defaultNodeShape = GraphShape.Circle,
        nodeSize = fn _ => {width = 16.0, height = 16.0},
        nodeShape = fn _ => GraphShape.Circle,
        edgeLength = fn _ => 1.0,
        nodeHeight = fn u => if u = 3 then SOME nan else NONE,
        limits = GraphVizLimits.defaultLimits
      }
      val layPhylo = GT.layout phyloOpts revPhylo
      fun segStart (G.SegLine (a, _)) = a
        | segStart (G.SegQuad (a, _, _)) = a
        | segStart (G.SegCubic (a, _, _, _)) = a
        | segStart (G.SegArc r) = #from r
      fun segEnd (G.SegLine (_, b)) = b
        | segEnd (G.SegQuad (_, _, c)) = c
        | segEnd (G.SegCubic (_, _, _, d)) = d
        | segEnd (G.SegArc r) = #to r
      fun edgeConnected (eg : GG.edge_geom) : bool =
        let
          fun chk [] = true
            | chk [_] = true
            | chk (a :: (rest as (b :: _))) =
                G.dist (segEnd a, segStart b) <= 1.0e~4 andalso chk rest
        in not (List.null (#segments eg)) andalso chk (#segments eg) end
      val phyloAllFinite =
        Vector.all (fn (ng : GG.node_geom) => G.isFinitePoint (#center ng)) (#nodes layPhylo)

      (* Invalid limits must be rejected by validateOptions *)
      val badLim : GraphVizLimits.limits = {
        maxNodes = 100, maxEdges = 100, maxDummyNodes = 100,
        maxQuadtreeDepth = 32, maxCrossings = 100, maxIterations = 100,
        minSoftening = 0.0
      }
      val badLimRejected =
        (ignore (GT.layout {
          mode = GT.TidyReingoldTilford, orientation = GT.TopDown,
          edgeRouting = GT.RouteStraight, nonTreePolicy = GT.SpanningBfs,
          root = NONE, compact = false, alignLeaves = true,
          siblingSepPt = 14.0, subtreeSepPt = 18.0, levelSepPt = 28.0,
          ringSepPt = 40.0, componentGapPt = 32.0, startAngleDeg = 0.0,
          sweepDeg = 360.0, defaultNodeSize = {width = 24.0, height = 20.0},
          defaultNodeShape = GraphShape.Box,
          nodeSize = fn _ => {width = 24.0, height = 20.0},
          nodeShape = fn _ => GraphShape.Box,
          edgeLength = fn _ => 1.0, nodeHeight = fn _ => NONE,
          limits = badLim
        } tri); false)
        handle GraphError.GraphError {code = GraphError.InvalidArgument, ...} => true
             | _ => false
    in
      check ("Buchheim tidy layout separates all 3 siblings with 0 overlap on 3-child tree",
        x1 < x2 andalso x2 < x3
        andalso approx (1.0e~6, LM.nodeOverlapArea lay3, 0.0));
      check ("SpanningDfs extracts true depth-2 DFS tree on triangle vs BFS depth 1",
        #maxDepth bfsTri = 1 andalso #maxDepth dfsTri = 2);
      check ("PhylogramCircular + RouteRadialArc connects reversed arcs continuously and sanitizes NaN nodeHeight",
        phyloAllFinite andalso Vector.all edgeConnected (#edges layPhylo));
      check ("GraphTree validates limits and rejects minSoftening = 0.0",
        badLimRejected)
    end

  val tests =
    Test.describe "graphviz/trees"
      [Test.it "empty-and-single-node" testEmptyAndSingleNode,
       Test.it "tidy-variable-sizes-and-orientations" testTidyVariableSizesAndOrientations,
       Test.it "dendrogram-and-phylograms" testDendrogramAndPhylograms,
       Test.it "radial-balloon-and-cactus" testRadialBalloonAndCactus,
       Test.it "forest-and-cycles" testForestAndCycles,
       Test.it "deep-tree-100k" testDeepTree100k,
       Test.it "tidy-multi-child-dfs-radial-arc-and-hardening" testTidyMultiChildDfsRadialArcAndHardening]
end

structure GraphTreeTestsMain =
  Main (struct val name = "graphviz/trees" val tests = GraphTreeTests.tests end)
val () = GraphTreeTestsMain.main ()
