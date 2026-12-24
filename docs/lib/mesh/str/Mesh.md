# structure Mesh

[3D Meshes and Geometry Processing](../README.md) &rsaquo; Graphics &rsaquo; [Structures](../structures.md) &rsaquo; **Mesh**

|  |  |
| --- | --- |
| Signature | [`MESH`](../sig/MESH.md) |
| Status | required |
| Members | 58 |
| Tests | not listed |
| Source | [lib/mesh/mesh.sml](../../../../lib/mesh/mesh.sml) |

## Synopsis

```sml
structure Mesh :> MESH
```

## Members

What each means is on [`MESH`](../sig/MESH.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`builder`](../sig/MESH.md#type-builder) | *a type of its own* |
| datatype | [`coord_system`](../sig/MESH.md#type-coord_system) | `YUpRightHanded` &#124; `ZUpRightHanded` &#124; `YUpLeftHanded` &#124; `ZUpLeftHanded` |
| datatype | [`custom_attr`](../sig/MESH.md#type-custom_attr) | `CustomReal` &#124; `CustomInt` |
| type | [`morph_target`](../sig/MESH.md#type-morph_target) | `{name : string option, normalDeltas : RealVector.vector option, positionDeltas : RealVector.vector, tangentDeltas : RealVector.vector option}` |
| datatype | [`normal_mode`](../sig/MESH.md#type-normal_mode) | `AreaWeighted` &#124; `AngleWeighted` &#124; `UniformWeighted` &#124; `CreaseAngle` |
| type | [`raw_mesh`](../sig/MESH.md#type-raw_mesh) | `{colors : RealVector.vector option, customFaceAttrs : (string * custom_attr) list, customVertexAttrs : (string * custom_attr) list, indices : int vector, joints : int vector option, materialIds : int vector option, morphTargets : morph_target vector, name : string option, normals : RealVector.vector option, positions : RealVector.vector, tangents : RealVector.vector option, texcoords0 : RealVector.vector option, texcoords1 : RealVector.vector option, weights : RealVector.vector option}` |
| type | [`t`](../sig/MESH.md#type-t) | *a type of its own* |
| val | [`addTriangle`](../sig/MESH.md#val-addtriangle) | `builder * int * int * int -> unit` |
| val | [`addTriangleMat`](../sig/MESH.md#val-addtrianglemat) | `builder * int * int * int * int -> unit` |
| val | [`addVertex`](../sig/MESH.md#val-addvertex) | `builder * {x : real, y : real, z : real} -> int` |
| val | [`addVertexFull`](../sig/MESH.md#val-addvertexfull) | `builder -> {color : (real * real * real * real) option, normal : {dx : real, dy : real, dz : real} option, pos : {x : real, y : real, z : real}, uv0 : {x : real, y : real} option} -> int` |
| val | [`bounds`](../sig/MESH.md#val-bounds) | `t -> Geom3d.bbox3` |
| val | [`colors`](../sig/MESH.md#val-colors) | `t -> RealVector.vector option` |
| val | [`computeFaceNormals`](../sig/MESH.md#val-computefacenormals) | `t -> {dx : real, dy : real, dz : real} vector` |
| val | [`computeTangents`](../sig/MESH.md#val-computetangents) | `t -> t` |
| val | [`computeVertexNormals`](../sig/MESH.md#val-computevertexnormals) | `normal_mode -> t -> t` |
| val | [`convertCoordinateSystem`](../sig/MESH.md#val-convertcoordinatesystem) | `{from : coord_system, to : coord_system} -> t -> t` |
| val | [`customFaceAttr`](../sig/MESH.md#val-customfaceattr) | `t * string -> custom_attr option` |
| val | [`customVertexAttr`](../sig/MESH.md#val-customvertexattr) | `t * string -> custom_attr option` |
| val | [`empty`](../sig/MESH.md#val-empty) | `t` |
| val | [`extractSubmesh`](../sig/MESH.md#val-extractsubmesh) | `t * int vector -> t` |
| val | [`finishBuilder`](../sig/MESH.md#val-finishbuilder) | `string option -> builder -> t` |
| val | [`flipV`](../sig/MESH.md#val-flipv) | `t -> t` |
| val | [`flipWinding`](../sig/MESH.md#val-flipwinding) | `t -> t` |
| val | [`fromPointsAndTriangles`](../sig/MESH.md#val-frompointsandtriangles) | `{positions : {x : real, y : real, z : real} vector, triangles : (int * int * int) vector} -> t` |
| val | [`fromRaw`](../sig/MESH.md#val-fromraw) | `raw_mesh -> t` |
| val | [`indices`](../sig/MESH.md#val-indices) | `t -> int vector` |
| val | [`isEmpty`](../sig/MESH.md#val-isempty) | `t -> bool` |
| val | [`joints`](../sig/MESH.md#val-joints) | `t -> int vector option` |
| val | [`materialIds`](../sig/MESH.md#val-materialids) | `t -> int vector option` |
| val | [`merge`](../sig/MESH.md#val-merge) | `t list -> t` |
| val | [`morphTargets`](../sig/MESH.md#val-morphtargets) | `t -> morph_target vector` |
| val | [`name`](../sig/MESH.md#val-name) | `t -> string option` |
| val | [`newBuilder`](../sig/MESH.md#val-newbuilder) | `unit -> builder` |
| val | [`normals`](../sig/MESH.md#val-normals) | `t -> RealVector.vector option` |
| val | [`positions`](../sig/MESH.md#val-positions) | `t -> RealVector.vector` |
| val | [`splitByMaterial`](../sig/MESH.md#val-splitbymaterial) | `t -> (int * t) list` |
| val | [`tangents`](../sig/MESH.md#val-tangents) | `t -> RealVector.vector option` |
| val | [`texcoords0`](../sig/MESH.md#val-texcoords0) | `t -> RealVector.vector option` |
| val | [`texcoords1`](../sig/MESH.md#val-texcoords1) | `t -> RealVector.vector option` |
| val | [`toRaw`](../sig/MESH.md#val-toraw) | `t -> raw_mesh` |
| val | [`transform`](../sig/MESH.md#val-transform) | `Geom3d.mat4 * t -> t` |
| val | [`triangleCount`](../sig/MESH.md#val-trianglecount) | `t -> int` |
| val | [`triangleIndices`](../sig/MESH.md#val-triangleindices) | `t * int -> int * int * int` |
| val | [`trianglePositions`](../sig/MESH.md#val-trianglepositions) | `t * int -> {x : real, y : real, z : real} * {x : real, y : real, z : real} * {x : real, y : real, z : real}` |
| val | [`validate`](../sig/MESH.md#val-validate) | `t -> unit` |
| val | [`vertexCount`](../sig/MESH.md#val-vertexcount) | `t -> int` |
| val | [`vertexPos`](../sig/MESH.md#val-vertexpos) | `t * int -> {x : real, y : real, z : real}` |
| val | [`weights`](../sig/MESH.md#val-weights) | `t -> RealVector.vector option` |
| val | [`withColors`](../sig/MESH.md#val-withcolors) | `t * RealVector.vector option -> t` |
| val | [`withCustomFaceAttr`](../sig/MESH.md#val-withcustomfaceattr) | `t * string * custom_attr -> t` |
| val | [`withCustomVertexAttr`](../sig/MESH.md#val-withcustomvertexattr) | `t * string * custom_attr -> t` |
| val | [`withMaterialIds`](../sig/MESH.md#val-withmaterialids) | `t * int vector option -> t` |
| val | [`withName`](../sig/MESH.md#val-withname) | `t * string option -> t` |
| val | [`withNormals`](../sig/MESH.md#val-withnormals) | `t * RealVector.vector option -> t` |
| val | [`withTangents`](../sig/MESH.md#val-withtangents) | `t * RealVector.vector option -> t` |
| val | [`withTexcoords0`](../sig/MESH.md#val-withtexcoords0) | `t * RealVector.vector option -> t` |
| val | [`withTexcoords1`](../sig/MESH.md#val-withtexcoords1) | `t * RealVector.vector option -> t` |

---

<sub>Generated by runedoc from lib/mesh/mesh.sml; do not edit.</sub>
