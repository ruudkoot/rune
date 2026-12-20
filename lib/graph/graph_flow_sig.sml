(* Maximum flow, minimum s-t cut, Stoer-Wagner global min-cut, Gomory-Hu cut
   trees, Successive Shortest Path, and Network Simplex min-cost flow.

   Area: Mathematics, time, and finance *)
signature GRAPH_FLOW =
sig
  (* Dense 0-based vertex identifier shared with `GraphCsr`. *)
  type node_id = GraphCsr.node_id

  (* Dense 0-based edge identifier shared with `GraphCsr`. *)
  type edge_id = GraphCsr.edge_id

  (* Maximum s-t flow value and per-edge primal flow vector. *)
  type max_flow_result = {
    source : node_id,        (* Flow source vertex. *)
    sink : node_id,          (* Flow sink vertex. *)
    maxFlow : real,          (* Total flow value leaving `source`. *)
    edgeFlows : real vector  (* Flow on each edge (`edgeCount`-element vector). *)
  }

  (* Minimum s-t cut partition and crossing edges. *)
  type st_cut_result = {
    source : node_id,           (* Cut source vertex in `sourceSide`. *)
    sink : node_id,             (* Cut sink vertex in `sinkSide`. *)
    cutValue : real,            (* Total capacity of edges crossing the cut. *)
    sourceSide : node_id list,  (* Sorted visible vertices on the source side. *)
    sinkSide : node_id list,    (* Sorted visible vertices on the sink side. *)
    inSourceSide : bool vector, (* Dense membership indicator for `sourceSide`. *)
    cutEdges : edge_id list     (* Crossing edge identifiers in ascending order. *)
  }

  (* Global minimum cut of an undirected graph projection. *)
  type global_cut_result = {
    cutValue : real,         (* Minimum cut weight separating `sideA` and `sideB`. *)
    sideA : node_id list,    (* Sorted visible vertices in the first partition side. *)
    sideB : node_id list,    (* Sorted visible vertices in the second partition side. *)
    inSideA : bool vector,   (* Dense membership indicator for `sideA`. *)
    cutEdges : edge_id list  (* Crossing edge identifiers in ascending order. *)
  }

  (* Gomory-Hu all-pairs minimum s-t cut tree. *)
  type gomory_hu_tree = {
    nodes : node_id list,                                    (* Sorted visible vertices. *)
    treeEdges : {u : node_id, v : node_id, cutValue : real} list, (* Cut-tree edges. *)
    parent : node_id option vector                           (* Parent pointer per vertex in the rooted cut tree. *)
  }

  (* Input specification for minimum-cost circulation and transshipment flows. *)
  type mcf_spec = {
    graph : GraphCsr.view,      (* Directed graph view (undirected edges rejected). *)
    supply : real vector,       (* Net outflow supply per vertex (`sum = 0.0`). *)
    lower : real vector option, (* Optional per-edge flow lower bound (defaults to `0.0`). *)
    capacity : real vector,     (* Per-edge upper capacity (`>= lower`, may be `Real.posInf`). *)
    cost : real vector          (* Per-edge unit flow cost (finite real). *)
  }

  (* Termination status of a minimum-cost flow solver. *)
  datatype mcf_status =
      McfOptimal     (* Optimal feasible flow and dual node potentials found. *)
    | McfInfeasible  (* No feasible flow satisfies supplies and capacity bounds. *)
    | McfUnbounded   (* Residual negative-cost cycle with infinite capacity exists. *)

  (* Primal flow and dual node potentials satisfying `reducedCost = cost + pi[u] - pi[v]`. *)
  type mcf_result = {
    status : mcf_status,     (* Solver termination status. *)
    totalCost : real,        (* Optimal objective value `sum (cost * edgeFlows)`. *)
    edgeFlows : real vector, (* Primal flow per edge within `[lower, capacity]`. *)
    potentials : real vector (* Dual node potentials `pi` satisfying complementary slackness. *)
  }

  (* `dinic (vw, src, dst)` computes maximum s-t flow using Dinic's algorithm with capacity scaling.

     Raises: `GraphError.GraphError` on invalid/equal endpoints or negative/non-finite edge capacities.

     Example: `let val g = GraphCsr.fromEdges {direction = GraphCsr.Directed, nodeCount = 3, edges = [{src = 0, dst = 1, weight = 3.0, directed = true}, {src = 1, dst = 2, weight = 2.0, directed = true}]} in Real.== (#maxFlow (dinic (GraphCsr.fullView g, 0, 2)), 2.0) end` *)
  val dinic : GraphCsr.view * node_id * node_id -> max_flow_result

  (* `pushRelabel (vw, src, dst)` computes maximum s-t flow via highest-label push-relabel with gap/global relabeling.

     Raises: `GraphError.GraphError` on invalid/equal endpoints or negative/non-finite edge capacities. *)
  val pushRelabel : GraphCsr.view * node_id * node_id -> max_flow_result

  (* `edmondsKarp (vw, src, dst)` computes maximum s-t flow using BFS augmenting paths.

     Raises: `GraphError.GraphError` on invalid/equal endpoints or negative/non-finite edge capacities. *)
  val edmondsKarp : GraphCsr.view * node_id * node_id -> max_flow_result

  (* `minStCut (vw, src, dst)` computes a minimum-capacity s-t cut separating `src` from `dst`.

     Raises: `GraphError.GraphError` on invalid/equal endpoints or negative/non-finite edge capacities.

     Example: `let val g = GraphCsr.fromEdges {direction = GraphCsr.Directed, nodeCount = 3, edges = [{src = 0, dst = 1, weight = 5.0, directed = true}, {src = 1, dst = 2, weight = 2.0, directed = true}]} in #cutEdges (minStCut (GraphCsr.fullView g, 0, 2)) = [1] end` *)
  val minStCut : GraphCsr.view * node_id * node_id -> st_cut_result

  (* `stoerWagner vw` computes a global minimum cut of the undirected projection of `vw`.

     Raises: `GraphError.GraphError` if fewer than 2 visible vertices exist or any capacity is negative/non-finite.

     Example: `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 3, edges = [(0, 1), (1, 2)]} in Real.== (#cutValue (stoerWagner (GraphCsr.fullView g)), 1.0) end` *)
  val stoerWagner : GraphCsr.view -> global_cut_result

  (* `gomoryHuTree vw` builds a Gomory-Hu cut tree encoding all-pairs minimum cuts of `vw`.

     Raises: `GraphError.GraphError` on negative/non-finite capacities.

     Example: `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 3, edges = [(0, 1), (1, 2), (0, 2)]} in Real.== (gomoryHuMaxFlow (gomoryHuTree (GraphCsr.fullView g), 0, 2), 2.0) end` *)
  val gomoryHuTree : GraphCsr.view -> gomory_hu_tree

  (* `gomoryHuMaxFlow (tree, u, v)` queries the minimum s-t cut value between `u` and `v` in `tree`.

     Raises: `GraphError.GraphError` on invalid or disconnected vertices. *)
  val gomoryHuMaxFlow : gomory_hu_tree * node_id * node_id -> real

  (* `minCostFlowSsp spec` solves minimum-cost flow via Successive Shortest Path with Johnson potentials.

     Raises: `GraphError.GraphError` on mismatched vector lengths, invalid bounds, or undirected edges.

     Example: `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Directed, nodeCount = 2, edges = [(0, 1)]} val r = minCostFlowSsp {graph = GraphCsr.fullView g, supply = Vector.fromList [2.0, ~2.0], lower = NONE, capacity = Vector.fromList [5.0], cost = Vector.fromList [3.0]} in #status r = McfOptimal andalso Real.== (#totalCost r, 6.0) end` *)
  val minCostFlowSsp : mcf_spec -> mcf_result

  (* `networkSimplex spec` solves minimum-cost flow via spanning-tree Network Simplex with block pivoting.

     Raises: `GraphError.GraphError` on mismatched vector lengths, invalid bounds, or undirected edges.

     Example: `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Directed, nodeCount = 2, edges = [(0, 1)]} val r = networkSimplex {graph = GraphCsr.fullView g, supply = Vector.fromList [2.0, ~2.0], lower = NONE, capacity = Vector.fromList [5.0], cost = Vector.fromList [3.0]} in #status r = McfOptimal andalso Real.== (#totalCost r, 6.0) end` *)
  val networkSimplex : mcf_spec -> mcf_result
end
