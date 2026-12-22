(* libraries: test/unit collections random color geom2d geom3d math/float font image draw viz graph graphviz *)
(* Unit tests for GraphViz3d: 3D FR, Stress Majorization, Multilevel, and
   Spherical layouts, BspExactVector / DepthSortPainter, rasterizeZBuffer,
   Billboard3d labels, Tagged3d picking, and VizFigure.toPanel3d composition. *)
structure GraphViz3dTests =
struct
  val check = Expect.that
  structure G2 = Geom2d
  structure G3 = Geom3d
  structure GV3 = GraphViz3d

  fun mkCube () =
    Graph.fromEdges Graph.Undirected {
      nodes = ["v0", "v1", "v2", "v3", "v4", "v5", "v6", "v7"],
      edges = [
        (0, 1, ()), (1, 2, ()), (2, 3, ()), (3, 0, ()),
        (4, 5, ()), (5, 6, ()), (6, 7, ()), (7, 4, ()),
        (0, 4, ()), (1, 5, ()), (2, 6, ()), (3, 7, ())
      ]
    }

  fun allFiniteLay3d (l : GraphGeom.layout3d) : bool =
    Vector.all (fn ng : GraphGeom.node_geom3d =>
      Real.isFinite (#x (#pos ng))
      andalso Real.isFinite (#y (#pos ng))
      andalso Real.isFinite (#z (#pos ng))
      andalso Real.isFinite (#radius ng)) (#nodes l)
    andalso Vector.all (fn eg : GraphGeom.edge_geom3d =>
      List.all (fn p : G3.point3 =>
        Real.isFinite (#x p) andalso Real.isFinite (#y p) andalso Real.isFinite (#z p)) (#points eg)) (#edges l)

  fun testAlgorithmsAndHsrModes () =
    let
      val book = FontBook.default ()
      val g = mkCube ()
      val emptyLay = GV3.layout3d (GV3.diagram3d (Graph.empty Graph.Undirected))
      val algs = [
        GV3.ForceFr3d,
        GV3.StressMajorization3d,
        GV3.Multilevel3d,
        GV3.Spherical3d
      ]
      val dBsp =
        GV3.withSizePt (240.0, 180.0) (
          GV3.withTitle "Cube 3D" (
            GV3.withHsr Draw3d.defaultHsr (
              GV3.withAlgorithm GV3.Spherical3d (
                GV3.withNodeLabel (fn (_, s) => SOME ("$" ^ s ^ "$")) (
                  GV3.diagram3d g)))))
      val dPainter = GV3.withHsr Draw3d.DepthSortPainter dBsp
      val scBsp = GV3.toDraw book dBsp
      val scPaint = GV3.toDraw book dPainter
      val zImg = GV3.toImage (book, {dpi = 72.0, supersample = 1}) dBsp
    in
      check ("empty 3D graph yields emptyLayout3d",
        Vector.length (#nodes emptyLay) = 0 andalso Vector.length (#edges emptyLay) = 0);
      check ("all 4 3D layout algorithms produce finite coordinates and expected counts",
        List.all (fn alg =>
          let
            val l = GV3.layout3d (GV3.withAlgorithm alg (GV3.diagram3d g))
          in
            Vector.length (#nodes l) = 8
            andalso Vector.length (#edges l) = 12
            andalso allFiniteLay3d l
          end) algs);
      check ("BspExactVector, DepthSortPainter, Billboard3d, and rasterizeZBuffer succeed",
        Real.== (#widthPt scBsp, 240.0)
        andalso Real.== (#heightPt scPaint, 180.0)
        andalso Image.width zImg = 240
        andalso Image.height zImg = 180)
    end

  fun testPickingAndVizFigurePanel () =
    let
      val book = FontBook.default ()
      val g = Graph.fromEdges Graph.Undirected {
        nodes = [0, 1, 2],
        edges = [(0, 1, ()), (1, 2, ()), (0, 2, ())]
      }
      val d3 = GV3.withSizePt (200.0, 160.0) (GV3.withAlgorithm GV3.Spherical3d (GV3.diagram3d g))
      val comp = GV3.compile book d3
      val n0 = Vector.sub (#nodes (#layout comp), 0)
      val vp = G3.viewProjMatrix (#camera (#scene3d comp))
      val projOpt = G3.projectPoint (vp, #viewBoxPt comp) (#pos n0)
      val hitOk =
        case projOpt of
          SOME (pt2d, _) =>
            let val hits = GV3.hitTest3d (comp, pt2d, 8.0)
            in List.exists (fn GV3.HitNode3d 0 => true | _ => false) hits end
        | NONE => false

      val fig = VizFigure.row 10.0 [
        VizFigure.single (GV3.toPanel3d d3),
        VizFigure.single (GV3.toPanel3d (GV3.withAlgorithm GV3.ForceFr3d d3))
      ]
      val fComp = VizFigure.compile book fig
      val extracted = GV3.extractPanels3d fComp
    in
      check ("Tagged3d picking identifies projected 3D node via hitTest3d", hitOk);
      check ("toPanel3d composes inside VizFigure.row and shifts viewBoxPt cleanly",
        Vector.length (#panels fComp) = 2
        andalso List.length extracted = 2
        andalso #minX (#viewBoxPt (List.nth (extracted, 1))) > #maxX (#viewBoxPt (List.nth (extracted, 0))))
    end

  val tests =
    Test.describe "graphviz/graph3d"
      [Test.it "algorithms-and-hsr-modes" testAlgorithmsAndHsrModes,
       Test.it "picking-and-vizfigure-panel" testPickingAndVizFigurePanel]
end

structure GraphViz3dTestsMain =
  Main (struct val name = "graphviz/graph3d" val tests = GraphViz3dTests.tests end)
val () = GraphViz3dTestsMain.main ()
