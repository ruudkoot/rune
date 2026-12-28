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

  fun testCameraSingularitiesCallbacksAndMultilevel () =
    let
      val nan : real = 0.0 / 0.0
      val posInf : real = 1.0 / 0.0
      val book = FontBook.default ()
      val g = mkCube ()
      val camPolarN : GV3.camera_config = {azimuthDeg = 0.0, elevationDeg = 90.0, distance = 4.2, fovYDeg = 42.0}
      val camPolarS : GV3.camera_config = {azimuthDeg = 45.0, elevationDeg = ~90.0, distance = 1.0e308, fovYDeg = 42.0}
      val camNan : GV3.camera_config = {azimuthDeg = nan, elevationDeg = nan, distance = posInf, fovYDeg = nan}
      val scPolarN = GV3.toDraw book (GV3.withCamera camPolarN (GV3.diagram3d g))
      val scPolarS = GV3.toDraw book (GV3.withCamera camPolarS (GV3.diagram3d g))
      val scNan = GV3.toDraw book (GV3.withCamera camNan (GV3.diagram3d g))

      val dBadCb =
        GV3.withNodeRadius (fn _ => nan) (
          GV3.withEdgeWidth (fn _ => posInf) (GV3.diagram3d g))
      val layBadCb = GV3.layout3d dBadCb
      val compBadCb = GV3.compile book dBadCb

      val g48 = Graph.fromEdges Graph.Undirected {
        nodes = List.tabulate (48, fn i => i),
        edges =
          List.tabulate (48, fn i => (i, (i + 1) mod 48, ()))
          @ List.tabulate (24, fn i => (i, (i + 24) mod 48, ()))
      }
      val layMl = GV3.layout3d (GV3.withIterations 60 (GV3.withAlgorithm GV3.Multilevel3d (GV3.diagram3d g48)))
      val p0 = #pos (Vector.sub (#nodes layMl, 0))
      val p24 = #pos (Vector.sub (#nodes layMl, 24))
      val spreadOk =
        Real.abs (#x p0 - #x p24) + Real.abs (#y p0 - #y p24) + Real.abs (#z p0 - #z p24) > 1.0e~4

      val negIterRejected =
        (ignore (GV3.layout3d (GV3.withIterations ~1 (GV3.diagram3d g))); false)
        handle GraphError.GraphError {code = GraphError.InvalidArgument, ...} => true
             | _ => false
      val hugeIterRejected =
        (ignore (GV3.layout3d (GV3.withIterations 100000 (GV3.diagram3d g))); false)
        handle GraphError.GraphError {code = GraphError.LimitExceeded, ...} => true
             | _ => false
    in
      check ("polar elevation +-90, huge 1e308 distance, and NaN camera fields project cleanly",
        Real.isFinite (#widthPt scPolarN)
        andalso Real.isFinite (#widthPt scPolarS)
        andalso Real.isFinite (#widthPt scNan));
      check ("NaN/Inf nodeRadius and edgeWidth callbacks are sanitized",
        allFiniteLay3d layBadCb
        andalso List.null (GV3.hitTest3d (compBadCb, G2.pt (nan, 0.0), 4.0))
        andalso List.null (GV3.hitTest3d (compBadCb, G2.pt (100.0, 100.0), ~1.0)));
      check ("Multilevel3d prolongs coarsening hierarchy cleanly on 48-node graph",
        Vector.length (#nodes layMl) = 48
        andalso Vector.length (#edges layMl) = 72
        andalso allFiniteLay3d layMl
        andalso spreadOk);
      check ("negative and excessive iterations raise InvalidArgument and LimitExceeded",
        negIterRejected andalso hugeIterRejected)
    end

  val tests =
    Test.describe "graphviz/graph3d"
      [Test.it "algorithms-and-hsr-modes" testAlgorithmsAndHsrModes,
       Test.it "picking-and-vizfigure-panel" testPickingAndVizFigurePanel,
       Test.it "camera-singularities-callbacks-and-multilevel" testCameraSingularitiesCallbacksAndMultilevel]
end

structure GraphViz3dTestsMain =
  Main (struct val name = "graphviz/graph3d" val tests = GraphViz3dTests.tests end)
val () = GraphViz3dTestsMain.main ()
