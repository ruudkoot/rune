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

  val tests =
    Test.describe "graphviz/space-filling"
      [Test.it "treemaps-and-proportionality" testTreemapsAndProportionality,
       Test.it "sunburst-and-icicle" testSunburstAndIcicle,
       Test.it "circle-packing" testCirclePacking,
       Test.it "osage-and-disco-packing" testOsageAndDiscoPacking]
end

structure GraphHierarchyLayoutTestsMain =
  Main (struct val name = "graphviz/space-filling" val tests = GraphHierarchyLayoutTests.tests end)
val () = GraphHierarchyLayoutTestsMain.main ()
