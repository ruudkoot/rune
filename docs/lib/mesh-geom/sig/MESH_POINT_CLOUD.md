# signature MESH_POINT_CLOUD

[3D Geometry Processing, Parameterization, and Point Clouds](../README.md) &rsaquo; Graphics &rsaquo; **MESH_POINT_CLOUD**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 22 of 22 entries documented |
| Tests | not listed |
| Source | [lib/mesh/geom/mesh\_point\_cloud\_sig.sml](../../../../lib/mesh/geom/mesh_point_cloud_sig.sml) |

## Synopsis

```sml
signature MESH_POINT_CLOUD
structure MeshPointCloud :> MESH_POINT_CLOUD
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MeshPointCloud`](../str/MeshPointCloud.md) |  | [lib/mesh/geom/mesh\_point\_cloud.sml](../../../../lib/mesh/geom/mesh_point_cloud.sml) |

3D point-cloud containers, PCA normal estimation with MST consistent orientation,
voxel/outlier filtering, Ball-Pivoting and Screened Poisson surface reconstruction,
and Point-to-Point / Point-to-Plane Iterative Closest Point (ICP) registration.

## Contents

[Types](#types) &middot;
[Construction, access, and filtering](#construction-access-and-filtering) &middot;
[Normal estimation, surface reconstruction, and ICP registration](#normal-estimation-surface-reconstruction-and-icp-registration)

## Interface

<pre>
signature MESH_POINT_CLOUD =
sig
  type <a href="#type-t">t</a>
  type <a href="#type-raw_cloud">raw_cloud</a> = {
    <a href="#fld-raw_cloud.positions">positions</a> : RealVector.vector,
    <a href="#fld-raw_cloud.normals">normals</a> : RealVector.vector option,
    <a href="#fld-raw_cloud.colors">colors</a> : RealVector.vector option,
    <a href="#fld-raw_cloud.intensities">intensities</a> : RealVector.vector option,
    <a href="#fld-raw_cloud.customattrs">customAttrs</a> : (string * Mesh.custom_attr) list
  }
  datatype <a href="#type-icp_metric">icp_metric</a> =
      <a href="#con-pointtopoint">PointToPoint</a>
    | <a href="#con-pointtoplane">PointToPlane</a>
  type <a href="#type-icp_options">icp_options</a> = {
    <a href="#fld-icp_options.metric">metric</a> : icp_metric,
    <a href="#fld-icp_options.maxiterations">maxIterations</a> : int,
    <a href="#fld-icp_options.tolerance">tolerance</a> : real,
    <a href="#fld-icp_options.maxcorrespondencedist">maxCorrespondenceDist</a> : real option,
    <a href="#fld-icp_options.trimfraction">trimFraction</a> : real,
    <a href="#fld-icp_options.initialtransform">initialTransform</a> : Geom3d.mat4
  }
  type <a href="#type-icp_result">icp_result</a> = {
    <a href="#fld-icp_result.transform">transform</a> : Geom3d.mat4,
    <a href="#fld-icp_result.rmse">rmse</a> : real,
    <a href="#fld-icp_result.inliercount">inlierCount</a> : int,
    <a href="#fld-icp_result.iterations">iterations</a> : int,
    <a href="#fld-icp_result.converged">converged</a> : bool
  }
  val <a href="#val-empty">empty</a> : t
  val <a href="#val-fromraw">fromRaw</a> : raw_cloud -&gt; t
  val <a href="#val-toraw">toRaw</a> : t -&gt; raw_cloud
  val <a href="#val-frompoints">fromPoints</a> : Geom3d.point3 vector -&gt; t
  val <a href="#val-frommeshvertices">fromMeshVertices</a> : Mesh.t -&gt; t
  val <a href="#val-samplemeshsurface">sampleMeshSurface</a> : {<a href="#fld-samplemeshsurface.count">count</a> : int, <a href="#fld-samplemeshsurface.seed">seed</a> : Word64.word} -&gt; Mesh.t -&gt; t
  val <a href="#val-pointcount">pointCount</a> : t -&gt; int
  val <a href="#val-pointat">pointAt</a> : t * int -&gt; Geom3d.point3
  val <a href="#val-bounds">bounds</a> : t -&gt; Geom3d.bbox3
  val <a href="#val-transform">transform</a> : Geom3d.mat4 * t -&gt; t
  val <a href="#val-voxeldownsample">voxelDownsample</a> : {<a href="#fld-voxeldownsample.voxelsize">voxelSize</a> : real} -&gt; t -&gt; t
  val <a href="#val-statisticaloutlierremoval">statisticalOutlierRemoval</a> : {<a href="#fld-statisticaloutlierremoval.kneighbors">kNeighbors</a> : int, <a href="#fld-statisticaloutlierremoval.stdratio">stdRatio</a> : real} -&gt; t -&gt; t
  val <a href="#val-radiusoutlierremoval">radiusOutlierRemoval</a> : {<a href="#fld-radiusoutlierremoval.radius">radius</a> : real, <a href="#fld-radiusoutlierremoval.minneighbors">minNeighbors</a> : int} -&gt; t -&gt; t
  val <a href="#val-estimatenormals">estimateNormals</a> : {<a href="#fld-estimatenormals.kneighbors">kNeighbors</a> : int, <a href="#fld-estimatenormals.orientmst">orientMst</a> : bool} -&gt; t -&gt; t
  val <a href="#val-ballpivoting">ballPivoting</a> : {<a href="#fld-ballpivoting.radii">radii</a> : real list, <a href="#fld-ballpivoting.maxanglerad">maxAngleRad</a> : real} -&gt; t -&gt; Mesh.t
  val <a href="#val-screenedpoisson">screenedPoisson</a> : {
    <a href="#fld-screenedpoisson.limits">limits</a> : MeshLimits.limits,
    <a href="#fld-screenedpoisson.depth">depth</a> : int,
    <a href="#fld-screenedpoisson.pointweight">pointWeight</a> : real,
    <a href="#fld-screenedpoisson.samplespernode">samplesPerNode</a> : real,
    <a href="#fld-screenedpoisson.isotrimdensity">isoTrimDensity</a> : real option
  } -&gt; t -&gt; Mesh.t
  val <a href="#val-icp">icp</a> : icp_options -&gt; {<a href="#fld-icp.source">source</a> : t, <a href="#fld-icp.target">target</a> : t} -&gt; icp_result
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable 3D point cloud backed by unboxed flat [`RealVector.vector`](../../basis/sig/MONO_VECTOR.md#type-vector) arrays.

### <a name="type-raw_cloud"></a>`raw_cloud`

```sml
type raw_cloud = {
  positions : RealVector.vector,
  normals : RealVector.vector option,
  colors : RealVector.vector option,
  intensities : RealVector.vector option,
  customAttrs : (string * Mesh.custom_attr) list
}
```

Construction record for a point cloud with optional normals, RGBA colors, intensities, and custom fields.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-raw_cloud.positions"></a>`positions` | `RealVector.vector` |  |
| <a name="fld-raw_cloud.normals"></a>`normals` | `RealVector.vector option` |  |
| <a name="fld-raw_cloud.colors"></a>`colors` | `RealVector.vector option` |  |
| <a name="fld-raw_cloud.intensities"></a>`intensities` | `RealVector.vector option` |  |
| <a name="fld-raw_cloud.customattrs"></a>`customAttrs` | `(string * Mesh.custom_attr) list` |  |

### <a name="type-icp_metric"></a>`icp_metric`

```sml
datatype icp_metric =
    PointToPoint
  | PointToPlane
```

ICP objective variant.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-pointtopoint"></a>`PointToPoint` |  | Closed-form Horn/Kabsch rigid step via `Geom3d.kabschAlign`. |
| <a name="con-pointtoplane"></a>`PointToPlane` |  | Linearized point-to-plane 6x6 Gauss-Newton step (requires target normals). |

### <a name="type-icp_options"></a>`icp_options`

```sml
type icp_options = {
  metric : icp_metric,
  maxIterations : int,
  tolerance : real,
  maxCorrespondenceDist : real option,
  trimFraction : real,
  initialTransform : Geom3d.mat4
}
```

Configuration for rigid ICP alignment.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-icp_options.metric"></a>`metric` | `icp_metric` |  |
| <a name="fld-icp_options.maxiterations"></a>`maxIterations` | `int` |  |
| <a name="fld-icp_options.tolerance"></a>`tolerance` | `real` |  |
| <a name="fld-icp_options.maxcorrespondencedist"></a>`maxCorrespondenceDist` | `real option` |  |
| <a name="fld-icp_options.trimfraction"></a>`trimFraction` | `real` |  |
| <a name="fld-icp_options.initialtransform"></a>`initialTransform` | `Geom3d.mat4` |  |

### <a name="type-icp_result"></a>`icp_result`

```sml
type icp_result = {
  transform : Geom3d.mat4,
  rmse : real,
  inlierCount : int,
  iterations : int,
  converged : bool
}
```

Outcome of rigid ICP point-cloud registration.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-icp_result.transform"></a>`transform` | `Geom3d.mat4` |  |
| <a name="fld-icp_result.rmse"></a>`rmse` | `real` |  |
| <a name="fld-icp_result.inliercount"></a>`inlierCount` | `int` |  |
| <a name="fld-icp_result.iterations"></a>`iterations` | `int` |  |
| <a name="fld-icp_result.converged"></a>`converged` | `bool` |  |

## Construction, access, and filtering

### <a name="val-empty"></a>`empty`

```sml
val empty : t
```

Empty point cloud with zero points.

### <a name="val-fromraw"></a>`fromRaw`

```sml
val fromRaw : raw_cloud -> t
```

`fromRaw raw` validates finite coordinates and consistent channel lengths.

**Raises** [`MeshError.MeshError`](../../mesh/sig/MESH_ERROR.md#exn-mesherror) with `Degenerate` or `InvalidAttribute` on invalid data.

### <a name="val-toraw"></a>`toRaw`

```sml
val toRaw : t -> raw_cloud
```

`toRaw pc` returns the underlying flat buffers of `pc`.

### <a name="val-frompoints"></a>`fromPoints`

```sml
val fromPoints : Geom3d.point3 vector -> t
```

`fromPoints pts` constructs a point cloud from `Geom3d.point3 vector`.

### <a name="val-frommeshvertices"></a>`fromMeshVertices`

```sml
val fromMeshVertices : Mesh.t -> t
```

`fromMeshVertices m` extracts the vertices (and normals/colors if present) of `m` as a point cloud.

### <a name="val-samplemeshsurface"></a>`sampleMeshSurface`

```sml
val sampleMeshSurface : {count : int, seed : Word64.word} -> Mesh.t -> t
```

`sampleMeshSurface {count, seed} m` draws `count` area-weighted uniform random points with interpolated normals from `m`.

**Raises** [`MeshError.MeshError`](../../mesh/sig/MESH_ERROR.md#exn-mesherror) with `Degenerate` if `count < 0` or `m` has zero total surface area when `count > 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-samplemeshsurface.count"></a>`count` | `int` |  |
| <a name="fld-samplemeshsurface.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-pointcount"></a>`pointCount`

```sml
val pointCount : t -> int
```

`pointCount pc` returns the number of points in `pc`.

### <a name="val-pointat"></a>`pointAt`

```sml
val pointAt : t * int -> Geom3d.point3
```

`pointAt (pc, i)` returns point `i` as a [`Geom3d.point3`](../../geom3d/sig/GEOM3D.md#type-point3).

**Raises** [`MeshError.MeshError`](../../mesh/sig/MESH_ERROR.md#exn-mesherror) with `InvalidIndex` if `i` is out of bounds.

### <a name="val-bounds"></a>`bounds`

```sml
val bounds : t -> Geom3d.bbox3
```

`bounds pc` returns the tight [`Geom3d.bbox3`](../../geom3d/sig/GEOM3D.md#type-bbox3) enclosing `pc`.

### <a name="val-transform"></a>`transform`

```sml
val transform : Geom3d.mat4 * t -> t
```

`transform (xform, pc)` transforms positions and normals (if present) by `xform`.

### <a name="val-voxeldownsample"></a>`voxelDownsample`

```sml
val voxelDownsample : {voxelSize : real} -> t -> t
```

`voxelDownsample {voxelSize} pc` merges points inside each cubic voxel cell of side `voxelSize` by centroid averaging.

**Raises** [`MeshError.MeshError`](../../mesh/sig/MESH_ERROR.md#exn-mesherror) with `Degenerate` if `voxelSize <= 0.0` or non-finite.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-voxeldownsample.voxelsize"></a>`voxelSize` | `real` |  |

### <a name="val-statisticaloutlierremoval"></a>`statisticalOutlierRemoval`

```sml
val statisticalOutlierRemoval : {kNeighbors : int, stdRatio : real} -> t -> t
```

`statisticalOutlierRemoval {kNeighbors, stdRatio} pc` drops points whose mean k-NN distance exceeds `mean + stdRatio * stddev`.

**Raises** [`MeshError.MeshError`](../../mesh/sig/MESH_ERROR.md#exn-mesherror) with `Degenerate` if `kNeighbors < 1` or `stdRatio` is negative or non-finite.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-statisticaloutlierremoval.kneighbors"></a>`kNeighbors` | `int` |  |
| <a name="fld-statisticaloutlierremoval.stdratio"></a>`stdRatio` | `real` |  |

### <a name="val-radiusoutlierremoval"></a>`radiusOutlierRemoval`

```sml
val radiusOutlierRemoval : {radius : real, minNeighbors : int} -> t -> t
```

`radiusOutlierRemoval {radius, minNeighbors} pc` drops points with fewer than `minNeighbors` neighbors inside `radius`.

**Raises** [`MeshError.MeshError`](../../mesh/sig/MESH_ERROR.md#exn-mesherror) with `Degenerate` if `radius < 0.0`, non-finite, or `minNeighbors < 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-radiusoutlierremoval.radius"></a>`radius` | `real` |  |
| <a name="fld-radiusoutlierremoval.minneighbors"></a>`minNeighbors` | `int` |  |

## Normal estimation, surface reconstruction, and ICP registration

### <a name="val-estimatenormals"></a>`estimateNormals`

```sml
val estimateNormals : {kNeighbors : int, orientMst : bool} -> t -> t
```

`estimateNormals {kNeighbors, orientMst} pc` estimates unit normals via k-NN PCA and optionally orients them via Hoppe's MST.

**Raises** [`MeshError.MeshError`](../../mesh/sig/MESH_ERROR.md#exn-mesherror) with `Degenerate` if `kNeighbors < 3`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-estimatenormals.kneighbors"></a>`kNeighbors` | `int` |  |
| <a name="fld-estimatenormals.orientmst"></a>`orientMst` | `bool` |  |

### <a name="val-ballpivoting"></a>`ballPivoting`

```sml
val ballPivoting : {radii : real list, maxAngleRad : real} -> t -> Mesh.t
```

`ballPivoting {radii, maxAngleRad} pc` reconstructs a triangle [`Mesh.t`](../../mesh/sig/MESH.md#type-t) via Bernardini et al. (1999) multi-radius Ball-Pivoting.

Requires `normals` on `pc`; raises [`MeshError.MeshError`](../../mesh/sig/MESH_ERROR.md#exn-mesherror) with `InvalidAttribute` if absent or `Degenerate` on invalid parameters.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ballpivoting.radii"></a>`radii` | `real list` |  |
| <a name="fld-ballpivoting.maxanglerad"></a>`maxAngleRad` | `real` |  |

### <a name="val-screenedpoisson"></a>`screenedPoisson`

```sml
val screenedPoisson : {
  limits : MeshLimits.limits,
  depth : int,
  pointWeight : real,
  samplesPerNode : real,
  isoTrimDensity : real option
} -> t -> Mesh.t
```

`screenedPoisson cfg pc` reconstructs a watertight [`Mesh.t`](../../mesh/sig/MESH.md#type-t) via Kazhdan &amp; Hoppe (2013) Screened Poisson reconstruction.

Solves the screened Poisson system over `lib/sparse` and extracts the surface with [`MeshImplicit.marchingCubes`](../../mesh/sig/MESH_IMPLICIT.md#val-marchingcubes), optionally trimming low-density faces.
Raises: [`MeshError.MeshError`](../../mesh/sig/MESH_ERROR.md#exn-mesherror) with `InvalidAttribute` if normals are absent or `LimitExceeded` if grid cells exceed `limits`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-screenedpoisson.limits"></a>`limits` | `MeshLimits.limits` |  |
| <a name="fld-screenedpoisson.depth"></a>`depth` | `int` |  |
| <a name="fld-screenedpoisson.pointweight"></a>`pointWeight` | `real` |  |
| <a name="fld-screenedpoisson.samplespernode"></a>`samplesPerNode` | `real` |  |
| <a name="fld-screenedpoisson.isotrimdensity"></a>`isoTrimDensity` | `real option` |  |

### <a name="val-icp"></a>`icp`

```sml
val icp : icp_options -> {source : t, target : t} -> icp_result
```

`icp opts {source, target}` rigidly registers `source` onto `target` via iterative closest-point minimization.

**Raises** [`MeshError.MeshError`](../../mesh/sig/MESH_ERROR.md#exn-mesherror) with `InvalidAttribute` if [`PointToPlane`](#con-pointtoplane) is selected without target normals.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-icp.source"></a>`source` | `t` |  |
| <a name="fld-icp.target"></a>`target` | `t` |  |

---

<sub>Generated by runedoc from lib/mesh/geom/mesh\_point\_cloud\_sig.sml; do not edit.</sub>
