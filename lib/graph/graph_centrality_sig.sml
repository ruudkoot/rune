(* Degree, PageRank, HITS, eigenvector, Katz, exact Brandes, adaptive Kadabra
   betweenness, closeness, harmonic, eccentricity, and coreness centralities.

   Area: Mathematics, time, and finance *)
signature GRAPH_CENTRALITY =
sig
  (* Dense 0-based vertex identifier shared with `GraphCsr`. *)
  type node_id = GraphCsr.node_id

  (* Dense 0-based edge identifier shared with `GraphCsr`. *)
  type edge_id = GraphCsr.edge_id

  (* Edge direction filter for degree and weighted strength queries. *)
  datatype degree_mode =
      InDegree     (* Count or sum incoming visible edges (incident if undirected). *)
    | OutDegree    (* Count or sum outgoing visible edges (incident if undirected). *)
    | TotalDegree  (* Count or sum all incident visible edges. *)

  (* Configuration for PageRank power iteration (`pageRank`). *)
  type pagerank_options = {
    damping : real,                 (* Damping factor in `(0, 1)`, typically `0.85`. *)
    tol : real,                     (* L1 convergence residual tolerance, e.g. `1.0e~10`. *)
    maxIter : int,                  (* Maximum number of power iterations. *)
    teleport : real vector option,  (* Optional personalized teleport preference vector. *)
    weighted : bool                 (* Whether to weight transitions by edge weights. *)
  }

  (* Configuration for HITS and eigenvector centrality (`hits`, `eigenvectorCentrality`). *)
  type eigen_options = {
    tol : real,          (* Convergence residual tolerance. *)
    maxIter : int,       (* Maximum number of power iterations. *)
    seed : Word64.word   (* Deterministic PRNG seed for eigenvector initialization. *)
  }

  (* Configuration for Katz centrality (`katzCentrality`). *)
  type katz_options = {
    alpha : real,               (* Attenuation factor multiplying adjacency weights. *)
    beta : real vector option,  (* Optional exogenous centrality vector (defaults to 1.0). *)
    tol : real,                 (* Convergence tolerance. *)
    maxIter : int,              (* Maximum number of iterations. *)
    normalized : bool           (* Whether to L2-normalize the resulting centrality vector. *)
  }

  (* Configuration for adaptive Kadabra betweenness (`betweennessKadabra`). *)
  type kadabra_options = {
    epsilon : real,          (* Additive error bound `epsilon > 0.0`. *)
    delta : real,            (* Failure probability `0.0 < delta < 1.0`. *)
    seed : Word64.word,      (* Deterministic PRNG seed for vertex-pair sampling. *)
    normalized : bool,       (* Whether to normalize scores into `[0, 1]`. *)
    weighted : bool,         (* Whether to use positive edge weights via Dijkstra. *)
    maxSamples : int option  (* Optional hard cap on sampled vertex pairs. *)
  }

  (* Result returned by `hits`. *)
  type hits_result = {
    hubs : real vector,         (* L2-normalized hub score per vertex. *)
    authorities : real vector,  (* L2-normalized authority score per vertex. *)
    iterations : int,           (* Number of iterations performed. *)
    converged : bool            (* True iff convergence tolerance was reached. *)
  }

  (* Result returned by iterative centrality solvers (`pageRank`, `eigenvectorCentrality`, `katzCentrality`). *)
  type iterative_result = {
    scores : real vector,  (* Centrality score per vertex (`0.0` if filtered out). *)
    iterations : int,      (* Number of solver iterations executed. *)
    residual : real,       (* Final convergence residual norm. *)
    converged : bool       (* True iff the solver reached `tol`. *)
  }

  (* Exact node and edge betweenness centrality scores from `betweennessExact`. *)
  type betweenness_result = {
    nodes : real vector,  (* Betweenness score per vertex (`0.0` if filtered out). *)
    edges : real vector   (* Betweenness score per edge (`0.0` if filtered out). *)
  }

  (* Result returned by `betweennessKadabra`. *)
  type kadabra_result = {
    scores : real vector,  (* Estimated betweenness score per vertex. *)
    samples : int,         (* Total vertex pairs sampled before stopping. *)
    epsilon : real,        (* Target additive error bound used. *)
    delta : real           (* Target failure probability used. *)
  }

  (* Default PageRank options (`damping = 0.85`, `tol = 1.0e~10`, `maxIter = 200`). *)
  val defaultPagerank : pagerank_options

  (* Default eigen-centrality options (`tol = 1.0e~10`, `maxIter = 500`, `seed = 0w1`). *)
  val defaultEigen : eigen_options

  (* Default Katz options (`alpha = 0.1`, `tol = 1.0e~10`, `maxIter = 500`). *)
  val defaultKatz : katz_options

  (* Default Kadabra adaptive betweenness options (`epsilon = 0.05`, `delta = 0.05`). *)
  val defaultKadabra : kadabra_options

  (* `degree mode vw` returns the vertex degree vector according to `mode`.

     Example: `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Directed, nodeCount = 3, edges = [(0, 1), (0, 2)]} in Vector.sub (degree OutDegree (GraphCsr.fullView g), 0) = 2 end` *)
  val degree : degree_mode -> GraphCsr.view -> int vector

  (* `weightedStrength mode vw` sums incident visible edge weights per vertex according to `mode`.

     Example: `let val g = GraphCsr.fromEdges {direction = GraphCsr.Undirected, nodeCount = 2, edges = [{src = 0, dst = 1, weight = 3.5, directed = false}]} in Real.== (Vector.sub (weightedStrength TotalDegree (GraphCsr.fullView g), 0), 3.5) end` *)
  val weightedStrength : degree_mode -> GraphCsr.view -> real vector

  (* `pageRank opts vw` computes PageRank scores via CSR power iteration.

     Raises: `GraphError.GraphError` with `InvalidArgument` on invalid options, negative weights, or bad `teleport`.

     Example: `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Directed, nodeCount = 3, edges = [(0, 1), (1, 2), (2, 0)]} val r = pageRank defaultPagerank (GraphCsr.fullView g) in #converged r andalso Real.abs (Vector.sub (#scores r, 0) - 1.0 / 3.0) < 1.0e~9 end` *)
  val pageRank : pagerank_options -> GraphCsr.view -> iterative_result

  (* `hits opts vw` computes Kleinberg hub and authority vectors via CSR power iteration.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `tol <= 0.0`, `maxIter < 0`, or weights are negative.

     Example: `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Directed, nodeCount = 3, edges = [(0, 1), (0, 2)]} val r = hits defaultEigen (GraphCsr.fullView g) in #converged r andalso Vector.sub (#hubs r, 0) > Vector.sub (#hubs r, 1) end` *)
  val hits : eigen_options -> GraphCsr.view -> hits_result

  (* `eigenvectorCentrality opts vw` computes dominant eigenvector centrality via shifted CSR power iteration.

     Raises: `GraphError.GraphError` with `InvalidArgument` on invalid options or negative weights.

     Example: `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 3, edges = [(0, 1), (1, 2), (0, 2)]} val r = eigenvectorCentrality defaultEigen (GraphCsr.fullView g) in #converged r andalso Real.abs (Vector.sub (#scores r, 0) - Vector.sub (#scores r, 1)) < 1.0e~8 end` *)
  val eigenvectorCentrality : eigen_options -> GraphCsr.view -> iterative_result

  (* `katzCentrality opts vw` computes Katz centrality solving `(I - alpha * A^T) x = beta` over `GraphCsr.view`.

     Uses Jacobi-preconditioned CSR conjugate gradient for undirected diagonally dominant systems and fixed-point CSR iteration otherwise.

     Raises: `GraphError.GraphError` with `InvalidArgument` if options are invalid or the series diverges.

     Example: `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 3, edges = [(0, 1), (1, 2)]} val r = katzCentrality defaultKatz (GraphCsr.fullView g) in #converged r andalso Vector.sub (#scores r, 1) > Vector.sub (#scores r, 0) end` *)
  val katzCentrality : katz_options -> GraphCsr.view -> iterative_result

  (* `betweennessExact {normalized, weighted} vw` computes exact node and edge betweenness via Brandes' algorithm.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `weighted` is true and any visible weight is `<= 0.0`.

     Example: `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 3, edges = [(0, 1), (1, 2)]} val r = betweennessExact {normalized = false, weighted = false} (GraphCsr.fullView g) in Real.== (Vector.sub (#nodes r, 1), 1.0) andalso Real.== (Vector.sub (#nodes r, 0), 0.0) end` *)
  val betweennessExact : {normalized : bool, weighted : bool} -> GraphCsr.view -> betweenness_result

  (* `betweennessKadabra opts vw` estimates node betweenness via Kadabra adaptive bidirectional sampling.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `epsilon <= 0.0`, `delta` is outside `(0, 1)`, or weights are `<= 0.0`.

     Example: `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 5, edges = [(0, 1), (1, 2), (2, 3), (3, 4)]} val r = betweennessKadabra {epsilon = 0.05, delta = 0.05, seed = 0w7, normalized = true, weighted = false, maxSamples = SOME 200} (GraphCsr.fullView g) in Vector.sub (#scores r, 2) > Vector.sub (#scores r, 0) end` *)
  val betweennessKadabra : kadabra_options -> GraphCsr.view -> kadabra_result

  (* `closenessExact {harmonic, normalized, weighted} vw` computes exact closeness or harmonic centrality per vertex.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `weighted` is true and any visible weight is `< 0.0`.

     Example: `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 3, edges = [(0, 1), (1, 2)]} val v = closenessExact {harmonic = false, normalized = true, weighted = false} (GraphCsr.fullView g) in Real.== (Vector.sub (v, 1), 1.0) end` *)
  val closenessExact : {harmonic : bool, normalized : bool, weighted : bool} -> GraphCsr.view -> real vector

  (* `closenessPivot {pivots, seed, normalized, weighted} vw` estimates closeness centrality from `pivots` random sources.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `pivots <= 0` or any visible weight is `< 0.0`.

     Example: `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 1), (1, 2), (2, 3)]} val v = closenessPivot {pivots = 4, seed = 0w1, normalized = true, weighted = false} (GraphCsr.fullView g) in Vector.sub (v, 1) > Vector.sub (v, 0) end` *)
  val closenessPivot : {pivots : int, seed : Word64.word, normalized : bool, weighted : bool} -> GraphCsr.view -> real vector

  (* `harmonicCentrality {normalized, weighted} vw` computes exact harmonic closeness centrality per vertex.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `weighted` is true and any visible weight is `< 0.0`.

     Example: `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 3, edges = [(0, 1), (1, 2)]} val v = harmonicCentrality {normalized = true, weighted = false} (GraphCsr.fullView g) in Real.== (Vector.sub (v, 1), 1.0) end` *)
  val harmonicCentrality : {normalized : bool, weighted : bool} -> GraphCsr.view -> real vector

  (* `eccentricity {weighted} vw` computes per-vertex eccentricity (`Real.posInf` if disconnected from any active vertex).

     Raises: `GraphError.GraphError` with `InvalidArgument` if `weighted` is true and any visible weight is `< 0.0`.

     Example: `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 3, edges = [(0, 1), (1, 2)]} val v = eccentricity {weighted = false} (GraphCsr.fullView g) in Real.== (Vector.sub (v, 1), 1.0) andalso Real.== (Vector.sub (v, 0), 2.0) end` *)
  val eccentricity : {weighted : bool} -> GraphCsr.view -> real vector

  (* `coreness vw` computes the O(V + E) Batagelj-Zaversnik k-core index per vertex (`~1` if filtered out).

     Example: `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 1), (1, 2), (2, 0), (2, 3)]} val v = coreness (GraphCsr.fullView g) in Vector.sub (v, 0) = 2 andalso Vector.sub (v, 3) = 1 end` *)
  val coreness : GraphCsr.view -> int vector
end
