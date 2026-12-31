(* Exact arbitrary-precision (`IntInf.int`) assignment and perfect matching.

   Implements Goldberg-Kennedy cost-scaling push-relabel linear sum assignment
   and general-graph minimum-cost perfect matching.

   Area: Mathematics

   Equivalents: Google OR-Tools v10.0 `ortools/graph/assignment.h`
   (`SimpleLinearSumAssignment`), `ortools/graph/linear_assignment.h`,
   `ortools/graph/perfect_matching.h` (`MinCostPerfectMatching`).

   See also: `GRAPH_CSR`, `GRAPH_MATCH`, `GRAPH_ERROR`, `GRAPH_LIMITS` *)
signature GRAPH_MATCH_INT =
sig
  (* Sparse directed bipartite assignment arc `(leftNode, rightNode, cost)`. *)
  type assign_arc = {
    left : int,        (* 0-based left-side node identifier. *)
    right : int,       (* 0-based right-side node identifier. *)
    cost : IntInf.int  (* Exact signed integer assignment cost. *)
  }

  (* Termination status of exact linear sum assignment. *)
  datatype assign_status =
      Optimal    (* Minimum-cost perfect bipartite assignment found. *)
    | Infeasible (* No perfect matching covers all nodes. *)

  (* Exact bipartite linear sum assignment result with dual price potentials. *)
  type assign_result = {
    status : assign_status,        (* `Optimal` or `Infeasible`. *)
    totalCost : IntInf.int,        (* Exact minimum total cost of matched arcs. *)
    rightOfLeft : int option vector, (* Matched right node per left node (`0..n-1`). *)
    matchedArcs : int list,        (* Matched arc indices sorted by left node. *)
    leftDuals : IntInf.int vector, (* Exact dual prices on left nodes. *)
    rightDuals : IntInf.int vector (* Exact dual prices on right nodes. *)
  }

  (* Undirected weighted edge for general minimum-cost perfect matching. *)
  type pm_edge = {
    u : int,           (* 0-based endpoint vertex. *)
    v : int,           (* 0-based distinct endpoint vertex. *)
    cost : IntInf.int  (* Exact signed integer edge cost. *)
  }

  (* General minimum-cost perfect matching result. *)
  type pm_result = {
    status : assign_status,        (* `Optimal` or `Infeasible` (including odd vertex count). *)
    totalCost : IntInf.int,        (* Exact minimum total cost of the perfect matching. *)
    mate : int option vector,      (* Partner vertex per node (`0..n-1`). *)
    matchedEdges : int list        (* Ascending matched edge indices. *)
  }

  (* `linearSumAssignment lim spec` solves sparse exact bipartite assignment via cost-scaling.

     Equivalents: OR-Tools `SimpleLinearSumAssignment::Solve` / `LinearSumAssignment`.

     Raises: `GraphError.GraphError` on invalid node counts, out-of-range endpoints, or exceeded `lim`. *)
  val linearSumAssignment : GraphLimits.limits -> {
    nodeCount : int,
    arcs : assign_arc vector
  } -> assign_result

  (* `minCostPerfectMatching lim spec` finds an exact minimum-cost perfect matching on a general graph.

     Equivalents: OR-Tools `MinCostPerfectMatching::Solve` (Blossom V-class exact solver).

     Raises: `GraphError.GraphError` on negative node count, self-loops, out-of-range endpoints, or exceeded `lim`. *)
  val minCostPerfectMatching : GraphLimits.limits -> {
    nodeCount : int,
    edges : pm_edge vector
  } -> pm_result
end
