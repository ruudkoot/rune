(* Structural graph classes and decompositions: series-parallel recognition,
   chordal PEO/LexBFS/MCS, vertex and edge coloring, cliques, cover, and MIS.

   Area: Mathematics, time, and finance *)
signature GRAPH_STRUCT =
sig
  (* Dense 0-based vertex identifier shared with `GraphCsr`. *)
  type node_id = GraphCsr.node_id

  (* Dense 0-based edge identifier shared with `GraphCsr`. *)
  type edge_id = GraphCsr.edge_id

  (* Recursive decomposition tree of a series-parallel (K4-minor-free) graph. *)
  datatype sp_tree =
      SpEmpty
    | SpVertex of node_id
    | SpLeaf of {edge : edge_id, src : node_id, dst : node_id}
    | SpSeries of {junction : node_id, left : sp_tree, right : sp_tree}
    | SpParallel of {u : node_id, v : node_id, branches : sp_tree list}
    | SpPendant of {leaf : node_id, attach : node_id, edge : sp_tree, rest : sp_tree}
    | SpComponent of sp_tree list

  (* Result of generalized series-parallel recognition and SP-tree decomposition. *)
  datatype sp_result =
      SeriesParallel of sp_tree
    | NotSeriesParallel

  (* Result of chordal graph recognition and perfect elimination ordering. *)
  type chordal_result = {
    isChordal : bool,
    peo : node_id list option,
    nonChordalWitness : (node_id * node_id * node_id) option
  }

  (* Vertex coloring assigning non-negative color indices to active vertices (`~1` if filtered). *)
  type vertex_coloring = {
    numColors : int,
    colors : int vector
  }

  (* Proper edge coloring assigning non-negative color indices to active edges (`~1` if filtered). *)
  type edge_coloring = {
    numColors : int,
    edgeColors : int vector
  }

  (* Canonical simple cycle with `length nodes = length edges >= 3`.

     Rotated to start at its smallest `node_id` oriented toward its smaller
     adjacent neighbor, with `edges[k]` connecting `nodes[k]` and
     `nodes[(k + 1) mod length nodes]`. *)
  type cycle = {
    nodes : node_id list,
    edges : edge_id list
  }

  (* `seriesParallel vw` tests if `vw` is series-parallel (K4-minor-free) and builds an SP-tree.

     Example: `case seriesParallel (GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 1), (1, 2), (2, 3), (3, 0), (0, 2)]})) of SeriesParallel _ => true | NotSeriesParallel => false` *)
  val seriesParallel : GraphCsr.view -> sp_result

  (* `twoTerminalSeriesParallel (vw, s, t)` tests strict two-terminal SP structure between `s` and `t`.

     Raises: `GraphError.GraphError` with `InvalidNode` if `s` or `t` is out of range or filtered out.

     Example: `Option.isSome (twoTerminalSeriesParallel (GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 1), (1, 3), (0, 2), (2, 3)]}), 0, 3))` *)
  val twoTerminalSeriesParallel : GraphCsr.view * node_id * node_id -> sp_tree option

  (* `lexBfs vw` computes a lexicographic breadth-first search vertex ordering in O(V + E) time.

     Example: `length (lexBfs (GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 3, edges = [(0, 1), (1, 2)]}))) = 3` *)
  val lexBfs : GraphCsr.view -> node_id list

  (* `mcsOrder vw` computes a maximum cardinality search vertex ordering in O(V + E) time. *)
  val mcsOrder : GraphCsr.view -> node_id list

  (* `chordalPeq vw` recognizes chordality via MCS and returns a perfect elimination ordering or witness.

     Example: `not (#isChordal (chordalPeq (GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 1), (1, 2), (2, 3), (3, 0)]}))))` *)
  val chordalPeq : GraphCsr.view -> chordal_result

  (* `dsaturColor vw` computes a greedy vertex coloring using Brelaz's DSATUR heuristic.

     Example: `#numColors (dsaturColor (GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 1), (1, 2), (2, 3), (3, 0)]}))) = 2` *)
  val dsaturColor : GraphCsr.view -> vertex_coloring

  (* `welshPowellColor vw` computes a greedy vertex coloring by descending vertex degree. *)
  val welshPowellColor : GraphCsr.view -> vertex_coloring

  (* `vizingEdgeColor vw` computes a proper edge coloring with at most `Delta + 1` colors via Misra-Gries.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `vw` has self-loops or parallel edges.

     Example: `#numColors (vizingEdgeColor (GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 3, edges = [(0, 1), (1, 2), (2, 0)]}))) = 3` *)
  val vizingEdgeColor : GraphCsr.view -> edge_coloring

  (* `maximalCliques vw` enumerates all maximal cliques iteratively via Tomita Bron-Kerbosch and degeneracy ordering.

     Example: `length (maximalCliques (GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 1), (1, 2), (2, 0), (2, 3)]}))) = 2` *)
  val maximalCliques : GraphCsr.view -> node_id list list

  (* `approxVertexCover vw` returns a sorted 2-approximate vertex cover via maximal matching.

     Example: `length (approxVertexCover (GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 1), (1, 2), (2, 3)]}))) <= 4` *)
  val approxVertexCover : GraphCsr.view -> node_id list

  (* `greedyIndependentSet vw` returns a sorted maximal independent set via minimum-degree greedy selection.

     Example: `length (greedyIndependentSet (GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 1), (1, 2), (2, 3)]}))) >= 2` *)
  val greedyIndependentSet : GraphCsr.view -> node_id list

  (* `minimumCycleBasis vw` computes an exact GF(2) minimum-weight cycle basis of `vw`.

     Projects `vw` onto its active simple undirected graph (ignoring filtered nodes/edges,
     dropping self-loops, and keeping the minimum-weight edge with smallest `edge_id` among
     parallel edges). Returns `rank = |E_simple| - |V_active| + num_components` and `cycles`
     sorted by ascending length then lexicographical `nodes` and `edges`.

     Raises: `GraphError.GraphError` with `InvalidArgument` if any active edge has a negative or non-finite weight.

     Example: `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 1), (1, 2), (2, 3), (3, 0), (0, 2)]} val r = minimumCycleBasis (GraphCsr.fullView g) in #rank r = 2 andalso length (#cycles r) = 2 end` *)
  val minimumCycleBasis : GraphCsr.view -> {cycles : cycle list, rank : int}

  (* `relevantCycles vw` computes Vismara's exact union of all minimum cycle bases of `vw`.

     Projects `vw` onto its active simple undirected graph as in `minimumCycleBasis` and returns
     every simple cycle not expressible as a GF(2) sum of strictly shorter cycles, together
     with the MCB cyclomatic number `mcbRank`. Cycles are canonicalized and sorted by ascending
     length then lexicographical `nodes` and `edges`.

     Raises: `GraphError.GraphError` with `InvalidArgument` if any active edge has a negative or non-finite weight.

     Example: `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 1), (1, 2), (2, 0), (0, 3), (1, 3), (2, 3)]} val r = relevantCycles (GraphCsr.fullView g) in #mcbRank r = 3 andalso length (#cycles r) = 4 end` *)
  val relevantCycles : GraphCsr.view -> {cycles : cycle list, mcbRank : int}
end
