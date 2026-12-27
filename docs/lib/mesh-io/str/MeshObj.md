# structure MeshObj

[3D Asset and Mesh I/O](../README.md) &rsaquo; Graphics &rsaquo; [Structures](../structures.md) &rsaquo; **MeshObj**

|  |  |
| --- | --- |
| Signature | [`MESH_OBJ`](../sig/MESH_OBJ.md) |
| Status | required |
| Members | 18 |
| Tests | not listed |
| Source | [lib/mesh/io/mesh\_obj.sml](../../../../lib/mesh/io/mesh_obj.sml) |

## Synopsis

```sml
structure MeshObj :> MESH_OBJ
```

## Members

What each means is on [`MESH_OBJ`](../sig/MESH_OBJ.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`loaded_obj`](../sig/MESH_OBJ.md#type-loaded_obj) | `{images : Image.t option vector, materials : mtl_material list, scene : {animations : {channels : {interp : MeshScene.anim_interp, path : MeshScene.anim_path, targetNode : int, times : RealVector.vector, values : RealVector.vector} vector, name : string option} vector, cameras : MeshScene.scene_camera vector, images : {mimeType : string option, name : string option, uri : string option} vector, lights : MeshScene.punctual_light vector, materials : {alphaMode : MeshScene.alpha_mode, baseColorFactor : real * real * real * real, baseColorTexture : {scale : real, texCoord : int, textureIndex : int, transform : {offset : real * real, rotationRad : real, scale : real * real, texCoord : int option} option} option, clearcoatFactor : real, clearcoatRoughnessFactor : real, doubleSided : bool, emissiveFactor : real * real * real, emissiveStrength : real, emissiveTexture : {scale : real, texCoord : int, textureIndex : int, transform : {offset : real * real, rotationRad : real, scale : real * real, texCoord : int option} option} option, ior : real, metallicFactor : real, metallicRoughnessTexture : {scale : real, texCoord : int, textureIndex : int, transform : {offset : real * real, rotationRad : real, scale : real * real, texCoord : int option} option} option, name : string option, normalTexture : {scale : real, texCoord : int, textureIndex : int, transform : {offset : real * real, rotationRad : real, scale : real * real, texCoord : int option} option} option, occlusionTexture : {scale : real, texCoord : int, textureIndex : int, transform : {offset : real * real, rotationRad : real, scale : real * real, texCoord : int option} option} option, roughnessFactor : real, sheenColorFactor : real * real * real, sheenRoughnessFactor : real, specularColorFactor : real * real * real, specularFactor : real, transmissionFactor : real, unlit : bool} vector, meshes : Mesh.t vector, name : string option, nodes : {cameraIndex : int option, children : int vector, instanceTransforms : Geom3d.mat4 vector option, lightIndex : int option, meshIndex : int option, morphWeights : real vector option, name : string option, skinIndex : int option, transform : MeshScene.node_transform} vector, roots : int vector, samplers : {magFilter : MeshScene.filter_mode option, minFilter : MeshScene.filter_mode option, wrapS : MeshScene.wrap_mode, wrapT : MeshScene.wrap_mode} vector, skins : {inverseBindMatrices : Geom3d.mat4 vector, joints : int vector, name : string option, skeletonRoot : int option} vector, textures : {imageIndex : int, name : string option, samplerIndex : int option} vector}}` |
| type | [`mtl_material`](../sig/MESH_OBJ.md#type-mtl_material) | `{ambient : real * real * real, diffuse : real * real * real, emissive : real * real * real, illumModel : int, ior : real, mapBump : string option, mapDiffuse : string option, mapEmissive : string option, mapMetallic : string option, mapNormal : string option, mapRoughness : string option, metallic : real option, name : string, opacity : real, roughness : real option, shininess : real, specular : real * real * real}` |
| type | [`read_options`](../sig/MESH_OBJ.md#type-read_options) | `{flipV : bool, limits : {core : {maxAttributes : int, maxBuffers : int, maxBvhDepth : int, maxCsgTriangles : int, maxMorphTargets : int, maxOctreeDepth : int, maxPolygonArity : int, maxPolygons : int, maxSceneDepth : int, maxSceneNodes : int, maxTriangles : int, maxVertices : int, maxVoxelCells : int}, maxBufferBytes : IntInf.int, maxDecompressedBytes : IntInf.int, maxDracoSymbols : int, maxTextureBytes : IntInf.int, maxZipEntries : int}, loadTextures : bool, resolver : resolver, triangulateMode : PolyMesh.triangulate_mode}` |
| type | [`resolver`](../sig/MESH_OBJ.md#type-resolver) | `string -> Word8Vector.vector option` |
| type | [`write_options`](../sig/MESH_OBJ.md#type-write_options) | `{flipV : bool, mtlFilename : string option, writeNormals : bool, writeTexcoords : bool, writeVertexColors : bool}` |
| val | [`decodeMesh`](../sig/MESH_OBJ.md#val-decodemesh) | `read_options -> string -> Mesh.t` |
| val | [`decodeMtl`](../sig/MESH_OBJ.md#val-decodemtl) | `{core : {maxAttributes : int, maxBuffers : int, maxBvhDepth : int, maxCsgTriangles : int, maxMorphTargets : int, maxOctreeDepth : int, maxPolygonArity : int, maxPolygons : int, maxSceneDepth : int, maxSceneNodes : int, maxTriangles : int, maxVertices : int, maxVoxelCells : int}, maxBufferBytes : IntInf.int, maxDecompressedBytes : IntInf.int, maxDracoSymbols : int, maxTextureBytes : IntInf.int, maxZipEntries : int} -> string -> mtl_material list` |
| val | [`decodePoly`](../sig/MESH_OBJ.md#val-decodepoly) | `read_options -> string -> PolyMesh.t` |
| val | [`decodeScene`](../sig/MESH_OBJ.md#val-decodescene) | `read_options -> string -> loaded_obj` |
| val | [`defaultReadOptions`](../sig/MESH_OBJ.md#val-defaultreadoptions) | `read_options` |
| val | [`defaultWriteOptions`](../sig/MESH_OBJ.md#val-defaultwriteoptions) | `write_options` |
| val | [`denyExternal`](../sig/MESH_OBJ.md#val-denyexternal) | `resolver` |
| val | [`encodeMesh`](../sig/MESH_OBJ.md#val-encodemesh) | `write_options -> Mesh.t -> string` |
| val | [`encodeMtl`](../sig/MESH_OBJ.md#val-encodemtl) | `mtl_material list -> string` |
| val | [`encodePoly`](../sig/MESH_OBJ.md#val-encodepoly) | `write_options -> PolyMesh.t -> string` |
| val | [`readFile`](../sig/MESH_OBJ.md#val-readfile) | `read_options -> string -> loaded_obj` |
| val | [`sandboxDirResolver`](../sig/MESH_OBJ.md#val-sandboxdirresolver) | `string -> resolver` |
| val | [`writeFile`](../sig/MESH_OBJ.md#val-writefile) | `write_options -> string -> Mesh.t -> unit` |

---

<sub>Generated by runedoc from lib/mesh/io/mesh\_obj.sml; do not edit.</sub>
