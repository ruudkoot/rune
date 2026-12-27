# signature MESH_FORMAT

[3D Asset and Mesh I/O](../README.md) &rsaquo; Graphics &rsaquo; **MESH_FORMAT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/mesh/io/mesh\_format\_sig.sml](../../../../lib/mesh/io/mesh_format_sig.sml) |

## Synopsis

```sml
signature MESH_FORMAT
structure MeshFormat :> MESH_FORMAT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MeshFormat`](../str/MeshFormat.md) |  | [lib/mesh/io/mesh\_format.sml](../../../../lib/mesh/io/mesh_format.sml) |

Unified auto-detecting 3D mesh and scene format dispatcher across glTF/GLB,
OBJ, STL, PLY, OFF, 3MF, and standalone Draco (`.drc`) with transparent
`.gz` and `.zst` decompression via `lib/compress`.

## Contents

[Types](#types) &middot;
[Detection and unified dispatch](#detection-and-unified-dispatch)

## Interface

<pre>
signature MESH_FORMAT =
sig
  datatype <a href="#type-format">format</a> =
      <a href="#con-fmtgltf">FmtGltf</a>
    | <a href="#con-fmtglb">FmtGlb</a>
    | <a href="#con-fmtobj">FmtObj</a>
    | <a href="#con-fmtstlascii">FmtStlAscii</a>
    | <a href="#con-fmtstlbinary">FmtStlBinary</a>
    | <a href="#con-fmtply">FmtPly</a>
    | <a href="#con-fmtoff">FmtOff</a>
    | <a href="#con-fmt3mf">Fmt3mf</a>
    | <a href="#con-fmtdraco">FmtDraco</a>
  type <a href="#type-loaded_asset">loaded_asset</a> = {
    <a href="#fld-loaded_asset.format">format</a> : format,
    <a href="#fld-loaded_asset.scene">scene</a> : MeshScene.scene,
    <a href="#fld-loaded_asset.images">images</a> : Image.t option vector
  }
  val <a href="#val-formatname">formatName</a> : format -&gt; string
  val <a href="#val-detectbyextension">detectByExtension</a> : string -&gt; format option
  val <a href="#val-detectbytes">detectBytes</a> : {<a href="#fld-detectbytes.filenamehint">filenameHint</a> : string option} -&gt; Word8Vector.vector -&gt; format option
  val <a href="#val-loadmesh">loadMesh</a> : {<a href="#fld-loadmesh.limits">limits</a> : MeshIoLimits.limits, <a href="#fld-loadmesh.formathint">formatHint</a> : format option} -&gt; Word8Vector.vector -&gt; Mesh.t
  val <a href="#val-loadscene">loadScene</a> : {
    <a href="#fld-loadscene.limits">limits</a> : MeshIoLimits.limits,
    <a href="#fld-loadscene.formathint">formatHint</a> : format option,
    <a href="#fld-loadscene.resolver">resolver</a> : MeshGltf.resolver
  } -&gt; Word8Vector.vector -&gt; loaded_asset
  val <a href="#val-savemesh">saveMesh</a> : format -&gt; Mesh.t -&gt; Word8Vector.vector
  val <a href="#val-savescene">saveScene</a> : format -&gt; {<a href="#fld-savescene.scene">scene</a> : MeshScene.scene, <a href="#fld-savescene.images">images</a> : Image.t option vector} -&gt; Word8Vector.vector
  val <a href="#val-loadmeshfile">loadMeshFile</a> : MeshIoLimits.limits -&gt; string -&gt; Mesh.t
  val <a href="#val-loadscenefile">loadSceneFile</a> : MeshIoLimits.limits -&gt; string -&gt; loaded_asset
  val <a href="#val-savemeshfile">saveMeshFile</a> : string -&gt; Mesh.t -&gt; unit
end
</pre>

## Types

### <a name="type-format"></a>`format`

```sml
datatype format =
    FmtGltf
  | FmtGlb
  | FmtObj
  | FmtStlAscii
  | FmtStlBinary
  | FmtPly
  | FmtOff
  | Fmt3mf
  | FmtDraco
```

Supported 3D asset container and mesh file formats.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-fmtgltf"></a>`FmtGltf` |  | Khronos glTF 2.0 JSON (`.gltf`). |
| <a name="con-fmtglb"></a>`FmtGlb` |  | Khronos glTF 2.0 binary container (`.glb`). |
| <a name="con-fmtobj"></a>`FmtObj` |  | Wavefront OBJ text geometry (`.obj`). |
| <a name="con-fmtstlascii"></a>`FmtStlAscii` |  | ASCII STL triangle soup (`.stl`). |
| <a name="con-fmtstlbinary"></a>`FmtStlBinary` |  | Little-endian binary STL triangle soup (`.stl`). |
| <a name="con-fmtply"></a>`FmtPly` |  | Stanford PLY ASCII or binary (`.ply`). |
| <a name="con-fmtoff"></a>`FmtOff` |  | Princeton / CGAL Object File Format (`.off`). |
| <a name="con-fmt3mf"></a>`Fmt3mf` |  | 3D Manufacturing Format ZIP/XML package (`.3mf`). |
| <a name="con-fmtdraco"></a>`FmtDraco` |  | Standalone Google Draco compressed bitstream (`.drc`). |

### <a name="type-loaded_asset"></a>`loaded_asset`

```sml
type loaded_asset = {
  format : format,
  scene : MeshScene.scene,
  images : Image.t option vector
}
```

Unified loaded 3D asset wrapper returned by [`loadScene`](#val-loadscene) / [`loadSceneFile`](#val-loadscenefile).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-loaded_asset.format"></a>`format` | `format` |  |
| <a name="fld-loaded_asset.scene"></a>`scene` | `MeshScene.scene` |  |
| <a name="fld-loaded_asset.images"></a>`images` | `Image.t option vector` |  |

## Detection and unified dispatch

### <a name="val-formatname"></a>`formatName`

```sml
val formatName : format -> string
```

`formatName fmt` returns the canonical lowercase name of `fmt` (e.g. `"glb"`, `"obj"`, `"stl"`, `"3mf"`).

### <a name="val-detectbyextension"></a>`detectByExtension`

```sml
val detectByExtension : string -> format option
```

`detectByExtension path` infers [`format`](#type-format) from filename extension (stripping trailing `.gz` or `.zst`), or `NONE`.

### <a name="val-detectbytes"></a>`detectBytes`

```sml
val detectBytes : {filenameHint : string option} -> Word8Vector.vector -> format option
```

`detectBytes {filenameHint} bytes` sniffs magic headers (GLB, ZIP/3MF, PLY, DRACO, OFF, JSON glTF, STL, OBJ) after transparent `.gz`/`.zst` detection.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-detectbytes.filenamehint"></a>`filenameHint` | `string option` |  |

### <a name="val-loadmesh"></a>`loadMesh`

```sml
val loadMesh : {limits : MeshIoLimits.limits, formatHint : format option} -> Word8Vector.vector -> Mesh.t
```

`loadMesh {limits, formatHint} bytes` auto-detects format (decompressing `.gz`/`.zst` under `limits`) and decodes into a single [`Mesh.t`](../../mesh/sig/MESH.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-loadmesh.limits"></a>`limits` | `MeshIoLimits.limits` |  |
| <a name="fld-loadmesh.formathint"></a>`formatHint` | `format option` |  |

### <a name="val-loadscene"></a>`loadScene`

```sml
val loadScene : {
  limits : MeshIoLimits.limits,
  formatHint : format option,
  resolver : MeshGltf.resolver
} -> Word8Vector.vector -> loaded_asset
```

`loadScene {limits, formatHint, resolver} bytes` auto-detects format and decodes full scene hierarchy, PBR materials, and images.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-loadscene.limits"></a>`limits` | `MeshIoLimits.limits` |  |
| <a name="fld-loadscene.formathint"></a>`formatHint` | `format option` |  |
| <a name="fld-loadscene.resolver"></a>`resolver` | `MeshGltf.resolver` |  |

### <a name="val-savemesh"></a>`saveMesh`

```sml
val saveMesh : format -> Mesh.t -> Word8Vector.vector
```

`saveMesh fmt m` encodes `m` using the default write configuration of `fmt`.

### <a name="val-savescene"></a>`saveScene`

```sml
val saveScene : format -> {scene : MeshScene.scene, images : Image.t option vector} -> Word8Vector.vector
```

`saveScene fmt asset` encodes `asset` in a scene-capable format ([`FmtGltf`](#con-fmtgltf), [`FmtGlb`](#con-fmtglb), [`Fmt3mf`](#con-fmt3mf), or flattened [`FmtObj`](#con-fmtobj)/`FmtStl*`/[`FmtPly`](#con-fmtply)/[`FmtOff`](#con-fmtoff)/[`FmtDraco`](#con-fmtdraco)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-savescene.scene"></a>`scene` | `MeshScene.scene` |  |
| <a name="fld-savescene.images"></a>`images` | `Image.t option vector` |  |

### <a name="val-loadmeshfile"></a>`loadMeshFile`

```sml
val loadMeshFile : MeshIoLimits.limits -> string -> Mesh.t
```

`loadMeshFile limits path` reads and decodes any supported 3D file (including `.gz`/`.zst` compressed files) from disk into [`Mesh.t`](../../mesh/sig/MESH.md#type-t).

### <a name="val-loadscenefile"></a>`loadSceneFile`

```sml
val loadSceneFile : MeshIoLimits.limits -> string -> loaded_asset
```

`loadSceneFile limits path` reads and decodes any supported 3D scene file from disk with sandboxed sibling-file resolution.

### <a name="val-savemeshfile"></a>`saveMeshFile`

```sml
val saveMeshFile : string -> Mesh.t -> unit
```

`saveMeshFile path m` infers format from `path` extension and writes `m` to disk.

---

<sub>Generated by runedoc from lib/mesh/io/mesh\_format\_sig.sml; do not edit.</sub>
