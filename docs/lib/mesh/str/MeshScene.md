# structure MeshScene

[3D Meshes and Geometry Processing](../README.md) &rsaquo; Graphics &rsaquo; [Structures](../structures.md) &rsaquo; **MeshScene**

|  |  |
| --- | --- |
| Signature | [`MESH_SCENE`](../sig/MESH_SCENE.md) |
| Status | required |
| Members | 36 |
| Tests | not listed |
| Source | [lib/mesh/mesh\_scene.sml](../../../../lib/mesh/mesh_scene.sml) |

## Synopsis

```sml
structure MeshScene :> MESH_SCENE
```

## Members

What each means is on [`MESH_SCENE`](../sig/MESH_SCENE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`alpha_mode`](../sig/MESH_SCENE.md#type-alpha_mode) | `AlphaOpaque` &#124; `AlphaMask` &#124; `AlphaBlend` |
| type | [`anim_channel`](../sig/MESH_SCENE.md#type-anim_channel) | `{interp : anim_interp, path : anim_path, targetNode : int, times : RealVector.vector, values : RealVector.vector}` |
| datatype | [`anim_interp`](../sig/MESH_SCENE.md#type-anim_interp) | `AnimStep` &#124; `AnimLinear` &#124; `AnimCubicSpline` |
| datatype | [`anim_path`](../sig/MESH_SCENE.md#type-anim_path) | `AnimTranslation` &#124; `AnimRotation` &#124; `AnimScale` &#124; `AnimWeights` |
| type | [`animation`](../sig/MESH_SCENE.md#type-animation) | `{channels : anim_channel vector, name : string option}` |
| datatype | [`filter_mode`](../sig/MESH_SCENE.md#type-filter_mode) | `FilterNearest` &#124; `FilterLinear` &#124; `FilterNearestMipmapNearest` &#124; `FilterLinearMipmapNearest` &#124; `FilterNearestMipmapLinear` &#124; `FilterLinearMipmapLinear` |
| type | [`image_slot`](../sig/MESH_SCENE.md#type-image_slot) | `{mimeType : string option, name : string option, uri : string option}` |
| datatype | [`node_transform`](../sig/MESH_SCENE.md#type-node_transform) | `TransformTrs` &#124; `TransformMatrix` |
| type | [`pbr_material`](../sig/MESH_SCENE.md#type-pbr_material) | `{alphaMode : alpha_mode, baseColorFactor : rgba, baseColorTexture : texture_info option, clearcoatFactor : real, clearcoatRoughnessFactor : real, doubleSided : bool, emissiveFactor : rgb, emissiveStrength : real, emissiveTexture : texture_info option, ior : real, metallicFactor : real, metallicRoughnessTexture : texture_info option, name : string option, normalTexture : texture_info option, occlusionTexture : texture_info option, roughnessFactor : real, sheenColorFactor : rgb, sheenRoughnessFactor : real, specularColorFactor : rgb, specularFactor : real, transmissionFactor : real, unlit : bool}` |
| type | [`pose`](../sig/MESH_SCENE.md#type-pose) | `{localTransforms : node_transform vector, morphWeights : real vector option vector, worldTransforms : Geom3d.mat4 vector}` |
| datatype | [`punctual_light`](../sig/MESH_SCENE.md#type-punctual_light) | `LightDirectional` &#124; `LightPoint` &#124; `LightSpot` |
| type | [`rgb`](../sig/MESH_SCENE.md#type-rgb) | `real * real * real` |
| type | [`rgba`](../sig/MESH_SCENE.md#type-rgba) | `real * real * real * real` |
| type | [`sampler`](../sig/MESH_SCENE.md#type-sampler) | `{magFilter : filter_mode option, minFilter : filter_mode option, wrapS : wrap_mode, wrapT : wrap_mode}` |
| type | [`scene`](../sig/MESH_SCENE.md#type-scene) | `{animations : animation vector, cameras : scene_camera vector, images : image_slot vector, lights : punctual_light vector, materials : pbr_material vector, meshes : Mesh.t vector, name : string option, nodes : scene_node vector, roots : int vector, samplers : sampler vector, skins : skin vector, textures : texture_slot vector}` |
| datatype | [`scene_camera`](../sig/MESH_SCENE.md#type-scene_camera) | `CameraPerspective` &#124; `CameraOrthographic` |
| type | [`scene_node`](../sig/MESH_SCENE.md#type-scene_node) | `{cameraIndex : int option, children : int vector, instanceTransforms : Geom3d.mat4 vector option, lightIndex : int option, meshIndex : int option, morphWeights : real vector option, name : string option, skinIndex : int option, transform : node_transform}` |
| type | [`skin`](../sig/MESH_SCENE.md#type-skin) | `{inverseBindMatrices : Geom3d.mat4 vector, joints : int vector, name : string option, skeletonRoot : int option}` |
| type | [`texture_info`](../sig/MESH_SCENE.md#type-texture_info) | `{scale : real, texCoord : int, textureIndex : int, transform : texture_transform option}` |
| type | [`texture_slot`](../sig/MESH_SCENE.md#type-texture_slot) | `{imageIndex : int, name : string option, samplerIndex : int option}` |
| type | [`texture_transform`](../sig/MESH_SCENE.md#type-texture_transform) | `{offset : real * real, rotationRad : real, scale : real * real, texCoord : int option}` |
| datatype | [`wrap_mode`](../sig/MESH_SCENE.md#type-wrap_mode) | `WrapRepeat` &#124; `WrapClampToEdge` &#124; `WrapMirroredRepeat` |
| val | [`bounds`](../sig/MESH_SCENE.md#val-bounds) | `pose -> scene -> Geom3d.bbox3` |
| val | [`defaultMaterial`](../sig/MESH_SCENE.md#val-defaultmaterial) | `pbr_material` |
| val | [`defaultSampler`](../sig/MESH_SCENE.md#val-defaultsampler) | `sampler` |
| val | [`empty`](../sig/MESH_SCENE.md#val-empty) | `scene` |
| val | [`evaluateAnimation`](../sig/MESH_SCENE.md#val-evaluateanimation) | `{animIndex : int, loop : bool, timeSec : real} -> scene -> pose` |
| val | [`evaluateSkin`](../sig/MESH_SCENE.md#val-evaluateskin) | `{mesh : Mesh.t, morphWeights : real vector option, pose : pose, skin : skin option} -> Mesh.t` |
| val | [`flattenToMesh`](../sig/MESH_SCENE.md#val-flattentomesh) | `pose -> scene -> Mesh.t` |
| val | [`fromMesh`](../sig/MESH_SCENE.md#val-frommesh) | `Mesh.t -> scene` |
| val | [`fromMeshWithMaterial`](../sig/MESH_SCENE.md#val-frommeshwithmaterial) | `Mesh.t * pbr_material -> scene` |
| val | [`identityTransform`](../sig/MESH_SCENE.md#val-identitytransform) | `node_transform` |
| val | [`nodeToMat4`](../sig/MESH_SCENE.md#val-nodetomat4) | `node_transform -> Geom3d.mat4` |
| val | [`restPose`](../sig/MESH_SCENE.md#val-restpose) | `scene -> pose` |
| val | [`toGeom3dCamera`](../sig/MESH_SCENE.md#val-togeom3dcamera) | `{aspectFallback : real, camera : scene_camera, worldTransform : Geom3d.mat4} -> {eye : {x : real, y : real, z : real}, projection : Geom3d.projection, target : {x : real, y : real, z : real}, up : {dx : real, dy : real, dz : real}}` |
| val | [`validate`](../sig/MESH_SCENE.md#val-validate) | `{maxAttributes : int, maxBufferBytes : IntInf.int, maxBuffers : int, maxBvhDepth : int, maxCsgTriangles : int, maxDecompressedBytes : IntInf.int, maxDracoSymbols : int, maxMorphTargets : int, maxOctreeDepth : int, maxPolygonArity : int, maxPolygons : int, maxSceneDepth : int, maxSceneNodes : int, maxTextureBytes : IntInf.int, maxTriangles : int, maxVertices : int, maxVoxelCells : int, maxZipEntries : int} -> scene -> unit` |

---

<sub>Generated by runedoc from lib/mesh/mesh\_scene.sml; do not edit.</sub>
