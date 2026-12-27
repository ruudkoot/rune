# signature MESH_STL

[3D Asset and Mesh I/O](../README.md) &rsaquo; Graphics &rsaquo; **MESH_STL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/mesh/io/mesh\_stl\_sig.sml](../../../../lib/mesh/io/mesh_stl_sig.sml) |

## Synopsis

```sml
signature MESH_STL
structure MeshStl :> MESH_STL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MeshStl`](../str/MeshStl.md) |  | [lib/mesh/io/mesh\_stl.sml](../../../../lib/mesh/io/mesh_stl.sml) |

ASCII and binary little-endian STL reader, writer, validator, and O(1)-memory
streaming codec with VisCAM/Materialise 15-bit per-facet color support and
strict binary-vs-ASCII auto-detection.

## Contents

[Types](#types) &middot;
[Defaults and whole-buffer codecs](#defaults-and-whole-buffer-codecs) &middot;
[O(1)-memory streaming codecs](#o1-memory-streaming-codecs)

## Interface

<pre>
signature MESH_STL =
sig
  datatype <a href="#type-stl_format">stl_format</a> =
      <a href="#con-stlascii">StlAscii</a>
    | <a href="#con-stlbinary">StlBinary</a>
  type <a href="#type-facet">facet</a> = {
    <a href="#fld-facet.normal">normal</a> : Geom3d.vec3,
    <a href="#fld-facet.v0">v0</a> : Geom3d.point3,
    <a href="#fld-facet.v1">v1</a> : Geom3d.point3,
    <a href="#fld-facet.v2">v2</a> : Geom3d.point3,
    <a href="#fld-facet.attr">attr</a> : Word16.word
  }
  type <a href="#type-read_options">read_options</a> = {
    <a href="#fld-read_options.limits">limits</a> : MeshIoLimits.limits,
    <a href="#fld-read_options.weldtolerance">weldTolerance</a> : real option,
    <a href="#fld-read_options.decodeviscamcolors">decodeVisCamColors</a> : bool,
    <a href="#fld-read_options.strictcounts">strictCounts</a> : bool
  }
  type <a href="#type-write_options">write_options</a> = {
    <a href="#fld-write_options.format">format</a> : stl_format,
    <a href="#fld-write_options.header">header</a> : string,
    <a href="#fld-write_options.encodeviscamcolors">encodeVisCamColors</a> : bool
  }
  val <a href="#val-defaultreadoptions">defaultReadOptions</a> : read_options
  val <a href="#val-defaultwriteoptions">defaultWriteOptions</a> : write_options
  val <a href="#val-detectformat">detectFormat</a> : Word8Vector.vector -&gt; stl_format
  val <a href="#val-decode">decode</a> : read_options -&gt; Word8Vector.vector -&gt; Mesh.t
  val <a href="#val-decodestring">decodeString</a> : read_options -&gt; string -&gt; Mesh.t
  val <a href="#val-encode">encode</a> : write_options -&gt; Mesh.t -&gt; Word8Vector.vector
  val <a href="#val-encodestring">encodeString</a> : {<a href="#fld-encodestring.solidname">solidName</a> : string} -&gt; Mesh.t -&gt; string
  val <a href="#val-readfile">readFile</a> : read_options -&gt; string -&gt; Mesh.t
  val <a href="#val-writefile">writeFile</a> : write_options -&gt; string -&gt; Mesh.t -&gt; unit
  val <a href="#val-streamread">streamRead</a> : read_options -&gt; ByteSource.source -&gt; (facet * 'a -&gt; 'a) -&gt; 'a -&gt; 'a
  val <a href="#val-streamwrite">streamWrite</a> : write_options -&gt; {
    <a href="#fld-streamwrite.trianglecount">triangleCount</a> : int option,
    <a href="#fld-streamwrite.writefacets">writeFacets</a> : (facet -&gt; unit) -&gt; unit
  } -&gt; ByteSink.sink -&gt; unit
end
</pre>

## Types

### <a name="type-stl_format"></a>`stl_format`

```sml
datatype stl_format =
    StlAscii
  | StlBinary
```

STL serialization encoding.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-stlascii"></a>`StlAscii` |  | Human-readable `solid ... endsolid` text format. |
| <a name="con-stlbinary"></a>`StlBinary` |  | Compact 80-byte header + uint32 count + 50-byte facet records. |

### <a name="type-facet"></a>`facet`

```sml
type facet = {
  normal : Geom3d.vec3,
  v0 : Geom3d.point3,
  v1 : Geom3d.point3,
  v2 : Geom3d.point3,
  attr : Word16.word
}
```

Single raw STL triangle facet with stored normal and 16-bit binary attribute word.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-facet.normal"></a>`normal` | `Geom3d.vec3` |  |
| <a name="fld-facet.v0"></a>`v0` | `Geom3d.point3` |  |
| <a name="fld-facet.v1"></a>`v1` | `Geom3d.point3` |  |
| <a name="fld-facet.v2"></a>`v2` | `Geom3d.point3` |  |
| <a name="fld-facet.attr"></a>`attr` | `Word16.word` |  |

### <a name="type-read_options"></a>`read_options`

```sml
type read_options = {
  limits : MeshIoLimits.limits,
  weldTolerance : real option,
  decodeVisCamColors : bool,
  strictCounts : bool
}
```

Options controlling STL reading.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-read_options.limits"></a>`limits` | `MeshIoLimits.limits` |  |
| <a name="fld-read_options.weldtolerance"></a>`weldTolerance` | `real option` |  |
| <a name="fld-read_options.decodeviscamcolors"></a>`decodeVisCamColors` | `bool` |  |
| <a name="fld-read_options.strictcounts"></a>`strictCounts` | `bool` |  |

### <a name="type-write_options"></a>`write_options`

```sml
type write_options = {
  format : stl_format,
  header : string,
  encodeVisCamColors : bool
}
```

Options controlling STL writing.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-write_options.format"></a>`format` | `stl_format` |  |
| <a name="fld-write_options.header"></a>`header` | `string` |  |
| <a name="fld-write_options.encodeviscamcolors"></a>`encodeVisCamColors` | `bool` |  |

## Defaults and whole-buffer codecs

### <a name="val-defaultreadoptions"></a>`defaultReadOptions`

```sml
val defaultReadOptions : read_options
```

Default STL read options ([`MeshIoLimits.default`](../sig/MESH_IO_LIMITS.md#val-default), exact vertex welding `SOME 0.0`, `strictCounts = true`).

### <a name="val-defaultwriteoptions"></a>`defaultWriteOptions`

```sml
val defaultWriteOptions : write_options
```

Default binary STL write options.

### <a name="val-detectformat"></a>`detectFormat`

```sml
val detectFormat : Word8Vector.vector -> stl_format
```

`detectFormat bytes` determines whether `bytes` is [`StlAscii`](#con-stlascii) or [`StlBinary`](#con-stlbinary) (handling binary headers beginning with `"solid "`).

### <a name="val-decode"></a>`decode`

```sml
val decode : read_options -> Word8Vector.vector -> Mesh.t
```

`decode opts bytes` parses an ASCII or binary STL buffer into [`Mesh.t`](../../mesh/sig/MESH.md#type-t).

### <a name="val-decodestring"></a>`decodeString`

```sml
val decodeString : read_options -> string -> Mesh.t
```

`decodeString opts text` parses an ASCII STL string into [`Mesh.t`](../../mesh/sig/MESH.md#type-t).

### <a name="val-encode"></a>`encode`

```sml
val encode : write_options -> Mesh.t -> Word8Vector.vector
```

`encode opts m` encodes `m` to ASCII or binary STL bytes.

### <a name="val-encodestring"></a>`encodeString`

```sml
val encodeString : {solidName : string} -> Mesh.t -> string
```

`encodeString {solidName} m` encodes `m` to an ASCII STL string.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodestring.solidname"></a>`solidName` | `string` |  |

### <a name="val-readfile"></a>`readFile`

```sml
val readFile : read_options -> string -> Mesh.t
```

`readFile opts path` loads an STL file via [`ByteSource.fromFile`](../../io/sig/BYTE_SOURCE.md#val-fromfile).

### <a name="val-writefile"></a>`writeFile`

```sml
val writeFile : write_options -> string -> Mesh.t -> unit
```

`writeFile opts path m` writes `m` to `path` via [`ByteSink.toFile`](../../io/sig/BYTE_SINK.md#val-tofile).

## O(1)-memory streaming codecs

### <a name="val-streamread"></a>`streamRead`

```sml
val streamRead : read_options -> ByteSource.source -> (facet * 'a -> 'a) -> 'a -> 'a
```

`streamRead opts src f acc` folds over every facet of an ASCII or binary STL [`ByteSource.source`](../../io/sig/BYTE_SOURCE.md#type-source) in O(1) memory.

### <a name="val-streamwrite"></a>`streamWrite`

```sml
val streamWrite : write_options -> {
  triangleCount : int option,
  writeFacets : (facet -> unit) -> unit
} -> ByteSink.sink -> unit
```

`streamWrite opts {triangleCount, writeFacets} sink` streams STL facets into [`ByteSink.sink`](../../io/sig/BYTE_SINK.md#type-sink) in O(1) memory, backpatching the binary count if needed.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-streamwrite.trianglecount"></a>`triangleCount` | `int option` |  |
| <a name="fld-streamwrite.writefacets"></a>`writeFacets` | `(facet -> unit) -> unit` |  |

---

<sub>Generated by runedoc from lib/mesh/io/mesh\_stl\_sig.sml; do not edit.</sub>
