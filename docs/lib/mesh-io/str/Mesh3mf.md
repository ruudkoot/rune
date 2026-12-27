# structure Mesh3mf

[3D Asset and Mesh I/O](../README.md) &rsaquo; Graphics &rsaquo; [Structures](../structures.md) &rsaquo; **Mesh3mf**

|  |  |
| --- | --- |
| Signature | [`MESH_3MF`](../sig/MESH_3MF.md) |
| Status | required |
| Members | 13 |
| Tests | not listed |
| Source | [lib/mesh/io/mesh\_3mf.sml](../../../../lib/mesh/io/mesh_3mf.sml) |

## Synopsis

```sml
structure Mesh3mf :> MESH_3MF
```

## Members

What each means is on [`MESH_3MF`](../sig/MESH_3MF.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`model_3mf`](../sig/MESH_3MF.md#type-model_3mf) | `{images : Image.t option vector, metadata : (string * string) list, scene : {animations : {channels : {interp : MeshScene.anim_interp, path : MeshScene.anim_path, targetNode : int, times : RealVector.vector, values : RealVector.vector} vector, name : string option} vector, cameras : MeshScene.scene_camera vector, images : {mimeType : string option, name : string option, uri : string option} vector, lights : MeshScene.punctual_light vector, materials : {alphaMode : MeshScene.alpha_mode, baseColorFactor : real * real * real * real, baseColorTexture : {scale : real, texCoord : int, textureIndex : int, transform : {offset : real * real, rotationRad : real, scale : real * real, texCoord : int option} option} option, clearcoatFactor : real, clearcoatRoughnessFactor : real, doubleSided : bool, emissiveFactor : real * real * real, emissiveStrength : real, emissiveTexture : {scale : real, texCoord : int, textureIndex : int, transform : {offset : real * real, rotationRad : real, scale : real * real, texCoord : int option} option} option, ior : real, metallicFactor : real, metallicRoughnessTexture : {scale : real, texCoord : int, textureIndex : int, transform : {offset : real * real, rotationRad : real, scale : real * real, texCoord : int option} option} option, name : string option, normalTexture : {scale : real, texCoord : int, textureIndex : int, transform : {offset : real * real, rotationRad : real, scale : real * real, texCoord : int option} option} option, occlusionTexture : {scale : real, texCoord : int, textureIndex : int, transform : {offset : real * real, rotationRad : real, scale : real * real, texCoord : int option} option} option, roughnessFactor : real, sheenColorFactor : real * real * real, sheenRoughnessFactor : real, specularColorFactor : real * real * real, specularFactor : real, transmissionFactor : real, unlit : bool} vector, meshes : Mesh.t vector, name : string option, nodes : {cameraIndex : int option, children : int vector, instanceTransforms : Geom3d.mat4 vector option, lightIndex : int option, meshIndex : int option, morphWeights : real vector option, name : string option, skinIndex : int option, transform : MeshScene.node_transform} vector, roots : int vector, samplers : {magFilter : MeshScene.filter_mode option, minFilter : MeshScene.filter_mode option, wrapS : MeshScene.wrap_mode, wrapT : MeshScene.wrap_mode} vector, skins : {inverseBindMatrices : Geom3d.mat4 vector, joints : int vector, name : string option, skeletonRoot : int option} vector, textures : {imageIndex : int, name : string option, samplerIndex : int option} vector}, unit : unit_3mf}` |
| type | [`read_options`](../sig/MESH_3MF.md#type-read_options) | `{limits : {core : {maxAttributes : int, maxBuffers : int, maxBvhDepth : int, maxCsgTriangles : int, maxMorphTargets : int, maxOctreeDepth : int, maxPolygonArity : int, maxPolygons : int, maxSceneDepth : int, maxSceneNodes : int, maxTriangles : int, maxVertices : int, maxVoxelCells : int}, maxBufferBytes : IntInf.int, maxDecompressedBytes : IntInf.int, maxDracoSymbols : int, maxTextureBytes : IntInf.int, maxZipEntries : int}, loadTextures : bool, scaleToMeters : bool}` |
| datatype | [`unit_3mf`](../sig/MESH_3MF.md#type-unit_3mf) | `Micron` &#124; `Millimeter` &#124; `Centimeter` &#124; `Inch` &#124; `Foot` &#124; `Meter` |
| type | [`write_options`](../sig/MESH_3MF.md#type-write_options) | `{compressLevel : int, designer : string option, title : string option, unit : unit_3mf}` |
| val | [`decode`](../sig/MESH_3MF.md#val-decode) | `read_options -> Word8Vector.vector -> model_3mf` |
| val | [`decodeMesh`](../sig/MESH_3MF.md#val-decodemesh) | `read_options -> Word8Vector.vector -> Mesh.t` |
| val | [`defaultReadOptions`](../sig/MESH_3MF.md#val-defaultreadoptions) | `read_options` |
| val | [`defaultWriteOptions`](../sig/MESH_3MF.md#val-defaultwriteoptions) | `write_options` |
| val | [`encode`](../sig/MESH_3MF.md#val-encode) | `write_options -> model_3mf -> Word8Vector.vector` |
| val | [`encodeMesh`](../sig/MESH_3MF.md#val-encodemesh) | `write_options -> Mesh.t -> Word8Vector.vector` |
| val | [`readFile`](../sig/MESH_3MF.md#val-readfile) | `read_options -> string -> model_3mf` |
| val | [`unitToMeters`](../sig/MESH_3MF.md#val-unittometers) | `unit_3mf -> real` |
| val | [`writeFile`](../sig/MESH_3MF.md#val-writefile) | `write_options -> string -> model_3mf -> unit` |

---

<sub>Generated by runedoc from lib/mesh/io/mesh\_3mf.sml; do not edit.</sub>
