(* Bipartite and general graph matching: Hopcroft-Karp, Hungarian, Jonker-Volgenant,
   Edmonds' Blossom (cardinality and max-weight), and Gale-Shapley stable matching.

   Area: Mathematics, time, and finance *)
signature GRAPH_MATCH =
sig
  (* Dense 0-based vertex identifier shared with `GraphCsr`. *)
  type node_id = GraphCsr.node_id

  (* Dense 0-based edge identifier shared with `GraphCsr`. *)
  type edge_id = GraphCsr.edge_id

  (* Matching result on a graph view with cardinality, total weight, mates, and edges. *)
  type matching_result = {
    size : int,                   (* Number of matched edges. *)
    totalWeight : real,           (* Sum of weights of matched edges. *)
    mate : node_id option vector, (* Partner vertex per node (`NONE` if unmatched). *)
    edges : edge_id list          (* Matched edge identifiers in ascending order. *)
  }

  (* Optimization direction for bipartite matrix assignment algorithms. *)
  datatype assign_goal =
      MinimizeCost    (* Minimize the sum of assigned matrix entries. *)
    | MaximizeWeight  (* Maximize the sum of assigned matrix entries. *)

  (* Assignment result with matched pairs, primal objective, and dual node potentials. *)
  type assignment_result = {
    leftSize : int,                 (* Number of rows in the assignment matrix. *)
    rightSize : int,                (* Number of columns in the assignment matrix. *)
    matchedPairs : (int * int) list, (* Matched `(row, col)` pairs sorted by row. *)
    rightOfLeft : int option vector, (* Assigned column index for each row. *)
    leftOfRight : int option vector, (* Assigned row index for each column. *)
    totalCost : real,               (* Total cost or weight of `matchedPairs`. *)
    uDual : real vector,            (* Left dual variables satisfying primal-dual optimality. *)
    vDual : real vector             (* Right dual variables satisfying primal-dual optimality. *)
  }

  (* General maximum-weight matching with vertex duals and non-trivial odd-set blossom duals. *)
  type blossom_weight_result = {
    matching : matching_result,                         (* Optimal primal matching. *)
    nodeDuals : real vector,                            (* Non-negative vertex duals `y[v]`. *)
    blossoms : {nodes : node_id list, dual : real} list (* Positive odd-set duals `z_B`. *)
  }

  (* Stable matching between proposers and receivers. *)
  type stable_result = {
    proposerCount : int,                     (* Total number of proposers. *)
    receiverCount : int,                     (* Total number of receivers. *)
    pairs : (int * int) list,                (* Matched `(proposer, receiver)` pairs. *)
    receiverOfProposer : int option vector,  (* Assigned receiver for each proposer. *)
    proposerOfReceiver : int option vector   (* Assigned proposer for each receiver. *)
  }

  (* `hopcroftKarp vw` finds a maximum-cardinality matching in a bipartite graph in O(E sqrt V) time.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `vw` is not bipartite.

     Example: `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 2), (0, 3), (1, 2)]} in #size (hopcroftKarp (GraphCsr.fullView g)) = 2 end` *)
  val hopcroftKarp : GraphCsr.view -> matching_result

  (* `hungarian goal mat` solves rectangular assignment over `mat` using the Hungarian algorithm.

     Raises: `GraphError.GraphError` with `InvalidArgument` on ragged or non-finite matrices.

     Example: `let val m = Vector.fromList [Vector.fromList [1.0, 4.0], Vector.fromList [3.0, 2.0]] in Real.== (#totalCost (hungarian MinimizeCost m), 3.0) end` *)
  val hungarian : assign_goal -> real vector vector -> assignment_result

  (* `jonkerVolgenant goal mat` solves rectangular assignment over `mat` using Jonker-Volgenant.

     Raises: `GraphError.GraphError` with `InvalidArgument` on ragged or non-finite matrices.

     Example: `let val m = Vector.fromList [Vector.fromList [1.0, 4.0], Vector.fromList [3.0, 2.0]] in Real.== (#totalCost (jonkerVolgenant MaximizeWeight m), 7.0) end` *)
  val jonkerVolgenant : assign_goal -> real vector vector -> assignment_result

  (* `bipartiteMaxWeightMatching vw` finds a maximum-weight matching in a bipartite graph view.

     Raises: `GraphError.GraphError` on non-bipartite graphs or non-finite edge weights. *)
  val bipartiteMaxWeightMatching : GraphCsr.view -> matching_result

  (* `bipartiteMinCostMatching vw` finds a minimum-cost maximum-cardinality bipartite matching.

     Raises: `GraphError.GraphError` on non-bipartite graphs or non-finite edge weights. *)
  val bipartiteMinCostMatching : GraphCsr.view -> matching_result

  (* `blossomCardinality vw` finds a maximum-cardinality matching in a general graph via Edmonds' Blossom.

     Example: `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 5, edges = [(0, 1), (1, 2), (2, 0), (2, 3), (3, 4)]} in #size (blossomCardinality (GraphCsr.fullView g)) = 2 end` *)
  val blossomCardinality : GraphCsr.view -> matching_result

  (* `blossomMaxWeight vw` finds a maximum-weight matching and dual odd-set certificate via Edmonds' Blossom.

     Raises: `GraphError.GraphError` with `InvalidArgument` on non-finite edge weights.

     Example: `let val g = GraphCsr.fromEdges {direction = GraphCsr.Undirected, nodeCount = 3, edges = [{src = 0, dst = 1, weight = 3.0, directed = false}, {src = 1, dst = 2, weight = 4.0, directed = false}, {src = 0, dst = 2, weight = 5.0, directed = false}]} in Real.== (#totalWeight (#matching (blossomMaxWeight (GraphCsr.fullView g))), 5.0) end` *)
  val blossomMaxWeight : GraphCsr.view -> blossom_weight_result

  (* `galeShapley spec` computes a proposer-optimal stable matching from ordered preference lists.

     Raises: `GraphError.GraphError` with `InvalidArgument` on out-of-range or duplicate preferences.

     Example: `let val r = galeShapley {proposerPrefs = Vector.fromList [[0, 1], [0, 1]], receiverPrefs = Vector.fromList [[0, 1], [1, 0]]} in #pairs r = [(0, 0), (1, 1)] end` *)
  val galeShapley : {
    proposerPrefs : int list vector,
    receiverPrefs : int list vector
  } -> stable_result
end
