(* Modular 5-phase Sugiyama hierarchical and layered layout engine with
   Network Simplex ranking, Brandes-Kopf coordinate assignment, ELK ports,
   compound hierarchies, hyperedges, and swimlanes.

   Implements: GRAPH_LAYERED *)
structure GraphLayered :> GRAPH_LAYERED =
struct
  structure G = Geom2d

  (* ---- Public types ---- *)

  datatype rankdir =
      RankTB
    | RankBT
    | RankLR
    | RankRL

  datatype cycle_breaker =
      CycleGreedyFas
    | CycleDfs
    | CycleUserReversed of Graph.edge_id list

  datatype rank_assigner =
      RankNetworkSimplex
    | RankCoffmanGraham of {maxWidth : int}
    | RankLongestPath

  datatype crossing_minimizer =
      CrossBarycenter
    | CrossMedian
    | CrossSifting
    | CrossTranspose

  datatype coord_assigner =
      CoordBrandesKopf
    | CoordNetworkSimplex

  datatype edge_router =
      RoutePolyline
    | RouteSpline
    | RouteOrthogonal

  datatype rank_constraint =
      RankSame of Graph.node_id list
    | RankMin of Graph.node_id list
    | RankMax of Graph.node_id list
    | RankSource of Graph.node_id list
    | RankSink of Graph.node_id list

  datatype swimlane_orientation =
      LaneNone
    | LaneHorizontal
    | LaneVertical

  type swimlane_spec = {
    id : int,
    label : string,
    order : int,
    nodes : Graph.node_id list,
    minSizePt : real
  }

  type hyperedge_spec = {
    id : int,
    sources : Graph.node_id list,
    targets : Graph.node_id list
  }

  type node_port_config = {
    constraint : GraphPort.port_constraint,
    ports : GraphPort.port_spec list
  }

  type edge_port_config = {
    srcPort : GraphPort.port_id option,
    dstPort : GraphPort.port_id option,
    weight : real,
    minLen : int
  }

  type topo_edge = {
    edge : Graph.edge_id,
    src : Graph.node_id,
    dst : Graph.node_id,
    directed : bool,
    minLen : int,
    weight : real
  }

  type topo_graph = {
    nodes : Graph.node_id list,
    edges : topo_edge list
  }

  type cycle_result = {
    reversedEdges : Graph.edge_id list,
    dagEdges : topo_edge list
  }

  type rank_result = {
    ranks : (Graph.node_id * int) list,
    maxRank : int
  }

  type dummy_node = {
    dummyId : int,
    edge : Graph.edge_id,
    rank : int,
    widthPt : real,
    heightPt : real
  }

  datatype layer_item =
      RealNode of Graph.node_id
    | DummyNode of int

  type order_result = {
    layers : layer_item list vector,
    dummies : dummy_node vector,
    crossings : int
  }

  type coord_result = {
    nodes : GraphGeom.node_geom vector,
    ports : GraphGeom.port_geom vector,
    clusters : GraphGeom.cluster_geom vector,
    dummyPositions : (int * G.point) list
  }

  type phase_hooks = {
    onCycleBreak : (topo_graph -> cycle_result) option,
    onRankAssign : (topo_graph * cycle_result -> rank_result) option,
    onCrossingMin : (topo_graph * cycle_result * rank_result -> order_result) option,
    onCoordAssign : (topo_graph * cycle_result * rank_result * order_result -> coord_result) option,
    onEdgeRoute : (topo_graph * cycle_result * order_result * coord_result -> GraphGeom.edge_geom vector) option
  }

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
    defaultNodeSize : G.size,
    defaultNodeShape : GraphShape.t,
    nodeSize : Graph.node_id -> G.size,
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

  type result = {
    layout : GraphGeom.layout,
    reversedEdges : Graph.edge_id list,
    nodeRanks : (Graph.node_id * int) list,
    layerOrder : layer_item list vector,
    dummyCount : int,
    crossingCount : int,
    swimlaneBounds : (int * G.box) list
  }

  val defaultHooks : phase_hooks = {
    onCycleBreak = NONE,
    onRankAssign = NONE,
    onCrossingMin = NONE,
    onCoordAssign = NONE,
    onEdgeRoute = NONE
  }

  val defaultSize : G.size = {width = 54.0, height = 30.0}

  val defaultOptions : options = {
    rankdir = RankTB,
    cycleBreaker = CycleGreedyFas,
    rankAssigner = RankNetworkSimplex,
    crossingMinimizer = CrossBarycenter,
    coordAssigner = CoordBrandesKopf,
    edgeRouter = RouteSpline,
    nodesepPt = 24.0,
    ranksepPt = 42.0,
    clusterPaddingPt = 14.0,
    defaultNodeSize = defaultSize,
    defaultNodeShape = GraphShape.RoundedBox,
    nodeSize = fn _ => defaultSize,
    nodeShape = fn _ => GraphShape.RoundedBox,
    nodePorts = fn _ => NONE,
    edgePorts = fn _ => NONE,
    rankConstraints = [],
    hierarchy = NONE,
    hyperedges = [],
    swimlaneOrientation = LaneNone,
    swimlanes = [],
    limits = GraphVizLimits.defaultLimits,
    crossingPasses = 16,
    phaseHooks = defaultHooks
  }

  (* ---- General validation and helpers ---- *)

  fun checkFiniteNonNeg (x : real, what : string) : unit =
    if not (Real.isFinite x) orelse x < 0.0 then
      GraphError.fail (GraphError.InvalidArgument, what ^ " must be finite and non-negative")
    else ()

  fun validateOptions (opts : options) : unit =
    (GraphVizLimits.validate (#limits opts);
     checkFiniteNonNeg (#nodesepPt opts, "nodesepPt");
     checkFiniteNonNeg (#ranksepPt opts, "ranksepPt");
     checkFiniteNonNeg (#clusterPaddingPt opts, "clusterPaddingPt");
     checkFiniteNonNeg (#width (#defaultNodeSize opts), "defaultNodeSize.width");
     checkFiniteNonNeg (#height (#defaultNodeSize opts), "defaultNodeSize.height");
     if #crossingPasses opts < 0 then
       GraphError.fail (GraphError.InvalidArgument, "crossingPasses must be non-negative")
     else ())

  fun safeNodeSize (opts : options, u : Graph.node_id) : G.size =
    let
      val sz = (#nodeSize opts) u
      val def = #defaultNodeSize opts
      val w =
        if Real.isFinite (#width sz) andalso #width sz > 0.0 then #width sz
        else if Real.isFinite (#width def) andalso #width def > 0.0 then #width def
        else 36.0
      val h =
        if Real.isFinite (#height sz) andalso #height sz > 0.0 then #height sz
        else if Real.isFinite (#height def) andalso #height def > 0.0 then #height def
        else 24.0
    in
      {width = w, height = h}
    end

  fun isHorizontalDir (dir : rankdir) : bool =
    case dir of
      RankLR => true
    | RankRL => true
    | RankTB => false
    | RankBT => false

  (* Canonical coordinates have ranks increasing along +Y and intra-layer order
     increasing along +X. *)
  fun canonicalNodeSize (dir : rankdir, sz : G.size) : real * real =
    if isHorizontalDir dir then (#height sz, #width sz)
    else (#width sz, #height sz)

  fun userSideToCanon (dir : rankdir, side : GraphPort.port_side) : GraphPort.port_side =
    case (dir, side) of
      (_, GraphPort.PortFree) => GraphPort.PortFree
    | (RankTB, s) => s
    | (RankBT, GraphPort.PortNorth) => GraphPort.PortSouth
    | (RankBT, GraphPort.PortSouth) => GraphPort.PortNorth
    | (RankBT, s) => s
    | (RankLR, GraphPort.PortWest) => GraphPort.PortNorth
    | (RankLR, GraphPort.PortEast) => GraphPort.PortSouth
    | (RankLR, GraphPort.PortNorth) => GraphPort.PortWest
    | (RankLR, GraphPort.PortSouth) => GraphPort.PortEast
    | (RankRL, GraphPort.PortEast) => GraphPort.PortNorth
    | (RankRL, GraphPort.PortWest) => GraphPort.PortSouth
    | (RankRL, GraphPort.PortNorth) => GraphPort.PortWest
    | (RankRL, GraphPort.PortSouth) => GraphPort.PortEast

  fun canonSideToUser (dir : rankdir, side : GraphPort.port_side) : GraphPort.port_side =
    case (dir, side) of
      (_, GraphPort.PortFree) => GraphPort.PortFree
    | (RankTB, s) => s
    | (RankBT, GraphPort.PortNorth) => GraphPort.PortSouth
    | (RankBT, GraphPort.PortSouth) => GraphPort.PortNorth
    | (RankBT, s) => s
    | (RankLR, GraphPort.PortNorth) => GraphPort.PortWest
    | (RankLR, GraphPort.PortSouth) => GraphPort.PortEast
    | (RankLR, GraphPort.PortWest) => GraphPort.PortNorth
    | (RankLR, GraphPort.PortEast) => GraphPort.PortSouth
    | (RankRL, GraphPort.PortNorth) => GraphPort.PortEast
    | (RankRL, GraphPort.PortSouth) => GraphPort.PortWest
    | (RankRL, GraphPort.PortWest) => GraphPort.PortNorth
    | (RankRL, GraphPort.PortEast) => GraphPort.PortSouth

  fun worldBoxFromCanon (dir : rankdir, maxY : real, cb : G.box) : G.box =
    case dir of
      RankTB => cb
    | RankBT => {minX = #minX cb, minY = maxY - #maxY cb, maxX = #maxX cb, maxY = maxY - #minY cb}
    | RankLR => {minX = #minY cb, minY = #minX cb, maxX = #maxY cb, maxY = #maxX cb}
    | RankRL => {minX = maxY - #maxY cb, minY = #minX cb, maxX = maxY - #minY cb, maxY = #maxX cb}

  fun worldPtFromCanon (dir : rankdir, maxY : real, p : G.point) : G.point =
    case dir of
      RankTB => p
    | RankBT => G.pt (#x p, maxY - #y p)
    | RankLR => G.pt (#y p, #x p)
    | RankRL => G.pt (maxY - #y p, #x p)

  fun worldSegFromCanon (dir : rankdir, maxY : real, seg : G.segment) : G.segment =
    let fun f p = worldPtFromCanon (dir, maxY, p)
    in
      case seg of
        G.SegLine (a, b) => G.SegLine (f a, f b)
      | G.SegQuad (a, b, c) => G.SegQuad (f a, f b, f c)
      | G.SegCubic (a, b, c, d) => G.SegCubic (f a, f b, f c, f d)
      | G.SegArc a =>
          G.SegArc {
            from = f (#from a),
            rx = if isHorizontalDir dir then #ry a else #rx a,
            ry = if isHorizontalDir dir then #rx a else #ry a,
            xAxisRotationDeg = #xAxisRotationDeg a,
            largeArc = #largeArc a,
            sweep = #sweep a,
            to = f (#to a)
          }
    end

  fun buildNodeIndex (nodes : Graph.node_id list) : int * Graph.node_id vector * int IntMap.map =
    let
      val sorted = ListSort.sortUnique Int.compare nodes
      val vec = Vector.fromList sorted
      val n = Vector.length vec
      val (_, mp) = Vector.foldl (fn (nid, (i, m)) => (i + 1, IntMap.insert (m, nid, i))) (0, IntMap.empty) vec
    in
      (n, vec, mp)
    end

  fun toTopoGraph (opts : options) (g : ('n, 'e) Graph.t) : topo_graph =
    let
      val nodes = Graph.nodeIds g
      val edges = List.map (fn (eid, info) =>
        let
          val (ml, w) =
            case (#edgePorts opts) eid of
              SOME ep =>
                (Int.max (1, #minLen ep),
                 if Real.isFinite (#weight ep) andalso #weight ep > 0.0 then #weight ep else 1.0)
            | NONE => (1, 1.0)
        in
          {
            edge = eid,
            src = #src info,
            dst = #dst info,
            directed = #directed info,
            minLen = ml,
            weight = w
          }
        end) (Graph.edges g)
    in
      {nodes = nodes, edges = edges}
    end

  (* ---- Phase 1: Cycle removal ---- *)

  fun breakCyclesCore (strategy : cycle_breaker, laneOfNode : int IntMap.map option) (tg : topo_graph)
      : cycle_result =
    let
      val (n, denseToNode, nodeToDense) = buildNodeIndex (#nodes tg)
      fun idxOf u = IntMap.find (nodeToDense, u)
    in
      if n = 0 then {reversedEdges = [], dagEdges = []}
      else
        let
          (* Collect non-self-loop edges with valid endpoints *)
          val allEdges = List.mapPartial (fn (e : topo_edge) =>
            case (idxOf (#src e), idxOf (#dst e)) of
              (SOME u, SOME v) =>
                if u = v then NONE
                else SOME (u, v, e)
            | _ => NONE) (#edges tg)

          val reversedSet = ref IntSet.empty
          fun markReversed eid = reversedSet := IntSet.add (!reversedSet, eid)

          (* When horizontal/vertical rank-band swimlanes are active, edges going
             from a higher lane index to a lower lane index must be reversed first
             so lane constraints stay acyclic. *)
          val laneForced = ref IntSet.empty
          val () =
            case laneOfNode of
              NONE => ()
            | SOME lmap =>
                List.app (fn (u, v, e : topo_edge) =>
                  case (IntMap.find (lmap, Vector.sub (denseToNode, u)),
                        IntMap.find (lmap, Vector.sub (denseToNode, v))) of
                    (SOME lu, SOME lv) =>
                      if lu > lv then
                        (laneForced := IntSet.add (!laneForced, #edge e);
                         markReversed (#edge e))
                      else ()
                  | _ => ()) allEdges

          (* Keep original (u, v) orientation in allDirected so dfsBreak never double-flips laneForced edges. *)
          val allDirected = List.mapPartial (fn (u, v, e : topo_edge) =>
            if not (#directed e) then NONE
            else SOME (u, v, e)) allEdges

          (* Iterative DFS cycle breaker on directed edges *)
          fun dfsBreak (seedRev : IntSet.set, dirList : (int * int * topo_edge) list) : IntSet.set =
            let
              val adj = Array.array (n, [] : (int * Graph.edge_id) list)
              val () = List.app (fn (u0, v0, e : topo_edge) =>
                let
                  val isRev = IntSet.member (seedRev, #edge e)
                  val (u, v) = if isRev then (v0, u0) else (u0, v0)
                in
                  Array.update (adj, u, (v, #edge e) :: Array.sub (adj, u))
                end) dirList
              val () =
                let
                  fun revAdj i =
                    if i >= n then ()
                    else (Array.update (adj, i, List.rev (Array.sub (adj, i))); revAdj (i + 1))
                in revAdj 0 end
              val state = Array.array (n, 0) (* 0 = unvisited, 1 = active, 2 = done *)
              val outRev = ref seedRev
              fun dfsFrom root =
                let
                  val stk = ref [(root, Array.sub (adj, root))]
                  val () = Array.update (state, root, 1)
                  fun loop () =
                    case !stk of
                      [] => ()
                    | (u, []) :: rest =>
                        (Array.update (state, u, 2);
                         stk := rest;
                         loop ())
                    | (u, (v, eid) :: es) :: rest =>
                        (stk := (u, es) :: rest;
                         case Array.sub (state, v) of
                           0 =>
                             (Array.update (state, v, 1);
                              stk := (v, Array.sub (adj, v)) :: !stk;
                              loop ())
                         | 1 =>
                             (if IntSet.member (!outRev, eid) then
                                outRev := IntSet.remove (!outRev, eid)
                              else
                                outRev := IntSet.add (!outRev, eid);
                              loop ())
                         | _ => loop ())
                in
                  loop ()
                end
              fun scan i =
                if i >= n then ()
                else (if Array.sub (state, i) = 0 then dfsFrom i else (); scan (i + 1))
            in
              scan 0;
              !outRev
            end

          val dirRevSet =
            case strategy of
              CycleUserReversed revIds =>
                let
                  val s0 = List.foldl (fn (eid, s) => IntSet.add (s, eid)) (!reversedSet) revIds
                in
                  dfsBreak (s0, allDirected)
                end
            | CycleDfs => dfsBreak (!reversedSet, allDirected)
            | CycleGreedyFas =>
                if List.null allDirected then !reversedSet
                else
                  let
                    val csrEdges = List.map (fn (u, v, e : topo_edge) =>
                      if IntSet.member (!reversedSet, #edge e) then (v, u) else (u, v)) allDirected
                    val csr = GraphCsr.fromEdgesUnweighted {
                      direction = GraphCsr.Directed,
                      nodeCount = n,
                      edges = csrEdges
                    }
                    val fas = GraphTraverse.feedbackArcSet GraphTraverse.FasEadesLinSmyth (GraphCsr.fullView csr)
                    val fasIdxSet = List.foldl (fn (idx, s) => IntSet.add (s, idx)) IntSet.empty (#removedEdges fas)
                    val (_, s1) = List.foldl (fn ((_, _, e : topo_edge), (idx, s)) =>
                      let
                        val s' =
                          if IntSet.member (fasIdxSet, idx) then
                            (if IntSet.member (!laneForced, #edge e) then s
                             else IntSet.add (s, #edge e))
                          else s
                      in
                        (idx + 1, s')
                      end) (0, !reversedSet) allDirected
                  in
                    (* Verify acyclicity (handles parallel edge edge-cases) *)
                    dfsBreak (s1, allDirected)
                  end

          (* Compute topological order of directed DAG to orient undirected edges *)
          val dagDirEdges = List.mapPartial (fn (u, v, e : topo_edge) =>
            if not (#directed e) then NONE
            else if IntSet.member (dirRevSet, #edge e) then SOME (v, u)
            else SOME (u, v)) allEdges
          val dagCsr = GraphCsr.fromEdgesUnweighted {
            direction = GraphCsr.Directed,
            nodeCount = n,
            edges = dagDirEdges
          }
          val topoRank = Array.array (n, 0)
          val () =
            case GraphTraverse.topoSort (GraphCsr.fullView dagCsr) of
              GraphTraverse.TopoOrder ord =>
                ignore (List.foldl (fn (u, k) => (Array.update (topoRank, u, k); k + 1)) 0 ord)
            | GraphTraverse.TopoCycle _ =>
                let fun fill i = if i >= n then () else (Array.update (topoRank, i, i); fill (i + 1))
                in fill 0 end

          val finalDagEdges = List.mapPartial (fn (e : topo_edge) =>
            case (idxOf (#src e), idxOf (#dst e)) of
              (SOME u, SOME v) =>
                if u = v then NONE
                else if #directed e then
                  if IntSet.member (dirRevSet, #edge e) then
                    SOME {edge = #edge e, src = #dst e, dst = #src e, directed = true,
                          minLen = Int.max (1, #minLen e), weight = #weight e}
                  else
                    SOME {edge = #edge e, src = #src e, dst = #dst e, directed = true,
                          minLen = Int.max (1, #minLen e), weight = #weight e}
                else
                  let
                    val flip =
                      case laneOfNode of
                        SOME lmap =>
                          (case (IntMap.find (lmap, #src e), IntMap.find (lmap, #dst e)) of
                             (SOME lu, SOME lv) =>
                               if lu > lv then true
                               else if lu < lv then false
                               else Array.sub (topoRank, u) > Array.sub (topoRank, v)
                           | _ => Array.sub (topoRank, u) > Array.sub (topoRank, v))
                      | NONE => Array.sub (topoRank, u) > Array.sub (topoRank, v)
                  in
                    if flip then
                      SOME {edge = #edge e, src = #dst e, dst = #src e, directed = false,
                            minLen = Int.max (1, #minLen e), weight = #weight e}
                    else
                      SOME {edge = #edge e, src = #src e, dst = #dst e, directed = false,
                            minLen = Int.max (1, #minLen e), weight = #weight e}
                  end
            | _ => NONE) (#edges tg)

          val revList = List.mapPartial (fn (e : topo_edge) =>
            if #directed e andalso IntSet.member (dirRevSet, #edge e) then SOME (#edge e)
            else NONE) (#edges tg)
        in
          {reversedEdges = revList, dagEdges = finalDagEdges}
        end
    end

  fun breakCycles (strategy : cycle_breaker) (tg : topo_graph) : cycle_result =
    breakCyclesCore (strategy, NONE) tg

  (* ---- Phase 2: Rank / Layer assignment ---- *)

  (* Union-Find helper *)
  fun ufCreate (n : int) =
    let
      val parent = Array.tabulate (n, fn i => i)
      fun find x =
        let val p = Array.sub (parent, x)
        in if p = x then x else let val r = find p in Array.update (parent, x, r); r end end
      fun union (a, b) =
        let val ra = find a val rb = find b
        in if ra <> rb then Array.update (parent, rb, ra) else () end
    in
      (find, union)
    end

  fun assignRanksCore (strategy : rank_assigner,
                       constraints : rank_constraint list,
                       rankLaneGroups : int list list,
                       tg : topo_graph,
                       cyc : cycle_result) : rank_result =
    let
      val (n, denseToNode, nodeToDense) = buildNodeIndex (#nodes tg)
    in
      if n = 0 then {ranks = [], maxRank = ~1}
      else
        let
          val (ufFind, ufUnion) = ufCreate n
          val () = List.app (fn c =>
            case c of
              RankSame (u0 :: rest) =>
                (case IntMap.find (nodeToDense, u0) of
                   SOME d0 => List.app (fn v =>
                     case IntMap.find (nodeToDense, v) of
                       SOME dv => ufUnion (d0, dv)
                     | NONE => ()) rest
                 | NONE => ())
            | _ => ()) constraints

          (* Compact supernode IDs 0 .. c - 1 *)
          val repToComp = Array.array (n, ~1)
          val compCountRef = ref 0
          val nodeComp = Array.tabulate (n, fn i =>
            let
              val r = ufFind i
              val c = Array.sub (repToComp, r)
            in
              if c >= 0 then c
              else
                let val nc = !compCountRef
                in compCountRef := nc + 1; Array.update (repToComp, r, nc); nc end
            end)
          val cCount = !compCountRef

          fun compOf u =
            case IntMap.find (nodeToDense, u) of
              SOME d => SOME (Array.sub (nodeComp, d))
            | NONE => NONE

          (* Build DAG of component constraints (ignoring self-loops within RankSame). *)
          val rawIneqs = ref ([] : {u : int, v : int, minLen : int, weight : real} list)
          val () = List.app (fn (e : topo_edge) =>
            case (compOf (#src e), compOf (#dst e)) of
              (SOME cu, SOME cv) =>
                if cu <> cv then
                  rawIneqs := {u = cu, v = cv, minLen = Int.max (1, #minLen e), weight = #weight e} :: !rawIneqs
                else ()
            | _ => ()) (#dagEdges cyc)

          (* Add rank-band swimlane boundaries if present *)
          val laneBoundCount = Int.max (0, List.length rankLaneGroups - 1)
          val numVarsBase = cCount + laneBoundCount
          val () =
            if laneBoundCount > 0 then
              let
                fun addLanes (_, []) = ()
                  | addLanes (k, grp :: rest) =
                      (List.app (fn nid =>
                         case compOf nid of
                           SOME cu =>
                             (if k > 0 then
                                rawIneqs := {u = cCount + k - 1, v = cu, minLen = 1, weight = 0.01} :: !rawIneqs
                              else ();
                              if k < laneBoundCount then
                                rawIneqs := {u = cu, v = cCount + k, minLen = 0, weight = 0.01} :: !rawIneqs
                              else ())
                         | NONE => ()) grp;
                       addLanes (k + 1, rest))
              in
                addLanes (0, rankLaneGroups)
              end
            else ()

          (* O(V + E) iterative DFS back-edge filter ensuring acyclicity; lane bounds
             are placed first in adjacency lists so they take priority over conflicting edges. *)
          fun filterAcyclicIneqs (nV : int, iqs : {u : int, v : int, minLen : int, weight : real} list)
              : {u : int, v : int, minLen : int, weight : real} list =
            let
              val adj = Array.array (nV, [] : (int * int) list)
              val iqVec = Vector.fromList iqs
              val mIq = Vector.length iqVec
              val () =
                let
                  fun fill i =
                    if i < 0 then ()
                    else
                      let val iq = Vector.sub (iqVec, i)
                      in
                        if #u iq <> #v iq then
                          Array.update (adj, #u iq, (#v iq, i) :: Array.sub (adj, #u iq))
                        else ();
                        fill (i - 1)
                      end
                in fill (mIq - 1) end
              val keep = Array.array (mIq, true)
              val () =
                let
                  fun dropSelf i =
                    if i >= mIq then ()
                    else
                      let val iq = Vector.sub (iqVec, i)
                      in if #u iq = #v iq then Array.update (keep, i, false) else (); dropSelf (i + 1) end
                in dropSelf 0 end
              val state = Array.array (nV, 0)
              fun dfsFrom root =
                let
                  val stk = ref [(root, Array.sub (adj, root))]
                  val () = Array.update (state, root, 1)
                  fun loop () =
                    case !stk of
                      [] => ()
                    | (u, []) :: rest => (Array.update (state, u, 2); stk := rest; loop ())
                    | (u, (v, idx) :: es) :: rest =>
                        (stk := (u, es) :: rest;
                         case Array.sub (state, v) of
                           0 => (Array.update (state, v, 1); stk := (v, Array.sub (adj, v)) :: !stk; loop ())
                         | 1 => (Array.update (keep, idx, false); loop ())
                         | _ => loop ())
                in
                  loop ()
                end
              val () =
                let
                  fun scan u =
                    if u >= nV then ()
                    else (if Array.sub (state, u) = 0 then dfsFrom u else (); scan (u + 1))
                in scan 0 end
              fun collect (i, acc) =
                if i < 0 then acc
                else if Array.sub (keep, i) then collect (i - 1, Vector.sub (iqVec, i) :: acc)
                else collect (i - 1, acc)
            in
              collect (mIq - 1, [])
            end

          (* Prioritize lane-bound inequalities ahead of graph edges when RankSame/lanes interact *)
          val orderedRaw =
            if laneBoundCount > 0 then
              let
                val (laneIqs, graphIqs) = List.partition (fn iq => #u iq >= cCount orelse #v iq >= cCount) (List.rev (!rawIneqs))
              in
                laneIqs @ graphIqs
              end
            else List.rev (!rawIneqs)

          val acyclicIneqs = filterAcyclicIneqs (numVarsBase, orderedRaw)
          val adjCheck = Array.array (numVarsBase, [] : int list)
          val () = List.app (fn iq =>
            Array.update (adjCheck, #u iq, #v iq :: Array.sub (adjCheck, #u iq))) acyclicIneqs

          (* Add RankSource / RankMin / RankSink / RankMax constraints safely *)
          val minAnchor = numVarsBase
          val maxAnchor = numVarsBase + 1
          val numVars = numVarsBase + 2

          val hasMinOrSource = List.exists (fn c =>
            case c of RankMin (_ :: _) => true | RankSource (_ :: _) => true | _ => false) constraints
          val hasMaxOrSink = List.exists (fn c =>
            case c of RankMax (_ :: _) => true | RankSink (_ :: _) => true | _ => false) constraints

          (* Compute reachability on acyclicIneqs so RankSource/RankMin/RankSink/RankMax don't create cycles *)
          val revReach = Array.array (numVarsBase, [] : int list)
          val () = List.app (fn iq =>
            Array.update (revReach, #v iq, #u iq :: Array.sub (revReach, #v iq))) acyclicIneqs

          fun collectReach (adjArr, seeds : int list) : bool array =
            let
              val vis = Array.array (numVarsBase, false)
              val q = ref ([] : int list)
              val () = List.app (fn s =>
                if s >= 0 andalso s < numVarsBase andalso not (Array.sub (vis, s)) then
                  (Array.update (vis, s, true); q := s :: !q)
                else ()) seeds
              fun loop () =
                case !q of
                  [] => ()
                | x :: xs =>
                    (q := xs;
                     List.app (fn y =>
                       if not (Array.sub (vis, y)) then
                         (Array.update (vis, y, true); q := y :: !q)
                       else ()) (Array.sub (adjArr, x));
                     loop ())
              val () = loop ()
            in
              vis
            end

          val anchorIneqs = ref ([] : {u : int, v : int, minLen : int, weight : real} list)
          val () =
            if hasMinOrSource then
              let
                val sourceComps = List.concat (List.mapPartial (fn c =>
                  case c of RankSource ns => SOME (List.mapPartial compOf ns) | _ => NONE) constraints)
                val minComps = List.concat (List.mapPartial (fn c =>
                  case c of RankMin ns => SOME (List.mapPartial compOf ns) | _ => NONE) constraints)
                val ancReachMin = collectReach (revReach, sourceComps @ minComps)
                val minSet = List.foldl (fn (c, s) => IntSet.add (s, c)) IntSet.empty (sourceComps @ minComps)
                fun addMin (i) =
                  if i >= numVarsBase then ()
                  else
                    (if IntSet.member (minSet, i) then
                       anchorIneqs := {u = i, v = minAnchor, minLen = 0, weight = 0.001} :: !anchorIneqs
                     else if not (Array.sub (ancReachMin, i)) then
                       let val ml = if List.null sourceComps then 0 else 1
                       in anchorIneqs := {u = minAnchor, v = i, minLen = ml, weight = 0.001} :: !anchorIneqs end
                     else ();
                     addMin (i + 1))
              in
                addMin 0
              end
            else ()

          val () =
            if hasMaxOrSink then
              let
                val sinkComps = List.concat (List.mapPartial (fn c =>
                  case c of RankSink ns => SOME (List.mapPartial compOf ns) | _ => NONE) constraints)
                val maxComps = List.concat (List.mapPartial (fn c =>
                  case c of RankMax ns => SOME (List.mapPartial compOf ns) | _ => NONE) constraints)
                val descReachMax = collectReach (adjCheck, sinkComps @ maxComps)
                val maxSet = List.foldl (fn (c, s) => IntSet.add (s, c)) IntSet.empty (sinkComps @ maxComps)
                fun addMax (i) =
                  if i >= numVarsBase then ()
                  else
                    (if IntSet.member (maxSet, i) then
                       anchorIneqs := {u = maxAnchor, v = i, minLen = 0, weight = 0.001} :: !anchorIneqs
                     else if not (Array.sub (descReachMax, i)) then
                       let val ml = if List.null sinkComps then 0 else 1
                       in anchorIneqs := {u = i, v = maxAnchor, minLen = ml, weight = 0.001} :: !anchorIneqs end
                     else ();
                     addMax (i + 1))
              in
                addMax 0
              end
            else ()

          val finalIneqs =
            if List.null (!anchorIneqs) then acyclicIneqs
            else filterAcyclicIneqs (numVars, acyclicIneqs @ List.rev (!anchorIneqs))

          val maxSafeRank = 1000000000
          fun satAddRank (r : int, ml : int) : int =
            let val m = Int.max (0, Int.min (maxSafeRank, ml))
            in if r >= maxSafeRank - m then maxSafeRank else r + m end

          (* Helper: longest-path ranking + feasibility repair *)
          fun longestPathSolve () : int array =
            let
              val inDeg = Array.array (numVars, 0)
              val outAdj = Array.array (numVars, [] : (int * int) list)
              val () = List.app (fn iq =>
                (Array.update (outAdj, #u iq, (#v iq, #minLen iq) :: Array.sub (outAdj, #u iq));
                 Array.update (inDeg, #v iq, Array.sub (inDeg, #v iq) + 1))) finalIneqs
              val q = ref Queue.empty
              val () =
                let
                  fun initQ i =
                    if i >= numVars then ()
                    else (if Array.sub (inDeg, i) = 0 then q := Queue.enqueue (!q, i) else (); initQ (i + 1))
                in initQ 0 end
              val rank = Array.array (numVars, 0)
              val orderRev = ref ([] : int list)
              fun topoLoop () =
                case Queue.dequeue (!q) of
                  NONE => ()
                | SOME (u, qRest) =>
                    let val () = q := qRest
                        val ru = Array.sub (rank, u)
                    in
                      orderRev := u :: !orderRev;
                      List.app (fn (v, ml) =>
                        (let val cand = satAddRank (ru, ml)
                         in if cand > Array.sub (rank, v) then Array.update (rank, v, cand) else () end;
                         let val nd = Array.sub (inDeg, v) - 1
                         in
                           Array.update (inDeg, v, nd);
                           if nd = 0 then q := Queue.enqueue (!q, v) else ()
                         end)) (Array.sub (outAdj, u));
                      topoLoop ()
                    end
              val () = topoLoop ()
              (* Pull isolated/loose source nodes down toward their tightest successor
                 unless constrained at minAnchor. *)
              val () = List.app (fn u =>
                if u < numVarsBase then
                  case Array.sub (outAdj, u) of
                    [] => ()
                  | first :: rest =>
                      let
                        val minAllow = List.foldl (fn ((v, ml), best) =>
                          Int.min (best, Array.sub (rank, v) - ml)) (Array.sub (rank, #1 first) - #2 first) rest
                      in
                        if minAllow > Array.sub (rank, u) then
                          Array.update (rank, u, minAllow)
                        else ()
                      end
                else ()) (!orderRev)
            in
              rank
            end

          fun coffmanGrahamSolve (maxWidth : int) : int array =
            let
              val W = Int.max (1, maxWidth)
              (* Run Coffman-Graham on core supernode DAG 0 .. numVarsBase - 1 *)
              val preds = Array.array (numVarsBase, [] : int list)
              val succs = Array.array (numVarsBase, [] : int list)
              val inDeg = Array.array (numVarsBase, 0)
              val () = List.app (fn iq =>
                if #u iq < numVarsBase andalso #v iq < numVarsBase andalso #minLen iq >= 1 then
                  (Array.update (preds, #v iq, #u iq :: Array.sub (preds, #v iq));
                   Array.update (succs, #u iq, #v iq :: Array.sub (succs, #u iq));
                   Array.update (inDeg, #v iq, Array.sub (inDeg, #v iq) + 1))
                else ()) finalIneqs

              (* Transitive reduction for small/medium DAGs to tighten Coffman-Graham widths *)
              val () =
                if numVarsBase <= 800 then
                  let
                    fun reachesWithout (u, v) =
                      let
                        val vis = Array.array (numVarsBase, false)
                        val q = ref ([] : int list)
                        val () = List.app (fn w =>
                          if w <> v then (Array.update (vis, w, true); q := w :: !q) else ()) (Array.sub (succs, u))
                        fun bfs () =
                          case !q of
                            [] => false
                          | x :: xs =>
                              (q := xs;
                               if x = v then true
                               else
                                 (List.app (fn y =>
                                    if not (Array.sub (vis, y)) then
                                      (Array.update (vis, y, true); q := y :: !q)
                                    else ()) (Array.sub (succs, x));
                                  bfs ()))
                      in bfs () end
                    fun prune i =
                      if i >= numVarsBase then ()
                      else
                        let
                          val ps = List.filter (fn u => not (reachesWithout (u, i))) (Array.sub (preds, i))
                        in
                          Array.update (preds, i, ps);
                          prune (i + 1)
                        end
                  in
                    prune 0
                  end
                else ()

              (* Phase 1: topological labeling using ready-set tracking *)
              val label = Array.array (numVarsBase, ~1)
              val unlabeledPreds = Array.tabulate (numVarsBase, fn i => List.length (Array.sub (preds, i)))
              val readyLabel = ref ([] : int list)
              val () =
                let
                  fun initReady i =
                    if i < 0 then ()
                    else
                      (if Array.sub (unlabeledPreds, i) = 0 then readyLabel := i :: !readyLabel else ();
                       initReady (i - 1))
                in initReady (numVarsBase - 1) end

              fun cmpLexDesc ([], []) = EQUAL
                | cmpLexDesc ([], _ :: _) = LESS
                | cmpLexDesc (_ :: _, []) = GREATER
                | cmpLexDesc (a :: xs, b :: ys) =
                    case Int.compare (a, b) of
                      EQUAL => cmpLexDesc (xs, ys)
                    | ord => ord

              fun labelStep nextLbl =
                if nextLbl > numVarsBase then ()
                else
                  let
                    fun findBest ([], bestU, _) = bestU
                      | findBest (i :: rest, bestU, bestKey) =
                          if Array.sub (label, i) >= 0 then findBest (rest, bestU, bestKey)
                          else
                            let
                              val ps = Array.sub (preds, i)
                              val key = ListSort.sort (fn (a, b) => Int.compare (b, a))
                                (List.map (fn u => Array.sub (label, u)) ps)
                            in
                              if bestU < 0 orelse cmpLexDesc (key, bestKey) = LESS
                                 orelse (cmpLexDesc (key, bestKey) = EQUAL andalso i < bestU)
                              then findBest (rest, i, key)
                              else findBest (rest, bestU, bestKey)
                            end
                    val chosen = findBest (!readyLabel, ~1, [])
                  in
                    if chosen < 0 then ()
                    else
                      (Array.update (label, chosen, nextLbl);
                       readyLabel := List.filter (fn x => x <> chosen) (!readyLabel);
                       List.app (fn v =>
                         let val rem = Array.sub (unlabeledPreds, v) - 1
                         in
                           Array.update (unlabeledPreds, v, rem);
                           if rem = 0 andalso Array.sub (label, v) < 0 then
                             readyLabel := v :: !readyLabel
                           else ()
                         end) (Array.sub (succs, chosen));
                       labelStep (nextLbl + 1))
                  end
              val () = labelStep 1

              (* Phase 2: greedy bottom-up layer packing respecting W and minLen *)
              val revLayer = Array.array (numVarsBase, ~1)
              val placed = Array.array (numVarsBase, false)
              val unplacedSuccs = Array.tabulate (numVarsBase, fn i => List.length (Array.sub (succs, i)))
              val readyPack = ref ([] : int list)
              val () =
                let
                  fun initPack i =
                    if i < 0 then ()
                    else
                      (if Array.sub (unplacedSuccs, i) = 0 then readyPack := i :: !readyPack else ();
                       initPack (i - 1))
                in initPack (numVarsBase - 1) end
              val layerFill = Array.array (numVarsBase + 2, 0)
              val maxRev = ref 0
              fun packRemaining rem =
                if rem <= 0 then ()
                else
                  let
                    (* Pick placed-succ-ready unplaced node with largest Coffman-Graham label *)
                    fun findBest ([], bestU, _) = bestU
                      | findBest (i :: rest, bestU, bestLbl) =
                          if Array.sub (placed, i) then findBest (rest, bestU, bestLbl)
                          else
                            let val li = Array.sub (label, i)
                            in
                              if bestU < 0 orelse li > bestLbl orelse (li = bestLbl andalso i < bestU) then
                                findBest (rest, i, li)
                              else findBest (rest, bestU, bestLbl)
                            end
                    val u = findBest (!readyPack, ~1, ~1)
                  in
                    if u < 0 then ()
                    else
                      let
                        val minAllow = List.foldl (fn (v, acc) =>
                          Int.max (acc, Array.sub (revLayer, v) + 1)) 0 (Array.sub (succs, u))
                        fun findLayer l =
                          if Array.sub (layerFill, l) < W then l
                          else findLayer (l + 1)
                        val lChosen = findLayer minAllow
                      in
                        Array.update (placed, u, true);
                        Array.update (revLayer, u, lChosen);
                        Array.update (layerFill, lChosen, Array.sub (layerFill, lChosen) + 1);
                        if lChosen > !maxRev then maxRev := lChosen else ();
                        readyPack := List.filter (fn x => x <> u) (!readyPack);
                        List.app (fn p =>
                          let val remS = Array.sub (unplacedSuccs, p) - 1
                          in
                            Array.update (unplacedSuccs, p, remS);
                            if remS = 0 andalso not (Array.sub (placed, p)) then
                              readyPack := p :: !readyPack
                            else ()
                          end) (Array.sub (preds, u));
                        packRemaining (rem - 1)
                      end
                  end
              val () = packRemaining numVarsBase
              val rank = Array.array (numVars, 0)
              val mr = !maxRev
              val () =
                let
                  fun invert i =
                    if i >= numVarsBase then ()
                    else
                      (Array.update (rank, i, if Array.sub (placed, i) then mr - Array.sub (revLayer, i) else 0);
                       invert (i + 1))
                in invert 0 end
            in
              rank
            end

          fun networkSimplexSolve () : int array =
            if List.null finalIneqs then Array.array (numVars, 0)
            else
              let
                val supplyArr = Array.array (numVars, 0.0)
                val edgeList = List.map (fn iq =>
                  let
                    val w = if #weight iq > 0.0 then #weight iq else 0.001
                  in
                    Array.update (supplyArr, #u iq, Array.sub (supplyArr, #u iq) - w);
                    Array.update (supplyArr, #v iq, Array.sub (supplyArr, #v iq) + w);
                    (#v iq, #u iq)
                  end) finalIneqs
                val csr = GraphCsr.fromEdgesUnweighted {
                  direction = GraphCsr.Directed,
                  nodeCount = numVars,
                  edges = edgeList
                }
                val capVec = Vector.tabulate (List.length finalIneqs, fn _ => Real.posInf)
                val costVec = Vector.fromList (List.map (fn iq => Real.fromInt (~(#minLen iq))) finalIneqs)
                val res = GraphFlow.networkSimplex {
                  graph = GraphCsr.fullView csr,
                  supply = Array.vector supplyArr,
                  lower = NONE,
                  capacity = capVec,
                  cost = costVec
                }
              in
                case #status res of
                  GraphFlow.McfOptimal =>
                    let
                      val pots = #potentials res
                      val allSafe = Vector.all (fn p => Real.isFinite p andalso Real.abs p < 1.0e9) pots
                    in
                      if allSafe then
                        Array.tabulate (numVars, fn i => Real.round (Vector.sub (pots, i)))
                      else longestPathSolve ()
                    end
                | _ => longestPathSolve ()
              end

          val rawRanks =
            case strategy of
              RankNetworkSimplex => networkSimplexSolve ()
            | RankCoffmanGraham {maxWidth} => coffmanGrahamSolve maxWidth
            | RankLongestPath => longestPathSolve ()

          (* Repair any rounding/constraint violations deterministically in topo order *)
          val inDegRep = Array.array (numVars, 0)
          val outAdjRep = Array.array (numVars, [] : (int * int) list)
          val () = List.app (fn iq =>
            (Array.update (outAdjRep, #u iq, (#v iq, #minLen iq) :: Array.sub (outAdjRep, #u iq));
             Array.update (inDegRep, #v iq, Array.sub (inDegRep, #v iq) + 1))) finalIneqs
          val qRep = ref Queue.empty
          val () =
            let fun initQ i = if i >= numVars then () else (if Array.sub (inDegRep, i) = 0 then qRep := Queue.enqueue (!qRep, i) else (); initQ (i + 1))
            in initQ 0 end
          fun repairLoop () =
            case Queue.dequeue (!qRep) of
              NONE => ()
            | SOME (u, qRest) =>
                let val () = qRep := qRest
                    val ru = Array.sub (rawRanks, u)
                in
                  List.app (fn (v, ml) =>
                    (let val cand = satAddRank (ru, ml)
                     in if Array.sub (rawRanks, v) < cand then Array.update (rawRanks, v, cand) else () end;
                     let val nd = Array.sub (inDegRep, v) - 1
                     in Array.update (inDegRep, v, nd); if nd = 0 then qRep := Queue.enqueue (!qRep, v) else () end))
                    (Array.sub (outAdjRep, u));
                  repairLoop ()
                end
          val () = repairLoop ()

          (* Shift real nodes so minimum rank is 0 *)
          val minR =
            let
              fun scan (i, best) =
                if i >= n then best
                else scan (i + 1, Int.min (best, Array.sub (rawRanks, Array.sub (nodeComp, i))))
            in
              scan (1, Array.sub (rawRanks, Array.sub (nodeComp, 0)))
            end
          val maxR =
            let
              fun scan (i, best) =
                if i >= n then best
                else
                  let val r = Array.sub (rawRanks, Array.sub (nodeComp, i)) - minR
                  in scan (i + 1, Int.max (best, r)) end
            in
              scan (0, 0)
            end
          val nodeRanks = List.tabulate (n, fn i =>
            (Vector.sub (denseToNode, i), Array.sub (rawRanks, Array.sub (nodeComp, i)) - minR))
        in
          {ranks = nodeRanks, maxRank = maxR}
        end
    end

  fun assignRanks (strategy : rank_assigner)
                  (constraints : rank_constraint list)
                  (tg : topo_graph, cyc : cycle_result) : rank_result =
    assignRanksCore (strategy, constraints, [], tg, cyc)

  (* ---- Phase 3: Crossing minimization ---- *)

  fun itemKey (it : layer_item) : int =
    case it of
      RealNode u => u
    | DummyNode d => ~1 - d

  fun cmpIntPair ((a1, b1), (a2, b2)) =
    case Int.compare (a1, a2) of
      EQUAL => Int.compare (b1, b2)
    | ord => ord

  fun countInversionsPair (arr : (int * int) array) : int =
    let
      val len = Array.length arr
    in
      if len < 2 then 0
      else
        let
          val tmp = Array.array (len, (0, 0))
          fun mergeSort (lo, hi) =
            if hi - lo <= 1 then 0
            else
              let
                val mid = lo + (hi - lo) div 2
                val invL = mergeSort (lo, mid)
                val invR = mergeSort (mid, hi)
                fun merge (i, j, k, inv) =
                  if i < mid andalso j < hi then
                    let
                      val ai = Array.sub (arr, i)
                      val aj = Array.sub (arr, j)
                    in
                      case cmpIntPair (ai, aj) of
                        GREATER =>
                          (Array.update (tmp, k, aj); merge (i, j + 1, k + 1, inv + (mid - i)))
                      | _ =>
                          (Array.update (tmp, k, ai); merge (i + 1, j, k + 1, inv))
                    end
                  else if i < mid then
                    (Array.update (tmp, k, Array.sub (arr, i)); merge (i + 1, j, k + 1, inv))
                  else if j < hi then
                    (Array.update (tmp, k, Array.sub (arr, j)); merge (i, j + 1, k + 1, inv))
                  else inv
                val invM = merge (lo, mid, lo, 0)
                fun copyBack p =
                  if p >= hi then ()
                  else (Array.update (arr, p, Array.sub (tmp, p)); copyBack (p + 1))
              in
                copyBack lo;
                invL + invR + invM
              end
        in
          mergeSort (0, len)
        end
    end

  fun clampPortOff (x : real) : real =
    if not (Real.isFinite x) then 0.0
    else Real.max (~0.5, Real.min (0.5, x))

  type seg_edge = {
    edgeId : Graph.edge_id,
    uKey : int,
    vKey : int,
    uPortOff : real,
    vPortOff : real,
    weight : real
  }

  fun minimizeCrossingsCore (strategy : crossing_minimizer,
                             lim : GraphVizLimits.limits,
                             passes : int,
                             hierarchy : GraphHierarchy.t option,
                             laneOfNode : int IntMap.map option,
                             portOffsetFn : (Graph.edge_id * Graph.node_id * bool) -> real,
                             tg : topo_graph,
                             cyc : cycle_result,
                             rr : rank_result) : order_result =
    let
      val () = GraphVizLimits.validate lim
      val nNodes = List.length (#nodes tg)
      val numLayers = Int.max (0, #maxRank rr + 1)
    in
      if nNodes = 0 orelse numLayers = 0 then
        {layers = Vector.fromList [], dummies = Vector.fromList [], crossings = 0}
      else
        let
          val maxLayersAllowed = Int.max (1, #maxNodes lim) + #maxDummyNodes lim + 1
          val () =
            if numLayers > maxLayersAllowed then
              GraphError.fail (GraphError.LimitExceeded,
                "layer count " ^ Int.toString numLayers ^ " exceeds node/dummy limit")
            else ()
          val rankMap = List.foldl (fn ((u, r), m) => IntMap.insert (m, u, r)) IntMap.empty (#ranks rr)
          fun rankOf u = Int.max (0, Int.min (numLayers - 1, getOpt (IntMap.find (rankMap, u), 0)))

          (* Count total dummy nodes needed without integer overflow and validate against maxDummyNodes *)
          val maxD = #maxDummyNodes lim
          val totalDummies = List.foldl (fn (e : topo_edge, acc) =>
            let
              val rS = rankOf (#src e)
              val rD = rankOf (#dst e)
            in
              if rD > rS + 1 then
                let val add = rD - rS - 1
                in
                  if add > maxD - acc then
                    GraphError.fail (GraphError.LimitExceeded,
                      "dummy node count exceeds maxDummyNodes " ^ Int.toString maxD)
                  else acc + add
                end
              else acc
            end) 0 (#dagEdges cyc)
          val () = GraphVizLimits.checkDummyNodes (lim, totalDummies)

          (* Build dummy nodes and single-rank segment edges *)
          val dummiesDyn = DynArray.new (Int.max (16, totalDummies),
            {dummyId = 0, edge = 0, rank = 0, widthPt = 0.0, heightPt = 0.0})
          val layerBuckets = Array.array (numLayers, [] : layer_item list)
          val () = List.app (fn u =>
            let val r = rankOf u
            in Array.update (layerBuckets, r, RealNode u :: Array.sub (layerBuckets, r)) end)
            (ListSort.sort Int.compare (#nodes tg))

          (* Map each itemKey to its cluster & swimlane *)
          val dummyCluster = Array.array (totalDummies, ~1)
          val dummyLane = Array.array (totalDummies, ~1)

          fun nodeClusterId u =
            case hierarchy of
              NONE => ~1
            | SOME h =>
                if u >= 0 andalso u < GraphHierarchy.nodeCount h then
                  GraphHierarchy.nodeCluster (h, u)
                else ~1

          fun nodeLaneId u =
            case laneOfNode of
              NONE => ~1
            | SOME lm => getOpt (IntMap.find (lm, u), 1000000000)

          val segEdgesByUpper = Array.array (numLayers, [] : seg_edge list)
          val () = List.app (fn (e : topo_edge) =>
            let
              val rSrc = rankOf (#src e)
              val rDst = rankOf (#dst e)
              val pSrc = clampPortOff (portOffsetFn (#edge e, #src e, true))
              val pDst = clampPortOff (portOffsetFn (#edge e, #dst e, false))
              val wEff = if Real.isFinite (#weight e) andalso #weight e > 0.0 then #weight e else 1.0
              val clusLca =
                case hierarchy of
                  NONE => ~1
                | SOME h =>
                    if #src e >= 0 andalso #src e < GraphHierarchy.nodeCount h
                       andalso #dst e >= 0 andalso #dst e < GraphHierarchy.nodeCount h then
                      GraphHierarchy.nodeLca (h, #src e, #dst e)
                    else ~1
              val dLane =
                let val ls = nodeLaneId (#src e) val ld = nodeLaneId (#dst e)
                in if ls = ld then ls else Int.min (ls, ld) end
            in
              if rDst <= rSrc then ()
              else if rDst - rSrc = 1 then
                Array.update (segEdgesByUpper, rSrc,
                  {edgeId = #edge e, uKey = #src e, vKey = #dst e,
                   uPortOff = pSrc, vPortOff = pDst, weight = wEff}
                  :: Array.sub (segEdgesByUpper, rSrc))
              else
                let
                  fun buildChain (r, prevKey, prevPort) =
                    if r = rDst then
                      Array.update (segEdgesByUpper, r - 1,
                        {edgeId = #edge e, uKey = prevKey, vKey = #dst e,
                         uPortOff = prevPort, vPortOff = pDst, weight = wEff}
                        :: Array.sub (segEdgesByUpper, r - 1))
                    else
                      let
                        val dId = DynArray.length dummiesDyn
                        val dRec : dummy_node = {
                          dummyId = dId,
                          edge = #edge e,
                          rank = r,
                          widthPt = 0.0,
                          heightPt = 0.0
                        }
                        val dKey = ~1 - dId
                      in
                        DynArray.push (dummiesDyn, dRec);
                        Array.update (dummyCluster, dId, clusLca);
                        Array.update (dummyLane, dId, dLane);
                        Array.update (layerBuckets, r, DummyNode dId :: Array.sub (layerBuckets, r));
                        Array.update (segEdgesByUpper, r - 1,
                          {edgeId = #edge e, uKey = prevKey, vKey = dKey,
                           uPortOff = prevPort, vPortOff = 0.0, weight = wEff}
                          :: Array.sub (segEdgesByUpper, r - 1));
                        buildChain (r + 1, dKey, 0.0)
                      end
                in
                  buildChain (rSrc + 1, #src e, pSrc)
                end
            end) (#dagEdges cyc)

          val dummiesVec = DynArray.toVector dummiesDyn

          fun itemLane it =
            case it of
              RealNode u => nodeLaneId u
            | DummyNode d => Array.sub (dummyLane, d)

          fun itemCluster it =
            case it of
              RealNode u => nodeClusterId u
            | DummyNode d => Array.sub (dummyCluster, d)

          (* Sort initial layers deterministically by lane, cluster, itemKey *)
          fun clusterPath c =
            case hierarchy of
              NONE => []
            | SOME h =>
                if c < 0 orelse c >= GraphHierarchy.clusterCount h then []
                else
                  let
                    fun climb (cur, acc) =
                      case GraphHierarchy.parent (h, cur) of
                        NONE => cur :: acc
                      | SOME p => climb (p, cur :: acc)
                  in
                    climb (c, [])
                  end

          fun cmpIntList ([], []) = EQUAL
            | cmpIntList ([], _ :: _) = LESS
            | cmpIntList (_ :: _, []) = GREATER
            | cmpIntList (a :: xs, b :: ys) =
                case Int.compare (a, b) of EQUAL => cmpIntList (xs, ys) | ord => ord

          (* Position map itemKey -> integer position within layer *)
          val posTable : int IntTable.table = IntTable.new (Int.max (32, nNodes + totalDummies))
          fun setPos (k, p) = IntTable.insert (posTable, k, p)
          fun getPos k = getOpt (IntTable.find (posTable, k), 0)

          val layersArr = Array.tabulate (numLayers, fn r =>
            let
              val items = Array.sub (layerBuckets, r)
              val keyed = List.map (fn it => (it, itemLane it, clusterPath (itemCluster it), itemKey it)) items
              val sorted = ListSort.sort (fn ((_, l1, cp1, k1), (_, l2, cp2, k2)) =>
                case Int.compare (l1, l2) of
                  EQUAL =>
                    (case cmpIntList (cp1, cp2) of
                       EQUAL => Int.compare (k1, k2)
                     | ord => ord)
                | ord => ord) keyed
            in
              ignore (List.foldl (fn ((it, _, _, k), p) => (setPos (k, p); p + 1)) 0 sorted);
              Array.fromList (List.map #1 sorted)
            end)

          (* Build adjacent-layer edge lists for fast barycenter / crossing queries *)
          val downAdj = Array.tabulate (numLayers, fn r =>
            let val tbl = IntTable.new (Int.max (8, Array.length (Array.sub (layersArr, r))))
            in
              List.app (fn (se : seg_edge) =>
                let val cur = getOpt (IntTable.find (tbl, #uKey se), [] : (int * real * real * real) list)
                in IntTable.insert (tbl, #uKey se, (#vKey se, #uPortOff se, #vPortOff se, #weight se) :: cur) end)
                (Array.sub (segEdgesByUpper, r));
              tbl
            end)
          val upAdj = Array.tabulate (numLayers, fn r =>
            if r = 0 then IntTable.new 4
            else
              let val tbl = IntTable.new (Int.max (8, Array.length (Array.sub (layersArr, r))))
              in
                List.app (fn (se : seg_edge) =>
                  let val cur = getOpt (IntTable.find (tbl, #vKey se), [] : (int * real * real * real) list)
                  in IntTable.insert (tbl, #vKey se, (#uKey se, #vPortOff se, #uPortOff se, #weight se) :: cur) end)
                  (Array.sub (segEdgesByUpper, r - 1));
                tbl
              end)

          fun portScaled (off : real) : int =
            Real.round (clampPortOff off * 350.0)

          fun bilayerCrossings (r : int) : int =
            if r < 0 orelse r >= numLayers - 1 then 0
            else
              let
                val edges = Array.sub (segEdgesByUpper, r)
              in
                if List.length edges < 2 then 0
                else
                  let
                    val keyed = List.map (fn (se : seg_edge) =>
                      ((getPos (#uKey se), portScaled (#uPortOff se)),
                       (getPos (#vKey se), portScaled (#vPortOff se)))) edges
                    val sorted = ListSort.sort (fn ((ua, va), (ub, vb)) =>
                      case cmpIntPair (ua, ub) of
                        EQUAL => cmpIntPair (va, vb)
                      | ord => ord) keyed
                    val lowerPosArr = Array.fromList (List.map #2 sorted)
                  in
                    countInversionsPair lowerPosArr
                  end
              end

          fun totalCrossings () : int =
            let
              fun sum (r, acc) =
                if r >= numLayers - 1 then acc
                else sum (r + 1, acc + bilayerCrossings r)
            in
              sum (0, 0)
            end

          (* Exact O(deg(a) + deg(b)) crossing delta (new - old) when swapping adjacent
             items a (left) and b (right) in layer r. *)
          fun sortedNbrCoords (tbl : (int * real * real * real) list IntTable.table, k : int)
              : (int * int) list * int =
            case IntTable.find (tbl, k) of
              NONE => ([], 0)
            | SOME [] => ([], 0)
            | SOME nbrs =>
                let
                  val coords = ListSort.sort cmpIntPair
                    (List.map (fn (nbrK, _, nbrOff, _) => (getPos nbrK, portScaled nbrOff)) nbrs)
                in
                  (coords, List.length coords)
                end

          fun countPairDelta (xs : (int * int) list, nX : int,
                              ys : (int * int) list, nY : int) : int =
            let
              fun takeRun (v, [], c) = (c, [])
                | takeRun (v, z :: zs, c) =
                    case cmpIntPair (v, z) of
                      EQUAL => takeRun (v, zs, c + 1)
                    | _ => (c, z :: zs)
              fun go ([], _, _, _, gt, lt) = lt - gt
                | go (_, _, [], _, gt, lt) = lt - gt
                | go (xs' as (x :: _), remX, ys' as (y :: _), remY, gt, lt) =
                    case cmpIntPair (x, y) of
                      LESS =>
                        let val (cx, xr) = takeRun (x, xs', 0)
                        in go (xr, remX - cx, ys', remY, gt, lt + cx * remY) end
                    | GREATER =>
                        let val (cy, yr) = takeRun (y, ys', 0)
                        in go (xs', remX, yr, remY - cy, gt + remX * cy, lt) end
                    | EQUAL =>
                        let
                          val (cx, xr) = takeRun (x, xs', 0)
                          val (cy, yr) = takeRun (y, ys', 0)
                        in
                          go (xr, remX - cx, yr, remY - cy,
                              gt + (remX - cx) * cy, lt + cx * (remY - cy))
                        end
            in
              go (xs, nX, ys, nY, 0, 0)
            end

          fun adjacentSwapDelta (r : int, a : layer_item, b : layer_item) : int =
            let
              val ka = itemKey a
              val kb = itemKey b
              val dUp =
                if r > 0 then
                  let
                    val uTbl = Array.sub (upAdj, r)
                    val (xa, nxa) = sortedNbrCoords (uTbl, ka)
                    val (xb, nxb) = sortedNbrCoords (uTbl, kb)
                  in
                    countPairDelta (xa, nxa, xb, nxb)
                  end
                else 0
              val dDown =
                if r + 1 < numLayers then
                  let
                    val dTbl = Array.sub (downAdj, r)
                    val (xa, nxa) = sortedNbrCoords (dTbl, ka)
                    val (xb, nxb) = sortedNbrCoords (dTbl, kb)
                  in
                    countPairDelta (xa, nxa, xb, nxb)
                  end
                else 0
            in
              dUp + dDown
            end

          (* Enforce swimlane & hierarchical cluster contiguity when sorting layer r by key `scoreFn` *)
          fun sortLayerGrouped (r : int, scoreFn : layer_item -> real) : unit =
            let
              val arr = Array.sub (layersArr, r)
              val len = Array.length arr
            in
              if len <= 1 then ()
              else
                let
                  val items = List.tabulate (len, fn i => Array.sub (arr, i))
                  val scores = List.map (fn it => (it, scoreFn it, getPos (itemKey it))) items
                  val sorted =
                    case hierarchy of
                      NONE =>
                        ListSort.sort (fn ((a, sa, oa), (b, sb, ob)) =>
                          case Int.compare (itemLane a, itemLane b) of
                            EQUAL =>
                              (case Real.compare (sa, sb) of
                                 EQUAL => Int.compare (oa, ob)
                               | ord => ord)
                          | ord => ord) scores
                    | SOME h =>
                        (* Group by (lane, hierarchical cluster tree) where each cluster's
                           mean score determines its position among sibling clusters. *)
                        let
                          val cCount = GraphHierarchy.clusterCount h
                          val cSum = Array.array (cCount, 0.0)
                          val cCnt = Array.array (cCount, 0)
                          val () = List.app (fn (it, sc, _) =>
                            let
                              fun bump c =
                                if c < 0 orelse c >= cCount then ()
                                else
                                  (Array.update (cSum, c, Array.sub (cSum, c) + sc);
                                   Array.update (cCnt, c, Array.sub (cCnt, c) + 1);
                                   case GraphHierarchy.parent (h, c) of
                                     SOME p => bump p
                                   | NONE => ())
                            in
                              bump (itemCluster it)
                            end) scores
                          fun clusKey c =
                            if c < 0 orelse c >= cCount then []
                            else
                              let
                                fun climb (cur, acc) =
                                  let
                                    val cnt = Array.sub (cCnt, cur)
                                    val mean = if cnt > 0 then Array.sub (cSum, cur) / Real.fromInt cnt else 0.0
                                    val entry = (mean, cur)
                                  in
                                    case GraphHierarchy.parent (h, cur) of
                                      NONE => entry :: acc
                                    | SOME p => climb (p, entry :: acc)
                                  end
                              in
                                climb (c, [])
                              end
                          fun cmpClusKey ([], []) = EQUAL
                            | cmpClusKey ([], _ :: _) = LESS
                            | cmpClusKey (_ :: _, []) = GREATER
                            | cmpClusKey ((m1, c1) :: xs, (m2, c2) :: ys) =
                                if c1 = c2 then cmpClusKey (xs, ys)
                                else
                                  case Real.compare (m1, m2) of
                                    EQUAL => Int.compare (c1, c2)
                                  | ord => ord
                          val withKeys = List.map (fn (it, sc, origP) =>
                            (it, itemLane it, clusKey (itemCluster it), sc, origP)) scores
                          val sortedWithKeys = ListSort.sort (fn ((_, la, ka, sa, oa), (_, lb, kb, sb, ob)) =>
                            case Int.compare (la, lb) of
                              EQUAL =>
                                (case cmpClusKey (ka, kb) of
                                   EQUAL =>
                                     (case Real.compare (sa, sb) of
                                        EQUAL => Int.compare (oa, ob)
                                      | ord => ord)
                                 | ord => ord)
                            | ord => ord) withKeys
                        in
                          List.map (fn (it, _, _, sc, origP) => (it, sc, origP)) sortedWithKeys
                        end
                in
                  ignore (List.foldl (fn ((it, _, _), i) =>
                    (Array.update (arr, i, it); setPos (itemKey it, i); i + 1)) 0 sorted)
                end
            end

          fun canSwap (a : layer_item, b : layer_item) : bool =
            itemLane a = itemLane b andalso itemCluster a = itemCluster b

          fun transposePass () : bool =
            let
              val improved = ref false
              fun sweepLayer r =
                let
                  val arr = Array.sub (layersArr, r)
                  val len = Array.length arr
                  fun step i =
                    if i + 1 >= len then ()
                    else
                      let
                        val a = Array.sub (arr, i)
                        val b = Array.sub (arr, i + 1)
                      in
                        if canSwap (a, b) andalso adjacentSwapDelta (r, a, b) < 0 then
                          (Array.update (arr, i, b);
                           Array.update (arr, i + 1, a);
                           setPos (itemKey b, i);
                           setPos (itemKey a, i + 1);
                           improved := true)
                        else ();
                        step (i + 1)
                      end
                in
                  step 0
                end
              fun allLayers r =
                if r >= numLayers then () else (sweepLayer r; allLayers (r + 1))
            in
              allLayers 0;
              !improved
            end

          fun computeScore (useMedian : bool, tbl : (int * real * real * real) list IntTable.table, it : layer_item) : real =
            let
              val k = itemKey it
              val curPos = Real.fromInt (getPos k)
            in
              case IntTable.find (tbl, k) of
                NONE => curPos
              | SOME [] => curPos
              | SOME nbrs =>
                  if not useMedian then
                    let
                      val (sumW, totW) = List.foldl (fn ((nbrK, selfOff, nbrOff, w), (sw, tw)) =>
                        let val p = Real.fromInt (getPos nbrK) + 0.35 * (nbrOff - selfOff)
                        in (sw + w * p, tw + w) end) (0.0, 0.0) nbrs
                    in
                      if totW > 0.0 then sumW / totW else curPos
                    end
                  else
                    let
                      val vals = Vector.fromList (ListSort.sort Real.compare
                        (List.map (fn (nbrK, selfOff, nbrOff, _) =>
                           Real.fromInt (getPos nbrK) + 0.35 * (nbrOff - selfOff)) nbrs))
                      val m = Vector.length vals
                    in
                      if m = 1 then Vector.sub (vals, 0)
                      else if m mod 2 = 1 then Vector.sub (vals, m div 2)
                      else if m = 2 then 0.5 * (Vector.sub (vals, 0) + Vector.sub (vals, 1))
                      else
                        let
                          val left = Vector.sub (vals, m div 2 - 1) - Vector.sub (vals, 0)
                          val right = Vector.sub (vals, m - 1) - Vector.sub (vals, m div 2)
                        in
                          if left + right <= 1.0e~12 then
                            0.5 * (Vector.sub (vals, m div 2 - 1) + Vector.sub (vals, m div 2))
                          else
                            (Vector.sub (vals, m div 2 - 1) * right + Vector.sub (vals, m div 2) * left) / (left + right)
                        end
                    end
            end

          fun siftingPass () : unit =
            let
              fun siftLayer r =
                let
                  val arr = Array.sub (layersArr, r)
                  val len = Array.length arr
                  val uTbl = Array.sub (upAdj, r)
                  val dTbl = Array.sub (downAdj, r)
                  val origOrder = List.tabulate (len, fn i => Array.sub (arr, i))
                in
                  List.app (fn targetIt =>
                    let
                      val tk = itemKey targetIt
                      val curIdx = getPos tk
                      (* Find contiguous [lo, hi] allowed by lane & cluster *)
                      fun findLo i =
                        if i <= 0 then 0
                        else if canSwap (Array.sub (arr, i - 1), targetIt) then findLo (i - 1)
                        else i
                      fun findHi i =
                        if i + 1 >= len then len - 1
                        else if canSwap (Array.sub (arr, i + 1), targetIt) then findHi (i + 1)
                        else i
                      val lo = findLo curIdx
                      val hi = findHi curIdx
                    in
                      if lo >= hi then ()
                      else
                        let
                          val (tUp, ntUp) = if r > 0 then sortedNbrCoords (uTbl, tk) else ([], 0)
                          val (tDown, ntDown) = if r + 1 < numLayers then sortedNbrCoords (dTbl, tk) else ([], 0)
                          (* Move targetIt to lo *)
                          fun moveLeft i =
                            if i <= lo then ()
                            else
                              let val prev = Array.sub (arr, i - 1)
                              in
                                Array.update (arr, i, prev);
                                setPos (itemKey prev, i);
                                moveLeft (i - 1)
                              end
                          val () = moveLeft curIdx
                          val () = (Array.update (arr, lo, targetIt); setPos (tk, lo))
                          val bestPos = ref lo
                          val bestDelta = ref 0
                          val curDelta = ref 0
                          fun sweepRight i =
                            if i >= hi then ()
                            else
                              let
                                val nxt = Array.sub (arr, i + 1)
                                val nk = itemKey nxt
                                val dUp =
                                  if r > 0 then
                                    let val (nUp, nnUp) = sortedNbrCoords (uTbl, nk)
                                    in countPairDelta (tUp, ntUp, nUp, nnUp) end
                                  else 0
                                val dDown =
                                  if r + 1 < numLayers then
                                    let val (nDown, nnDown) = sortedNbrCoords (dTbl, nk)
                                    in countPairDelta (tDown, ntDown, nDown, nnDown) end
                                  else 0
                                val nd = !curDelta + dUp + dDown
                              in
                                Array.update (arr, i, nxt);
                                Array.update (arr, i + 1, targetIt);
                                setPos (nk, i);
                                setPos (tk, i + 1);
                                curDelta := nd;
                                if nd < !bestDelta then (bestDelta := nd; bestPos := i + 1) else ();
                                sweepRight (i + 1)
                              end
                          val () = sweepRight lo
                          (* Move back from hi to !bestPos *)
                          fun moveBack i =
                            if i <= !bestPos then ()
                            else
                              let val prev = Array.sub (arr, i - 1)
                              in
                                Array.update (arr, i, prev);
                                setPos (itemKey prev, i);
                                moveBack (i - 1)
                              end
                        in
                          moveBack hi;
                          Array.update (arr, !bestPos, targetIt);
                          setPos (tk, !bestPos)
                        end
                    end) origOrder
                end
              fun loop r = if r >= numLayers then () else (siftLayer r; loop (r + 1))
            in
              loop 0
            end

          val maxPasses = Int.min (passes, #maxIterations lim)
          val bestSnapshot = ref (Array.tabulate (numLayers, fn r =>
            let val arr = Array.sub (layersArr, r)
            in List.tabulate (Array.length arr, fn i => Array.sub (arr, i)) end))
          val bestCross = ref (totalCrossings ())

          fun maybeSaveBest () =
            let val c = totalCrossings ()
            in
              if c < !bestCross then
                (bestCross := c;
                 bestSnapshot := Array.tabulate (numLayers, fn r =>
                   let val arr = Array.sub (layersArr, r)
                   in List.tabulate (Array.length arr, fn i => Array.sub (arr, i)) end))
              else ()
            end

          val () =
            case strategy of
              CrossTranspose =>
                let
                  fun loop k =
                    if k >= maxPasses then ()
                    else if transposePass () then (maybeSaveBest (); loop (k + 1))
                    else ()
                in
                  loop 0
                end
            | CrossSifting =>
                let
                  fun loop k =
                    if k >= maxPasses orelse !bestCross = 0 then ()
                    else (siftingPass (); ignore (transposePass ()); maybeSaveBest (); loop (k + 1))
                in
                  loop 0
                end
            | CrossBarycenter =>
                let
                  fun down r =
                    if r >= numLayers then ()
                    else (sortLayerGrouped (r, fn it => computeScore (false, Array.sub (upAdj, r), it)); down (r + 1))
                  fun up r =
                    if r < 0 then ()
                    else (sortLayerGrouped (r, fn it => computeScore (false, Array.sub (downAdj, r), it)); up (r - 1))
                  fun loop k =
                    if k >= maxPasses orelse !bestCross = 0 then ()
                    else
                      (if k mod 2 = 0 then down 1 else up (numLayers - 2);
                       ignore (transposePass ());
                       maybeSaveBest ();
                       loop (k + 1))
                in
                  loop 0
                end
            | CrossMedian =>
                let
                  fun down r =
                    if r >= numLayers then ()
                    else (sortLayerGrouped (r, fn it => computeScore (true, Array.sub (upAdj, r), it)); down (r + 1))
                  fun up r =
                    if r < 0 then ()
                    else (sortLayerGrouped (r, fn it => computeScore (true, Array.sub (downAdj, r), it)); up (r - 1))
                  fun loop k =
                    if k >= maxPasses orelse !bestCross = 0 then ()
                    else
                      (if k mod 2 = 0 then down 1 else up (numLayers - 2);
                       ignore (transposePass ());
                       maybeSaveBest ();
                       loop (k + 1))
                in
                  loop 0
                end
        in
          {
            layers = Array.vector (!bestSnapshot),
            dummies = dummiesVec,
            crossings = !bestCross
          }
        end
    end

  fun minimizeCrossings (strategy : crossing_minimizer)
                        (lim : GraphVizLimits.limits)
                        (tg : topo_graph, cyc : cycle_result, rr : rank_result) : order_result =
    minimizeCrossingsCore (strategy, lim, 16, NONE, NONE, fn _ => 0.0, tg, cyc, rr)

  (* ---- Phase 4: Coordinate assignment (Brandes-Kopf & Network Simplex) ---- *)

  fun resolveNodePortsCanon (opts : options,
                             canonPos : G.point IntMap.map,
                             canonSize : (real * real) IntMap.map,
                             incEdges : topo_edge list,
                             u : Graph.node_id,
                             uPos : G.point) : GraphPort.port_spec list * (string * G.point * GraphPort.port_side) list =
    case (#nodePorts opts) u of
      NONE => ([], [])
    | SOME cfg =>
        let
          val (uw, uh) = getOpt (IntMap.find (canonSize, u), canonicalNodeSize (#rankdir opts, safeNodeSize (opts, u)))
          val cBox = {minX = #x uPos - 0.5 * uw, minY = #y uPos - 0.5 * uh,
                      maxX = #x uPos + 0.5 * uw, maxY = #y uPos + 0.5 * uh}
          val constraint = #constraint cfg

          (* Collect incident edge target positions for PortsFree / PortsFixedSide ordering *)
          val portNbrSum = ref StringMap.empty
          val portNbrCnt = ref StringMap.empty
          val portHintSide = ref StringMap.empty
          val () = List.app (fn (e : topo_edge) =>
            if #src e = u orelse #dst e = u then
              let
                val isSrc = (#src e = u)
                val other = if isSrc then #dst e else #src e
                val pOpt =
                  case (#edgePorts opts) (#edge e) of
                    SOME ep => if isSrc then #srcPort ep else #dstPort ep
                  | NONE => NONE
              in
                case (pOpt, IntMap.find (canonPos, other)) of
                  (SOME pid, SOME otherPos) =>
                    let
                      val cSide = if #y otherPos > #y uPos + 1.0e~6 then GraphPort.PortSouth
                                  else if #y otherPos < #y uPos - 1.0e~6 then GraphPort.PortNorth
                                  else if #x otherPos >= #x uPos then GraphPort.PortEast
                                  else GraphPort.PortWest
                      val coord =
                        case cSide of
                          GraphPort.PortNorth => #x otherPos
                        | GraphPort.PortSouth => #x otherPos
                        | _ => #y otherPos
                    in
                      portNbrSum := StringMap.insertWith (fn (a, b) => a + b) (!portNbrSum, pid, coord);
                      portNbrCnt := StringMap.insertWith (fn (a, b) => a + b) (!portNbrCnt, pid, 1);
                      if StringMap.member (!portHintSide, pid) then ()
                      else portHintSide := StringMap.insert (!portHintSide, pid, cSide)
                    end
                | _ => ()
              end
            else ()) incEdges

          fun avgCoord pid =
            case (StringMap.find (!portNbrSum, pid), StringMap.find (!portNbrCnt, pid)) of
              (SOME s, SOME c) => if c > 0 then SOME (s / Real.fromInt c) else NONE
            | _ => NONE

          (* Convert user port_specs to canonical side *)
          val canonSpecs = List.map (fn (sp : GraphPort.port_spec) =>
            let
              val cs0 = userSideToCanon (#rankdir opts, #side sp)
              val cs =
                case (constraint, cs0) of
                  (GraphPort.PortsFree, _) =>
                    getOpt (StringMap.find (!portHintSide, #id sp),
                            if cs0 = GraphPort.PortFree then GraphPort.PortSouth else cs0)
                | (_, GraphPort.PortFree) =>
                    getOpt (StringMap.find (!portHintSide, #id sp), GraphPort.PortSouth)
                | (_, s) => s
              val dir = #rankdir opts
              val ratioAdj =
                case #ratio sp of
                  NONE => NONE
                | SOME r =>
                    (case (dir, #side sp) of
                       (RankBT, GraphPort.PortEast) => SOME (1.0 - r)
                     | (RankBT, GraphPort.PortWest) => SOME (1.0 - r)
                     | (RankRL, GraphPort.PortNorth) => SOME (1.0 - r)
                     | (RankRL, GraphPort.PortSouth) => SOME (1.0 - r)
                     | _ => SOME r)
            in
              {
                id = #id sp,
                side = cs,
                order = #order sp,
                ratio = ratioAdj,
                borderOffsetPt = #borderOffsetPt sp,
                localOffset = #localOffset sp,
                size = #size sp
              }
            end) (#ports cfg)

          fun groupSide s = List.filter (fn (sp : GraphPort.port_spec) => #side sp = s) canonSpecs
          val sides = [GraphPort.PortNorth, GraphPort.PortSouth, GraphPort.PortEast, GraphPort.PortWest]

          fun resolveSide (side, sps) =
            if List.null sps then []
            else
              let
                val sorted =
                  case constraint of
                    GraphPort.PortsFixedPos => sps
                  | GraphPort.PortsFixedRatio => sps
                  | GraphPort.PortsFixedOrder =>
                      ListSort.sort (fn (a : GraphPort.port_spec, b : GraphPort.port_spec) =>
                        case Int.compare (#order a, #order b) of
                          EQUAL => String.compare (#id a, #id b)
                        | ord => ord) sps
                  | _ => (* PortsFree or PortsFixedSide: sort by incident neighbor coordinate *)
                      ListSort.sort (fn (a : GraphPort.port_spec, b : GraphPort.port_spec) =>
                        case (avgCoord (#id a), avgCoord (#id b)) of
                          (SOME ca, SOME cb) =>
                            (case Real.compare (ca, cb) of
                               EQUAL => Int.compare (#order a, #order b)
                             | ord => ord)
                        | (SOME _, NONE) => LESS
                        | (NONE, SOME _) => GREATER
                        | (NONE, NONE) => Int.compare (#order a, #order b)) sps
                val m = List.length sorted
                fun mapSorted (_, [], acc) = List.rev acc
                  | mapSorted (i, (sp : GraphPort.port_spec) :: rest, acc) =
                      let
                        val ratioVal =
                          case constraint of
                            GraphPort.PortsFixedRatio => getOpt (#ratio sp, Real.fromInt (i + 1) / Real.fromInt (m + 1))
                          | GraphPort.PortsFixedPos => getOpt (#ratio sp, Real.fromInt (i + 1) / Real.fromInt (m + 1))
                          | _ =>
                              (case #ratio sp of
                                 SOME r => r
                               | NONE => Real.fromInt (i + 1) / Real.fromInt (m + 1))
                        val sp' : GraphPort.port_spec = {
                          id = #id sp,
                          side = side,
                          order = #order sp,
                          ratio = SOME ratioVal,
                          borderOffsetPt = #borderOffsetPt sp,
                          localOffset = #localOffset sp,
                          size = #size sp
                        }
                        val pCanon = GraphPort.resolvePortBox (cBox, sp')
                      in
                        mapSorted (i + 1, rest, (#id sp, pCanon, side) :: acc)
                      end
              in
                mapSorted (0, sorted, [])
              end

          val resolved = List.concat (List.map (fn s => resolveSide (s, groupSide s)) sides)
        in
          (canonSpecs, resolved)
        end

  fun assignCoordsCore (strategy : coord_assigner,
                        opts : options,
                        laneOfNode : int IntMap.map option,
                        sortedLanes : swimlane_spec list,
                        laneMode : int, (* 0 = none, 1 = transverse, 2 = rank *)
                        tg : topo_graph,
                        cyc : cycle_result,
                        rr : rank_result,
                        ord : order_result) : coord_result * (int * G.box) list =
    let
      val layersVec = #layers ord
      val numLayers = Vector.length layersVec
      val dummiesVec = #dummies ord
      val numDummies = Vector.length dummiesVec
      val nodesList = #nodes tg
      val nReal = List.length nodesList
    in
      if numLayers = 0 orelse nReal = 0 then
        ({nodes = Vector.fromList [], ports = Vector.fromList [],
          clusters = Vector.fromList [], dummyPositions = []}, [])
      else
        let
          val dir = #rankdir opts
          val nodesep = #nodesepPt opts
          val ranksep = #ranksepPt opts
          val clusPad = #clusterPaddingPt opts

          (* Dense indexing for ALL layer items (real nodes + dummies) 0 .. totalItems - 1 *)
          val itemListDyn = DynArray.new (nReal + numDummies, RealNode 0)
          val itemToIdx = IntTable.new (Int.max (32, nReal + numDummies))
          val itemLayer = DynArray.new (nReal + numDummies, 0)
          val itemPos = DynArray.new (nReal + numDummies, 0)
          val itemWidth = DynArray.new (nReal + numDummies, 0.0)
          val itemHeight = DynArray.new (nReal + numDummies, 0.0)

          val layerItemIdxs = Array.tabulate (numLayers, fn r =>
            let
              val items = Vector.sub (layersVec, r)
            in
              Array.fromList (List.map (fn it =>
                let
                  val idx = DynArray.length itemListDyn
                  val (w, h) =
                    case it of
                      RealNode u => canonicalNodeSize (dir, safeNodeSize (opts, u))
                    | DummyNode d =>
                        let val recD = Vector.sub (dummiesVec, d)
                        in (#widthPt recD, #heightPt recD) end
                in
                  DynArray.push (itemListDyn, it);
                  IntTable.insert (itemToIdx, itemKey it, idx);
                  DynArray.push (itemLayer, r);
                  DynArray.push (itemPos, 0);
                  DynArray.push (itemWidth, w);
                  DynArray.push (itemHeight, h);
                  idx
                end) items)
            end)

          val () = Array.appi (fn (_, arr) =>
            Array.appi (fn (p, idx) => DynArray.update (itemPos, idx, p)) arr) layerItemIdxs

          val totalItems = DynArray.length itemListDyn
          fun idxOfKey k = IntTable.find (itemToIdx, k)
          fun isDummyIdx idx = case DynArray.sub (itemListDyn, idx) of DummyNode _ => true | RealNode _ => false
          fun widthOf idx = DynArray.sub (itemWidth, idx)
          fun heightOf idx = DynArray.sub (itemHeight, idx)
          fun layerOf idx = DynArray.sub (itemLayer, idx)
          fun posOf idx = DynArray.sub (itemPos, idx)

          (* Pre-index dagEdges by edgeId and precompute O(1) item lane / cluster arrays *)
          val dagEdgeTbl : topo_edge IntTable.table = IntTable.new (Int.max (16, List.length (#dagEdges cyc)))
          val () = List.app (fn (e : topo_edge) => IntTable.insert (dagEdgeTbl, #edge e, e)) (#dagEdges cyc)

          val itemLaneArr = Array.tabulate (totalItems, fn idx =>
            case laneOfNode of
              NONE => ~1
            | SOME lm =>
                (case DynArray.sub (itemListDyn, idx) of
                   RealNode u => getOpt (IntMap.find (lm, u), 1000000000)
                 | DummyNode d =>
                     let val recD = Vector.sub (dummiesVec, d)
                     in
                       case IntTable.find (dagEdgeTbl, #edge recD) of
                         SOME e =>
                           let val ls = getOpt (IntMap.find (lm, #src e), 1000000000)
                               val ld = getOpt (IntMap.find (lm, #dst e), 1000000000)
                           in Int.min (ls, ld) end
                       | NONE => 1000000000
                     end))

          val itemClusterArr = Array.tabulate (totalItems, fn idx =>
            case #hierarchy opts of
              NONE => ~1
            | SOME h =>
                (case DynArray.sub (itemListDyn, idx) of
                   RealNode u =>
                     if u >= 0 andalso u < GraphHierarchy.nodeCount h then GraphHierarchy.nodeCluster (h, u) else ~1
                 | DummyNode d =>
                     let val recD = Vector.sub (dummiesVec, d)
                     in
                       case IntTable.find (dagEdgeTbl, #edge recD) of
                         SOME e =>
                           if #src e >= 0 andalso #src e < GraphHierarchy.nodeCount h
                              andalso #dst e >= 0 andalso #dst e < GraphHierarchy.nodeCount h then
                             GraphHierarchy.nodeLca (h, #src e, #dst e)
                           else ~1
                       | NONE => ~1
                     end))

          fun laneOfItemIdx idx = Array.sub (itemLaneArr, idx)
          fun clusterOfItemIdx idx = Array.sub (itemClusterArr, idx)

          (* Cluster border padding between adjacent items a and b in the same layer *)
          fun clusterGap (ia : int, ib : int) : real =
            case #hierarchy opts of
              NONE => 0.0
            | SOME h =>
                let
                  val ca = clusterOfItemIdx ia
                  val cb = clusterOfItemIdx ib
                in
                  if ca < 0 orelse cb < 0 orelse ca = cb then 0.0
                  else
                    let
                      val lcaC = GraphHierarchy.lca (h, ca, cb)
                      val d = (GraphHierarchy.depth (h, ca) - GraphHierarchy.depth (h, lcaC))
                            + (GraphHierarchy.depth (h, cb) - GraphHierarchy.depth (h, lcaC))
                    in
                      Real.fromInt d * clusPad
                    end
                end

          fun sepBetween (ia : int, ib : int) : real =
            let
              val base = 0.5 * (widthOf ia + widthOf ib) + nodesep
              val cg = clusterGap (ia, ib)
              val lg =
                if laneMode = 1 andalso laneOfItemIdx ia <> laneOfItemIdx ib then nodesep * 0.5
                else 0.0
            in
              base + cg + lg
            end

          (* Reconstruct single-rank item-index segments across layers *)
          val rankMap = List.foldl (fn ((u, r), m) => IntMap.insert (m, u, r)) IntMap.empty (#ranks rr)
          fun rankOf u = getOpt (IntMap.find (rankMap, u), 0)

          val edgeDummies = IntTable.new (Int.max (8, numDummies))
          val () = Vector.appi (fn (dId, dRec : dummy_node) =>
            let val cur = getOpt (IntTable.find (edgeDummies, #edge dRec), [] : (int * int) list)
            in IntTable.insert (edgeDummies, #edge dRec, (#rank dRec, dId) :: cur) end) dummiesVec

          val segPairs = ref ([] : (int * int * real) list) (* upperIdx, lowerIdx, weight *)
          val upperNbrs = Array.array (totalItems, [] : int list)
          val lowerNbrs = Array.array (totalItems, [] : int list)

          val () = List.app (fn (e : topo_edge) =>
            let
              val rS = rankOf (#src e)
              val rD = rankOf (#dst e)
            in
              if rD <= rS then ()
              else
                case (idxOfKey (#src e), idxOfKey (#dst e)) of
                  (SOME sIdx, SOME dIdx) =>
                    let
                      val ds = ListSort.sort (fn ((r1, _), (r2, _)) => Int.compare (r1, r2))
                        (getOpt (IntTable.find (edgeDummies, #edge e), []))
                      val chainIdxs =
                        sIdx :: (List.mapPartial (fn (_, dId) => idxOfKey (~1 - dId)) ds) @ [dIdx]
                      fun addChain (a :: (rest as (b :: _))) =
                            (segPairs := (a, b, #weight e) :: !segPairs;
                             Array.update (lowerNbrs, a, b :: Array.sub (lowerNbrs, a));
                             Array.update (upperNbrs, b, a :: Array.sub (upperNbrs, b));
                             addChain rest)
                        | addChain _ = ()
                    in
                      addChain chainIdxs
                    end
                | _ => ()
            end) (#dagEdges cyc)

          val () =
            let
              fun sortNbrs i =
                if i >= totalItems then ()
                else
                  (Array.update (upperNbrs, i, ListSort.sort (fn (a, b) => Int.compare (posOf a, posOf b)) (Array.sub (upperNbrs, i)));
                   Array.update (lowerNbrs, i, ListSort.sort (fn (a, b) => Int.compare (posOf a, posOf b)) (Array.sub (lowerNbrs, i)));
                   sortNbrs (i + 1))
            in sortNbrs 0 end

          (* Brandes-Kopf coordinate assignment *)
          fun brandesKopfSolve () : real array =
            let
              (* Type-1 conflicts: non-inner segment crossing an inner (dummy-dummy) segment.
                 O(V + E) exact detection via per-layer bucketization + prefix-max / suffix-min. *)
              val conflictPairs = Array.array (totalItems, [] : int list)
              fun markConflict (u, v) =
                Array.update (conflictPairs, v, u :: Array.sub (conflictPairs, v))
              fun isConflicted (u, v) =
                List.exists (fn x => x = u) (Array.sub (conflictPairs, v))

              val segsByLayer = Array.array (numLayers, [] : (int * int) list)
              val () = List.app (fn (u, v, _) =>
                let val ru = layerOf u
                in
                  if ru >= 0 andalso ru + 1 < numLayers andalso layerOf v = ru + 1 then
                    Array.update (segsByLayer, ru, (u, v) :: Array.sub (segsByLayer, ru))
                  else ()
                end) (!segPairs)

              val () =
                let
                  val infPos = totalItems + 1
                  fun scanLayer r =
                    if r >= numLayers - 1 then ()
                    else
                      let
                        val layerSegs = Array.sub (segsByLayer, r)
                        val nNext = Array.length (Array.sub (layerItemIdxs, r + 1))
                        val hasInner = ref false
                        val innerMaxAt = Array.array (nNext, ~1)
                        val innerMinAt = Array.array (nNext, infPos)
                        val () = List.app (fn (u, v) =>
                          if isDummyIdx u andalso isDummyIdx v then
                            let
                              val pu = posOf u
                              val pv = posOf v
                            in
                              hasInner := true;
                              if pu > Array.sub (innerMaxAt, pv) then Array.update (innerMaxAt, pv, pu) else ();
                              if pu < Array.sub (innerMinAt, pv) then Array.update (innerMinAt, pv, pu) else ()
                            end
                          else ()) layerSegs
                      in
                        if !hasInner then
                          let
                            val prefMax = Array.array (nNext, ~1)
                            val suffMin = Array.array (nNext, infPos)
                            fun buildPref (i, cur) =
                              if i >= nNext then ()
                              else
                                (Array.update (prefMax, i, cur);
                                 buildPref (i + 1, Int.max (cur, Array.sub (innerMaxAt, i))))
                            fun buildSuff (i, cur) =
                              if i < 0 then ()
                              else
                                (Array.update (suffMin, i, cur);
                                 buildSuff (i - 1, Int.min (cur, Array.sub (innerMinAt, i))))
                          in
                            buildPref (0, ~1);
                            buildSuff (nNext - 1, infPos);
                            List.app (fn (u, v) =>
                              if not (isDummyIdx u andalso isDummyIdx v) then
                                let
                                  val pu = posOf u
                                  val pv = posOf v
                                in
                                  if Array.sub (prefMax, pv) > pu orelse Array.sub (suffMin, pv) < pu then
                                    markConflict (u, v)
                                  else ()
                                end
                              else ()) layerSegs
                          end
                        else ();
                        scanLayer (r + 1)
                      end
                in scanLayer 0 end

              fun runPass (down : bool, leftToRight : bool) : real array =
                let
                  val root = Array.tabulate (totalItems, fn i => i)
                  val align = Array.tabulate (totalItems, fn i => i)

                  (* Vertical alignment *)
                  val rStart = if down then 1 else numLayers - 2
                  val rStep = if down then 1 else ~1
                  fun alignLayer r =
                    if r < 0 orelse r >= numLayers then ()
                    else
                      let
                        val arr = Array.sub (layerItemIdxs, r)
                        val len = Array.length arr
                        val adjLayer = if down then r - 1 else r + 1
                        val adjLen = Array.length (Array.sub (layerItemIdxs, adjLayer))
                        val bound = ref (if leftToRight then ~1 else adjLen)
                        val iStart = if leftToRight then 0 else len - 1
                        val iStep = if leftToRight then 1 else ~1
                        fun step i =
                          if i < 0 orelse i >= len then ()
                          else
                            let
                              val v = Array.sub (arr, i)
                              val nbrs = if down then Array.sub (upperNbrs, v) else Array.sub (lowerNbrs, v)
                              val d = List.length nbrs
                            in
                              if d > 0 then
                                let
                                  val m1 = (d - 1) div 2
                                  val m2 = d div 2
                                  val cands = if m1 = m2 then [List.nth (nbrs, m1)]
                                              else if leftToRight then [List.nth (nbrs, m1), List.nth (nbrs, m2)]
                                              else [List.nth (nbrs, m2), List.nth (nbrs, m1)]
                                  fun tryCand [] = ()
                                    | tryCand (u :: cs) =
                                        if Array.sub (align, v) = v then
                                          let
                                            val pu = posOf u
                                            val okDir = if leftToRight then !bound < pu else !bound > pu
                                            val okConf =
                                              if down then not (isConflicted (u, v))
                                              else not (isConflicted (v, u))
                                            val okLane =
                                              laneMode <> 1 orelse laneOfItemIdx u = laneOfItemIdx v
                                          in
                                            if okDir andalso okConf andalso okLane then
                                              (Array.update (align, u, v);
                                               Array.update (root, v, Array.sub (root, u));
                                               Array.update (align, v, Array.sub (root, v));
                                               bound := pu)
                                            else tryCand cs
                                          end
                                        else ()
                                in
                                  tryCand cands
                                end
                              else ();
                              step (i + iStep)
                            end
                      in
                        step iStart;
                        alignLayer (r + rStep)
                      end
                  val () = alignLayer rStart

                  (* Iterative horizontal compaction on block roots (stack-safe on wide layers) *)
                  val sink = Array.tabulate (totalItems, fn i => i)
                  val shift = Array.array (totalItems, if leftToRight then Real.posInf else Real.negInf)
                  val xCoord = Array.array (totalItems, 0.0)
                  val bState = Array.array (totalItems, 0) (* 0 = unvisited, 1 = active, 2 = done *)

                  fun placeBlock startV =
                    if Array.sub (bState, startV) <> 0 then ()
                    else
                      let
                        val () = Array.update (bState, startV, 1)
                        val () = Array.update (xCoord, startV, 0.0)
                        val stk = ref [(startV, startV, ref true, false)]
                        fun loop () =
                          case !stk of
                            [] => ()
                          | (v, w, isFirst, resumed) :: rest =>
                              let
                                val rw = layerOf w
                                val pw = posOf w
                                val arr = Array.sub (layerItemIdxs, rw)
                                val hasPred = if leftToRight then pw > 0 else pw + 1 < Array.length arr
                                fun advance () =
                                  let val nxt = Array.sub (align, w)
                                  in
                                    if nxt <> v then
                                      (stk := (v, nxt, isFirst, false) :: rest; loop ())
                                    else
                                      (Array.update (bState, v, 2);
                                       stk := rest;
                                       loop ())
                                  end
                              in
                                if hasPred then
                                  let
                                    val predIdx = Array.sub (arr, if leftToRight then pw - 1 else pw + 1)
                                    val u = Array.sub (root, predIdx)
                                    val stU = Array.sub (bState, u)
                                  in
                                    if not resumed andalso stU = 0 then
                                      (Array.update (bState, u, 1);
                                       Array.update (xCoord, u, 0.0);
                                       stk := (u, u, ref true, false) :: (v, w, isFirst, true) :: rest;
                                       loop ())
                                    else
                                      (if stU = 2 then
                                         let
                                           val () =
                                             if Array.sub (sink, v) = v then
                                               Array.update (sink, v, Array.sub (sink, u))
                                             else ()
                                           val sep = if leftToRight then sepBetween (predIdx, w) else sepBetween (w, predIdx)
                                           val sv = Array.sub (sink, v)
                                           val su = Array.sub (sink, u)
                                         in
                                           if sv <> su then
                                             if leftToRight then
                                               let val gap = Array.sub (xCoord, v) - Array.sub (xCoord, u) - sep
                                               in if gap < Array.sub (shift, su) then Array.update (shift, su, gap) else () end
                                             else
                                               let val gap = Array.sub (xCoord, v) - Array.sub (xCoord, u) + sep
                                               in if gap > Array.sub (shift, su) then Array.update (shift, su, gap) else () end
                                           else
                                             let
                                               val candX =
                                                 if leftToRight then Array.sub (xCoord, u) + sep
                                                 else Array.sub (xCoord, u) - sep
                                               val better =
                                                 if !isFirst then true
                                                 else if leftToRight then candX > Array.sub (xCoord, v)
                                                 else candX < Array.sub (xCoord, v)
                                             in
                                               if better then
                                                 (Array.update (xCoord, v, candX); isFirst := false)
                                               else ()
                                             end
                                         end
                                       else ();
                                       advance ())
                                  end
                                else advance ()
                              end
                      in
                        loop ()
                      end

                  val () =
                    let
                      fun placeAll i =
                        if i >= totalItems then ()
                        else (if Array.sub (root, i) = i then placeBlock i else (); placeAll (i + 1))
                    in placeAll 0 end

                  val () =
                    let
                      fun copyCoord i =
                        if i >= totalItems then ()
                        else
                          let
                            val ri = Array.sub (root, i)
                            val xR = Array.sub (xCoord, ri)
                            val si = Array.sub (sink, ri)
                            val sh = Array.sub (shift, si)
                            val finalX =
                              if Real.isFinite sh then xR + sh else xR
                          in
                            Array.update (xCoord, i, finalX);
                            copyCoord (i + 1)
                          end
                    in copyCoord 0 end
                in
                  xCoord
                end

              val x0 = runPass (true, true)
              val x1 = runPass (true, false)
              val x2 = runPass (false, true)
              val x3 = runPass (false, false)
              val passesArr = [x0, x1, x2, x3]

              (* Align all 4 layouts to the smallest-width one and take median of 4 *)
              fun boundsOf arr =
                let
                  fun scan (i, lo, hi) =
                    if i >= totalItems then (lo, hi)
                    else
                      let
                        val x = Array.sub (arr, i)
                        val hw = 0.5 * widthOf i
                      in
                        scan (i + 1, Real.min (lo, x - hw), Real.max (hi, x + hw))
                      end
                in
                  scan (0, Real.posInf, Real.negInf)
                end

              val boundsList = List.map boundsOf passesArr
              val (minLo, _) =
                let
                  fun pick ([], _, bLo, bHi, _) = (bLo, bHi)
                    | pick ((lo, hi) :: rest, idx, bLo, bHi, bW) =
                        let val w = hi - lo
                        in
                          if idx = 0 orelse w < bW then pick (rest, idx + 1, lo, hi, w)
                          else pick (rest, idx + 1, bLo, bHi, bW)
                        end
                in
                  pick (boundsList, 0, 0.0, 0.0, Real.posInf)
                end
              val aligned = ListPair.map (fn (arr, (lo, _)) =>
                let
                  val shift = minLo - lo
                in
                  Array.tabulate (totalItems, fn i => Array.sub (arr, i) + shift)
                end) (passesArr, boundsList)

              val xBal = Array.tabulate (totalItems, fn i =>
                let
                  val vs = ListSort.sort Real.compare (List.map (fn a => Array.sub (a, i)) aligned)
                in
                  case vs of
                    [_, b, c, _] => 0.5 * (b + c)
                  | _ => 0.0
                end)
            in
              xBal
            end

          (* Network Simplex coordinate compaction *)
          fun networkSimplexCoordSolve () : real array =
            let
              val numAux = List.length (!segPairs)
              val numVars = totalItems + numAux
              val supplyArr = Array.array (numVars, 0.0)
              val ineqs = ref ([] : (int * int * real) list) (* x[v] - x[u] >= d => arc v -> u, cost = -d *)

              (* Layer order constraints *)
              val () = Array.appi (fn (_, arr) =>
                let
                  val len = Array.length arr
                  fun walk i =
                    if i + 1 >= len then ()
                    else
                      let
                        val u = Array.sub (arr, i)
                        val v = Array.sub (arr, i + 1)
                      in
                        ineqs := (u, v, sepBetween (u, v)) :: !ineqs;
                        walk (i + 1)
                      end
                in walk 0 end) layerItemIdxs

              (* Edge length linearization via auxiliary nodes *)
              val () = ignore (List.foldl (fn ((u, v, w0), k) =>
                let
                  val w = if w0 > 0.0 then w0 else 1.0
                  val a = totalItems + k
                in
                  Array.update (supplyArr, u, Array.sub (supplyArr, u) + w);
                  Array.update (supplyArr, v, Array.sub (supplyArr, v) + w);
                  Array.update (supplyArr, a, Array.sub (supplyArr, a) - 2.0 * w);
                  ineqs := (a, u, 0.0) :: (a, v, 0.0) :: !ineqs;
                  k + 1
                end) 0 (!segPairs))

              val iqList = !ineqs
            in
              if List.null iqList then Array.array (totalItems, 0.0)
              else
                let
                  val edgeList = List.map (fn (u, v, _) => (v, u)) iqList
                  val csr = GraphCsr.fromEdgesUnweighted {
                    direction = GraphCsr.Directed,
                    nodeCount = numVars,
                    edges = edgeList
                  }
                  val capVec = Vector.tabulate (List.length iqList, fn _ => Real.posInf)
                  val costVec = Vector.fromList (List.map (fn (_, _, d) => ~d) iqList)
                  val res = GraphFlow.networkSimplex {
                    graph = GraphCsr.fullView csr,
                    supply = Array.vector supplyArr,
                    lower = NONE,
                    capacity = capVec,
                    cost = costVec
                  }
                in
                  case #status res of
                    GraphFlow.McfOptimal =>
                      let val pots = #potentials res
                      in
                        if Vector.all Real.isFinite pots then
                          Array.tabulate (totalItems, fn i => Vector.sub (pots, i))
                        else brandesKopfSolve ()
                      end
                  | _ => brandesKopfSolve ()
                end
            end

          val xCoords =
            case strategy of
              CoordBrandesKopf => brandesKopfSolve ()
            | CoordNetworkSimplex => networkSimplexCoordSolve ()

          (* Guarantee strict intra-layer non-overlap and cluster/swimlane separation *)
          fun enforceIntraLayerSep () =
            Array.appi (fn (_, arr) =>
              let
                val len = Array.length arr
                fun fix i =
                  if i + 1 >= len then ()
                  else
                    let
                      val u = Array.sub (arr, i)
                      val v = Array.sub (arr, i + 1)
                      val req = Array.sub (xCoords, u) + sepBetween (u, v)
                    in
                      if Array.sub (xCoords, v) < req then Array.update (xCoords, v, req) else ();
                      fix (i + 1)
                    end
              in
                fix 0
              end) layerItemIdxs
          val () = enforceIntraLayerSep ()

          (* Guarantee horizontal disjointness of sibling compound clusters with overlapping rank spans *)
          val () =
            case #hierarchy opts of
              NONE => ()
            | SOME h =>
                let
                  val cCount = GraphHierarchy.clusterCount h
                in
                  if cCount <= 1 then ()
                  else
                    let
                      val realItemsByNode = IntTable.new (Int.max (16, nReal))
                      val () =
                        let
                          fun reg i =
                            if i >= totalItems then ()
                            else
                              (case DynArray.sub (itemListDyn, i) of
                                 RealNode u => IntTable.insert (realItemsByNode, u, i)
                               | DummyNode _ => ();
                               reg (i + 1))
                        in reg 0 end

                      val cMinR = Array.array (cCount, numLayers)
                      val cMaxR = Array.array (cCount, ~1)
                      val cMinX = Array.array (cCount, Real.posInf)
                      val cMaxX = Array.array (cCount, Real.negInf)
                      val cHasNodes = Array.array (cCount, false)

                      fun subtreeItems c =
                        let
                          val direct = List.mapPartial (fn u => IntTable.find (realItemsByNode, u))
                            (GraphHierarchy.directNodes (h, c))
                          val kidItems = List.concat (List.map subtreeItems (GraphHierarchy.children (h, c)))
                        in
                          direct @ kidItems
                        end

                      fun shiftSubtree (c, dx) =
                        if Real.abs dx <= 1.0e~9 then ()
                        else
                          List.app (fn idx =>
                            Array.update (xCoords, idx, Array.sub (xCoords, idx) + dx)) (subtreeItems c)

                      fun computeClusterMetrics c =
                        let
                          val kids = GraphHierarchy.children (h, c)
                          val () = List.app computeClusterMetrics kids
                          val direct = List.mapPartial (fn u => IntTable.find (realItemsByNode, u))
                            (GraphHierarchy.directNodes (h, c))
                          val (mnR0, mxR0, mnX0, mxX0, has0) = List.foldl (fn (idx, (r0, r1, x0, x1, _)) =>
                            let
                              val r = layerOf idx
                              val x = Array.sub (xCoords, idx)
                              val hw = 0.5 * widthOf idx
                            in
                              (Int.min (r0, r), Int.max (r1, r),
                               Real.min (x0, x - hw), Real.max (x1, x + hw), true)
                            end) (numLayers, ~1, Real.posInf, Real.negInf, false) direct

                          (* Separate sibling sub-clusters whose rank spans overlap *)
                          val activeKids = List.filter (fn k => Array.sub (cHasNodes, k)) kids
                          val sortedKids = ListSort.sort (fn (k1, k2) =>
                            let
                              val m1 = 0.5 * (Array.sub (cMinX, k1) + Array.sub (cMaxX, k1))
                              val m2 = 0.5 * (Array.sub (cMinX, k2) + Array.sub (cMaxX, k2))
                            in
                              case Real.compare (m1, m2) of
                                EQUAL => Int.compare (k1, k2)
                              | ord => ord
                            end) activeKids

                          fun placeKids ([], _) = ()
                            | placeKids (k :: ks, placed) =
                                let
                                  val kMinR = Array.sub (cMinR, k)
                                  val kMaxR = Array.sub (cMaxR, k)
                                  val reqX = List.foldl (fn (prev, best) =>
                                    if Array.sub (cMinR, prev) <= kMaxR andalso kMinR <= Array.sub (cMaxR, prev) then
                                      Real.max (best, Array.sub (cMaxX, prev) + nodesep)
                                    else best) Real.negInf placed
                                  val curMinX = Array.sub (cMinX, k)
                                in
                                  if Real.isFinite reqX andalso curMinX < reqX then
                                    let val dx = reqX - curMinX
                                    in
                                      shiftSubtree (k, dx);
                                      Array.update (cMinX, k, curMinX + dx);
                                      Array.update (cMaxX, k, Array.sub (cMaxX, k) + dx);
                                      (* Also shift any items in subsequent sibling clusters right by dx if needed *)
                                      ()
                                    end
                                  else ();
                                  placeKids (ks, k :: placed)
                                end
                          val () = placeKids (sortedKids, [])

                          val (mnR, mxR, mnX, mxX, has) = List.foldl (fn (k, (r0, r1, x0, x1, hFlag)) =>
                            (Int.min (r0, Array.sub (cMinR, k)),
                             Int.max (r1, Array.sub (cMaxR, k)),
                             Real.min (x0, Array.sub (cMinX, k)),
                             Real.max (x1, Array.sub (cMaxX, k)),
                             hFlag orelse Array.sub (cHasNodes, k))) (mnR0, mxR0, mnX0, mxX0, has0) activeKids
                        in
                          Array.update (cHasNodes, c, has);
                          if has then
                            (Array.update (cMinR, c, mnR);
                             Array.update (cMaxR, c, mxR);
                             Array.update (cMinX, c, mnX - clusPad);
                             Array.update (cMaxX, c, mxX + clusPad))
                          else ()
                        end
                    in
                      computeClusterMetrics (GraphHierarchy.root h);
                      enforceIntraLayerSep ()
                    end
                end

          (* Enforce TransverseLanes contiguity and minSizePt across all layers *)
          val transverseLaneBoxes = ref ([] : (int * real * real) list)
          val () =
            if laneMode = 1 andalso not (List.null sortedLanes) then
              let
                val numL = List.length sortedLanes
                val laneItems = Array.array (numL, [] : int list)
                val () =
                  let
                    fun scan i =
                      if i >= totalItems then ()
                      else
                        let val li = laneOfItemIdx i
                        in
                          if li >= 0 andalso li < numL then
                            Array.update (laneItems, li, i :: Array.sub (laneItems, li))
                          else ();
                          scan (i + 1)
                        end
                  in scan 0 end

                fun enforceLane (_, [], _, acc) = List.rev acc
                  | enforceLane (k, (sp : swimlane_spec) :: restLanes, prevRight, acc) =
                      let
                        val minW = if Real.isFinite (#minSizePt sp) andalso #minSizePt sp > 0.0 then #minSizePt sp else 0.0
                        val items = Array.sub (laneItems, k)
                      in
                        case items of
                          [] =>
                            let
                              val lLeft = prevRight
                              val lRight = lLeft + Real.max (minW, nodesep)
                            in
                              enforceLane (k + 1, restLanes, lRight, (#id sp, lLeft, lRight) :: acc)
                            end
                        | _ =>
                            let
                              val (minX, maxX) = List.foldl (fn (idx, (lo, hi)) =>
                                let val x = Array.sub (xCoords, idx)
                                    val hw = 0.5 * widthOf idx
                                in (Real.min (lo, x - hw), Real.max (hi, x + hw)) end)
                                (Real.posInf, Real.negInf) items
                              val pad = 0.5 * nodesep
                              val desiredLeft = prevRight
                              val shift = (desiredLeft + pad) - minX
                              val () =
                                if Real.abs shift > 1.0e~9 then
                                  List.app (fn idx => Array.update (xCoords, idx, Array.sub (xCoords, idx) + shift)) items
                                else ()
                              val shiftedRight = maxX + shift + pad
                              val laneRight = Real.max (shiftedRight, desiredLeft + minW)
                            in
                              enforceLane (k + 1, restLanes, laneRight, (#id sp, desiredLeft, laneRight) :: acc)
                            end
                      end
                val minStart =
                  let
                    fun scan (i, lo) =
                      if i >= totalItems then lo
                      else scan (i + 1, Real.min (lo, Array.sub (xCoords, i) - 0.5 * widthOf i))
                  in scan (0, 0.0) end
              in
                transverseLaneBoxes := enforceLane (0, sortedLanes, minStart, [])
              end
            else ()

          (* Shift all x coordinates so min left edge = 0.0 *)
          val minLeftX =
            let
              fun scan (i, lo) =
                if i >= totalItems then lo
                else scan (i + 1, Real.min (lo, Array.sub (xCoords, i) - 0.5 * widthOf i))
            in scan (0, Real.posInf) end
          val xShift = if Real.isFinite minLeftX then ~minLeftX else 0.0
          val () = Array.modify (fn x => x + xShift) xCoords
          val () = transverseLaneBoxes := List.map (fn (lid, l, r) => (lid, l + xShift, r + xShift)) (!transverseLaneBoxes)

          (* Compute canonical Y coordinates per layer respecting cluster padding & RankLanes *)
          val layerHeight = Array.tabulate (numLayers, fn r =>
            let val arr = Array.sub (layerItemIdxs, r)
            in Array.foldl (fn (idx, best) => Real.max (best, heightOf idx)) 0.0 arr end)

          val clusterDepthGap = Array.array (Int.max (1, numLayers), 0.0)
          val () =
            case #hierarchy opts of
              NONE => ()
            | SOME h =>
                let
                  val cCount = GraphHierarchy.clusterCount h
                  val cMinR = Array.array (cCount, numLayers)
                  val cMaxR = Array.array (cCount, ~1)
                  val () = List.app (fn u =>
                    if u >= 0 andalso u < GraphHierarchy.nodeCount h then
                      let
                        val r = rankOf u
                        fun bump c =
                          (if r < Array.sub (cMinR, c) then Array.update (cMinR, c, r) else ();
                           if r > Array.sub (cMaxR, c) then Array.update (cMaxR, c, r) else ();
                           case GraphHierarchy.parent (h, c) of SOME p => bump p | NONE => ())
                      in
                        bump (GraphHierarchy.nodeCluster (h, u))
                      end
                    else ()) nodesList
                  fun addPad c =
                    if c >= cCount then ()
                    else
                      (if c <> GraphHierarchy.root h andalso Array.sub (cMaxR, c) >= Array.sub (cMinR, c) then
                         let
                           val mn = Array.sub (cMinR, c)
                           val mx = Array.sub (cMaxR, c)
                         in
                           if mn > 0 then
                             Array.update (clusterDepthGap, mn, Array.sub (clusterDepthGap, mn) + clusPad)
                           else ();
                           if mx + 1 < numLayers then
                             Array.update (clusterDepthGap, mx + 1, Array.sub (clusterDepthGap, mx + 1) + clusPad)
                           else ()
                         end
                       else ();
                       addPad (c + 1))
                in
                  addPad 0
                end

          val layerCenterY = Array.array (numLayers, 0.0)
          val () =
            let
              val () = Array.update (layerCenterY, 0, 0.5 * Array.sub (layerHeight, 0))
              fun fillY r =
                if r >= numLayers then ()
                else
                  let
                    val prevY = Array.sub (layerCenterY, r - 1)
                    val gap = ranksep + Array.sub (clusterDepthGap, r)
                    val cy = prevY + 0.5 * Array.sub (layerHeight, r - 1) + gap + 0.5 * Array.sub (layerHeight, r)
                  in
                    Array.update (layerCenterY, r, cy);
                    fillY (r + 1)
                  end
            in
              fillY 1
            end

          (* RankLanes vertical minSizePt enforcement *)
          val rankLaneBoxes = ref ([] : (int * real * real) list)
          val () =
            if laneMode = 2 andalso not (List.null sortedLanes) then
              let
                val numL = List.length sortedLanes
                val laneMinR = Array.array (numL, numLayers)
                val laneMaxR = Array.array (numL, ~1)
                val () = List.app (fn u =>
                  case laneOfNode of
                    NONE => ()
                  | SOME lm =>
                      (case IntMap.find (lm, u) of
                         SOME k =>
                           let val r = rankOf u
                           in
                             if r < Array.sub (laneMinR, k) then Array.update (laneMinR, k, r) else ();
                             if r > Array.sub (laneMaxR, k) then Array.update (laneMaxR, k, r) else ()
                           end
                       | NONE => ())) nodesList
                fun checkLane (_, [], _, acc) = List.rev acc
                  | checkLane (k, (sp : swimlane_spec) :: restLanes, prevBot, acc) =
                      let
                        val minH = if Real.isFinite (#minSizePt sp) andalso #minSizePt sp > 0.0 then #minSizePt sp else 0.0
                        val rLo = Array.sub (laneMinR, k)
                        val rHi = Array.sub (laneMaxR, k)
                      in
                        if rHi < rLo then
                          let
                            val topY = prevBot
                            val botY = topY + Real.max (minH, ranksep)
                          in
                            checkLane (k + 1, restLanes, botY, (#id sp, topY, botY) :: acc)
                          end
                        else
                          let
                            val topY = Array.sub (layerCenterY, rLo) - 0.5 * Array.sub (layerHeight, rLo) - 0.5 * ranksep
                            val topShift = if prevBot > topY then prevBot - topY else 0.0
                            val () =
                              if topShift > 0.0 then
                                let fun sh r = if r >= numLayers then () else (Array.update (layerCenterY, r, Array.sub (layerCenterY, r) + topShift); sh (r + 1))
                                in sh rLo end
                              else ()
                            val adjTop = Array.sub (layerCenterY, rLo) - 0.5 * Array.sub (layerHeight, rLo) - 0.5 * ranksep
                            val rawBot = Array.sub (layerCenterY, rHi) + 0.5 * Array.sub (layerHeight, rHi) + 0.5 * ranksep
                            val adjBot = Real.max (rawBot, adjTop + minH)
                          in
                            checkLane (k + 1, restLanes, adjBot, (#id sp, adjTop, adjBot) :: acc)
                          end
                      end
              in
                rankLaneBoxes := checkLane (0, sortedLanes, ~0.5 * ranksep, [])
              end
            else ()

          (* Map canonical centers and sizes *)
          val canonPosMap = ref IntMap.empty
          val canonSizeMap = ref IntMap.empty
          val () =
            let
              fun collect i =
                if i >= totalItems then ()
                else
                  ((case DynArray.sub (itemListDyn, i) of
                      RealNode u =>
                        let
                          val cx = Array.sub (xCoords, i)
                          val cy = Array.sub (layerCenterY, layerOf i)
                        in
                          canonPosMap := IntMap.insert (!canonPosMap, u, G.pt (cx, cy));
                          canonSizeMap := IntMap.insert (!canonSizeMap, u, (widthOf i, heightOf i))
                        end
                    | DummyNode _ => ());
                   collect (i + 1))
            in collect 0 end

          (* Compute canonical maxY for RankBT / RankRL flipping *)
          val canonMaxY =
            let
              val bot = Array.sub (layerCenterY, numLayers - 1) + 0.5 * Array.sub (layerHeight, numLayers - 1)
              val laneMax = List.foldl (fn ((_, _, b), m) => Real.max (m, b)) bot (!rankLaneBoxes)
            in
              Real.max (0.0, laneMax)
            end

          val canonMinX = 0.0
          val canonMaxX =
            let
              val nodeMax =
                let
                  fun scan (i, hi) =
                    if i >= totalItems then hi
                    else scan (i + 1, Real.max (hi, Array.sub (xCoords, i) + 0.5 * widthOf i))
                in scan (0, 0.0) end
            in
              List.foldl (fn ((_, _, r), hi) => Real.max (hi, r)) nodeMax (!transverseLaneBoxes)
            end

          val canonMinY =
            let
              val top = Array.sub (layerCenterY, 0) - 0.5 * Array.sub (layerHeight, 0)
            in
              List.foldl (fn ((_, t, _), lo) => Real.min (lo, t)) top (!rankLaneBoxes)
            end

          (* Build GraphGeom.node_geom vector *)
          val nodeGeoms = Vector.fromList (List.map (fn u =>
            let
              val cp = getOpt (IntMap.find (!canonPosMap, u), G.origin)
              val (cw, ch) = getOpt (IntMap.find (!canonSizeMap, u), (10.0, 10.0))
              val cb = {minX = #x cp - 0.5 * cw, minY = #y cp - 0.5 * ch,
                        maxX = #x cp + 0.5 * cw, maxY = #y cp + 0.5 * ch}
              val wb = worldBoxFromCanon (dir, canonMaxY, cb)
              val wc = G.boxCenter wb
              val shp = (#nodeShape opts) u
            in
              {node = u, box = wb, center = wc, shape = shp}
            end) (ListSort.sort Int.compare nodesList))

          (* Build dummy world positions *)
          val dummyPos = List.tabulate (numDummies, fn d =>
            case idxOfKey (~1 - d) of
              SOME idx =>
                let
                  val cp = G.pt (Array.sub (xCoords, idx), Array.sub (layerCenterY, layerOf idx))
                in
                  (d, worldPtFromCanon (dir, canonMaxY, cp))
                end
            | NONE => (d, G.origin))

          (* Pre-index incident dagEdges per node for O(N + E) port resolution *)
          val incEdgesTbl : topo_edge list IntTable.table = IntTable.new (Int.max (16, nReal))
          val () = List.app (fn (e : topo_edge) =>
            let
              val s = #src e
              val d = #dst e
            in
              IntTable.insert (incEdgesTbl, s, e :: getOpt (IntTable.find (incEdgesTbl, s), []));
              if d <> s then
                IntTable.insert (incEdgesTbl, d, e :: getOpt (IntTable.find (incEdgesTbl, d), []))
              else ()
            end) (#dagEdges cyc)

          (* Build ports in world coordinates *)
          val portList = List.concat (List.map (fn u =>
            let
              val cp = getOpt (IntMap.find (!canonPosMap, u), G.origin)
              val uInc = getOpt (IntTable.find (incEdgesTbl, u), [])
              val (_, resolvedCanon) = resolveNodePortsCanon (opts, !canonPosMap, !canonSizeMap, uInc, u, cp)
              val (cw, ch) = getOpt (IntMap.find (!canonSizeMap, u), (10.0, 10.0))
              val cb = {minX = #x cp - 0.5 * cw, minY = #y cp - 0.5 * ch,
                        maxX = #x cp + 0.5 * cw, maxY = #y cp + 0.5 * ch}
              val wb = worldBoxFromCanon (dir, canonMaxY, cb)
              val shp = (#nodeShape opts) u
            in
              case (#nodePorts opts) u of
                NONE => []
              | SOME cfg =>
                  List.map (fn (pid, pCanon, cSide) =>
                    let
                      val spOpt = List.find (fn (sp : GraphPort.port_spec) => #id sp = pid) (#ports cfg)
                      val pWorldRaw = worldPtFromCanon (dir, canonMaxY, pCanon)
                      val wSide =
                        if #constraint cfg = GraphPort.PortsFree then canonSideToUser (dir, cSide)
                        else
                          case spOpt of
                            SOME sp =>
                              if #side sp <> GraphPort.PortFree then #side sp
                              else canonSideToUser (dir, cSide)
                          | NONE => canonSideToUser (dir, cSide)
                      val pWorld =
                        case spOpt of
                          SOME sp =>
                            (case #localOffset sp of
                               SOME _ => GraphPort.resolvePortShape (shp, wb, sp)
                             | NONE =>
                                 let
                                   val ratioWorld =
                                     case wSide of
                                       GraphPort.PortNorth =>
                                         if #maxX wb > #minX wb then (#x pWorldRaw - #minX wb) / (#maxX wb - #minX wb) else 0.5
                                     | GraphPort.PortSouth =>
                                         if #maxX wb > #minX wb then (#x pWorldRaw - #minX wb) / (#maxX wb - #minX wb) else 0.5
                                     | _ =>
                                         if #maxY wb > #minY wb then (#y pWorldRaw - #minY wb) / (#maxY wb - #minY wb) else 0.5
                                   val spW : GraphPort.port_spec = {
                                     id = #id sp, side = wSide, order = #order sp,
                                     ratio = SOME ratioWorld, borderOffsetPt = #borderOffsetPt sp,
                                     localOffset = NONE, size = #size sp
                                   }
                                 in
                                   GraphPort.resolvePortShape (shp, wb, spW)
                                 end)
                        | NONE => pWorldRaw
                    in
                      {node = u, port = pid, side = wSide, pos = pWorld}
                    end) resolvedCanon
            end) (ListSort.sort Int.compare nodesList))

          (* Compute compound cluster bounding boxes bottom-up *)
          val clusterList =
            case #hierarchy opts of
              NONE => []
            | SOME h =>
                let
                  val cCount = GraphHierarchy.clusterCount h
                  val nodeBoxMap = Vector.foldl (fn (ng : GraphGeom.node_geom, m) =>
                    IntMap.insert (m, #node ng, #box ng)) IntMap.empty nodeGeoms
                  val clusBBox = Array.array (cCount, G.EmptyBox)
                  fun evalCluster c =
                    let
                      val bbNodes = List.foldl (fn (u, bb) =>
                        case IntMap.find (nodeBoxMap, u) of
                          SOME b => G.unionBBox (bb, G.Box b)
                        | NONE => bb) G.EmptyBox (GraphHierarchy.directNodes (h, c))
                      val bbKids = List.foldl (fn (kid, bb) =>
                        let val kb = evalCluster kid
                        in G.unionBBox (bb, kb) end) bbNodes (GraphHierarchy.children (h, c))
                      val padded = G.padBBox clusPad bbKids
                    in
                      Array.update (clusBBox, c, padded);
                      padded
                    end
                  val () = if cCount > 0 then ignore (evalCluster (GraphHierarchy.root h)) else ()
                in
                  List.mapPartial (fn c =>
                    case Array.sub (clusBBox, c) of
                      G.EmptyBox => NONE
                    | G.Box b =>
                        SOME {
                          cluster = c,
                          box = b,
                          labelPos = SOME (G.pt (0.5 * (#minX b + #maxX b), #minY b + 0.5 * clusPad))
                        }) (List.tabulate (cCount, fn i => i))
                end

          val swimBounds =
            if laneMode = 1 then
              List.map (fn (lid, l, r) =>
                (lid, worldBoxFromCanon (dir, canonMaxY, {minX = l, minY = canonMinY, maxX = r, maxY = canonMaxY})))
                (!transverseLaneBoxes)
            else if laneMode = 2 then
              List.map (fn (lid, t, b) =>
                (lid, worldBoxFromCanon (dir, canonMaxY, {minX = canonMinX, minY = t, maxX = canonMaxX, maxY = b})))
                (!rankLaneBoxes)
            else []
        in
          ({
             nodes = nodeGeoms,
             ports = Vector.fromList portList,
             clusters = Vector.fromList clusterList,
             dummyPositions = dummyPos
           }, swimBounds)
        end
    end

  fun assignCoords (strategy : coord_assigner)
                   (opts : options)
                   (tg : topo_graph, cyc : cycle_result, rr : rank_result, ord : order_result) : coord_result =
    #1 (assignCoordsCore (strategy, opts, NONE, [], 0, tg, cyc, rr, ord))

  (* ---- Phase 5: Edge routing & spline waypoints ---- *)

  fun routeEdgesCore (router : edge_router,
                      opts : options,
                      tg : topo_graph,
                      cyc : cycle_result,
                      ord : order_result,
                      cr : coord_result) : GraphGeom.edge_geom vector =
    let
      val nodeMap = Vector.foldl (fn (ng : GraphGeom.node_geom, m) =>
        IntMap.insert (m, #node ng, ng)) IntMap.empty (#nodes cr)
      val portMap = Vector.foldl (fn (pg : GraphGeom.port_geom, m) =>
        IntMap.insert (m, #node pg, (pg :: getOpt (IntMap.find (m, #node pg), [])))) IntMap.empty (#ports cr)
      fun findPortPos (u, pidOpt) =
        case pidOpt of
          NONE => NONE
        | SOME pid =>
            (case IntMap.find (portMap, u) of
               NONE => NONE
             | SOME ps =>
                 Option.map (fn (pg : GraphGeom.port_geom) => #pos pg)
                   (List.find (fn (pg : GraphGeom.port_geom) => #port pg = pid) ps))

      val dummyPosMap = List.foldl (fn ((dId, p), m) => IntMap.insert (m, dId, p)) IntMap.empty (#dummyPositions cr)
      val edgeDummies = IntTable.new (Int.max (8, Vector.length (#dummies ord)))
      val () = Vector.app (fn (d : dummy_node) =>
        let
          val p = getOpt (IntMap.find (dummyPosMap, #dummyId d), G.origin)
          val cur = getOpt (IntTable.find (edgeDummies, #edge d), [] : (int * G.point) list)
        in
          IntTable.insert (edgeDummies, #edge d, (#rank d, p) :: cur)
        end) (#dummies ord)

      val revSet = List.foldl (fn (eid, s) => IntSet.add (s, eid)) IntSet.empty (#reversedEdges cyc)

      (* Count parallel edges between identical endpoints in O(E) using nested IntTables *)
      fun pairKey (u, v) = if u <= v then (u, v) else (v, u)
      val pairTotals : int IntTable.table IntTable.table = IntTable.new (Int.max (16, List.length (#edges tg)))
      fun incPair (a, b) =
        let
          val inner =
            case IntTable.find (pairTotals, a) of
              SOME t => t
            | NONE => let val t = IntTable.new 4 in IntTable.insert (pairTotals, a, t); t end
          val prev = getOpt (IntTable.find (inner, b), 0)
        in
          IntTable.insert (inner, b, prev + 1)
        end
      val () = List.app (fn (e : topo_edge) => incPair (pairKey (#src e, #dst e))) (#edges tg)
      fun totalFor (a, b) =
        case IntTable.find (pairTotals, a) of
          NONE => 1
        | SOME inner => getOpt (IntTable.find (inner, b), 1)
      val pairUsed : int IntTable.table IntTable.table = IntTable.new (Int.max (16, List.length (#edges tg)))
      fun nextIndexFor (a, b) =
        let
          val inner =
            case IntTable.find (pairUsed, a) of
              SOME t => t
            | NONE => let val t = IntTable.new 4 in IntTable.insert (pairUsed, a, t); t end
          val cur = getOpt (IntTable.find (inner, b), 0)
        in
          IntTable.insert (inner, b, cur + 1);
          cur
        end

      fun clipEndpoint (u : Graph.node_id, targetPt : G.point, portPosOpt : G.point option) : G.point =
        case portPosOpt of
          SOME p => p
        | NONE =>
            (case IntMap.find (nodeMap, u) of
               NONE => targetPt
             | SOME ng =>
                 let
                   val ctr = #center ng
                   val d = G.subPt (targetPt, ctr)
                 in
                   if G.normSq d <= 1.0e~12 then ctr
                   else
                     getOpt (GraphShape.clipRay {
                       shape = #shape ng, box = #box ng, origin = ctr, dir = d
                     }, ctr)
                 end)

      fun ptsClose (a : G.point, b : G.point) : bool =
        G.dist (a, b) <= 1.0e~6

      fun dedupPts [] = []
        | dedupPts [p] = [p]
        | dedupPts (p :: (rest as (q :: _))) =
            if ptsClose (p, q) then dedupPts rest else p :: dedupPts rest

      fun polylineSegs [] = []
        | polylineSegs [_] = []
        | polylineSegs (p :: (rest as (q :: _))) = G.SegLine (p, q) :: polylineSegs rest

      fun splineSegs (pts : G.point list) : G.segment list =
        case pts of
          [] => []
        | [_] => []
        | [p0, p1] => [G.SegLine (p0, p1)]
        | _ =>
            let
              val arr = Vector.fromList pts
              val m = Vector.length arr
              fun tangent i =
                if i = 0 then G.scaleVec (0.35, G.subPt (Vector.sub (arr, 1), Vector.sub (arr, 0)))
                else if i = m - 1 then G.scaleVec (0.35, G.subPt (Vector.sub (arr, m - 1), Vector.sub (arr, m - 2)))
                else G.scaleVec (0.25, G.subPt (Vector.sub (arr, i + 1), Vector.sub (arr, i - 1)))
              fun segs i =
                if i + 1 >= m then []
                else
                  let
                    val p0 = Vector.sub (arr, i)
                    val p3 = Vector.sub (arr, i + 1)
                    val t0 = tangent i
                    val t1 = tangent (i + 1)
                    val p1 = G.addVec (p0, t0)
                    val p2 = G.subVec (p3, t1)
                  in
                    G.SegCubic (p0, p1, p2, p3) :: segs (i + 1)
                  end
            in
              segs 0
            end

      fun orthogonalSegs (isHoriz : bool, channelOffset : real, pts : G.point list)
          : G.segment list * G.point list =
        let
          fun expand [] = []
            | expand [p] = [p]
            | expand (p :: (rest as (q :: _))) =
                if Real.abs (#x p - #x q) <= 1.0e~6 orelse Real.abs (#y p - #y q) <= 1.0e~6 then
                  p :: expand rest
                else if isHoriz then
                  let val xm = 0.5 * (#x p + #x q) + channelOffset
                  in p :: G.pt (xm, #y p) :: G.pt (xm, #y q) :: expand rest end
                else
                  let val ym = 0.5 * (#y p + #y q) + channelOffset
                  in p :: G.pt (#x p, ym) :: G.pt (#x q, ym) :: expand rest end
          val oPts = dedupPts (expand pts)
          val bends =
            case oPts of
              _ :: mid => (case List.rev mid of _ :: inner => List.rev inner | [] => [])
            | [] => []
        in
          (polylineSegs oPts, bends)
        end

      val isHoriz = isHorizontalDir (#rankdir opts)
      val edgeList = ListSort.sort (fn (a : topo_edge, b : topo_edge) => Int.compare (#edge a, #edge b)) (#edges tg)

      fun routeOne (eIdx, e : topo_edge) =
        let
          val (srcPortOpt, dstPortOpt) =
            case (#edgePorts opts) (#edge e) of
              SOME ep => (#srcPort ep, #dstPort ep)
            | NONE => (NONE, NONE)
          val srcPortPos = findPortPos (#src e, srcPortOpt)
          val dstPortPos = findPortPos (#dst e, dstPortOpt)
          val srcNgOpt = IntMap.find (nodeMap, #src e)
          val dstNgOpt = IntMap.find (nodeMap, #dst e)
        in
          case (srcNgOpt, dstNgOpt) of
            (SOME sNg, SOME dNg) =>
              if #src e = #dst e then
                (* Self-loop outside node boundary *)
                let
                  val sb = #box sNg
                  val off = Real.max (14.0, 0.5 * (#nodesepPt opts))
                  val p0 = clipEndpoint (#src e, G.pt (#maxX sb, #y (#center sNg) - 4.0), srcPortPos)
                  val p1 = G.pt (#maxX sb + off, #minY sb - 0.5 * off)
                  val p2 = G.pt (#maxX sb + off, #maxY sb + 0.5 * off)
                  val p3 = clipEndpoint (#dst e, G.pt (#maxX sb, #y (#center sNg) + 4.0), dstPortPos)
                  val segs =
                    case router of
                      RouteSpline => [G.SegCubic (p0, p1, p2, p3)]
                    | _ => polylineSegs [p0, p1, p2, p3]
                in
                  {edge = #edge e, segments = segs, bendPoints = [p1, p2],
                   junctionPoints = [], srcPort = srcPortOpt, dstPort = dstPortOpt}
                end
              else
                let
                  val dRaw = getOpt (IntTable.find (edgeDummies, #edge e), [])
                  val dSorted = ListSort.sort (fn ((r1, _), (r2, _)) => Int.compare (r1, r2)) dRaw
                  val isRev = IntSet.member (revSet, #edge e)
                  (* Also check if an undirected edge was flipped during cycle breaking *)
                  val dOrdered =
                    let
                      val pts = List.map #2 dSorted
                    in
                      if isRev then List.rev pts
                      else if not (#directed e) andalso not (List.null pts) then
                        let
                          val dStart = G.dist (#center sNg, List.hd pts)
                          val dEnd = G.dist (#center sNg, List.last pts)
                        in
                          if dEnd < dStart then List.rev pts else pts
                        end
                      else pts
                    end
                  val pk = pairKey (#src e, #dst e)
                  val totP = totalFor pk
                  val idxP = nextIndexFor pk
                  val fanOffset = (Real.fromInt idxP - 0.5 * Real.fromInt (totP - 1)) * 10.0

                  (* If direct edge with parallel copies or same-rank edge, inject midpoint fan *)
                  val sameRank =
                    if isHoriz then Real.abs (#x (#center sNg) - #x (#center dNg)) <= 1.0e~3
                    else Real.abs (#y (#center sNg) - #y (#center dNg)) <= 1.0e~3

                  val midPts =
                    if not (List.null dOrdered) then dOrdered
                    else if totP > 1 orelse sameRank then
                      let
                        val a = getOpt (srcPortPos, #center sNg)
                        val b = getOpt (dstPortPos, #center dNg)
                        val dirV = G.subPt (b, a)
                        val len = G.norm dirV
                        val perp =
                          if len > 1.0e~6 then G.vec (~(#dy dirV) / len, #dx dirV / len)
                          else if isHoriz then G.vec (1.0, 0.0)
                          else G.vec (0.0, 1.0)
                        val arch = if sameRank andalso Real.abs fanOffset < 1.0 then 14.0 else fanOffset
                        val mp = G.addVec (G.lerpPt 0.5 (a, b), G.scaleVec (arch, perp))
                      in
                        [mp]
                      end
                    else []

                  val firstAim = case midPts of p :: _ => p | [] => getOpt (dstPortPos, #center dNg)
                  val lastAim = case List.rev midPts of p :: _ => p | [] => getOpt (srcPortPos, #center sNg)
                  val pStart = clipEndpoint (#src e, firstAim, srcPortPos)
                  val pEnd = clipEndpoint (#dst e, lastAim, dstPortPos)
                  val fullPts = dedupPts ([pStart] @ midPts @ [pEnd])
                  val chanOff =
                    Real.fromInt ((eIdx mod 5) - 2) * 3.0
                  val (segs, bends) =
                    case router of
                      RoutePolyline => (polylineSegs fullPts, midPts)
                    | RouteSpline => (splineSegs fullPts, midPts)
                    | RouteOrthogonal => orthogonalSegs (isHoriz, chanOff, fullPts)
                in
                  {
                    edge = #edge e,
                    segments = segs,
                    bendPoints = bends,
                    junctionPoints = [],
                    srcPort = srcPortOpt,
                    dstPort = dstPortOpt
                  }
                end
          | _ =>
              {edge = #edge e, segments = [], bendPoints = [], junctionPoints = [],
               srcPort = srcPortOpt, dstPort = dstPortOpt}
        end
      fun mapEdges (_, []) = []
        | mapEdges (i, x :: xs) = routeOne (i, x) :: mapEdges (i + 1, xs)
      val geoms = mapEdges (0, edgeList)
    in
      Vector.fromList geoms
    end

  fun routeEdges (strategy : edge_router)
                 (opts : options)
                 (tg : topo_graph, cyc : cycle_result, ord : order_result, cr : coord_result)
      : GraphGeom.edge_geom vector =
    routeEdgesCore (strategy, opts, tg, cyc, ord, cr)

  (* ---- Full pipeline with hyperedges, swimlanes, compound clusters, and phase hooks ---- *)

  fun layoutWithResult (opts : options) (g : ('n, 'e) Graph.t) : result =
    let
      val () = validateOptions opts
      val () = GraphVizLimits.checkNodes (#limits opts, Graph.nodeCount g)
      val () = GraphVizLimits.checkEdges (#limits opts, Graph.edgeCount g)
      val realNodes = Graph.nodeIds g
    in
      if List.null realNodes then
        {
          layout = GraphGeom.emptyLayout,
          reversedEdges = [],
          nodeRanks = [],
          layerOrder = Vector.fromList [],
          dummyCount = 0,
          crossingCount = 0,
          swimlaneBounds = []
        }
      else
        let
          val baseTg = toTopoGraph opts g
          val maxRealNodeId = List.foldl Int.max 0 realNodes
          val realNodeSet = List.foldl (fn (u, s) => IntSet.add (s, u)) IntSet.empty realNodes

          (* Synthesize hyperedge junction nodes for joint ranking/ordering,
             using a monotonic edge ID counter and enforcing GraphVizLimits. *)
          val hyperSpecs = #hyperedges opts
          val lim = #limits opts
          val baseN = Graph.nodeCount g
          val baseM = Graph.edgeCount g
          val (hyperNodeIds, hyperTopoEdges, hyperMeta) =
            let
              val maxRealEdgeId = List.foldl (fn (e : topo_edge, m) => Int.max (#edge e, m)) 0 (#edges baseTg)
              val nextEdgeId = ref (maxRealEdgeId + 1)
              val synNodes = ref 0
              val synEdges = ref 0
              fun build (idx, [], hNodes, hEdges, meta) = (List.rev hNodes, List.rev hEdges, List.rev meta)
                | build (idx, (hs : hyperedge_spec) :: rest, hNodes, hEdges, meta) =
                    let
                      val srcs = List.filter (fn u => IntSet.member (realNodeSet, u)) (#sources hs)
                      val dsts = List.filter (fn u => IntSet.member (realNodeSet, u)) (#targets hs)
                    in
                      if List.null srcs andalso List.null dsts then build (idx, rest, hNodes, hEdges, meta)
                      else
                        let
                          val () = synNodes := !synNodes + 1
                          val () = GraphVizLimits.checkNodes (lim, baseN + !synNodes)
                          val jNode = maxRealNodeId + 1 + idx
                          val (effSrcs, effDsts) =
                            if not (List.null srcs) andalso not (List.null dsts) then (srcs, dsts)
                            else if List.null dsts then
                              case srcs of
                                [s] => ([s], [])
                              | s :: tl => ([s], tl)
                              | [] => ([], [])
                            else
                              case dsts of
                                [t] => ([], [t])
                              | hdT :: tl => ([hdT], tl)
                              | [] => ([], [])
                          val addE = List.length effSrcs + List.length effDsts
                          val () =
                            if addE > #maxEdges lim - (baseM + !synEdges) then
                              GraphError.fail (GraphError.LimitExceeded,
                                "hyperedge expansion exceeds maxEdges " ^ Int.toString (#maxEdges lim))
                            else synEdges := !synEdges + addE
                          val seList = List.foldl (fn (s, acc) =>
                            let val eid = !nextEdgeId
                            in nextEdgeId := eid + 1;
                               {edge = eid, src = s, dst = jNode, directed = true, minLen = 1, weight = 1.0} :: acc
                            end) [] effSrcs
                          val teList = List.foldl (fn (t, acc) =>
                            let val eid = !nextEdgeId
                            in nextEdgeId := eid + 1;
                               {edge = eid, src = jNode, dst = t, directed = true, minLen = 1, weight = 1.0} :: acc
                            end) [] effDsts
                        in
                          build (idx + 1, rest, jNode :: hNodes, seList @ teList @ hEdges,
                                 (#id hs, jNode, effSrcs, effDsts) :: meta)
                        end
                    end
            in
              build (0, hyperSpecs, [], [], [])
            end

          val fullTg : topo_graph = {
            nodes = realNodes @ hyperNodeIds,
            edges = #edges baseTg @ hyperTopoEdges
          }
          val hyperNodeSet = List.foldl (fn (u, s) => IntSet.add (s, u)) IntSet.empty hyperNodeIds
          val fullOpts : options = {
            rankdir = #rankdir opts,
            cycleBreaker = #cycleBreaker opts,
            rankAssigner = #rankAssigner opts,
            crossingMinimizer = #crossingMinimizer opts,
            coordAssigner = #coordAssigner opts,
            edgeRouter = #edgeRouter opts,
            nodesepPt = #nodesepPt opts,
            ranksepPt = #ranksepPt opts,
            clusterPaddingPt = #clusterPaddingPt opts,
            defaultNodeSize = #defaultNodeSize opts,
            defaultNodeShape = #defaultNodeShape opts,
            nodeSize = fn u =>
              if IntSet.member (hyperNodeSet, u) then {width = 2.0, height = 2.0}
              else (#nodeSize opts) u,
            nodeShape = fn u =>
              if IntSet.member (hyperNodeSet, u) then GraphShape.Point
              else (#nodeShape opts) u,
            nodePorts = fn u =>
              if IntSet.member (hyperNodeSet, u) then NONE
              else (#nodePorts opts) u,
            edgePorts = #edgePorts opts,
            rankConstraints = #rankConstraints opts,
            hierarchy = #hierarchy opts,
            hyperedges = [],
            swimlaneOrientation = #swimlaneOrientation opts,
            swimlanes = #swimlanes opts,
            limits = #limits opts,
            crossingPasses = #crossingPasses opts,
            phaseHooks = #phaseHooks opts
          }

          (* Swimlane mode & node-to-lane mapping *)
          val sortedLanes = ListSort.sort (fn (a : swimlane_spec, b : swimlane_spec) =>
            case Int.compare (#order a, #order b) of
              EQUAL => Int.compare (#id a, #id b)
            | ord => ord) (#swimlanes opts)

          val laneMode =
            case (#swimlaneOrientation opts, sortedLanes, isHorizontalDir (#rankdir opts)) of
              (LaneNone, _, _) => 0
            | (_, [], _) => 0
            | (LaneVertical, _, false) => 1   (* transverse X lanes in TB/BT *)
            | (LaneHorizontal, _, false) => 2 (* rank Y lanes in TB/BT *)
            | (LaneHorizontal, _, true) => 1  (* transverse Y lanes in LR/RL *)
            | (LaneVertical, _, true) => 2    (* rank X lanes in LR/RL *)

          val laneOfNodeOpt =
            if laneMode = 0 then NONE
            else
              let
                val (_, mp) = List.foldl (fn (sp : swimlane_spec, (k, m)) =>
                  let val m' = List.foldl (fn (u, mm) =>
                    if IntMap.member (mm, u) then mm else IntMap.insert (mm, u, k)) m (#nodes sp)
                  in (k + 1, m') end) (0, IntMap.empty) sortedLanes
              in
                SOME mp
              end

          val rankLaneGroups =
            if laneMode = 2 then List.map (fn (sp : swimlane_spec) => #nodes sp) sortedLanes
            else []

          val hooks = #phaseHooks opts

          (* Phase 1 *)
          val cyc =
            case #onCycleBreak hooks of
              SOME f => f fullTg
            | NONE => breakCyclesCore (#cycleBreaker opts, if laneMode = 2 then laneOfNodeOpt else NONE) fullTg

          (* Phase 2 *)
          val rr =
            case #onRankAssign hooks of
              SOME f => f (fullTg, cyc)
            | NONE => assignRanksCore (#rankAssigner opts, #rankConstraints opts, rankLaneGroups, fullTg, cyc)

          (* Port offset hints for port-aware crossing minimization *)
          fun portOffsetHint (eid : Graph.edge_id, u : Graph.node_id, isSrc : bool) : real =
            case (#edgePorts opts eid, #nodePorts opts u) of
              (SOME ep, SOME np) =>
                let
                  val pidOpt = if isSrc then #srcPort ep else #dstPort ep
                in
                  case pidOpt of
                    NONE => 0.0
                  | SOME pid =>
                      (case List.find (fn (sp : GraphPort.port_spec) => #id sp = pid) (#ports np) of
                         NONE => 0.0
                       | SOME sp =>
                           (case #ratio sp of
                              SOME r =>
                                if Real.isFinite r then Real.max (0.0, Real.min (1.0, r)) - 0.5
                                else 0.0
                            | NONE => 0.0))
                end
            | _ => 0.0

          (* Phase 3 *)
          val ord =
            case #onCrossingMin hooks of
              SOME f => f (fullTg, cyc, rr)
            | NONE =>
                minimizeCrossingsCore (#crossingMinimizer opts, #limits opts, #crossingPasses opts,
                                       #hierarchy opts, if laneMode = 1 then laneOfNodeOpt else NONE,
                                       portOffsetHint, fullTg, cyc, rr)

          (* Phase 4 *)
          val (crFull, swimBounds) =
            case #onCoordAssign hooks of
              SOME f => (f (fullTg, cyc, rr, ord), [])
            | NONE => assignCoordsCore (#coordAssigner opts, fullOpts, laneOfNodeOpt, sortedLanes, laneMode,
                                        fullTg, cyc, rr, ord)

          (* Phase 5 *)
          val baseEdgeGeoms =
            case #onEdgeRoute hooks of
              SOME f => f (baseTg, cyc, ord, crFull)
            | NONE => routeEdgesCore (#edgeRouter opts, fullOpts, baseTg, cyc, ord, crFull)

          (* Route hyperedge bus/junction edges from hyperMeta *)
          val nodeBoxMap = Vector.foldl (fn (ng : GraphGeom.node_geom, m) =>
            IntMap.insert (m, #node ng, ng)) IntMap.empty (#nodes crFull)

          val hyperEdgeGeoms = List.map (fn (hid, jNode, effSrcs, effDsts) =>
            let
              val jPt =
                case IntMap.find (nodeBoxMap, jNode) of
                  SOME ng => #center ng
                | NONE => G.origin
              val srcPts = List.mapPartial (fn s => Option.map (fn ng : GraphGeom.node_geom =>
                let val ctr = #center ng
                    val d = G.subPt (jPt, ctr)
                in if G.normSq d <= 1.0e~9 then ctr
                   else getOpt (GraphShape.clipRay {shape = #shape ng, box = #box ng, origin = ctr, dir = d}, ctr)
                end) (IntMap.find (nodeBoxMap, s))) effSrcs
              val dstPts = List.mapPartial (fn t => Option.map (fn ng : GraphGeom.node_geom =>
                let val ctr = #center ng
                    val d = G.subPt (jPt, ctr)
                in if G.normSq d <= 1.0e~9 then ctr
                   else getOpt (GraphShape.clipRay {shape = #shape ng, box = #box ng, origin = ctr, dir = d}, ctr)
                end) (IntMap.find (nodeBoxMap, t))) effDsts
              val isHoriz = isHorizontalDir (#rankdir opts)
              val allPts = srcPts @ dstPts
              val segs =
                if List.null allPts then []
                else if isHoriz then
                  let
                    val bx = #x jPt
                    val ys = List.map #y allPts
                    val yMin = List.foldl Real.min (#y jPt) ys
                    val yMax = List.foldl Real.max (#y jPt) ys
                    val busSeg = if yMax - yMin > 1.0e~6 then [G.SegLine (G.pt (bx, yMin), G.pt (bx, yMax))] else []
                    val branches = List.map (fn p => G.SegLine (p, G.pt (bx, #y p))) allPts
                  in
                    busSeg @ branches
                  end
                else
                  let
                    val by = #y jPt
                    val xs = List.map #x allPts
                    val xMin = List.foldl Real.min (#x jPt) xs
                    val xMax = List.foldl Real.max (#x jPt) xs
                    val busSeg = if xMax - xMin > 1.0e~6 then [G.SegLine (G.pt (xMin, by), G.pt (xMax, by))] else []
                    val branches = List.map (fn p => G.SegLine (p, G.pt (#x p, by))) allPts
                  in
                    busSeg @ branches
                  end
            in
              {
                edge = hid,
                segments = segs,
                bendPoints = [],
                junctionPoints = [jPt],
                srcPort = NONE,
                dstPort = NONE
              } : GraphGeom.edge_geom
            end) hyperMeta

          (* Filter synthetic hyperedge junction nodes from final node list *)
          val finalNodes =
            if IntSet.isEmpty hyperNodeSet then #nodes crFull
            else Vector.fromList (Vector.foldr (fn (ng : GraphGeom.node_geom, acc) =>
              if IntSet.member (hyperNodeSet, #node ng) then acc else ng :: acc) [] (#nodes crFull))

          val finalEdges =
            if List.null hyperEdgeGeoms then baseEdgeGeoms
            else Vector.concat [baseEdgeGeoms, Vector.fromList hyperEdgeGeoms]

          val finalRanks =
            if IntSet.isEmpty hyperNodeSet then #ranks rr
            else List.filter (fn (u, _) => not (IntSet.member (hyperNodeSet, u))) (#ranks rr)

          val finalLayers =
            if IntSet.isEmpty hyperNodeSet then #layers ord
            else Vector.map (List.filter (fn RealNode u => not (IntSet.member (hyperNodeSet, u))
                                            | DummyNode _ => true)) (#layers ord)

          val finalLayout = GraphGeom.makeLayout {
            nodes = finalNodes,
            ports = #ports crFull,
            clusters = #clusters crFull,
            edges = finalEdges,
            labels = Vector.fromList []
          }
          val baseEdgeSet = List.foldl (fn (e : topo_edge, s) => IntSet.add (s, #edge e)) IntSet.empty (#edges baseTg)
        in
          {
            layout = finalLayout,
            reversedEdges = List.filter (fn eid => IntSet.member (baseEdgeSet, eid)) (#reversedEdges cyc),
            nodeRanks = finalRanks,
            layerOrder = finalLayers,
            dummyCount = Vector.length (#dummies ord),
            crossingCount = #crossings ord,
            swimlaneBounds = swimBounds
          }
        end
    end

  fun layout (opts : options) (g : ('n, 'e) Graph.t) : GraphGeom.layout =
    #layout (layoutWithResult opts g)
end