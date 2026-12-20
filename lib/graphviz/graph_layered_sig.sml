(* Modular 5-phase Sugiyama hierarchical and layered layout engine with
   Network Simplex ranking, Brandes-Kopf coordinate assignment, ELK ports,
   compound hierarchies, hyperedges, and swimlanes.

   Area: Graphics *)
signature GRAPH_LAYERED =
sig
  (* ---- Configuration types ---- *)

  (* Primary rank flow direction for layered graph layout. *)
  datatype rankdir =
      RankTB (* Top-to-bottom rank progression. *)
    | RankBT (* Bottom-to-top rank progression. *)
    | RankLR (* Left-to-right rank progression. *)
    | RankRL (* Right-to-left rank progression. *)

  (* Phase 1 cycle-breaking strategy producing an acyclic orientation. *)
  datatype cycle_breaker =
      CycleGreedyFas                       (* Eades-Lin-Smyth greedy feedback arc set heuristic. *)
    | CycleDfs                             (* Iterative DFS back-edge reversal. *)
    | CycleUserReversed of Graph.edge_id list (* Reverse listed edges first, then break any residual cycles. *)

  (* Phase 2 rank/layer assignment strategy. *)
  datatype rank_assigner =
      RankNetworkSimplex                   (* Gansner-Koutsofios-North-Vo network simplex via GraphFlow. *)
    | RankCoffmanGraham of {maxWidth : int} (* Coffman-Graham layer-width-bounded rank assignment. *)
    | RankLongestPath                      (* Topological longest-path rank assignment. *)

  (* Phase 3 layer crossing-minimization heuristic. *)
  datatype crossing_minimizer =
      CrossBarycenter (* Weighted barycenter sweeps with transpose polish. *)
    | CrossMedian     (* Weighted median sweeps with transpose polish. *)
    | CrossSifting    (* Global per-node sifting across intra-layer positions. *)
    | CrossTranspose  (* Adjacent-exchange transpose passes until local optimum. *)

  (* Phase 4 horizontal coordinate assignment strategy. *)
  datatype coord_assigner =
      CoordBrandesKopf   (* Balanced 4-pass Brandes-Kopf linear-time coordinate assignment. *)
    | CoordNetworkSimplex (* Minimum weighted edge-length compaction via GraphFlow.networkSimplex. *)

  (* Phase 5 edge routing style across layered ranks and dummy chains. *)
  datatype edge_router =
      RoutePolyline   (* Piecewise-linear polylines through dummy bend points. *)
    | RouteSpline     (* Smooth cubic Bezier splines through layer anchors. *)
    | RouteOrthogonal (* Manhattan orthogonal channel routing with bend points. *)

  (* Explicit Graphviz-style node rank constraint. *)
  datatype rank_constraint =
      RankSame of Graph.node_id list   (* Force all listed nodes onto the same rank. *)
    | RankMin of Graph.node_id list    (* Constrain listed nodes to the minimum rank. *)
    | RankMax of Graph.node_id list    (* Constrain listed nodes to the maximum rank. *)
    | RankSource of Graph.node_id list (* Place listed nodes at rank 0 ahead of non-sources. *)
    | RankSink of Graph.node_id list   (* Place listed nodes at maximum rank below non-sinks. *)

  (* Orientation of yFiles-style contiguous swimlane bands. *)
  datatype swimlane_orientation =
      LaneNone       (* Disable swimlane partitioning. *)
    | LaneHorizontal (* Horizontal bands (rank bands in TB/BT, transverse bands in LR/RL). *)
    | LaneVertical   (* Vertical bands (transverse bands in TB/BT, rank bands in LR/RL). *)

  (* single swimlane band partitioning nodes into a contiguous ordered region.

     Figure: yFiles-style horizontal swimlane partitioning with labeled lanes and cross-lane DAG edges.

         let
           val book = FontBook.default ()
           val g = Graph.fromEdges Graph.Directed {
             nodes = [0, 1, 2, 3, 4, 5],
             edges = [(0, 1, ()), (1, 2, ()), (0, 3, ()), (3, 4, ()), (2, 5, ()), (4, 5, ())]
           }
           val lanes = [
             {id = 0, label = "Client", order = 0, nodes = [0, 3], minSizePt = 44.0},
             {id = 1, label = "Service", order = 1, nodes = [1, 4], minSizePt = 44.0},
             {id = 2, label = "Store", order = 2, nodes = [2, 5], minSizePt = 44.0}
           ]
           val opts : options = {
             rankdir = RankLR,
             cycleBreaker = #cycleBreaker defaultOptions,
             rankAssigner = #rankAssigner defaultOptions,
             crossingMinimizer = #crossingMinimizer defaultOptions,
             coordAssigner = #coordAssigner defaultOptions,
             edgeRouter = RoutePolyline,
             nodesepPt = 18.0,
             ranksepPt = 36.0,
             clusterPaddingPt = 12.0,
             defaultNodeSize = {width = 36.0, height = 22.0},
             defaultNodeShape = GraphShape.RoundedBox,
             nodeSize = fn _ => {width = 36.0, height = 22.0},
             nodeShape = fn _ => GraphShape.RoundedBox,
             nodePorts = fn _ => NONE,
             edgePorts = fn _ => NONE,
             rankConstraints = [],
             hierarchy = NONE,
             hyperedges = [],
             swimlaneOrientation = LaneHorizontal,
             swimlanes = lanes,
             limits = GraphVizLimits.defaultLimits,
             crossingPasses = #crossingPasses defaultOptions,
             phaseHooks = defaultHooks
           }
           val res = layoutWithResult opts g
           val lay = GraphGeom.translateLayout (18.0, 26.0) (#layout res)
           val laneCols = [Color.fromRgb8 (242, 246, 253), Color.fromRgb8 (242, 250, 245), Color.fromRgb8 (252, 247, 238)]
           val laneNodes = List.map (fn (lid, b0 : Geom2d.box) =>
             let
               val b = {minX = #minX b0 + 18.0, minY = #minY b0 + 26.0, maxX = #maxX b0 + 18.0, maxY = #maxY b0 + 26.0}
               val col = List.nth (laneCols, lid mod 3)
               val rect = Draw.FillAndStroke {
                 contours = DrawPath.rect b, rule = Draw.NonZero,
                 fill = Draw.Solid col,
                 style = {widthPt = 0.8, cap = DrawPath.CapButt, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0},
                 stroke = Draw.Solid (Color.fromRgb8 (175, 185, 200))
               }
               val title = #label (List.nth (lanes, lid))
               val p = FontLayout.layoutParagraph {
                 book = book, typeface = FontBook.latinModernPair, sizePt = 8.0, maxWidthPt = NONE,
                 lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
                 wrap = FontLayout.NoWrap, align = FontLayout.AlignLeft, tabularNums = true
               } title
               val lbl = Draw.Paragraph {origin = Geom2d.pt (#minX b + 6.0, #minY b + 4.0), paragraph = p, paint = Draw.Solid (Color.fromRgb8 (55, 70, 95))}
             in
               Draw.Group [rect, lbl]
             end) (#swimlaneBounds res)
           val eSty = {widthPt = 1.2, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
           val nSty = {widthPt = 1.1, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
           val edgeNodes = Vector.foldr (fn (eg : GraphGeom.edge_geom, acc) =>
             Draw.Stroke {contours = [#segments eg], style = eSty, paint = Draw.Solid (Color.fromRgb8 (65, 92, 130))} :: acc) [] (#edges lay)
           val nodeNodes = Vector.foldr (fn (ng : GraphGeom.node_geom, acc) =>
             GraphShape.render {
               shape = #shape ng, box = #box ng,
               fill = SOME (Draw.Solid Color.white),
               stroke = SOME (Draw.Solid (Color.fromRgb8 (45, 85, 145))),
               strokeStyle = nSty
             } :: acc) [] (#nodes lay)
           val hdr = FontLayout.layoutParagraph {
             book = book, typeface = FontBook.latinModernPair, sizePt = 9.0, maxWidthPt = NONE,
             lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
             wrap = FontLayout.NoWrap, align = FontLayout.AlignLeft, tabularNums = true
           } "Swimlane Layered Layout"
         in
           {
             widthPt = #widthPt (#layout res) + 36.0,
             heightPt = #heightPt (#layout res) + 42.0,
             background = SOME Color.white,
             root = Draw.Group (
               [Draw.Paragraph {origin = Geom2d.pt (18.0, 7.0), paragraph = hdr, paint = Draw.Solid Color.black}]
               @ laneNodes @ edgeNodes @ nodeNodes)
           }
         end *)
  type swimlane_spec = {
    id : int,
    label : string,
    order : int,
    nodes : Graph.node_id list,
    minSizePt : real
  }

  (* Multi-terminal hyperedge routed through a shared orthogonal bus junction. *)
  type hyperedge_spec = {
    id : int,
    sources : Graph.node_id list,
    targets : Graph.node_id list
  }

  (* Per-node ELK port constraint mode and declared port specifications.

     Figure: Left-to-right ELK port-constrained compound hierarchy with fixed-order ports and nested clusters.

         let
           val book = FontBook.default ()
           val g = Graph.fromEdges Graph.Directed {
             nodes = [0, 1, 2, 3],
             edges = [(0, 1, ()), (0, 2, ()), (1, 3, ()), (2, 3, ())]
           }
           val h = GraphHierarchy.fromTree {
             root = 0,
             children = fn 0 => [1] | _ => [],
             nodeCluster = fn 1 => 1 | 2 => 1 | _ => 0,
             clusterCount = 2,
             nodeCount = 4
           }
           fun mkPort (pid, side, ord) : GraphPort.port_spec = {
             id = pid, side = side, order = ord, ratio = NONE,
             borderOffsetPt = 0.0, localOffset = NONE, size = {width = 5.0, height = 5.0}
           }
           val opts : options = {
             rankdir = RankLR,
             cycleBreaker = #cycleBreaker defaultOptions,
             rankAssigner = #rankAssigner defaultOptions,
             crossingMinimizer = #crossingMinimizer defaultOptions,
             coordAssigner = #coordAssigner defaultOptions,
             edgeRouter = RouteOrthogonal,
             nodesepPt = 20.0,
             ranksepPt = 38.0,
             clusterPaddingPt = 12.0,
             defaultNodeSize = {width = 36.0, height = 28.0},
             defaultNodeShape = GraphShape.RoundedBox,
             nodeSize = fn _ => {width = 36.0, height = 28.0},
             nodeShape = fn _ => GraphShape.RoundedBox,
             nodePorts = fn
               0 => SOME {constraint = GraphPort.PortsFixedOrder, ports = [mkPort ("o1", GraphPort.PortEast, 0), mkPort ("o2", GraphPort.PortEast, 1)]}
             | 3 => SOME {constraint = GraphPort.PortsFixedOrder, ports = [mkPort ("i1", GraphPort.PortWest, 0), mkPort ("i2", GraphPort.PortWest, 1)]}
             | _ => SOME {constraint = GraphPort.PortsFixedSide, ports = [mkPort ("in", GraphPort.PortWest, 0), mkPort ("out", GraphPort.PortEast, 0)]},
             edgePorts = fn
               0 => SOME {srcPort = SOME "o1", dstPort = SOME "in", weight = 1.0, minLen = 1}
             | 1 => SOME {srcPort = SOME "o2", dstPort = SOME "in", weight = 1.0, minLen = 1}
             | 2 => SOME {srcPort = SOME "out", dstPort = SOME "i1", weight = 1.0, minLen = 1}
             | _ => SOME {srcPort = SOME "out", dstPort = SOME "i2", weight = 1.0, minLen = 1},
             rankConstraints = [],
             hierarchy = SOME h,
             hyperedges = [],
             swimlaneOrientation = LaneNone,
             swimlanes = [],
             limits = GraphVizLimits.defaultLimits,
             crossingPasses = #crossingPasses defaultOptions,
             phaseHooks = defaultHooks
           }
           val lay0 = layout opts g
           val lay = GraphGeom.translateLayout (18.0, 24.0) lay0
           val clusNodes = Vector.foldr (fn (cg : GraphGeom.cluster_geom, acc) =>
             Draw.FillAndStroke {
               contours = DrawPath.roundedRect (#box cg, 5.0, 5.0),
               rule = Draw.NonZero,
               fill = Draw.Solid (Color.fromRgb8 (242, 247, 254)),
               style = {widthPt = 0.9, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [4.0, 3.0], dashOffset = 0.0},
               stroke = Draw.Solid (Color.fromRgb8 (120, 150, 195))
             } :: acc) [] (#clusters lay)
           val eSty = {widthPt = 1.3, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
           val nSty = {widthPt = 1.1, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
           val edgeNodes = Vector.foldr (fn (eg : GraphGeom.edge_geom, acc) =>
             Draw.Stroke {contours = [#segments eg], style = eSty, paint = Draw.Solid (Color.fromRgb8 (60, 88, 130))} :: acc) [] (#edges lay)
           val nodeNodes = Vector.foldr (fn (ng : GraphGeom.node_geom, acc) =>
             GraphShape.render {
               shape = #shape ng, box = #box ng,
               fill = SOME (Draw.Solid (Color.fromRgb8 (236, 243, 252))),
               stroke = SOME (Draw.Solid (Color.fromRgb8 (45, 85, 145))),
               strokeStyle = nSty
             } :: acc) [] (#nodes lay)
           val portNodes = Vector.foldr (fn (pg : GraphGeom.port_geom, acc) =>
             Draw.FillAndStroke {
               contours = DrawPath.rect {minX = #x (#pos pg) - 2.5, minY = #y (#pos pg) - 2.5, maxX = #x (#pos pg) + 2.5, maxY = #y (#pos pg) + 2.5},
               rule = Draw.NonZero,
               fill = Draw.Solid (Color.fromRgb8 (225, 110, 50)),
               style = {widthPt = 0.6, cap = DrawPath.CapButt, join = DrawPath.JoinMiter 4.0, dash = [], dashOffset = 0.0},
               stroke = Draw.Solid Color.white
             } :: acc) [] (#ports lay)
           val hdr = FontLayout.layoutParagraph {
             book = book, typeface = FontBook.latinModernPair, sizePt = 9.0, maxWidthPt = NONE,
             lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
             wrap = FontLayout.NoWrap, align = FontLayout.AlignLeft, tabularNums = true
           } "ELK Port-Constrained Compound Hierarchy"
         in
           {
             widthPt = #widthPt lay0 + 36.0,
             heightPt = #heightPt lay0 + 38.0,
             background = SOME Color.white,
             root = Draw.Group (
               [Draw.Paragraph {origin = Geom2d.pt (18.0, 6.0), paragraph = hdr, paint = Draw.Solid Color.black}]
               @ clusNodes @ edgeNodes @ nodeNodes @ portNodes)
           }
         end *)
  type node_port_config = {
    constraint : GraphPort.port_constraint,
    ports : GraphPort.port_spec list
  }

  (* Per-edge port attachments, rank weight, and minimum rank span. *)
  type edge_port_config = {
    srcPort : GraphPort.port_id option,
    dstPort : GraphPort.port_id option,
    weight : real,
    minLen : int
  }

  (* ---- Modular 5-phase Sugiyama types ---- *)

  (* Normalized directed edge record passed between modular Sugiyama phases. *)
  type topo_edge = {
    edge : Graph.edge_id,
    src : Graph.node_id,
    dst : Graph.node_id,
    directed : bool,
    minLen : int,
    weight : real
  }

  (* Normalized topology graph input for modular phase functions and hooks. *)
  type topo_graph = {
    nodes : Graph.node_id list,
    edges : topo_edge list
  }

  (* Phase 1 output recording reversed edge ids and acyclic DAG edges. *)
  type cycle_result = {
    reversedEdges : Graph.edge_id list,
    dagEdges : topo_edge list
  }

  (* Phase 2 output mapping each vertex to its non-negative integer rank. *)
  type rank_result = {
    ranks : (Graph.node_id * int) list,
    maxRank : int
  }

  (* Intermediate dummy vertex splitting a multi-rank edge segment. *)
  type dummy_node = {
    dummyId : int,
    edge : Graph.edge_id,
    rank : int,
    widthPt : real,
    heightPt : real
  }

  (* Entry inside a layer ordered left-to-right in canonical orientation. *)
  datatype layer_item =
      RealNode of Graph.node_id (* Original graph vertex. *)
    | DummyNode of int          (* Dummy bend vertex indexed into `#dummies`. *)

  (* Phase 3 output containing ordered layer lists, dummy nodes, and crossing count. *)
  type order_result = {
    layers : layer_item list vector,
    dummies : dummy_node vector,
    crossings : int
  }

  (* Phase 4 output containing resolved node, port, cluster, and dummy coordinates. *)
  type coord_result = {
    nodes : GraphGeom.node_geom vector,
    ports : GraphGeom.port_geom vector,
    clusters : GraphGeom.cluster_geom vector,
    dummyPositions : (int * Geom2d.point) list
  }

  (* Swappable OGDF/TikZ-style phase overrides; `NONE` invokes the built-in phase. *)
  type phase_hooks = {
    onCycleBreak : (topo_graph -> cycle_result) option,
    onRankAssign : (topo_graph * cycle_result -> rank_result) option,
    onCrossingMin : (topo_graph * cycle_result * rank_result -> order_result) option,
    onCoordAssign : (topo_graph * cycle_result * rank_result * order_result -> coord_result) option,
    onEdgeRoute : (topo_graph * cycle_result * order_result * coord_result -> GraphGeom.edge_geom vector) option
  }

  (* Complete configuration record for hierarchical and layered layout. *)
  type options = {
    rankdir : rankdir,
    cycleBreaker : cycle_breaker,
    rankAssigner : rank_assigner,
    crossingMinimizer : crossing_minimizer,
    coordAssigner : coord_assigner,
    edgeRouter : edge_router,
    nodesepPt : real,
    ranksepPt : real,
    clusterPaddingPt : real,
    defaultNodeSize : Geom2d.size,
    defaultNodeShape : GraphShape.t,
    nodeSize : Graph.node_id -> Geom2d.size,
    nodeShape : Graph.node_id -> GraphShape.t,
    nodePorts : Graph.node_id -> node_port_config option,
    edgePorts : Graph.edge_id -> edge_port_config option,
    rankConstraints : rank_constraint list,
    hierarchy : GraphHierarchy.t option,
    hyperedges : hyperedge_spec list,
    swimlaneOrientation : swimlane_orientation,
    swimlanes : swimlane_spec list,
    limits : GraphVizLimits.limits,
    crossingPasses : int,
    phaseHooks : phase_hooks
  }

  (* Detailed layered layout result including intermediate structural metadata.

     Figure: Layered Sugiyama DAG layout with Network Simplex ranking, Brandes-Kopf coordinates, and cubic spline routing.

         let
           val _ = FontBook.default ()
           val g = Graph.fromEdges Graph.Directed {
             nodes = [0, 1, 2, 3, 4, 5],
             edges = [(0, 1, ()), (0, 2, ()), (1, 3, ()), (2, 3, ()), (2, 4, ()), (3, 5, ()), (4, 5, ()), (0, 5, ())]
           }
           val res = layoutWithResult defaultOptions g
           val lay = #layout res
           val margin = 20.0
           val shifted = GraphGeom.translateLayout (margin, margin) lay
           val w = #widthPt lay + 2.0 * margin
           val h = #heightPt lay + 2.0 * margin
           val edgeNodes = Vector.foldr (fn (eg : GraphGeom.edge_geom, acc) =>
             Draw.Stroke {
               contours = [#segments eg],
               style = {widthPt = 1.4, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0},
               paint = Draw.Solid (Color.fromRgb8 (70, 95, 130))
             } :: acc) [] (#edges shifted)
           val nodeNodes = Vector.foldr (fn (ng : GraphGeom.node_geom, acc) =>
             GraphShape.render {
               shape = #shape ng,
               box = #box ng,
               fill = SOME (Draw.Solid (Color.fromRgb8 (236, 243, 252))),
               stroke = SOME (Draw.Solid (Color.fromRgb8 (45, 85, 145))),
               strokeStyle = {widthPt = 1.2, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
             } :: acc) [] (#nodes shifted)
         in
           {
             widthPt = w,
             heightPt = h,
             background = SOME Color.white,
             root = Draw.Group (edgeNodes @ nodeNodes)
           }
         end *)
  type result = {
    layout : GraphGeom.layout,
    reversedEdges : Graph.edge_id list,
    nodeRanks : (Graph.node_id * int) list,
    layerOrder : layer_item list vector,
    dummyCount : int,
    crossingCount : int,
    swimlaneBounds : (int * Geom2d.box) list
  }

  (* ---- Defaults ---- *)

  (* Empty `phase_hooks` selecting all built-in Sugiyama phases.

     Example: `not (Option.isSome (#onCycleBreak defaultHooks))` *)
  val defaultHooks : phase_hooks

  (* Default options: `RankTB`, `CycleGreedyFas`, `RankNetworkSimplex`, `CrossBarycenter`, `CoordBrandesKopf`, and `RouteSpline`.

     Example: `#rankdir defaultOptions = RankTB andalso Real.== (#nodesepPt defaultOptions, 24.0)` *)
  val defaultOptions : options

  (* ---- High-level layout entry points ---- *)

  (* `layout opts g` computes a complete 2D layered layout for graph `g`.

     Raises: `GraphError.GraphError` on invalid options, negative sizes, or exceeded limits (`maxNodes`, `maxEdges`, `maxDummyNodes`).

     Example: `let val g = Graph.fromEdges Graph.Directed {nodes = [0, 1, 2], edges = [(0, 1, ()), (1, 2, ())]} val lay = layout defaultOptions g in Vector.length (#nodes lay) = 3 andalso Vector.length (#edges lay) = 2 end` *)
  val layout : options -> ('n, 'e) Graph.t -> GraphGeom.layout

  (* `layoutWithResult opts g` computes the 2D layered layout plus reversed edges, ranks, layer orders, dummy counts, crossings, and swimlane bounds.

     Raises: `GraphError.GraphError` on invalid options, negative sizes, or exceeded limits (`maxNodes`, `maxEdges`, `maxDummyNodes`).

     Example: `let val g = Graph.fromEdges Graph.Directed {nodes = [0, 1, 2], edges = [(0, 1, ()), (1, 2, ()), (2, 0, ())]} val r = layoutWithResult defaultOptions g in List.length (#reversedEdges r) >= 1 andalso Vector.length (#nodes (#layout r)) = 3 end` *)
  val layoutWithResult : options -> ('n, 'e) Graph.t -> result

  (* ---- Modular Sugiyama phase functions ---- *)

  (* `toTopoGraph opts g` extracts a normalized topology graph from `g` using edge weights and minimum lengths from `opts`.

     Example: `let val g = Graph.fromEdges Graph.Directed {nodes = [0, 1], edges = [(0, 1, ())]} val tg = toTopoGraph defaultOptions g in List.length (#nodes tg) = 2 andalso List.length (#edges tg) = 1 end` *)
  val toTopoGraph : options -> ('n, 'e) Graph.t -> topo_graph

  (* `breakCycles strategy tg` executes Sugiyama Phase 1 to produce an acyclic `dagEdges` orientation.

     Example: `let val tg = {nodes = [0, 1, 2], edges = [{edge = 0, src = 0, dst = 1, directed = true, minLen = 1, weight = 1.0}, {edge = 1, src = 1, dst = 2, directed = true, minLen = 1, weight = 1.0}, {edge = 2, src = 2, dst = 0, directed = true, minLen = 1, weight = 1.0}]} in List.length (#reversedEdges (breakCycles CycleGreedyFas tg)) = 1 end` *)
  val breakCycles : cycle_breaker -> topo_graph -> cycle_result

  (* `assignRanks strategy constraints (tg, cyc)` executes Sugiyama Phase 2 to assign non-negative integer node ranks.

     Example: `let val tg = {nodes = [0, 1, 2], edges = [{edge = 0, src = 0, dst = 1, directed = true, minLen = 1, weight = 1.0}, {edge = 1, src = 1, dst = 2, directed = true, minLen = 1, weight = 1.0}]} val cyc = breakCycles CycleGreedyFas tg val rr = assignRanks RankNetworkSimplex [] (tg, cyc) in #maxRank rr = 2 end` *)
  val assignRanks : rank_assigner -> rank_constraint list -> topo_graph * cycle_result -> rank_result

  (* `minimizeCrossings strategy lim (tg, cyc, rr)` inserts dummy chains up to `#maxDummyNodes lim` and minimizes layer crossings.

     Raises: `GraphError.GraphError` with `LimitExceeded` if dummy count exceeds `#maxDummyNodes lim`.

     Example: `let val tg = {nodes = [0, 1, 2], edges = [{edge = 0, src = 0, dst = 1, directed = true, minLen = 1, weight = 1.0}, {edge = 1, src = 1, dst = 2, directed = true, minLen = 1, weight = 1.0}, {edge = 2, src = 0, dst = 2, directed = true, minLen = 1, weight = 1.0}]} val cyc = breakCycles CycleGreedyFas tg val rr = assignRanks RankNetworkSimplex [] (tg, cyc) val ord = minimizeCrossings CrossBarycenter GraphVizLimits.defaultLimits (tg, cyc, rr) in Vector.length (#dummies ord) >= 1 end` *)
  val minimizeCrossings : crossing_minimizer -> GraphVizLimits.limits -> topo_graph * cycle_result * rank_result -> order_result

  (* `assignCoords strategy opts (tg, cyc, rr, ord)` executes Sugiyama Phase 4 to compute 2D node, port, cluster, and dummy coordinates.

     Example: `let val tg = {nodes = [0, 1], edges = [{edge = 0, src = 0, dst = 1, directed = true, minLen = 1, weight = 1.0}]} val cyc = breakCycles CycleGreedyFas tg val rr = assignRanks RankNetworkSimplex [] (tg, cyc) val ord = minimizeCrossings CrossBarycenter GraphVizLimits.defaultLimits (tg, cyc, rr) val cr = assignCoords CoordBrandesKopf defaultOptions (tg, cyc, rr, ord) in Vector.length (#nodes cr) = 2 end` *)
  val assignCoords : coord_assigner -> options -> topo_graph * cycle_result * rank_result * order_result -> coord_result

  (* `routeEdges strategy opts (tg, cyc, ord, cr)` executes Sugiyama Phase 5 to route polyline, spline, or orthogonal edges and ports.

     Example: `let val tg = {nodes = [0, 1], edges = [{edge = 0, src = 0, dst = 1, directed = true, minLen = 1, weight = 1.0}]} val cyc = breakCycles CycleGreedyFas tg val rr = assignRanks RankNetworkSimplex [] (tg, cyc) val ord = minimizeCrossings CrossBarycenter GraphVizLimits.defaultLimits (tg, cyc, rr) val cr = assignCoords CoordBrandesKopf defaultOptions (tg, cyc, rr, ord) val es = routeEdges RouteSpline defaultOptions (tg, cyc, ord, cr) in Vector.length es = 1 end` *)
  val routeEdges : edge_router -> options -> topo_graph * cycle_result * order_result * coord_result -> GraphGeom.edge_geom vector
end