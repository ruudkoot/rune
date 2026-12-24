# signature MESH_BVH

[3D Meshes and Geometry Processing](../README.md) &rsaquo; Graphics &rsaquo; **MESH_BVH**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 25 of 25 entries documented |
| Tests | not listed |
| Source | [lib/mesh/mesh\_bvh\_sig.sml](../../../../lib/mesh/mesh_bvh_sig.sml) |

## Synopsis

```sml
signature MESH_BVH
structure MeshBvh :> MESH_BVH
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MeshBvh`](../str/MeshBvh.md) |  | [lib/mesh/mesh\_bvh.sml](../../../../lib/mesh/mesh_bvh.sml) |

Surface Area Heuristic (SAH) and Morton LBVH Bounding Volume Hierarchy for
watertight ray-triangle intersection, closest-point queries, generalized
winding-number signed distance, frustum culling, and BVH-vs-BVH overlap.

## Contents

[Types](#types) &middot;
[Construction and inspection](#construction-and-inspection) &middot;
[Watertight ray queries](#watertight-ray-queries) &middot;
[Distance, generalized winding number, and signed distance](#distance-generalized-winding-number-and-signed-distance) &middot;
[Spatial range queries and triangle-triangle overlap](#spatial-range-queries-and-triangle-triangle-overlap)

## Interface

<pre>
signature MESH_BVH =
sig
  type <a href="#type-t">t</a>
  datatype <a href="#type-build_mode">build_mode</a> =
      <a href="#con-binnedsah">BinnedSah</a> of {<a href="#fld-binnedsah.buckets">buckets</a> : int, <a href="#fld-binnedsah.maxleafsize">maxLeafSize</a> : int}
    | <a href="#con-lbvhmorton">LbvhMorton</a> of {<a href="#fld-lbvhmorton.maxleafsize">maxLeafSize</a> : int}
  type <a href="#type-bvh_stats">bvh_stats</a> = {
    <a href="#fld-bvh_stats.trianglecount">triangleCount</a> : int,
    <a href="#fld-bvh_stats.nodecount">nodeCount</a> : int,
    <a href="#fld-bvh_stats.leafcount">leafCount</a> : int,
    <a href="#fld-bvh_stats.maxdepth">maxDepth</a> : int,
    <a href="#fld-bvh_stats.sahcost">sahCost</a> : real
  }
  type <a href="#type-ray_hit">ray_hit</a> = {
    <a href="#fld-ray_hit.triindex">triIndex</a> : int,
    <a href="#fld-ray_hit.t">t</a> : real,
    <a href="#fld-ray_hit.u">u</a> : real,
    <a href="#fld-ray_hit.v">v</a> : real,
    <a href="#fld-ray_hit.point">point</a> : Geom3d.point3,
    <a href="#fld-ray_hit.geometricnormal">geometricNormal</a> : Geom3d.vec3,
    <a href="#fld-ray_hit.shadingnormal">shadingNormal</a> : Geom3d.vec3,
    <a href="#fld-ray_hit.frontface">frontFace</a> : bool
  }
  type <a href="#type-closest_hit">closest_hit</a> = {
    <a href="#fld-closest_hit.triindex">triIndex</a> : int,
    <a href="#fld-closest_hit.point">point</a> : Geom3d.point3,
    <a href="#fld-closest_hit.bary">bary</a> : real * real * real,
    <a href="#fld-closest_hit.dist">dist</a> : real,
    <a href="#fld-closest_hit.normal">normal</a> : Geom3d.vec3
  }
  val <a href="#val-defaultmode">defaultMode</a> : build_mode
  val <a href="#val-build">build</a> : build_mode -&gt; Mesh.t -&gt; t
  val <a href="#val-buildwithlimits">buildWithLimits</a> : MeshLimits.limits -&gt; build_mode -&gt; Mesh.t -&gt; t
  val <a href="#val-mesh">mesh</a> : t -&gt; Mesh.t
  val <a href="#val-bounds">bounds</a> : t -&gt; Geom3d.bbox3
  val <a href="#val-stats">stats</a> : t -&gt; bvh_stats
  val <a href="#val-nodeboxes">nodeBoxes</a> : {<a href="#fld-nodeboxes.maxdepth">maxDepth</a> : int} -&gt; t -&gt; (int * Geom3d.box3) list
  val <a href="#val-raycast">rayCast</a> : {
    <a href="#fld-raycast.ray">ray</a> : Geom3d.ray3,
    <a href="#fld-raycast.tmin">tMin</a> : real,
    <a href="#fld-raycast.tmax">tMax</a> : real,
    <a href="#fld-raycast.cullbackface">cullBackface</a> : bool
  } -&gt; t -&gt; ray_hit option
  val <a href="#val-rayanyhit">rayAnyHit</a> : {
    <a href="#fld-rayanyhit.ray">ray</a> : Geom3d.ray3,
    <a href="#fld-rayanyhit.tmin">tMin</a> : real,
    <a href="#fld-rayanyhit.tmax">tMax</a> : real,
    <a href="#fld-rayanyhit.cullbackface">cullBackface</a> : bool
  } -&gt; t -&gt; bool
  val <a href="#val-rayallhits">rayAllHits</a> : {
    <a href="#fld-rayallhits.ray">ray</a> : Geom3d.ray3,
    <a href="#fld-rayallhits.tmin">tMin</a> : real,
    <a href="#fld-rayallhits.tmax">tMax</a> : real,
    <a href="#fld-rayallhits.cullbackface">cullBackface</a> : bool
  } -&gt; t -&gt; ray_hit list
  val <a href="#val-closestpoint">closestPoint</a> : t * Geom3d.point3 -&gt; closest_hit option
  val <a href="#val-closestpointwithin">closestPointWithin</a> : t * Geom3d.point3 * real -&gt; closest_hit option
  val <a href="#val-windingnumber">windingNumber</a> : t * Geom3d.point3 -&gt; real
  val <a href="#val-signeddistance">signedDistance</a> : t * Geom3d.point3 -&gt; real
  val <a href="#val-pointinmesh">pointInMesh</a> : t * Geom3d.point3 -&gt; bool
  val <a href="#val-querybox">queryBox</a> : t * Geom3d.box3 -&gt; int list
  val <a href="#val-querysphere">querySphere</a> : t * Geom3d.point3 * real -&gt; int list
  val <a href="#val-queryfrustum">queryFrustum</a> : t * Geom3d.mat4 -&gt; int list
  val <a href="#val-intersectbvh">intersectBvh</a> : {<a href="#fld-intersectbvh.bvha">bvhA</a> : t, <a href="#fld-intersectbvh.bvhb">bvhB</a> : t, <a href="#fld-intersectbvh.btoa">bToA</a> : Geom3d.mat4} -&gt; (int * int) list
  val <a href="#val-selfintersections">selfIntersections</a> : t -&gt; (int * int) list
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t
```

An immutable cache-friendly flat-array BVH over a triangle [`Mesh.t`](../sig/MESH.md#type-t).

### <a name="type-build_mode"></a>`build_mode`

```sml
datatype build_mode =
    BinnedSah of {buckets : int, maxLeafSize : int}
  | LbvhMorton of {maxLeafSize : int}
```

BVH construction strategy.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-binnedsah"></a>`BinnedSah` | `{buckets : int, maxLeafSize : int}` | High-quality binned Surface Area Heuristic builder. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-binnedsah.buckets"></a>`buckets` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-binnedsah.maxleafsize"></a>`maxLeafSize` | `int` |  |
| <a name="con-lbvhmorton"></a>`LbvhMorton` | `{maxLeafSize : int}` | Fast 30-bit Morton Z-order linear BVH builder. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lbvhmorton.maxleafsize"></a>`maxLeafSize` | `int` |  |

### <a name="type-bvh_stats"></a>`bvh_stats`

```sml
type bvh_stats = {
  triangleCount : int,
  nodeCount : int,
  leafCount : int,
  maxDepth : int,
  sahCost : real
}
```

Diagnostic statistics of a compiled BVH tree.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bvh_stats.trianglecount"></a>`triangleCount` | `int` |  |
| <a name="fld-bvh_stats.nodecount"></a>`nodeCount` | `int` |  |
| <a name="fld-bvh_stats.leafcount"></a>`leafCount` | `int` |  |
| <a name="fld-bvh_stats.maxdepth"></a>`maxDepth` | `int` |  |
| <a name="fld-bvh_stats.sahcost"></a>`sahCost` | `real` |  |

### <a name="type-ray_hit"></a>`ray_hit`

```sml
type ray_hit = {
  triIndex : int,
  t : real,
  u : real,
  v : real,
  point : Geom3d.point3,
  geometricNormal : Geom3d.vec3,
  shadingNormal : Geom3d.vec3,
  frontFace : bool
}
```

Detailed watertight ray-triangle intersection hit record.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ray_hit.triindex"></a>`triIndex` | `int` |  |
| <a name="fld-ray_hit.t"></a>`t` | `real` |  |
| <a name="fld-ray_hit.u"></a>`u` | `real` |  |
| <a name="fld-ray_hit.v"></a>`v` | `real` |  |
| <a name="fld-ray_hit.point"></a>`point` | `Geom3d.point3` |  |
| <a name="fld-ray_hit.geometricnormal"></a>`geometricNormal` | `Geom3d.vec3` |  |
| <a name="fld-ray_hit.shadingnormal"></a>`shadingNormal` | `Geom3d.vec3` |  |
| <a name="fld-ray_hit.frontface"></a>`frontFace` | `bool` |  |

### <a name="type-closest_hit"></a>`closest_hit`

```sml
type closest_hit = {
  triIndex : int,
  point : Geom3d.point3,
  bary : real * real * real,
  dist : real,
  normal : Geom3d.vec3
}
```

Detailed closest-point query result on a triangle mesh.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-closest_hit.triindex"></a>`triIndex` | `int` |  |
| <a name="fld-closest_hit.point"></a>`point` | `Geom3d.point3` |  |
| <a name="fld-closest_hit.bary"></a>`bary` | `real * real * real` |  |
| <a name="fld-closest_hit.dist"></a>`dist` | `real` |  |
| <a name="fld-closest_hit.normal"></a>`normal` | `Geom3d.vec3` |  |

## Construction and inspection

### <a name="val-defaultmode"></a>`defaultMode`

```sml
val defaultMode : build_mode
```

Default binned SAH build configuration (`buckets = 16`, `maxLeafSize = 4`).

### <a name="val-build"></a>`build`

```sml
val build : build_mode -> Mesh.t -> t
```

`build mode m` constructs a BVH over triangle mesh `m` using `mode`.

### <a name="val-buildwithlimits"></a>`buildWithLimits`

```sml
val buildWithLimits : MeshLimits.limits -> build_mode -> Mesh.t -> t
```

`buildWithLimits limits mode m` constructs a BVH enforcing [`MeshLimits.limits`](../sig/MESH_LIMITS.md#type-limits).

### <a name="val-mesh"></a>`mesh`

```sml
val mesh : t -> Mesh.t
```

`mesh bvh` returns the underlying [`Mesh.t`](../sig/MESH.md#type-t) indexed by `bvh`.

### <a name="val-bounds"></a>`bounds`

```sml
val bounds : t -> Geom3d.bbox3
```

`bounds bvh` returns the root [`Geom3d.bbox3`](../../geom3d/sig/GEOM3D.md#type-bbox3) of `bvh`.

### <a name="val-stats"></a>`stats`

```sml
val stats : t -> bvh_stats
```

`stats bvh` returns node, leaf, depth, and SAH cost metrics of `bvh`.

### <a name="val-nodeboxes"></a>`nodeBoxes`

```sml
val nodeBoxes : {maxDepth : int} -> t -> (int * Geom3d.box3) list
```

`nodeBoxes {maxDepth} bvh` returns `(depth, box3)` pairs up to `maxDepth` for diagnostic visualization.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nodeboxes.maxdepth"></a>`maxDepth` | `int` |  |

## Watertight ray queries

### <a name="val-raycast"></a>`rayCast`

```sml
val rayCast : {
  ray : Geom3d.ray3,
  tMin : real,
  tMax : real,
  cullBackface : bool
} -> t -> ray_hit option
```

`rayCast cfg bvh` returns the nearest watertight ray-triangle hit within `[tMin, tMax]`, or `NONE`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-raycast.ray"></a>`ray` | `Geom3d.ray3` |  |
| <a name="fld-raycast.tmin"></a>`tMin` | `real` |  |
| <a name="fld-raycast.tmax"></a>`tMax` | `real` |  |
| <a name="fld-raycast.cullbackface"></a>`cullBackface` | `bool` |  |

### <a name="val-rayanyhit"></a>`rayAnyHit`

```sml
val rayAnyHit : {
  ray : Geom3d.ray3,
  tMin : real,
  tMax : real,
  cullBackface : bool
} -> t -> bool
```

`rayAnyHit cfg bvh` tests whether any triangle intersects `ray` within `[tMin, tMax]` with early termination.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rayanyhit.ray"></a>`ray` | `Geom3d.ray3` |  |
| <a name="fld-rayanyhit.tmin"></a>`tMin` | `real` |  |
| <a name="fld-rayanyhit.tmax"></a>`tMax` | `real` |  |
| <a name="fld-rayanyhit.cullbackface"></a>`cullBackface` | `bool` |  |

### <a name="val-rayallhits"></a>`rayAllHits`

```sml
val rayAllHits : {
  ray : Geom3d.ray3,
  tMin : real,
  tMax : real,
  cullBackface : bool
} -> t -> ray_hit list
```

`rayAllHits cfg bvh` returns all ray-triangle intersections within `[tMin, tMax]`, sorted by ascending [`t`](#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rayallhits.ray"></a>`ray` | `Geom3d.ray3` |  |
| <a name="fld-rayallhits.tmin"></a>`tMin` | `real` |  |
| <a name="fld-rayallhits.tmax"></a>`tMax` | `real` |  |
| <a name="fld-rayallhits.cullbackface"></a>`cullBackface` | `bool` |  |

## Distance, generalized winding number, and signed distance

### <a name="val-closestpoint"></a>`closestPoint`

```sml
val closestPoint : t * Geom3d.point3 -> closest_hit option
```

`closestPoint (bvh, p)` finds the globally closest point on the mesh surface to `p`, or `NONE` if empty.

### <a name="val-closestpointwithin"></a>`closestPointWithin`

```sml
val closestPointWithin : t * Geom3d.point3 * real -> closest_hit option
```

`closestPointWithin (bvh, p, maxDist)` finds the closest point within `maxDist`, pruning distant branches.

### <a name="val-windingnumber"></a>`windingNumber`

```sml
val windingNumber : t * Geom3d.point3 -> real
```

`windingNumber (bvh, p)` evaluates the exact Jacobson et al. (2013) solid-angle generalized winding number at `p`.

Equals `+1.0` inside a watertight outward-oriented solid, `0.0` outside, and degrades gracefully on open/noisy meshes.

### <a name="val-signeddistance"></a>`signedDistance`

```sml
val signedDistance : t * Geom3d.point3 -> real
```

`signedDistance (bvh, p)` computes signed distance (negative inside, positive outside) using closest point + generalized winding number.

### <a name="val-pointinmesh"></a>`pointInMesh`

```sml
val pointInMesh : t * Geom3d.point3 -> bool
```

`pointInMesh (bvh, p)` returns `true` iff `windingNumber (bvh, p) >= 0.5`.

## Spatial range queries and triangle-triangle overlap

### <a name="val-querybox"></a>`queryBox`

```sml
val queryBox : t * Geom3d.box3 -> int list
```

`queryBox (bvh, box)` returns sorted indices of all triangles whose bounding boxes overlap `box`.

### <a name="val-querysphere"></a>`querySphere`

```sml
val querySphere : t * Geom3d.point3 * real -> int list
```

`querySphere (bvh, center, radius)` returns indices of all triangles within `radius` of `center`.

### <a name="val-queryfrustum"></a>`queryFrustum`

```sml
val queryFrustum : t * Geom3d.mat4 -> int list
```

`queryFrustum (bvh, viewProj)` returns indices of triangles whose bounds intersect the 6 homogeneous frustum planes of `viewProj`.

### <a name="val-intersectbvh"></a>`intersectBvh`

```sml
val intersectBvh : {bvhA : t, bvhB : t, bToA : Geom3d.mat4} -> (int * int) list
```

`intersectBvh {bvhA, bvhB, bToA}` returns all intersecting triangle index pairs `(triA, triB)` where `bvhB` is transformed by `bToA`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-intersectbvh.bvha"></a>`bvhA` | `t` |  |
| <a name="fld-intersectbvh.bvhb"></a>`bvhB` | `t` |  |
| <a name="fld-intersectbvh.btoa"></a>`bToA` | `Geom3d.mat4` |  |

### <a name="val-selfintersections"></a>`selfIntersections`

```sml
val selfIntersections : t -> (int * int) list
```

`selfIntersections bvh` finds all non-adjacent intersecting triangle pairs `(i, j)` (`i < j`) within `bvh`.

---

<sub>Generated by runedoc from lib/mesh/mesh\_bvh\_sig.sml; do not edit.</sub>
