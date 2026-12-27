# structure Geom3d

[3D geometry](../README.md) &rsaquo; Graphics &rsaquo; [Structures](../structures.md) &rsaquo; **Geom3d**

|  |  |
| --- | --- |
| Signature | [`GEOM3D`](../sig/GEOM3D.md) |
| Status | required |
| Members | 116 |
| Tests | not listed |
| Source | [lib/geom3d/geom3d.sml](../../../../lib/geom3d/geom3d.sml) |

## Synopsis

```sml
structure Geom3d :> GEOM3D
```

## Members

What each means is on [`GEOM3D`](../sig/GEOM3D.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`bbox3`](../sig/GEOM3D.md#type-bbox3) | `EmptyBox3` &#124; `Box3` |
| type | [`box3`](../sig/GEOM3D.md#type-box3) | `{maxX : real, maxY : real, maxZ : real, minX : real, minY : real, minZ : real}` |
| type | [`camera`](../sig/GEOM3D.md#type-camera) | `{eye : point3, projection : projection, target : point3, up : vec3}` |
| type | [`mat3`](../sig/GEOM3D.md#type-mat3) | `(real * real * real) * (real * real * real) * (real * real * real)` |
| type | [`mat4`](../sig/GEOM3D.md#type-mat4) | *a type of its own* |
| type | [`plane3`](../sig/GEOM3D.md#type-plane3) | `{d : real, normal : vec3}` |
| type | [`point3`](../sig/GEOM3D.md#type-point3) | `{x : real, y : real, z : real}` |
| datatype | [`projection`](../sig/GEOM3D.md#type-projection) | `Perspective` &#124; `Orthographic` &#124; `Isometric` |
| type | [`quat`](../sig/GEOM3D.md#type-quat) | `{w : real, x : real, y : real, z : real}` |
| type | [`ray3`](../sig/GEOM3D.md#type-ray3) | `{dir : vec3, origin : point3}` |
| datatype | [`split_result`](../sig/GEOM3D.md#type-split_result) | `AllFront` &#124; `AllBack` &#124; `AllCoplanar` &#124; `Split` |
| type | [`vec3`](../sig/GEOM3D.md#type-vec3) | `{dx : real, dy : real, dz : real}` |
| val | [`add3`](../sig/GEOM3D.md#val-add3) | `point3 * vec3 -> point3` |
| val | [`addVec3`](../sig/GEOM3D.md#val-addvec3) | `vec3 * vec3 -> vec3` |
| val | [`angle3`](../sig/GEOM3D.md#val-angle3) | `vec3 * vec3 -> real` |
| val | [`applyPoint4`](../sig/GEOM3D.md#val-applypoint4) | `mat4 * point3 -> point3` |
| val | [`applyVec4`](../sig/GEOM3D.md#val-applyvec4) | `mat4 * vec3 -> vec3` |
| val | [`barycentric3`](../sig/GEOM3D.md#val-barycentric3) | `(point3 * point3 * point3) * point3 -> real * real * real` |
| val | [`boxCenter3`](../sig/GEOM3D.md#val-boxcenter3) | `box3 -> point3` |
| val | [`boxFromPoints3`](../sig/GEOM3D.md#val-boxfrompoints3) | `point3 list -> bbox3` |
| val | [`boxSurfaceArea3`](../sig/GEOM3D.md#val-boxsurfacearea3) | `box3 -> real` |
| val | [`boxVolume3`](../sig/GEOM3D.md#val-boxvolume3) | `box3 -> real` |
| val | [`centroid3`](../sig/GEOM3D.md#val-centroid3) | `point3 vector -> point3` |
| val | [`clipPolygonFrustum`](../sig/GEOM3D.md#val-clippolygonfrustum) | `mat4 -> point3 list -> point3 list` |
| val | [`clipSegmentFrustum`](../sig/GEOM3D.md#val-clipsegmentfrustum) | `mat4 -> point3 * point3 -> (point3 * point3) option` |
| val | [`clipTriangleFrustum`](../sig/GEOM3D.md#val-cliptrianglefrustum) | `mat4 -> point3 * point3 * point3 -> (point3 * point3 * point3) list` |
| val | [`closestPointTriangle3`](../sig/GEOM3D.md#val-closestpointtriangle3) | `(point3 * point3 * point3) * point3 -> {bary : real * real * real, distSq : real, point : point3}` |
| val | [`containsPoint3`](../sig/GEOM3D.md#val-containspoint3) | `box3 * point3 -> bool` |
| val | [`cross3`](../sig/GEOM3D.md#val-cross3) | `vec3 * vec3 -> vec3` |
| val | [`det3x3`](../sig/GEOM3D.md#val-det3x3) | `mat3 -> real` |
| val | [`det4`](../sig/GEOM3D.md#val-det4) | `mat4 -> real` |
| val | [`diff3`](../sig/GEOM3D.md#val-diff3) | `point3 * point3 -> vec3` |
| val | [`dihedral3`](../sig/GEOM3D.md#val-dihedral3) | `point3 * point3 * point3 * point3 -> real` |
| val | [`dist3`](../sig/GEOM3D.md#val-dist3) | `point3 * point3 -> real` |
| val | [`dot3`](../sig/GEOM3D.md#val-dot3) | `vec3 * vec3 -> real` |
| val | [`emptyBox3`](../sig/GEOM3D.md#val-emptybox3) | `bbox3` |
| val | [`expandBox3`](../sig/GEOM3D.md#val-expandbox3) | `bbox3 * point3 -> bbox3` |
| val | [`fromCols4`](../sig/GEOM3D.md#val-fromcols4) | `real vector -> mat4` |
| val | [`identity4`](../sig/GEOM3D.md#val-identity4) | `mat4` |
| val | [`insphere`](../sig/GEOM3D.md#val-insphere) | `point3 * point3 * point3 * point3 * point3 -> real` |
| val | [`intersectBox3`](../sig/GEOM3D.md#val-intersectbox3) | `box3 * box3 -> box3 option` |
| val | [`inverse4`](../sig/GEOM3D.md#val-inverse4) | `mat4 -> mat4 option` |
| val | [`invert4`](../sig/GEOM3D.md#val-invert4) | `mat4 -> mat4 option` |
| val | [`kabschAlign`](../sig/GEOM3D.md#val-kabschalign) | `point3 vector * point3 vector -> {quat : quat, rmsd : real, rotation : mat4, translation : vec3}` |
| val | [`lerp3`](../sig/GEOM3D.md#val-lerp3) | `point3 * point3 * real -> point3` |
| val | [`lerpPt3`](../sig/GEOM3D.md#val-lerppt3) | `real -> point3 * point3 -> point3` |
| val | [`lookAt`](../sig/GEOM3D.md#val-lookat) | `{eye : point3, target : point3, up : vec3} -> mat4` |
| val | [`mat3ApplyVec3`](../sig/GEOM3D.md#val-mat3applyvec3) | `mat3 * vec3 -> vec3` |
| val | [`mat3Identity`](../sig/GEOM3D.md#val-mat3identity) | `mat3` |
| val | [`mat3Mul`](../sig/GEOM3D.md#val-mat3mul) | `mat3 * mat3 -> mat3` |
| val | [`mat3RotX`](../sig/GEOM3D.md#val-mat3rotx) | `real -> mat3` |
| val | [`mat3RotY`](../sig/GEOM3D.md#val-mat3roty) | `real -> mat3` |
| val | [`mat3RotZ`](../sig/GEOM3D.md#val-mat3rotz) | `real -> mat3` |
| val | [`mat3Transpose`](../sig/GEOM3D.md#val-mat3transpose) | `mat3 -> mat3` |
| val | [`mat4Compose`](../sig/GEOM3D.md#val-mat4compose) | `{rotation : quat, scale : vec3, translation : vec3} -> mat4` |
| val | [`mat4Decompose`](../sig/GEOM3D.md#val-mat4decompose) | `mat4 -> {rotation : quat, scale : vec3, translation : vec3} option` |
| val | [`mul4`](../sig/GEOM3D.md#val-mul4) | `mat4 * mat4 -> mat4` |
| val | [`negVec3`](../sig/GEOM3D.md#val-negvec3) | `vec3 -> vec3` |
| val | [`norm3`](../sig/GEOM3D.md#val-norm3) | `vec3 -> real` |
| val | [`normSq3`](../sig/GEOM3D.md#val-normsq3) | `vec3 -> real` |
| val | [`normalMatrix4`](../sig/GEOM3D.md#val-normalmatrix4) | `mat4 -> mat4 option` |
| val | [`normalize3`](../sig/GEOM3D.md#val-normalize3) | `vec3 -> vec3` |
| val | [`orbitCamera`](../sig/GEOM3D.md#val-orbitcamera) | `{azimuthDeg : real, distance : real, elevationDeg : real, projection : projection, target : point3} -> camera` |
| val | [`orient3d`](../sig/GEOM3D.md#val-orient3d) | `point3 * point3 * point3 * point3 -> real` |
| val | [`origin3`](../sig/GEOM3D.md#val-origin3) | `point3` |
| val | [`padBBox3`](../sig/GEOM3D.md#val-padbbox3) | `real -> bbox3 -> bbox3` |
| val | [`padBox3`](../sig/GEOM3D.md#val-padbox3) | `real -> box3 -> box3` |
| val | [`planeFromTriangle`](../sig/GEOM3D.md#val-planefromtriangle) | `point3 * point3 * point3 -> plane3 option` |
| val | [`pointBox3`](../sig/GEOM3D.md#val-pointbox3) | `point3 -> bbox3` |
| val | [`projMatrix`](../sig/GEOM3D.md#val-projmatrix) | `camera -> mat4` |
| val | [`projectPoint`](../sig/GEOM3D.md#val-projectpoint) | `mat4 * {maxX : real, maxY : real, minX : real, minY : real} -> point3 -> ({x : real, y : real} * real) option` |
| val | [`pt3`](../sig/GEOM3D.md#val-pt3) | `real * real * real -> point3` |
| val | [`quatConj`](../sig/GEOM3D.md#val-quatconj) | `quat -> quat` |
| val | [`quatFromAxisAngle`](../sig/GEOM3D.md#val-quatfromaxisangle) | `vec3 * real -> quat` |
| val | [`quatFromMat4`](../sig/GEOM3D.md#val-quatfrommat4) | `mat4 -> quat` |
| val | [`quatIdentity`](../sig/GEOM3D.md#val-quatidentity) | `quat` |
| val | [`quatMul`](../sig/GEOM3D.md#val-quatmul) | `quat * quat -> quat` |
| val | [`quatNormalize`](../sig/GEOM3D.md#val-quatnormalize) | `quat -> quat` |
| val | [`quatRotateVec`](../sig/GEOM3D.md#val-quatrotatevec) | `quat * vec3 -> vec3` |
| val | [`quatSlerp`](../sig/GEOM3D.md#val-quatslerp) | `quat * quat * real -> quat` |
| val | [`quatToMat4`](../sig/GEOM3D.md#val-quattomat4) | `quat -> mat4` |
| val | [`rayBox3`](../sig/GEOM3D.md#val-raybox3) | `ray3 * box3 * (real * real) -> (real * real) option` |
| val | [`rayTriangle3`](../sig/GEOM3D.md#val-raytriangle3) | `{cullBackface : bool, ray : ray3, tMax : real, tMin : real, v0 : point3, v1 : point3, v2 : point3} -> {frontFace : bool, t : real, u : real, v : real} option` |
| val | [`rodriguesRotate3`](../sig/GEOM3D.md#val-rodriguesrotate3) | `{angleRad : real, axis : vec3, pivot : point3} -> point3 -> point3` |
| val | [`rotateX4`](../sig/GEOM3D.md#val-rotatex4) | `real -> mat4` |
| val | [`rotateY4`](../sig/GEOM3D.md#val-rotatey4) | `real -> mat4` |
| val | [`rotateZ4`](../sig/GEOM3D.md#val-rotatez4) | `real -> mat4` |
| val | [`scale3`](../sig/GEOM3D.md#val-scale3) | `real * vec3 -> vec3` |
| val | [`scale4`](../sig/GEOM3D.md#val-scale4) | `real * real * real -> mat4` |
| val | [`signedPlaneDist`](../sig/GEOM3D.md#val-signedplanedist) | `plane3 * point3 -> real` |
| val | [`splitPolygonByPlane`](../sig/GEOM3D.md#val-splitpolygonbyplane) | `plane3 * real -> point3 list -> split_result` |
| val | [`splitSegmentByPlane`](../sig/GEOM3D.md#val-splitsegmentbyplane) | `plane3 * real -> point3 * point3 -> {back : (point3 * point3) option, front : (point3 * point3) option}` |
| val | [`sub3`](../sig/GEOM3D.md#val-sub3) | `point3 * vec3 -> point3` |
| val | [`subPt3`](../sig/GEOM3D.md#val-subpt3) | `point3 * point3 -> vec3` |
| val | [`subVec3`](../sig/GEOM3D.md#val-subvec3) | `vec3 * vec3 -> vec3` |
| val | [`svd2x2`](../sig/GEOM3D.md#val-svd2x2) | `real * real * real * real -> {s1 : real, s2 : real, u : real * real * real * real, vt : real * real * real * real}` |
| val | [`svd3x3`](../sig/GEOM3D.md#val-svd3x3) | `mat3 -> {s : real * real * real, u : mat3, vt : mat3}` |
| val | [`symEigen3x3`](../sig/GEOM3D.md#val-symeigen3x3) | `mat3 -> {values : real * real * real, vectors : mat3}` |
| val | [`toCols4`](../sig/GEOM3D.md#val-tocols4) | `mat4 -> real vector` |
| val | [`transformHomogeneous4`](../sig/GEOM3D.md#val-transformhomogeneous4) | `mat4 * point3 -> real * real * real * real` |
| val | [`transformPoint4`](../sig/GEOM3D.md#val-transformpoint4) | `mat4 * point3 -> point3` |
| val | [`transformVec4`](../sig/GEOM3D.md#val-transformvec4) | `mat4 * vec3 -> vec3` |
| val | [`translate4`](../sig/GEOM3D.md#val-translate4) | `real * real * real -> mat4` |
| val | [`transpose4`](../sig/GEOM3D.md#val-transpose4) | `mat4 -> mat4` |
| val | [`triangleArea3`](../sig/GEOM3D.md#val-trianglearea3) | `point3 * point3 * point3 -> real` |
| val | [`triangleNormal3`](../sig/GEOM3D.md#val-trianglenormal3) | `point3 * point3 * point3 -> vec3` |
| val | [`unionBBox3`](../sig/GEOM3D.md#val-unionbbox3) | `bbox3 * bbox3 -> bbox3` |
| val | [`unionBox3`](../sig/GEOM3D.md#val-unionbox3) | `bbox3 * bbox3 -> bbox3` |
| val | [`unitX`](../sig/GEOM3D.md#val-unitx) | `vec3` |
| val | [`unitY`](../sig/GEOM3D.md#val-unity) | `vec3` |
| val | [`unitZ`](../sig/GEOM3D.md#val-unitz) | `vec3` |
| val | [`unprojectRay`](../sig/GEOM3D.md#val-unprojectray) | `mat4 * {maxX : real, maxY : real, minX : real, minY : real} -> {x : real, y : real} -> ray3 option` |
| val | [`vec3`](../sig/GEOM3D.md#val-vec3) | `real * real * real -> vec3` |
| val | [`viewMatrix`](../sig/GEOM3D.md#val-viewmatrix) | `camera -> mat4` |
| val | [`viewProjMatrix`](../sig/GEOM3D.md#val-viewprojmatrix) | `camera -> mat4` |
| val | [`zeroVec3`](../sig/GEOM3D.md#val-zerovec3) | `vec3` |

---

<sub>Generated by runedoc from lib/geom3d/geom3d.sml; do not edit.</sub>
