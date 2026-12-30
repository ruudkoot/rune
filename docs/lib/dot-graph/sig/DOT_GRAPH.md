# signature DOT_GRAPH

[DOT Graph Bridge](../README.md) &rsaquo; Data formats &rsaquo; **DOT_GRAPH**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 6 of 6 entries documented |
| Tests | not listed |
| Source | [lib/dot/graph/dot\_graph\_sig.sml](../../../../lib/dot/graph/dot_graph_sig.sml) |

## Synopsis

```sml
signature DOT_GRAPH
structure DotGraph :> DOT_GRAPH
```

| Implementation |  | Source |
| --- | --- | --- |
| [`DotGraph`](../str/DotGraph.md) | Bidirectional conversion between `DotAst.graph` and `lib/graph`. | [lib/dot/graph/dot\_graph.sml](../../../../lib/dot/graph/dot_graph.sml) |

Bidirectional conversion between [`DotAst.graph`](../../dot/sig/DOT_AST.md#type-graph) and `lib/graph`'s
`(DotAttr.node_attrs, DotAttr.edge_attrs) Graph.t * GraphHierarchy.t`.

## Interface

<pre>
signature DOT_GRAPH =
sig
  type <a href="#type-conversion">conversion</a> = {
    <a href="#fld-conversion.graph">graph</a> : (DotAttr.node_attrs, DotAttr.edge_attrs) Graph.t,
    <a href="#fld-conversion.hierarchy">hierarchy</a> : GraphHierarchy.t,
    <a href="#fld-conversion.graphattrs">graphAttrs</a> : DotAttr.graph_attrs,
    <a href="#fld-conversion.nodenames">nodeNames</a> : string vector,
    <a href="#fld-conversion.nametonode">nameToNode</a> : Graph.node_id StringMap.map,
    <a href="#fld-conversion.clusternames">clusterNames</a> : string option vector,
    <a href="#fld-conversion.clusterattrs">clusterAttrs</a> : DotAttr.cluster_attrs vector
  }
  val <a href="#val-tographwithmap">toGraphWithMap</a> : DotAst.graph -&gt; conversion
  val <a href="#val-tographwithlimits">toGraphWithLimits</a> : DotLimits.limits -&gt; DotAst.graph -&gt; conversion
  val <a href="#val-tograph">toGraph</a> : DotAst.graph -&gt; (DotAttr.node_attrs, DotAttr.edge_attrs) Graph.t * GraphHierarchy.t
  val <a href="#val-fromgraph">fromGraph</a> : {
    <a href="#fld-fromgraph.kind">kind</a> : DotAst.graph_kind,
    <a href="#fld-fromgraph.strict">strict</a> : bool,
    <a href="#fld-fromgraph.id">id</a> : DotAst.id option,
    <a href="#fld-fromgraph.graphattrs">graphAttrs</a> : DotAttr.graph_attrs option,
    <a href="#fld-fromgraph.nodename">nodeName</a> : Graph.node_id * 'n -&gt; string,
    <a href="#fld-fromgraph.nodeattrs">nodeAttrs</a> : Graph.node_id * 'n -&gt; DotAst.attr list,
    <a href="#fld-fromgraph.edgeattrs">edgeAttrs</a> : Graph.edge_id * 'e -&gt; DotAst.attr list,
    <a href="#fld-fromgraph.hierarchy">hierarchy</a> : GraphHierarchy.t option,
    <a href="#fld-fromgraph.clustername">clusterName</a> : (GraphHierarchy.cluster_id -&gt; string option) option,
    <a href="#fld-fromgraph.clusterattrs">clusterAttrs</a> : (GraphHierarchy.cluster_id -&gt; DotAst.attr list) option
  } -&gt; ('n, 'e) Graph.t -&gt; DotAst.graph
  val <a href="#val-fromattrgraph">fromAttrGraph</a> : {
    <a href="#fld-fromattrgraph.kind">kind</a> : DotAst.graph_kind,
    <a href="#fld-fromattrgraph.strict">strict</a> : bool,
    <a href="#fld-fromattrgraph.id">id</a> : DotAst.id option,
    <a href="#fld-fromattrgraph.graphattrs">graphAttrs</a> : DotAttr.graph_attrs
  } -&gt; (DotAttr.node_attrs, DotAttr.edge_attrs) Graph.t * GraphHierarchy.t -&gt; DotAst.graph
end
</pre>

### <a name="type-conversion"></a>`conversion`

```sml
type conversion = {
  graph : (DotAttr.node_attrs, DotAttr.edge_attrs) Graph.t,
  hierarchy : GraphHierarchy.t,
  graphAttrs : DotAttr.graph_attrs,
  nodeNames : string vector,
  nameToNode : Graph.node_id StringMap.map,
  clusterNames : string option vector,
  clusterAttrs : DotAttr.cluster_attrs vector
}
```

Full conversion result including node/cluster name tables and graph attributes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-conversion.graph"></a>`graph` | `(DotAttr.node_attrs, DotAttr.edge_attrs) Graph.t` |  |
| <a name="fld-conversion.hierarchy"></a>`hierarchy` | `GraphHierarchy.t` |  |
| <a name="fld-conversion.graphattrs"></a>`graphAttrs` | `DotAttr.graph_attrs` |  |
| <a name="fld-conversion.nodenames"></a>`nodeNames` | `string vector` |  |
| <a name="fld-conversion.nametonode"></a>`nameToNode` | `Graph.node_id StringMap.map` |  |
| <a name="fld-conversion.clusternames"></a>`clusterNames` | `string option vector` |  |
| <a name="fld-conversion.clusterattrs"></a>`clusterAttrs` | `DotAttr.cluster_attrs vector` |  |

### <a name="val-tographwithmap"></a>`toGraphWithMap`

```sml
val toGraphWithMap : DotAst.graph -> conversion
```

`toGraphWithMap g` converts a [`DotAst.graph`](../../dot/sig/DOT_AST.md#type-graph) into a [`Graph.t`](../../graph/sig/GRAPH.md#type-t), [`GraphHierarchy.t`](../../graph/sig/GRAPH_HIERARCHY.md#type-t),
and node/cluster metadata under [`DotLimits.defaultLimits`](../../dot/sig/DOT_LIMITS.md#val-defaultlimits).

Expands chained edges (`a -> b -> c`), subgraph endpoints (`{a b} -> {c d}`),
scoped `node`/`edge`/`graph` default attributes, port/compass suffixes, and
`strict` edge deduplication.

**Raises** [`DotError.DotError`](../../dot/sig/DOT_ERROR.md#exn-doterror) on exceeded limits, mismatched edge operators, or invalid attribute values.

### <a name="val-tographwithlimits"></a>`toGraphWithLimits`

```sml
val toGraphWithLimits : DotLimits.limits -> DotAst.graph -> conversion
```

`toGraphWithLimits lim g` converts `g` while enforcing `lim`.

**Raises** [`DotError.DotError`](../../dot/sig/DOT_ERROR.md#exn-doterror) on invalid limits, exceeded limits, mismatched edge operators, or invalid attribute values.

### <a name="val-tograph"></a>`toGraph`

```sml
val toGraph : DotAst.graph -> (DotAttr.node_attrs, DotAttr.edge_attrs) Graph.t * GraphHierarchy.t
```

`toGraph g` converts `g` into `(graph, hierarchy)`.

**Raises** [`DotError.DotError`](../../dot/sig/DOT_ERROR.md#exn-doterror) on exceeded limits, mismatched edge operators, or invalid attribute values.

**Example** `let val (gr, _) = DotGraph.toGraph (DotParse.parse "digraph G { a -> b; }") val r = DotGraph.toGraphWithMap (DotParse.parse "digraph G { a -> b; }") in Vector.length (#nodeNames r) = 2 end`

### <a name="val-fromgraph"></a>`fromGraph`

```sml
val fromGraph : {
  kind : DotAst.graph_kind,
  strict : bool,
  id : DotAst.id option,
  graphAttrs : DotAttr.graph_attrs option,
  nodeName : Graph.node_id * 'n -> string,
  nodeAttrs : Graph.node_id * 'n -> DotAst.attr list,
  edgeAttrs : Graph.edge_id * 'e -> DotAst.attr list,
  hierarchy : GraphHierarchy.t option,
  clusterName : (GraphHierarchy.cluster_id -> string option) option,
  clusterAttrs : (GraphHierarchy.cluster_id -> DotAst.attr list) option
} -> ('n, 'e) Graph.t -> DotAst.graph
```

`fromGraph spec g` converts an arbitrary `('n, 'e) Graph.t` into a [`DotAst.graph`](../../dot/sig/DOT_AST.md#type-graph).

Uses the provided node naming, attribute, and optional cluster hierarchy callbacks.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromgraph.kind"></a>`kind` | `DotAst.graph_kind` |  |
| <a name="fld-fromgraph.strict"></a>`strict` | `bool` |  |
| <a name="fld-fromgraph.id"></a>`id` | `DotAst.id option` |  |
| <a name="fld-fromgraph.graphattrs"></a>`graphAttrs` | `DotAttr.graph_attrs option` |  |
| <a name="fld-fromgraph.nodename"></a>`nodeName` | `Graph.node_id * 'n -> string` |  |
| <a name="fld-fromgraph.nodeattrs"></a>`nodeAttrs` | `Graph.node_id * 'n -> DotAst.attr list` |  |
| <a name="fld-fromgraph.edgeattrs"></a>`edgeAttrs` | `Graph.edge_id * 'e -> DotAst.attr list` |  |
| <a name="fld-fromgraph.hierarchy"></a>`hierarchy` | `GraphHierarchy.t option` |  |
| <a name="fld-fromgraph.clustername"></a>`clusterName` | `(GraphHierarchy.cluster_id -> string option) option` |  |
| <a name="fld-fromgraph.clusterattrs"></a>`clusterAttrs` | `(GraphHierarchy.cluster_id -> DotAst.attr list) option` |  |

### <a name="val-fromattrgraph"></a>`fromAttrGraph`

```sml
val fromAttrGraph : {
  kind : DotAst.graph_kind,
  strict : bool,
  id : DotAst.id option,
  graphAttrs : DotAttr.graph_attrs
} -> (DotAttr.node_attrs, DotAttr.edge_attrs) Graph.t * GraphHierarchy.t -> DotAst.graph
```

`fromAttrGraph spec (g, h)` converts `(DotAttr.node_attrs, DotAttr.edge_attrs) Graph.t * GraphHierarchy.t`
back into a [`DotAst.graph`](../../dot/sig/DOT_AST.md#type-graph).

**Example** `let val g = DotParse.parse "digraph G { a -> b; }" val gh = DotGraph.toGraph g val g2 = DotGraph.fromAttrGraph {kind = DotAst.DigraphKind, strict = false, id = SOME (DotAst.Ident "G"), graphAttrs = DotAttr.defaultGraphAttrs} gh in length (#stmts g2) >= 3 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromattrgraph.kind"></a>`kind` | `DotAst.graph_kind` |  |
| <a name="fld-fromattrgraph.strict"></a>`strict` | `bool` |  |
| <a name="fld-fromattrgraph.id"></a>`id` | `DotAst.id option` |  |
| <a name="fld-fromattrgraph.graphattrs"></a>`graphAttrs` | `DotAttr.graph_attrs` |  |

---

<sub>Generated by runedoc from lib/dot/graph/dot\_graph\_sig.sml; do not edit.</sub>
