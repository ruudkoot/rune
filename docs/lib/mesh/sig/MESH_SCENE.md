# signature MESH_SCENE

[3D Meshes and Geometry Processing](../README.md) &rsaquo; Graphics &rsaquo; **MESH_SCENE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 36 of 36 entries documented |
| Tests | not listed |
| Source | [lib/mesh/mesh\_scene\_sig.sml](../../../../lib/mesh/mesh_scene_sig.sml) |

## Synopsis

```sml
signature MESH_SCENE
structure MeshScene :> MESH_SCENE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MeshScene`](../str/MeshScene.md) |  | [lib/mesh/mesh\_scene.sml](../../../../lib/mesh/mesh_scene.sml) |

Image-free glTF 2.0-complete 3D scene graph, Metallic-Roughness PBR and
Khronos extension material descriptors, cameras, punctual lights, skeletal
skins with CPU linear-blend skinning, and keyframe animations.

Textures are referenced by integer index slots so `lib/mesh` remains completely
free of `lib/image`, `lib/png`, `lib/jpeg`, and `lib/draw` dependencies.

## Contents

[Types](#types) &middot;
[Defaults, construction, and validation](#defaults-construction-and-validation) &middot;
[Evaluation, skinning, and flattening](#evaluation-skinning-and-flattening)

## Interface

<pre>
signature MESH_SCENE =
sig
  type <a href="#type-rgba">rgba</a> = real * real * real * real
  type <a href="#type-rgb">rgb</a> = real * real * real
  datatype <a href="#type-wrap_mode">wrap_mode</a> =
      <a href="#con-wraprepeat">WrapRepeat</a>
    | <a href="#con-wrapclamptoedge">WrapClampToEdge</a>
    | <a href="#con-wrapmirroredrepeat">WrapMirroredRepeat</a>
  datatype <a href="#type-filter_mode">filter_mode</a> =
      <a href="#con-filternearest">FilterNearest</a>
    | <a href="#con-filterlinear">FilterLinear</a>
    | <a href="#con-filternearestmipmapnearest">FilterNearestMipmapNearest</a>
    | <a href="#con-filterlinearmipmapnearest">FilterLinearMipmapNearest</a>
    | <a href="#con-filternearestmipmaplinear">FilterNearestMipmapLinear</a>
    | <a href="#con-filterlinearmipmaplinear">FilterLinearMipmapLinear</a>
  type <a href="#type-sampler">sampler</a> = {
    <a href="#fld-sampler.magfilter">magFilter</a> : filter_mode option,
    <a href="#fld-sampler.minfilter">minFilter</a> : filter_mode option,
    <a href="#fld-sampler.wraps">wrapS</a> : wrap_mode,
    <a href="#fld-sampler.wrapt">wrapT</a> : wrap_mode
  }
  type <a href="#type-texture_transform">texture_transform</a> = {
    <a href="#fld-texture_transform.offset">offset</a> : real * real,
    <a href="#fld-texture_transform.rotationrad">rotationRad</a> : real,
    <a href="#fld-texture_transform.scale">scale</a> : real * real,
    <a href="#fld-texture_transform.texcoord">texCoord</a> : int option
  }
  type <a href="#type-texture_info">texture_info</a> = {
    <a href="#fld-texture_info.textureindex">textureIndex</a> : int,
    <a href="#fld-texture_info.texcoord">texCoord</a> : int,
    <a href="#fld-texture_info.scale">scale</a> : real,
    <a href="#fld-texture_info.transform">transform</a> : texture_transform option
  }
  type <a href="#type-image_slot">image_slot</a> = {
    <a href="#fld-image_slot.name">name</a> : string option,
    <a href="#fld-image_slot.uri">uri</a> : string option,
    <a href="#fld-image_slot.mimetype">mimeType</a> : string option
  }
  type <a href="#type-texture_slot">texture_slot</a> = {
    <a href="#fld-texture_slot.name">name</a> : string option,
    <a href="#fld-texture_slot.imageindex">imageIndex</a> : int,
    <a href="#fld-texture_slot.samplerindex">samplerIndex</a> : int option
  }
  datatype <a href="#type-alpha_mode">alpha_mode</a> =
      <a href="#con-alphaopaque">AlphaOpaque</a>
    | <a href="#con-alphamask">AlphaMask</a> of real
    | <a href="#con-alphablend">AlphaBlend</a>
  type <a href="#type-pbr_material">pbr_material</a> = {
    <a href="#fld-pbr_material.name">name</a> : string option,
    <a href="#fld-pbr_material.basecolorfactor">baseColorFactor</a> : rgba,
    <a href="#fld-pbr_material.basecolortexture">baseColorTexture</a> : texture_info option,
    <a href="#fld-pbr_material.metallicfactor">metallicFactor</a> : real,
    <a href="#fld-pbr_material.roughnessfactor">roughnessFactor</a> : real,
    <a href="#fld-pbr_material.metallicroughnesstexture">metallicRoughnessTexture</a> : texture_info option,
    <a href="#fld-pbr_material.normaltexture">normalTexture</a> : texture_info option,
    <a href="#fld-pbr_material.occlusiontexture">occlusionTexture</a> : texture_info option,
    <a href="#fld-pbr_material.emissivefactor">emissiveFactor</a> : rgb,
    <a href="#fld-pbr_material.emissivestrength">emissiveStrength</a> : real,
    <a href="#fld-pbr_material.emissivetexture">emissiveTexture</a> : texture_info option,
    <a href="#fld-pbr_material.alphamode">alphaMode</a> : alpha_mode,
    <a href="#fld-pbr_material.doublesided">doubleSided</a> : bool,
    <a href="#fld-pbr_material.unlit">unlit</a> : bool,
    <a href="#fld-pbr_material.ior">ior</a> : real,
    <a href="#fld-pbr_material.specularfactor">specularFactor</a> : real,
    <a href="#fld-pbr_material.specularcolorfactor">specularColorFactor</a> : rgb,
    <a href="#fld-pbr_material.transmissionfactor">transmissionFactor</a> : real,
    <a href="#fld-pbr_material.clearcoatfactor">clearcoatFactor</a> : real,
    <a href="#fld-pbr_material.clearcoatroughnessfactor">clearcoatRoughnessFactor</a> : real,
    <a href="#fld-pbr_material.sheencolorfactor">sheenColorFactor</a> : rgb,
    <a href="#fld-pbr_material.sheenroughnessfactor">sheenRoughnessFactor</a> : real
  }
  datatype <a href="#type-scene_camera">scene_camera</a> =
      <a href="#con-cameraperspective">CameraPerspective</a> of {
        <a href="#fld-cameraperspective.name">name</a> : string option,
        <a href="#fld-cameraperspective.fovyrad">fovYRad</a> : real,
        <a href="#fld-cameraperspective.aspect">aspect</a> : real option,
        <a href="#fld-cameraperspective.znear">zNear</a> : real,
        <a href="#fld-cameraperspective.zfar">zFar</a> : real option
      }
    | <a href="#con-cameraorthographic">CameraOrthographic</a> of {
        <a href="#fld-cameraorthographic.name">name</a> : string option,
        <a href="#fld-cameraorthographic.xmag">xMag</a> : real,
        <a href="#fld-cameraorthographic.ymag">yMag</a> : real,
        <a href="#fld-cameraorthographic.znear">zNear</a> : real,
        <a href="#fld-cameraorthographic.zfar">zFar</a> : real
      }
  datatype <a href="#type-punctual_light">punctual_light</a> =
      <a href="#con-lightdirectional">LightDirectional</a> of {<a href="#fld-lightdirectional.name">name</a> : string option, <a href="#fld-lightdirectional.color">color</a> : rgb, <a href="#fld-lightdirectional.intensity">intensity</a> : real}
    | <a href="#con-lightpoint">LightPoint</a> of {<a href="#fld-lightpoint.name">name</a> : string option, <a href="#fld-lightpoint.color">color</a> : rgb, <a href="#fld-lightpoint.intensity">intensity</a> : real, <a href="#fld-lightpoint.range">range</a> : real option}
    | <a href="#con-lightspot">LightSpot</a> of {
        <a href="#fld-lightspot.name">name</a> : string option,
        <a href="#fld-lightspot.color">color</a> : rgb,
        <a href="#fld-lightspot.intensity">intensity</a> : real,
        <a href="#fld-lightspot.range">range</a> : real option,
        <a href="#fld-lightspot.innerconerad">innerConeRad</a> : real,
        <a href="#fld-lightspot.outerconerad">outerConeRad</a> : real
      }
  datatype <a href="#type-node_transform">node_transform</a> =
      <a href="#con-transformtrs">TransformTrs</a> of {<a href="#fld-transformtrs.translation">translation</a> : Geom3d.vec3, <a href="#fld-transformtrs.rotation">rotation</a> : Geom3d.quat, <a href="#fld-transformtrs.scale">scale</a> : Geom3d.vec3}
    | <a href="#con-transformmatrix">TransformMatrix</a> of Geom3d.mat4
  type <a href="#type-scene_node">scene_node</a> = {
    <a href="#fld-scene_node.name">name</a> : string option,
    <a href="#fld-scene_node.transform">transform</a> : node_transform,
    <a href="#fld-scene_node.children">children</a> : int vector,
    <a href="#fld-scene_node.meshindex">meshIndex</a> : int option,
    <a href="#fld-scene_node.skinindex">skinIndex</a> : int option,
    <a href="#fld-scene_node.cameraindex">cameraIndex</a> : int option,
    <a href="#fld-scene_node.lightindex">lightIndex</a> : int option,
    <a href="#fld-scene_node.morphweights">morphWeights</a> : real vector option,
    <a href="#fld-scene_node.instancetransforms">instanceTransforms</a> : Geom3d.mat4 vector option
  }
  type <a href="#type-skin">skin</a> = {
    <a href="#fld-skin.name">name</a> : string option,
    <a href="#fld-skin.skeletonroot">skeletonRoot</a> : int option,
    <a href="#fld-skin.joints">joints</a> : int vector,
    <a href="#fld-skin.inversebindmatrices">inverseBindMatrices</a> : Geom3d.mat4 vector
  }
  datatype <a href="#type-anim_interp">anim_interp</a> =
      <a href="#con-animstep">AnimStep</a>
    | <a href="#con-animlinear">AnimLinear</a>
    | <a href="#con-animcubicspline">AnimCubicSpline</a>
  datatype <a href="#type-anim_path">anim_path</a> =
      <a href="#con-animtranslation">AnimTranslation</a>
    | <a href="#con-animrotation">AnimRotation</a>
    | <a href="#con-animscale">AnimScale</a>
    | <a href="#con-animweights">AnimWeights</a>
  type <a href="#type-anim_channel">anim_channel</a> = {
    <a href="#fld-anim_channel.targetnode">targetNode</a> : int,
    <a href="#fld-anim_channel.path">path</a> : anim_path,
    <a href="#fld-anim_channel.interp">interp</a> : anim_interp,
    <a href="#fld-anim_channel.times">times</a> : RealVector.vector,
    <a href="#fld-anim_channel.values">values</a> : RealVector.vector
  }
  type <a href="#type-animation">animation</a> = {
    <a href="#fld-animation.name">name</a> : string option,
    <a href="#fld-animation.channels">channels</a> : anim_channel vector
  }
  type <a href="#type-scene">scene</a> = {
    <a href="#fld-scene.name">name</a> : string option,
    <a href="#fld-scene.meshes">meshes</a> : Mesh.t vector,
    <a href="#fld-scene.materials">materials</a> : pbr_material vector,
    <a href="#fld-scene.images">images</a> : image_slot vector,
    <a href="#fld-scene.textures">textures</a> : texture_slot vector,
    <a href="#fld-scene.samplers">samplers</a> : sampler vector,
    <a href="#fld-scene.cameras">cameras</a> : scene_camera vector,
    <a href="#fld-scene.lights">lights</a> : punctual_light vector,
    <a href="#fld-scene.nodes">nodes</a> : scene_node vector,
    <a href="#fld-scene.roots">roots</a> : int vector,
    <a href="#fld-scene.skins">skins</a> : skin vector,
    <a href="#fld-scene.animations">animations</a> : animation vector
  }
  type <a href="#type-pose">pose</a> = {
    <a href="#fld-pose.localtransforms">localTransforms</a> : node_transform vector,
    <a href="#fld-pose.worldtransforms">worldTransforms</a> : Geom3d.mat4 vector,
    <a href="#fld-pose.morphweights">morphWeights</a> : real vector option vector
  }
  val <a href="#val-defaultmaterial">defaultMaterial</a> : pbr_material
  val <a href="#val-defaultsampler">defaultSampler</a> : sampler
  val <a href="#val-identitytransform">identityTransform</a> : node_transform
  val <a href="#val-empty">empty</a> : scene
  val <a href="#val-frommesh">fromMesh</a> : Mesh.t -&gt; scene
  val <a href="#val-frommeshwithmaterial">fromMeshWithMaterial</a> : Mesh.t * pbr_material -&gt; scene
  val <a href="#val-nodetomat4">nodeToMat4</a> : node_transform -&gt; Geom3d.mat4
  val <a href="#val-validate">validate</a> : MeshLimits.limits -&gt; scene -&gt; unit
  val <a href="#val-restpose">restPose</a> : scene -&gt; pose
  val <a href="#val-evaluateanimation">evaluateAnimation</a> : {
    <a href="#fld-evaluateanimation.animindex">animIndex</a> : int,
    <a href="#fld-evaluateanimation.timesec">timeSec</a> : real,
    <a href="#fld-evaluateanimation.loop">loop</a> : bool
  } -&gt; scene -&gt; pose
  val <a href="#val-evaluateskin">evaluateSkin</a> : {
    <a href="#fld-evaluateskin.mesh">mesh</a> : Mesh.t,
    <a href="#fld-evaluateskin.skin">skin</a> : skin option,
    <a href="#fld-evaluateskin.pose">pose</a> : pose,
    <a href="#fld-evaluateskin.morphweights">morphWeights</a> : real vector option
  } -&gt; Mesh.t
  val <a href="#val-flattentomesh">flattenToMesh</a> : pose -&gt; scene -&gt; Mesh.t
  val <a href="#val-bounds">bounds</a> : pose -&gt; scene -&gt; Geom3d.bbox3
  val <a href="#val-togeom3dcamera">toGeom3dCamera</a> : {
    <a href="#fld-togeom3dcamera.camera">camera</a> : scene_camera,
    <a href="#fld-togeom3dcamera.worldtransform">worldTransform</a> : Geom3d.mat4,
    <a href="#fld-togeom3dcamera.aspectfallback">aspectFallback</a> : real
  } -&gt; Geom3d.camera
end
</pre>

## Types

### <a name="type-rgba"></a>`rgba`

```sml
type rgba = real * real * real * real
```

Linear RGBA color quadruple `(r, g, b, a)`.

### <a name="type-rgb"></a>`rgb`

```sml
type rgb = real * real * real
```

Linear RGB triple `(r, g, b)`.

### <a name="type-wrap_mode"></a>`wrap_mode`

```sml
datatype wrap_mode =
    WrapRepeat
  | WrapClampToEdge
  | WrapMirroredRepeat
```

Texture address wrap mode matching glTF 2.0 / OpenGL.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-wraprepeat"></a>`WrapRepeat` |  | Tile texture modulo 1.0 (`10497`). |
| <a name="con-wrapclamptoedge"></a>`WrapClampToEdge` |  | Clamp coordinates to `[0, 1]` (`33071`). |
| <a name="con-wrapmirroredrepeat"></a>`WrapMirroredRepeat` |  | Mirror texture on alternating tiles (`33648`). |

### <a name="type-filter_mode"></a>`filter_mode`

```sml
datatype filter_mode =
    FilterNearest
  | FilterLinear
  | FilterNearestMipmapNearest
  | FilterLinearMipmapNearest
  | FilterNearestMipmapLinear
  | FilterLinearMipmapLinear
```

Texture magnification/minification filter mode.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-filternearest"></a>`FilterNearest` |  | Nearest texel (`9728`). |
| <a name="con-filterlinear"></a>`FilterLinear` |  | Bilinear interpolation (`9729`). |
| <a name="con-filternearestmipmapnearest"></a>`FilterNearestMipmapNearest` |  | Nearest mip, nearest texel (`9984`). |
| <a name="con-filterlinearmipmapnearest"></a>`FilterLinearMipmapNearest` |  | Nearest mip, bilinear texel (`9985`). |
| <a name="con-filternearestmipmaplinear"></a>`FilterNearestMipmapLinear` |  | Linear mip blend, nearest texel (`9986`). |
| <a name="con-filterlinearmipmaplinear"></a>`FilterLinearMipmapLinear` |  | Trilinear mipmap filtering (`9987`). |

### <a name="type-sampler"></a>`sampler`

```sml
type sampler = {
  magFilter : filter_mode option,
  minFilter : filter_mode option,
  wrapS : wrap_mode,
  wrapT : wrap_mode
}
```

Texture sampling configuration.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sampler.magfilter"></a>`magFilter` | `filter_mode option` |  |
| <a name="fld-sampler.minfilter"></a>`minFilter` | `filter_mode option` |  |
| <a name="fld-sampler.wraps"></a>`wrapS` | `wrap_mode` |  |
| <a name="fld-sampler.wrapt"></a>`wrapT` | `wrap_mode` |  |

### <a name="type-texture_transform"></a>`texture_transform`

```sml
type texture_transform = {
  offset : real * real,
  rotationRad : real,
  scale : real * real,
  texCoord : int option
}
```

`KHR_texture_transform` 2D UV affine offset, rotation, and scale.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-texture_transform.offset"></a>`offset` | `real * real` |  |
| <a name="fld-texture_transform.rotationrad"></a>`rotationRad` | `real` |  |
| <a name="fld-texture_transform.scale"></a>`scale` | `real * real` |  |
| <a name="fld-texture_transform.texcoord"></a>`texCoord` | `int option` |  |

### <a name="type-texture_info"></a>`texture_info`

```sml
type texture_info = {
  textureIndex : int,
  texCoord : int,
  scale : real,
  transform : texture_transform option
}
```

Reference to an indexed texture slot with UV set index and optional scale/transform.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-texture_info.textureindex"></a>`textureIndex` | `int` |  |
| <a name="fld-texture_info.texcoord"></a>`texCoord` | `int` |  |
| <a name="fld-texture_info.scale"></a>`scale` | `real` |  |
| <a name="fld-texture_info.transform"></a>`transform` | `texture_transform option` |  |

### <a name="type-image_slot"></a>`image_slot`

```sml
type image_slot = {
  name : string option,
  uri : string option,
  mimeType : string option
}
```

Metadata for an image slot referenced by textures (actual image pixels live in `lib/mesh/io` or `lib/mesh/draw`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-image_slot.name"></a>`name` | `string option` |  |
| <a name="fld-image_slot.uri"></a>`uri` | `string option` |  |
| <a name="fld-image_slot.mimetype"></a>`mimeType` | `string option` |  |

### <a name="type-texture_slot"></a>`texture_slot`

```sml
type texture_slot = {
  name : string option,
  imageIndex : int,
  samplerIndex : int option
}
```

Logical texture pairing an [`image_slot`](#type-image_slot) index with an optional [`sampler`](#type-sampler) index.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-texture_slot.name"></a>`name` | `string option` |  |
| <a name="fld-texture_slot.imageindex"></a>`imageIndex` | `int` |  |
| <a name="fld-texture_slot.samplerindex"></a>`samplerIndex` | `int option` |  |

### <a name="type-alpha_mode"></a>`alpha_mode`

```sml
datatype alpha_mode =
    AlphaOpaque
  | AlphaMask of real
  | AlphaBlend
```

Alpha compositing mode for PBR materials.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-alphaopaque"></a>`AlphaOpaque` |  | Ignore alpha channel; treat surface as fully opaque. |
| <a name="con-alphamask"></a>`AlphaMask` | `real` | Discard fragments with `alpha < cutoff` (default `0.5`). |
| <a name="con-alphablend"></a>`AlphaBlend` |  | Porter-Duff source-over alpha blending. |

### <a name="type-pbr_material"></a>`pbr_material`

```sml
type pbr_material = {
  name : string option,
  baseColorFactor : rgba,
  baseColorTexture : texture_info option,
  metallicFactor : real,
  roughnessFactor : real,
  metallicRoughnessTexture : texture_info option,
  normalTexture : texture_info option,
  occlusionTexture : texture_info option,
  emissiveFactor : rgb,
  emissiveStrength : real,
  emissiveTexture : texture_info option,
  alphaMode : alpha_mode,
  doubleSided : bool,
  unlit : bool,
  ior : real,
  specularFactor : real,
  specularColorFactor : rgb,
  transmissionFactor : real,
  clearcoatFactor : real,
  clearcoatRoughnessFactor : real,
  sheenColorFactor : rgb,
  sheenRoughnessFactor : real
}
```

Complete glTF 2.0 Metallic-Roughness PBR material plus Khronos material extensions.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pbr_material.name"></a>`name` | `string option` |  |
| <a name="fld-pbr_material.basecolorfactor"></a>`baseColorFactor` | `rgba` |  |
| <a name="fld-pbr_material.basecolortexture"></a>`baseColorTexture` | `texture_info option` |  |
| <a name="fld-pbr_material.metallicfactor"></a>`metallicFactor` | `real` |  |
| <a name="fld-pbr_material.roughnessfactor"></a>`roughnessFactor` | `real` |  |
| <a name="fld-pbr_material.metallicroughnesstexture"></a>`metallicRoughnessTexture` | `texture_info option` |  |
| <a name="fld-pbr_material.normaltexture"></a>`normalTexture` | `texture_info option` |  |
| <a name="fld-pbr_material.occlusiontexture"></a>`occlusionTexture` | `texture_info option` |  |
| <a name="fld-pbr_material.emissivefactor"></a>`emissiveFactor` | `rgb` |  |
| <a name="fld-pbr_material.emissivestrength"></a>`emissiveStrength` | `real` |  |
| <a name="fld-pbr_material.emissivetexture"></a>`emissiveTexture` | `texture_info option` |  |
| <a name="fld-pbr_material.alphamode"></a>`alphaMode` | `alpha_mode` |  |
| <a name="fld-pbr_material.doublesided"></a>`doubleSided` | `bool` |  |
| <a name="fld-pbr_material.unlit"></a>`unlit` | `bool` |  |
| <a name="fld-pbr_material.ior"></a>`ior` | `real` |  |
| <a name="fld-pbr_material.specularfactor"></a>`specularFactor` | `real` |  |
| <a name="fld-pbr_material.specularcolorfactor"></a>`specularColorFactor` | `rgb` |  |
| <a name="fld-pbr_material.transmissionfactor"></a>`transmissionFactor` | `real` |  |
| <a name="fld-pbr_material.clearcoatfactor"></a>`clearcoatFactor` | `real` |  |
| <a name="fld-pbr_material.clearcoatroughnessfactor"></a>`clearcoatRoughnessFactor` | `real` |  |
| <a name="fld-pbr_material.sheencolorfactor"></a>`sheenColorFactor` | `rgb` |  |
| <a name="fld-pbr_material.sheenroughnessfactor"></a>`sheenRoughnessFactor` | `real` |  |

### <a name="type-scene_camera"></a>`scene_camera`

```sml
datatype scene_camera =
    CameraPerspective of {
      name : string option,
      fovYRad : real,
      aspect : real option,
      zNear : real,
      zFar : real option
    }
  | CameraOrthographic of {
      name : string option,
      xMag : real,
      yMag : real,
      zNear : real,
      zFar : real
    }
```

Scene camera descriptor matching glTF 2.0 cameras.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-cameraperspective"></a>`CameraPerspective` | `{ name : string option, fovYRad : real, aspect : real option, zNear : real, zFar : real option }` | Perspective pinhole camera. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cameraperspective.name"></a>`name` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cameraperspective.fovyrad"></a>`fovYRad` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cameraperspective.aspect"></a>`aspect` | `real option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cameraperspective.znear"></a>`zNear` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cameraperspective.zfar"></a>`zFar` | `real option` |  |
| <a name="con-cameraorthographic"></a>`CameraOrthographic` | `{ name : string option, xMag : real, yMag : real, zNear : real, zFar : real }` | Parallel orthographic camera. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cameraorthographic.name"></a>`name` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cameraorthographic.xmag"></a>`xMag` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cameraorthographic.ymag"></a>`yMag` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cameraorthographic.znear"></a>`zNear` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cameraorthographic.zfar"></a>`zFar` | `real` |  |

### <a name="type-punctual_light"></a>`punctual_light`

```sml
datatype punctual_light =
    LightDirectional of {name : string option, color : rgb, intensity : real}
  | LightPoint of {name : string option, color : rgb, intensity : real, range : real option}
  | LightSpot of {
      name : string option,
      color : rgb,
      intensity : real,
      range : real option,
      innerConeRad : real,
      outerConeRad : real
    }
```

`KHR_lights_punctual` light source definition.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-lightdirectional"></a>`LightDirectional` | `{name : string option, color : rgb, intensity : real}` | Infinite directional sun light along local `-Z`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lightdirectional.name"></a>`name` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lightdirectional.color"></a>`color` | `rgb` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lightdirectional.intensity"></a>`intensity` | `real` |  |
| <a name="con-lightpoint"></a>`LightPoint` | `{name : string option, color : rgb, intensity : real, range : real option}` | Omnidirectional point light. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lightpoint.name"></a>`name` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lightpoint.color"></a>`color` | `rgb` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lightpoint.intensity"></a>`intensity` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lightpoint.range"></a>`range` | `real option` |  |
| <a name="con-lightspot"></a>`LightSpot` | `{ name : string option, color : rgb, intensity : real, range : real option, innerConeRad : real, outerConeRad : real }` | Conical spot light along local `-Z`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lightspot.name"></a>`name` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lightspot.color"></a>`color` | `rgb` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lightspot.intensity"></a>`intensity` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lightspot.range"></a>`range` | `real option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lightspot.innerconerad"></a>`innerConeRad` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lightspot.outerconerad"></a>`outerConeRad` | `real` |  |

### <a name="type-node_transform"></a>`node_transform`

```sml
datatype node_transform =
    TransformTrs of {translation : Geom3d.vec3, rotation : Geom3d.quat, scale : Geom3d.vec3}
  | TransformMatrix of Geom3d.mat4
```

Local node transform representation (TRS or explicit 4x4 matrix).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-transformtrs"></a>`TransformTrs` | `{translation : Geom3d.vec3, rotation : Geom3d.quat, scale : Geom3d.vec3}` | Decomposed `T * R * S` transform. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-transformtrs.translation"></a>`translation` | `Geom3d.vec3` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-transformtrs.rotation"></a>`rotation` | `Geom3d.quat` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-transformtrs.scale"></a>`scale` | `Geom3d.vec3` |  |
| <a name="con-transformmatrix"></a>`TransformMatrix` | `Geom3d.mat4` | Explicit column-major 4x4 matrix. |

### <a name="type-scene_node"></a>`scene_node`

```sml
type scene_node = {
  name : string option,
  transform : node_transform,
  children : int vector,
  meshIndex : int option,
  skinIndex : int option,
  cameraIndex : int option,
  lightIndex : int option,
  morphWeights : real vector option,
  instanceTransforms : Geom3d.mat4 vector option
}
```

One node in the acyclic scene transform hierarchy.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-scene_node.name"></a>`name` | `string option` |  |
| <a name="fld-scene_node.transform"></a>`transform` | `node_transform` |  |
| <a name="fld-scene_node.children"></a>`children` | `int vector` |  |
| <a name="fld-scene_node.meshindex"></a>`meshIndex` | `int option` |  |
| <a name="fld-scene_node.skinindex"></a>`skinIndex` | `int option` |  |
| <a name="fld-scene_node.cameraindex"></a>`cameraIndex` | `int option` |  |
| <a name="fld-scene_node.lightindex"></a>`lightIndex` | `int option` |  |
| <a name="fld-scene_node.morphweights"></a>`morphWeights` | `real vector option` |  |
| <a name="fld-scene_node.instancetransforms"></a>`instanceTransforms` | `Geom3d.mat4 vector option` |  |

### <a name="type-skin"></a>`skin`

```sml
type skin = {
  name : string option,
  skeletonRoot : int option,
  joints : int vector,
  inverseBindMatrices : Geom3d.mat4 vector
}
```

Skeletal skin binding joints to inverse-bind matrices.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-skin.name"></a>`name` | `string option` |  |
| <a name="fld-skin.skeletonroot"></a>`skeletonRoot` | `int option` |  |
| <a name="fld-skin.joints"></a>`joints` | `int vector` |  |
| <a name="fld-skin.inversebindmatrices"></a>`inverseBindMatrices` | `Geom3d.mat4 vector` |  |

### <a name="type-anim_interp"></a>`anim_interp`

```sml
datatype anim_interp =
    AnimStep
  | AnimLinear
  | AnimCubicSpline
```

Keyframe interpolation mode.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-animstep"></a>`AnimStep` |  | Piecewise-constant step interpolation. |
| <a name="con-animlinear"></a>`AnimLinear` |  | Linear interpolation (`quatSlerp` for rotations). |
| <a name="con-animcubicspline"></a>`AnimCubicSpline` |  | Hermite cubic spline with in-tangent, value, and out-tangent triples. |

### <a name="type-anim_path"></a>`anim_path`

```sml
datatype anim_path =
    AnimTranslation
  | AnimRotation
  | AnimScale
  | AnimWeights
```

Animated node property target.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-animtranslation"></a>`AnimTranslation` |  | 3-component translation vector `(tx, ty, tz)`. |
| <a name="con-animrotation"></a>`AnimRotation` |  | 4-component unit quaternion `(x, y, z, w)` in glTF order. |
| <a name="con-animscale"></a>`AnimScale` |  | 3-component non-uniform scale `(sx, sy, sz)`. |
| <a name="con-animweights"></a>`AnimWeights` |  | Morph-target scalar weights vector. |

### <a name="type-anim_channel"></a>`anim_channel`

```sml
type anim_channel = {
  targetNode : int,
  path : anim_path,
  interp : anim_interp,
  times : RealVector.vector,
  values : RealVector.vector
}
```

Single keyframe animation track driving one property of `targetNode`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-anim_channel.targetnode"></a>`targetNode` | `int` |  |
| <a name="fld-anim_channel.path"></a>`path` | `anim_path` |  |
| <a name="fld-anim_channel.interp"></a>`interp` | `anim_interp` |  |
| <a name="fld-anim_channel.times"></a>`times` | `RealVector.vector` |  |
| <a name="fld-anim_channel.values"></a>`values` | `RealVector.vector` |  |

### <a name="type-animation"></a>`animation`

```sml
type animation = {
  name : string option,
  channels : anim_channel vector
}
```

Named keyframe animation clip.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-animation.name"></a>`name` | `string option` |  |
| <a name="fld-animation.channels"></a>`channels` | `anim_channel vector` |  |

### <a name="type-scene"></a>`scene`

```sml
type scene = {
  name : string option,
  meshes : Mesh.t vector,
  materials : pbr_material vector,
  images : image_slot vector,
  textures : texture_slot vector,
  samplers : sampler vector,
  cameras : scene_camera vector,
  lights : punctual_light vector,
  nodes : scene_node vector,
  roots : int vector,
  skins : skin vector,
  animations : animation vector
}
```

Complete validated 3D scene graph.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-scene.name"></a>`name` | `string option` |  |
| <a name="fld-scene.meshes"></a>`meshes` | `Mesh.t vector` |  |
| <a name="fld-scene.materials"></a>`materials` | `pbr_material vector` |  |
| <a name="fld-scene.images"></a>`images` | `image_slot vector` |  |
| <a name="fld-scene.textures"></a>`textures` | `texture_slot vector` |  |
| <a name="fld-scene.samplers"></a>`samplers` | `sampler vector` |  |
| <a name="fld-scene.cameras"></a>`cameras` | `scene_camera vector` |  |
| <a name="fld-scene.lights"></a>`lights` | `punctual_light vector` |  |
| <a name="fld-scene.nodes"></a>`nodes` | `scene_node vector` |  |
| <a name="fld-scene.roots"></a>`roots` | `int vector` |  |
| <a name="fld-scene.skins"></a>`skins` | `skin vector` |  |
| <a name="fld-scene.animations"></a>`animations` | `animation vector` |  |

### <a name="type-pose"></a>`pose`

```sml
type pose = {
  localTransforms : node_transform vector,
  worldTransforms : Geom3d.mat4 vector,
  morphWeights : real vector option vector
}
```

Evaluated pose state at a given animation timestamp.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pose.localtransforms"></a>`localTransforms` | `node_transform vector` |  |
| <a name="fld-pose.worldtransforms"></a>`worldTransforms` | `Geom3d.mat4 vector` |  |
| <a name="fld-pose.morphweights"></a>`morphWeights` | `real vector option vector` |  |

## Defaults, construction, and validation

### <a name="val-defaultmaterial"></a>`defaultMaterial`

```sml
val defaultMaterial : pbr_material
```

Default neutral glTF 2.0 Metallic-Roughness PBR material (`baseColor = white`, `metallic = 0`, `roughness = 1`).

### <a name="val-defaultsampler"></a>`defaultSampler`

```sml
val defaultSampler : sampler
```

Default linear repeat texture sampler.

### <a name="val-identitytransform"></a>`identityTransform`

```sml
val identityTransform : node_transform
```

Identity TRS node transform.

### <a name="val-empty"></a>`empty`

```sml
val empty : scene
```

Empty 3D scene with zero nodes and zero meshes.

### <a name="val-frommesh"></a>`fromMesh`

```sml
val fromMesh : Mesh.t -> scene
```

`fromMesh m` wraps a single [`Mesh.t`](../sig/MESH.md#type-t) with [`defaultMaterial`](#val-defaultmaterial) into a one-node scene.

### <a name="val-frommeshwithmaterial"></a>`fromMeshWithMaterial`

```sml
val fromMeshWithMaterial : Mesh.t * pbr_material -> scene
```

`fromMeshWithMaterial (m, mat)` wraps `m` with `mat` into a one-node scene.

### <a name="val-nodetomat4"></a>`nodeToMat4`

```sml
val nodeToMat4 : node_transform -> Geom3d.mat4
```

`nodeToMat4 xform` converts a [`node_transform`](#type-node_transform) to its equivalent [`Geom3d.mat4`](../../geom3d/sig/GEOM3D.md#type-mat4).

### <a name="val-validate"></a>`validate`

```sml
val validate : MeshLimits.limits -> scene -> unit
```

`validate limits sc` verifies index bounds, single-parent tree structure, acyclicity, and `maxSceneDepth`.

## Evaluation, skinning, and flattening

### <a name="val-restpose"></a>`restPose`

```sml
val restPose : scene -> pose
```

`restPose sc` computes local and world transforms of `sc` at bind/rest pose.

### <a name="val-evaluateanimation"></a>`evaluateAnimation`

```sml
val evaluateAnimation : {
  animIndex : int,
  timeSec : real,
  loop : bool
} -> scene -> pose
```

`evaluateAnimation {animIndex, timeSec, loop} sc` evaluates animation `animIndex` at `timeSec` and updates all world transforms.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-evaluateanimation.animindex"></a>`animIndex` | `int` |  |
| <a name="fld-evaluateanimation.timesec"></a>`timeSec` | `real` |  |
| <a name="fld-evaluateanimation.loop"></a>`loop` | `bool` |  |

### <a name="val-evaluateskin"></a>`evaluateSkin`

```sml
val evaluateSkin : {
  mesh : Mesh.t,
  skin : skin option,
  pose : pose,
  morphWeights : real vector option
} -> Mesh.t
```

`evaluateSkin {mesh, skin, pose, morphWeights}` applies morph targets and CPU linear-blend skinning returning a posed [`Mesh.t`](../sig/MESH.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-evaluateskin.mesh"></a>`mesh` | `Mesh.t` |  |
| <a name="fld-evaluateskin.skin"></a>`skin` | `skin option` |  |
| <a name="fld-evaluateskin.pose"></a>`pose` | `pose` |  |
| <a name="fld-evaluateskin.morphweights"></a>`morphWeights` | `real vector option` |  |

### <a name="val-flattentomesh"></a>`flattenToMesh`

```sml
val flattenToMesh : pose -> scene -> Mesh.t
```

`flattenToMesh pose sc` bakes every visible instanced/skinned mesh node in `sc` into one world-space [`Mesh.t`](../sig/MESH.md#type-t).

### <a name="val-bounds"></a>`bounds`

```sml
val bounds : pose -> scene -> Geom3d.bbox3
```

`bounds pose sc` returns the tight world-space [`Geom3d.bbox3`](../../geom3d/sig/GEOM3D.md#type-bbox3) across all positioned mesh nodes in `sc`.

### <a name="val-togeom3dcamera"></a>`toGeom3dCamera`

```sml
val toGeom3dCamera : {
  camera : scene_camera,
  worldTransform : Geom3d.mat4,
  aspectFallback : real
} -> Geom3d.camera
```

`toGeom3dCamera {camera, worldTransform, aspectFallback}` converts a scene camera node into a [`Geom3d.camera`](../../geom3d/sig/GEOM3D.md#type-camera).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-togeom3dcamera.camera"></a>`camera` | `scene_camera` |  |
| <a name="fld-togeom3dcamera.worldtransform"></a>`worldTransform` | `Geom3d.mat4` |  |
| <a name="fld-togeom3dcamera.aspectfallback"></a>`aspectFallback` | `real` |  |

---

<sub>Generated by runedoc from lib/mesh/mesh\_scene\_sig.sml; do not edit.</sub>
