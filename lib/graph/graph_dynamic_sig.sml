(* Temporal evolving graphs over time intervals and event streams with
   snapshots, time windows, and earliest-arrival temporal shortest paths.

   Area: Mathematics, time, and finance *)
signature GRAPH_DYNAMIC =
sig
  (* Vertex identifier within a temporal graph. *)
  type node_id = int

  (* Edge identifier within a temporal graph. *)
  type edge_id = int

  (* Inclusive temporal interval `[tStart, tEnd]` with `tStart <= tEnd`. *)
  type interval = {tStart : real, tEnd : real}

  (* Discrete timestamped mutation event in a dynamic graph stream. *)
  datatype ('n, 'e) event =
      AddNode of {time : real, id : node_id, data : 'n}
    | DelNode of {time : real, id : node_id}
    | AddEdge of {time : real, id : edge_id, src : node_id, dst : node_id, data : 'e, directed : bool}
    | DelEdge of {time : real, id : edge_id}
    | SetWeight of {time : real, id : edge_id, data : 'e}

  (* Immutable temporal graph with directionality mode, node labels `'n`, and edge payloads `'e`. *)
  type ('n, 'e) t

  (* `empty dir` returns an empty temporal graph with directionality `dir`.

     Example: `Graph.isEmpty (snapshotAt 0.0 (empty GraphCsr.Directed))` *)
  val empty : GraphCsr.direction -> ('n, 'e) t

  (* `fromIntervals dir spec` constructs a temporal graph from explicit node and edge intervals.

     Raises: `GraphError.GraphError` on invalid intervals (`tStart > tEnd` or `NaN`), bad ids, or direction mismatch.

     Example: `Graph.nodeCount (snapshotAt 2.0 (fromIntervals GraphCsr.Directed {nodes = [{id = 0, data = "a", intervals = [{tStart = 1.0, tEnd = 3.0}]}], edges = []})) = 1` *)
  val fromIntervals : GraphCsr.direction -> {
    nodes : {id : node_id, data : 'n, intervals : interval list} list,
    edges : {id : edge_id, src : node_id, dst : node_id, data : 'e, directed : bool, intervals : interval list} list
  } -> ('n, 'e) t

  (* `fromEvents (dir, evs)` compiles a timestamped event stream into a temporal graph.

     Events are ordered stably by `time`, preserving input order on equal timestamps.

     Raises: `GraphError.GraphError` on non-finite timestamps, negative ids, or direction mismatch. *)
  val fromEvents : GraphCsr.direction * ('n, 'e) event list -> ('n, 'e) t

  (* `applyEvents (evs, g)` returns a temporal graph incorporating additional events `evs` onto `g`.

     Raises: `GraphError.GraphError` on invalid timestamps, ids, or direction mismatch. *)
  val applyEvents : ('n, 'e) event list * ('n, 'e) t -> ('n, 'e) t

  (* `direction g` returns the directionality mode of `g`. *)
  val direction : ('n, 'e) t -> GraphCsr.direction

  (* `events g` returns the recorded event stream of `g` in canonical timestamp order. *)
  val events : ('n, 'e) t -> ('n, 'e) event list

  (* `timeBounds g` returns `SOME (minStart, maxEnd)` across finite spell endpoints, or `NONE` if empty. *)
  val timeBounds : ('n, 'e) t -> (real * real) option

  (* `snapshotAt t g` extracts the static `Graph.t` of vertices and edges active at instant `t`.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `t` is `NaN`. *)
  val snapshotAt : real -> ('n, 'e) t -> ('n, 'e) Graph.t

  (* `window (t0, t1) g` extracts the aggregated `Graph.t` active anywhere within `[t0, t1]`.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `t0 > t1` or either bound is `NaN`. *)
  val window : real * real -> ('n, 'e) t -> ('n, 'e) Graph.t

  (* `temporalShortestPath spec` finds an earliest-arrival path from `src` to `dst` in `[tStart, tEnd]`.

     Each hop in the returned list is `(nextNode, edgeId, departTime, arriveTime)`.

     Raises: `GraphError.GraphError` on missing endpoints, invalid time bounds, or negative/non-finite travel times. *)
  val temporalShortestPath : {
    graph : ('n, 'e) t,
    src : node_id,
    dst : node_id,
    tStart : real,
    tEnd : real,
    travelTime : 'e -> real
  } -> {
    arrivalTime : real,
    hops : (node_id * edge_id * real * real) list
  } option
end
