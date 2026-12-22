(* High-throughput mutable graph builder with dense free-lists and O(V + E) freeze.

   Area: Mathematics, time, and finance *)
signature GRAPH_BUILDER =
sig
  (* Vertex identifier within a `GraphBuilder.t`. *)
  type node_id = int

  (* Edge identifier within a `GraphBuilder.t`. *)
  type edge_id = int

  (* Mutable graph builder with node labels `'n` and edge payloads `'e`. *)
  type ('n, 'e) t

  (* `new dir` allocates an empty mutable graph builder with default resource limits.

     Example: `nodeCount (new GraphCsr.Directed) = 0` *)
  val new : GraphCsr.direction -> ('n, 'e) t

  (* `newWithLimits lim dir` allocates an empty mutable graph builder enforcing `lim`.

     Raises: `GraphError.GraphError` with `InvalidArgument` if any limit in `lim` is negative. *)
  val newWithLimits : GraphLimits.limits -> GraphCsr.direction -> ('n, 'e) t

  (* `direction b` returns the directionality mode of `b`. *)
  val direction : ('n, 'e) t -> GraphCsr.direction

  (* `limits b` returns the resource limits enforced by `b`. *)
  val limits : ('n, 'e) t -> GraphLimits.limits

  (* `nodeCount b` returns the current number of active vertices in `b` in O(1) time. *)
  val nodeCount : ('n, 'e) t -> int

  (* `edgeCount b` returns the current number of active edges in `b` in O(1) time. *)
  val edgeCount : ('n, 'e) t -> int

  (* `hasNode (b, u)` is `true` iff vertex `u` is currently active in `b`. *)
  val hasNode : ('n, 'e) t * node_id -> bool

  (* `hasEdge (b, e)` is `true` iff edge `e` is currently active in `b`. *)
  val hasEdge : ('n, 'e) t * edge_id -> bool

  (* `nodeLabel (b, u)` returns the label of active vertex `u`.

     Raises: `GraphError.GraphError` with `InvalidNode` if `u` is inactive or out of range. *)
  val nodeLabel : ('n, 'e) t * node_id -> 'n

  (* `edgeInfo (b, e)` returns the endpoints, payload, and direction flag of active edge `e`.

     Raises: `GraphError.GraphError` with `InvalidEdge` if `e` is inactive or out of range. *)
  val edgeInfo : ('n, 'e) t * edge_id -> {src : node_id, dst : node_id, data : 'e, directed : bool}

  (* `addNode (b, lbl)` inserts a vertex labeled `lbl` (reusing freed slots) and returns its id.

     Raises: `GraphError.GraphError` with `LimitExceeded` if `maxNodes` is exceeded.

     Example: `let val b = new GraphCsr.Undirected val u = addNode (b, "x") in nodeLabel (b, u) = "x" end` *)
  val addNode : ('n, 'e) t * 'n -> node_id

  (* `addNodes (b, lbls)` batch-inserts vertices for `lbls` and returns their assigned ids in order.

     Raises: `GraphError.GraphError` with `LimitExceeded` if `maxNodes` is exceeded. *)
  val addNodes : ('n, 'e) t * 'n list -> node_id list

  (* `addEdge (b, {src, dst, data})` inserts an edge using `b`'s default directionality.

     Raises: `GraphError.GraphError` on invalid endpoints or exceeded `maxEdges`. *)
  val addEdge : ('n, 'e) t * {src : node_id, dst : node_id, data : 'e} -> edge_id

  (* `addDirectedEdge (b, {src, dst, data})` inserts a directed edge into a `Directed` or `Mixed` builder.

     Raises: `GraphError.GraphError` if `b` is `Undirected`, endpoints are invalid, or `maxEdges` is exceeded. *)
  val addDirectedEdge : ('n, 'e) t * {src : node_id, dst : node_id, data : 'e} -> edge_id

  (* `addUndirectedEdge (b, {src, dst, data})` inserts an undirected edge into an `Undirected` or `Mixed` builder.

     Raises: `GraphError.GraphError` if `b` is `Directed`, endpoints are invalid, or `maxEdges` is exceeded. *)
  val addUndirectedEdge : ('n, 'e) t * {src : node_id, dst : node_id, data : 'e} -> edge_id

  (* `addEdges (b, specs)` batch-inserts edges using `b`'s default directionality and returns their ids.

     Raises: `GraphError.GraphError` on invalid endpoints or exceeded `maxEdges`. *)
  val addEdges : ('n, 'e) t * {src : node_id, dst : node_id, data : 'e} list -> edge_id list

  (* `removeNode (b, u)` removes vertex `u` and all incident edges, pushing freed slots onto free-lists.

     Raises: `GraphError.GraphError` with `InvalidNode` if `u` is inactive or out of range. *)
  val removeNode : ('n, 'e) t * node_id -> unit

  (* `removeEdge (b, e)` removes edge `e` in O(1) time and returns its slot to the free-list.

     Raises: `GraphError.GraphError` with `InvalidEdge` if `e` is inactive or out of range. *)
  val removeEdge : ('n, 'e) t * edge_id -> unit

  (* `contractEdge (b, e, merge)` contracts `e = (u, v)` into `u` with label `merge (lu, lv)`.

     Raises: `GraphError.GraphError` with `InvalidEdge` if `e` is inactive or out of range. *)
  val contractEdge : ('n, 'e) t * edge_id * ('n * 'n -> 'n) -> unit

  (* `compact b` renumbers active vertices and edges densely to `0 .. count - 1` and clears free-lists. *)
  val compact : ('n, 'e) t -> unit

  (* `clear b` removes all vertices and edges while keeping the builder ready for reuse. *)
  val clear : ('n, 'e) t -> unit

  (* `freeze b` snapshots `b` as an immutable `Graph.t` preserving active vertex ids. *)
  val freeze : ('n, 'e) t -> ('n, 'e) Graph.t

  (* `freezeCsr (b, weightFn)` compacts `b` directly into a `GraphCsr.t` in O(V + E) time.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `weightFn` returns a non-finite weight. *)
  val freezeCsr : ('n, 'e) t * ('e -> real) -> GraphCsr.t
end
