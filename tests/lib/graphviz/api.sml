(* libraries: test/unit collections random color geom2d geom3d math/float font image draw viz graph graphviz *)
(* Unit tests for GraphViz Tier-1 fluent API: all layout engines, routing,
   overlap, labels, themes, titles, ports, clusters, swimlanes, constraints,
   DrawTable record shapes, arrowheads, legends, TikZ combinators, and
   VizFigure.panel composition. *)
structure GraphVizApiTests =
struct
  val check = Expect.that
  structure G = Geom2d
  structure GV = GraphViz
  structure GG = GraphGeom

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun testEmptySingleAndEngines () =
    let
      val book = FontBook.default ()
      val emptyCg = GV.compile book (GV.diagram (Graph.empty Graph.Directed))
      val singleCg = GV.compile book (GV.withNodeLabel (fn _ => SOME "Solo") (GV.chain () ["Solo"]))
      val gDir = Graph.fromEdges Graph.Directed {
        nodes = [0, 1, 2, 3, 4],
        edges = [(0, 1, ()), (0, 2, ()), (1, 3, ()), (2, 3, ()), (3, 4, ())]
      }
      val gUndir = Graph.fromEdges Graph.Undirected {
        nodes = [0, 1, 2, 3, 4],
        edges = [(0, 1, ()), (1, 2, ()), (2, 3, ()), (3, 4, ()), (4, 0, ()), (0, 2, ())]
      }
      val engines = [
        ("auto", GV.LayoutAuto, gDir),
        ("layered", GV.LayoutLayered GraphLayered.defaultOptions, gDir),
        ("ortho", GV.LayoutOrtho GraphOrtho.defaultOptions, gUndir),
        ("force", GV.LayoutForce GraphForce.defaultOptions, gUndir),
        ("tree", GV.LayoutTree GraphTree.defaultOptions, gDir),
        ("circular", GV.LayoutCircular GraphCircular.defaultOptions, gUndir),
        ("hierarchy", GV.LayoutHierarchy GraphHierarchyLayout.defaultDiscoOptions, gUndir),
        ("relational", GV.LayoutRelational GraphRelational.defaultArcOptions, gUndir)
      ]
    in
      check ("empty graph compiles cleanly with 0 nodes and 0 edges",
        Vector.length (#nodes (#layout emptyCg)) = 0
        andalso Vector.length (#edges (#layout emptyCg)) = 0
        andalso #widthPt (#scene emptyCg) > 0.0);
      check ("single node graph compiles cleanly with node and label",
        Vector.length (#nodes (#layout singleCg)) = 1
        andalso Vector.length (#labels (#layout singleCg)) = 1);
      check ("all 8 GraphViz layout engines compile cleanly with finite bounds",
        List.all (fn (_, eng, g) =>
          let
            val d = GV.withSizePt (260.0, 180.0) (GV.withLayout eng (GV.diagram g))
            val cg = GV.compile book d
          in
            Vector.length (#nodes (#layout cg)) = Graph.nodeCount g
            andalso Vector.length (#edges (#layout cg)) = Graph.edgeCount g
            andalso approx (1.0e~6, #widthPt (#scene cg), 260.0)
            andalso approx (1.0e~6, #heightPt (#scene cg), 180.0)
          end) engines)
    end

  fun testTikzCombinatorsAndStyling () =
    let
      val book = FontBook.default ()
      val dChain = GV.chain () ["a", "b", "c"]
      val dCycle = GV.cycle () [0, 1, 2, 3]
      val dTree = GV.tree () (GV.Branch ("root", [GV.Leaf "L", GV.Branch ("R", [GV.Leaf "R1", GV.Leaf "R2"])]))
      val dGrid = GV.grid {rows = 2, cols = 3, edgeData = ()} (fn (r, c) => Int.toString r ^ "," ^ Int.toString c)
      val dClus = GV.cluster "Core" dChain
      val dConn = GV.connect (GV.chain () ["x0", "x1"], GV.chain () ["y0", "y1"]) [(1, 0, ())]

      val dStyled =
        GV.withTitle "Pipeline $x^2$" (
          GV.withSubtitle "Sub" (
            GV.withTheme GraphTheme.tikz (
              GV.withSizePt (320.0, 220.0) (
                GV.withNodeShape (fn (u, _) => if u = 0 then GraphShape.Record else GraphShape.RoundedBox) (
                  GV.withNodeLabel (fn (u, s) => if u = 0 then SOME "{in|<p>mid|out}" else SOME s) (
                    GV.withEdgeLabel (fn (e, _) => SOME ("$e_" ^ Int.toString e ^ "$")) (
                      GV.withArrowHead (fn _ => DrawArrow.parseGraphvizSpec "odiamondnormal") (
                        GV.withArrowTail (fn _ => DrawArrow.parseGraphvizSpec "dot") (
                          GV.withRouting (GraphRoute.withMode GraphRoute.RouteCurved GraphRoute.defaultOptions) (
                            GV.withOverlap (GraphOverlap.withAlgorithm GraphOverlap.OverlapVpsc GraphOverlap.defaultOptions) (
                              GV.withLegend [
                                {label = "Flow", color = Color.black, dash = [], isPatch = false,
                                 marker = VizLegend.MarkerNone, tagId = 0}
                              ] dConn)))))))))))
      val cg = GV.compile book dStyled
      val img1 = GV.toImage (book, {dpi = 72.0, supersample = 1}) dStyled
      val img2 = GV.toImage (book, {dpi = 72.0, supersample = 1}) dStyled
      val cgBottom = GV.compile book (GV.withLegendPosition GV.LegendOutsideBottom dStyled)
      val b1 = Image.toCompactBytes img1
      val b2 = Image.toCompactBytes img2
      val sameImg =
        Word8Vector.length b1 = Word8Vector.length b2 andalso
        let
          val n = Word8Vector.length b1
          fun go i = i >= n orelse (Word8Vector.sub (b1, i) = Word8Vector.sub (b2, i) andalso go (i + 1))
        in go 0 end
    in
      check ("TikZ combinators produce expected node and edge counts",
        Graph.nodeCount (GV.graphOf dChain) = 3
        andalso Graph.edgeCount (GV.graphOf dCycle) = 4
        andalso Graph.nodeCount (GV.graphOf dTree) = 5
        andalso Graph.nodeCount (GV.graphOf dGrid) = 6
        andalso Graph.edgeCount (GV.graphOf dGrid) = 7
        andalso Graph.nodeCount (GV.graphOf dConn) = 4
        andalso Graph.edgeCount (GV.graphOf dConn) = 3);
      check ("cluster combinator compiles cluster geometry",
        Vector.length (#clusters (#layout (GV.compile book dClus))) >= 1);
      check ("styled diagram with Record DrawTable, arrows, routing, overlap, and legend compiles cleanly",
        Vector.length (#nodes (#layout cg)) = 4
        andalso Vector.length (#edges (#layout cg)) = 3
        andalso Image.width img1 = 320 andalso Image.height img1 = 220
        andalso sameImg
        andalso #maxY (#screenRectPt (#view cgBottom)) < #maxY (#screenRectPt (#view cg)))
    end

  fun testPortsSwimlanesConstraintsAndVizFigure () =
    let
      val book = FontBook.default ()
      val g = Graph.fromEdges Graph.Directed {
        nodes = [0, 1, 2, 3],
        edges = [(0, 1, ()), (1, 2, ()), (0, 3, ()), (3, 2, ())]
      }
      val h = GraphHierarchy.fromTree {
        root = 0,
        children = fn 0 => [1, 2] | _ => [],
        nodeCluster = fn u => if u <= 1 then 1 else 2,
        clusterCount = 3,
        nodeCount = 4
      }
      val d1 =
        GV.withSizePt (200.0, 150.0) (
          GV.withPorts {
            nodePorts = fn 0 => SOME {
              constraint = GraphPort.PortsFixedSide,
              ports = [{id = "out", side = GraphPort.PortSouth, order = 0, ratio = SOME 0.5,
                        borderOffsetPt = 0.0, localOffset = NONE, size = {width = 4.0, height = 4.0}}]
            } | _ => NONE,
            edgePorts = fn 0 => SOME {srcPort = SOME "out", dstPort = NONE, weight = 1.0, minLen = 1}
                         | _ => NONE
          } (
            GV.withSwimlanes (GraphLayered.LaneVertical, [
              {id = 0, label = "L", order = 0, nodes = [0, 1], minSizePt = 40.0},
              {id = 1, label = "R", order = 1, nodes = [2, 3], minSizePt = 40.0}
            ]) (
              GV.withConstraints {
                rankConstraints = [GraphLayered.RankSame [1, 3]],
                forceConstraints = []
              } (
                GV.withClusters h (GV.diagram g)))))

      val d2 = GV.withSizePt (180.0, 150.0) (GV.cycle () [0, 1, 2, 3])
      val card = VizFigure.fromScene {
        widthPt = 120.0, heightPt = 150.0, background = SOME Color.white,
        root = Draw.Fill {contours = DrawPath.rect {minX = 10.0, minY = 10.0, maxX = 110.0, maxY = 140.0},
                          rule = Draw.NonZero, paint = Draw.Solid Color.black}
      }
      val fig = VizFigure.withTitle "Heterogeneous Figure" (
        VizFigure.row 12.0 [VizFigure.single (GV.toPanel d1), VizFigure.single (GV.toPanel d2), VizFigure.single card])
      val comp = VizFigure.compile book fig
      val panels = GV.extractPanels comp
      val p1 = List.nth (panels, 0)
      val p2 = List.nth (panels, 1)
    in
      check ("ports, swimlanes, rankConstraints, and clusters compile cleanly",
        Vector.length (#ports (#layout (GV.compile book d1))) >= 1
        andalso Vector.length (#clusters (#layout (GV.compile book d1))) >= 2);
      check ("VizFigure.row composes GraphViz panels beside Draw.scene and shifts graph_view cleanly",
        Vector.length (#panels comp) = 3
        andalso List.length panels = 2
        andalso #minX (#screenRectPt (#view p2)) > #maxX (#screenRectPt (#view p1)))
    end

  fun testConnectEdgeIdPreservationAndCycleAutoLayout () =
    let
      val book = FontBook.default ()
      val d1 = GV.withEdgeLabel (fn (eid, _) => SOME ("L:" ^ Int.toString eid)) (GV.chain () ["a", "b", "c"])
      val d2 = GV.withEdgeLabel (fn (eid, _) => SOME ("R:" ^ Int.toString eid)) (GV.chain () ["x", "y"])
      val dConn = GV.connect (d1, d2) [(2, 0, ())]
      val cgConn = GV.compile book dConn
      val lblTexts = Vector.foldr (fn (lg : GG.label_geom, acc) => #text lg :: acc) [] (#labels (#layout cgConn))
      val hasL0 = List.exists (fn s => s = "L:0") lblTexts
      val hasL1 = List.exists (fn s => s = "L:1") lblTexts
      val hasR0 = List.exists (fn s => s = "R:0") lblTexts

      (* Isolated root (inDeg = 0) + directed 3-cycle (all inDeg = 1): |E| = |V| - 1 but NOT a tree! *)
      val gFakeTree = Graph.fromEdges Graph.Directed {
        nodes = [0, 1, 2, 3],
        edges = [(1, 2, ()), (2, 3, ()), (3, 1, ())]
      }
      val cgCycle = GV.compile book (GV.diagram gFakeTree)
      val cycleAllFinite =
        Vector.length (#nodes (#layout cgCycle)) = 4
        andalso Vector.length (#edges (#layout cgCycle)) = 3
        andalso Vector.all (fn ng : GG.node_geom => G.isFinitePoint (#center ng)) (#nodes (#layout cgCycle))
    in
      check ("GraphViz.connect preserves original edge IDs for edge callbacks on both sub-diagrams",
        hasL0 andalso hasL1 andalso hasR0);
      check ("LayoutAuto handles isolated root + directed cycle without misclassifying as pure tree",
        cycleAllFinite)
    end

  val tests =
    Test.describe "graphviz/api"
      [Test.it "empty-single-and-engines" testEmptySingleAndEngines,
       Test.it "tikz-combinators-and-styling" testTikzCombinatorsAndStyling,
       Test.it "ports-swimlanes-and-vizfigure" testPortsSwimlanesConstraintsAndVizFigure,
       Test.it "connect-edge-id-and-cycle-auto-layout" testConnectEdgeIdPreservationAndCycleAutoLayout]
end

structure GraphVizApiTestsMain =
  Main (struct val name = "graphviz/api" val tests = GraphVizApiTests.tests end)
val () = GraphVizApiTestsMain.main ()
