# signature GRAPH_MATCH

[Graph](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **GRAPH_MATCH**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/graph/graph\_match\_sig.sml](../../../../lib/graph/graph_match_sig.sml) |

## Synopsis

```sml
signature GRAPH_MATCH
structure GraphMatch :> GRAPH_MATCH
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GraphMatch`](../str/GraphMatch.md) | Bipartite and general graph matching: Hopcroft-Karp, Hungarian, Jonker-Volgenant, Edmonds' Blossom (cardinality and max-weight), and Gale-Shapley stable matching. | [lib/graph/graph\_match.sml](../../../../lib/graph/graph_match.sml) |

Bipartite and general graph matching: Hopcroft-Karp, Hungarian, Jonker-Volgenant,
Edmonds' Blossom (cardinality and max-weight), and Gale-Shapley stable matching.

## Interface

<pre>
signature GRAPH_MATCH =
sig
  type <a href="#type-node_id">node_id</a> = GraphCsr.node_id
  type <a href="#type-edge_id">edge_id</a> = GraphCsr.edge_id
  type <a href="#type-matching_result">matching_result</a> = {
    <a href="#fld-matching_result.size">size</a> : int,
    <a href="#fld-matching_result.totalweight">totalWeight</a> : real,
    <a href="#fld-matching_result.mate">mate</a> : node_id option vector,
    <a href="#fld-matching_result.edges">edges</a> : edge_id list
  }
  datatype <a href="#type-assign_goal">assign_goal</a> =
      <a href="#con-minimizecost">MinimizeCost</a>
    | <a href="#con-maximizeweight">MaximizeWeight</a>
  type <a href="#type-assignment_result">assignment_result</a> = {
    <a href="#fld-assignment_result.leftsize">leftSize</a> : int,
    <a href="#fld-assignment_result.rightsize">rightSize</a> : int,
    <a href="#fld-assignment_result.matchedpairs">matchedPairs</a> : (int * int) list,
    <a href="#fld-assignment_result.rightofleft">rightOfLeft</a> : int option vector,
    <a href="#fld-assignment_result.leftofright">leftOfRight</a> : int option vector,
    <a href="#fld-assignment_result.totalcost">totalCost</a> : real,
    <a href="#fld-assignment_result.udual">uDual</a> : real vector,
    <a href="#fld-assignment_result.vdual">vDual</a> : real vector
  }
  type <a href="#type-blossom_weight_result">blossom_weight_result</a> = {
    <a href="#fld-blossom_weight_result.matching">matching</a> : matching_result,
    <a href="#fld-blossom_weight_result.nodeduals">nodeDuals</a> : real vector,
    <a href="#fld-blossom_weight_result.blossoms">blossoms</a> : {nodes : node_id list, dual : real} list
  }
  type <a href="#type-stable_result">stable_result</a> = {
    <a href="#fld-stable_result.proposercount">proposerCount</a> : int,
    <a href="#fld-stable_result.receivercount">receiverCount</a> : int,
    <a href="#fld-stable_result.pairs">pairs</a> : (int * int) list,
    <a href="#fld-stable_result.receiverofproposer">receiverOfProposer</a> : int option vector,
    <a href="#fld-stable_result.proposerofreceiver">proposerOfReceiver</a> : int option vector
  }
  val <a href="#val-hopcroftkarp">hopcroftKarp</a> : GraphCsr.view -&gt; matching_result
  val <a href="#val-hungarian">hungarian</a> : assign_goal -&gt; real vector vector -&gt; assignment_result
  val <a href="#val-jonkervolgenant">jonkerVolgenant</a> : assign_goal -&gt; real vector vector -&gt; assignment_result
  val <a href="#val-bipartitemaxweightmatching">bipartiteMaxWeightMatching</a> : GraphCsr.view -&gt; matching_result
  val <a href="#val-bipartitemincostmatching">bipartiteMinCostMatching</a> : GraphCsr.view -&gt; matching_result
  val <a href="#val-blossomcardinality">blossomCardinality</a> : GraphCsr.view -&gt; matching_result
  val <a href="#val-blossommaxweight">blossomMaxWeight</a> : GraphCsr.view -&gt; blossom_weight_result
  val <a href="#val-galeshapley">galeShapley</a> : {
    <a href="#fld-galeshapley.proposerprefs">proposerPrefs</a> : int list vector,
    <a href="#fld-galeshapley.receiverprefs">receiverPrefs</a> : int list vector
  } -&gt; stable_result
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

### <a name="type-matching_result"></a>`matching_result`

```sml
type matching_result = {
  size : int,
  totalWeight : real,
  mate : node_id option vector,
  edges : edge_id list
}
```

Matching result on a graph view with cardinality, total weight, mates, and edges.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-matching_result.size"></a>`size` | `int` | Number of matched edges. |
| <a name="fld-matching_result.totalweight"></a>`totalWeight` | `real` | Sum of weights of matched edges. |
| <a name="fld-matching_result.mate"></a>`mate` | `node_id option vector` | Partner vertex per node (`NONE` if unmatched). |
| <a name="fld-matching_result.edges"></a>`edges` | `edge_id list` | Matched edge identifiers in ascending order. |

### <a name="type-assign_goal"></a>`assign_goal`

```sml
datatype assign_goal =
    MinimizeCost
  | MaximizeWeight
```

Optimization direction for bipartite matrix assignment algorithms.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-minimizecost"></a>`MinimizeCost` |  | Minimize the sum of assigned matrix entries. |
| <a name="con-maximizeweight"></a>`MaximizeWeight` |  | Maximize the sum of assigned matrix entries. |

### <a name="type-assignment_result"></a>`assignment_result`

```sml
type assignment_result = {
  leftSize : int,
  rightSize : int,
  matchedPairs : (int * int) list,
  rightOfLeft : int option vector,
  leftOfRight : int option vector,
  totalCost : real,
  uDual : real vector,
  vDual : real vector
}
```

Assignment result with matched pairs, primal objective, and dual node potentials.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-assignment_result.leftsize"></a>`leftSize` | `int` | Number of rows in the assignment matrix. |
| <a name="fld-assignment_result.rightsize"></a>`rightSize` | `int` | Number of columns in the assignment matrix. |
| <a name="fld-assignment_result.matchedpairs"></a>`matchedPairs` | `(int * int) list` | Matched `(row, col)` pairs sorted by row. |
| <a name="fld-assignment_result.rightofleft"></a>`rightOfLeft` | `int option vector` | Assigned column index for each row. |
| <a name="fld-assignment_result.leftofright"></a>`leftOfRight` | `int option vector` | Assigned row index for each column. |
| <a name="fld-assignment_result.totalcost"></a>`totalCost` | `real` | Total cost or weight of `matchedPairs`. |
| <a name="fld-assignment_result.udual"></a>`uDual` | `real vector` | Left dual variables satisfying primal-dual optimality. |
| <a name="fld-assignment_result.vdual"></a>`vDual` | `real vector` | Right dual variables satisfying primal-dual optimality. |

### <a name="type-blossom_weight_result"></a>`blossom_weight_result`

```sml
type blossom_weight_result = {
  matching : matching_result,
  nodeDuals : real vector,
  blossoms : {nodes : node_id list, dual : real} list
}
```

General maximum-weight matching with vertex duals and non-trivial odd-set blossom duals.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-blossom_weight_result.matching"></a>`matching` | `matching_result` | Optimal primal matching. |
| <a name="fld-blossom_weight_result.nodeduals"></a>`nodeDuals` | `real vector` | Non-negative vertex duals `y[v]`. |
| <a name="fld-blossom_weight_result.blossoms"></a>`blossoms` | `{nodes : node_id list, dual : real} list` | Positive odd-set duals `z_B`. |

### <a name="type-stable_result"></a>`stable_result`

```sml
type stable_result = {
  proposerCount : int,
  receiverCount : int,
  pairs : (int * int) list,
  receiverOfProposer : int option vector,
  proposerOfReceiver : int option vector
}
```

Stable matching between proposers and receivers.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stable_result.proposercount"></a>`proposerCount` | `int` | Total number of proposers. |
| <a name="fld-stable_result.receivercount"></a>`receiverCount` | `int` | Total number of receivers. |
| <a name="fld-stable_result.pairs"></a>`pairs` | `(int * int) list` | Matched `(proposer, receiver)` pairs. |
| <a name="fld-stable_result.receiverofproposer"></a>`receiverOfProposer` | `int option vector` | Assigned receiver for each proposer. |
| <a name="fld-stable_result.proposerofreceiver"></a>`proposerOfReceiver` | `int option vector` | Assigned proposer for each receiver. |

### <a name="val-hopcroftkarp"></a>`hopcroftKarp`

```sml
val hopcroftKarp : GraphCsr.view -> matching_result
```

`hopcroftKarp vw` finds a maximum-cardinality matching in a bipartite graph in O(E sqrt V) time.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `vw` is not bipartite.

**Example** `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 2), (0, 3), (1, 2)]} in #size (hopcroftKarp (GraphCsr.fullView g)) = 2 end`

### <a name="val-hungarian"></a>`hungarian`

```sml
val hungarian : assign_goal -> real vector vector -> assignment_result
```

`hungarian goal mat` solves rectangular assignment over `mat` using the Hungarian algorithm.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` on ragged or non-finite matrices.

**Example** `let val m = Vector.fromList [Vector.fromList [1.0, 4.0], Vector.fromList [3.0, 2.0]] in Real.== (#totalCost (hungarian MinimizeCost m), 3.0) end`

### <a name="val-jonkervolgenant"></a>`jonkerVolgenant`

```sml
val jonkerVolgenant : assign_goal -> real vector vector -> assignment_result
```

`jonkerVolgenant goal mat` solves rectangular assignment over `mat` using Jonker-Volgenant.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` on ragged or non-finite matrices.

**Example** `let val m = Vector.fromList [Vector.fromList [1.0, 4.0], Vector.fromList [3.0, 2.0]] in Real.== (#totalCost (jonkerVolgenant MaximizeWeight m), 7.0) end`

### <a name="val-bipartitemaxweightmatching"></a>`bipartiteMaxWeightMatching`

```sml
val bipartiteMaxWeightMatching : GraphCsr.view -> matching_result
```

`bipartiteMaxWeightMatching vw` finds a maximum-weight matching in a bipartite graph view.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) on non-bipartite graphs or non-finite edge weights.

### <a name="val-bipartitemincostmatching"></a>`bipartiteMinCostMatching`

```sml
val bipartiteMinCostMatching : GraphCsr.view -> matching_result
```

`bipartiteMinCostMatching vw` finds a minimum-cost maximum-cardinality bipartite matching.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) on non-bipartite graphs or non-finite edge weights.

### <a name="val-blossomcardinality"></a>`blossomCardinality`

```sml
val blossomCardinality : GraphCsr.view -> matching_result
```

`blossomCardinality vw` finds a maximum-cardinality matching in a general graph via Edmonds' Blossom.

**Example** `let val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 5, edges = [(0, 1), (1, 2), (2, 0), (2, 3), (3, 4)]} in #size (blossomCardinality (GraphCsr.fullView g)) = 2 end`

### <a name="val-blossommaxweight"></a>`blossomMaxWeight`

```sml
val blossomMaxWeight : GraphCsr.view -> blossom_weight_result
```

`blossomMaxWeight vw` finds a maximum-weight matching and dual odd-set certificate via Edmonds' Blossom.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` on non-finite edge weights.

**Example** `let val g = GraphCsr.fromEdges {direction = GraphCsr.Undirected, nodeCount = 3, edges = [{src = 0, dst = 1, weight = 3.0, directed = false}, {src = 1, dst = 2, weight = 4.0, directed = false}, {src = 0, dst = 2, weight = 5.0, directed = false}]} in Real.== (#totalWeight (#matching (blossomMaxWeight (GraphCsr.fullView g))), 5.0) end`

### <a name="val-galeshapley"></a>`galeShapley`

```sml
val galeShapley : {
  proposerPrefs : int list vector,
  receiverPrefs : int list vector
} -> stable_result
```

`galeShapley spec` computes a proposer-optimal stable matching from ordered preference lists.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` on out-of-range or duplicate preferences.

**Example** `let val r = galeShapley {proposerPrefs = Vector.fromList [[0, 1], [0, 1]], receiverPrefs = Vector.fromList [[0, 1], [1, 0]]} in #pairs r = [(0, 0), (1, 1)] end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-galeshapley.proposerprefs"></a>`proposerPrefs` | `int list vector` |  |
| <a name="fld-galeshapley.receiverprefs"></a>`receiverPrefs` | `int list vector` |  |

---

<sub>Generated by runedoc from lib/graph/graph\_match\_sig.sml; do not edit.</sub>
