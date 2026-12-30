(* Exact arbitrary-precision integer-capacity directed flow networks: Dinic
   maximum flow, minimum s-t cut, edge-disjoint and vertex-disjoint paths, and
   exact edge/vertex connectivity without binary64 rounding loss.

   Area: Mathematics

   Equivalents: Magma V2.30 `Network`, `MaximumFlow`, `MinimumCut`,
   `EdgeDisjointPaths`, `VertexDisjointPaths`, `EdgeConnectivity`,
   `VertexConnectivity`, `Capacity`. *)
signature ALG_NETWORK =
sig
  (* ---- Types ---- *)

  (* 1-based vertex identifier in `1..n` matching Magma conventions. *)
  type vertex = int

  (* 0-based edge identifier in `0..edgeCount - 1`. *)
  type edge_id = int

  (* Directed network arc with exact non-negative `IntInf.int` capacity. *)
  type edge_spec = {
    src : vertex,          (* 1-based source vertex. *)
    dst : vertex,          (* 1-based destination vertex. *)
    capacity : IntInf.int  (* Exact non-negative integer capacity. *)
  }

  (* Immutable directed network with exact `IntInf.int` edge capacities. *)
  type t

  (* Result of exact integer maximum s-t flow computation. *)
  type flow_result = {
    source : vertex,               (* Flow source vertex `s`. *)
    sink : vertex,                 (* Flow sink vertex `t`. *)
    maxFlow : IntInf.int,          (* Exact maximum s-t flow value. *)
    edgeFlows : IntInf.int vector  (* Exact flow assigned to each edge `0..edgeCount - 1`. *)
  }

  (* Result of exact integer minimum s-t cut computation. *)
  type cut_result = {
    source : vertex,             (* Source vertex in `sourceSide`. *)
    sink : vertex,               (* Sink vertex in `sinkSide`. *)
    cutCapacity : IntInf.int,    (* Exact total capacity crossing from `sourceSide` to `sinkSide`. *)
    sourceSide : vertex list,    (* Sorted 1-based vertices on the source side. *)
    sinkSide : vertex list,      (* Sorted 1-based vertices on the sink side. *)
    cutEdges : edge_id list      (* Ascending edge indices crossing the minimum cut. *)
  }

  (* ---- Construction and inspection ---- *)

  (* `fromEdges (n, edges)` builds a directed exact-capacity flow network on vertices `1..n`.

     Raises: `MathError.Error` with `Domain` if `n < 0`, any endpoint is outside `1..n`, or any capacity is negative.

     Equivalents: Magma V2.30 `Network`. *)
  val fromEdges : int * edge_spec list -> t

  (* `order net` returns the number of vertices `n`.

     Equivalents: Magma V2.30 `NumberOfVertices`. *)
  val order : t -> int

  (* `edgeCount net` returns the number of directed arcs in `net`.

     Equivalents: Magma V2.30 `NumberOfEdges`. *)
  val edgeCount : t -> int

  (* `edgeInfo (net, e)` returns the endpoints and exact capacity of arc `e`.

     Raises: `MathError.Error` with `Domain` if `e` is out of range. *)
  val edgeInfo : t * edge_id -> edge_spec

  (* `capacity (net, e)` returns the exact `IntInf.int` capacity of arc `e`.

     Raises: `MathError.Error` with `Domain` if `e` is out of range.

     Equivalents: Magma V2.30 `Capacity`. *)
  val capacity : t * edge_id -> IntInf.int

  (* `toCsr net` projects the topology of `net` to a 0-based unweighted `GraphCsr.t` for structural queries. *)
  val toCsr : t -> GraphCsr.t

  (* ---- Exact integer flow, cut, disjoint paths, and connectivity ---- *)

  (* `maxFlow (net, s, dst)` computes exact `IntInf.int` maximum flow from `s` to `dst` via Dinic's algorithm.

     Raises: `MathError.Error` with `Domain` if `s` or `dst` is out of range or `s = dst`.

     Equivalents: Magma V2.30 `MaximumFlow`. *)
  val maxFlow : t * vertex * vertex -> flow_result

  (* `minCut (net, s, dst)` computes an exact minimum-capacity s-t cut separating `s` from `dst`.

     Satisfies strong duality `cutCapacity = maxFlow`.

     Raises: `MathError.Error` with `Domain` if `s` or `dst` is out of range or `s = dst`.

     Equivalents: Magma V2.30 `MinimumCut`. *)
  val minCut : t * vertex * vertex -> cut_result

  (* `edgeDisjointPaths (net, s, dst)` finds a maximum collection of edge-disjoint directed paths from `s` to `dst`.

     Raises: `MathError.Error` with `Domain` if `s` or `dst` is out of range or `s = dst`.

     Equivalents: Magma V2.30 `EdgeDisjointPaths`. *)
  val edgeDisjointPaths : t * vertex * vertex -> vertex list list

  (* `vertexDisjointPaths (net, s, dst)` finds a maximum collection of internally vertex-disjoint directed paths from `s` to `dst`.

     Raises: `MathError.Error` with `Domain` if `s` or `dst` is out of range or `s = dst`.

     Equivalents: Magma V2.30 `VertexDisjointPaths`. *)
  val vertexDisjointPaths : t * vertex * vertex -> vertex list list

  (* `edgeConnectivity net` computes the exact global directed edge connectivity (minimum s-t capacity cut over all pairs).

     Returns `0` when `order net < 2`.

     Equivalents: Magma V2.30 `EdgeConnectivity`. *)
  val edgeConnectivity : t -> IntInf.int

  (* `vertexConnectivity net` computes the exact vertex connectivity of `net` via vertex-splitting max-flow.

     Equivalents: Magma V2.30 `VertexConnectivity`. *)
  val vertexConnectivity : t -> int

  (* `isFeasibleFlow (net, s, dst, flows)` verifies capacity bounds `0 <= f_e <= c_e` and flow conservation at all vertices except `s` and `dst`.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` on invalid endpoints or vector length. *)
  val isFeasibleFlow : t * vertex * vertex * IntInf.int vector -> bool
end
