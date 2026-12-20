# signature GRAPH_BUILDER

[Graph](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **GRAPH_BUILDER**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 26 of 26 entries documented |
| Tests | not listed |
| Source | [lib/graph/graph\_builder\_sig.sml](../../../../lib/graph/graph_builder_sig.sml) |

## Synopsis

```sml
signature GRAPH_BUILDER
structure GraphBuilder :> GRAPH_BUILDER
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GraphBuilder`](../str/GraphBuilder.md) | High-throughput mutable graph builder backed by dense DynArrays, free-lists, and O(1) intrusive doubly-linked incidence chains. | [lib/graph/graph\_builder.sml](../../../../lib/graph/graph_builder.sml) |

High-throughput mutable graph builder with dense free-lists and O(V + E) freeze.

## Interface

<pre>
signature GRAPH_BUILDER =
sig
  type <a href="#type-node_id">node_id</a> = int
  type <a href="#type-edge_id">edge_id</a> = int
  type ('n, 'e) <a href="#type-t">t</a>
  val <a href="#val-new">new</a> : GraphCsr.direction -&gt; ('n, 'e) t
  val <a href="#val-newwithlimits">newWithLimits</a> : GraphLimits.limits -&gt; GraphCsr.direction -&gt; ('n, 'e) t
  val <a href="#val-direction">direction</a> : ('n, 'e) t -&gt; GraphCsr.direction
  val <a href="#val-limits">limits</a> : ('n, 'e) t -&gt; GraphLimits.limits
  val <a href="#val-nodecount">nodeCount</a> : ('n, 'e) t -&gt; int
  val <a href="#val-edgecount">edgeCount</a> : ('n, 'e) t -&gt; int
  val <a href="#val-hasnode">hasNode</a> : ('n, 'e) t * node_id -&gt; bool
  val <a href="#val-hasedge">hasEdge</a> : ('n, 'e) t * edge_id -&gt; bool
  val <a href="#val-nodelabel">nodeLabel</a> : ('n, 'e) t * node_id -&gt; 'n
  val <a href="#val-edgeinfo">edgeInfo</a> : ('n, 'e) t * edge_id -&gt; {<a href="#fld-edgeinfo.src">src</a> : node_id, <a href="#fld-edgeinfo.dst">dst</a> : node_id, <a href="#fld-edgeinfo.data">data</a> : 'e, <a href="#fld-edgeinfo.directed">directed</a> : bool}
  val <a href="#val-addnode">addNode</a> : ('n, 'e) t * 'n -&gt; node_id
  val <a href="#val-addnodes">addNodes</a> : ('n, 'e) t * 'n list -&gt; node_id list
  val <a href="#val-addedge">addEdge</a> : ('n, 'e) t * {<a href="#fld-addedge.src">src</a> : node_id, <a href="#fld-addedge.dst">dst</a> : node_id, <a href="#fld-addedge.data">data</a> : 'e} -&gt; edge_id
  val <a href="#val-adddirectededge">addDirectedEdge</a> : ('n, 'e) t * {<a href="#fld-adddirectededge.src">src</a> : node_id, <a href="#fld-adddirectededge.dst">dst</a> : node_id, <a href="#fld-adddirectededge.data">data</a> : 'e} -&gt; edge_id
  val <a href="#val-addundirectededge">addUndirectedEdge</a> : ('n, 'e) t * {<a href="#fld-addundirectededge.src">src</a> : node_id, <a href="#fld-addundirectededge.dst">dst</a> : node_id, <a href="#fld-addundirectededge.data">data</a> : 'e} -&gt; edge_id
  val <a href="#val-addedges">addEdges</a> : ('n, 'e) t * {<a href="#fld-addedges.src">src</a> : node_id, <a href="#fld-addedges.dst">dst</a> : node_id, <a href="#fld-addedges.data">data</a> : 'e} list -&gt; edge_id list
  val <a href="#val-removenode">removeNode</a> : ('n, 'e) t * node_id -&gt; unit
  val <a href="#val-removeedge">removeEdge</a> : ('n, 'e) t * edge_id -&gt; unit
  val <a href="#val-contractedge">contractEdge</a> : ('n, 'e) t * edge_id * ('n * 'n -&gt; 'n) -&gt; unit
  val <a href="#val-compact">compact</a> : ('n, 'e) t -&gt; unit
  val <a href="#val-clear">clear</a> : ('n, 'e) t -&gt; unit
  val <a href="#val-freeze">freeze</a> : ('n, 'e) t -&gt; ('n, 'e) Graph.t
  val <a href="#val-freezecsr">freezeCsr</a> : ('n, 'e) t * ('e -&gt; real) -&gt; GraphCsr.t
end
</pre>

### <a name="type-node_id"></a>`node_id`

```sml
type node_id = int
```

Vertex identifier within a [`GraphBuilder.t`](#type-t).

### <a name="type-edge_id"></a>`edge_id`

```sml
type edge_id = int
```

Edge identifier within a [`GraphBuilder.t`](#type-t).

### <a name="type-t"></a>`t`

```sml
type ('n, 'e) t
```

Mutable graph builder with node labels `'n` and edge payloads `'e`.

### <a name="val-new"></a>`new`

```sml
val new : GraphCsr.direction -> ('n, 'e) t
```

`new dir` allocates an empty mutable graph builder with default resource limits.

**Example** `nodeCount (new GraphCsr.Directed) = 0`

### <a name="val-newwithlimits"></a>`newWithLimits`

```sml
val newWithLimits : GraphLimits.limits -> GraphCsr.direction -> ('n, 'e) t
```

`newWithLimits lim dir` allocates an empty mutable graph builder enforcing `lim`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if any limit in `lim` is negative.

### <a name="val-direction"></a>`direction`

```sml
val direction : ('n, 'e) t -> GraphCsr.direction
```

`direction b` returns the directionality mode of `b`.

### <a name="val-limits"></a>`limits`

```sml
val limits : ('n, 'e) t -> GraphLimits.limits
```

`limits b` returns the resource limits enforced by `b`.

### <a name="val-nodecount"></a>`nodeCount`

```sml
val nodeCount : ('n, 'e) t -> int
```

`nodeCount b` returns the current number of active vertices in `b` in O(1) time.

### <a name="val-edgecount"></a>`edgeCount`

```sml
val edgeCount : ('n, 'e) t -> int
```

`edgeCount b` returns the current number of active edges in `b` in O(1) time.

### <a name="val-hasnode"></a>`hasNode`

```sml
val hasNode : ('n, 'e) t * node_id -> bool
```

`hasNode (b, u)` is `true` iff vertex `u` is currently active in `b`.

### <a name="val-hasedge"></a>`hasEdge`

```sml
val hasEdge : ('n, 'e) t * edge_id -> bool
```

`hasEdge (b, e)` is `true` iff edge `e` is currently active in `b`.

### <a name="val-nodelabel"></a>`nodeLabel`

```sml
val nodeLabel : ('n, 'e) t * node_id -> 'n
```

`nodeLabel (b, u)` returns the label of active vertex `u`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidNode` if `u` is inactive or out of range.

### <a name="val-edgeinfo"></a>`edgeInfo`

```sml
val edgeInfo : ('n, 'e) t * edge_id -> {src : node_id, dst : node_id, data : 'e, directed : bool}
```

`edgeInfo (b, e)` returns the endpoints, payload, and direction flag of active edge `e`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidEdge` if `e` is inactive or out of range.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-edgeinfo.src"></a>`src` | `node_id` |  |
| <a name="fld-edgeinfo.dst"></a>`dst` | `node_id` |  |
| <a name="fld-edgeinfo.data"></a>`data` | `'e` |  |
| <a name="fld-edgeinfo.directed"></a>`directed` | `bool` |  |

### <a name="val-addnode"></a>`addNode`

```sml
val addNode : ('n, 'e) t * 'n -> node_id
```

`addNode (b, lbl)` inserts a vertex labeled `lbl` (reusing freed slots) and returns its id.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `LimitExceeded` if `maxNodes` is exceeded.

**Example** `let val b = new GraphCsr.Undirected val u = addNode (b, "x") in nodeLabel (b, u) = "x" end`

### <a name="val-addnodes"></a>`addNodes`

```sml
val addNodes : ('n, 'e) t * 'n list -> node_id list
```

`addNodes (b, lbls)` batch-inserts vertices for `lbls` and returns their assigned ids in order.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `LimitExceeded` if `maxNodes` is exceeded.

### <a name="val-addedge"></a>`addEdge`

```sml
val addEdge : ('n, 'e) t * {src : node_id, dst : node_id, data : 'e} -> edge_id
```

`addEdge (b, {src, dst, data})` inserts an edge using `b`'s default directionality.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) on invalid endpoints or exceeded `maxEdges`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addedge.src"></a>`src` | `node_id` |  |
| <a name="fld-addedge.dst"></a>`dst` | `node_id` |  |
| <a name="fld-addedge.data"></a>`data` | `'e` |  |

### <a name="val-adddirectededge"></a>`addDirectedEdge`

```sml
val addDirectedEdge : ('n, 'e) t * {src : node_id, dst : node_id, data : 'e} -> edge_id
```

`addDirectedEdge (b, {src, dst, data})` inserts a directed edge into a `Directed` or `Mixed` builder.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) if `b` is `Undirected`, endpoints are invalid, or `maxEdges` is exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-adddirectededge.src"></a>`src` | `node_id` |  |
| <a name="fld-adddirectededge.dst"></a>`dst` | `node_id` |  |
| <a name="fld-adddirectededge.data"></a>`data` | `'e` |  |

### <a name="val-addundirectededge"></a>`addUndirectedEdge`

```sml
val addUndirectedEdge : ('n, 'e) t * {src : node_id, dst : node_id, data : 'e} -> edge_id
```

`addUndirectedEdge (b, {src, dst, data})` inserts an undirected edge into an `Undirected` or `Mixed` builder.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) if `b` is `Directed`, endpoints are invalid, or `maxEdges` is exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addundirectededge.src"></a>`src` | `node_id` |  |
| <a name="fld-addundirectededge.dst"></a>`dst` | `node_id` |  |
| <a name="fld-addundirectededge.data"></a>`data` | `'e` |  |

### <a name="val-addedges"></a>`addEdges`

```sml
val addEdges : ('n, 'e) t * {src : node_id, dst : node_id, data : 'e} list -> edge_id list
```

`addEdges (b, specs)` batch-inserts edges using `b`'s default directionality and returns their ids.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) on invalid endpoints or exceeded `maxEdges`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addedges.src"></a>`src` | `node_id` |  |
| <a name="fld-addedges.dst"></a>`dst` | `node_id` |  |
| <a name="fld-addedges.data"></a>`data` | `'e` |  |

### <a name="val-removenode"></a>`removeNode`

```sml
val removeNode : ('n, 'e) t * node_id -> unit
```

`removeNode (b, u)` removes vertex `u` and all incident edges, pushing freed slots onto free-lists.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidNode` if `u` is inactive or out of range.

### <a name="val-removeedge"></a>`removeEdge`

```sml
val removeEdge : ('n, 'e) t * edge_id -> unit
```

`removeEdge (b, e)` removes edge `e` in O(1) time and returns its slot to the free-list.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidEdge` if `e` is inactive or out of range.

### <a name="val-contractedge"></a>`contractEdge`

```sml
val contractEdge : ('n, 'e) t * edge_id * ('n * 'n -> 'n) -> unit
```

`contractEdge (b, e, merge)` contracts `e = (u, v)` into `u` with label `merge (lu, lv)`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidEdge` if `e` is inactive or out of range.

### <a name="val-compact"></a>`compact`

```sml
val compact : ('n, 'e) t -> unit
```

`compact b` renumbers active vertices and edges densely to `0 .. count - 1` and clears free-lists.

### <a name="val-clear"></a>`clear`

```sml
val clear : ('n, 'e) t -> unit
```

`clear b` removes all vertices and edges while keeping the builder ready for reuse.

### <a name="val-freeze"></a>`freeze`

```sml
val freeze : ('n, 'e) t -> ('n, 'e) Graph.t
```

`freeze b` snapshots `b` as an immutable [`Graph.t`](../sig/GRAPH.md#type-t) preserving active vertex ids.

### <a name="val-freezecsr"></a>`freezeCsr`

```sml
val freezeCsr : ('n, 'e) t * ('e -> real) -> GraphCsr.t
```

`freezeCsr (b, weightFn)` compacts `b` directly into a [`GraphCsr.t`](../sig/GRAPH_CSR.md#type-t) in O(V + E) time.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `weightFn` returns a non-finite weight.

---

<sub>Generated by runedoc from lib/graph/graph\_builder\_sig.sml; do not edit.</sub>
