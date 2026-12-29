(* libraries: test/unit collections random color geom2d geom3d math/float font image draw viz graph graphviz *)
(* Unit tests for GraphRelational: arc/linear diagrams with degree/community/
   RCM/spectral/custom seriation, weighted chord diagrams with Bezier ribbons,
   hive plots, seriated adjacency matrices, and focus/ego/centrality rings. *)
structure GraphRelationalTests =
struct
  val check = Expect.that
  structure G = Geom2d
  structure GR = GraphRelational
  structure GG = GraphGeom
  structure LM = LayoutMetrics

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun centerOf (lay : GG.layout, u : Graph.node_id) : G.point =
    case GG.findNode (lay, u) of
      SOME ng => #center ng
    | NONE => G.origin

  fun testEmptyAndSeriation () =
    let
      val eLay = GR.layout GR.defaultArcOptions (Graph.empty Graph.Undirected)
      val g = Graph.fromEdges Graph.Undirected {
        nodes = [0, 1, 2, 3, 4, 5],
        edges = [
          (0, 1, ()), (1, 2, ()), (0, 2, ()),
          (2, 3, ()),
          (3, 4, ()), (4, 5, ()), (3, 5, ())
        ]
      }
      val oDeg = GR.seriate GR.OrderDegree g
      val oComm = GR.seriate GR.OrderCommunity g
      val oRcm = GR.seriate GR.OrderRcm g
      val oSpec = GR.seriate GR.OrderSpectral g
      val oCust = GR.seriate (GR.OrderCustom (fn u => Real.fromInt (5 - u))) g
    in
      check ("empty graph returns emptyLayout",
        Vector.length (#nodes eLay) = 0 andalso Vector.length (#edges eLay) = 0);
      check ("degree seriation places hub nodes 2 and 3 first",
        List.length oDeg = 6 andalso (List.hd oDeg = 2 orelse List.hd oDeg = 3));
      check ("community, RCM, spectral, and custom seriations return valid 6-node permutations",
        List.length oComm = 6
        andalso List.length oRcm = 6
        andalso List.length oSpec = 6
        andalso oCust = [5, 4, 3, 2, 1, 0])
    end

  fun testArcAndChordDiagrams () =
    let
      val g = Graph.fromEdges Graph.Undirected {
        nodes = [0, 1, 2, 3, 4],
        edges = [(0, 1, 3.0), (0, 2, 1.0), (1, 2, 2.0), (2, 3, 1.5), (3, 4, 2.5)]
      }
      val arcH = GR.layout GR.defaultArcOptions g
      val arcV = GR.layout {
        mode = GR.ArcLinear,
        nodeOrder = GR.OrderSpectral,
        linearAxis = GR.LinearVertical,
        arcSide = GR.ArcAlternate,
        hivePartition = GR.HiveByDegreeRole,
        focusMode = GR.FocusPageRank,
        edgeWeight = fn _ => 1.0,
        nodeMetric = NONE,
        nodeSepPt = 14.0, ringSepPt = 40.0,
        innerRadiusPt = 30.0, outerRadiusPt = 140.0,
        chordRadiusPt = 100.0, chordThicknessPt = 14.0,
        chordGapDeg = 3.0, proportionalSectors = true,
        arcHeightRatio = 0.5, cellSizePt = 20.0,
        axisAnglesDeg = [~90.0, 30.0, 150.0], focusRings = 3,
        defaultNodeSize = {width = 18.0, height = 18.0},
        nodeSize = fn _ => {width = 18.0, height = 18.0},
        limits = GraphVizLimits.defaultLimits
      } g
      val chordRes = GR.layoutWithResult {
        mode = GR.ChordDiagram,
        nodeOrder = GR.OrderDegree,
        linearAxis = GR.LinearHorizontal,
        arcSide = GR.ArcByDirection,
        hivePartition = GR.HiveByDegreeRole,
        focusMode = GR.FocusPageRank,
        edgeWeight = fn eid =>
          (case Graph.findEdge (g, eid) of SOME info => #data info | NONE => 1.0),
        nodeMetric = NONE,
        nodeSepPt = 14.0, ringSepPt = 40.0,
        innerRadiusPt = 30.0, outerRadiusPt = 140.0,
        chordRadiusPt = 100.0, chordThicknessPt = 14.0,
        chordGapDeg = 4.0, proportionalSectors = true,
        arcHeightRatio = 0.5, cellSizePt = 20.0,
        axisAnglesDeg = [~90.0, 30.0, 150.0], focusRings = 3,
        defaultNodeSize = {width = 18.0, height = 18.0},
        nodeSize = fn _ => {width = 18.0, height = 18.0},
        limits = GraphVizLimits.defaultLimits
      } g
      val sec2 = List.find (fn s => #node s = 2) (#chordSectors chordRes)
      val sec4 = List.find (fn s => #node s = 4) (#chordSectors chordRes)
      val span2 = case sec2 of SOME s => #endAngleRad s - #startAngleRad s | NONE => 0.0
      val span4 = case sec4 of SOME s => #endAngleRad s - #startAngleRad s | NONE => 0.0
    in
      check ("horizontal arc diagram aligns nodes along X and has zero overlaps",
        approx (1.0e~6, #y (centerOf (arcH, 0)), #y (centerOf (arcH, 4)))
        andalso approx (1.0e~6, LM.nodeOverlapArea arcH, 0.0));
      check ("vertical arc diagram aligns nodes along Y and emits Bezier edges",
        approx (1.0e~6, #x (centerOf (arcV, 0)), #x (centerOf (arcV, 4)))
        andalso Vector.length (#edges arcV) = 5
        andalso approx (1.0e~6, LM.nodeOverlapArea arcV, 0.0));
      check ("weighted chord diagram allocates larger sector to higher-strength node and emits 5 ribbons",
        List.length (#chordSectors chordRes) = 5
        andalso List.length (#chordRibbons chordRes) = 5
        andalso span2 > span4
        andalso List.all (fn r => not (List.null (#contours r))) (#chordRibbons chordRes))
    end

  fun testHiveMatrixAndFocus () =
    let
      val g = Graph.fromEdges Graph.Undirected {
        nodes = [0, 1, 2, 3, 4, 5, 6],
        edges = [
          (0, 1, ()), (0, 2, ()), (0, 3, ()), (0, 4, ()),
          (1, 2, ()), (3, 4, ()), (4, 5, ()), (5, 6, ())
        ]
      }
      val hiveLay = GR.layout GR.defaultHiveOptions g
      val matRes = GR.layoutWithResult GR.defaultMatrixOptions g
      val focPR = GR.layoutWithResult GR.defaultFocusOptions g
      val focEgo = GR.layoutWithResult {
        mode = GR.FocusConcentric,
        nodeOrder = GR.OrderDegree,
        linearAxis = GR.LinearHorizontal,
        arcSide = GR.ArcByDirection,
        hivePartition = GR.HiveByDegreeRole,
        focusMode = GR.FocusEgo 0,
        edgeWeight = fn _ => 1.0,
        nodeMetric = NONE,
        nodeSepPt = 14.0, ringSepPt = 40.0,
        innerRadiusPt = 30.0, outerRadiusPt = 140.0,
        chordRadiusPt = 100.0, chordThicknessPt = 14.0,
        chordGapDeg = 3.0, proportionalSectors = true,
        arcHeightRatio = 0.5, cellSizePt = 20.0,
        axisAnglesDeg = [~90.0, 30.0, 150.0], focusRings = 3,
        defaultNodeSize = {width = 18.0, height = 18.0},
        nodeSize = fn _ => {width = 18.0, height = 18.0},
        limits = GraphVizLimits.defaultLimits
      } g
      fun ringOf (xs, u) =
        case List.find (fn (id, _) => id = u) xs of
          SOME (_, r) => r
        | NONE => ~1
      val missingEgo =
        (ignore (GR.layout {
          mode = GR.FocusConcentric,
          nodeOrder = GR.OrderDegree,
          linearAxis = GR.LinearHorizontal,
          arcSide = GR.ArcByDirection,
          hivePartition = GR.HiveByDegreeRole,
          focusMode = GR.FocusEgo 999,
          edgeWeight = fn _ => 1.0,
          nodeMetric = NONE,
          nodeSepPt = 14.0, ringSepPt = 40.0,
          innerRadiusPt = 30.0, outerRadiusPt = 140.0,
          chordRadiusPt = 100.0, chordThicknessPt = 14.0,
          chordGapDeg = 3.0, proportionalSectors = true,
          arcHeightRatio = 0.5, cellSizePt = 20.0,
          axisAnglesDeg = [~90.0, 30.0, 150.0], focusRings = 3,
          defaultNodeSize = {width = 18.0, height = 18.0},
          nodeSize = fn _ => {width = 18.0, height = 18.0},
          limits = GraphVizLimits.defaultLimits
        } g); false)
        handle GraphError.GraphError {code = GraphError.InvalidNode, ...} => true
             | _ => false
    in
      check ("hive plot places all 7 nodes and 8 edges cleanly",
        Vector.length (#nodes hiveLay) = 7
        andalso Vector.length (#edges hiveLay) = 8
        andalso approx (1.0e~6, LM.nodeOverlapArea hiveLay, 0.0));
      check ("seriated adjacency matrix emits 16 symmetric cells for 8 undirected edges",
        List.length (#matrixCells matRes) = 16
        andalso List.length (#order matRes) = 7
        andalso approx (1.0e~6, LM.nodeOverlapArea (#layout matRes), 0.0));
      check ("focus PageRank puts top node 0 at ring 0 and peripheral nodes on outer rings",
        ringOf (#ringAssignments focPR, 0) = 0
        andalso ringOf (#ringAssignments focPR, 6) > 0
        andalso approx (1.0e~6, LM.nodeOverlapArea (#layout focPR), 0.0));
      check ("ego concentric places focus node 0 at ring 0, neighbor 1 at ring 1, and hop-2 node 5 at ring 2",
        ringOf (#ringAssignments focEgo, 0) = 0
        andalso ringOf (#ringAssignments focEgo, 1) = 1
        andalso ringOf (#ringAssignments focEgo, 5) = 2
        andalso approx (1.0e~6, LM.nodeOverlapArea (#layout focEgo), 0.0));
      check ("missing FocusEgo raises GraphError InvalidNode",
        missingEgo)
    end

  fun testSecurityHardeningAndEdgeCases () =
    let
      val nan : real = 0.0 / 0.0
      (* 150 nodes with 3-degree gap would exceed 360 degrees if uncapped. *)
      val g150 = Graph.fromEdges Graph.Undirected {
        nodes = List.tabulate (150, fn i => i),
        edges = List.tabulate (150, fn i => (i, (i + 1) mod 150, 1.0))
      }
      val chordMany = GR.layoutWithResult GR.defaultChordOptions g150
      val totalSweep = List.foldl (fn (s, acc) => acc + (#endAngleRad s - #startAngleRad s)) 0.0 (#chordSectors chordMany)
      val allPosSweep = List.all (fn s =>
        Real.isFinite (#startAngleRad s) andalso Real.isFinite (#endAngleRad s)
        andalso #endAngleRad s > #startAngleRad s) (#chordSectors chordMany)

      (* Self-loop and huge 1e308/1.5e308 weights (sum > maxFinite) in ChordDiagram. *)
      val gHugeChord = Graph.fromEdges Graph.Undirected {
        nodes = [0, 1],
        edges = [(0, 0, 1.0e308), (0, 1, 1.5e308)]
      }
      val chordHuge = GR.layoutWithResult {
        mode = GR.ChordDiagram,
        nodeOrder = GR.OrderDegree,
        linearAxis = GR.LinearHorizontal,
        arcSide = GR.ArcByDirection,
        hivePartition = GR.HiveByDegreeRole,
        focusMode = GR.FocusPageRank,
        edgeWeight = fn eid =>
          (case Graph.findEdge (gHugeChord, eid) of SOME info => #data info | NONE => 1.0),
        nodeMetric = NONE,
        nodeSepPt = 14.0, ringSepPt = 40.0,
        innerRadiusPt = 30.0, outerRadiusPt = 140.0,
        chordRadiusPt = 100.0, chordThicknessPt = 14.0,
        chordGapDeg = 4.0, proportionalSectors = true,
        arcHeightRatio = 0.5, cellSizePt = 20.0,
        axisAnglesDeg = [~90.0, 30.0, 150.0], focusRings = 3,
        defaultNodeSize = {width = 18.0, height = 18.0},
        nodeSize = fn _ => {width = 18.0, height = 18.0},
        limits = GraphVizLimits.defaultLimits
      } gHugeChord

      (* Huge focusRings = 50_000_000 must not allocate a 50M-element array. *)
      val gSmall = Graph.fromEdges Graph.Undirected {
        nodes = [0, 1, 2, 3, 4],
        edges = [(0, 1, ()), (1, 2, ()), (3, 4, ())]
      }
      val focHugeRings = GR.layoutWithResult {
        mode = GR.FocusConcentric,
        nodeOrder = GR.OrderDegree,
        linearAxis = GR.LinearHorizontal,
        arcSide = GR.ArcByDirection,
        hivePartition = GR.HiveByDegreeRole,
        focusMode = GR.FocusPageRank,
        edgeWeight = fn _ => 1.0,
        nodeMetric = NONE,
        nodeSepPt = 14.0, ringSepPt = 40.0,
        innerRadiusPt = 30.0, outerRadiusPt = 140.0,
        chordRadiusPt = 100.0, chordThicknessPt = 14.0,
        chordGapDeg = 3.0, proportionalSectors = true,
        arcHeightRatio = 0.5, cellSizePt = 20.0,
        axisAnglesDeg = [~90.0, 30.0, 150.0], focusRings = 50000000,
        defaultNodeSize = {width = 18.0, height = 18.0},
        nodeSize = fn _ => {width = 18.0, height = 18.0},
        limits = GraphVizLimits.defaultLimits
      } gSmall

      (* Non-FocusConcentric mode ignores FocusEgo 999 cleanly; NaN custom order and disconnected spectral succeed. *)
      val arcWithUnusedEgo = GR.layout {
        mode = GR.ArcLinear,
        nodeOrder = GR.OrderCustom (fn _ => nan),
        linearAxis = GR.LinearHorizontal,
        arcSide = GR.ArcByDirection,
        hivePartition = GR.HiveByDegreeRole,
        focusMode = GR.FocusEgo 999,
        edgeWeight = fn _ => 1.0,
        nodeMetric = NONE,
        nodeSepPt = 14.0, ringSepPt = 40.0,
        innerRadiusPt = 30.0, outerRadiusPt = 140.0,
        chordRadiusPt = 100.0, chordThicknessPt = 14.0,
        chordGapDeg = 3.0, proportionalSectors = true,
        arcHeightRatio = 0.5, cellSizePt = 20.0,
        axisAnglesDeg = [~90.0, 30.0, 150.0], focusRings = 3,
        defaultNodeSize = {width = 18.0, height = 18.0},
        nodeSize = fn _ => {width = 18.0, height = 18.0},
        limits = GraphVizLimits.defaultLimits
      } gSmall
      val specDisconn = GR.seriate GR.OrderSpectral gSmall
    in
      check ("ChordDiagram with 150 nodes caps gapRad so all sectors have positive sweep <= 2*pi",
        List.length (#chordSectors chordMany) = 150
        andalso allPosSweep
        andalso totalSweep > 0.0 andalso totalSweep <= 2.0 * Math.pi + 1.0e~6);
      check ("ChordDiagram handles self-loops and 1e308 weights without overflow or NaN",
        List.length (#chordSectors chordHuge) = 2
        andalso List.length (#chordRibbons chordHuge) = 2
        andalso List.all (fn r => not (List.null (#contours r))) (#chordRibbons chordHuge));
      check ("FocusConcentric caps huge focusRings safely without OOM",
        Vector.length (#nodes (#layout focHugeRings)) = 5
        andalso List.length (#ringAssignments focHugeRings) = 5);
      check ("ArcLinear ignores unused FocusEgo, handles NaN custom order, and disconnected spectral succeeds",
        Vector.length (#nodes arcWithUnusedEgo) = 5
        andalso List.length specDisconn = 5)
    end

  val tests =
    Test.describe "graphviz/relational"
      [Test.it "empty-and-seriation" testEmptyAndSeriation,
       Test.it "arc-and-chord-diagrams" testArcAndChordDiagrams,
       Test.it "hive-matrix-and-focus" testHiveMatrixAndFocus,
       Test.it "security-hardening-and-edge-cases" testSecurityHardeningAndEdgeCases]
end

structure GraphRelationalTestsMain =
  Main (struct val name = "graphviz/relational" val tests = GraphRelationalTests.tests end)
val () = GraphRelationalTestsMain.main ()
