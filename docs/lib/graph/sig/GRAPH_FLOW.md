# signature GRAPH_FLOW

[Graph](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **GRAPH_FLOW**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 18 of 18 entries documented |
| Tests | not listed |
| Source | [lib/graph/graph\_flow\_sig.sml](../../../../lib/graph/graph_flow_sig.sml) |

## Synopsis

```sml
signature GRAPH_FLOW
structure GraphFlow :> GRAPH_FLOW
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GraphFlow`](../str/GraphFlow.md) | Maximum flow, minimum s-t cut, Stoer-Wagner global min-cut, Gomory-Hu cut trees, Successive Shortest Path, and Network Simplex min-cost flow. | [lib/graph/graph\_flow.sml](../../../../lib/graph/graph_flow.sml) |

Maximum flow, minimum s-t cut, Stoer-Wagner global min-cut, Gomory-Hu cut
trees, Successive Shortest Path, and Network Simplex min-cost flow.

## Interface

<pre>
signature GRAPH_FLOW =
sig
  type <a href="#type-node_id">node_id</a> = GraphCsr.node_id
  type <a href="#type-edge_id">edge_id</a> = GraphCsr.edge_id
  type <a href="#type-max_flow_result">max_flow_result</a> = {
    <a href="#fld-max_flow_result.source">source</a> : node_id,
    <a href="#fld-max_flow_result.sink">sink</a> : node_id,
    <a href="#fld-max_flow_result.maxflow">maxFlow</a> : real,
    <a href="#fld-max_flow_result.edgeflows">edgeFlows</a> : real vector
  }
  type <a href="#type-st_cut_result">st_cut_result</a> = {
    <a href="#fld-st_cut_result.source">source</a> : node_id,
    <a href="#fld-st_cut_result.sink">sink</a> : node_id,
    <a href="#fld-st_cut_result.cutvalue">cutValue</a> : real,
    <a href="#fld-st_cut_result.sourceside">sourceSide</a> : node_id list,
    <a href="#fld-st_cut_result.sinkside">sinkSide</a> : node_id list,
    <a href="#fld-st_cut_result.insourceside">inSourceSide</a> : bool vector,
    <a href="#fld-st_cut_result.cutedges">cutEdges</a> : edge_id list
  }
  type <a href="#type-global_cut_result">global_cut_result</a> = {
    <a href="#fld-global_cut_result.cutvalue">cutValue</a> : real,
    <a href="#fld-global_cut_result.sidea">sideA</a> : node_id list,
    <a href="#fld-global_cut_result.sideb">sideB</a> : node_id list,
    <a href="#fld-global_cut_result.insidea">inSideA</a> : bool vector,
    <a href="#fld-global_cut_result.cutedges">cutEdges</a> : edge_id list
  }
  type <a href="#type-gomory_hu_tree">gomory_hu_tree</a> = {
    <a href="#fld-gomory_hu_tree.nodes">nodes</a> : node_id list,
    <a href="#fld-gomory_hu_tree.treeedges">treeEdges</a> : {u : node_id, v : node_id, cutValue : real} list,
    <a href="#fld-gomory_hu_tree.parent">parent</a> : node_id option vector
  }
  type <a href="#type-mcf_spec">mcf_spec</a> = {
    <a href="#fld-mcf_spec.graph">graph</a> : GraphCsr.view,
    <a href="#fld-mcf_spec.supply">supply</a> : real vector,
    <a href="#fld-mcf_spec.lower">lower</a> : real vector option,
    <a href="#fld-mcf_spec.capacity">capacity</a> : real vector,
    <a href="#fld-mcf_spec.cost">cost</a> : real vector
  }
  datatype <a href="#type-mcf_status">mcf_status</a> =
      <a href="#con-mcfoptimal">McfOptimal</a>
    | <a href="#con-mcfinfeasible">McfInfeasible</a>
    | <a href="#con-mcfunbounded">McfUnbounded</a>
  type <a href="#type-mcf_result">mcf_result</a> = {
    <a href="#fld-mcf_result.status">status</a> : mcf_status,
    <a href="#fld-mcf_result.totalcost">totalCost</a> : real,
    <a href="#fld-mcf_result.edgeflows">edgeFlows</a> : real vector,
    <a href="#fld-mcf_result.potentials">potentials</a> : real vector
  }
  val <a href="#val-dinic">dinic</a> : GraphCsr.view * node_id * node_id -&gt; max_flow_result
  val <a href="#val-pushrelabel">pushRelabel</a> : GraphCsr.view * node_id * node_id -&gt; max_flow_result
  val <a href="#val-edmondskarp">edmondsKarp</a> : GraphCsr.view * node_id * node_id -&gt; max_flow_result
  val <a href="#val-minstcut">minStCut</a> : GraphCsr.view * node_id * node_id -&gt; st_cut_result
  val <a href="#val-stoerwagner">stoerWagner</a> : GraphCsr.view -&gt; global_cut_result
  val <a href="#val-gomoryhutree">gomoryHuTree</a> : GraphCsr.view -&gt; gomory_hu_tree
  val <a href="#val-gomoryhumaxflow">gomoryHuMaxFlow</a> : gomory_hu_tree * node_id * node_id -&gt; real
  val <a href="#val-mincostflowssp">minCostFlowSsp</a> : mcf_spec -&gt; mcf_result
  val <a href="#val-networksimplex">networkSimplex</a> : mcf_spec -&gt; mcf_result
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

### <a name="type-max_flow_result"></a>`max_flow_result`

```sml
type max_flow_result = {
  source : node_id,
  sink : node_id,
  maxFlow : real,
  edgeFlows : real vector
}
```

Maximum s-t flow value and per-edge primal flow vector.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-max_flow_result.source"></a>`source` | `node_id` | Flow source vertex. |
| <a name="fld-max_flow_result.sink"></a>`sink` | `node_id` | Flow sink vertex. |
| <a name="fld-max_flow_result.maxflow"></a>`maxFlow` | `real` | Total flow value leaving `source`. |
| <a name="fld-max_flow_result.edgeflows"></a>`edgeFlows` | `real vector` | Flow on each edge (`edgeCount`\-element vector). |

### <a name="type-st_cut_result"></a>`st_cut_result`

```sml
type st_cut_result = {
  source : node_id,
  sink : node_id,
  cutValue : real,
  sourceSide : node_id list,
  sinkSide : node_id list,
  inSourceSide : bool vector,
  cutEdges : edge_id list
}
```

Minimum s-t cut partition and crossing edges.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-st_cut_result.source"></a>`source` | `node_id` | Cut source vertex in `sourceSide`. |
| <a name="fld-st_cut_result.sink"></a>`sink` | `node_id` | Cut sink vertex in `sinkSide`. |
| <a name="fld-st_cut_result.cutvalue"></a>`cutValue` | `real` | Total capacity of edges crossing the cut. |
| <a name="fld-st_cut_result.sourceside"></a>`sourceSide` | `node_id list` | Sorted visible vertices on the source side. |
| <a name="fld-st_cut_result.sinkside"></a>`sinkSide` | `node_id list` | Sorted visible vertices on the sink side. |
| <a name="fld-st_cut_result.insourceside"></a>`inSourceSide` | `bool vector` | Dense membership indicator for `sourceSide`. |
| <a name="fld-st_cut_result.cutedges"></a>`cutEdges` | `edge_id list` | Crossing edge identifiers in ascending order. |

### <a name="type-global_cut_result"></a>`global_cut_result`

```sml
type global_cut_result = {
  cutValue : real,
  sideA : node_id list,
  sideB : node_id list,
  inSideA : bool vector,
  cutEdges : edge_id list
}
```

Global minimum cut of an undirected graph projection.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-global_cut_result.cutvalue"></a>`cutValue` | `real` | Minimum cut weight separating `sideA` and `sideB`. |
| <a name="fld-global_cut_result.sidea"></a>`sideA` | `node_id list` | Sorted visible vertices in the first partition side. |
| <a name="fld-global_cut_result.sideb"></a>`sideB` | `node_id list` | Sorted visible vertices in the second partition side. |
| <a name="fld-global_cut_result.insidea"></a>`inSideA` | `bool vector` | Dense membership indicator for `sideA`. |
| <a name="fld-global_cut_result.cutedges"></a>`cutEdges` | `edge_id list` | Crossing edge identifiers in ascending order. |

### <a name="type-gomory_hu_tree"></a>`gomory_hu_tree`

```sml
type gomory_hu_tree = {
  nodes : node_id list,
  treeEdges : {u : node_id, v : node_id, cutValue : real} list,
  parent : node_id option vector
}
```

Gomory-Hu all-pairs minimum s-t cut tree.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gomory_hu_tree.nodes"></a>`nodes` | `node_id list` | Sorted visible vertices. |
| <a name="fld-gomory_hu_tree.treeedges"></a>`treeEdges` | `{u : node_id, v : node_id, cutValue : real} list` | Cut-tree edges. |
| <a name="fld-gomory_hu_tree.parent"></a>`parent` | `node_id option vector` | Parent pointer per vertex in the rooted cut tree. |

### <a name="type-mcf_spec"></a>`mcf_spec`

```sml
type mcf_spec = {
  graph : GraphCsr.view,
  supply : real vector,
  lower : real vector option,
  capacity : real vector,
  cost : real vector
}
```

Input specification for minimum-cost circulation and transshipment flows.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mcf_spec.graph"></a>`graph` | `GraphCsr.view` | Directed graph view (undirected edges rejected). |
| <a name="fld-mcf_spec.supply"></a>`supply` | `real vector` | Net outflow supply per vertex (`sum = 0.0`). |
| <a name="fld-mcf_spec.lower"></a>`lower` | `real vector option` | Optional per-edge flow lower bound (defaults to `0.0`). |
| <a name="fld-mcf_spec.capacity"></a>`capacity` | `real vector` | Per-edge upper capacity (`>= lower`, may be `Real.posInf`). |
| <a name="fld-mcf_spec.cost"></a>`cost` | `real vector` | Per-edge unit flow cost (finite real). |

### <a name="type-mcf_status"></a>`mcf_status`

```sml
datatype mcf_status =
    McfOptimal
  | McfInfeasible
  | McfUnbounded
```

Termination status of a minimum-cost flow solver.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-mcfoptimal"></a>`McfOptimal` |  | Optimal feasible flow and dual node potentials found. |
| <a name="con-mcfinfeasible"></a>`McfInfeasible` |  | No feasible flow satisfies supplies and capacity bounds. |
| <a name="con-mcfunbounded"></a>`McfUnbounded` |  | Residual negative-cost cycle with infinite capacity exists. |

### <a name="type-mcf_result"></a>`mcf_result`

```sml
type mcf_result = {
  status : mcf_status,
  totalCost : real,
  edgeFlows : real vector,
  potentials : real vector
}
```

Primal flow and dual node potentials satisfying `reducedCost = cost + pi[u] - pi[v]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mcf_result.status"></a>`status` | `mcf_status` | Solver termination status. |
| <a name="fld-mcf_result.totalcost"></a>`totalCost` | `real` | Optimal objective value `sum (cost * edgeFlows)`. |
| <a name="fld-mcf_result.edgeflows"></a>`edgeFlows` | `real vector` | Primal flow per edge within `[lower, capacity]`. |
| <a name="fld-mcf_result.potentials"></a>`potentials` | `real vector` | Dual node potentials `pi` satisfying complementary slackness. |

### <a name="val-dinic"></a>`dinic`

```sml
val dinic : GraphCsr.view * node_id * node_id -> max_flow_result
```

`dinic (vw, src, dst)` computes maximum s-t flow using Dinic's algorithm with capacity scaling.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) on invalid/equal endpoints or negative/non-finite edge capacities.

**Example** `let val g = GraphCsr.fromEdges {direction = GraphCsr.Directed, nodeCount = 3, edges = [{src = 0, dst = 1, weight = 3.0, directed = true}, {src = 1, dst = 2, weight = 2.0, directed = true}]} in Real.== (#maxFlow (dinic (GraphCsr.fullView g, 0, 2)), 2.0) end`

### <a name="val-pushrelabel"></a>`pushRelabel`

```sml
val pushRelabel : GraphCsr.view * node_id * node_id -> max_flow_result
```

`pushRelabel (vw, src, dst)` computes maximum s-t flow via highest-label push-relabel with gap/global relabeling.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) on invalid/equal endpoints or negative/non-finite edge capacities.

### <a name="val-edmondskarp"></a>`edmondsKarp`

```sml
val edmondsKarp : GraphCsr.view * node_id * node_id -> max_flow_result
```

`edmondsKarp (vw, src, dst)` computes maximum s-t flow using BFS augmenting paths.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) on invalid/equal endpoints or negative/non-finite edge capacities.

### <a name="val-minstcut"></a>`minStCut`

```sml
val minStCut : GraphCsr.view * node_id * node_id -> st_cut_result
```

`minStCut (vw, src, dst)` computes a minimum-capacity s-t cut separating `src` from `dst`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) on invalid/equal endpoints or negative/non-finite edge capacities.

**Example** `let val g = GraphCsr.fromEdges {direction = GraphCsr.Directed, nodeCount = 3, edges = [{src = 0, dst = 1, weight = 5.0, directed = true}, {src = 1, dst = 2, weight = 2.0, directed = true}]} in #cutEdges (minStCut (GraphCsr.fullView g, 0, 2)) = [1] end`

### <a name="val-stoerwagner"></a>`stoerWagner`

```sml
val stoerWagner : GraphCsr.view -> global_cut_result
```

`stoerWagner vw` computes a global minimum cut of the undirected projection of `vw`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) if fewer than 2 visible vertices exist or any capacity is negative/non-finite.

**Example** `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 3, edges = [(0, 1), (1, 2)]} in Real.== (#cutValue (stoerWagner (GraphCsr.fullView g)), 1.0) end`

### <a name="val-gomoryhutree"></a>`gomoryHuTree`

```sml
val gomoryHuTree : GraphCsr.view -> gomory_hu_tree
```

`gomoryHuTree vw` builds a Gomory-Hu cut tree encoding all-pairs minimum cuts of `vw`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) on negative/non-finite capacities.

**Example** `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 3, edges = [(0, 1), (1, 2), (0, 2)]} in Real.== (gomoryHuMaxFlow (gomoryHuTree (GraphCsr.fullView g), 0, 2), 2.0) end`

### <a name="val-gomoryhumaxflow"></a>`gomoryHuMaxFlow`

```sml
val gomoryHuMaxFlow : gomory_hu_tree * node_id * node_id -> real
```

`gomoryHuMaxFlow (tree, u, v)` queries the minimum s-t cut value between `u` and `v` in `tree`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) on invalid or disconnected vertices.

### <a name="val-mincostflowssp"></a>`minCostFlowSsp`

```sml
val minCostFlowSsp : mcf_spec -> mcf_result
```

`minCostFlowSsp spec` solves minimum-cost flow via Successive Shortest Path with Johnson potentials.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) on mismatched vector lengths, invalid bounds, or undirected edges.

**Example** `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Directed, nodeCount = 2, edges = [(0, 1)]} val r = minCostFlowSsp {graph = GraphCsr.fullView g, supply = Vector.fromList [2.0, ~2.0], lower = NONE, capacity = Vector.fromList [5.0], cost = Vector.fromList [3.0]} in #status r = McfOptimal andalso Real.== (#totalCost r, 6.0) end`

### <a name="val-networksimplex"></a>`networkSimplex`

```sml
val networkSimplex : mcf_spec -> mcf_result
```

`networkSimplex spec` solves minimum-cost flow via spanning-tree Network Simplex with block pivoting.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) on mismatched vector lengths, invalid bounds, or undirected edges.

**Example** `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Directed, nodeCount = 2, edges = [(0, 1)]} val r = networkSimplex {graph = GraphCsr.fullView g, supply = Vector.fromList [2.0, ~2.0], lower = NONE, capacity = Vector.fromList [5.0], cost = Vector.fromList [3.0]} in #status r = McfOptimal andalso Real.== (#totalCost r, 6.0) end`

---

<sub>Generated by runedoc from lib/graph/graph\_flow\_sig.sml; do not edit.</sub>
