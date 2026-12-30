# structure Nag.D06

[NAG Mark 31.1 Compatibility Facade](../README.md) &rsaquo; [Structures](../structures.md) &rsaquo; **Nag.D06**

|  |  |
| --- | --- |
| Signatures | none: [`NAG`](../sig/NAG.md) specifies it inside [`Nag`](../str/Nag.md) |
| Status | required |
| Members | 16 |
| Tests | not listed |
| Source | [lib/compat/nag/nag.sml](../../../../../lib/compat/nag/nag.sml) |

## Members

The types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| val | `d06aa` | `{holes : {x : real, y : real} vector, pointMarkers : int vector, points : {x : real, y : real} vector, segmentMarkers : int vector, segments : (int * int) vector} -> {boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector}` |
| val | `d06ab` | `{allowBoundarySplit : bool, maxArea : real option, maxTriangles : int, maxVertices : int, minAngleDeg : real, sizing : ({x : real, y : real} -> real) option} -> {holes : {x : real, y : real} vector, pointMarkers : int vector, points : {x : real, y : real} vector, segmentMarkers : int vector, segments : (int * int) vector} -> {boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector}` |
| val | `d06ac` | `{maxTriangles : int, maxVertices : int, minQualityRatio : real, sizing : {x : real, y : real} -> real, smoothIterations : int} -> {holes : {x : real, y : real} vector, pointMarkers : int vector, points : {x : real, y : real} vector, segmentMarkers : int vector, segments : (int * int) vector} -> {boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector}` |
| val | `d06ba` | `{exterior : Geom2dFemMesh.curve_boundary, exteriorMarker : int, holeMarkers : int list, holes : Geom2dFemMesh.curve_boundary list, maxEdgeLength : real option, maxVertices : int, minEdgeLength : real option, sizing : {x : real, y : real} -> real} -> {holes : {x : real, y : real} vector, pointMarkers : int vector, points : {x : real, y : real} vector, segmentMarkers : int vector, segments : (int * int) vector}` |
| val | `d06ca` | `{freezeBoundary : bool, iterations : int, method : Geom2dFemMesh.smooth_method, relaxation : real} -> {boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector} -> {boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector}` |
| val | `d06cb` | `Geom2dFemMesh.fem_element_order -> {boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector} -> {colInd : int vector, nnz : int, numNodes : int, rowPtr : int vector}` |
| val | `d06da` | `{a : real, b : real, c : real, d : real, e : real, f : real} -> {boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector} -> {boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector}` |
| val | `d06db` | `{tolerance : real} -> {boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector} * {boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector} -> {boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector}` |
| val | `nag_mesh2d_bound` | `{exterior : Geom2dFemMesh.curve_boundary, exteriorMarker : int, holeMarkers : int list, holes : Geom2dFemMesh.curve_boundary list, maxEdgeLength : real option, maxVertices : int, minEdgeLength : real option, sizing : {x : real, y : real} -> real} -> {holes : {x : real, y : real} vector, pointMarkers : int vector, points : {x : real, y : real} vector, segmentMarkers : int vector, segments : (int * int) vector}` |
| val | `nag_mesh2d_delaunay` | `{allowBoundarySplit : bool, maxArea : real option, maxTriangles : int, maxVertices : int, minAngleDeg : real, sizing : ({x : real, y : real} -> real) option} -> {holes : {x : real, y : real} vector, pointMarkers : int vector, points : {x : real, y : real} vector, segmentMarkers : int vector, segments : (int * int) vector} -> {boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector}` |
| val | `nag_mesh2d_front` | `{maxTriangles : int, maxVertices : int, minQualityRatio : real, sizing : {x : real, y : real} -> real, smoothIterations : int} -> {holes : {x : real, y : real} vector, pointMarkers : int vector, points : {x : real, y : real} vector, segmentMarkers : int vector, segments : (int * int) vector} -> {boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector}` |
| val | `nag_mesh2d_inc` | `{holes : {x : real, y : real} vector, pointMarkers : int vector, points : {x : real, y : real} vector, segmentMarkers : int vector, segments : (int * int) vector} -> {boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector}` |
| val | `nag_mesh2d_join` | `{tolerance : real} -> {boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector} * {boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector} -> {boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector}` |
| val | `nag_mesh2d_smooth` | `{freezeBoundary : bool, iterations : int, method : Geom2dFemMesh.smooth_method, relaxation : real} -> {boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector} -> {boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector}` |
| val | `nag_mesh2d_sparsity` | `Geom2dFemMesh.fem_element_order -> {boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector} -> {colInd : int vector, nnz : int, numNodes : int, rowPtr : int vector}` |
| val | `nag_mesh2d_trans` | `{a : real, b : real, c : real, d : real, e : real, f : real} -> {boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector} -> {boundaryEdges : (int * int * int) vector, pointMarkers : int vector, points : {x : real, y : real} vector, triangles : (int * int * int) vector}` |

---

<sub>Generated by runedoc from lib/compat/nag/nag.sml; do not edit.</sub>
