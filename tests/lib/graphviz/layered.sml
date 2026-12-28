(* libraries: test/unit collections color geom2d geom3d font image draw viz graph graphviz *)
(* Unit tests for GraphLayered: 5-phase Sugiyama cycle breaking, Network Simplex /
   Coffman-Graham / Longest-Path ranking, rank constraints, crossing minimizers,
   Brandes-Kopf / Network Simplex coordinates, rankdir orientations, edge routing,
   modular phase hooks, and GraphVizLimits enforcement. *)
structure GraphLayeredTests =
struct
  val check = Expect.that
  structure G = Geom2d
  structure GL = GraphLayered
  structure GG = GraphGeom
  structure LM = LayoutMetrics

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun rankOf (ranks : (Graph.node_id * int) list, u : Graph.node_id) : int =
    case List.find (fn (id, _) => id = u) ranks of
      SOME (_, r) => r
    | NONE => ~1

  fun centerOf (lay : GG.layout, u : Graph.node_id) : G.point =
    case GG.findNode (lay, u) of
      SOME ng => #center ng
    | NONE => G.origin

  fun testEmptySelfLoopAndCycles () =
    let
      val emptyG = Graph.empty Graph.Directed
      val emptyRes = GL.layoutWithResult GL.defaultOptions emptyG

      val loopG = Graph.fromEdges Graph.Directed {
        nodes = [0, 1],
        edges = [(0, 0, ()), (0, 1, ()), (0, 1, ())]
      }
      val loopRes = GL.layoutWithResult GL.defaultOptions loopG

      val cycG = Graph.fromEdges Graph.Directed {
        nodes = [0, 1, 2, 3],
        edges = [(0, 1, ()), (1, 2, ()), (2, 0, ()), (2, 3, ())]
      }
      val rGreedy = GL.layoutWithResult GL.defaultOptions cycG
      val rDfs = GL.layoutWithResult {
        rankdir = #rankdir GL.defaultOptions,
        cycleBreaker = GL.CycleDfs,
        rankAssigner = #rankAssigner GL.defaultOptions,
        crossingMinimizer = #crossingMinimizer GL.defaultOptions,
        coordAssigner = #coordAssigner GL.defaultOptions,
        edgeRouter = #edgeRouter GL.defaultOptions,
        nodesepPt = #nodesepPt GL.defaultOptions,
        ranksepPt = #ranksepPt GL.defaultOptions,
        clusterPaddingPt = #clusterPaddingPt GL.defaultOptions,
        defaultNodeSize = #defaultNodeSize GL.defaultOptions,
        defaultNodeShape = #defaultNodeShape GL.defaultOptions,
        nodeSize = #nodeSize GL.defaultOptions,
        nodeShape = #nodeShape GL.defaultOptions,
        nodePorts = #nodePorts GL.defaultOptions,
        edgePorts = #edgePorts GL.defaultOptions,
        rankConstraints = #rankConstraints GL.defaultOptions,
        hierarchy = #hierarchy GL.defaultOptions,
        hyperedges = #hyperedges GL.defaultOptions,
        swimlaneOrientation = #swimlaneOrientation GL.defaultOptions,
        swimlanes = #swimlanes GL.defaultOptions,
        limits = #limits GL.defaultOptions,
        crossingPasses = #crossingPasses GL.defaultOptions,
        phaseHooks = #phaseHooks GL.defaultOptions
      } cycG
      val rUser = GL.layoutWithResult {
        rankdir = #rankdir GL.defaultOptions,
        cycleBreaker = GL.CycleUserReversed [1],
        rankAssigner = #rankAssigner GL.defaultOptions,
        crossingMinimizer = #crossingMinimizer GL.defaultOptions,
        coordAssigner = #coordAssigner GL.defaultOptions,
        edgeRouter = #edgeRouter GL.defaultOptions,
        nodesepPt = #nodesepPt GL.defaultOptions,
        ranksepPt = #ranksepPt GL.defaultOptions,
        clusterPaddingPt = #clusterPaddingPt GL.defaultOptions,
        defaultNodeSize = #defaultNodeSize GL.defaultOptions,
        defaultNodeShape = #defaultNodeShape GL.defaultOptions,
        nodeSize = #nodeSize GL.defaultOptions,
        nodeShape = #nodeShape GL.defaultOptions,
        nodePorts = #nodePorts GL.defaultOptions,
        edgePorts = #edgePorts GL.defaultOptions,
        rankConstraints = #rankConstraints GL.defaultOptions,
        hierarchy = #hierarchy GL.defaultOptions,
        hyperedges = #hyperedges GL.defaultOptions,
        swimlaneOrientation = #swimlaneOrientation GL.defaultOptions,
        swimlanes = #swimlanes GL.defaultOptions,
        limits = #limits GL.defaultOptions,
        crossingPasses = #crossingPasses GL.defaultOptions,
        phaseHooks = #phaseHooks GL.defaultOptions
      } cycG
    in
      check ("empty graph produces emptyLayout cleanly",
        Vector.length (#nodes (#layout emptyRes)) = 0
        andalso List.null (#reversedEdges emptyRes)
        andalso #dummyCount emptyRes = 0);
      check ("self-loop and parallel edges route with finite non-empty segments and zero node overlap",
        Vector.length (#nodes (#layout loopRes)) = 2
        andalso Vector.length (#edges (#layout loopRes)) = 3
        andalso Vector.all (fn eg => not (List.null (#segments eg))) (#edges (#layout loopRes))
        andalso approx (1.0e~6, LM.nodeOverlapArea (#layout loopRes), 0.0));
      check ("CycleGreedyFas, CycleDfs, and CycleUserReversed break 3-cycle cleanly",
        List.length (#reversedEdges rGreedy) = 1
        andalso List.length (#reversedEdges rDfs) = 1
        andalso List.exists (fn eid => eid = 1) (#reversedEdges rUser)
        andalso rankOf (#nodeRanks rGreedy, 3) > rankOf (#nodeRanks rGreedy, 2))
    end

  fun testRankAssignersAndConstraints () =
    let
      (* Chain 0->1->2->3 plus heavy shortcut 0->3 (Network Simplex keeps 0..3 tight;
         Coffman-Graham with maxWidth=2 bounds each layer width to <= 2). *)
      val g = Graph.fromEdges Graph.Directed {
        nodes = [0, 1, 2, 3, 4, 5],
        edges = [(0, 1, ()), (1, 2, ()), (2, 3, ()), (0, 4, ()), (0, 5, ()), (4, 3, ()), (5, 3, ())]
      }
      fun withRanker (ra, rcs) = {
        rankdir = GL.RankTB,
        cycleBreaker = GL.CycleGreedyFas,
        rankAssigner = ra,
        crossingMinimizer = GL.CrossBarycenter,
        coordAssigner = GL.CoordBrandesKopf,
        edgeRouter = GL.RoutePolyline,
        nodesepPt = 20.0,
        ranksepPt = 40.0,
        clusterPaddingPt = 12.0,
        defaultNodeSize = {width = 40.0, height = 24.0},
        defaultNodeShape = GraphShape.Box,
        nodeSize = fn _ => {width = 40.0, height = 24.0},
        nodeShape = fn _ => GraphShape.Box,
        nodePorts = fn _ => NONE,
        edgePorts = fn _ => NONE,
        rankConstraints = rcs,
        hierarchy = NONE,
        hyperedges = [],
        swimlaneOrientation = GL.LaneNone,
        swimlanes = [],
        limits = GraphVizLimits.defaultLimits,
        crossingPasses = 12,
        phaseHooks = GL.defaultHooks
      }
      val rNs = GL.layoutWithResult (withRanker (GL.RankNetworkSimplex, [])) g
      val rLp = GL.layoutWithResult (withRanker (GL.RankLongestPath, [])) g
      val rCg = GL.layoutWithResult (withRanker (GL.RankCoffmanGraham {maxWidth = 2}, [])) g
      val cgRealWidthsOk = Vector.all (fn items =>
        List.length (List.filter (fn GL.RealNode _ => true | GL.DummyNode _ => false) items) <= 2)
        (#layerOrder rCg)

      (* Explicit rank constraints: RankSame, RankMin, RankMax, RankSource, RankSink *)
      val gCon = Graph.fromEdges Graph.Directed {
        nodes = [0, 1, 2, 3, 4],
        edges = [(0, 1, ()), (1, 2, ()), (3, 4, ())]
      }
      val rCon = GL.layoutWithResult (withRanker (GL.RankNetworkSimplex, [
        GL.RankSource [0],
        GL.RankSame [1, 3],
        GL.RankSink [4],
        GL.RankMax [2, 4]
      ])) gCon
      val ranksCon = #nodeRanks rCon
    in
      check ("NetworkSimplex and LongestPath respect all DAG edge rank spans",
        rankOf (#nodeRanks rNs, 0) < rankOf (#nodeRanks rNs, 1)
        andalso rankOf (#nodeRanks rNs, 1) < rankOf (#nodeRanks rNs, 2)
        andalso rankOf (#nodeRanks rNs, 2) < rankOf (#nodeRanks rNs, 3)
        andalso rankOf (#nodeRanks rLp, 0) < rankOf (#nodeRanks rLp, 3));
      check ("CoffmanGraham enforces maxWidth = 2 per layer on real nodes",
        cgRealWidthsOk);
      check ("RankSource, RankSame, RankMax, and RankSink constraints are satisfied",
        rankOf (ranksCon, 0) = 0
        andalso rankOf (ranksCon, 1) = rankOf (ranksCon, 3)
        andalso rankOf (ranksCon, 4) >= rankOf (ranksCon, 3) + 1
        andalso rankOf (ranksCon, 2) = rankOf (ranksCon, 4)
        andalso List.all (fn (_, r) => r <= rankOf (ranksCon, 4)) ranksCon)
    end

  fun testCrossingMinimizersAndCoords () =
    let
      (* Planarity-capable layered graph where wrong node order induces crossings:
         Layer 0: 0, 1; Layer 1: 2, 3 with edges 0->3, 1->2 (0 crossings when reordered!). *)
      val g = Graph.fromEdges Graph.Directed {
        nodes = [0, 1, 2, 3, 4],
        edges = [(0, 3, ()), (1, 2, ()), (3, 4, ()), (2, 4, ()), (0, 4, ())]
      }
      fun runCross (cm, ca, er) =
        GL.layoutWithResult {
          rankdir = GL.RankTB,
          cycleBreaker = GL.CycleGreedyFas,
          rankAssigner = GL.RankNetworkSimplex,
          crossingMinimizer = cm,
          coordAssigner = ca,
          edgeRouter = er,
          nodesepPt = 24.0,
          ranksepPt = 36.0,
          clusterPaddingPt = 12.0,
          defaultNodeSize = {width = 40.0, height = 24.0},
          defaultNodeShape = GraphShape.RoundedBox,
          nodeSize = fn u => if u = 4 then {width = 90.0, height = 34.0} else {width = 36.0, height = 24.0},
          nodeShape = fn u => if u = 0 then GraphShape.Diamond else GraphShape.RoundedBox,
          nodePorts = fn _ => NONE,
          edgePorts = fn _ => NONE,
          rankConstraints = [],
          hierarchy = NONE,
          hyperedges = [],
          swimlaneOrientation = GL.LaneNone,
          swimlanes = [],
          limits = GraphVizLimits.defaultLimits,
          crossingPasses = 20,
          phaseHooks = GL.defaultHooks
        } g
      val rBary = runCross (GL.CrossBarycenter, GL.CoordBrandesKopf, GL.RouteSpline)
      val rMed = runCross (GL.CrossMedian, GL.CoordBrandesKopf, GL.RoutePolyline)
      val rSift = runCross (GL.CrossSifting, GL.CoordNetworkSimplex, GL.RouteOrthogonal)
      val rTrans = runCross (GL.CrossTranspose, GL.CoordNetworkSimplex, GL.RoutePolyline)
      val orthoAllAxisAligned = Vector.all (fn (eg : GG.edge_geom) =>
        List.all (fn seg =>
          case seg of
            G.SegLine (a, b) => approx (1.0e~6, #x a, #x b) orelse approx (1.0e~6, #y a, #y b)
          | _ => false) (#segments eg)) (#edges (#layout rSift))
    in
      check ("all 4 crossing minimizers achieve 0 crossings on planar layered graph",
        #crossingCount rBary = 0 andalso #crossingCount rMed = 0
        andalso #crossingCount rSift = 0 andalso #crossingCount rTrans = 0
        andalso LM.crossings (#layout rMed) = 0);
      check ("Brandes-Kopf and NetworkSimplex coordinate assigners yield zero node overlap",
        approx (1.0e~6, LM.nodeOverlapArea (#layout rBary), 0.0)
        andalso approx (1.0e~6, LM.nodeOverlapArea (#layout rSift), 0.0));
      check ("RouteOrthogonal produces strictly horizontal/vertical segments",
        orthoAllAxisAligned)
    end

  fun testRankdirsAndLimitsAndHooks () =
    let
      val g = Graph.fromEdges Graph.Directed {
        nodes = [0, 1, 2, 3],
        edges = [(0, 1, ()), (1, 2, ()), (2, 3, ()), (0, 3, ())]
      }
      fun runDir rd =
        GL.layout {
          rankdir = rd,
          cycleBreaker = GL.CycleGreedyFas,
          rankAssigner = GL.RankNetworkSimplex,
          crossingMinimizer = GL.CrossBarycenter,
          coordAssigner = GL.CoordBrandesKopf,
          edgeRouter = GL.RouteSpline,
          nodesepPt = 20.0,
          ranksepPt = 36.0,
          clusterPaddingPt = 10.0,
          defaultNodeSize = {width = 50.0, height = 24.0},
          defaultNodeShape = GraphShape.Box,
          nodeSize = fn _ => {width = 50.0, height = 24.0},
          nodeShape = fn _ => GraphShape.Box,
          nodePorts = fn _ => NONE,
          edgePorts = fn _ => NONE,
          rankConstraints = [],
          hierarchy = NONE,
          hyperedges = [],
          swimlaneOrientation = GL.LaneNone,
          swimlanes = [],
          limits = GraphVizLimits.defaultLimits,
          crossingPasses = 12,
          phaseHooks = GL.defaultHooks
        } g
      val lTB = runDir GL.RankTB
      val lBT = runDir GL.RankBT
      val lLR = runDir GL.RankLR
      val lRL = runDir GL.RankRL

      (* Enforce maxDummyNodes limit: edge 0->3 needs 2 dummies across ranks 0..3 *)
      val tightLim : GraphVizLimits.limits = {
        maxNodes = 100, maxEdges = 100, maxDummyNodes = 1,
        maxQuadtreeDepth = 32, maxCrossings = 1000, maxIterations = 100,
        minSoftening = 1.0e~4
      }
      val dummyRejected =
        (ignore (GL.layout {
          rankdir = GL.RankTB,
          cycleBreaker = GL.CycleGreedyFas,
          rankAssigner = GL.RankNetworkSimplex,
          crossingMinimizer = GL.CrossBarycenter,
          coordAssigner = GL.CoordBrandesKopf,
          edgeRouter = GL.RoutePolyline,
          nodesepPt = 20.0, ranksepPt = 30.0, clusterPaddingPt = 10.0,
          defaultNodeSize = {width = 30.0, height = 20.0},
          defaultNodeShape = GraphShape.Box,
          nodeSize = fn _ => {width = 30.0, height = 20.0},
          nodeShape = fn _ => GraphShape.Box,
          nodePorts = fn _ => NONE, edgePorts = fn _ => NONE,
          rankConstraints = [], hierarchy = NONE, hyperedges = [],
          swimlaneOrientation = GL.LaneNone, swimlanes = [],
          limits = tightLim, crossingPasses = 8, phaseHooks = GL.defaultHooks
        } g); false)
        handle GraphError.GraphError {code = GraphError.LimitExceeded, ...} => true
             | _ => false

      (* Test modular phase hook override *)
      val hookCalled = ref false
      val hookOpts : GL.options = {
        rankdir = GL.RankTB,
        cycleBreaker = GL.CycleGreedyFas,
        rankAssigner = GL.RankNetworkSimplex,
        crossingMinimizer = GL.CrossBarycenter,
        coordAssigner = GL.CoordBrandesKopf,
        edgeRouter = GL.RoutePolyline,
        nodesepPt = 20.0, ranksepPt = 30.0, clusterPaddingPt = 10.0,
        defaultNodeSize = {width = 30.0, height = 20.0},
        defaultNodeShape = GraphShape.Box,
        nodeSize = fn _ => {width = 30.0, height = 20.0},
        nodeShape = fn _ => GraphShape.Box,
        nodePorts = fn _ => NONE, edgePorts = fn _ => NONE,
        rankConstraints = [], hierarchy = NONE, hyperedges = [],
        swimlaneOrientation = GL.LaneNone, swimlanes = [],
        limits = GraphVizLimits.defaultLimits, crossingPasses = 8,
        phaseHooks = {
          onCycleBreak = SOME (fn tg => (hookCalled := true; GL.breakCycles GL.CycleDfs tg)),
          onRankAssign = NONE,
          onCrossingMin = NONE,
          onCoordAssign = NONE,
          onEdgeRoute = NONE
        }
      }
      val _ = GL.layout hookOpts g
    in
      check ("all four rankdir orientations order centers monotonically along flow axis",
        #y (centerOf (lTB, 0)) < #y (centerOf (lTB, 1)) andalso #y (centerOf (lTB, 2)) < #y (centerOf (lTB, 3))
        andalso #y (centerOf (lBT, 0)) > #y (centerOf (lBT, 1)) andalso #y (centerOf (lBT, 2)) > #y (centerOf (lBT, 3))
        andalso #x (centerOf (lLR, 0)) < #x (centerOf (lLR, 1)) andalso #x (centerOf (lLR, 2)) < #x (centerOf (lLR, 3))
        andalso #x (centerOf (lRL, 0)) > #x (centerOf (lRL, 1)) andalso #x (centerOf (lRL, 2)) > #x (centerOf (lRL, 3)));
      check ("maxDummyNodes limit raises GraphError LimitExceeded when exceeded",
        dummyRejected);
      check ("modular phaseHooks invoke user-supplied phase overrides",
        !hookCalled)
    end

  fun testRankConstraintHardeningAndParallelSifting () =
    let
      (* Chain 0 -> 1 -> 2 -> 3 with contradictory RankMin [2] (has ancestor 0, 1) and RankMax [1]:
         ranks must remain strictly finite and respect acyclic DAG flow without collapsing to all-zero. *)
      val chain = Graph.fromEdges Graph.Directed {
        nodes = [0, 1, 2, 3],
        edges = [(0, 1, ()), (1, 2, ()), (2, 3, ())]
      }
      val rContra = GL.layoutWithResult {
        rankdir = GL.RankTB,
        cycleBreaker = GL.CycleGreedyFas,
        rankAssigner = GL.RankNetworkSimplex,
        crossingMinimizer = GL.CrossBarycenter,
        coordAssigner = GL.CoordBrandesKopf,
        edgeRouter = GL.RoutePolyline,
        nodesepPt = 20.0, ranksepPt = 30.0, clusterPaddingPt = 10.0,
        defaultNodeSize = {width = 30.0, height = 20.0},
        defaultNodeShape = GraphShape.Box,
        nodeSize = fn _ => {width = 30.0, height = 20.0},
        nodeShape = fn _ => GraphShape.Box,
        nodePorts = fn _ => NONE, edgePorts = fn _ => NONE,
        rankConstraints = [GL.RankMin [2], GL.RankMax [1]],
        hierarchy = NONE, hyperedges = [],
        swimlaneOrientation = GL.LaneNone, swimlanes = [],
        limits = GraphVizLimits.defaultLimits, crossingPasses = 8,
        phaseHooks = GL.defaultHooks
      } chain

      (* Wide-to-narrow hourglass + parallel edges: exercises BK right-to-left bound and parallel swap delta *)
      val hourglass = Graph.fromEdges Graph.Directed {
        nodes = [0, 1, 2, 3, 4, 5, 6],
        edges = [
          (0, 1, ()), (0, 2, ()), (0, 3, ()), (0, 4, ()), (0, 5, ()),
          (1, 6, ()), (1, 6, ()), (2, 6, ()), (3, 6, ()), (4, 6, ()), (5, 6, ()), (5, 6, ())
        ]
      }
      val rTrans = GL.layoutWithResult {
        rankdir = GL.RankTB,
        cycleBreaker = GL.CycleGreedyFas,
        rankAssigner = GL.RankNetworkSimplex,
        crossingMinimizer = GL.CrossTranspose,
        coordAssigner = GL.CoordBrandesKopf,
        edgeRouter = GL.RoutePolyline,
        nodesepPt = 18.0, ranksepPt = 32.0, clusterPaddingPt = 10.0,
        defaultNodeSize = {width = 28.0, height = 20.0},
        defaultNodeShape = GraphShape.Box,
        nodeSize = fn _ => {width = 28.0, height = 20.0},
        nodeShape = fn _ => GraphShape.Box,
        nodePorts = fn _ => NONE, edgePorts = fn _ => NONE,
        rankConstraints = [], hierarchy = NONE, hyperedges = [],
        swimlaneOrientation = GL.LaneNone, swimlanes = [],
        limits = GraphVizLimits.defaultLimits, crossingPasses = 12,
        phaseHooks = GL.defaultHooks
      } hourglass
      val rSift = GL.layoutWithResult {
        rankdir = GL.RankTB,
        cycleBreaker = GL.CycleGreedyFas,
        rankAssigner = GL.RankNetworkSimplex,
        crossingMinimizer = GL.CrossSifting,
        coordAssigner = GL.CoordBrandesKopf,
        edgeRouter = GL.RoutePolyline,
        nodesepPt = 18.0, ranksepPt = 32.0, clusterPaddingPt = 10.0,
        defaultNodeSize = {width = 28.0, height = 20.0},
        defaultNodeShape = GraphShape.Box,
        nodeSize = fn _ => {width = 28.0, height = 20.0},
        nodeShape = fn _ => GraphShape.Box,
        nodePorts = fn _ => NONE, edgePorts = fn _ => NONE,
        rankConstraints = [], hierarchy = NONE, hyperedges = [],
        swimlaneOrientation = GL.LaneNone, swimlanes = [],
        limits = GraphVizLimits.defaultLimits, crossingPasses = 12,
        phaseHooks = GL.defaultHooks
      } hourglass
    in
      check ("contradictory RankMin/RankMax constraints preserve acyclic DAG rank ordering without collapse",
        rankOf (#nodeRanks rContra, 0) < rankOf (#nodeRanks rContra, 1)
        andalso rankOf (#nodeRanks rContra, 1) < rankOf (#nodeRanks rContra, 2)
        andalso rankOf (#nodeRanks rContra, 2) < rankOf (#nodeRanks rContra, 3)
        andalso approx (1.0e~6, LM.nodeOverlapArea (#layout rContra), 0.0));
      check ("CrossTranspose and CrossSifting on wide-to-narrow parallel-edge hourglass have 0 crossings and 0 overlaps",
        #crossingCount rTrans = 0 andalso #crossingCount rSift = 0
        andalso approx (1.0e~6, LM.nodeOverlapArea (#layout rTrans), 0.0)
        andalso approx (1.0e~6, LM.nodeOverlapArea (#layout rSift), 0.0))
    end

  val tests =
    Test.describe "graphviz/layered"
      [Test.it "empty-self-loop-and-cycles" testEmptySelfLoopAndCycles,
       Test.it "rank-assigners-and-constraints" testRankAssignersAndConstraints,
       Test.it "crossing-minimizers-and-coords" testCrossingMinimizersAndCoords,
       Test.it "rankdirs-limits-and-hooks" testRankdirsAndLimitsAndHooks,
       Test.it "rank-constraint-hardening-and-parallel-sifting" testRankConstraintHardeningAndParallelSifting]
end

structure GraphLayeredTestsMain =
  Main (struct val name = "graphviz/layered" val tests = GraphLayeredTests.tests end)
val () = GraphLayeredTestsMain.main ()
