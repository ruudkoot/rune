# signature GRAPH_FLOW_INT

[Graph](../README.md) &rsaquo; Mathematics &rsaquo; **GRAPH_FLOW_INT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 13 of 13 entries documented |
| Tests | not listed |
| Source | [lib/graph/graph\_flow\_int\_sig.sml](../../../../lib/graph/graph_flow_int_sig.sml) |

## Synopsis

```sml
signature GRAPH_FLOW_INT
structure GraphFlowInt :> GRAPH_FLOW_INT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GraphFlowInt`](../str/GraphFlowInt.md) | Exact arbitrary-precision (`IntInf.int`) 0-based directed network flows. | [lib/graph/graph\_flow\_int.sml](../../../../lib/graph/graph_flow_int.sml) |

Exact arbitrary-precision ([`IntInf.int`](../../basis/sig/INTEGER.md#type-int)) 0-based directed network flows.

Implements Goldberg-Tarjan highest-label push-relabel and Dinic max-flow,
exact minimum s-t cuts, and cost-scaling push-relabel min-cost flow without
binary64 rounding loss.

**Equivalents** Google OR-Tools v10.0 `ortools/graph/max_flow.h`
(`SimpleMaxFlow`), `ortools/graph/min_cost_flow.h` (`SimpleMinCostFlow`,
`GenericMinCostFlow`); Magma V2.30 `Network` (`AlgNetwork`).

## Interface

<pre>
signature GRAPH_FLOW_INT =
sig
  type <a href="#type-node_id">node_id</a> = GraphCsr.node_id
  type <a href="#type-edge_id">edge_id</a> = GraphCsr.edge_id
  type <a href="#type-flow_arc">flow_arc</a> = {
    <a href="#fld-flow_arc.src">src</a> : node_id,
    <a href="#fld-flow_arc.dst">dst</a> : node_id,
    <a href="#fld-flow_arc.capacity">capacity</a> : IntInf.int
  }
  type <a href="#type-mcf_arc">mcf_arc</a> = {
    <a href="#fld-mcf_arc.src">src</a> : node_id,
    <a href="#fld-mcf_arc.dst">dst</a> : node_id,
    <a href="#fld-mcf_arc.capacity">capacity</a> : IntInf.int,
    <a href="#fld-mcf_arc.unitcost">unitCost</a> : IntInf.int
  }
  type <a href="#type-max_flow_result">max_flow_result</a> = {
    <a href="#fld-max_flow_result.source">source</a> : node_id,
    <a href="#fld-max_flow_result.sink">sink</a> : node_id,
    <a href="#fld-max_flow_result.maxflow">maxFlow</a> : IntInf.int,
    <a href="#fld-max_flow_result.arcflows">arcFlows</a> : IntInf.int vector
  }
  type <a href="#type-st_cut_result">st_cut_result</a> = {
    <a href="#fld-st_cut_result.source">source</a> : node_id,
    <a href="#fld-st_cut_result.sink">sink</a> : node_id,
    <a href="#fld-st_cut_result.cutcapacity">cutCapacity</a> : IntInf.int,
    <a href="#fld-st_cut_result.sourceside">sourceSide</a> : node_id list,
    <a href="#fld-st_cut_result.sinkside">sinkSide</a> : node_id list,
    <a href="#fld-st_cut_result.cutarcs">cutArcs</a> : edge_id list
  }
  datatype <a href="#type-mcf_status">mcf_status</a> =
      <a href="#con-optimal">Optimal</a>
    | <a href="#con-infeasible">Infeasible</a>
    | <a href="#con-unbalanced">Unbalanced</a>
    | <a href="#con-badcostrange">BadCostRange</a>
  type <a href="#type-mcf_result">mcf_result</a> = {
    <a href="#fld-mcf_result.status">status</a> : mcf_status,
    <a href="#fld-mcf_result.totalcost">totalCost</a> : IntInf.int,
    <a href="#fld-mcf_result.arcflows">arcFlows</a> : IntInf.int vector,
    <a href="#fld-mcf_result.potentials">potentials</a> : IntInf.int vector
  }
  val <a href="#val-maxflowpushrelabel">maxFlowPushRelabel</a> : GraphLimits.limits -&gt; {
    <a href="#fld-maxflowpushrelabel.nodecount">nodeCount</a> : int,
    <a href="#fld-maxflowpushrelabel.arcs">arcs</a> : flow_arc vector,
    <a href="#fld-maxflowpushrelabel.source">source</a> : node_id,
    <a href="#fld-maxflowpushrelabel.sink">sink</a> : node_id
  } -&gt; max_flow_result
  val <a href="#val-maxflowdinic">maxFlowDinic</a> : GraphLimits.limits -&gt; {
    <a href="#fld-maxflowdinic.nodecount">nodeCount</a> : int,
    <a href="#fld-maxflowdinic.arcs">arcs</a> : flow_arc vector,
    <a href="#fld-maxflowdinic.source">source</a> : node_id,
    <a href="#fld-maxflowdinic.sink">sink</a> : node_id
  } -&gt; max_flow_result
  val <a href="#val-minstcut">minStCut</a> : GraphLimits.limits -&gt; {
    <a href="#fld-minstcut.nodecount">nodeCount</a> : int,
    <a href="#fld-minstcut.arcs">arcs</a> : flow_arc vector,
    <a href="#fld-minstcut.source">source</a> : node_id,
    <a href="#fld-minstcut.sink">sink</a> : node_id
  } -&gt; st_cut_result
  val <a href="#val-mincostflow">minCostFlow</a> : GraphLimits.limits -&gt; {
    <a href="#fld-mincostflow.nodecount">nodeCount</a> : int,
    <a href="#fld-mincostflow.arcs">arcs</a> : mcf_arc vector,
    <a href="#fld-mincostflow.supply">supply</a> : IntInf.int vector,
    <a href="#fld-mincostflow.allowmaxflow">allowMaxFlow</a> : bool
  } -&gt; mcf_result
  val <a href="#val-isfeasibleflow">isFeasibleFlow</a> : {
    <a href="#fld-isfeasibleflow.nodecount">nodeCount</a> : int,
    <a href="#fld-isfeasibleflow.arcs">arcs</a> : flow_arc vector,
    <a href="#fld-isfeasibleflow.source">source</a> : node_id,
    <a href="#fld-isfeasibleflow.sink">sink</a> : node_id,
    <a href="#fld-isfeasibleflow.arcflows">arcFlows</a> : IntInf.int vector
  } -&gt; bool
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

### <a name="type-flow_arc"></a>`flow_arc`

```sml
type flow_arc = {
  src : node_id,
  dst : node_id,
  capacity : IntInf.int
}
```

Directed network arc with exact non-negative [`IntInf.int`](../../basis/sig/INTEGER.md#type-int) capacity.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-flow_arc.src"></a>`src` | `node_id` | 0-based source vertex. |
| <a name="fld-flow_arc.dst"></a>`dst` | `node_id` | 0-based destination vertex. |
| <a name="fld-flow_arc.capacity"></a>`capacity` | `IntInf.int` | Exact non-negative arc capacity. |

### <a name="type-mcf_arc"></a>`mcf_arc`

```sml
type mcf_arc = {
  src : node_id,
  dst : node_id,
  capacity : IntInf.int,
  unitCost : IntInf.int
}
```

Directed min-cost flow arc with exact capacity and signed unit cost.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mcf_arc.src"></a>`src` | `node_id` | 0-based source vertex. |
| <a name="fld-mcf_arc.dst"></a>`dst` | `node_id` | 0-based destination vertex. |
| <a name="fld-mcf_arc.capacity"></a>`capacity` | `IntInf.int` | Exact non-negative arc capacity. |
| <a name="fld-mcf_arc.unitcost"></a>`unitCost` | `IntInf.int` | Exact signed cost per unit of flow. |

### <a name="type-max_flow_result"></a>`max_flow_result`

```sml
type max_flow_result = {
  source : node_id,
  sink : node_id,
  maxFlow : IntInf.int,
  arcFlows : IntInf.int vector
}
```

Exact maximum s-t flow result and primal arc flows.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-max_flow_result.source"></a>`source` | `node_id` | Flow source vertex. |
| <a name="fld-max_flow_result.sink"></a>`sink` | `node_id` | Flow sink vertex. |
| <a name="fld-max_flow_result.maxflow"></a>`maxFlow` | `IntInf.int` | Exact total flow value leaving `source`. |
| <a name="fld-max_flow_result.arcflows"></a>`arcFlows` | `IntInf.int vector` | Exact primal flow on each arc (`0..m-1`). |

### <a name="type-st_cut_result"></a>`st_cut_result`

```sml
type st_cut_result = {
  source : node_id,
  sink : node_id,
  cutCapacity : IntInf.int,
  sourceSide : node_id list,
  sinkSide : node_id list,
  cutArcs : edge_id list
}
```

Exact minimum s-t cut partition and crossing arcs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-st_cut_result.source"></a>`source` | `node_id` | Source vertex in `sourceSide`. |
| <a name="fld-st_cut_result.sink"></a>`sink` | `node_id` | Sink vertex in `sinkSide`. |
| <a name="fld-st_cut_result.cutcapacity"></a>`cutCapacity` | `IntInf.int` | Exact total capacity crossing the cut (`= maxFlow`). |
| <a name="fld-st_cut_result.sourceside"></a>`sourceSide` | `node_id list` | Sorted vertices on the source side. |
| <a name="fld-st_cut_result.sinkside"></a>`sinkSide` | `node_id list` | Sorted vertices on the sink side. |
| <a name="fld-st_cut_result.cutarcs"></a>`cutArcs` | `edge_id list` | Ascending arc identifiers crossing from `sourceSide` to `sinkSide`. |

### <a name="type-mcf_status"></a>`mcf_status`

```sml
datatype mcf_status =
    Optimal
  | Infeasible
  | Unbalanced
  | BadCostRange
```

Termination status of exact integer minimum-cost flow.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-optimal"></a>`Optimal` |  | Optimal feasible integer flow and reduced-cost potentials found. |
| <a name="con-infeasible"></a>`Infeasible` |  | Supplies and capacities admit no feasible flow. |
| <a name="con-unbalanced"></a>`Unbalanced` |  | Total node supply does not sum to zero (when balance is required). |
| <a name="con-badcostrange"></a>`BadCostRange` |  | Negative-cost cycle or infeasible cost configuration detected. |

### <a name="type-mcf_result"></a>`mcf_result`

```sml
type mcf_result = {
  status : mcf_status,
  totalCost : IntInf.int,
  arcFlows : IntInf.int vector,
  potentials : IntInf.int vector
}
```

Exact primal flow and integer dual potentials satisfying complementary slackness.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mcf_result.status"></a>`status` | `mcf_status` | Solver termination status. |
| <a name="fld-mcf_result.totalcost"></a>`totalCost` | `IntInf.int` | Exact minimum total cost `sum (unitCost_e * arcFlows_e)`. |
| <a name="fld-mcf_result.arcflows"></a>`arcFlows` | `IntInf.int vector` | Exact primal flow on each arc `0..m-1`. |
| <a name="fld-mcf_result.potentials"></a>`potentials` | `IntInf.int vector` | Integer dual node potentials `pi` certifying optimality. |

### <a name="val-maxflowpushrelabel"></a>`maxFlowPushRelabel`

```sml
val maxFlowPushRelabel : GraphLimits.limits -> {
  nodeCount : int,
  arcs : flow_arc vector,
  source : node_id,
  sink : node_id
} -> max_flow_result
```

`maxFlowPushRelabel lim spec` computes exact maximum s-t flow via push-relabel.

**Equivalents** OR-Tools `SimpleMaxFlow::Solve` / `GenericMaxFlow`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) on invalid vertices, equal source/sink, negative capacities, or exceeded `lim`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-maxflowpushrelabel.nodecount"></a>`nodeCount` | `int` |  |
| <a name="fld-maxflowpushrelabel.arcs"></a>`arcs` | `flow_arc vector` |  |
| <a name="fld-maxflowpushrelabel.source"></a>`source` | `node_id` |  |
| <a name="fld-maxflowpushrelabel.sink"></a>`sink` | `node_id` |  |

### <a name="val-maxflowdinic"></a>`maxFlowDinic`

```sml
val maxFlowDinic : GraphLimits.limits -> {
  nodeCount : int,
  arcs : flow_arc vector,
  source : node_id,
  sink : node_id
} -> max_flow_result
```

`maxFlowDinic lim spec` computes exact maximum s-t flow via Dinic's algorithm.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) on invalid vertices, equal source/sink, negative capacities, or exceeded `lim`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-maxflowdinic.nodecount"></a>`nodeCount` | `int` |  |
| <a name="fld-maxflowdinic.arcs"></a>`arcs` | `flow_arc vector` |  |
| <a name="fld-maxflowdinic.source"></a>`source` | `node_id` |  |
| <a name="fld-maxflowdinic.sink"></a>`sink` | `node_id` |  |

### <a name="val-minstcut"></a>`minStCut`

```sml
val minStCut : GraphLimits.limits -> {
  nodeCount : int,
  arcs : flow_arc vector,
  source : node_id,
  sink : node_id
} -> st_cut_result
```

`minStCut lim spec` computes an exact minimum-capacity s-t cut separating `source` and `sink`.

**Equivalents** OR-Tools `SimpleMaxFlow::GetSourceSideMinCut` / `GetSinkSideMinCut`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) on invalid vertices, equal source/sink, negative capacities, or exceeded `lim`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-minstcut.nodecount"></a>`nodeCount` | `int` |  |
| <a name="fld-minstcut.arcs"></a>`arcs` | `flow_arc vector` |  |
| <a name="fld-minstcut.source"></a>`source` | `node_id` |  |
| <a name="fld-minstcut.sink"></a>`sink` | `node_id` |  |

### <a name="val-mincostflow"></a>`minCostFlow`

```sml
val minCostFlow : GraphLimits.limits -> {
  nodeCount : int,
  arcs : mcf_arc vector,
  supply : IntInf.int vector,
  allowMaxFlow : bool
} -> mcf_result
```

`minCostFlow lim spec` solves exact integer min-cost flow via cost-scaling push-relabel.

Requires `sum supply = 0` when `allowMaxFlow = false`, or routes maximum
possible flow at minimum cost when `allowMaxFlow = true`.

**Equivalents** OR-Tools `SimpleMinCostFlow::Solve` / `SolveMaxFlowWithMinCost`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) on invalid indices, mismatched vector lengths, negative capacities, or exceeded `lim`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mincostflow.nodecount"></a>`nodeCount` | `int` |  |
| <a name="fld-mincostflow.arcs"></a>`arcs` | `mcf_arc vector` |  |
| <a name="fld-mincostflow.supply"></a>`supply` | `IntInf.int vector` |  |
| <a name="fld-mincostflow.allowmaxflow"></a>`allowMaxFlow` | `bool` |  |

### <a name="val-isfeasibleflow"></a>`isFeasibleFlow`

```sml
val isFeasibleFlow : {
  nodeCount : int,
  arcs : flow_arc vector,
  source : node_id,
  sink : node_id,
  arcFlows : IntInf.int vector
} -> bool
```

`isFeasibleFlow spec` verifies exact capacity bounds and flow conservation at all non-terminal nodes.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) on invalid indices or length mismatches.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-isfeasibleflow.nodecount"></a>`nodeCount` | `int` |  |
| <a name="fld-isfeasibleflow.arcs"></a>`arcs` | `flow_arc vector` |  |
| <a name="fld-isfeasibleflow.source"></a>`source` | `node_id` |  |
| <a name="fld-isfeasibleflow.sink"></a>`sink` | `node_id` |  |
| <a name="fld-isfeasibleflow.arcflows"></a>`arcFlows` | `IntInf.int vector` |  |

## See also

[`GRAPH_CSR`](../sig/GRAPH_CSR.md), [`GRAPH_FLOW`](../sig/GRAPH_FLOW.md), [`GRAPH_ERROR`](../sig/GRAPH_ERROR.md), [`GRAPH_LIMITS`](../sig/GRAPH_LIMITS.md)

---

<sub>Generated by runedoc from lib/graph/graph\_flow\_int\_sig.sml; do not edit.</sub>
