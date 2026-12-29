(* libraries: test/unit collections random color geom2d geom3d math/float font image draw viz graph graphviz *)
(* Unit tests for GraphViz interaction & incremental readiness: invertible
   graph_view transforms, typed hitTestGraph across nodes/edges/ports/clusters/
   labels/legends, R-tree regionQuery, cluster collapse into proxy super-nodes,
   withPinned, withWarmStart, and steppable GraphForce integration. *)
structure GraphVizPickingIncrementalTests =
struct
  val check = Expect.that
  structure G = Geom2d
  structure GV = GraphViz
  structure GG = GraphGeom

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun testViewPickingAndRegionQuery () =
    let
      val book = FontBook.default ()
      val g = Graph.fromEdges Graph.Directed {
        nodes = ["A", "B", "C"],
        edges = [(0, 1, "e0"), (1, 2, "e1")]
      }
      val h = GraphHierarchy.fromTree {
        root = 0,
        children = fn 0 => [1, 2] | _ => [],
        nodeCluster = fn u => if u <= 1 then 1 else 2,
        clusterCount = 3,
        nodeCount = 3
      }
      val d =
        GV.withSizePt (340.0, 220.0) (
          GV.withClusters h (
            GV.withPorts {
              nodePorts = fn 0 => SOME {
                constraint = GraphPort.PortsFixedSide,
                ports = [{id = "out", side = GraphPort.PortSouth, order = 0, ratio = SOME 0.5,
                          borderOffsetPt = 0.0, localOffset = NONE, size = {width = 4.0, height = 4.0}}]
              } | _ => NONE,
              edgePorts = fn 0 => SOME {srcPort = SOME "out", dstPort = NONE, weight = 1.0, minLen = 1}
                           | _ => NONE
            } (
              GV.withNodeLabel (fn (_, s) => SOME s) (
                GV.withEdgeLabel (fn (_, s) => SOME s) (
                  GV.withLegend [
                    {label = "Key", color = Color.black, dash = [], isPatch = true,
                     marker = VizLegend.MarkerSquare, tagId = 0}
                  ] (GV.diagram g))))))
      val cg = GV.compile book d
      val vw = #view cg
      val pWorld = G.pt (25.0, 40.0)
      val pRound = (#screenToWorld vw) ((#worldToScreen vw) pWorld)
      val n0 = valOf (GG.findNode (#layout cg, 0))
      val p0 = valOf (GG.findPort (#layout cg, 0, "out"))
      val hitsN0 = GV.hitTestGraph (cg, #center n0, 2.0)
      val hitsP0 = GV.hitTestGraph (cg, #pos p0, 2.0)
      val regHits = GV.regionQuery (cg, #box n0)
      val allReg = GV.regionQuery (cg, {minX = 0.0, minY = 0.0, maxX = 340.0, maxY = 220.0})
    in
      check ("graph_view worldToScreen/screenToWorld round-trips within 1e-9",
        approx (1.0e~9, #x pRound, #x pWorld) andalso approx (1.0e~9, #y pRound, #y pWorld));
      check ("hitTestGraph detects HitNode / HitNodeLabel and HitPort",
        List.exists (fn GV.HitNode 0 => true | _ => false) hitsN0
        andalso List.exists (fn GV.HitPort {node = 0, port = "out"} => true | _ => false) hitsP0);
      check ("regionQuery detects targets in node box and full canvas including legend/edges/clusters",
        List.exists (fn GV.HitNode 0 => true | _ => false) regHits
        andalso List.exists (fn GV.HitEdge 0 => true | _ => false) allReg
        andalso List.exists (fn GV.HitCluster 1 => true | _ => false) allReg
        andalso List.exists (fn GV.HitEdgeLabel 0 => true | _ => false) allReg
        andalso List.exists (fn GV.HitLegendItem "Key" => true | _ => false) allReg)
    end

  fun testClusterCollapseWarmStartAndPinned () =
    let
      val book = FontBook.default ()
      val g = Graph.fromEdges Graph.Undirected {
        nodes = [0, 1, 2, 3, 4],
        edges = [(0, 1, ()), (1, 2, ()), (2, 0, ()), (2, 3, ()), (3, 4, ())]
      }
      val h = GraphHierarchy.fromTree {
        root = 0,
        children = fn 0 => [1, 2] | _ => [],
        nodeCluster = fn u => if u <= 2 then 1 else 2,
        clusterCount = 3,
        nodeCount = 5
      }
      (* Collapse cluster 1 ({0, 1, 2}) into a single proxy super-node -> 3 nodes total, 2 edges total. *)
      val dCollapsed =
        GV.withCollapsedClusters [1] (
          GV.withClusters h (GV.diagram g))
      val cgCol = GV.compile book dCollapsed
      val regCol = GV.regionQuery (cgCol, {minX = 0.0, minY = 0.0, maxX = 1000.0, maxY = 1000.0})

      (* Steppable GraphForce + warmStart + pinned *)
      val st0 = GraphForce.init GraphForce.defaultOptions g
      val st1 = GraphForce.stepN (st0, 15)
      val snap = GraphForce.snapshot st1
      val pinPos = G.pt (50.0, 60.0)
      val dPinned =
        GV.withSizePt (240.0, 180.0) (
          GV.withWarmStart snap (
            GV.withPinned [(0, pinPos)] (GV.diagram g)))
      val cgPin = GV.compile book dPinned
      val n0Pin = valOf (GG.findNode (#layout cgPin, 0))
      val mappedWorld = (#screenToWorld (#view cgPin)) (#center n0Pin)
    in
      check ("cluster collapse reduces {0,1,2} into one proxy super-node and elides internal edges",
        Vector.length (#nodes (#layout cgCol)) = 3
        andalso Vector.length (#edges (#layout cgCol)) = 2
        andalso List.exists (fn GV.HitCluster 1 => true | _ => false) regCol);
      check ("pinned node with warmStart stays anchored at its world coordinate",
        approx (1.0e~6, #x mappedWorld, #x pinPos)
        andalso approx (1.0e~6, #y mappedWorld, #y pinPos))
    end

  fun testExtractedPanelRegionQuery () =
    let
      val book = FontBook.default ()
      val d1 = GV.withSizePt (220.0, 160.0) (GV.chain () ["L0", "L1"])
      val d2 =
        GV.withSizePt (260.0, 160.0) (
          GV.withNodeLabel (fn (_, s) => SOME s) (
            GV.withEdgeLabel (fn (_, s) => SOME s) (
              GV.withLegend [
                {label = "Key2", color = Color.black, dash = [], isPatch = true,
                 marker = VizLegend.MarkerSquare, tagId = 0}
              ] (GV.chain "E0" ["R0", "R1"]))))
      val figComp = VizFigure.compile book (VizFigure.row 20.0 [
        VizFigure.single (GV.toPanel d1),
        VizFigure.single (GV.toPanel d2)
      ])
      val p2 = List.nth (GV.extractPanels figComp, 1)
      val n0 = valOf (GG.findNode (#layout p2, 0))
      val c0 = #center n0
      val tinyN0 : G.box = {
        minX = #x c0 - 1.0, minY = #y c0 - 1.0,
        maxX = #x c0 + 1.0, maxY = #y c0 + 1.0
      }
      val qN0 = GV.regionQuery (p2, tinyN0)
      val eLbl0Opt = Vector.find (fn lg : GG.label_geom =>
        case #owner lg of GG.LabelEdge 0 => true | _ => false) (#labels (#layout p2))
      val qEdgeLbl =
        case eLbl0Opt of
          SOME lg => GV.regionQuery (p2, #box lg)
        | NONE => []
      val qOutside = GV.regionQuery (p2, {minX = 5.0, minY = 5.0, maxX = 15.0, maxY = 15.0})
      val qAll = GV.regionQuery (p2, {
        minX = 200.0, minY = 0.0, maxX = 600.0, maxY = 200.0
      })
    in
      check ("extracted VizFigure.row panel regionQuery preserves tight shifted boxes",
        List.exists (fn GV.HitNode 0 => true | _ => false) qN0
        andalso not (List.exists (fn GV.HitLegendItem _ => true | _ => false) qN0)
        andalso not (List.exists (fn GV.HitNode 1 => true | _ => false) qN0)
        andalso List.exists (fn GV.HitEdgeLabel 0 => true | _ => false) qEdgeLbl
        andalso not (List.exists (fn GV.HitLegendItem _ => true | _ => false) qEdgeLbl)
        andalso List.null qOutside
        andalso List.exists (fn GV.HitLegendItem "Key2" => true | _ => false) qAll)
    end

  fun testHitTestAndRegionSanitization () =
    let
      val nan : real = 0.0 / 0.0
      val book = FontBook.default ()
      val cg = GV.compile book (GV.chain () ["A", "B"])
    in
      check ("hitTestGraph and regionQuery return empty on NaN inputs or negative tolerance",
        List.null (GV.hitTestGraph (cg, G.pt (nan, 0.0), 4.0))
        andalso List.null (GV.hitTestGraph (cg, G.pt (50.0, 50.0), ~1.0))
        andalso List.null (GV.regionQuery (cg, {minX = nan, minY = 0.0, maxX = 100.0, maxY = 100.0})))
    end

  val tests =
    Test.describe "graphviz/picking_incremental"
      [Test.it "view-picking-and-region-query" testViewPickingAndRegionQuery,
       Test.it "cluster-collapse-warmstart-pinned" testClusterCollapseWarmStartAndPinned,
       Test.it "extracted-panel-region-query" testExtractedPanelRegionQuery,
       Test.it "hit-test-and-region-sanitization" testHitTestAndRegionSanitization]
end

structure GraphVizPickingIncrementalTestsMain =
  Main (struct val name = "graphviz/picking_incremental" val tests = GraphVizPickingIncrementalTests.tests end)
val () = GraphVizPickingIncrementalTestsMain.main ()
