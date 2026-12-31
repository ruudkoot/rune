(* Exact arbitrary-precision (`IntInf.int`) 0-based directed network flows.

   Implements Goldberg-Tarjan highest-label push-relabel and Dinic max-flow,
   exact minimum s-t cuts, and cost-scaling push-relabel min-cost flow without
   binary64 rounding loss.

   Area: Mathematics

   Equivalents: Google OR-Tools v10.0 `ortools/graph/max_flow.h`
   (`SimpleMaxFlow`), `ortools/graph/min_cost_flow.h` (`SimpleMinCostFlow`,
   `GenericMinCostFlow`); Magma V2.30 `Network` (`AlgNetwork`).

   See also: `GRAPH_CSR`, `GRAPH_FLOW`, `GRAPH_ERROR`, `GRAPH_LIMITS` *)
signature GRAPH_FLOW_INT =
sig
  (* Dense 0-based vertex identifier shared with `GraphCsr`. *)
  type node_id = GraphCsr.node_id

  (* Dense 0-based edge identifier shared with `GraphCsr`. *)
  type edge_id = GraphCsr.edge_id

  (* Directed network arc with exact non-negative `IntInf.int` capacity. *)
  type flow_arc = {
    src : node_id,         (* 0-based source vertex. *)
    dst : node_id,         (* 0-based destination vertex. *)
    capacity : IntInf.int  (* Exact non-negative arc capacity. *)
  }

  (* Directed min-cost flow arc with exact capacity and signed unit cost. *)
  type mcf_arc = {
    src : node_id,         (* 0-based source vertex. *)
    dst : node_id,         (* 0-based destination vertex. *)
    capacity : IntInf.int, (* Exact non-negative arc capacity. *)
    unitCost : IntInf.int  (* Exact signed cost per unit of flow. *)
  }

  (* Exact maximum s-t flow result and primal arc flows. *)
  type max_flow_result = {
    source : node_id,              (* Flow source vertex. *)
    sink : node_id,                (* Flow sink vertex. *)
    maxFlow : IntInf.int,          (* Exact total flow value leaving `source`. *)
    arcFlows : IntInf.int vector   (* Exact primal flow on each arc (`0..m-1`). *)
  }

  (* Exact minimum s-t cut partition and crossing arcs. *)
  type st_cut_result = {
    source : node_id,           (* Source vertex in `sourceSide`. *)
    sink : node_id,             (* Sink vertex in `sinkSide`. *)
    cutCapacity : IntInf.int,   (* Exact total capacity crossing the cut (`= maxFlow`). *)
    sourceSide : node_id list,  (* Sorted vertices on the source side. *)
    sinkSide : node_id list,    (* Sorted vertices on the sink side. *)
    cutArcs : edge_id list      (* Ascending arc identifiers crossing from `sourceSide` to `sinkSide`. *)
  }

  (* Termination status of exact integer minimum-cost flow. *)
  datatype mcf_status =
      Optimal      (* Optimal feasible integer flow and reduced-cost potentials found. *)
    | Infeasible   (* Supplies and capacities admit no feasible flow. *)
    | Unbalanced   (* Total node supply does not sum to zero (when balance is required). *)
    | BadCostRange (* Negative-cost cycle or infeasible cost configuration detected. *)

  (* Exact primal flow and integer dual potentials satisfying complementary slackness. *)
  type mcf_result = {
    status : mcf_status,           (* Solver termination status. *)
    totalCost : IntInf.int,        (* Exact minimum total cost `sum (unitCost_e * arcFlows_e)`. *)
    arcFlows : IntInf.int vector,  (* Exact primal flow on each arc `0..m-1`. *)
    potentials : IntInf.int vector (* Integer dual node potentials `pi` certifying optimality. *)
  }

  (* `maxFlowPushRelabel lim spec` computes exact maximum s-t flow via push-relabel.

     Equivalents: OR-Tools `SimpleMaxFlow::Solve` / `GenericMaxFlow`.

     Raises: `GraphError.GraphError` on invalid vertices, equal source/sink, negative capacities, or exceeded `lim`. *)
  val maxFlowPushRelabel : GraphLimits.limits -> {
    nodeCount : int,
    arcs : flow_arc vector,
    source : node_id,
    sink : node_id
  } -> max_flow_result

  (* `maxFlowDinic lim spec` computes exact maximum s-t flow via Dinic's algorithm.

     Raises: `GraphError.GraphError` on invalid vertices, equal source/sink, negative capacities, or exceeded `lim`. *)
  val maxFlowDinic : GraphLimits.limits -> {
    nodeCount : int,
    arcs : flow_arc vector,
    source : node_id,
    sink : node_id
  } -> max_flow_result

  (* `minStCut lim spec` computes an exact minimum-capacity s-t cut separating `source` and `sink`.

     Equivalents: OR-Tools `SimpleMaxFlow::GetSourceSideMinCut` / `GetSinkSideMinCut`.

     Raises: `GraphError.GraphError` on invalid vertices, equal source/sink, negative capacities, or exceeded `lim`. *)
  val minStCut : GraphLimits.limits -> {
    nodeCount : int,
    arcs : flow_arc vector,
    source : node_id,
    sink : node_id
  } -> st_cut_result

  (* `minCostFlow lim spec` solves exact integer min-cost flow via cost-scaling push-relabel.

     Requires `sum supply = 0` when `allowMaxFlow = false`, or routes maximum
     possible flow at minimum cost when `allowMaxFlow = true`.

     Equivalents: OR-Tools `SimpleMinCostFlow::Solve` / `SolveMaxFlowWithMinCost`.

     Raises: `GraphError.GraphError` on invalid indices, mismatched vector lengths, negative capacities, or exceeded `lim`. *)
  val minCostFlow : GraphLimits.limits -> {
    nodeCount : int,
    arcs : mcf_arc vector,
    supply : IntInf.int vector,
    allowMaxFlow : bool
  } -> mcf_result

  (* `isFeasibleFlow spec` verifies exact capacity bounds and flow conservation at all non-terminal nodes.

     Raises: `GraphError.GraphError` on invalid indices or length mismatches. *)
  val isFeasibleFlow : {
    nodeCount : int,
    arcs : flow_arc vector,
    source : node_id,
    sink : node_id,
    arcFlows : IntInf.int vector
  } -> bool
end
