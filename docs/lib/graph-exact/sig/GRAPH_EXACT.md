# signature GRAPH_EXACT

[Graph Exact](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **GRAPH_EXACT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/graph/exact/graph\_exact\_sig.sml](../../../../lib/graph/exact/graph_exact_sig.sml) |

## Synopsis

```sml
signature GRAPH_EXACT
structure GraphExact :> GRAPH_EXACT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GraphExact`](../str/GraphExact.md) | Budget-guarded exact branch-and-bound and ILP/FD combinatorial solvers for maximum clique, chromatic coloring, traveling salesman, and minimum FAS. | [lib/graph/exact/graph\_exact.sml](../../../../lib/graph/exact/graph_exact.sml) |

Budget-guarded exact branch-and-bound and ILP/FD combinatorial solvers for
maximum clique, chromatic coloring, traveling salesman, and minimum FAS.

## Interface

<pre>
signature GRAPH_EXACT =
sig
  type <a href="#type-node_id">node_id</a> = GraphCsr.node_id
  type <a href="#type-edge_id">edge_id</a> = GraphCsr.edge_id
  type <a href="#type-clique_result">clique_result</a> = {
    <a href="#fld-clique_result.size">size</a> : int,
    <a href="#fld-clique_result.nodes">nodes</a> : node_id list
  }
  type <a href="#type-coloring_result">coloring_result</a> = {
    <a href="#fld-coloring_result.numcolors">numColors</a> : int,
    <a href="#fld-coloring_result.colors">colors</a> : int vector
  }
  type <a href="#type-tsp_result">tsp_result</a> = {
    <a href="#fld-tsp_result.tour">tour</a> : node_id list,
    <a href="#fld-tsp_result.edges">edges</a> : edge_id list,
    <a href="#fld-tsp_result.cost">cost</a> : real
  }
  type <a href="#type-fas_result">fas_result</a> = {
    <a href="#fld-fas_result.order">order</a> : node_id list,
    <a href="#fld-fas_result.removededges">removedEdges</a> : edge_id list,
    <a href="#fld-fas_result.removedweight">removedWeight</a> : real
  }
  val <a href="#val-maxclique">maxClique</a> : GraphLimits.limits -&gt; GraphCsr.view -&gt; clique_result
  val <a href="#val-exactcoloring">exactColoring</a> : GraphLimits.limits -&gt; GraphCsr.view -&gt; coloring_result
  val <a href="#val-exacttsp">exactTsp</a> : GraphLimits.limits -&gt; GraphCsr.view -&gt; tsp_result option
  val <a href="#val-exactminfas">exactMinFas</a> : GraphLimits.limits -&gt; GraphCsr.view -&gt; fas_result
end
</pre>

### <a name="type-node_id"></a>`node_id`

```sml
type node_id = GraphCsr.node_id
```

Dense 0-based vertex identifier shared with [`GraphCsr`](../../graph/str/GraphCsr.md).

### <a name="type-edge_id"></a>`edge_id`

```sml
type edge_id = GraphCsr.edge_id
```

Dense 0-based edge identifier shared with [`GraphCsr`](../../graph/str/GraphCsr.md).

### <a name="type-clique_result"></a>`clique_result`

```sml
type clique_result = {
  size : int,
  nodes : node_id list
}
```

Result of exact maximum clique ([`maxClique`](#val-maxclique)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-clique_result.size"></a>`size` | `int` | Cardinality of the maximum clique found. |
| <a name="fld-clique_result.nodes"></a>`nodes` | `node_id list` | Sorted vertex identifiers forming the maximum clique. |

### <a name="type-coloring_result"></a>`coloring_result`

```sml
type coloring_result = {
  numColors : int,
  colors : int vector
}
```

Result of exact chromatic vertex coloring ([`exactColoring`](#val-exactcoloring)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-coloring_result.numcolors"></a>`numColors` | `int` | Exact chromatic number `chi(G)` for active vertices. |
| <a name="fld-coloring_result.colors"></a>`colors` | `int vector` | Optimal color index per vertex (`~1` if filtered out). |

### <a name="type-tsp_result"></a>`tsp_result`

```sml
type tsp_result = {
  tour : node_id list,
  edges : edge_id list,
  cost : real
}
```

Result of exact minimum-cost Hamiltonian cycle ([`exactTsp`](#val-exacttsp)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tsp_result.tour"></a>`tour` | `node_id list` | Ordered Hamiltonian cycle of active vertices. |
| <a name="fld-tsp_result.edges"></a>`edges` | `edge_id list` | Edge identifiers connecting consecutive tour vertices and closing the cycle. |
| <a name="fld-tsp_result.cost"></a>`cost` | `real` | Total weight of the optimal tour. |

### <a name="type-fas_result"></a>`fas_result`

```sml
type fas_result = {
  order : node_id list,
  removedEdges : edge_id list,
  removedWeight : real
}
```

Result of exact minimum feedback arc set ([`exactMinFas`](#val-exactminfas)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fas_result.order"></a>`order` | `node_id list` | Topological ordering of active vertices after edge removal. |
| <a name="fld-fas_result.removededges"></a>`removedEdges` | `edge_id list` | Sorted feedback edge identifiers whose removal makes `vw` acyclic. |
| <a name="fld-fas_result.removedweight"></a>`removedWeight` | `real` | Total weight of `removedEdges`. |

### <a name="val-maxclique"></a>`maxClique`

```sml
val maxClique : GraphLimits.limits -> GraphCsr.view -> clique_result
```

`maxClique lim vw` finds a maximum-cardinality clique using Tomita MCQ/MCS branch-and-bound.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) with `BudgetExceeded` if `#exactBudget lim` is exhausted or `InvalidArgument` on bad limits.

**Example** `let val k4 = GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 1), (0, 2), (0, 3), (1, 2), (1, 3), (2, 3)]}) in #size (maxClique GraphLimits.defaultLimits k4) = 4 end`

### <a name="val-exactcoloring"></a>`exactColoring`

```sml
val exactColoring : GraphLimits.limits -> GraphCsr.view -> coloring_result
```

`exactColoring lim vw` computes an optimal vertex coloring using DSATUR branch-and-bound and [`FdSolver`](../../fd/str/FdSolver.md).

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) with `BudgetExceeded` if `#exactBudget lim` is exhausted or `InvalidArgument` on bad limits.

**Example** `let val c5 = GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 5, edges = [(0, 1), (1, 2), (2, 3), (3, 4), (4, 0)]}) in #numColors (exactColoring GraphLimits.defaultLimits c5) = 3 end`

### <a name="val-exacttsp"></a>`exactTsp`

```sml
val exactTsp : GraphLimits.limits -> GraphCsr.view -> tsp_result option
```

`exactTsp lim vw` finds a minimum-weight Hamiltonian cycle via Held-Karp DP or subtour-cut ILP.

Returns `NONE` if no Hamiltonian cycle exists across the active vertices.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) with `BudgetExceeded` if `#exactBudget lim` is exhausted or `InvalidArgument` on non-finite weights.

**Example** `let val g = GraphCsr.fullView (GraphCsr.fromEdges {direction = GraphCsr.Undirected, nodeCount = 4, edges = [{src = 0, dst = 1, weight = 1.0, directed = false}, {src = 1, dst = 2, weight = 1.0, directed = false}, {src = 2, dst = 3, weight = 1.0, directed = false}, {src = 3, dst = 0, weight = 1.0, directed = false}, {src = 0, dst = 2, weight = 10.0, directed = false}]}) in case exactTsp GraphLimits.defaultLimits g of SOME r => Real.== (#cost r, 4.0) | NONE => false end`

### <a name="val-exactminfas"></a>`exactMinFas`

```sml
val exactMinFas : GraphLimits.limits -> GraphCsr.view -> fas_result
```

`exactMinFas lim vw` computes a minimum-weight feedback arc set via cycle-cut ILP over [`FloatSimplex`](../../simplex/str/FloatSimplex.md).

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) if `vw` has undirected edges, negative/non-finite weights, or exceeds `#exactBudget lim`.

**Example** `let val g = GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Directed, nodeCount = 3, edges = [(0, 1), (1, 2), (2, 0)]}) in length (#removedEdges (exactMinFas GraphLimits.defaultLimits g)) = 1 end`

---

<sub>Generated by runedoc from lib/graph/exact/graph\_exact\_sig.sml; do not edit.</sub>
