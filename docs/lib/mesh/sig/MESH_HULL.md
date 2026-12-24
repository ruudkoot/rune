# signature MESH_HULL

[3D Meshes and Geometry Processing](../README.md) &rsaquo; Graphics &rsaquo; **MESH_HULL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 19 of 19 entries documented |
| Tests | not listed |
| Source | [lib/mesh/mesh\_hull\_sig.sml](../../../../lib/mesh/mesh_hull_sig.sml) |

## Synopsis

```sml
signature MESH_HULL
structure MeshHull :> MESH_HULL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MeshHull`](../str/MeshHull.md) |  | [lib/mesh/mesh\_hull.sml](../../../../lib/mesh/mesh_hull.sml) |

Exact 3D convex hull, 3D Bowyer-Watson Delaunay tetrahedralization, 3D alpha
shapes, minimum bounding spheres, oriented bounding boxes (OBB), and
GJK/EPA/SAT convex collision queries powered by adaptive-exact `orient3d`
and `insphere`.

## Contents

[Types](#types) &middot;
[3D Convex Hull, Delaunay Tetrahedralization, and Alpha Shapes](#3d-convex-hull-delaunay-tetrahedralization-and-alpha-shapes) &middot;
[Bounding volumes](#bounding-volumes) &middot;
[GJK / EPA / SAT convex collision detection](#gjk--epa--sat-convex-collision-detection)

## Interface

<pre>
signature MESH_HULL =
sig
  type <a href="#type-convex_hull">convex_hull</a> = {
    <a href="#fld-convex_hull.mesh">mesh</a> : Mesh.t,
    <a href="#fld-convex_hull.inputvertexindices">inputVertexIndices</a> : int vector,
    <a href="#fld-convex_hull.volume">volume</a> : real,
    <a href="#fld-convex_hull.surfacearea">surfaceArea</a> : real
  }
  type <a href="#type-tet_mesh">tet_mesh</a> = {
    <a href="#fld-tet_mesh.points">points</a> : Geom3d.point3 vector,
    <a href="#fld-tet_mesh.tetrahedra">tetrahedra</a> : (int * int * int * int) vector,
    <a href="#fld-tet_mesh.boundarytriangles">boundaryTriangles</a> : (int * int * int) vector
  }
  type <a href="#type-bounding_sphere">bounding_sphere</a> = {
    <a href="#fld-bounding_sphere.center">center</a> : Geom3d.point3,
    <a href="#fld-bounding_sphere.radius">radius</a> : real
  }
  type <a href="#type-obb">obb</a> = {
    <a href="#fld-obb.center">center</a> : Geom3d.point3,
    <a href="#fld-obb.axisx">axisX</a> : Geom3d.vec3,
    <a href="#fld-obb.axisy">axisY</a> : Geom3d.vec3,
    <a href="#fld-obb.axisz">axisZ</a> : Geom3d.vec3,
    <a href="#fld-obb.halfextents">halfExtents</a> : Geom3d.vec3
  }
  type <a href="#type-gjk_result">gjk_result</a> = {
    <a href="#fld-gjk_result.intersecting">intersecting</a> : bool,
    <a href="#fld-gjk_result.distance">distance</a> : real,
    <a href="#fld-gjk_result.pointa">pointA</a> : Geom3d.point3,
    <a href="#fld-gjk_result.pointb">pointB</a> : Geom3d.point3
  }
  type <a href="#type-epa_result">epa_result</a> = {
    <a href="#fld-epa_result.penetrationdepth">penetrationDepth</a> : real,
    <a href="#fld-epa_result.normal">normal</a> : Geom3d.vec3,
    <a href="#fld-epa_result.contacta">contactA</a> : Geom3d.point3,
    <a href="#fld-epa_result.contactb">contactB</a> : Geom3d.point3
  }
  val <a href="#val-convexhull">convexHull</a> : Geom3d.point3 vector -&gt; convex_hull
  val <a href="#val-convexhullmesh">convexHullMesh</a> : Mesh.t -&gt; convex_hull
  val <a href="#val-delaunay3d">delaunay3d</a> : Geom3d.point3 vector -&gt; tet_mesh
  val <a href="#val-alphashape">alphaShape</a> : {<a href="#fld-alphashape.alpha">alpha</a> : real} -&gt; Geom3d.point3 vector -&gt; Mesh.t
  val <a href="#val-alphashapefromtets">alphaShapeFromTets</a> : {<a href="#fld-alphashapefromtets.alpha">alpha</a> : real} -&gt; tet_mesh -&gt; Mesh.t
  val <a href="#val-minboundingsphere">minBoundingSphere</a> : Word64.word -&gt; Geom3d.point3 vector -&gt; bounding_sphere option
  val <a href="#val-orientedboundingbox">orientedBoundingBox</a> : Geom3d.point3 vector -&gt; obb option
  val <a href="#val-obbcorners">obbCorners</a> : obb -&gt; Geom3d.point3 vector
  val <a href="#val-obbtomesh">obbToMesh</a> : obb -&gt; Mesh.t
  val <a href="#val-gjkdistance">gjkDistance</a> : {
    <a href="#fld-gjkdistance.vertsa">vertsA</a> : Geom3d.point3 vector,
    <a href="#fld-gjkdistance.xforma">xformA</a> : Geom3d.mat4,
    <a href="#fld-gjkdistance.vertsb">vertsB</a> : Geom3d.point3 vector,
    <a href="#fld-gjkdistance.xformb">xformB</a> : Geom3d.mat4
  } -&gt; gjk_result
  val <a href="#val-gjkepa">gjkEpa</a> : {
    <a href="#fld-gjkepa.vertsa">vertsA</a> : Geom3d.point3 vector,
    <a href="#fld-gjkepa.xforma">xformA</a> : Geom3d.mat4,
    <a href="#fld-gjkepa.vertsb">vertsB</a> : Geom3d.point3 vector,
    <a href="#fld-gjkepa.xformb">xformB</a> : Geom3d.mat4
  } -&gt; epa_result option
  val <a href="#val-satboxtriangle">satBoxTriangle</a> : Geom3d.box3 * (Geom3d.point3 * Geom3d.point3 * Geom3d.point3) -&gt; bool
  val <a href="#val-satobbobb">satObbObb</a> : obb * obb -&gt; bool
end
</pre>

## Types

### <a name="type-convex_hull"></a>`convex_hull`

```sml
type convex_hull = {
  mesh : Mesh.t,
  inputVertexIndices : int vector,
  volume : real,
  surfaceArea : real
}
```

3D convex hull result pairing outward-oriented [`Mesh.t`](../sig/MESH.md#type-t) with input vertex indices.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-convex_hull.mesh"></a>`mesh` | `Mesh.t` |  |
| <a name="fld-convex_hull.inputvertexindices"></a>`inputVertexIndices` | `int vector` |  |
| <a name="fld-convex_hull.volume"></a>`volume` | `real` |  |
| <a name="fld-convex_hull.surfacearea"></a>`surfaceArea` | `real` |  |

### <a name="type-tet_mesh"></a>`tet_mesh`

```sml
type tet_mesh = {
  points : Geom3d.point3 vector,
  tetrahedra : (int * int * int * int) vector,
  boundaryTriangles : (int * int * int) vector
}
```

3D Delaunay tetrahedralization mesh with positively oriented tetrahedra `(i, j, k, l)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tet_mesh.points"></a>`points` | `Geom3d.point3 vector` |  |
| <a name="fld-tet_mesh.tetrahedra"></a>`tetrahedra` | `(int * int * int * int) vector` |  |
| <a name="fld-tet_mesh.boundarytriangles"></a>`boundaryTriangles` | `(int * int * int) vector` |  |

### <a name="type-bounding_sphere"></a>`bounding_sphere`

```sml
type bounding_sphere = {
  center : Geom3d.point3,
  radius : real
}
```

Bounding sphere defined by center and non-negative radius.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bounding_sphere.center"></a>`center` | `Geom3d.point3` |  |
| <a name="fld-bounding_sphere.radius"></a>`radius` | `real` |  |

### <a name="type-obb"></a>`obb`

```sml
type obb = {
  center : Geom3d.point3,
  axisX : Geom3d.vec3,
  axisY : Geom3d.vec3,
  axisZ : Geom3d.vec3,
  halfExtents : Geom3d.vec3
}
```

Oriented bounding box defined by center, orthonormal local axes, and non-negative half-extents.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-obb.center"></a>`center` | `Geom3d.point3` |  |
| <a name="fld-obb.axisx"></a>`axisX` | `Geom3d.vec3` |  |
| <a name="fld-obb.axisy"></a>`axisY` | `Geom3d.vec3` |  |
| <a name="fld-obb.axisz"></a>`axisZ` | `Geom3d.vec3` |  |
| <a name="fld-obb.halfextents"></a>`halfExtents` | `Geom3d.vec3` |  |

### <a name="type-gjk_result"></a>`gjk_result`

```sml
type gjk_result = {
  intersecting : bool,
  distance : real,
  pointA : Geom3d.point3,
  pointB : Geom3d.point3
}
```

GJK closest-feature distance result between two convex point sets.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gjk_result.intersecting"></a>`intersecting` | `bool` |  |
| <a name="fld-gjk_result.distance"></a>`distance` | `real` |  |
| <a name="fld-gjk_result.pointa"></a>`pointA` | `Geom3d.point3` |  |
| <a name="fld-gjk_result.pointb"></a>`pointB` | `Geom3d.point3` |  |

### <a name="type-epa_result"></a>`epa_result`

```sml
type epa_result = {
  penetrationDepth : real,
  normal : Geom3d.vec3,
  contactA : Geom3d.point3,
  contactB : Geom3d.point3
}
```

EPA penetration manifold result for two overlapping convex shapes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-epa_result.penetrationdepth"></a>`penetrationDepth` | `real` |  |
| <a name="fld-epa_result.normal"></a>`normal` | `Geom3d.vec3` |  |
| <a name="fld-epa_result.contacta"></a>`contactA` | `Geom3d.point3` |  |
| <a name="fld-epa_result.contactb"></a>`contactB` | `Geom3d.point3` |  |

## 3D Convex Hull, Delaunay Tetrahedralization, and Alpha Shapes

### <a name="val-convexhull"></a>`convexHull`

```sml
val convexHull : Geom3d.point3 vector -> convex_hull
```

`convexHull pts` computes the exact 3D convex hull of `pts` using QuickHull with [`Geom3d.orient3d`](../../geom3d/sig/GEOM3D.md#val-orient3d).

**Raises** [`MeshError.Degenerate`](../sig/MESH_ERROR.md#con-degenerate) if fewer than 4 non-coplanar points exist.

### <a name="val-convexhullmesh"></a>`convexHullMesh`

```sml
val convexHullMesh : Mesh.t -> convex_hull
```

`convexHullMesh m` computes the exact 3D convex hull of the vertices of `m`.

### <a name="val-delaunay3d"></a>`delaunay3d`

```sml
val delaunay3d : Geom3d.point3 vector -> tet_mesh
```

`delaunay3d pts` computes the exact Bowyer-Watson 3D Delaunay tetrahedralization of `pts`.

Uses [`Geom3d.orient3d`](../../geom3d/sig/GEOM3D.md#val-orient3d) and [`Geom3d.insphere`](../../geom3d/sig/GEOM3D.md#val-insphere) with Simulation-of-Simplicity perturbation for cospherical degeneracies.

### <a name="val-alphashape"></a>`alphaShape`

```sml
val alphaShape : {alpha : real} -> Geom3d.point3 vector -> Mesh.t
```

`alphaShape {alpha} pts` extracts the watertight 3D alpha-shape boundary [`Mesh.t`](../sig/MESH.md#type-t) from `delaunay3d pts` keeping tetrahedra with circumradius `<= alpha`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-alphashape.alpha"></a>`alpha` | `real` |  |

### <a name="val-alphashapefromtets"></a>`alphaShapeFromTets`

```sml
val alphaShapeFromTets : {alpha : real} -> tet_mesh -> Mesh.t
```

`alphaShapeFromTets {alpha} tets` extracts the boundary [`Mesh.t`](../sig/MESH.md#type-t) directly from a precomputed [`tet_mesh`](#type-tet_mesh).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-alphashapefromtets.alpha"></a>`alpha` | `real` |  |

## Bounding volumes

### <a name="val-minboundingsphere"></a>`minBoundingSphere`

```sml
val minBoundingSphere : Word64.word -> Geom3d.point3 vector -> bounding_sphere option
```

`minBoundingSphere seed pts` computes the exact minimum enclosing sphere via randomized Welzl's algorithm.

Returns `NONE` if `pts` is empty.

### <a name="val-orientedboundingbox"></a>`orientedBoundingBox`

```sml
val orientedBoundingBox : Geom3d.point3 vector -> obb option
```

`orientedBoundingBox pts` computes a tight oriented bounding box via convex hull + DiTO-14 / PCA refinement.

Returns `NONE` if `pts` is empty.

### <a name="val-obbcorners"></a>`obbCorners`

```sml
val obbCorners : obb -> Geom3d.point3 vector
```

`obbCorners box` returns the 8 world-space corner points of `box`.

### <a name="val-obbtomesh"></a>`obbToMesh`

```sml
val obbToMesh : obb -> Mesh.t
```

`obbToMesh box` converts `box` into a watertight 12-triangle [`Mesh.t`](../sig/MESH.md#type-t).

## GJK / EPA / SAT convex collision detection

### <a name="val-gjkdistance"></a>`gjkDistance`

```sml
val gjkDistance : {
  vertsA : Geom3d.point3 vector,
  xformA : Geom3d.mat4,
  vertsB : Geom3d.point3 vector,
  xformB : Geom3d.mat4
} -> gjk_result
```

`gjkDistance cfg` computes exact Euclidean distance and closest witness points between convex point sets `vertsA` (transformed by `xformA`) and `vertsB` (`xformB`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gjkdistance.vertsa"></a>`vertsA` | `Geom3d.point3 vector` |  |
| <a name="fld-gjkdistance.xforma"></a>`xformA` | `Geom3d.mat4` |  |
| <a name="fld-gjkdistance.vertsb"></a>`vertsB` | `Geom3d.point3 vector` |  |
| <a name="fld-gjkdistance.xformb"></a>`xformB` | `Geom3d.mat4` |  |

### <a name="val-gjkepa"></a>`gjkEpa`

```sml
val gjkEpa : {
  vertsA : Geom3d.point3 vector,
  xformA : Geom3d.mat4,
  vertsB : Geom3d.point3 vector,
  xformB : Geom3d.mat4
} -> epa_result option
```

`gjkEpa cfg` runs GJK followed by Expanding Polytope Algorithm (EPA) returning `SOME epa_result` when intersecting, or `NONE` when disjoint.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gjkepa.vertsa"></a>`vertsA` | `Geom3d.point3 vector` |  |
| <a name="fld-gjkepa.xforma"></a>`xformA` | `Geom3d.mat4` |  |
| <a name="fld-gjkepa.vertsb"></a>`vertsB` | `Geom3d.point3 vector` |  |
| <a name="fld-gjkepa.xformb"></a>`xformB` | `Geom3d.mat4` |  |

### <a name="val-satboxtriangle"></a>`satBoxTriangle`

```sml
val satBoxTriangle : Geom3d.box3 * (Geom3d.point3 * Geom3d.point3 * Geom3d.point3) -> bool
```

`satBoxTriangle (box, (a, b, c))` performs exact Akenine-Moeller 13-axis Separating Axis Theorem overlap test between `box` and triangle `(a, b, c)`.

### <a name="val-satobbobb"></a>`satObbObb`

```sml
val satObbObb : obb * obb -> bool
```

`satObbObb (a, b)` performs the exact 15-axis Separating Axis Theorem overlap test between two OBBs.

---

<sub>Generated by runedoc from lib/mesh/mesh\_hull\_sig.sml; do not edit.</sub>
