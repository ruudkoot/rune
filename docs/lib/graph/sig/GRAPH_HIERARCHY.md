# signature GRAPH_HIERARCHY

[Graph](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **GRAPH_HIERARCHY**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 25 of 25 entries documented |
| Tests | not listed |
| Source | [lib/graph/graph\_hierarchy\_sig.sml](../../../../lib/graph/graph_hierarchy_sig.sml) |

## Synopsis

```sml
signature GRAPH_HIERARCHY
structure GraphHierarchy :> GRAPH_HIERARCHY
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GraphHierarchy`](../str/GraphHierarchy.md) | General rooted cluster, nesting, coarsening, and dendrogram hierarchies. | [lib/graph/graph\_hierarchy.sml](../../../../lib/graph/graph_hierarchy.sml) |

General rooted cluster, nesting, coarsening, and dendrogram hierarchies.

## Interface

<pre>
signature GRAPH_HIERARCHY =
sig
  type <a href="#type-cluster_id">cluster_id</a> = int
  type <a href="#type-node_id">node_id</a> = int
  type <a href="#type-level">level</a> = {<a href="#fld-level.finetocoarse">fineToCoarse</a> : int vector, <a href="#fld-level.coarsecount">coarseCount</a> : int}
  type <a href="#type-dendrogram_merge">dendrogram_merge</a> = {<a href="#fld-dendrogram_merge.left">left</a> : cluster_id, <a href="#fld-dendrogram_merge.right">right</a> : cluster_id, <a href="#fld-dendrogram_merge.height">height</a> : real}
  type <a href="#type-t">t</a>
  val <a href="#val-empty">empty</a> : unit -&gt; t
  val <a href="#val-flat">flat</a> : int -&gt; t
  val <a href="#val-fromparentarray">fromParentArray</a> : {
    <a href="#fld-fromparentarray.clustercount">clusterCount</a> : int,
    <a href="#fld-fromparentarray.clusterparents">clusterParents</a> : cluster_id option vector,
    <a href="#fld-fromparentarray.nodeclusters">nodeClusters</a> : cluster_id vector
  } -&gt; t
  val <a href="#val-fromtree">fromTree</a> : {
    <a href="#fld-fromtree.root">root</a> : cluster_id,
    <a href="#fld-fromtree.children">children</a> : cluster_id -&gt; cluster_id list,
    <a href="#fld-fromtree.nodecluster">nodeCluster</a> : node_id -&gt; cluster_id,
    <a href="#fld-fromtree.clustercount">clusterCount</a> : int,
    <a href="#fld-fromtree.nodecount">nodeCount</a> : int
  } -&gt; t
  val <a href="#val-fromcoarseningchain">fromCoarseningChain</a> : level list -&gt; t
  val <a href="#val-fromdendrogram">fromDendrogram</a> : {<a href="#fld-fromdendrogram.leafcount">leafCount</a> : int, <a href="#fld-fromdendrogram.merges">merges</a> : dendrogram_merge list} -&gt; t
  val <a href="#val-clustercount">clusterCount</a> : t -&gt; int
  val <a href="#val-nodecount">nodeCount</a> : t -&gt; int
  val <a href="#val-root">root</a> : t -&gt; cluster_id
  val <a href="#val-parent">parent</a> : t * cluster_id -&gt; cluster_id option
  val <a href="#val-nodecluster">nodeCluster</a> : t * node_id -&gt; cluster_id
  val <a href="#val-children">children</a> : t * cluster_id -&gt; cluster_id list
  val <a href="#val-directnodes">directNodes</a> : t * cluster_id -&gt; node_id list
  val <a href="#val-depth">depth</a> : t * cluster_id -&gt; int
  val <a href="#val-clusterheight">clusterHeight</a> : t * cluster_id -&gt; real
  val <a href="#val-lca">lca</a> : t * cluster_id * cluster_id -&gt; cluster_id
  val <a href="#val-nodelca">nodeLca</a> : t * node_id * node_id -&gt; cluster_id
  val <a href="#val-leaves">leaves</a> : t * cluster_id -&gt; node_id list
  val <a href="#val-inducedcut">inducedCut</a> : t * cluster_id * GraphCsr.t -&gt; GraphCsr.edge_id list
  val <a href="#val-coarseninglevels">coarseningLevels</a> : t -&gt; level list
end
</pre>

### <a name="type-cluster_id"></a>`cluster_id`

```sml
type cluster_id = int
```

Dense 0-based cluster identifier.

### <a name="type-node_id"></a>`node_id`

```sml
type node_id = int
```

Dense 0-based vertex identifier.

### <a name="type-level"></a>`level`

```sml
type level = {fineToCoarse : int vector, coarseCount : int}
```

One level of a bottom-up multilevel coarsening chain.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-level.finetocoarse"></a>`fineToCoarse` | `int vector` |  |
| <a name="fld-level.coarsecount"></a>`coarseCount` | `int` |  |

### <a name="type-dendrogram_merge"></a>`dendrogram_merge`

```sml
type dendrogram_merge = {left : cluster_id, right : cluster_id, height : real}
```

One binary merge step in a hierarchical clustering dendrogram.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dendrogram_merge.left"></a>`left` | `cluster_id` |  |
| <a name="fld-dendrogram_merge.right"></a>`right` | `cluster_id` |  |
| <a name="fld-dendrogram_merge.height"></a>`height` | `real` |  |

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable rooted cluster hierarchy over vertices `0 .. nodeCount h - 1`.

### <a name="val-empty"></a>`empty`

```sml
val empty : unit -> t
```

`empty ()` returns an empty hierarchy with zero clusters and zero vertices.

**Example** `clusterCount (empty ()) = 0 andalso nodeCount (empty ()) = 0`

### <a name="val-flat"></a>`flat`

```sml
val flat : int -> t
```

`flat n` returns a single-cluster hierarchy with root `0` containing vertices `0 .. n - 1`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `n < 0`.

**Example** `clusterCount (flat 4) = 1 andalso length (leaves (flat 4, 0)) = 4`

### <a name="val-fromparentarray"></a>`fromParentArray`

```sml
val fromParentArray : {
  clusterCount : int,
  clusterParents : cluster_id option vector,
  nodeClusters : cluster_id vector
} -> t
```

`fromParentArray spec` builds a hierarchy from parent links and vertex cluster assignments.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) on invalid cluster counts, cycles, multiple roots, or bad indices.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromparentarray.clustercount"></a>`clusterCount` | `int` |  |
| <a name="fld-fromparentarray.clusterparents"></a>`clusterParents` | `cluster_id option vector` |  |
| <a name="fld-fromparentarray.nodeclusters"></a>`nodeClusters` | `cluster_id vector` |  |

### <a name="val-fromtree"></a>`fromTree`

```sml
val fromTree : {
  root : cluster_id,
  children : cluster_id -> cluster_id list,
  nodeCluster : node_id -> cluster_id,
  clusterCount : int,
  nodeCount : int
} -> t
```

`fromTree spec` builds a hierarchy from a root, child adjacency function, and node mapping.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) if unreachable clusters, cycles, or out-of-range ids occur.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromtree.root"></a>`root` | `cluster_id` |  |
| <a name="fld-fromtree.children"></a>`children` | `cluster_id -> cluster_id list` |  |
| <a name="fld-fromtree.nodecluster"></a>`nodeCluster` | `node_id -> cluster_id` |  |
| <a name="fld-fromtree.clustercount"></a>`clusterCount` | `int` |  |
| <a name="fld-fromtree.nodecount"></a>`nodeCount` | `int` |  |

### <a name="val-fromcoarseningchain"></a>`fromCoarseningChain`

```sml
val fromCoarseningChain : level list -> t
```

`fromCoarseningChain levels` constructs a cluster hierarchy from multilevel coarsening contractions.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) if consecutive level sizes or coarse indices are inconsistent.

### <a name="val-fromdendrogram"></a>`fromDendrogram`

```sml
val fromDendrogram : {leafCount : int, merges : dendrogram_merge list} -> t
```

`fromDendrogram {leafCount, merges}` converts a binary merge dendrogram into a hierarchy.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) on invalid leaf counts, non-tree merges, or non-finite heights.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromdendrogram.leafcount"></a>`leafCount` | `int` |  |
| <a name="fld-fromdendrogram.merges"></a>`merges` | `dendrogram_merge list` |  |

### <a name="val-clustercount"></a>`clusterCount`

```sml
val clusterCount : t -> int
```

`clusterCount h` returns the number of clusters in `h`.

### <a name="val-nodecount"></a>`nodeCount`

```sml
val nodeCount : t -> int
```

`nodeCount h` returns the number of vertices indexed by `h`.

### <a name="val-root"></a>`root`

```sml
val root : t -> cluster_id
```

`root h` returns the root cluster identifier of `h`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `clusterCount h = 0`.

### <a name="val-parent"></a>`parent`

```sml
val parent : t * cluster_id -> cluster_id option
```

`parent (h, c)` returns `SOME p` for the parent cluster of `c`, or `NONE` if `c` is the root.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `c` is out of range.

### <a name="val-nodecluster"></a>`nodeCluster`

```sml
val nodeCluster : t * node_id -> cluster_id
```

`nodeCluster (h, u)` returns the immediate cluster containing vertex `u`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidNode` if `u` is out of range.

### <a name="val-children"></a>`children`

```sml
val children : t * cluster_id -> cluster_id list
```

`children (h, c)` returns the direct child clusters of `c`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `c` is out of range.

### <a name="val-directnodes"></a>`directNodes`

```sml
val directNodes : t * cluster_id -> node_id list
```

`directNodes (h, c)` returns vertices directly assigned to cluster `c` (excluding strict subclusters).

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `c` is out of range.

### <a name="val-depth"></a>`depth`

```sml
val depth : t * cluster_id -> int
```

`depth (h, c)` returns the depth of cluster `c` from `root h` (`0` at the root).

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `c` is out of range.

### <a name="val-clusterheight"></a>`clusterHeight`

```sml
val clusterHeight : t * cluster_id -> real
```

`clusterHeight (h, c)` returns the dendrogram merge height of `c` (`0.0` for leaf or flat clusters).

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `c` is out of range.

### <a name="val-lca"></a>`lca`

```sml
val lca : t * cluster_id * cluster_id -> cluster_id
```

`lca (h, c1, c2)` returns the lowest common ancestor cluster of `c1` and `c2` in O(log C) time.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if either cluster is out of range.

### <a name="val-nodelca"></a>`nodeLca`

```sml
val nodeLca : t * node_id * node_id -> cluster_id
```

`nodeLca (h, u, v)` returns the lowest common ancestor cluster of vertices `u` and `v`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidNode` if either vertex is out of range.

### <a name="val-leaves"></a>`leaves`

```sml
val leaves : t * cluster_id -> node_id list
```

`leaves (h, c)` returns all vertices contained anywhere in the subtree rooted at `c`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `c` is out of range.

### <a name="val-inducedcut"></a>`inducedCut`

```sml
val inducedCut : t * cluster_id * GraphCsr.t -> GraphCsr.edge_id list
```

`inducedCut (h, c, csr)` returns all edge ids of `csr` crossing between `leaves (h, c)` and its complement.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) on invalid cluster id or if `GraphCsr.nodeCount csr < nodeCount h`.

### <a name="val-coarseninglevels"></a>`coarseningLevels`

```sml
val coarseningLevels : t -> level list
```

`coarseningLevels h` returns the bottom-up coarsening level chain for `h`.

---

<sub>Generated by runedoc from lib/graph/graph\_hierarchy\_sig.sml; do not edit.</sub>
