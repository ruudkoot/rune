# signature GRAPH

[Graph](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **GRAPH**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 59 of 59 entries documented |
| Tests | not listed |
| Source | [lib/graph/graph\_sig.sml](../../../../lib/graph/graph_sig.sml) |

## Synopsis

```sml
signature GRAPH
structure Graph :> GRAPH
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Graph`](../str/Graph.md) | Ergonomic immutable polymorphic graphs (`Directed`, `Undirected`, `Mixed`) backed by persistent AVL maps and sets. | [lib/graph/graph.sml](../../../../lib/graph/graph.sml) |

Ergonomic immutable polymorphic graphs (`Directed`, `Undirected`, `Mixed`)
with parallel edges, self-loops, algebraic combinators, and CSR conversion.

## Interface

<pre>
signature GRAPH =
sig
  datatype <a href="#type-direction">direction</a> = datatype GraphCsr.direction
  datatype ('e1, 'e2) <a href="#type-product_edge">product_edge</a> =
      <a href="#con-leftedge">LeftEdge</a> of 'e1
    | <a href="#con-rightedge">RightEdge</a> of 'e2
  type <a href="#type-node_id">node_id</a> = int
  type <a href="#type-edge_id">edge_id</a> = int
  type ('n, 'e) <a href="#type-t">t</a>
  val <a href="#val-empty">empty</a> : direction -&gt; ('n, 'e) t
  val <a href="#val-emptywithlimits">emptyWithLimits</a> : GraphLimits.limits -&gt; direction -&gt; ('n, 'e) t
  val <a href="#val-fromedges">fromEdges</a> : direction -&gt; {<a href="#fld-fromedges.nodes">nodes</a> : 'n list, <a href="#fld-fromedges.edges">edges</a> : (int * int * 'e) list} -&gt; ('n, 'e) t
  val <a href="#val-fromedgeswithlimits">fromEdgesWithLimits</a> : GraphLimits.limits -&gt; direction -&gt; {
    <a href="#fld-fromedgeswithlimits.nodes">nodes</a> : 'n list,
    <a href="#fld-fromedgeswithlimits.edges">edges</a> : (int * int * 'e) list
  } -&gt; ('n, 'e) t
  val <a href="#val-frommixededges">fromMixedEdges</a> : {
    <a href="#fld-frommixededges.nodes">nodes</a> : 'n list,
    <a href="#fld-frommixededges.edges">edges</a> : {src : int, dst : int, data : 'e, directed : bool} list
  } -&gt; ('n, 'e) t
  val <a href="#val-direction">direction</a> : ('n, 'e) t -&gt; direction
  val <a href="#val-limits">limits</a> : ('n, 'e) t -&gt; GraphLimits.limits
  val <a href="#val-isempty">isEmpty</a> : ('n, 'e) t -&gt; bool
  val <a href="#val-nodecount">nodeCount</a> : ('n, 'e) t -&gt; int
  val <a href="#val-edgecount">edgeCount</a> : ('n, 'e) t -&gt; int
  val <a href="#val-hasnode">hasNode</a> : ('n, 'e) t * node_id -&gt; bool
  val <a href="#val-hasedge">hasEdge</a> : ('n, 'e) t * edge_id -&gt; bool
  val <a href="#val-nodelabel">nodeLabel</a> : ('n, 'e) t * node_id -&gt; 'n
  val <a href="#val-findnode">findNode</a> : ('n, 'e) t * node_id -&gt; 'n option
  val <a href="#val-edgeinfo">edgeInfo</a> : ('n, 'e) t * edge_id -&gt; {<a href="#fld-edgeinfo.src">src</a> : node_id, <a href="#fld-edgeinfo.dst">dst</a> : node_id, <a href="#fld-edgeinfo.data">data</a> : 'e, <a href="#fld-edgeinfo.directed">directed</a> : bool}
  val <a href="#val-findedge">findEdge</a> : ('n, 'e) t * edge_id -&gt; {<a href="#fld-findedge.src">src</a> : node_id, <a href="#fld-findedge.dst">dst</a> : node_id, <a href="#fld-findedge.data">data</a> : 'e, <a href="#fld-findedge.directed">directed</a> : bool} option
  val <a href="#val-edgeendpoints">edgeEndpoints</a> : ('n, 'e) t * edge_id -&gt; node_id * node_id
  val <a href="#val-edgedata">edgeData</a> : ('n, 'e) t * edge_id -&gt; 'e
  val <a href="#val-edgedirected">edgeDirected</a> : ('n, 'e) t * edge_id -&gt; bool
  val <a href="#val-addnode">addNode</a> : ('n, 'e) t * 'n -&gt; ('n, 'e) t * node_id
  val <a href="#val-addnodewithid">addNodeWithId</a> : ('n, 'e) t * node_id * 'n -&gt; ('n, 'e) t
  val <a href="#val-addedge">addEdge</a> : ('n, 'e) t * {<a href="#fld-addedge.src">src</a> : node_id, <a href="#fld-addedge.dst">dst</a> : node_id, <a href="#fld-addedge.data">data</a> : 'e} -&gt; ('n, 'e) t * edge_id
  val <a href="#val-adddirectededge">addDirectedEdge</a> : ('n, 'e) t * {<a href="#fld-adddirectededge.src">src</a> : node_id, <a href="#fld-adddirectededge.dst">dst</a> : node_id, <a href="#fld-adddirectededge.data">data</a> : 'e} -&gt; ('n, 'e) t * edge_id
  val <a href="#val-addundirectededge">addUndirectedEdge</a> : ('n, 'e) t * {<a href="#fld-addundirectededge.src">src</a> : node_id, <a href="#fld-addundirectededge.dst">dst</a> : node_id, <a href="#fld-addundirectededge.data">data</a> : 'e} -&gt; ('n, 'e) t * edge_id
  val <a href="#val-updatenode">updateNode</a> : ('n, 'e) t * node_id * ('n -&gt; 'n) -&gt; ('n, 'e) t
  val <a href="#val-updateedge">updateEdge</a> : ('n, 'e) t * edge_id * ('e -&gt; 'e) -&gt; ('n, 'e) t
  val <a href="#val-removenode">removeNode</a> : ('n, 'e) t * node_id -&gt; ('n, 'e) t
  val <a href="#val-removeedge">removeEdge</a> : ('n, 'e) t * edge_id -&gt; ('n, 'e) t
  val <a href="#val-contractedge">contractEdge</a> : ('n, 'e) t * edge_id * ('n * 'n -&gt; 'n) -&gt; ('n, 'e) t
  val <a href="#val-nodes">nodes</a> : ('n, 'e) t -&gt; (node_id * 'n) list
  val <a href="#val-nodeids">nodeIds</a> : ('n, 'e) t -&gt; node_id list
  val <a href="#val-edges">edges</a> : ('n, 'e) t -&gt; (edge_id * {<a href="#fld-edges.src">src</a> : node_id, <a href="#fld-edges.dst">dst</a> : node_id, <a href="#fld-edges.data">data</a> : 'e, <a href="#fld-edges.directed">directed</a> : bool}) list
  val <a href="#val-edgeids">edgeIds</a> : ('n, 'e) t -&gt; edge_id list
  val <a href="#val-outedges">outEdges</a> : ('n, 'e) t * node_id -&gt; (edge_id * node_id * 'e) list
  val <a href="#val-inedges">inEdges</a> : ('n, 'e) t * node_id -&gt; (edge_id * node_id * 'e) list
  val <a href="#val-neighbors">neighbors</a> : ('n, 'e) t * node_id -&gt; node_id list
  val <a href="#val-outdegree">outDegree</a> : ('n, 'e) t * node_id -&gt; int
  val <a href="#val-indegree">inDegree</a> : ('n, 'e) t * node_id -&gt; int
  val <a href="#val-degree">degree</a> : ('n, 'e) t * node_id -&gt; int
  val <a href="#val-mapnodes">mapNodes</a> : (node_id * 'n -&gt; 'n2) -&gt; ('n, 'e) t -&gt; ('n2, 'e) t
  val <a href="#val-mapedges">mapEdges</a> : (edge_id * 'e -&gt; 'e2) -&gt; ('n, 'e) t -&gt; ('n, 'e2) t
  val <a href="#val-filternodes">filterNodes</a> : (node_id * 'n -&gt; bool) -&gt; ('n, 'e) t -&gt; ('n, 'e) t
  val <a href="#val-filteredges">filterEdges</a> : (edge_id * {<a href="#fld-filteredges.src">src</a> : node_id, <a href="#fld-filteredges.dst">dst</a> : node_id, <a href="#fld-filteredges.data">data</a> : 'e, <a href="#fld-filteredges.directed">directed</a> : bool} -&gt; bool) -&gt; ('n, 'e) t -&gt; ('n, 'e) t
  val <a href="#val-foldnodes">foldNodes</a> : (node_id * 'n * 'a -&gt; 'a) -&gt; 'a -&gt; ('n, 'e) t -&gt; 'a
  val <a href="#val-foldedges">foldEdges</a> : (edge_id * {<a href="#fld-foldedges.src">src</a> : node_id, <a href="#fld-foldedges.dst">dst</a> : node_id, <a href="#fld-foldedges.data">data</a> : 'e, <a href="#fld-foldedges.directed">directed</a> : bool} * 'a -&gt; 'a) -&gt; 'a -&gt; ('n, 'e) t -&gt; 'a
  val <a href="#val-reverse">reverse</a> : ('n, 'e) t -&gt; ('n, 'e) t
  val <a href="#val-toundirected">toUndirected</a> : ('n, 'e) t -&gt; ('n, 'e) t
  val <a href="#val-subgraph">subgraph</a> : ('n, 'e) t * node_id list -&gt; ('n, 'e) t
  val <a href="#val-complement">complement</a> : 'e -&gt; ('n, 'e) t -&gt; ('n, 'e) t
  val <a href="#val-linegraph">lineGraph</a> : ('n, 'e) t -&gt; (edge_id * 'e, node_id) t
  val <a href="#val-cartesianproduct">cartesianProduct</a> : ('n1, 'e1) t * ('n2, 'e2) t -&gt; ('n1 * 'n2, ('e1, 'e2) product_edge) t
  val <a href="#val-tocsr">toCsr</a> : ('e -&gt; real) -&gt; ('n, 'e) t -&gt; GraphCsr.t
  val <a href="#val-tocsrwithmap">toCsrWithMap</a> : ('e -&gt; real) -&gt; ('n, 'e) t -&gt; {
    <a href="#fld-tocsrwithmap.csr">csr</a> : GraphCsr.t,
    <a href="#fld-tocsrwithmap.nodetodense">nodeToDense</a> : node_id -&gt; GraphCsr.node_id,
    <a href="#fld-tocsrwithmap.densetonode">denseToNode</a> : node_id vector
  }
  val <a href="#val-fromcsr">fromCsr</a> : GraphCsr.t -&gt; (int, real) t
end
</pre>

### <a name="type-direction"></a>`direction`

```sml
datatype direction = datatype GraphCsr.direction
```

Edge directionality mode shared with [`GraphCsr`](../str/GraphCsr.md).

### <a name="type-product_edge"></a>`product_edge`

```sml
datatype ('e1, 'e2) product_edge =
    LeftEdge of 'e1
  | RightEdge of 'e2
```

Edge payload tag for [`cartesianProduct`](#val-cartesianproduct).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-leftedge"></a>`LeftEdge` | `'e1` | Edge inherited from the first factor graph. |
| <a name="con-rightedge"></a>`RightEdge` | `'e2` | Edge inherited from the second factor graph. |

### <a name="type-node_id"></a>`node_id`

```sml
type node_id = int
```

Vertex identifier within a [`Graph.t`](#type-t).

### <a name="type-edge_id"></a>`edge_id`

```sml
type edge_id = int
```

Edge identifier within a [`Graph.t`](#type-t).

### <a name="type-t"></a>`t`

```sml
type ('n, 'e) t
```

Immutable polymorphic graph with node labels `'n` and edge labels `'e`.

### <a name="val-empty"></a>`empty`

```sml
val empty : direction -> ('n, 'e) t
```

`empty dir` returns an empty graph with directionality `dir` and default limits.

**Example** `isEmpty (empty Directed)`

### <a name="val-emptywithlimits"></a>`emptyWithLimits`

```sml
val emptyWithLimits : GraphLimits.limits -> direction -> ('n, 'e) t
```

`emptyWithLimits lim dir` returns an empty graph enforcing `lim`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if any limit in `lim` is negative.

### <a name="val-fromedges"></a>`fromEdges`

```sml
val fromEdges : direction -> {nodes : 'n list, edges : (int * int * 'e) list} -> ('n, 'e) t
```

`fromEdges dir spec` builds a graph from node labels and 0-based `(srcIdx, dstIdx, data)` edges.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) on out-of-range node indices or limit overflow.

**Example** `nodeCount (fromEdges Undirected {nodes = ["a", "b"], edges = [(0, 1, 10)]}) = 2`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromedges.nodes"></a>`nodes` | `'n list` |  |
| <a name="fld-fromedges.edges"></a>`edges` | `(int * int * 'e) list` |  |

### <a name="val-fromedgeswithlimits"></a>`fromEdgesWithLimits`

```sml
val fromEdgesWithLimits : GraphLimits.limits -> direction -> {
  nodes : 'n list,
  edges : (int * int * 'e) list
} -> ('n, 'e) t
```

`fromEdgesWithLimits lim dir spec` builds a graph from node labels and edges while enforcing `lim`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) on invalid node indices or exceeded limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromedgeswithlimits.nodes"></a>`nodes` | `'n list` |  |
| <a name="fld-fromedgeswithlimits.edges"></a>`edges` | `(int * int * 'e) list` |  |

### <a name="val-frommixededges"></a>`fromMixedEdges`

```sml
val fromMixedEdges : {
  nodes : 'n list,
  edges : {src : int, dst : int, data : 'e, directed : bool} list
} -> ('n, 'e) t
```

`fromMixedEdges spec` builds a `Mixed` graph with per-edge directionality.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) on invalid node indices or exceeded limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-frommixededges.nodes"></a>`nodes` | `'n list` |  |
| <a name="fld-frommixededges.edges"></a>`edges` | `{src : int, dst : int, data : 'e, directed : bool} list` |  |

### <a name="val-direction"></a>`direction`

```sml
val direction : ('n, 'e) t -> direction
```

`direction g` returns the directionality mode of `g`.

### <a name="val-limits"></a>`limits`

```sml
val limits : ('n, 'e) t -> GraphLimits.limits
```

`limits g` returns the resource limits attached to `g`.

### <a name="val-isempty"></a>`isEmpty`

```sml
val isEmpty : ('n, 'e) t -> bool
```

`isEmpty g` is `true` iff `g` has zero vertices.

### <a name="val-nodecount"></a>`nodeCount`

```sml
val nodeCount : ('n, 'e) t -> int
```

`nodeCount g` returns the number of vertices in `g` in O(1) time.

### <a name="val-edgecount"></a>`edgeCount`

```sml
val edgeCount : ('n, 'e) t -> int
```

`edgeCount g` returns the number of edges in `g` in O(1) time.

### <a name="val-hasnode"></a>`hasNode`

```sml
val hasNode : ('n, 'e) t * node_id -> bool
```

`hasNode (g, u)` is `true` iff vertex `u` is present in `g`.

### <a name="val-hasedge"></a>`hasEdge`

```sml
val hasEdge : ('n, 'e) t * edge_id -> bool
```

`hasEdge (g, e)` is `true` iff edge `e` is present in `g`.

### <a name="val-nodelabel"></a>`nodeLabel`

```sml
val nodeLabel : ('n, 'e) t * node_id -> 'n
```

`nodeLabel (g, u)` returns the label of vertex `u`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidNode` if `u` is absent.

### <a name="val-findnode"></a>`findNode`

```sml
val findNode : ('n, 'e) t * node_id -> 'n option
```

`findNode (g, u)` returns `SOME label` if `u` exists in `g`, or `NONE`.

### <a name="val-edgeinfo"></a>`edgeInfo`

```sml
val edgeInfo : ('n, 'e) t * edge_id -> {src : node_id, dst : node_id, data : 'e, directed : bool}
```

`edgeInfo (g, e)` returns the endpoints, payload, and direction flag of `e`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidEdge` if `e` is absent.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-edgeinfo.src"></a>`src` | `node_id` |  |
| <a name="fld-edgeinfo.dst"></a>`dst` | `node_id` |  |
| <a name="fld-edgeinfo.data"></a>`data` | `'e` |  |
| <a name="fld-edgeinfo.directed"></a>`directed` | `bool` |  |

### <a name="val-findedge"></a>`findEdge`

```sml
val findEdge : ('n, 'e) t * edge_id -> {src : node_id, dst : node_id, data : 'e, directed : bool} option
```

`findEdge (g, e)` returns `SOME info` if `e` exists in `g`, or `NONE`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-findedge.src"></a>`src` | `node_id` |  |
| <a name="fld-findedge.dst"></a>`dst` | `node_id` |  |
| <a name="fld-findedge.data"></a>`data` | `'e` |  |
| <a name="fld-findedge.directed"></a>`directed` | `bool` |  |

### <a name="val-edgeendpoints"></a>`edgeEndpoints`

```sml
val edgeEndpoints : ('n, 'e) t * edge_id -> node_id * node_id
```

`edgeEndpoints (g, e)` returns `(src, dst)` for edge `e`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidEdge` if `e` is absent.

### <a name="val-edgedata"></a>`edgeData`

```sml
val edgeData : ('n, 'e) t * edge_id -> 'e
```

`edgeData (g, e)` returns the payload of edge `e`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidEdge` if `e` is absent.

### <a name="val-edgedirected"></a>`edgeDirected`

```sml
val edgeDirected : ('n, 'e) t * edge_id -> bool
```

`edgeDirected (g, e)` is `true` iff edge `e` is directed.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidEdge` if `e` is absent.

### <a name="val-addnode"></a>`addNode`

```sml
val addNode : ('n, 'e) t * 'n -> ('n, 'e) t * node_id
```

`addNode (g, lbl)` inserts a new vertex labeled `lbl`, returning `(g', newId)`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `LimitExceeded` if adding a node exceeds `maxNodes`.

### <a name="val-addnodewithid"></a>`addNodeWithId`

```sml
val addNodeWithId : ('n, 'e) t * node_id * 'n -> ('n, 'e) t
```

`addNodeWithId (g, u, lbl)` inserts vertex `u` with label `lbl` at explicit non-negative id `u`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) if `u < 0`, `u` already exists, or `maxNodes` is exceeded.

### <a name="val-addedge"></a>`addEdge`

```sml
val addEdge : ('n, 'e) t * {src : node_id, dst : node_id, data : 'e} -> ('n, 'e) t * edge_id
```

`addEdge (g, {src, dst, data})` inserts an edge using `g`'s default directionality.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) on missing endpoints or exceeded `maxEdges`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addedge.src"></a>`src` | `node_id` |  |
| <a name="fld-addedge.dst"></a>`dst` | `node_id` |  |
| <a name="fld-addedge.data"></a>`data` | `'e` |  |

### <a name="val-adddirectededge"></a>`addDirectedEdge`

```sml
val addDirectedEdge : ('n, 'e) t * {src : node_id, dst : node_id, data : 'e} -> ('n, 'e) t * edge_id
```

`addDirectedEdge (g, {src, dst, data})` inserts a directed edge into a `Directed` or `Mixed` graph.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) if `g` is `Undirected`, endpoints are missing, or `maxEdges` is exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-adddirectededge.src"></a>`src` | `node_id` |  |
| <a name="fld-adddirectededge.dst"></a>`dst` | `node_id` |  |
| <a name="fld-adddirectededge.data"></a>`data` | `'e` |  |

### <a name="val-addundirectededge"></a>`addUndirectedEdge`

```sml
val addUndirectedEdge : ('n, 'e) t * {src : node_id, dst : node_id, data : 'e} -> ('n, 'e) t * edge_id
```

`addUndirectedEdge (g, {src, dst, data})` inserts an undirected edge into an `Undirected` or `Mixed` graph.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) if `g` is `Directed`, endpoints are missing, or `maxEdges` is exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addundirectededge.src"></a>`src` | `node_id` |  |
| <a name="fld-addundirectededge.dst"></a>`dst` | `node_id` |  |
| <a name="fld-addundirectededge.data"></a>`data` | `'e` |  |

### <a name="val-updatenode"></a>`updateNode`

```sml
val updateNode : ('n, 'e) t * node_id * ('n -> 'n) -> ('n, 'e) t
```

`updateNode (g, u, f)` replaces the label of `u` with `f (nodeLabel (g, u))`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidNode` if `u` is absent.

### <a name="val-updateedge"></a>`updateEdge`

```sml
val updateEdge : ('n, 'e) t * edge_id * ('e -> 'e) -> ('n, 'e) t
```

`updateEdge (g, e, f)` replaces the data of `e` with `f (edgeData (g, e))`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidEdge` if `e` is absent.

### <a name="val-removenode"></a>`removeNode`

```sml
val removeNode : ('n, 'e) t * node_id -> ('n, 'e) t
```

`removeNode (g, u)` removes vertex `u` and all edges incident to it.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidNode` if `u` is absent.

### <a name="val-removeedge"></a>`removeEdge`

```sml
val removeEdge : ('n, 'e) t * edge_id -> ('n, 'e) t
```

`removeEdge (g, e)` removes edge `e`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidEdge` if `e` is absent.

### <a name="val-contractedge"></a>`contractEdge`

```sml
val contractEdge : ('n, 'e) t * edge_id * ('n * 'n -> 'n) -> ('n, 'e) t
```

`contractEdge (g, e, merge)` contracts `e = (u, v)` into `u` with label `merge (lu, lv)`.

Drops edges strictly between `u` and `v` and redirects all other edges of `v` to `u`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidEdge` if `e` is absent.

### <a name="val-nodes"></a>`nodes`

```sml
val nodes : ('n, 'e) t -> (node_id * 'n) list
```

`nodes g` returns all `(node_id, label)` pairs in ascending [`node_id`](#type-node_id) order.

### <a name="val-nodeids"></a>`nodeIds`

```sml
val nodeIds : ('n, 'e) t -> node_id list
```

`nodeIds g` returns all active vertex identifiers in ascending order.

### <a name="val-edges"></a>`edges`

```sml
val edges : ('n, 'e) t -> (edge_id * {src : node_id, dst : node_id, data : 'e, directed : bool}) list
```

`edges g` returns all `(edge_id, info)` pairs in ascending [`edge_id`](#type-edge_id) order.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-edges.src"></a>`src` | `node_id` |  |
| <a name="fld-edges.dst"></a>`dst` | `node_id` |  |
| <a name="fld-edges.data"></a>`data` | `'e` |  |
| <a name="fld-edges.directed"></a>`directed` | `bool` |  |

### <a name="val-edgeids"></a>`edgeIds`

```sml
val edgeIds : ('n, 'e) t -> edge_id list
```

`edgeIds g` returns all active edge identifiers in ascending order.

### <a name="val-outedges"></a>`outEdges`

```sml
val outEdges : ('n, 'e) t * node_id -> (edge_id * node_id * 'e) list
```

`outEdges (g, u)` returns `(edge_id, neighbor, data)` for all outgoing edges from `u`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidNode` if `u` is absent.

### <a name="val-inedges"></a>`inEdges`

```sml
val inEdges : ('n, 'e) t * node_id -> (edge_id * node_id * 'e) list
```

`inEdges (g, u)` returns `(edge_id, neighbor, data)` for all incoming edges to `u`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidNode` if `u` is absent.

### <a name="val-neighbors"></a>`neighbors`

```sml
val neighbors : ('n, 'e) t * node_id -> node_id list
```

`neighbors (g, u)` returns adjacent destination vertex identifiers along outgoing edges of `u`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidNode` if `u` is absent.

### <a name="val-outdegree"></a>`outDegree`

```sml
val outDegree : ('n, 'e) t * node_id -> int
```

`outDegree (g, u)` returns the number of outgoing (or incident, if undirected) edges at `u`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidNode` if `u` is absent.

### <a name="val-indegree"></a>`inDegree`

```sml
val inDegree : ('n, 'e) t * node_id -> int
```

`inDegree (g, u)` returns the number of incoming (or incident, if undirected) edges at `u`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidNode` if `u` is absent.

### <a name="val-degree"></a>`degree`

```sml
val degree : ('n, 'e) t * node_id -> int
```

`degree (g, u)` returns the total incidence count at `u` ([`outDegree`](#val-outdegree) for undirected, sum for directed).

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidNode` if `u` is absent.

### <a name="val-mapnodes"></a>`mapNodes`

```sml
val mapNodes : (node_id * 'n -> 'n2) -> ('n, 'e) t -> ('n2, 'e) t
```

`mapNodes f g` transforms every vertex label via `f (u, lbl)`.

### <a name="val-mapedges"></a>`mapEdges`

```sml
val mapEdges : (edge_id * 'e -> 'e2) -> ('n, 'e) t -> ('n, 'e2) t
```

`mapEdges f g` transforms every edge payload via `f (e, data)`.

### <a name="val-filternodes"></a>`filterNodes`

```sml
val filterNodes : (node_id * 'n -> bool) -> ('n, 'e) t -> ('n, 'e) t
```

`filterNodes p g` keeps vertices satisfying `p (u, lbl)` and edges between kept vertices.

### <a name="val-filteredges"></a>`filterEdges`

```sml
val filterEdges : (edge_id * {src : node_id, dst : node_id, data : 'e, directed : bool} -> bool) -> ('n, 'e) t -> ('n, 'e) t
```

`filterEdges p g` keeps all vertices and the edges satisfying `p (e, info)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-filteredges.src"></a>`src` | `node_id` |  |
| <a name="fld-filteredges.dst"></a>`dst` | `node_id` |  |
| <a name="fld-filteredges.data"></a>`data` | `'e` |  |
| <a name="fld-filteredges.directed"></a>`directed` | `bool` |  |

### <a name="val-foldnodes"></a>`foldNodes`

```sml
val foldNodes : (node_id * 'n * 'a -> 'a) -> 'a -> ('n, 'e) t -> 'a
```

`foldNodes f init g` folds `f (u, lbl, acc)` in ascending [`node_id`](#type-node_id) order.

### <a name="val-foldedges"></a>`foldEdges`

```sml
val foldEdges : (edge_id * {src : node_id, dst : node_id, data : 'e, directed : bool} * 'a -> 'a) -> 'a -> ('n, 'e) t -> 'a
```

`foldEdges f init g` folds `f (e, info, acc)` in ascending [`edge_id`](#type-edge_id) order.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-foldedges.src"></a>`src` | `node_id` |  |
| <a name="fld-foldedges.dst"></a>`dst` | `node_id` |  |
| <a name="fld-foldedges.data"></a>`data` | `'e` |  |
| <a name="fld-foldedges.directed"></a>`directed` | `bool` |  |

### <a name="val-reverse"></a>`reverse`

```sml
val reverse : ('n, 'e) t -> ('n, 'e) t
```

`reverse g` reverses the orientation of every directed edge in `g`.

### <a name="val-toundirected"></a>`toUndirected`

```sml
val toUndirected : ('n, 'e) t -> ('n, 'e) t
```

`toUndirected g` converts `g` to an `Undirected` graph preserving all vertices and edges.

### <a name="val-subgraph"></a>`subgraph`

```sml
val subgraph : ('n, 'e) t * node_id list -> ('n, 'e) t
```

`subgraph (g, us)` returns the induced subgraph on the listed vertices `us`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidNode` if any vertex in `us` is absent.

### <a name="val-complement"></a>`complement`

```sml
val complement : 'e -> ('n, 'e) t -> ('n, 'e) t
```

`complement defaultData g` returns the simple complement graph on the same vertices.

**Example** `edgeCount (complement () (fromEdges Undirected {nodes = [0, 1, 2], edges = [(0, 1, ())]})) = 2`

### <a name="val-linegraph"></a>`lineGraph`

```sml
val lineGraph : ('n, 'e) t -> (edge_id * 'e, node_id) t
```

`lineGraph g` builds the line graph whose vertices correspond to edges of `g` and edges to shared incidences.

**Example** `nodeCount (lineGraph (fromEdges Directed {nodes = [0, 1, 2], edges = [(0, 1, "a"), (1, 2, "b")]})) = 2`

### <a name="val-cartesianproduct"></a>`cartesianProduct`

```sml
val cartesianProduct : ('n1, 'e1) t * ('n2, 'e2) t -> ('n1 * 'n2, ('e1, 'e2) product_edge) t
```

`cartesianProduct (g1, g2)` computes the Cartesian product `g1 x g2`.

**Example** `nodeCount (cartesianProduct (fromEdges Undirected {nodes = [0, 1], edges = [(0, 1, ())]}, fromEdges Undirected {nodes = [0, 1, 2], edges = [(0, 1, ()), (1, 2, ())]})) = 6`

### <a name="val-tocsr"></a>`toCsr`

```sml
val toCsr : ('e -> real) -> ('n, 'e) t -> GraphCsr.t
```

`toCsr weightFn g` compacts `g` into a dense [`GraphCsr.t`](../sig/GRAPH_CSR.md#type-t) using `weightFn` for edge weights.

### <a name="val-tocsrwithmap"></a>`toCsrWithMap`

```sml
val toCsrWithMap : ('e -> real) -> ('n, 'e) t -> {
  csr : GraphCsr.t,
  nodeToDense : node_id -> GraphCsr.node_id,
  denseToNode : node_id vector
}
```

`toCsrWithMap weightFn g` compacts `g` to [`GraphCsr.t`](../sig/GRAPH_CSR.md#type-t) and returns the node-id bijection.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tocsrwithmap.csr"></a>`csr` | `GraphCsr.t` |  |
| <a name="fld-tocsrwithmap.nodetodense"></a>`nodeToDense` | `node_id -> GraphCsr.node_id` |  |
| <a name="fld-tocsrwithmap.densetonode"></a>`denseToNode` | `node_id vector` |  |

### <a name="val-fromcsr"></a>`fromCsr`

```sml
val fromCsr : GraphCsr.t -> (int, real) t
```

`fromCsr csr` converts a [`GraphCsr.t`](../sig/GRAPH_CSR.md#type-t) into an immutable [`Graph.t`](#type-t) with node ids and edge weights.

**Example** `nodeCount (fromCsr (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Directed, nodeCount = 3, edges = [(0, 1)]})) = 3`

---

<sub>Generated by runedoc from lib/graph/graph\_sig.sml; do not edit.</sub>
