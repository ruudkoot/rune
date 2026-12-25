(* Spectral community detection algorithms (`spectralBipartition`, `spectralKWay`)
   for `lib/graph` over `GraphSparse.laplacian` and `SparseEigen.eigsh`.

   Area: Mathematics, time, and finance

   Equivalents: scikit-learn `SpectralClustering`; NetworkX `fiedler_vector`;
   igraph `community_leading_eigenvector`. *)
signature GRAPH_COMMUNITY_SPECTRAL =
sig
  (* Dense 0-based vertex identifier shared with `GraphCsr`. *)
  type node_id = GraphCsr.node_id

  (* Vertex community partition with modularity score and coarsening hierarchy. *)
  type partition_result = GraphCommunity.partition_result

  (* `spectralBipartition opts vw` partitions `vw` into two communities via the Laplacian Fiedler vector and sweep cut.

     Computes the Fiedler vector of `GraphSparse.laplacian` using `SparseEigen.eigsh`.

     Raises: `GraphError.GraphError` with `InvalidArgument` on invalid options or negative weights.

     Example: `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 6, edges = [(0, 1), (1, 2), (0, 2), (3, 4), (4, 5), (3, 5), (2, 3)]} val r = spectralBipartition {normalized = true, tol = 1.0e~10, maxIter = 500, seed = 0w1, weighted = false} (GraphCsr.fullView g) in #count r = 2 andalso Vector.sub (#communityOf r, 0) <> Vector.sub (#communityOf r, 3) end` *)
  val spectralBipartition : {
    normalized : bool,
    tol : real,
    maxIter : int,
    seed : Word64.word,
    weighted : bool
  } -> GraphCsr.view -> partition_result

  (* `spectralKWay opts vw` partitions `vw` into `k` communities via Laplacian eigenvectors and k-means++ clustering.

     Computes the smallest eigenvectors of `GraphSparse.laplacian` using `SparseEigen.eigsh`.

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
end
