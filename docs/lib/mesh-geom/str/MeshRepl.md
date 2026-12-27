# structure MeshRepl

[3D Geometry Processing, Parameterization, and Point Clouds](../README.md) &rsaquo; Graphics &rsaquo; [Structures](../structures.md) &rsaquo; **MeshRepl**

|  |  |
| --- | --- |
| Signature | [`MESH_REPL`](../sig/MESH_REPL.md) |
| Status | required |
| Members | 16 |
| Tests | not listed |
| Source | [lib/mesh/geom/mesh\_repl.sml](../../../../lib/mesh/geom/mesh_repl.sml) |

## Synopsis

```sml
structure MeshRepl :> MESH_REPL
```

Display-only REPL configuration and automatic [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter)
hooks for [`Mesh.t`](../../mesh/sig/MESH.md#type-t), [`PolyMesh.t`](../../mesh/sig/POLY_MESH.md#type-t), [`HalfEdge.t`](../../mesh/sig/HALF_EDGE.md#type-t), [`MeshBvh.t`](../../mesh/sig/MESH_BVH.md#type-t),
[`MeshPointCloud.t`](../sig/MESH_POINT_CLOUD.md#type-t), [`MeshScene.scene`](../../mesh/sig/MESH_SCENE.md#type-scene), and [`MeshRepair.mesh_report`](../../mesh/sig/MESH_REPAIR.md#type-mesh_report).

## Members

What each means is on [`MESH_REPL`](../sig/MESH_REPL.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`print_options`](../sig/MESH_REPL.md#type-print_options) | `{ascii : bool, maxItems : int, showDetails : bool}` |
| val | [`ascii`](../sig/MESH_REPL.md#val-ascii) | `bool ref` |
| val | [`defaultOptions`](../sig/MESH_REPL.md#val-defaultoptions) | `print_options` |
| val | [`getPrintOptions`](../sig/MESH_REPL.md#val-getprintoptions) | `unit -> print_options` |
| val | [`installPrinters`](../sig/MESH_REPL.md#val-installprinters) | `unit -> unit` |
| val | [`maxItems`](../sig/MESH_REPL.md#val-maxitems) | `int ref` |
| val | [`prettyBvh`](../sig/MESH_REPL.md#val-prettybvh) | `MeshBvh.t -> unit Pretty.doc` |
| val | [`prettyHalfEdge`](../sig/MESH_REPL.md#val-prettyhalfedge) | `HalfEdge.t -> unit Pretty.doc` |
| val | [`prettyMesh`](../sig/MESH_REPL.md#val-prettymesh) | `Mesh.t -> unit Pretty.doc` |
| val | [`prettyPointCloud`](../sig/MESH_REPL.md#val-prettypointcloud) | `MeshPointCloud.t -> unit Pretty.doc` |
| val | [`prettyPolyMesh`](../sig/MESH_REPL.md#val-prettypolymesh) | `PolyMesh.t -> unit Pretty.doc` |
| val | [`prettyReport`](../sig/MESH_REPL.md#val-prettyreport) | `{boundaryEdges : int, boundaryLoops : int, connectedComponents : int, degenerateTriangles : int, duplicateTriangles : int, edgeCount : int, eulerCharacteristic : int, genus : int option, isConsistentlyOriented : bool, isManifold : bool, isWatertight : bool, nonManifoldEdges : int, nonManifoldVertices : int, selfIntersections : int option, triangleCount : int, unreferencedVertices : int, vertexCount : int} -> unit Pretty.doc` |
| val | [`prettyScene`](../sig/MESH_REPL.md#val-prettyscene) | `{animations : {channels : {interp : MeshScene.anim_interp, path : MeshScene.anim_path, targetNode : int, times : RealVector.vector, values : RealVector.vector} vector, name : string option} vector, cameras : MeshScene.scene_camera vector, images : {mimeType : string option, name : string option, uri : string option} vector, lights : MeshScene.punctual_light vector, materials : {alphaMode : MeshScene.alpha_mode, baseColorFactor : real * real * real * real, baseColorTexture : {scale : real, texCoord : int, textureIndex : int, transform : {offset : real * real, rotationRad : real, scale : real * real, texCoord : int option} option} option, clearcoatFactor : real, clearcoatRoughnessFactor : real, doubleSided : bool, emissiveFactor : real * real * real, emissiveStrength : real, emissiveTexture : {scale : real, texCoord : int, textureIndex : int, transform : {offset : real * real, rotationRad : real, scale : real * real, texCoord : int option} option} option, ior : real, metallicFactor : real, metallicRoughnessTexture : {scale : real, texCoord : int, textureIndex : int, transform : {offset : real * real, rotationRad : real, scale : real * real, texCoord : int option} option} option, name : string option, normalTexture : {scale : real, texCoord : int, textureIndex : int, transform : {offset : real * real, rotationRad : real, scale : real * real, texCoord : int option} option} option, occlusionTexture : {scale : real, texCoord : int, textureIndex : int, transform : {offset : real * real, rotationRad : real, scale : real * real, texCoord : int option} option} option, roughnessFactor : real, sheenColorFactor : real * real * real, sheenRoughnessFactor : real, specularColorFactor : real * real * real, specularFactor : real, transmissionFactor : real, unlit : bool} vector, meshes : Mesh.t vector, name : string option, nodes : {cameraIndex : int option, children : int vector, instanceTransforms : Geom3d.mat4 vector option, lightIndex : int option, meshIndex : int option, morphWeights : real vector option, name : string option, skinIndex : int option, transform : MeshScene.node_transform} vector, roots : int vector, samplers : {magFilter : MeshScene.filter_mode option, minFilter : MeshScene.filter_mode option, wrapS : MeshScene.wrap_mode, wrapT : MeshScene.wrap_mode} vector, skins : {inverseBindMatrices : Geom3d.mat4 vector, joints : int vector, name : string option, skeletonRoot : int option} vector, textures : {imageIndex : int, name : string option, samplerIndex : int option} vector} -> unit Pretty.doc` |
| val | [`replOptions`](../sig/MESH_REPL.md#val-reploptions) | `print_options ref` |
| val | [`setPrintOptions`](../sig/MESH_REPL.md#val-setprintoptions) | `print_options -> unit` |
| val | [`showDetails`](../sig/MESH_REPL.md#val-showdetails) | `bool ref` |

---

<sub>Generated by runedoc from lib/mesh/geom/mesh\_repl.sml; do not edit.</sub>
