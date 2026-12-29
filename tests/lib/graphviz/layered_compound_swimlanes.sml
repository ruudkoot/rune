(* libraries: test/unit collections color geom2d geom3d font image draw viz graph graphviz *)
(* Unit tests for nested compound containers (`GraphHierarchy.t`) with
   cross-hierarchy edges and yFiles-style horizontal/vertical swimlanes in
   `GraphLayered`. *)
structure GraphLayeredCompoundSwimlanesTests =
struct
  val check = Expect.that
  structure G = Geom2d
  structure GL = GraphLayered
  structure GG = GraphGeom
  structure GH = GraphHierarchy

  fun boxContains (outer : G.box, inner : G.box) : bool =
    #minX outer <= #minX inner + 1.0e~6
    andalso #minY outer <= #minY inner + 1.0e~6
    andalso #maxX outer >= #maxX inner - 1.0e~6
    andalso #maxY outer >= #maxY inner - 1.0e~6

  fun boxesDisjoint (a : G.box, b : G.box) : bool =
    case G.intersectBox (a, b) of
      NONE => true
    | SOME ov => (#maxX ov - #minX ov) <= 1.0e~6 orelse (#maxY ov - #minY ov) <= 1.0e~6

  fun testCompoundHierarchy () =
    let
      (* Hierarchy:
         0 = root
         1 = leftGroup (parent 0), containing 2 = subA (nodes 0, 1) and 3 = subB (nodes 2)
         4 = rightGroup (parent 0), containing nodes 3, 4 *)
      val h = GH.fromParentArray {
        clusterCount = 5,
        clusterParents = Vector.fromList [NONE, SOME 0, SOME 1, SOME 1, SOME 0],
        nodeClusters = Vector.fromList [2, 2, 3, 4, 4]
      }
      val g = Graph.fromEdges Graph.Directed {
        nodes = [0, 1, 2, 3, 4],
        edges = [(0, 1, ()), (0, 2, ()), (1, 3, ()), (2, 4, ()), (3, 4, ())]
      }
      val opts : GL.options = {
        rankdir = GL.RankTB,
        cycleBreaker = GL.CycleGreedyFas,
        rankAssigner = GL.RankNetworkSimplex,
        crossingMinimizer = GL.CrossBarycenter,
        coordAssigner = GL.CoordBrandesKopf,
        edgeRouter = GL.RouteSpline,
        nodesepPt = 20.0,
        ranksepPt = 36.0,
        clusterPaddingPt = 14.0,
        defaultNodeSize = {width = 44.0, height = 26.0},
        defaultNodeShape = GraphShape.RoundedBox,
        nodeSize = fn _ => {width = 44.0, height = 26.0},
        nodeShape = fn _ => GraphShape.RoundedBox,
        nodePorts = fn _ => NONE,
        edgePorts = fn _ => NONE,
        rankConstraints = [],
        hierarchy = SOME h,
        hyperedges = [],
        swimlaneOrientation = GL.LaneNone,
        swimlanes = [],
        limits = GraphVizLimits.defaultLimits,
        crossingPasses = 16,
        phaseHooks = GL.defaultHooks
      }
      val lay = GL.layout opts g
      val c0 = valOf (GG.findCluster (lay, 0))
      val c1 = valOf (GG.findCluster (lay, 1))
      val c2 = valOf (GG.findCluster (lay, 2))
      val c3 = valOf (GG.findCluster (lay, 3))
      val c4 = valOf (GG.findCluster (lay, 4))
      val n0 = valOf (GG.findNode (lay, 0))
      val n1 = valOf (GG.findNode (lay, 1))
      val n2 = valOf (GG.findNode (lay, 2))
      val n3 = valOf (GG.findNode (lay, 3))
      val n4 = valOf (GG.findNode (lay, 4))
    in
      check ("all 5 compound clusters are emitted with valid labelPos inside box",
        Vector.length (#clusters lay) = 5
        andalso Vector.all (fn (cg : GG.cluster_geom) =>
          case #labelPos cg of
            SOME lp => G.containsPoint (#box cg, lp)
          | NONE => false) (#clusters lay));
      check ("nested child clusters and member nodes are strictly contained within parent boxes",
        boxContains (#box c0, #box c1)
        andalso boxContains (#box c0, #box c4)
        andalso boxContains (#box c1, #box c2)
        andalso boxContains (#box c1, #box c3)
        andalso boxContains (#box c2, #box n0)
        andalso boxContains (#box c2, #box n1)
        andalso boxContains (#box c3, #box n2)
        andalso boxContains (#box c4, #box n3)
        andalso boxContains (#box c4, #box n4));
      check ("sibling sub-clusters subA and subB have disjoint boxes",
        boxesDisjoint (#box c2, #box c3))
    end

  fun testSwimlanesVerticalAndHorizontal () =
    let
      val g = Graph.fromEdges Graph.Directed {
        nodes = [0, 1, 2, 3, 4, 5],
        edges = [(0, 2, ()), (2, 4, ()), (4, 1, ()), (1, 3, ()), (3, 5, ()), (0, 5, ())]
      }
      val lanes : GL.swimlane_spec list = [
        {id = 10, label = "Lane A", order = 0, nodes = [0, 1], minSizePt = 90.0},
        {id = 11, label = "Lane B", order = 1, nodes = [2, 3], minSizePt = 90.0},
        {id = 12, label = "Lane C", order = 2, nodes = [4, 5], minSizePt = 90.0}
      ]
      fun mkOpts (rd, orient) : GL.options = {
        rankdir = rd,
        cycleBreaker = GL.CycleGreedyFas,
        rankAssigner = GL.RankNetworkSimplex,
        crossingMinimizer = GL.CrossBarycenter,
        coordAssigner = GL.CoordBrandesKopf,
        edgeRouter = GL.RoutePolyline,
        nodesepPt = 20.0,
        ranksepPt = 34.0,
        clusterPaddingPt = 12.0,
        defaultNodeSize = {width = 40.0, height = 24.0},
        defaultNodeShape = GraphShape.Box,
        nodeSize = fn _ => {width = 40.0, height = 24.0},
        nodeShape = fn _ => GraphShape.Box,
        nodePorts = fn _ => NONE,
        edgePorts = fn _ => NONE,
        rankConstraints = [],
        hierarchy = NONE,
        hyperedges = [],
        swimlaneOrientation = orient,
        swimlanes = lanes,
        limits = GraphVizLimits.defaultLimits,
        crossingPasses = 12,
        phaseHooks = GL.defaultHooks
      }

      (* Vertical swimlanes in RankTB -> transverse X bands *)
      val rVertTB = GL.layoutWithResult (mkOpts (GL.RankTB, GL.LaneVertical)) g
      val lVertTB = #layout rVertTB
      val bA = #2 (List.nth (#swimlaneBounds rVertTB, 0))
      val bB = #2 (List.nth (#swimlaneBounds rVertTB, 1))
      val bC = #2 (List.nth (#swimlaneBounds rVertTB, 2))

      (* Horizontal swimlanes in RankTB -> rank Y bands *)
      val rHorizTB = GL.layoutWithResult (mkOpts (GL.RankTB, GL.LaneHorizontal)) g
      val lHorizTB = #layout rHorizTB
      val hbA = #2 (List.nth (#swimlaneBounds rHorizTB, 0))
      val hbB = #2 (List.nth (#swimlaneBounds rHorizTB, 1))
      val hbC = #2 (List.nth (#swimlaneBounds rHorizTB, 2))

      (* Horizontal swimlanes in RankLR -> transverse Y bands *)
      val rHorizLR = GL.layoutWithResult (mkOpts (GL.RankLR, GL.LaneHorizontal)) g
      val lHorizLR = #layout rHorizLR
    in
      check ("LaneVertical in RankTB partitions nodes into ordered non-overlapping X swimlanes",
        boxesDisjoint (bA, bB) andalso boxesDisjoint (bB, bC)
        andalso (#maxX bA - #minX bA) >= 89.9
        andalso (#maxX bB - #minX bB) >= 89.9
        andalso (#maxX bC - #minX bC) >= 89.9
        andalso boxContains (bA, #box (valOf (GG.findNode (lVertTB, 0))))
        andalso boxContains (bA, #box (valOf (GG.findNode (lVertTB, 1))))
        andalso boxContains (bB, #box (valOf (GG.findNode (lVertTB, 2))))
        andalso boxContains (bB, #box (valOf (GG.findNode (lVertTB, 3))))
        andalso boxContains (bC, #box (valOf (GG.findNode (lVertTB, 4))))
        andalso boxContains (bC, #box (valOf (GG.findNode (lVertTB, 5)))));
      check ("LaneHorizontal in RankTB partitions nodes into ordered non-overlapping Y rank bands",
        boxesDisjoint (hbA, hbB) andalso boxesDisjoint (hbB, hbC)
        andalso (#maxY hbA - #minY hbA) >= 89.9
        andalso #y (#center (valOf (GG.findNode (lHorizTB, 0)))) < #y (#center (valOf (GG.findNode (lHorizTB, 2))))
        andalso #y (#center (valOf (GG.findNode (lHorizTB, 2)))) < #y (#center (valOf (GG.findNode (lHorizTB, 4)))));
      check ("LaneHorizontal in RankLR partitions nodes into ordered Y bands",
        #y (#center (valOf (GG.findNode (lHorizLR, 0)))) < #y (#center (valOf (GG.findNode (lHorizLR, 2))))
        andalso #y (#center (valOf (GG.findNode (lHorizLR, 2)))) < #y (#center (valOf (GG.findNode (lHorizLR, 4)))))
    end

  fun testSwimlaneCycleBreakingNoDoubleFlip () =
    let
      (* Rank-band swimlanes with backward feedback edge 2 -> 0 (lane 2 -> lane 0).
         Both CycleDfs and CycleGreedyFas must reverse 2 -> 0 once (not double-flip it)
         and preserve lane 0 < lane 1 < lane 2 Y ordering. *)
      val g = Graph.fromEdges Graph.Directed {
        nodes = [0, 1, 2],
        edges = [(0, 1, ()), (1, 2, ()), (2, 0, ())]
      }
      val lanes : GL.swimlane_spec list = [
        {id = 0, label = "L0", order = 0, nodes = [0], minSizePt = 40.0},
        {id = 1, label = "L1", order = 1, nodes = [1], minSizePt = 40.0},
        {id = 2, label = "L2", order = 2, nodes = [2], minSizePt = 40.0}
      ]
      fun runBreaker cb = GL.layoutWithResult {
        rankdir = GL.RankTB,
        cycleBreaker = cb,
        rankAssigner = GL.RankNetworkSimplex,
        crossingMinimizer = GL.CrossBarycenter,
        coordAssigner = GL.CoordBrandesKopf,
        edgeRouter = GL.RoutePolyline,
        nodesepPt = 20.0, ranksepPt = 36.0, clusterPaddingPt = 10.0,
        defaultNodeSize = {width = 40.0, height = 24.0},
        defaultNodeShape = GraphShape.Box,
        nodeSize = fn _ => {width = 40.0, height = 24.0},
        nodeShape = fn _ => GraphShape.Box,
        nodePorts = fn _ => NONE, edgePorts = fn _ => NONE,
        rankConstraints = [], hierarchy = NONE, hyperedges = [],
        swimlaneOrientation = GL.LaneHorizontal,
        swimlanes = lanes,
        limits = GraphVizLimits.defaultLimits,
        crossingPasses = 8,
        phaseHooks = GL.defaultHooks
      } g
      val rDfs = runBreaker GL.CycleDfs
      val rGreedy = runBreaker GL.CycleGreedyFas
      fun yOf (res : GL.result, u) = #y (#center (valOf (GG.findNode (#layout res, u))))
    in
      check ("rank-band swimlane cycle breaking reverses backward lane edge cleanly under CycleDfs and CycleGreedyFas",
        not (List.null (#reversedEdges rDfs))
        andalso not (List.null (#reversedEdges rGreedy))
        andalso yOf (rDfs, 0) < yOf (rDfs, 1) andalso yOf (rDfs, 1) < yOf (rDfs, 2)
        andalso yOf (rGreedy, 0) < yOf (rGreedy, 1) andalso yOf (rGreedy, 1) < yOf (rGreedy, 2))
    end

  val tests =
    Test.describe "graphviz/layered-compound-swimlanes"
      [Test.it "compound-hierarchy" testCompoundHierarchy,
       Test.it "swimlanes-vertical-and-horizontal" testSwimlanesVerticalAndHorizontal,
       Test.it "swimlane-cycle-breaking-no-double-flip" testSwimlaneCycleBreakingNoDoubleFlip]
end

structure GraphLayeredCompoundSwimlanesTestsMain =
  Main (struct val name = "graphviz/layered-compound-swimlanes" val tests = GraphLayeredCompoundSwimlanesTests.tests end)
val () = GraphLayeredCompoundSwimlanesTestsMain.main ()