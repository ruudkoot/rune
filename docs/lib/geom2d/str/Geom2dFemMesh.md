# structure Geom2dFemMesh

[2D geometry](../README.md) &rsaquo; Graphics &rsaquo; [Structures](../structures.md) &rsaquo; **Geom2dFemMesh**

|  |  |
| --- | --- |
| Signature | [`GEOM2D_FEM_MESH`](../sig/GEOM2D_FEM_MESH.md) |
| Status | required |
| Members | 31 |
| Tests | not listed |
| Source | [lib/geom2d/geom2d\_fem\_mesh.sml](../../../../lib/geom2d/geom2d_fem_mesh.sml) |

## Synopsis

```sml
structure Geom2dFemMesh :> GEOM2D_FEM_MESH
```

## Members

What each means is on [`GEOM2D_FEM_MESH`](../sig/GEOM2D_FEM_MESH.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`adapt_options`](../sig/GEOM2D_FEM_MESH.md#type-adapt_options) | `{allowBoundarySplit : bool, iterations : int, maxEdgeMetricLen : real, maxTriangles : int, maxVertices : int, metric : metric_fn, minEdgeMetricLen : real}` |
| type | [`advancing_front_options`](../sig/GEOM2D_FEM_MESH.md#type-advancing_front_options) | `{maxTriangles : int, maxVertices : int, minQualityRatio : real, sizing : sizing_fn, smoothIterations : int}` |
| type | [`boundary_config`](../sig/GEOM2D_FEM_MESH.md#type-boundary_config) | `{exterior : curve_boundary, exteriorMarker : int, holeMarkers : int list, holes : curve_boundary list, maxEdgeLength : real option, maxVertices : int, minEdgeLength : real option, sizing : sizing_fn}` |
| datatype | [`curve_boundary`](../sig/GEOM2D_FEM_MESH.md#type-curve_boundary) | `PolyLoop` &#124; `SegmentLoop` &#124; `ParametricLoop` |
| datatype | [`fem_element_order`](../sig/GEOM2D_FEM_MESH.md#type-fem_element_order) | `P1` &#124; `P2` |
| type | [`fem_mesh`](../sig/GEOM2D_FEM_MESH.md#type-fem_mesh) | `{boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector}` |
| type | [`metric2`](../sig/GEOM2D_FEM_MESH.md#type-metric2) | `{m11 : real, m12 : real, m22 : real}` |
| type | [`metric_fn`](../sig/GEOM2D_FEM_MESH.md#type-metric_fn) | `{x : real, y : real} -> metric2` |
| type | [`pslg`](../sig/GEOM2D_FEM_MESH.md#type-pslg) | `{holes : {x : real, y : real} vector, pointMarkers : int vector, points : {x : real, y : real} vector, segmentMarkers : int vector, segments : (int * int) vector}` |
| type | [`quality_report`](../sig/GEOM2D_FEM_MESH.md#type-quality_report) | `{allPositiveOrientation : bool, delaunayViolations : int, eulerCharacteristic : int, invertedTriangles : int, isConstrainedDelaunay : bool, maxAngleDeg : real, maxArea : real, maxAspectRatio : real, meanQuality : real, minAngleDeg : real, minArea : real, minAspectRatio : real, numBoundaryEdges : int, numEdges : int, numTriangles : int, numVertices : int, totalArea : real}` |
| type | [`refine_options`](../sig/GEOM2D_FEM_MESH.md#type-refine_options) | `{allowBoundarySplit : bool, maxArea : real option, maxTriangles : int, maxVertices : int, minAngleDeg : real, sizing : sizing_fn option}` |
| type | [`sizing_fn`](../sig/GEOM2D_FEM_MESH.md#type-sizing_fn) | `{x : real, y : real} -> real` |
| datatype | [`smooth_method`](../sig/GEOM2D_FEM_MESH.md#type-smooth_method) | `Barycentric` &#124; `SmartLaplacian` &#124; `AngleOpt` |
| type | [`smooth_options`](../sig/GEOM2D_FEM_MESH.md#type-smooth_options) | `{freezeBoundary : bool, iterations : int, method : smooth_method, relaxation : real}` |
| type | [`sparsity_pattern`](../sig/GEOM2D_FEM_MESH.md#type-sparsity_pattern) | `{colInd : int vector, nnz : int, numNodes : int, rowPtr : int vector}` |
| val | [`adaptMetric`](../sig/GEOM2D_FEM_MESH.md#val-adaptmetric) | `adapt_options -> fem_mesh -> fem_mesh` |
| val | [`advancingFront`](../sig/GEOM2D_FEM_MESH.md#val-advancingfront) | `advancing_front_options -> pslg -> fem_mesh` |
| val | [`constrainedDelaunay`](../sig/GEOM2D_FEM_MESH.md#val-constraineddelaunay) | `pslg -> fem_mesh` |
| val | [`defaultAdaptOptions`](../sig/GEOM2D_FEM_MESH.md#val-defaultadaptoptions) | `metric_fn -> adapt_options` |
| val | [`defaultAdvancingFrontOptions`](../sig/GEOM2D_FEM_MESH.md#val-defaultadvancingfrontoptions) | `sizing_fn -> advancing_front_options` |
| val | [`defaultRefineOptions`](../sig/GEOM2D_FEM_MESH.md#val-defaultrefineoptions) | `refine_options` |
| val | [`defaultSmoothOptions`](../sig/GEOM2D_FEM_MESH.md#val-defaultsmoothoptions) | `smooth_options` |
| val | [`discretizeBoundary`](../sig/GEOM2D_FEM_MESH.md#val-discretizeboundary) | `boundary_config -> pslg` |
| val | [`femSparsityPattern`](../sig/GEOM2D_FEM_MESH.md#val-femsparsitypattern) | `fem_element_order -> fem_mesh -> sparsity_pattern` |
| val | [`joinMeshes`](../sig/GEOM2D_FEM_MESH.md#val-joinmeshes) | `{tolerance : real} -> fem_mesh * fem_mesh -> fem_mesh` |
| val | [`meshQuality`](../sig/GEOM2D_FEM_MESH.md#val-meshquality) | `fem_mesh -> quality_report` |
| val | [`pslgFromPolygon`](../sig/GEOM2D_FEM_MESH.md#val-pslgfrompolygon) | `{exterior : {x : real, y : real} vector, holes : {x : real, y : real} vector vector} -> pslg` |
| val | [`refineExistingRuppert`](../sig/GEOM2D_FEM_MESH.md#val-refineexistingruppert) | `refine_options -> fem_mesh -> fem_mesh` |
| val | [`refineRuppert`](../sig/GEOM2D_FEM_MESH.md#val-refineruppert) | `refine_options -> pslg -> fem_mesh` |
| val | [`smoothMesh`](../sig/GEOM2D_FEM_MESH.md#val-smoothmesh) | `smooth_options -> fem_mesh -> fem_mesh` |
| val | [`transformMesh`](../sig/GEOM2D_FEM_MESH.md#val-transformmesh) | `{a : real, b : real, c : real, d : real, e : real, f : real} -> fem_mesh -> fem_mesh` |

---

<sub>Generated by runedoc from lib/geom2d/geom2d\_fem\_mesh.sml; do not edit.</sub>
