# signature GRAPH_EMBED

[Graph](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **GRAPH_EMBED**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 24 of 24 entries documented |
| Tests | not listed |
| Source | [lib/graph/graph\_embed\_sig.sml](../../../../lib/graph/graph_embed_sig.sml) |

## Synopsis

```sml
signature GRAPH_EMBED
structure GraphEmbed :> GRAPH_EMBED
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GraphEmbed`](../str/GraphEmbed.md) | Combinatorial planar half-edge (DCEL) embedding with iterative traversal. | [lib/graph/graph\_embed.sml](../../../../lib/graph/graph_embed.sml) |

Combinatorial planar half-edge (DCEL) embedding with iterative face
traversal, Euler verification, and dual graph construction.

## Interface

<pre>
signature GRAPH_EMBED =
sig
  type <a href="#type-node_id">node_id</a> = int
  type <a href="#type-dart_id">dart_id</a> = int
  type <a href="#type-face_id">face_id</a> = int
  type <a href="#type-t">t</a>
  val <a href="#val-fromdarts">fromDarts</a> : {
    <a href="#fld-fromdarts.nodecount">nodeCount</a> : int,
    <a href="#fld-fromdarts.darts">darts</a> : {origin : node_id, twin : dart_id, next : dart_id} list,
    <a href="#fld-fromdarts.outerface">outerFace</a> : face_id option
  } -&gt; t
  val <a href="#val-fromrotationsystem">fromRotationSystem</a> : {
    <a href="#fld-fromrotationsystem.nodecount">nodeCount</a> : int,
    <a href="#fld-fromrotationsystem.edgeendpoints">edgeEndpoints</a> : (node_id * node_id) vector,
    <a href="#fld-fromrotationsystem.dartorder">dartOrder</a> : dart_id list vector,
    <a href="#fld-fromrotationsystem.outerfacedart">outerFaceDart</a> : dart_id option
  } -&gt; t
  val <a href="#val-nodecount">nodeCount</a> : t -&gt; int
  val <a href="#val-edgecount">edgeCount</a> : t -&gt; int
  val <a href="#val-dartcount">dartCount</a> : t -&gt; int
  val <a href="#val-facecount">faceCount</a> : t -&gt; int
  val <a href="#val-twin">twin</a> : t * dart_id -&gt; dart_id
  val <a href="#val-next">next</a> : t * dart_id -&gt; dart_id
  val <a href="#val-prev">prev</a> : t * dart_id -&gt; dart_id
  val <a href="#val-origin">origin</a> : t * dart_id -&gt; node_id
  val <a href="#val-target">target</a> : t * dart_id -&gt; node_id
  val <a href="#val-face">face</a> : t * dart_id -&gt; face_id
  val <a href="#val-outerface">outerFace</a> : t -&gt; face_id
  val <a href="#val-withouterface">withOuterFace</a> : t * face_id -&gt; t
  val <a href="#val-faces">faces</a> : t -&gt; face_id list
  val <a href="#val-faceboundary">faceBoundary</a> : t * face_id -&gt; dart_id list
  val <a href="#val-facevertices">faceVertices</a> : t * face_id -&gt; node_id list
  val <a href="#val-vertexdarts">vertexDarts</a> : t * node_id -&gt; dart_id list
  val <a href="#val-verifyeuler">verifyEuler</a> : t -&gt; bool
  val <a href="#val-dualgraph">dualGraph</a> : t -&gt; (face_id, dart_id) Graph.t
end
</pre>

### <a name="type-node_id"></a>`node_id`

```sml
type node_id = int
```

Dense 0-based vertex identifier in `0 .. nodeCount e - 1`.

### <a name="type-dart_id"></a>`dart_id`

```sml
type dart_id = int
```

Dense 0-based half-edge (dart) identifier in `0 .. dartCount e - 1`.

### <a name="type-face_id"></a>`face_id`

```sml
type face_id = int
```

Dense 0-based face identifier in `0 .. faceCount e - 1`.

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable combinatorial planar half-edge (DCEL) embedding.

### <a name="val-fromdarts"></a>`fromDarts`

```sml
val fromDarts : {
  nodeCount : int,
  darts : {origin : node_id, twin : dart_id, next : dart_id} list,
  outerFace : face_id option
} -> t
```

`fromDarts spec` constructs a DCEL embedding from validated half-edge permutations.

Traces faces iteratively in O(D) time and selects [`outerFace`](#val-outerface) (defaulting to face `0`).

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` or `NotPlanar` if DCEL invariants fail.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromdarts.nodecount"></a>`nodeCount` | `int` |  |
| <a name="fld-fromdarts.darts"></a>`darts` | `{origin : node_id, twin : dart_id, next : dart_id} list` |  |
| <a name="fld-fromdarts.outerface"></a>`outerFace` | `face_id option` |  |

### <a name="val-fromrotationsystem"></a>`fromRotationSystem`

```sml
val fromRotationSystem : {
  nodeCount : int,
  edgeEndpoints : (node_id * node_id) vector,
  dartOrder : dart_id list vector,
  outerFaceDart : dart_id option
} -> t
```

`fromRotationSystem spec` builds a DCEL embedding from CCW cyclic outgoing dart orders per vertex.

Edge `e` corresponds to darts `2 * e` (`u -> v`) and `2 * e + 1` (`v -> u`).

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) if vertex indices, dart permutations, or endpoints are invalid.

**Example** `verifyEuler (fromRotationSystem {nodeCount = 3, edgeEndpoints = Vector.fromList [(0, 1), (1, 2), (2, 0)], dartOrder = Vector.fromList [[0, 5], [2, 1], [4, 3]], outerFaceDart = SOME 1})`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromrotationsystem.nodecount"></a>`nodeCount` | `int` |  |
| <a name="fld-fromrotationsystem.edgeendpoints"></a>`edgeEndpoints` | `(node_id * node_id) vector` |  |
| <a name="fld-fromrotationsystem.dartorder"></a>`dartOrder` | `dart_id list vector` |  |
| <a name="fld-fromrotationsystem.outerfacedart"></a>`outerFaceDart` | `dart_id option` |  |

### <a name="val-nodecount"></a>`nodeCount`

```sml
val nodeCount : t -> int
```

`nodeCount emb` returns the number of vertices in `emb`.

### <a name="val-edgecount"></a>`edgeCount`

```sml
val edgeCount : t -> int
```

`edgeCount emb` returns the number of undirected edges (`dartCount emb div 2`).

### <a name="val-dartcount"></a>`dartCount`

```sml
val dartCount : t -> int
```

`dartCount emb` returns the number of half-edges (darts) in `emb`.

### <a name="val-facecount"></a>`faceCount`

```sml
val faceCount : t -> int
```

`faceCount emb` returns the number of faces in `emb`.

### <a name="val-twin"></a>`twin`

```sml
val twin : t * dart_id -> dart_id
```

`twin (emb, d)` returns the opposite half-edge of `d` in O(1) time.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidEdge` if `d` is out of range.

### <a name="val-next"></a>`next`

```sml
val next : t * dart_id -> dart_id
```

`next (emb, d)` returns the next half-edge around `face (emb, d)` in O(1) time.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidEdge` if `d` is out of range.

### <a name="val-prev"></a>`prev`

```sml
val prev : t * dart_id -> dart_id
```

`prev (emb, d)` returns the previous half-edge around `face (emb, d)` in O(1) time.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidEdge` if `d` is out of range.

### <a name="val-origin"></a>`origin`

```sml
val origin : t * dart_id -> node_id
```

`origin (emb, d)` returns the origin vertex of half-edge `d` in O(1) time.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidEdge` if `d` is out of range.

### <a name="val-target"></a>`target`

```sml
val target : t * dart_id -> node_id
```

`target (emb, d)` returns the target vertex of half-edge `d` (`origin (emb, twin (emb, d))`).

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidEdge` if `d` is out of range.

### <a name="val-face"></a>`face`

```sml
val face : t * dart_id -> face_id
```

`face (emb, d)` returns the face identifier to the left of half-edge `d` in O(1) time.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidEdge` if `d` is out of range.

### <a name="val-outerface"></a>`outerFace`

```sml
val outerFace : t -> face_id
```

`outerFace emb` returns the designated exterior face identifier.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `faceCount emb = 0`.

### <a name="val-withouterface"></a>`withOuterFace`

```sml
val withOuterFace : t * face_id -> t
```

`withOuterFace (emb, f)` returns `emb` with designated outer face `f`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `f` is out of range.

### <a name="val-faces"></a>`faces`

```sml
val faces : t -> face_id list
```

`faces emb` returns all face identifiers `0 .. faceCount emb - 1` in ascending order.

### <a name="val-faceboundary"></a>`faceBoundary`

```sml
val faceBoundary : t * face_id -> dart_id list
```

`faceBoundary (emb, f)` returns the cyclic list of darts bounding face `f` iteratively.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `f` is out of range.

### <a name="val-facevertices"></a>`faceVertices`

```sml
val faceVertices : t * face_id -> node_id list
```

`faceVertices (emb, f)` returns the cyclic list of origin vertices along face `f`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `f` is out of range.

### <a name="val-vertexdarts"></a>`vertexDarts`

```sml
val vertexDarts : t * node_id -> dart_id list
```

`vertexDarts (emb, u)` returns the outgoing darts around vertex `u` in cyclic order.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidNode` if `u` is out of range.

### <a name="val-verifyeuler"></a>`verifyEuler`

```sml
val verifyEuler : t -> bool
```

`verifyEuler emb` verifies DCEL involution/incidence invariants and planar Euler characteristic.

### <a name="val-dualgraph"></a>`dualGraph`

```sml
val dualGraph : t -> (face_id, dart_id) Graph.t
```

`dualGraph emb` builds the undirected planar dual multigraph over faces, labeling edges with dart ids.

---

<sub>Generated by runedoc from lib/graph/graph\_embed\_sig.sml; do not edit.</sub>
