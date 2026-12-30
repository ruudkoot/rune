# signature GEOM3D_SPATIAL

[3D geometry](../README.md) &rsaquo; Graphics &rsaquo; **GEOM3D_SPATIAL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 23 of 23 entries documented |
| Tests | not listed |
| Source | [lib/geom3d/geom3d\_spatial\_sig.sml](../../../../lib/geom3d/geom3d_spatial_sig.sml) |

## Synopsis

```sml
signature GEOM3D_SPATIAL
structure Geom3dSpatial :> GEOM3D_SPATIAL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Geom3dSpatial`](../str/Geom3dSpatial.md) |  | [lib/geom3d/geom3d\_spatial.sml](../../../../lib/geom3d/geom3d_spatial.sml) |

3D spatial acceleration structures: uniform spatial hash grid, periodic
triclinic neighbor grid, exact median-split 3D KD-tree, and adaptive 3D
point/bounding-box Octree shared by `lib/geom3d`, `lib/mesh`, `lib/astro`,
and `lib/chem`.

All spatial hash keys use [`Word32`](../../basis/str/Word32.md) / bounded 31-bit-safe integers so
`lib/geom3d` remains portable across 31-bit and 64-bit Standard ML hosts.

**Equivalents** SciPy `scipy.spatial.cKDTree`; CGAL `Kd_tree` / `Octree`;
nanoflann; `lib/geom2d` [`Geom2dSpatial`](../../geom2d/str/Geom2dSpatial.md).

## Contents

[Types](#types) &middot;
[Non-periodic spatial queries](#non-periodic-spatial-queries) &middot;
[Periodic triclinic spatial queries](#periodic-triclinic-spatial-queries) &middot;
[Balanced 3D KD-tree](#balanced-3d-kd-tree) &middot;
[Adaptive 3D Octree](#adaptive-3d-octree)

## Interface

<pre>
signature GEOM3D_SPATIAL =
sig
  type <a href="#type-cell_grid">cell_grid</a>
  type <a href="#type-periodic_grid">periodic_grid</a>
  type <a href="#type-kdtree">kdtree</a>
  type <a href="#type-octree">octree</a>
  type <a href="#type-cell_box">cell_box</a> = {
    <a href="#fld-cell_box.a">a</a> : Geom3d.vec3,
    <a href="#fld-cell_box.b">b</a> : Geom3d.vec3,
    <a href="#fld-cell_box.c">c</a> : Geom3d.vec3,
    <a href="#fld-cell_box.periodic">periodic</a> : bool * bool * bool
  }
  val <a href="#val-buildcellgrid">buildCellGrid</a> : real -&gt; (int * Geom3d.point3) vector -&gt; cell_grid
  val <a href="#val-queryradius">queryRadius</a> : cell_grid * Geom3d.point3 * real -&gt; (int * real) list
  val <a href="#val-querybox">queryBox</a> : cell_grid * Geom3d.box3 -&gt; int list
  val <a href="#val-querypairswithin">queryPairsWithin</a> : cell_grid * real -&gt; (int * int * real) list
  val <a href="#val-nearestk">nearestK</a> : cell_grid * Geom3d.point3 * int -&gt; (int * real) list
  val <a href="#val-buildperiodicgrid">buildPeriodicGrid</a> : cell_box * real -&gt; (int * Geom3d.point3) vector -&gt; periodic_grid
  val <a href="#val-queryperiodicpairs">queryPeriodicPairs</a> : periodic_grid * real -&gt; {
    <a href="#fld-queryperiodicpairs.i">i</a> : int, <a href="#fld-queryperiodicpairs.j">j</a> : int, <a href="#fld-queryperiodicpairs.shift">shift</a> : int * int * int, <a href="#fld-queryperiodicpairs.dist">dist</a> : real
  } list
  val <a href="#val-buildkdtree">buildKdTree</a> : (int * Geom3d.point3) vector -&gt; kdtree
  val <a href="#val-kdsize">kdSize</a> : kdtree -&gt; int
  val <a href="#val-kdnearest">kdNearest</a> : kdtree * Geom3d.point3 -&gt; (int * real) option
  val <a href="#val-kdnearestk">kdNearestK</a> : kdtree * Geom3d.point3 * int -&gt; (int * real) list
  val <a href="#val-kdqueryradius">kdQueryRadius</a> : kdtree * Geom3d.point3 * real -&gt; (int * real) list
  val <a href="#val-kdquerybox">kdQueryBox</a> : kdtree * Geom3d.box3 -&gt; int list
  val <a href="#val-buildoctree">buildOctree</a> : {<a href="#fld-buildoctree.maxdepth">maxDepth</a> : int, <a href="#fld-buildoctree.maxleafitems">maxLeafItems</a> : int} -&gt; (int * Geom3d.box3) vector -&gt; octree
  val <a href="#val-octreebounds">octreeBounds</a> : octree -&gt; Geom3d.box3 option
  val <a href="#val-octreequerybox">octreeQueryBox</a> : octree * Geom3d.box3 -&gt; int list
  val <a href="#val-octreequerysphere">octreeQuerySphere</a> : octree * Geom3d.point3 * real -&gt; int list
  val <a href="#val-octreequeryray">octreeQueryRay</a> : octree * Geom3d.point3 * Geom3d.vec3 * real -&gt; int list
end
</pre>

## Types

### <a name="type-cell_grid"></a>`cell_grid`

```sml
type cell_grid
```

Uniform voxel hash grid over 3D `(id, point3)` items.

### <a name="type-periodic_grid"></a>`periodic_grid`

```sml
type periodic_grid
```

Periodic triclinic neighbor grid over 3D `(id, point3)` items.

### <a name="type-kdtree"></a>`kdtree`

```sml
type kdtree
```

Balanced 3D KD-tree over `(id, point3)` items supporting exact k-NN and radius queries.

### <a name="type-octree"></a>`octree`

```sml
type octree
```

Adaptive 3D Octree over `(id, box3)` items supporting ray, box, and sphere queries.

### <a name="type-cell_box"></a>`cell_box`

```sml
type cell_box = {
  a : Geom3d.vec3,
  b : Geom3d.vec3,
  c : Geom3d.vec3,
  periodic : bool * bool * bool
}
```

A possibly triclinic unit cell spanned by basis vectors `a`, `b`, `c` with per-axis periodicity flags.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cell_box.a"></a>`a` | `Geom3d.vec3` |  |
| <a name="fld-cell_box.b"></a>`b` | `Geom3d.vec3` |  |
| <a name="fld-cell_box.c"></a>`c` | `Geom3d.vec3` |  |
| <a name="fld-cell_box.periodic"></a>`periodic` | `bool * bool * bool` |  |

## Non-periodic spatial queries

### <a name="val-buildcellgrid"></a>`buildCellGrid`

```sml
val buildCellGrid : real -> (int * Geom3d.point3) vector -> cell_grid
```

`buildCellGrid cellSize pts` constructs a 3D spatial index with uniform voxel size `cellSize`.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `cellSize <= 0.0`, `cellSize` is non-finite, or any point has a non-finite coordinate.

**Example** `List.length (queryBox (buildCellGrid 2.0 (Vector.fromList [(1, Geom3d.pt3 (1.0, 1.0, 1.0))]), {minX = 0.0, minY = 0.0, minZ = 0.0, maxX = 2.0, maxY = 2.0, maxZ = 2.0})) = 1`

### <a name="val-queryradius"></a>`queryRadius`

```sml
val queryRadius : cell_grid * Geom3d.point3 * real -> (int * real) list
```

`queryRadius (grid, center, radius)` returns `(id, dist)` for all points within Euclidean distance `radius` of `center`.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `radius < 0.0`, `radius` is non-finite, or `center` has a non-finite coordinate.

**Example** `case queryRadius (buildCellGrid 2.0 (Vector.fromList [(7, Geom3d.pt3 (3.0, 4.0, 0.0))]), Geom3d.origin3, 5.0) of [(id, d)] => id = 7 andalso Real.abs (d - 5.0) < 1.0e~12 | _ => false`

### <a name="val-querybox"></a>`queryBox`

```sml
val queryBox : cell_grid * Geom3d.box3 -> int list
```

`queryBox (grid, box)` returns the caller IDs of all points inside or on the boundary of `box`.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if any coordinate of `box` is NaN.

**Example** `queryBox (buildCellGrid 1.0 (Vector.fromList [(3, Geom3d.pt3 (1.0, 2.0, 3.0)), (4, Geom3d.pt3 (5.0, 5.0, 5.0))]), {minX = 0.0, minY = 0.0, minZ = 0.0, maxX = 3.0, maxY = 3.0, maxZ = 3.0}) = [3]`

### <a name="val-querypairswithin"></a>`queryPairsWithin`

```sml
val queryPairsWithin : cell_grid * real -> (int * int * real) list
```

`queryPairsWithin (grid, cutoff)` returns `(idA, idB, dist)` for all distinct point pairs with `dist <= cutoff`.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `cutoff < 0.0` or is non-finite.

**Example** `case queryPairsWithin (buildCellGrid 2.0 (Vector.fromList [(10, Geom3d.origin3), (20, Geom3d.pt3 (0.0, 0.0, 1.5))]), 2.0) of [(10, 20, d)] => Real.abs (d - 1.5) < 1.0e~12 | _ => false`

### <a name="val-nearestk"></a>`nearestK`

```sml
val nearestK : cell_grid * Geom3d.point3 * int -> (int * real) list
```

`nearestK (grid, center, k)` returns up to `k` `(id, dist)` pairs nearest to `center`, sorted by ascending distance.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `k < 0` or `center` has a non-finite coordinate.

**Example** `case nearestK (buildCellGrid 2.0 (Vector.fromList [(1, Geom3d.pt3 (5.0, 0.0, 0.0)), (2, Geom3d.pt3 (1.0, 0.0, 0.0))]), Geom3d.origin3, 1) of [(2, d)] => Real.abs (d - 1.0) < 1.0e~12 | _ => false`

## Periodic triclinic spatial queries

### <a name="val-buildperiodicgrid"></a>`buildPeriodicGrid`

```sml
val buildPeriodicGrid : cell_box * real -> (int * Geom3d.point3) vector -> periodic_grid
```

`buildPeriodicGrid (box, cellSize) pts` builds a periodic neighbor index over `pts` in cell `box`.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `cellSize <= 0.0`, `cellSize` is non-finite, `box` has non-finite vectors or `|a . (b x c)| <= 1e~12`, or any point has a non-finite coordinate.

**Example** `let val box : cell_box = {a = Geom3d.vec3 (4.0, 0.0, 0.0), b = Geom3d.vec3 (0.0, 4.0, 0.0), c = Geom3d.vec3 (0.0, 0.0, 4.0), periodic = (true, true, true)} val g = buildPeriodicGrid (box, 2.0) (Vector.fromList [(1, Geom3d.pt3 (0.5, 0.0, 0.0)), (2, Geom3d.pt3 (3.5, 0.0, 0.0))]) in List.length (queryPeriodicPairs (g, 1.5)) = 1 end`

### <a name="val-queryperiodicpairs"></a>`queryPeriodicPairs`

```sml
val queryPeriodicPairs : periodic_grid * real -> {
  i : int, j : int, shift : int * int * int, dist : real
} list
```

`queryPeriodicPairs (grid, cutoff)` returns canonical periodic half-pairs `{i, j, shift, dist}` within `cutoff`.

Each pair satisfies `dist = ||(pos[j] + sx*a + sy*b + sz*c) - pos[i]|| <= cutoff` and preserves self-images
when `cutoff` reaches across a periodic cell boundary without double-counting.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `cutoff < 0.0`, `cutoff` is non-finite, or the required periodic cell shift exceeds integer bounds.

**Example** `let val box : cell_box = {a = Geom3d.vec3 (3.0, 0.0, 0.0), b = Geom3d.vec3 (0.0, 10.0, 0.0), c = Geom3d.vec3 (0.0, 0.0, 10.0), periodic = (true, false, false)} val g = buildPeriodicGrid (box, 1.5) (Vector.fromList [(1, Geom3d.origin3)]) in case queryPeriodicPairs (g, 3.2) of [{i = 1, j = 1, shift = (1, 0, 0), dist}] => Real.abs (dist - 3.0) < 1.0e~12 | _ => false end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-queryperiodicpairs.i"></a>`i` | `int` |  |
| <a name="fld-queryperiodicpairs.j"></a>`j` | `int` |  |
| <a name="fld-queryperiodicpairs.shift"></a>`shift` | `int * int * int` |  |
| <a name="fld-queryperiodicpairs.dist"></a>`dist` | `real` |  |

## Balanced 3D KD-tree

### <a name="val-buildkdtree"></a>`buildKdTree`

```sml
val buildKdTree : (int * Geom3d.point3) vector -> kdtree
```

`buildKdTree pts` builds a balanced median-split 3D KD-tree over `(id, point3)` items.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if any point contains non-finite coordinates.

**Equivalents** SciPy `scipy.spatial.cKDTree`; nanoflann `KDTreeSingleIndexAdaptor`.

### <a name="val-kdsize"></a>`kdSize`

```sml
val kdSize : kdtree -> int
```

`kdSize tree` returns the number of indexed points in `tree`.

### <a name="val-kdnearest"></a>`kdNearest`

```sml
val kdNearest : kdtree * Geom3d.point3 -> (int * real) option
```

`kdNearest (tree, query)` returns `SOME (id, dist)` for the closest point to `query`, or `NONE` if `tree` is empty.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `query` has non-finite coordinates.

### <a name="val-kdnearestk"></a>`kdNearestK`

```sml
val kdNearestK : kdtree * Geom3d.point3 * int -> (int * real) list
```

`kdNearestK (tree, query, k)` returns up to `k` nearest `(id, dist)` pairs sorted ascending by distance.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `k < 0` or `query` is non-finite.

### <a name="val-kdqueryradius"></a>`kdQueryRadius`

```sml
val kdQueryRadius : kdtree * Geom3d.point3 * real -> (int * real) list
```

`kdQueryRadius (tree, center, radius)` returns all `(id, dist)` pairs with Euclidean distance `<= radius` sorted ascending.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `radius < 0.0`, `radius` is non-finite, or `center` is non-finite.

### <a name="val-kdquerybox"></a>`kdQueryBox`

```sml
val kdQueryBox : kdtree * Geom3d.box3 -> int list
```

`kdQueryBox (tree, box)` returns sorted caller IDs of all points contained in `box`.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if any coordinate of `box` is NaN.

## Adaptive 3D Octree

### <a name="val-buildoctree"></a>`buildOctree`

```sml
val buildOctree : {maxDepth : int, maxLeafItems : int} -> (int * Geom3d.box3) vector -> octree
```

`buildOctree {maxDepth, maxLeafItems} items` builds an adaptive 3D Octree over `(id, box3)` items.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `maxDepth <= 0`, `maxLeafItems <= 0`, or any box contains non-finite or inverted coordinates.

**Equivalents** CGAL `Octree`; PCL `OctreePointCloud`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-buildoctree.maxdepth"></a>`maxDepth` | `int` |  |
| <a name="fld-buildoctree.maxleafitems"></a>`maxLeafItems` | `int` |  |

### <a name="val-octreebounds"></a>`octreeBounds`

```sml
val octreeBounds : octree -> Geom3d.box3 option
```

`octreeBounds tree` returns the root bounding box of `tree`, or `NONE` if empty.

### <a name="val-octreequerybox"></a>`octreeQueryBox`

```sml
val octreeQueryBox : octree * Geom3d.box3 -> int list
```

`octreeQueryBox (tree, box)` returns sorted deduplicated caller IDs whose bounds intersect `box`.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if any coordinate of `box` is NaN.

### <a name="val-octreequerysphere"></a>`octreeQuerySphere`

```sml
val octreeQuerySphere : octree * Geom3d.point3 * real -> int list
```

`octreeQuerySphere (tree, center, radius)` returns sorted deduplicated caller IDs whose bounds intersect `(center, radius)`.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `radius < 0.0`, `radius` is non-finite, or `center` is non-finite.

### <a name="val-octreequeryray"></a>`octreeQueryRay`

```sml
val octreeQueryRay : octree * Geom3d.point3 * Geom3d.vec3 * real -> int list
```

`octreeQueryRay (tree, origin, dir, tMax)` returns candidate caller IDs whose boxes are hit by ray `origin + t * dir` for `0 <= t <= tMax`.

---

<sub>Generated by runedoc from lib/geom3d/geom3d\_spatial\_sig.sml; do not edit.</sub>
