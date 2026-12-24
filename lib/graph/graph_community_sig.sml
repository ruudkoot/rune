(* Community detection, spectral clustering, k-core/k-truss, triangles,
   structural cohesion, link prediction, and multilevel coarsening.

   Area: Mathematics, time, and finance *)
signature GRAPH_COMMUNITY =
sig
  (* Dense 0-based vertex identifier shared with `GraphCsr`. *)
  type node_id = GraphCsr.node_id

  (* Dense 0-based edge identifier shared with `GraphCsr`. *)
  type edge_id = GraphCsr.edge_id

  (* Configuration for Louvain modularity optimization (`louvain`). *)
  type community_options = {
    resolution : real,  (* Modularity resolution parameter `gamma > 0.0`, default `1.0`. *)
    maxLevels : int,    (* Maximum number of coarsening aggregation levels. *)
    maxIter : int,      (* Maximum local-moving sweeps per level. *)
    seed : Word64.word, (* Deterministic PRNG seed for vertex visit order. *)
    weighted : bool     (* Whether to weight modularity by edge weights. *)
  }

  (* Configuration for Leiden community detection (`leiden`). *)
  type leiden_options = {
    resolution : real,  (* Modularity resolution parameter `gamma > 0.0`, default `1.0`. *)
    theta : real,       (* Refinement randomness parameter `theta > 0.0`, default `0.01`. *)
    maxLevels : int,    (* Maximum number of coarsening aggregation levels. *)
    maxIter : int,      (* Maximum local-moving sweeps per level. *)
    seed : Word64.word, (* Deterministic PRNG seed for vertex order and refinement sampling. *)
    weighted : bool     (* Whether to weight modularity by edge weights. *)
  }

  (* Vertex community partition with modularity score and coarsening hierarchy. *)
  type partition_result = {
    communityOf : int vector,           (* Community index `0 .. count - 1` per node (`~1` if filtered). *)
    communities : node_id list vector,  (* Sorted vertex lists per community. *)
    count : int,                        (* Number of non-empty communities. *)
    modularity : real,                  (* Newman-Girvan modularity `Q` of the partition. *)
    hierarchy : GraphHierarchy.t        (* Multilevel cluster hierarchy of the communities. *)
  }

  (* Similarity metric for pairwise link prediction (`linkPrediction`). *)
  datatype link_metric =
      CommonNeighbors         (* Number of shared undirected neighbors `|N(u) intersect N(v)|`. *)
    | Jaccard                 (* Jaccard coefficient `|N(u) intersect N(v)| / |N(u) union N(v)|`. *)
    | AdamicAdar              (* Sum of `1 / ln(deg(w))` over shared neighbors `w`. *)
    | ResourceAllocation      (* Sum of `1 / deg(w)` over shared neighbors `w`. *)
    | PreferentialAttachment  (* Product of degrees `deg(u) * deg(v)`. *)
    | SimRank of {decay : real, maxIter : int, tol : real} (* Structural SimRank similarity. *)

  (* Matching or relaxation strategy for multilevel graph coarsening (`coarsen`). *)
  datatype coarsen_strategy =
      HeavyEdgeMatching   (* Match each vertex with its heaviest unmatched neighbor. *)
    | WalshawHu           (* Size-balanced heavy-edge matching (Walshaw / Yifan Hu). *)
    | AlgebraicDistance of {rounds : int, omega : real, seed : Word64.word} (* Relaxation coupling matching. *)

  (* Configuration for multilevel graph coarsening (`coarsen`). *)
  type coarsen_options = {
    strategy : coarsen_strategy,  (* Matching or relaxation coarsening strategy. *)
    targetNodes : int,            (* Stop coarsening once coarse graph reaches `<= targetNodes`. *)
    maxLevels : int,              (* Maximum number of coarsening levels to produce. *)
    minRatio : real,              (* Stop if `coarseCount / fineCount > minRatio` (in `(0, 1]`). *)
    weighted : bool               (* Whether to propagate and sum edge weights across levels. *)
  }

  (* Default Louvain options (`resolution = 1.0`, `maxLevels = 32`, `maxIter = 50`). *)
  val defaultCommunity : community_options

  (* Default Leiden options (`resolution = 1.0`, `theta = 0.01`, `maxLevels = 32`). *)
  val defaultLeiden : leiden_options

  (* Default multilevel coarsening options (`HeavyEdgeMatching`, `targetNodes = 50`). *)
  val defaultCoarsen : coarsen_options

  (* `louvain opts vw` detects communities via Blondel et al.'s multilevel Louvain modularity optimization.

     Raises: `GraphError.GraphError` with `InvalidArgument` on invalid options or negative weights.

     Example: `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 6, edges = [(0, 1), (1, 2), (0, 2), (3, 4), (4, 5), (3, 5), (2, 3)]} val r = louvain defaultCommunity (GraphCsr.fullView g) in #count r = 2 andalso Vector.sub (#communityOf r, 0) = Vector.sub (#communityOf r, 1) andalso Vector.sub (#communityOf r, 0) <> Vector.sub (#communityOf r, 3) end` *)
  val louvain : community_options -> GraphCsr.view -> partition_result

  (* `leiden opts vw` detects strictly connected communities via Traag-Waltman-van Eck Leiden refinement.

     Raises: `GraphError.GraphError` with `InvalidArgument` on invalid options or negative weights.

     Example: `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 6, edges = [(0, 1), (1, 2), (0, 2), (3, 4), (4, 5), (3, 5), (2, 3)]} val r = leiden defaultLeiden (GraphCsr.fullView g) in #count r = 2 andalso #modularity r > 0.3 end` *)
  val leiden : leiden_options -> GraphCsr.view -> partition_result

  (* `labelPropagation opts vw` detects communities via asynchronous randomized label propagation.

     Raises: `GraphError.GraphError` with `InvalidArgument` on negative `maxIter` or negative weights.

     Example: `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 1), (2, 3)]} val r = labelPropagation {maxIter = 20, seed = 0w1, weighted = false} (GraphCsr.fullView g) in #count r = 2 end` *)
  val labelPropagation : {maxIter : int, seed : Word64.word, weighted : bool} -> GraphCsr.view -> partition_result

  (* `girvanNewman {k, weighted} vw` computes hierarchical community splits by iteratively removing maximum-betweenness edges.

     Raises: `GraphError.GraphError` with `InvalidArgument` on invalid `k` or non-positive weights when `weighted` is true.

     Example: `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 6, edges = [(0, 1), (1, 2), (0, 2), (3, 4), (4, 5), (3, 5), (2, 3)]} val r = girvanNewman {k = SOME 2, weighted = false} (GraphCsr.fullView g) in #count (#best r) = 2 end` *)
  val girvanNewman : {k : int option, weighted : bool} -> GraphCsr.view -> {
    best : partition_result,
    dendrogram : GraphHierarchy.t,
    levels : {count : int, modularity : real, communityOf : int vector} list
  }

  (* `spectralBipartition opts vw` partitions `vw` into two communities via the Laplacian Fiedler vector and `SparseEigen.eigsh`.

     Raises: `GraphError.GraphError` with `InvalidArgument` on invalid options or negative weights.

     Example: `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 6, edges = [(0, 1), (1, 2), (0, 2), (3, 4), (4, 5), (3, 5), (2, 3)]} val r = spectralBipartition {normalized = true, tol = 1.0e~10, maxIter = 500, seed = 0w1, weighted = false} (GraphCsr.fullView g) in #count r = 2 andalso Vector.sub (#communityOf r, 0) <> Vector.sub (#communityOf r, 3) end` *)
  val spectralBipartition : {
    normalized : bool,
    tol : real,
    maxIter : int,
    seed : Word64.word,
    weighted : bool
  } -> GraphCsr.view -> partition_result

  (* `spectralKWay opts vw` partitions `vw` into `k` communities via Laplacian eigenvectors and k-means clustering.

     Raises: `GraphError.GraphError` with `InvalidArgument` on `k <= 0`, invalid tolerances, or negative weights.

     Example: `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 6, edges = [(0, 1), (1, 2), (0, 2), (3, 4), (4, 5), (3, 5)]} val r = spectralKWay {k = 2, normalized = true, tol = 1.0e~10, maxIter = 500, seed = 0w1, weighted = false} (GraphCsr.fullView g) in #count r = 2 andalso Vector.sub (#communityOf r, 0) = Vector.sub (#communityOf r, 1) andalso Vector.sub (#communityOf r, 0) <> Vector.sub (#communityOf r, 3) end` *)
  val spectralKWay : {
    k : int,
    normalized : bool,
    tol : real,
    maxIter : int,
    seed : Word64.word,
    weighted : bool
  } -> GraphCsr.view -> partition_result

  (* `kCore vw` computes the O(V + E) Batagelj-Zaversnik core decomposition and shell lists.

     Example: `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 1), (1, 2), (2, 0), (2, 3)]} val r = kCore (GraphCsr.fullView g) in #maxCore r = 2 andalso Vector.sub (#coreness r, 3) = 1 end` *)
  val kCore : GraphCsr.view -> {
    coreness : int vector,
    maxCore : int,
    shells : node_id list vector
  }

  (* `kTruss vw` computes the trussness number for every simple edge and vertex (`0` for loops or filtered edges).

     Example: `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 1), (1, 2), (2, 0), (0, 3), (1, 3), (2, 3)]} val r = kTruss (GraphCsr.fullView g) in #maxTruss r = 4 andalso Vector.sub (#edgeTruss r, 0) = 4 end` *)
  val kTruss : GraphCsr.view -> {
    edgeTruss : int vector,
    nodeTruss : int vector,
    maxTruss : int
  }

  (* `triangles vw` counts total and per-vertex triangles using Chiba-Nishizeki orientation.

     Example: `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 3, edges = [(0, 1), (1, 2), (2, 0)]} val r = triangles (GraphCsr.fullView g) in #total r = 1 andalso Vector.sub (#perNode r, 0) = 1 end` *)
  val triangles : GraphCsr.view -> {total : int, perNode : int vector}

  (* `clusteringCoeff vw` computes local clustering coefficients, average local clustering, and global transitivity.

     Example: `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 3, edges = [(0, 1), (1, 2), (2, 0)]} val r = clusteringCoeff (GraphCsr.fullView g) in Real.== (#transitivity r, 1.0) andalso Real.== (#average r, 1.0) end` *)
  val clusteringCoeff : GraphCsr.view -> {
    localCoeff : real vector,
    average : real,
    transitivity : real
  }

  (* `assortativity {weighted} vw` computes Newman's degree assortativity correlation coefficient across visible edges.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `weighted` is true and any visible weight is `< 0.0`.

     Example: `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 1), (0, 2), (0, 3)]} in assortativity {weighted = false} (GraphCsr.fullView g) <= 0.0 end` *)
  val assortativity : {weighted : bool} -> GraphCsr.view -> real

  (* `reciprocity vw` computes the fraction of directed non-loop edges whose reverse directed edge also exists.

     Example: `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Directed, nodeCount = 2, edges = [(0, 1), (1, 0)]} in Real.== (reciprocity (GraphCsr.fullView g), 1.0) end` *)
  val reciprocity : GraphCsr.view -> real

  (* `richClub vw` computes the rich-club coefficient `(k, phi(k))` for each degree threshold `k` with `N_{>k} >= 2`.

     Example: `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 5, edges = [(0, 1), (1, 2), (2, 0), (0, 3), (1, 3), (2, 3), (3, 4)]} in case richClub (GraphCsr.fullView g) of [(1, phi)] => Real.== (phi, 1.0) | _ => false end` *)
  val richClub : GraphCsr.view -> (int * real) list

  (* `modularity {resolution, weighted} (vw, communityOf)` computes modularity `Q` for the vertex partition `communityOf`.

     Raises: `GraphError.GraphError` with `InvalidArgument` on length mismatch, negative resolution, or negative weights.

     Example: `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 1), (2, 3)]} in Real.== (modularity {resolution = 1.0, weighted = false} (GraphCsr.fullView g, Vector.fromList [0, 0, 1, 1]), 0.5) end` *)
  val modularity : {resolution : real, weighted : bool} -> GraphCsr.view * int vector -> real

  (* `nmi (a, b)` computes Normalized Mutual Information in `[0, 1]` between two clusterings (`~1` entries ignored).

     Raises: `GraphError.GraphError` with `InvalidArgument` if `Vector.length a <> Vector.length b`.

     Example: `Real.== (nmi (Vector.fromList [0, 0, 1, 1], Vector.fromList [2, 2, 5, 5]), 1.0)` *)
  val nmi : int vector * int vector -> real

  (* `ari (a, b)` computes the Hubert-Arabie Adjusted Rand Index between two clusterings (`~1` entries ignored).

     Raises: `GraphError.GraphError` with `InvalidArgument` if `Vector.length a <> Vector.length b`.

     Example: `Real.== (ari (Vector.fromList [0, 0, 1, 1], Vector.fromList [1, 1, 0, 0]), 1.0)` *)
  val ari : int vector * int vector -> real

  (* `linkPrediction metric (vw, pairs)` evaluates similarity scores for each queried vertex pair `(u, v)`.

     Raises: `GraphError.GraphError` with `InvalidNode` on out-of-range pairs or `InvalidArgument` on invalid `SimRank` options.

     Example: `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 3, edges = [(0, 1), (1, 2)]} in case linkPrediction CommonNeighbors (GraphCsr.fullView g, [(0, 2)]) of [x] => Real.== (x, 1.0) | _ => false end` *)
  val linkPrediction : link_metric -> GraphCsr.view * (node_id * node_id) list -> real list

  (* `coarsen opts vw` constructs a multilevel coarsening hierarchy and sequence of CSR graphs from finest to coarsest.

     Raises: `GraphError.GraphError` with `InvalidArgument` on invalid options or negative edge weights.

     Example: `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 6, edges = [(0, 1), (1, 2), (2, 3), (3, 4), (4, 5)]} val (h, levels) = coarsen {strategy = HeavyEdgeMatching, targetNodes = 2, maxLevels = 5, minRatio = 0.9, weighted = false} (GraphCsr.fullView g) in length levels >= 2 andalso GraphHierarchy.nodeCount h = 6 end` *)
  val coarsen : coarsen_options -> GraphCsr.view -> GraphHierarchy.t * GraphCsr.t list
end
