(* Bridges between `GraphCsr.view` graph projections and `SparseMat.f64` matrices
   for adjacency, combinatorial and normalized Laplacians, incidence, and
   Markov transition matrices, plus graph construction from sparse adjacency.

   External equivalents: NetworkX `to_scipy_sparse_array`, `laplacian_matrix`,
   `normalized_laplacian_matrix`, `incidence_matrix`, `from_scipy_sparse_array`,
   igraph `get_adjacency_sparse`.

   Area: Mathematics, time, and finance *)
signature GRAPH_SPARSE =
sig
  (* `adjacencyMatrix {weighted, transpose} vw` builds the `[n, n]` CSR adjacency matrix of `vw`.

     Undirected visible edges are symmetrized across `(u, v)` and `(v, u)`; directed
     edges emit `(u, v)` (or `(v, u)` when `transpose` is `true`). Parallel edges
     are summed.

     Raises: `GraphError.GraphError` with `InvalidArgument` if any visible edge has a non-finite weight. *)
  val adjacencyMatrix : {weighted : bool, transpose : bool} -> GraphCsr.view -> SparseMat.f64

  (* `laplacian {normalized, weighted} vw` builds the combinatorial (`D - A`) or normalized graph Laplacian.

     When `normalized` is `true`, delegates to `normalizedLaplacian {weighted} vw`.
     Self-loops cancel in `D - A`.

     Raises: `GraphError.GraphError` with `InvalidArgument` if any visible edge weight is negative or non-finite. *)
  val laplacian : {normalized : bool, weighted : bool} -> GraphCsr.view -> SparseMat.f64

  (* `normalizedLaplacian {weighted} vw` builds the symmetric normalized Laplacian `I - D^(-1/2) A D^(-1/2)`.

     Non-isolated vertices have diagonal `1.0` and off-diagonal entries `-w / sqrt(d_u * d_v)`;
     isolated vertices have zero rows (Chung convention).

     Raises: `GraphError.GraphError` with `InvalidArgument` if any visible edge weight is negative or non-finite. *)
  val normalizedLaplacian : {weighted : bool} -> GraphCsr.view -> SparseMat.f64

  (* `randomWalkLaplacian {weighted} vw` builds the random-walk Laplacian `I - D^(-1) A`.

     Non-isolated vertices have diagonal `1.0` and off-diagonal entries `-w / d_u`;
     isolated vertices have zero rows.

     Raises: `GraphError.GraphError` with `InvalidArgument` if any visible edge weight is negative or non-finite. *)
  val randomWalkLaplacian : {weighted : bool} -> GraphCsr.view -> SparseMat.f64

  (* `incidenceMatrix {weighted} vw` builds the `[n, m]` oriented node-by-edge incidence matrix of `vw`.

     Each visible non-loop edge `e` between `u` and `v` contributes `-s` at source `u`
     and `+s` at target `v` where `s = sqrt(w)` if `weighted` else `1.0`.

     Raises: `GraphError.GraphError` with `InvalidArgument` if any visible edge weight is negative or non-finite. *)
  val incidenceMatrix : {weighted : bool} -> GraphCsr.view -> SparseMat.f64

  (* `transitionMatrix {weighted} vw` builds the row-stochastic Markov transition matrix `D^(-1) A`.

     Vertices with zero outgoing weight have zero rows.

     Raises: `GraphError.GraphError` with `InvalidArgument` if any visible edge weight is negative or non-finite. *)
  val transitionMatrix : {weighted : bool} -> GraphCsr.view -> SparseMat.f64

  (* `fromSparseAdjacency {direction, tol} mat` constructs a `GraphCsr.t` from square sparse matrix `mat`.

     Entries with `|v| > tol` become weighted edges. For `GraphCsr.Undirected`,
     symmetric `(r, c)` / `(c, r)` pairs are deduplicated into one undirected edge.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `mat` is not square,
     `tol < 0.0`, or any stored entry is non-finite. *)
  val fromSparseAdjacency : {direction : GraphCsr.direction, tol : real} -> SparseMat.f64 -> GraphCsr.t
end
