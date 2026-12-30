# signature MAGMA_MULTI_GRAPH

[Magma V2.30 Discrete Mathematics, Linear Algebra, Lattices, Combinatorics, Coding Theory, and Optimization Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_MULTI_GRAPH**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/discrete/magma\_comb\_graph\_sig.sml](../../../../../lib/compat/magma/discrete/magma_comb_graph_sig.sml) |

## Synopsis

```sml
signature MAGMA_MULTI_GRAPH
structure MagmaMultiGraph :> MAGMA_MULTI_GRAPH where type multi = AlgGraph.multi
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaMultiGraph`](../str/MagmaMultiGraph.md) | Magma V2.30 typed Multigraphs compatibility facade (`H163`). | [lib/compat/magma/discrete/magma\_comb\_graph.sml](../../../../../lib/compat/magma/discrete/magma_comb_graph.sml) |

Magma V2.30 Multigraphs compatibility facade (`H163`).

**Equivalents** Magma V2.30 `H163` ([`MultiGraph`](#val-multigraph), [`MultiDigraph`](#val-multidigraph),
[`NumberOfVertices`](#val-numberofvertices), [`NumberOfEdges`](#val-numberofedges), [`EdgeMultiplicity`](#val-edgemultiplicity), [`UnderlyingGraph`](#val-underlyinggraph),
[`IsPlanar`](#val-isplanar), [`IsTriconnected`](#val-istriconnected)).

## Interface

<pre>
signature MAGMA_MULTI_GRAPH =
sig
  type <a href="#type-multi">multi</a>
  type <a href="#type-direction">direction</a> = AlgGraph.direction
  type <a href="#type-vertex">vertex</a> = AlgGraph.vertex
  val <a href="#val-multigraph">MultiGraph</a> : int * (vertex * vertex) list -&gt; multi
  val <a href="#val-multidigraph">MultiDigraph</a> : int * (vertex * vertex) list -&gt; multi
  val <a href="#val-fromedges">FromEdges</a> : direction -&gt; int * (vertex * vertex) list -&gt; multi
  val <a href="#val-tograph">ToGraph</a> : multi -&gt; (int, int) Graph.t
  val <a href="#val-fromgraph">FromGraph</a> : ('n, 'e) Graph.t -&gt; multi
  val <a href="#val-order">Order</a> : multi -&gt; int
  val <a href="#val-numberofvertices">NumberOfVertices</a> : multi -&gt; int
  val <a href="#val-numberofedges">NumberOfEdges</a> : multi -&gt; int
  val <a href="#val-edgemultiplicity">EdgeMultiplicity</a> : multi * vertex * vertex -&gt; int
  val <a href="#val-underlyinggraph">UnderlyingGraph</a> : multi -&gt; AlgGraph.t
  val <a href="#val-isplanar">IsPlanar</a> : multi -&gt; bool
  val <a href="#val-istriconnected">IsTriconnected</a> : multi -&gt; bool
end
</pre>

### <a name="type-multi"></a>`multi`

```sml
type multi
```

Algebraic multigraph handle ([`AlgGraph.multi`](../../../math/comb/sig/ALG_GRAPH.md#type-multi), refined via `where type`).

### <a name="type-direction"></a>`direction`

```sml
type direction = AlgGraph.direction
```

Edge directionality ([`AlgGraph.direction`](../../../math/comb/sig/ALG_GRAPH.md#val-direction)).

### <a name="type-vertex"></a>`vertex`

```sml
type vertex = AlgGraph.vertex
```

1-based vertex identifier ([`AlgGraph.vertex`](../../../math/comb/sig/ALG_GRAPH.md#type-vertex)).

### <a name="val-multigraph"></a>`MultiGraph`

```sml
val MultiGraph : int * (vertex * vertex) list -> multi
```

`MultiGraph (n, edges)` constructs an undirected multigraph on `1..n`.

### <a name="val-multidigraph"></a>`MultiDigraph`

```sml
val MultiDigraph : int * (vertex * vertex) list -> multi
```

`MultiDigraph (n, edges)` constructs a directed multidigraph on `1..n`.

### <a name="val-fromedges"></a>`FromEdges`

```sml
val FromEdges : direction -> int * (vertex * vertex) list -> multi
```

`FromEdges dir (n, edges)` constructs a multigraph with explicit directionality `dir`.

### <a name="val-tograph"></a>`ToGraph`

```sml
val ToGraph : multi -> (int, int) Graph.t
```

`ToGraph mg` exposes the underlying polymorphic [`Graph.t`](../../../graph/sig/GRAPH.md#type-t).

### <a name="val-fromgraph"></a>`FromGraph`

```sml
val FromGraph : ('n, 'e) Graph.t -> multi
```

`FromGraph g` wraps any [`Graph.t`](../../../graph/sig/GRAPH.md#type-t) as an algebraic multigraph.

### <a name="val-order"></a>`Order`

```sml
val Order : multi -> int
```

`Order mg` returns the vertex count of `mg`.

### <a name="val-numberofvertices"></a>`NumberOfVertices`

```sml
val NumberOfVertices : multi -> int
```

`NumberOfVertices mg` returns the vertex count of `mg`.

### <a name="val-numberofedges"></a>`NumberOfEdges`

```sml
val NumberOfEdges : multi -> int
```

`NumberOfEdges mg` returns the total edge count (including parallel edges and loops).

### <a name="val-edgemultiplicity"></a>`EdgeMultiplicity`

```sml
val EdgeMultiplicity : multi * vertex * vertex -> int
```

`EdgeMultiplicity (mg, u, v)` returns the multiplicity of edges between `u` and `v`.

### <a name="val-underlyinggraph"></a>`UnderlyingGraph`

```sml
val UnderlyingGraph : multi -> AlgGraph.t
```

`UnderlyingGraph mg` strips parallel edges and self-loops to produce a simple [`AlgGraph.t`](../../../math/comb/sig/ALG_GRAPH.md#type-t).

### <a name="val-isplanar"></a>`IsPlanar`

```sml
val IsPlanar : multi -> bool
```

`IsPlanar mg` tests whether `mg` is planar.

### <a name="val-istriconnected"></a>`IsTriconnected`

```sml
val IsTriconnected : multi -> bool
```

`IsTriconnected mg` tests whether the underlying simple graph of `mg` is 3-connected.

---

<sub>Generated by runedoc from lib/compat/magma/discrete/magma\_comb\_graph\_sig.sml; do not edit.</sub>
