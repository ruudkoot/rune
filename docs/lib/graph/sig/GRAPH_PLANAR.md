# signature GRAPH_PLANAR

[Graph](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **GRAPH_PLANAR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 14 of 14 entries documented |
| Tests | not listed |
| Source | [lib/graph/graph\_planar\_sig.sml](../../../../lib/graph/graph_planar_sig.sml) |

## Synopsis

```sml
signature GRAPH_PLANAR
structure GraphPlanar :> GRAPH_PLANAR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GraphPlanar`](../str/GraphPlanar.md) | Boyer-Myrvold O(V) planarity testing, Kuratowski witness extraction, combinatorial embedding, maximal planar subgraphs, and crossing planarization. | [lib/graph/graph\_planar.sml](../../../../lib/graph/graph_planar.sml) |

Boyer-Myrvold O(V) planarity testing, Kuratowski witness extraction,
combinatorial embedding, maximal planar subgraphs, and crossing planarization.

## Interface

<pre>
signature GRAPH_PLANAR =
sig
  type <a href="#type-node_id">node_id</a> = GraphCsr.node_id
  type <a href="#type-edge_id">edge_id</a> = GraphCsr.edge_id
  datatype <a href="#type-kuratowski_kind">kuratowski_kind</a> =
      <a href="#con-k5">K5</a>
    | <a href="#con-k33">K33</a>
  datatype <a href="#type-planarity_result">planarity_result</a> =
      <a href="#con-planar">Planar</a> of GraphEmbed.t
    | <a href="#con-nonplanar">NonPlanar</a> of {
        <a href="#fld-nonplanar.kuratowskikind">kuratowskiKind</a> : kuratowski_kind,
        <a href="#fld-nonplanar.edges">edges</a> : (int * int) list
      }
  type <a href="#type-maximal_planar_result">maximal_planar_result</a> = {
    <a href="#fld-maximal_planar_result.planar">planar</a> : GraphCsr.t,
    <a href="#fld-maximal_planar_result.keptedges">keptEdges</a> : edge_id list,
    <a href="#fld-maximal_planar_result.omittededges">omittedEdges</a> : edge_id list,
    <a href="#fld-maximal_planar_result.embedding">embedding</a> : GraphEmbed.t
  }
  type <a href="#type-crossing_node">crossing_node</a> = {
    <a href="#fld-crossing_node.node">node</a> : node_id,
    <a href="#fld-crossing_node.edge1">edge1</a> : edge_id,
    <a href="#fld-crossing_node.edge2">edge2</a> : edge_id
  }
  type <a href="#type-planarize_result">planarize_result</a> = {
    <a href="#fld-planarize_result.planargraph">planarGraph</a> : GraphCsr.t,
    <a href="#fld-planarize_result.embedding">embedding</a> : GraphEmbed.t,
    <a href="#fld-planarize_result.crossings">crossings</a> : crossing_node list,
    <a href="#fld-planarize_result.edgesegments">edgeSegments</a> : edge_id list vector
  }
  val <a href="#val-testplanarity">testPlanarity</a> : GraphCsr.view -&gt; planarity_result
  val <a href="#val-testplanaritywithlimits">testPlanarityWithLimits</a> : GraphLimits.limits -&gt; GraphCsr.view -&gt; planarity_result
  val <a href="#val-isplanar">isPlanar</a> : GraphCsr.view -&gt; bool
  val <a href="#val-verifykuratowski">verifyKuratowski</a> : GraphCsr.view * {<a href="#fld-verifykuratowski.kuratowskikind">kuratowskiKind</a> : kuratowski_kind, <a href="#fld-verifykuratowski.edges">edges</a> : (int * int) list} -&gt; bool
  val <a href="#val-maximalplanarsubgraph">maximalPlanarSubgraph</a> : GraphCsr.view -&gt; maximal_planar_result
  val <a href="#val-planarize">planarize</a> : GraphCsr.view -&gt; planarize_result
  val <a href="#val-planarizewithlimits">planarizeWithLimits</a> : GraphLimits.limits -&gt; GraphCsr.view -&gt; planarize_result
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

### <a name="type-kuratowski_kind"></a>`kuratowski_kind`

```sml
datatype kuratowski_kind =
    K5
  | K33
```

Minimal topological obstruction family certifying non-planarity.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-k5"></a>`K5` |  | Subdivision of the complete graph on 5 vertices. |
| <a name="con-k33"></a>`K33` |  | Subdivision of the complete bipartite graph on 3+3 vertices. |

### <a name="type-planarity_result"></a>`planarity_result`

```sml
datatype planarity_result =
    Planar of GraphEmbed.t
  | NonPlanar of {
      kuratowskiKind : kuratowski_kind,
      edges : (int * int) list
    }
```

Outcome of a self-certifying planarity test.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-planar"></a>`Planar` | `GraphEmbed.t` |  |
| <a name="con-nonplanar"></a>`NonPlanar` | `{ kuratowskiKind : kuratowski_kind, edges : (int * int) list }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-nonplanar.kuratowskikind"></a>`kuratowskiKind` | `kuratowski_kind` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-nonplanar.edges"></a>`edges` | `(int * int) list` |  |

### <a name="type-maximal_planar_result"></a>`maximal_planar_result`

```sml
type maximal_planar_result = {
  planar : GraphCsr.t,
  keptEdges : edge_id list,
  omittedEdges : edge_id list,
  embedding : GraphEmbed.t
}
```

Maximal planar subgraph extracted from an input graph view.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-maximal_planar_result.planar"></a>`planar` | `GraphCsr.t` |  |
| <a name="fld-maximal_planar_result.keptedges"></a>`keptEdges` | `edge_id list` |  |
| <a name="fld-maximal_planar_result.omittededges"></a>`omittedEdges` | `edge_id list` |  |
| <a name="fld-maximal_planar_result.embedding"></a>`embedding` | `GraphEmbed.t` |  |

### <a name="type-crossing_node"></a>`crossing_node`

```sml
type crossing_node = {
  node : node_id,
  edge1 : edge_id,
  edge2 : edge_id
}
```

Dummy vertex inserted where two original edges cross during planarization.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-crossing_node.node"></a>`node` | `node_id` |  |
| <a name="fld-crossing_node.edge1"></a>`edge1` | `edge_id` |  |
| <a name="fld-crossing_node.edge2"></a>`edge2` | `edge_id` |  |

### <a name="type-planarize_result"></a>`planarize_result`

```sml
type planarize_result = {
  planarGraph : GraphCsr.t,
  embedding : GraphEmbed.t,
  crossings : crossing_node list,
  edgeSegments : edge_id list vector
}
```

Planarized graph with crossing dummy nodes and verified planar DCEL embedding.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-planarize_result.planargraph"></a>`planarGraph` | `GraphCsr.t` |  |
| <a name="fld-planarize_result.embedding"></a>`embedding` | `GraphEmbed.t` |  |
| <a name="fld-planarize_result.crossings"></a>`crossings` | `crossing_node list` |  |
| <a name="fld-planarize_result.edgesegments"></a>`edgeSegments` | `edge_id list vector` |  |

### <a name="val-testplanarity"></a>`testPlanarity`

```sml
val testPlanarity : GraphCsr.view -> planarity_result
```

`testPlanarity vw` runs the iterative Boyer-Myrvold O(V) planarity test on `vw`.

Returns either a verified [`GraphEmbed.t`](../sig/GRAPH_EMBED.md#type-t) or an explicit [`K5`](#con-k5)/[`K33`](#con-k33) subdivision witness.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `LimitExceeded` if limits are exceeded.

**Example** `case testPlanarity (GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 1), (0, 2), (0, 3), (1, 2), (1, 3), (2, 3)]})) of Planar emb => GraphEmbed.verifyEuler emb | NonPlanar _ => false`

### <a name="val-testplanaritywithlimits"></a>`testPlanarityWithLimits`

```sml
val testPlanarityWithLimits : GraphLimits.limits -> GraphCsr.view -> planarity_result
```

`testPlanarityWithLimits lim vw` runs iterative Boyer-Myrvold planarity testing under `lim`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) on invalid limits or limit overflow.

### <a name="val-isplanar"></a>`isPlanar`

```sml
val isPlanar : GraphCsr.view -> bool
```

`isPlanar vw` returns `true` iff the undirected projection of `vw` is planar.

**Example** `not (isPlanar (GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 5, edges = [(0, 1), (0, 2), (0, 3), (0, 4), (1, 2), (1, 3), (1, 4), (2, 3), (2, 4), (3, 4)]})))`

### <a name="val-verifykuratowski"></a>`verifyKuratowski`

```sml
val verifyKuratowski : GraphCsr.view * {kuratowskiKind : kuratowski_kind, edges : (int * int) list} -> bool
```

`verifyKuratowski (vw, witness)` checks that `edges` form a valid [`K5`](#con-k5) or [`K33`](#con-k33) subdivision in `vw`.

**Example** `let val k5 = GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 5, edges = [(0, 1), (0, 2), (0, 3), (0, 4), (1, 2), (1, 3), (1, 4), (2, 3), (2, 4), (3, 4)]}) in case testPlanarity k5 of NonPlanar w => verifyKuratowski (k5, w) | Planar _ => false end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-verifykuratowski.kuratowskikind"></a>`kuratowskiKind` | `kuratowski_kind` |  |
| <a name="fld-verifykuratowski.edges"></a>`edges` | `(int * int) list` |  |

### <a name="val-maximalplanarsubgraph"></a>`maximalPlanarSubgraph`

```sml
val maximalPlanarSubgraph : GraphCsr.view -> maximal_planar_result
```

`maximalPlanarSubgraph vw` computes a maximal planar subgraph of `vw` and its embedding.

**Example** `let val k5 = GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 5, edges = [(0, 1), (0, 2), (0, 3), (0, 4), (1, 2), (1, 3), (1, 4), (2, 3), (2, 4), (3, 4)]}) val r = maximalPlanarSubgraph k5 in length (#keptEdges r) = 9 andalso length (#omittedEdges r) = 1 andalso GraphEmbed.verifyEuler (#embedding r) end`

### <a name="val-planarize"></a>`planarize`

```sml
val planarize : GraphCsr.view -> planarize_result
```

`planarize vw` embeds `vw` by edge re-insertion along shortest paths in [`GraphEmbed.dualGraph`](../sig/GRAPH_EMBED.md#val-dualgraph).

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `LimitExceeded` if crossings exceed [`GraphLimits.defaultLimits`](../sig/GRAPH_LIMITS.md#val-defaultlimits).

**Example** `let val k5 = GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 5, edges = [(0, 1), (0, 2), (0, 3), (0, 4), (1, 2), (1, 3), (1, 4), (2, 3), (2, 4), (3, 4)]}) val r = planarize k5 in length (#crossings r) = 1 andalso GraphEmbed.verifyEuler (#embedding r) end`

### <a name="val-planarizewithlimits"></a>`planarizeWithLimits`

```sml
val planarizeWithLimits : GraphLimits.limits -> GraphCsr.view -> planarize_result
```

`planarizeWithLimits lim vw` planarizes `vw` while enforcing `maxCrossings` and node/edge caps in `lim`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) on invalid limits or if crossings or sizes exceed `lim`.

---

<sub>Generated by runedoc from lib/graph/graph\_planar\_sig.sml; do not edit.</sub>
