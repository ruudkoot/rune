(* Discrete differential geometry over `lib/sparse`: cotangent Laplace-Beltrami
   operator, discrete Gaussian/mean/principal curvatures, Crane et al. Heat Method
   geodesics, graph Dijkstra geodesics, Laplace-Beltrami spectral eigenmodes, and
   Dirichlet harmonic scalar fields.

   Area: Graphics *)
signature MESH_DIFF_GEOM =
sig
  (* ---- Types ---- *)

  (* Discrete cotangent stiffness matrix `L` and lumped Voronoi/mixed mass vector `M`. *)
  type laplacian_system = {
    stiffness : SparseMat.f64,
    massDiag : RealVector.vector
  }

  (* Per-vertex discrete curvature tensors and Voronoi areas. *)
  type curvature_result = {
    gaussian : RealVector.vector,
    mean : RealVector.vector,
    kMin : RealVector.vector,
    kMax : RealVector.vector,
    dirMin : Geom3d.vec3 vector,
    dirMax : Geom3d.vec3 vector,
    vertexArea : RealVector.vector
  }

  (* Pre-factored Crane et al. (2013) Heat Method geodesic solver handle. *)
  type heat_solver

  (* Shortest-path edge geodesic result between two vertices. *)
  type geodesic_path = {
    vertices : int vector,
    length : real
  }

  (* ---- Operators and curvature ---- *)

  (* `cotangentLaplacian m` assembles the symmetric positive-semidefinite cotangent stiffness matrix `L` and mixed Voronoi vertex areas `M`. *)
  val cotangentLaplacian : Mesh.t -> laplacian_system

  (* `curvature m` computes per-vertex Gaussian curvature (angle defect), mean curvature, and principal curvatures/directions. *)
  val curvature : Mesh.t -> curvature_result

  (* `totalGaussianCurvature m` returns the discrete Gauss-Bonnet integral `sum_i K_i * A_i` (equals `2 * pi * chi` on closed surfaces). *)
  val totalGaussianCurvature : Mesh.t -> real

  (* ---- Geodesic distances and paths ---- *)

  (* `prepareHeatSolver {timeFactor} m` builds and pre-validates the Heat Method solver with time step `t = timeFactor * meanEdgeLength^2`. *)
  val prepareHeatSolver : {timeFactor : real} -> Mesh.t -> heat_solver

  (* `heatDistances (solver, sourceVertices)` computes smooth geodesic distances from `sourceVertices` to every vertex in `O(n)` per solve. *)
  val heatDistances : heat_solver * int list -> RealVector.vector

  (* `dijkstraDistances (m, sourceVertices)` computes exact edge-graph shortest-path distances from `sourceVertices` via `lib/graph`. *)
  val dijkstraDistances : Mesh.t * int list -> RealVector.vector

  (* `dijkstraPath (m, src, dst)` computes the shortest edge-graph path between `src` and `dst`, or `NONE` if disconnected. *)
  val dijkstraPath : Mesh.t * int * int -> geodesic_path option

  (* ---- Spectral modes and harmonic fields ---- *)

  (* `spectralModes {k, tol, maxIter, seed} m` computes the `k` smallest nontrivial Laplace-Beltrami eigenpairs via `SparseEigen.lobpcg`. *)
  val spectralModes : {
    k : int,
    tol : real,
    maxIter : int,
    seed : Word64.word
  } -> Mesh.t -> {
    eigenvalues : real vector,
    eigenfunctions : RealVector.vector vector,
    converged : bool
  }

  (* `harmonicField {constraints} m` solves `L * u = 0` subject to Dirichlet vertex constraints `(vertexIdx, value)`. *)
  val harmonicField : {constraints : (int * real) list} -> Mesh.t -> RealVector.vector
end
