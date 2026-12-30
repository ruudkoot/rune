(* libraries: test/unit collections color geom2d geom3d font image draw viz graph graphviz *)
(* Unit tests for ELK-style ports (sides, FixedSide/FixedOrder/FixedRatio/FixedPos
   constraints, border offsets, port-aware crossing minimization) and hyperedge
   bus/junction routing in GraphLayered. *)
structure GraphLayeredElkPortsTests =
struct
  val check = Expect.that
  structure G = Geom2d
  structure GL = GraphLayered
  structure GG = GraphGeom
  structure GP = GraphPort

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun approxPt (eps : real, p : G.point, q : G.point) : bool =
    approx (eps, #x p, #x q) andalso approx (eps, #y p, #y q)

  fun testPortSidesConstraintsAndAttachment () =
    let
      val g = Graph.fromEdges Graph.Directed {
        nodes = [0, 1, 2],
        edges = [(0, 1, ()), (0, 2, ())]
      }
      fun mkSpec (id, side, ord, rat, off, loc) : GP.port_spec = {
        id = id, side = side, order = ord, ratio = rat,
        borderOffsetPt = off, localOffset = loc, size = {width = 4.0, height = 4.0}
      }
      val opts : GL.options = {
        rankdir = GL.RankTB,
        cycleBreaker = GL.CycleGreedyFas,
        rankAssigner = GL.RankNetworkSimplex,
        crossingMinimizer = GL.CrossBarycenter,
        coordAssigner = GL.CoordBrandesKopf,
        edgeRouter = GL.RoutePolyline,
        nodesepPt = 24.0,
        ranksepPt = 40.0,
        clusterPaddingPt = 12.0,
        defaultNodeSize = {width = 60.0, height = 30.0},
        defaultNodeShape = GraphShape.Box,
        nodeSize = fn _ => {width = 60.0, height = 30.0},
        nodeShape = fn _ => GraphShape.Box,
        nodePorts = fn u =>
          if u = 0 then
            SOME {
              constraint = GP.PortsFixedRatio,
              ports = [
                mkSpec ("pL", GP.PortSouth, 0, SOME 0.25, 2.0, NONE),
                mkSpec ("pR", GP.PortSouth, 1, SOME 0.75, 2.0, NONE)
              ]
            }
          else if u = 1 then
            SOME {
              constraint = GP.PortsFixedPos,
              ports = [mkSpec ("in1", GP.PortNorth, 0, NONE, 0.0, SOME (G.vec (~5.0, ~15.0)))]
            }
          else
            SOME {
              constraint = GP.PortsFixedOrder,
              ports = [
                mkSpec ("inA", GP.PortNorth, 2, NONE, 0.0, NONE),
                mkSpec ("inB", GP.PortNorth, 1, NONE, 0.0, NONE)
              ]
            },
        edgePorts = fn e =>
          if e = 0 then SOME {srcPort = SOME "pR", dstPort = SOME "in1", weight = 1.0, minLen = 1}
          else if e = 1 then SOME {srcPort = SOME "pL", dstPort = SOME "inA", weight = 1.0, minLen = 1}
          else NONE,
        rankConstraints = [],
        hierarchy = NONE,
        hyperedges = [],
        swimlaneOrientation = GL.LaneNone,
        swimlanes = [],
        limits = GraphVizLimits.defaultLimits,
        crossingPasses = 16,
        phaseHooks = GL.defaultHooks
      }
      val res = GL.layoutWithResult opts g
      val lay = #layout res
      val n0 = valOf (GG.findNode (lay, 0))
      val n1 = valOf (GG.findNode (lay, 1))
      val n2 = valOf (GG.findNode (lay, 2))
      val pL = valOf (GG.findPort (lay, 0, "pL"))
      val pR = valOf (GG.findPort (lay, 0, "pR"))
      val pIn1 = valOf (GG.findPort (lay, 1, "in1"))
      val pInA = valOf (GG.findPort (lay, 2, "inA"))
      val pInB = valOf (GG.findPort (lay, 2, "inB"))
      val e0 = valOf (GG.findEdge (lay, 0))
      val e1 = valOf (GG.findEdge (lay, 1))
      val e0Start = G.segmentStart (List.hd (#segments e0))
      val e0End = G.segmentEnd (List.last (#segments e0))
      val e1Start = G.segmentStart (List.hd (#segments e1))
    in
      check ("PortsFixedRatio honors exact ratios and borderOffsetPt on PortSouth",
        approx (1.0e~5, #x (#pos pL), #minX (#box n0) + 0.25 * 60.0)
        andalso approx (1.0e~5, #y (#pos pL), #maxY (#box n0) + 2.0)
        andalso approx (1.0e~5, #x (#pos pR), #minX (#box n0) + 0.75 * 60.0));
      check ("PortsFixedPos honors exact localOffset relative to node center",
        approxPt (1.0e~5, #pos pIn1, G.addVec (#center n1, G.vec (~5.0, ~15.0))));
      check ("PortsFixedOrder orders inB (order 1) left of inA (order 2) along PortNorth",
        #x (#pos pInB) < #x (#pos pInA)
        andalso approx (1.0e~5, #y (#pos pInB), #minY (#box n2)));
      check ("port-aware crossing minimization places node 2 (pL) left of node 1 (pR)",
        #x (#center n2) < #x (#center n1) andalso #crossingCount res = 0);
      check ("routed edge endpoints attach exactly to resolved port positions",
        approxPt (1.0e~5, e0Start, #pos pR)
        andalso approxPt (1.0e~5, e0End, #pos pIn1)
        andalso approxPt (1.0e~5, e1Start, #pos pL))
    end

  fun testRankLrPortsAndHyperedges () =
    let
      val g = Graph.fromEdges Graph.Directed {
        nodes = [0, 1, 2, 3, 4],
        edges = [(0, 2, ())]
      }
      val hyp : GL.hyperedge_spec = {
        id = 100,
        sources = [0, 1],
        targets = [2, 3, 4]
      }
      val opts : GL.options = {
        rankdir = GL.RankLR,
        cycleBreaker = GL.CycleGreedyFas,
        rankAssigner = GL.RankNetworkSimplex,
        crossingMinimizer = GL.CrossBarycenter,
        coordAssigner = GL.CoordBrandesKopf,
        edgeRouter = GL.RouteOrthogonal,
        nodesepPt = 20.0,
        ranksepPt = 36.0,
        clusterPaddingPt = 10.0,
        defaultNodeSize = {width = 48.0, height = 28.0},
        defaultNodeShape = GraphShape.RoundedBox,
        nodeSize = fn _ => {width = 48.0, height = 28.0},
        nodeShape = fn _ => GraphShape.RoundedBox,
        nodePorts = fn u =>
          if u = 0 then
            SOME {
              constraint = GP.PortsFixedSide,
              ports = [{id = "eastOut", side = GP.PortEast, order = 0, ratio = SOME 0.5,
                        borderOffsetPt = 0.0, localOffset = NONE, size = {width = 4.0, height = 4.0}}]
            }
          else if u = 2 then
            SOME {
              constraint = GP.PortsFixedSide,
              ports = [{id = "westIn", side = GP.PortWest, order = 0, ratio = SOME 0.5,
                        borderOffsetPt = 0.0, localOffset = NONE, size = {width = 4.0, height = 4.0}}]
            }
          else NONE,
        edgePorts = fn e =>
          if e = 0 then SOME {srcPort = SOME "eastOut", dstPort = SOME "westIn", weight = 1.0, minLen = 1}
          else NONE,
        rankConstraints = [],
        hierarchy = NONE,
        hyperedges = [hyp],
        swimlaneOrientation = GL.LaneNone,
        swimlanes = [],
        limits = GraphVizLimits.defaultLimits,
        crossingPasses = 12,
        phaseHooks = GL.defaultHooks
      }
      val lay = GL.layout opts g
      val n0 = valOf (GG.findNode (lay, 0))
      val n2 = valOf (GG.findNode (lay, 2))
      val pOut = valOf (GG.findPort (lay, 0, "eastOut"))
      val pIn = valOf (GG.findPort (lay, 2, "westIn"))
      val hEdge = valOf (GG.findEdge (lay, 100))
    in
      check ("RankLR places PortEast on right border and PortWest on left border",
        approx (1.0e~5, #x (#pos pOut), #maxX (#box n0))
        andalso approx (1.0e~5, #x (#pos pIn), #minX (#box n2))
        andalso #x (#center n0) < #x (#center n2));
      check ("hyperedge emits bus segments and junctionPoints without exposing synthetic junction node",
        Vector.length (#nodes lay) = 5
        andalso not (List.null (#junctionPoints hEdge))
        andalso List.length (#segments hEdge) >= 5)
    end

  fun testRankRlFreePortMappingAndHyperedgeLimits () =
    let
      (* RankRL with PortFree/PortsFree ports: outgoing edge 0 -> 1 flows RIGHT-TO-LEFT,
         so source port on node 0 must map to PortWest (minX) and target port on node 1 to PortEast (maxX)! *)
      val g = Graph.fromEdges Graph.Directed {
        nodes = [0, 1],
        edges = [(0, 1, ())]
      }
      val freeSpec : string -> GP.port_spec = fn id => {
        id = id, side = GP.PortFree, order = 0, ratio = NONE,
        borderOffsetPt = 0.0, localOffset = NONE, size = {width = 4.0, height = 4.0}
      }
      val rlLay = GL.layout {
        rankdir = GL.RankRL,
        cycleBreaker = GL.CycleGreedyFas,
        rankAssigner = GL.RankNetworkSimplex,
        crossingMinimizer = GL.CrossBarycenter,
        coordAssigner = GL.CoordBrandesKopf,
        edgeRouter = GL.RoutePolyline,
        nodesepPt = 20.0, ranksepPt = 40.0, clusterPaddingPt = 10.0,
        defaultNodeSize = {width = 40.0, height = 24.0},
        defaultNodeShape = GraphShape.Box,
        nodeSize = fn _ => {width = 40.0, height = 24.0},
        nodeShape = fn _ => GraphShape.Box,
        nodePorts = fn u =>
          if u = 0 then SOME {constraint = GP.PortsFree, ports = [freeSpec "out"]}
          else SOME {constraint = GP.PortsFree, ports = [freeSpec "in"]},
        edgePorts = fn _ => SOME {srcPort = SOME "out", dstPort = SOME "in", weight = 1.0, minLen = 1},
        rankConstraints = [], hierarchy = NONE, hyperedges = [],
        swimlaneOrientation = GL.LaneNone, swimlanes = [],
        limits = GraphVizLimits.defaultLimits, crossingPasses = 8,
        phaseHooks = GL.defaultHooks
      } g
      val n0 = valOf (GG.findNode (rlLay, 0))
      val n1 = valOf (GG.findNode (rlLay, 1))
      val pOut = valOf (GG.findPort (rlLay, 0, "out"))
      val pIn = valOf (GG.findPort (rlLay, 1, "in"))

      (* Hyperedge synthetic edge limit enforcement *)
      val gHyp = Graph.fromEdges Graph.Directed {nodes = [0, 1, 2, 3], edges = []}
      val tightLim : GraphVizLimits.limits = {
        maxNodes = 10, maxEdges = 2, maxDummyNodes = 100,
        maxQuadtreeDepth = 32, maxCrossings = 100, maxIterations = 100,
        minSoftening = 1.0e~4
      }
      val hypRejected =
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
          rankConstraints = [], hierarchy = NONE,
          hyperedges = [{id = 99, sources = [0, 1], targets = [2, 3]}],
          swimlaneOrientation = GL.LaneNone, swimlanes = [],
          limits = tightLim, crossingPasses = 8, phaseHooks = GL.defaultHooks
        } gHyp); false)
        handle GraphError.GraphError {code = GraphError.LimitExceeded, ...} => true
             | _ => false
    in
      check ("RankRL free-port side mapping places outgoing port on West and incoming port on East",
        #x (#center n0) > #x (#center n1)
        andalso #side pOut = GP.PortWest
        andalso #side pIn = GP.PortEast
        andalso approx (1.0e~5, #x (#pos pOut), #minX (#box n0))
        andalso approx (1.0e~5, #x (#pos pIn), #maxX (#box n1)));
      check ("hyperedge synthetic edge count enforces GraphVizLimits.maxEdges",
        hypRejected)
    end

  val tests =
    Test.describe "graphviz/layered-elk-ports"
      [Test.it "port-sides-constraints-and-attachment" testPortSidesConstraintsAndAttachment,
       Test.it "rank-lr-ports-and-hyperedges" testRankLrPortsAndHyperedges,
       Test.it "rank-rl-free-port-mapping-and-hyperedge-limits" testRankRlFreePortMappingAndHyperedgeLimits]
end

structure GraphLayeredElkPortsTestsMain =
  Main (struct val name = "graphviz/layered-elk-ports" val tests = GraphLayeredElkPortsTests.tests end)
val () = GraphLayeredElkPortsTestsMain.main ()