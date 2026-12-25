# signature MESH_IMPLICIT

[3D Meshes and Geometry Processing](../README.md) &rsaquo; Graphics &rsaquo; **MESH_IMPLICIT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 23 of 23 entries documented |
| Tests | not listed |
| Source | [lib/mesh/mesh\_implicit\_sig.sml](../../../../lib/mesh/mesh_implicit_sig.sml) |

## Synopsis

```sml
signature MESH_IMPLICIT
structure MeshImplicit :> MESH_IMPLICIT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MeshImplicit`](../str/MeshImplicit.md) |  | [lib/mesh/mesh\_implicit.sml](../../../../lib/mesh/mesh_implicit.sml) |

Volumetric signed-distance grids, analytical SDF combinators, mesh-to-SDF
voxelization, topologically consistent Chernyaev/Lewiner Marching Cubes 33,
sharp-feature QEF Dual Contouring, and greedy binary voxel meshing.

## Contents

[Types](#types) &middot;
[Analytical SDF primitives and CSG combinators](#analytical-sdf-primitives-and-csg-combinators) &middot;
[Grid sampling, interpolation, and mesh voxelization](#grid-sampling-interpolation-and-mesh-voxelization) &middot;
[Surface extraction (Marching Cubes 33 and Dual Contouring)](#surface-extraction-marching-cubes-33-and-dual-contouring)

## Interface

<pre>
signature MESH_IMPLICIT =
sig
  type <a href="#type-sdf_grid">sdf_grid</a> = {
    <a href="#fld-sdf_grid.bounds">bounds</a> : Geom3d.box3,
    <a href="#fld-sdf_grid.nx">nx</a> : int,
    <a href="#fld-sdf_grid.ny">ny</a> : int,
    <a href="#fld-sdf_grid.nz">nz</a> : int,
    <a href="#fld-sdf_grid.values">values</a> : RealVector.vector
  }
  type <a href="#type-voxel_grid">voxel_grid</a> = {
    <a href="#fld-voxel_grid.bounds">bounds</a> : Geom3d.box3,
    <a href="#fld-voxel_grid.nx">nx</a> : int,
    <a href="#fld-voxel_grid.ny">ny</a> : int,
    <a href="#fld-voxel_grid.nz">nz</a> : int,
    <a href="#fld-voxel_grid.occupied">occupied</a> : Word8Vector.vector
  }
  type <a href="#type-affine_sdf_grid">affine_sdf_grid</a> = {
    <a href="#fld-affine_sdf_grid.counts">counts</a> : int * int * int,
    <a href="#fld-affine_sdf_grid.origin">origin</a> : Geom3d.vec3,
    <a href="#fld-affine_sdf_grid.axes">axes</a> : Geom3d.vec3 * Geom3d.vec3 * Geom3d.vec3,
    <a href="#fld-affine_sdf_grid.values">values</a> : RealVector.vector,
    <a href="#fld-affine_sdf_grid.limits">limits</a> : MeshLimits.limits
  }
  val <a href="#val-sdfsphere">sdfSphere</a> : {<a href="#fld-sdfsphere.center">center</a> : Geom3d.point3, <a href="#fld-sdfsphere.radius">radius</a> : real} -&gt; Geom3d.point3 -&gt; real
  val <a href="#val-sdfbox">sdfBox</a> : {<a href="#fld-sdfbox.center">center</a> : Geom3d.point3, <a href="#fld-sdfbox.halfextents">halfExtents</a> : Geom3d.vec3} -&gt; Geom3d.point3 -&gt; real
  val <a href="#val-sdftorus">sdfTorus</a> : {<a href="#fld-sdftorus.center">center</a> : Geom3d.point3, <a href="#fld-sdftorus.majorradius">majorRadius</a> : real, <a href="#fld-sdftorus.minorradius">minorRadius</a> : real} -&gt; Geom3d.point3 -&gt; real
  val <a href="#val-sdfcapsule">sdfCapsule</a> : {<a href="#fld-sdfcapsule.a">a</a> : Geom3d.point3, <a href="#fld-sdfcapsule.b">b</a> : Geom3d.point3, <a href="#fld-sdfcapsule.radius">radius</a> : real} -&gt; Geom3d.point3 -&gt; real
  val <a href="#val-sdfunion">sdfUnion</a> : (Geom3d.point3 -&gt; real) * (Geom3d.point3 -&gt; real) -&gt; Geom3d.point3 -&gt; real
  val <a href="#val-sdfintersect">sdfIntersect</a> : (Geom3d.point3 -&gt; real) * (Geom3d.point3 -&gt; real) -&gt; Geom3d.point3 -&gt; real
  val <a href="#val-sdfdiff">sdfDiff</a> : (Geom3d.point3 -&gt; real) * (Geom3d.point3 -&gt; real) -&gt; Geom3d.point3 -&gt; real
  val <a href="#val-sdfsmoothunion">sdfSmoothUnion</a> : real -&gt; (Geom3d.point3 -&gt; real) * (Geom3d.point3 -&gt; real) -&gt; Geom3d.point3 -&gt; real
  val <a href="#val-sdfsmoothintersect">sdfSmoothIntersect</a> : real -&gt; (Geom3d.point3 -&gt; real) * (Geom3d.point3 -&gt; real) -&gt; Geom3d.point3 -&gt; real
  val <a href="#val-sdfsmoothdiff">sdfSmoothDiff</a> : real -&gt; (Geom3d.point3 -&gt; real) * (Geom3d.point3 -&gt; real) -&gt; Geom3d.point3 -&gt; real
  val <a href="#val-samplesdf">sampleSdf</a> : {
    <a href="#fld-samplesdf.limits">limits</a> : MeshLimits.limits,
    <a href="#fld-samplesdf.bounds">bounds</a> : Geom3d.box3,
    <a href="#fld-samplesdf.nx">nx</a> : int,
    <a href="#fld-samplesdf.ny">ny</a> : int,
    <a href="#fld-samplesdf.nz">nz</a> : int
  } -&gt; (Geom3d.point3 -&gt; real) -&gt; sdf_grid
  val <a href="#val-evalgrid">evalGrid</a> : sdf_grid * Geom3d.point3 -&gt; real
  val <a href="#val-gradgrid">gradGrid</a> : sdf_grid * Geom3d.point3 -&gt; Geom3d.vec3
  val <a href="#val-meshtosdf">meshToSdf</a> : {
    <a href="#fld-meshtosdf.limits">limits</a> : MeshLimits.limits,
    <a href="#fld-meshtosdf.resolution">resolution</a> : int,
    <a href="#fld-meshtosdf.padding">padding</a> : real,
    <a href="#fld-meshtosdf.bounds">bounds</a> : Geom3d.box3 option
  } -&gt; MeshBvh.t -&gt; sdf_grid
  val <a href="#val-voxelize">voxelize</a> : {
    <a href="#fld-voxelize.limits">limits</a> : MeshLimits.limits,
    <a href="#fld-voxelize.resolution">resolution</a> : int,
    <a href="#fld-voxelize.solid">solid</a> : bool
  } -&gt; Mesh.t -&gt; voxel_grid
  val <a href="#val-voxelgridtomesh">voxelGridToMesh</a> : voxel_grid -&gt; Mesh.t
  val <a href="#val-marchingcubes">marchingCubes</a> : {<a href="#fld-marchingcubes.isolevel">isoLevel</a> : real} -&gt; sdf_grid -&gt; Mesh.t
  val <a href="#val-marchingcubesaffine">marchingCubesAffine</a> : {<a href="#fld-marchingcubesaffine.isolevel">isoLevel</a> : real} -&gt; affine_sdf_grid -&gt; Mesh.t
  val <a href="#val-dualcontouring">dualContouring</a> : {
    <a href="#fld-dualcontouring.limits">limits</a> : MeshLimits.limits,
    <a href="#fld-dualcontouring.bounds">bounds</a> : Geom3d.box3,
    <a href="#fld-dualcontouring.nx">nx</a> : int,
    <a href="#fld-dualcontouring.ny">ny</a> : int,
    <a href="#fld-dualcontouring.nz">nz</a> : int,
    <a href="#fld-dualcontouring.isolevel">isoLevel</a> : real,
    <a href="#fld-dualcontouring.svdthreshold">svdThreshold</a> : real,
    <a href="#fld-dualcontouring.evalvalue">evalValue</a> : Geom3d.point3 -&gt; real,
    <a href="#fld-dualcontouring.evalnormal">evalNormal</a> : Geom3d.point3 -&gt; Geom3d.vec3
  } -&gt; Mesh.t
  val <a href="#val-dualcontouringgrid">dualContouringGrid</a> : {<a href="#fld-dualcontouringgrid.isolevel">isoLevel</a> : real, <a href="#fld-dualcontouringgrid.svdthreshold">svdThreshold</a> : real} -&gt; sdf_grid -&gt; Mesh.t
end
</pre>

## Types

### <a name="type-sdf_grid"></a>`sdf_grid`

```sml
type sdf_grid = {
  bounds : Geom3d.box3,
  nx : int,
  ny : int,
  nz : int,
  values : RealVector.vector
}
```

Regular 3D scalar field grid stored flat in X-major order `x + nx * (y + ny * z)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sdf_grid.bounds"></a>`bounds` | `Geom3d.box3` |  |
| <a name="fld-sdf_grid.nx"></a>`nx` | `int` |  |
| <a name="fld-sdf_grid.ny"></a>`ny` | `int` |  |
| <a name="fld-sdf_grid.nz"></a>`nz` | `int` |  |
| <a name="fld-sdf_grid.values"></a>`values` | `RealVector.vector` |  |

### <a name="type-voxel_grid"></a>`voxel_grid`

```sml
type voxel_grid = {
  bounds : Geom3d.box3,
  nx : int,
  ny : int,
  nz : int,
  occupied : Word8Vector.vector
}
```

Binary 3D occupancy grid stored flat in X-major order.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-voxel_grid.bounds"></a>`bounds` | `Geom3d.box3` |  |
| <a name="fld-voxel_grid.nx"></a>`nx` | `int` |  |
| <a name="fld-voxel_grid.ny"></a>`ny` | `int` |  |
| <a name="fld-voxel_grid.nz"></a>`nz` | `int` |  |
| <a name="fld-voxel_grid.occupied"></a>`occupied` | `Word8Vector.vector` |  |

### <a name="type-affine_sdf_grid"></a>`affine_sdf_grid`

```sml
type affine_sdf_grid = {
  counts : int * int * int,
  origin : Geom3d.vec3,
  axes : Geom3d.vec3 * Geom3d.vec3 * Geom3d.vec3,
  values : RealVector.vector,
  limits : MeshLimits.limits
}
```

Affine or triclinic 3D scalar field grid stored flat in X-major order `x + nx * (y + ny * z)`.

Uses grid origin `origin` and basis vectors `axes = (ax, ay, az)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-affine_sdf_grid.counts"></a>`counts` | `int * int * int` |  |
| <a name="fld-affine_sdf_grid.origin"></a>`origin` | `Geom3d.vec3` |  |
| <a name="fld-affine_sdf_grid.axes"></a>`axes` | `Geom3d.vec3 * Geom3d.vec3 * Geom3d.vec3` |  |
| <a name="fld-affine_sdf_grid.values"></a>`values` | `RealVector.vector` |  |
| <a name="fld-affine_sdf_grid.limits"></a>`limits` | `MeshLimits.limits` |  |

## Analytical SDF primitives and CSG combinators

### <a name="val-sdfsphere"></a>`sdfSphere`

```sml
val sdfSphere : {center : Geom3d.point3, radius : real} -> Geom3d.point3 -> real
```

`sdfSphere {center, radius} p` evaluates the exact signed distance from `p` to the sphere.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sdfsphere.center"></a>`center` | `Geom3d.point3` |  |
| <a name="fld-sdfsphere.radius"></a>`radius` | `real` |  |

### <a name="val-sdfbox"></a>`sdfBox`

```sml
val sdfBox : {center : Geom3d.point3, halfExtents : Geom3d.vec3} -> Geom3d.point3 -> real
```

`sdfBox {center, halfExtents} p` evaluates the exact signed distance from `p` to an axis-aligned box.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sdfbox.center"></a>`center` | `Geom3d.point3` |  |
| <a name="fld-sdfbox.halfextents"></a>`halfExtents` | `Geom3d.vec3` |  |

### <a name="val-sdftorus"></a>`sdfTorus`

```sml
val sdfTorus : {center : Geom3d.point3, majorRadius : real, minorRadius : real} -> Geom3d.point3 -> real
```

`sdfTorus {center, majorRadius, minorRadius} p` evaluates the exact signed distance to an XZ torus.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sdftorus.center"></a>`center` | `Geom3d.point3` |  |
| <a name="fld-sdftorus.majorradius"></a>`majorRadius` | `real` |  |
| <a name="fld-sdftorus.minorradius"></a>`minorRadius` | `real` |  |

### <a name="val-sdfcapsule"></a>`sdfCapsule`

```sml
val sdfCapsule : {a : Geom3d.point3, b : Geom3d.point3, radius : real} -> Geom3d.point3 -> real
```

`sdfCapsule {a, b, radius} p` evaluates the exact signed distance to capsule segment `(a, b)` of `radius`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sdfcapsule.a"></a>`a` | `Geom3d.point3` |  |
| <a name="fld-sdfcapsule.b"></a>`b` | `Geom3d.point3` |  |
| <a name="fld-sdfcapsule.radius"></a>`radius` | `real` |  |

### <a name="val-sdfunion"></a>`sdfUnion`

```sml
val sdfUnion : (Geom3d.point3 -> real) * (Geom3d.point3 -> real) -> Geom3d.point3 -> real
```

`sdfUnion (f, g) p` returns `Real.min (f p, g p)`.

### <a name="val-sdfintersect"></a>`sdfIntersect`

```sml
val sdfIntersect : (Geom3d.point3 -> real) * (Geom3d.point3 -> real) -> Geom3d.point3 -> real
```

`sdfIntersect (f, g) p` returns `Real.max (f p, g p)`.

### <a name="val-sdfdiff"></a>`sdfDiff`

```sml
val sdfDiff : (Geom3d.point3 -> real) * (Geom3d.point3 -> real) -> Geom3d.point3 -> real
```

`sdfDiff (f, g) p` returns `Real.max (f p, ~(g p))`.

### <a name="val-sdfsmoothunion"></a>`sdfSmoothUnion`

```sml
val sdfSmoothUnion : real -> (Geom3d.point3 -> real) * (Geom3d.point3 -> real) -> Geom3d.point3 -> real
```

`sdfSmoothUnion k (f, g) p` evaluates polynomial smooth-minimum union with blend radius `k > 0`.

### <a name="val-sdfsmoothintersect"></a>`sdfSmoothIntersect`

```sml
val sdfSmoothIntersect : real -> (Geom3d.point3 -> real) * (Geom3d.point3 -> real) -> Geom3d.point3 -> real
```

`sdfSmoothIntersect k (f, g) p` evaluates smooth-maximum intersection with blend radius `k > 0`.

### <a name="val-sdfsmoothdiff"></a>`sdfSmoothDiff`

```sml
val sdfSmoothDiff : real -> (Geom3d.point3 -> real) * (Geom3d.point3 -> real) -> Geom3d.point3 -> real
```

`sdfSmoothDiff k (f, g) p` evaluates smooth difference with blend radius `k > 0`.

## Grid sampling, interpolation, and mesh voxelization

### <a name="val-samplesdf"></a>`sampleSdf`

```sml
val sampleSdf : {
  limits : MeshLimits.limits,
  bounds : Geom3d.box3,
  nx : int,
  ny : int,
  nz : int
} -> (Geom3d.point3 -> real) -> sdf_grid
```

`sampleSdf cfg f` evaluates `f` at every vertex of an `(nx, ny, nz)` regular grid over `bounds`, enforcing `limits`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-samplesdf.limits"></a>`limits` | `MeshLimits.limits` |  |
| <a name="fld-samplesdf.bounds"></a>`bounds` | `Geom3d.box3` |  |
| <a name="fld-samplesdf.nx"></a>`nx` | `int` |  |
| <a name="fld-samplesdf.ny"></a>`ny` | `int` |  |
| <a name="fld-samplesdf.nz"></a>`nz` | `int` |  |

### <a name="val-evalgrid"></a>`evalGrid`

```sml
val evalGrid : sdf_grid * Geom3d.point3 -> real
```

`evalGrid (grid, p)` trilinearly interpolates `grid` at `p` (clamping to grid bounds).

### <a name="val-gradgrid"></a>`gradGrid`

```sml
val gradGrid : sdf_grid * Geom3d.point3 -> Geom3d.vec3
```

`gradGrid (grid, p)` estimates the central-difference gradient of `grid` at `p`.

### <a name="val-meshtosdf"></a>`meshToSdf`

```sml
val meshToSdf : {
  limits : MeshLimits.limits,
  resolution : int,
  padding : real,
  bounds : Geom3d.box3 option
} -> MeshBvh.t -> sdf_grid
```

`meshToSdf cfg bvh` computes an exact signed-distance grid of `bvh` over `bounds` (padded automatically when `NONE`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-meshtosdf.limits"></a>`limits` | `MeshLimits.limits` |  |
| <a name="fld-meshtosdf.resolution"></a>`resolution` | `int` |  |
| <a name="fld-meshtosdf.padding"></a>`padding` | `real` |  |
| <a name="fld-meshtosdf.bounds"></a>`bounds` | `Geom3d.box3 option` |  |

### <a name="val-voxelize"></a>`voxelize`

```sml
val voxelize : {
  limits : MeshLimits.limits,
  resolution : int,
  solid : bool
} -> Mesh.t -> voxel_grid
```

`voxelize cfg m` rasterizes `m` into a binary solid or surface [`voxel_grid`](#type-voxel_grid).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-voxelize.limits"></a>`limits` | `MeshLimits.limits` |  |
| <a name="fld-voxelize.resolution"></a>`resolution` | `int` |  |
| <a name="fld-voxelize.solid"></a>`solid` | `bool` |  |

### <a name="val-voxelgridtomesh"></a>`voxelGridToMesh`

```sml
val voxelGridToMesh : voxel_grid -> Mesh.t
```

`voxelGridToMesh vg` converts occupied voxels of `vg` into a greedy-merged outward-oriented [`Mesh.t`](../sig/MESH.md#type-t).

## Surface extraction (Marching Cubes 33 and Dual Contouring)

### <a name="val-marchingcubes"></a>`marchingCubes`

```sml
val marchingCubes : {isoLevel : real} -> sdf_grid -> Mesh.t
```

`marchingCubes {isoLevel} grid` extracts a topologically consistent crack-free manifold isosurface [`Mesh.t`](../sig/MESH.md#type-t) via Chernyaev/Lewiner Marching Cubes 33.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-marchingcubes.isolevel"></a>`isoLevel` | `real` |  |

### <a name="val-marchingcubesaffine"></a>`marchingCubesAffine`

```sml
val marchingCubesAffine : {isoLevel : real} -> affine_sdf_grid -> Mesh.t
```

`marchingCubesAffine {isoLevel} grid` extracts a manifold isosurface [`Mesh.t`](../sig/MESH.md#type-t) from an affine or triclinic [`affine_sdf_grid`](#type-affine_sdf_grid).

Uses Chernyaev/Lewiner Marching Cubes 33 with outward orientation for negative-determinant bases.

**Raises** [`MeshError.MeshError`](../sig/MESH_ERROR.md#exn-mesherror) with `LimitExceeded`, `Degenerate`, or `InvalidAttribute` on invalid limits, non-finite/singular axes, or mismatched value counts.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-marchingcubesaffine.isolevel"></a>`isoLevel` | `real` |  |

### <a name="val-dualcontouring"></a>`dualContouring`

```sml
val dualContouring : {
  limits : MeshLimits.limits,
  bounds : Geom3d.box3,
  nx : int,
  ny : int,
  nz : int,
  isoLevel : real,
  svdThreshold : real,
  evalValue : Geom3d.point3 -> real,
  evalNormal : Geom3d.point3 -> Geom3d.vec3
} -> Mesh.t
```

`dualContouring cfg` extracts a sharp-feature-preserving surface [`Mesh.t`](../sig/MESH.md#type-t) via Ju et al. (2002) QEF Dual Contouring solved by [`Geom3d.svd3x3`](../../geom3d/sig/GEOM3D.md#val-svd3x3).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dualcontouring.limits"></a>`limits` | `MeshLimits.limits` |  |
| <a name="fld-dualcontouring.bounds"></a>`bounds` | `Geom3d.box3` |  |
| <a name="fld-dualcontouring.nx"></a>`nx` | `int` |  |
| <a name="fld-dualcontouring.ny"></a>`ny` | `int` |  |
| <a name="fld-dualcontouring.nz"></a>`nz` | `int` |  |
| <a name="fld-dualcontouring.isolevel"></a>`isoLevel` | `real` |  |
| <a name="fld-dualcontouring.svdthreshold"></a>`svdThreshold` | `real` |  |
| <a name="fld-dualcontouring.evalvalue"></a>`evalValue` | `Geom3d.point3 -> real` |  |
| <a name="fld-dualcontouring.evalnormal"></a>`evalNormal` | `Geom3d.point3 -> Geom3d.vec3` |  |

### <a name="val-dualcontouringgrid"></a>`dualContouringGrid`

```sml
val dualContouringGrid : {isoLevel : real, svdThreshold : real} -> sdf_grid -> Mesh.t
```

`dualContouringGrid {isoLevel, svdThreshold} grid` runs Dual Contouring directly on a sampled [`sdf_grid`](#type-sdf_grid) using grid-interpolated gradients.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dualcontouringgrid.isolevel"></a>`isoLevel` | `real` |  |
| <a name="fld-dualcontouringgrid.svdthreshold"></a>`svdThreshold` | `real` |  |

---

<sub>Generated by runedoc from lib/mesh/mesh\_implicit\_sig.sml; do not edit.</sub>
