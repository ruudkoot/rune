# signature GRAPH_CSR

[Graph](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **GRAPH_CSR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 64 of 64 entries documented |
| Tests | not listed |
| Source | [lib/graph/graph\_csr\_sig.sml](../../../../lib/graph/graph_csr_sig.sml) |

## Synopsis

```sml
signature GRAPH_CSR
structure GraphCsr :> GRAPH_CSR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GraphCsr`](../str/GraphCsr.md) | Compact CSR/CSC graph topology, dense property maps, and zero-copy views. | [lib/graph/graph\_csr.sml](../../../../lib/graph/graph_csr.sml) |

Compact CSR/CSC graph topology, dense property maps, and zero-copy views.

## Interface

<pre>
signature GRAPH_CSR =
sig
  datatype <a href="#type-direction">direction</a> =
      <a href="#con-directed">Directed</a>
    | <a href="#con-undirected">Undirected</a>
    | <a href="#con-mixed">Mixed</a>
  type <a href="#type-node_id">node_id</a> = int
  type <a href="#type-edge_id">edge_id</a> = int
  type <a href="#type-t">t</a>
  type <a href="#type-view">view</a>
  type 'a <a href="#type-node_map">node_map</a>
  type 'a <a href="#type-edge_map">edge_map</a>
  val <a href="#val-empty">empty</a> : direction -&gt; t
  val <a href="#val-fromedges">fromEdges</a> : {
    <a href="#fld-fromedges.direction">direction</a> : direction,
    <a href="#fld-fromedges.nodecount">nodeCount</a> : int,
    <a href="#fld-fromedges.edges">edges</a> : {src : node_id, dst : node_id, weight : real, directed : bool} list
  } -&gt; t
  val <a href="#val-fromedgeswithlimits">fromEdgesWithLimits</a> : GraphLimits.limits -&gt; {
    <a href="#fld-fromedgeswithlimits.direction">direction</a> : direction,
    <a href="#fld-fromedgeswithlimits.nodecount">nodeCount</a> : int,
    <a href="#fld-fromedgeswithlimits.edges">edges</a> : {src : node_id, dst : node_id, weight : real, directed : bool} list
  } -&gt; t
  val <a href="#val-fromedgesunweighted">fromEdgesUnweighted</a> : {
    <a href="#fld-fromedgesunweighted.direction">direction</a> : direction,
    <a href="#fld-fromedgesunweighted.nodecount">nodeCount</a> : int,
    <a href="#fld-fromedgesunweighted.edges">edges</a> : (node_id * node_id) list
  } -&gt; t
  val <a href="#val-fromcsr">fromCsr</a> : {
    <a href="#fld-fromcsr.direction">direction</a> : direction,
    <a href="#fld-fromcsr.nodecount">nodeCount</a> : int,
    <a href="#fld-fromcsr.outptr">outPtr</a> : int vector,
    <a href="#fld-fromcsr.outdst">outDst</a> : node_id vector,
    <a href="#fld-fromcsr.outedge">outEdge</a> : edge_id vector,
    <a href="#fld-fromcsr.edgesrc">edgeSrc</a> : node_id vector,
    <a href="#fld-fromcsr.edgedst">edgeDst</a> : node_id vector,
    <a href="#fld-fromcsr.edgeweights">edgeWeights</a> : real vector option,
    <a href="#fld-fromcsr.edgedirected">edgeDirected</a> : bool vector option
  } -&gt; t
  val <a href="#val-direction">direction</a> : t -&gt; direction
  val <a href="#val-nodecount">nodeCount</a> : t -&gt; int
  val <a href="#val-edgecount">edgeCount</a> : t -&gt; int
  val <a href="#val-ismulti">isMulti</a> : t -&gt; bool
  val <a href="#val-hasselfloops">hasSelfLoops</a> : t -&gt; bool
  val <a href="#val-outdegree">outDegree</a> : t * node_id -&gt; int
  val <a href="#val-indegree">inDegree</a> : t * node_id -&gt; int
  val <a href="#val-outneighbors">outNeighbors</a> : t * node_id -&gt; {<a href="#fld-outneighbors.offsets">offsets</a> : int * int, <a href="#fld-outneighbors.dst">dst</a> : node_id vector, <a href="#fld-outneighbors.edges">edges</a> : edge_id vector}
  val <a href="#val-inneighbors">inNeighbors</a> : t * node_id -&gt; {<a href="#fld-inneighbors.offsets">offsets</a> : int * int, <a href="#fld-inneighbors.src">src</a> : node_id vector, <a href="#fld-inneighbors.edges">edges</a> : edge_id vector}
  val <a href="#val-outptr">outPtr</a> : t -&gt; int vector
  val <a href="#val-outdst">outDst</a> : t -&gt; node_id vector
  val <a href="#val-outedge">outEdge</a> : t -&gt; edge_id vector
  val <a href="#val-edgeendpoints">edgeEndpoints</a> : t * edge_id -&gt; node_id * node_id
  val <a href="#val-edgedirected">edgeDirected</a> : t * edge_id -&gt; bool
  val <a href="#val-edgeweight">edgeWeight</a> : t * edge_id -&gt; real
  val <a href="#val-hasweights">hasWeights</a> : t -&gt; bool
  val <a href="#val-weights">weights</a> : t -&gt; real vector
  val <a href="#val-foldout">foldOut</a> : (node_id * edge_id * 'a -&gt; 'a) -&gt; 'a -&gt; t * node_id -&gt; 'a
  val <a href="#val-foldin">foldIn</a> : (node_id * edge_id * 'a -&gt; 'a) -&gt; 'a -&gt; t * node_id -&gt; 'a
  val <a href="#val-nodemap">nodeMap</a> : t * 'a -&gt; 'a node_map
  val <a href="#val-nodemaptabulate">nodeMapTabulate</a> : t * (node_id -&gt; 'a) -&gt; 'a node_map
  val <a href="#val-nodemapfromvector">nodeMapFromVector</a> : t * 'a vector -&gt; 'a node_map
  val <a href="#val-nodemapsub">nodeMapSub</a> : 'a node_map * node_id -&gt; 'a
  val <a href="#val-nodemapupdate">nodeMapUpdate</a> : 'a node_map * node_id * 'a -&gt; unit
  val <a href="#val-nodemaptovector">nodeMapToVector</a> : 'a node_map -&gt; 'a vector
  val <a href="#val-nodemaplength">nodeMapLength</a> : 'a node_map -&gt; int
  val <a href="#val-edgemap">edgeMap</a> : t * 'a -&gt; 'a edge_map
  val <a href="#val-edgemaptabulate">edgeMapTabulate</a> : t * (edge_id -&gt; 'a) -&gt; 'a edge_map
  val <a href="#val-edgemapfromvector">edgeMapFromVector</a> : t * 'a vector -&gt; 'a edge_map
  val <a href="#val-edgemapsub">edgeMapSub</a> : 'a edge_map * edge_id -&gt; 'a
  val <a href="#val-edgemapupdate">edgeMapUpdate</a> : 'a edge_map * edge_id * 'a -&gt; unit
  val <a href="#val-edgemaptovector">edgeMapToVector</a> : 'a edge_map -&gt; 'a vector
  val <a href="#val-edgemaplength">edgeMapLength</a> : 'a edge_map -&gt; int
  val <a href="#val-fullview">fullView</a> : t -&gt; view
  val <a href="#val-reverseview">reverseView</a> : view -&gt; view
  val <a href="#val-undirectedview">undirectedView</a> : view -&gt; view
  val <a href="#val-filternodes">filterNodes</a> : (node_id -&gt; bool) -&gt; view -&gt; view
  val <a href="#val-filteredges">filterEdges</a> : (edge_id -&gt; bool) -&gt; view -&gt; view
  val <a href="#val-viewbase">viewBase</a> : view -&gt; t
  val <a href="#val-viewdirection">viewDirection</a> : view -&gt; direction
  val <a href="#val-viewnodecount">viewNodeCount</a> : view -&gt; int
  val <a href="#val-viewedgecount">viewEdgeCount</a> : view -&gt; int
  val <a href="#val-viewhasnode">viewHasNode</a> : view * node_id -&gt; bool
  val <a href="#val-viewhasedge">viewHasEdge</a> : view * edge_id -&gt; bool
  val <a href="#val-viewoutdegree">viewOutDegree</a> : view * node_id -&gt; int
  val <a href="#val-viewindegree">viewInDegree</a> : view * node_id -&gt; int
  val <a href="#val-viewfoldout">viewFoldOut</a> : (node_id * edge_id * 'a -&gt; 'a) -&gt; 'a -&gt; view * node_id -&gt; 'a
  val <a href="#val-viewfoldin">viewFoldIn</a> : (node_id * edge_id * 'a -&gt; 'a) -&gt; 'a -&gt; view * node_id -&gt; 'a
  val <a href="#val-viewedgeendpoints">viewEdgeEndpoints</a> : view * edge_id -&gt; node_id * node_id
  val <a href="#val-viewedgedirected">viewEdgeDirected</a> : view * edge_id -&gt; bool
  val <a href="#val-viewedgeweight">viewEdgeWeight</a> : view * edge_id -&gt; real
  val <a href="#val-materialize">materialize</a> : view -&gt; t
end
</pre>

### <a name="type-direction"></a>`direction`

```sml
datatype direction =
    Directed
  | Undirected
  | Mixed
```

Edge directionality mode for a graph topology.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-directed"></a>`Directed` |  | Every edge is directed from source to destination. |
| <a name="con-undirected"></a>`Undirected` |  | Every edge is undirected between its two endpoints. |
| <a name="con-mixed"></a>`Mixed` |  | Directed and undirected edges coexist per edge flag. |

### <a name="type-node_id"></a>`node_id`

```sml
type node_id = int
```

Dense 0-based vertex identifier in `0 .. nodeCount g - 1`.

### <a name="type-edge_id"></a>`edge_id`

```sml
type edge_id = int
```

Dense 0-based edge identifier in `0 .. edgeCount g - 1`.

### <a name="type-t"></a>`t`

```sml
type t
```

An immutable compressed sparse row/column graph topology.

### <a name="type-view"></a>`view`

```sml
type view
```

A zero-copy filtered, reversed, or undirected projection over a [`t`](#type-t).

### <a name="type-node_map"></a>`node_map`

```sml
type 'a node_map
```

A mutable dense array mapping each [`node_id`](#type-node_id) to `'a`.

### <a name="type-edge_map"></a>`edge_map`

```sml
type 'a edge_map
```

A mutable dense array mapping each [`edge_id`](#type-edge_id) to `'a`.

### <a name="val-empty"></a>`empty`

```sml
val empty : direction -> t
```

`empty dir` returns an empty CSR graph with directionality `dir`.

**Example** `nodeCount (empty Directed) = 0 andalso edgeCount (empty Directed) = 0`

### <a name="val-fromedges"></a>`fromEdges`

```sml
val fromEdges : {
  direction : direction,
  nodeCount : int,
  edges : {src : node_id, dst : node_id, weight : real, directed : bool} list
} -> t
```

`fromEdges spec` builds a CSR graph using [`GraphLimits.defaultLimits`](../sig/GRAPH_LIMITS.md#val-defaultlimits).

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) on invalid indices, limits, weights, or direction flags.

**Example** `edgeCount (fromEdges {direction = Directed, nodeCount = 2, edges = [{src = 0, dst = 1, weight = 2.5, directed = true}]}) = 1`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromedges.direction"></a>`direction` | `direction` |  |
| <a name="fld-fromedges.nodecount"></a>`nodeCount` | `int` |  |
| <a name="fld-fromedges.edges"></a>`edges` | `{src : node_id, dst : node_id, weight : real, directed : bool} list` |  |

### <a name="val-fromedgeswithlimits"></a>`fromEdgesWithLimits`

```sml
val fromEdgesWithLimits : GraphLimits.limits -> {
  direction : direction,
  nodeCount : int,
  edges : {src : node_id, dst : node_id, weight : real, directed : bool} list
} -> t
```

`fromEdgesWithLimits lim spec` builds a CSR graph enforcing `lim`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) on invalid indices, limit overflow, non-finite weights, or inconsistent direction flags.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromedgeswithlimits.direction"></a>`direction` | `direction` |  |
| <a name="fld-fromedgeswithlimits.nodecount"></a>`nodeCount` | `int` |  |
| <a name="fld-fromedgeswithlimits.edges"></a>`edges` | `{src : node_id, dst : node_id, weight : real, directed : bool} list` |  |

### <a name="val-fromedgesunweighted"></a>`fromEdgesUnweighted`

```sml
val fromEdgesUnweighted : {
  direction : direction,
  nodeCount : int,
  edges : (node_id * node_id) list
} -> t
```

`fromEdgesUnweighted spec` builds an unweighted CSR graph with implicit unit edge weights.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) on invalid node counts or out-of-range endpoints.

**Example** `Real.== (edgeWeight (fromEdgesUnweighted {direction = Undirected, nodeCount = 2, edges = [(0, 1)]}, 0), 1.0)`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromedgesunweighted.direction"></a>`direction` | `direction` |  |
| <a name="fld-fromedgesunweighted.nodecount"></a>`nodeCount` | `int` |  |
| <a name="fld-fromedgesunweighted.edges"></a>`edges` | `(node_id * node_id) list` |  |

### <a name="val-fromcsr"></a>`fromCsr`

```sml
val fromCsr : {
  direction : direction,
  nodeCount : int,
  outPtr : int vector,
  outDst : node_id vector,
  outEdge : edge_id vector,
  edgeSrc : node_id vector,
  edgeDst : node_id vector,
  edgeWeights : real vector option,
  edgeDirected : bool vector option
} -> t
```

`fromCsr spec` validates and wraps pre-built contiguous CSR vectors.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) if CSR pointers, endpoints, weights, or direction flags are malformed.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromcsr.direction"></a>`direction` | `direction` |  |
| <a name="fld-fromcsr.nodecount"></a>`nodeCount` | `int` |  |
| <a name="fld-fromcsr.outptr"></a>`outPtr` | `int vector` |  |
| <a name="fld-fromcsr.outdst"></a>`outDst` | `node_id vector` |  |
| <a name="fld-fromcsr.outedge"></a>`outEdge` | `edge_id vector` |  |
| <a name="fld-fromcsr.edgesrc"></a>`edgeSrc` | `node_id vector` |  |
| <a name="fld-fromcsr.edgedst"></a>`edgeDst` | `node_id vector` |  |
| <a name="fld-fromcsr.edgeweights"></a>`edgeWeights` | `real vector option` |  |
| <a name="fld-fromcsr.edgedirected"></a>`edgeDirected` | `bool vector option` |  |

### <a name="val-direction"></a>`direction`

```sml
val direction : t -> direction
```

`direction g` returns the directionality mode of `g`.

### <a name="val-nodecount"></a>`nodeCount`

```sml
val nodeCount : t -> int
```

`nodeCount g` returns the number of vertices in `g`.

### <a name="val-edgecount"></a>`edgeCount`

```sml
val edgeCount : t -> int
```

`edgeCount g` returns the number of edges in `g`.

### <a name="val-ismulti"></a>`isMulti`

```sml
val isMulti : t -> bool
```

`isMulti g` is `true` iff `g` contains parallel edges between the same endpoints.

### <a name="val-hasselfloops"></a>`hasSelfLoops`

```sml
val hasSelfLoops : t -> bool
```

`hasSelfLoops g` is `true` iff `g` contains at least one self-loop `(u, u)`.

### <a name="val-outdegree"></a>`outDegree`

```sml
val outDegree : t * node_id -> int
```

`outDegree (g, u)` returns the outgoing (or incident, if undirected) degree of `u` in O(1) time.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidNode` if `u` is out of range.

### <a name="val-indegree"></a>`inDegree`

```sml
val inDegree : t * node_id -> int
```

`inDegree (g, u)` returns the incoming (or incident, if undirected) degree of `u`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidNode` if `u` is out of range.

### <a name="val-outneighbors"></a>`outNeighbors`

```sml
val outNeighbors : t * node_id -> {offsets : int * int, dst : node_id vector, edges : edge_id vector}
```

`outNeighbors (g, u)` returns an O(1) slice into `g`'s outgoing CSR adjacency vectors.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidNode` if `u` is out of range.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-outneighbors.offsets"></a>`offsets` | `int * int` |  |
| <a name="fld-outneighbors.dst"></a>`dst` | `node_id vector` |  |
| <a name="fld-outneighbors.edges"></a>`edges` | `edge_id vector` |  |

### <a name="val-inneighbors"></a>`inNeighbors`

```sml
val inNeighbors : t * node_id -> {offsets : int * int, src : node_id vector, edges : edge_id vector}
```

`inNeighbors (g, u)` returns a slice into `g`'s incoming CSC adjacency vectors.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidNode` if `u` is out of range.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-inneighbors.offsets"></a>`offsets` | `int * int` |  |
| <a name="fld-inneighbors.src"></a>`src` | `node_id vector` |  |
| <a name="fld-inneighbors.edges"></a>`edges` | `edge_id vector` |  |

### <a name="val-outptr"></a>`outPtr`

```sml
val outPtr : t -> int vector
```

`outPtr g` returns the CSR row-offset vector of length `nodeCount g + 1`.

### <a name="val-outdst"></a>`outDst`

```sml
val outDst : t -> node_id vector
```

`outDst g` returns the flat CSR neighbor destination vector.

### <a name="val-outedge"></a>`outEdge`

```sml
val outEdge : t -> edge_id vector
```

`outEdge g` returns the flat CSR edge-identifier vector aligned with `outDst g`.

### <a name="val-edgeendpoints"></a>`edgeEndpoints`

```sml
val edgeEndpoints : t * edge_id -> node_id * node_id
```

`edgeEndpoints (g, e)` returns the `(src, dst)` endpoints of edge `e`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidEdge` if `e` is out of range.

### <a name="val-edgedirected"></a>`edgeDirected`

```sml
val edgeDirected : t * edge_id -> bool
```

`edgeDirected (g, e)` is `true` iff edge `e` is directed.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidEdge` if `e` is out of range.

### <a name="val-edgeweight"></a>`edgeWeight`

```sml
val edgeWeight : t * edge_id -> real
```

`edgeWeight (g, e)` returns the weight of edge `e`, or `1.0` when `g` is unweighted.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidEdge` if `e` is out of range.

### <a name="val-hasweights"></a>`hasWeights`

```sml
val hasWeights : t -> bool
```

`hasWeights g` is `true` iff `g` stores explicit `real vector` edge weights.

### <a name="val-weights"></a>`weights`

```sml
val weights : t -> real vector
```

`weights g` returns the dense `edgeCount g`\-element weight vector (materializing `1.0` if unweighted).

### <a name="val-foldout"></a>`foldOut`

```sml
val foldOut : (node_id * edge_id * 'a -> 'a) -> 'a -> t * node_id -> 'a
```

`foldOut f init (g, u)` folds `f (nbr, e, acc)` over all outgoing edges from `u`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidNode` if `u` is out of range.

### <a name="val-foldin"></a>`foldIn`

```sml
val foldIn : (node_id * edge_id * 'a -> 'a) -> 'a -> t * node_id -> 'a
```

`foldIn f init (g, u)` folds `f (nbr, e, acc)` over all incoming edges to `u`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidNode` if `u` is out of range.

### <a name="val-nodemap"></a>`nodeMap`

```sml
val nodeMap : t * 'a -> 'a node_map
```

`nodeMap (g, init)` allocates a dense `nodeCount g`\-element mutable node array filled with `init`.

### <a name="val-nodemaptabulate"></a>`nodeMapTabulate`

```sml
val nodeMapTabulate : t * (node_id -> 'a) -> 'a node_map
```

`nodeMapTabulate (g, f)` allocates a dense node array initialized with `f u` for `u = 0 .. nodeCount g - 1`.

### <a name="val-nodemapfromvector"></a>`nodeMapFromVector`

```sml
val nodeMapFromVector : t * 'a vector -> 'a node_map
```

`nodeMapFromVector (g, v)` copies `v` into a dense node map of length `nodeCount g`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `Vector.length v <> nodeCount g`.

### <a name="val-nodemapsub"></a>`nodeMapSub`

```sml
val nodeMapSub : 'a node_map * node_id -> 'a
```

`nodeMapSub (m, u)` reads entry `u` of `m`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidNode` if `u` is out of bounds.

### <a name="val-nodemapupdate"></a>`nodeMapUpdate`

```sml
val nodeMapUpdate : 'a node_map * node_id * 'a -> unit
```

`nodeMapUpdate (m, u, x)` sets entry `u` of `m` to `x`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidNode` if `u` is out of bounds.

### <a name="val-nodemaptovector"></a>`nodeMapToVector`

```sml
val nodeMapToVector : 'a node_map -> 'a vector
```

`nodeMapToVector m` snapshots `m` as an immutable vector.

### <a name="val-nodemaplength"></a>`nodeMapLength`

```sml
val nodeMapLength : 'a node_map -> int
```

`nodeMapLength m` returns the number of node slots in `m`.

### <a name="val-edgemap"></a>`edgeMap`

```sml
val edgeMap : t * 'a -> 'a edge_map
```

`edgeMap (g, init)` allocates a dense `edgeCount g`\-element mutable edge array filled with `init`.

### <a name="val-edgemaptabulate"></a>`edgeMapTabulate`

```sml
val edgeMapTabulate : t * (edge_id -> 'a) -> 'a edge_map
```

`edgeMapTabulate (g, f)` allocates a dense edge array initialized with `f e` for `e = 0 .. edgeCount g - 1`.

### <a name="val-edgemapfromvector"></a>`edgeMapFromVector`

```sml
val edgeMapFromVector : t * 'a vector -> 'a edge_map
```

`edgeMapFromVector (g, v)` copies `v` into a dense edge map of length `edgeCount g`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `Vector.length v <> edgeCount g`.

### <a name="val-edgemapsub"></a>`edgeMapSub`

```sml
val edgeMapSub : 'a edge_map * edge_id -> 'a
```

`edgeMapSub (m, e)` reads entry `e` of `m`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidEdge` if `e` is out of bounds.

### <a name="val-edgemapupdate"></a>`edgeMapUpdate`

```sml
val edgeMapUpdate : 'a edge_map * edge_id * 'a -> unit
```

`edgeMapUpdate (m, e, x)` sets entry `e` of `m` to `x`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidEdge` if `e` is out of bounds.

### <a name="val-edgemaptovector"></a>`edgeMapToVector`

```sml
val edgeMapToVector : 'a edge_map -> 'a vector
```

`edgeMapToVector m` snapshots `m` as an immutable vector.

### <a name="val-edgemaplength"></a>`edgeMapLength`

```sml
val edgeMapLength : 'a edge_map -> int
```

`edgeMapLength m` returns the number of edge slots in `m`.

### <a name="val-fullview"></a>`fullView`

```sml
val fullView : t -> view
```

`fullView g` creates an unfiltered zero-copy view of `g`.

### <a name="val-reverseview"></a>`reverseView`

```sml
val reverseView : view -> view
```

`reverseView v` flips the direction of directed edges in `v` in O(1) without copying.

### <a name="val-undirectedview"></a>`undirectedView`

```sml
val undirectedView : view -> view
```

`undirectedView v` projects all edges in `v` as undirected in O(1) without copying.

### <a name="val-filternodes"></a>`filterNodes`

```sml
val filterNodes : (node_id -> bool) -> view -> view
```

`filterNodes pred v` restricts `v` to vertices satisfying `pred` without copying.

### <a name="val-filteredges"></a>`filterEdges`

```sml
val filterEdges : (edge_id -> bool) -> view -> view
```

`filterEdges pred v` restricts `v` to edges satisfying `pred` without copying.

### <a name="val-viewbase"></a>`viewBase`

```sml
val viewBase : view -> t
```

`viewBase v` returns the underlying CSR graph of `v`.

### <a name="val-viewdirection"></a>`viewDirection`

```sml
val viewDirection : view -> direction
```

`viewDirection v` returns the effective directionality mode of `v`.

### <a name="val-viewnodecount"></a>`viewNodeCount`

```sml
val viewNodeCount : view -> int
```

`viewNodeCount v` returns the vertex bound of the underlying graph of `v`.

### <a name="val-viewedgecount"></a>`viewEdgeCount`

```sml
val viewEdgeCount : view -> int
```

`viewEdgeCount v` returns the edge bound of the underlying graph of `v`.

### <a name="val-viewhasnode"></a>`viewHasNode`

```sml
val viewHasNode : view * node_id -> bool
```

`viewHasNode (v, u)` is `true` iff `u` is in bounds and passes the node predicate of `v`.

### <a name="val-viewhasedge"></a>`viewHasEdge`

```sml
val viewHasEdge : view * edge_id -> bool
```

`viewHasEdge (v, e)` is `true` iff `e` and both its endpoints pass the predicates of `v`.

### <a name="val-viewoutdegree"></a>`viewOutDegree`

```sml
val viewOutDegree : view * node_id -> int
```

`viewOutDegree (v, u)` returns the outgoing degree of `u` in `v` (`0` if filtered out).

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidNode` if `u` is out of underlying range.

### <a name="val-viewindegree"></a>`viewInDegree`

```sml
val viewInDegree : view * node_id -> int
```

`viewInDegree (v, u)` returns the incoming degree of `u` in `v` (`0` if filtered out).

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidNode` if `u` is out of underlying range.

### <a name="val-viewfoldout"></a>`viewFoldOut`

```sml
val viewFoldOut : (node_id * edge_id * 'a -> 'a) -> 'a -> view * node_id -> 'a
```

`viewFoldOut f init (v, u)` folds `f (nbr, e, acc)` over visible outgoing edges of `u` in `v`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidNode` if `u` is out of underlying range.

### <a name="val-viewfoldin"></a>`viewFoldIn`

```sml
val viewFoldIn : (node_id * edge_id * 'a -> 'a) -> 'a -> view * node_id -> 'a
```

`viewFoldIn f init (v, u)` folds `f (nbr, e, acc)` over visible incoming edges of `u` in `v`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidNode` if `u` is out of underlying range.

### <a name="val-viewedgeendpoints"></a>`viewEdgeEndpoints`

```sml
val viewEdgeEndpoints : view * edge_id -> node_id * node_id
```

`viewEdgeEndpoints (v, e)` returns the effective `(src, dst)` endpoints of `e` in `v`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidEdge` if `e` is out of underlying range.

### <a name="val-viewedgedirected"></a>`viewEdgeDirected`

```sml
val viewEdgeDirected : view * edge_id -> bool
```

`viewEdgeDirected (v, e)` is `true` iff `e` is directed in `v`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidEdge` if `e` is out of underlying range.

### <a name="val-viewedgeweight"></a>`viewEdgeWeight`

```sml
val viewEdgeWeight : view * edge_id -> real
```

`viewEdgeWeight (v, e)` returns the weight of `e` in `v`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidEdge` if `e` is out of underlying range.

### <a name="val-materialize"></a>`materialize`

```sml
val materialize : view -> t
```

`materialize v` compacts the visible vertices and edges of `v` into a standalone CSR graph.

**Example** `nodeCount (materialize (filterNodes (fn u => u > 0) (fullView (fromEdgesUnweighted {direction = Directed, nodeCount = 3, edges = [(0, 1), (1, 2)]})))) = 2`

---

<sub>Generated by runedoc from lib/graph/graph\_csr\_sig.sml; do not edit.</sub>
