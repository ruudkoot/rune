(* Shallow vendor-isolated Google OR-Tools v10.0 graph compatibility facade.

   Wraps `SimpleMaxFlow`, `SimpleMinCostFlow`, and `SimpleLinearSumAssignment`
   as pure immutable handle adapters delegating strictly to `lib/graph`.

   Area: Mathematics

   Equivalents: Google OR-Tools v10.0 `ortools/graph/*`
   (`ortools.graph.python.{max_flow,min_cost_flow,linear_sum_assignment}`).

   See also: `GRAPH_FLOW_INT`, `GRAPH_MATCH_INT`, `GRAPH_EXACT` *)
signature ORTOOLS_GRAPH =
sig
  (* Immutable builder handle mirroring OR-Tools `SimpleMaxFlow`. *)
  type max_flow_model

  (* Immutable builder handle mirroring OR-Tools `SimpleMinCostFlow`. *)
  type min_cost_flow_model

  (* Immutable builder handle mirroring OR-Tools `SimpleLinearSumAssignment`. *)
  type assignment_model

  (* OR-Tools `SimpleMaxFlow::Status` classification. *)
  datatype max_flow_status =
      MaxFlowOptimal          (* Optimal maximum flow computed within int64 bounds. *)
    | MaxFlowPossibleOverflow (* Arc capacity or total flow exceeds signed 64-bit maximum. *)
    | MaxFlowBadInput         (* Invalid vertex index, equal source/sink, or negative capacity. *)
    | MaxFlowBadResult        (* Solver limit or unexpected internal condition encountered. *)

  (* OR-Tools `SimpleMinCostFlow::Status` classification. *)
  datatype mcf_status =
      McfNotSolved    (* Problem has not been solved. *)
    | McfOptimal      (* Optimal minimum-cost flow computed within int64 bounds. *)
    | McfFeasible     (* Feasible but non-optimal flow computed. *)
    | McfInfeasible   (* Capacities cannot satisfy node supplies and demands. *)
    | McfUnbalanced   (* Total node supply does not sum to zero. *)
    | McfBadResult    (* Invalid node/capacity input, capacity overflow, or solver limit. *)
    | McfBadCostRange (* Arc unit cost, scaled cost, or total cost overflows int64 range. *)

  (* OR-Tools `SimpleLinearSumAssignment::Status` classification. *)
  datatype assign_status =
      AssignOptimal          (* Minimum-cost perfect bipartite matching found within int64 bounds. *)
    | AssignInfeasible       (* No perfect matching covers all nodes or input indices are invalid. *)
    | AssignPossibleOverflow (* Arc cost, scaled cost, or total cost overflows int64 range. *)

  (* ---- SimpleMaxFlow ---- *)

  (* `emptyMaxFlow ()` creates an empty immutable `SimpleMaxFlow` model. *)
  val emptyMaxFlow : unit -> max_flow_model

  (* `addArcWithCapacity (tail, head, capacity) m` appends a directed arc and returns `(arcId, m')`. *)
  val addArcWithCapacity : int * int * IntInf.int -> max_flow_model -> int * max_flow_model

  (* `solveMaxFlow (source, sink) m` solves `m` via `GraphFlowInt.maxFlowPushRelabel`. *)
  val solveMaxFlow : int * int -> max_flow_model -> {
    status : max_flow_status,
    optimalFlow : IntInf.int,
    flows : IntInf.int vector,
    sourceSideMinCut : int list,
    sinkSideMinCut : int list
  }

  (* ---- SimpleMinCostFlow ---- *)

  (* `emptyMinCostFlow ()` creates an empty immutable `SimpleMinCostFlow` model. *)
  val emptyMinCostFlow : unit -> min_cost_flow_model

  (* `addArcWithCapacityAndUnitCost (tail, head, cap, cost) m` appends a costed arc to `m`. *)
  val addArcWithCapacityAndUnitCost : int * int * IntInf.int * IntInf.int -> min_cost_flow_model -> int * min_cost_flow_model

  (* `setNodeSupply (node, supply) m` sets net supply of `node` in `m`, returning a new model. *)
  val setNodeSupply : int * IntInf.int -> min_cost_flow_model -> min_cost_flow_model

  (* `solveMinCostFlow m` solves exact balanced min-cost flow via `GraphFlowInt.minCostFlow`. *)
  val solveMinCostFlow : min_cost_flow_model -> {
    status : mcf_status,
    optimalCost : IntInf.int,
    maximumFlow : IntInf.int,
    flows : IntInf.int vector
  }

  (* `solveMaxFlowWithMinCost m` routes maximum flow at minimum cost via `GraphFlowInt.minCostFlow`. *)
  val solveMaxFlowWithMinCost : min_cost_flow_model -> {
    status : mcf_status,
    optimalCost : IntInf.int,
    maximumFlow : IntInf.int,
    flows : IntInf.int vector
  }

  (* ---- SimpleLinearSumAssignment ---- *)

  (* `emptyLinearSumAssignment ()` creates an empty immutable `SimpleLinearSumAssignment` model. *)
  val emptyLinearSumAssignment : unit -> assignment_model

  (* `addAssignmentArc (left, right, cost) m` appends a bipartite assignment arc to `m`. *)
  val addAssignmentArc : int * int * IntInf.int -> assignment_model -> int * assignment_model

  (* `solveLinearSumAssignment m` solves exact assignment via `GraphMatchInt.linearSumAssignment`. *)
  val solveLinearSumAssignment : assignment_model -> {
    status : assign_status,
    optimalCost : IntInf.int,
    rightMate : int option vector
  }
end
