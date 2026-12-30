# signature ALG_NETWORK

[Algebraic Combinatorics](../README.md) &rsaquo; Mathematics &rsaquo; **ALG_NETWORK**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 19 of 19 entries documented |
| Tests | not listed |
| Source | [lib/math/comb/alg\_network\_sig.sml](../../../../../lib/math/comb/alg_network_sig.sml) |

## Synopsis

```sml
signature ALG_NETWORK
structure AlgNetwork :> ALG_NETWORK
```

| Implementation |  | Source |
| --- | --- | --- |
| [`AlgNetwork`](../str/AlgNetwork.md) | Exact arbitrary-precision integer-capacity directed flow networks: Dinic maximum flow, minimum s-t cut, edge-disjoint and vertex-disjoint paths, and exact edge/vertex connectivity without binary64 rounding loss. | [lib/math/comb/alg\_network.sml](../../../../../lib/math/comb/alg_network.sml) |

Exact arbitrary-precision integer-capacity directed flow networks: Dinic
maximum flow, minimum s-t cut, edge-disjoint and vertex-disjoint paths, and
exact edge/vertex connectivity without binary64 rounding loss.

**Equivalents** Magma V2.30 `Network`, `MaximumFlow`, `MinimumCut`,
`EdgeDisjointPaths`, `VertexDisjointPaths`, `EdgeConnectivity`,
`VertexConnectivity`, `Capacity`.

## Contents

[Types](#types) &middot;
[Construction and inspection](#construction-and-inspection) &middot;
[Exact integer flow, cut, disjoint paths, and connectivity](#exact-integer-flow-cut-disjoint-paths-and-connectivity)

## Interface

<pre>
signature ALG_NETWORK =
sig
  type <a href="#type-vertex">vertex</a> = int
  type <a href="#type-edge_id">edge_id</a> = int
  type <a href="#type-edge_spec">edge_spec</a> = {
    <a href="#fld-edge_spec.src">src</a> : vertex,
    <a href="#fld-edge_spec.dst">dst</a> : vertex,
    <a href="#fld-edge_spec.capacity">capacity</a> : IntInf.int
  }
  type <a href="#type-t">t</a>
  type <a href="#type-flow_result">flow_result</a> = {
    <a href="#fld-flow_result.source">source</a> : vertex,
    <a href="#fld-flow_result.sink">sink</a> : vertex,
    <a href="#fld-flow_result.maxflow">maxFlow</a> : IntInf.int,
    <a href="#fld-flow_result.edgeflows">edgeFlows</a> : IntInf.int vector
  }
  type <a href="#type-cut_result">cut_result</a> = {
    <a href="#fld-cut_result.source">source</a> : vertex,
    <a href="#fld-cut_result.sink">sink</a> : vertex,
    <a href="#fld-cut_result.cutcapacity">cutCapacity</a> : IntInf.int,
    <a href="#fld-cut_result.sourceside">sourceSide</a> : vertex list,
    <a href="#fld-cut_result.sinkside">sinkSide</a> : vertex list,
    <a href="#fld-cut_result.cutedges">cutEdges</a> : edge_id list
  }
  val <a href="#val-fromedges">fromEdges</a> : int * edge_spec list -&gt; t
  val <a href="#val-order">order</a> : t -&gt; int
  val <a href="#val-edgecount">edgeCount</a> : t -&gt; int
  val <a href="#val-edgeinfo">edgeInfo</a> : t * edge_id -&gt; edge_spec
  val <a href="#val-capacity">capacity</a> : t * edge_id -&gt; IntInf.int
  val <a href="#val-tocsr">toCsr</a> : t -&gt; GraphCsr.t
  val <a href="#val-maxflow">maxFlow</a> : t * vertex * vertex -&gt; flow_result
  val <a href="#val-mincut">minCut</a> : t * vertex * vertex -&gt; cut_result
  val <a href="#val-edgedisjointpaths">edgeDisjointPaths</a> : t * vertex * vertex -&gt; vertex list list
  val <a href="#val-vertexdisjointpaths">vertexDisjointPaths</a> : t * vertex * vertex -&gt; vertex list list
  val <a href="#val-edgeconnectivity">edgeConnectivity</a> : t -&gt; IntInf.int
  val <a href="#val-vertexconnectivity">vertexConnectivity</a> : t -&gt; int
  val <a href="#val-isfeasibleflow">isFeasibleFlow</a> : t * vertex * vertex * IntInf.int vector -&gt; bool
end
</pre>

## Types

### <a name="type-vertex"></a>`vertex`

```sml
type vertex = int
```

1-based vertex identifier in `1..n` matching Magma conventions.

### <a name="type-edge_id"></a>`edge_id`

```sml
type edge_id = int
```

0-based edge identifier in `0..edgeCount - 1`.

### <a name="type-edge_spec"></a>`edge_spec`

```sml
type edge_spec = {
  src : vertex,
  dst : vertex,
  capacity : IntInf.int
}
```

Directed network arc with exact non-negative [`IntInf.int`](../../../basis/sig/INTEGER.md#type-int) capacity.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-edge_spec.src"></a>`src` | `vertex` | 1-based source vertex. |
| <a name="fld-edge_spec.dst"></a>`dst` | `vertex` | 1-based destination vertex. |
| <a name="fld-edge_spec.capacity"></a>`capacity` | `IntInf.int` | Exact non-negative integer capacity. |

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable directed network with exact [`IntInf.int`](../../../basis/sig/INTEGER.md#type-int) edge capacities.

### <a name="type-flow_result"></a>`flow_result`

```sml
type flow_result = {
  source : vertex,
  sink : vertex,
  maxFlow : IntInf.int,
  edgeFlows : IntInf.int vector
}
```

Result of exact integer maximum s-t flow computation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-flow_result.source"></a>`source` | `vertex` | Flow source vertex `s`. |
| <a name="fld-flow_result.sink"></a>`sink` | `vertex` | Flow sink vertex [`t`](#type-t). |
| <a name="fld-flow_result.maxflow"></a>`maxFlow` | `IntInf.int` | Exact maximum s-t flow value. |
| <a name="fld-flow_result.edgeflows"></a>`edgeFlows` | `IntInf.int vector` | Exact flow assigned to each edge `0..edgeCount - 1`. |

### <a name="type-cut_result"></a>`cut_result`

```sml
type cut_result = {
  source : vertex,
  sink : vertex,
  cutCapacity : IntInf.int,
  sourceSide : vertex list,
  sinkSide : vertex list,
  cutEdges : edge_id list
}
```

Result of exact integer minimum s-t cut computation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cut_result.source"></a>`source` | `vertex` | Source vertex in `sourceSide`. |
| <a name="fld-cut_result.sink"></a>`sink` | `vertex` | Sink vertex in `sinkSide`. |
| <a name="fld-cut_result.cutcapacity"></a>`cutCapacity` | `IntInf.int` | Exact total capacity crossing from `sourceSide` to `sinkSide`. |
| <a name="fld-cut_result.sourceside"></a>`sourceSide` | `vertex list` | Sorted 1-based vertices on the source side. |
| <a name="fld-cut_result.sinkside"></a>`sinkSide` | `vertex list` | Sorted 1-based vertices on the sink side. |
| <a name="fld-cut_result.cutedges"></a>`cutEdges` | `edge_id list` | Ascending edge indices crossing the minimum cut. |

## Construction and inspection

### <a name="val-fromedges"></a>`fromEdges`

```sml
val fromEdges : int * edge_spec list -> t
```

`fromEdges (n, edges)` builds a directed exact-capacity flow network on vertices `1..n`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0`, any endpoint is outside `1..n`, or any capacity is negative.

**Equivalents** Magma V2.30 `Network`.

### <a name="val-order"></a>`order`

```sml
val order : t -> int
```

`order net` returns the number of vertices `n`.

**Equivalents** Magma V2.30 `NumberOfVertices`.

### <a name="val-edgecount"></a>`edgeCount`

```sml
val edgeCount : t -> int
```

`edgeCount net` returns the number of directed arcs in `net`.

**Equivalents** Magma V2.30 `NumberOfEdges`.

### <a name="val-edgeinfo"></a>`edgeInfo`

```sml
val edgeInfo : t * edge_id -> edge_spec
```

`edgeInfo (net, e)` returns the endpoints and exact capacity of arc `e`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `e` is out of range.

### <a name="val-capacity"></a>`capacity`

```sml
val capacity : t * edge_id -> IntInf.int
```

`capacity (net, e)` returns the exact [`IntInf.int`](../../../basis/sig/INTEGER.md#type-int) capacity of arc `e`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `e` is out of range.

**Equivalents** Magma V2.30 `Capacity`.

### <a name="val-tocsr"></a>`toCsr`

```sml
val toCsr : t -> GraphCsr.t
```

`toCsr net` projects the topology of `net` to a 0-based unweighted [`GraphCsr.t`](../../../graph/sig/GRAPH_CSR.md#type-t) for structural queries.

## Exact integer flow, cut, disjoint paths, and connectivity

### <a name="val-maxflow"></a>`maxFlow`

```sml
val maxFlow : t * vertex * vertex -> flow_result
```

`maxFlow (net, s, dst)` computes exact [`IntInf.int`](../../../basis/sig/INTEGER.md#type-int) maximum flow from `s` to `dst` via Dinic's algorithm.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `s` or `dst` is out of range or `s = dst`.

**Equivalents** Magma V2.30 `MaximumFlow`.

### <a name="val-mincut"></a>`minCut`

```sml
val minCut : t * vertex * vertex -> cut_result
```

`minCut (net, s, dst)` computes an exact minimum-capacity s-t cut separating `s` from `dst`.

Satisfies strong duality `cutCapacity = maxFlow`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `s` or `dst` is out of range or `s = dst`.

**Equivalents** Magma V2.30 `MinimumCut`.

### <a name="val-edgedisjointpaths"></a>`edgeDisjointPaths`

```sml
val edgeDisjointPaths : t * vertex * vertex -> vertex list list
```

`edgeDisjointPaths (net, s, dst)` finds a maximum collection of edge-disjoint directed paths from `s` to `dst`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `s` or `dst` is out of range or `s = dst`.

**Equivalents** Magma V2.30 `EdgeDisjointPaths`.

### <a name="val-vertexdisjointpaths"></a>`vertexDisjointPaths`

```sml
val vertexDisjointPaths : t * vertex * vertex -> vertex list list
```

`vertexDisjointPaths (net, s, dst)` finds a maximum collection of internally vertex-disjoint directed paths from `s` to `dst`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `s` or `dst` is out of range or `s = dst`.

**Equivalents** Magma V2.30 `VertexDisjointPaths`.

### <a name="val-edgeconnectivity"></a>`edgeConnectivity`

```sml
val edgeConnectivity : t -> IntInf.int
```

`edgeConnectivity net` computes the exact global directed edge connectivity (minimum s-t capacity cut over all pairs).

Returns `0` when `order net < 2`.

**Equivalents** Magma V2.30 `EdgeConnectivity`.

### <a name="val-vertexconnectivity"></a>`vertexConnectivity`

```sml
val vertexConnectivity : t -> int
```

`vertexConnectivity net` computes the exact vertex connectivity of `net` via vertex-splitting max-flow.

**Equivalents** Magma V2.30 `VertexConnectivity`.

### <a name="val-isfeasibleflow"></a>`isFeasibleFlow`

```sml
val isFeasibleFlow : t * vertex * vertex * IntInf.int vector -> bool
```

`isFeasibleFlow (net, s, dst, flows)` verifies capacity bounds `0 <= f_e <= c_e` and flow conservation at all vertices except `s` and `dst`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` on invalid endpoints or vector length.

---

<sub>Generated by runedoc from lib/math/comb/alg\_network\_sig.sml; do not edit.</sub>
