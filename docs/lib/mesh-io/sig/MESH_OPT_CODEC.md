# signature MESH_OPT_CODEC

[3D Asset and Mesh I/O](../README.md) &rsaquo; Graphics &rsaquo; **MESH_OPT_CODEC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/mesh/io/mesh\_opt\_codec\_sig.sml](../../../../lib/mesh/io/mesh_opt_codec_sig.sml) |

## Synopsis

```sml
signature MESH_OPT_CODEC
structure MeshOptCodec :> MESH_OPT_CODEC
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MeshOptCodec`](../str/MeshOptCodec.md) |  | [lib/mesh/io/mesh\_opt\_codec.sml](../../../../lib/mesh/io/mesh_opt_codec.sml) |

Pure Standard ML '97 `EXT_meshopt_compression` (meshoptimizer v0/v1) vertex,
triangle-index, index-sequence, and octahedral/quaternion/exponential filter
encoder and decoder for bit-exact glTF 2.0 buffer-view compression.

## Contents

[Types](#types) &middot;
[Decoding and encoding](#decoding-and-encoding)

## Interface

<pre>
signature MESH_OPT_CODEC =
sig
  datatype <a href="#type-mode">mode</a> =
      <a href="#con-modeattributes">ModeAttributes</a>
    | <a href="#con-modetriangles">ModeTriangles</a>
    | <a href="#con-modeindices">ModeIndices</a>
  datatype <a href="#type-filter">filter</a> =
      <a href="#con-filternone">FilterNone</a>
    | <a href="#con-filteroctahedral">FilterOctahedral</a>
    | <a href="#con-filterquaternion">FilterQuaternion</a>
    | <a href="#con-filterexponential">FilterExponential</a>
  val <a href="#val-decodebuffer">decodeBuffer</a> : {
    <a href="#fld-decodebuffer.limits">limits</a> : MeshIoLimits.limits,
    <a href="#fld-decodebuffer.count">count</a> : int,
    <a href="#fld-decodebuffer.bytestride">byteStride</a> : int,
    <a href="#fld-decodebuffer.mode">mode</a> : mode,
    <a href="#fld-decodebuffer.filter">filter</a> : filter
  } -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-encodebuffer">encodeBuffer</a> : {
    <a href="#fld-encodebuffer.count">count</a> : int,
    <a href="#fld-encodebuffer.bytestride">byteStride</a> : int,
    <a href="#fld-encodebuffer.mode">mode</a> : mode,
    <a href="#fld-encodebuffer.filter">filter</a> : filter,
    <a href="#fld-encodebuffer.version">version</a> : int
  } -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decodevertexbuffer">decodeVertexBuffer</a> : {<a href="#fld-decodevertexbuffer.limits">limits</a> : MeshIoLimits.limits, <a href="#fld-decodevertexbuffer.count">count</a> : int, <a href="#fld-decodevertexbuffer.bytestride">byteStride</a> : int} -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-encodevertexbuffer">encodeVertexBuffer</a> : {<a href="#fld-encodevertexbuffer.count">count</a> : int, <a href="#fld-encodevertexbuffer.bytestride">byteStride</a> : int} -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-decodeindexbuffer">decodeIndexBuffer</a> : {<a href="#fld-decodeindexbuffer.limits">limits</a> : MeshIoLimits.limits, <a href="#fld-decodeindexbuffer.indexcount">indexCount</a> : int, <a href="#fld-decodeindexbuffer.indexsize">indexSize</a> : int} -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-encodeindexbuffer">encodeIndexBuffer</a> : {<a href="#fld-encodeindexbuffer.indexcount">indexCount</a> : int, <a href="#fld-encodeindexbuffer.indexsize">indexSize</a> : int} -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-applyfilter">applyFilter</a> : {<a href="#fld-applyfilter.filter">filter</a> : filter, <a href="#fld-applyfilter.count">count</a> : int, <a href="#fld-applyfilter.bytestride">byteStride</a> : int} -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-unapplyfilter">unapplyFilter</a> : {<a href="#fld-unapplyfilter.filter">filter</a> : filter, <a href="#fld-unapplyfilter.count">count</a> : int, <a href="#fld-unapplyfilter.bytestride">byteStride</a> : int} -&gt; Word8Vector.vector -&gt; Word8Vector.vector
end
</pre>

## Types

### <a name="type-mode"></a>`mode`

```sml
datatype mode =
    ModeAttributes
  | ModeTriangles
  | ModeIndices
```

`EXT_meshopt_compression` buffer coding mode.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-modeattributes"></a>`ModeAttributes` |  | Interleaved fixed-stride vertex attribute delta/zigzag/bit-packed coding. |
| <a name="con-modetriangles"></a>`ModeTriangles` |  | High-watermark edge-FIFO triangle index buffer coding. |
| <a name="con-modeindices"></a>`ModeIndices` |  | General index-sequence delta/zigzag coding. |

### <a name="type-filter"></a>`filter`

```sml
datatype filter =
    FilterNone
  | FilterOctahedral
  | FilterQuaternion
  | FilterExponential
```

Optional reversible post-decode / pre-encode attribute filter.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-filternone"></a>`FilterNone` |  | Raw byte-stream pass-through. |
| <a name="con-filteroctahedral"></a>`FilterOctahedral` |  | Octahedral unit-vector decoding (`4` or `8` byte stride). |
| <a name="con-filterquaternion"></a>`FilterQuaternion` |  | Compact 8-byte `(x, y, z, maxIdx)` unit-quaternion decoding. |
| <a name="con-filterexponential"></a>`FilterExponential` |  | Shared-exponent floating-point decoding (`4*k` byte stride). |

## Decoding and encoding

### <a name="val-decodebuffer"></a>`decodeBuffer`

```sml
val decodeBuffer : {
  limits : MeshIoLimits.limits,
  count : int,
  byteStride : int,
  mode : mode,
  filter : filter
} -> Word8Vector.vector -> Word8Vector.vector
```

`decodeBuffer cfg bytes` decompresses a meshopt buffer view into `count * byteStride` bytes, enforcing `limits`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decodebuffer.limits"></a>`limits` | `MeshIoLimits.limits` |  |
| <a name="fld-decodebuffer.count"></a>`count` | `int` |  |
| <a name="fld-decodebuffer.bytestride"></a>`byteStride` | `int` |  |
| <a name="fld-decodebuffer.mode"></a>`mode` | `mode` |  |
| <a name="fld-decodebuffer.filter"></a>`filter` | `filter` |  |

### <a name="val-encodebuffer"></a>`encodeBuffer`

```sml
val encodeBuffer : {
  count : int,
  byteStride : int,
  mode : mode,
  filter : filter,
  version : int
} -> Word8Vector.vector -> Word8Vector.vector
```

`encodeBuffer cfg bytes` compresses raw `count * byteStride` bytes using [`mode`](#type-mode) and [`filter`](#type-filter).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodebuffer.count"></a>`count` | `int` |  |
| <a name="fld-encodebuffer.bytestride"></a>`byteStride` | `int` |  |
| <a name="fld-encodebuffer.mode"></a>`mode` | `mode` |  |
| <a name="fld-encodebuffer.filter"></a>`filter` | `filter` |  |
| <a name="fld-encodebuffer.version"></a>`version` | `int` |  |

### <a name="val-decodevertexbuffer"></a>`decodeVertexBuffer`

```sml
val decodeVertexBuffer : {limits : MeshIoLimits.limits, count : int, byteStride : int} -> Word8Vector.vector -> Word8Vector.vector
```

`decodeVertexBuffer {limits, count, byteStride} bytes` decodes a [`ModeAttributes`](#con-modeattributes) stream without filter.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decodevertexbuffer.limits"></a>`limits` | `MeshIoLimits.limits` |  |
| <a name="fld-decodevertexbuffer.count"></a>`count` | `int` |  |
| <a name="fld-decodevertexbuffer.bytestride"></a>`byteStride` | `int` |  |

### <a name="val-encodevertexbuffer"></a>`encodeVertexBuffer`

```sml
val encodeVertexBuffer : {count : int, byteStride : int} -> Word8Vector.vector -> Word8Vector.vector
```

`encodeVertexBuffer {count, byteStride} bytes` encodes a [`ModeAttributes`](#con-modeattributes) stream without filter.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodevertexbuffer.count"></a>`count` | `int` |  |
| <a name="fld-encodevertexbuffer.bytestride"></a>`byteStride` | `int` |  |

### <a name="val-decodeindexbuffer"></a>`decodeIndexBuffer`

```sml
val decodeIndexBuffer : {limits : MeshIoLimits.limits, indexCount : int, indexSize : int} -> Word8Vector.vector -> Word8Vector.vector
```

`decodeIndexBuffer {limits, indexCount, indexSize} bytes` decodes a [`ModeTriangles`](#con-modetriangles) stream (`indexSize` \= 2 or 4).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decodeindexbuffer.limits"></a>`limits` | `MeshIoLimits.limits` |  |
| <a name="fld-decodeindexbuffer.indexcount"></a>`indexCount` | `int` |  |
| <a name="fld-decodeindexbuffer.indexsize"></a>`indexSize` | `int` |  |

### <a name="val-encodeindexbuffer"></a>`encodeIndexBuffer`

```sml
val encodeIndexBuffer : {indexCount : int, indexSize : int} -> Word8Vector.vector -> Word8Vector.vector
```

`encodeIndexBuffer {indexCount, indexSize} bytes` encodes a [`ModeTriangles`](#con-modetriangles) stream (`indexSize` \= 2 or 4).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodeindexbuffer.indexcount"></a>`indexCount` | `int` |  |
| <a name="fld-encodeindexbuffer.indexsize"></a>`indexSize` | `int` |  |

### <a name="val-applyfilter"></a>`applyFilter`

```sml
val applyFilter : {filter : filter, count : int, byteStride : int} -> Word8Vector.vector -> Word8Vector.vector
```

`applyFilter {filter, count, byteStride} bytes` applies the forward meshopt filter in place into a fresh vector.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-applyfilter.filter"></a>`filter` | `filter` |  |
| <a name="fld-applyfilter.count"></a>`count` | `int` |  |
| <a name="fld-applyfilter.bytestride"></a>`byteStride` | `int` |  |

### <a name="val-unapplyfilter"></a>`unapplyFilter`

```sml
val unapplyFilter : {filter : filter, count : int, byteStride : int} -> Word8Vector.vector -> Word8Vector.vector
```

`unapplyFilter {filter, count, byteStride} bytes` applies the inverse meshopt filter returning decoded attributes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-unapplyfilter.filter"></a>`filter` | `filter` |  |
| <a name="fld-unapplyfilter.count"></a>`count` | `int` |  |
| <a name="fld-unapplyfilter.bytestride"></a>`byteStride` | `int` |  |

---

<sub>Generated by runedoc from lib/mesh/io/mesh\_opt\_codec\_sig.sml; do not edit.</sub>
