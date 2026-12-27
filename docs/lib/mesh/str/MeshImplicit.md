# structure MeshImplicit

[3D Meshes and Geometry Processing](../README.md) &rsaquo; Graphics &rsaquo; [Structures](../structures.md) &rsaquo; **MeshImplicit**

|  |  |
| --- | --- |
| Signature | [`MESH_IMPLICIT`](../sig/MESH_IMPLICIT.md) |
| Status | required |
| Members | 23 |
| Tests | not listed |
| Source | [lib/mesh/mesh\_implicit.sml](../../../../lib/mesh/mesh_implicit.sml) |

## Synopsis

```sml
structure MeshImplicit :> MESH_IMPLICIT
```

## Members

What each means is on [`MESH_IMPLICIT`](../sig/MESH_IMPLICIT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`affine_sdf_grid`](../sig/MESH_IMPLICIT.md#type-affine_sdf_grid) | `{axes : {dx : real, dy : real, dz : real} * {dx : real, dy : real, dz : real} * {dx : real, dy : real, dz : real}, counts : int * int * int, limits : {maxAttributes : int, maxBuffers : int, maxBvhDepth : int, maxCsgTriangles : int, maxMorphTargets : int, maxOctreeDepth : int, maxPolygonArity : int, maxPolygons : int, maxSceneDepth : int, maxSceneNodes : int, maxTriangles : int, maxVertices : int, maxVoxelCells : int}, origin : {dx : real, dy : real, dz : real}, values : RealVector.vector}` |
| type | [`sdf_grid`](../sig/MESH_IMPLICIT.md#type-sdf_grid) | `{bounds : {maxX : real, maxY : real, maxZ : real, minX : real, minY : real, minZ : real}, nx : int, ny : int, nz : int, values : RealVector.vector}` |
| type | [`voxel_grid`](../sig/MESH_IMPLICIT.md#type-voxel_grid) | `{bounds : {maxX : real, maxY : real, maxZ : real, minX : real, minY : real, minZ : real}, nx : int, ny : int, nz : int, occupied : Word8Vector.vector}` |
| val | [`dualContouring`](../sig/MESH_IMPLICIT.md#val-dualcontouring) | `{bounds : {maxX : real, maxY : real, maxZ : real, minX : real, minY : real, minZ : real}, evalNormal : {x : real, y : real, z : real} -> {dx : real, dy : real, dz : real}, evalValue : {x : real, y : real, z : real} -> real, isoLevel : real, limits : {maxAttributes : int, maxBuffers : int, maxBvhDepth : int, maxCsgTriangles : int, maxMorphTargets : int, maxOctreeDepth : int, maxPolygonArity : int, maxPolygons : int, maxSceneDepth : int, maxSceneNodes : int, maxTriangles : int, maxVertices : int, maxVoxelCells : int}, nx : int, ny : int, nz : int, svdThreshold : real} -> Mesh.t` |
| val | [`dualContouringGrid`](../sig/MESH_IMPLICIT.md#val-dualcontouringgrid) | `{isoLevel : real, svdThreshold : real} -> sdf_grid -> Mesh.t` |
| val | [`evalGrid`](../sig/MESH_IMPLICIT.md#val-evalgrid) | `sdf_grid * {x : real, y : real, z : real} -> real` |
| val | [`gradGrid`](../sig/MESH_IMPLICIT.md#val-gradgrid) | `sdf_grid * {x : real, y : real, z : real} -> {dx : real, dy : real, dz : real}` |
| val | [`marchingCubes`](../sig/MESH_IMPLICIT.md#val-marchingcubes) | `{isoLevel : real} -> sdf_grid -> Mesh.t` |
| val | [`marchingCubesAffine`](../sig/MESH_IMPLICIT.md#val-marchingcubesaffine) | `{isoLevel : real} -> affine_sdf_grid -> Mesh.t` |
| val | [`meshToSdf`](../sig/MESH_IMPLICIT.md#val-meshtosdf) | `{bounds : {maxX : real, maxY : real, maxZ : real, minX : real, minY : real, minZ : real} option, limits : {maxAttributes : int, maxBuffers : int, maxBvhDepth : int, maxCsgTriangles : int, maxMorphTargets : int, maxOctreeDepth : int, maxPolygonArity : int, maxPolygons : int, maxSceneDepth : int, maxSceneNodes : int, maxTriangles : int, maxVertices : int, maxVoxelCells : int}, padding : real, resolution : int} -> MeshBvh.t -> sdf_grid` |
| val | [`sampleSdf`](../sig/MESH_IMPLICIT.md#val-samplesdf) | `{bounds : {maxX : real, maxY : real, maxZ : real, minX : real, minY : real, minZ : real}, limits : {maxAttributes : int, maxBuffers : int, maxBvhDepth : int, maxCsgTriangles : int, maxMorphTargets : int, maxOctreeDepth : int, maxPolygonArity : int, maxPolygons : int, maxSceneDepth : int, maxSceneNodes : int, maxTriangles : int, maxVertices : int, maxVoxelCells : int}, nx : int, ny : int, nz : int} -> ({x : real, y : real, z : real} -> real) -> sdf_grid` |
| val | [`sdfBox`](../sig/MESH_IMPLICIT.md#val-sdfbox) | `{center : {x : real, y : real, z : real}, halfExtents : {dx : real, dy : real, dz : real}} -> {x : real, y : real, z : real} -> real` |
| val | [`sdfCapsule`](../sig/MESH_IMPLICIT.md#val-sdfcapsule) | `{a : {x : real, y : real, z : real}, b : {x : real, y : real, z : real}, radius : real} -> {x : real, y : real, z : real} -> real` |
| val | [`sdfDiff`](../sig/MESH_IMPLICIT.md#val-sdfdiff) | `({x : real, y : real, z : real} -> real) * ({x : real, y : real, z : real} -> real) -> {x : real, y : real, z : real} -> real` |
| val | [`sdfIntersect`](../sig/MESH_IMPLICIT.md#val-sdfintersect) | `({x : real, y : real, z : real} -> real) * ({x : real, y : real, z : real} -> real) -> {x : real, y : real, z : real} -> real` |
| val | [`sdfSmoothDiff`](../sig/MESH_IMPLICIT.md#val-sdfsmoothdiff) | `real -> ({x : real, y : real, z : real} -> real) * ({x : real, y : real, z : real} -> real) -> {x : real, y : real, z : real} -> real` |
| val | [`sdfSmoothIntersect`](../sig/MESH_IMPLICIT.md#val-sdfsmoothintersect) | `real -> ({x : real, y : real, z : real} -> real) * ({x : real, y : real, z : real} -> real) -> {x : real, y : real, z : real} -> real` |
| val | [`sdfSmoothUnion`](../sig/MESH_IMPLICIT.md#val-sdfsmoothunion) | `real -> ({x : real, y : real, z : real} -> real) * ({x : real, y : real, z : real} -> real) -> {x : real, y : real, z : real} -> real` |
| val | [`sdfSphere`](../sig/MESH_IMPLICIT.md#val-sdfsphere) | `{center : {x : real, y : real, z : real}, radius : real} -> {x : real, y : real, z : real} -> real` |
| val | [`sdfTorus`](../sig/MESH_IMPLICIT.md#val-sdftorus) | `{center : {x : real, y : real, z : real}, majorRadius : real, minorRadius : real} -> {x : real, y : real, z : real} -> real` |
| val | [`sdfUnion`](../sig/MESH_IMPLICIT.md#val-sdfunion) | `({x : real, y : real, z : real} -> real) * ({x : real, y : real, z : real} -> real) -> {x : real, y : real, z : real} -> real` |
| val | [`voxelGridToMesh`](../sig/MESH_IMPLICIT.md#val-voxelgridtomesh) | `voxel_grid -> Mesh.t` |
| val | [`voxelize`](../sig/MESH_IMPLICIT.md#val-voxelize) | `{limits : {maxAttributes : int, maxBuffers : int, maxBvhDepth : int, maxCsgTriangles : int, maxMorphTargets : int, maxOctreeDepth : int, maxPolygonArity : int, maxPolygons : int, maxSceneDepth : int, maxSceneNodes : int, maxTriangles : int, maxVertices : int, maxVoxelCells : int}, resolution : int, solid : bool} -> Mesh.t -> voxel_grid` |

---

<sub>Generated by runedoc from lib/mesh/mesh\_implicit.sml; do not edit.</sub>
