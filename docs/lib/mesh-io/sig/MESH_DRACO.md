# signature MESH_DRACO

[3D Asset and Mesh I/O](../README.md) &rsaquo; Graphics &rsaquo; **MESH_DRACO**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
| Tests | not listed |
| Source | [lib/mesh/io/mesh\_draco\_sig.sml](../../../../lib/mesh/io/mesh_draco_sig.sml) |

## Synopsis

```sml
signature MESH_DRACO
structure MeshDraco :> MESH_DRACO
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MeshDraco`](../str/MeshDraco.md) |  | [lib/mesh/io/mesh\_draco.sml](../../../../lib/mesh/io/mesh_draco.sml) |

Pure Standard ML '97 Google Draco (`.drc` bitstream v2.2 and glTF 2.0
`KHR_draco_mesh_compression`) decoder and encoder supporting EdgeBreaker
and sequential connectivity, rANS 8/16-bit entropy coding, octahedral normals,
quantization, Delta/Parallelogram/Multi-Parallelogram/TexCoord prediction,
and KD-tree point clouds.

## Contents

[Types](#types) &middot;
[Defaults, inspection, decoding, and encoding](#defaults-inspection-decoding-and-encoding)

## Interface

<pre>
signature MESH_DRACO =
sig
  datatype <a href="#type-geometry_kind">geometry_kind</a> =
      <a href="#con-dracopointcloud">DracoPointCloud</a>
    | <a href="#con-dracotrimesh">DracoTriMesh</a>
  datatype <a href="#type-encoding_method">encoding_method</a> =
      <a href="#con-methodsequential">MethodSequential</a>
    | <a href="#con-methodedgebreaker">MethodEdgeBreaker</a>
    | <a href="#con-methodkdtree">MethodKdTree</a>
  datatype <a href="#type-prediction_scheme">prediction_scheme</a> =
      <a href="#con-prednone">PredNone</a>
    | <a href="#con-preddifference">PredDifference</a>
    | <a href="#con-predparallelogram">PredParallelogram</a>
    | <a href="#con-predmultiparallelogram">PredMultiParallelogram</a>
    | <a href="#con-predconstrainedmultiparallelogram">PredConstrainedMultiParallelogram</a>
    | <a href="#con-predtexcoordsportable">PredTexCoordsPortable</a>
    | <a href="#con-predgeometricnormal">PredGeometricNormal</a>
  datatype <a href="#type-attr_kind">attr_kind</a> =
      <a href="#con-attrposition">AttrPosition</a>
    | <a href="#con-attrnormal">AttrNormal</a>
    | <a href="#con-attrcolor">AttrColor</a>
    | <a href="#con-attrtexcoord">AttrTexCoord</a>
    | <a href="#con-attrgeneric">AttrGeneric</a>
  type <a href="#type-draco_attribute">draco_attribute</a> = {
    <a href="#fld-draco_attribute.uniqueid">uniqueId</a> : int,
    <a href="#fld-draco_attribute.kind">kind</a> : attr_kind,
    <a href="#fld-draco_attribute.components">components</a> : int,
    <a href="#fld-draco_attribute.normalized">normalized</a> : bool,
    <a href="#fld-draco_attribute.data">data</a> : Mesh.custom_attr
  }
  type <a href="#type-draco_header">draco_header</a> = {
    <a href="#fld-draco_header.majorversion">majorVersion</a> : int,
    <a href="#fld-draco_header.minorversion">minorVersion</a> : int,
    <a href="#fld-draco_header.geometrykind">geometryKind</a> : geometry_kind,
    <a href="#fld-draco_header.method">method</a> : encoding_method,
    <a href="#fld-draco_header.hasmetadata">hasMetadata</a> : bool
  }
  type <a href="#type-draco_payload">draco_payload</a> = {
    <a href="#fld-draco_payload.header">header</a> : draco_header,
    <a href="#fld-draco_payload.vertexcount">vertexCount</a> : int,
    <a href="#fld-draco_payload.indices">indices</a> : int vector option,
    <a href="#fld-draco_payload.attributes">attributes</a> : draco_attribute vector
  }
  type <a href="#type-encode_options">encode_options</a> = {
    <a href="#fld-encode_options.method">method</a> : encoding_method,
    <a href="#fld-encode_options.usevalenceedgebreaker">useValenceEdgeBreaker</a> : bool,
    <a href="#fld-encode_options.positionbits">positionBits</a> : int,
    <a href="#fld-encode_options.normalbits">normalBits</a> : int,
    <a href="#fld-encode_options.texcoordbits">texcoordBits</a> : int,
    <a href="#fld-encode_options.colorbits">colorBits</a> : int,
    <a href="#fld-encode_options.genericbits">genericBits</a> : int,
    <a href="#fld-encode_options.octahedralnormals">octahedralNormals</a> : bool,
    <a href="#fld-encode_options.prediction">prediction</a> : prediction_scheme
  }
  val <a href="#val-defaultencodeoptions">defaultEncodeOptions</a> : encode_options
  val <a href="#val-inspectheader">inspectHeader</a> : Word8Vector.vector -&gt; draco_header
  val <a href="#val-decodepayload">decodePayload</a> : MeshIoLimits.limits -&gt; Word8Vector.vector -&gt; draco_payload
  val <a href="#val-decodemesh">decodeMesh</a> : MeshIoLimits.limits -&gt; Word8Vector.vector -&gt; Mesh.t
  val <a href="#val-decodepointcloud">decodePointCloud</a> : MeshIoLimits.limits -&gt; Word8Vector.vector -&gt; MeshPointCloud.t
  val <a href="#val-encodemesh">encodeMesh</a> : encode_options -&gt; Mesh.t -&gt; {
    <a href="#fld-encodemesh.bytes">bytes</a> : Word8Vector.vector,
    <a href="#fld-encodemesh.attrids">attrIds</a> : (string * int) list
  }
  val <a href="#val-encodepointcloud">encodePointCloud</a> : encode_options -&gt; MeshPointCloud.t -&gt; Word8Vector.vector
  val <a href="#val-readmeshfile">readMeshFile</a> : MeshIoLimits.limits -&gt; string -&gt; Mesh.t
  val <a href="#val-writemeshfile">writeMeshFile</a> : encode_options -&gt; string -&gt; Mesh.t -&gt; unit
end
</pre>

## Types

### <a name="type-geometry_kind"></a>`geometry_kind`

```sml
datatype geometry_kind =
    DracoPointCloud
  | DracoTriMesh
```

Encoded Draco geometry kind stored in the 10-byte `DRACO` bitstream header.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-dracopointcloud"></a>`DracoPointCloud` |  | Unconnected 3D point cloud (Sequential or KD-tree). |
| <a name="con-dracotrimesh"></a>`DracoTriMesh` |  | Indexed triangle mesh (Sequential or EdgeBreaker). |

### <a name="type-encoding_method"></a>`encoding_method`

```sml
datatype encoding_method =
    MethodSequential
  | MethodEdgeBreaker
  | MethodKdTree
```

Draco connectivity / spatial encoding method.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-methodsequential"></a>`MethodSequential` |  | Direct sequential connectivity / attribute coding. |
| <a name="con-methodedgebreaker"></a>`MethodEdgeBreaker` |  | Standard or valence-based EdgeBreaker CLERS connectivity coding. |
| <a name="con-methodkdtree"></a>`MethodKdTree` |  | Integer KD-tree point-cloud coding. |

### <a name="type-prediction_scheme"></a>`prediction_scheme`

```sml
datatype prediction_scheme =
    PredNone
  | PredDifference
  | PredParallelogram
  | PredMultiParallelogram
  | PredConstrainedMultiParallelogram
  | PredTexCoordsPortable
  | PredGeometricNormal
```

Draco attribute prediction scheme.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-prednone"></a>`PredNone` |  | No attribute prediction; encode raw quantized values. |
| <a name="con-preddifference"></a>`PredDifference` |  | Simple previous-element delta prediction. |
| <a name="con-predparallelogram"></a>`PredParallelogram` |  | Single-triangle parallelogram corner prediction. |
| <a name="con-predmultiparallelogram"></a>`PredMultiParallelogram` |  | Averaged multi-parallelogram prediction over visited adjacent faces. |
| <a name="con-predconstrainedmultiparallelogram"></a>`PredConstrainedMultiParallelogram` |  | Edge-constrained multi-parallelogram prediction (Draco default for positions). |
| <a name="con-predtexcoordsportable"></a>`PredTexCoordsPortable` |  | UV-seam-aware portable texture coordinate prediction. |
| <a name="con-predgeometricnormal"></a>`PredGeometricNormal` |  | Local face-normal prediction for octahedral vertex normals. |

### <a name="type-attr_kind"></a>`attr_kind`

```sml
datatype attr_kind =
    AttrPosition
  | AttrNormal
  | AttrColor
  | AttrTexCoord
  | AttrGeneric
```

Semantic attribute role matching Draco `GeometryAttribute::Type`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-attrposition"></a>`AttrPosition` |  | 3D spatial position attribute (`0`). |
| <a name="con-attrnormal"></a>`AttrNormal` |  | Unit surface normal attribute (`1`). |
| <a name="con-attrcolor"></a>`AttrColor` |  | RGB or RGBA vertex color attribute (`2`). |
| <a name="con-attrtexcoord"></a>`AttrTexCoord` |  | 2D texture coordinate attribute (`3`). |
| <a name="con-attrgeneric"></a>`AttrGeneric` |  | Arbitrary custom/skinning/tangent generic attribute (`4`). |

### <a name="type-draco_attribute"></a>`draco_attribute`

```sml
type draco_attribute = {
  uniqueId : int,
  kind : attr_kind,
  components : int,
  normalized : bool,
  data : Mesh.custom_attr
}
```

Decoded or encoded Draco attribute channel carrying its unique ID for glTF "KHR\_draco\_mesh\_compression.attributes".

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-draco_attribute.uniqueid"></a>`uniqueId` | `int` |  |
| <a name="fld-draco_attribute.kind"></a>`kind` | `attr_kind` |  |
| <a name="fld-draco_attribute.components"></a>`components` | `int` |  |
| <a name="fld-draco_attribute.normalized"></a>`normalized` | `bool` |  |
| <a name="fld-draco_attribute.data"></a>`data` | `Mesh.custom_attr` |  |

### <a name="type-draco_header"></a>`draco_header`

```sml
type draco_header = {
  majorVersion : int,
  minorVersion : int,
  geometryKind : geometry_kind,
  method : encoding_method,
  hasMetadata : bool
}
```

Parsed Draco bitstream header metadata.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-draco_header.majorversion"></a>`majorVersion` | `int` |  |
| <a name="fld-draco_header.minorversion"></a>`minorVersion` | `int` |  |
| <a name="fld-draco_header.geometrykind"></a>`geometryKind` | `geometry_kind` |  |
| <a name="fld-draco_header.method"></a>`method` | `encoding_method` |  |
| <a name="fld-draco_header.hasmetadata"></a>`hasMetadata` | `bool` |  |

### <a name="type-draco_payload"></a>`draco_payload`

```sml
type draco_payload = {
  header : draco_header,
  vertexCount : int,
  indices : int vector option,
  attributes : draco_attribute vector
}
```

Complete decoded Draco payload preserving attribute unique IDs for glTF mapping.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-draco_payload.header"></a>`header` | `draco_header` |  |
| <a name="fld-draco_payload.vertexcount"></a>`vertexCount` | `int` |  |
| <a name="fld-draco_payload.indices"></a>`indices` | `int vector option` |  |
| <a name="fld-draco_payload.attributes"></a>`attributes` | `draco_attribute vector` |  |

### <a name="type-encode_options"></a>`encode_options`

```sml
type encode_options = {
  method : encoding_method,
  useValenceEdgeBreaker : bool,
  positionBits : int,
  normalBits : int,
  texcoordBits : int,
  colorBits : int,
  genericBits : int,
  octahedralNormals : bool,
  prediction : prediction_scheme
}
```

Quantization and compression configuration for Draco encoding.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encode_options.method"></a>`method` | `encoding_method` |  |
| <a name="fld-encode_options.usevalenceedgebreaker"></a>`useValenceEdgeBreaker` | `bool` |  |
| <a name="fld-encode_options.positionbits"></a>`positionBits` | `int` |  |
| <a name="fld-encode_options.normalbits"></a>`normalBits` | `int` |  |
| <a name="fld-encode_options.texcoordbits"></a>`texcoordBits` | `int` |  |
| <a name="fld-encode_options.colorbits"></a>`colorBits` | `int` |  |
| <a name="fld-encode_options.genericbits"></a>`genericBits` | `int` |  |
| <a name="fld-encode_options.octahedralnormals"></a>`octahedralNormals` | `bool` |  |
| <a name="fld-encode_options.prediction"></a>`prediction` | `prediction_scheme` |  |

## Defaults, inspection, decoding, and encoding

### <a name="val-defaultencodeoptions"></a>`defaultEncodeOptions`

```sml
val defaultEncodeOptions : encode_options
```

Default balanced Draco encode options (valence EdgeBreaker, 14-bit pos, 10-bit octahedral normal, 12-bit UV).

### <a name="val-inspectheader"></a>`inspectHeader`

```sml
val inspectHeader : Word8Vector.vector -> draco_header
```

`inspectHeader bytes` parses and validates the 10-byte `DRACO` bitstream header without decoding payload.

### <a name="val-decodepayload"></a>`decodePayload`

```sml
val decodePayload : MeshIoLimits.limits -> Word8Vector.vector -> draco_payload
```

`decodePayload limits bytes` decodes a `.drc` bitstream into [`draco_payload`](#type-draco_payload), enforcing [`MeshIoLimits.limits`](../sig/MESH_IO_LIMITS.md#type-limits).

### <a name="val-decodemesh"></a>`decodeMesh`

```sml
val decodeMesh : MeshIoLimits.limits -> Word8Vector.vector -> Mesh.t
```

`decodeMesh limits bytes` decodes a `.drc` triangle-mesh bitstream directly into [`Mesh.t`](../../mesh/sig/MESH.md#type-t).

### <a name="val-decodepointcloud"></a>`decodePointCloud`

```sml
val decodePointCloud : MeshIoLimits.limits -> Word8Vector.vector -> MeshPointCloud.t
```

`decodePointCloud limits bytes` decodes a `.drc` point-cloud bitstream directly into [`MeshPointCloud.t`](../../mesh-geom/sig/MESH_POINT_CLOUD.md#type-t).

### <a name="val-encodemesh"></a>`encodeMesh`

```sml
val encodeMesh : encode_options -> Mesh.t -> {
  bytes : Word8Vector.vector,
  attrIds : (string * int) list
}
```

`encodeMesh opts m` encodes [`Mesh.t`](../../mesh/sig/MESH.md#type-t) into a Draco v2.2 `.drc` bitstream and returns its attribute unique-ID mapping.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodemesh.bytes"></a>`bytes` | `Word8Vector.vector` |  |
| <a name="fld-encodemesh.attrids"></a>`attrIds` | `(string * int) list` |  |

### <a name="val-encodepointcloud"></a>`encodePointCloud`

```sml
val encodePointCloud : encode_options -> MeshPointCloud.t -> Word8Vector.vector
```

`encodePointCloud opts pc` encodes [`MeshPointCloud.t`](../../mesh-geom/sig/MESH_POINT_CLOUD.md#type-t) into a Draco v2.2 `.drc` point-cloud bitstream.

### <a name="val-readmeshfile"></a>`readMeshFile`

```sml
val readMeshFile : MeshIoLimits.limits -> string -> Mesh.t
```

`readMeshFile limits path` loads a standalone `.drc` file from disk into [`Mesh.t`](../../mesh/sig/MESH.md#type-t).

### <a name="val-writemeshfile"></a>`writeMeshFile`

```sml
val writeMeshFile : encode_options -> string -> Mesh.t -> unit
```

`writeMeshFile opts path m` writes `m` as a standalone `.drc` file.

---

<sub>Generated by runedoc from lib/mesh/io/mesh\_draco\_sig.sml; do not edit.</sub>
