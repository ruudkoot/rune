# signature GEOM3D

[3D geometry](../README.md) &rsaquo; Graphics &rsaquo; **GEOM3D**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 116 of 116 entries documented |
| Tests | not listed |
| Source | [lib/geom3d/geom3d\_sig.sml](../../../../lib/geom3d/geom3d_sig.sml) |

## Synopsis

```sml
signature GEOM3D
structure Geom3d :> GEOM3D
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Geom3d`](../str/Geom3d.md) |  | [lib/geom3d/geom3d.sml](../../../../lib/geom3d/geom3d.sml) |

Pure 3D points, vectors, monoidal bounding boxes, unit quaternions, 4x4
homogeneous transforms, perspective/orthographic/isometric cameras,
6-plane clip-space frustum clipping, and 3D plane splitting.

## Contents

[Types](#types) &middot;
[Constants, points, and vectors](#constants-points-and-vectors) &middot;
[3D axis-aligned bounding boxes](#3d-axis-aligned-bounding-boxes) &middot;
[Unit quaternions](#unit-quaternions) &middot;
[Column-major 4x4 homogeneous transforms](#column-major-4x4-homogeneous-transforms) &middot;
[Cameras and projections](#cameras-and-projections) &middot;
[Viewport projection, unprojection, and 6-plane frustum clipping](#viewport-projection-unprojection-and-6-plane-frustum-clipping) &middot;
[3D planes and BSP plane splitting](#3d-planes-and-bsp-plane-splitting) &middot;
[Angles, rotations, and Kabsch alignment](#angles-rotations-and-kabsch-alignment) &middot;
[Adaptive-exact 3D geometric predicates](#adaptive-exact-3d-geometric-predicates) &middot;
[4x4 matrix construction, decomposition, and normal transforms](#4x4-matrix-construction-decomposition-and-normal-transforms) &middot;
[3D primitive geometry and ray/closest-point queries](#3d-primitive-geometry-and-rayclosest-point-queries) &middot;
[2x2 and 3x3 small matrix linear algebra](#2x2-and-3x3-small-matrix-linear-algebra)

## Interface

<pre>
signature GEOM3D =
sig
  type <a href="#type-point3">point3</a> = {<a href="#fld-point3.x">x</a> : real, <a href="#fld-point3.y">y</a> : real, <a href="#fld-point3.z">z</a> : real}
  type <a href="#type-vec3">vec3</a> = {<a href="#fld-vec3.dx">dx</a> : real, <a href="#fld-vec3.dy">dy</a> : real, <a href="#fld-vec3.dz">dz</a> : real}
  type <a href="#type-box3">box3</a> = {<a href="#fld-box3.minx">minX</a> : real, <a href="#fld-box3.miny">minY</a> : real, <a href="#fld-box3.minz">minZ</a> : real, <a href="#fld-box3.maxx">maxX</a> : real, <a href="#fld-box3.maxy">maxY</a> : real, <a href="#fld-box3.maxz">maxZ</a> : real}
  datatype <a href="#type-bbox3">bbox3</a> =
      <a href="#con-emptybox3">EmptyBox3</a>
    | <a href="#con-box3">Box3</a> of box3
  type <a href="#type-quat">quat</a> = {<a href="#fld-quat.w">w</a> : real, <a href="#fld-quat.x">x</a> : real, <a href="#fld-quat.y">y</a> : real, <a href="#fld-quat.z">z</a> : real}
  type <a href="#type-plane3">plane3</a> = {<a href="#fld-plane3.normal">normal</a> : vec3, <a href="#fld-plane3.d">d</a> : real}
  type <a href="#type-ray3">ray3</a> = {<a href="#fld-ray3.origin">origin</a> : point3, <a href="#fld-ray3.dir">dir</a> : vec3}
  type <a href="#type-mat4">mat4</a>
  type <a href="#type-mat3">mat3</a> = (real * real * real) * (real * real * real) * (real * real * real)
  datatype <a href="#type-projection">projection</a> =
      <a href="#con-perspective">Perspective</a> of {<a href="#fld-perspective.fovyrad">fovYRad</a> : real, <a href="#fld-perspective.aspect">aspect</a> : real, <a href="#fld-perspective.near">near</a> : real, <a href="#fld-perspective.far">far</a> : real}
    | <a href="#con-orthographic">Orthographic</a> of {<a href="#fld-orthographic.left">left</a> : real, <a href="#fld-orthographic.right">right</a> : real, <a href="#fld-orthographic.bottom">bottom</a> : real, <a href="#fld-orthographic.top">top</a> : real, <a href="#fld-orthographic.near">near</a> : real, <a href="#fld-orthographic.far">far</a> : real}
    | <a href="#con-isometric">Isometric</a> of {<a href="#fld-isometric.scale">scale</a> : real, <a href="#fld-isometric.aspect">aspect</a> : real, <a href="#fld-isometric.near">near</a> : real, <a href="#fld-isometric.far">far</a> : real}
  type <a href="#type-camera">camera</a> = {
    <a href="#fld-camera.eye">eye</a> : point3,
    <a href="#fld-camera.target">target</a> : point3,
    <a href="#fld-camera.up">up</a> : vec3,
    <a href="#fld-camera.projection">projection</a> : projection
  }
  datatype <a href="#type-split_result">split_result</a> =
      <a href="#con-allfront">AllFront</a>
    | <a href="#con-allback">AllBack</a>
    | <a href="#con-allcoplanar">AllCoplanar</a>
    | <a href="#con-split">Split</a> of {<a href="#fld-split.front">front</a> : point3 list, <a href="#fld-split.back">back</a> : point3 list}
  val <a href="#val-origin3">origin3</a> : point3
  val <a href="#val-zerovec3">zeroVec3</a> : vec3
  val <a href="#val-unitx">unitX</a> : vec3
  val <a href="#val-unity">unitY</a> : vec3
  val <a href="#val-unitz">unitZ</a> : vec3
  val <a href="#val-pt3">pt3</a> : real * real * real -&gt; point3
  val <a href="#val-vec3">vec3</a> : real * real * real -&gt; vec3
  val <a href="#val-add3">add3</a> : point3 * vec3 -&gt; point3
  val <a href="#val-sub3">sub3</a> : point3 * vec3 -&gt; point3
  val <a href="#val-diff3">diff3</a> : point3 * point3 -&gt; vec3
  val <a href="#val-subpt3">subPt3</a> : point3 * point3 -&gt; vec3
  val <a href="#val-addvec3">addVec3</a> : vec3 * vec3 -&gt; vec3
  val <a href="#val-subvec3">subVec3</a> : vec3 * vec3 -&gt; vec3
  val <a href="#val-negvec3">negVec3</a> : vec3 -&gt; vec3
  val <a href="#val-scale3">scale3</a> : real * vec3 -&gt; vec3
  val <a href="#val-dot3">dot3</a> : vec3 * vec3 -&gt; real
  val <a href="#val-cross3">cross3</a> : vec3 * vec3 -&gt; vec3
  val <a href="#val-normsq3">normSq3</a> : vec3 -&gt; real
  val <a href="#val-norm3">norm3</a> : vec3 -&gt; real
  val <a href="#val-normalize3">normalize3</a> : vec3 -&gt; vec3
  val <a href="#val-dist3">dist3</a> : point3 * point3 -&gt; real
  val <a href="#val-lerp3">lerp3</a> : point3 * point3 * real -&gt; point3
  val <a href="#val-lerppt3">lerpPt3</a> : real -&gt; point3 * point3 -&gt; point3
  val <a href="#val-emptybox3">emptyBox3</a> : bbox3
  val <a href="#val-pointbox3">pointBox3</a> : point3 -&gt; bbox3
  val <a href="#val-boxfrompoints3">boxFromPoints3</a> : point3 list -&gt; bbox3
  val <a href="#val-unionbox3">unionBox3</a> : bbox3 * bbox3 -&gt; bbox3
  val <a href="#val-unionbbox3">unionBBox3</a> : bbox3 * bbox3 -&gt; bbox3
  val <a href="#val-intersectbox3">intersectBox3</a> : box3 * box3 -&gt; box3 option
  val <a href="#val-padbox3">padBox3</a> : real -&gt; box3 -&gt; box3
  val <a href="#val-padbbox3">padBBox3</a> : real -&gt; bbox3 -&gt; bbox3
  val <a href="#val-containspoint3">containsPoint3</a> : box3 * point3 -&gt; bool
  val <a href="#val-expandbox3">expandBox3</a> : bbox3 * point3 -&gt; bbox3
  val <a href="#val-boxcenter3">boxCenter3</a> : box3 -&gt; point3
  val <a href="#val-quatidentity">quatIdentity</a> : quat
  val <a href="#val-quatnormalize">quatNormalize</a> : quat -&gt; quat
  val <a href="#val-quatfromaxisangle">quatFromAxisAngle</a> : vec3 * real -&gt; quat
  val <a href="#val-quatmul">quatMul</a> : quat * quat -&gt; quat
  val <a href="#val-quatconj">quatConj</a> : quat -&gt; quat
  val <a href="#val-quatrotatevec">quatRotateVec</a> : quat * vec3 -&gt; vec3
  val <a href="#val-quatslerp">quatSlerp</a> : quat * quat * real -&gt; quat
  val <a href="#val-quattomat4">quatToMat4</a> : quat -&gt; mat4
  val <a href="#val-identity4">identity4</a> : mat4
  val <a href="#val-translate4">translate4</a> : real * real * real -&gt; mat4
  val <a href="#val-scale4">scale4</a> : real * real * real -&gt; mat4
  val <a href="#val-rotatex4">rotateX4</a> : real -&gt; mat4
  val <a href="#val-rotatey4">rotateY4</a> : real -&gt; mat4
  val <a href="#val-rotatez4">rotateZ4</a> : real -&gt; mat4
  val <a href="#val-mul4">mul4</a> : mat4 * mat4 -&gt; mat4
  val <a href="#val-invert4">invert4</a> : mat4 -&gt; mat4 option
  val <a href="#val-inverse4">inverse4</a> : mat4 -&gt; mat4 option
  val <a href="#val-transformpoint4">transformPoint4</a> : mat4 * point3 -&gt; point3
  val <a href="#val-applypoint4">applyPoint4</a> : mat4 * point3 -&gt; point3
  val <a href="#val-transformvec4">transformVec4</a> : mat4 * vec3 -&gt; vec3
  val <a href="#val-applyvec4">applyVec4</a> : mat4 * vec3 -&gt; vec3
  val <a href="#val-transformhomogeneous4">transformHomogeneous4</a> : mat4 * point3 -&gt; real * real * real * real
  val <a href="#val-lookat">lookAt</a> : {<a href="#fld-lookat.eye">eye</a> : point3, <a href="#fld-lookat.target">target</a> : point3, <a href="#fld-lookat.up">up</a> : vec3} -&gt; mat4
  val <a href="#val-orbitcamera">orbitCamera</a> : {
    <a href="#fld-orbitcamera.target">target</a> : point3,
    <a href="#fld-orbitcamera.distance">distance</a> : real,
    <a href="#fld-orbitcamera.azimuthdeg">azimuthDeg</a> : real,
    <a href="#fld-orbitcamera.elevationdeg">elevationDeg</a> : real,
    <a href="#fld-orbitcamera.projection">projection</a> : projection
  } -&gt; camera
  val <a href="#val-viewmatrix">viewMatrix</a> : camera -&gt; mat4
  val <a href="#val-projmatrix">projMatrix</a> : camera -&gt; mat4
  val <a href="#val-viewprojmatrix">viewProjMatrix</a> : camera -&gt; mat4
  val <a href="#val-projectpoint">projectPoint</a> : mat4 * Geom2d.box -&gt; point3 -&gt; (Geom2d.point * real) option
  val <a href="#val-unprojectray">unprojectRay</a> : mat4 * Geom2d.box -&gt; Geom2d.point -&gt; ray3 option
  val <a href="#val-clipsegmentfrustum">clipSegmentFrustum</a> : mat4 -&gt; point3 * point3 -&gt; (point3 * point3) option
  val <a href="#val-clippolygonfrustum">clipPolygonFrustum</a> : mat4 -&gt; point3 list -&gt; point3 list
  val <a href="#val-cliptrianglefrustum">clipTriangleFrustum</a> : mat4 -&gt; point3 * point3 * point3 -&gt; (point3 * point3 * point3) list
  val <a href="#val-planefromtriangle">planeFromTriangle</a> : point3 * point3 * point3 -&gt; plane3 option
  val <a href="#val-signedplanedist">signedPlaneDist</a> : plane3 * point3 -&gt; real
  val <a href="#val-splitpolygonbyplane">splitPolygonByPlane</a> : plane3 * real -&gt; point3 list -&gt; split_result
  val <a href="#val-splitsegmentbyplane">splitSegmentByPlane</a> : plane3 * real -&gt; point3 * point3 -&gt; {<a href="#fld-splitsegmentbyplane.front">front</a> : (point3 * point3) option, <a href="#fld-splitsegmentbyplane.back">back</a> : (point3 * point3) option}
  val <a href="#val-angle3">angle3</a> : vec3 * vec3 -&gt; real
  val <a href="#val-dihedral3">dihedral3</a> : point3 * point3 * point3 * point3 -&gt; real
  val <a href="#val-rodriguesrotate3">rodriguesRotate3</a> : {<a href="#fld-rodriguesrotate3.pivot">pivot</a> : point3, <a href="#fld-rodriguesrotate3.axis">axis</a> : vec3, <a href="#fld-rodriguesrotate3.anglerad">angleRad</a> : real} -&gt; point3 -&gt; point3
  val <a href="#val-centroid3">centroid3</a> : point3 vector -&gt; point3
  val <a href="#val-kabschalign">kabschAlign</a> : point3 vector * point3 vector -&gt; {
    <a href="#fld-kabschalign.rotation">rotation</a> : mat4,
    <a href="#fld-kabschalign.quat">quat</a> : quat,
    <a href="#fld-kabschalign.translation">translation</a> : vec3,
    <a href="#fld-kabschalign.rmsd">rmsd</a> : real
  }
  val <a href="#val-orient3d">orient3d</a> : point3 * point3 * point3 * point3 -&gt; real
  val <a href="#val-insphere">insphere</a> : point3 * point3 * point3 * point3 * point3 -&gt; real
  val <a href="#val-fromcols4">fromCols4</a> : real vector -&gt; mat4
  val <a href="#val-tocols4">toCols4</a> : mat4 -&gt; real vector
  val <a href="#val-transpose4">transpose4</a> : mat4 -&gt; mat4
  val <a href="#val-det4">det4</a> : mat4 -&gt; real
  val <a href="#val-mat4compose">mat4Compose</a> : {<a href="#fld-mat4compose.translation">translation</a> : vec3, <a href="#fld-mat4compose.rotation">rotation</a> : quat, <a href="#fld-mat4compose.scale">scale</a> : vec3} -&gt; mat4
  val <a href="#val-mat4decompose">mat4Decompose</a> : mat4 -&gt; {<a href="#fld-mat4decompose.translation">translation</a> : vec3, <a href="#fld-mat4decompose.rotation">rotation</a> : quat, <a href="#fld-mat4decompose.scale">scale</a> : vec3} option
  val <a href="#val-normalmatrix4">normalMatrix4</a> : mat4 -&gt; mat4 option
  val <a href="#val-quatfrommat4">quatFromMat4</a> : mat4 -&gt; quat
  val <a href="#val-boxsurfacearea3">boxSurfaceArea3</a> : box3 -&gt; real
  val <a href="#val-boxvolume3">boxVolume3</a> : box3 -&gt; real
  val <a href="#val-trianglenormal3">triangleNormal3</a> : point3 * point3 * point3 -&gt; vec3
  val <a href="#val-trianglearea3">triangleArea3</a> : point3 * point3 * point3 -&gt; real
  val <a href="#val-barycentric3">barycentric3</a> : (point3 * point3 * point3) * point3 -&gt; real * real * real
  val <a href="#val-raybox3">rayBox3</a> : ray3 * box3 * (real * real) -&gt; (real * real) option
  val <a href="#val-raytriangle3">rayTriangle3</a> : {
    <a href="#fld-raytriangle3.ray">ray</a> : ray3,
    <a href="#fld-raytriangle3.v0">v0</a> : point3,
    <a href="#fld-raytriangle3.v1">v1</a> : point3,
    <a href="#fld-raytriangle3.v2">v2</a> : point3,
    <a href="#fld-raytriangle3.tmin">tMin</a> : real,
    <a href="#fld-raytriangle3.tmax">tMax</a> : real,
    <a href="#fld-raytriangle3.cullbackface">cullBackface</a> : bool
  } -&gt; {t : real, u : real, v : real, frontFace : bool} option
  val <a href="#val-closestpointtriangle3">closestPointTriangle3</a> : (point3 * point3 * point3) * point3 -&gt; {
    <a href="#fld-closestpointtriangle3.point">point</a> : point3,
    <a href="#fld-closestpointtriangle3.bary">bary</a> : real * real * real,
    <a href="#fld-closestpointtriangle3.distsq">distSq</a> : real
  }
  val <a href="#val-mat3identity">mat3Identity</a> : mat3
  val <a href="#val-mat3rotx">mat3RotX</a> : real -&gt; mat3
  val <a href="#val-mat3roty">mat3RotY</a> : real -&gt; mat3
  val <a href="#val-mat3rotz">mat3RotZ</a> : real -&gt; mat3
  val <a href="#val-mat3mul">mat3Mul</a> : mat3 * mat3 -&gt; mat3
  val <a href="#val-mat3transpose">mat3Transpose</a> : mat3 -&gt; mat3
  val <a href="#val-mat3applyvec3">mat3ApplyVec3</a> : mat3 * vec3 -&gt; vec3
  val <a href="#val-det3x3">det3x3</a> : mat3 -&gt; real
  val <a href="#val-svd2x2">svd2x2</a> : real * real * real * real -&gt; {
    <a href="#fld-svd2x2.u">u</a> : real * real * real * real,
    <a href="#fld-svd2x2.s1">s1</a> : real,
    <a href="#fld-svd2x2.s2">s2</a> : real,
    <a href="#fld-svd2x2.vt">vt</a> : real * real * real * real
  }
  val <a href="#val-symeigen3x3">symEigen3x3</a> : mat3 -&gt; {
    <a href="#fld-symeigen3x3.values">values</a> : real * real * real,
    <a href="#fld-symeigen3x3.vectors">vectors</a> : mat3
  }
  val <a href="#val-svd3x3">svd3x3</a> : mat3 -&gt; {
    <a href="#fld-svd3x3.u">u</a> : mat3,
    <a href="#fld-svd3x3.s">s</a> : real * real * real,
    <a href="#fld-svd3x3.vt">vt</a> : mat3
  }
end
</pre>

## Types

### <a name="type-point3"></a>`point3`

```sml
type point3 = {x : real, y : real, z : real}
```

A 3D Cartesian point with `(x, y, z)` coordinates.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-point3.x"></a>`x` | `real` |  |
| <a name="fld-point3.y"></a>`y` | `real` |  |
| <a name="fld-point3.z"></a>`z` | `real` |  |

### <a name="type-vec3"></a>`vec3`

```sml
type vec3 = {dx : real, dy : real, dz : real}
```

A 3D displacement, direction, or normal vector `(dx, dy, dz)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-vec3.dx"></a>`dx` | `real` |  |
| <a name="fld-vec3.dy"></a>`dy` | `real` |  |
| <a name="fld-vec3.dz"></a>`dz` | `real` |  |

### <a name="type-box3"></a>`box3`

```sml
type box3 = {minX : real, minY : real, minZ : real, maxX : real, maxY : real, maxZ : real}
```

A non-empty 3D axis-aligned bounding box `[minX, maxX] x [minY, maxY] x [minZ, maxZ]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-box3.minx"></a>`minX` | `real` |  |
| <a name="fld-box3.miny"></a>`minY` | `real` |  |
| <a name="fld-box3.minz"></a>`minZ` | `real` |  |
| <a name="fld-box3.maxx"></a>`maxX` | `real` |  |
| <a name="fld-box3.maxy"></a>`maxY` | `real` |  |
| <a name="fld-box3.maxz"></a>`maxZ` | `real` |  |

### <a name="type-bbox3"></a>`bbox3`

```sml
datatype bbox3 =
    EmptyBox3
  | Box3 of box3
```

A 3D axis-aligned bounding box that may be empty, forming a monoid under [`unionBox3`](#val-unionbox3).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-emptybox3"></a>`EmptyBox3` |  | the empty 3D bounding box, identity for [`unionBox3`](#val-unionbox3) |
| <a name="con-box3"></a>`Box3` | `box3` | a non-empty 3D bounding box |

### <a name="type-quat"></a>`quat`

```sml
type quat = {w : real, x : real, y : real, z : real}
```

A quaternion `w + x*i + y*j + z*k` representing 3D orientations when unit-length.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quat.w"></a>`w` | `real` |  |
| <a name="fld-quat.x"></a>`x` | `real` |  |
| <a name="fld-quat.y"></a>`y` | `real` |  |
| <a name="fld-quat.z"></a>`z` | `real` |  |

### <a name="type-plane3"></a>`plane3`

```sml
type plane3 = {normal : vec3, d : real}
```

A 3D plane satisfying `dot3 (normal, p) + d = 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-plane3.normal"></a>`normal` | `vec3` |  |
| <a name="fld-plane3.d"></a>`d` | `real` |  |

### <a name="type-ray3"></a>`ray3`

```sml
type ray3 = {origin : point3, dir : vec3}
```

A 3D ray starting at `origin` and extending along unit direction `dir`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ray3.origin"></a>`origin` | `point3` |  |
| <a name="fld-ray3.dir"></a>`dir` | `vec3` |  |

### <a name="type-mat4"></a>`mat4`

```sml
type mat4
```

A column-major 4x4 homogeneous transformation matrix operating on column vectors.

### <a name="type-mat3"></a>`mat3`

```sml
type mat3 = (real * real * real) * (real * real * real) * (real * real * real)
```

A row-major 3x3 real matrix represented as a triple of row triples `((r0c0, r0c1, r0c2), (r1c0, r1c1, r1c2), (r2c0, r2c1, r2c2))`.

### <a name="type-projection"></a>`projection`

```sml
datatype projection =
    Perspective of {fovYRad : real, aspect : real, near : real, far : real}
  | Orthographic of {left : real, right : real, bottom : real, top : real, near : real, far : real}
  | Isometric of {scale : real, aspect : real, near : real, far : real}
```

Camera projection models mapping eye space to OpenGL symmetric NDC `[-1, 1]^3`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-perspective"></a>`Perspective` | `{fovYRad : real, aspect : real, near : real, far : real}` | perspective frustum with vertical field of view `fovYRad`, `aspect`, and `0 < near < far` |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-perspective.fovyrad"></a>`fovYRad` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-perspective.aspect"></a>`aspect` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-perspective.near"></a>`near` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-perspective.far"></a>`far` | `real` |  |
| <a name="con-orthographic"></a>`Orthographic` | `{left : real, right : real, bottom : real, top : real, near : real, far : real}` | parallel orthographic box `[left, right] x [bottom, top] x [-far, -near]` |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-orthographic.left"></a>`left` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-orthographic.right"></a>`right` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-orthographic.bottom"></a>`bottom` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-orthographic.top"></a>`top` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-orthographic.near"></a>`near` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-orthographic.far"></a>`far` | `real` |  |
| <a name="con-isometric"></a>`Isometric` | `{scale : real, aspect : real, near : real, far : real}` | symmetric parallel box with half-height `scale`, half-width `scale * aspect`, and `[near, far]` |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-isometric.scale"></a>`scale` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-isometric.aspect"></a>`aspect` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-isometric.near"></a>`near` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-isometric.far"></a>`far` | `real` |  |

### <a name="type-camera"></a>`camera`

```sml
type camera = {
  eye : point3,
  target : point3,
  up : vec3,
  projection : projection
}
```

A right-handed 3D camera with eye position, look target, up hint, and projection.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-camera.eye"></a>`eye` | `point3` |  |
| <a name="fld-camera.target"></a>`target` | `point3` |  |
| <a name="fld-camera.up"></a>`up` | `vec3` |  |
| <a name="fld-camera.projection"></a>`projection` | `projection` |  |

### <a name="type-split_result"></a>`split_result`

```sml
datatype split_result =
    AllFront
  | AllBack
  | AllCoplanar
  | Split of {front : point3 list, back : point3 list}
```

Classification and split output of a 3D polygon tested against a splitting plane.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-allfront"></a>`AllFront` |  | all vertices lie on the front side or within tolerance of the plane |
| <a name="con-allback"></a>`AllBack` |  | all vertices lie on the back side or within tolerance of the plane |
| <a name="con-allcoplanar"></a>`AllCoplanar` |  | all vertices lie within tolerance of the plane |
| <a name="con-split"></a>`Split` | `{front : point3 list, back : point3 list}` | polygon straddles the plane and splits into `front` and `back` polygons |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-split.front"></a>`front` | `point3 list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-split.back"></a>`back` | `point3 list` |  |

## Constants, points, and vectors

### <a name="val-origin3"></a>`origin3`

```sml
val origin3 : point3
```

The 3D origin point `(0.0, 0.0, 0.0)`.

**Example** `Real.== (#x origin3, 0.0) andalso Real.== (#y origin3, 0.0) andalso Real.== (#z origin3, 0.0)`

### <a name="val-zerovec3"></a>`zeroVec3`

```sml
val zeroVec3 : vec3
```

The zero 3D vector `(0.0, 0.0, 0.0)`.

**Example** `Real.== (norm3 zeroVec3, 0.0)`

### <a name="val-unitx"></a>`unitX`

```sml
val unitX : vec3
```

The unit vector along the positive X axis `(1.0, 0.0, 0.0)`.

**Example** `Real.== (#dx unitX, 1.0) andalso Real.== (norm3 unitX, 1.0)`

### <a name="val-unity"></a>`unitY`

```sml
val unitY : vec3
```

The unit vector along the positive Y axis `(0.0, 1.0, 0.0)`.

**Example** `Real.== (#dy unitY, 1.0) andalso Real.== (norm3 unitY, 1.0)`

### <a name="val-unitz"></a>`unitZ`

```sml
val unitZ : vec3
```

The unit vector along the positive Z axis `(0.0, 0.0, 1.0)`.

**Example** `Real.== (#dz unitZ, 1.0) andalso Real.== (norm3 unitZ, 1.0)`

### <a name="val-pt3"></a>`pt3`

```sml
val pt3 : real * real * real -> point3
```

`pt3 (x, y, z)` constructs the 3D point `{x = x, y = y, z = z}`.

**Example** `Real.== (#z (pt3 (1.0, 2.0, 3.0)), 3.0)`

### <a name="val-vec3"></a>`vec3`

```sml
val vec3 : real * real * real -> vec3
```

`vec3 (dx, dy, dz)` constructs the 3D vector `{dx = dx, dy = dy, dz = dz}`.

**Example** `Real.== (#dy (vec3 (1.0, ~2.0, 3.0)), ~2.0)`

### <a name="val-add3"></a>`add3`

```sml
val add3 : point3 * vec3 -> point3
```

`add3 (p, v)` translates point `p` by displacement vector `v`.

**Example** `Real.== (#z (add3 (pt3 (1.0, 2.0, 3.0), vec3 (4.0, 5.0, 6.0))), 9.0)`

### <a name="val-sub3"></a>`sub3`

```sml
val sub3 : point3 * vec3 -> point3
```

`sub3 (p, v)` translates point `p` by the negation of vector `v`.

**Example** `Real.== (#x (sub3 (pt3 (5.0, 4.0, 3.0), vec3 (2.0, 1.0, 1.0))), 3.0)`

### <a name="val-diff3"></a>`diff3`

```sml
val diff3 : point3 * point3 -> vec3
```

`diff3 (p1, p2)` is the displacement vector `p1 - p2` from `p2` to `p1`.

**Example** `Real.== (#dx (diff3 (pt3 (5.0, 2.0, 1.0), pt3 (2.0, 2.0, 1.0))), 3.0)`

### <a name="val-subpt3"></a>`subPt3`

```sml
val subPt3 : point3 * point3 -> vec3
```

`subPt3 (p1, p2)` is an alias for [`diff3`](#val-diff3), matching [`Geom2d.subPt`](../../geom2d/sig/GEOM2D.md#val-subpt).

**Example** `Real.== (#dx (subPt3 (pt3 (5.0, 2.0, 1.0), pt3 (2.0, 2.0, 1.0))), 3.0)`

### <a name="val-addvec3"></a>`addVec3`

```sml
val addVec3 : vec3 * vec3 -> vec3
```

`addVec3 (u, v)` is the componentwise sum `u + v`.

**Example** `Real.== (#dz (addVec3 (vec3 (1.0, 2.0, 3.0), vec3 (4.0, 5.0, 6.0))), 9.0)`

### <a name="val-subvec3"></a>`subVec3`

```sml
val subVec3 : vec3 * vec3 -> vec3
```

`subVec3 (u, v)` is the componentwise difference `u - v`.

**Example** `Real.== (#dy (subVec3 (vec3 (5.0, 7.0, 9.0), vec3 (1.0, 2.0, 3.0))), 5.0)`

### <a name="val-negvec3"></a>`negVec3`

```sml
val negVec3 : vec3 -> vec3
```

`negVec3 v` negates all three components of `v`.

**Example** `Real.== (#dx (negVec3 (vec3 (3.0, ~4.0, 5.0))), ~3.0)`

### <a name="val-scale3"></a>`scale3`

```sml
val scale3 : real * vec3 -> vec3
```

`scale3 (s, v)` multiplies all three components of `v` by scalar `s`.

**Example** `Real.== (#dz (scale3 (2.5, vec3 (1.0, 2.0, 4.0))), 10.0)`

### <a name="val-dot3"></a>`dot3`

```sml
val dot3 : vec3 * vec3 -> real
```

`dot3 (u, v)` is the Euclidean inner product `u.dx * v.dx + u.dy * v.dy + u.dz * v.dz`.

**Example** `Real.== (dot3 (vec3 (1.0, 2.0, 3.0), vec3 (4.0, 5.0, 6.0)), 32.0)`

### <a name="val-cross3"></a>`cross3`

```sml
val cross3 : vec3 * vec3 -> vec3
```

`cross3 (u, v)` is the right-handed 3D cross product `u x v`.

**Example** `Real.== (#dz (cross3 (unitX, unitY)), 1.0)`

### <a name="val-normsq3"></a>`normSq3`

```sml
val normSq3 : vec3 -> real
```

`normSq3 v` is the squared Euclidean length `dot3 (v, v)`.

**Example** `Real.== (normSq3 (vec3 (2.0, 3.0, 6.0)), 49.0)`

### <a name="val-norm3"></a>`norm3`

```sml
val norm3 : vec3 -> real
```

`norm3 v` is the Euclidean length of `v`, scaled to avoid overflow and underflow.

**Example** `Real.== (norm3 (vec3 (2.0, 3.0, 6.0)), 7.0)`

### <a name="val-normalize3"></a>`normalize3`

```sml
val normalize3 : vec3 -> vec3
```

`normalize3 v` returns the unit vector in the direction of `v`, or [`zeroVec3`](#val-zerovec3) when zero or non-finite.

**Example** `Real.abs (norm3 (normalize3 (vec3 (3.0, 4.0, 12.0))) - 1.0) < 1.0e~12`

### <a name="val-dist3"></a>`dist3`

```sml
val dist3 : point3 * point3 -> real
```

`dist3 (p1, p2)` is the Euclidean distance between `p1` and `p2`.

**Example** `Real.== (dist3 (pt3 (1.0, 2.0, 3.0), pt3 (3.0, 5.0, 9.0)), 7.0)`

### <a name="val-lerp3"></a>`lerp3`

```sml
val lerp3 : point3 * point3 * real -> point3
```

`lerp3 (p0, p1, t)` linearly interpolates between `p0` at `t = 0.0` and `p1` at `t = 1.0`.

**Example** `Real.== (#z (lerp3 (pt3 (0.0, 0.0, 0.0), pt3 (4.0, 8.0, 12.0), 0.25)), 3.0)`

### <a name="val-lerppt3"></a>`lerpPt3`

```sml
val lerpPt3 : real -> point3 * point3 -> point3
```

`lerpPt3 t (p0, p1)` is the curried alias for [`lerp3`](#val-lerp3), matching [`Geom2d.lerpPt`](../../geom2d/sig/GEOM2D.md#val-lerppt).

**Example** `Real.== (#z (lerpPt3 0.25 (pt3 (0.0, 0.0, 0.0), pt3 (4.0, 8.0, 12.0))), 3.0)`

## 3D axis-aligned bounding boxes

### <a name="val-emptybox3"></a>`emptyBox3`

```sml
val emptyBox3 : bbox3
```

The empty 3D bounding box [`EmptyBox3`](#con-emptybox3), left and right identity of [`unionBox3`](#val-unionbox3).

**Example** `case emptyBox3 of EmptyBox3 => true | Box3 _ => false`

### <a name="val-pointbox3"></a>`pointBox3`

```sml
val pointBox3 : point3 -> bbox3
```

`pointBox3 p` returns the degenerate [`Box3`](#con-box3) whose minimum and maximum corners both equal `p`.

**Example** `case pointBox3 (pt3 (1.0, 2.0, 3.0)) of Box3 b => Real.== (#minZ b, 3.0) andalso Real.== (#maxZ b, 3.0) | EmptyBox3 => false`

### <a name="val-boxfrompoints3"></a>`boxFromPoints3`

```sml
val boxFromPoints3 : point3 list -> bbox3
```

`boxFromPoints3 pts` returns the tightest [`bbox3`](#type-bbox3) enclosing `pts`, or [`EmptyBox3`](#con-emptybox3) if empty.

**Example** `case boxFromPoints3 [pt3 (1.0, 2.0, 3.0), pt3 (~1.0, 5.0, 0.0)] of Box3 b => Real.== (#minX b, ~1.0) | EmptyBox3 => false`

### <a name="val-unionbox3"></a>`unionBox3`

```sml
val unionBox3 : bbox3 * bbox3 -> bbox3
```

`unionBox3 (a, b)` is the monoidal union of two possibly empty 3D bounding boxes.

**Example** `case unionBox3 (pointBox3 (pt3 (1.0, 2.0, 3.0)), pointBox3 (pt3 (~1.0, 5.0, 0.0))) of Box3 b => Real.== (#minX b, ~1.0) andalso Real.== (#maxY b, 5.0) | EmptyBox3 => false`

### <a name="val-unionbbox3"></a>`unionBBox3`

```sml
val unionBBox3 : bbox3 * bbox3 -> bbox3
```

`unionBBox3 (a, b)` is an alias for [`unionBox3`](#val-unionbox3), matching [`Geom2d.unionBBox`](../../geom2d/sig/GEOM2D.md#val-unionbbox).

**Example** `case unionBBox3 (emptyBox3, pointBox3 (pt3 (1.0, 2.0, 3.0))) of Box3 b => Real.== (#minZ b, 3.0) | EmptyBox3 => false`

### <a name="val-intersectbox3"></a>`intersectBox3`

```sml
val intersectBox3 : box3 * box3 -> box3 option
```

`intersectBox3 (a, b)` returns the intersection of two boxes, or `NONE` if disjoint.

**Example** `case intersectBox3 ({minX = 0.0, minY = 0.0, minZ = 0.0, maxX = 4.0, maxY = 4.0, maxZ = 4.0}, {minX = 2.0, minY = 1.0, minZ = 3.0, maxX = 6.0, maxY = 3.0, maxZ = 5.0}) of SOME b => Real.== (#minX b, 2.0) andalso Real.== (#maxZ b, 4.0) | NONE => false`

### <a name="val-padbox3"></a>`padBox3`

```sml
val padBox3 : real -> box3 -> box3
```

`padBox3 d b` expands (or shrinks when negative) `b` by `d` on every face.

**Example** `Real.== (#maxX (padBox3 1.0 {minX = 0.0, minY = 0.0, minZ = 0.0, maxX = 2.0, maxY = 2.0, maxZ = 2.0}), 3.0)`

### <a name="val-padbbox3"></a>`padBBox3`

```sml
val padBBox3 : real -> bbox3 -> bbox3
```

`padBBox3 d bb` pads [`Box3`](#con-box3) by `d` and preserves [`EmptyBox3`](#con-emptybox3), matching [`Geom2d.padBBox`](../../geom2d/sig/GEOM2D.md#val-padbbox).

**Example** `case padBBox3 1.0 emptyBox3 of EmptyBox3 => true | Box3 _ => false`

### <a name="val-containspoint3"></a>`containsPoint3`

```sml
val containsPoint3 : box3 * point3 -> bool
```

`containsPoint3 (b, p)` tests whether `p` lies inside or on the boundary of `b`.

**Example** `containsPoint3 ({minX = 0.0, minY = 0.0, minZ = 0.0, maxX = 2.0, maxY = 2.0, maxZ = 2.0}, pt3 (1.0, 2.0, 0.0))`

### <a name="val-expandbox3"></a>`expandBox3`

```sml
val expandBox3 : bbox3 * point3 -> bbox3
```

`expandBox3 (bb, p)` returns the smallest [`bbox3`](#type-bbox3) containing both `bb` and point `p`.

**Example** `case expandBox3 (emptyBox3, pt3 (4.0, 5.0, 6.0)) of Box3 b => Real.== (#maxX b, 4.0) | EmptyBox3 => false`

### <a name="val-boxcenter3"></a>`boxCenter3`

```sml
val boxCenter3 : box3 -> point3
```

`boxCenter3 b` returns the midpoint of bounding box `b`.

**Example** `Real.== (#y (boxCenter3 {minX = 0.0, minY = 2.0, minZ = 4.0, maxX = 2.0, maxY = 6.0, maxZ = 8.0}), 4.0)`

## Unit quaternions

### <a name="val-quatidentity"></a>`quatIdentity`

```sml
val quatIdentity : quat
```

The identity unit quaternion `{w = 1.0, x = 0.0, y = 0.0, z = 0.0}`.

**Example** `Real.== (#w quatIdentity, 1.0) andalso Real.== (#x quatIdentity, 0.0)`

### <a name="val-quatnormalize"></a>`quatNormalize`

```sml
val quatNormalize : quat -> quat
```

`quatNormalize q` normalizes `q` to unit length, returning [`quatIdentity`](#val-quatidentity) if zero or non-finite.

**Example** `let val q = quatNormalize {w = 0.0, x = 3.0, y = 4.0, z = 0.0} in Real.abs (#x q - 0.6) < 1.0e~12 andalso Real.abs (#y q - 0.8) < 1.0e~12 end`

### <a name="val-quatfromaxisangle"></a>`quatFromAxisAngle`

```sml
val quatFromAxisAngle : vec3 * real -> quat
```

`quatFromAxisAngle (axis, angleRad)` builds the unit quaternion rotating by `angleRad` about `axis`.

Returns [`quatIdentity`](#val-quatidentity) when `axis` has zero length.

**Example** `let val q = quatFromAxisAngle (unitZ, Math.pi / 2.0) val v = quatRotateVec (q, unitX) in Real.abs (#dx v) < 1.0e~12 andalso Real.abs (#dy v - 1.0) < 1.0e~12 end`

### <a name="val-quatmul"></a>`quatMul`

```sml
val quatMul : quat * quat -> quat
```

`quatMul (q1, q2)` computes the Hamilton product `q1 * q2`.

Rotating a vector by `quatMul (q1, q2)` applies `q2` first and then `q1`.

**Example** `let val q = quatFromAxisAngle (unitZ, Math.pi / 2.0) val v = quatRotateVec (quatMul (q, q), unitX) in Real.abs (#dx v + 1.0) < 1.0e~12 end`

### <a name="val-quatconj"></a>`quatConj`

```sml
val quatConj : quat -> quat
```

`quatConj q` returns the conjugate `{w = #w q, x = ~(#x q), y = ~(#y q), z = ~(#z q)}`.

**Example** `Real.== (#z (quatConj {w = 1.0, x = 2.0, y = 3.0, z = 4.0}), ~4.0)`

### <a name="val-quatrotatevec"></a>`quatRotateVec`

```sml
val quatRotateVec : quat * vec3 -> vec3
```

`quatRotateVec (q, v)` rotates vector `v` by unit quaternion `q` (normalizing `q` first).

**Example** `let val v = quatRotateVec (quatFromAxisAngle (unitX, Math.pi / 2.0), unitY) in Real.abs (#dz v - 1.0) < 1.0e~12 end`

### <a name="val-quatslerp"></a>`quatSlerp`

```sml
val quatSlerp : quat * quat * real -> quat
```

`quatSlerp (q0, q1, t)` performs shortest-arc spherical linear interpolation between `q0` and `q1`.

Negates `q1` when `q0 . q1 < 0` to follow the shorter great-circle arc and falls back to normalized linear interpolation when `cos Omega > 0.9995`.

**Example** `let val q = quatSlerp (quatIdentity, quatFromAxisAngle (unitZ, Math.pi / 2.0), 0.5) val v = quatRotateVec (q, unitX) in Real.abs (#dx v - Math.sqrt 0.5) < 1.0e~12 end`

### <a name="val-quattomat4"></a>`quatToMat4`

```sml
val quatToMat4 : quat -> mat4
```

`quatToMat4 q` converts unit quaternion `q` to its equivalent 4x4 rotation matrix.

**Example** `let val m = quatToMat4 (quatFromAxisAngle (unitY, Math.pi / 2.0)) val v = transformVec4 (m, unitZ) in Real.abs (#dx v - 1.0) < 1.0e~12 end`

## Column-major 4x4 homogeneous transforms

### <a name="val-identity4"></a>`identity4`

```sml
val identity4 : mat4
```

The 4x4 identity matrix.

**Example** `Real.== (#x (transformPoint4 (identity4, pt3 (3.0, 4.0, 5.0))), 3.0)`

### <a name="val-translate4"></a>`translate4`

```sml
val translate4 : real * real * real -> mat4
```

`translate4 (tx, ty, tz)` builds the 4x4 translation matrix shifting points by `(tx, ty, tz)`.

**Example** `Real.== (#z (transformPoint4 (translate4 (1.0, 2.0, 3.0), pt3 (4.0, 5.0, 6.0))), 9.0)`

### <a name="val-scale4"></a>`scale4`

```sml
val scale4 : real * real * real -> mat4
```

`scale4 (sx, sy, sz)` builds the 4x4 scaling matrix multiplying axes by `(sx, sy, sz)`.

**Example** `Real.== (#y (transformPoint4 (scale4 (2.0, 3.0, 4.0), pt3 (1.0, 2.0, 3.0))), 6.0)`

### <a name="val-rotatex4"></a>`rotateX4`

```sml
val rotateX4 : real -> mat4
```

`rotateX4 rad` builds the right-handed 4x4 rotation matrix by `rad` radians around `+X`.

**Example** `Real.abs (#dz (transformVec4 (rotateX4 (Math.pi / 2.0), unitY)) - 1.0) < 1.0e~12`

### <a name="val-rotatey4"></a>`rotateY4`

```sml
val rotateY4 : real -> mat4
```

`rotateY4 rad` builds the right-handed 4x4 rotation matrix by `rad` radians around `+Y`.

**Example** `Real.abs (#dx (transformVec4 (rotateY4 (Math.pi / 2.0), unitZ)) - 1.0) < 1.0e~12`

### <a name="val-rotatez4"></a>`rotateZ4`

```sml
val rotateZ4 : real -> mat4
```

`rotateZ4 rad` builds the right-handed 4x4 rotation matrix by `rad` radians around `+Z`.

**Example** `Real.abs (#dy (transformVec4 (rotateZ4 (Math.pi / 2.0), unitX)) - 1.0) < 1.0e~12`

### <a name="val-mul4"></a>`mul4`

```sml
val mul4 : mat4 * mat4 -> mat4
```

`mul4 (a, b)` multiplies 4x4 matrices `a` and `b` so `b` applies first and `a` applies second.

**Example** `Real.== (#x (transformPoint4 (mul4 (translate4 (10.0, 0.0, 0.0), scale4 (2.0, 2.0, 2.0)), pt3 (3.0, 0.0, 0.0))), 16.0)`

### <a name="val-invert4"></a>`invert4`

```sml
val invert4 : mat4 -> mat4 option
```

`invert4 m` returns `SOME mInv` such that `mul4 (m, mInv) = identity4`, or `NONE` if singular.

Uses Gauss-Jordan elimination with partial pivoting and returns `NONE` when `|det m| < 1e~12` or any entry is non-finite.

**Example** `not (isSome (invert4 (scale4 (1.0, 0.0, 1.0))))`

### <a name="val-inverse4"></a>`inverse4`

```sml
val inverse4 : mat4 -> mat4 option
```

`inverse4 m` is an alias for [`invert4`](#val-invert4), matching [`Geom2d.inverse`](../../geom2d/sig/GEOM2D.md#val-inverse).

**Example** `not (isSome (inverse4 (scale4 (1.0, 0.0, 1.0))))`

### <a name="val-transformpoint4"></a>`transformPoint4`

```sml
val transformPoint4 : mat4 * point3 -> point3
```

`transformPoint4 (m, p)` applies `m` to homogeneous point `(x, y, z, 1)` and divides by `w`.

For affine transforms `w = 1.0`; if `|w| <= 1e~15`, division is skipped.

**Example** `Real.== (#y (transformPoint4 (translate4 (1.0, 2.0, 3.0), pt3 (10.0, 20.0, 30.0))), 22.0)`

### <a name="val-applypoint4"></a>`applyPoint4`

```sml
val applyPoint4 : mat4 * point3 -> point3
```

`applyPoint4 (m, p)` is an alias for [`transformPoint4`](#val-transformpoint4), matching [`Geom2d.applyPoint`](../../geom2d/sig/GEOM2D.md#val-applypoint).

**Example** `Real.== (#y (applyPoint4 (translate4 (1.0, 2.0, 3.0), pt3 (10.0, 20.0, 30.0))), 22.0)`

### <a name="val-transformvec4"></a>`transformVec4`

```sml
val transformVec4 : mat4 * vec3 -> vec3
```

`transformVec4 (m, v)` applies the upper-left 3x3 linear part of `m` to `v`, ignoring translation.

**Example** `Real.== (#dx (transformVec4 (translate4 (99.0, 99.0, 99.0), vec3 (2.0, 3.0, 4.0))), 2.0)`

### <a name="val-applyvec4"></a>`applyVec4`

```sml
val applyVec4 : mat4 * vec3 -> vec3
```

`applyVec4 (m, v)` is an alias for [`transformVec4`](#val-transformvec4), matching [`Geom2d.applyVec`](../../geom2d/sig/GEOM2D.md#val-applyvec).

**Example** `Real.== (#dx (applyVec4 (translate4 (99.0, 99.0, 99.0), vec3 (2.0, 3.0, 4.0))), 2.0)`

### <a name="val-transformhomogeneous4"></a>`transformHomogeneous4`

```sml
val transformHomogeneous4 : mat4 * point3 -> real * real * real * real
```

`transformHomogeneous4 (m, p)` multiplies `m` by `(x, y, z, 1.0)` and returns `(xc, yc, zc, wc)`.

**Example** `let val (x, y, z, w) = transformHomogeneous4 (translate4 (1.0, 2.0, 3.0), pt3 (4.0, 5.0, 6.0)) in Real.== (x, 5.0) andalso Real.== (w, 1.0) end`

## Cameras and projections

### <a name="val-lookat"></a>`lookAt`

```sml
val lookAt : {eye : point3, target : point3, up : vec3} -> mat4
```

`lookAt cfg` builds a right-handed view matrix looking from `eye` toward `target` along `-Z`.

Handles degenerate parallel `up` vectors by selecting an orthogonal fallback axis.

**Example** `let val v = lookAt {eye = pt3 (0.0, 0.0, 5.0), target = origin3, up = unitY} val p = transformPoint4 (v, origin3) in Real.abs (#z p + 5.0) < 1.0e~12 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lookat.eye"></a>`eye` | `point3` |  |
| <a name="fld-lookat.target"></a>`target` | `point3` |  |
| <a name="fld-lookat.up"></a>`up` | `vec3` |  |

### <a name="val-orbitcamera"></a>`orbitCamera`

```sml
val orbitCamera : {
  target : point3,
  distance : real,
  azimuthDeg : real,
  elevationDeg : real,
  projection : projection
} -> camera
```

`orbitCamera cfg` places a Z-up spherical orbit camera around `target` at `distance`.

Clamps `elevationDeg` to `[~89.9, 89.9]` so the right vector never degenerates at the poles.

**Example** `let val c = orbitCamera {target = origin3, distance = 10.0, azimuthDeg = 0.0, elevationDeg = 95.0, projection = Isometric {scale = 5.0, aspect = 1.0, near = 0.1, far = 100.0}} in Real.abs (dist3 (#eye c, origin3) - 10.0) < 1.0e~9 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-orbitcamera.target"></a>`target` | `point3` |  |
| <a name="fld-orbitcamera.distance"></a>`distance` | `real` |  |
| <a name="fld-orbitcamera.azimuthdeg"></a>`azimuthDeg` | `real` |  |
| <a name="fld-orbitcamera.elevationdeg"></a>`elevationDeg` | `real` |  |
| <a name="fld-orbitcamera.projection"></a>`projection` | `projection` |  |

### <a name="val-viewmatrix"></a>`viewMatrix`

```sml
val viewMatrix : camera -> mat4
```

`viewMatrix cam` returns the right-handed [`lookAt`](#val-lookat) view matrix of `cam`.

**Example** `let val c = {eye = pt3 (0.0, 0.0, 4.0), target = origin3, up = unitY, projection = Isometric {scale = 2.0, aspect = 1.0, near = 1.0, far = 10.0}} in Real.abs (#z (transformPoint4 (viewMatrix c, #eye c))) < 1.0e~12 end`

### <a name="val-projmatrix"></a>`projMatrix`

```sml
val projMatrix : camera -> mat4
```

`projMatrix cam` returns the OpenGL symmetric NDC `[-1, 1]^3` projection matrix of `cam`.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if any projection parameter is non-finite, if [`Perspective`](#con-perspective) violates `0 < fovYRad < pi`, `aspect > 0`, or `0 < near < far`, if [`Orthographic`](#con-orthographic) has `left = right`, `bottom = top`, or `near = far`, if [`Isometric`](#con-isometric) has `scale <= 0`, `aspect <= 0`, or `near = far`, or if any entry of the resulting matrix overflows.

**Example** `let val c = {eye = pt3 (0.0, 0.0, 5.0), target = origin3, up = unitY, projection = Perspective {fovYRad = Math.pi / 2.0, aspect = 1.0, near = 1.0, far = 10.0}} val p = transformPoint4 (projMatrix c, pt3 (0.0, 0.0, ~1.0)) in Real.abs (#z p + 1.0) < 1.0e~12 end`

### <a name="val-viewprojmatrix"></a>`viewProjMatrix`

```sml
val viewProjMatrix : camera -> mat4
```

`viewProjMatrix cam` returns `mul4 (projMatrix cam, viewMatrix cam)`.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `projMatrix cam` raises [`Domain`](../../basis/sig/GENERAL.md#exn-domain).

**Example** `let val c = {eye = pt3 (0.0, 0.0, 5.0), target = origin3, up = unitY, projection = Perspective {fovYRad = Math.pi / 2.0, aspect = 1.0, near = 1.0, far = 10.0}} val p = transformPoint4 (viewProjMatrix c, pt3 (0.0, 0.0, 4.0)) in Real.abs (#z p + 1.0) < 1.0e~12 end`

## Viewport projection, unprojection, and 6-plane frustum clipping

### <a name="val-projectpoint"></a>`projectPoint`

```sml
val projectPoint : mat4 * Geom2d.box -> point3 -> (Geom2d.point * real) option
```

`projectPoint (vp, viewport) p` projects `p` into top-down `viewport` coordinates and NDC depth.

Returns `NONE` if the clip-space `w` coordinate is `<= 1e~12` or non-finite. NDC `y = 1.0` maps to `minY` and `y = ~1.0` maps to `maxY`.

**Example** `let val c = {eye = pt3 (0.0, 0.0, 5.0), target = origin3, up = unitY, projection = Perspective {fovYRad = Math.pi / 2.0, aspect = 1.0, near = 1.0, far = 10.0}} val vp = viewProjMatrix c val box = {minX = 0.0, minY = 0.0, maxX = 100.0, maxY = 100.0} in case projectPoint (vp, box) origin3 of SOME (q, _) => Real.abs (#x q - 50.0) < 1.0e~12 andalso Real.abs (#y q - 50.0) < 1.0e~12 | NONE => false end`

### <a name="val-unprojectray"></a>`unprojectRay`

```sml
val unprojectRay : mat4 * Geom2d.box -> Geom2d.point -> ray3 option
```

`unprojectRay (vp, viewport) pt` casts a world-space ray from the near plane through `pt`.

Exact inverse of [`projectPoint`](#val-projectpoint) for invertible `vp` and non-degenerate `viewport`; returns `NONE` if `vp` is singular or `viewport` has zero width or height.

**Example** `let val c = {eye = pt3 (0.0, 0.0, 5.0), target = origin3, up = unitY, projection = Perspective {fovYRad = Math.pi / 2.0, aspect = 1.0, near = 1.0, far = 10.0}} val vp = viewProjMatrix c val box = {minX = 0.0, minY = 0.0, maxX = 100.0, maxY = 100.0} in case unprojectRay (vp, box) (Geom2d.pt (50.0, 50.0)) of SOME r => Real.abs (#dz (#dir r) + 1.0) < 1.0e~12 | NONE => false end`

### <a name="val-clipsegmentfrustum"></a>`clipSegmentFrustum`

```sml
val clipSegmentFrustum : mat4 -> point3 * point3 -> (point3 * point3) option
```

`clipSegmentFrustum vp (a, b)` clips segment `(a, b)` against all 6 homogeneous frustum planes.

Uses homogeneous Liang-Barsky strictly before perspective division and returns the clipped world-space endpoints, or `NONE` if completely outside.

**Example** `let val c = {eye = pt3 (0.0, 0.0, 5.0), target = origin3, up = unitY, projection = Perspective {fovYRad = Math.pi / 2.0, aspect = 1.0, near = 1.0, far = 10.0}} in case clipSegmentFrustum (viewProjMatrix c) (pt3 (0.0, 0.0, 10.0), pt3 (0.0, 0.0, 0.0)) of SOME (a, b) => Real.abs (#z a - 4.0) < 1.0e~12 andalso Real.abs (#z b) < 1.0e~12 | NONE => false end`

### <a name="val-clippolygonfrustum"></a>`clipPolygonFrustum`

```sml
val clipPolygonFrustum : mat4 -> point3 list -> point3 list
```

`clipPolygonFrustum vp pts` clips polygon `pts` against all 6 homogeneous frustum planes.

Applies 4D Sutherland-Hodgman before perspective division and returns the surviving world-space polygon vertices, or `[]` if fewer than 3 vertices remain.

**Example** `let val c = {eye = pt3 (0.0, 0.0, 5.0), target = origin3, up = unitY, projection = Perspective {fovYRad = Math.pi / 2.0, aspect = 1.0, near = 1.0, far = 10.0}} in List.length (clipPolygonFrustum (viewProjMatrix c) [pt3 (~0.5, ~0.5, 0.0), pt3 (0.5, ~0.5, 0.0), pt3 (0.0, 0.5, 0.0)]) = 3 end`

### <a name="val-cliptrianglefrustum"></a>`clipTriangleFrustum`

```sml
val clipTriangleFrustum : mat4 -> point3 * point3 * point3 -> (point3 * point3 * point3) list
```

`clipTriangleFrustum vp (a, b, c)` clips triangle `(a, b, c)` to the frustum and fan-triangulates it.

Handles near-plane crossing triangles (`wc <= 0`) without perspective blowups and preserves counter-clockwise winding.

**Example** `let val c = {eye = pt3 (0.0, 0.0, 5.0), target = origin3, up = unitY, projection = Perspective {fovYRad = Math.pi / 2.0, aspect = 1.0, near = 1.0, far = 10.0}} in List.length (clipTriangleFrustum (viewProjMatrix c) (pt3 (~0.5, ~0.5, 0.0), pt3 (0.5, ~0.5, 0.0), pt3 (0.0, 0.5, 0.0))) = 1 end`

## 3D planes and BSP plane splitting

### <a name="val-planefromtriangle"></a>`planeFromTriangle`

```sml
val planeFromTriangle : point3 * point3 * point3 -> plane3 option
```

`planeFromTriangle (a, b, c)` computes the unit-normal plane of triangle `(a, b, c)`.

Uses right-handed normal `normalize3 (cross3 (diff3 (b, a), diff3 (c, a)))` and returns `NONE` for degenerate or collinear triangles.

**Example** `case planeFromTriangle (origin3, pt3 (1.0, 0.0, 0.0), pt3 (0.0, 1.0, 0.0)) of SOME pl => Real.abs (#dz (#normal pl) - 1.0) < 1.0e~12 andalso Real.abs (#d pl) < 1.0e~12 | NONE => false`

### <a name="val-signedplanedist"></a>`signedPlaneDist`

```sml
val signedPlaneDist : plane3 * point3 -> real
```

`signedPlaneDist (plane, p)` returns `dot3 (#normal plane, p) + #d plane`.

Positive values lie on the front side toward `#normal plane` and negative values lie behind it.

**Example** `Real.== (signedPlaneDist ({normal = unitZ, d = ~2.0}, pt3 (0.0, 0.0, 5.0)), 3.0)`

### <a name="val-splitpolygonbyplane"></a>`splitPolygonByPlane`

```sml
val splitPolygonByPlane : plane3 * real -> point3 list -> split_result
```

`splitPolygonByPlane (plane, eps) pts` classifies and splits polygon `pts` against `plane`.

Vertices within `|s| <= |eps|` are coplanar; straddling polygons split cleanly while preserving winding order and total area.

**Example** `case splitPolygonByPlane ({normal = unitX, d = 0.0}, 1.0e~7) [pt3 (~1.0, 0.0, 0.0), pt3 (1.0, 0.0, 0.0), pt3 (1.0, 1.0, 0.0), pt3 (~1.0, 1.0, 0.0)] of Split {front, back} => List.length front = 4 andalso List.length back = 4 | _ => false`

### <a name="val-splitsegmentbyplane"></a>`splitSegmentByPlane`

```sml
val splitSegmentByPlane : plane3 * real -> point3 * point3 -> {front : (point3 * point3) option, back : (point3 * point3) option}
```

`splitSegmentByPlane (plane, eps) (a, b)` splits segment `(a, b)` into front and back pieces.

Coplanar segments are placed in `front` with `back = NONE` so total segment length is conserved without duplication.

**Example** `let val r = splitSegmentByPlane ({normal = unitX, d = 0.0}, 1.0e~7) (pt3 (~2.0, 0.0, 0.0), pt3 (2.0, 0.0, 0.0)) in isSome (#front r) andalso isSome (#back r) end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-splitsegmentbyplane.front"></a>`front` | `(point3 * point3) option` |  |
| <a name="fld-splitsegmentbyplane.back"></a>`back` | `(point3 * point3) option` |  |

## Angles, rotations, and Kabsch alignment

### <a name="val-angle3"></a>`angle3`

```sml
val angle3 : vec3 * vec3 -> real
```

`angle3 (u, v)` is the unsigned angle in `[0, pi]` between `u` and `v`.

Computed stably via `atan2(|u x v|, u . v)` after normalization; returns `0.0` if either vector is zero.

**Example** `Real.abs (angle3 (unitX, unitY) - Math.pi / 2.0) < 1.0e~12`

### <a name="val-dihedral3"></a>`dihedral3`

```sml
val dihedral3 : point3 * point3 * point3 * point3 -> real
```

`dihedral3 (p0, p1, p2, p3)` is the IUPAC signed torsion angle in `(~pi, pi]` around `p1 -> p2`.

Returns `0.0` if any consecutive bond vector is zero or collinear.

**Example** `Real.abs (dihedral3 (pt3 (0.0, 1.0, 0.0), origin3, pt3 (0.0, 0.0, 1.0), pt3 (0.0, ~1.0, 1.0)) - Math.pi) < 1.0e~12`

### <a name="val-rodriguesrotate3"></a>`rodriguesRotate3`

```sml
val rodriguesRotate3 : {pivot : point3, axis : vec3, angleRad : real} -> point3 -> point3
```

`rodriguesRotate3 {pivot, axis, angleRad} p` rotates `p` about the line through `pivot` along `axis` by `angleRad`.

Returns `p` unchanged when `axis` has zero length.

**Example** `let val p = rodriguesRotate3 {pivot = origin3, axis = unitZ, angleRad = Math.pi / 2.0} (pt3 (1.0, 0.0, 0.0)) in Real.abs (#x p) < 1.0e~12 andalso Real.abs (#y p - 1.0) < 1.0e~12 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rodriguesrotate3.pivot"></a>`pivot` | `point3` |  |
| <a name="fld-rodriguesrotate3.axis"></a>`axis` | `vec3` |  |
| <a name="fld-rodriguesrotate3.anglerad"></a>`angleRad` | `real` |  |

### <a name="val-centroid3"></a>`centroid3`

```sml
val centroid3 : point3 vector -> point3
```

`centroid3 pts` is the arithmetic mean of `pts`, or [`origin3`](#val-origin3) when `pts` is empty.

**Example** `Real.== (#x (centroid3 (Vector.fromList [pt3 (0.0, 0.0, 0.0), pt3 (4.0, 0.0, 0.0)])), 2.0)`

### <a name="val-kabschalign"></a>`kabschAlign`

```sml
val kabschAlign : point3 vector * point3 vector -> {
  rotation : mat4,
  quat : quat,
  translation : vec3,
  rmsd : real
}
```

`kabschAlign (mobile, target)` finds the optimal proper rotation and translation aligning `mobile` onto `target`.

Solves Horn's 4x4 symmetric quaternion eigensystem by cyclic Jacobi iteration so `det rotation = +1` and
`transformPoint4 (mul4 (translate4 (#dx translation, #dy translation, #dz translation), rotation), mobile[i])` aligns onto `target`.
Returns `{rotation = identity4, quat = quatIdentity, translation = zeroVec3, rmsd = 0.0}` when both vectors are empty.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) when `mobile` and `target` differ in length or contain non-finite coordinates.

**Example** `let val pts = Vector.fromList [pt3 (1.0, 0.0, 0.0), pt3 (0.0, 1.0, 0.0), pt3 (0.0, 0.0, 1.0)] val r = kabschAlign (pts, pts) in Real.abs (#rmsd r) < 1.0e~12 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-kabschalign.rotation"></a>`rotation` | `mat4` |  |
| <a name="fld-kabschalign.quat"></a>`quat` | `quat` |  |
| <a name="fld-kabschalign.translation"></a>`translation` | `vec3` |  |
| <a name="fld-kabschalign.rmsd"></a>`rmsd` | `real` |  |

## Adaptive-exact 3D geometric predicates

### <a name="val-orient3d"></a>`orient3d`

```sml
val orient3d : point3 * point3 * point3 * point3 -> real
```

`orient3d (a, b, c, d)` returns the signed 6x volume `det(a - d, b - d, c - d)`.

Positive when `d` lies below the oriented plane `(a, b, c)` (looking from `d`, `(a, b, c)` appears counter-clockwise),
negative when above, and `0.0` when coplanar, using an adaptive floating-point filter with exact dyadic [`IntInf`](../../basis/str/IntInf.md) fallback.

### <a name="val-insphere"></a>`insphere`

```sml
val insphere : point3 * point3 * point3 * point3 * point3 -> real
```

`insphere (a, b, c, d, e)` tests whether `e` lies inside the circumsphere of tetrahedron `(a, b, c, d)`.

For positively oriented `(a, b, c, d)` (`orient3d (a, b, c, d) > 0`), positive means strictly inside,
negative outside, and `0.0` cospherical, with exact dyadic [`IntInf`](../../basis/str/IntInf.md) fallback on near-zero cases.

## 4x4 matrix construction, decomposition, and normal transforms

### <a name="val-fromcols4"></a>`fromCols4`

```sml
val fromCols4 : real vector -> mat4
```

`fromCols4 cols` builds a column-major [`mat4`](#type-mat4) from 16 column-major entries (OpenGL / glTF layout).

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `Vector.length cols <> 16`.

### <a name="val-tocols4"></a>`toCols4`

```sml
val toCols4 : mat4 -> real vector
```

`toCols4 m` extracts the 16 column-major entries of `m` (OpenGL / glTF layout).

### <a name="val-transpose4"></a>`transpose4`

```sml
val transpose4 : mat4 -> mat4
```

`transpose4 m` returns the transpose of 4x4 matrix `m`.

### <a name="val-det4"></a>`det4`

```sml
val det4 : mat4 -> real
```

`det4 m` returns the determinant of 4x4 matrix `m`.

### <a name="val-mat4compose"></a>`mat4Compose`

```sml
val mat4Compose : {translation : vec3, rotation : quat, scale : vec3} -> mat4
```

`mat4Compose {translation, rotation, scale}` builds `T * R * S` with `rotation` normalized.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mat4compose.translation"></a>`translation` | `vec3` |  |
| <a name="fld-mat4compose.rotation"></a>`rotation` | `quat` |  |
| <a name="fld-mat4compose.scale"></a>`scale` | `vec3` |  |

### <a name="val-mat4decompose"></a>`mat4Decompose`

```sml
val mat4Decompose : mat4 -> {translation : vec3, rotation : quat, scale : vec3} option
```

`mat4Decompose m` decomposes affine TRS matrix `m` into `{translation, rotation, scale}`, or `NONE` if singular or projective.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mat4decompose.translation"></a>`translation` | `vec3` |  |
| <a name="fld-mat4decompose.rotation"></a>`rotation` | `quat` |  |
| <a name="fld-mat4decompose.scale"></a>`scale` | `vec3` |  |

### <a name="val-normalmatrix4"></a>`normalMatrix4`

```sml
val normalMatrix4 : mat4 -> mat4 option
```

`normalMatrix4 m` computes the inverse-transpose of the upper-left 3x3 linear part of `m`, or `NONE` if singular.

### <a name="val-quatfrommat4"></a>`quatFromMat4`

```sml
val quatFromMat4 : mat4 -> quat
```

`quatFromMat4 m` extracts a unit quaternion from the orthonormalized upper-left 3x3 rotation part of `m`.

## 3D primitive geometry and ray/closest-point queries

### <a name="val-boxsurfacearea3"></a>`boxSurfaceArea3`

```sml
val boxSurfaceArea3 : box3 -> real
```

`boxSurfaceArea3 b` returns the surface area `2 * (dx*dy + dy*dz + dz*dx)` of `b`.

### <a name="val-boxvolume3"></a>`boxVolume3`

```sml
val boxVolume3 : box3 -> real
```

`boxVolume3 b` returns the volume `(maxX - minX) * (maxY - minY) * (maxZ - minZ)` of `b`.

### <a name="val-trianglenormal3"></a>`triangleNormal3`

```sml
val triangleNormal3 : point3 * point3 * point3 -> vec3
```

`triangleNormal3 (a, b, c)` returns the unnormalized right-handed normal `(b - a) x (c - a)`.

### <a name="val-trianglearea3"></a>`triangleArea3`

```sml
val triangleArea3 : point3 * point3 * point3 -> real
```

`triangleArea3 (a, b, c)` returns the non-negative area `0.5 * ||(b - a) x (c - a)||`.

### <a name="val-barycentric3"></a>`barycentric3`

```sml
val barycentric3 : (point3 * point3 * point3) * point3 -> real * real * real
```

`barycentric3 ((a, b, c), p)` computes barycentric coordinates `(u, v, w)` of `p` with respect to `(a, b, c)` (`u + v + w = 1`).

### <a name="val-raybox3"></a>`rayBox3`

```sml
val rayBox3 : ray3 * box3 * (real * real) -> (real * real) option
```

`rayBox3 (ray, box, (tMin, tMax))` intersects `ray` against `box` within `[tMin, tMax]`, returning `SOME (tEnter, tExit)` or `NONE`.

### <a name="val-raytriangle3"></a>`rayTriangle3`

```sml
val rayTriangle3 : {
  ray : ray3,
  v0 : point3,
  v1 : point3,
  v2 : point3,
  tMin : real,
  tMax : real,
  cullBackface : bool
} -> {t : real, u : real, v : real, frontFace : bool} option
```

`rayTriangle3 cfg` performs watertight Woop (2013) ray-triangle intersection within `[tMin, tMax]`.

Returns `SOME {t, u, v, frontFace}` where hit point is `(1 - u - v) * v0 + u * v1 + v * v2`, or `NONE` on miss.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-raytriangle3.ray"></a>`ray` | `ray3` |  |
| <a name="fld-raytriangle3.v0"></a>`v0` | `point3` |  |
| <a name="fld-raytriangle3.v1"></a>`v1` | `point3` |  |
| <a name="fld-raytriangle3.v2"></a>`v2` | `point3` |  |
| <a name="fld-raytriangle3.tmin"></a>`tMin` | `real` |  |
| <a name="fld-raytriangle3.tmax"></a>`tMax` | `real` |  |
| <a name="fld-raytriangle3.cullbackface"></a>`cullBackface` | `bool` |  |

### <a name="val-closestpointtriangle3"></a>`closestPointTriangle3`

```sml
val closestPointTriangle3 : (point3 * point3 * point3) * point3 -> {
  point : point3,
  bary : real * real * real,
  distSq : real
}
```

`closestPointTriangle3 ((a, b, c), p)` returns the exact closest point on triangle `(a, b, c)` to `p`, its barycentrics, and squared distance.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-closestpointtriangle3.point"></a>`point` | `point3` |  |
| <a name="fld-closestpointtriangle3.bary"></a>`bary` | `real * real * real` |  |
| <a name="fld-closestpointtriangle3.distsq"></a>`distSq` | `real` |  |

## 2x2 and 3x3 small matrix linear algebra

### <a name="val-mat3identity"></a>`mat3Identity`

```sml
val mat3Identity : mat3
```

The 3x3 row-major identity matrix.

**Example** `let val v = mat3ApplyVec3 (mat3Identity, vec3 (1.0, 2.0, 3.0)) in Real.== (#dx v, 1.0) andalso Real.== (#dz v, 3.0) end`

### <a name="val-mat3rotx"></a>`mat3RotX`

```sml
val mat3RotX : real -> mat3
```

`mat3RotX rad` builds the right-handed 3x3 rotation matrix by `rad` radians around `+X`.

**Example** `Real.abs (#dz (mat3ApplyVec3 (mat3RotX (Math.pi / 2.0), unitY)) - 1.0) < 1.0e~12`

### <a name="val-mat3roty"></a>`mat3RotY`

```sml
val mat3RotY : real -> mat3
```

`mat3RotY rad` builds the right-handed 3x3 rotation matrix by `rad` radians around `+Y`.

**Example** `Real.abs (#dx (mat3ApplyVec3 (mat3RotY (Math.pi / 2.0), unitZ)) - 1.0) < 1.0e~12`

### <a name="val-mat3rotz"></a>`mat3RotZ`

```sml
val mat3RotZ : real -> mat3
```

`mat3RotZ rad` builds the right-handed 3x3 rotation matrix by `rad` radians around `+Z`.

**Example** `Real.abs (#dy (mat3ApplyVec3 (mat3RotZ (Math.pi / 2.0), unitX)) - 1.0) < 1.0e~12`

### <a name="val-mat3mul"></a>`mat3Mul`

```sml
val mat3Mul : mat3 * mat3 -> mat3
```

`mat3Mul (a, b)` multiplies 3x3 row-major matrices `a` and `b` so `b` applies first and `a` applies second.

**Example** `let val m = mat3Mul (mat3RotZ (Math.pi / 2.0), mat3RotX (Math.pi / 2.0)) val v = mat3ApplyVec3 (m, unitY) in Real.abs (#dz v - 1.0) < 1.0e~12 end`

### <a name="val-mat3transpose"></a>`mat3Transpose`

```sml
val mat3Transpose : mat3 -> mat3
```

`mat3Transpose m` returns the transpose of 3x3 row-major matrix `m`.

**Example** `Real.== (#dz (mat3ApplyVec3 (mat3Transpose ((1.0, 0.0, 0.0), (0.0, 0.0, 1.0), (0.0, 0.0, 0.0)), unitY)), 1.0)`

### <a name="val-mat3applyvec3"></a>`mat3ApplyVec3`

```sml
val mat3ApplyVec3 : mat3 * vec3 -> vec3
```

`mat3ApplyVec3 (m, v)` multiplies 3x3 row-major matrix `m` by column vector `v`.

**Example** `Real.== (#dx (mat3ApplyVec3 (((2.0, 0.0, 0.0), (0.0, 3.0, 0.0), (0.0, 0.0, 4.0)), vec3 (1.0, 2.0, 3.0))), 2.0)`

### <a name="val-det3x3"></a>`det3x3`

```sml
val det3x3 : mat3 -> real
```

`det3x3 (r0, r1, r2)` returns the determinant of the 3x3 row-major matrix with rows `r0`, `r1`, and `r2`.

**Example** `Real.abs (det3x3 ((1.0, 0.0, 0.0), (0.0, 2.0, 0.0), (0.0, 0.0, ~3.0)) + 6.0) < 1.0e~14`

### <a name="val-svd2x2"></a>`svd2x2`

```sml
val svd2x2 : real * real * real * real -> {
  u : real * real * real * real,
  s1 : real,
  s2 : real,
  vt : real * real * real * real
}
```

`svd2x2 (a, b, c, d)` computes the exact singular value decomposition `U * diag(s1, s2) * V^T` of the 2x2 row-major matrix `((a, b), (c, d))` with `s1 >= s2 >= 0`.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if any entry is non-finite.

**Example** `let val {s1, s2, ...} = svd2x2 (3.0, 0.0, 0.0, ~2.0) in Real.abs (s1 - 3.0) < 1.0e~14 andalso Real.abs (s2 - 2.0) < 1.0e~14 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-svd2x2.u"></a>`u` | `real * real * real * real` |  |
| <a name="fld-svd2x2.s1"></a>`s1` | `real` |  |
| <a name="fld-svd2x2.s2"></a>`s2` | `real` |  |
| <a name="fld-svd2x2.vt"></a>`vt` | `real * real * real * real` |  |

### <a name="val-symeigen3x3"></a>`symEigen3x3`

```sml
val symEigen3x3 : mat3 -> {
  values : real * real * real,
  vectors : mat3
}
```

`symEigen3x3 m` computes ascending eigenvalues `(l0, l1, l2)` and orthonormal column eigenvectors `vectors` of a real symmetric 3x3 row-major matrix `m`.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `m` is not symmetric or contains non-finite entries.

**Example** `let val {values = (l0, l1, l2), ...} = symEigen3x3 ((6.0, ~2.0, 2.0), (~2.0, 3.0, ~1.0), (2.0, ~1.0, 3.0)) in Real.abs (l0 - 2.0) < 1.0e~12 andalso Real.abs (l1 - 2.0) < 1.0e~12 andalso Real.abs (l2 - 8.0) < 1.0e~12 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-symeigen3x3.values"></a>`values` | `real * real * real` |  |
| <a name="fld-symeigen3x3.vectors"></a>`vectors` | `mat3` |  |

### <a name="val-svd3x3"></a>`svd3x3`

```sml
val svd3x3 : mat3 -> {
  u : mat3,
  s : real * real * real,
  vt : mat3
}
```

`svd3x3 m` computes the singular value decomposition `U * diag(s1, s2, s3) * V^T` of a 3x3 row-major matrix `m` with `s1 >= s2 >= s3 >= 0`.

Returns row-major orthogonal 3x3 matrices `u` and `vt` and descending singular values `s = (s1, s2, s3)`.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `m` contains non-finite entries.

**Example** `let val {s = (s1, s2, s3), ...} = svd3x3 ((3.0, 0.0, 0.0), (0.0, ~2.0, 0.0), (0.0, 0.0, 1.0)) in Real.abs (s1 - 3.0) < 1.0e~14 andalso Real.abs (s2 - 2.0) < 1.0e~14 andalso Real.abs (s3 - 1.0) < 1.0e~14 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-svd3x3.u"></a>`u` | `mat3` |  |
| <a name="fld-svd3x3.s"></a>`s` | `real * real * real` |  |
| <a name="fld-svd3x3.vt"></a>`vt` | `mat3` |  |

---

<sub>Generated by runedoc from lib/geom3d/geom3d\_sig.sml; do not edit.</sub>
