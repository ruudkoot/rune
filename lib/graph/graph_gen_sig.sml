(* Classic, tree/DAG/planar, and huge-network random graph generators
   producing compact `GraphCsr.t` topologies via deterministic `Random.gen`.

   Area: Mathematics, time, and finance *)
signature GRAPH_GEN =
sig
  (* Platonic solid polyhedron skeletons. *)
  datatype platonic_solid =
      Tetrahedron   (* 4 vertices, 6 edges, 3-regular (`K4`). *)
    | Cube          (* 8 vertices, 12 edges, 3-regular (`Q3`). *)
    | Octahedron    (* 6 vertices, 12 edges, 4-regular. *)
    | Dodecahedron  (* 20 vertices, 30 edges, 3-regular. *)
    | Icosahedron   (* 12 vertices, 30 edges, 5-regular. *)

  (* ---- Classic deterministic graphs ---- *)

  (* `complete (dir, n)` builds the complete graph `K_n`.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `n < 0`.

     Example: `GraphCsr.edgeCount (complete (GraphCsr.Undirected, 5)) = 10` *)
  val complete : GraphCsr.direction * int -> GraphCsr.t

  (* `cycle (dir, n)` builds the cycle graph `C_n`.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `n < 0`.

     Example: `GraphCsr.edgeCount (cycle (GraphCsr.Undirected, 6)) = 6` *)
  val cycle : GraphCsr.direction * int -> GraphCsr.t

  (* `path (dir, n)` builds the path graph `P_n` on `n` vertices.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `n < 0`.

     Example: `GraphCsr.edgeCount (path (GraphCsr.Undirected, 5)) = 4` *)
  val path : GraphCsr.direction * int -> GraphCsr.t

  (* `wheel (dir, n)` builds the wheel graph `W_n` with hub `0` and `n - 1` rim vertices.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `n < 0`.

     Example: `GraphCsr.edgeCount (wheel (GraphCsr.Undirected, 5)) = 8` *)
  val wheel : GraphCsr.direction * int -> GraphCsr.t

  (* `star (dir, n)` builds the star graph on `n` vertices centered at vertex `0`.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `n < 0`.

     Example: `GraphCsr.edgeCount (star (GraphCsr.Undirected, 5)) = 4` *)
  val star : GraphCsr.direction * int -> GraphCsr.t

  (* `completeBipartite (dir, n1, n2)` builds `K_{n1,n2}`.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `n1 < 0` or `n2 < 0`.

     Example: `GraphCsr.edgeCount (completeBipartite (GraphCsr.Undirected, 3, 4)) = 12` *)
  val completeBipartite : GraphCsr.direction * int * int -> GraphCsr.t

  (* `grid (dir, {rows, cols})` builds a 2D `rows x cols` grid graph.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `rows < 0` or `cols < 0`.

     Example: `GraphCsr.edgeCount (grid (GraphCsr.Undirected, {rows = 3, cols = 4})) = 17` *)
  val grid : GraphCsr.direction * {rows : int, cols : int} -> GraphCsr.t

  (* `torus (dir, {rows, cols})` builds a periodic 2D `rows x cols` torus graph.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `rows < 0` or `cols < 0`.

     Example: `GraphCsr.edgeCount (torus (GraphCsr.Undirected, {rows = 4, cols = 4})) = 32` *)
  val torus : GraphCsr.direction * {rows : int, cols : int} -> GraphCsr.t

  (* `hypercube (dir, d)` builds the `d`-dimensional hypercube `Q_d` with `2^d` vertices.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `d < 0` or `d > 20`.

     Example: `GraphCsr.nodeCount (hypercube (GraphCsr.Undirected, 3)) = 8 andalso GraphCsr.edgeCount (hypercube (GraphCsr.Undirected, 3)) = 12` *)
  val hypercube : GraphCsr.direction * int -> GraphCsr.t

  (* `petersen dir` builds the 10-vertex, 15-edge Petersen graph.

     Example: `GraphCsr.nodeCount (petersen GraphCsr.Undirected) = 10 andalso GraphCsr.edgeCount (petersen GraphCsr.Undirected) = 15` *)
  val petersen : GraphCsr.direction -> GraphCsr.t

  (* `platonic (dir, solid)` builds the graph skeleton of the named Platonic solid.

     Example: `GraphCsr.nodeCount (platonic (GraphCsr.Undirected, Dodecahedron)) = 20 andalso GraphCsr.edgeCount (platonic (GraphCsr.Undirected, Dodecahedron)) = 30` *)
  val platonic : GraphCsr.direction * platonic_solid -> GraphCsr.t

  (* ---- Trees, DAGs, series-parallel, and planar graphs ---- *)

  (* `randomTree (dir, n) rng` samples a uniformly random labeled tree via Prufer sequence in O(n) time.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `n < 0`.

     Example: `let val (g, _) = randomTree (GraphCsr.Undirected, 10) (Random.fromSeed 0w1) in GraphCsr.nodeCount g = 10 andalso GraphCsr.edgeCount g = 9 end` *)
  val randomTree : GraphCsr.direction * int -> Random.gen -> GraphCsr.t * Random.gen

  (* `randomDag opts rng` samples a random directed acyclic graph with `n` vertices and edge probability `edgeProb`.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `n < 0` or `edgeProb` is outside `[0, 1]`.

     Example: `let val (g, _) = randomDag {n = 12, edgeProb = 0.3, permute = true} (Random.fromSeed 0w2) in case GraphTraverse.topoSort (GraphCsr.fullView g) of GraphTraverse.TopoOrder ord => length ord = 12 | _ => false end` *)
  val randomDag : {n : int, edgeProb : real, permute : bool} -> Random.gen -> GraphCsr.t * Random.gen

  (* `seriesParallel (dir, n) rng` generates a random series-parallel graph with `n` vertices.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `n < 0`.

     Example: `let val (g, _) = seriesParallel (GraphCsr.Undirected, 12) (Random.fromSeed 0w3) in case GraphStruct.seriesParallel (GraphCsr.fullView g) of GraphStruct.SeriesParallel _ => true | _ => false end` *)
  val seriesParallel : GraphCsr.direction * int -> Random.gen -> GraphCsr.t * Random.gen

  (* `maximalPlanar (dir, n) rng` generates a maximal planar triangulation on `n` vertices with `3n - 6` edges (`n >= 3`).

     Raises: `GraphError.GraphError` with `InvalidArgument` if `n < 0`.

     Example: `let val (g, _) = maximalPlanar (GraphCsr.Undirected, 10) (Random.fromSeed 0w4) in GraphCsr.edgeCount g = 24 end` *)
  val maximalPlanar : GraphCsr.direction * int -> Random.gen -> GraphCsr.t * Random.gen

  (* ---- Random and huge-network models ---- *)

  (* `erdosRenyiGnp opts rng` generates an Erdos-Renyi `G(n, p)` graph in O(n + m) expected time via Batagelj-Brandes skip.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `n < 0` or `p` is outside `[0, 1]`.

     Example: `let val (g, _) = erdosRenyiGnp {direction = GraphCsr.Undirected, n = 50, p = 0.2, selfLoops = false} (Random.fromSeed 0w5) in GraphCsr.nodeCount g = 50 end` *)
  val erdosRenyiGnp : {
    direction : GraphCsr.direction,
    n : int,
    p : real,
    selfLoops : bool
  } -> Random.gen -> GraphCsr.t * Random.gen

  (* `erdosRenyiGnm opts rng` samples a uniform Erdos-Renyi `G(n, m)` graph with exact edge count `m`.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `n < 0`, `m < 0`, or `m` exceeds simple graph capacity.

     Example: `let val (g, _) = erdosRenyiGnm {direction = GraphCsr.Undirected, n = 20, m = 45, selfLoops = false} (Random.fromSeed 0w6) in GraphCsr.edgeCount g = 45 end` *)
  val erdosRenyiGnm : {
    direction : GraphCsr.direction,
    n : int,
    m : int,
    selfLoops : bool
  } -> Random.gen -> GraphCsr.t * Random.gen

  (* `wattsStrogatz opts rng` generates a small-world graph on `n` nodes with ring degree `k` and rewiring probability `beta`.

     Raises: `GraphError.GraphError` with `InvalidArgument` on invalid `n`, odd/out-of-range `k`, or `beta` outside `[0, 1]`.

     Example: `let val (g, _) = wattsStrogatz {direction = GraphCsr.Undirected, n = 20, k = 4, beta = 0.2} (Random.fromSeed 0w7) in GraphCsr.edgeCount g = 40 end` *)
  val wattsStrogatz : {
    direction : GraphCsr.direction,
    n : int,
    k : int,
    beta : real
  } -> Random.gen -> GraphCsr.t * Random.gen

  (* `barabasiAlbert opts rng` generates a scale-free preferential attachment graph on `n` nodes adding `m` edges per step.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `n < 0`, `m < 0`, or `m >= n` (when `n > 0`).

     Example: `let val (g, _) = barabasiAlbert {direction = GraphCsr.Undirected, n = 30, m = 2} (Random.fromSeed 0w8) in GraphCsr.nodeCount g = 30 end` *)
  val barabasiAlbert : {
    direction : GraphCsr.direction,
    n : int,
    m : int
  } -> Random.gen -> GraphCsr.t * Random.gen

  (* `sbm opts rng` generates a Stochastic Block Model graph for block `sizes` and inter-block edge probabilities `probs`.

     Raises: `GraphError.GraphError` with `InvalidArgument` on negative sizes, dimension mismatch, or invalid probabilities.

     Example: `let val p = Vector.fromList [Vector.fromList [0.8, 0.05], Vector.fromList [0.05, 0.8]] val (g, _) = sbm {direction = GraphCsr.Undirected, sizes = [10, 10], probs = p} (Random.fromSeed 0w9) in GraphCsr.nodeCount g = 20 end` *)
  val sbm : {
    direction : GraphCsr.direction,
    sizes : int list,
    probs : real vector vector
  } -> Random.gen -> GraphCsr.t * Random.gen

  (* `sbmWithTruth opts rng` generates an SBM graph together with its ground-truth block label vector.

     Raises: `GraphError.GraphError` with `InvalidArgument` on invalid block sizes or probability matrix. *)
  val sbmWithTruth : {
    direction : GraphCsr.direction,
    sizes : int list,
    probs : real vector vector
  } -> Random.gen -> {graph : GraphCsr.t, communities : int vector} * Random.gen

  (* `lfr opts rng` generates an LFR power-law community benchmark graph with mixing parameter `mu`.

     Raises: `GraphError.GraphError` with `InvalidArgument` on invalid parameter ranges.

     Example: `let val (g, _) = lfr {n = 40, tau1 = 2.5, tau2 = 1.5, mu = 0.2, avgDegree = 6.0, maxDegree = 12, minComm = 8, maxComm = 16} (Random.fromSeed 0w10) in GraphCsr.nodeCount g = 40 end` *)
  val lfr : {
    n : int,
    tau1 : real,
    tau2 : real,
    mu : real,
    avgDegree : real,
    maxDegree : int,
    minComm : int,
    maxComm : int
  } -> Random.gen -> GraphCsr.t * Random.gen

  (* `lfrWithTruth opts rng` generates an LFR benchmark graph together with its ground-truth community assignment.

     Raises: `GraphError.GraphError` with `InvalidArgument` on invalid parameter ranges. *)
  val lfrWithTruth : {
    n : int,
    tau1 : real,
    tau2 : real,
    mu : real,
    avgDegree : real,
    maxDegree : int,
    minComm : int,
    maxComm : int
  } -> Random.gen -> {graph : GraphCsr.t, communities : int vector} * Random.gen

  (* `chungLu opts rng` generates an expected-degree Chung-Lu random graph in O(n + m) time.

     Raises: `GraphError.GraphError` with `InvalidArgument` on negative or non-finite expected degrees.

     Example: `let val (g, _) = chungLu {direction = GraphCsr.Undirected, expectedDegrees = Vector.tabulate (20, fn _ => 4.0)} (Random.fromSeed 0w11) in GraphCsr.nodeCount g = 20 end` *)
  val chungLu : {
    direction : GraphCsr.direction,
    expectedDegrees : real vector
  } -> Random.gen -> GraphCsr.t * Random.gen

  (* `rgg opts rng` generates a 2D Random Geometric Graph in `[0, 1]^2` using a spatial grid hash in O(n + m) time.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `n < 0` or `radius < 0.0` or non-finite.

     Example: `let val (g, _) = rgg {n = 40, radius = 0.25, torus = false} (Random.fromSeed 0w12) in GraphCsr.nodeCount g = 40 end` *)
  val rgg : {
    n : int,
    radius : real,
    torus : bool
  } -> Random.gen -> GraphCsr.t * Random.gen

  (* `hyperbolic opts rng` generates a scale-free Hyperbolic Random Graph in the native disk model.

     Raises: `GraphError.GraphError` with `InvalidArgument` on invalid `n`, `avgDegree`, `gamma <= 2.0`, or `temp < 0.0`.

     Example: `let val (g, _) = hyperbolic {n = 40, avgDegree = 6.0, gamma = 2.5, temp = 0.0} (Random.fromSeed 0w13) in GraphCsr.nodeCount g = 40 end` *)
  val hyperbolic : {
    n : int,
    avgDegree : real,
    gamma : real,
    temp : real
  } -> Random.gen -> GraphCsr.t * Random.gen

  (* `kroneckerRmat opts rng` generates a Kronecker/R-MAT graph on `2^log2Nodes` vertices with `edgeCount` edges.

     Raises: `GraphError.GraphError` with `InvalidArgument` on invalid quadrant probabilities, `log2Nodes`, or `edgeCount`.

     Example: `let val (g, _) = kroneckerRmat {direction = GraphCsr.Directed, log2Nodes = 6, edgeCount = 200, a = 0.45, b = 0.2, c = 0.2, d = 0.15, scramble = true} (Random.fromSeed 0w14) in GraphCsr.nodeCount g = 64 andalso GraphCsr.edgeCount g = 200 end` *)
  val kroneckerRmat : {
    direction : GraphCsr.direction,
    log2Nodes : int,
    edgeCount : int,
    a : real,
    b : real,
    c : real,
    d : real,
    scramble : bool
  } -> Random.gen -> GraphCsr.t * Random.gen
end
