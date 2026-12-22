(* General rooted cluster, nesting, coarsening, and dendrogram hierarchies.

   Area: Mathematics, time, and finance *)
signature GRAPH_HIERARCHY =
sig
  (* Dense 0-based cluster identifier. *)
  type cluster_id = int

  (* Dense 0-based vertex identifier. *)
  type node_id = int

  (* One level of a bottom-up multilevel coarsening chain. *)
  type level = {fineToCoarse : int vector, coarseCount : int}

  (* One binary merge step in a hierarchical clustering dendrogram. *)
  type dendrogram_merge = {left : cluster_id, right : cluster_id, height : real}

  (* Immutable rooted cluster hierarchy over vertices `0 .. nodeCount h - 1`. *)
  type t

  (* `empty ()` returns an empty hierarchy with zero clusters and zero vertices.

     Example: `clusterCount (empty ()) = 0 andalso nodeCount (empty ()) = 0` *)
  val empty : unit -> t

  (* `flat n` returns a single-cluster hierarchy with root `0` containing vertices `0 .. n - 1`.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `n < 0`.

     Example: `clusterCount (flat 4) = 1 andalso length (leaves (flat 4, 0)) = 4` *)
  val flat : int -> t

  (* `fromParentArray spec` builds a hierarchy from parent links and vertex cluster assignments.

     Raises: `GraphError.GraphError` on invalid cluster counts, cycles, multiple roots, or bad indices. *)
  val fromParentArray : {
    clusterCount : int,
    clusterParents : cluster_id option vector,
    nodeClusters : cluster_id vector
  } -> t

  (* `fromTree spec` builds a hierarchy from a root, child adjacency function, and node mapping.

     Raises: `GraphError.GraphError` if unreachable clusters, cycles, or out-of-range ids occur. *)
  val fromTree : {
    root : cluster_id,
    children : cluster_id -> cluster_id list,
    nodeCluster : node_id -> cluster_id,
    clusterCount : int,
    nodeCount : int
  } -> t

  (* `fromCoarseningChain levels` constructs a cluster hierarchy from multilevel coarsening contractions.

     Raises: `GraphError.GraphError` if consecutive level sizes or coarse indices are inconsistent. *)
  val fromCoarseningChain : level list -> t

  (* `fromDendrogram {leafCount, merges}` converts a binary merge dendrogram into a hierarchy.

     Raises: `GraphError.GraphError` on invalid leaf counts, non-tree merges, or non-finite heights. *)
  val fromDendrogram : {leafCount : int, merges : dendrogram_merge list} -> t

  (* `clusterCount h` returns the number of clusters in `h`. *)
  val clusterCount : t -> int

  (* `nodeCount h` returns the number of vertices indexed by `h`. *)
  val nodeCount : t -> int

  (* `root h` returns the root cluster identifier of `h`.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `clusterCount h = 0`. *)
  val root : t -> cluster_id

  (* `parent (h, c)` returns `SOME p` for the parent cluster of `c`, or `NONE` if `c` is the root.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `c` is out of range. *)
  val parent : t * cluster_id -> cluster_id option

  (* `nodeCluster (h, u)` returns the immediate cluster containing vertex `u`.

     Raises: `GraphError.GraphError` with `InvalidNode` if `u` is out of range. *)
  val nodeCluster : t * node_id -> cluster_id

  (* `children (h, c)` returns the direct child clusters of `c`.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `c` is out of range. *)
  val children : t * cluster_id -> cluster_id list

  (* `directNodes (h, c)` returns vertices directly assigned to cluster `c` (excluding strict subclusters).

     Raises: `GraphError.GraphError` with `InvalidArgument` if `c` is out of range. *)
  val directNodes : t * cluster_id -> node_id list

  (* `depth (h, c)` returns the depth of cluster `c` from `root h` (`0` at the root).

     Raises: `GraphError.GraphError` with `InvalidArgument` if `c` is out of range. *)
  val depth : t * cluster_id -> int

  (* `clusterHeight (h, c)` returns the dendrogram merge height of `c` (`0.0` for leaf or flat clusters).

     Raises: `GraphError.GraphError` with `InvalidArgument` if `c` is out of range. *)
  val clusterHeight : t * cluster_id -> real

  (* `lca (h, c1, c2)` returns the lowest common ancestor cluster of `c1` and `c2` in O(log C) time.

     Raises: `GraphError.GraphError` with `InvalidArgument` if either cluster is out of range. *)
  val lca : t * cluster_id * cluster_id -> cluster_id

  (* `nodeLca (h, u, v)` returns the lowest common ancestor cluster of vertices `u` and `v`.

     Raises: `GraphError.GraphError` with `InvalidNode` if either vertex is out of range. *)
  val nodeLca : t * node_id * node_id -> cluster_id

  (* `leaves (h, c)` returns all vertices contained anywhere in the subtree rooted at `c`.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `c` is out of range. *)
  val leaves : t * cluster_id -> node_id list

  (* `inducedCut (h, c, csr)` returns all edge ids of `csr` crossing between `leaves (h, c)` and its complement.

     Raises: `GraphError.GraphError` on invalid cluster id or if `GraphCsr.nodeCount csr < nodeCount h`. *)
  val inducedCut : t * cluster_id * GraphCsr.t -> GraphCsr.edge_id list

  (* `coarseningLevels h` returns the bottom-up coarsening level chain for `h`. *)
  val coarseningLevels : t -> level list
end
