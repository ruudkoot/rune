# structure NagD06

[NAG Compatibility: Partial Differential Equations &amp; Mesh Generation (D03, D06)](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **NagD06**

|  |  |
| --- | --- |
| Signature | [`NAG_D06`](../sig/NAG_D06.md) |
| Status | required |
| Members | 16 |
| Tests | not listed |
| Source | [lib/compat/nag/pde/nag\_d06.sml](../../../../../lib/compat/nag/pde/nag_d06.sml) |

## Synopsis

```sml
structure NagD06 :> NAG_D06
```

NAG Mark 31.1 Chapter D06 compatibility facade delegating to [`Geom2dFemMesh`](../../../geom2d/str/Geom2dFemMesh.md).

## Members

What each means is on [`NAG_D06`](../sig/NAG_D06.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| val | [`d06aa`](../sig/NAG_D06.md#val-d06aa) | `{holes : {x : real, y : real} vector, pointMarkers : int vector, points : {x : real, y : real} vector, segmentMarkers : int vector, segments : (int * int) vector} -> {boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector}` |
| val | [`d06ab`](../sig/NAG_D06.md#val-d06ab) | `{allowBoundarySplit : bool, maxArea : real option, maxTriangles : int, maxVertices : int, minAngleDeg : real, sizing : ({x : real, y : real} -> real) option} -> {holes : {x : real, y : real} vector, pointMarkers : int vector, points : {x : real, y : real} vector, segmentMarkers : int vector, segments : (int * int) vector} -> {boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector}` |
| val | [`d06ac`](../sig/NAG_D06.md#val-d06ac) | `{maxTriangles : int, maxVertices : int, minQualityRatio : real, sizing : {x : real, y : real} -> real, smoothIterations : int} -> {holes : {x : real, y : real} vector, pointMarkers : int vector, points : {x : real, y : real} vector, segmentMarkers : int vector, segments : (int * int) vector} -> {boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector}` |
| val | [`d06ba`](../sig/NAG_D06.md#val-d06ba) | `{exterior : Geom2dFemMesh.curve_boundary, exteriorMarker : int, holeMarkers : int list, holes : Geom2dFemMesh.curve_boundary list, maxEdgeLength : real option, maxVertices : int, minEdgeLength : real option, sizing : {x : real, y : real} -> real} -> {holes : {x : real, y : real} vector, pointMarkers : int vector, points : {x : real, y : real} vector, segmentMarkers : int vector, segments : (int * int) vector}` |
| val | [`d06ca`](../sig/NAG_D06.md#val-d06ca) | `{freezeBoundary : bool, iterations : int, method : Geom2dFemMesh.smooth_method, relaxation : real} -> {boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector} -> {boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector}` |
| val | [`d06cb`](../sig/NAG_D06.md#val-d06cb) | `Geom2dFemMesh.fem_element_order -> {boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector} -> {colInd : int vector, nnz : int, numNodes : int, rowPtr : int vector}` |
| val | [`d06da`](../sig/NAG_D06.md#val-d06da) | `{a : real, b : real, c : real, d : real, e : real, f : real} -> {boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector} -> {boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector}` |
| val | [`d06db`](../sig/NAG_D06.md#val-d06db) | `{tolerance : real} -> {boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector} * {boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector} -> {boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector}` |
| val | [`nag_mesh2d_bound`](../sig/NAG_D06.md#val-nag_mesh2d_bound) | `{exterior : Geom2dFemMesh.curve_boundary, exteriorMarker : int, holeMarkers : int list, holes : Geom2dFemMesh.curve_boundary list, maxEdgeLength : real option, maxVertices : int, minEdgeLength : real option, sizing : {x : real, y : real} -> real} -> {holes : {x : real, y : real} vector, pointMarkers : int vector, points : {x : real, y : real} vector, segmentMarkers : int vector, segments : (int * int) vector}` |
| val | [`nag_mesh2d_delaunay`](../sig/NAG_D06.md#val-nag_mesh2d_delaunay) | `{allowBoundarySplit : bool, maxArea : real option, maxTriangles : int, maxVertices : int, minAngleDeg : real, sizing : ({x : real, y : real} -> real) option} -> {holes : {x : real, y : real} vector, pointMarkers : int vector, points : {x : real, y : real} vector, segmentMarkers : int vector, segments : (int * int) vector} -> {boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector}` |
| val | [`nag_mesh2d_front`](../sig/NAG_D06.md#val-nag_mesh2d_front) | `{maxTriangles : int, maxVertices : int, minQualityRatio : real, sizing : {x : real, y : real} -> real, smoothIterations : int} -> {holes : {x : real, y : real} vector, pointMarkers : int vector, points : {x : real, y : real} vector, segmentMarkers : int vector, segments : (int * int) vector} -> {boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector}` |
| val | [`nag_mesh2d_inc`](../sig/NAG_D06.md#val-nag_mesh2d_inc) | `{holes : {x : real, y : real} vector, pointMarkers : int vector, points : {x : real, y : real} vector, segmentMarkers : int vector, segments : (int * int) vector} -> {boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector}` |
| val | [`nag_mesh2d_join`](../sig/NAG_D06.md#val-nag_mesh2d_join) | `{tolerance : real} -> {boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector} * {boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector} -> {boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector}` |
| val | [`nag_mesh2d_smooth`](../sig/NAG_D06.md#val-nag_mesh2d_smooth) | `{freezeBoundary : bool, iterations : int, method : Geom2dFemMesh.smooth_method, relaxation : real} -> {boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector} -> {boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector}` |
| val | [`nag_mesh2d_sparsity`](../sig/NAG_D06.md#val-nag_mesh2d_sparsity) | `Geom2dFemMesh.fem_element_order -> {boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector} -> {colInd : int vector, nnz : int, numNodes : int, rowPtr : int vector}` |
| val | [`nag_mesh2d_trans`](../sig/NAG_D06.md#val-nag_mesh2d_trans) | `{a : real, b : real, c : real, d : real, e : real, f : real} -> {boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector} -> {boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector}` |

---

<sub>Generated by runedoc from lib/compat/nag/pde/nag\_d06.sml; do not edit.</sub>
