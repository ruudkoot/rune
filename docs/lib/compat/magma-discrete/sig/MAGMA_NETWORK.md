# signature MAGMA_NETWORK

[Magma V2.30 Discrete Mathematics, Linear Algebra, Lattices, Combinatorics, Coding Theory, and Optimization Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_NETWORK**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 19 of 19 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/discrete/magma\_comb\_graph\_sig.sml](../../../../../lib/compat/magma/discrete/magma_comb_graph_sig.sml) |

## Synopsis

```sml
signature MAGMA_NETWORK
structure MagmaNetwork :> MAGMA_NETWORK where type network = AlgNetwork.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaNetwork`](../str/MagmaNetwork.md) | Magma V2.30 typed Networks compatibility facade (`H164`). | [lib/compat/magma/discrete/magma\_comb\_graph.sml](../../../../../lib/compat/magma/discrete/magma_comb_graph.sml) |

Magma V2.30 Networks compatibility facade (`H164`).

**Equivalents** Magma V2.30 `H164` ([`Network`](#val-network), [`NumberOfVertices`](#val-numberofvertices),
[`NumberOfEdges`](#val-numberofedges), [`Capacity`](#val-capacity), [`MaximumFlow`](#val-maximumflow), [`MinimumCut`](#val-minimumcut),
[`EdgeDisjointPaths`](#val-edgedisjointpaths), [`VertexDisjointPaths`](#val-vertexdisjointpaths), [`EdgeConnectivity`](#val-edgeconnectivity),
[`VertexConnectivity`](#val-vertexconnectivity)).

## Interface

<pre>
signature MAGMA_NETWORK =
sig
  type <a href="#type-network">network</a>
  type <a href="#type-vertex">vertex</a> = AlgNetwork.vertex
  type <a href="#type-edge_id">edge_id</a> = AlgNetwork.edge_id
  type <a href="#type-edge_spec">edge_spec</a> = AlgNetwork.edge_spec
  type <a href="#type-flow_result">flow_result</a> = AlgNetwork.flow_result
  type <a href="#type-cut_result">cut_result</a> = AlgNetwork.cut_result
  val <a href="#val-network">Network</a> : int * edge_spec list -&gt; network
  val <a href="#val-numberofvertices">NumberOfVertices</a> : network -&gt; int
  val <a href="#val-numberofedges">NumberOfEdges</a> : network -&gt; int
  val <a href="#val-edgeinfo">EdgeInfo</a> : network * edge_id -&gt; edge_spec
  val <a href="#val-capacity">Capacity</a> : network * edge_id -&gt; IntInf.int
  val <a href="#val-tocsr">ToCsr</a> : network -&gt; GraphCsr.t
  val <a href="#val-maximumflow">MaximumFlow</a> : network * vertex * vertex -&gt; flow_result
  val <a href="#val-minimumcut">MinimumCut</a> : network * vertex * vertex -&gt; cut_result
  val <a href="#val-edgedisjointpaths">EdgeDisjointPaths</a> : network * vertex * vertex -&gt; vertex list list
  val <a href="#val-vertexdisjointpaths">VertexDisjointPaths</a> : network * vertex * vertex -&gt; vertex list list
  val <a href="#val-edgeconnectivity">EdgeConnectivity</a> : network -&gt; IntInf.int
  val <a href="#val-vertexconnectivity">VertexConnectivity</a> : network -&gt; int
  val <a href="#val-isfeasibleflow">IsFeasibleFlow</a> : network * vertex * vertex * IntInf.int vector -&gt; bool
end
</pre>

### <a name="type-network"></a>`network`

```sml
type network
```

Exact integer-capacity directed network ([`AlgNetwork.t`](../../../math/comb/sig/ALG_NETWORK.md#type-t), refined via `where type`).

### <a name="type-vertex"></a>`vertex`

```sml
type vertex = AlgNetwork.vertex
```

1-based vertex identifier ([`AlgNetwork.vertex`](../../../math/comb/sig/ALG_NETWORK.md#type-vertex)).

### <a name="type-edge_id"></a>`edge_id`

```sml
type edge_id = AlgNetwork.edge_id
```

0-based arc identifier ([`AlgNetwork.edge_id`](../../../math/comb/sig/ALG_NETWORK.md#type-edge_id)).

### <a name="type-edge_spec"></a>`edge_spec`

```sml
type edge_spec = AlgNetwork.edge_spec
```

Directed edge specification with exact [`IntInf.int`](../../../basis/sig/INTEGER.md#type-int) capacity ([`AlgNetwork.edge_spec`](../../../math/comb/sig/ALG_NETWORK.md#type-edge_spec)).

### <a name="type-flow_result"></a>`flow_result`

```sml
type flow_result = AlgNetwork.flow_result
```

Exact maximum flow result ([`AlgNetwork.flow_result`](../../../math/comb/sig/ALG_NETWORK.md#type-flow_result)).

### <a name="type-cut_result"></a>`cut_result`

```sml
type cut_result = AlgNetwork.cut_result
```

Exact minimum s-t cut result ([`AlgNetwork.cut_result`](../../../math/comb/sig/ALG_NETWORK.md#type-cut_result)).

### <a name="val-network"></a>`Network`

```sml
val Network : int * edge_spec list -> network
```

`Network (n, edges)` constructs a directed exact-capacity network on `1..n`.

### <a name="val-numberofvertices"></a>`NumberOfVertices`

```sml
val NumberOfVertices : network -> int
```

`NumberOfVertices net` returns the vertex count `n`.

### <a name="val-numberofedges"></a>`NumberOfEdges`

```sml
val NumberOfEdges : network -> int
```

`NumberOfEdges net` returns the directed arc count.

### <a name="val-edgeinfo"></a>`EdgeInfo`

```sml
val EdgeInfo : network * edge_id -> edge_spec
```

`EdgeInfo (net, e)` returns endpoints and capacity of arc `e`.

### <a name="val-capacity"></a>`Capacity`

```sml
val Capacity : network * edge_id -> IntInf.int
```

`Capacity (net, e)` returns the exact [`IntInf.int`](../../../basis/sig/INTEGER.md#type-int) capacity of arc `e`.

### <a name="val-tocsr"></a>`ToCsr`

```sml
val ToCsr : network -> GraphCsr.t
```

`ToCsr net` projects the topology of `net` to an unweighted [`GraphCsr.t`](../../../graph/sig/GRAPH_CSR.md#type-t).

### <a name="val-maximumflow"></a>`MaximumFlow`

```sml
val MaximumFlow : network * vertex * vertex -> flow_result
```

`MaximumFlow (net, s, dst)` computes exact integer maximum flow from `s` to `dst`.

### <a name="val-minimumcut"></a>`MinimumCut`

```sml
val MinimumCut : network * vertex * vertex -> cut_result
```

`MinimumCut (net, s, dst)` computes an exact minimum-capacity s-t cut separating `s` and `dst`.

### <a name="val-edgedisjointpaths"></a>`EdgeDisjointPaths`

```sml
val EdgeDisjointPaths : network * vertex * vertex -> vertex list list
```

`EdgeDisjointPaths (net, s, dst)` finds a maximum collection of edge-disjoint directed paths.

### <a name="val-vertexdisjointpaths"></a>`VertexDisjointPaths`

```sml
val VertexDisjointPaths : network * vertex * vertex -> vertex list list
```

`VertexDisjointPaths (net, s, dst)` finds a maximum collection of internally vertex-disjoint paths.

### <a name="val-edgeconnectivity"></a>`EdgeConnectivity`

```sml
val EdgeConnectivity : network -> IntInf.int
```

`EdgeConnectivity net` computes exact global directed edge connectivity of `net`.

### <a name="val-vertexconnectivity"></a>`VertexConnectivity`

```sml
val VertexConnectivity : network -> int
```

`VertexConnectivity net` computes exact vertex connectivity of `net`.

### <a name="val-isfeasibleflow"></a>`IsFeasibleFlow`

```sml
val IsFeasibleFlow : network * vertex * vertex * IntInf.int vector -> bool
```

`IsFeasibleFlow (net, s, dst, flows)` checks capacity bounds and flow conservation.

---

<sub>Generated by runedoc from lib/compat/magma/discrete/magma\_comb\_graph\_sig.sml; do not edit.</sub>
