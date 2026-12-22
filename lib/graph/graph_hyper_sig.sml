(* Hypergraph representation with clique, star, and Levi bipartite expansions.

   Area: Mathematics, time, and finance *)
signature GRAPH_HYPER =
sig
  (* Vertex identifier within a hypergraph. *)
  type node_id = int

  (* Hyperedge identifier within a hypergraph. *)
  type hyperedge_id = int

  (* Directionality mode for hyperedges. *)
  datatype direction =
      Undirected  (* Hyperedges are unordered vertex subsets. *)
    | Directed    (* Hyperedges map a source subset to a target subset. *)

  (* Vertex tag for `toStarGraph` and `toLeviBipartite` bipartite expansions. *)
  datatype ('n, 'e) star_node =
      HyperVertex of node_id * 'n       (* Original hypergraph vertex. *)
    | HyperDummy of hyperedge_id * 'e   (* Dummy hub vertex representing a hyperedge. *)

  (* Edge incidence role in `toLeviBipartite`. *)
  datatype levi_role =
      Incidence        (* Undirected vertex-hyperedge incidence. *)
    | SourceIncidence  (* Directed source vertex to hyperedge hub. *)
    | TargetIncidence  (* Directed hyperedge hub to target vertex. *)

  (* Immutable polymorphic hypergraph with node labels `'n` and hyperedge payloads `'e`. *)
  type ('n, 'e) t

  (* `empty dir` returns an empty hypergraph with directionality `dir`.

     Example: `nodeCount (empty Undirected) = 0 andalso hyperedgeCount (empty Undirected) = 0` *)
  val empty : direction -> ('n, 'e) t

  (* `fromHyperedges dir spec` constructs a hypergraph from node labels and 0-based hyperedges.

     Raises: `GraphError.GraphError` on out-of-range node indices or exceeded `GraphLimits`.

     Example: `hyperedgeCount (fromHyperedges Undirected {nodes = ["a", "b", "c"], hyperedges = [{sources = [0, 1, 2], targets = [], data = 1}]}) = 1` *)
  val fromHyperedges : direction -> {
    nodes : 'n list,
    hyperedges : {sources : int list, targets : int list, data : 'e} list
  } -> ('n, 'e) t

  (* `direction h` returns the hyperedge directionality mode of `h`. *)
  val direction : ('n, 'e) t -> direction

  (* `nodeCount h` returns the number of vertices in `h`. *)
  val nodeCount : ('n, 'e) t -> int

  (* `hyperedgeCount h` returns the number of hyperedges in `h`. *)
  val hyperedgeCount : ('n, 'e) t -> int

  (* `nodeLabel (h, u)` returns the label of vertex `u`.

     Raises: `GraphError.GraphError` with `InvalidNode` if `u` is out of range. *)
  val nodeLabel : ('n, 'e) t * node_id -> 'n

  (* `hyperedgeInfo (h, he)` returns the deduplicated sources, targets, and payload of `he`.

     Raises: `GraphError.GraphError` with `InvalidEdge` if `he` is out of range. *)
  val hyperedgeInfo : ('n, 'e) t * hyperedge_id -> {sources : node_id list, targets : node_id list, data : 'e}

  (* `addNode (h, lbl)` inserts a new vertex labeled `lbl`, returning `(h', newId)`. *)
  val addNode : ('n, 'e) t * 'n -> ('n, 'e) t * node_id

  (* `addHyperedge (h, spec)` inserts a hyperedge connecting `sources` and `targets`.

     Raises: `GraphError.GraphError` with `InvalidNode` if any endpoint vertex is absent. *)
  val addHyperedge : ('n, 'e) t * {sources : node_id list, targets : node_id list, data : 'e} -> ('n, 'e) t * hyperedge_id

  (* `incidentHyperedges (h, u)` returns all hyperedge identifiers containing vertex `u`.

     Raises: `GraphError.GraphError` with `InvalidNode` if `u` is absent. *)
  val incidentHyperedges : ('n, 'e) t * node_id -> hyperedge_id list

  (* `hyperedgeNodes (h, he)` returns all unique member vertices of hyperedge `he`.

     Raises: `GraphError.GraphError` with `InvalidEdge` if `he` is absent. *)
  val hyperedgeNodes : ('n, 'e) t * hyperedge_id -> node_id list

  (* `toCliqueGraph h` expands each hyperedge into a clique (or complete bipartite directed edges).

     Example: `Graph.edgeCount (toCliqueGraph (fromHyperedges Undirected {nodes = [0, 1, 2], hyperedges = [{sources = [0, 1, 2], targets = [], data = ()}]})) = 3` *)
  val toCliqueGraph : ('n, 'e) t -> ('n, hyperedge_id * 'e) Graph.t

  (* `toStarGraph h` expands each hyperedge into a dummy hub connected to its member vertices.

     Example: `Graph.nodeCount (toStarGraph (fromHyperedges Undirected {nodes = [0, 1, 2], hyperedges = [{sources = [0, 1, 2], targets = [], data = ()}]})) = 4` *)
  val toStarGraph : ('n, 'e) t -> (('n, 'e) star_node, unit) Graph.t

  (* `toLeviBipartite h` constructs the Levi bipartite incidence graph labeled with `levi_role`.

     Example: `Graph.edgeCount (toLeviBipartite (fromHyperedges Directed {nodes = [0, 1], hyperedges = [{sources = [0], targets = [1], data = ()}]})) = 2` *)
  val toLeviBipartite : ('n, 'e) t -> (('n, 'e) star_node, levi_role) Graph.t
end
