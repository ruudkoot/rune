(* libraries: test/unit collections random color geom2d geom3d math/float font image draw viz graph graphviz *)
(* Unit tests for GraphForce force-directed and multilevel engines:
   Fruchterman-Reingold (exact and Barnes-Hut), Yifan Hu / sfdp multilevel,
   OGDF FMMM (quadrupole multipole), OpenOrd 5-stage annealing, ClusterOrganic,
   steppable bit-identity, warm-start, pinning, coincident tie-breaking, and limits. *)
structure GraphForceMultilevelTests =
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

  fun mkCycle n =
    Graph.fromEdges Graph.Undirected {
      nodes = List.tabulate (n, fn i => i),
      edges = List.tabulate (n, fn i => (i, (i + 1) mod n, ()))
    }

  fun mkGrid (rows, cols) =
    let
      val hEdges = List.concat (List.tabulate (rows, fn r =>
        List.tabulate (Int.max (0, cols - 1), fn c =>
          (r * cols + c, r * cols + c + 1, ()))))
      val vEdges = List.concat (List.tabulate (Int.max (0, rows - 1), fn r =>
        List.tabulate (cols, fn c =>
          (r * cols + c, (r + 1) * cols + c, ()))))
    in
      Graph.fromEdges Graph.Undirected {
        nodes = List.tabulate (rows * cols, fn i => i),
        edges = hEdges @ vEdges
      }
    end

  fun nodeCenter (lay : GG.layout, u : Graph.node_id) : G.point =
    case GG.findNode (lay, u) of
      SOME ng => #center ng
    | NONE => G.origin

  fun withOverrides (alg : GF.algorithm, maxIter : int, frBH : bool,
                     fmmmQuad : bool, initPos, warmOpt, pinPts, hierOpt, lim) : GF.options = {
    algorithm = alg,
    maxIterations = maxIter,
    tol = #tol GF.defaultOptions,
    seed = #seed GF.defaultOptions,
    edgeWeight = #edgeWeight GF.defaultOptions,
    defaultNodeSize = #defaultNodeSize GF.defaultOptions,
    defaultNodeShape = #defaultNodeShape GF.defaultOptions,
    nodeSize = #nodeSize GF.defaultOptions,
    nodeShape = #nodeShape GF.defaultOptions,
    initialPositions = initPos,
    warmStart = warmOpt,
    pinned = fn _ => false,
    pinnedPositions = pinPts,
    hierarchy = hierOpt,
    limits = lim,
    stress = GF.defaultStress,
    pivotMds = GF.defaultPivotMds,
    cola = GF.defaultCola,
    spectral = GF.defaultSpectral,
    fr = {
      idealLengthPt = #idealLengthPt GF.defaultFr,
      initialTempPt = #initialTempPt GF.defaultFr,
      coolingRate = #coolingRate GF.defaultFr,
      barnesHut = frBH,
      theta = #theta GF.defaultFr,
      gravity = #gravity GF.defaultFr
    },
    sfdp = GF.defaultSfdp,
    fmmm = {
      idealLengthPt = #idealLengthPt GF.defaultFmmm,
      coarsenTargetNodes = #coarsenTargetNodes GF.defaultFmmm,
      coarsenMaxLevels = #coarsenMaxLevels GF.defaultFmmm,
      barnesHutTheta = #barnesHutTheta GF.defaultFmmm,
      useQuadrupole = fmmmQuad,
      springStrength = #springStrength GF.defaultFmmm,
      repulsionStrength = #repulsionStrength GF.defaultFmmm
    },
    forceAtlas2 = GF.defaultForceAtlas2,
    openOrd = GF.defaultOpenOrd,
    clusterOrganic = GF.defaultClusterOrganic
  }

  fun testFrAndMultilevel () =
    let
      val c8 = mkCycle 8
      val frExact = GF.layout (withOverrides (GF.FruchtermanReingold, 120, false, true, NONE, NONE, [], NONE, GraphVizLimits.defaultLimits)) c8
      val frBh = GF.layout (withOverrides (GF.FruchtermanReingold, 120, true, true, NONE, NONE, [], NONE, GraphVizLimits.defaultLimits)) c8

      (* Larger grid exercising multiple coarsening levels in YifanHuSfdp and Fmmm *)
      val grid = mkGrid (8, 10)
      val sfdpOpts = withOverrides (GF.YifanHuSfdp, 160, true, true, NONE, NONE, [], NONE, GraphVizLimits.defaultLimits)
      val sfdpRes = GF.layoutWithResult sfdpOpts grid

      (* Verify mid-run snapshot at intermediate coarsening step produces full 80-node layout *)
      val st0 = GF.init sfdpOpts grid
      val stMid = GF.stepN (st0, 3)
      val midSnap = GF.snapshot stMid

      val fmmmQuad = GF.layout (withOverrides (GF.Fmmm, 160, true, true, NONE, NONE, [], NONE, GraphVizLimits.defaultLimits)) grid
      val fmmmMono = GF.layout (withOverrides (GF.Fmmm, 160, true, false, NONE, NONE, [], NONE, GraphVizLimits.defaultLimits)) grid
    in
      check ("FruchtermanReingold exact and Barnes-Hut untangle C8 with 0 crossings",
        allFiniteLayout frExact andalso allFiniteLayout frBh
        andalso LM.crossings frExact = 0 andalso LM.crossings frBh = 0);
      check ("YifanHuSfdp multilevel handles 80-node grid and valid mid-run snapshots",
        allFiniteLayout (#layout sfdpRes)
        andalso Vector.length (#nodes midSnap) = 80
        andalso Vector.length (#edges midSnap) = Graph.edgeCount grid
        andalso allFiniteLayout midSnap
        andalso #widthPt (#layout sfdpRes) > 100.0);
      check ("OGDF FMMM quadrupole and monopole multilevel layouts succeed cleanly",
        allFiniteLayout fmmmQuad andalso allFiniteLayout fmmmMono
        andalso Vector.length (#nodes fmmmQuad) = 80
        andalso #widthPt fmmmQuad > 100.0)
    end

  fun testOpenOrdStagesAndClustering () =
    let
      (* Two dense 6-cliques connected by a single bridge edge *)
      fun cliqueEdges offset n =
        List.concat (List.tabulate (n, fn i =>
          List.tabulate (n - i - 1, fn jOff => (offset + i, offset + i + jOff + 1, ()))))
      val barbell = Graph.fromEdges Graph.Undirected {
        nodes = List.tabulate (12, fn i => i),
        edges = (5, 6, ()) :: (cliqueEdges 0 6 @ cliqueEdges 6 6)
      }
      val ooOpts = withOverrides (GF.OpenOrd, 100, true, true, NONE, NONE, [], NONE, GraphVizLimits.defaultLimits)
      val st0 = GF.init ooOpts barbell
      val stLiq = GF.stepN (st0, 10)
      val stExp = GF.stepN (st0, 35)
      val stCool = GF.stepN (st0, 60)
      val stCrunch = GF.stepN (st0, 80)
      val stDone = GF.stepN (st0, 100)

      fun stageOf st = #openOrdStage (GF.resultOfState st)
      val lay = GF.snapshot stDone

      fun meanCluster (fromIdx, cnt) =
        let
          fun lp (k, sx, sy) =
            if k >= cnt then G.pt (sx / Real.fromInt cnt, sy / Real.fromInt cnt)
            else
              let val p = nodeCenter (lay, fromIdx + k)
              in lp (k + 1, sx + #x p, sy + #y p) end
        in lp (0, 0.0, 0.0) end
      val cA = meanCluster (0, 6)
      val cB = meanCluster (6, 6)
      val interDist = G.dist (cA, cB)
    in
      check ("OpenOrd transitions cleanly across Liquid, Expansion, Cooldown, Crunch, and Done stages",
        stageOf stLiq = SOME GF.StageLiquid
        andalso stageOf stExp = SOME GF.StageExpansion
        andalso stageOf stCool = SOME GF.StageCooldown
        andalso stageOf stCrunch = SOME GF.StageCrunch
        andalso stageOf stDone = SOME GF.StageDone
        andalso GF.converged stDone);
      check ("OpenOrd edge-cutting separates the two cliques clearly",
        allFiniteLayout lay andalso interDist > 30.0)
    end

  fun testClusterAwareOrganic () =
    let
      (* Root cluster 0 with two child clusters 1 ({0,1,2,3}) and 2 ({4,5,6,7}) *)
      val h = GraphHierarchy.fromParentArray {
        clusterCount = 3,
        clusterParents = Vector.fromList [NONE, SOME 0, SOME 0],
        nodeClusters = Vector.fromList [1, 1, 1, 1, 2, 2, 2, 2]
      }
      val g = Graph.fromEdges Graph.Undirected {
        nodes = [0, 1, 2, 3, 4, 5, 6, 7],
        edges = [
          (0, 1, ()), (1, 2, ()), (2, 3, ()), (3, 0, ()),
          (4, 5, ()), (5, 6, ()), (6, 7, ()), (7, 4, ()),
          (0, 4, ())
        ]
      }
      val opts = withOverrides (GF.ClusterOrganic, 140, true, true, NONE, NONE, [], SOME h, GraphVizLimits.defaultLimits)
      val lay = GF.layout opts g

      fun findClusterBox cid =
        case GG.findCluster (lay, cid) of
          SOME cg => SOME (#box cg)
        | NONE => NONE
      val b1Opt = findClusterBox 1
      val b2Opt = findClusterBox 2
      val boxesSeparate =
        case (b1Opt, b2Opt) of
          (SOME b1, SOME b2) => not (Option.isSome (G.intersectBox (b1, b2)))
        | _ => false
      val nodesContained =
        case (b1Opt, b2Opt) of
          (SOME b1, SOME b2) =>
            List.all (fn u => G.containsPoint (b1, nodeCenter (lay, u))) [0, 1, 2, 3]
            andalso List.all (fn u => G.containsPoint (b2, nodeCenter (lay, u))) [4, 5, 6, 7]
        | _ => false
    in
      check ("ClusterOrganic generates cluster boxes containing members and separates disjoint clusters",
        allFiniteLayout lay
        andalso Vector.length (#clusters lay) = 3
        andalso boxesSeparate
        andalso nodesContained)
    end

  fun testSteppablePinningCoincidentAndLimits () =
    let
      val g = mkCycle 6
      val algs = [GF.FruchtermanReingold, GF.YifanHuSfdp, GF.Fmmm, GF.OpenOrd, GF.ClusterOrganic]

      val bitIdentical = List.all (fn alg =>
        let
          val opts = withOverrides (alg, 45, true, true, NONE, NONE, [], NONE, GraphVizLimits.defaultLimits)
          val layMono = GF.layout opts g
          val layStepped = GF.snapshot (GF.stepN (GF.init opts g, 45))
        in
          layoutBitEqual (layMono, layStepped)
        end) algs

      (* Coincident initial positions at origin *)
      val coinPos = SOME (List.tabulate (6, fn i => (i, G.origin)))
      val coinOk = List.all (fn alg =>
        let
          val opts = withOverrides (alg, 30, true, true, coinPos, NONE, [], NONE, GraphVizLimits.defaultLimits)
          val lay = GF.layout opts g
        in
          allFiniteLayout lay
          andalso G.dist (nodeCenter (lay, 0), nodeCenter (lay, 3)) > 1.0
        end) algs

      (* Pinned node check *)
      val pinOk = List.all (fn alg =>
        let
          val opts = withOverrides (alg, 30, true, true, NONE, NONE, [(0, G.pt (77.0, ~33.0))], NONE, GraphVizLimits.defaultLimits)
          val lay = GF.layout opts g
          val p0 = nodeCenter (lay, 0)
        in
          Real.== (#x p0, 77.0) andalso Real.== (#y p0, ~33.0)
        end) algs

      (* Limit exceeded check *)
      val smallLim : GraphVizLimits.limits = {
        maxNodes = 4, maxEdges = 100, maxDummyNodes = 100,
        maxQuadtreeDepth = 32, maxCrossings = 100, maxIterations = 100,
        minSoftening = 1.0e~4
      }
      val limRaised =
        (ignore (GF.init (withOverrides (GF.Fmmm, 10, true, true, NONE, NONE, [], NONE, smallLim)) g); false)
        handle GraphError.GraphError {code = GraphError.LimitExceeded, ...} => true
             | _ => false
    in
      check ("stepN vs layout is bit-identical across all 5 force and multilevel engines",
        bitIdentical);
      check ("coincident initial positions break ties deterministically with no NaN/Inf",
        coinOk);
      check ("pinnedPositions stay strictly fixed across all 5 force and multilevel engines",
        pinOk);
      check ("GraphVizLimits maxNodes raises LimitExceeded when exceeded",
        limRaised)
    end

  fun testMultilevelOverflowHardeningAndManyClusters () =
    let
      val g = mkCycle 10
      val base = GF.defaultOptions
      val extremeSfdpOpts : GF.options = {
        algorithm = GF.YifanHuSfdp,
        maxIterations = 25,
        tol = #tol base, seed = #seed base, edgeWeight = #edgeWeight base,
        defaultNodeSize = #defaultNodeSize base, defaultNodeShape = #defaultNodeShape base,
        nodeSize = #nodeSize base, nodeShape = #nodeShape base,
        initialPositions = NONE, warmStart = NONE,
        pinned = fn _ => false, pinnedPositions = [], hierarchy = NONE,
        limits = GraphVizLimits.defaultLimits,
        stress = #stress base, pivotMds = #pivotMds base, cola = #cola base,
        spectral = #spectral base, fr = #fr base,
        sfdp = {
          idealLengthPt = 50.0,
          coarsenTargetNodes = 2,
          coarsenMaxLevels = 500,
          barnesHutTheta = 0.8,
          repulsionExponent = 300.0,
          adaptiveStep = 0.9,
          stepFactor = 1.0
        },
        fmmm = #fmmm base, forceAtlas2 = #forceAtlas2 base,
        openOrd = #openOrd base, clusterOrganic = #clusterOrganic base
      }
      val laySfdp = GF.layout extremeSfdpOpts g

      (* 140 clusters (> 128 threshold) exercises Barnes-Hut + X-sweep cluster repulsion path *)
      val nClus = 140
      val gClus = Graph.fromEdges Graph.Undirected {
        nodes = List.tabulate (nClus, fn i => i),
        edges = List.tabulate (nClus - 1, fn i => (i, i + 1, ()))
      }
      val hMany = GraphHierarchy.fromParentArray {
        clusterCount = nClus + 1,
        clusterParents = Vector.tabulate (nClus + 1, fn c => if c = 0 then NONE else SOME 0),
        nodeClusters = Vector.tabulate (nClus, fn i => i + 1)
      }
      val optsMany = withOverrides (GF.ClusterOrganic, 12, true, true, NONE, NONE, [], SOME hMany, GraphVizLimits.defaultLimits)
      val layMany = GF.layout optsMany gClus
    in
      check ("YifanHuSfdp clamps extreme repulsionExponent and coarsenMaxLevels without NaN/Inf",
        allFiniteLayout laySfdp andalso Vector.length (#nodes laySfdp) = 10);
      check ("ClusterOrganic handles > 128 clusters cleanly via Barnes-Hut and sweep-line separation",
        allFiniteLayout layMany
        andalso Vector.length (#nodes layMany) = nClus
        andalso Vector.length (#clusters layMany) = nClus + 1)
    end

  val tests =
    Test.describe "graphviz/force-multilevel"
      [Test.it "fr-and-multilevel" testFrAndMultilevel,
       Test.it "openord-stages-and-clustering" testOpenOrdStagesAndClustering,
       Test.it "cluster-aware-organic" testClusterAwareOrganic,
       Test.it "steppable-pinning-coincident-and-limits" testSteppablePinningCoincidentAndLimits,
       Test.it "multilevel-overflow-hardening-and-many-clusters" testMultilevelOverflowHardeningAndManyClusters]
end

structure GraphForceMultilevelTestsMain =
  Main (struct val name = "graphviz/force-multilevel" val tests = GraphForceMultilevelTests.tests end)
val () = GraphForceMultilevelTestsMain.main ()
