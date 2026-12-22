# signature GRAPH_DYNAMIC

[Graph](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **GRAPH_DYNAMIC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/graph/graph\_dynamic\_sig.sml](../../../../lib/graph/graph_dynamic_sig.sml) |

## Synopsis

```sml
signature GRAPH_DYNAMIC
structure GraphDynamic :> GRAPH_DYNAMIC
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GraphDynamic`](../str/GraphDynamic.md) | Temporal evolving graphs over time intervals and event streams. | [lib/graph/graph\_dynamic.sml](../../../../lib/graph/graph_dynamic.sml) |

Temporal evolving graphs over time intervals and event streams with
snapshots, time windows, and earliest-arrival temporal shortest paths.

## Interface

<pre>
signature GRAPH_DYNAMIC =
sig
  type <a href="#type-node_id">node_id</a> = int
  type <a href="#type-edge_id">edge_id</a> = int
  type <a href="#type-interval">interval</a> = {<a href="#fld-interval.tstart">tStart</a> : real, <a href="#fld-interval.tend">tEnd</a> : real}
  datatype ('n, 'e) <a href="#type-event">event</a> =
      <a href="#con-addnode">AddNode</a> of {<a href="#fld-addnode.time">time</a> : real, <a href="#fld-addnode.id">id</a> : node_id, <a href="#fld-addnode.data">data</a> : 'n}
    | <a href="#con-delnode">DelNode</a> of {<a href="#fld-delnode.time">time</a> : real, <a href="#fld-delnode.id">id</a> : node_id}
    | <a href="#con-addedge">AddEdge</a> of {<a href="#fld-addedge.time">time</a> : real, <a href="#fld-addedge.id">id</a> : edge_id, <a href="#fld-addedge.src">src</a> : node_id, <a href="#fld-addedge.dst">dst</a> : node_id, <a href="#fld-addedge.data">data</a> : 'e, <a href="#fld-addedge.directed">directed</a> : bool}
    | <a href="#con-deledge">DelEdge</a> of {<a href="#fld-deledge.time">time</a> : real, <a href="#fld-deledge.id">id</a> : edge_id}
    | <a href="#con-setweight">SetWeight</a> of {<a href="#fld-setweight.time">time</a> : real, <a href="#fld-setweight.id">id</a> : edge_id, <a href="#fld-setweight.data">data</a> : 'e}
  type ('n, 'e) <a href="#type-t">t</a>
  val <a href="#val-empty">empty</a> : GraphCsr.direction -&gt; ('n, 'e) t
  val <a href="#val-fromintervals">fromIntervals</a> : GraphCsr.direction -&gt; {
    <a href="#fld-fromintervals.nodes">nodes</a> : {id : node_id, data : 'n, intervals : interval list} list,
    <a href="#fld-fromintervals.edges">edges</a> : {id : edge_id, src : node_id, dst : node_id, data : 'e, directed : bool, intervals : interval list} list
  } -&gt; ('n, 'e) t
  val <a href="#val-fromevents">fromEvents</a> : GraphCsr.direction * ('n, 'e) event list -&gt; ('n, 'e) t
  val <a href="#val-applyevents">applyEvents</a> : ('n, 'e) event list * ('n, 'e) t -&gt; ('n, 'e) t
  val <a href="#val-direction">direction</a> : ('n, 'e) t -&gt; GraphCsr.direction
  val <a href="#val-events">events</a> : ('n, 'e) t -&gt; ('n, 'e) event list
  val <a href="#val-timebounds">timeBounds</a> : ('n, 'e) t -&gt; (real * real) option
  val <a href="#val-snapshotat">snapshotAt</a> : real -&gt; ('n, 'e) t -&gt; ('n, 'e) Graph.t
  val <a href="#val-window">window</a> : real * real -&gt; ('n, 'e) t -&gt; ('n, 'e) Graph.t
  val <a href="#val-temporalshortestpath">temporalShortestPath</a> : {
    <a href="#fld-temporalshortestpath.graph">graph</a> : ('n, 'e) t,
    <a href="#fld-temporalshortestpath.src">src</a> : node_id,
    <a href="#fld-temporalshortestpath.dst">dst</a> : node_id,
    <a href="#fld-temporalshortestpath.tstart">tStart</a> : real,
    <a href="#fld-temporalshortestpath.tend">tEnd</a> : real,
    <a href="#fld-temporalshortestpath.traveltime">travelTime</a> : 'e -&gt; real
  } -&gt; {
    arrivalTime : real,
    hops : (node_id * edge_id * real * real) list
  } option
end
</pre>

### <a name="type-node_id"></a>`node_id`

```sml
type node_id = int
```

Vertex identifier within a temporal graph.

### <a name="type-edge_id"></a>`edge_id`

```sml
type edge_id = int
```

Edge identifier within a temporal graph.

### <a name="type-interval"></a>`interval`

```sml
type interval = {tStart : real, tEnd : real}
```

Inclusive temporal interval `[tStart, tEnd]` with `tStart <= tEnd`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-interval.tstart"></a>`tStart` | `real` |  |
| <a name="fld-interval.tend"></a>`tEnd` | `real` |  |

### <a name="type-event"></a>`event`

```sml
datatype ('n, 'e) event =
    AddNode of {time : real, id : node_id, data : 'n}
  | DelNode of {time : real, id : node_id}
  | AddEdge of {time : real, id : edge_id, src : node_id, dst : node_id, data : 'e, directed : bool}
  | DelEdge of {time : real, id : edge_id}
  | SetWeight of {time : real, id : edge_id, data : 'e}
```

Discrete timestamped mutation event in a dynamic graph stream.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-addnode"></a>`AddNode` | `{time : real, id : node_id, data : 'n}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-addnode.time"></a>`time` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-addnode.id"></a>`id` | `node_id` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-addnode.data"></a>`data` | `'n` |  |
| <a name="con-delnode"></a>`DelNode` | `{time : real, id : node_id}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-delnode.time"></a>`time` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-delnode.id"></a>`id` | `node_id` |  |
| <a name="con-addedge"></a>`AddEdge` | `{time : real, id : edge_id, src : node_id, dst : node_id, data : 'e, directed : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-addedge.time"></a>`time` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-addedge.id"></a>`id` | `edge_id` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-addedge.src"></a>`src` | `node_id` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-addedge.dst"></a>`dst` | `node_id` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-addedge.data"></a>`data` | `'e` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-addedge.directed"></a>`directed` | `bool` |  |
| <a name="con-deledge"></a>`DelEdge` | `{time : real, id : edge_id}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-deledge.time"></a>`time` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-deledge.id"></a>`id` | `edge_id` |  |
| <a name="con-setweight"></a>`SetWeight` | `{time : real, id : edge_id, data : 'e}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-setweight.time"></a>`time` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-setweight.id"></a>`id` | `edge_id` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-setweight.data"></a>`data` | `'e` |  |

### <a name="type-t"></a>`t`

```sml
type ('n, 'e) t
```

Immutable temporal graph with directionality mode, node labels `'n`, and edge payloads `'e`.

### <a name="val-empty"></a>`empty`

```sml
val empty : GraphCsr.direction -> ('n, 'e) t
```

`empty dir` returns an empty temporal graph with directionality `dir`.

**Example** `Graph.isEmpty (snapshotAt 0.0 (empty GraphCsr.Directed))`

### <a name="val-fromintervals"></a>`fromIntervals`

```sml
val fromIntervals : GraphCsr.direction -> {
  nodes : {id : node_id, data : 'n, intervals : interval list} list,
  edges : {id : edge_id, src : node_id, dst : node_id, data : 'e, directed : bool, intervals : interval list} list
} -> ('n, 'e) t
```

`fromIntervals dir spec` constructs a temporal graph from explicit node and edge intervals.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) on invalid intervals (`tStart > tEnd` or `NaN`), bad ids, or direction mismatch.

**Example** `Graph.nodeCount (snapshotAt 2.0 (fromIntervals GraphCsr.Directed {nodes = [{id = 0, data = "a", intervals = [{tStart = 1.0, tEnd = 3.0}]}], edges = []})) = 1`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromintervals.nodes"></a>`nodes` | `{id : node_id, data : 'n, intervals : interval list} list` |  |
| <a name="fld-fromintervals.edges"></a>`edges` | `{id : edge_id, src : node_id, dst : node_id, data : 'e, directed : bool, intervals : interval list} list` |  |

### <a name="val-fromevents"></a>`fromEvents`

```sml
val fromEvents : GraphCsr.direction * ('n, 'e) event list -> ('n, 'e) t
```

`fromEvents (dir, evs)` compiles a timestamped event stream into a temporal graph.

Events are ordered stably by `time`, preserving input order on equal timestamps.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) on non-finite timestamps, negative ids, or direction mismatch.

### <a name="val-applyevents"></a>`applyEvents`

```sml
val applyEvents : ('n, 'e) event list * ('n, 'e) t -> ('n, 'e) t
```

`applyEvents (evs, g)` returns a temporal graph incorporating additional events `evs` onto `g`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) on invalid timestamps, ids, or direction mismatch.

### <a name="val-direction"></a>`direction`

```sml
val direction : ('n, 'e) t -> GraphCsr.direction
```

`direction g` returns the directionality mode of `g`.

### <a name="val-events"></a>`events`

```sml
val events : ('n, 'e) t -> ('n, 'e) event list
```

`events g` returns the recorded event stream of `g` in canonical timestamp order.

### <a name="val-timebounds"></a>`timeBounds`

```sml
val timeBounds : ('n, 'e) t -> (real * real) option
```

`timeBounds g` returns `SOME (minStart, maxEnd)` across finite spell endpoints, or `NONE` if empty.

### <a name="val-snapshotat"></a>`snapshotAt`

```sml
val snapshotAt : real -> ('n, 'e) t -> ('n, 'e) Graph.t
```

`snapshotAt t g` extracts the static [`Graph.t`](../sig/GRAPH.md#type-t) of vertices and edges active at instant `t`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `t` is `NaN`.

### <a name="val-window"></a>`window`

```sml
val window : real * real -> ('n, 'e) t -> ('n, 'e) Graph.t
```

`window (t0, t1) g` extracts the aggregated [`Graph.t`](../sig/GRAPH.md#type-t) active anywhere within `[t0, t1]`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `t0 > t1` or either bound is `NaN`.

### <a name="val-temporalshortestpath"></a>`temporalShortestPath`

```sml
val temporalShortestPath : {
  graph : ('n, 'e) t,
  src : node_id,
  dst : node_id,
  tStart : real,
  tEnd : real,
  travelTime : 'e -> real
} -> {
  arrivalTime : real,
  hops : (node_id * edge_id * real * real) list
} option
```

`temporalShortestPath spec` finds an earliest-arrival path from `src` to `dst` in `[tStart, tEnd]`.

Each hop in the returned list is `(nextNode, edgeId, departTime, arriveTime)`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) on missing endpoints, invalid time bounds, or negative/non-finite travel times.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-temporalshortestpath.graph"></a>`graph` | `('n, 'e) t` |  |
| <a name="fld-temporalshortestpath.src"></a>`src` | `node_id` |  |
| <a name="fld-temporalshortestpath.dst"></a>`dst` | `node_id` |  |
| <a name="fld-temporalshortestpath.tstart"></a>`tStart` | `real` |  |
| <a name="fld-temporalshortestpath.tend"></a>`tEnd` | `real` |  |
| <a name="fld-temporalshortestpath.traveltime"></a>`travelTime` | `'e -> real` |  |

---

<sub>Generated by runedoc from lib/graph/graph\_dynamic\_sig.sml; do not edit.</sub>
