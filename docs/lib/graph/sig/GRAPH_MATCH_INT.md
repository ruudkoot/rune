# signature GRAPH_MATCH_INT

[Graph](../README.md) &rsaquo; Mathematics &rsaquo; **GRAPH_MATCH_INT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 7 of 7 entries documented |
| Tests | not listed |
| Source | [lib/graph/graph\_match\_int\_sig.sml](../../../../lib/graph/graph_match_int_sig.sml) |

## Synopsis

```sml
signature GRAPH_MATCH_INT
structure GraphMatchInt :> GRAPH_MATCH_INT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GraphMatchInt`](../str/GraphMatchInt.md) | Exact arbitrary-precision (`IntInf.int`) assignment and perfect matching. | [lib/graph/graph\_match\_int.sml](../../../../lib/graph/graph_match_int.sml) |

Exact arbitrary-precision ([`IntInf.int`](../../basis/sig/INTEGER.md#type-int)) assignment and perfect matching.

Implements Goldberg-Kennedy cost-scaling push-relabel linear sum assignment
and general-graph minimum-cost perfect matching.

**Equivalents** Google OR-Tools v10.0 `ortools/graph/assignment.h`
(`SimpleLinearSumAssignment`), `ortools/graph/linear_assignment.h`,
`ortools/graph/perfect_matching.h` (`MinCostPerfectMatching`).

## Interface

<pre>
signature GRAPH_MATCH_INT =
sig
  type <a href="#type-assign_arc">assign_arc</a> = {
    <a href="#fld-assign_arc.left">left</a> : int,
    <a href="#fld-assign_arc.right">right</a> : int,
    <a href="#fld-assign_arc.cost">cost</a> : IntInf.int
  }
  datatype <a href="#type-assign_status">assign_status</a> =
      <a href="#con-optimal">Optimal</a>
    | <a href="#con-infeasible">Infeasible</a>
  type <a href="#type-assign_result">assign_result</a> = {
    <a href="#fld-assign_result.status">status</a> : assign_status,
    <a href="#fld-assign_result.totalcost">totalCost</a> : IntInf.int,
    <a href="#fld-assign_result.rightofleft">rightOfLeft</a> : int option vector,
    <a href="#fld-assign_result.matchedarcs">matchedArcs</a> : int list,
    <a href="#fld-assign_result.leftduals">leftDuals</a> : IntInf.int vector,
    <a href="#fld-assign_result.rightduals">rightDuals</a> : IntInf.int vector
  }
  type <a href="#type-pm_edge">pm_edge</a> = {
    <a href="#fld-pm_edge.u">u</a> : int,
    <a href="#fld-pm_edge.v">v</a> : int,
    <a href="#fld-pm_edge.cost">cost</a> : IntInf.int
  }
  type <a href="#type-pm_result">pm_result</a> = {
    <a href="#fld-pm_result.status">status</a> : assign_status,
    <a href="#fld-pm_result.totalcost">totalCost</a> : IntInf.int,
    <a href="#fld-pm_result.mate">mate</a> : int option vector,
    <a href="#fld-pm_result.matchededges">matchedEdges</a> : int list
  }
  val <a href="#val-linearsumassignment">linearSumAssignment</a> : GraphLimits.limits -&gt; {
    <a href="#fld-linearsumassignment.nodecount">nodeCount</a> : int,
    <a href="#fld-linearsumassignment.arcs">arcs</a> : assign_arc vector
  } -&gt; assign_result
  val <a href="#val-mincostperfectmatching">minCostPerfectMatching</a> : GraphLimits.limits -&gt; {
    <a href="#fld-mincostperfectmatching.nodecount">nodeCount</a> : int,
    <a href="#fld-mincostperfectmatching.edges">edges</a> : pm_edge vector
  } -&gt; pm_result
end
</pre>

### <a name="type-assign_arc"></a>`assign_arc`

```sml
type assign_arc = {
  left : int,
  right : int,
  cost : IntInf.int
}
```

Sparse directed bipartite assignment arc `(leftNode, rightNode, cost)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-assign_arc.left"></a>`left` | `int` | 0-based left-side node identifier. |
| <a name="fld-assign_arc.right"></a>`right` | `int` | 0-based right-side node identifier. |
| <a name="fld-assign_arc.cost"></a>`cost` | `IntInf.int` | Exact signed integer assignment cost. |

### <a name="type-assign_status"></a>`assign_status`

```sml
datatype assign_status =
    Optimal
  | Infeasible
```

Termination status of exact linear sum assignment.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-optimal"></a>`Optimal` |  | Minimum-cost perfect bipartite assignment found. |
| <a name="con-infeasible"></a>`Infeasible` |  | No perfect matching covers all nodes. |

### <a name="type-assign_result"></a>`assign_result`

```sml
type assign_result = {
  status : assign_status,
  totalCost : IntInf.int,
  rightOfLeft : int option vector,
  matchedArcs : int list,
  leftDuals : IntInf.int vector,
  rightDuals : IntInf.int vector
}
```

Exact bipartite linear sum assignment result with dual price potentials.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-assign_result.status"></a>`status` | `assign_status` | [`Optimal`](#con-optimal) or [`Infeasible`](#con-infeasible). |
| <a name="fld-assign_result.totalcost"></a>`totalCost` | `IntInf.int` | Exact minimum total cost of matched arcs. |
| <a name="fld-assign_result.rightofleft"></a>`rightOfLeft` | `int option vector` | Matched right node per left node (`0..n-1`). |
| <a name="fld-assign_result.matchedarcs"></a>`matchedArcs` | `int list` | Matched arc indices sorted by left node. |
| <a name="fld-assign_result.leftduals"></a>`leftDuals` | `IntInf.int vector` | Exact dual prices on left nodes. |
| <a name="fld-assign_result.rightduals"></a>`rightDuals` | `IntInf.int vector` | Exact dual prices on right nodes. |

### <a name="type-pm_edge"></a>`pm_edge`

```sml
type pm_edge = {
  u : int,
  v : int,
  cost : IntInf.int
}
```

Undirected weighted edge for general minimum-cost perfect matching.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pm_edge.u"></a>`u` | `int` | 0-based endpoint vertex. |
| <a name="fld-pm_edge.v"></a>`v` | `int` | 0-based distinct endpoint vertex. |
| <a name="fld-pm_edge.cost"></a>`cost` | `IntInf.int` | Exact signed integer edge cost. |

### <a name="type-pm_result"></a>`pm_result`

```sml
type pm_result = {
  status : assign_status,
  totalCost : IntInf.int,
  mate : int option vector,
  matchedEdges : int list
}
```

General minimum-cost perfect matching result.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pm_result.status"></a>`status` | `assign_status` | [`Optimal`](#con-optimal) or [`Infeasible`](#con-infeasible) (including odd vertex count). |
| <a name="fld-pm_result.totalcost"></a>`totalCost` | `IntInf.int` | Exact minimum total cost of the perfect matching. |
| <a name="fld-pm_result.mate"></a>`mate` | `int option vector` | Partner vertex per node (`0..n-1`). |
| <a name="fld-pm_result.matchededges"></a>`matchedEdges` | `int list` | Ascending matched edge indices. |

### <a name="val-linearsumassignment"></a>`linearSumAssignment`

```sml
val linearSumAssignment : GraphLimits.limits -> {
  nodeCount : int,
  arcs : assign_arc vector
} -> assign_result
```

`linearSumAssignment lim spec` solves sparse exact bipartite assignment via cost-scaling.

**Equivalents** OR-Tools `SimpleLinearSumAssignment::Solve` / `LinearSumAssignment`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) on invalid node counts, out-of-range endpoints, or exceeded `lim`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-linearsumassignment.nodecount"></a>`nodeCount` | `int` |  |
| <a name="fld-linearsumassignment.arcs"></a>`arcs` | `assign_arc vector` |  |

### <a name="val-mincostperfectmatching"></a>`minCostPerfectMatching`

```sml
val minCostPerfectMatching : GraphLimits.limits -> {
  nodeCount : int,
  edges : pm_edge vector
} -> pm_result
```

`minCostPerfectMatching lim spec` finds an exact minimum-cost perfect matching on a general graph.

**Equivalents** OR-Tools `MinCostPerfectMatching::Solve` (Blossom V-class exact solver).

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) on negative node count, self-loops, out-of-range endpoints, or exceeded `lim`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mincostperfectmatching.nodecount"></a>`nodeCount` | `int` |  |
| <a name="fld-mincostperfectmatching.edges"></a>`edges` | `pm_edge vector` |  |

## See also

[`GRAPH_CSR`](../sig/GRAPH_CSR.md), [`GRAPH_MATCH`](../sig/GRAPH_MATCH.md), [`GRAPH_ERROR`](../sig/GRAPH_ERROR.md), [`GRAPH_LIMITS`](../sig/GRAPH_LIMITS.md)

---

<sub>Generated by runedoc from lib/graph/graph\_match\_int\_sig.sml; do not edit.</sub>
