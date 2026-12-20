# signature GRAPH_HYPER

[Graph](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **GRAPH_HYPER**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 20 of 20 entries documented |
| Tests | not listed |
| Source | [lib/graph/graph\_hyper\_sig.sml](../../../../lib/graph/graph_hyper_sig.sml) |

## Synopsis

```sml
signature GRAPH_HYPER
structure GraphHyper :> GRAPH_HYPER
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GraphHyper`](../str/GraphHyper.md) | Hypergraph representation with clique, star, and Levi bipartite expansions. | [lib/graph/graph\_hyper.sml](../../../../lib/graph/graph_hyper.sml) |

Hypergraph representation with clique, star, and Levi bipartite expansions.

## Interface

<pre>
signature GRAPH_HYPER =
sig
  type <a href="#type-node_id">node_id</a> = int
  type <a href="#type-hyperedge_id">hyperedge_id</a> = int
  datatype <a href="#type-direction">direction</a> =
      <a href="#con-undirected">Undirected</a>
    | <a href="#con-directed">Directed</a>
  datatype ('n, 'e) <a href="#type-star_node">star_node</a> =
      <a href="#con-hypervertex">HyperVertex</a> of node_id * 'n
    | <a href="#con-hyperdummy">HyperDummy</a> of hyperedge_id * 'e
  datatype <a href="#type-levi_role">levi_role</a> =
      <a href="#con-incidence">Incidence</a>
    | <a href="#con-sourceincidence">SourceIncidence</a>
    | <a href="#con-targetincidence">TargetIncidence</a>
  type ('n, 'e) <a href="#type-t">t</a>
  val <a href="#val-empty">empty</a> : direction -&gt; ('n, 'e) t
  val <a href="#val-fromhyperedges">fromHyperedges</a> : direction -&gt; {
    <a href="#fld-fromhyperedges.nodes">nodes</a> : 'n list,
    <a href="#fld-fromhyperedges.hyperedges">hyperedges</a> : {sources : int list, targets : int list, data : 'e} list
  } -&gt; ('n, 'e) t
  val <a href="#val-direction">direction</a> : ('n, 'e) t -&gt; direction
  val <a href="#val-nodecount">nodeCount</a> : ('n, 'e) t -&gt; int
  val <a href="#val-hyperedgecount">hyperedgeCount</a> : ('n, 'e) t -&gt; int
  val <a href="#val-nodelabel">nodeLabel</a> : ('n, 'e) t * node_id -&gt; 'n
  val <a href="#val-hyperedgeinfo">hyperedgeInfo</a> : ('n, 'e) t * hyperedge_id -&gt; {<a href="#fld-hyperedgeinfo.sources">sources</a> : node_id list, <a href="#fld-hyperedgeinfo.targets">targets</a> : node_id list, <a href="#fld-hyperedgeinfo.data">data</a> : 'e}
  val <a href="#val-addnode">addNode</a> : ('n, 'e) t * 'n -&gt; ('n, 'e) t * node_id
  val <a href="#val-addhyperedge">addHyperedge</a> : ('n, 'e) t * {<a href="#fld-addhyperedge.sources">sources</a> : node_id list, <a href="#fld-addhyperedge.targets">targets</a> : node_id list, <a href="#fld-addhyperedge.data">data</a> : 'e} -&gt; ('n, 'e) t * hyperedge_id
  val <a href="#val-incidenthyperedges">incidentHyperedges</a> : ('n, 'e) t * node_id -&gt; hyperedge_id list
  val <a href="#val-hyperedgenodes">hyperedgeNodes</a> : ('n, 'e) t * hyperedge_id -&gt; node_id list
  val <a href="#val-tocliquegraph">toCliqueGraph</a> : ('n, 'e) t -&gt; ('n, hyperedge_id * 'e) Graph.t
  val <a href="#val-tostargraph">toStarGraph</a> : ('n, 'e) t -&gt; (('n, 'e) star_node, unit) Graph.t
  val <a href="#val-tolevibipartite">toLeviBipartite</a> : ('n, 'e) t -&gt; (('n, 'e) star_node, levi_role) Graph.t
end
</pre>

### <a name="type-node_id"></a>`node_id`

```sml
type node_id = int
```

Vertex identifier within a hypergraph.

### <a name="type-hyperedge_id"></a>`hyperedge_id`

```sml
type hyperedge_id = int
```

Hyperedge identifier within a hypergraph.

### <a name="type-direction"></a>`direction`

```sml
datatype direction =
    Undirected
  | Directed
```

Directionality mode for hyperedges.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-undirected"></a>`Undirected` |  | Hyperedges are unordered vertex subsets. |
| <a name="con-directed"></a>`Directed` |  | Hyperedges map a source subset to a target subset. |

### <a name="type-star_node"></a>`star_node`

```sml
datatype ('n, 'e) star_node =
    HyperVertex of node_id * 'n
  | HyperDummy of hyperedge_id * 'e
```

Vertex tag for [`toStarGraph`](#val-tostargraph) and [`toLeviBipartite`](#val-tolevibipartite) bipartite expansions.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-hypervertex"></a>`HyperVertex` | `node_id * 'n` | Original hypergraph vertex. |
| <a name="con-hyperdummy"></a>`HyperDummy` | `hyperedge_id * 'e` | Dummy hub vertex representing a hyperedge. |

### <a name="type-levi_role"></a>`levi_role`

```sml
datatype levi_role =
    Incidence
  | SourceIncidence
  | TargetIncidence
```

Edge incidence role in [`toLeviBipartite`](#val-tolevibipartite).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-incidence"></a>`Incidence` |  | Undirected vertex-hyperedge incidence. |
| <a name="con-sourceincidence"></a>`SourceIncidence` |  | Directed source vertex to hyperedge hub. |
| <a name="con-targetincidence"></a>`TargetIncidence` |  | Directed hyperedge hub to target vertex. |

### <a name="type-t"></a>`t`

```sml
type ('n, 'e) t
```

Immutable polymorphic hypergraph with node labels `'n` and hyperedge payloads `'e`.

### <a name="val-empty"></a>`empty`

```sml
val empty : direction -> ('n, 'e) t
```

`empty dir` returns an empty hypergraph with directionality `dir`.

**Example** `nodeCount (empty Undirected) = 0 andalso hyperedgeCount (empty Undirected) = 0`

### <a name="val-fromhyperedges"></a>`fromHyperedges`

```sml
val fromHyperedges : direction -> {
  nodes : 'n list,
  hyperedges : {sources : int list, targets : int list, data : 'e} list
} -> ('n, 'e) t
```

`fromHyperedges dir spec` constructs a hypergraph from node labels and 0-based hyperedges.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) on out-of-range node indices or exceeded [`GraphLimits`](../str/GraphLimits.md).

**Example** `hyperedgeCount (fromHyperedges Undirected {nodes = ["a", "b", "c"], hyperedges = [{sources = [0, 1, 2], targets = [], data = 1}]}) = 1`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromhyperedges.nodes"></a>`nodes` | `'n list` |  |
| <a name="fld-fromhyperedges.hyperedges"></a>`hyperedges` | `{sources : int list, targets : int list, data : 'e} list` |  |

### <a name="val-direction"></a>`direction`

```sml
val direction : ('n, 'e) t -> direction
```

`direction h` returns the hyperedge directionality mode of `h`.

### <a name="val-nodecount"></a>`nodeCount`

```sml
val nodeCount : ('n, 'e) t -> int
```

`nodeCount h` returns the number of vertices in `h`.

### <a name="val-hyperedgecount"></a>`hyperedgeCount`

```sml
val hyperedgeCount : ('n, 'e) t -> int
```

`hyperedgeCount h` returns the number of hyperedges in `h`.

### <a name="val-nodelabel"></a>`nodeLabel`

```sml
val nodeLabel : ('n, 'e) t * node_id -> 'n
```

`nodeLabel (h, u)` returns the label of vertex `u`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidNode` if `u` is out of range.

### <a name="val-hyperedgeinfo"></a>`hyperedgeInfo`

```sml
val hyperedgeInfo : ('n, 'e) t * hyperedge_id -> {sources : node_id list, targets : node_id list, data : 'e}
```

`hyperedgeInfo (h, he)` returns the deduplicated sources, targets, and payload of `he`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidEdge` if `he` is out of range.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hyperedgeinfo.sources"></a>`sources` | `node_id list` |  |
| <a name="fld-hyperedgeinfo.targets"></a>`targets` | `node_id list` |  |
| <a name="fld-hyperedgeinfo.data"></a>`data` | `'e` |  |

### <a name="val-addnode"></a>`addNode`

```sml
val addNode : ('n, 'e) t * 'n -> ('n, 'e) t * node_id
```

`addNode (h, lbl)` inserts a new vertex labeled `lbl`, returning `(h', newId)`.

### <a name="val-addhyperedge"></a>`addHyperedge`

```sml
val addHyperedge : ('n, 'e) t * {sources : node_id list, targets : node_id list, data : 'e} -> ('n, 'e) t * hyperedge_id
```

`addHyperedge (h, spec)` inserts a hyperedge connecting `sources` and `targets`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidNode` if any endpoint vertex is absent.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addhyperedge.sources"></a>`sources` | `node_id list` |  |
| <a name="fld-addhyperedge.targets"></a>`targets` | `node_id list` |  |
| <a name="fld-addhyperedge.data"></a>`data` | `'e` |  |

### <a name="val-incidenthyperedges"></a>`incidentHyperedges`

```sml
val incidentHyperedges : ('n, 'e) t * node_id -> hyperedge_id list
```

`incidentHyperedges (h, u)` returns all hyperedge identifiers containing vertex `u`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidNode` if `u` is absent.

### <a name="val-hyperedgenodes"></a>`hyperedgeNodes`

```sml
val hyperedgeNodes : ('n, 'e) t * hyperedge_id -> node_id list
```

`hyperedgeNodes (h, he)` returns all unique member vertices of hyperedge `he`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidEdge` if `he` is absent.

### <a name="val-tocliquegraph"></a>`toCliqueGraph`

```sml
val toCliqueGraph : ('n, 'e) t -> ('n, hyperedge_id * 'e) Graph.t
```

`toCliqueGraph h` expands each hyperedge into a clique (or complete bipartite directed edges).

**Example** `Graph.edgeCount (toCliqueGraph (fromHyperedges Undirected {nodes = [0, 1, 2], hyperedges = [{sources = [0, 1, 2], targets = [], data = ()}]})) = 3`

### <a name="val-tostargraph"></a>`toStarGraph`

```sml
val toStarGraph : ('n, 'e) t -> (('n, 'e) star_node, unit) Graph.t
```

`toStarGraph h` expands each hyperedge into a dummy hub connected to its member vertices.

**Example** `Graph.nodeCount (toStarGraph (fromHyperedges Undirected {nodes = [0, 1, 2], hyperedges = [{sources = [0, 1, 2], targets = [], data = ()}]})) = 4`

### <a name="val-tolevibipartite"></a>`toLeviBipartite`

```sml
val toLeviBipartite : ('n, 'e) t -> (('n, 'e) star_node, levi_role) Graph.t
```

`toLeviBipartite h` constructs the Levi bipartite incidence graph labeled with [`levi_role`](#type-levi_role).

**Example** `Graph.edgeCount (toLeviBipartite (fromHyperedges Directed {nodes = [0, 1], hyperedges = [{sources = [0], targets = [1], data = ()}]})) = 2`

---

<sub>Generated by runedoc from lib/graph/graph\_hyper\_sig.sml; do not edit.</sub>
