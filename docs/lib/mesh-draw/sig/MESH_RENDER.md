# signature MESH_RENDER

[3D Mesh Visualization and Rendering](../README.md) &rsaquo; Graphics &rsaquo; **MESH_RENDER**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/mesh/draw/mesh\_render\_sig.sml](../../../../lib/mesh/draw/mesh_render_sig.sml) |

## Synopsis

```sml
signature MESH_RENDER
structure MeshRender :> MESH_RENDER
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MeshRender`](../str/MeshRender.md) |  | [lib/mesh/draw/mesh\_render.sml](../../../../lib/mesh/draw/mesh_render.sml) |

Pure Standard ML '97 glTF 2.0 Metallic-Roughness PBR software rasterizer
(perspective-correct UV/normal/tangent interpolation, mipmapped bilinear
texture sampling, GGX Cook-Torrance BRDF, normal maps, MSAA, tonemapping)
and deterministic BVH ray tracer (soft shadows, ambient occlusion,
reflections, depth of field) rendering directly to [`Image.t`](../../image/sig/IMAGE.md#type-t).

## Contents

[Types](#types) &middot;
[Defaults](#defaults) &middot;
[PBR software rasterizer](#pbr-software-rasterizer) &middot;
[BVH ray tracer](#bvh-ray-tracer) &middot;
[Turntable and animation sequence rendering](#turntable-and-animation-sequence-rendering)

## Interface

<pre>
signature MESH_RENDER =
sig
  datatype <a href="#type-tonemap">tonemap</a> =
      <a href="#con-tonemapaces">TonemapAces</a>
    | <a href="#con-tonemapagx">TonemapAgx</a>
    | <a href="#con-tonemapreinhard">TonemapReinhard</a>
    | <a href="#con-tonemaplinear">TonemapLinear</a>
  datatype <a href="#type-render_mode">render_mode</a> =
      <a href="#con-renderpbr">RenderPbr</a>
    | <a href="#con-rendernormals">RenderNormals</a>
    | <a href="#con-renderuvchecker">RenderUvChecker</a>
    | <a href="#con-rendermatcap">RenderMatCap</a>
    | <a href="#con-renderdepth">RenderDepth</a>
    | <a href="#con-renderwireframe">RenderWireframe</a>
  type <a href="#type-raster_config">raster_config</a> = {
    <a href="#fld-raster_config.width">width</a> : int,
    <a href="#fld-raster_config.height">height</a> : int,
    <a href="#fld-raster_config.supersample">supersample</a> : int,
    <a href="#fld-raster_config.camera">camera</a> : Geom3d.camera,
    <a href="#fld-raster_config.background">background</a> : Color.t option,
    <a href="#fld-raster_config.skycolor">skyColor</a> : Color.t,
    <a href="#fld-raster_config.groundcolor">groundColor</a> : Color.t,
    <a href="#fld-raster_config.envintensity">envIntensity</a> : real,
    <a href="#fld-raster_config.mode">mode</a> : render_mode,
    <a href="#fld-raster_config.tonemap">tonemap</a> : tonemap,
    <a href="#fld-raster_config.exposure">exposure</a> : real,
    <a href="#fld-raster_config.hdroutput">hdrOutput</a> : bool,
    <a href="#fld-raster_config.backfacecull">backfaceCull</a> : bool
  }
  type <a href="#type-raytrace_config">raytrace_config</a> = {
    <a href="#fld-raytrace_config.width">width</a> : int,
    <a href="#fld-raytrace_config.height">height</a> : int,
    <a href="#fld-raytrace_config.samplesperpixel">samplesPerPixel</a> : int,
    <a href="#fld-raytrace_config.maxbounces">maxBounces</a> : int,
    <a href="#fld-raytrace_config.aosamples">aoSamples</a> : int,
    <a href="#fld-raytrace_config.aoradius">aoRadius</a> : real,
    <a href="#fld-raytrace_config.softshadowradius">softShadowRadius</a> : real,
    <a href="#fld-raytrace_config.camera">camera</a> : Geom3d.camera,
    <a href="#fld-raytrace_config.background">background</a> : Color.t,
    <a href="#fld-raytrace_config.skycolor">skyColor</a> : Color.t,
    <a href="#fld-raytrace_config.groundcolor">groundColor</a> : Color.t,
    <a href="#fld-raytrace_config.envintensity">envIntensity</a> : real,
    <a href="#fld-raytrace_config.tonemap">tonemap</a> : tonemap,
    <a href="#fld-raytrace_config.exposure">exposure</a> : real,
    <a href="#fld-raytrace_config.hdroutput">hdrOutput</a> : bool,
    <a href="#fld-raytrace_config.seed">seed</a> : Word64.word
  }
  val <a href="#val-defaultrasterconfig">defaultRasterConfig</a> : Geom3d.camera -&gt; raster_config
  val <a href="#val-defaultraytraceconfig">defaultRaytraceConfig</a> : Geom3d.camera -&gt; raytrace_config
  val <a href="#val-rasterizemesh">rasterizeMesh</a> : raster_config -&gt; {
    <a href="#fld-rasterizemesh.mesh">mesh</a> : Mesh.t,
    <a href="#fld-rasterizemesh.material">material</a> : MeshScene.pbr_material,
    <a href="#fld-rasterizemesh.images">images</a> : Image.t option vector
  } -&gt; Image.t
  val <a href="#val-rasterizescene">rasterizeScene</a> : raster_config -&gt; {
    <a href="#fld-rasterizescene.scene">scene</a> : MeshScene.scene,
    <a href="#fld-rasterizescene.pose">pose</a> : MeshScene.pose,
    <a href="#fld-rasterizescene.images">images</a> : Image.t option vector
  } -&gt; Image.t
  val <a href="#val-raytracemesh">rayTraceMesh</a> : raytrace_config -&gt; {
    <a href="#fld-raytracemesh.bvh">bvh</a> : MeshBvh.t,
    <a href="#fld-raytracemesh.material">material</a> : MeshScene.pbr_material,
    <a href="#fld-raytracemesh.images">images</a> : Image.t option vector
  } -&gt; Image.t
  val <a href="#val-raytracescene">rayTraceScene</a> : raytrace_config -&gt; {
    <a href="#fld-raytracescene.scene">scene</a> : MeshScene.scene,
    <a href="#fld-raytracescene.pose">pose</a> : MeshScene.pose,
    <a href="#fld-raytracescene.images">images</a> : Image.t option vector
  } -&gt; Image.t
  val <a href="#val-renderturntable">renderTurntable</a> : {
    <a href="#fld-renderturntable.baseconfig">baseConfig</a> : raster_config,
    <a href="#fld-renderturntable.frames">frames</a> : int,
    <a href="#fld-renderturntable.elevationdeg">elevationDeg</a> : real,
    <a href="#fld-renderturntable.margin">margin</a> : real
  } -&gt; {
    scene : MeshScene.scene,
    pose : MeshScene.pose,
    images : Image.t option vector
  } -&gt; Image.t list
  val <a href="#val-renderanimation">renderAnimation</a> : {
    <a href="#fld-renderanimation.baseconfig">baseConfig</a> : raster_config,
    <a href="#fld-renderanimation.animindex">animIndex</a> : int,
    <a href="#fld-renderanimation.startsec">startSec</a> : real,
    <a href="#fld-renderanimation.endsec">endSec</a> : real,
    <a href="#fld-renderanimation.frames">frames</a> : int
  } -&gt; {
    scene : MeshScene.scene,
    images : Image.t option vector
  } -&gt; Image.t list
end
</pre>

## Types

### <a name="type-tonemap"></a>`tonemap`

```sml
datatype tonemap =
    TonemapAces
  | TonemapAgx
  | TonemapReinhard
  | TonemapLinear
```

Output HDR-to-sRGB tonemapping operator.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-tonemapaces"></a>`TonemapAces` |  | Narkowicz ACES filmic curve. |
| <a name="con-tonemapagx"></a>`TonemapAgx` |  | Neutral AgX highlight-desaturating curve. |
| <a name="con-tonemapreinhard"></a>`TonemapReinhard` |  | Classic global Reinhard `x / (1 + x)`. |
| <a name="con-tonemaplinear"></a>`TonemapLinear` |  | Clamped linear-to-sRGB without compression. |

### <a name="type-render_mode"></a>`render_mode`

```sml
datatype render_mode =
    RenderPbr
  | RenderNormals
  | RenderUvChecker
  | RenderMatCap
  | RenderDepth
  | RenderWireframe
```

Diagnostic shading override for raster and ray-traced inspection.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-renderpbr"></a>`RenderPbr` |  | Full glTF 2.0 Metallic-Roughness GGX PBR lighting + extensions. |
| <a name="con-rendernormals"></a>`RenderNormals` |  | World-space normal map encoded as `(0.5*n + 0.5)` RGB. |
| <a name="con-renderuvchecker"></a>`RenderUvChecker` |  | Procedural UV0 checkerboard validating parameterization and distortion. |
| <a name="con-rendermatcap"></a>`RenderMatCap` |  | Clay/studio spherical environment MatCap shading. |
| <a name="con-renderdepth"></a>`RenderDepth` |  | Normalized linear eye-space depth buffer visualization. |
| <a name="con-renderwireframe"></a>`RenderWireframe` |  | Shaded surface overlaid with barycentric anti-aliased triangle wireframe. |

### <a name="type-raster_config"></a>`raster_config`

```sml
type raster_config = {
  width : int,
  height : int,
  supersample : int,
  camera : Geom3d.camera,
  background : Color.t option,
  skyColor : Color.t,
  groundColor : Color.t,
  envIntensity : real,
  mode : render_mode,
  tonemap : tonemap,
  exposure : real,
  hdrOutput : bool,
  backfaceCull : bool
}
```

Rasterizer configuration producing an [`Image.t`](../../image/sig/IMAGE.md#type-t) (`Rgba8` sRGB or `Float32x4` linear HDR).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-raster_config.width"></a>`width` | `int` |  |
| <a name="fld-raster_config.height"></a>`height` | `int` |  |
| <a name="fld-raster_config.supersample"></a>`supersample` | `int` |  |
| <a name="fld-raster_config.camera"></a>`camera` | `Geom3d.camera` |  |
| <a name="fld-raster_config.background"></a>`background` | `Color.t option` |  |
| <a name="fld-raster_config.skycolor"></a>`skyColor` | `Color.t` |  |
| <a name="fld-raster_config.groundcolor"></a>`groundColor` | `Color.t` |  |
| <a name="fld-raster_config.envintensity"></a>`envIntensity` | `real` |  |
| <a name="fld-raster_config.mode"></a>`mode` | `render_mode` |  |
| <a name="fld-raster_config.tonemap"></a>`tonemap` | `tonemap` |  |
| <a name="fld-raster_config.exposure"></a>`exposure` | `real` |  |
| <a name="fld-raster_config.hdroutput"></a>`hdrOutput` | `bool` |  |
| <a name="fld-raster_config.backfacecull"></a>`backfaceCull` | `bool` |  |

### <a name="type-raytrace_config"></a>`raytrace_config`

```sml
type raytrace_config = {
  width : int,
  height : int,
  samplesPerPixel : int,
  maxBounces : int,
  aoSamples : int,
  aoRadius : real,
  softShadowRadius : real,
  camera : Geom3d.camera,
  background : Color.t,
  skyColor : Color.t,
  groundColor : Color.t,
  envIntensity : real,
  tonemap : tonemap,
  exposure : real,
  hdrOutput : bool,
  seed : Word64.word
}
```

Deterministic BVH ray-tracer configuration supporting soft shadows, AO, and reflections.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-raytrace_config.width"></a>`width` | `int` |  |
| <a name="fld-raytrace_config.height"></a>`height` | `int` |  |
| <a name="fld-raytrace_config.samplesperpixel"></a>`samplesPerPixel` | `int` |  |
| <a name="fld-raytrace_config.maxbounces"></a>`maxBounces` | `int` |  |
| <a name="fld-raytrace_config.aosamples"></a>`aoSamples` | `int` |  |
| <a name="fld-raytrace_config.aoradius"></a>`aoRadius` | `real` |  |
| <a name="fld-raytrace_config.softshadowradius"></a>`softShadowRadius` | `real` |  |
| <a name="fld-raytrace_config.camera"></a>`camera` | `Geom3d.camera` |  |
| <a name="fld-raytrace_config.background"></a>`background` | `Color.t` |  |
| <a name="fld-raytrace_config.skycolor"></a>`skyColor` | `Color.t` |  |
| <a name="fld-raytrace_config.groundcolor"></a>`groundColor` | `Color.t` |  |
| <a name="fld-raytrace_config.envintensity"></a>`envIntensity` | `real` |  |
| <a name="fld-raytrace_config.tonemap"></a>`tonemap` | `tonemap` |  |
| <a name="fld-raytrace_config.exposure"></a>`exposure` | `real` |  |
| <a name="fld-raytrace_config.hdroutput"></a>`hdrOutput` | `bool` |  |
| <a name="fld-raytrace_config.seed"></a>`seed` | `Word64.word` |  |

## Defaults

### <a name="val-defaultrasterconfig"></a>`defaultRasterConfig`

```sml
val defaultRasterConfig : Geom3d.camera -> raster_config
```

`defaultRasterConfig cam` builds a default PBR rasterizer configuration for `cam` (`512 x 512`, `supersample = 2`, [`RenderPbr`](#con-renderpbr), [`TonemapAces`](#con-tonemapaces)).

**Example** `let val cfg = defaultRasterConfig (MeshDraw.autoOrbitCamera {azimuthDeg = 35.0, elevationDeg = 25.0, aspect = 1.0, fovYRad = SOME (Math.pi / 4.0), margin = 1.2} (Geom3d.Box3 {minX = ~1.0, minY = ~1.0, minZ = ~1.0, maxX = 1.0, maxY = 1.0, maxZ = 1.0})) in #width cfg = 512 andalso #supersample cfg = 2 end`

### <a name="val-defaultraytraceconfig"></a>`defaultRaytraceConfig`

```sml
val defaultRaytraceConfig : Geom3d.camera -> raytrace_config
```

`defaultRaytraceConfig cam` builds a default BVH ray-tracer configuration for `cam` (`512 x 512`, `samplesPerPixel = 4`, `maxBounces = 3`, `aoSamples = 8`).

**Example** `let val cfg = defaultRaytraceConfig (MeshDraw.autoOrbitCamera {azimuthDeg = 35.0, elevationDeg = 25.0, aspect = 1.0, fovYRad = SOME (Math.pi / 4.0), margin = 1.2} (Geom3d.Box3 {minX = ~1.0, minY = ~1.0, minZ = ~1.0, maxX = 1.0, maxY = 1.0, maxZ = 1.0})) in #samplesPerPixel cfg = 4 andalso #seed cfg = 0w1 end`

## PBR software rasterizer

### <a name="val-rasterizemesh"></a>`rasterizeMesh`

```sml
val rasterizeMesh : raster_config -> {
  mesh : Mesh.t,
  material : MeshScene.pbr_material,
  images : Image.t option vector
} -> Image.t
```

`rasterizeMesh cfg {mesh, material, images}` renders a single [`Mesh.t`](../../mesh/sig/MESH.md#type-t) with `material` and optional textures to [`Image.t`](../../image/sig/IMAGE.md#type-t).

**Raises** [`MeshError.MeshError`](../../mesh/sig/MESH_ERROR.md#exn-mesherror) with `InvalidAttribute` if `width <= 0`, `height <= 0`, or numeric config values are non-finite.

**Example** `let val m = MeshPrim.platonic {solid = MeshPrim.Tetrahedron, radius = 1.0} val cam = MeshDraw.autoOrbitCamera {azimuthDeg = 35.0, elevationDeg = 20.0, aspect = 1.0, fovYRad = SOME (Math.pi / 4.0), margin = 1.2} (Mesh.bounds m) val base = defaultRasterConfig cam val cfg : raster_config = {width = 8, height = 8, supersample = 1, camera = cam, background = SOME Color.white, skyColor = #skyColor base, groundColor = #groundColor base, envIntensity = 1.0, mode = RenderPbr, tonemap = TonemapAces, exposure = 1.0, hdrOutput = false, backfaceCull = true} val img = rasterizeMesh cfg {mesh = m, material = MeshScene.defaultMaterial, images = Vector.fromList []} in Image.width img = 8 andalso Image.height img = 8 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rasterizemesh.mesh"></a>`mesh` | `Mesh.t` |  |
| <a name="fld-rasterizemesh.material"></a>`material` | `MeshScene.pbr_material` |  |
| <a name="fld-rasterizemesh.images"></a>`images` | `Image.t option vector` |  |

### <a name="val-rasterizescene"></a>`rasterizeScene`

```sml
val rasterizeScene : raster_config -> {
  scene : MeshScene.scene,
  pose : MeshScene.pose,
  images : Image.t option vector
} -> Image.t
```

`rasterizeScene cfg {scene, pose, images}` renders a complete posed glTF [`MeshScene.scene`](../../mesh/sig/MESH_SCENE.md#type-scene) (lights, materials, alpha blending, textures) to [`Image.t`](../../image/sig/IMAGE.md#type-t).

**Raises** [`MeshError.MeshError`](../../mesh/sig/MESH_ERROR.md#exn-mesherror) with `InvalidAttribute` if `width <= 0`, `height <= 0`, or numeric config values are non-finite.

**Example** `let val sc = MeshScene.fromMesh (MeshPrim.platonic {solid = MeshPrim.Tetrahedron, radius = 1.0}) val pose = MeshScene.restPose sc val cam = MeshDraw.autoOrbitCamera {azimuthDeg = 35.0, elevationDeg = 20.0, aspect = 1.0, fovYRad = SOME (Math.pi / 4.0), margin = 1.2} (MeshScene.bounds pose sc) val base = defaultRasterConfig cam val cfg : raster_config = {width = 8, height = 8, supersample = 1, camera = cam, background = NONE, skyColor = #skyColor base, groundColor = #groundColor base, envIntensity = 1.0, mode = RenderPbr, tonemap = TonemapAces, exposure = 1.0, hdrOutput = true, backfaceCull = true} val img = rasterizeScene cfg {scene = sc, pose = pose, images = Vector.fromList []} in Image.width img = 8 andalso Image.layout img = Image.Float32x4 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rasterizescene.scene"></a>`scene` | `MeshScene.scene` |  |
| <a name="fld-rasterizescene.pose"></a>`pose` | `MeshScene.pose` |  |
| <a name="fld-rasterizescene.images"></a>`images` | `Image.t option vector` |  |

## BVH ray tracer

### <a name="val-raytracemesh"></a>`rayTraceMesh`

```sml
val rayTraceMesh : raytrace_config -> {
  bvh : MeshBvh.t,
  material : MeshScene.pbr_material,
  images : Image.t option vector
} -> Image.t
```

`rayTraceMesh cfg {bvh, material, images}` renders `bvh` via deterministic BVH ray tracing with AO, shadows, and reflections to [`Image.t`](../../image/sig/IMAGE.md#type-t).

**Raises** [`MeshError.MeshError`](../../mesh/sig/MESH_ERROR.md#exn-mesherror) with `InvalidAttribute` if `width <= 0`, `height <= 0`, or numeric config values are non-finite.

**Example** `let val m = MeshPrim.platonic {solid = MeshPrim.Tetrahedron, radius = 1.0} val bvh = MeshBvh.build MeshBvh.defaultMode m val cam = MeshDraw.autoOrbitCamera {azimuthDeg = 35.0, elevationDeg = 20.0, aspect = 1.0, fovYRad = SOME (Math.pi / 4.0), margin = 1.2} (Mesh.bounds m) val base = defaultRaytraceConfig cam val cfg : raytrace_config = {width = 6, height = 6, samplesPerPixel = 1, maxBounces = 1, aoSamples = 2, aoRadius = 0.5, softShadowRadius = 0.0, camera = cam, background = Color.black, skyColor = Color.white, groundColor = Color.white, envIntensity = 1.0, tonemap = TonemapLinear, exposure = 1.0, hdrOutput = false, seed = 0w1} val img = rayTraceMesh cfg {bvh = bvh, material = MeshScene.defaultMaterial, images = Vector.fromList []} in Image.width img = 6 andalso Image.height img = 6 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-raytracemesh.bvh"></a>`bvh` | `MeshBvh.t` |  |
| <a name="fld-raytracemesh.material"></a>`material` | `MeshScene.pbr_material` |  |
| <a name="fld-raytracemesh.images"></a>`images` | `Image.t option vector` |  |

### <a name="val-raytracescene"></a>`rayTraceScene`

```sml
val rayTraceScene : raytrace_config -> {
  scene : MeshScene.scene,
  pose : MeshScene.pose,
  images : Image.t option vector
} -> Image.t
```

`rayTraceScene cfg {scene, pose, images}` builds BVHs over the posed scene and ray-traces PBR lighting, shadows, reflections, and AO to [`Image.t`](../../image/sig/IMAGE.md#type-t).

**Raises** [`MeshError.MeshError`](../../mesh/sig/MESH_ERROR.md#exn-mesherror) with `InvalidAttribute` if `width <= 0`, `height <= 0`, or numeric config values are non-finite.

**Example** `let val sc = MeshScene.fromMesh (MeshPrim.platonic {solid = MeshPrim.Tetrahedron, radius = 1.0}) val pose = MeshScene.restPose sc val cam = MeshDraw.autoOrbitCamera {azimuthDeg = 35.0, elevationDeg = 20.0, aspect = 1.0, fovYRad = SOME (Math.pi / 4.0), margin = 1.2} (MeshScene.bounds pose sc) val base = defaultRaytraceConfig cam val cfg : raytrace_config = {width = 6, height = 6, samplesPerPixel = 1, maxBounces = 1, aoSamples = 1, aoRadius = 0.5, softShadowRadius = 0.0, camera = cam, background = Color.black, skyColor = Color.white, groundColor = Color.white, envIntensity = 1.0, tonemap = TonemapLinear, exposure = 1.0, hdrOutput = true, seed = 0w7} val img = rayTraceScene cfg {scene = sc, pose = pose, images = Vector.fromList []} in Image.width img = 6 andalso Image.layout img = Image.Float32x4 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-raytracescene.scene"></a>`scene` | `MeshScene.scene` |  |
| <a name="fld-raytracescene.pose"></a>`pose` | `MeshScene.pose` |  |
| <a name="fld-raytracescene.images"></a>`images` | `Image.t option vector` |  |

## Turntable and animation sequence rendering

### <a name="val-renderturntable"></a>`renderTurntable`

```sml
val renderTurntable : {
  baseConfig : raster_config,
  frames : int,
  elevationDeg : real,
  margin : real
} -> {
  scene : MeshScene.scene,
  pose : MeshScene.pose,
  images : Image.t option vector
} -> Image.t list
```

`renderTurntable cfg {scene, pose, images}` renders `frames` evenly spaced 360-degree orbit frames ready for Png.encodeAnimation (APNG).

**Raises** [`MeshError.MeshError`](../../mesh/sig/MESH_ERROR.md#exn-mesherror) with `InvalidAttribute` if `frames < 0` or raster configuration is invalid.

**Example** `let val sc = MeshScene.fromMesh (MeshPrim.platonic {solid = MeshPrim.Tetrahedron, radius = 1.0}) val pose = MeshScene.restPose sc val cam = MeshDraw.autoOrbitCamera {azimuthDeg = 0.0, elevationDeg = 20.0, aspect = 1.0, fovYRad = NONE, margin = 1.2} (MeshScene.bounds pose sc) val base = defaultRasterConfig cam val rc : raster_config = {width = 6, height = 6, supersample = 1, camera = cam, background = SOME Color.white, skyColor = #skyColor base, groundColor = #groundColor base, envIntensity = 1.0, mode = RenderPbr, tonemap = TonemapAces, exposure = 1.0, hdrOutput = false, backfaceCull = true} val imgs = renderTurntable {baseConfig = rc, frames = 2, elevationDeg = 20.0, margin = 1.2} {scene = sc, pose = pose, images = Vector.fromList []} in List.length imgs = 2 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-renderturntable.baseconfig"></a>`baseConfig` | `raster_config` |  |
| <a name="fld-renderturntable.frames"></a>`frames` | `int` |  |
| <a name="fld-renderturntable.elevationdeg"></a>`elevationDeg` | `real` |  |
| <a name="fld-renderturntable.margin"></a>`margin` | `real` |  |

### <a name="val-renderanimation"></a>`renderAnimation`

```sml
val renderAnimation : {
  baseConfig : raster_config,
  animIndex : int,
  startSec : real,
  endSec : real,
  frames : int
} -> {
  scene : MeshScene.scene,
  images : Image.t option vector
} -> Image.t list
```

`renderAnimation cfg {scene, images}` evaluates `animIndex` over `[startSec, endSec]` in `frames` steps and renders each frame to [`Image.t`](../../image/sig/IMAGE.md#type-t).

**Raises** [`MeshError.MeshError`](../../mesh/sig/MESH_ERROR.md#exn-mesherror) with `InvalidAttribute` or `InvalidIndex` if `frames < 0`, `animIndex` is out of bounds, or config is invalid.

**Example** `let val m = MeshPrim.platonic {solid = MeshPrim.Tetrahedron, radius = 1.0} val ch : MeshScene.anim_channel = {targetNode = 0, path = MeshScene.AnimTranslation, interp = MeshScene.AnimLinear, times = RealVector.fromList [0.0, 1.0], values = RealVector.fromList [0.0, 0.0, 0.0, 1.0, 0.0, 0.0]} val sc0 = MeshScene.fromMesh m val sc : MeshScene.scene = {name = #name sc0, meshes = #meshes sc0, materials = #materials sc0, images = #images sc0, textures = #textures sc0, samplers = #samplers sc0, cameras = #cameras sc0, lights = #lights sc0, nodes = #nodes sc0, roots = #roots sc0, skins = #skins sc0, animations = Vector.fromList [{name = NONE, channels = Vector.fromList [ch]}]} val cam = MeshDraw.autoOrbitCamera {azimuthDeg = 0.0, elevationDeg = 20.0, aspect = 1.0, fovYRad = NONE, margin = 1.2} (Mesh.bounds m) val base = defaultRasterConfig cam val rc : raster_config = {width = 6, height = 6, supersample = 1, camera = cam, background = SOME Color.white, skyColor = #skyColor base, groundColor = #groundColor base, envIntensity = 1.0, mode = RenderPbr, tonemap = TonemapAces, exposure = 1.0, hdrOutput = false, backfaceCull = true} val imgs = renderAnimation {baseConfig = rc, animIndex = 0, startSec = 0.0, endSec = 1.0, frames = 2} {scene = sc, images = Vector.fromList []} in List.length imgs = 2 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-renderanimation.baseconfig"></a>`baseConfig` | `raster_config` |  |
| <a name="fld-renderanimation.animindex"></a>`animIndex` | `int` |  |
| <a name="fld-renderanimation.startsec"></a>`startSec` | `real` |  |
| <a name="fld-renderanimation.endsec"></a>`endSec` | `real` |  |
| <a name="fld-renderanimation.frames"></a>`frames` | `int` |  |

## See also

[`MESH_DRAW`](../sig/MESH_DRAW.md), `MESH_SCENE`, `MESH_BVH`, `Image`, `Color`

---

<sub>Generated by runedoc from lib/mesh/draw/mesh\_render\_sig.sml; do not edit.</sub>
