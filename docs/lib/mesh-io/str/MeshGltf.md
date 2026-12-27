# structure MeshGltf

[3D Asset and Mesh I/O](../README.md) &rsaquo; Graphics &rsaquo; [Structures](../structures.md) &rsaquo; **MeshGltf**

|  |  |
| --- | --- |
| Signature | [`MESH_GLTF`](../sig/MESH_GLTF.md) |
| Status | required |
| Members | 20 |
| Tests | not listed |
| Source | [lib/mesh/io/mesh\_gltf.sml](../../../../lib/mesh/io/mesh_gltf.sml) |

## Synopsis

```sml
structure MeshGltf :> MESH_GLTF
```

## Members

What each means is on [`MESH_GLTF`](../sig/MESH_GLTF.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`compression_mode`](../sig/MESH_GLTF.md#type-compression_mode) | `CompressNone` &#124; `CompressMeshopt` &#124; `CompressDraco` |
| type | [`gltf_asset`](../sig/MESH_GLTF.md#type-gltf_asset) | `{assetVersion : string, copyright : string option, extensionsRequired : string list, extensionsUsed : string list, extras : Json.value option, generator : string option, images : Image.t option vector, scene : {animations : {channels : {interp : MeshScene.anim_interp, path : MeshScene.anim_path, targetNode : int, times : RealVector.vector, values : RealVector.vector} vector, name : string option} vector, cameras : MeshScene.scene_camera vector, images : {mimeType : string option, name : string option, uri : string option} vector, lights : MeshScene.punctual_light vector, materials : {alphaMode : MeshScene.alpha_mode, baseColorFactor : real * real * real * real, baseColorTexture : {scale : real, texCoord : int, textureIndex : int, transform : {offset : real * real, rotationRad : real, scale : real * real, texCoord : int option} option} option, clearcoatFactor : real, clearcoatRoughnessFactor : real, doubleSided : bool, emissiveFactor : real * real * real, emissiveStrength : real, emissiveTexture : {scale : real, texCoord : int, textureIndex : int, transform : {offset : real * real, rotationRad : real, scale : real * real, texCoord : int option} option} option, ior : real, metallicFactor : real, metallicRoughnessTexture : {scale : real, texCoord : int, textureIndex : int, transform : {offset : real * real, rotationRad : real, scale : real * real, texCoord : int option} option} option, name : string option, normalTexture : {scale : real, texCoord : int, textureIndex : int, transform : {offset : real * real, rotationRad : real, scale : real * real, texCoord : int option} option} option, occlusionTexture : {scale : real, texCoord : int, textureIndex : int, transform : {offset : real * real, rotationRad : real, scale : real * real, texCoord : int option} option} option, roughnessFactor : real, sheenColorFactor : real * real * real, sheenRoughnessFactor : real, specularColorFactor : real * real * real, specularFactor : real, transmissionFactor : real, unlit : bool} vector, meshes : Mesh.t vector, name : string option, nodes : {cameraIndex : int option, children : int vector, instanceTransforms : Geom3d.mat4 vector option, lightIndex : int option, meshIndex : int option, morphWeights : real vector option, name : string option, skinIndex : int option, transform : MeshScene.node_transform} vector, roots : int vector, samplers : {magFilter : MeshScene.filter_mode option, minFilter : MeshScene.filter_mode option, wrapS : MeshScene.wrap_mode, wrapT : MeshScene.wrap_mode} vector, skins : {inverseBindMatrices : Geom3d.mat4 vector, joints : int vector, name : string option, skeletonRoot : int option} vector, textures : {imageIndex : int, name : string option, samplerIndex : int option} vector}}` |
| datatype | [`image_codec`](../sig/MESH_GLTF.md#type-image_codec) | `EncodePng` &#124; `EncodeJpeg` |
| type | [`read_options`](../sig/MESH_GLTF.md#type-read_options) | `{decodeCompressed : bool, decodeImages : bool, limits : {core : {maxAttributes : int, maxBuffers : int, maxBvhDepth : int, maxCsgTriangles : int, maxMorphTargets : int, maxOctreeDepth : int, maxPolygonArity : int, maxPolygons : int, maxSceneDepth : int, maxSceneNodes : int, maxTriangles : int, maxVertices : int, maxVoxelCells : int}, maxBufferBytes : IntInf.int, maxDecompressedBytes : IntInf.int, maxDracoSymbols : int, maxTextureBytes : IntInf.int, maxZipEntries : int}, resolver : resolver, strictSpec : bool}` |
| type | [`resolver`](../sig/MESH_GLTF.md#type-resolver) | `string -> Word8Vector.vector option` |
| type | [`validation_issue`](../sig/MESH_GLTF.md#type-validation_issue) | `{code : string, message : string, pointer : string, severity : string}` |
| type | [`write_options`](../sig/MESH_GLTF.md#type-write_options) | `{binaryGlb : bool, compression : compression_mode, embedDataUris : bool, generator : string, imageCodec : image_codec, prettyJson : bool, quantizePositions : bool}` |
| val | [`decode`](../sig/MESH_GLTF.md#val-decode) | `read_options -> Word8Vector.vector -> gltf_asset` |
| val | [`decodeMesh`](../sig/MESH_GLTF.md#val-decodemesh) | `read_options -> Word8Vector.vector -> Mesh.t` |
| val | [`decodeString`](../sig/MESH_GLTF.md#val-decodestring) | `read_options -> string -> gltf_asset` |
| val | [`defaultReadOptions`](../sig/MESH_GLTF.md#val-defaultreadoptions) | `read_options` |
| val | [`defaultWriteOptions`](../sig/MESH_GLTF.md#val-defaultwriteoptions) | `write_options` |
| val | [`denyExternal`](../sig/MESH_GLTF.md#val-denyexternal) | `resolver` |
| val | [`encode`](../sig/MESH_GLTF.md#val-encode) | `write_options -> gltf_asset -> Word8Vector.vector` |
| val | [`encodeMesh`](../sig/MESH_GLTF.md#val-encodemesh) | `write_options -> Mesh.t -> Word8Vector.vector` |
| val | [`isGlb`](../sig/MESH_GLTF.md#val-isglb) | `Word8Vector.vector -> bool` |
| val | [`readFile`](../sig/MESH_GLTF.md#val-readfile) | `read_options -> string -> gltf_asset` |
| val | [`sandboxDirResolver`](../sig/MESH_GLTF.md#val-sandboxdirresolver) | `string -> resolver` |
| val | [`validateAsset`](../sig/MESH_GLTF.md#val-validateasset) | `gltf_asset -> validation_issue list` |
| val | [`writeFile`](../sig/MESH_GLTF.md#val-writefile) | `write_options -> string -> gltf_asset -> unit` |

---

<sub>Generated by runedoc from lib/mesh/io/mesh\_gltf.sml; do not edit.</sub>
