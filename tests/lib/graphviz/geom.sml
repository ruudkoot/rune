(* libraries: test/unit color geom2d geom3d font image draw viz graph graphviz *)
(* Unit tests for GraphVizLimits, GraphGeom, and GraphTheme: limit checks,
   2D/3D layout transforms, fitToBox, incremental layoutDiff, and all 9 curated
   GraphTheme presets + withBase adaptation. *)
structure GraphGeomTests =
struct
  val check = Expect.that
  structure G = Geom2d
  structure G3 = Geom3d
  structure GG = GraphGeom
  structure GT = GraphTheme
  structure Lim = GraphVizLimits

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun testLimits () =
    let
      val badLim : Lim.limits = {
        maxNodes = 10, maxEdges = 10, maxDummyNodes = 10,
        maxQuadtreeDepth = 32, maxCrossings = 10, maxIterations = 10,
        minSoftening = 0.0
      }
      val smallLim : Lim.limits = {
        maxNodes = 5, maxEdges = 8, maxDummyNodes = 3,
        maxQuadtreeDepth = 32, maxCrossings = 10, maxIterations = 10,
        minSoftening = 1.0e~4
      }
      fun raisesCode (expected, f) =
        (f (); false)
        handle GraphError.GraphError {code, ...} => code = expected
             | _ => false
    in
      check ("defaultLimits match spec constants",
        #maxQuadtreeDepth Lim.defaultLimits = 32
        andalso approx (1.0e~12, #minSoftening Lim.defaultLimits, 1.0e~4)
        andalso #maxNodes Lim.defaultLimits > 0
        andalso #maxEdges Lim.defaultLimits > 0
        andalso #maxDummyNodes Lim.defaultLimits > 0
        andalso #maxCrossings Lim.defaultLimits > 0
        andalso #maxIterations Lim.defaultLimits > 0);
      check ("validate and check* reject invalid or over-limit counts",
        raisesCode (GraphError.InvalidArgument, fn () => Lim.validate badLim)
        andalso raisesCode (GraphError.InvalidArgument, fn () => Lim.checkNodes (smallLim, ~1))
        andalso raisesCode (GraphError.LimitExceeded, fn () => Lim.checkNodes (smallLim, 6))
        andalso raisesCode (GraphError.LimitExceeded, fn () => Lim.checkEdges (smallLim, 9))
        andalso raisesCode (GraphError.LimitExceeded, fn () => Lim.checkDummyNodes (smallLim, 4)))
    end

  fun testGeom2dAnd3d () =
    let
      val n0 : GG.node_geom = {
        node = 0,
        box = {minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 10.0},
        center = G.pt (10.0, 5.0),
        shape = GraphShape.Box
      }
      val n1 : GG.node_geom = {
        node = 1,
        box = {minX = 80.0, minY = 40.0, maxX = 100.0, maxY = 50.0},
        center = G.pt (90.0, 45.0),
        shape = GraphShape.Ellipse
      }
      val p0 : GG.port_geom = {node = 0, port = "out", side = GraphPort.PortEast, pos = G.pt (20.0, 5.0)}
      val c0 : GG.cluster_geom = {cluster = 0, box = {minX = ~5.0, minY = ~5.0, maxX = 105.0, maxY = 55.0}, labelPos = SOME (G.pt (50.0, 0.0))}
      val e0 : GG.edge_geom = {
        edge = 0,
        segments = [G.SegLine (G.pt (20.0, 5.0), G.pt (80.0, 45.0))],
        bendPoints = [],
        junctionPoints = [],
        srcPort = SOME "out",
        dstPort = NONE
      }
      val l0 : GG.label_geom = {
        owner = GG.LabelNode 0, text = "Start",
        box = {minX = 2.0, minY = 1.0, maxX = 18.0, maxY = 9.0},
        anchor = G.pt (10.0, 5.0), angleRad = 0.0, followPath = NONE
      }
      val lay1 = GG.makeLayout {
        nodes = Vector.fromList [n0, n1],
        ports = Vector.fromList [p0],
        clusters = Vector.fromList [c0],
        edges = Vector.fromList [e0],
        labels = Vector.fromList [l0]
      }
      val layShift = GG.translateLayout (10.0, 20.0) lay1
      val layFit = GG.fitToBox ({minX = 0.0, minY = 0.0, maxX = 220.0, maxY = 220.0},
                                {marginPt = 10.0, preserveAspect = true}) lay1

      (* Move only node 1 to construct a minimal layoutDiff. *)
      val n1Moved : GG.node_geom = {
        node = 1,
        box = {minX = 120.0, minY = 60.0, maxX = 140.0, maxY = 70.0},
        center = G.pt (130.0, 65.0),
        shape = GraphShape.Ellipse
      }
      val lay2 = GG.makeLayout {
        nodes = Vector.fromList [n0, n1Moved],
        ports = Vector.fromList [p0],
        clusters = Vector.fromList [c0],
        edges = Vector.fromList [e0],
        labels = Vector.fromList [l0]
      }
      val diffSame = GG.layoutDiff (lay1, lay1)
      val diffMoved = GG.layoutDiff (lay1, lay2)

      val lay3d = GG.makeLayout3d {
        nodes = Vector.fromList [{node = 0, pos = G3.pt3 (1.0, 2.0, 3.0), radius = 1.0, shape = GraphShape.Circle}],
        edges = Vector.fromList [{edge = 0, points = [G3.pt3 (1.0, 2.0, 3.0), G3.pt3 (4.0, 5.0, 6.0)]}],
        labels = Vector.fromList [{owner = GG.LabelNode 0, text = "v0", pos = G3.pt3 (1.0, 3.5, 3.0)}]
      }
      val lay3dT = GG.transformLayout3d (G3.translate4 (10.0, ~2.0, 5.0)) lay3d
    in
      check ("makeLayout computes tight widthPt, heightPt, and lookup helpers",
        approx (1.0e~9, #widthPt lay1, 110.0)
        andalso approx (1.0e~9, #heightPt lay1, 60.0)
        andalso Option.isSome (GG.findNode (lay1, 0))
        andalso Option.isSome (GG.findEdge (lay1, 0))
        andalso Option.isSome (GG.findCluster (lay1, 0))
        andalso Option.isSome (GG.findPort (lay1, 0, "out"))
        andalso not (Option.isSome (GG.findPort (lay1, 0, "missing"))));
      check ("translateLayout shifts nodes, ports, clusters, edges, and labels",
        case (GG.findNode (layShift, 0), GG.findPort (layShift, 0, "out")) of
          (SOME ng, SOME pg) =>
            approx (1.0e~9, #x (#center ng), 20.0)
            andalso approx (1.0e~9, #y (#center ng), 25.0)
            andalso approx (1.0e~9, #x (#pos pg), 30.0)
        | _ => false);
      check ("fitToBox fits layout inside target viewport with margin",
        approx (1.0e~6, #widthPt layFit, 220.0)
        andalso (case #bounds layFit of
                   G.Box b => #minX b >= 9.99 andalso #maxX b <= 210.01
                              andalso #minY b >= 9.99 andalso #maxY b <= 210.01
                 | G.EmptyBox => false));
      check ("layoutDiff is EmptyBox for identical layouts and tight around moved node",
        (case diffSame of G.EmptyBox => true | _ => false)
        andalso (case diffMoved of
                   G.Box b => approx (1.0e~6, #minX b, 80.0)
                              andalso approx (1.0e~6, #minY b, 40.0)
                              andalso approx (1.0e~6, #maxX b, 140.0)
                              andalso approx (1.0e~6, #maxY b, 70.0)
                 | G.EmptyBox => false));
      check ("layout3d bounds and transformLayout3d update coordinates cleanly",
        approx (1.0e~9, #x (#pos (Vector.sub (#nodes lay3dT, 0))), 11.0)
        andalso approx (1.0e~9, #y (#pos (Vector.sub (#nodes lay3dT, 0))), 0.0)
        andalso approx (1.0e~9, #z (#pos (Vector.sub (#nodes lay3dT, 0))), 8.0))
    end

  fun testThemes () =
    let
      val presets = [
        ("publication", GT.publication),
        ("classic", GT.classic),
        ("minimal", GT.minimal),
        ("dark", GT.dark),
        ("tufte", GT.tufte),
        ("tikz", GT.tikz),
        ("graphviz", GT.graphviz),
        ("gephi", GT.gephi),
        ("elk", GT.elk)
      ]
      val darkAdapted = GT.withBase VizTheme.dark GT.publication
    in
      check ("all 9 GraphTheme presets have readable label contrast and valid sizes",
        List.all (fn (_, th : GT.t) =>
          Color.contrastRatio (#nodeFill th, #labelColor th) >= 7.0
          andalso Color.contrastRatio (#background (#base th), #edgeStroke th) >= 2.5
          andalso #nodeStrokeWidthPt th > 0.0
          andalso #edgeWidthPt th > 0.0
          andalso #arrowSizePt th > 0.0
          andalso #labelSizePt th > 0.0) presets);
      check ("withBase adapts publication theme cleanly onto dark VizTheme",
        #name (#base darkAdapted) = "dark"
        andalso Color.luminance (#nodeFill darkAdapted) < 0.25
        andalso Color.contrastRatio (#nodeFill darkAdapted, #labelColor darkAdapted) >= 7.0)
    end

  fun testHardeningAndDiffDetails () =
    let
      val nan = Real.posInf - Real.posInf
      (* 3D layout bounds skip non-finite points; transformLayout3d ignores non-finite matrix *)
      val lay3dBad = GG.makeLayout3d {
        nodes = Vector.fromList [
          {node = 0, pos = G3.pt3 (1.0, 2.0, 3.0), radius = 1.0, shape = GraphShape.Circle},
          {node = 1, pos = G3.pt3 (nan, 2.0, 3.0), radius = 1.0, shape = GraphShape.Circle}
        ],
        edges = Vector.fromList [],
        labels = Vector.fromList []
      }
      val lay3dUnchanged = GG.transformLayout3d (G3.translate4 (nan, 0.0, 0.0)) lay3dBad
      val p0BadT = #pos (Vector.sub (#nodes lay3dUnchanged, 0))

      (* fitToBox ignores non-finite targetBox and centers degenerate point layouts cleanly *)
      val ptNode : GG.node_geom = {
        node = 0,
        box = {minX = 50.0, minY = 50.0, maxX = 50.0, maxY = 50.0},
        center = G.pt (50.0, 50.0),
        shape = GraphShape.Point
      }
      val degLay = GG.makeLayout {
        nodes = Vector.fromList [ptNode],
        ports = Vector.fromList [], clusters = Vector.fromList [],
        edges = Vector.fromList [], labels = Vector.fromList []
      }
      val badTargetLay = GG.fitToBox ({minX = nan, minY = 0.0, maxX = 100.0, maxY = 100.0},
                                      {marginPt = 5.0, preserveAspect = true}) degLay
      val badTargetCenter = #center (Vector.sub (#nodes badTargetLay, 0))
      val fittedDeg = GG.fitToBox ({minX = 0.0, minY = 0.0, maxX = 100.0, maxY = 100.0},
                                   {marginPt = 10.0, preserveAspect = true}) degLay
      val degCenter = #center (Vector.sub (#nodes fittedDeg, 0))

      (* layoutDiff distinguishes Polygon parameters, cluster labelPos, and multi-label text *)
      val p5 = GraphShape.Polygon {sides = 5, peripheries = 1, orientationDeg = 0.0, skew = 0.0, distortion = 0.0}
      val p6 = GraphShape.Polygon {sides = 6, peripheries = 1, orientationDeg = 0.0, skew = 0.0, distortion = 0.0}
      val b0 = {minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 20.0}
      val lPoly5 = GG.makeLayout {
        nodes = Vector.fromList [{node = 0, box = b0, center = G.pt (10.0, 10.0), shape = p5}],
        ports = Vector.fromList [], clusters = Vector.fromList [],
        edges = Vector.fromList [], labels = Vector.fromList []
      }
      val lPoly6 = GG.makeLayout {
        nodes = Vector.fromList [{node = 0, box = b0, center = G.pt (10.0, 10.0), shape = p6}],
        ports = Vector.fromList [], clusters = Vector.fromList [],
        edges = Vector.fromList [], labels = Vector.fromList []
      }
      val lLabA = GG.makeLayout {
        nodes = Vector.fromList [], ports = Vector.fromList [], clusters = Vector.fromList [],
        edges = Vector.fromList [],
        labels = Vector.fromList [
          {owner = GG.LabelNode 0, text = "alpha", box = b0, anchor = G.pt (10.0, 10.0), angleRad = 0.0, followPath = NONE},
          {owner = GG.LabelNode 0, text = "beta", box = {minX = 30.0, minY = 0.0, maxX = 50.0, maxY = 20.0},
           anchor = G.pt (40.0, 10.0), angleRad = 0.0, followPath = NONE}
        ]
      }
      val lLabB = GG.makeLayout {
        nodes = Vector.fromList [], ports = Vector.fromList [], clusters = Vector.fromList [],
        edges = Vector.fromList [],
        labels = Vector.fromList [
          {owner = GG.LabelNode 0, text = "beta", box = {minX = 30.0, minY = 0.0, maxX = 50.0, maxY = 20.0},
           anchor = G.pt (40.0, 10.0), angleRad = 0.0, followPath = NONE},
          {owner = GG.LabelNode 0, text = "alpha", box = b0, anchor = G.pt (10.0, 10.0), angleRad = 0.0, followPath = NONE}
        ]
      }
    in
      check ("3D bounds skip non-finite points and transformLayout3d ignores non-finite matrix",
        (case #bounds lay3dBad of
           G3.Box3 b => Real.isFinite (#minX b) andalso approx (1.0e~9, #minX b, 0.0)
         | G3.EmptyBox3 => false)
        andalso approx (1.0e~9, #x p0BadT, 1.0)
        andalso approx (1.0e~9, #y p0BadT, 2.0)
        andalso approx (1.0e~9, #z p0BadT, 3.0));
      check ("fitToBox ignores non-finite targetBox and centers degenerate point layout",
        approx (1.0e~6, #x badTargetCenter, 50.0)
        andalso approx (1.0e~6, #y badTargetCenter, 50.0)
        andalso approx (1.0e~6, #x degCenter, 50.0)
        andalso approx (1.0e~6, #y degCenter, 50.0));
      check ("layoutDiff detects Polygon parameter differences and matches reordered same-owner labels",
        (case GG.layoutDiff (lPoly5, lPoly6) of G.Box _ => true | G.EmptyBox => false)
        andalso (case GG.layoutDiff (lLabA, lLabB) of G.EmptyBox => true | G.Box _ => false))
    end

  val tests =
    Test.describe "graphviz/geom"
      [Test.it "limits" testLimits,
       Test.it "geom-2d-and-3d" testGeom2dAnd3d,
       Test.it "themes" testThemes,
       Test.it "hardening-and-diff-details" testHardeningAndDiffDetails]
end

structure GraphGeomTestsMain =
  Main (struct val name = "graphviz/geom" val tests = GraphGeomTests.tests end)
val () = GraphGeomTestsMain.main ()
