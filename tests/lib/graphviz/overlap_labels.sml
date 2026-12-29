(* libraries: test/unit collections random color geom2d geom3d math/float font image draw viz graph graphviz *)
(* Unit tests for GraphOverlap (VPSC, FTA, PRISM including n<3 & collinear
   degenerate cases, Noverlap, Spore compaction) and GraphLabel (internal/external
   LaTeX/record/port/edge/curved placement, LabelAdjust, GreedyProfit, Annealing). *)
structure GraphOverlapLabelsTests =
struct
  val check = Expect.that
  structure G = Geom2d
  structure GG = GraphGeom
  structure GOv = GraphOverlap
  structure GL = GraphLabel
  structure LM = LayoutMetrics

  fun mkNode (id, cx, cy, w, h, shp) : GG.node_geom = {
    node = id,
    box = {minX = cx - 0.5 * w, minY = cy - 0.5 * h, maxX = cx + 0.5 * w, maxY = cy + 0.5 * h},
    center = G.pt (cx, cy),
    shape = shp
  }

  fun allFiniteLay (lay : GG.layout) : bool =
    Vector.all (fn ng : GG.node_geom =>
      G.isFinitePoint (#center ng)
      andalso Real.isFinite (#minX (#box ng))
      andalso Real.isFinite (#maxY (#box ng))) (#nodes lay)

  fun testOverlapAlgorithms () =
    let
      val lay0 = GG.makeLayout {
        nodes = Vector.fromList [
          mkNode (0, 50.0, 50.0, 36.0, 24.0, GraphShape.Box),
          mkNode (1, 50.0, 50.0, 32.0, 22.0, GraphShape.Box),
          mkNode (2, 56.0, 54.0, 34.0, 24.0, GraphShape.Box),
          mkNode (3, 44.0, 58.0, 30.0, 20.0, GraphShape.Box),
          mkNode (4, 62.0, 46.0, 28.0, 22.0, GraphShape.Box),
          mkNode (5, 52.0, 66.0, 30.0, 18.0, GraphShape.Box)
        ],
        ports = Vector.fromList [
          {node = 0, port = "p0", side = GraphPort.PortEast, pos = G.pt (68.0, 50.0)}
        ],
        clusters = Vector.fromList [],
        edges = Vector.fromList [],
        labels = Vector.fromList []
      }
      val rVpsc = GOv.removeOverlapsWithResult (GOv.withAlgorithm GOv.OverlapVpsc GOv.defaultOptions) lay0
      val rFta = GOv.removeOverlapsWithResult (GOv.withAlgorithm GOv.OverlapFta GOv.defaultOptions) lay0
      val rPrism = GOv.removeOverlapsWithResult (GOv.withAlgorithm GOv.OverlapPrism GOv.defaultOptions) lay0
      val rNov = GOv.removeOverlapsWithResult (GOv.withAlgorithm GOv.OverlapNoverlap GOv.defaultOptions) lay0

      (* Spread layout for Spore compaction. *)
      val sparseLay = GG.makeLayout {
        nodes = Vector.fromList [
          mkNode (0, 0.0, 0.0, 24.0, 20.0, GraphShape.Box),
          mkNode (1, 200.0, 0.0, 24.0, 20.0, GraphShape.Box),
          mkNode (2, 0.0, 180.0, 24.0, 20.0, GraphShape.Box),
          mkNode (3, 200.0, 180.0, 24.0, 20.0, GraphShape.Box)
        ],
        ports = Vector.fromList [],
        clusters = Vector.fromList [],
        edges = Vector.fromList [],
        labels = Vector.fromList []
      }
      val rSpore = GOv.removeOverlapsWithResult (GOv.withAlgorithm GOv.CompactionSpore GOv.defaultOptions) sparseLay
    in
      check ("VPSC removes all overlaps cleanly",
        #initialOverlapArea rVpsc > 0.0
        andalso Real.== (#finalOverlapArea rVpsc, 0.0)
        andalso allFiniteLay (#layout rVpsc));
      check ("FTA removes all overlaps cleanly",
        Real.== (#finalOverlapArea rFta, 0.0) andalso allFiniteLay (#layout rFta));
      check ("PRISM removes all overlaps including coincident centers",
        Real.== (#finalOverlapArea rPrism, 0.0) andalso allFiniteLay (#layout rPrism));
      check ("Noverlap removes all overlaps cleanly",
        Real.== (#finalOverlapArea rNov, 0.0) andalso allFiniteLay (#layout rNov));
      check ("Spore compaction shrinks bounding area while remaining overlap-free",
        #areaRatio rSpore < 0.25 andalso Real.== (#finalOverlapArea rSpore, 0.0))
    end

  fun testPrismDegenerateInputs () =
    let
      val r0 = GOv.removeOverlapsWithResult (GOv.withAlgorithm GOv.OverlapPrism GOv.defaultOptions) GG.emptyLayout
      val lay1 = GG.makeLayout {
        nodes = Vector.fromList [mkNode (0, 10.0, 10.0, 20.0, 20.0, GraphShape.Box)],
        ports = Vector.fromList [], clusters = Vector.fromList [],
        edges = Vector.fromList [], labels = Vector.fromList []
      }
      val r1 = GOv.removeOverlapsWithResult (GOv.withAlgorithm GOv.OverlapPrism GOv.defaultOptions) lay1
      val lay2 = GG.makeLayout {
        nodes = Vector.fromList [
          mkNode (0, 10.0, 10.0, 30.0, 20.0, GraphShape.Box),
          mkNode (1, 14.0, 10.0, 30.0, 20.0, GraphShape.Box)
        ],
        ports = Vector.fromList [], clusters = Vector.fromList [],
        edges = Vector.fromList [], labels = Vector.fromList []
      }
      val r2 = GOv.removeOverlapsWithResult (GOv.withAlgorithm GOv.OverlapPrism GOv.defaultOptions) lay2
      val layCollinear = GG.makeLayout {
        nodes = Vector.fromList [
          mkNode (0, 0.0, 50.0, 28.0, 20.0, GraphShape.Box),
          mkNode (1, 8.0, 50.0, 28.0, 20.0, GraphShape.Box),
          mkNode (2, 16.0, 50.0, 28.0, 20.0, GraphShape.Box),
          mkNode (3, 24.0, 50.0, 28.0, 20.0, GraphShape.Box)
        ],
        ports = Vector.fromList [], clusters = Vector.fromList [],
        edges = Vector.fromList [], labels = Vector.fromList []
      }
      val rCol = GOv.removeOverlapsWithResult (GOv.withAlgorithm GOv.OverlapPrism GOv.defaultOptions) layCollinear
    in
      check ("PRISM handles n=0 and n=1 cleanly",
        Vector.length (#nodes (#layout r0)) = 0 andalso Vector.length (#nodes (#layout r1)) = 1);
      check ("PRISM handles n=2 overlapping boxes cleanly",
        Real.== (#finalOverlapArea r2, 0.0) andalso allFiniteLay (#layout r2));
      check ("PRISM handles strictly collinear n=4 overlapping boxes cleanly",
        Real.== (#finalOverlapArea rCol, 0.0) andalso allFiniteLay (#layout rCol))
    end

  fun testLabelPlacementSolversAndRendering () =
    let
      val book = FontBook.default ()
      val g = Graph.fromEdges Graph.Directed {
        nodes = [0, 1, 2, 3],
        edges = [(0, 1, ()), (1, 2, ()), (0, 3, ()), (2, 3, ())]
      }
      val lay0 = GG.makeLayout {
        nodes = Vector.fromList [
          mkNode (0, 40.0, 50.0, 56.0, 26.0, GraphShape.RoundedBox),
          mkNode (1, 180.0, 40.0, 56.0, 26.0, GraphShape.Record),
          mkNode (2, 320.0, 50.0, 56.0, 26.0, GraphShape.RoundedBox),
          mkNode (3, 180.0, 160.0, 48.0, 26.0, GraphShape.Diamond)
        ],
        ports = Vector.fromList [
          {node = 0, port = "out", side = GraphPort.PortEast, pos = G.pt (68.0, 50.0)},
          {node = 2, port = "in", side = GraphPort.PortWest, pos = G.pt (292.0, 50.0)}
        ],
        clusters = Vector.fromList [
          {cluster = 0, box = {minX = 0.0, minY = 0.0, maxX = 360.0, maxY = 200.0}, labelPos = NONE}
        ],
        edges = Vector.fromList [],
        labels = Vector.fromList []
      }
      val routed = GraphRoute.routeEdges (GraphRoute.withMode GraphRoute.RouteCurved GraphRoute.defaultOptions) (g, lay0)
      val baseOpts : GL.options = {
        solver = GL.LabelGreedyProfit,
        book = book,
        typeface = FontBook.latinModernPair,
        nodeFontSizePt = 9.0,
        edgeFontSizePt = 8.0,
        portFontSizePt = 7.0,
        clusterFontSizePt = 9.0,
        paddingPt = 4.0,
        edgeOffsetPt = 7.0,
        portOffsetPt = 5.0,
        maxWidthPt = NONE,
        seed = 0w99,
        maxIterations = 120,
        nodeLabel = fn 0 => SOME {text = "$S_0$", mode = GL.NodeLabelInternal}
                     | 1 => SOME {text = "{H|<p>x^2}", mode = GL.NodeLabelInternal}
                     | 2 => SOME {text = "Out", mode = GL.NodeLabelExternal (SOME GraphPort.CompassN)}
                     | 3 => SOME {text = "Target", mode = GL.NodeLabelExternal NONE}
                     | _ => NONE,
        edgeLabel = fn 0 => SOME {text = "curved label", pos = GL.EdgeLabelCurved}
                     | 1 => SOME {text = "$w_{12}$", pos = GL.EdgeLabelMidpoint}
                     | 2 => SOME {text = "tail", pos = GL.EdgeLabelTail}
                     | 3 => SOME {text = "head", pos = GL.EdgeLabelHead}
                     | _ => NONE,
        portLabel = fn (0, "out") => SOME "p_out"
                     | (2, "in") => SOME "p_in"
                     | _ => NONE,
        clusterLabel = fn 0 => SOME "Cluster 0" | _ => NONE,
        limits = GraphVizLimits.defaultLimits
      }
      val rGreedy = GL.placeLabelsWithResult baseOpts (g, routed)
      val rAdj = GL.placeLabelsWithResult (GL.withSolver GL.LabelAdjust baseOpts) (g, routed)
      val rSa = GL.placeLabelsWithResult (GL.withSolver GL.LabelAnnealing baseOpts) (g, routed)

      val curvedLbl = Vector.find (fn lg : GG.label_geom =>
        case #owner lg of GG.LabelEdge 0 => true | _ => false) (#labels (#layout rGreedy))
      val hasFollowPath =
        case curvedLbl of SOME lg => Option.isSome (#followPath lg) | NONE => false
      val renderedNodes = Vector.map (fn lg =>
        GL.renderLabel {
          book = book, typeface = FontBook.latinModernPair, fontSizePt = 8.5,
          paint = Draw.Solid Color.black, haloColor = SOME Color.white,
          haloWidthPt = 1.5, label = lg
        }) (#labels (#layout rGreedy))
      val allRenderedOk = Vector.all (fn nd =>
        case Draw.bounds nd of G.Box _ => true | G.EmptyBox => false) renderedNodes
    in
      check ("GreedyProfit places all 11 labels with 0 overlaps",
        #placedCount rGreedy = 11 andalso #overlapCount rGreedy = 0);
      check ("LabelAdjust places all 11 labels with 0 overlaps",
        #placedCount rAdj = 11 andalso #overlapCount rAdj = 0);
      check ("LabelAnnealing places all 11 labels with 0 overlaps",
        #placedCount rSa = 11 andalso #overlapCount rSa = 0);
      check ("curved edge label populates followPath and renders via DrawTextPath + halo",
        hasFollowPath andalso allRenderedOk)
    end

  fun testEdgeCasesSanitizationAndLimits () =
    let
      val nan : real = 0.0 / 0.0
      val posInf : real = 1.0 / 0.0
      val book = FontBook.default ()
      val zeroCoincLay = GG.makeLayout {
        nodes = Vector.fromList [
          mkNode (0, 0.0, 0.0, 0.0, 0.0, GraphShape.Box),
          mkNode (1, 0.0, 0.0, 0.0, 0.0, GraphShape.Box),
          mkNode (2, 0.0, 0.0, 0.0, 0.0, GraphShape.Box),
          mkNode (3, 0.0, 0.0, 0.0, 0.0, GraphShape.Box)
        ],
        ports = Vector.fromList [], clusters = Vector.fromList [],
        edges = Vector.fromList [], labels = Vector.fromList []
      }
      val allAlgs = [
        GOv.OverlapVpsc, GOv.OverlapFta, GOv.OverlapPrism,
        GOv.OverlapNoverlap, GOv.CompactionSpore
      ]
      val zeroOk = List.all (fn alg =>
        let val r = GOv.removeOverlapsWithResult (GOv.withAlgorithm alg GOv.defaultOptions) zeroCoincLay
        in Real.== (#finalOverlapArea r, 0.0) andalso allFiniteLay (#layout r) end) allAlgs

      val overlapLay = GG.makeLayout {
        nodes = Vector.fromList [
          mkNode (0, 20.0, 20.0, 30.0, 20.0, GraphShape.Box),
          mkNode (1, 24.0, 22.0, 30.0, 20.0, GraphShape.Box),
          mkNode (2, 28.0, 24.0, 30.0, 20.0, GraphShape.Box)
        ],
        ports = Vector.fromList [], clusters = Vector.fromList [],
        edges = Vector.fromList [], labels = Vector.fromList []
      }
      val zeroIterOk = List.all (fn alg =>
        let
          val opts : GOv.options = {
            algorithm = alg, paddingPt = 4.0, maxIterations = 0,
            preserveOrder = true, stepScale = 1.0,
            limits = GraphVizLimits.defaultLimits
          }
          val r = GOv.removeOverlapsWithResult opts overlapLay
        in
          #iterations r = 0 andalso allFiniteLay (#layout r)
        end) allAlgs

      val badLay = GG.makeLayout {
        nodes = Vector.fromList [
          {node = 0, box = {minX = nan, minY = 0.0, maxX = 20.0, maxY = 20.0},
           center = G.pt (nan, 10.0), shape = GraphShape.Box},
          {node = 1, box = {minX = 0.0, minY = posInf, maxX = 20.0, maxY = 20.0},
           center = G.pt (10.0, posInf), shape = GraphShape.Box},
          mkNode (2, 10.0, 10.0, 20.0, 20.0, GraphShape.Box)
        ],
        ports = Vector.fromList [], clusters = Vector.fromList [],
        edges = Vector.fromList [], labels = Vector.fromList []
      }
      val badVpsc = GOv.removeOverlapsWithResult (GOv.withAlgorithm GOv.OverlapVpsc GOv.defaultOptions) badLay
      val badPrism = GOv.removeOverlapsWithResult (GOv.withAlgorithm GOv.OverlapPrism GOv.defaultOptions) badLay

      val defLbl = GL.defaultOptions book
      fun mkLblOpts (mw, lim) : GL.options = {
        solver = #solver defLbl, book = book, typeface = #typeface defLbl,
        nodeFontSizePt = #nodeFontSizePt defLbl, edgeFontSizePt = #edgeFontSizePt defLbl,
        portFontSizePt = #portFontSizePt defLbl, clusterFontSizePt = #clusterFontSizePt defLbl,
        paddingPt = #paddingPt defLbl, edgeOffsetPt = #edgeOffsetPt defLbl,
        portOffsetPt = #portOffsetPt defLbl, maxWidthPt = mw,
        seed = #seed defLbl, maxIterations = #maxIterations defLbl,
        nodeLabel = #nodeLabel defLbl, edgeLabel = #edgeLabel defLbl,
        portLabel = #portLabel defLbl, clusterLabel = #clusterLabel defLbl,
        limits = lim
      }
      val badMaxWidth =
        (ignore (GL.resolveOverlaps (mkLblOpts (SOME ~5.0, GraphVizLimits.defaultLimits)) GG.emptyLayout); false)
        handle GraphError.GraphError {code = GraphError.InvalidArgument, ...} => true
             | _ => false
      val nanMaxWidth =
        (ignore (GL.resolveOverlaps (mkLblOpts (SOME nan, GraphVizLimits.defaultLimits)) GG.emptyLayout); false)
        handle GraphError.GraphError {code = GraphError.InvalidArgument, ...} => true
             | _ => false
      val tightLim : GraphVizLimits.limits = {
        maxNodes = 1, maxEdges = 10, maxDummyNodes = 10,
        maxQuadtreeDepth = 32, maxCrossings = 10, maxIterations = 10, minSoftening = 1.0e~4
      }
      val resolveLimitEnforced =
        (ignore (GL.resolveOverlaps (mkLblOpts (NONE, tightLim)) overlapLay); false)
        handle GraphError.GraphError {code = GraphError.LimitExceeded, ...} => true
             | _ => false

      val badLblLay = GG.makeLayout {
        nodes = Vector.fromList [], ports = Vector.fromList [],
        clusters = Vector.fromList [], edges = Vector.fromList [],
        labels = Vector.fromList [
          {owner = GG.LabelEdge 0, text = "nan",
           box = {minX = nan, minY = 0.0, maxX = 20.0, maxY = 12.0},
           anchor = G.pt (nan, 6.0), angleRad = nan, followPath = NONE},
          {owner = GG.LabelEdge 1, text = "ok",
           box = {minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 12.0},
           anchor = G.pt (10.0, 6.0), angleRad = 0.0, followPath = NONE}
        ]
      }
      val resolvedBadLbl = GL.resolveOverlaps (GL.withSolver GL.LabelAdjust defLbl) badLblLay
      val badLblAllFinite = Vector.all (fn lg : GG.label_geom =>
        Real.isFinite (#minX (#box lg)) andalso Real.isFinite (#maxY (#box lg))
        andalso Real.isFinite (#angleRad lg)) (#labels resolvedBadLbl)
      val renderedBad = GL.renderLabel {
        book = book, typeface = FontBook.latinModernPair, fontSizePt = nan,
        paint = Draw.Solid Color.black, haloColor = SOME Color.white,
        haloWidthPt = nan,
        label = {owner = GG.LabelNode 0, text = "safe",
                 box = {minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 10.0},
                 anchor = G.pt (10.0, 5.0), angleRad = nan, followPath = NONE}
      }
      val renderBadOk = case Draw.bounds renderedBad of G.Box _ => true | G.EmptyBox => false
    in
      check ("zero-size coincident boxes succeed cleanly across all 5 overlap algorithms", zeroOk);
      check ("maxIterations = 0 is respected without forced extra iterations across all 5 algorithms", zeroIterOk);
      check ("non-finite node boxes are sanitized cleanly by VPSC and PRISM",
        allFiniteLay (#layout badVpsc) andalso allFiniteLay (#layout badPrism));
      check ("GraphLabel validates maxWidthPt and enforces limits in resolveOverlaps",
        badMaxWidth andalso nanMaxWidth andalso resolveLimitEnforced);
      check ("GraphLabel sanitizes non-finite label boxes, angles, and halo/font sizes",
        badLblAllFinite andalso renderBadOk)
    end

  val tests =
    Test.describe "graphviz/overlap-labels"
      [Test.it "overlap-algorithms" testOverlapAlgorithms,
       Test.it "prism-degenerate-inputs" testPrismDegenerateInputs,
       Test.it "label-placement-solvers-and-rendering" testLabelPlacementSolversAndRendering,
       Test.it "edge-cases-sanitization-and-limits" testEdgeCasesSanitizationAndLimits]
end

structure GraphOverlapLabelsTestsMain =
  Main (struct val name = "graphviz/overlap-labels" val tests = GraphOverlapLabelsTests.tests end)
val () = GraphOverlapLabelsTestsMain.main ()
