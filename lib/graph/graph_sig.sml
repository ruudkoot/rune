(* Ergonomic immutable polymorphic graphs (`Directed`, `Undirected`, `Mixed`)
   with parallel edges, self-loops, algebraic combinators, and CSR conversion.

   Area: Mathematics, time, and finance *)
signature GRAPH =
sig
  (* Edge directionality mode shared with `GraphCsr`. *)
  datatype direction = datatype GraphCsr.direction

  (* Edge payload tag for `cartesianProduct`. *)
  datatype ('e1, 'e2) product_edge =
      LeftEdge of 'e1   (* Edge inherited from the first factor graph. *)
    | RightEdge of 'e2  (* Edge inherited from the second factor graph. *)

  (* Vertex identifier within a `Graph.t`. *)
  type node_id = int

  (* Edge identifier within a `Graph.t`. *)
  type edge_id = int

  (* Immutable polymorphic graph with node labels `'n` and edge labels `'e`. *)
  type ('n, 'e) t

  (* `empty dir` returns an empty graph with directionality `dir` and default limits.

     Example: `isEmpty (empty Directed)` *)
  val empty : direction -> ('n, 'e) t

  (* `emptyWithLimits lim dir` returns an empty graph enforcing `lim`.

     Raises: `GraphError.GraphError` with `InvalidArgument` if any limit in `lim` is negative. *)
  val emptyWithLimits : GraphLimits.limits -> direction -> ('n, 'e) t

  (* `fromEdges dir spec` builds a graph from node labels and 0-based `(srcIdx, dstIdx, data)` edges.

     Raises: `GraphError.GraphError` on out-of-range node indices or limit overflow.

     Example: `nodeCount (fromEdges Undirected {nodes = ["a", "b"], edges = [(0, 1, 10)]}) = 2` *)
  val fromEdges : direction -> {nodes : 'n list, edges : (int * int * 'e) list} -> ('n, 'e) t

  (* `fromEdgesWithLimits lim dir spec` builds a graph from node labels and edges while enforcing `lim`.

     Raises: `GraphError.GraphError` on invalid node indices or exceeded limits. *)
  val fromEdgesWithLimits : GraphLimits.limits -> direction -> {
    nodes : 'n list,
    edges : (int * int * 'e) list
  } -> ('n, 'e) t

  (* `fromMixedEdges spec` builds a `Mixed` graph with per-edge directionality.

     Raises: `GraphError.GraphError` on invalid node indices or exceeded limits. *)
  val fromMixedEdges : {
    nodes : 'n list,
    edges : {src : int, dst : int, data : 'e, directed : bool} list
  } -> ('n, 'e) t

  (* `direction g` returns the directionality mode of `g`. *)
  val direction : ('n, 'e) t -> direction

  (* `limits g` returns the resource limits attached to `g`. *)
  val limits : ('n, 'e) t -> GraphLimits.limits

  (* `isEmpty g` is `true` iff `g` has zero vertices. *)
  val isEmpty : ('n, 'e) t -> bool

  (* `nodeCount g` returns the number of vertices in `g` in O(1) time. *)
  val nodeCount : ('n, 'e) t -> int

  (* `edgeCount g` returns the number of edges in `g` in O(1) time. *)
  val edgeCount : ('n, 'e) t -> int

  (* `hasNode (g, u)` is `true` iff vertex `u` is present in `g`. *)
  val hasNode : ('n, 'e) t * node_id -> bool

  (* `hasEdge (g, e)` is `true` iff edge `e` is present in `g`. *)
  val hasEdge : ('n, 'e) t * edge_id -> bool

  (* `nodeLabel (g, u)` returns the label of vertex `u`.

     Raises: `GraphError.GraphError` with `InvalidNode` if `u` is absent. *)
  val nodeLabel : ('n, 'e) t * node_id -> 'n

  (* `findNode (g, u)` returns `SOME label` if `u` exists in `g`, or `NONE`. *)
  val findNode : ('n, 'e) t * node_id -> 'n option

  (* `edgeInfo (g, e)` returns the endpoints, payload, and direction flag of `e`.

     Raises: `GraphError.GraphError` with `InvalidEdge` if `e` is absent. *)
  val edgeInfo : ('n, 'e) t * edge_id -> {src : node_id, dst : node_id, data : 'e, directed : bool}

  (* `findEdge (g, e)` returns `SOME info` if `e` exists in `g`, or `NONE`. *)
  val findEdge : ('n, 'e) t * edge_id -> {src : node_id, dst : node_id, data : 'e, directed : bool} option

  (* `edgeEndpoints (g, e)` returns `(src, dst)` for edge `e`.

     Raises: `GraphError.GraphError` with `InvalidEdge` if `e` is absent. *)
  val edgeEndpoints : ('n, 'e) t * edge_id -> node_id * node_id

  (* `edgeData (g, e)` returns the payload of edge `e`.

     Raises: `GraphError.GraphError` with `InvalidEdge` if `e` is absent. *)
  val edgeData : ('n, 'e) t * edge_id -> 'e

  (* `edgeDirected (g, e)` is `true` iff edge `e` is directed.

     Raises: `GraphError.GraphError` with `InvalidEdge` if `e` is absent. *)
  val edgeDirected : ('n, 'e) t * edge_id -> bool

  (* `addNode (g, lbl)` inserts a new vertex labeled `lbl`, returning `(g', newId)`.

     Raises: `GraphError.GraphError` with `LimitExceeded` if adding a node exceeds `maxNodes`. *)
  val addNode : ('n, 'e) t * 'n -> ('n, 'e) t * node_id

  (* `addNodeWithId (g, u, lbl)` inserts vertex `u` with label `lbl` at explicit non-negative id `u`.

     Raises: `GraphError.GraphError` if `u < 0`, `u` already exists, or `maxNodes` is exceeded. *)
  val addNodeWithId : ('n, 'e) t * node_id * 'n -> ('n, 'e) t

  (* `addEdge (g, {src, dst, data})` inserts an edge using `g`'s default directionality.

     Raises: `GraphError.GraphError` on missing endpoints or exceeded `maxEdges`. *)
  val addEdge : ('n, 'e) t * {src : node_id, dst : node_id, data : 'e} -> ('n, 'e) t * edge_id

  (* `addDirectedEdge (g, {src, dst, data})` inserts a directed edge into a `Directed` or `Mixed` graph.

     Raises: `GraphError.GraphError` if `g` is `Undirected`, endpoints are missing, or `maxEdges` is exceeded. *)
  val addDirectedEdge : ('n, 'e) t * {src : node_id, dst : node_id, data : 'e} -> ('n, 'e) t * edge_id

  (* `addUndirectedEdge (g, {src, dst, data})` inserts an undirected edge into an `Undirected` or `Mixed` graph.

     Raises: `GraphError.GraphError` if `g` is `Directed`, endpoints are missing, or `maxEdges` is exceeded. *)
  val addUndirectedEdge : ('n, 'e) t * {src : node_id, dst : node_id, data : 'e} -> ('n, 'e) t * edge_id

  (* `updateNode (g, u, f)` replaces the label of `u` with `f (nodeLabel (g, u))`.

     Raises: `GraphError.GraphError` with `InvalidNode` if `u` is absent. *)
  val updateNode : ('n, 'e) t * node_id * ('n -> 'n) -> ('n, 'e) t

  (* `updateEdge (g, e, f)` replaces the data of `e` with `f (edgeData (g, e))`.

     Raises: `GraphError.GraphError` with `InvalidEdge` if `e` is absent. *)
  val updateEdge : ('n, 'e) t * edge_id * ('e -> 'e) -> ('n, 'e) t

  (* `removeNode (g, u)` removes vertex `u` and all edges incident to it.

     Raises: `GraphError.GraphError` with `InvalidNode` if `u` is absent. *)
  val removeNode : ('n, 'e) t * node_id -> ('n, 'e) t

  (* `removeEdge (g, e)` removes edge `e`.

     Raises: `GraphError.GraphError` with `InvalidEdge` if `e` is absent. *)
  val removeEdge : ('n, 'e) t * edge_id -> ('n, 'e) t

  (* `contractEdge (g, e, merge)` contracts `e = (u, v)` into `u` with label `merge (lu, lv)`.

     Drops edges strictly between `u` and `v` and redirects all other edges of `v` to `u`.

     Raises: `GraphError.GraphError` with `InvalidEdge` if `e` is absent. *)
  val contractEdge : ('n, 'e) t * edge_id * ('n * 'n -> 'n) -> ('n, 'e) t

  (* `nodes g` returns all `(node_id, label)` pairs in ascending `node_id` order. *)
  val nodes : ('n, 'e) t -> (node_id * 'n) list

  (* `nodeIds g` returns all active vertex identifiers in ascending order. *)
  val nodeIds : ('n, 'e) t -> node_id list

  (* `edges g` returns all `(edge_id, info)` pairs in ascending `edge_id` order. *)
  val edges : ('n, 'e) t -> (edge_id * {src : node_id, dst : node_id, data : 'e, directed : bool}) list

  (* `edgeIds g` returns all active edge identifiers in ascending order. *)
  val edgeIds : ('n, 'e) t -> edge_id list

  (* `outEdges (g, u)` returns `(edge_id, neighbor, data)` for all outgoing edges from `u`.

     Raises: `GraphError.GraphError` with `InvalidNode` if `u` is absent. *)
  val outEdges : ('n, 'e) t * node_id -> (edge_id * node_id * 'e) list

  (* `inEdges (g, u)` returns `(edge_id, neighbor, data)` for all incoming edges to `u`.

     Raises: `GraphError.GraphError` with `InvalidNode` if `u` is absent. *)
  val inEdges : ('n, 'e) t * node_id -> (edge_id * node_id * 'e) list

  (* `neighbors (g, u)` returns adjacent destination vertex identifiers along outgoing edges of `u`.

     Raises: `GraphError.GraphError` with `InvalidNode` if `u` is absent. *)
  val neighbors : ('n, 'e) t * node_id -> node_id list

  (* `outDegree (g, u)` returns the number of outgoing (or incident, if undirected) edges at `u`.

     Raises: `GraphError.GraphError` with `InvalidNode` if `u` is absent. *)
  val outDegree : ('n, 'e) t * node_id -> int

  (* `inDegree (g, u)` returns the number of incoming (or incident, if undirected) edges at `u`.

     Raises: `GraphError.GraphError` with `InvalidNode` if `u` is absent. *)
  val inDegree : ('n, 'e) t * node_id -> int

  (* `degree (g, u)` returns the total incidence count at `u` (`outDegree` for undirected, sum for directed).

     Raises: `GraphError.GraphError` with `InvalidNode` if `u` is absent. *)
  val degree : ('n, 'e) t * node_id -> int

  (* `mapNodes f g` transforms every vertex label via `f (u, lbl)`. *)
  val mapNodes : (node_id * 'n -> 'n2) -> ('n, 'e) t -> ('n2, 'e) t

  (* `mapEdges f g` transforms every edge payload via `f (e, data)`. *)
  val mapEdges : (edge_id * 'e -> 'e2) -> ('n, 'e) t -> ('n, 'e2) t

  (* `filterNodes p g` keeps vertices satisfying `p (u, lbl)` and edges between kept vertices. *)
  val filterNodes : (node_id * 'n -> bool) -> ('n, 'e) t -> ('n, 'e) t

  (* `filterEdges p g` keeps all vertices and the edges satisfying `p (e, info)`. *)
  val filterEdges : (edge_id * {src : node_id, dst : node_id, data : 'e, directed : bool} -> bool) -> ('n, 'e) t -> ('n, 'e) t

  (* `foldNodes f init g` folds `f (u, lbl, acc)` in ascending `node_id` order. *)
  val foldNodes : (node_id * 'n * 'a -> 'a) -> 'a -> ('n, 'e) t -> 'a

  (* `foldEdges f init g` folds `f (e, info, acc)` in ascending `edge_id` order. *)
  val foldEdges : (edge_id * {src : node_id, dst : node_id, data : 'e, directed : bool} * 'a -> 'a) -> 'a -> ('n, 'e) t -> 'a

  (* `reverse g` reverses the orientation of every directed edge in `g`. *)
  val reverse : ('n, 'e) t -> ('n, 'e) t

  (* `toUndirected g` converts `g` to an `Undirected` graph preserving all vertices and edges. *)
  val toUndirected : ('n, 'e) t -> ('n, 'e) t

  (* `subgraph (g, us)` returns the induced subgraph on the listed vertices `us`.

     Raises: `GraphError.GraphError` with `InvalidNode` if any vertex in `us` is absent. *)
  val subgraph : ('n, 'e) t * node_id list -> ('n, 'e) t

  (* `complement defaultData g` returns the simple complement graph on the same vertices.

     Example: `edgeCount (complement () (fromEdges Undirected {nodes = [0, 1, 2], edges = [(0, 1, ())]})) = 2` *)
  val complement : 'e -> ('n, 'e) t -> ('n, 'e) t

  (* `lineGraph g` builds the line graph whose vertices correspond to edges of `g` and edges to shared incidences.

     Example: `nodeCount (lineGraph (fromEdges Directed {nodes = [0, 1, 2], edges = [(0, 1, "a"), (1, 2, "b")]})) = 2` *)
  val lineGraph : ('n, 'e) t -> (edge_id * 'e, node_id) t

  (* `cartesianProduct (g1, g2)` computes the Cartesian product `g1 x g2`.

     Example: `nodeCount (cartesianProduct (fromEdges Undirected {nodes = [0, 1], edges = [(0, 1, ())]}, fromEdges Undirected {nodes = [0, 1, 2], edges = [(0, 1, ()), (1, 2, ())]})) = 6` *)
  val cartesianProduct : ('n1, 'e1) t * ('n2, 'e2) t -> ('n1 * 'n2, ('e1, 'e2) product_edge) t

  (* `toCsr weightFn g` compacts `g` into a dense `GraphCsr.t` using `weightFn` for edge weights. *)
  val toCsr : ('e -> real) -> ('n, 'e) t -> GraphCsr.t

  (* `toCsrWithMap weightFn g` compacts `g` to `GraphCsr.t` and returns the node-id bijection. *)
  val toCsrWithMap : ('e -> real) -> ('n, 'e) t -> {
    csr : GraphCsr.t,
    nodeToDense : node_id -> GraphCsr.node_id,
    denseToNode : node_id vector
  }

  (* `fromCsr csr` converts a `GraphCsr.t` into an immutable `Graph.t` with node ids and edge weights.

     Example: `nodeCount (fromCsr (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Directed, nodeCount = 3, edges = [(0, 1)]})) = 3` *)
  val fromCsr : GraphCsr.t -> (int, real) t
end
