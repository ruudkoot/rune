# signature MESH

[3D Meshes and Geometry Processing](../README.md) &rsaquo; Graphics &rsaquo; **MESH**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 58 of 58 entries documented |
| Tests | not listed |
| Source | [lib/mesh/mesh\_sig.sml](../../../../lib/mesh/mesh_sig.sml) |

## Synopsis

```sml
signature MESH
structure Mesh :> MESH
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Mesh`](../str/Mesh.md) |  | [lib/mesh/mesh.sml](../../../../lib/mesh/mesh.sml) |

Immutable densely-indexed 3D triangle mesh representation backed by unboxed
float64 [`RealVector.vector`](../../basis/sig/MONO_VECTOR.md#type-vector) coordinate and attribute arrays, with MikkTSpace
tangent generation, coordinate-system conversion, and functional builders.

## Contents

[Types](#types) &middot;
[Construction and validation](#construction-and-validation) &middot;
[Basic queries and element access](#basic-queries-and-element-access) &middot;
[Attribute updates, transforms, normals, and MikkTSpace tangents](#attribute-updates-transforms-normals-and-mikktspace-tangents) &middot;
[Merging and partitioning](#merging-and-partitioning)

## Interface

<pre>
signature MESH =
sig
  type <a href="#type-t">t</a>
  datatype <a href="#type-coord_system">coord_system</a> =
      <a href="#con-yuprighthanded">YUpRightHanded</a>
    | <a href="#con-zuprighthanded">ZUpRightHanded</a>
    | <a href="#con-yuplefthanded">YUpLeftHanded</a>
    | <a href="#con-zuplefthanded">ZUpLeftHanded</a>
  datatype <a href="#type-normal_mode">normal_mode</a> =
      <a href="#con-areaweighted">AreaWeighted</a>
    | <a href="#con-angleweighted">AngleWeighted</a>
    | <a href="#con-uniformweighted">UniformWeighted</a>
    | <a href="#con-creaseangle">CreaseAngle</a> of real
  type <a href="#type-morph_target">morph_target</a> = {
    <a href="#fld-morph_target.name">name</a> : string option,
    <a href="#fld-morph_target.positiondeltas">positionDeltas</a> : RealVector.vector,
    <a href="#fld-morph_target.normaldeltas">normalDeltas</a> : RealVector.vector option,
    <a href="#fld-morph_target.tangentdeltas">tangentDeltas</a> : RealVector.vector option
  }
  datatype <a href="#type-custom_attr">custom_attr</a> =
      <a href="#con-customreal">CustomReal</a> of {<a href="#fld-customreal.components">components</a> : int, <a href="#fld-customreal.data">data</a> : RealVector.vector}
    | <a href="#con-customint">CustomInt</a> of {<a href="#fld-customint.components">components</a> : int, <a href="#fld-customint.data">data</a> : int vector}
  type <a href="#type-raw_mesh">raw_mesh</a> = {
    <a href="#fld-raw_mesh.name">name</a> : string option,
    <a href="#fld-raw_mesh.positions">positions</a> : RealVector.vector,
    <a href="#fld-raw_mesh.indices">indices</a> : int vector,
    <a href="#fld-raw_mesh.normals">normals</a> : RealVector.vector option,
    <a href="#fld-raw_mesh.tangents">tangents</a> : RealVector.vector option,
    <a href="#fld-raw_mesh.texcoords0">texcoords0</a> : RealVector.vector option,
    <a href="#fld-raw_mesh.texcoords1">texcoords1</a> : RealVector.vector option,
    <a href="#fld-raw_mesh.colors">colors</a> : RealVector.vector option,
    <a href="#fld-raw_mesh.joints">joints</a> : int vector option,
    <a href="#fld-raw_mesh.weights">weights</a> : RealVector.vector option,
    <a href="#fld-raw_mesh.materialids">materialIds</a> : int vector option,
    <a href="#fld-raw_mesh.morphtargets">morphTargets</a> : morph_target vector,
    <a href="#fld-raw_mesh.customvertexattrs">customVertexAttrs</a> : (string * custom_attr) list,
    <a href="#fld-raw_mesh.customfaceattrs">customFaceAttrs</a> : (string * custom_attr) list
  }
  type <a href="#type-builder">builder</a>
  val <a href="#val-empty">empty</a> : t
  val <a href="#val-fromraw">fromRaw</a> : raw_mesh -&gt; t
  val <a href="#val-toraw">toRaw</a> : t -&gt; raw_mesh
  val <a href="#val-frompointsandtriangles">fromPointsAndTriangles</a> : {
    <a href="#fld-frompointsandtriangles.positions">positions</a> : Geom3d.point3 vector,
    <a href="#fld-frompointsandtriangles.triangles">triangles</a> : (int * int * int) vector
  } -&gt; t
  val <a href="#val-validate">validate</a> : t -&gt; unit
  val <a href="#val-newbuilder">newBuilder</a> : unit -&gt; builder
  val <a href="#val-addvertex">addVertex</a> : builder * Geom3d.point3 -&gt; int
  val <a href="#val-addvertexfull">addVertexFull</a> : builder -&gt; {
    <a href="#fld-addvertexfull.pos">pos</a> : Geom3d.point3,
    <a href="#fld-addvertexfull.normal">normal</a> : Geom3d.vec3 option,
    <a href="#fld-addvertexfull.uv0">uv0</a> : Geom2d.point option,
    <a href="#fld-addvertexfull.color">color</a> : (real * real * real * real) option
  } -&gt; int
  val <a href="#val-addtriangle">addTriangle</a> : builder * int * int * int -&gt; unit
  val <a href="#val-addtrianglemat">addTriangleMat</a> : builder * int * int * int * int -&gt; unit
  val <a href="#val-finishbuilder">finishBuilder</a> : string option -&gt; builder -&gt; t
  val <a href="#val-name">name</a> : t -&gt; string option
  val <a href="#val-withname">withName</a> : t * string option -&gt; t
  val <a href="#val-vertexcount">vertexCount</a> : t -&gt; int
  val <a href="#val-trianglecount">triangleCount</a> : t -&gt; int
  val <a href="#val-isempty">isEmpty</a> : t -&gt; bool
  val <a href="#val-positions">positions</a> : t -&gt; RealVector.vector
  val <a href="#val-indices">indices</a> : t -&gt; int vector
  val <a href="#val-vertexpos">vertexPos</a> : t * int -&gt; Geom3d.point3
  val <a href="#val-triangleindices">triangleIndices</a> : t * int -&gt; int * int * int
  val <a href="#val-trianglepositions">trianglePositions</a> : t * int -&gt; Geom3d.point3 * Geom3d.point3 * Geom3d.point3
  val <a href="#val-normals">normals</a> : t -&gt; RealVector.vector option
  val <a href="#val-tangents">tangents</a> : t -&gt; RealVector.vector option
  val <a href="#val-texcoords0">texcoords0</a> : t -&gt; RealVector.vector option
  val <a href="#val-texcoords1">texcoords1</a> : t -&gt; RealVector.vector option
  val <a href="#val-colors">colors</a> : t -&gt; RealVector.vector option
  val <a href="#val-joints">joints</a> : t -&gt; int vector option
  val <a href="#val-weights">weights</a> : t -&gt; RealVector.vector option
  val <a href="#val-materialids">materialIds</a> : t -&gt; int vector option
  val <a href="#val-morphtargets">morphTargets</a> : t -&gt; morph_target vector
  val <a href="#val-customvertexattr">customVertexAttr</a> : t * string -&gt; custom_attr option
  val <a href="#val-customfaceattr">customFaceAttr</a> : t * string -&gt; custom_attr option
  val <a href="#val-bounds">bounds</a> : t -&gt; Geom3d.bbox3
  val <a href="#val-withnormals">withNormals</a> : t * RealVector.vector option -&gt; t
  val <a href="#val-withtangents">withTangents</a> : t * RealVector.vector option -&gt; t
  val <a href="#val-withtexcoords0">withTexcoords0</a> : t * RealVector.vector option -&gt; t
  val <a href="#val-withtexcoords1">withTexcoords1</a> : t * RealVector.vector option -&gt; t
  val <a href="#val-withcolors">withColors</a> : t * RealVector.vector option -&gt; t
  val <a href="#val-withmaterialids">withMaterialIds</a> : t * int vector option -&gt; t
  val <a href="#val-withcustomvertexattr">withCustomVertexAttr</a> : t * string * custom_attr -&gt; t
  val <a href="#val-withcustomfaceattr">withCustomFaceAttr</a> : t * string * custom_attr -&gt; t
  val <a href="#val-transform">transform</a> : Geom3d.mat4 * t -&gt; t
  val <a href="#val-convertcoordinatesystem">convertCoordinateSystem</a> : {<a href="#fld-convertcoordinatesystem.from">from</a> : coord_system, <a href="#fld-convertcoordinatesystem.to">to</a> : coord_system} -&gt; t -&gt; t
  val <a href="#val-flipwinding">flipWinding</a> : t -&gt; t
  val <a href="#val-flipv">flipV</a> : t -&gt; t
  val <a href="#val-computefacenormals">computeFaceNormals</a> : t -&gt; Geom3d.vec3 vector
  val <a href="#val-computevertexnormals">computeVertexNormals</a> : normal_mode -&gt; t -&gt; t
  val <a href="#val-computetangents">computeTangents</a> : t -&gt; t
  val <a href="#val-merge">merge</a> : t list -&gt; t
  val <a href="#val-extractsubmesh">extractSubmesh</a> : t * int vector -&gt; t
  val <a href="#val-splitbymaterial">splitByMaterial</a> : t -&gt; (int * t) list
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t
```

An immutable validated indexed triangle mesh.

### <a name="type-coord_system"></a>`coord_system`

```sml
datatype coord_system =
    YUpRightHanded
  | ZUpRightHanded
  | YUpLeftHanded
  | ZUpLeftHanded
```

Coordinate-system handedness and vertical axis convention.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-yuprighthanded"></a>`YUpRightHanded` |  | Right-handed `+X` right, `+Y` up, `+Z` toward viewer (glTF 2.0 / OpenGL default). |
| <a name="con-zuprighthanded"></a>`ZUpRightHanded` |  | Right-handed `+X` right, `+Y` forward, `+Z` up (STL / 3MF / CAD / Blender). |
| <a name="con-yuplefthanded"></a>`YUpLeftHanded` |  | Left-handed `+X` right, `+Y` up, `+Z` into screen (DirectX / Unity). |
| <a name="con-zuplefthanded"></a>`ZUpLeftHanded` |  | Left-handed `+X` forward, `+Y` right, `+Z` up (Unreal). |

### <a name="type-normal_mode"></a>`normal_mode`

```sml
datatype normal_mode =
    AreaWeighted
  | AngleWeighted
  | UniformWeighted
  | CreaseAngle of real
```

Vertex-normal weighting and hard-edge crease strategy.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-areaweighted"></a>`AreaWeighted` |  | Weight incident face normals by triangle area (cross-product magnitude). |
| <a name="con-angleweighted"></a>`AngleWeighted` |  | Weight incident face normals by interior corner angle (Thuermer-Wuethrich). |
| <a name="con-uniformweighted"></a>`UniformWeighted` |  | Equal unit-normal weight per incident triangle. |
| <a name="con-creaseangle"></a>`CreaseAngle` | `real` | Split vertices across edges whose dihedral angle exceeds threshold radians. |

### <a name="type-morph_target"></a>`morph_target`

```sml
type morph_target = {
  name : string option,
  positionDeltas : RealVector.vector,
  normalDeltas : RealVector.vector option,
  tangentDeltas : RealVector.vector option
}
```

Named morph-target delta channels matching glTF 2.0 morph targets.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-morph_target.name"></a>`name` | `string option` |  |
| <a name="fld-morph_target.positiondeltas"></a>`positionDeltas` | `RealVector.vector` |  |
| <a name="fld-morph_target.normaldeltas"></a>`normalDeltas` | `RealVector.vector option` |  |
| <a name="fld-morph_target.tangentdeltas"></a>`tangentDeltas` | `RealVector.vector option` |  |

### <a name="type-custom_attr"></a>`custom_attr`

```sml
datatype custom_attr =
    CustomReal of {components : int, data : RealVector.vector}
  | CustomInt of {components : int, data : int vector}
```

Custom per-vertex or per-triangle attribute payload (PLY / glTF `_CUSTOM`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-customreal"></a>`CustomReal` | `{components : int, data : RealVector.vector}` | Packed real scalars with `components >= 1` per element. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-customreal.components"></a>`components` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-customreal.data"></a>`data` | `RealVector.vector` |  |
| <a name="con-customint"></a>`CustomInt` | `{components : int, data : int vector}` | Packed integer scalars with `components >= 1` per element. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-customint.components"></a>`components` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-customint.data"></a>`data` | `int vector` |  |

### <a name="type-raw_mesh"></a>`raw_mesh`

```sml
type raw_mesh = {
  name : string option,
  positions : RealVector.vector,
  indices : int vector,
  normals : RealVector.vector option,
  tangents : RealVector.vector option,
  texcoords0 : RealVector.vector option,
  texcoords1 : RealVector.vector option,
  colors : RealVector.vector option,
  joints : int vector option,
  weights : RealVector.vector option,
  materialIds : int vector option,
  morphTargets : morph_target vector,
  customVertexAttrs : (string * custom_attr) list,
  customFaceAttrs : (string * custom_attr) list
}
```

Complete validated mesh construction record.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-raw_mesh.name"></a>`name` | `string option` |  |
| <a name="fld-raw_mesh.positions"></a>`positions` | `RealVector.vector` |  |
| <a name="fld-raw_mesh.indices"></a>`indices` | `int vector` |  |
| <a name="fld-raw_mesh.normals"></a>`normals` | `RealVector.vector option` |  |
| <a name="fld-raw_mesh.tangents"></a>`tangents` | `RealVector.vector option` |  |
| <a name="fld-raw_mesh.texcoords0"></a>`texcoords0` | `RealVector.vector option` |  |
| <a name="fld-raw_mesh.texcoords1"></a>`texcoords1` | `RealVector.vector option` |  |
| <a name="fld-raw_mesh.colors"></a>`colors` | `RealVector.vector option` |  |
| <a name="fld-raw_mesh.joints"></a>`joints` | `int vector option` |  |
| <a name="fld-raw_mesh.weights"></a>`weights` | `RealVector.vector option` |  |
| <a name="fld-raw_mesh.materialids"></a>`materialIds` | `int vector option` |  |
| <a name="fld-raw_mesh.morphtargets"></a>`morphTargets` | `morph_target vector` |  |
| <a name="fld-raw_mesh.customvertexattrs"></a>`customVertexAttrs` | `(string * custom_attr) list` |  |
| <a name="fld-raw_mesh.customfaceattrs"></a>`customFaceAttrs` | `(string * custom_attr) list` |  |

### <a name="type-builder"></a>`builder`

```sml
type builder
```

Scoped mutable triangle-mesh accumulator for incremental construction.

## Construction and validation

### <a name="val-empty"></a>`empty`

```sml
val empty : t
```

The empty triangle mesh with zero vertices and zero triangles.

### <a name="val-fromraw"></a>`fromRaw`

```sml
val fromRaw : raw_mesh -> t
```

`fromRaw raw` validates lengths, finite coordinates, and index bounds, returning an immutable [`t`](#type-t).

**Raises** [`MeshError.MeshError`](../sig/MESH_ERROR.md#exn-mesherror) with `InvalidAttribute`, `InvalidIndex`, or `Degenerate`.

### <a name="val-toraw"></a>`toRaw`

```sml
val toRaw : t -> raw_mesh
```

`toRaw m` returns the immutable underlying packed buffers and metadata of `m`.

### <a name="val-frompointsandtriangles"></a>`fromPointsAndTriangles`

```sml
val fromPointsAndTriangles : {
  positions : Geom3d.point3 vector,
  triangles : (int * int * int) vector
} -> t
```

`fromPointsAndTriangles {positions, triangles}` builds a triangle mesh from [`Geom3d.point3`](../../geom3d/sig/GEOM3D.md#type-point3) and `(i, j, k)` vectors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-frompointsandtriangles.positions"></a>`positions` | `Geom3d.point3 vector` |  |
| <a name="fld-frompointsandtriangles.triangles"></a>`triangles` | `(int * int * int) vector` |  |

### <a name="val-validate"></a>`validate`

```sml
val validate : t -> unit
```

`validate m` verifies all index bounds, channel lengths, finite coordinates, and unit normal/weight invariants.

### <a name="val-newbuilder"></a>`newBuilder`

```sml
val newBuilder : unit -> builder
```

`newBuilder ()` creates an empty incremental mesh builder.

### <a name="val-addvertex"></a>`addVertex`

```sml
val addVertex : builder * Geom3d.point3 -> int
```

`addVertex (b, p)` appends position `p` to `b` and returns its 0-based vertex index.

### <a name="val-addvertexfull"></a>`addVertexFull`

```sml
val addVertexFull : builder -> {
  pos : Geom3d.point3,
  normal : Geom3d.vec3 option,
  uv0 : Geom2d.point option,
  color : (real * real * real * real) option
} -> int
```

`addVertexFull b attr` appends a vertex with optional normal, UV0, and RGBA color, returning its index.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addvertexfull.pos"></a>`pos` | `Geom3d.point3` |  |
| <a name="fld-addvertexfull.normal"></a>`normal` | `Geom3d.vec3 option` |  |
| <a name="fld-addvertexfull.uv0"></a>`uv0` | `Geom2d.point option` |  |
| <a name="fld-addvertexfull.color"></a>`color` | `(real * real * real * real) option` |  |

### <a name="val-addtriangle"></a>`addTriangle`

```sml
val addTriangle : builder * int * int * int -> unit
```

`addTriangle (b, i0, i1, i2)` appends triangle `(i0, i1, i2)` with default material ID `0`.

### <a name="val-addtrianglemat"></a>`addTriangleMat`

```sml
val addTriangleMat : builder * int * int * int * int -> unit
```

`addTriangleMat (b, i0, i1, i2, matId)` appends triangle `(i0, i1, i2)` tagged with `matId`.

### <a name="val-finishbuilder"></a>`finishBuilder`

```sml
val finishBuilder : string option -> builder -> t
```

`finishBuilder name b` freezes `b` into a validated immutable [`t`](#type-t).

## Basic queries and element access

### <a name="val-name"></a>`name`

```sml
val name : t -> string option
```

`name m` returns the optional name of `m`.

### <a name="val-withname"></a>`withName`

```sml
val withName : t * string option -> t
```

`withName (m, name)` returns `m` with its optional name replaced.

### <a name="val-vertexcount"></a>`vertexCount`

```sml
val vertexCount : t -> int
```

`vertexCount m` returns the number of vertices `V` in `m`.

### <a name="val-trianglecount"></a>`triangleCount`

```sml
val triangleCount : t -> int
```

`triangleCount m` returns the number of triangles `T` in `m`.

### <a name="val-isempty"></a>`isEmpty`

```sml
val isEmpty : t -> bool
```

`isEmpty m` is `true` when `triangleCount m = 0`.

### <a name="val-positions"></a>`positions`

```sml
val positions : t -> RealVector.vector
```

`positions m` returns the flat packed `3 * V` position array `[x0, y0, z0, ...]`.

### <a name="val-indices"></a>`indices`

```sml
val indices : t -> int vector
```

`indices m` returns the flat packed `3 * T` triangle vertex index array.

### <a name="val-vertexpos"></a>`vertexPos`

```sml
val vertexPos : t * int -> Geom3d.point3
```

`vertexPos (m, v)` returns vertex `v` as a [`Geom3d.point3`](../../geom3d/sig/GEOM3D.md#type-point3).

### <a name="val-triangleindices"></a>`triangleIndices`

```sml
val triangleIndices : t * int -> int * int * int
```

`triangleIndices (m, f)` returns `(i0, i1, i2)` for triangle `f`.

### <a name="val-trianglepositions"></a>`trianglePositions`

```sml
val trianglePositions : t * int -> Geom3d.point3 * Geom3d.point3 * Geom3d.point3
```

`trianglePositions (m, f)` returns `(p0, p1, p2)` for triangle `f`.

### <a name="val-normals"></a>`normals`

```sml
val normals : t -> RealVector.vector option
```

`normals m` returns the optional flat packed `3 * V` unit vertex normal array.

### <a name="val-tangents"></a>`tangents`

```sml
val tangents : t -> RealVector.vector option
```

`tangents m` returns the optional flat packed `4 * V` MikkTSpace tangent array `(tx, ty, tz, sign)`.

### <a name="val-texcoords0"></a>`texcoords0`

```sml
val texcoords0 : t -> RealVector.vector option
```

`texcoords0 m` returns the optional flat packed `2 * V` primary UV array.

### <a name="val-texcoords1"></a>`texcoords1`

```sml
val texcoords1 : t -> RealVector.vector option
```

`texcoords1 m` returns the optional flat packed `2 * V` secondary UV array.

### <a name="val-colors"></a>`colors`

```sml
val colors : t -> RealVector.vector option
```

`colors m` returns the optional flat packed `4 * V` linear RGBA vertex color array.

### <a name="val-joints"></a>`joints`

```sml
val joints : t -> int vector option
```

`joints m` returns the optional flat packed `4 * V` skeletal joint index array.

### <a name="val-weights"></a>`weights`

```sml
val weights : t -> RealVector.vector option
```

`weights m` returns the optional flat packed `4 * V` skeletal blend weight array.

### <a name="val-materialids"></a>`materialIds`

```sml
val materialIds : t -> int vector option
```

`materialIds m` returns the optional `T`\-length per-triangle material index array.

### <a name="val-morphtargets"></a>`morphTargets`

```sml
val morphTargets : t -> morph_target vector
```

`morphTargets m` returns the vector of morph targets attached to `m`.

### <a name="val-customvertexattr"></a>`customVertexAttr`

```sml
val customVertexAttr : t * string -> custom_attr option
```

`customVertexAttr (m, key)` looks up named custom per-vertex attribute `key`.

### <a name="val-customfaceattr"></a>`customFaceAttr`

```sml
val customFaceAttr : t * string -> custom_attr option
```

`customFaceAttr (m, key)` looks up named custom per-triangle attribute `key`.

### <a name="val-bounds"></a>`bounds`

```sml
val bounds : t -> Geom3d.bbox3
```

`bounds m` returns the tight axis-aligned [`Geom3d.bbox3`](../../geom3d/sig/GEOM3D.md#type-bbox3) of `m`.

## Attribute updates, transforms, normals, and MikkTSpace tangents

### <a name="val-withnormals"></a>`withNormals`

```sml
val withNormals : t * RealVector.vector option -> t
```

`withNormals (m, ns)` replaces the vertex normal channel after length validation.

### <a name="val-withtangents"></a>`withTangents`

```sml
val withTangents : t * RealVector.vector option -> t
```

`withTangents (m, ts)` replaces the 4-component tangent channel after length validation.

### <a name="val-withtexcoords0"></a>`withTexcoords0`

```sml
val withTexcoords0 : t * RealVector.vector option -> t
```

`withTexcoords0 (m, uvs)` replaces the primary 2-component UV channel.

### <a name="val-withtexcoords1"></a>`withTexcoords1`

```sml
val withTexcoords1 : t * RealVector.vector option -> t
```

`withTexcoords1 (m, uvs)` replaces the secondary 2-component UV channel.

### <a name="val-withcolors"></a>`withColors`

```sml
val withColors : t * RealVector.vector option -> t
```

`withColors (m, cols)` replaces the 4-component linear RGBA vertex color channel.

### <a name="val-withmaterialids"></a>`withMaterialIds`

```sml
val withMaterialIds : t * int vector option -> t
```

`withMaterialIds (m, ids)` replaces per-triangle material IDs.

### <a name="val-withcustomvertexattr"></a>`withCustomVertexAttr`

```sml
val withCustomVertexAttr : t * string * custom_attr -> t
```

`withCustomVertexAttr (m, key, attr)` adds or replaces named custom vertex attribute `key`.

### <a name="val-withcustomfaceattr"></a>`withCustomFaceAttr`

```sml
val withCustomFaceAttr : t * string * custom_attr -> t
```

`withCustomFaceAttr (m, key, attr)` adds or replaces named custom face attribute `key`.

### <a name="val-transform"></a>`transform`

```sml
val transform : Geom3d.mat4 * t -> t
```

`transform (xform, m)` applies `xform` to positions, inverse-transpose normal matrix to normals/tangents, and flips winding if `det4 xform < 0`.

### <a name="val-convertcoordinatesystem"></a>`convertCoordinateSystem`

```sml
val convertCoordinateSystem : {from : coord_system, to : coord_system} -> t -> t
```

`convertCoordinateSystem {from, to} m` converts positions, normals, tangents, and winding between coordinate conventions.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-convertcoordinatesystem.from"></a>`from` | `coord_system` |  |
| <a name="fld-convertcoordinatesystem.to"></a>`to` | `coord_system` |  |

### <a name="val-flipwinding"></a>`flipWinding`

```sml
val flipWinding : t -> t
```

`flipWinding m` swaps `(i1, i2)` in every triangle and negates vertex normals if present.

### <a name="val-flipv"></a>`flipV`

```sml
val flipV : t -> t
```

`flipV m` maps `v -> 1.0 - v` on [`texcoords0`](#val-texcoords0) and [`texcoords1`](#val-texcoords1) when present.

### <a name="val-computefacenormals"></a>`computeFaceNormals`

```sml
val computeFaceNormals : t -> Geom3d.vec3 vector
```

`computeFaceNormals m` returns one unit face normal per triangle (or `zeroVec3` for degenerate triangles).

### <a name="val-computevertexnormals"></a>`computeVertexNormals`

```sml
val computeVertexNormals : normal_mode -> t -> t
```

`computeVertexNormals mode m` computes vertex normals using `mode`, splitting hard crease vertices when [`CreaseAngle`](#con-creaseangle) is selected.

### <a name="val-computetangents"></a>`computeTangents`

```sml
val computeTangents : t -> t
```

`computeTangents m` generates glTF 2.0 / MikkTSpace 4-component vertex tangents `(tx, ty, tz, sign)` from positions, normals, and [`texcoords0`](#val-texcoords0).

Computes angle-weighted vertex normals first if `normals m = NONE`; raises `InvalidAttribute` if `texcoords0 m = NONE`.

## Merging and partitioning

### <a name="val-merge"></a>`merge`

```sml
val merge : t list -> t
```

`merge meshes` concatenates `meshes` into one [`t`](#type-t), intersecting present attribute channels cleanly.

### <a name="val-extractsubmesh"></a>`extractSubmesh`

```sml
val extractSubmesh : t * int vector -> t
```

`extractSubmesh (m, triIndices)` extracts a compact submesh containing only the selected triangles and referenced vertices.

### <a name="val-splitbymaterial"></a>`splitByMaterial`

```sml
val splitByMaterial : t -> (int * t) list
```

`splitByMaterial m` partitions `m` into `(materialId, submesh)` pairs sorted by `materialId`.

---

<sub>Generated by runedoc from lib/mesh/mesh\_sig.sml; do not edit.</sub>
