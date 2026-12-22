(* Compact CSR/CSC graph topology, dense property maps, and zero-copy views.

   Area: Mathematics, time, and finance *)
signature GRAPH_CSR =
sig
  (* Edge directionality mode for a graph topology. *)
  datatype direction =
      Directed    (* Every edge is directed from source to destination. *)
    | Undirected  (* Every edge is undirected between its two endpoints. *)
    | Mixed       (* Directed and undirected edges coexist per edge flag. *)

  (* Dense 0-based vertex identifier in `0 .. nodeCount g - 1`. *)
  type node_id = int

  (* Dense 0-based edge identifier in `0 .. edgeCount g - 1`. *)
  type edge_id = int

  (* An immutable compressed sparse row/column graph topology. *)
  type t

  (* A zero-copy filtered, reversed, or undirected projection over a `t`. *)
  type view

  (* A mutable dense array mapping each `node_id` to `'a`. *)
  type 'a node_map

  (* A mutable dense array mapping each `edge_id` to `'a`. *)
  type 'a edge_map

  (* `empty dir` returns an empty CSR graph with directionality `dir`.

     Example: `nodeCount (empty Directed) = 0 andalso edgeCount (empty Directed) = 0` *)
  val empty : direction -> t

  (* `fromEdges spec` builds a CSR graph using `GraphLimits.defaultLimits`.

     Raises: `GraphError.GraphError` on invalid indices, limits, weights, or direction flags.

     Example: `edgeCount (fromEdges {direction = Directed, nodeCount = 2, edges = [{src = 0, dst = 1, weight = 2.5, directed = true}]}) = 1` *)
  val fromEdges : {
    direction : direction,
    nodeCount : int,
    edges : {src : node_id, dst : node_id, weight : real, directed : bool} list
  } -> t

  (* `fromEdgesWithLimits lim spec` builds a CSR graph enforcing `lim`.

     Raises: `GraphError.GraphError` on invalid indices, limit overflow, non-finite weights, or inconsistent direction flags. *)
  val fromEdgesWithLimits : GraphLimits.limits -> {
    direction : direction,
    nodeCount : int,
    edges : {src : node_id, dst : node_id, weight : real, directed : bool} list
  } -> t

  (* `fromEdgesUnweighted spec` builds an unweighted CSR graph with implicit unit edge weights.

     Raises: `GraphError.GraphError` on invalid node counts or out-of-range endpoints.

     Example: `Real.== (edgeWeight (fromEdgesUnweighted {direction = Undirected, nodeCount = 2, edges = [(0, 1)]}, 0), 1.0)` *)
  val fromEdgesUnweighted : {
    direction : direction,
    nodeCount : int,
    edges : (node_id * node_id) list
  } -> t

  (* `fromCsr spec` validates and wraps pre-built contiguous CSR vectors.

     Raises: `GraphError.GraphError` if CSR pointers, endpoints, weights, or direction flags are malformed. *)
  val fromCsr : {
    direction : direction,
    nodeCount : int,
    outPtr : int vector,
    outDst : node_id vector,
    outEdge : edge_id vector,
    edgeSrc : node_id vector,
    edgeDst : node_id vector,
    edgeWeights : real vector option,
    edgeDirected : bool vector option
  } -> t

  (* `direction g` returns the directionality mode of `g`. *)
  val direction : t -> direction

  (* `nodeCount g` returns the number of vertices in `g`. *)
  val nodeCount : t -> int

  (* `edgeCount g` returns the number of edges in `g`. *)
  val edgeCount : t -> int

  (* `isMulti g` is `true` iff `g` contains parallel edges between the same endpoints. *)
  val isMulti : t -> bool

  (* `hasSelfLoops g` is `true` iff `g` contains at least one self-loop `(u, u)`. *)
  val hasSelfLoops : t -> bool

  (* `outDegree (g, u)` returns the outgoing (or incident, if undirected) degree of `u` in O(1) time.

     Raises: `GraphError.GraphError` with `InvalidNode` if `u` is out of range. *)
  val outDegree : t * node_id -> int

  (* `inDegree (g, u)` returns the incoming (or incident, if undirected) degree of `u`.

     Raises: `GraphError.GraphError` with `InvalidNode` if `u` is out of range. *)
  val inDegree : t * node_id -> int

  (* `outNeighbors (g, u)` returns an O(1) slice into `g`'s outgoing CSR adjacency vectors.

     Raises: `GraphError.GraphError` with `InvalidNode` if `u` is out of range. *)
  val outNeighbors : t * node_id -> {offsets : int * int, dst : node_id vector, edges : edge_id vector}

  (* `inNeighbors (g, u)` returns a slice into `g`'s incoming CSC adjacency vectors.

     Raises: `GraphError.GraphError` with `InvalidNode` if `u` is out of range. *)
  val inNeighbors : t * node_id -> {offsets : int * int, src : node_id vector, edges : edge_id vector}

  (* `outPtr g` returns the CSR row-offset vector of length `nodeCount g + 1`. *)
  val outPtr : t -> int vector

  (* `outDst g` returns the flat CSR neighbor destination vector. *)
  val outDst : t -> node_id vector

  (* `outEdge g` returns the flat CSR edge-identifier vector aligned with `outDst g`. *)
  val outEdge : t -> edge_id vector

  (* `edgeEndpoints (g, e)` returns the `(src, dst)` endpoints of edge `e`.

     Raises: `GraphError.GraphError` with `InvalidEdge` if `e` is out of range. *)
  val edgeEndpoints : t * edge_id -> node_id * node_id

  (* `edgeDirected (g, e)` is `true` iff edge `e` is directed.

     Raises: `GraphError.GraphError` with `InvalidEdge` if `e` is out of range. *)
  val edgeDirected : t * edge_id -> bool

  (* `edgeWeight (g, e)` returns the weight of edge `e`, or `1.0` when `g` is unweighted.

     Raises: `GraphError.GraphError` with `InvalidEdge` if `e` is out of range. *)
  val edgeWeight : t * edge_id -> real

  (* `hasWeights g` is `true` iff `g` stores explicit `real vector` edge weights. *)
  val hasWeights : t -> bool

  (* `weights g` returns the dense `edgeCount g`-element weight vector (materializing `1.0` if unweighted). *)
  val weights : t -> real vector

  (* `foldOut f init (g, u)` folds `f (nbr, e, acc)` over all outgoing edges from `u`.

     Raises: `GraphError.GraphError` with `InvalidNode` if `u` is out of range. *)
  val foldOut : (node_id * edge_id * 'a -> 'a) -> 'a -> t * node_id -> 'a

  (* `foldIn f init (g, u)` folds `f (nbr, e, acc)` over all incoming edges to `u`.

     Raises: `GraphError.GraphError` with `InvalidNode` if `u` is out of range. *)
  val foldIn : (node_id * edge_id * 'a -> 'a) -> 'a -> t * node_id -> 'a

  (* `nodeMap (g, init)` allocates a dense `nodeCount g`-element mutable node array filled with `init`. *)
  val nodeMap : t * 'a -> 'a node_map

  (* `nodeMapTabulate (g, f)` allocates a dense node array initialized with `f u` for `u = 0 .. nodeCount g - 1`. *)
  val nodeMapTabulate : t * (node_id -> 'a) -> 'a node_map

  (* `nodeMapFromVector (g, v)` copies `v` into a dense node map of length `nodeCount g`.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `Vector.length v <> nodeCount g`. *)
  val nodeMapFromVector : t * 'a vector -> 'a node_map

  (* `nodeMapSub (m, u)` reads entry `u` of `m`.

     Raises: `GraphError.GraphError` with `InvalidNode` if `u` is out of bounds. *)
  val nodeMapSub : 'a node_map * node_id -> 'a

  (* `nodeMapUpdate (m, u, x)` sets entry `u` of `m` to `x`.

     Raises: `GraphError.GraphError` with `InvalidNode` if `u` is out of bounds. *)
  val nodeMapUpdate : 'a node_map * node_id * 'a -> unit

  (* `nodeMapToVector m` snapshots `m` as an immutable vector. *)
  val nodeMapToVector : 'a node_map -> 'a vector

  (* `nodeMapLength m` returns the number of node slots in `m`. *)
  val nodeMapLength : 'a node_map -> int

  (* `edgeMap (g, init)` allocates a dense `edgeCount g`-element mutable edge array filled with `init`. *)
  val edgeMap : t * 'a -> 'a edge_map

  (* `edgeMapTabulate (g, f)` allocates a dense edge array initialized with `f e` for `e = 0 .. edgeCount g - 1`. *)
  val edgeMapTabulate : t * (edge_id -> 'a) -> 'a edge_map

  (* `edgeMapFromVector (g, v)` copies `v` into a dense edge map of length `edgeCount g`.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `Vector.length v <> edgeCount g`. *)
  val edgeMapFromVector : t * 'a vector -> 'a edge_map

  (* `edgeMapSub (m, e)` reads entry `e` of `m`.

     Raises: `GraphError.GraphError` with `InvalidEdge` if `e` is out of bounds. *)
  val edgeMapSub : 'a edge_map * edge_id -> 'a

  (* `edgeMapUpdate (m, e, x)` sets entry `e` of `m` to `x`.

     Raises: `GraphError.GraphError` with `InvalidEdge` if `e` is out of bounds. *)
  val edgeMapUpdate : 'a edge_map * edge_id * 'a -> unit

  (* `edgeMapToVector m` snapshots `m` as an immutable vector. *)
  val edgeMapToVector : 'a edge_map -> 'a vector

  (* `edgeMapLength m` returns the number of edge slots in `m`. *)
  val edgeMapLength : 'a edge_map -> int

  (* `fullView g` creates an unfiltered zero-copy view of `g`. *)
  val fullView : t -> view

  (* `reverseView v` flips the direction of directed edges in `v` in O(1) without copying. *)
  val reverseView : view -> view

  (* `undirectedView v` projects all edges in `v` as undirected in O(1) without copying. *)
  val undirectedView : view -> view

  (* `filterNodes pred v` restricts `v` to vertices satisfying `pred` without copying. *)
  val filterNodes : (node_id -> bool) -> view -> view

  (* `filterEdges pred v` restricts `v` to edges satisfying `pred` without copying. *)
  val filterEdges : (edge_id -> bool) -> view -> view

  (* `viewBase v` returns the underlying CSR graph of `v`. *)
  val viewBase : view -> t

  (* `viewDirection v` returns the effective directionality mode of `v`. *)
  val viewDirection : view -> direction

  (* `viewNodeCount v` returns the vertex bound of the underlying graph of `v`. *)
  val viewNodeCount : view -> int

  (* `viewEdgeCount v` returns the edge bound of the underlying graph of `v`. *)
  val viewEdgeCount : view -> int

  (* `viewHasNode (v, u)` is `true` iff `u` is in bounds and passes the node predicate of `v`. *)
  val viewHasNode : view * node_id -> bool

  (* `viewHasEdge (v, e)` is `true` iff `e` and both its endpoints pass the predicates of `v`. *)
  val viewHasEdge : view * edge_id -> bool

  (* `viewOutDegree (v, u)` returns the outgoing degree of `u` in `v` (`0` if filtered out).

     Raises: `GraphError.GraphError` with `InvalidNode` if `u` is out of underlying range. *)
  val viewOutDegree : view * node_id -> int

  (* `viewInDegree (v, u)` returns the incoming degree of `u` in `v` (`0` if filtered out).

     Raises: `GraphError.GraphError` with `InvalidNode` if `u` is out of underlying range. *)
  val viewInDegree : view * node_id -> int

  (* `viewFoldOut f init (v, u)` folds `f (nbr, e, acc)` over visible outgoing edges of `u` in `v`.

     Raises: `GraphError.GraphError` with `InvalidNode` if `u` is out of underlying range. *)
  val viewFoldOut : (node_id * edge_id * 'a -> 'a) -> 'a -> view * node_id -> 'a

  (* `viewFoldIn f init (v, u)` folds `f (nbr, e, acc)` over visible incoming edges of `u` in `v`.

     Raises: `GraphError.GraphError` with `InvalidNode` if `u` is out of underlying range. *)
  val viewFoldIn : (node_id * edge_id * 'a -> 'a) -> 'a -> view * node_id -> 'a

  (* `viewEdgeEndpoints (v, e)` returns the effective `(src, dst)` endpoints of `e` in `v`.

     Raises: `GraphError.GraphError` with `InvalidEdge` if `e` is out of underlying range. *)
  val viewEdgeEndpoints : view * edge_id -> node_id * node_id

  (* `viewEdgeDirected (v, e)` is `true` iff `e` is directed in `v`.

     Raises: `GraphError.GraphError` with `InvalidEdge` if `e` is out of underlying range. *)
  val viewEdgeDirected : view * edge_id -> bool

  (* `viewEdgeWeight (v, e)` returns the weight of `e` in `v`.

     Raises: `GraphError.GraphError` with `InvalidEdge` if `e` is out of underlying range. *)
  val viewEdgeWeight : view * edge_id -> real

  (* `materialize v` compacts the visible vertices and edges of `v` into a standalone CSR graph.

     Example: `nodeCount (materialize (filterNodes (fn u => u > 0) (fullView (fromEdgesUnweighted {direction = Directed, nodeCount = 3, edges = [(0, 1), (1, 2)]})))) = 2` *)
  val materialize : view -> t
end
