# signature GEOM2D_FEM_MESH

[2D geometry](../README.md) &rsaquo; Graphics &rsaquo; **GEOM2D_FEM_MESH**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 31 of 31 entries documented |
| Tests | not listed |
| Source | [lib/geom2d/geom2d\_fem\_mesh\_sig.sml](../../../../lib/geom2d/geom2d_fem_mesh_sig.sml) |

## Synopsis

```sml
signature GEOM2D_FEM_MESH
structure Geom2dFemMesh :> GEOM2D_FEM_MESH
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Geom2dFemMesh`](../str/Geom2dFemMesh.md) |  | [lib/geom2d/geom2d\_fem\_mesh.sml](../../../../lib/geom2d/geom2d_fem_mesh.sml) |

2D FEM-quality mesh generation, Constrained Delaunay Triangulation (CDT),
Ruppert/Chew refinement, Advancing-Front triangulation, smoothing,
Riemannian anisotropic metric adaptation, P1/P2 CSR sparsity extraction,
mesh joining/transforms, and quality inspection.

**Equivalents** NAG Mark 31.1 D06 `d06aa`, `d06ab`, `d06ac`, `d06ba`, `d06ca`,
`d06cb`, `d06db`.

## Contents

[Types](#types) &middot;
[Default configurations and PSLG helpers](#default-configurations-and-pslg-helpers) &middot;
[Boundary discretization and mesh generation](#boundary-discretization-and-mesh-generation) &middot;
[Smoothing, adaptation, sparsity, transforms, and quality](#smoothing-adaptation-sparsity-transforms-and-quality)

## Interface

<pre>
signature GEOM2D_FEM_MESH =
sig
  type <a href="#type-sizing_fn">sizing_fn</a> = Geom2d.point -&gt; real
  type <a href="#type-metric2">metric2</a> = {<a href="#fld-metric2.m11">m11</a> : real, <a href="#fld-metric2.m12">m12</a> : real, <a href="#fld-metric2.m22">m22</a> : real}
  type <a href="#type-metric_fn">metric_fn</a> = Geom2d.point -&gt; metric2
  datatype <a href="#type-curve_boundary">curve_boundary</a> =
      <a href="#con-polyloop">PolyLoop</a> of Geom2d.point vector
    | <a href="#con-segmentloop">SegmentLoop</a> of Geom2d.segment vector
    | <a href="#con-parametricloop">ParametricLoop</a> of {<a href="#fld-parametricloop.eval">eval</a> : real -&gt; Geom2d.point, <a href="#fld-parametricloop.t0">t0</a> : real, <a href="#fld-parametricloop.t1">t1</a> : real}
  type <a href="#type-boundary_config">boundary_config</a> = {
    <a href="#fld-boundary_config.exterior">exterior</a> : curve_boundary,
    <a href="#fld-boundary_config.holes">holes</a> : curve_boundary list,
    <a href="#fld-boundary_config.sizing">sizing</a> : sizing_fn,
    <a href="#fld-boundary_config.minedgelength">minEdgeLength</a> : real option,
    <a href="#fld-boundary_config.maxedgelength">maxEdgeLength</a> : real option,
    <a href="#fld-boundary_config.exteriormarker">exteriorMarker</a> : int,
    <a href="#fld-boundary_config.holemarkers">holeMarkers</a> : int list,
    <a href="#fld-boundary_config.maxvertices">maxVertices</a> : int
  }
  type <a href="#type-pslg">pslg</a> = {
    <a href="#fld-pslg.points">points</a> : Geom2d.point vector,
    <a href="#fld-pslg.segments">segments</a> : (int * int) vector,
    <a href="#fld-pslg.segmentmarkers">segmentMarkers</a> : int vector,
    <a href="#fld-pslg.pointmarkers">pointMarkers</a> : int vector,
    <a href="#fld-pslg.holes">holes</a> : Geom2d.point vector
  }
  type <a href="#type-fem_mesh">fem_mesh</a> = {
    <a href="#fld-fem_mesh.points">points</a> : Geom2d.point vector,
    <a href="#fld-fem_mesh.triangles">triangles</a> : (int * int * int) vector,
    <a href="#fld-fem_mesh.boundaryedges">boundaryEdges</a> : (int * int * int) vector,
    <a href="#fld-fem_mesh.pointmarkers">pointMarkers</a> : int vector
  }
  type <a href="#type-refine_options">refine_options</a> = {
    <a href="#fld-refine_options.minangledeg">minAngleDeg</a> : real,
    <a href="#fld-refine_options.maxarea">maxArea</a> : real option,
    <a href="#fld-refine_options.sizing">sizing</a> : sizing_fn option,
    <a href="#fld-refine_options.maxvertices">maxVertices</a> : int,
    <a href="#fld-refine_options.maxtriangles">maxTriangles</a> : int,
    <a href="#fld-refine_options.allowboundarysplit">allowBoundarySplit</a> : bool
  }
  type <a href="#type-advancing_front_options">advancing_front_options</a> = {
    <a href="#fld-advancing_front_options.sizing">sizing</a> : sizing_fn,
    <a href="#fld-advancing_front_options.maxvertices">maxVertices</a> : int,
    <a href="#fld-advancing_front_options.maxtriangles">maxTriangles</a> : int,
    <a href="#fld-advancing_front_options.smoothiterations">smoothIterations</a> : int,
    <a href="#fld-advancing_front_options.minqualityratio">minQualityRatio</a> : real
  }
  datatype <a href="#type-smooth_method">smooth_method</a> =
      <a href="#con-barycentric">Barycentric</a>
    | <a href="#con-smartlaplacian">SmartLaplacian</a>
    | <a href="#con-angleopt">AngleOpt</a>
  type <a href="#type-smooth_options">smooth_options</a> = {
    <a href="#fld-smooth_options.method">method</a> : smooth_method,
    <a href="#fld-smooth_options.iterations">iterations</a> : int,
    <a href="#fld-smooth_options.relaxation">relaxation</a> : real,
    <a href="#fld-smooth_options.freezeboundary">freezeBoundary</a> : bool
  }
  type <a href="#type-adapt_options">adapt_options</a> = {
    <a href="#fld-adapt_options.metric">metric</a> : metric_fn,
    <a href="#fld-adapt_options.iterations">iterations</a> : int,
    <a href="#fld-adapt_options.minedgemetriclen">minEdgeMetricLen</a> : real,
    <a href="#fld-adapt_options.maxedgemetriclen">maxEdgeMetricLen</a> : real,
    <a href="#fld-adapt_options.maxvertices">maxVertices</a> : int,
    <a href="#fld-adapt_options.maxtriangles">maxTriangles</a> : int,
    <a href="#fld-adapt_options.allowboundarysplit">allowBoundarySplit</a> : bool
  }
  datatype <a href="#type-fem_element_order">fem_element_order</a> =
      <a href="#con-p1">P1</a>
    | <a href="#con-p2">P2</a>
  type <a href="#type-sparsity_pattern">sparsity_pattern</a> = {
    <a href="#fld-sparsity_pattern.numnodes">numNodes</a> : int,
    <a href="#fld-sparsity_pattern.rowptr">rowPtr</a> : int vector,
    <a href="#fld-sparsity_pattern.colind">colInd</a> : int vector,
    <a href="#fld-sparsity_pattern.nnz">nnz</a> : int
  }
  type <a href="#type-quality_report">quality_report</a> = {
    <a href="#fld-quality_report.numvertices">numVertices</a> : int,
    <a href="#fld-quality_report.numedges">numEdges</a> : int,
    <a href="#fld-quality_report.numtriangles">numTriangles</a> : int,
    <a href="#fld-quality_report.numboundaryedges">numBoundaryEdges</a> : int,
    <a href="#fld-quality_report.eulercharacteristic">eulerCharacteristic</a> : int,
    <a href="#fld-quality_report.totalarea">totalArea</a> : real,
    <a href="#fld-quality_report.minarea">minArea</a> : real,
    <a href="#fld-quality_report.maxarea">maxArea</a> : real,
    <a href="#fld-quality_report.minangledeg">minAngleDeg</a> : real,
    <a href="#fld-quality_report.maxangledeg">maxAngleDeg</a> : real,
    <a href="#fld-quality_report.minaspectratio">minAspectRatio</a> : real,
    <a href="#fld-quality_report.maxaspectratio">maxAspectRatio</a> : real,
    <a href="#fld-quality_report.meanquality">meanQuality</a> : real,
    <a href="#fld-quality_report.invertedtriangles">invertedTriangles</a> : int,
    <a href="#fld-quality_report.delaunayviolations">delaunayViolations</a> : int,
    <a href="#fld-quality_report.allpositiveorientation">allPositiveOrientation</a> : bool,
    <a href="#fld-quality_report.isconstraineddelaunay">isConstrainedDelaunay</a> : bool
  }
  val <a href="#val-defaultrefineoptions">defaultRefineOptions</a> : refine_options
  val <a href="#val-defaultadvancingfrontoptions">defaultAdvancingFrontOptions</a> : sizing_fn -&gt; advancing_front_options
  val <a href="#val-defaultsmoothoptions">defaultSmoothOptions</a> : smooth_options
  val <a href="#val-defaultadaptoptions">defaultAdaptOptions</a> : metric_fn -&gt; adapt_options
  val <a href="#val-pslgfrompolygon">pslgFromPolygon</a> : Geom2dMesh.polygon_with_holes -&gt; pslg
  val <a href="#val-discretizeboundary">discretizeBoundary</a> : boundary_config -&gt; pslg
  val <a href="#val-constraineddelaunay">constrainedDelaunay</a> : pslg -&gt; fem_mesh
  val <a href="#val-refineruppert">refineRuppert</a> : refine_options -&gt; pslg -&gt; fem_mesh
  val <a href="#val-refineexistingruppert">refineExistingRuppert</a> : refine_options -&gt; fem_mesh -&gt; fem_mesh
  val <a href="#val-advancingfront">advancingFront</a> : advancing_front_options -&gt; pslg -&gt; fem_mesh
  val <a href="#val-smoothmesh">smoothMesh</a> : smooth_options -&gt; fem_mesh -&gt; fem_mesh
  val <a href="#val-adaptmetric">adaptMetric</a> : adapt_options -&gt; fem_mesh -&gt; fem_mesh
  val <a href="#val-femsparsitypattern">femSparsityPattern</a> : fem_element_order -&gt; fem_mesh -&gt; sparsity_pattern
  val <a href="#val-joinmeshes">joinMeshes</a> : {<a href="#fld-joinmeshes.tolerance">tolerance</a> : real} -&gt; fem_mesh * fem_mesh -&gt; fem_mesh
  val <a href="#val-transformmesh">transformMesh</a> : Geom2d.matrix -&gt; fem_mesh -&gt; fem_mesh
  val <a href="#val-meshquality">meshQuality</a> : fem_mesh -&gt; quality_report
end
</pre>

## Types

### <a name="type-sizing_fn"></a>`sizing_fn`

```sml
type sizing_fn = Geom2d.point -> real
```

Spatially varying target edge length function `h(x, y) > 0`.

### <a name="type-metric2"></a>`metric2`

```sml
type metric2 = {m11 : real, m12 : real, m22 : real}
```

Symmetric positive-definite 2x2 Riemannian metric tensor `[[m11, m12], [m12, m22]]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-metric2.m11"></a>`m11` | `real` |  |
| <a name="fld-metric2.m12"></a>`m12` | `real` |  |
| <a name="fld-metric2.m22"></a>`m22` | `real` |  |

### <a name="type-metric_fn"></a>`metric_fn`

```sml
type metric_fn = Geom2d.point -> metric2
```

Spatially varying 2x2 Riemannian metric tensor field `M(x, y)`.

### <a name="type-curve_boundary"></a>`curve_boundary`

```sml
datatype curve_boundary =
    PolyLoop of Geom2d.point vector
  | SegmentLoop of Geom2d.segment vector
  | ParametricLoop of {eval : real -> Geom2d.point, t0 : real, t1 : real}
```

Closed 2D domain boundary loop described by polygon vertices, path segments, or a parametric curve.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-polyloop"></a>`PolyLoop` | `Geom2d.point vector` | Closed piecewise-linear polygon vertices. |
| <a name="con-segmentloop"></a>`SegmentLoop` | `Geom2d.segment vector` | Closed loop of connected [`Geom2d.segment`](../sig/GEOM2D.md#type-segment) curves. |
| <a name="con-parametricloop"></a>`ParametricLoop` | `{eval : real -> Geom2d.point, t0 : real, t1 : real}` | Closed parametric curve on `[t0, t1]`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-parametricloop.eval"></a>`eval` | `real -> Geom2d.point` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-parametricloop.t0"></a>`t0` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-parametricloop.t1"></a>`t1` | `real` |  |

### <a name="type-boundary_config"></a>`boundary_config`

```sml
type boundary_config = {
  exterior : curve_boundary,
  holes : curve_boundary list,
  sizing : sizing_fn,
  minEdgeLength : real option,
  maxEdgeLength : real option,
  exteriorMarker : int,
  holeMarkers : int list,
  maxVertices : int
}
```

Configuration for adaptive boundary discretization (`d06ba`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-boundary_config.exterior"></a>`exterior` | `curve_boundary` |  |
| <a name="fld-boundary_config.holes"></a>`holes` | `curve_boundary list` |  |
| <a name="fld-boundary_config.sizing"></a>`sizing` | `sizing_fn` |  |
| <a name="fld-boundary_config.minedgelength"></a>`minEdgeLength` | `real option` |  |
| <a name="fld-boundary_config.maxedgelength"></a>`maxEdgeLength` | `real option` |  |
| <a name="fld-boundary_config.exteriormarker"></a>`exteriorMarker` | `int` |  |
| <a name="fld-boundary_config.holemarkers"></a>`holeMarkers` | `int list` |  |
| <a name="fld-boundary_config.maxvertices"></a>`maxVertices` | `int` |  |

### <a name="type-pslg"></a>`pslg`

```sml
type pslg = {
  points : Geom2d.point vector,
  segments : (int * int) vector,
  segmentMarkers : int vector,
  pointMarkers : int vector,
  holes : Geom2d.point vector
}
```

Planar Straight-Line Graph (PSLG) with vertices, constrained segments, markers, and hole seeds.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pslg.points"></a>`points` | `Geom2d.point vector` |  |
| <a name="fld-pslg.segments"></a>`segments` | `(int * int) vector` |  |
| <a name="fld-pslg.segmentmarkers"></a>`segmentMarkers` | `int vector` |  |
| <a name="fld-pslg.pointmarkers"></a>`pointMarkers` | `int vector` |  |
| <a name="fld-pslg.holes"></a>`holes` | `Geom2d.point vector` |  |

### <a name="type-fem_mesh"></a>`fem_mesh`

```sml
type fem_mesh = {
  points : Geom2d.point vector,
  triangles : (int * int * int) vector,
  boundaryEdges : (int * int * int) vector,
  pointMarkers : int vector
}
```

2D FEM triangular mesh with CCW triangles, directed boundary edges, and per-vertex markers.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fem_mesh.points"></a>`points` | `Geom2d.point vector` |  |
| <a name="fld-fem_mesh.triangles"></a>`triangles` | `(int * int * int) vector` |  |
| <a name="fld-fem_mesh.boundaryedges"></a>`boundaryEdges` | `(int * int * int) vector` |  |
| <a name="fld-fem_mesh.pointmarkers"></a>`pointMarkers` | `int vector` |  |

### <a name="type-refine_options"></a>`refine_options`

```sml
type refine_options = {
  minAngleDeg : real,
  maxArea : real option,
  sizing : sizing_fn option,
  maxVertices : int,
  maxTriangles : int,
  allowBoundarySplit : bool
}
```

Configuration for Ruppert/Chew 2D Constrained Delaunay quality refinement (`d06ab`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-refine_options.minangledeg"></a>`minAngleDeg` | `real` |  |
| <a name="fld-refine_options.maxarea"></a>`maxArea` | `real option` |  |
| <a name="fld-refine_options.sizing"></a>`sizing` | `sizing_fn option` |  |
| <a name="fld-refine_options.maxvertices"></a>`maxVertices` | `int` |  |
| <a name="fld-refine_options.maxtriangles"></a>`maxTriangles` | `int` |  |
| <a name="fld-refine_options.allowboundarysplit"></a>`allowBoundarySplit` | `bool` |  |

### <a name="type-advancing_front_options"></a>`advancing_front_options`

```sml
type advancing_front_options = {
  sizing : sizing_fn,
  maxVertices : int,
  maxTriangles : int,
  smoothIterations : int,
  minQualityRatio : real
}
```

Configuration for Advancing-Front 2D triangular mesh generation (`d06ac`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-advancing_front_options.sizing"></a>`sizing` | `sizing_fn` |  |
| <a name="fld-advancing_front_options.maxvertices"></a>`maxVertices` | `int` |  |
| <a name="fld-advancing_front_options.maxtriangles"></a>`maxTriangles` | `int` |  |
| <a name="fld-advancing_front_options.smoothiterations"></a>`smoothIterations` | `int` |  |
| <a name="fld-advancing_front_options.minqualityratio"></a>`minQualityRatio` | `real` |  |

### <a name="type-smooth_method"></a>`smooth_method`

```sml
datatype smooth_method =
    Barycentric
  | SmartLaplacian
  | AngleOpt
```

Interior vertex smoothing algorithm for 2D triangular meshes (`d06ca`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-barycentric"></a>`Barycentric` |  | Uniform umbrella averaging with positive-orientation backtracking guard. |
| <a name="con-smartlaplacian"></a>`SmartLaplacian` |  | Area-weighted Laplacian accepting moves only when local min-angle does not degrade. |
| <a name="con-angleopt"></a>`AngleOpt` |  | Local direct-search optimization maximizing the minimum incident triangle angle. |

### <a name="type-smooth_options"></a>`smooth_options`

```sml
type smooth_options = {
  method : smooth_method,
  iterations : int,
  relaxation : real,
  freezeBoundary : bool
}
```

Configuration for inversion-free 2D interior vertex smoothing (`d06ca`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-smooth_options.method"></a>`method` | `smooth_method` |  |
| <a name="fld-smooth_options.iterations"></a>`iterations` | `int` |  |
| <a name="fld-smooth_options.relaxation"></a>`relaxation` | `real` |  |
| <a name="fld-smooth_options.freezeboundary"></a>`freezeBoundary` | `bool` |  |

### <a name="type-adapt_options"></a>`adapt_options`

```sml
type adapt_options = {
  metric : metric_fn,
  iterations : int,
  minEdgeMetricLen : real,
  maxEdgeMetricLen : real,
  maxVertices : int,
  maxTriangles : int,
  allowBoundarySplit : bool
}
```

Configuration for Riemannian anisotropic metric-tensor 2D mesh adaptation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-adapt_options.metric"></a>`metric` | `metric_fn` |  |
| <a name="fld-adapt_options.iterations"></a>`iterations` | `int` |  |
| <a name="fld-adapt_options.minedgemetriclen"></a>`minEdgeMetricLen` | `real` |  |
| <a name="fld-adapt_options.maxedgemetriclen"></a>`maxEdgeMetricLen` | `real` |  |
| <a name="fld-adapt_options.maxvertices"></a>`maxVertices` | `int` |  |
| <a name="fld-adapt_options.maxtriangles"></a>`maxTriangles` | `int` |  |
| <a name="fld-adapt_options.allowboundarysplit"></a>`allowBoundarySplit` | `bool` |  |

### <a name="type-fem_element_order"></a>`fem_element_order`

```sml
datatype fem_element_order =
    P1
  | P2
```

Lagrange finite-element polynomial order for CSR sparsity extraction (`d06cb`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-p1"></a>`P1` |  | Linear 3-node Lagrange triangles with 1 node per mesh vertex. |
| <a name="con-p2"></a>`P2` |  | Quadratic 6-node Lagrange triangles with 1 node per vertex and per unique mesh edge. |

### <a name="type-sparsity_pattern"></a>`sparsity_pattern`

```sml
type sparsity_pattern = {
  numNodes : int,
  rowPtr : int vector,
  colInd : int vector,
  nnz : int
}
```

Symmetric Compressed Sparse Row (CSR) node-to-node sparsity pattern (`d06cb`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sparsity_pattern.numnodes"></a>`numNodes` | `int` |  |
| <a name="fld-sparsity_pattern.rowptr"></a>`rowPtr` | `int vector` |  |
| <a name="fld-sparsity_pattern.colind"></a>`colInd` | `int vector` |  |
| <a name="fld-sparsity_pattern.nnz"></a>`nnz` | `int` |  |

### <a name="type-quality_report"></a>`quality_report`

```sml
type quality_report = {
  numVertices : int,
  numEdges : int,
  numTriangles : int,
  numBoundaryEdges : int,
  eulerCharacteristic : int,
  totalArea : real,
  minArea : real,
  maxArea : real,
  minAngleDeg : real,
  maxAngleDeg : real,
  minAspectRatio : real,
  maxAspectRatio : real,
  meanQuality : real,
  invertedTriangles : int,
  delaunayViolations : int,
  allPositiveOrientation : bool,
  isConstrainedDelaunay : bool
}
```

Topological, geometric, and Constrained Delaunay quality report for a 2D [`fem_mesh`](#type-fem_mesh).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quality_report.numvertices"></a>`numVertices` | `int` |  |
| <a name="fld-quality_report.numedges"></a>`numEdges` | `int` |  |
| <a name="fld-quality_report.numtriangles"></a>`numTriangles` | `int` |  |
| <a name="fld-quality_report.numboundaryedges"></a>`numBoundaryEdges` | `int` |  |
| <a name="fld-quality_report.eulercharacteristic"></a>`eulerCharacteristic` | `int` |  |
| <a name="fld-quality_report.totalarea"></a>`totalArea` | `real` |  |
| <a name="fld-quality_report.minarea"></a>`minArea` | `real` |  |
| <a name="fld-quality_report.maxarea"></a>`maxArea` | `real` |  |
| <a name="fld-quality_report.minangledeg"></a>`minAngleDeg` | `real` |  |
| <a name="fld-quality_report.maxangledeg"></a>`maxAngleDeg` | `real` |  |
| <a name="fld-quality_report.minaspectratio"></a>`minAspectRatio` | `real` |  |
| <a name="fld-quality_report.maxaspectratio"></a>`maxAspectRatio` | `real` |  |
| <a name="fld-quality_report.meanquality"></a>`meanQuality` | `real` |  |
| <a name="fld-quality_report.invertedtriangles"></a>`invertedTriangles` | `int` |  |
| <a name="fld-quality_report.delaunayviolations"></a>`delaunayViolations` | `int` |  |
| <a name="fld-quality_report.allpositiveorientation"></a>`allPositiveOrientation` | `bool` |  |
| <a name="fld-quality_report.isconstraineddelaunay"></a>`isConstrainedDelaunay` | `bool` |  |

## Default configurations and PSLG helpers

### <a name="val-defaultrefineoptions"></a>`defaultRefineOptions`

```sml
val defaultRefineOptions : refine_options
```

Default Ruppert/Chew refinement options targeting 28-degree minimum angles.

### <a name="val-defaultadvancingfrontoptions"></a>`defaultAdvancingFrontOptions`

```sml
val defaultAdvancingFrontOptions : sizing_fn -> advancing_front_options
```

`defaultAdvancingFrontOptions sizing` returns Advancing-Front options using sizing function `sizing`.

### <a name="val-defaultsmoothoptions"></a>`defaultSmoothOptions`

```sml
val defaultSmoothOptions : smooth_options
```

Default inversion-free smart-Laplacian smoothing options.

### <a name="val-defaultadaptoptions"></a>`defaultAdaptOptions`

```sml
val defaultAdaptOptions : metric_fn -> adapt_options
```

`defaultAdaptOptions metric` returns anisotropic metric adaptation options using tensor field `metric`.

### <a name="val-pslgfrompolygon"></a>`pslgFromPolygon`

```sml
val pslgFromPolygon : Geom2dMesh.polygon_with_holes -> pslg
```

`pslgFromPolygon poly` builds a validated, properly oriented [`pslg`](#type-pslg) from `poly`.

Orients the exterior ring counter-clockwise, each hole ring clockwise, computes an
interior seed point per hole, and rejects self-intersecting boundaries.

**Raises** [`Geom2dError.Error`](../sig/GEOM2D_ERROR.md#exn-error) with [`Geom2dError.NonFiniteInput`](../sig/GEOM2D_ERROR.md#con-nonfiniteinput), [`Geom2dError.DegenerateGeometry`](../sig/GEOM2D_ERROR.md#con-degenerategeometry), or [`Geom2dError.NonSimplePolygon`](../sig/GEOM2D_ERROR.md#con-nonsimplepolygon).

## Boundary discretization and mesh generation

### <a name="val-discretizeboundary"></a>`discretizeBoundary`

```sml
val discretizeBoundary : boundary_config -> pslg
```

`discretizeBoundary cfg` samples exterior and hole boundary curves under `cfg` into a validated [`pslg`](#type-pslg).

Integrates `1 / h(x, y)` along piecewise-linear, [`Geom2d.segment`](../sig/GEOM2D.md#type-segment), or parametric
loops, normalizes exterior CCW and hole CW orientations, and computes exact hole
seed points.

**Raises** [`Geom2dError.Error`](../sig/GEOM2D_ERROR.md#exn-error) with [`Geom2dError.InvalidInput`](../sig/GEOM2D_ERROR.md#con-invalidinput), [`Geom2dError.NonFiniteInput`](../sig/GEOM2D_ERROR.md#con-nonfiniteinput), [`Geom2dError.DegenerateGeometry`](../sig/GEOM2D_ERROR.md#con-degenerategeometry), [`Geom2dError.NonSimplePolygon`](../sig/GEOM2D_ERROR.md#con-nonsimplepolygon), or [`Geom2dError.LimitExceeded`](../sig/GEOM2D_ERROR.md#con-limitexceeded).

**Equivalents** NAG Mark 31.1 `d06ba`.

### <a name="val-constraineddelaunay"></a>`constrainedDelaunay`

```sml
val constrainedDelaunay : pslg -> fem_mesh
```

`constrainedDelaunay pslg` computes the exact 2D Constrained Delaunay Triangulation of `pslg`.

Recovers every constrained segment via exact [`Geom2dMesh.orient2d`](../sig/GEOM2D_MESH.md#val-orient2d)/[`Geom2dMesh.incircle`](../sig/GEOM2D_MESH.md#val-incircle)
cavity re-triangulation, classifies interior vs exterior and hole regions by flood
fill and exact parity, and rejects self-intersecting boundaries.

**Raises** [`Geom2dError.Error`](../sig/GEOM2D_ERROR.md#exn-error) with [`Geom2dError.InvalidInput`](../sig/GEOM2D_ERROR.md#con-invalidinput), [`Geom2dError.NonFiniteInput`](../sig/GEOM2D_ERROR.md#con-nonfiniteinput), [`Geom2dError.DegenerateGeometry`](../sig/GEOM2D_ERROR.md#con-degenerategeometry), or [`Geom2dError.NonSimplePolygon`](../sig/GEOM2D_ERROR.md#con-nonsimplepolygon).

**Equivalents** NAG Mark 31.1 `d06aa`, `d06ab`.

### <a name="val-refineruppert"></a>`refineRuppert`

```sml
val refineRuppert : refine_options -> pslg -> fem_mesh
```

`refineRuppert opts pslg` generates a quality-refined 2D CDT of `pslg` via Ruppert/Chew refinement.

Splits encroached constrained subsegments and inserts circumcenters of skinny or
oversized triangles until minimum angle, `maxArea`, and `sizing` targets hold
within `maxVertices` and `maxTriangles`. Caps effective minimum angle at 33
degrees and rejects thresholds above 34 degrees.

**Raises** [`Geom2dError.Error`](../sig/GEOM2D_ERROR.md#exn-error) with [`Geom2dError.InvalidInput`](../sig/GEOM2D_ERROR.md#con-invalidinput), [`Geom2dError.NonFiniteInput`](../sig/GEOM2D_ERROR.md#con-nonfiniteinput), [`Geom2dError.DegenerateGeometry`](../sig/GEOM2D_ERROR.md#con-degenerategeometry), [`Geom2dError.NonSimplePolygon`](../sig/GEOM2D_ERROR.md#con-nonsimplepolygon), or [`Geom2dError.LimitExceeded`](../sig/GEOM2D_ERROR.md#con-limitexceeded).

**Equivalents** NAG Mark 31.1 `d06ab`.

### <a name="val-refineexistingruppert"></a>`refineExistingRuppert`

```sml
val refineExistingRuppert : refine_options -> fem_mesh -> fem_mesh
```

`refineExistingRuppert opts mesh` refines an existing 2D [`fem_mesh`](#type-fem_mesh) via Ruppert/Chew refinement.

Preserves existing interior vertices and boundary markers while splitting encroached
boundary subsegments and skinny or oversized triangles.

**Raises** [`Geom2dError.Error`](../sig/GEOM2D_ERROR.md#exn-error) with [`Geom2dError.InvalidInput`](../sig/GEOM2D_ERROR.md#con-invalidinput), [`Geom2dError.NonFiniteInput`](../sig/GEOM2D_ERROR.md#con-nonfiniteinput), [`Geom2dError.DegenerateGeometry`](../sig/GEOM2D_ERROR.md#con-degenerategeometry), [`Geom2dError.NonSimplePolygon`](../sig/GEOM2D_ERROR.md#con-nonsimplepolygon), or [`Geom2dError.LimitExceeded`](../sig/GEOM2D_ERROR.md#con-limitexceeded).

**Equivalents** NAG Mark 31.1 `d06ab`.

### <a name="val-advancingfront"></a>`advancingFront`

```sml
val advancingFront : advancing_front_options -> pslg -> fem_mesh
```

`advancingFront opts pslg` generates a 2D triangular mesh of `pslg` by the Advancing-Front method.

Advances the shortest active front edge via ideal equilateral candidate placement,
exact non-intersection and angular-sector checks, front merging, and optional
inversion-free post-smoothing.

**Raises** [`Geom2dError.Error`](../sig/GEOM2D_ERROR.md#exn-error) with [`Geom2dError.InvalidInput`](../sig/GEOM2D_ERROR.md#con-invalidinput), [`Geom2dError.NonFiniteInput`](../sig/GEOM2D_ERROR.md#con-nonfiniteinput), [`Geom2dError.DegenerateGeometry`](../sig/GEOM2D_ERROR.md#con-degenerategeometry), [`Geom2dError.NonSimplePolygon`](../sig/GEOM2D_ERROR.md#con-nonsimplepolygon), or [`Geom2dError.LimitExceeded`](../sig/GEOM2D_ERROR.md#con-limitexceeded).

**Equivalents** NAG Mark 31.1 `d06ac`.

## Smoothing, adaptation, sparsity, transforms, and quality

### <a name="val-smoothmesh"></a>`smoothMesh`

```sml
val smoothMesh : smooth_options -> fem_mesh -> fem_mesh
```

`smoothMesh opts mesh` smooths interior vertices of `mesh` while guaranteeing zero inverted triangles.

Supports [`Barycentric`](#con-barycentric), [`SmartLaplacian`](#con-smartlaplacian), and [`AngleOpt`](#con-angleopt) smoothing with exact
[`Geom2dMesh.orient2d`](../sig/GEOM2D_MESH.md#val-orient2d) backtracking guards on every vertex move.

**Raises** [`Geom2dError.Error`](../sig/GEOM2D_ERROR.md#exn-error) with [`Geom2dError.InvalidInput`](../sig/GEOM2D_ERROR.md#con-invalidinput), [`Geom2dError.NonFiniteInput`](../sig/GEOM2D_ERROR.md#con-nonfiniteinput), or [`Geom2dError.DegenerateGeometry`](../sig/GEOM2D_ERROR.md#con-degenerategeometry).

**Equivalents** NAG Mark 31.1 `d06ca`.

### <a name="val-adaptmetric"></a>`adaptMetric`

```sml
val adaptMetric : adapt_options -> fem_mesh -> fem_mesh
```

`adaptMetric opts mesh` adapts `mesh` to a Riemannian anisotropic metric tensor field.

Applies iterative metric-driven edge splits, topology-preserving edge collapses,
anisotropic quality edge flips, and inversion-free metric vertex smoothing.

**Raises** [`Geom2dError.Error`](../sig/GEOM2D_ERROR.md#exn-error) with [`Geom2dError.InvalidInput`](../sig/GEOM2D_ERROR.md#con-invalidinput), [`Geom2dError.NonFiniteInput`](../sig/GEOM2D_ERROR.md#con-nonfiniteinput), [`Geom2dError.DegenerateGeometry`](../sig/GEOM2D_ERROR.md#con-degenerategeometry), or [`Geom2dError.LimitExceeded`](../sig/GEOM2D_ERROR.md#con-limitexceeded).

### <a name="val-femsparsitypattern"></a>`femSparsityPattern`

```sml
val femSparsityPattern : fem_element_order -> fem_mesh -> sparsity_pattern
```

`femSparsityPattern order mesh` builds the exact symmetric CSR node-to-node sparsity pattern of `mesh`.

Produces strictly sorted column indices per row for [`P1`](#con-p1) (vertex DOFs) or [`P2`](#con-p2)
(vertex plus edge-midpoint DOFs) Lagrange finite elements.

**Raises** [`Geom2dError.Error`](../sig/GEOM2D_ERROR.md#exn-error) with [`Geom2dError.InvalidInput`](../sig/GEOM2D_ERROR.md#con-invalidinput) if any triangle index is out of range.

**Equivalents** NAG Mark 31.1 `d06cb`.

### <a name="val-joinmeshes"></a>`joinMeshes`

```sml
val joinMeshes : {tolerance : real} -> fem_mesh * fem_mesh -> fem_mesh
```

`joinMeshes {tolerance} (m1, m2)` welds `m1` and `m2` conformally along matching boundary vertices.

Merges vertices within `tolerance`, cancels opposite-oriented shared interface
boundary edges, updates vertex markers, and rejects non-manifold overlaps.

**Raises** [`Geom2dError.Error`](../sig/GEOM2D_ERROR.md#exn-error) with [`Geom2dError.InvalidInput`](../sig/GEOM2D_ERROR.md#con-invalidinput), [`Geom2dError.NonFiniteInput`](../sig/GEOM2D_ERROR.md#con-nonfiniteinput), [`Geom2dError.DegenerateGeometry`](../sig/GEOM2D_ERROR.md#con-degenerategeometry), or [`Geom2dError.NonSimplePolygon`](../sig/GEOM2D_ERROR.md#con-nonsimplepolygon).

**Equivalents** NAG Mark 31.1 `d06db`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-joinmeshes.tolerance"></a>`tolerance` | `real` |  |

### <a name="val-transformmesh"></a>`transformMesh`

```sml
val transformMesh : Geom2d.matrix -> fem_mesh -> fem_mesh
```

`transformMesh mat mesh` applies invertible affine transform `mat` to `mesh`.

Flips triangle and boundary-edge orientations automatically when `Geom2d.det mat < 0.0`
so positive counter-clockwise orientation is preserved.

**Raises** [`Geom2dError.Error`](../sig/GEOM2D_ERROR.md#exn-error) with [`Geom2dError.NonFiniteInput`](../sig/GEOM2D_ERROR.md#con-nonfiniteinput) or [`Geom2dError.DegenerateGeometry`](../sig/GEOM2D_ERROR.md#con-degenerategeometry).

**Equivalents** NAG Mark 31.1 `d06db`.

### <a name="val-meshquality"></a>`meshQuality`

```sml
val meshQuality : fem_mesh -> quality_report
```

`meshQuality mesh` computes angles, aspect ratios, Euler characteristic, and CDT checks for `mesh`.

Checks exact [`Geom2dMesh.orient2d`](../sig/GEOM2D_MESH.md#val-orient2d) positivity for every triangle and exact
[`Geom2dMesh.incircle`](../sig/GEOM2D_MESH.md#val-incircle) legality across every interior unconstrained edge.

**Raises** [`Geom2dError.Error`](../sig/GEOM2D_ERROR.md#exn-error) with [`Geom2dError.InvalidInput`](../sig/GEOM2D_ERROR.md#con-invalidinput) or [`Geom2dError.NonFiniteInput`](../sig/GEOM2D_ERROR.md#con-nonfiniteinput).

---

<sub>Generated by runedoc from lib/geom2d/geom2d\_fem\_mesh\_sig.sml; do not edit.</sub>
