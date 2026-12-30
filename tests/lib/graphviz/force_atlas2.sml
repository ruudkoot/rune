(* libraries: test/unit collections random color geom2d geom3d math/float font image draw viz graph graphviz *)
(* Unit tests for Gephi ForceAtlas2 (`GraphForce.ForceAtlas2`): LinLog mode,
   dissuade hubs, edge-weight influence, gravity and strong gravity, prevent
   overlap (exact and Barnes-Hut), adaptive global/swing speed, and steppable
   bit-identity. *)
structure GraphForceAtlas2Tests =
struct
  val check = Expect.that
  structure GF = GraphForce
  structure GG = GraphGeom
  structure LM = LayoutMetrics
  structure G = Geom2d

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun allFiniteLayout (lay : GG.layout) : bool =
    Vector.all (fn (ng : GG.node_geom) =>
      G.isFinitePoint (#center ng)
      andalso Real.isFinite (#minX (#box ng))
      andalso Real.isFinite (#maxY (#box ng))) (#nodes lay)
    andalso Vector.all (fn (eg : GG.edge_geom) =>
      List.all G.isFiniteSegment (#segments eg)) (#edges lay)

  fun layoutBitEqual (l1 : GG.layout, l2 : GG.layout) : bool =
    Vector.length (#nodes l1) = Vector.length (#nodes l2)
    andalso
    let
      val n = Vector.length (#nodes l1)
      fun checkN i =
        if i >= n then true
        else
          let
            val n1 = Vector.sub (#nodes l1, i)
            val n2 = Vector.sub (#nodes l2, i)
          in
            #node n1 = #node n2
            andalso Real.== (#x (#center n1), #x (#center n2))
            andalso Real.== (#y (#center n1), #y (#center n2))
            andalso checkN (i + 1)
          end
    in
      checkN 0
    end

  fun mkComplete n =
    Graph.fromEdges Graph.Undirected {
      nodes = List.tabulate (n, fn i => i),
      edges = List.concat (List.tabulate (n, fn i =>
        List.tabulate (n - i - 1, fn jOff => (i, i + jOff + 1, ()))))
    }

  fun nodeCenter (lay : GG.layout, u : Graph.node_id) : G.point =
    case GG.findNode (lay, u) of
      SOME ng => #center ng
    | NONE => G.origin

  fun makeFaOpts (fa : GF.force_atlas2_options, maxIter : int,
                  szFn : Graph.node_id -> G.size,
                  ewFn : Graph.edge_id -> real option,
                  initPos, pinPts) : GF.options = {
    algorithm = GF.ForceAtlas2,
    maxIterations = maxIter,
    tol = #tol GF.defaultOptions,
    seed = #seed GF.defaultOptions,
    edgeWeight = ewFn,
    defaultNodeSize = #defaultNodeSize GF.defaultOptions,
    defaultNodeShape = #defaultNodeShape GF.defaultOptions,
    nodeSize = szFn,
    nodeShape = #nodeShape GF.defaultOptions,
    initialPositions = initPos,
    warmStart = NONE,
    pinned = fn _ => false,
    pinnedPositions = pinPts,
    hierarchy = NONE,
    limits = GraphVizLimits.defaultLimits,
    stress = GF.defaultStress,
    pivotMds = GF.defaultPivotMds,
    cola = GF.defaultCola,
    spectral = GF.defaultSpectral,
    fr = GF.defaultFr,
    sfdp = GF.defaultSfdp,
    fmmm = GF.defaultFmmm,
    forceAtlas2 = fa,
    openOrd = GF.defaultOpenOrd,
    clusterOrganic = GF.defaultClusterOrganic
  }

  fun testLinLogDissuadeHubsAndEdgeWeights () =
    let
      (* Two triangles connected by a bridge, plus a weighted edge (0, 1) *)
      val g = Graph.fromEdges Graph.Undirected {
        nodes = [0, 1, 2, 3, 4, 5, 6, 7],
        edges = [
          (0, 1, 10.0), (1, 2, 1.0), (2, 0, 1.0),
          (0, 6, 1.0), (0, 7, 1.0),
          (3, 4, 1.0), (4, 5, 1.0), (5, 3, 1.0),
          (2, 3, 1.0)
        ]
      }
      val ewFn = fn eid => SOME (Graph.edgeData (g, eid))
      val baseFa = GF.defaultForceAtlas2

      val linLogFa : GF.force_atlas2_options = {
        scalingRatio = 25.0, gravity = 1.0, strongGravity = false,
        linLog = true, dissuadeHubs = true, edgeWeightInfluence = 1.5,
        preventOverlap = false, nodePaddingPt = 4.0,
        barnesHut = true, barnesHutTheta = 1.0, jitterTolerance = 1.0, speedRatio = 1.0
      }
      val noWeightFa : GF.force_atlas2_options = {
        scalingRatio = 25.0, gravity = 1.0, strongGravity = false,
        linLog = false, dissuadeHubs = false, edgeWeightInfluence = 0.0,
        preventOverlap = false, nodePaddingPt = 4.0,
        barnesHut = false, barnesHutTheta = 1.0, jitterTolerance = 1.0, speedRatio = 1.0
      }
      val heavyWeightFa : GF.force_atlas2_options = {
        scalingRatio = 25.0, gravity = 1.0, strongGravity = false,
        linLog = false, dissuadeHubs = false, edgeWeightInfluence = 2.0,
        preventOverlap = false, nodePaddingPt = 4.0,
        barnesHut = false, barnesHutTheta = 1.0, jitterTolerance = 1.0, speedRatio = 1.0
      }

      val layLL = GF.layout (makeFaOpts (linLogFa, 120, fn _ => {width = 24.0, height = 24.0}, ewFn, NONE, [])) g
      val layW0 = GF.layout (makeFaOpts (noWeightFa, 120, fn _ => {width = 24.0, height = 24.0}, ewFn, NONE, [])) g
      val layW2 = GF.layout (makeFaOpts (heavyWeightFa, 120, fn _ => {width = 24.0, height = 24.0}, ewFn, NONE, [])) g

      val d01W0 = G.dist (nodeCenter (layW0, 0), nodeCenter (layW0, 1))
      val d01W2 = G.dist (nodeCenter (layW2, 0), nodeCenter (layW2, 1))
      val _ = baseFa
    in
      check ("LinLog + dissuadeHubs + Barnes-Hut produces clean finite layout",
        allFiniteLayout layLL
        andalso G.dist (nodeCenter (layLL, 0), nodeCenter (layLL, 4)) > 10.0);
      check ("higher edgeWeightInfluence pulls heavy edge (0,1) tighter than unweighted",
        allFiniteLayout layW0 andalso allFiniteLayout layW2
        andalso d01W2 < d01W0)
    end

  fun testGravityAndStrongGravity () =
    let
      (* Three disconnected pairs *)
      val disc = Graph.fromEdges Graph.Undirected {
        nodes = [0, 1, 2, 3, 4, 5],
        edges = [(0, 1, ()), (2, 3, ()), (4, 5, ())]
      }
      val noGrav : GF.force_atlas2_options = {
        scalingRatio = 30.0, gravity = 0.0, strongGravity = false,
        linLog = false, dissuadeHubs = false, edgeWeightInfluence = 0.0,
        preventOverlap = false, nodePaddingPt = 4.0,
        barnesHut = false, barnesHutTheta = 1.0, jitterTolerance = 1.0, speedRatio = 1.0
      }
      val strongGrav : GF.force_atlas2_options = {
        scalingRatio = 30.0, gravity = 2.0, strongGravity = true,
        linLog = false, dissuadeHubs = false, edgeWeightInfluence = 0.0,
        preventOverlap = false, nodePaddingPt = 4.0,
        barnesHut = false, barnesHutTheta = 1.0, jitterTolerance = 1.0, speedRatio = 1.0
      }
      val layNoG = GF.layout (makeFaOpts (noGrav, 80, fn _ => {width = 20.0, height = 20.0}, fn _ => NONE, NONE, [])) disc
      val laySG = GF.layout (makeFaOpts (strongGrav, 80, fn _ => {width = 20.0, height = 20.0}, fn _ => NONE, NONE, [])) disc
      fun maxOriginDist lay =
        Vector.foldl (fn (ng : GG.node_geom, mx) =>
          Real.max (mx, G.dist (#center ng, G.origin))) 0.0 (#nodes lay)
    in
      check ("strongGravity keeps disconnected components tightly bounded near origin",
        allFiniteLayout layNoG andalso allFiniteLayout laySG
        andalso maxOriginDist laySG < maxOriginDist layNoG)
    end

  fun testPreventOverlapAndSteppableBitIdentity () =
    let
      val g = mkComplete 6
      val szFn = fn u =>
        if u mod 2 = 0 then {width = 48.0, height = 32.0}
        else {width = 32.0, height = 26.0}
      val ovExact : GF.force_atlas2_options = {
        scalingRatio = 40.0, gravity = 1.0, strongGravity = false,
        linLog = false, dissuadeHubs = false, edgeWeightInfluence = 0.0,
        preventOverlap = true, nodePaddingPt = 6.0,
        barnesHut = false, barnesHutTheta = 1.0, jitterTolerance = 1.0, speedRatio = 1.0
      }
      val ovBh : GF.force_atlas2_options = {
        scalingRatio = 40.0, gravity = 1.0, strongGravity = false,
        linLog = false, dissuadeHubs = false, edgeWeightInfluence = 0.0,
        preventOverlap = true, nodePaddingPt = 6.0,
        barnesHut = true, barnesHutTheta = 0.8, jitterTolerance = 1.0, speedRatio = 1.0
      }
      val optsExact = makeFaOpts (ovExact, 180, szFn, fn _ => NONE, NONE, [])
      val optsBh = makeFaOpts (ovBh, 180, szFn, fn _ => NONE, NONE, [])

      val layExact = GF.layout optsExact g
      val layBh = GF.layout optsBh g
      val layBhStepped = GF.snapshot (GF.stepN (GF.init optsBh g, 180))

      (* Coincident initial positions + pinned node *)
      val coinPos = SOME (List.tabulate (6, fn i => (i, G.origin)))
      val optsCoin = makeFaOpts (ovBh, 60, szFn, fn _ => NONE, coinPos, [(0, G.pt (~120.0, 40.0))])
      val layCoin = GF.layout optsCoin g
      val p0 = nodeCenter (layCoin, 0)
    in
      check ("preventOverlap achieves zero nodeOverlapArea in both exact and Barnes-Hut modes",
        allFiniteLayout layExact andalso allFiniteLayout layBh
        andalso approx (1.0e~6, LM.nodeOverlapArea layExact, 0.0)
        andalso approx (1.0e~6, LM.nodeOverlapArea layBh, 0.0));
      check ("ForceAtlas2 stepN vs layout is bit-identical",
        layoutBitEqual (layBh, layBhStepped));
      check ("ForceAtlas2 separates coincident nodes deterministically while honoring pinned nodes",
        allFiniteLayout layCoin
        andalso Real.== (#x p0, ~120.0) andalso Real.== (#y p0, 40.0)
        andalso G.dist (nodeCenter (layCoin, 1), nodeCenter (layCoin, 2)) > 5.0)
    end

  fun testExtremeWeightsAndMultiCoincident () =
    let
      val g = mkComplete 6
      val extremeFa : GF.force_atlas2_options = {
        scalingRatio = 30.0, gravity = 1.0, strongGravity = false,
        linLog = false, dissuadeHubs = false, edgeWeightInfluence = 500.0,
        preventOverlap = false, nodePaddingPt = 4.0,
        barnesHut = true, barnesHutTheta = 0.8, jitterTolerance = 1.0, speedRatio = 1.0
      }
      val optsExtreme = makeFaOpts (extremeFa, 20, fn _ => {width = 20.0, height = 20.0},
        fn _ => SOME 100.0, NONE, [])
      val layExtreme = GF.layout optsExtreme g

      (* 6 nodes all at (0, 0), with 2 pinned at (0, 0) and 4 unpinned:
         after 1 step, all 4 unpinned nodes must be strictly separated from each other and from (0, 0). *)
      val coinAll = SOME (List.tabulate (6, fn i => (i, G.origin)))
      val optsMultiCoin = makeFaOpts (GF.defaultForceAtlas2, 1, fn _ => {width = 20.0, height = 20.0},
        fn _ => NONE, coinAll, [(0, G.origin), (1, G.origin)])
      val layStep1 = GF.snapshot (GF.step (GF.init optsMultiCoin g))
      val unpinnedDistinct =
        let
          val us = [2, 3, 4, 5]
          fun allPairs [] = true
            | allPairs (a :: rest) =
                List.all (fn b => G.dist (nodeCenter (layStep1, a), nodeCenter (layStep1, b)) > 1.0e~6) rest
                andalso allPairs rest
        in allPairs us end
    in
      check ("ForceAtlas2 clamps extreme edgeWeight^edgeWeightInfluence without NaN/Inf",
        allFiniteLayout layExtreme);
      check ("separateCoincident separates all 4 unpinned nodes sharing (0, 0) with 2 pinned nodes in 1 step",
        allFiniteLayout layStep1
        andalso Real.== (#x (nodeCenter (layStep1, 0)), 0.0)
        andalso Real.== (#y (nodeCenter (layStep1, 1)), 0.0)
        andalso unpinnedDistinct)
    end

  val tests =
    Test.describe "graphviz/force-atlas2"
      [Test.it "linlog-dissuade-hubs-and-edge-weights" testLinLogDissuadeHubsAndEdgeWeights,
       Test.it "gravity-and-strong-gravity" testGravityAndStrongGravity,
       Test.it "prevent-overlap-and-steppable-bit-identity" testPreventOverlapAndSteppableBitIdentity,
       Test.it "extreme-weights-and-multi-coincident" testExtremeWeightsAndMultiCoincident]
end

structure GraphForceAtlas2TestsMain =
  Main (struct val name = "graphviz/force-atlas2" val tests = GraphForceAtlas2Tests.tests end)
val () = GraphForceAtlas2TestsMain.main ()
