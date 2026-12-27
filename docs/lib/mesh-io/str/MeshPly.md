# structure MeshPly

[3D Asset and Mesh I/O](../README.md) &rsaquo; Graphics &rsaquo; [Structures](../structures.md) &rsaquo; **MeshPly**

|  |  |
| --- | --- |
| Signature | [`MESH_PLY`](../sig/MESH_PLY.md) |
| Status | required |
| Members | 24 |
| Tests | not listed |
| Source | [lib/mesh/io/mesh\_ply.sml](../../../../lib/mesh/io/mesh_ply.sml) |

## Synopsis

```sml
structure MeshPly :> MESH_PLY
```

## Members

What each means is on [`MESH_PLY`](../sig/MESH_PLY.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`element_decl`](../sig/MESH_PLY.md#type-element_decl) | `{count : int, name : string, properties : property_decl list}` |
| type | [`ply_document`](../sig/MESH_PLY.md#type-ply_document) | `{elements : (string * prop_value vector vector) list, header : ply_header}` |
| datatype | [`ply_format`](../sig/MESH_PLY.md#type-ply_format) | `PlyAscii` &#124; `PlyBinaryLittle` &#124; `PlyBinaryBig` |
| type | [`ply_header`](../sig/MESH_PLY.md#type-ply_header) | `{comments : string list, elements : element_decl list, format : ply_format, objInfo : string list}` |
| datatype | [`prop_value`](../sig/MESH_PLY.md#type-prop_value) | `ValInt` &#124; `ValReal` &#124; `ValIntList` &#124; `ValRealList` |
| datatype | [`property_decl`](../sig/MESH_PLY.md#type-property_decl) | `PropScalar` &#124; `PropList` |
| type | [`read_options`](../sig/MESH_PLY.md#type-read_options) | `{limits : {core : {maxAttributes : int, maxBuffers : int, maxBvhDepth : int, maxCsgTriangles : int, maxMorphTargets : int, maxOctreeDepth : int, maxPolygonArity : int, maxPolygons : int, maxSceneDepth : int, maxSceneNodes : int, maxTriangles : int, maxVertices : int, maxVoxelCells : int}, maxBufferBytes : IntInf.int, maxDecompressedBytes : IntInf.int, maxDracoSymbols : int, maxTextureBytes : IntInf.int, maxZipEntries : int}, triangulateMode : PolyMesh.triangulate_mode}` |
| datatype | [`scalar_type`](../sig/MESH_PLY.md#type-scalar_type) | `PlyInt8` &#124; `PlyUInt8` &#124; `PlyInt16` &#124; `PlyUInt16` &#124; `PlyInt32` &#124; `PlyUInt32` &#124; `PlyFloat32` &#124; `PlyFloat64` |
| type | [`write_options`](../sig/MESH_PLY.md#type-write_options) | `{comments : string list, doublePrecision : bool, format : ply_format}` |
| val | [`decodeDocument`](../sig/MESH_PLY.md#val-decodedocument) | `{core : {maxAttributes : int, maxBuffers : int, maxBvhDepth : int, maxCsgTriangles : int, maxMorphTargets : int, maxOctreeDepth : int, maxPolygonArity : int, maxPolygons : int, maxSceneDepth : int, maxSceneNodes : int, maxTriangles : int, maxVertices : int, maxVoxelCells : int}, maxBufferBytes : IntInf.int, maxDecompressedBytes : IntInf.int, maxDracoSymbols : int, maxTextureBytes : IntInf.int, maxZipEntries : int} -> Word8Vector.vector -> ply_document` |
| val | [`decodeMesh`](../sig/MESH_PLY.md#val-decodemesh) | `read_options -> Word8Vector.vector -> Mesh.t` |
| val | [`decodePointCloud`](../sig/MESH_PLY.md#val-decodepointcloud) | `{core : {maxAttributes : int, maxBuffers : int, maxBvhDepth : int, maxCsgTriangles : int, maxMorphTargets : int, maxOctreeDepth : int, maxPolygonArity : int, maxPolygons : int, maxSceneDepth : int, maxSceneNodes : int, maxTriangles : int, maxVertices : int, maxVoxelCells : int}, maxBufferBytes : IntInf.int, maxDecompressedBytes : IntInf.int, maxDracoSymbols : int, maxTextureBytes : IntInf.int, maxZipEntries : int} -> Word8Vector.vector -> MeshPointCloud.t` |
| val | [`decodePoly`](../sig/MESH_PLY.md#val-decodepoly) | `read_options -> Word8Vector.vector -> PolyMesh.t` |
| val | [`defaultReadOptions`](../sig/MESH_PLY.md#val-defaultreadoptions) | `read_options` |
| val | [`defaultWriteOptions`](../sig/MESH_PLY.md#val-defaultwriteoptions) | `write_options` |
| val | [`encodeDocument`](../sig/MESH_PLY.md#val-encodedocument) | `ply_document -> Word8Vector.vector` |
| val | [`encodeMesh`](../sig/MESH_PLY.md#val-encodemesh) | `write_options -> Mesh.t -> Word8Vector.vector` |
| val | [`encodePointCloud`](../sig/MESH_PLY.md#val-encodepointcloud) | `write_options -> MeshPointCloud.t -> Word8Vector.vector` |
| val | [`encodePoly`](../sig/MESH_PLY.md#val-encodepoly) | `write_options -> PolyMesh.t -> Word8Vector.vector` |
| val | [`readHeader`](../sig/MESH_PLY.md#val-readheader) | `{core : {maxAttributes : int, maxBuffers : int, maxBvhDepth : int, maxCsgTriangles : int, maxMorphTargets : int, maxOctreeDepth : int, maxPolygonArity : int, maxPolygons : int, maxSceneDepth : int, maxSceneNodes : int, maxTriangles : int, maxVertices : int, maxVoxelCells : int}, maxBufferBytes : IntInf.int, maxDecompressedBytes : IntInf.int, maxDracoSymbols : int, maxTextureBytes : IntInf.int, maxZipEntries : int} -> ByteSource.source -> {dataOffset : IntInf.int, header : ply_header}` |
| val | [`readMeshFile`](../sig/MESH_PLY.md#val-readmeshfile) | `read_options -> string -> Mesh.t` |
| val | [`streamRead`](../sig/MESH_PLY.md#val-streamread) | `read_options -> ByteSource.source -> {onFace : int vector -> unit, onHeader : ply_header -> unit, onVertex : {x : real, y : real, z : real} * {dx : real, dy : real, dz : real} option * (real * real * real * real) option -> unit} -> unit` |
| val | [`streamWriteMesh`](../sig/MESH_PLY.md#val-streamwritemesh) | `write_options -> {faceCount : int, hasColors : bool, hasNormals : bool, vertexCount : int, writeFaces : (int vector -> unit) -> unit, writeVertices : ({x : real, y : real, z : real} * {dx : real, dy : real, dz : real} option * (real * real * real * real) option -> unit) -> unit} -> ByteSink.sink -> unit` |
| val | [`writeMeshFile`](../sig/MESH_PLY.md#val-writemeshfile) | `write_options -> string -> Mesh.t -> unit` |

---

<sub>Generated by runedoc from lib/mesh/io/mesh\_ply.sml; do not edit.</sub>
