# signature MESH_PLY

[3D Asset and Mesh I/O](../README.md) &rsaquo; Graphics &rsaquo; **MESH_PLY**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 24 of 24 entries documented |
| Tests | not listed |
| Source | [lib/mesh/io/mesh\_ply\_sig.sml](../../../../lib/mesh/io/mesh_ply_sig.sml) |

## Synopsis

```sml
signature MESH_PLY
structure MeshPly :> MESH_PLY
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MeshPly`](../str/MeshPly.md) |  | [lib/mesh/io/mesh\_ply.sml](../../../../lib/mesh/io/mesh_ply.sml) |

Stanford PLY (`ascii 1.0`, `binary_little_endian 1.0`, `binary_big_endian 1.0`)
reader, writer, generic property-preserving codec, and O(1)-memory streaming
parser/serializer for triangle meshes, polygon meshes, and point clouds.

## Contents

[Types](#types) &middot;
[Defaults and header inspection](#defaults-and-header-inspection) &middot;
[High-level mesh and point-cloud codecs](#high-level-mesh-and-point-cloud-codecs) &middot;
[O(1)-memory streaming codecs](#o1-memory-streaming-codecs)

## Interface

<pre>
signature MESH_PLY =
sig
  datatype <a href="#type-ply_format">ply_format</a> =
      <a href="#con-plyascii">PlyAscii</a>
    | <a href="#con-plybinarylittle">PlyBinaryLittle</a>
    | <a href="#con-plybinarybig">PlyBinaryBig</a>
  datatype <a href="#type-scalar_type">scalar_type</a> =
      <a href="#con-plyint8">PlyInt8</a>
    | <a href="#con-plyuint8">PlyUInt8</a>
    | <a href="#con-plyint16">PlyInt16</a>
    | <a href="#con-plyuint16">PlyUInt16</a>
    | <a href="#con-plyint32">PlyInt32</a>
    | <a href="#con-plyuint32">PlyUInt32</a>
    | <a href="#con-plyfloat32">PlyFloat32</a>
    | <a href="#con-plyfloat64">PlyFloat64</a>
  datatype <a href="#type-property_decl">property_decl</a> =
      <a href="#con-propscalar">PropScalar</a> of {<a href="#fld-propscalar.name">name</a> : string, <a href="#fld-propscalar.ty">ty</a> : scalar_type}
    | <a href="#con-proplist">PropList</a> of {<a href="#fld-proplist.name">name</a> : string, <a href="#fld-proplist.countty">countTy</a> : scalar_type, <a href="#fld-proplist.itemty">itemTy</a> : scalar_type}
  type <a href="#type-element_decl">element_decl</a> = {
    <a href="#fld-element_decl.name">name</a> : string,
    <a href="#fld-element_decl.count">count</a> : int,
    <a href="#fld-element_decl.properties">properties</a> : property_decl list
  }
  type <a href="#type-ply_header">ply_header</a> = {
    <a href="#fld-ply_header.format">format</a> : ply_format,
    <a href="#fld-ply_header.comments">comments</a> : string list,
    <a href="#fld-ply_header.objinfo">objInfo</a> : string list,
    <a href="#fld-ply_header.elements">elements</a> : element_decl list
  }
  datatype <a href="#type-prop_value">prop_value</a> =
      <a href="#con-valint">ValInt</a> of int
    | <a href="#con-valreal">ValReal</a> of real
    | <a href="#con-valintlist">ValIntList</a> of int vector
    | <a href="#con-valreallist">ValRealList</a> of RealVector.vector
  type <a href="#type-ply_document">ply_document</a> = {
    <a href="#fld-ply_document.header">header</a> : ply_header,
    <a href="#fld-ply_document.elements">elements</a> : (string * prop_value vector vector) list
  }
  type <a href="#type-read_options">read_options</a> = {
    <a href="#fld-read_options.limits">limits</a> : MeshIoLimits.limits,
    <a href="#fld-read_options.triangulatemode">triangulateMode</a> : PolyMesh.triangulate_mode
  }
  type <a href="#type-write_options">write_options</a> = {
    <a href="#fld-write_options.format">format</a> : ply_format,
    <a href="#fld-write_options.doubleprecision">doublePrecision</a> : bool,
    <a href="#fld-write_options.comments">comments</a> : string list
  }
  val <a href="#val-defaultreadoptions">defaultReadOptions</a> : read_options
  val <a href="#val-defaultwriteoptions">defaultWriteOptions</a> : write_options
  val <a href="#val-readheader">readHeader</a> : MeshIoLimits.limits -&gt; ByteSource.source -&gt; {<a href="#fld-readheader.header">header</a> : ply_header, <a href="#fld-readheader.dataoffset">dataOffset</a> : IntInf.int}
  val <a href="#val-decodemesh">decodeMesh</a> : read_options -&gt; Word8Vector.vector -&gt; Mesh.t
  val <a href="#val-decodepoly">decodePoly</a> : read_options -&gt; Word8Vector.vector -&gt; PolyMesh.t
  val <a href="#val-decodepointcloud">decodePointCloud</a> : MeshIoLimits.limits -&gt; Word8Vector.vector -&gt; MeshPointCloud.t
  val <a href="#val-decodedocument">decodeDocument</a> : MeshIoLimits.limits -&gt; Word8Vector.vector -&gt; ply_document
  val <a href="#val-encodemesh">encodeMesh</a> : write_options -&gt; Mesh.t -&gt; Word8Vector.vector
  val <a href="#val-encodepoly">encodePoly</a> : write_options -&gt; PolyMesh.t -&gt; Word8Vector.vector
  val <a href="#val-encodepointcloud">encodePointCloud</a> : write_options -&gt; MeshPointCloud.t -&gt; Word8Vector.vector
  val <a href="#val-encodedocument">encodeDocument</a> : ply_document -&gt; Word8Vector.vector
  val <a href="#val-readmeshfile">readMeshFile</a> : read_options -&gt; string -&gt; Mesh.t
  val <a href="#val-writemeshfile">writeMeshFile</a> : write_options -&gt; string -&gt; Mesh.t -&gt; unit
  val <a href="#val-streamread">streamRead</a> : read_options -&gt; ByteSource.source -&gt; {
    <a href="#fld-streamread.onheader">onHeader</a> : ply_header -&gt; unit,
    <a href="#fld-streamread.onvertex">onVertex</a> : Geom3d.point3 * Geom3d.vec3 option * (real * real * real * real) option -&gt; unit,
    <a href="#fld-streamread.onface">onFace</a> : int vector -&gt; unit
  } -&gt; unit
  val <a href="#val-streamwritemesh">streamWriteMesh</a> : write_options -&gt; {
    <a href="#fld-streamwritemesh.vertexcount">vertexCount</a> : int,
    <a href="#fld-streamwritemesh.facecount">faceCount</a> : int,
    <a href="#fld-streamwritemesh.hasnormals">hasNormals</a> : bool,
    <a href="#fld-streamwritemesh.hascolors">hasColors</a> : bool,
    <a href="#fld-streamwritemesh.writevertices">writeVertices</a> : (Geom3d.point3 * Geom3d.vec3 option * (real * real * real * real) option -&gt; unit) -&gt; unit,
    <a href="#fld-streamwritemesh.writefaces">writeFaces</a> : (int vector -&gt; unit) -&gt; unit
  } -&gt; ByteSink.sink -&gt; unit
end
</pre>

## Types

### <a name="type-ply_format"></a>`ply_format`

```sml
datatype ply_format =
    PlyAscii
  | PlyBinaryLittle
  | PlyBinaryBig
```

PLY wire encoding format.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-plyascii"></a>`PlyAscii` |  | Human-readable decimal ASCII (`format ascii 1.0`). |
| <a name="con-plybinarylittle"></a>`PlyBinaryLittle` |  | IEEE-754 / two's-complement little-endian binary (`format binary_little_endian 1.0`). |
| <a name="con-plybinarybig"></a>`PlyBinaryBig` |  | IEEE-754 / two's-complement big-endian binary (`format binary_big_endian 1.0`). |

### <a name="type-scalar_type"></a>`scalar_type`

```sml
datatype scalar_type =
    PlyInt8
  | PlyUInt8
  | PlyInt16
  | PlyUInt16
  | PlyInt32
  | PlyUInt32
  | PlyFloat32
  | PlyFloat64
```

PLY primitive scalar type tag.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-plyint8"></a>`PlyInt8` |  | Signed 8-bit integer (`char` / `int8`). |
| <a name="con-plyuint8"></a>`PlyUInt8` |  | Unsigned 8-bit integer (`uchar` / `uint8`). |
| <a name="con-plyint16"></a>`PlyInt16` |  | Signed 16-bit integer (`short` / `int16`). |
| <a name="con-plyuint16"></a>`PlyUInt16` |  | Unsigned 16-bit integer (`ushort` / `uint16`). |
| <a name="con-plyint32"></a>`PlyInt32` |  | Signed 32-bit integer (`int` / `int32`). |
| <a name="con-plyuint32"></a>`PlyUInt32` |  | Unsigned 32-bit integer (`uint` / `uint32`). |
| <a name="con-plyfloat32"></a>`PlyFloat32` |  | 32-bit IEEE-754 float (`float` / `float32`). |
| <a name="con-plyfloat64"></a>`PlyFloat64` |  | 64-bit IEEE-754 double (`double` / `float64`). |

### <a name="type-property_decl"></a>`property_decl`

```sml
datatype property_decl =
    PropScalar of {name : string, ty : scalar_type}
  | PropList of {name : string, countTy : scalar_type, itemTy : scalar_type}
```

Typed PLY property declaration inside an element header.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-propscalar"></a>`PropScalar` | `{name : string, ty : scalar_type}` | Single scalar property. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-propscalar.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-propscalar.ty"></a>`ty` | `scalar_type` |  |
| <a name="con-proplist"></a>`PropList` | `{name : string, countTy : scalar_type, itemTy : scalar_type}` | Variable-length list property. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-proplist.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-proplist.countty"></a>`countTy` | `scalar_type` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-proplist.itemty"></a>`itemTy` | `scalar_type` |  |

### <a name="type-element_decl"></a>`element_decl`

```sml
type element_decl = {
  name : string,
  count : int,
  properties : property_decl list
}
```

Element block declaration in a PLY header.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-element_decl.name"></a>`name` | `string` |  |
| <a name="fld-element_decl.count"></a>`count` | `int` |  |
| <a name="fld-element_decl.properties"></a>`properties` | `property_decl list` |  |

### <a name="type-ply_header"></a>`ply_header`

```sml
type ply_header = {
  format : ply_format,
  comments : string list,
  objInfo : string list,
  elements : element_decl list
}
```

Parsed PLY header metadata.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ply_header.format"></a>`format` | `ply_format` |  |
| <a name="fld-ply_header.comments"></a>`comments` | `string list` |  |
| <a name="fld-ply_header.objinfo"></a>`objInfo` | `string list` |  |
| <a name="fld-ply_header.elements"></a>`elements` | `element_decl list` |  |

### <a name="type-prop_value"></a>`prop_value`

```sml
datatype prop_value =
    ValInt of int
  | ValReal of real
  | ValIntList of int vector
  | ValRealList of RealVector.vector
```

Runtime typed scalar value in a generic [`ply_document`](#type-ply_document).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-valint"></a>`ValInt` | `int` | Scalar integer property value. |
| <a name="con-valreal"></a>`ValReal` | `real` | Scalar floating-point property value. |
| <a name="con-valintlist"></a>`ValIntList` | `int vector` | Integer list property value (e.g. `vertex_indices`). |
| <a name="con-valreallist"></a>`ValRealList` | `RealVector.vector` | Floating-point list property value (e.g. `texcoord`). |

### <a name="type-ply_document"></a>`ply_document`

```sml
type ply_document = {
  header : ply_header,
  elements : (string * prop_value vector vector) list
}
```

Generic lossless PLY document preserving arbitrary custom elements and properties.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ply_document.header"></a>`header` | `ply_header` |  |
| <a name="fld-ply_document.elements"></a>`elements` | `(string * prop_value vector vector) list` |  |

### <a name="type-read_options"></a>`read_options`

```sml
type read_options = {
  limits : MeshIoLimits.limits,
  triangulateMode : PolyMesh.triangulate_mode
}
```

Options controlling PLY decoding.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-read_options.limits"></a>`limits` | `MeshIoLimits.limits` |  |
| <a name="fld-read_options.triangulatemode"></a>`triangulateMode` | `PolyMesh.triangulate_mode` |  |

### <a name="type-write_options"></a>`write_options`

```sml
type write_options = {
  format : ply_format,
  doublePrecision : bool,
  comments : string list
}
```

Options controlling PLY encoding.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-write_options.format"></a>`format` | `ply_format` |  |
| <a name="fld-write_options.doubleprecision"></a>`doublePrecision` | `bool` |  |
| <a name="fld-write_options.comments"></a>`comments` | `string list` |  |

## Defaults and header inspection

### <a name="val-defaultreadoptions"></a>`defaultReadOptions`

```sml
val defaultReadOptions : read_options
```

Default PLY read options ([`MeshIoLimits.default`](../sig/MESH_IO_LIMITS.md#val-default), `Earcut`).

### <a name="val-defaultwriteoptions"></a>`defaultWriteOptions`

```sml
val defaultWriteOptions : write_options
```

Default binary little-endian float32 PLY write options.

### <a name="val-readheader"></a>`readHeader`

```sml
val readHeader : MeshIoLimits.limits -> ByteSource.source -> {header : ply_header, dataOffset : IntInf.int}
```

`readHeader limits src` parses only the PLY header in O(1) memory, returning the header and byte offset of the payload.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-readheader.header"></a>`header` | `ply_header` |  |
| <a name="fld-readheader.dataoffset"></a>`dataOffset` | `IntInf.int` |  |

## High-level mesh and point-cloud codecs

### <a name="val-decodemesh"></a>`decodeMesh`

```sml
val decodeMesh : read_options -> Word8Vector.vector -> Mesh.t
```

`decodeMesh opts bytes` decodes a PLY buffer (triangles, N-gons, or `tristrips`) into [`Mesh.t`](../../mesh/sig/MESH.md#type-t).

### <a name="val-decodepoly"></a>`decodePoly`

```sml
val decodePoly : read_options -> Word8Vector.vector -> PolyMesh.t
```

`decodePoly opts bytes` decodes a PLY buffer losslessly into [`PolyMesh.t`](../../mesh/sig/POLY_MESH.md#type-t).

### <a name="val-decodepointcloud"></a>`decodePointCloud`

```sml
val decodePointCloud : MeshIoLimits.limits -> Word8Vector.vector -> MeshPointCloud.t
```

`decodePointCloud limits bytes` decodes vertex positions, normals, colors, and custom properties into [`MeshPointCloud.t`](../../mesh-geom/sig/MESH_POINT_CLOUD.md#type-t).

### <a name="val-decodedocument"></a>`decodeDocument`

```sml
val decodeDocument : MeshIoLimits.limits -> Word8Vector.vector -> ply_document
```

`decodeDocument limits bytes` decodes an arbitrary PLY file losslessly into [`ply_document`](#type-ply_document).

### <a name="val-encodemesh"></a>`encodeMesh`

```sml
val encodeMesh : write_options -> Mesh.t -> Word8Vector.vector
```

`encodeMesh opts m` encodes [`Mesh.t`](../../mesh/sig/MESH.md#type-t) (positions, normals, UVs, colors, custom attrs) to PLY bytes.

### <a name="val-encodepoly"></a>`encodePoly`

```sml
val encodePoly : write_options -> PolyMesh.t -> Word8Vector.vector
```

`encodePoly opts pm` encodes [`PolyMesh.t`](../../mesh/sig/POLY_MESH.md#type-t) to PLY bytes preserving quads and N-gons.

### <a name="val-encodepointcloud"></a>`encodePointCloud`

```sml
val encodePointCloud : write_options -> MeshPointCloud.t -> Word8Vector.vector
```

`encodePointCloud opts pc` encodes [`MeshPointCloud.t`](../../mesh-geom/sig/MESH_POINT_CLOUD.md#type-t) to PLY bytes.

### <a name="val-encodedocument"></a>`encodeDocument`

```sml
val encodeDocument : ply_document -> Word8Vector.vector
```

`encodeDocument doc` serializes a generic [`ply_document`](#type-ply_document) according to `#format (#header doc)`.

### <a name="val-readmeshfile"></a>`readMeshFile`

```sml
val readMeshFile : read_options -> string -> Mesh.t
```

`readMeshFile opts path` reads a PLY file from disk into [`Mesh.t`](../../mesh/sig/MESH.md#type-t).

### <a name="val-writemeshfile"></a>`writeMeshFile`

```sml
val writeMeshFile : write_options -> string -> Mesh.t -> unit
```

`writeMeshFile opts path m` writes `m` to disk as a PLY file.

## O(1)-memory streaming codecs

### <a name="val-streamread"></a>`streamRead`

```sml
val streamRead : read_options -> ByteSource.source -> {
  onHeader : ply_header -> unit,
  onVertex : Geom3d.point3 * Geom3d.vec3 option * (real * real * real * real) option -> unit,
  onFace : int vector -> unit
} -> unit
```

`streamRead opts src callbacks` streams vertex and face records from a [`ByteSource.source`](../../io/sig/BYTE_SOURCE.md#type-source) in O(1) memory.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-streamread.onheader"></a>`onHeader` | `ply_header -> unit` |  |
| <a name="fld-streamread.onvertex"></a>`onVertex` | `Geom3d.point3 * Geom3d.vec3 option * (real * real * real * real) option -> unit` |  |
| <a name="fld-streamread.onface"></a>`onFace` | `int vector -> unit` |  |

### <a name="val-streamwritemesh"></a>`streamWriteMesh`

```sml
val streamWriteMesh : write_options -> {
  vertexCount : int,
  faceCount : int,
  hasNormals : bool,
  hasColors : bool,
  writeVertices : (Geom3d.point3 * Geom3d.vec3 option * (real * real * real * real) option -> unit) -> unit,
  writeFaces : (int vector -> unit) -> unit
} -> ByteSink.sink -> unit
```

`streamWriteMesh opts cfg sink` writes a binary or ASCII PLY mesh into [`ByteSink.sink`](../../io/sig/BYTE_SINK.md#type-sink) in O(1) memory.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-streamwritemesh.vertexcount"></a>`vertexCount` | `int` |  |
| <a name="fld-streamwritemesh.facecount"></a>`faceCount` | `int` |  |
| <a name="fld-streamwritemesh.hasnormals"></a>`hasNormals` | `bool` |  |
| <a name="fld-streamwritemesh.hascolors"></a>`hasColors` | `bool` |  |
| <a name="fld-streamwritemesh.writevertices"></a>`writeVertices` | `(Geom3d.point3 * Geom3d.vec3 option * (real * real * real * real) option -> unit) -> unit` |  |
| <a name="fld-streamwritemesh.writefaces"></a>`writeFaces` | `(int vector -> unit) -> unit` |  |

---

<sub>Generated by runedoc from lib/mesh/io/mesh\_ply\_sig.sml; do not edit.</sub>
