(* Shortest paths, all-pairs paths, k-shortest paths, iFub diameter, minimum
   spanning trees, arborescences, and 2-approximate Steiner trees.

   Area: Mathematics *)
signature GRAPH_PATH =
sig
  (* Dense 0-based vertex identifier shared with `GraphCsr`. *)
  type node_id = GraphCsr.node_id

  (* Dense 0-based edge identifier shared with `GraphCsr`. *)
  type edge_id = GraphCsr.edge_id

  (* A concrete path with its vertex sequence, edge sequence, and total weight. *)
  type path = {
    nodes : node_id list,  (* Ordered vertices along the path from source to target. *)
    edges : edge_id list,  (* Ordered edges connecting consecutive path vertices. *)
    cost : real            (* Total weight along `edges`. *)
  }

  (* Single-source shortest- or longest-path tree from a source vertex. *)
  type sssp_result = {
    source : node_id,                     (* Origin vertex of the search. *)
    dist : real vector,                   (* Distance per vertex (`Real.posInf` or `Real.negInf` if unreachable). *)
    parentEdge : edge_id option vector,   (* Incoming tree edge for each reachable non-source vertex. *)
    parentNode : node_id option vector    (* Predecessor vertex for each reachable non-source vertex. *)
  }

  (* Result of Bellman-Ford or SPFA: shortest-path tree or reachable negative cycle. *)
  datatype neg_cycle_result =
      ShortestPaths of sssp_result
    | NegativeCycle of {
        nodes : node_id list,  (* Cycle vertices starting and ending at the same vertex. *)
        edges : edge_id list,  (* Cycle edge identifiers in traversal order. *)
        cost : real            (* Strictly negative sum of edge weights around the cycle. *)
      }

  (* All-pairs shortest-path distance and next-hop tables. *)
  type apsp_result = {
    nodeCount : int,                   (* Vertex count `n` of the underlying CSR graph. *)
    dist : real vector,                (* Row-major `n * n` matrix of shortest-path distances. *)
    nextEdge : edge_id option vector,  (* Row-major `n * n` matrix of first edges along shortest paths. *)
    nextNode : node_id option vector   (* Row-major `n * n` matrix of next vertices along shortest paths. *)
  }

  (* Exact diameter, radius, and per-vertex eccentricities of a graph view. *)
  type diameter_result = {
    diameter : real,                        (* Maximum finite eccentricity, or `Real.posInf` if disconnected. *)
    radius : real,                          (* Minimum eccentricity among active vertices. *)
    eccentricity : real vector,             (* Per-vertex eccentricity (`0.0` if isolated/filtered). *)
    diameterPair : (node_id * node_id) option (* Witness antipodal vertex pair achieving `diameter`. *)
  }

  (* Minimum spanning forest or tree over an undirected graph projection. *)
  type mst_result = {
    edges : edge_id list,  (* Selected edge identifiers in the minimum spanning forest. *)
    totalWeight : real,    (* Sum of weights of selected edges. *)
    components : int       (* Number of connected components among visible vertices. *)
  }

  (* Minimum-weight directed spanning arborescence rooted at a vertex. *)
  type arborescence_result = {
    root : node_id,                     (* Root vertex of the spanning arborescence. *)
    edges : edge_id list,               (* Directed tree edges reaching every visible vertex. *)
    parentEdge : edge_id option vector, (* Incoming tree edge per vertex (`NONE` at `root`). *)
    totalWeight : real                  (* Sum of weights of edges in the arborescence. *)
  }

  (* 2-approximate Steiner tree connecting a specified set of terminal vertices. *)
  type steiner_result = {
    terminals : node_id list,  (* Required terminal vertices in ascending order. *)
    edges : edge_id list,      (* Tree edges spanning all terminals. *)
    nodes : node_id list,      (* All vertices (terminals and Steiner vertices) in the tree. *)
    totalWeight : real         (* Total weight of `edges`. *)
  }

  (* `extractPath (res, dst)` reconstructs the path to `dst` from `res`, or `NONE` if unreachable.

     Raises: `GraphError.GraphError` with `InvalidNode` if `dst` is out of range.

     Example: `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Directed, nodeCount = 3, edges = [(0, 1), (1, 2)]} in case extractPath (bfsSssp (GraphCsr.fullView g, 0), 2) of SOME p => #nodes p = [0, 1, 2] andalso #edges p = [0, 1] | NONE => false end` *)
  val extractPath : sssp_result * node_id -> path option

  (* `extractApspPath (apsp, src, dst)` reconstructs a shortest path from `src` to `dst` in `apsp`.

     Raises: `GraphError.GraphError` with `InvalidNode` if `src` or `dst` is out of range. *)
  val extractApspPath : apsp_result * node_id * node_id -> path option

  (* `apspDist (apsp, src, dst)` reads the shortest-path distance from `src` to `dst` in `apsp`.

     Raises: `GraphError.GraphError` with `InvalidNode` if `src` or `dst` is out of range. *)
  val apspDist : apsp_result * node_id * node_id -> real

  (* `bfsSssp (vw, src)` computes unweighted single-source shortest hop counts from `src`.

     Raises: `GraphError.GraphError` with `InvalidNode` if `src` is out of range or filtered out.

     Example: `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Directed, nodeCount = 3, edges = [(0, 1), (1, 2)]} in Real.== (Vector.sub (#dist (bfsSssp (GraphCsr.fullView g, 0)), 2), 2.0) end` *)
  val bfsSssp : GraphCsr.view * node_id -> sssp_result

  (* `dijkstra (vw, src)` computes single-source shortest paths from `src` using a 4-ary min-heap.

     Raises: `GraphError.GraphError` on invalid `src` or negative/non-finite edge weights.

     Example: `let val g = GraphCsr.fromEdges {direction = GraphCsr.Directed, nodeCount = 3, edges = [{src = 0, dst = 1, weight = 1.5, directed = true}, {src = 1, dst = 2, weight = 2.5, directed = true}]} in Real.== (Vector.sub (#dist (dijkstra (GraphCsr.fullView g, 0)), 2), 4.0) end` *)
  val dijkstra : GraphCsr.view * node_id -> sssp_result

  (* `dijkstraPath (vw, src, dst)` finds a single non-negative shortest path from `src` to `dst`.

     Raises: `GraphError.GraphError` on invalid endpoints or negative/non-finite edge weights. *)
  val dijkstraPath : GraphCsr.view * node_id * node_id -> path option

  (* `astar (vw, src, dst, h)` finds a shortest path from `src` to `dst` guided by heuristic `h`.

     Raises: `GraphError.GraphError` on invalid endpoints, negative weights, or non-finite `h` values.

     Example: `let val g = GraphCsr.fromEdges {direction = GraphCsr.Directed, nodeCount = 3, edges = [{src = 0, dst = 1, weight = 2.0, directed = true}, {src = 1, dst = 2, weight = 3.0, directed = true}]} in case astar (GraphCsr.fullView g, 0, 2, fn _ => 0.0) of SOME p => Real.== (#cost p, 5.0) | NONE => false end` *)
  val astar : GraphCsr.view * node_id * node_id * (node_id -> real) -> path option

  (* `bfs01 (vw, src)` computes shortest paths from `src` when every visible edge weight is `0.0` or `1.0`.

     Raises: `GraphError.GraphError` on invalid `src` or edge weights other than `0.0` and `1.0`.

     Example: `let val g = GraphCsr.fromEdges {direction = GraphCsr.Directed, nodeCount = 3, edges = [{src = 0, dst = 1, weight = 0.0, directed = true}, {src = 1, dst = 2, weight = 1.0, directed = true}]} in Real.== (Vector.sub (#dist (bfs01 (GraphCsr.fullView g, 0)), 2), 1.0) end` *)
  val bfs01 : GraphCsr.view * node_id -> sssp_result

  (* `dial maxW (vw, src)` computes shortest paths for integer edge weights in `0 .. maxW` using buckets.

     Raises: `GraphError.GraphError` on negative `maxW`, invalid `src`, or out-of-range/non-integer weights.

     Example: `let val g = GraphCsr.fromEdges {direction = GraphCsr.Directed, nodeCount = 3, edges = [{src = 0, dst = 1, weight = 2.0, directed = true}, {src = 1, dst = 2, weight = 3.0, directed = true}]} in Real.== (Vector.sub (#dist (dial 5 (GraphCsr.fullView g, 0)), 2), 5.0) end` *)
  val dial : int -> GraphCsr.view * node_id -> sssp_result

  (* `bellmanFord (vw, src)` computes shortest paths from `src` or returns a reachable `NegativeCycle`.

     Raises: `GraphError.GraphError` with `InvalidNode` if `src` is out of range or filtered out.

     Example: `let val g = GraphCsr.fromEdges {direction = GraphCsr.Directed, nodeCount = 2, edges = [{src = 0, dst = 1, weight = ~1.0, directed = true}, {src = 1, dst = 0, weight = ~1.0, directed = true}]} in case bellmanFord (GraphCsr.fullView g, 0) of NegativeCycle _ => true | ShortestPaths _ => false end` *)
  val bellmanFord : GraphCsr.view * node_id -> neg_cycle_result

  (* `spfa (vw, src)` computes shortest paths from `src` via queue-based SPFA or finds a `NegativeCycle`.

     Raises: `GraphError.GraphError` with `InvalidNode` if `src` is out of range or filtered out. *)
  val spfa : GraphCsr.view * node_id -> neg_cycle_result

  (* `dagShortestPaths (vw, src)` computes single-source shortest paths in a directed acyclic graph.

     Raises: `GraphError.GraphError` if `src` is invalid, `vw` has undirected edges, or `vw` is cyclic.

     Example: `let val g = GraphCsr.fromEdges {direction = GraphCsr.Directed, nodeCount = 3, edges = [{src = 0, dst = 1, weight = ~2.0, directed = true}, {src = 1, dst = 2, weight = 5.0, directed = true}]} in Real.== (Vector.sub (#dist (dagShortestPaths (GraphCsr.fullView g, 0)), 2), 3.0) end` *)
  val dagShortestPaths : GraphCsr.view * node_id -> sssp_result

  (* `dagLongestPaths (vw, src)` computes longest paths from `src` in a DAG (`Real.negInf` if unreachable).

     Raises: `GraphError.GraphError` if `src` is invalid, `vw` has undirected edges, or `vw` is cyclic.

     Example: `let val g = GraphCsr.fromEdges {direction = GraphCsr.Directed, nodeCount = 3, edges = [{src = 0, dst = 2, weight = 2.0, directed = true}, {src = 0, dst = 1, weight = 3.0, directed = true}, {src = 1, dst = 2, weight = 4.0, directed = true}]} in Real.== (Vector.sub (#dist (dagLongestPaths (GraphCsr.fullView g, 0)), 2), 7.0) end` *)
  val dagLongestPaths : GraphCsr.view * node_id -> sssp_result

  (* `johnsonApsp vw` computes all-pairs shortest paths via Bellman-Ford reweighting and Dijkstra.

     Raises: `GraphError.GraphError` with `NegativeCycle` if `vw` contains a negative-weight cycle.

     Example: `let val g = GraphCsr.fromEdges {direction = GraphCsr.Directed, nodeCount = 3, edges = [{src = 0, dst = 1, weight = 2.0, directed = true}, {src = 1, dst = 2, weight = ~1.0, directed = true}]} in Real.== (apspDist (johnsonApsp (GraphCsr.fullView g), 0, 2), 1.0) end` *)
  val johnsonApsp : GraphCsr.view -> apsp_result

  (* `floydWarshall vw` computes all-pairs shortest paths using Floyd-Warshall dynamic programming.

     Raises: `GraphError.GraphError` with `NegativeCycle` if `vw` contains a negative-weight cycle. *)
  val floydWarshall : GraphCsr.view -> apsp_result

  (* `yenKShortest (vw, src, dst, k)` returns up to `k` shortest loopless paths from `src` to `dst`.

     Raises: `GraphError.GraphError` on invalid endpoints, negative `k`, or negative edge weights.

     Example: `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Directed, nodeCount = 3, edges = [(0, 2), (0, 1), (1, 2)]} in length (yenKShortest (GraphCsr.fullView g, 0, 2, 2)) = 2 end` *)
  val yenKShortest : GraphCsr.view * node_id * node_id * int -> path list

  (* `ifubDiameter vw` computes the exact graph diameter and antipodal witness pair via iFub.

     Raises: `GraphError.GraphError` with `InvalidArgument` on negative edge weights.

     Example: `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 1), (1, 2), (2, 3)]} in Real.== (#diameter (ifubDiameter (GraphCsr.fullView g)), 3.0) end` *)
  val ifubDiameter : GraphCsr.view -> {diameter : real, pair : (node_id * node_id) option}

  (* `eccentricity (vw, u)` returns the maximum shortest-path distance from `u` to reachable vertices.

     Raises: `GraphError.GraphError` on invalid `u` or negative edge weights. *)
  val eccentricity : GraphCsr.view * node_id -> real

  (* `diameterAndRadius vw` computes exact diameter, radius, and per-vertex eccentricities.

     Raises: `GraphError.GraphError` with `InvalidArgument` on negative edge weights. *)
  val diameterAndRadius : GraphCsr.view -> diameter_result

  (* `mstKruskal vw` computes a minimum spanning forest of `vw` using Kruskal's algorithm.

     Raises: `GraphError.GraphError` with `InvalidArgument` on non-finite edge weights.

     Example: `let val g = GraphCsr.fromEdges {direction = GraphCsr.Undirected, nodeCount = 3, edges = [{src = 0, dst = 1, weight = 1.0, directed = false}, {src = 1, dst = 2, weight = 2.0, directed = false}, {src = 0, dst = 2, weight = 5.0, directed = false}]} in Real.== (#totalWeight (mstKruskal (GraphCsr.fullView g)), 3.0) end` *)
  val mstKruskal : GraphCsr.view -> mst_result

  (* `mstPrim vw` computes a minimum spanning forest of `vw` using Prim's algorithm with a 4-ary heap.

     Raises: `GraphError.GraphError` with `InvalidArgument` on non-finite edge weights. *)
  val mstPrim : GraphCsr.view -> mst_result

  (* `mstBoruvka vw` computes a minimum spanning forest of `vw` using Boruvka's algorithm.

     Raises: `GraphError.GraphError` with `InvalidArgument` on non-finite edge weights. *)
  val mstBoruvka : GraphCsr.view -> mst_result

  (* `edmondsArborescence (vw, root)` finds a minimum-weight spanning arborescence from `root`.

     Returns `NONE` if some visible vertex is unreachable from `root`.

     Raises: `GraphError.GraphError` on invalid `root` or non-finite edge weights.

     Example: `let val g = GraphCsr.fromEdges {direction = GraphCsr.Directed, nodeCount = 3, edges = [{src = 0, dst = 1, weight = 2.0, directed = true}, {src = 1, dst = 2, weight = 3.0, directed = true}, {src = 0, dst = 2, weight = 10.0, directed = true}]} in case edmondsArborescence (GraphCsr.fullView g, 0) of SOME r => Real.== (#totalWeight r, 5.0) | NONE => false end` *)
  val edmondsArborescence : GraphCsr.view * node_id -> arborescence_result option

  (* `steinerTree2Approx (vw, terminals)` computes a Kou-Markowsky-Berman 2-approximate Steiner tree.

     Returns `NONE` if `terminals` do not lie in a single connected component.

     Raises: `GraphError.GraphError` on invalid terminal vertices or negative/non-finite weights.

     Example: `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 1), (1, 2), (1, 3)]} in case steinerTree2Approx (GraphCsr.fullView g, [0, 2, 3]) of SOME s => Real.== (#totalWeight s, 3.0) | NONE => false end` *)
  val steinerTree2Approx : GraphCsr.view * node_id list -> steiner_result option

  (* `boundedDijkstra (vw, src, limit)` computes shortest paths from `src`, stopping beyond distance `limit`.

     Equivalents: Google OR-Tools v10.0 `ortools/graph/bounded_dijkstra.h` (`BoundedDijkstraWrapper`).

     Raises: `GraphError.GraphError` on invalid `src`, negative/NaN `limit`, or negative/non-finite edge weights. *)
  val boundedDijkstra : GraphCsr.view * node_id * real -> sssp_result

  (* `bidirDijkstra (vw, src, dst)` finds a shortest path from `src` to `dst` using bidirectional Dijkstra.

     Equivalents: Google OR-Tools v10.0 `ortools/graph/bidirectional_dijkstra.h` (`BidirectionalDijkstra`).

     Raises: `GraphError.GraphError` on invalid endpoints or negative/non-finite edge weights. *)
  val bidirDijkstra : GraphCsr.view * node_id * node_id -> path option

  (* `multiDijkstra (vw, sources)` computes shortest paths from multiple weighted `(node, initDist)` sources.

     The `#source` field records the first source with minimum initial distance (or `~1` if `sources` is empty).

     Equivalents: Google OR-Tools v10.0 `ortools/graph/bounded_dijkstra.h` (multi-source Dijkstra).

     Raises: `GraphError.GraphError` on invalid source nodes, non-finite initial distances, or negative/non-finite edge weights. *)
  val multiDijkstra : GraphCsr.view * (node_id * real) list -> sssp_result

  (* `dagConstrainedShortestPath spec` finds a minimum-cost DAG path whose resource sum stays within `maxResource`.

     Uses topological dynamic programming with Pareto-frontier dominance pruning.

     Equivalents: Google OR-Tools v10.0 `ortools/graph/dag_constrained_shortest_path.h` (`ConstrainedShortestPathsOnDagWrapper`).

     Raises: `GraphError.GraphError` on invalid nodes, length mismatches, non-finite weights/resources, undirected edges, or cycles (`NotDag`). *)
  val dagConstrainedShortestPath : {
    graph : GraphCsr.view,
    source : node_id,
    sink : node_id,
    resourceCost : real vector,
    maxResource : real
  } -> path option

  (* `dagConnectivity vw` precomputes O(1) transitive reachability queries on a DAG via bitset propagation.

     Every visible vertex is reachable from itself (`reachable (u, u) = true`); filtered-out vertices reach nothing.

     Equivalents: Google OR-Tools v10.0 `ortools/graph/dag_connectivity.h` (`ComputeReachability`).

     Raises: `GraphError.GraphError` if `vw` contains undirected edges (`InvalidArgument`) or a cycle (`NotDag`). *)
  val dagConnectivity : GraphCsr.view -> {
    reachable : node_id * node_id -> bool,
    reachableCount : node_id -> int
  }

  (* `eulerianPath vw` finds an Eulerian path or tour traversing every visible edge once via Hierholzer's algorithm.

     Supports both directed and undirected views; delegates to `GraphTraverse.eulerianTrail`.

     Equivalents: Google OR-Tools v10.0 `ortools/graph/eulerian_path.h` (`BuildEulerianPath`).

     Raises: `GraphError.GraphError` with `InvalidArgument` if visible directed and undirected edges are mixed. *)
  val eulerianPath : GraphCsr.view -> {nodes : node_id list, edges : edge_id list} option

  (* `eulerianTour vw` finds a closed Eulerian tour traversing every visible edge once via Hierholzer's algorithm.

     Supports both directed and undirected views; delegates to `GraphTraverse.eulerianCircuit`.

     Equivalents: Google OR-Tools v10.0 `ortools/graph/eulerian_path.h` (`BuildEulerianTour`).

     Raises: `GraphError.GraphError` with `InvalidArgument` if visible directed and undirected edges are mixed. *)
  val eulerianTour : GraphCsr.view -> {nodes : node_id list, edges : edge_id list} option
end
