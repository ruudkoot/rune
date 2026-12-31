# signature ORTOOLS_GRAPH

[Google OR-Tools Base Compatibility](../README.md) &rsaquo; Mathematics &rsaquo; **ORTOOLS_GRAPH**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
| Tests | not listed |
| Source | [lib/compat/ortools/base/ortools\_graph\_sig.sml](../../../../../lib/compat/ortools/base/ortools_graph_sig.sml) |

## Synopsis

```sml
signature ORTOOLS_GRAPH
structure OrToolsGraph :> ORTOOLS_GRAPH
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OrToolsGraph`](../str/OrToolsGraph.md) | Shallow vendor-isolated Google OR-Tools v10.0 graph compatibility facade delegating strictly to `GraphFlowInt` and `GraphMatchInt` with signed 64-bit boundary validation. | [lib/compat/ortools/base/ortools\_graph.sml](../../../../../lib/compat/ortools/base/ortools_graph.sml) |

Shallow vendor-isolated Google OR-Tools v10.0 graph compatibility facade.

Wraps `SimpleMaxFlow`, `SimpleMinCostFlow`, and `SimpleLinearSumAssignment`
as pure immutable handle adapters delegating strictly to `lib/graph`.

**Equivalents** Google OR-Tools v10.0 `ortools/graph/*`
(`ortools.graph.python.{max_flow,min_cost_flow,linear_sum_assignment}`).

## Contents

[SimpleMaxFlow](#simplemaxflow) &middot;
[SimpleMinCostFlow](#simplemincostflow) &middot;
[SimpleLinearSumAssignment](#simplelinearsumassignment)

## Interface

<pre>
signature ORTOOLS_GRAPH =
sig
  type <a href="#type-max_flow_model">max_flow_model</a>
  type <a href="#type-min_cost_flow_model">min_cost_flow_model</a>
  type <a href="#type-assignment_model">assignment_model</a>
  datatype <a href="#type-max_flow_status">max_flow_status</a> =
      <a href="#con-maxflowoptimal">MaxFlowOptimal</a>
    | <a href="#con-maxflowpossibleoverflow">MaxFlowPossibleOverflow</a>
    | <a href="#con-maxflowbadinput">MaxFlowBadInput</a>
    | <a href="#con-maxflowbadresult">MaxFlowBadResult</a>
  datatype <a href="#type-mcf_status">mcf_status</a> =
      <a href="#con-mcfnotsolved">McfNotSolved</a>
    | <a href="#con-mcfoptimal">McfOptimal</a>
    | <a href="#con-mcffeasible">McfFeasible</a>
    | <a href="#con-mcfinfeasible">McfInfeasible</a>
    | <a href="#con-mcfunbalanced">McfUnbalanced</a>
    | <a href="#con-mcfbadresult">McfBadResult</a>
    | <a href="#con-mcfbadcostrange">McfBadCostRange</a>
  datatype <a href="#type-assign_status">assign_status</a> =
      <a href="#con-assignoptimal">AssignOptimal</a>
    | <a href="#con-assigninfeasible">AssignInfeasible</a>
    | <a href="#con-assignpossibleoverflow">AssignPossibleOverflow</a>
  val <a href="#val-emptymaxflow">emptyMaxFlow</a> : unit -&gt; max_flow_model
  val <a href="#val-addarcwithcapacity">addArcWithCapacity</a> : int * int * IntInf.int -&gt; max_flow_model -&gt; int * max_flow_model
  val <a href="#val-solvemaxflow">solveMaxFlow</a> : int * int -&gt; max_flow_model -&gt; {
    <a href="#fld-solvemaxflow.status">status</a> : max_flow_status,
    <a href="#fld-solvemaxflow.optimalflow">optimalFlow</a> : IntInf.int,
    <a href="#fld-solvemaxflow.flows">flows</a> : IntInf.int vector,
    <a href="#fld-solvemaxflow.sourcesidemincut">sourceSideMinCut</a> : int list,
    <a href="#fld-solvemaxflow.sinksidemincut">sinkSideMinCut</a> : int list
  }
  val <a href="#val-emptymincostflow">emptyMinCostFlow</a> : unit -&gt; min_cost_flow_model
  val <a href="#val-addarcwithcapacityandunitcost">addArcWithCapacityAndUnitCost</a> : int * int * IntInf.int * IntInf.int -&gt; min_cost_flow_model -&gt; int * min_cost_flow_model
  val <a href="#val-setnodesupply">setNodeSupply</a> : int * IntInf.int -&gt; min_cost_flow_model -&gt; min_cost_flow_model
  val <a href="#val-solvemincostflow">solveMinCostFlow</a> : min_cost_flow_model -&gt; {
    <a href="#fld-solvemincostflow.status">status</a> : mcf_status,
    <a href="#fld-solvemincostflow.optimalcost">optimalCost</a> : IntInf.int,
    <a href="#fld-solvemincostflow.maximumflow">maximumFlow</a> : IntInf.int,
    <a href="#fld-solvemincostflow.flows">flows</a> : IntInf.int vector
  }
  val <a href="#val-solvemaxflowwithmincost">solveMaxFlowWithMinCost</a> : min_cost_flow_model -&gt; {
    <a href="#fld-solvemaxflowwithmincost.status">status</a> : mcf_status,
    <a href="#fld-solvemaxflowwithmincost.optimalcost">optimalCost</a> : IntInf.int,
    <a href="#fld-solvemaxflowwithmincost.maximumflow">maximumFlow</a> : IntInf.int,
    <a href="#fld-solvemaxflowwithmincost.flows">flows</a> : IntInf.int vector
  }
  val <a href="#val-emptylinearsumassignment">emptyLinearSumAssignment</a> : unit -&gt; assignment_model
  val <a href="#val-addassignmentarc">addAssignmentArc</a> : int * int * IntInf.int -&gt; assignment_model -&gt; int * assignment_model
  val <a href="#val-solvelinearsumassignment">solveLinearSumAssignment</a> : assignment_model -&gt; {
    <a href="#fld-solvelinearsumassignment.status">status</a> : assign_status,
    <a href="#fld-solvelinearsumassignment.optimalcost">optimalCost</a> : IntInf.int,
    <a href="#fld-solvelinearsumassignment.rightmate">rightMate</a> : int option vector
  }
end
</pre>

### <a name="type-max_flow_model"></a>`max_flow_model`

```sml
type max_flow_model
```

Immutable builder handle mirroring OR-Tools `SimpleMaxFlow`.

### <a name="type-min_cost_flow_model"></a>`min_cost_flow_model`

```sml
type min_cost_flow_model
```

Immutable builder handle mirroring OR-Tools `SimpleMinCostFlow`.

### <a name="type-assignment_model"></a>`assignment_model`

```sml
type assignment_model
```

Immutable builder handle mirroring OR-Tools `SimpleLinearSumAssignment`.

### <a name="type-max_flow_status"></a>`max_flow_status`

```sml
datatype max_flow_status =
    MaxFlowOptimal
  | MaxFlowPossibleOverflow
  | MaxFlowBadInput
  | MaxFlowBadResult
```

OR-Tools `SimpleMaxFlow::Status` classification.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-maxflowoptimal"></a>`MaxFlowOptimal` |  | Optimal maximum flow computed within int64 bounds. |
| <a name="con-maxflowpossibleoverflow"></a>`MaxFlowPossibleOverflow` |  | Arc capacity or total flow exceeds signed 64-bit maximum. |
| <a name="con-maxflowbadinput"></a>`MaxFlowBadInput` |  | Invalid vertex index, equal source/sink, or negative capacity. |
| <a name="con-maxflowbadresult"></a>`MaxFlowBadResult` |  | Solver limit or unexpected internal condition encountered. |

### <a name="type-mcf_status"></a>`mcf_status`

```sml
datatype mcf_status =
    McfNotSolved
  | McfOptimal
  | McfFeasible
  | McfInfeasible
  | McfUnbalanced
  | McfBadResult
  | McfBadCostRange
```

OR-Tools `SimpleMinCostFlow::Status` classification.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-mcfnotsolved"></a>`McfNotSolved` |  | Problem has not been solved. |
| <a name="con-mcfoptimal"></a>`McfOptimal` |  | Optimal minimum-cost flow computed within int64 bounds. |
| <a name="con-mcffeasible"></a>`McfFeasible` |  | Feasible but non-optimal flow computed. |
| <a name="con-mcfinfeasible"></a>`McfInfeasible` |  | Capacities cannot satisfy node supplies and demands. |
| <a name="con-mcfunbalanced"></a>`McfUnbalanced` |  | Total node supply does not sum to zero. |
| <a name="con-mcfbadresult"></a>`McfBadResult` |  | Invalid node/capacity input, capacity overflow, or solver limit. |
| <a name="con-mcfbadcostrange"></a>`McfBadCostRange` |  | Arc unit cost, scaled cost, or total cost overflows int64 range. |

### <a name="type-assign_status"></a>`assign_status`

```sml
datatype assign_status =
    AssignOptimal
  | AssignInfeasible
  | AssignPossibleOverflow
```

OR-Tools `SimpleLinearSumAssignment::Status` classification.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-assignoptimal"></a>`AssignOptimal` |  | Minimum-cost perfect bipartite matching found within int64 bounds. |
| <a name="con-assigninfeasible"></a>`AssignInfeasible` |  | No perfect matching covers all nodes or input indices are invalid. |
| <a name="con-assignpossibleoverflow"></a>`AssignPossibleOverflow` |  | Arc cost, scaled cost, or total cost overflows int64 range. |

## SimpleMaxFlow

### <a name="val-emptymaxflow"></a>`emptyMaxFlow`

```sml
val emptyMaxFlow : unit -> max_flow_model
```

`emptyMaxFlow ()` creates an empty immutable `SimpleMaxFlow` model.

### <a name="val-addarcwithcapacity"></a>`addArcWithCapacity`

```sml
val addArcWithCapacity : int * int * IntInf.int -> max_flow_model -> int * max_flow_model
```

`addArcWithCapacity (tail, head, capacity) m` appends a directed arc and returns `(arcId, m')`.

### <a name="val-solvemaxflow"></a>`solveMaxFlow`

```sml
val solveMaxFlow : int * int -> max_flow_model -> {
  status : max_flow_status,
  optimalFlow : IntInf.int,
  flows : IntInf.int vector,
  sourceSideMinCut : int list,
  sinkSideMinCut : int list
}
```

`solveMaxFlow (source, sink) m` solves `m` via [`GraphFlowInt.maxFlowPushRelabel`](../../../graph/sig/GRAPH_FLOW_INT.md#val-maxflowpushrelabel).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solvemaxflow.status"></a>`status` | `max_flow_status` |  |
| <a name="fld-solvemaxflow.optimalflow"></a>`optimalFlow` | `IntInf.int` |  |
| <a name="fld-solvemaxflow.flows"></a>`flows` | `IntInf.int vector` |  |
| <a name="fld-solvemaxflow.sourcesidemincut"></a>`sourceSideMinCut` | `int list` |  |
| <a name="fld-solvemaxflow.sinksidemincut"></a>`sinkSideMinCut` | `int list` |  |

## SimpleMinCostFlow

### <a name="val-emptymincostflow"></a>`emptyMinCostFlow`

```sml
val emptyMinCostFlow : unit -> min_cost_flow_model
```

`emptyMinCostFlow ()` creates an empty immutable `SimpleMinCostFlow` model.

### <a name="val-addarcwithcapacityandunitcost"></a>`addArcWithCapacityAndUnitCost`

```sml
val addArcWithCapacityAndUnitCost : int * int * IntInf.int * IntInf.int -> min_cost_flow_model -> int * min_cost_flow_model
```

`addArcWithCapacityAndUnitCost (tail, head, cap, cost) m` appends a costed arc to `m`.

### <a name="val-setnodesupply"></a>`setNodeSupply`

```sml
val setNodeSupply : int * IntInf.int -> min_cost_flow_model -> min_cost_flow_model
```

`setNodeSupply (node, supply) m` sets net supply of `node` in `m`, returning a new model.

### <a name="val-solvemincostflow"></a>`solveMinCostFlow`

```sml
val solveMinCostFlow : min_cost_flow_model -> {
  status : mcf_status,
  optimalCost : IntInf.int,
  maximumFlow : IntInf.int,
  flows : IntInf.int vector
}
```

`solveMinCostFlow m` solves exact balanced min-cost flow via [`GraphFlowInt.minCostFlow`](../../../graph/sig/GRAPH_FLOW_INT.md#val-mincostflow).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solvemincostflow.status"></a>`status` | `mcf_status` |  |
| <a name="fld-solvemincostflow.optimalcost"></a>`optimalCost` | `IntInf.int` |  |
| <a name="fld-solvemincostflow.maximumflow"></a>`maximumFlow` | `IntInf.int` |  |
| <a name="fld-solvemincostflow.flows"></a>`flows` | `IntInf.int vector` |  |

### <a name="val-solvemaxflowwithmincost"></a>`solveMaxFlowWithMinCost`

```sml
val solveMaxFlowWithMinCost : min_cost_flow_model -> {
  status : mcf_status,
  optimalCost : IntInf.int,
  maximumFlow : IntInf.int,
  flows : IntInf.int vector
}
```

`solveMaxFlowWithMinCost m` routes maximum flow at minimum cost via [`GraphFlowInt.minCostFlow`](../../../graph/sig/GRAPH_FLOW_INT.md#val-mincostflow).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solvemaxflowwithmincost.status"></a>`status` | `mcf_status` |  |
| <a name="fld-solvemaxflowwithmincost.optimalcost"></a>`optimalCost` | `IntInf.int` |  |
| <a name="fld-solvemaxflowwithmincost.maximumflow"></a>`maximumFlow` | `IntInf.int` |  |
| <a name="fld-solvemaxflowwithmincost.flows"></a>`flows` | `IntInf.int vector` |  |

## SimpleLinearSumAssignment

### <a name="val-emptylinearsumassignment"></a>`emptyLinearSumAssignment`

```sml
val emptyLinearSumAssignment : unit -> assignment_model
```

`emptyLinearSumAssignment ()` creates an empty immutable `SimpleLinearSumAssignment` model.

### <a name="val-addassignmentarc"></a>`addAssignmentArc`

```sml
val addAssignmentArc : int * int * IntInf.int -> assignment_model -> int * assignment_model
```

`addAssignmentArc (left, right, cost) m` appends a bipartite assignment arc to `m`.

### <a name="val-solvelinearsumassignment"></a>`solveLinearSumAssignment`

```sml
val solveLinearSumAssignment : assignment_model -> {
  status : assign_status,
  optimalCost : IntInf.int,
  rightMate : int option vector
}
```

`solveLinearSumAssignment m` solves exact assignment via [`GraphMatchInt.linearSumAssignment`](../../../graph/sig/GRAPH_MATCH_INT.md#val-linearsumassignment).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solvelinearsumassignment.status"></a>`status` | `assign_status` |  |
| <a name="fld-solvelinearsumassignment.optimalcost"></a>`optimalCost` | `IntInf.int` |  |
| <a name="fld-solvelinearsumassignment.rightmate"></a>`rightMate` | `int option vector` |  |

## See also

`GRAPH_FLOW_INT`, `GRAPH_MATCH_INT`, `GRAPH_EXACT`

---

<sub>Generated by runedoc from lib/compat/ortools/base/ortools\_graph\_sig.sml; do not edit.</sub>
