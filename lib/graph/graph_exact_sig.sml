(* Budget-guarded exact branch-and-bound and ILP/FD combinatorial solvers for
   maximum clique, chromatic coloring, traveling salesman, and minimum FAS.

   Area: Mathematics, time, and finance *)
signature GRAPH_EXACT =
sig
  (* Dense 0-based vertex identifier shared with `GraphCsr`. *)
  type node_id = GraphCsr.node_id

  (* Dense 0-based edge identifier shared with `GraphCsr`. *)
  type edge_id = GraphCsr.edge_id

  (* Result of exact maximum clique (`maxClique`). *)
  type clique_result = {
    size : int,            (* Cardinality of the maximum clique found. *)
    nodes : node_id list   (* Sorted vertex identifiers forming the maximum clique. *)
  }

  (* Result of exact chromatic vertex coloring (`exactColoring`). *)
  type coloring_result = {
    numColors : int,       (* Exact chromatic number `chi(G)` for active vertices. *)
    colors : int vector    (* Optimal color index per vertex (`~1` if filtered out). *)
  }

  (* Result of exact minimum-cost Hamiltonian cycle (`exactTsp`). *)
  type tsp_result = {
    tour : node_id list,   (* Ordered Hamiltonian cycle of active vertices. *)
    edges : edge_id list,  (* Edge identifiers connecting consecutive tour vertices and closing the cycle. *)
    cost : real            (* Total weight of the optimal tour. *)
  }

  (* Result of exact minimum feedback arc set (`exactMinFas`). *)
  type fas_result = {
    order : node_id list,         (* Topological ordering of active vertices after edge removal. *)
    removedEdges : edge_id list,  (* Sorted feedback edge identifiers whose removal makes `vw` acyclic. *)
    removedWeight : real          (* Total weight of `removedEdges`. *)
  }

  (* `maxClique lim vw` finds a maximum-cardinality clique using Tomita MCQ/MCS branch-and-bound.

     Raises: `GraphError.GraphError` with `BudgetExceeded` if `#exactBudget lim` is exhausted or `InvalidArgument` on bad limits.

     Example: `let val k4 = GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 1), (0, 2), (0, 3), (1, 2), (1, 3), (2, 3)]}) in #size (maxClique GraphLimits.defaultLimits k4) = 4 end` *)
  val maxClique : GraphLimits.limits -> GraphCsr.view -> clique_result

  (* `exactColoring lim vw` computes an optimal vertex coloring using DSATUR branch-and-bound and `FdSolver`.

     Raises: `GraphError.GraphError` with `BudgetExceeded` if `#exactBudget lim` is exhausted or `InvalidArgument` on bad limits.

     Example: `let val c5 = GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 5, edges = [(0, 1), (1, 2), (2, 3), (3, 4), (4, 0)]}) in #numColors (exactColoring GraphLimits.defaultLimits c5) = 3 end` *)
  val exactColoring : GraphLimits.limits -> GraphCsr.view -> coloring_result

  (* `exactTsp lim vw` finds a minimum-weight Hamiltonian cycle via Held-Karp DP or subtour-cut ILP.

     Returns `NONE` if no Hamiltonian cycle exists across the active vertices.

     Raises: `GraphError.GraphError` with `BudgetExceeded` if `#exactBudget lim` is exhausted or `InvalidArgument` on non-finite weights.

     Example: `let val g = GraphCsr.fullView (GraphCsr.fromEdges {direction = GraphCsr.Undirected, nodeCount = 4, edges = [{src = 0, dst = 1, weight = 1.0, directed = false}, {src = 1, dst = 2, weight = 1.0, directed = false}, {src = 2, dst = 3, weight = 1.0, directed = false}, {src = 3, dst = 0, weight = 1.0, directed = false}, {src = 0, dst = 2, weight = 10.0, directed = false}]}) in case exactTsp GraphLimits.defaultLimits g of SOME r => Real.== (#cost r, 4.0) | NONE => false end` *)
  val exactTsp : GraphLimits.limits -> GraphCsr.view -> tsp_result option

  (* `exactMinFas lim vw` computes a minimum-weight feedback arc set via cycle-cut ILP over `FloatSimplex`.

     Raises: `GraphError.GraphError` if `vw` has undirected edges, negative/non-finite weights, or exceeds `#exactBudget lim`.

     Example: `let val g = GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Directed, nodeCount = 3, edges = [(0, 1), (1, 2), (2, 0)]}) in length (#removedEdges (exactMinFas GraphLimits.defaultLimits g)) = 1 end` *)
  val exactMinFas : GraphLimits.limits -> GraphCsr.view -> fas_result
end
