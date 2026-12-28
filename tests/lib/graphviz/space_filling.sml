(* libraries: test/unit collections random color geom2d geom3d math/float font image draw viz graph graphviz *)
(* Unit tests for GraphHierarchyLayout: squarified/strip/slice-and-dice treemaps,
   area proportionality, sunburst, icicle, Wang-Collins circle packing, osage
   clustered arrays, and elk.disco component rectangle packing. *)
structure GraphHierarchyLayoutTests =
struct
  val check = Expect.that
  structure G = Geom2d
  structure GH = GraphHierarchyLayout
  structure GG = GraphGeom
  structure LM = LayoutMetrics

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun boxArea (b : G.box) : real =
    Real.max (0.0, #maxX b - #minX b) * Real.max (0.0, #maxY b - #minY b)

  fun testTreemapsAndProportionality () =
    let
      val h = GraphHierarchy.fromTree {
        root = 0,
        children = fn 0 => [1, 2] | 1 => [3, 4] | _ => [],
        nodeCluster = fn u => if u < 2 then 3 else if u = 2 then 4 else 2,
        clusterCount = 5,
        nodeCount = 6
      }
      val nodeWs = Vector.fromList [6.0, 4.0, 5.0, 3.0, 2.0, 1.0]
      fun mkOpts modeVal : GH.options = {
        mode = modeVal,
        orientation = GH.TopDown,
        packStrategy = GH.PackSkyline,
        bounds = {minX = 0.0, minY = 0.0, maxX = 200.0, maxY = 100.0},
        paddingPt = 0.0,
        gapPt = 0.0,
        innerRadiusPt = 16.0,
        ringWidthPt = 20.0,
        startAngleDeg = ~90.0,
        sweepDeg = 360.0,
        targetAspect = 1.0,
        clusterWeight = NONE,
        nodeWeight = fn u => Vector.sub (nodeWs, u),
        defaultNodeSize = {width = 20.0, height = 20.0},
        nodeSize = fn _ => {width = 20.0, height = 20.0},
        limits = GraphVizLimits.defaultLimits
      }
      val lSq = GH.layoutHierarchy (mkOpts GH.TreemapSquarified) h
      val lSt = GH.layoutHierarchy (mkOpts GH.TreemapStrip) h
      val lSd = GH.layoutHierarchy (mkOpts GH.TreemapSliceAndDice) h

      val totalCanvasArea = 200.0 * 100.0
      val totalWeight = 21.0
      fun checkAreas (lay : GG.layout) =
        Vector.all (fn ng : GG.node_geom =>
          let
            val w = Vector.sub (nodeWs, #node ng)
            val expected = totalCanvasArea * (w / totalWeight)
          in
            approx (1.0e~4, boxArea (#box ng), expected)
          end) (#nodes lay)
    in
      check ("squarified treemap preserves exact area proportionality with zero overlaps",
        Vector.length (#nodes lSq) = 6
        andalso checkAreas lSq
        andalso approx (1.0e~6, LM.nodeOverlapArea lSq, 0.0));
      check ("strip treemap preserves exact area proportionality with zero overlaps",
        Vector.length (#nodes lSt) = 6
        andalso checkAreas lSt
        andalso approx (1.0e~6, LM.nodeOverlapArea lSt, 0.0));
      check ("slice-and-dice treemap preserves exact area proportionality with zero overlaps",
        Vector.length (#nodes lSd) = 6
        andalso checkAreas lSd
        andalso approx (1.0e~6, LM.nodeOverlapArea lSd, 0.0))
    end

  fun testSunburstAndIcicle () =
    let
      val h = GraphHierarchy.fromTree {
        root = 0,
        children = fn 0 => [1, 2] | _ => [],
        nodeCluster = fn u => if u < 2 then 1 else 2,
        clusterCount = 3,
        nodeCount = 4
      }
      val sunRes = GH.layoutHierarchyWithResult GH.defaultSunburstOptions h
      val icicleTD = GH.layoutHierarchy GH.defaultIcicleOptions h
      val icicleLR = GH.layoutHierarchy {
        mode = GH.PartitionIcicle,
        orientation = GH.LeftRight,
        packStrategy = GH.PackSkyline,
        bounds = {minX = 0.0, minY = 0.0, maxX = 300.0, maxY = 150.0},
        paddingPt = 1.0, gapPt = 1.0,
        innerRadiusPt = 16.0, ringWidthPt = 24.0,
        startAngleDeg = 0.0, sweepDeg = 360.0,
        targetAspect = 1.5, clusterWeight = NONE,
        nodeWeight = fn _ => 1.0,
        defaultNodeSize = {width = 20.0, height = 20.0},
        nodeSize = fn _ => {width = 20.0, height = 20.0},
        limits = GraphVizLimits.defaultLimits
      } h
      val rootSectors = List.filter (fn s => #depth s = 0) (#sectors sunRes)
      val leafSectors = List.filter (fn s => Option.isSome (#node s)) (#sectors sunRes)
      val totalLeafSweep = List.foldl (fn (s, acc) => acc + Real.abs (#endAngleRad s - #startAngleRad s)) 0.0 leafSectors
    in
      check ("sunburst emits root sector and leaf sectors summing to full 2*pi sweep",
        List.length rootSectors = 1
        andalso List.length leafSectors = 4
        andalso approx (1.0e~6, totalLeafSweep, 2.0 * Math.pi));
      check ("icicle TopDown and LeftRight have zero node overlaps",
        Vector.length (#nodes icicleTD) = 4
        andalso Vector.length (#nodes icicleLR) = 4
        andalso approx (1.0e~6, LM.nodeOverlapArea icicleTD, 0.0)
        andalso approx (1.0e~6, LM.nodeOverlapArea icicleLR, 0.0))
    end

  fun testCirclePacking () =
    let
      val h = GraphHierarchy.fromTree {
        root = 0,
        children = fn 0 => [1, 2] | _ => [],
        nodeCluster = fn u => if u < 4 then 1 else 2,
        clusterCount = 3,
        nodeCount = 7
      }
      val res = GH.layoutHierarchyWithResult GH.defaultCirclePackOptions h
      val leafCircles = List.filter (fn c => Option.isSome (#node c)) (#circles res)
      fun circlesDisjoint cs =
        let
          val v = Vector.fromList cs
          val k = Vector.length v
          fun go (i, j) =
            if i >= k then true
            else if j >= k then go (i + 1, i + 2)
            else
              let
                val ci = Vector.sub (v, i)
                val cj = Vector.sub (v, j)
                val d = G.dist (#center ci, #center cj)
              in
                d + 1.0e~6 >= #radius ci + #radius cj andalso go (i, j + 1)
              end
        in
          go (0, 1)
        end
    in
      check ("Wang-Collins circle packing produces 7 non-overlapping leaf circles",
        List.length leafCircles = 7
        andalso circlesDisjoint leafCircles);
      check ("all leaf nodes are strictly enclosed inside root cluster circle",
        case List.find (fn c => #depth c = 0) (#circles res) of
          SOME rc =>
            List.all (fn lc => G.dist (#center rc, #center lc) + #radius lc <= #radius rc + 1.0e~5) leafCircles
        | NONE => false)
    end

  fun testOsageAndDiscoPacking () =
    let
      val g = Graph.fromEdges Graph.Undirected {
        nodes = [0, 1, 2, 3, 4, 5, 6],
        edges = [(0, 1, ()), (1, 2, ()), (3, 4, ()), (5, 6, ())]
      }
      val h = GraphHierarchy.fromTree {
        root = 0,
        children = fn 0 => [1, 2] | _ => [],
        nodeCluster = fn u => if u <= 2 then 1 else 2,
        clusterCount = 3,
        nodeCount = 7
      }
      val osageLay = GH.layoutWithHierarchy GH.defaultOsageOptions (g, h)
      val discoSky = GH.layout {
        mode = GH.DiscoPacking, orientation = GH.TopDown, packStrategy = GH.PackSkyline,
        bounds = {minX = 0.0, minY = 0.0, maxX = 400.0, maxY = 300.0},
        paddingPt = 4.0, gapPt = 10.0, innerRadiusPt = 16.0, ringWidthPt = 20.0,
        startAngleDeg = 0.0, sweepDeg = 360.0, targetAspect = 1.0,
        clusterWeight = NONE, nodeWeight = fn _ => 1.0,
        defaultNodeSize = {width = 24.0, height = 20.0},
        nodeSize = fn _ => {width = 24.0, height = 20.0},
        limits = GraphVizLimits.defaultLimits
      } g
      val discoGuil = GH.layout {
        mode = GH.DiscoPacking, orientation = GH.TopDown, packStrategy = GH.PackGuillotine,
        bounds = {minX = 0.0, minY = 0.0, maxX = 400.0, maxY = 300.0},
        paddingPt = 4.0, gapPt = 10.0, innerRadiusPt = 16.0, ringWidthPt = 20.0,
        startAngleDeg = 0.0, sweepDeg = 360.0, targetAspect = 1.0,
        clusterWeight = NONE, nodeWeight = fn _ => 1.0,
        defaultNodeSize = {width = 24.0, height = 20.0},
        nodeSize = fn _ => {width = 24.0, height = 20.0},
        limits = GraphVizLimits.defaultLimits
      } g
      val (rectsPlaced, _) = GH.packRects GH.PackAspectOptimal {gapPt = 5.0, targetAspect = 1.0} [
        (0, {width = 40.0, height = 20.0}),
        (1, {width = 30.0, height = 35.0}),
        (2, {width = 25.0, height = 15.0}),
        (3, {width = 50.0, height = 18.0})
      ]
      fun rectsDisjoint [] = true
        | rectsDisjoint ((_, b1) :: rest) =
            List.all (fn (_, b2) => not (Option.isSome (G.intersectBox (b1, b2)))) rest
            andalso rectsDisjoint rest
    in
      check ("osage clustered array packs clusters and nodes with zero node overlaps",
        Vector.length (#nodes osageLay) = 7
        andalso Vector.length (#clusters osageLay) = 3
        andalso Vector.length (#edges osageLay) = 4
        andalso approx (1.0e~6, LM.nodeOverlapArea osageLay, 0.0));
      check ("elk.disco skyline and guillotine pack components with zero overlaps",
        Vector.length (#nodes discoSky) = 7
        andalso Vector.length (#nodes discoGuil) = 7
        andalso approx (1.0e~6, LM.nodeOverlapArea discoSky, 0.0)
        andalso approx (1.0e~6, LM.nodeOverlapArea discoGuil, 0.0));
      check ("standalone packRects PackAspectOptimal yields pairwise disjoint boxes",
        List.length rectsPlaced = 4 andalso rectsDisjoint rectsPlaced)
    end

  fun testExtremeWeightsDeepHierarchyAndLimits () =
    let
      val nan : real = 0.0 / 0.0
      fun allNodesFinite (lay : GG.layout) : bool =
        Vector.all (fn ng : GG.node_geom =>
          G.isFinitePoint (#center ng)
          andalso Real.isFinite (#minX (#box ng))
          andalso Real.isFinite (#minY (#box ng))
          andalso Real.isFinite (#maxX (#box ng))
          andalso Real.isFinite (#maxY (#box ng))) (#nodes lay)

      fun mkOpts (modeVal, wf, lim) : GH.options = {
        mode = modeVal,
        orientation = GH.TopDown,
        packStrategy = GH.PackSkyline,
        bounds = {minX = 0.0, minY = 0.0, maxX = 300.0, maxY = 100.0},
        paddingPt = 0.0, gapPt = 0.0,
        innerRadiusPt = 16.0, ringWidthPt = 10.0,
        startAngleDeg = ~90.0, sweepDeg = 360.0,
        targetAspect = 1.0, clusterWeight = NONE,
        nodeWeight = wf,
        defaultNodeSize = {width = 20.0, height = 20.0},
        nodeSize = fn _ => {width = 20.0, height = 20.0},
        limits = lim
      }

      (* Huge 8e307 vs 1.6e308 weights (sum > maxFinite) preserve exact 1:2 treemap area ratio. *)
      val hPair = GraphHierarchy.flat 2
      val layHuge = GH.layoutHierarchy
        (mkOpts (GH.TreemapSquarified, fn 0 => 8.0e307 | _ => 1.6e308, GraphVizLimits.defaultLimits)) hPair
      val a0 = boxArea (#box (valOf (GG.findNode (layHuge, 0))))
      val a1 = boxArea (#box (valOf (GG.findNode (layHuge, 1))))

      (* Zero, negative, NaN, and positive weights across all 6 hierarchy modes. *)
      val hFour = GraphHierarchy.flat 4
      val weirdW = fn 0 => 0.0 | 1 => ~5.0 | 2 => nan | _ => 10.0
      val modes = [
        GH.TreemapSquarified, GH.TreemapStrip, GH.TreemapSliceAndDice,
        GH.PartitionSunburst, GH.PartitionIcicle, GH.CirclePack
      ]
      val weirdModesOk = List.all (fn m =>
        let val l = GH.layoutHierarchy (mkOpts (m, weirdW, GraphVizLimits.defaultLimits)) hFour
        in Vector.length (#nodes l) = 4 andalso allNodesFinite l end) modes

      (* CirclePack with huge 1e200 and degenerate weights produces finite disjoint circles. *)
      val hFive = GraphHierarchy.flat 5
      val cpHugeW = fn 0 => 1.0e200 | 1 => 4.0e200 | 2 => 0.0 | 3 => ~1.0 | _ => nan
      val cpHugeRes = GH.layoutHierarchyWithResult
        (mkOpts (GH.CirclePack, cpHugeW, GraphVizLimits.defaultLimits)) hFive
      val cpLeaves = List.filter (fn c => Option.isSome (#node c)) (#circles cpHugeRes)
      val cpHugeOk =
        let
          val v = Vector.fromList cpLeaves
          val k = Vector.length v
          fun allF i =
            if i >= k then true
            else
              let val c = Vector.sub (v, i)
              in G.isFinitePoint (#center c) andalso Real.isFinite (#radius c)
                 andalso #radius c > 0.0 andalso allF (i + 1) end
          fun disj (i, j) =
            if i >= k then true
            else if j >= k then disj (i + 1, i + 2)
            else
              let
                val ci = Vector.sub (v, i)
                val cj = Vector.sub (v, j)
                val d = G.dist (#center ci, #center cj)
              in
                d + 1.0e~6 >= #radius ci + #radius cj andalso disj (i, j + 1)
              end
        in
          k = 5 andalso allF 0 andalso disj (0, 1)
        end

      (* 2000-deep nested cluster chain runs iteratively without call-stack overflow. *)
      val depth = 2000
      val hDeep = GraphHierarchy.fromParentArray {
        clusterCount = depth,
        clusterParents = Vector.tabulate (depth, fn c => if c = 0 then NONE else SOME (c - 1)),
        nodeClusters = Vector.fromList [depth - 1]
      }
      val deepModes = [
        GH.TreemapSquarified, GH.PartitionIcicle, GH.PartitionSunburst,
        GH.CirclePack, GH.OsageCluster
      ]
      val deepOk = List.all (fn m =>
        let val l = GH.layoutHierarchy (mkOpts (m, fn _ => 1.0, GraphVizLimits.defaultLimits)) hDeep
        in Vector.length (#nodes l) = 1 andalso allNodesFinite l end) deepModes

      (* layoutWithHierarchy enforces limits.maxNodes on clusterCount + nodeCount. *)
      val gSmall = Graph.fromEdges Graph.Undirected {nodes = [0, 1], edges = [(0, 1, ())]}
      val hManyClus = GraphHierarchy.fromParentArray {
        clusterCount = 10,
        clusterParents = Vector.tabulate (10, fn c => if c = 0 then NONE else SOME (c - 1)),
        nodeClusters = Vector.fromList [9, 9]
      }
      val tightLim : GraphVizLimits.limits = {
        maxNodes = 5, maxEdges = 10, maxDummyNodes = 10,
        maxQuadtreeDepth = 32, maxCrossings = 10, maxIterations = 10, minSoftening = 1.0e~4
      }
      val hierLimitRejected =
        (ignore (GH.layoutWithHierarchy (mkOpts (GH.OsageCluster, fn _ => 1.0, tightLim)) (gSmall, hManyClus)); false)
        handle GraphError.GraphError {code = GraphError.LimitExceeded, ...} => true
             | _ => false
    in
      check ("treemap with 8e307 vs 1.6e308 weights preserves exact 1:2 area ratio with zero overlap",
        allNodesFinite layHuge
        andalso approx (1.0e~3, a0, 10000.0)
        andalso approx (1.0e~3, a1, 20000.0)
        andalso approx (1.0e~6, LM.nodeOverlapArea layHuge, 0.0));
      check ("zero, negative, and NaN weights produce finite layouts across all 6 hierarchy modes",
        weirdModesOk);
      check ("CirclePack with 1e200 and degenerate weights produces finite disjoint circles",
        cpHugeOk);
      check ("2000-deep cluster hierarchy lays out iteratively without stack overflow",
        deepOk);
      check ("layoutWithHierarchy enforces limits.maxNodes on hierarchy size",
        hierLimitRejected)
    end

  val tests =
    Test.describe "graphviz/space-filling"
      [Test.it "treemaps-and-proportionality" testTreemapsAndProportionality,
       Test.it "sunburst-and-icicle" testSunburstAndIcicle,
       Test.it "circle-packing" testCirclePacking,
       Test.it "osage-and-disco-packing" testOsageAndDiscoPacking,
       Test.it "extreme-weights-deep-hierarchy-and-limits" testExtremeWeightsDeepHierarchyAndLimits]
end

structure GraphHierarchyLayoutTestsMain =
  Main (struct val name = "graphviz/space-filling" val tests = GraphHierarchyLayoutTests.tests end)
val () = GraphHierarchyLayoutTestsMain.main ()
