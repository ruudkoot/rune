# signature MESH_OBJ

[3D Asset and Mesh I/O](../README.md) &rsaquo; Graphics &rsaquo; **MESH_OBJ**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 18 of 18 entries documented |
| Tests | not listed |
| Source | [lib/mesh/io/mesh\_obj\_sig.sml](../../../../lib/mesh/io/mesh_obj_sig.sml) |

## Synopsis

```sml
signature MESH_OBJ
structure MeshObj :> MESH_OBJ
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MeshObj`](../str/MeshObj.md) |  | [lib/mesh/io/mesh\_obj.sml](../../../../lib/mesh/io/mesh_obj.sml) |

Wavefront OBJ and MTL reader, writer, and line-streaming parser preserving
quads/N-gons ([`PolyMesh.t`](../../mesh/sig/POLY_MESH.md#type-t)), smoothing groups, material libraries, PBR MTL
extensions, vertex colors, and sandboxed external URI resolution.

## Contents

[Types](#types) &middot;
[Defaults and resolvers](#defaults-and-resolvers) &middot;
[OBJ and MTL codecs](#obj-and-mtl-codecs)

## Interface

<pre>
signature MESH_OBJ =
sig
  type <a href="#type-resolver">resolver</a> = string -&gt; Word8Vector.vector option
  type <a href="#type-mtl_material">mtl_material</a> = {
    <a href="#fld-mtl_material.name">name</a> : string,
    <a href="#fld-mtl_material.ambient">ambient</a> : MeshScene.rgb,
    <a href="#fld-mtl_material.diffuse">diffuse</a> : MeshScene.rgb,
    <a href="#fld-mtl_material.specular">specular</a> : MeshScene.rgb,
    <a href="#fld-mtl_material.emissive">emissive</a> : MeshScene.rgb,
    <a href="#fld-mtl_material.shininess">shininess</a> : real,
    <a href="#fld-mtl_material.opacity">opacity</a> : real,
    <a href="#fld-mtl_material.ior">ior</a> : real,
    <a href="#fld-mtl_material.metallic">metallic</a> : real option,
    <a href="#fld-mtl_material.roughness">roughness</a> : real option,
    <a href="#fld-mtl_material.illummodel">illumModel</a> : int,
    <a href="#fld-mtl_material.mapdiffuse">mapDiffuse</a> : string option,
    <a href="#fld-mtl_material.mapbump">mapBump</a> : string option,
    <a href="#fld-mtl_material.mapnormal">mapNormal</a> : string option,
    <a href="#fld-mtl_material.mapmetallic">mapMetallic</a> : string option,
    <a href="#fld-mtl_material.maproughness">mapRoughness</a> : string option,
    <a href="#fld-mtl_material.mapemissive">mapEmissive</a> : string option
  }
  type <a href="#type-read_options">read_options</a> = {
    <a href="#fld-read_options.limits">limits</a> : MeshIoLimits.limits,
    <a href="#fld-read_options.resolver">resolver</a> : resolver,
    <a href="#fld-read_options.triangulatemode">triangulateMode</a> : PolyMesh.triangulate_mode,
    <a href="#fld-read_options.flipv">flipV</a> : bool,
    <a href="#fld-read_options.loadtextures">loadTextures</a> : bool
  }
  type <a href="#type-write_options">write_options</a> = {
    <a href="#fld-write_options.mtlfilename">mtlFilename</a> : string option,
    <a href="#fld-write_options.writenormals">writeNormals</a> : bool,
    <a href="#fld-write_options.writetexcoords">writeTexcoords</a> : bool,
    <a href="#fld-write_options.writevertexcolors">writeVertexColors</a> : bool,
    <a href="#fld-write_options.flipv">flipV</a> : bool
  }
  type <a href="#type-loaded_obj">loaded_obj</a> = {
    <a href="#fld-loaded_obj.scene">scene</a> : MeshScene.scene,
    <a href="#fld-loaded_obj.images">images</a> : Image.t option vector,
    <a href="#fld-loaded_obj.materials">materials</a> : mtl_material list
  }
  val <a href="#val-denyexternal">denyExternal</a> : resolver
  val <a href="#val-sandboxdirresolver">sandboxDirResolver</a> : string -&gt; resolver
  val <a href="#val-defaultreadoptions">defaultReadOptions</a> : read_options
  val <a href="#val-defaultwriteoptions">defaultWriteOptions</a> : write_options
  val <a href="#val-decodepoly">decodePoly</a> : read_options -&gt; string -&gt; PolyMesh.t
  val <a href="#val-decodemesh">decodeMesh</a> : read_options -&gt; string -&gt; Mesh.t
  val <a href="#val-decodescene">decodeScene</a> : read_options -&gt; string -&gt; loaded_obj
  val <a href="#val-decodemtl">decodeMtl</a> : MeshIoLimits.limits -&gt; string -&gt; mtl_material list
  val <a href="#val-encodemesh">encodeMesh</a> : write_options -&gt; Mesh.t -&gt; string
  val <a href="#val-encodepoly">encodePoly</a> : write_options -&gt; PolyMesh.t -&gt; string
  val <a href="#val-encodemtl">encodeMtl</a> : mtl_material list -&gt; string
  val <a href="#val-readfile">readFile</a> : read_options -&gt; string -&gt; loaded_obj
  val <a href="#val-writefile">writeFile</a> : write_options -&gt; string -&gt; Mesh.t -&gt; unit
end
</pre>

## Types

### <a name="type-resolver"></a>`resolver`

```sml
type resolver = string -> Word8Vector.vector option
```

Caller-supplied sandboxed resolver for external `.mtl` and texture image references.

### <a name="type-mtl_material"></a>`mtl_material`

```sml
type mtl_material = {
  name : string,
  ambient : MeshScene.rgb,
  diffuse : MeshScene.rgb,
  specular : MeshScene.rgb,
  emissive : MeshScene.rgb,
  shininess : real,
  opacity : real,
  ior : real,
  metallic : real option,
  roughness : real option,
  illumModel : int,
  mapDiffuse : string option,
  mapBump : string option,
  mapNormal : string option,
  mapMetallic : string option,
  mapRoughness : string option,
  mapEmissive : string option
}
```

Parsed Wavefront `.mtl` material entry (classic Phong + PBR extensions).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mtl_material.name"></a>`name` | `string` |  |
| <a name="fld-mtl_material.ambient"></a>`ambient` | `MeshScene.rgb` |  |
| <a name="fld-mtl_material.diffuse"></a>`diffuse` | `MeshScene.rgb` |  |
| <a name="fld-mtl_material.specular"></a>`specular` | `MeshScene.rgb` |  |
| <a name="fld-mtl_material.emissive"></a>`emissive` | `MeshScene.rgb` |  |
| <a name="fld-mtl_material.shininess"></a>`shininess` | `real` |  |
| <a name="fld-mtl_material.opacity"></a>`opacity` | `real` |  |
| <a name="fld-mtl_material.ior"></a>`ior` | `real` |  |
| <a name="fld-mtl_material.metallic"></a>`metallic` | `real option` |  |
| <a name="fld-mtl_material.roughness"></a>`roughness` | `real option` |  |
| <a name="fld-mtl_material.illummodel"></a>`illumModel` | `int` |  |
| <a name="fld-mtl_material.mapdiffuse"></a>`mapDiffuse` | `string option` |  |
| <a name="fld-mtl_material.mapbump"></a>`mapBump` | `string option` |  |
| <a name="fld-mtl_material.mapnormal"></a>`mapNormal` | `string option` |  |
| <a name="fld-mtl_material.mapmetallic"></a>`mapMetallic` | `string option` |  |
| <a name="fld-mtl_material.maproughness"></a>`mapRoughness` | `string option` |  |
| <a name="fld-mtl_material.mapemissive"></a>`mapEmissive` | `string option` |  |

### <a name="type-read_options"></a>`read_options`

```sml
type read_options = {
  limits : MeshIoLimits.limits,
  resolver : resolver,
  triangulateMode : PolyMesh.triangulate_mode,
  flipV : bool,
  loadTextures : bool
}
```

Options controlling OBJ/MTL decoding.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-read_options.limits"></a>`limits` | `MeshIoLimits.limits` |  |
| <a name="fld-read_options.resolver"></a>`resolver` | `resolver` |  |
| <a name="fld-read_options.triangulatemode"></a>`triangulateMode` | `PolyMesh.triangulate_mode` |  |
| <a name="fld-read_options.flipv"></a>`flipV` | `bool` |  |
| <a name="fld-read_options.loadtextures"></a>`loadTextures` | `bool` |  |

### <a name="type-write_options"></a>`write_options`

```sml
type write_options = {
  mtlFilename : string option,
  writeNormals : bool,
  writeTexcoords : bool,
  writeVertexColors : bool,
  flipV : bool
}
```

Options controlling OBJ/MTL encoding.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-write_options.mtlfilename"></a>`mtlFilename` | `string option` |  |
| <a name="fld-write_options.writenormals"></a>`writeNormals` | `bool` |  |
| <a name="fld-write_options.writetexcoords"></a>`writeTexcoords` | `bool` |  |
| <a name="fld-write_options.writevertexcolors"></a>`writeVertexColors` | `bool` |  |
| <a name="fld-write_options.flipv"></a>`flipV` | `bool` |  |

### <a name="type-loaded_obj"></a>`loaded_obj`

```sml
type loaded_obj = {
  scene : MeshScene.scene,
  images : Image.t option vector,
  materials : mtl_material list
}
```

Loaded OBJ scene pairing [`MeshScene.scene`](../../mesh/sig/MESH_SCENE.md#type-scene), decoded textures, and raw `.mtl` records.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-loaded_obj.scene"></a>`scene` | `MeshScene.scene` |  |
| <a name="fld-loaded_obj.images"></a>`images` | `Image.t option vector` |  |
| <a name="fld-loaded_obj.materials"></a>`materials` | `mtl_material list` |  |

## Defaults and resolvers

### <a name="val-denyexternal"></a>`denyExternal`

```sml
val denyExternal : resolver
```

Resolver that denies all external `.mtl` and texture reads (default safe policy for untrusted buffers).

### <a name="val-sandboxdirresolver"></a>`sandboxDirResolver`

```sml
val sandboxDirResolver : string -> resolver
```

`sandboxDirResolver baseDir` returns a resolver permitting reads strictly within `baseDir` (rejecting `..` traversal and symlinks).

### <a name="val-defaultreadoptions"></a>`defaultReadOptions`

```sml
val defaultReadOptions : read_options
```

Default OBJ read options ([`MeshIoLimits.default`](../sig/MESH_IO_LIMITS.md#val-default), [`denyExternal`](#val-denyexternal), `Earcut`, `flipV = false`).

### <a name="val-defaultwriteoptions"></a>`defaultWriteOptions`

```sml
val defaultWriteOptions : write_options
```

Default OBJ write options.

## OBJ and MTL codecs

### <a name="val-decodepoly"></a>`decodePoly`

```sml
val decodePoly : read_options -> string -> PolyMesh.t
```

`decodePoly opts text` parses OBJ text losslessly into a [`PolyMesh.t`](../../mesh/sig/POLY_MESH.md#type-t) preserving quads and arbitrary N-gons.

### <a name="val-decodemesh"></a>`decodeMesh`

```sml
val decodeMesh : read_options -> string -> Mesh.t
```

`decodeMesh opts text` parses and triangulates OBJ text into a single [`Mesh.t`](../../mesh/sig/MESH.md#type-t).

### <a name="val-decodescene"></a>`decodeScene`

```sml
val decodeScene : read_options -> string -> loaded_obj
```

`decodeScene opts text` parses OBJ objects, groups, and referenced `.mtl`/textures into [`loaded_obj`](#type-loaded_obj).

### <a name="val-decodemtl"></a>`decodeMtl`

```sml
val decodeMtl : MeshIoLimits.limits -> string -> mtl_material list
```

`decodeMtl limits text` parses a Wavefront `.mtl` library into `mtl_material list`.

### <a name="val-encodemesh"></a>`encodeMesh`

```sml
val encodeMesh : write_options -> Mesh.t -> string
```

`encodeMesh opts m` serializes triangle [`Mesh.t`](../../mesh/sig/MESH.md#type-t) to Wavefront OBJ text.

### <a name="val-encodepoly"></a>`encodePoly`

```sml
val encodePoly : write_options -> PolyMesh.t -> string
```

`encodePoly opts pm` serializes [`PolyMesh.t`](../../mesh/sig/POLY_MESH.md#type-t) to Wavefront OBJ text preserving all quads and N-gons.

### <a name="val-encodemtl"></a>`encodeMtl`

```sml
val encodeMtl : mtl_material list -> string
```

`encodeMtl mats` serializes `mtl_material list` to Wavefront `.mtl` text.

### <a name="val-readfile"></a>`readFile`

```sml
val readFile : read_options -> string -> loaded_obj
```

`readFile opts path` loads an OBJ file from disk using [`sandboxDirResolver`](#val-sandboxdirresolver) on its parent directory.

### <a name="val-writefile"></a>`writeFile`

```sml
val writeFile : write_options -> string -> Mesh.t -> unit
```

`writeFile opts path m` writes `m` to an OBJ file at `path`.

---

<sub>Generated by runedoc from lib/mesh/io/mesh\_obj\_sig.sml; do not edit.</sub>
