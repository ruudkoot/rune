# signature GRAPH_PATH

[Graph](../README.md) &rsaquo; Mathematics &rsaquo; **GRAPH_PATH**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 41 of 41 entries documented |
| Tests | not listed |
| Source | [lib/graph/graph\_path\_sig.sml](../../../../lib/graph/graph_path_sig.sml) |

## Synopsis

```sml
signature GRAPH_PATH
structure GraphPath :> GRAPH_PATH
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GraphPath`](../str/GraphPath.md) | Shortest paths, all-pairs paths, k-shortest paths, iFub diameter, minimum spanning trees, arborescences, and 2-approximate Steiner trees. | [lib/graph/graph\_path.sml](../../../../lib/graph/graph_path.sml) |

Shortest paths, all-pairs paths, k-shortest paths, iFub diameter, minimum
spanning trees, arborescences, and 2-approximate Steiner trees.

## Interface

<pre>
signature GRAPH_PATH =
sig
  type <a href="#type-node_id">node_id</a> = GraphCsr.node_id
  type <a href="#type-edge_id">edge_id</a> = GraphCsr.edge_id
  type <a href="#type-path">path</a> = {
    <a href="#fld-path.nodes">nodes</a> : node_id list,
    <a href="#fld-path.edges">edges</a> : edge_id list,
    <a href="#fld-path.cost">cost</a> : real
  }
  type <a href="#type-sssp_result">sssp_result</a> = {
    <a href="#fld-sssp_result.source">source</a> : node_id,
    <a href="#fld-sssp_result.dist">dist</a> : real vector,
    <a href="#fld-sssp_result.parentedge">parentEdge</a> : edge_id option vector,
    <a href="#fld-sssp_result.parentnode">parentNode</a> : node_id option vector
  }
  datatype <a href="#type-neg_cycle_result">neg_cycle_result</a> =
      <a href="#con-shortestpaths">ShortestPaths</a> of sssp_result
    | <a href="#con-negativecycle">NegativeCycle</a> of {
        <a href="#fld-negativecycle.nodes">nodes</a> : node_id list,
        <a href="#fld-negativecycle.edges">edges</a> : edge_id list,
        <a href="#fld-negativecycle.cost">cost</a> : real
      }
  type <a href="#type-apsp_result">apsp_result</a> = {
    <a href="#fld-apsp_result.nodecount">nodeCount</a> : int,
    <a href="#fld-apsp_result.dist">dist</a> : real vector,
    <a href="#fld-apsp_result.nextedge">nextEdge</a> : edge_id option vector,
    <a href="#fld-apsp_result.nextnode">nextNode</a> : node_id option vector
  }
  type <a href="#type-diameter_result">diameter_result</a> = {
    <a href="#fld-diameter_result.diameter">diameter</a> : real,
    <a href="#fld-diameter_result.radius">radius</a> : real,
    <a href="#fld-diameter_result.eccentricity">eccentricity</a> : real vector,
    <a href="#fld-diameter_result.diameterpair">diameterPair</a> : (node_id * node_id) option
  }
  type <a href="#type-mst_result">mst_result</a> = {
    <a href="#fld-mst_result.edges">edges</a> : edge_id list,
    <a href="#fld-mst_result.totalweight">totalWeight</a> : real,
    <a href="#fld-mst_result.components">components</a> : int
  }
  type <a href="#type-arborescence_result">arborescence_result</a> = {
    <a href="#fld-arborescence_result.root">root</a> : node_id,
    <a href="#fld-arborescence_result.edges">edges</a> : edge_id list,
    <a href="#fld-arborescence_result.parentedge">parentEdge</a> : edge_id option vector,
    <a href="#fld-arborescence_result.totalweight">totalWeight</a> : real
  }
  type <a href="#type-steiner_result">steiner_result</a> = {
    <a href="#fld-steiner_result.terminals">terminals</a> : node_id list,
    <a href="#fld-steiner_result.edges">edges</a> : edge_id list,
    <a href="#fld-steiner_result.nodes">nodes</a> : node_id list,
    <a href="#fld-steiner_result.totalweight">totalWeight</a> : real
  }
  val <a href="#val-extractpath">extractPath</a> : sssp_result * node_id -&gt; path option
  val <a href="#val-extractapsppath">extractApspPath</a> : apsp_result * node_id * node_id -&gt; path option
  val <a href="#val-apspdist">apspDist</a> : apsp_result * node_id * node_id -&gt; real
  val <a href="#val-bfssssp">bfsSssp</a> : GraphCsr.view * node_id -&gt; sssp_result
  val <a href="#val-dijkstra">dijkstra</a> : GraphCsr.view * node_id -&gt; sssp_result
  val <a href="#val-dijkstrapath">dijkstraPath</a> : GraphCsr.view * node_id * node_id -&gt; path option
  val <a href="#val-astar">astar</a> : GraphCsr.view * node_id * node_id * (node_id -&gt; real) -&gt; path option
  val <a href="#val-bfs01">bfs01</a> : GraphCsr.view * node_id -&gt; sssp_result
  val <a href="#val-dial">dial</a> : int -&gt; GraphCsr.view * node_id -&gt; sssp_result
  val <a href="#val-bellmanford">bellmanFord</a> : GraphCsr.view * node_id -&gt; neg_cycle_result
  val <a href="#val-spfa">spfa</a> : GraphCsr.view * node_id -&gt; neg_cycle_result
  val <a href="#val-dagshortestpaths">dagShortestPaths</a> : GraphCsr.view * node_id -&gt; sssp_result
  val <a href="#val-daglongestpaths">dagLongestPaths</a> : GraphCsr.view * node_id -&gt; sssp_result
  val <a href="#val-johnsonapsp">johnsonApsp</a> : GraphCsr.view -&gt; apsp_result
  val <a href="#val-floydwarshall">floydWarshall</a> : GraphCsr.view -&gt; apsp_result
  val <a href="#val-yenkshortest">yenKShortest</a> : GraphCsr.view * node_id * node_id * int -&gt; path list
  val <a href="#val-ifubdiameter">ifubDiameter</a> : GraphCsr.view -&gt; {<a href="#fld-ifubdiameter.diameter">diameter</a> : real, <a href="#fld-ifubdiameter.pair">pair</a> : (node_id * node_id) option}
  val <a href="#val-eccentricity">eccentricity</a> : GraphCsr.view * node_id -&gt; real
  val <a href="#val-diameterandradius">diameterAndRadius</a> : GraphCsr.view -&gt; diameter_result
  val <a href="#val-mstkruskal">mstKruskal</a> : GraphCsr.view -&gt; mst_result
  val <a href="#val-mstprim">mstPrim</a> : GraphCsr.view -&gt; mst_result
  val <a href="#val-mstboruvka">mstBoruvka</a> : GraphCsr.view -&gt; mst_result
  val <a href="#val-edmondsarborescence">edmondsArborescence</a> : GraphCsr.view * node_id -&gt; arborescence_result option
  val <a href="#val-steinertree2approx">steinerTree2Approx</a> : GraphCsr.view * node_id list -&gt; steiner_result option
  val <a href="#val-boundeddijkstra">boundedDijkstra</a> : GraphCsr.view * node_id * real -&gt; sssp_result
  val <a href="#val-bidirdijkstra">bidirDijkstra</a> : GraphCsr.view * node_id * node_id -&gt; path option
  val <a href="#val-multidijkstra">multiDijkstra</a> : GraphCsr.view * (node_id * real) list -&gt; sssp_result
  val <a href="#val-dagconstrainedshortestpath">dagConstrainedShortestPath</a> : {
    <a href="#fld-dagconstrainedshortestpath.graph">graph</a> : GraphCsr.view,
    <a href="#fld-dagconstrainedshortestpath.source">source</a> : node_id,
    <a href="#fld-dagconstrainedshortestpath.sink">sink</a> : node_id,
    <a href="#fld-dagconstrainedshortestpath.resourcecost">resourceCost</a> : real vector,
    <a href="#fld-dagconstrainedshortestpath.maxresource">maxResource</a> : real
  } -&gt; path option
  val <a href="#val-dagconnectivity">dagConnectivity</a> : GraphCsr.view -&gt; {
    <a href="#fld-dagconnectivity.reachable">reachable</a> : node_id * node_id -&gt; bool,
    <a href="#fld-dagconnectivity.reachablecount">reachableCount</a> : node_id -&gt; int
  }
  val <a href="#val-eulerianpath">eulerianPath</a> : GraphCsr.view -&gt; {<a href="#fld-eulerianpath.nodes">nodes</a> : node_id list, <a href="#fld-eulerianpath.edges">edges</a> : edge_id list} option
  val <a href="#val-euleriantour">eulerianTour</a> : GraphCsr.view -&gt; {<a href="#fld-euleriantour.nodes">nodes</a> : node_id list, <a href="#fld-euleriantour.edges">edges</a> : edge_id list} option
end
</pre>

### <a name="type-node_id"></a>`node_id`

```sml
type node_id = GraphCsr.node_id
```

Dense 0-based vertex identifier shared with [`GraphCsr`](../str/GraphCsr.md).

### <a name="type-edge_id"></a>`edge_id`

```sml
type edge_id = GraphCsr.edge_id
```

Dense 0-based edge identifier shared with [`GraphCsr`](../str/GraphCsr.md).

### <a name="type-path"></a>`path`

```sml
type path = {
  nodes : node_id list,
  edges : edge_id list,
  cost : real
}
```

A concrete path with its vertex sequence, edge sequence, and total weight.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-path.nodes"></a>`nodes` | `node_id list` | Ordered vertices along the path from source to target. |
| <a name="fld-path.edges"></a>`edges` | `edge_id list` | Ordered edges connecting consecutive path vertices. |
| <a name="fld-path.cost"></a>`cost` | `real` | Total weight along `edges`. |

### <a name="type-sssp_result"></a>`sssp_result`

```sml
type sssp_result = {
  source : node_id,
  dist : real vector,
  parentEdge : edge_id option vector,
  parentNode : node_id option vector
}
```

Single-source shortest- or longest-path tree from a source vertex.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sssp_result.source"></a>`source` | `node_id` | Origin vertex of the search. |
| <a name="fld-sssp_result.dist"></a>`dist` | `real vector` | Distance per vertex (`Real.posInf` or `Real.negInf` if unreachable). |
| <a name="fld-sssp_result.parentedge"></a>`parentEdge` | `edge_id option vector` | Incoming tree edge for each reachable non-source vertex. |
| <a name="fld-sssp_result.parentnode"></a>`parentNode` | `node_id option vector` | Predecessor vertex for each reachable non-source vertex. |

### <a name="type-neg_cycle_result"></a>`neg_cycle_result`

```sml
datatype neg_cycle_result =
    ShortestPaths of sssp_result
  | NegativeCycle of {
      nodes : node_id list,
      edges : edge_id list,
      cost : real
    }
```

Result of Bellman-Ford or SPFA: shortest-path tree or reachable negative cycle.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-shortestpaths"></a>`ShortestPaths` | `sssp_result` |  |
| <a name="con-negativecycle"></a>`NegativeCycle` | `{ nodes : node_id list, edges : edge_id list, cost : real }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-negativecycle.nodes"></a>`nodes` | `node_id list` | Cycle vertices starting and ending at the same vertex. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-negativecycle.edges"></a>`edges` | `edge_id list` | Cycle edge identifiers in traversal order. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-negativecycle.cost"></a>`cost` | `real` | Strictly negative sum of edge weights around the cycle. |

### <a name="type-apsp_result"></a>`apsp_result`

```sml
type apsp_result = {
  nodeCount : int,
  dist : real vector,
  nextEdge : edge_id option vector,
  nextNode : node_id option vector
}
```

All-pairs shortest-path distance and next-hop tables.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-apsp_result.nodecount"></a>`nodeCount` | `int` | Vertex count `n` of the underlying CSR graph. |
| <a name="fld-apsp_result.dist"></a>`dist` | `real vector` | Row-major `n * n` matrix of shortest-path distances. |
| <a name="fld-apsp_result.nextedge"></a>`nextEdge` | `edge_id option vector` | Row-major `n * n` matrix of first edges along shortest paths. |
| <a name="fld-apsp_result.nextnode"></a>`nextNode` | `node_id option vector` | Row-major `n * n` matrix of next vertices along shortest paths. |

### <a name="type-diameter_result"></a>`diameter_result`

```sml
type diameter_result = {
  diameter : real,
  radius : real,
  eccentricity : real vector,
  diameterPair : (node_id * node_id) option
}
```

Exact diameter, radius, and per-vertex eccentricities of a graph view.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-diameter_result.diameter"></a>`diameter` | `real` | Maximum finite eccentricity, or `Real.posInf` if disconnected. |
| <a name="fld-diameter_result.radius"></a>`radius` | `real` | Minimum eccentricity among active vertices. |
| <a name="fld-diameter_result.eccentricity"></a>`eccentricity` | `real vector` | Per-vertex eccentricity (`0.0` if isolated/filtered). |
| <a name="fld-diameter_result.diameterpair"></a>`diameterPair` | `(node_id * node_id) option` | Witness antipodal vertex pair achieving `diameter`. |

### <a name="type-mst_result"></a>`mst_result`

```sml
type mst_result = {
  edges : edge_id list,
  totalWeight : real,
  components : int
}
```

Minimum spanning forest or tree over an undirected graph projection.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mst_result.edges"></a>`edges` | `edge_id list` | Selected edge identifiers in the minimum spanning forest. |
| <a name="fld-mst_result.totalweight"></a>`totalWeight` | `real` | Sum of weights of selected edges. |
| <a name="fld-mst_result.components"></a>`components` | `int` | Number of connected components among visible vertices. |

### <a name="type-arborescence_result"></a>`arborescence_result`

```sml
type arborescence_result = {
  root : node_id,
  edges : edge_id list,
  parentEdge : edge_id option vector,
  totalWeight : real
}
```

Minimum-weight directed spanning arborescence rooted at a vertex.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-arborescence_result.root"></a>`root` | `node_id` | Root vertex of the spanning arborescence. |
| <a name="fld-arborescence_result.edges"></a>`edges` | `edge_id list` | Directed tree edges reaching every visible vertex. |
| <a name="fld-arborescence_result.parentedge"></a>`parentEdge` | `edge_id option vector` | Incoming tree edge per vertex (`NONE` at `root`). |
| <a name="fld-arborescence_result.totalweight"></a>`totalWeight` | `real` | Sum of weights of edges in the arborescence. |

### <a name="type-steiner_result"></a>`steiner_result`

```sml
type steiner_result = {
  terminals : node_id list,
  edges : edge_id list,
  nodes : node_id list,
  totalWeight : real
}
```

2-approximate Steiner tree connecting a specified set of terminal vertices.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-steiner_result.terminals"></a>`terminals` | `node_id list` | Required terminal vertices in ascending order. |
| <a name="fld-steiner_result.edges"></a>`edges` | `edge_id list` | Tree edges spanning all terminals. |
| <a name="fld-steiner_result.nodes"></a>`nodes` | `node_id list` | All vertices (terminals and Steiner vertices) in the tree. |
| <a name="fld-steiner_result.totalweight"></a>`totalWeight` | `real` | Total weight of `edges`. |

### <a name="val-extractpath"></a>`extractPath`

```sml
val extractPath : sssp_result * node_id -> path option
```

`extractPath (res, dst)` reconstructs the path to `dst` from `res`, or `NONE` if unreachable.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidNode` if `dst` is out of range.

**Example** `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Directed, nodeCount = 3, edges = [(0, 1), (1, 2)]} in case extractPath (bfsSssp (GraphCsr.fullView g, 0), 2) of SOME p => #nodes p = [0, 1, 2] andalso #edges p = [0, 1] | NONE => false end`

### <a name="val-extractapsppath"></a>`extractApspPath`

```sml
val extractApspPath : apsp_result * node_id * node_id -> path option
```

`extractApspPath (apsp, src, dst)` reconstructs a shortest path from `src` to `dst` in `apsp`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidNode` if `src` or `dst` is out of range.

### <a name="val-apspdist"></a>`apspDist`

```sml
val apspDist : apsp_result * node_id * node_id -> real
```

`apspDist (apsp, src, dst)` reads the shortest-path distance from `src` to `dst` in `apsp`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidNode` if `src` or `dst` is out of range.

### <a name="val-bfssssp"></a>`bfsSssp`

```sml
val bfsSssp : GraphCsr.view * node_id -> sssp_result
```

`bfsSssp (vw, src)` computes unweighted single-source shortest hop counts from `src`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidNode` if `src` is out of range or filtered out.

**Example** `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Directed, nodeCount = 3, edges = [(0, 1), (1, 2)]} in Real.== (Vector.sub (#dist (bfsSssp (GraphCsr.fullView g, 0)), 2), 2.0) end`

### <a name="val-dijkstra"></a>`dijkstra`

```sml
val dijkstra : GraphCsr.view * node_id -> sssp_result
```

`dijkstra (vw, src)` computes single-source shortest paths from `src` using a 4-ary min-heap.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) on invalid `src` or negative/non-finite edge weights.

**Example** `let val g = GraphCsr.fromEdges {direction = GraphCsr.Directed, nodeCount = 3, edges = [{src = 0, dst = 1, weight = 1.5, directed = true}, {src = 1, dst = 2, weight = 2.5, directed = true}]} in Real.== (Vector.sub (#dist (dijkstra (GraphCsr.fullView g, 0)), 2), 4.0) end`

### <a name="val-dijkstrapath"></a>`dijkstraPath`

```sml
val dijkstraPath : GraphCsr.view * node_id * node_id -> path option
```

`dijkstraPath (vw, src, dst)` finds a single non-negative shortest path from `src` to `dst`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) on invalid endpoints or negative/non-finite edge weights.

### <a name="val-astar"></a>`astar`

```sml
val astar : GraphCsr.view * node_id * node_id * (node_id -> real) -> path option
```

`astar (vw, src, dst, h)` finds a shortest path from `src` to `dst` guided by heuristic `h`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) on invalid endpoints, negative weights, or non-finite `h` values.

**Example** `let val g = GraphCsr.fromEdges {direction = GraphCsr.Directed, nodeCount = 3, edges = [{src = 0, dst = 1, weight = 2.0, directed = true}, {src = 1, dst = 2, weight = 3.0, directed = true}]} in case astar (GraphCsr.fullView g, 0, 2, fn _ => 0.0) of SOME p => Real.== (#cost p, 5.0) | NONE => false end`

### <a name="val-bfs01"></a>`bfs01`

```sml
val bfs01 : GraphCsr.view * node_id -> sssp_result
```

`bfs01 (vw, src)` computes shortest paths from `src` when every visible edge weight is `0.0` or `1.0`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) on invalid `src` or edge weights other than `0.0` and `1.0`.

**Example** `let val g = GraphCsr.fromEdges {direction = GraphCsr.Directed, nodeCount = 3, edges = [{src = 0, dst = 1, weight = 0.0, directed = true}, {src = 1, dst = 2, weight = 1.0, directed = true}]} in Real.== (Vector.sub (#dist (bfs01 (GraphCsr.fullView g, 0)), 2), 1.0) end`

### <a name="val-dial"></a>`dial`

```sml
val dial : int -> GraphCsr.view * node_id -> sssp_result
```

`dial maxW (vw, src)` computes shortest paths for integer edge weights in `0 .. maxW` using buckets.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) on negative `maxW`, invalid `src`, or out-of-range/non-integer weights.

**Example** `let val g = GraphCsr.fromEdges {direction = GraphCsr.Directed, nodeCount = 3, edges = [{src = 0, dst = 1, weight = 2.0, directed = true}, {src = 1, dst = 2, weight = 3.0, directed = true}]} in Real.== (Vector.sub (#dist (dial 5 (GraphCsr.fullView g, 0)), 2), 5.0) end`

### <a name="val-bellmanford"></a>`bellmanFord`

```sml
val bellmanFord : GraphCsr.view * node_id -> neg_cycle_result
```

`bellmanFord (vw, src)` computes shortest paths from `src` or returns a reachable [`NegativeCycle`](#con-negativecycle).

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidNode` if `src` is out of range or filtered out.

**Example** `let val g = GraphCsr.fromEdges {direction = GraphCsr.Directed, nodeCount = 2, edges = [{src = 0, dst = 1, weight = ~1.0, directed = true}, {src = 1, dst = 0, weight = ~1.0, directed = true}]} in case bellmanFord (GraphCsr.fullView g, 0) of NegativeCycle _ => true | ShortestPaths _ => false end`

### <a name="val-spfa"></a>`spfa`

```sml
val spfa : GraphCsr.view * node_id -> neg_cycle_result
```

`spfa (vw, src)` computes shortest paths from `src` via queue-based SPFA or finds a [`NegativeCycle`](#con-negativecycle).

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidNode` if `src` is out of range or filtered out.

### <a name="val-dagshortestpaths"></a>`dagShortestPaths`

```sml
val dagShortestPaths : GraphCsr.view * node_id -> sssp_result
```

`dagShortestPaths (vw, src)` computes single-source shortest paths in a directed acyclic graph.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) if `src` is invalid, `vw` has undirected edges, or `vw` is cyclic.

**Example** `let val g = GraphCsr.fromEdges {direction = GraphCsr.Directed, nodeCount = 3, edges = [{src = 0, dst = 1, weight = ~2.0, directed = true}, {src = 1, dst = 2, weight = 5.0, directed = true}]} in Real.== (Vector.sub (#dist (dagShortestPaths (GraphCsr.fullView g, 0)), 2), 3.0) end`

### <a name="val-daglongestpaths"></a>`dagLongestPaths`

```sml
val dagLongestPaths : GraphCsr.view * node_id -> sssp_result
```

`dagLongestPaths (vw, src)` computes longest paths from `src` in a DAG ([`Real.negInf`](../../basis/sig/REAL.md#val-neginf) if unreachable).

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) if `src` is invalid, `vw` has undirected edges, or `vw` is cyclic.

**Example** `let val g = GraphCsr.fromEdges {direction = GraphCsr.Directed, nodeCount = 3, edges = [{src = 0, dst = 2, weight = 2.0, directed = true}, {src = 0, dst = 1, weight = 3.0, directed = true}, {src = 1, dst = 2, weight = 4.0, directed = true}]} in Real.== (Vector.sub (#dist (dagLongestPaths (GraphCsr.fullView g, 0)), 2), 7.0) end`

### <a name="val-johnsonapsp"></a>`johnsonApsp`

```sml
val johnsonApsp : GraphCsr.view -> apsp_result
```

`johnsonApsp vw` computes all-pairs shortest paths via Bellman-Ford reweighting and Dijkstra.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with [`NegativeCycle`](#con-negativecycle) if `vw` contains a negative-weight cycle.

**Example** `let val g = GraphCsr.fromEdges {direction = GraphCsr.Directed, nodeCount = 3, edges = [{src = 0, dst = 1, weight = 2.0, directed = true}, {src = 1, dst = 2, weight = ~1.0, directed = true}]} in Real.== (apspDist (johnsonApsp (GraphCsr.fullView g), 0, 2), 1.0) end`

### <a name="val-floydwarshall"></a>`floydWarshall`

```sml
val floydWarshall : GraphCsr.view -> apsp_result
```

`floydWarshall vw` computes all-pairs shortest paths using Floyd-Warshall dynamic programming.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with [`NegativeCycle`](#con-negativecycle) if `vw` contains a negative-weight cycle.

### <a name="val-yenkshortest"></a>`yenKShortest`

```sml
val yenKShortest : GraphCsr.view * node_id * node_id * int -> path list
```

`yenKShortest (vw, src, dst, k)` returns up to `k` shortest loopless paths from `src` to `dst`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) on invalid endpoints, negative `k`, or negative edge weights.

**Example** `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Directed, nodeCount = 3, edges = [(0, 2), (0, 1), (1, 2)]} in length (yenKShortest (GraphCsr.fullView g, 0, 2, 2)) = 2 end`

### <a name="val-ifubdiameter"></a>`ifubDiameter`

```sml
val ifubDiameter : GraphCsr.view -> {diameter : real, pair : (node_id * node_id) option}
```

`ifubDiameter vw` computes the exact graph diameter and antipodal witness pair via iFub.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` on negative edge weights.

**Example** `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 1), (1, 2), (2, 3)]} in Real.== (#diameter (ifubDiameter (GraphCsr.fullView g)), 3.0) end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ifubdiameter.diameter"></a>`diameter` | `real` |  |
| <a name="fld-ifubdiameter.pair"></a>`pair` | `(node_id * node_id) option` |  |

### <a name="val-eccentricity"></a>`eccentricity`

```sml
val eccentricity : GraphCsr.view * node_id -> real
```

`eccentricity (vw, u)` returns the maximum shortest-path distance from `u` to reachable vertices.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) on invalid `u` or negative edge weights.

### <a name="val-diameterandradius"></a>`diameterAndRadius`

```sml
val diameterAndRadius : GraphCsr.view -> diameter_result
```

`diameterAndRadius vw` computes exact diameter, radius, and per-vertex eccentricities.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` on negative edge weights.

### <a name="val-mstkruskal"></a>`mstKruskal`

```sml
val mstKruskal : GraphCsr.view -> mst_result
```

`mstKruskal vw` computes a minimum spanning forest of `vw` using Kruskal's algorithm.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` on non-finite edge weights.

**Example** `let val g = GraphCsr.fromEdges {direction = GraphCsr.Undirected, nodeCount = 3, edges = [{src = 0, dst = 1, weight = 1.0, directed = false}, {src = 1, dst = 2, weight = 2.0, directed = false}, {src = 0, dst = 2, weight = 5.0, directed = false}]} in Real.== (#totalWeight (mstKruskal (GraphCsr.fullView g)), 3.0) end`

### <a name="val-mstprim"></a>`mstPrim`

```sml
val mstPrim : GraphCsr.view -> mst_result
```

`mstPrim vw` computes a minimum spanning forest of `vw` using Prim's algorithm with a 4-ary heap.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` on non-finite edge weights.

### <a name="val-mstboruvka"></a>`mstBoruvka`

```sml
val mstBoruvka : GraphCsr.view -> mst_result
```

`mstBoruvka vw` computes a minimum spanning forest of `vw` using Boruvka's algorithm.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` on non-finite edge weights.

### <a name="val-edmondsarborescence"></a>`edmondsArborescence`

```sml
val edmondsArborescence : GraphCsr.view * node_id -> arborescence_result option
```

`edmondsArborescence (vw, root)` finds a minimum-weight spanning arborescence from `root`.

Returns `NONE` if some visible vertex is unreachable from `root`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) on invalid `root` or non-finite edge weights.

**Example** `let val g = GraphCsr.fromEdges {direction = GraphCsr.Directed, nodeCount = 3, edges = [{src = 0, dst = 1, weight = 2.0, directed = true}, {src = 1, dst = 2, weight = 3.0, directed = true}, {src = 0, dst = 2, weight = 10.0, directed = true}]} in case edmondsArborescence (GraphCsr.fullView g, 0) of SOME r => Real.== (#totalWeight r, 5.0) | NONE => false end`

### <a name="val-steinertree2approx"></a>`steinerTree2Approx`

```sml
val steinerTree2Approx : GraphCsr.view * node_id list -> steiner_result option
```

`steinerTree2Approx (vw, terminals)` computes a Kou-Markowsky-Berman 2-approximate Steiner tree.

Returns `NONE` if `terminals` do not lie in a single connected component.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) on invalid terminal vertices or negative/non-finite weights.

**Example** `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 1), (1, 2), (1, 3)]} in case steinerTree2Approx (GraphCsr.fullView g, [0, 2, 3]) of SOME s => Real.== (#totalWeight s, 3.0) | NONE => false end`

### <a name="val-boundeddijkstra"></a>`boundedDijkstra`

```sml
val boundedDijkstra : GraphCsr.view * node_id * real -> sssp_result
```

`boundedDijkstra (vw, src, limit)` computes shortest paths from `src`, stopping beyond distance `limit`.

**Equivalents** Google OR-Tools v10.0 `ortools/graph/bounded_dijkstra.h` (`BoundedDijkstraWrapper`).

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) on invalid `src`, negative/NaN `limit`, or negative/non-finite edge weights.

### <a name="val-bidirdijkstra"></a>`bidirDijkstra`

```sml
val bidirDijkstra : GraphCsr.view * node_id * node_id -> path option
```

`bidirDijkstra (vw, src, dst)` finds a shortest path from `src` to `dst` using bidirectional Dijkstra.

**Equivalents** Google OR-Tools v10.0 `ortools/graph/bidirectional_dijkstra.h` (`BidirectionalDijkstra`).

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) on invalid endpoints or negative/non-finite edge weights.

### <a name="val-multidijkstra"></a>`multiDijkstra`

```sml
val multiDijkstra : GraphCsr.view * (node_id * real) list -> sssp_result
```

`multiDijkstra (vw, sources)` computes shortest paths from multiple weighted `(node, initDist)` sources.

The `#source` field records the first source with minimum initial distance (or `~1` if `sources` is empty).

**Equivalents** Google OR-Tools v10.0 `ortools/graph/bounded_dijkstra.h` (multi-source Dijkstra).

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) on invalid source nodes, non-finite initial distances, or negative/non-finite edge weights.

### <a name="val-dagconstrainedshortestpath"></a>`dagConstrainedShortestPath`

```sml
val dagConstrainedShortestPath : {
  graph : GraphCsr.view,
  source : node_id,
  sink : node_id,
  resourceCost : real vector,
  maxResource : real
} -> path option
```

`dagConstrainedShortestPath spec` finds a minimum-cost DAG path whose resource sum stays within `maxResource`.

Uses topological dynamic programming with Pareto-frontier dominance pruning.

**Equivalents** Google OR-Tools v10.0 `ortools/graph/dag_constrained_shortest_path.h` (`ConstrainedShortestPathsOnDagWrapper`).

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) on invalid nodes, length mismatches, non-finite weights/resources, undirected edges, or cycles (`NotDag`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dagconstrainedshortestpath.graph"></a>`graph` | `GraphCsr.view` |  |
| <a name="fld-dagconstrainedshortestpath.source"></a>`source` | `node_id` |  |
| <a name="fld-dagconstrainedshortestpath.sink"></a>`sink` | `node_id` |  |
| <a name="fld-dagconstrainedshortestpath.resourcecost"></a>`resourceCost` | `real vector` |  |
| <a name="fld-dagconstrainedshortestpath.maxresource"></a>`maxResource` | `real` |  |

### <a name="val-dagconnectivity"></a>`dagConnectivity`

```sml
val dagConnectivity : GraphCsr.view -> {
  reachable : node_id * node_id -> bool,
  reachableCount : node_id -> int
}
```

`dagConnectivity vw` precomputes O(1) transitive reachability queries on a DAG via bitset propagation.

Every visible vertex is reachable from itself (`reachable (u, u) = true`); filtered-out vertices reach nothing.

**Equivalents** Google OR-Tools v10.0 `ortools/graph/dag_connectivity.h` (`ComputeReachability`).

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) if `vw` contains undirected edges (`InvalidArgument`) or a cycle (`NotDag`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dagconnectivity.reachable"></a>`reachable` | `node_id * node_id -> bool` |  |
| <a name="fld-dagconnectivity.reachablecount"></a>`reachableCount` | `node_id -> int` |  |

### <a name="val-eulerianpath"></a>`eulerianPath`

```sml
val eulerianPath : GraphCsr.view -> {nodes : node_id list, edges : edge_id list} option
```

`eulerianPath vw` finds an Eulerian path or tour traversing every visible edge once via Hierholzer's algorithm.

Supports both directed and undirected views; delegates to [`GraphTraverse.eulerianTrail`](../sig/GRAPH_TRAVERSE.md#val-euleriantrail).

**Equivalents** Google OR-Tools v10.0 `ortools/graph/eulerian_path.h` (`BuildEulerianPath`).

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if visible directed and undirected edges are mixed.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-eulerianpath.nodes"></a>`nodes` | `node_id list` |  |
| <a name="fld-eulerianpath.edges"></a>`edges` | `edge_id list` |  |

### <a name="val-euleriantour"></a>`eulerianTour`

```sml
val eulerianTour : GraphCsr.view -> {nodes : node_id list, edges : edge_id list} option
```

`eulerianTour vw` finds a closed Eulerian tour traversing every visible edge once via Hierholzer's algorithm.

Supports both directed and undirected views; delegates to [`GraphTraverse.eulerianCircuit`](../sig/GRAPH_TRAVERSE.md#val-euleriancircuit).

**Equivalents** Google OR-Tools v10.0 `ortools/graph/eulerian_path.h` (`BuildEulerianTour`).

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if visible directed and undirected edges are mixed.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-euleriantour.nodes"></a>`nodes` | `node_id list` |  |
| <a name="fld-euleriantour.edges"></a>`edges` | `edge_id list` |  |

---

<sub>Generated by runedoc from lib/graph/graph\_path\_sig.sml; do not edit.</sub>
