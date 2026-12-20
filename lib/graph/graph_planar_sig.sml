(* Boyer-Myrvold O(V) planarity testing, Kuratowski witness extraction,
   combinatorial embedding, maximal planar subgraphs, and crossing planarization.

   Area: Mathematics, time, and finance *)
signature GRAPH_PLANAR =
sig
  (* Dense 0-based vertex identifier shared with `GraphCsr`. *)
  type node_id = GraphCsr.node_id

  (* Dense 0-based edge identifier shared with `GraphCsr`. *)
  type edge_id = GraphCsr.edge_id

  (* Minimal topological obstruction family certifying non-planarity. *)
  datatype kuratowski_kind =
      K5   (* Subdivision of the complete graph on 5 vertices. *)
    | K33  (* Subdivision of the complete bipartite graph on 3+3 vertices. *)

  (* Outcome of a self-certifying planarity test. *)
  datatype planarity_result =
      Planar of GraphEmbed.t
    | NonPlanar of {
        kuratowskiKind : kuratowski_kind,
        edges : (int * int) list
      }

  (* Maximal planar subgraph extracted from an input graph view. *)
  type maximal_planar_result = {
    planar : GraphCsr.t,
    keptEdges : edge_id list,
    omittedEdges : edge_id list,
    embedding : GraphEmbed.t
  }

  (* Dummy vertex inserted where two original edges cross during planarization. *)
  type crossing_node = {
    node : node_id,
    edge1 : edge_id,
    edge2 : edge_id
  }

  (* Planarized graph with crossing dummy nodes and verified planar DCEL embedding. *)
  type planarize_result = {
    planarGraph : GraphCsr.t,
    embedding : GraphEmbed.t,
    crossings : crossing_node list,
    edgeSegments : edge_id list vector
  }

  (* `testPlanarity vw` runs the iterative Boyer-Myrvold O(V) planarity test on `vw`.

     Returns either a verified `GraphEmbed.t` or an explicit `K5`/`K33` subdivision witness.

     Raises: `GraphError.GraphError` with `LimitExceeded` if limits are exceeded.

     Example: `case testPlanarity (GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 1), (0, 2), (0, 3), (1, 2), (1, 3), (2, 3)]})) of Planar emb => GraphEmbed.verifyEuler emb | NonPlanar _ => false` *)
  val testPlanarity : GraphCsr.view -> planarity_result

  (* `testPlanarityWithLimits lim vw` runs iterative Boyer-Myrvold planarity testing under `lim`.

     Raises: `GraphError.GraphError` on invalid limits or limit overflow. *)
  val testPlanarityWithLimits : GraphLimits.limits -> GraphCsr.view -> planarity_result

  (* `isPlanar vw` returns `true` iff the undirected projection of `vw` is planar.

     Example: `not (isPlanar (GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 5, edges = [(0, 1), (0, 2), (0, 3), (0, 4), (1, 2), (1, 3), (1, 4), (2, 3), (2, 4), (3, 4)]})))` *)
  val isPlanar : GraphCsr.view -> bool

  (* `verifyKuratowski (vw, witness)` checks that `edges` form a valid `K5` or `K33` subdivision in `vw`.

     Example: `let val k5 = GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 5, edges = [(0, 1), (0, 2), (0, 3), (0, 4), (1, 2), (1, 3), (1, 4), (2, 3), (2, 4), (3, 4)]}) in case testPlanarity k5 of NonPlanar w => verifyKuratowski (k5, w) | Planar _ => false end` *)
  val verifyKuratowski : GraphCsr.view * {kuratowskiKind : kuratowski_kind, edges : (int * int) list} -> bool

  (* `maximalPlanarSubgraph vw` computes a maximal planar subgraph of `vw` and its embedding.

     Example: `let val k5 = GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 5, edges = [(0, 1), (0, 2), (0, 3), (0, 4), (1, 2), (1, 3), (1, 4), (2, 3), (2, 4), (3, 4)]}) val r = maximalPlanarSubgraph k5 in length (#keptEdges r) = 9 andalso length (#omittedEdges r) = 1 andalso GraphEmbed.verifyEuler (#embedding r) end` *)
  val maximalPlanarSubgraph : GraphCsr.view -> maximal_planar_result

  (* `planarize vw` embeds `vw` by edge re-insertion along shortest paths in `GraphEmbed.dualGraph`.

     Raises: `GraphError.GraphError` with `LimitExceeded` if crossings exceed `GraphLimits.defaultLimits`.

     Example: `let val k5 = GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 5, edges = [(0, 1), (0, 2), (0, 3), (0, 4), (1, 2), (1, 3), (1, 4), (2, 3), (2, 4), (3, 4)]}) val r = planarize k5 in length (#crossings r) = 1 andalso GraphEmbed.verifyEuler (#embedding r) end` *)
  val planarize : GraphCsr.view -> planarize_result

  (* `planarizeWithLimits lim vw` planarizes `vw` while enforcing `maxCrossings` and node/edge caps in `lim`.

     Raises: `GraphError.GraphError` on invalid limits or if crossings or sizes exceed `lim`. *)
  val planarizeWithLimits : GraphLimits.limits -> GraphCsr.view -> planarize_result
end
