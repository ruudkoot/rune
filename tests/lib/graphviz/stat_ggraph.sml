(* libraries: test/unit collections random color geom2d geom3d math/float font image draw viz graph graphviz *)
(* Unit tests for GraphVizStat: polymorphic ggraph/Gephi aesthetics,
   community coloring, centrality sizing, all edge geoms, and facetNodes/facetEdges
   with shared and free layouts over VizFigure. *)
structure GraphVizStatTests =
struct
  val check = Expect.that
  structure GVS = GraphVizStat
  structure GV = GraphViz

  fun mkBarbell () =
    Graph.fromEdges Graph.Undirected {
      nodes = [
        ("Alpha", "a0", 10.0), ("Alpha", "a1", 20.0), ("Alpha", "a2", 30.0),
        ("Beta", "b0", 15.0), ("Beta", "b1", 25.0), ("Beta", "b2", 35.0)
      ],
      edges = [
        (0, 1, ("intra", 1.0)), (1, 2, ("intra", 2.0)), (0, 2, ("intra", 1.5)),
        (3, 4, ("intra", 1.0)), (4, 5, ("intra", 2.5)), (3, 5, ("intra", 1.5)),
        (2, 3, ("bridge", 0.5))
      ]
    }

  fun testAestheticsAndEdgeGeoms () =
    let
      val book = FontBook.default ()
      val g = mkBarbell ()
      val st =
        GVS.visualizeBy {
          nodeColor = SOME #1,
          nodeSize = SOME #3,
          nodeShape = SOME #1,
          nodeLabel = SOME #2,
          edgeColor = SOME #1,
          edgeWidth = SOME #2,
          edgeDash = SOME #1,
          edgeGeom = SOME GVS.EdgeArc
        } (GV.withSizePt (320.0, 220.0) (GV.diagram g))
      val sc = GVS.toDraw book st
      val img = GVS.toImage (book, {dpi = 72.0, supersample = 1}) st
      val geoms = [
        GVS.EdgeLink, GVS.EdgeArc, GVS.EdgeFan, GVS.EdgeBend,
        GVS.EdgeDiagonal, GVS.EdgeElbow, GVS.EdgeBundle, GVS.EdgeLoop
      ]
      val contSt =
        GVS.edgeColorContinuous {colormap = ColorPalette.plasma, value = #2} (
          GVS.nodeColorContinuous {colormap = ColorPalette.viridis, label = SOME "Weight", value = #3} (
            GVS.fromGraph g))
      val contSc = GVS.toDraw book contSt
    in
      check ("visualizeBy renders finite scene and raster image",
        Real.== (#widthPt sc, 320.0)
        andalso Image.width img = 320 andalso Image.height img = 220);
      check ("all 8 edgeGeom kinds compile cleanly",
        List.all (fn eg =>
          #widthPt (GVS.toDraw book (GVS.edgeGeom eg (GVS.fromGraph g))) > 0.0) geoms);
      check ("continuous color scales with colorbar compile cleanly",
        #widthPt contSc > 0.0)
    end

  fun testCommunityAndCentralityBindings () =
    let
      val book = FontBook.default ()
      val g = mkBarbell ()
      val comms = [GVS.CommLouvain, GVS.CommLeiden, GVS.CommLabelProp]
      val cents = [
        GVS.CentDegree, GVS.CentPageRank, GVS.CentBetweenness,
        GVS.CentCloseness, GVS.CentEigenvector
      ]
      val combined =
        GVS.sizeByCentrality GVS.CentPageRank (
          GVS.colorByCommunity GVS.CommLouvain (GVS.fromGraph g))
      val cg = GV.compile book (GVS.toDiagram combined)
    in
      check ("all 3 community methods render cleanly",
        List.all (fn cm =>
          #widthPt (GVS.toDraw book (GVS.colorByCommunity cm (GVS.fromGraph g))) > 0.0) comms);
      check ("all 5 centrality methods render cleanly",
        List.all (fn ct =>
          #widthPt (GVS.toDraw book (GVS.sizeByCentrality ct (GVS.fromGraph g))) > 0.0) cents);
      check ("combined community color + centrality size preserves node/edge counts",
        Vector.length (#nodes (#layout cg)) = 6
        andalso Vector.length (#edges (#layout cg)) = 7)
    end

  fun testFacetNodesAndFacetEdges () =
    let
      val book = FontBook.default ()
      val g = mkBarbell ()
      val st = GVS.nodeLabelBy #2 (GVS.nodeColorBy #1 (GVS.fromGraph g))
      val fnShared = GVS.facetNodes {by = #1, cols = 2, sharedLayout = true} st
      val fnFree = GVS.facetNodes {by = #1, cols = 2, sharedLayout = false} st
      val feShared = GVS.facetEdges {by = #1, cols = 2, sharedLayout = true} st
      val feFree = GVS.facetEdges {by = #1, cols = 2, sharedLayout = false} st

      val cFnShared = VizFigure.compile book fnShared
      val cFnFree = VizFigure.compile book fnFree
      val cFeShared = VizFigure.compile book feShared
      val cFeFree = VizFigure.compile book feFree
      val psFe = GV.extractPanels cFeShared
      val p0 = List.nth (psFe, 0)
      val p1 = List.nth (psFe, 1)
    in
      check ("facetNodes produces 2 facet panels in both shared and free modes",
        Vector.length (#panels cFnShared) = 2
        andalso Vector.length (#panels cFnFree) = 2);
      check ("facetEdges produces 2 facet panels preserving all 6 nodes and splitting edge subsets",
        Vector.length (#panels cFeShared) = 2
        andalso Vector.length (#panels cFeFree) = 2
        andalso Vector.length (#nodes (#layout p0)) = 6
        andalso Vector.length (#nodes (#layout p1)) = 6
        andalso Vector.length (#edges (#layout p0)) + Vector.length (#edges (#layout p1)) = 7)
    end

  fun testExtremeScalesAndFacetEdgeGeom () =
    let
      val nan : real = 0.0 / 0.0
      val book = FontBook.default ()
      val gExtreme = Graph.fromEdges Graph.Undirected {
        nodes = [
          ("A", 1.0e20), ("A", 1.0e20), ("B", ~1.0e308), ("B", 1.0e308), ("B", nan)
        ],
        edges = [
          (0, 1, ("e1", 1.0e20)),
          (1, 2, ("e1", ~1.0e308)),
          (2, 3, ("e2", 1.0e308)),
          (3, 4, ("e2", nan))
        ]
      }
      val stExtreme =
        GVS.edgeColorContinuous {colormap = ColorPalette.plasma, value = #2} (
          GVS.edgeWidthBy #2 (
            GVS.nodeColorContinuous {colormap = ColorPalette.viridis, label = SOME "Val", value = #2} (
              GVS.nodeSizeBy #2 (GVS.fromGraph gExtreme))))
      val cgExtreme = GV.compile book (GVS.toDiagram stExtreme)
      val allNodesFinite = Vector.all (fn ng : GraphGeom.node_geom =>
        Geom2d.isFinitePoint (#center ng)
        andalso Real.isFinite (#minX (#box ng))
        andalso Real.isFinite (#maxY (#box ng))) (#nodes (#layout cgExtreme))

      val gConst = Graph.fromEdges Graph.Undirected {
        nodes = [1.0e20, 1.0e20],
        edges = [(0, 1, 1.0e20)]
      }
      val scConst = GVS.toDraw book (
        GVS.edgeWidthBy (fn x => x) (
          GVS.nodeSizeBy (fn x => x) (
            GVS.nodeColorContinuous {colormap = ColorPalette.viridis, label = NONE, value = fn x => x} (
              GVS.fromGraph gConst))))

      val gBar = mkBarbell ()
      val stArc = GVS.edgeGeom GVS.EdgeArc (GVS.fromGraph gBar)
      val compFnFree = VizFigure.compile book (GVS.facetNodes {by = #1, cols = 2, sharedLayout = false} stArc)
      val compFeFree = VizFigure.compile book (GVS.facetEdges {by = #1, cols = 2, sharedLayout = false} stArc)
      fun hasCubicEdge (cg : GV.compiled_graph) : bool =
        Vector.exists (fn eg : GraphGeom.edge_geom =>
          List.exists (fn Geom2d.SegCubic _ => true | _ => false) (#segments eg)) (#edges (#layout cg))
      val fnPanels = GV.extractPanels compFnFree
      val fePanels = GV.extractPanels compFeFree
    in
      check ("extreme ~1e308..1e308, constant 1e20, and NaN aesthetic scales compile with finite geometry",
        allNodesFinite
        andalso Vector.length (#nodes (#layout cgExtreme)) = 5
        andalso Real.isFinite (#widthPt scConst) andalso #widthPt scConst > 0.0);
      check ("facetNodes and facetEdges with sharedLayout = false preserve edgeGeom EdgeArc",
        List.length fnPanels = 2
        andalso List.length fePanels = 2
        andalso List.all hasCubicEdge fnPanels
        andalso List.all hasCubicEdge fePanels)
    end

  val tests =
    Test.describe "graphviz/stat_ggraph"
      [Test.it "aesthetics-and-edge-geoms" testAestheticsAndEdgeGeoms,
       Test.it "community-and-centrality" testCommunityAndCentralityBindings,
       Test.it "facet-nodes-and-edges" testFacetNodesAndFacetEdges,
       Test.it "extreme-scales-and-facet-edge-geom" testExtremeScalesAndFacetEdgeGeom]
end

structure GraphVizStatTestsMain =
  Main (struct val name = "graphviz/stat_ggraph" val tests = GraphVizStatTests.tests end)
val () = GraphVizStatTestsMain.main ()
