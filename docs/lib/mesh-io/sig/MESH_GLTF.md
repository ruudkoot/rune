# signature MESH_GLTF

[3D Asset and Mesh I/O](../README.md) &rsaquo; Graphics &rsaquo; **MESH_GLTF**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 20 of 20 entries documented |
| Tests | not listed |
| Source | [lib/mesh/io/mesh\_gltf\_sig.sml](../../../../lib/mesh/io/mesh_gltf_sig.sml) |

## Synopsis

```sml
signature MESH_GLTF
structure MeshGltf :> MESH_GLTF
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MeshGltf`](../str/MeshGltf.md) |  | [lib/mesh/io/mesh\_gltf.sml](../../../../lib/mesh/io/mesh_gltf.sml) |

Complete Khronos glTF 2.0 and GLB reader, validator, and writer supporting
all accessor types, sparse accessors, embedded/external PNG and JPEG textures,
PBR Metallic-Roughness + Khronos material/lighting/quantization/instancing
extensions, `EXT_meshopt_compression`, and `KHR_draco_mesh_compression`.

## Contents

[Types](#types) &middot;
[Defaults and resolvers](#defaults-and-resolvers) &middot;
[Decoding, encoding, and validation](#decoding-encoding-and-validation)

## Interface

<pre>
signature MESH_GLTF =
sig
  type <a href="#type-resolver">resolver</a> = string -&gt; Word8Vector.vector option
  datatype <a href="#type-image_codec">image_codec</a> =
      <a href="#con-encodepng">EncodePng</a>
    | <a href="#con-encodejpeg">EncodeJpeg</a> of {<a href="#fld-encodejpeg.quality">quality</a> : int}
  datatype <a href="#type-compression_mode">compression_mode</a> =
      <a href="#con-compressnone">CompressNone</a>
    | <a href="#con-compressmeshopt">CompressMeshopt</a> of {<a href="#fld-compressmeshopt.filternormals">filterNormals</a> : bool}
    | <a href="#con-compressdraco">CompressDraco</a> of MeshDraco.encode_options
  type <a href="#type-read_options">read_options</a> = {
    <a href="#fld-read_options.limits">limits</a> : MeshIoLimits.limits,
    <a href="#fld-read_options.resolver">resolver</a> : resolver,
    <a href="#fld-read_options.decodeimages">decodeImages</a> : bool,
    <a href="#fld-read_options.decodecompressed">decodeCompressed</a> : bool,
    <a href="#fld-read_options.strictspec">strictSpec</a> : bool
  }
  type <a href="#type-write_options">write_options</a> = {
    <a href="#fld-write_options.binaryglb">binaryGlb</a> : bool,
    <a href="#fld-write_options.embeddatauris">embedDataUris</a> : bool,
    <a href="#fld-write_options.prettyjson">prettyJson</a> : bool,
    <a href="#fld-write_options.imagecodec">imageCodec</a> : image_codec,
    <a href="#fld-write_options.compression">compression</a> : compression_mode,
    <a href="#fld-write_options.quantizepositions">quantizePositions</a> : bool,
    <a href="#fld-write_options.generator">generator</a> : string
  }
  type <a href="#type-gltf_asset">gltf_asset</a> = {
    <a href="#fld-gltf_asset.scene">scene</a> : MeshScene.scene,
    <a href="#fld-gltf_asset.images">images</a> : Image.t option vector,
    <a href="#fld-gltf_asset.extensionsused">extensionsUsed</a> : string list,
    <a href="#fld-gltf_asset.extensionsrequired">extensionsRequired</a> : string list,
    <a href="#fld-gltf_asset.assetversion">assetVersion</a> : string,
    <a href="#fld-gltf_asset.generator">generator</a> : string option,
    <a href="#fld-gltf_asset.copyright">copyright</a> : string option,
    <a href="#fld-gltf_asset.extras">extras</a> : Json.value option
  }
  type <a href="#type-validation_issue">validation_issue</a> = {
    <a href="#fld-validation_issue.severity">severity</a> : string,
    <a href="#fld-validation_issue.code">code</a> : string,
    <a href="#fld-validation_issue.pointer">pointer</a> : string,
    <a href="#fld-validation_issue.message">message</a> : string
  }
  val <a href="#val-denyexternal">denyExternal</a> : resolver
  val <a href="#val-sandboxdirresolver">sandboxDirResolver</a> : string -&gt; resolver
  val <a href="#val-defaultreadoptions">defaultReadOptions</a> : read_options
  val <a href="#val-defaultwriteoptions">defaultWriteOptions</a> : write_options
  val <a href="#val-isglb">isGlb</a> : Word8Vector.vector -&gt; bool
  val <a href="#val-decode">decode</a> : read_options -&gt; Word8Vector.vector -&gt; gltf_asset
  val <a href="#val-decodestring">decodeString</a> : read_options -&gt; string -&gt; gltf_asset
  val <a href="#val-decodemesh">decodeMesh</a> : read_options -&gt; Word8Vector.vector -&gt; Mesh.t
  val <a href="#val-encode">encode</a> : write_options -&gt; gltf_asset -&gt; Word8Vector.vector
  val <a href="#val-encodemesh">encodeMesh</a> : write_options -&gt; Mesh.t -&gt; Word8Vector.vector
  val <a href="#val-validateasset">validateAsset</a> : gltf_asset -&gt; validation_issue list
  val <a href="#val-readfile">readFile</a> : read_options -&gt; string -&gt; gltf_asset
  val <a href="#val-writefile">writeFile</a> : write_options -&gt; string -&gt; gltf_asset -&gt; unit
end
</pre>

## Types

### <a name="type-resolver"></a>`resolver`

```sml
type resolver = string -> Word8Vector.vector option
```

Sandboxed caller-supplied URI resolver for external `.bin` buffers and textures.

### <a name="type-image_codec"></a>`image_codec`

```sml
datatype image_codec =
    EncodePng
  | EncodeJpeg of {quality : int}
```

Texture image compression format when writing glTF/GLB assets.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-encodepng"></a>`EncodePng` |  | Lossless PNG encoding via `lib/png`. |
| <a name="con-encodejpeg"></a>`EncodeJpeg` | `{quality : int}` | Lossy JPEG encoding (`quality` in `1..100`) via `lib/jpeg`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-encodejpeg.quality"></a>`quality` | `int` |  |

### <a name="type-compression_mode"></a>`compression_mode`

```sml
datatype compression_mode =
    CompressNone
  | CompressMeshopt of {filterNormals : bool}
  | CompressDraco of MeshDraco.encode_options
```

Geometry compression option when writing glTF/GLB assets.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-compressnone"></a>`CompressNone` |  | Uncompressed IEEE-754 / integer glTF buffer views. |
| <a name="con-compressmeshopt"></a>`CompressMeshopt` | `{filterNormals : bool}` | `EXT_meshopt_compression` with optional octahedral normal filtering. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-compressmeshopt.filternormals"></a>`filterNormals` | `bool` |  |
| <a name="con-compressdraco"></a>`CompressDraco` | `MeshDraco.encode_options` | `KHR_draco_mesh_compression` bitstream encoding. |

### <a name="type-read_options"></a>`read_options`

```sml
type read_options = {
  limits : MeshIoLimits.limits,
  resolver : resolver,
  decodeImages : bool,
  decodeCompressed : bool,
  strictSpec : bool
}
```

Options controlling glTF 2.0 / GLB decoding.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-read_options.limits"></a>`limits` | `MeshIoLimits.limits` |  |
| <a name="fld-read_options.resolver"></a>`resolver` | `resolver` |  |
| <a name="fld-read_options.decodeimages"></a>`decodeImages` | `bool` |  |
| <a name="fld-read_options.decodecompressed"></a>`decodeCompressed` | `bool` |  |
| <a name="fld-read_options.strictspec"></a>`strictSpec` | `bool` |  |

### <a name="type-write_options"></a>`write_options`

```sml
type write_options = {
  binaryGlb : bool,
  embedDataUris : bool,
  prettyJson : bool,
  imageCodec : image_codec,
  compression : compression_mode,
  quantizePositions : bool,
  generator : string
}
```

Options controlling glTF 2.0 / GLB encoding.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-write_options.binaryglb"></a>`binaryGlb` | `bool` |  |
| <a name="fld-write_options.embeddatauris"></a>`embedDataUris` | `bool` |  |
| <a name="fld-write_options.prettyjson"></a>`prettyJson` | `bool` |  |
| <a name="fld-write_options.imagecodec"></a>`imageCodec` | `image_codec` |  |
| <a name="fld-write_options.compression"></a>`compression` | `compression_mode` |  |
| <a name="fld-write_options.quantizepositions"></a>`quantizePositions` | `bool` |  |
| <a name="fld-write_options.generator"></a>`generator` | `string` |  |

### <a name="type-gltf_asset"></a>`gltf_asset`

```sml
type gltf_asset = {
  scene : MeshScene.scene,
  images : Image.t option vector,
  extensionsUsed : string list,
  extensionsRequired : string list,
  assetVersion : string,
  generator : string option,
  copyright : string option,
  extras : Json.value option
}
```

Complete loaded glTF 2.0 asset pairing [`MeshScene.scene`](../../mesh/sig/MESH_SCENE.md#type-scene), decoded [`Image.t`](../../image/sig/IMAGE.md#type-t) textures, and metadata.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gltf_asset.scene"></a>`scene` | `MeshScene.scene` |  |
| <a name="fld-gltf_asset.images"></a>`images` | `Image.t option vector` |  |
| <a name="fld-gltf_asset.extensionsused"></a>`extensionsUsed` | `string list` |  |
| <a name="fld-gltf_asset.extensionsrequired"></a>`extensionsRequired` | `string list` |  |
| <a name="fld-gltf_asset.assetversion"></a>`assetVersion` | `string` |  |
| <a name="fld-gltf_asset.generator"></a>`generator` | `string option` |  |
| <a name="fld-gltf_asset.copyright"></a>`copyright` | `string option` |  |
| <a name="fld-gltf_asset.extras"></a>`extras` | `Json.value option` |  |

### <a name="type-validation_issue"></a>`validation_issue`

```sml
type validation_issue = {
  severity : string,
  code : string,
  pointer : string,
  message : string
}
```

Validation finding emitted by [`validateAsset`](#val-validateasset).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-validation_issue.severity"></a>`severity` | `string` |  |
| <a name="fld-validation_issue.code"></a>`code` | `string` |  |
| <a name="fld-validation_issue.pointer"></a>`pointer` | `string` |  |
| <a name="fld-validation_issue.message"></a>`message` | `string` |  |

## Defaults and resolvers

### <a name="val-denyexternal"></a>`denyExternal`

```sml
val denyExternal : resolver
```

Default URI resolver denying all external filesystem or network accesses (data URIs still permitted).

### <a name="val-sandboxdirresolver"></a>`sandboxDirResolver`

```sml
val sandboxDirResolver : string -> resolver
```

`sandboxDirResolver baseDir` returns a resolver permitting relative paths strictly inside `baseDir`.

### <a name="val-defaultreadoptions"></a>`defaultReadOptions`

```sml
val defaultReadOptions : read_options
```

Default glTF read options ([`MeshIoLimits.default`](../sig/MESH_IO_LIMITS.md#val-default), [`denyExternal`](#val-denyexternal), `decodeImages = true`, `decodeCompressed = true`, `strictSpec = false`).

### <a name="val-defaultwriteoptions"></a>`defaultWriteOptions`

```sml
val defaultWriteOptions : write_options
```

Default binary GLB write options (`binaryGlb = true`, [`EncodePng`](#con-encodepng), [`CompressNone`](#con-compressnone)).

## Decoding, encoding, and validation

### <a name="val-isglb"></a>`isGlb`

```sml
val isGlb : Word8Vector.vector -> bool
```

`isGlb bytes` returns `true` iff `bytes` begins with the 4-byte `"glTF"` binary magic (`0x46546C67`).

### <a name="val-decode"></a>`decode`

```sml
val decode : read_options -> Word8Vector.vector -> gltf_asset
```

`decode opts bytes` decodes a `.glb` binary container or UTF-8 `.gltf` JSON buffer into [`gltf_asset`](#type-gltf_asset).

### <a name="val-decodestring"></a>`decodeString`

```sml
val decodeString : read_options -> string -> gltf_asset
```

`decodeString opts jsonText` decodes a `.gltf` JSON document string into [`gltf_asset`](#type-gltf_asset).

### <a name="val-decodemesh"></a>`decodeMesh`

```sml
val decodeMesh : read_options -> Word8Vector.vector -> Mesh.t
```

`decodeMesh opts bytes` decodes a `.gltf`/`.glb` asset and flattens its default scene rest pose into a single [`Mesh.t`](../../mesh/sig/MESH.md#type-t).

### <a name="val-encode"></a>`encode`

```sml
val encode : write_options -> gltf_asset -> Word8Vector.vector
```

`encode opts asset` encodes [`gltf_asset`](#type-gltf_asset) into `.glb` bytes (`binaryGlb = true`) or `.gltf` UTF-8 JSON bytes (`binaryGlb = false`).

### <a name="val-encodemesh"></a>`encodeMesh`

```sml
val encodeMesh : write_options -> Mesh.t -> Word8Vector.vector
```

`encodeMesh opts m` wraps `m` in a default PBR scene and encodes it as `.glb` or `.gltf` bytes.

### <a name="val-validateasset"></a>`validateAsset`

```sml
val validateAsset : gltf_asset -> validation_issue list
```

`validateAsset asset` checks glTF 2.0 structural invariants (accessor bounds, unit normals/quaternions, tree acyclicity, material/texture refs).

### <a name="val-readfile"></a>`readFile`

```sml
val readFile : read_options -> string -> gltf_asset
```

`readFile opts path` loads a `.gltf` or `.glb` file from disk using [`sandboxDirResolver`](#val-sandboxdirresolver) on its parent directory.

### <a name="val-writefile"></a>`writeFile`

```sml
val writeFile : write_options -> string -> gltf_asset -> unit
```

`writeFile opts path asset` writes a `.gltf` or `.glb` file to disk.

---

<sub>Generated by runedoc from lib/mesh/io/mesh\_gltf\_sig.sml; do not edit.</sub>
