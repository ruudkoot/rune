# signature MESH_TET_QUALITY

[3D Geometry Processing, Parameterization, and Point Clouds](../README.md) &rsaquo; Graphics &rsaquo; **MESH_TET_QUALITY**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/mesh/geom/mesh\_tet\_quality\_sig.sml](../../../../lib/mesh/geom/mesh_tet_quality_sig.sml) |

## Synopsis

```sml
signature MESH_TET_QUALITY
structure MeshTetQuality :> MESH_TET_QUALITY
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MeshTetQuality`](../str/MeshTetQuality.md) |  | [lib/mesh/geom/mesh\_tet\_quality.sml](../../../../lib/mesh/geom/mesh_tet_quality.sml) |

3D tetrahedral mesh quality metrics, sliver detection, inversion-free
interior vertex smoothing, and Chew/Si-style 3D Delaunay circumcenter
Steiner refinement over [`MeshHull.tet_mesh`](../../mesh/sig/MESH_HULL.md#type-tet_mesh).

**Equivalents** NAG Mark 31.1 `D06`; TetGen `tetrahedralize`.

## Contents

[Types](#types) &middot;
[Defaults and quality inspection](#defaults-and-quality-inspection) &middot;
[3D smoothing and Chew/Si Delaunay refinement](#3d-smoothing-and-chewsi-delaunay-refinement)

## Interface

<pre>
signature MESH_TET_QUALITY =
sig
  type <a href="#type-tet_metrics">tet_metrics</a> = {
    <a href="#fld-tet_metrics.volume">volume</a> : real,
    <a href="#fld-tet_metrics.circumradius">circumradius</a> : real,
    <a href="#fld-tet_metrics.inradius">inradius</a> : real,
    <a href="#fld-tet_metrics.minedgelength">minEdgeLength</a> : real,
    <a href="#fld-tet_metrics.maxedgelength">maxEdgeLength</a> : real,
    <a href="#fld-tet_metrics.radiusedgeratio">radiusEdgeRatio</a> : real,
    <a href="#fld-tet_metrics.aspectratio">aspectRatio</a> : real,
    <a href="#fld-tet_metrics.mindihedraldeg">minDihedralDeg</a> : real,
    <a href="#fld-tet_metrics.maxdihedraldeg">maxDihedralDeg</a> : real,
    <a href="#fld-tet_metrics.issliver">isSliver</a> : bool
  }
  type <a href="#type-quality_report">quality_report</a> = {
    <a href="#fld-quality_report.numvertices">numVertices</a> : int,
    <a href="#fld-quality_report.numtetrahedra">numTetrahedra</a> : int,
    <a href="#fld-quality_report.numboundarytriangles">numBoundaryTriangles</a> : int,
    <a href="#fld-quality_report.totalvolume">totalVolume</a> : real,
    <a href="#fld-quality_report.minvolume">minVolume</a> : real,
    <a href="#fld-quality_report.maxvolume">maxVolume</a> : real,
    <a href="#fld-quality_report.minradiusedgeratio">minRadiusEdgeRatio</a> : real,
    <a href="#fld-quality_report.maxradiusedgeratio">maxRadiusEdgeRatio</a> : real,
    <a href="#fld-quality_report.meanradiusedgeratio">meanRadiusEdgeRatio</a> : real,
    <a href="#fld-quality_report.minaspectratio">minAspectRatio</a> : real,
    <a href="#fld-quality_report.maxaspectratio">maxAspectRatio</a> : real,
    <a href="#fld-quality_report.mindihedraldeg">minDihedralDeg</a> : real,
    <a href="#fld-quality_report.maxdihedraldeg">maxDihedralDeg</a> : real,
    <a href="#fld-quality_report.invertedcount">invertedCount</a> : int,
    <a href="#fld-quality_report.slivercount">sliverCount</a> : int,
    <a href="#fld-quality_report.sliverindices">sliverIndices</a> : int vector,
    <a href="#fld-quality_report.allpositiveorientation">allPositiveOrientation</a> : bool,
    <a href="#fld-quality_report.isdelaunay">isDelaunay</a> : bool
  }
  datatype <a href="#type-smooth_mode">smooth_mode</a> =
      <a href="#con-laplacian">Laplacian</a>
    | <a href="#con-smartlaplacian">SmartLaplacian</a>
    | <a href="#con-sliveropt">SliverOpt</a>
  type <a href="#type-smooth_options">smooth_options</a> = {
    <a href="#fld-smooth_options.mode">mode</a> : smooth_mode,
    <a href="#fld-smooth_options.iterations">iterations</a> : int,
    <a href="#fld-smooth_options.relaxation">relaxation</a> : real,
    <a href="#fld-smooth_options.freezeboundary">freezeBoundary</a> : bool
  }
  type <a href="#type-refine3d_options">refine3d_options</a> = {
    <a href="#fld-refine3d_options.maxradiusedgeratio">maxRadiusEdgeRatio</a> : real,
    <a href="#fld-refine3d_options.maxvolume">maxVolume</a> : real option,
    <a href="#fld-refine3d_options.maxedgelength">maxEdgeLength</a> : real option,
    <a href="#fld-refine3d_options.mindihedraldeg">minDihedralDeg</a> : real option,
    <a href="#fld-refine3d_options.maxvertices">maxVertices</a> : int,
    <a href="#fld-refine3d_options.maxtetrahedra">maxTetrahedra</a> : int,
    <a href="#fld-refine3d_options.smoothiterations">smoothIterations</a> : int
  }
  val <a href="#val-defaultsmoothoptions">defaultSmoothOptions</a> : smooth_options
  val <a href="#val-defaultrefine3doptions">defaultRefine3dOptions</a> : refine3d_options
  val <a href="#val-tetmetrics">tetMetrics</a> : {<a href="#fld-tetmetrics.sliverdihedraldeg">sliverDihedralDeg</a> : real} -&gt; (Geom3d.point3 * Geom3d.point3 * Geom3d.point3 * Geom3d.point3) -&gt; tet_metrics
  val <a href="#val-meshquality">meshQuality</a> : {<a href="#fld-meshquality.sliverdihedraldeg">sliverDihedralDeg</a> : real, <a href="#fld-meshquality.checkdelaunay">checkDelaunay</a> : bool} -&gt; MeshHull.tet_mesh -&gt; quality_report
  val <a href="#val-detectslivers">detectSlivers</a> : {<a href="#fld-detectslivers.mindihedraldeg">minDihedralDeg</a> : real, <a href="#fld-detectslivers.maxdihedraldeg">maxDihedralDeg</a> : real} -&gt; MeshHull.tet_mesh -&gt; int vector
  val <a href="#val-smoothtetmesh">smoothTetMesh</a> : smooth_options -&gt; MeshHull.tet_mesh -&gt; MeshHull.tet_mesh
  val <a href="#val-refinedelaunay3d">refineDelaunay3d</a> : refine3d_options -&gt; MeshHull.tet_mesh -&gt; MeshHull.tet_mesh
end
</pre>

## Types

### <a name="type-tet_metrics"></a>`tet_metrics`

```sml
type tet_metrics = {
  volume : real,
  circumradius : real,
  inradius : real,
  minEdgeLength : real,
  maxEdgeLength : real,
  radiusEdgeRatio : real,
  aspectRatio : real,
  minDihedralDeg : real,
  maxDihedralDeg : real,
  isSliver : bool
}
```

Geometric quality metrics for a single 3D tetrahedron.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tet_metrics.volume"></a>`volume` | `real` |  |
| <a name="fld-tet_metrics.circumradius"></a>`circumradius` | `real` |  |
| <a name="fld-tet_metrics.inradius"></a>`inradius` | `real` |  |
| <a name="fld-tet_metrics.minedgelength"></a>`minEdgeLength` | `real` |  |
| <a name="fld-tet_metrics.maxedgelength"></a>`maxEdgeLength` | `real` |  |
| <a name="fld-tet_metrics.radiusedgeratio"></a>`radiusEdgeRatio` | `real` |  |
| <a name="fld-tet_metrics.aspectratio"></a>`aspectRatio` | `real` |  |
| <a name="fld-tet_metrics.mindihedraldeg"></a>`minDihedralDeg` | `real` |  |
| <a name="fld-tet_metrics.maxdihedraldeg"></a>`maxDihedralDeg` | `real` |  |
| <a name="fld-tet_metrics.issliver"></a>`isSliver` | `bool` |  |

### <a name="type-quality_report"></a>`quality_report`

```sml
type quality_report = {
  numVertices : int,
  numTetrahedra : int,
  numBoundaryTriangles : int,
  totalVolume : real,
  minVolume : real,
  maxVolume : real,
  minRadiusEdgeRatio : real,
  maxRadiusEdgeRatio : real,
  meanRadiusEdgeRatio : real,
  minAspectRatio : real,
  maxAspectRatio : real,
  minDihedralDeg : real,
  maxDihedralDeg : real,
  invertedCount : int,
  sliverCount : int,
  sliverIndices : int vector,
  allPositiveOrientation : bool,
  isDelaunay : bool
}
```

Aggregate quality, orientation, sliver, and Delaunay report for a [`MeshHull.tet_mesh`](../../mesh/sig/MESH_HULL.md#type-tet_mesh).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quality_report.numvertices"></a>`numVertices` | `int` |  |
| <a name="fld-quality_report.numtetrahedra"></a>`numTetrahedra` | `int` |  |
| <a name="fld-quality_report.numboundarytriangles"></a>`numBoundaryTriangles` | `int` |  |
| <a name="fld-quality_report.totalvolume"></a>`totalVolume` | `real` |  |
| <a name="fld-quality_report.minvolume"></a>`minVolume` | `real` |  |
| <a name="fld-quality_report.maxvolume"></a>`maxVolume` | `real` |  |
| <a name="fld-quality_report.minradiusedgeratio"></a>`minRadiusEdgeRatio` | `real` |  |
| <a name="fld-quality_report.maxradiusedgeratio"></a>`maxRadiusEdgeRatio` | `real` |  |
| <a name="fld-quality_report.meanradiusedgeratio"></a>`meanRadiusEdgeRatio` | `real` |  |
| <a name="fld-quality_report.minaspectratio"></a>`minAspectRatio` | `real` |  |
| <a name="fld-quality_report.maxaspectratio"></a>`maxAspectRatio` | `real` |  |
| <a name="fld-quality_report.mindihedraldeg"></a>`minDihedralDeg` | `real` |  |
| <a name="fld-quality_report.maxdihedraldeg"></a>`maxDihedralDeg` | `real` |  |
| <a name="fld-quality_report.invertedcount"></a>`invertedCount` | `int` |  |
| <a name="fld-quality_report.slivercount"></a>`sliverCount` | `int` |  |
| <a name="fld-quality_report.sliverindices"></a>`sliverIndices` | `int vector` |  |
| <a name="fld-quality_report.allpositiveorientation"></a>`allPositiveOrientation` | `bool` |  |
| <a name="fld-quality_report.isdelaunay"></a>`isDelaunay` | `bool` |  |

### <a name="type-smooth_mode"></a>`smooth_mode`

```sml
datatype smooth_mode =
    Laplacian
  | SmartLaplacian
  | SliverOpt
```

Interior vertex smoothing algorithm for 3D tetrahedral meshes.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-laplacian"></a>`Laplacian` |  | Uniform 1-ring neighbor averaging with positive-volume backtracking guard. |
| <a name="con-smartlaplacian"></a>`SmartLaplacian` |  | Neighbor averaging accepting moves only when local worst dihedral angle improves. |
| <a name="con-sliveropt"></a>`SliverOpt` |  | Local direct-search optimization maximizing the minimum dihedral angle in each vertex star. |

### <a name="type-smooth_options"></a>`smooth_options`

```sml
type smooth_options = {
  mode : smooth_mode,
  iterations : int,
  relaxation : real,
  freezeBoundary : bool
}
```

Configuration for inversion-free 3D interior vertex smoothing.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-smooth_options.mode"></a>`mode` | `smooth_mode` |  |
| <a name="fld-smooth_options.iterations"></a>`iterations` | `int` |  |
| <a name="fld-smooth_options.relaxation"></a>`relaxation` | `real` |  |
| <a name="fld-smooth_options.freezeboundary"></a>`freezeBoundary` | `bool` |  |

### <a name="type-refine3d_options"></a>`refine3d_options`

```sml
type refine3d_options = {
  maxRadiusEdgeRatio : real,
  maxVolume : real option,
  maxEdgeLength : real option,
  minDihedralDeg : real option,
  maxVertices : int,
  maxTetrahedra : int,
  smoothIterations : int
}
```

Configuration for Chew/Si-style 3D Delaunay circumcenter Steiner refinement.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-refine3d_options.maxradiusedgeratio"></a>`maxRadiusEdgeRatio` | `real` |  |
| <a name="fld-refine3d_options.maxvolume"></a>`maxVolume` | `real option` |  |
| <a name="fld-refine3d_options.maxedgelength"></a>`maxEdgeLength` | `real option` |  |
| <a name="fld-refine3d_options.mindihedraldeg"></a>`minDihedralDeg` | `real option` |  |
| <a name="fld-refine3d_options.maxvertices"></a>`maxVertices` | `int` |  |
| <a name="fld-refine3d_options.maxtetrahedra"></a>`maxTetrahedra` | `int` |  |
| <a name="fld-refine3d_options.smoothiterations"></a>`smoothIterations` | `int` |  |

## Defaults and quality inspection

### <a name="val-defaultsmoothoptions"></a>`defaultSmoothOptions`

```sml
val defaultSmoothOptions : smooth_options
```

Default 3D smart-Laplacian smoothing options freezing boundary vertices.

### <a name="val-defaultrefine3doptions"></a>`defaultRefine3dOptions`

```sml
val defaultRefine3dOptions : refine3d_options
```

Default Chew/Si 3D Delaunay refinement options (`maxRadiusEdgeRatio = 2.0`).

### <a name="val-tetmetrics"></a>`tetMetrics`

```sml
val tetMetrics : {sliverDihedralDeg : real} -> (Geom3d.point3 * Geom3d.point3 * Geom3d.point3 * Geom3d.point3) -> tet_metrics
```

`tetMetrics {sliverDihedralDeg} (a, b, c, d)` computes volume, circumradius, radius-edge ratio, dihedral angles, and sliver status.

**Raises** [`MeshError.Error`](../../mesh/sig/MESH_ERROR.md#exn-error) with [`MeshError.Degenerate`](../../mesh/sig/MESH_ERROR.md#con-degenerate) if coordinates or `sliverDihedralDeg` are non-finite or `sliverDihedralDeg` is outside `[0.0, 70.0]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tetmetrics.sliverdihedraldeg"></a>`sliverDihedralDeg` | `real` |  |

### <a name="val-meshquality"></a>`meshQuality`

```sml
val meshQuality : {sliverDihedralDeg : real, checkDelaunay : bool} -> MeshHull.tet_mesh -> quality_report
```

`meshQuality {sliverDihedralDeg, checkDelaunay} mesh` computes aggregate 3D tetrahedral quality metrics for `mesh`.

Evaluates exact [`Geom3d.orient3d`](../../geom3d/sig/GEOM3D.md#val-orient3d) positivity on every tetrahedron, detects slivers
below `sliverDihedralDeg` (or above `180 - sliverDihedralDeg`), and optionally
verifies the exact [`Geom3d.insphere`](../../geom3d/sig/GEOM3D.md#val-insphere) empty-circumsphere condition when `checkDelaunay`
is `true`.

**Raises** [`MeshError.Error`](../../mesh/sig/MESH_ERROR.md#exn-error) with [`MeshError.Degenerate`](../../mesh/sig/MESH_ERROR.md#con-degenerate) or [`MeshError.InvalidIndex`](../../mesh/sig/MESH_ERROR.md#con-invalidindex).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-meshquality.sliverdihedraldeg"></a>`sliverDihedralDeg` | `real` |  |
| <a name="fld-meshquality.checkdelaunay"></a>`checkDelaunay` | `bool` |  |

### <a name="val-detectslivers"></a>`detectSlivers`

```sml
val detectSlivers : {minDihedralDeg : real, maxDihedralDeg : real} -> MeshHull.tet_mesh -> int vector
```

`detectSlivers {minDihedralDeg, maxDihedralDeg} mesh` returns indices of all degenerate or sliver tetrahedra in `mesh`.

**Raises** [`MeshError.Error`](../../mesh/sig/MESH_ERROR.md#exn-error) with [`MeshError.Degenerate`](../../mesh/sig/MESH_ERROR.md#con-degenerate) or [`MeshError.InvalidIndex`](../../mesh/sig/MESH_ERROR.md#con-invalidindex).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-detectslivers.mindihedraldeg"></a>`minDihedralDeg` | `real` |  |
| <a name="fld-detectslivers.maxdihedraldeg"></a>`maxDihedralDeg` | `real` |  |

## 3D smoothing and Chew/Si Delaunay refinement

### <a name="val-smoothtetmesh"></a>`smoothTetMesh`

```sml
val smoothTetMesh : smooth_options -> MeshHull.tet_mesh -> MeshHull.tet_mesh
```

`smoothTetMesh opts mesh` smooths interior vertices of `mesh` while guaranteeing zero inverted tetrahedra.

Verifies strict `Geom3d.orient3d > 0.0` for every incident tetrahedron via
backtracking line search and preserves boundary vertices when `freezeBoundary` is `true`.

**Raises** [`MeshError.Error`](../../mesh/sig/MESH_ERROR.md#exn-error) with [`MeshError.Degenerate`](../../mesh/sig/MESH_ERROR.md#con-degenerate) or [`MeshError.InvalidIndex`](../../mesh/sig/MESH_ERROR.md#con-invalidindex).

### <a name="val-refinedelaunay3d"></a>`refineDelaunay3d`

```sml
val refineDelaunay3d : refine3d_options -> MeshHull.tet_mesh -> MeshHull.tet_mesh
```

`refineDelaunay3d opts mesh` refines `mesh` via Chew/Si-style 3D Delaunay circumcenter Steiner insertion.

Splits encroached boundary edges and faces and inserts circumcenters of high
radius-edge or oversized tetrahedra over [`MeshHull.delaunay3d`](../../mesh/sig/MESH_HULL.md#val-delaunay3d) until targets hold,
followed by optional sliver-optimizing smoothing when `smoothIterations > 0`.

**Raises** [`MeshError.Error`](../../mesh/sig/MESH_ERROR.md#exn-error) with [`MeshError.Degenerate`](../../mesh/sig/MESH_ERROR.md#con-degenerate), [`MeshError.InvalidIndex`](../../mesh/sig/MESH_ERROR.md#con-invalidindex), or [`MeshError.LimitExceeded`](../../mesh/sig/MESH_ERROR.md#con-limitexceeded).

---

<sub>Generated by runedoc from lib/mesh/geom/mesh\_tet\_quality\_sig.sml; do not edit.</sub>
