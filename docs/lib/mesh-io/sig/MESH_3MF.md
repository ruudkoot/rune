# signature MESH_3MF

[3D Asset and Mesh I/O](../README.md) &rsaquo; Graphics &rsaquo; **MESH_3MF**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 13 of 13 entries documented |
| Tests | not listed |
| Source | [lib/mesh/io/mesh\_3mf\_sig.sml](../../../../lib/mesh/io/mesh_3mf_sig.sml) |

## Synopsis

```sml
signature MESH_3MF
structure Mesh3mf :> MESH_3MF
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Mesh3mf`](../str/Mesh3mf.md) |  | [lib/mesh/io/mesh\_3mf.sml](../../../../lib/mesh/io/mesh_3mf.sml) |

3MF (3D Manufacturing Format Core 1.3 + Materials &amp; Properties + Production
extensions) reader and writer over `lib/zip` and `lib/xml` with strict
ZIP-bomb, entry-count, and XML entity expansion defenses.

## Contents

[Types](#types) &middot;
[Codecs](#codecs)

## Interface

<pre>
signature MESH_3MF =
sig
  datatype <a href="#type-unit_3mf">unit_3mf</a> =
      <a href="#con-micron">Micron</a>
    | <a href="#con-millimeter">Millimeter</a>
    | <a href="#con-centimeter">Centimeter</a>
    | <a href="#con-inch">Inch</a>
    | <a href="#con-foot">Foot</a>
    | <a href="#con-meter">Meter</a>
  type <a href="#type-read_options">read_options</a> = {
    <a href="#fld-read_options.limits">limits</a> : MeshIoLimits.limits,
    <a href="#fld-read_options.scaletometers">scaleToMeters</a> : bool,
    <a href="#fld-read_options.loadtextures">loadTextures</a> : bool
  }
  type <a href="#type-write_options">write_options</a> = {
    <a href="#fld-write_options.unit">unit</a> : unit_3mf,
    <a href="#fld-write_options.title">title</a> : string option,
    <a href="#fld-write_options.designer">designer</a> : string option,
    <a href="#fld-write_options.compresslevel">compressLevel</a> : int
  }
  type <a href="#type-model_3mf">model_3mf</a> = {
    <a href="#fld-model_3mf.unit">unit</a> : unit_3mf,
    <a href="#fld-model_3mf.metadata">metadata</a> : (string * string) list,
    <a href="#fld-model_3mf.scene">scene</a> : MeshScene.scene,
    <a href="#fld-model_3mf.images">images</a> : Image.t option vector
  }
  val <a href="#val-defaultreadoptions">defaultReadOptions</a> : read_options
  val <a href="#val-defaultwriteoptions">defaultWriteOptions</a> : write_options
  val <a href="#val-unittometers">unitToMeters</a> : unit_3mf -&gt; real
  val <a href="#val-decode">decode</a> : read_options -&gt; Word8Vector.vector -&gt; model_3mf
  val <a href="#val-decodemesh">decodeMesh</a> : read_options -&gt; Word8Vector.vector -&gt; Mesh.t
  val <a href="#val-encode">encode</a> : write_options -&gt; model_3mf -&gt; Word8Vector.vector
  val <a href="#val-encodemesh">encodeMesh</a> : write_options -&gt; Mesh.t -&gt; Word8Vector.vector
  val <a href="#val-readfile">readFile</a> : read_options -&gt; string -&gt; model_3mf
  val <a href="#val-writefile">writeFile</a> : write_options -&gt; string -&gt; model_3mf -&gt; unit
end
</pre>

## Types

### <a name="type-unit_3mf"></a>`unit_3mf`

```sml
datatype unit_3mf =
    Micron
  | Millimeter
  | Centimeter
  | Inch
  | Foot
  | Meter
```

3MF model physical length unit.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-micron"></a>`Micron` |  | 10^-6 meters (`"micron"`). |
| <a name="con-millimeter"></a>`Millimeter` |  | 10^-3 meters (`"millimeter"`, 3MF default). |
| <a name="con-centimeter"></a>`Centimeter` |  | 10^-2 meters (`"centimeter"`). |
| <a name="con-inch"></a>`Inch` |  | 0\.0254 meters (`"inch"`). |
| <a name="con-foot"></a>`Foot` |  | 0\.3048 meters (`"foot"`). |
| <a name="con-meter"></a>`Meter` |  | 1\.0 meter (`"meter"`). |

### <a name="type-read_options"></a>`read_options`

```sml
type read_options = {
  limits : MeshIoLimits.limits,
  scaleToMeters : bool,
  loadTextures : bool
}
```

Options controlling 3MF package decoding.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-read_options.limits"></a>`limits` | `MeshIoLimits.limits` |  |
| <a name="fld-read_options.scaletometers"></a>`scaleToMeters` | `bool` |  |
| <a name="fld-read_options.loadtextures"></a>`loadTextures` | `bool` |  |

### <a name="type-write_options"></a>`write_options`

```sml
type write_options = {
  unit : unit_3mf,
  title : string option,
  designer : string option,
  compressLevel : int
}
```

Options controlling 3MF package encoding.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-write_options.unit"></a>`unit` | `unit_3mf` |  |
| <a name="fld-write_options.title"></a>`title` | `string option` |  |
| <a name="fld-write_options.designer"></a>`designer` | `string option` |  |
| <a name="fld-write_options.compresslevel"></a>`compressLevel` | `int` |  |

### <a name="type-model_3mf"></a>`model_3mf`

```sml
type model_3mf = {
  unit : unit_3mf,
  metadata : (string * string) list,
  scene : MeshScene.scene,
  images : Image.t option vector
}
```

Decoded 3MF model package pairing unit, metadata, scene graph, and optional textures.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-model_3mf.unit"></a>`unit` | `unit_3mf` |  |
| <a name="fld-model_3mf.metadata"></a>`metadata` | `(string * string) list` |  |
| <a name="fld-model_3mf.scene"></a>`scene` | `MeshScene.scene` |  |
| <a name="fld-model_3mf.images"></a>`images` | `Image.t option vector` |  |

## Codecs

### <a name="val-defaultreadoptions"></a>`defaultReadOptions`

```sml
val defaultReadOptions : read_options
```

Default 3MF read options ([`MeshIoLimits.default`](../sig/MESH_IO_LIMITS.md#val-default), `scaleToMeters = false`, `loadTextures = true`).

### <a name="val-defaultwriteoptions"></a>`defaultWriteOptions`

```sml
val defaultWriteOptions : write_options
```

Default 3MF write options (`unit = Millimeter`, default Deflate compression).

### <a name="val-unittometers"></a>`unitToMeters`

```sml
val unitToMeters : unit_3mf -> real
```

`unitToMeters u` returns the exact scale factor converting 3MF unit `u` into meters.

### <a name="val-decode"></a>`decode`

```sml
val decode : read_options -> Word8Vector.vector -> model_3mf
```

`decode opts bytes` validates and decodes a zipped `.3mf` package into [`model_3mf`](#type-model_3mf).

### <a name="val-decodemesh"></a>`decodeMesh`

```sml
val decodeMesh : read_options -> Word8Vector.vector -> Mesh.t
```

`decodeMesh opts bytes` decodes a `.3mf` package and flattens its `<build>` items into a single [`Mesh.t`](../../mesh/sig/MESH.md#type-t).

### <a name="val-encode"></a>`encode`

```sml
val encode : write_options -> model_3mf -> Word8Vector.vector
```

`encode opts model` writes `model` as a spec-compliant zipped `.3mf` OPC package.

### <a name="val-encodemesh"></a>`encodeMesh`

```sml
val encodeMesh : write_options -> Mesh.t -> Word8Vector.vector
```

`encodeMesh opts m` packages a single [`Mesh.t`](../../mesh/sig/MESH.md#type-t) as a valid `.3mf` archive.

### <a name="val-readfile"></a>`readFile`

```sml
val readFile : read_options -> string -> model_3mf
```

`readFile opts path` loads a `.3mf` file from disk.

### <a name="val-writefile"></a>`writeFile`

```sml
val writeFile : write_options -> string -> model_3mf -> unit
```

`writeFile opts path model` writes a `.3mf` archive to disk.

---

<sub>Generated by runedoc from lib/mesh/io/mesh\_3mf\_sig.sml; do not edit.</sub>
