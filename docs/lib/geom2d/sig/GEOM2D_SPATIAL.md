# signature GEOM2D_SPATIAL

[2D geometry](../README.md) &rsaquo; Graphics &rsaquo; **GEOM2D_SPATIAL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 24 of 24 entries documented |
| Tests | not listed |
| Source | [lib/geom2d/geom2d\_spatial\_sig.sml](../../../../lib/geom2d/geom2d_spatial_sig.sml) |

## Synopsis

```sml
signature GEOM2D_SPATIAL
structure Geom2dSpatial :> GEOM2D_SPATIAL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Geom2dSpatial`](../str/Geom2dSpatial.md) |  | [lib/geom2d/geom2d\_spatial.sml](../../../../lib/geom2d/geom2d_spatial.sml) |

2D spatial indexing structures: Barnes-Hut quadtree, STR/dynamic 2D R-tree,
and 31-bit-safe uniform spatial hash grid.

All index keys and cell hashes use [`Word32`](../../basis/str/Word32.md) / bounded 31-bit-safe integers
so `lib/geom2d` remains portable across 31-bit and 64-bit Standard ML hosts.

## Contents

[Types](#types) &middot;
[Barnes-Hut quadtree](#barnes-hut-quadtree) &middot;
[2D R-tree](#2d-r-tree) &middot;
[Uniform spatial hash](#uniform-spatial-hash)

## Interface

<pre>
signature GEOM2D_SPATIAL =
sig
  type <a href="#type-body">body</a> = {<a href="#fld-body.id">id</a> : int, <a href="#fld-body.pos">pos</a> : Geom2d.point, <a href="#fld-body.mass">mass</a> : real}
  type <a href="#type-quad_moment">quad_moment</a> = {<a href="#fld-quad_moment.qxx">qxx</a> : real, <a href="#fld-quad_moment.qxy">qxy</a> : real, <a href="#fld-quad_moment.qyy">qyy</a> : real}
  type <a href="#type-force_node">force_node</a> = {
    <a href="#fld-force_node.pos">pos</a> : Geom2d.point,
    <a href="#fld-force_node.mass">mass</a> : real,
    <a href="#fld-force_node.distsq">distSq</a> : real,
    <a href="#fld-force_node.quadrupole">quadrupole</a> : quad_moment option
  }
  type <a href="#type-quadtree">quadtree</a>
  type <a href="#type-rtree">rtree</a>
  type <a href="#type-spatial_hash">spatial_hash</a>
  val <a href="#val-buildquadtree">buildQuadtree</a> : {<a href="#fld-buildquadtree.quadrupole">quadrupole</a> : bool} -&gt; body vector -&gt; quadtree
  val <a href="#val-foldforces">foldForces</a> : {<a href="#fld-foldforces.theta">theta</a> : real, <a href="#fld-foldforces.softening">softening</a> : real} -&gt; quadtree -&gt; Geom2d.point -&gt; (force_node * 'a -&gt; 'a) -&gt; 'a -&gt; 'a
  val <a href="#val-queryquadbox">queryQuadBox</a> : quadtree * Geom2d.box -&gt; body list
  val <a href="#val-nearestkquad">nearestKQuad</a> : quadtree * Geom2d.point * int -&gt; (body * real) list
  val <a href="#val-quadbounds">quadBounds</a> : quadtree -&gt; Geom2d.bbox
  val <a href="#val-quadsize">quadSize</a> : quadtree -&gt; int
  val <a href="#val-emptyrtree">emptyRtree</a> : rtree
  val <a href="#val-bulkloadrtree">bulkLoadRtree</a> : (int * Geom2d.box) vector -&gt; rtree
  val <a href="#val-insertrtree">insertRtree</a> : rtree * int * Geom2d.box -&gt; rtree
  val <a href="#val-deletertree">deleteRtree</a> : rtree * int * Geom2d.box -&gt; rtree
  val <a href="#val-queryrtreebox">queryRtreeBox</a> : rtree * Geom2d.box -&gt; int list
  val <a href="#val-queryrtreepoint">queryRtreePoint</a> : rtree * Geom2d.point * real -&gt; int list
  val <a href="#val-nearestkrtree">nearestKRtree</a> : rtree * Geom2d.point * int -&gt; (int * real) list
  val <a href="#val-rtreesize">rtreeSize</a> : rtree -&gt; int
  val <a href="#val-rtreebounds">rtreeBounds</a> : rtree -&gt; Geom2d.bbox
  val <a href="#val-buildhash">buildHash</a> : real -&gt; (int * Geom2d.box) vector -&gt; spatial_hash
  val <a href="#val-queryhashbox">queryHashBox</a> : spatial_hash * Geom2d.box -&gt; int list
  val <a href="#val-hashsize">hashSize</a> : spatial_hash -&gt; int
end
</pre>

## Types

### <a name="type-body"></a>`body`

```sml
type body = {id : int, pos : Geom2d.point, mass : real}
```

A weighted 2D point body stored in a Barnes-Hut quadtree.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-body.id"></a>`id` | `int` |  |
| <a name="fld-body.pos"></a>`pos` | `Geom2d.point` |  |
| <a name="fld-body.mass"></a>`mass` | `real` |  |

### <a name="type-quad_moment"></a>`quad_moment`

```sml
type quad_moment = {qxx : real, qxy : real, qyy : real}
```

Second-order central mass moments `(qxx, qxy, qyy)` around a cell's center of mass.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quad_moment.qxx"></a>`qxx` | `real` |  |
| <a name="fld-quad_moment.qxy"></a>`qxy` | `real` |  |
| <a name="fld-quad_moment.qyy"></a>`qyy` | `real` |  |

### <a name="type-force_node"></a>`force_node`

```sml
type force_node = {
  pos : Geom2d.point,
  mass : real,
  distSq : real,
  quadrupole : quad_moment option
}
```

A Barnes-Hut leaf or accepted multipole cell passed to [`foldForces`](#val-foldforces).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-force_node.pos"></a>`pos` | `Geom2d.point` |  |
| <a name="fld-force_node.mass"></a>`mass` | `real` |  |
| <a name="fld-force_node.distsq"></a>`distSq` | `real` |  |
| <a name="fld-force_node.quadrupole"></a>`quadrupole` | `quad_moment option` |  |

### <a name="type-quadtree"></a>`quadtree`

```sml
type quadtree
```

A 2D Barnes-Hut quadtree supporting multipole force folding and spatial queries.

### <a name="type-rtree"></a>`rtree`

```sml
type rtree
```

A 2D R-tree storing `(id, box)` entries with STR bulk-loading and dynamic updates.

### <a name="type-spatial_hash"></a>`spatial_hash`

```sml
type spatial_hash
```

A 2D uniform grid spatial hash over `(id, box)` entries.

## Barnes-Hut quadtree

### <a name="val-buildquadtree"></a>`buildQuadtree`

```sml
val buildQuadtree : {quadrupole : bool} -> body vector -> quadtree
```

`buildQuadtree opts bodies` constructs a 2D Barnes-Hut quadtree from `bodies`.

Depth is capped at 32 so coincident or sub-ULP points collect into one leaf.
If `quadrupole` is `true`, each cell caches second-order central moments.

**Example** `quadSize (buildQuadtree {quadrupole = false} (Vector.fromList [{id = 0, pos = Geom2d.pt (1.0, 2.0), mass = 1.0}])) = 1`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-buildquadtree.quadrupole"></a>`quadrupole` | `bool` |  |

### <a name="val-foldforces"></a>`foldForces`

```sml
val foldForces : {theta : real, softening : real} -> quadtree -> Geom2d.point -> (force_node * 'a -> 'a) -> 'a -> 'a
```

`foldForces opts qt target f init` folds Barnes-Hut cell approximations toward `target`.

Cells satisfying `cellSize < theta * dist` are passed as one aggregate [`force_node`](#type-force_node)
with `distSq = dx * dx + dy * dy + softening * softening`.

**Example** `let val qt = buildQuadtree {quadrupole = false} (Vector.fromList [{id = 0, pos = Geom2d.pt (3.0, 4.0), mass = 2.0}]) in Real.== (foldForces {theta = 0.5, softening = 0.0} qt Geom2d.origin (fn (n, acc) => acc + #mass n) 0.0, 2.0) end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-foldforces.theta"></a>`theta` | `real` |  |
| <a name="fld-foldforces.softening"></a>`softening` | `real` |  |

### <a name="val-queryquadbox"></a>`queryQuadBox`

```sml
val queryQuadBox : quadtree * Geom2d.box -> body list
```

`queryQuadBox (qt, box)` returns all bodies whose positions lie inside `box`.

**Example** `List.length (queryQuadBox (buildQuadtree {quadrupole = false} (Vector.fromList [{id = 1, pos = Geom2d.pt (2.0, 2.0), mass = 1.0}]), Geom2d.boxFromRect {x = 0.0, y = 0.0, width = 5.0, height = 5.0})) = 1`

### <a name="val-nearestkquad"></a>`nearestKQuad`

```sml
val nearestKQuad : quadtree * Geom2d.point * int -> (body * real) list
```

`nearestKQuad (qt, p, k)` returns the `k` bodies nearest to `p`, sorted by ascending distance.

**Example** `List.length (nearestKQuad (buildQuadtree {quadrupole = false} (Vector.fromList [{id = 1, pos = Geom2d.pt (1.0, 0.0), mass = 1.0}, {id = 2, pos = Geom2d.pt (5.0, 0.0), mass = 1.0}]), Geom2d.origin, 1)) = 1`

### <a name="val-quadbounds"></a>`quadBounds`

```sml
val quadBounds : quadtree -> Geom2d.bbox
```

`quadBounds qt` returns the tight bounding box of all bodies in `qt`, or `EmptyBox`.

### <a name="val-quadsize"></a>`quadSize`

```sml
val quadSize : quadtree -> int
```

`quadSize qt` returns the number of finite bodies stored in `qt`.

## 2D R-tree

### <a name="val-emptyrtree"></a>`emptyRtree`

```sml
val emptyRtree : rtree
```

The empty 2D R-tree.

**Example** `rtreeSize emptyRtree = 0`

### <a name="val-bulkloadrtree"></a>`bulkLoadRtree`

```sml
val bulkLoadRtree : (int * Geom2d.box) vector -> rtree
```

`bulkLoadRtree entries` builds a 2D R-tree from `(id, box)` pairs using STR packing.

**Example** `rtreeSize (bulkLoadRtree (Vector.fromList [(1, Geom2d.boxFromRect {x = 0.0, y = 0.0, width = 2.0, height = 2.0})])) = 1`

### <a name="val-insertrtree"></a>`insertRtree`

```sml
val insertRtree : rtree * int * Geom2d.box -> rtree
```

`insertRtree (tree, id, box)` returns a new R-tree with `(id, box)` inserted.

**Example** `rtreeSize (insertRtree (emptyRtree, 7, Geom2d.boxFromRect {x = 1.0, y = 1.0, width = 2.0, height = 2.0})) = 1`

### <a name="val-deletertree"></a>`deleteRtree`

```sml
val deleteRtree : rtree * int * Geom2d.box -> rtree
```

`deleteRtree (tree, id, box)` removes one entry matching `id` whose bounds overlap `box`.

**Example** `let val b = Geom2d.boxFromRect {x = 0.0, y = 0.0, width = 3.0, height = 3.0} in rtreeSize (deleteRtree (insertRtree (emptyRtree, 4, b), 4, b)) = 0 end`

### <a name="val-queryrtreebox"></a>`queryRtreeBox`

```sml
val queryRtreeBox : rtree * Geom2d.box -> int list
```

`queryRtreeBox (tree, box)` returns the ids of all entries whose boxes intersect `box`.

**Example** `queryRtreeBox (bulkLoadRtree (Vector.fromList [(3, Geom2d.boxFromRect {x = 1.0, y = 1.0, width = 2.0, height = 2.0})]), Geom2d.boxFromRect {x = 2.0, y = 2.0, width = 5.0, height = 5.0}) = [3]`

### <a name="val-queryrtreepoint"></a>`queryRtreePoint`

```sml
val queryRtreePoint : rtree * Geom2d.point * real -> int list
```

`queryRtreePoint (tree, p, radius)` returns ids of entries within Euclidean distance `radius` of `p`.

**Example** `queryRtreePoint (bulkLoadRtree (Vector.fromList [(5, Geom2d.boxFromRect {x = 3.0, y = 4.0, width = 1.0, height = 1.0})]), Geom2d.origin, 5.0) = [5]`

### <a name="val-nearestkrtree"></a>`nearestKRtree`

```sml
val nearestKRtree : rtree * Geom2d.point * int -> (int * real) list
```

`nearestKRtree (tree, p, k)` returns up to `k` `(id, dist)` pairs nearest to `p`, sorted ascending.

**Example** `case nearestKRtree (bulkLoadRtree (Vector.fromList [(9, Geom2d.boxFromRect {x = 3.0, y = 4.0, width = 1.0, height = 1.0})]), Geom2d.origin, 1) of [(id, d)] => id = 9 andalso Real.abs (d - 5.0) < 1.0e~12 | _ => false`

### <a name="val-rtreesize"></a>`rtreeSize`

```sml
val rtreeSize : rtree -> int
```

`rtreeSize tree` returns the number of entries in `tree`.

### <a name="val-rtreebounds"></a>`rtreeBounds`

```sml
val rtreeBounds : rtree -> Geom2d.bbox
```

`rtreeBounds tree` returns the bounding box enclosing all entries in `tree`, or `EmptyBox`.

## Uniform spatial hash

### <a name="val-buildhash"></a>`buildHash`

```sml
val buildHash : real -> (int * Geom2d.box) vector -> spatial_hash
```

`buildHash cellSize entries` builds a uniform grid hash with cell width `cellSize`.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `cellSize <= 0.0` or is non-finite.

**Example** `hashSize (buildHash 10.0 (Vector.fromList [(1, Geom2d.boxFromRect {x = 0.0, y = 0.0, width = 5.0, height = 5.0})])) = 1`

### <a name="val-queryhashbox"></a>`queryHashBox`

```sml
val queryHashBox : spatial_hash * Geom2d.box -> int list
```

`queryHashBox (hash, box)` returns the deduplicated ids of entries whose boxes intersect `box`.

**Example** `queryHashBox (buildHash 10.0 (Vector.fromList [(2, Geom2d.boxFromRect {x = 1.0, y = 1.0, width = 3.0, height = 3.0})]), Geom2d.boxFromRect {x = 2.0, y = 2.0, width = 2.0, height = 2.0}) = [2]`

### <a name="val-hashsize"></a>`hashSize`

```sml
val hashSize : spatial_hash -> int
```

`hashSize hash` returns the number of finite entries indexed in `hash`.

---

<sub>Generated by runedoc from lib/geom2d/geom2d\_spatial\_sig.sml; do not edit.</sub>
