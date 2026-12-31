# signature GRAPH_EXACT

[Graph Exact](../README.md) &rsaquo; Mathematics &rsaquo; **GRAPH_EXACT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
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

Budget-guarded exact and metric-approximation combinatorial graph solvers.

Covers maximum clique, chromatic coloring, exact and Christofides TSP,
Held-Karp 1-tree lower bound, open Hamiltonian path, exact minimum vertex
cover, and minimum feedback arc set.

**Equivalents** Google OR-Tools v10.0 `ortools/graph/cliques.h`,
`christofides.h`, `one_tree_lower_bound.h`, `hamiltonian_path.h`,
`minimum_vertex_cover.h`; `NetworkX`.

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
  type <a href="#type-ham_path_result">ham_path_result</a> = {
    <a href="#fld-ham_path_result.path">path</a> : node_id list,
    <a href="#fld-ham_path_result.edges">edges</a> : edge_id list,
    <a href="#fld-ham_path_result.cost">cost</a> : real
  }
  type <a href="#type-vertex_cover_result">vertex_cover_result</a> = {
    <a href="#fld-vertex_cover_result.size">size</a> : int,
    <a href="#fld-vertex_cover_result.nodes">nodes</a> : node_id list
  }
  type <a href="#type-one_tree_result">one_tree_result</a> = {
    <a href="#fld-one_tree_result.lowerbound">lowerBound</a> : real,
    <a href="#fld-one_tree_result.potentials">potentials</a> : real vector,
    <a href="#fld-one_tree_result.iterations">iterations</a> : int
  }
  type <a href="#type-fas_result">fas_result</a> = {
    <a href="#fld-fas_result.order">order</a> : node_id list,
    <a href="#fld-fas_result.removededges">removedEdges</a> : edge_id list,
    <a href="#fld-fas_result.removedweight">removedWeight</a> : real
  }
  val <a href="#val-maxclique">maxClique</a> : GraphLimits.limits -&gt; GraphCsr.view -&gt; clique_result
  val <a href="#val-exactcoloring">exactColoring</a> : GraphLimits.limits -&gt; GraphCsr.view -&gt; coloring_result
  val <a href="#val-exacttsp">exactTsp</a> : GraphLimits.limits -&gt; GraphCsr.view -&gt; tsp_result option
  val <a href="#val-exacthamiltonianpath">exactHamiltonianPath</a> : GraphLimits.limits -&gt; GraphCsr.view * node_id option * node_id option -&gt; ham_path_result option
  val <a href="#val-christofides">christofides</a> : GraphLimits.limits -&gt; {<a href="#fld-christofides.useminmatching">useMinMatching</a> : bool} -&gt; int * (int * int -&gt; real) -&gt; {
    tour : node_id list,
    cost : real
  }
  val <a href="#val-onetreelowerbound">oneTreeLowerBound</a> : GraphLimits.limits -&gt; {<a href="#fld-onetreelowerbound.maxiter">maxIter</a> : int} -&gt; int * (int * int -&gt; real) -&gt; one_tree_result
  val <a href="#val-exactminvertexcover">exactMinVertexCover</a> : GraphLimits.limits -&gt; GraphCsr.view -&gt; vertex_cover_result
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
| <a name="fld-tsp_result.cost"></a>`cost` | `real` | Total weight of the tour. |

### <a name="type-ham_path_result"></a>`ham_path_result`

```sml
type ham_path_result = {
  path : node_id list,
  edges : edge_id list,
  cost : real
}
```

Result of exact open Hamiltonian path ([`exactHamiltonianPath`](#val-exacthamiltonianpath)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ham_path_result.path"></a>`path` | `node_id list` | Ordered simple path visiting every active vertex once. |
| <a name="fld-ham_path_result.edges"></a>`edges` | `edge_id list` | Edge identifiers connecting consecutive vertices in `path`. |
| <a name="fld-ham_path_result.cost"></a>`cost` | `real` | Total weight of `edges`. |

### <a name="type-vertex_cover_result"></a>`vertex_cover_result`

```sml
type vertex_cover_result = {
  size : int,
  nodes : node_id list
}
```

Result of exact minimum vertex cover ([`exactMinVertexCover`](#val-exactminvertexcover)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-vertex_cover_result.size"></a>`size` | `int` | Minimum cardinality of a vertex cover covering all active edges. |
| <a name="fld-vertex_cover_result.nodes"></a>`nodes` | `node_id list` | Sorted vertex identifiers in the minimum cover. |

### <a name="type-one_tree_result"></a>`one_tree_result`

```sml
type one_tree_result = {
  lowerBound : real,
  potentials : real vector,
  iterations : int
}
```

Result of Held-Karp Lagrangian 1-tree lower bound ([`oneTreeLowerBound`](#val-onetreelowerbound)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-one_tree_result.lowerbound"></a>`lowerBound` | `real` | Proven lower bound on any symmetric TSP tour cost. |
| <a name="fld-one_tree_result.potentials"></a>`potentials` | `real vector` | Subgradient node potentials `pi` achieving `lowerBound`. |
| <a name="fld-one_tree_result.iterations"></a>`iterations` | `int` | Subgradient ascent iterations executed. |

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

`maxClique lim vw` finds a maximum-cardinality clique via Tomita MCQ/MCS branch-and-bound.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) with `BudgetExceeded` if `#exactBudget lim` is exhausted or `InvalidArgument` on bad limits.

### <a name="val-exactcoloring"></a>`exactColoring`

```sml
val exactColoring : GraphLimits.limits -> GraphCsr.view -> coloring_result
```

`exactColoring lim vw` computes an optimal vertex coloring via DSATUR B&amp;B and [`FdSolver`](../../fd/str/FdSolver.md).

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) with `BudgetExceeded` if `#exactBudget lim` is exhausted or `InvalidArgument` on bad limits.

### <a name="val-exacttsp"></a>`exactTsp`

```sml
val exactTsp : GraphLimits.limits -> GraphCsr.view -> tsp_result option
```

`exactTsp lim vw` finds a minimum-weight Hamiltonian cycle via Held-Karp DP or subtour ILP.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) with `BudgetExceeded` if `#exactBudget lim` is exhausted or `InvalidArgument` on non-finite weights.

### <a name="val-exacthamiltonianpath"></a>`exactHamiltonianPath`

```sml
val exactHamiltonianPath : GraphLimits.limits -> GraphCsr.view * node_id option * node_id option -> ham_path_result option
```

`exactHamiltonianPath lim (vw, startOpt, endOpt)` finds an exact open Hamiltonian path.

**Equivalents** OR-Tools `HamiltonianPathSolver`.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) on invalid endpoints, non-finite weights, or exceeded `#exactBudget lim`.

### <a name="val-christofides"></a>`christofides`

```sml
val christofides : GraphLimits.limits -> {useMinMatching : bool} -> int * (int * int -> real) -> {
  tour : node_id list,
  cost : real
}
```

`christofides lim {useMinMatching} (nodeCount, dist)` computes a metric TSP tour.

Guarantees a 3/2 approximation on symmetric metric distances when `useMinMatching = true`.

**Equivalents** OR-Tools `ChristofidesPathSolver`.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) on invalid dimensions, negative/non-finite distances, or exceeded `lim`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-christofides.useminmatching"></a>`useMinMatching` | `bool` |  |

### <a name="val-onetreelowerbound"></a>`oneTreeLowerBound`

```sml
val oneTreeLowerBound : GraphLimits.limits -> {maxIter : int} -> int * (int * int -> real) -> one_tree_result
```

`oneTreeLowerBound lim {maxIter} (nodeCount, dist)` computes the Held-Karp TSP lower bound.

**Equivalents** OR-Tools `ComputeOneTreeLowerBound`.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) on invalid dimensions, non-finite distances, or exceeded `lim`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-onetreelowerbound.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-exactminvertexcover"></a>`exactMinVertexCover`

```sml
val exactMinVertexCover : GraphLimits.limits -> GraphCsr.view -> vertex_cover_result
```

`exactMinVertexCover lim vw` finds a minimum-cardinality vertex cover via kernelization and B&amp;B.

**Equivalents** OR-Tools `MinimumVertexCover`.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) with `BudgetExceeded` if `#exactBudget lim` is exhausted or `InvalidArgument` on bad limits.

### <a name="val-exactminfas"></a>`exactMinFas`

```sml
val exactMinFas : GraphLimits.limits -> GraphCsr.view -> fas_result
```

`exactMinFas lim vw` computes a minimum-weight feedback arc set via cycle-cut ILP.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) if `vw` has undirected edges, negative/non-finite weights, or exceeds `#exactBudget lim`.

---

<sub>Generated by runedoc from lib/graph/exact/graph\_exact\_sig.sml; do not edit.</sub>
