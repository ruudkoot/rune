(* Budget-guarded exact and metric-approximation combinatorial graph solvers.

   Covers maximum clique, chromatic coloring, exact and Christofides TSP,
   Held-Karp 1-tree lower bound, open Hamiltonian path, exact minimum vertex
   cover, and minimum feedback arc set.

   Area: Mathematics

   Equivalents: Google OR-Tools v10.0 `ortools/graph/cliques.h`,
   `christofides.h`, `one_tree_lower_bound.h`, `hamiltonian_path.h`,
   `minimum_vertex_cover.h`; `NetworkX`. *)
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
    cost : real            (* Total weight of the tour. *)
  }

  (* Result of exact open Hamiltonian path (`exactHamiltonianPath`). *)
  type ham_path_result = {
    path : node_id list,   (* Ordered simple path visiting every active vertex once. *)
    edges : edge_id list,  (* Edge identifiers connecting consecutive vertices in `path`. *)
    cost : real            (* Total weight of `edges`. *)
  }

  (* Result of exact minimum vertex cover (`exactMinVertexCover`). *)
  type vertex_cover_result = {
    size : int,            (* Minimum cardinality of a vertex cover covering all active edges. *)
    nodes : node_id list   (* Sorted vertex identifiers in the minimum cover. *)
  }

  (* Result of Held-Karp Lagrangian 1-tree lower bound (`oneTreeLowerBound`). *)
  type one_tree_result = {
    lowerBound : real,         (* Proven lower bound on any symmetric TSP tour cost. *)
    potentials : real vector,  (* Subgradient node potentials `pi` achieving `lowerBound`. *)
    iterations : int           (* Subgradient ascent iterations executed. *)
  }

  (* Result of exact minimum feedback arc set (`exactMinFas`). *)
  type fas_result = {
    order : node_id list,         (* Topological ordering of active vertices after edge removal. *)
    removedEdges : edge_id list,  (* Sorted feedback edge identifiers whose removal makes `vw` acyclic. *)
    removedWeight : real          (* Total weight of `removedEdges`. *)
  }

  (* `maxClique lim vw` finds a maximum-cardinality clique via Tomita MCQ/MCS branch-and-bound.

     Raises: `GraphError.GraphError` with `BudgetExceeded` if `#exactBudget lim` is exhausted or `InvalidArgument` on bad limits. *)
  val maxClique : GraphLimits.limits -> GraphCsr.view -> clique_result

  (* `exactColoring lim vw` computes an optimal vertex coloring via DSATUR B&B and `FdSolver`.

     Raises: `GraphError.GraphError` with `BudgetExceeded` if `#exactBudget lim` is exhausted or `InvalidArgument` on bad limits. *)
  val exactColoring : GraphLimits.limits -> GraphCsr.view -> coloring_result

  (* `exactTsp lim vw` finds a minimum-weight Hamiltonian cycle via Held-Karp DP or subtour ILP.

     Raises: `GraphError.GraphError` with `BudgetExceeded` if `#exactBudget lim` is exhausted or `InvalidArgument` on non-finite weights. *)
  val exactTsp : GraphLimits.limits -> GraphCsr.view -> tsp_result option

  (* `exactHamiltonianPath lim (vw, startOpt, endOpt)` finds an exact open Hamiltonian path.

     Equivalents: OR-Tools `HamiltonianPathSolver`.

     Raises: `GraphError.GraphError` on invalid endpoints, non-finite weights, or exceeded `#exactBudget lim`. *)
  val exactHamiltonianPath : GraphLimits.limits -> GraphCsr.view * node_id option * node_id option -> ham_path_result option

  (* `christofides lim {useMinMatching} (nodeCount, dist)` computes a metric TSP tour.

     Guarantees a 3/2 approximation on symmetric metric distances when `useMinMatching = true`.

     Equivalents: OR-Tools `ChristofidesPathSolver`.

     Raises: `GraphError.GraphError` on invalid dimensions, negative/non-finite distances, or exceeded `lim`. *)
  val christofides : GraphLimits.limits -> {useMinMatching : bool} -> int * (int * int -> real) -> {
    tour : node_id list,
    cost : real
  }

  (* `oneTreeLowerBound lim {maxIter} (nodeCount, dist)` computes the Held-Karp TSP lower bound.

     Equivalents: OR-Tools `ComputeOneTreeLowerBound`.

     Raises: `GraphError.GraphError` on invalid dimensions, non-finite distances, or exceeded `lim`. *)
  val oneTreeLowerBound : GraphLimits.limits -> {maxIter : int} -> int * (int * int -> real) -> one_tree_result

  (* `exactMinVertexCover lim vw` finds a minimum-cardinality vertex cover via kernelization and B&B.

     Equivalents: OR-Tools `MinimumVertexCover`.

     Raises: `GraphError.GraphError` with `BudgetExceeded` if `#exactBudget lim` is exhausted or `InvalidArgument` on bad limits. *)
  val exactMinVertexCover : GraphLimits.limits -> GraphCsr.view -> vertex_cover_result

  (* `exactMinFas lim vw` computes a minimum-weight feedback arc set via cycle-cut ILP.

     Raises: `GraphError.GraphError` if `vw` has undirected edges, negative/non-finite weights, or exceeds `#exactBudget lim`. *)
  val exactMinFas : GraphLimits.limits -> GraphCsr.view -> fas_result
end
