# signature MESH_SPATIAL

[3D Meshes and Geometry Processing](../README.md) &rsaquo; Graphics &rsaquo; **MESH_SPATIAL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 21 of 21 entries documented |
| Tests | not listed |
| Source | [lib/mesh/mesh\_spatial\_sig.sml](../../../../lib/mesh/mesh_spatial_sig.sml) |

## Synopsis

```sml
signature MESH_SPATIAL
structure MeshSpatial :> MESH_SPATIAL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MeshSpatial`](../str/MeshSpatial.md) |  | [lib/mesh/mesh\_spatial.sml](../../../../lib/mesh/mesh_spatial.sml) |

3D balanced KD-tree for point-cloud k-NN/radius search and adaptive 3D
octree for hierarchical spatial partitioning of points and triangles.

## Contents

[Types](#types) &middot;
[3D KD-Tree](#3d-kd-tree) &middot;
[Adaptive 3D Octree](#adaptive-3d-octree)

## Interface

<pre>
signature MESH_SPATIAL =
sig
  type <a href="#type-kdtree">kdtree</a>
  type <a href="#type-octree">octree</a>
  type <a href="#type-octree_config">octree_config</a> = {
    <a href="#fld-octree_config.maxdepth">maxDepth</a> : int,
    <a href="#fld-octree_config.leafcapacity">leafCapacity</a> : int,
    <a href="#fld-octree_config.padeps">padEps</a> : real
  }
  type <a href="#type-octree_stats">octree_stats</a> = {
    <a href="#fld-octree_stats.itemcount">itemCount</a> : int,
    <a href="#fld-octree_stats.nodecount">nodeCount</a> : int,
    <a href="#fld-octree_stats.leafcount">leafCount</a> : int,
    <a href="#fld-octree_stats.maxdepthreached">maxDepthReached</a> : int
  }
  val <a href="#val-buildkdtree">buildKdTree</a> : (int * Geom3d.point3) vector -&gt; kdtree
  val <a href="#val-kdsize">kdSize</a> : kdtree -&gt; int
  val <a href="#val-kdbounds">kdBounds</a> : kdtree -&gt; Geom3d.bbox3
  val <a href="#val-kdnearest">kdNearest</a> : kdtree * Geom3d.point3 -&gt; (int * real) option
  val <a href="#val-kdnearestk">kdNearestK</a> : kdtree * Geom3d.point3 * int -&gt; (int * real) list
  val <a href="#val-kdqueryradius">kdQueryRadius</a> : kdtree * Geom3d.point3 * real -&gt; (int * real) list
  val <a href="#val-kdquerybox">kdQueryBox</a> : kdtree * Geom3d.box3 -&gt; int list
  val <a href="#val-defaultoctreeconfig">defaultOctreeConfig</a> : octree_config
  val <a href="#val-buildpointoctree">buildPointOctree</a> : octree_config -&gt; (int * Geom3d.point3) vector -&gt; octree
  val <a href="#val-buildboxoctree">buildBoxOctree</a> : octree_config -&gt; (int * Geom3d.box3) vector -&gt; octree
  val <a href="#val-buildmeshoctree">buildMeshOctree</a> : octree_config -&gt; Mesh.t -&gt; octree
  val <a href="#val-octreebounds">octreeBounds</a> : octree -&gt; Geom3d.bbox3
  val <a href="#val-octreestats">octreeStats</a> : octree -&gt; octree_stats
  val <a href="#val-octreeleafboxes">octreeLeafBoxes</a> : octree -&gt; (int * Geom3d.box3) list
  val <a href="#val-octreequerybox">octreeQueryBox</a> : octree * Geom3d.box3 -&gt; int list
  val <a href="#val-octreequerysphere">octreeQuerySphere</a> : octree * Geom3d.point3 * real -&gt; int list
  val <a href="#val-octreequeryray">octreeQueryRay</a> : octree * Geom3d.ray3 * (real * real) -&gt; int list
end
</pre>

## Types

### <a name="type-kdtree"></a>`kdtree`

```sml
type kdtree
```

An immutable balanced 3D KD-tree indexing `(id, point3)` records.

### <a name="type-octree"></a>`octree`

```sml
type octree
```

An immutable adaptive 3D octree indexing `(id, box3)` or point entries.

### <a name="type-octree_config"></a>`octree_config`

```sml
type octree_config = {
  maxDepth : int,
  leafCapacity : int,
  padEps : real
}
```

Octree build parameters.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-octree_config.maxdepth"></a>`maxDepth` | `int` |  |
| <a name="fld-octree_config.leafcapacity"></a>`leafCapacity` | `int` |  |
| <a name="fld-octree_config.padeps"></a>`padEps` | `real` |  |

### <a name="type-octree_stats"></a>`octree_stats`

```sml
type octree_stats = {
  itemCount : int,
  nodeCount : int,
  leafCount : int,
  maxDepthReached : int
}
```

Summary statistics of a built octree.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-octree_stats.itemcount"></a>`itemCount` | `int` |  |
| <a name="fld-octree_stats.nodecount"></a>`nodeCount` | `int` |  |
| <a name="fld-octree_stats.leafcount"></a>`leafCount` | `int` |  |
| <a name="fld-octree_stats.maxdepthreached"></a>`maxDepthReached` | `int` |  |

## 3D KD-Tree

### <a name="val-buildkdtree"></a>`buildKdTree`

```sml
val buildKdTree : (int * Geom3d.point3) vector -> kdtree
```

`buildKdTree pts` builds a balanced median-split 3D KD-tree over `(id, point3)` pairs.

### <a name="val-kdsize"></a>`kdSize`

```sml
val kdSize : kdtree -> int
```

`kdSize tree` returns the number of indexed points in `tree`.

### <a name="val-kdbounds"></a>`kdBounds`

```sml
val kdBounds : kdtree -> Geom3d.bbox3
```

`kdBounds tree` returns the tight [`Geom3d.bbox3`](../../geom3d/sig/GEOM3D.md#type-bbox3) of all points in `tree`.

### <a name="val-kdnearest"></a>`kdNearest`

```sml
val kdNearest : kdtree * Geom3d.point3 -> (int * real) option
```

`kdNearest (tree, p)` returns `SOME (id, dist)` for the closest point to `p`, or `NONE` if empty.

### <a name="val-kdnearestk"></a>`kdNearestK`

```sml
val kdNearestK : kdtree * Geom3d.point3 * int -> (int * real) list
```

`kdNearestK (tree, p, k)` returns up to `k` nearest `(id, dist)` pairs sorted by ascending distance.

### <a name="val-kdqueryradius"></a>`kdQueryRadius`

```sml
val kdQueryRadius : kdtree * Geom3d.point3 * real -> (int * real) list
```

`kdQueryRadius (tree, center, radius)` returns all `(id, dist)` pairs with `dist <= radius`, sorted by ascending distance.

### <a name="val-kdquerybox"></a>`kdQueryBox`

```sml
val kdQueryBox : kdtree * Geom3d.box3 -> int list
```

`kdQueryBox (tree, box)` returns the caller IDs of all points inside or on `box`.

## Adaptive 3D Octree

### <a name="val-defaultoctreeconfig"></a>`defaultOctreeConfig`

```sml
val defaultOctreeConfig : octree_config
```

Default octree configuration (`maxDepth = 10`, `leafCapacity = 16`, `padEps = 1.0e~6`).

### <a name="val-buildpointoctree"></a>`buildPointOctree`

```sml
val buildPointOctree : octree_config -> (int * Geom3d.point3) vector -> octree
```

`buildPointOctree cfg pts` builds an adaptive octree over `(id, point3)` entries.

### <a name="val-buildboxoctree"></a>`buildBoxOctree`

```sml
val buildBoxOctree : octree_config -> (int * Geom3d.box3) vector -> octree
```

`buildBoxOctree cfg items` builds an adaptive octree over `(id, box3)` entries.

### <a name="val-buildmeshoctree"></a>`buildMeshOctree`

```sml
val buildMeshOctree : octree_config -> Mesh.t -> octree
```

`buildMeshOctree cfg m` builds an adaptive octree indexing all triangles of `m`.

### <a name="val-octreebounds"></a>`octreeBounds`

```sml
val octreeBounds : octree -> Geom3d.bbox3
```

`octreeBounds oct` returns the root [`Geom3d.bbox3`](../../geom3d/sig/GEOM3D.md#type-bbox3) of `oct`.

### <a name="val-octreestats"></a>`octreeStats`

```sml
val octreeStats : octree -> octree_stats
```

`octreeStats oct` returns node, leaf, and depth statistics of `oct`.

### <a name="val-octreeleafboxes"></a>`octreeLeafBoxes`

```sml
val octreeLeafBoxes : octree -> (int * Geom3d.box3) list
```

`octreeLeafBoxes oct` returns `(depth, box3)` for every non-empty octree leaf cell.

### <a name="val-octreequerybox"></a>`octreeQueryBox`

```sml
val octreeQueryBox : octree * Geom3d.box3 -> int list
```

`octreeQueryBox (oct, box)` returns deduplicated sorted item IDs overlapping `box`.

### <a name="val-octreequerysphere"></a>`octreeQuerySphere`

```sml
val octreeQuerySphere : octree * Geom3d.point3 * real -> int list
```

`octreeQuerySphere (oct, center, radius)` returns deduplicated sorted item IDs whose cells/bounds overlap the sphere.

### <a name="val-octreequeryray"></a>`octreeQueryRay`

```sml
val octreeQueryRay : octree * Geom3d.ray3 * (real * real) -> int list
```

`octreeQueryRay (oct, ray, (tMin, tMax))` returns candidate item IDs in leaf cells intersected by `ray`.

---

<sub>Generated by runedoc from lib/mesh/mesh\_spatial\_sig.sml; do not edit.</sub>
