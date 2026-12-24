(* Pure Standard ML '97 glTF 2.0 Metallic-Roughness PBR software rasterizer
   (perspective-correct UV/normal/tangent interpolation, mipmapped bilinear
   texture sampling, GGX Cook-Torrance BRDF, normal maps, MSAA, tonemapping)
   and deterministic BVH ray tracer (soft shadows, ambient occlusion,
   reflections, depth of field) rendering directly to `Image.t`.

   Area: Graphics

   See also: `MESH_DRAW`, `MESH_SCENE`, `MESH_BVH`, `Image`, `Color` *)
signature MESH_RENDER =
sig
  (* ---- Types ---- *)

  (* Output HDR-to-sRGB tonemapping operator. *)
  datatype tonemap =
      TonemapAces     (* Narkowicz ACES filmic curve. *)
    | TonemapAgx      (* Neutral AgX highlight-desaturating curve. *)
    | TonemapReinhard (* Classic global Reinhard `x / (1 + x)`. *)
    | TonemapLinear   (* Clamped linear-to-sRGB without compression. *)

  (* Diagnostic shading override for raster and ray-traced inspection. *)
  datatype render_mode =
      RenderPbr        (* Full glTF 2.0 Metallic-Roughness GGX PBR lighting + extensions. *)
    | RenderNormals    (* World-space normal map encoded as `(0.5*n + 0.5)` RGB. *)
    | RenderUvChecker  (* Procedural UV0 checkerboard validating parameterization and distortion. *)
    | RenderMatCap     (* Clay/studio spherical environment MatCap shading. *)
    | RenderDepth      (* Normalized linear eye-space depth buffer visualization. *)
    | RenderWireframe  (* Shaded surface overlaid with barycentric anti-aliased triangle wireframe. *)

  (* Rasterizer configuration producing an `Image.t` (`Rgba8` sRGB or `Float32x4` linear HDR). *)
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

  (* Deterministic BVH ray-tracer configuration supporting soft shadows, AO, and reflections. *)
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

  (* ---- Defaults ---- *)

  (* `defaultRasterConfig cam` builds a default PBR rasterizer configuration for `cam` (`512 x 512`, `supersample = 2`, `RenderPbr`, `TonemapAces`).

     Example: `let val cfg = defaultRasterConfig (MeshDraw.autoOrbitCamera {azimuthDeg = 35.0, elevationDeg = 25.0, aspect = 1.0, fovYRad = SOME (Math.pi / 4.0), margin = 1.2} (Geom3d.Box3 {minX = ~1.0, minY = ~1.0, minZ = ~1.0, maxX = 1.0, maxY = 1.0, maxZ = 1.0})) in #width cfg = 512 andalso #supersample cfg = 2 end` *)
  val defaultRasterConfig : Geom3d.camera -> raster_config

  (* `defaultRaytraceConfig cam` builds a default BVH ray-tracer configuration for `cam` (`512 x 512`, `samplesPerPixel = 4`, `maxBounces = 3`, `aoSamples = 8`).

     Example: `let val cfg = defaultRaytraceConfig (MeshDraw.autoOrbitCamera {azimuthDeg = 35.0, elevationDeg = 25.0, aspect = 1.0, fovYRad = SOME (Math.pi / 4.0), margin = 1.2} (Geom3d.Box3 {minX = ~1.0, minY = ~1.0, minZ = ~1.0, maxX = 1.0, maxY = 1.0, maxZ = 1.0})) in #samplesPerPixel cfg = 4 andalso #seed cfg = 0w1 end` *)
  val defaultRaytraceConfig : Geom3d.camera -> raytrace_config

  (* ---- PBR software rasterizer ---- *)

  (* `rasterizeMesh cfg {mesh, material, images}` renders a single `Mesh.t` with `material` and optional textures to `Image.t`.

     Raises: `MeshError.MeshError` with `InvalidAttribute` if `width <= 0`, `height <= 0`, or numeric config values are non-finite.

     Example: `let val m = MeshPrim.platonic {solid = MeshPrim.Tetrahedron, radius = 1.0} val cam = MeshDraw.autoOrbitCamera {azimuthDeg = 35.0, elevationDeg = 20.0, aspect = 1.0, fovYRad = SOME (Math.pi / 4.0), margin = 1.2} (Mesh.bounds m) val base = defaultRasterConfig cam val cfg : raster_config = {width = 8, height = 8, supersample = 1, camera = cam, background = SOME Color.white, skyColor = #skyColor base, groundColor = #groundColor base, envIntensity = 1.0, mode = RenderPbr, tonemap = TonemapAces, exposure = 1.0, hdrOutput = false, backfaceCull = true} val img = rasterizeMesh cfg {mesh = m, material = MeshScene.defaultMaterial, images = Vector.fromList []} in Image.width img = 8 andalso Image.height img = 8 end` *)
  val rasterizeMesh : raster_config -> {
    mesh : Mesh.t,
    material : MeshScene.pbr_material,
    images : Image.t option vector
  } -> Image.t

  (* `rasterizeScene cfg {scene, pose, images}` renders a complete posed glTF `MeshScene.scene` (lights, materials, alpha blending, textures) to `Image.t`.

     Raises: `MeshError.MeshError` with `InvalidAttribute` if `width <= 0`, `height <= 0`, or numeric config values are non-finite.

     Example: `let val sc = MeshScene.fromMesh (MeshPrim.platonic {solid = MeshPrim.Tetrahedron, radius = 1.0}) val pose = MeshScene.restPose sc val cam = MeshDraw.autoOrbitCamera {azimuthDeg = 35.0, elevationDeg = 20.0, aspect = 1.0, fovYRad = SOME (Math.pi / 4.0), margin = 1.2} (MeshScene.bounds pose sc) val base = defaultRasterConfig cam val cfg : raster_config = {width = 8, height = 8, supersample = 1, camera = cam, background = NONE, skyColor = #skyColor base, groundColor = #groundColor base, envIntensity = 1.0, mode = RenderPbr, tonemap = TonemapAces, exposure = 1.0, hdrOutput = true, backfaceCull = true} val img = rasterizeScene cfg {scene = sc, pose = pose, images = Vector.fromList []} in Image.width img = 8 andalso Image.layout img = Image.Float32x4 end` *)
  val rasterizeScene : raster_config -> {
    scene : MeshScene.scene,
    pose : MeshScene.pose,
    images : Image.t option vector
  } -> Image.t

  (* ---- BVH ray tracer ---- *)

  (* `rayTraceMesh cfg {bvh, material, images}` renders `bvh` via deterministic BVH ray tracing with AO, shadows, and reflections to `Image.t`.

     Raises: `MeshError.MeshError` with `InvalidAttribute` if `width <= 0`, `height <= 0`, or numeric config values are non-finite.

     Example: `let val m = MeshPrim.platonic {solid = MeshPrim.Tetrahedron, radius = 1.0} val bvh = MeshBvh.build MeshBvh.defaultMode m val cam = MeshDraw.autoOrbitCamera {azimuthDeg = 35.0, elevationDeg = 20.0, aspect = 1.0, fovYRad = SOME (Math.pi / 4.0), margin = 1.2} (Mesh.bounds m) val base = defaultRaytraceConfig cam val cfg : raytrace_config = {width = 6, height = 6, samplesPerPixel = 1, maxBounces = 1, aoSamples = 2, aoRadius = 0.5, softShadowRadius = 0.0, camera = cam, background = Color.black, skyColor = Color.white, groundColor = Color.white, envIntensity = 1.0, tonemap = TonemapLinear, exposure = 1.0, hdrOutput = false, seed = 0w1} val img = rayTraceMesh cfg {bvh = bvh, material = MeshScene.defaultMaterial, images = Vector.fromList []} in Image.width img = 6 andalso Image.height img = 6 end` *)
  val rayTraceMesh : raytrace_config -> {
    bvh : MeshBvh.t,
    material : MeshScene.pbr_material,
    images : Image.t option vector
  } -> Image.t

  (* `rayTraceScene cfg {scene, pose, images}` builds BVHs over the posed scene and ray-traces PBR lighting, shadows, reflections, and AO to `Image.t`.

     Raises: `MeshError.MeshError` with `InvalidAttribute` if `width <= 0`, `height <= 0`, or numeric config values are non-finite.

     Example: `let val sc = MeshScene.fromMesh (MeshPrim.platonic {solid = MeshPrim.Tetrahedron, radius = 1.0}) val pose = MeshScene.restPose sc val cam = MeshDraw.autoOrbitCamera {azimuthDeg = 35.0, elevationDeg = 20.0, aspect = 1.0, fovYRad = SOME (Math.pi / 4.0), margin = 1.2} (MeshScene.bounds pose sc) val base = defaultRaytraceConfig cam val cfg : raytrace_config = {width = 6, height = 6, samplesPerPixel = 1, maxBounces = 1, aoSamples = 1, aoRadius = 0.5, softShadowRadius = 0.0, camera = cam, background = Color.black, skyColor = Color.white, groundColor = Color.white, envIntensity = 1.0, tonemap = TonemapLinear, exposure = 1.0, hdrOutput = true, seed = 0w7} val img = rayTraceScene cfg {scene = sc, pose = pose, images = Vector.fromList []} in Image.width img = 6 andalso Image.layout img = Image.Float32x4 end` *)
  val rayTraceScene : raytrace_config -> {
    scene : MeshScene.scene,
    pose : MeshScene.pose,
    images : Image.t option vector
  } -> Image.t

  (* ---- Turntable and animation sequence rendering ---- *)

  (* `renderTurntable cfg {scene, pose, images}` renders `frames` evenly spaced 360-degree orbit frames ready for Png.encodeAnimation (APNG).

     Raises: `MeshError.MeshError` with `InvalidAttribute` if `frames < 0` or raster configuration is invalid.

     Example: `let val sc = MeshScene.fromMesh (MeshPrim.platonic {solid = MeshPrim.Tetrahedron, radius = 1.0}) val pose = MeshScene.restPose sc val cam = MeshDraw.autoOrbitCamera {azimuthDeg = 0.0, elevationDeg = 20.0, aspect = 1.0, fovYRad = NONE, margin = 1.2} (MeshScene.bounds pose sc) val base = defaultRasterConfig cam val rc : raster_config = {width = 6, height = 6, supersample = 1, camera = cam, background = SOME Color.white, skyColor = #skyColor base, groundColor = #groundColor base, envIntensity = 1.0, mode = RenderPbr, tonemap = TonemapAces, exposure = 1.0, hdrOutput = false, backfaceCull = true} val imgs = renderTurntable {baseConfig = rc, frames = 2, elevationDeg = 20.0, margin = 1.2} {scene = sc, pose = pose, images = Vector.fromList []} in List.length imgs = 2 end` *)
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

  (* `renderAnimation cfg {scene, images}` evaluates `animIndex` over `[startSec, endSec]` in `frames` steps and renders each frame to `Image.t`.

     Raises: `MeshError.MeshError` with `InvalidAttribute` or `InvalidIndex` if `frames < 0`, `animIndex` is out of bounds, or config is invalid.

     Example: `let val m = MeshPrim.platonic {solid = MeshPrim.Tetrahedron, radius = 1.0} val ch : MeshScene.anim_channel = {targetNode = 0, path = MeshScene.AnimTranslation, interp = MeshScene.AnimLinear, times = RealVector.fromList [0.0, 1.0], values = RealVector.fromList [0.0, 0.0, 0.0, 1.0, 0.0, 0.0]} val sc0 = MeshScene.fromMesh m val sc : MeshScene.scene = {name = #name sc0, meshes = #meshes sc0, materials = #materials sc0, images = #images sc0, textures = #textures sc0, samplers = #samplers sc0, cameras = #cameras sc0, lights = #lights sc0, nodes = #nodes sc0, roots = #roots sc0, skins = #skins sc0, animations = Vector.fromList [{name = NONE, channels = Vector.fromList [ch]}]} val cam = MeshDraw.autoOrbitCamera {azimuthDeg = 0.0, elevationDeg = 20.0, aspect = 1.0, fovYRad = NONE, margin = 1.2} (Mesh.bounds m) val base = defaultRasterConfig cam val rc : raster_config = {width = 6, height = 6, supersample = 1, camera = cam, background = SOME Color.white, skyColor = #skyColor base, groundColor = #groundColor base, envIntensity = 1.0, mode = RenderPbr, tonemap = TonemapAces, exposure = 1.0, hdrOutput = false, backfaceCull = true} val imgs = renderAnimation {baseConfig = rc, animIndex = 0, startSec = 0.0, endSec = 1.0, frames = 2} {scene = sc, images = Vector.fromList []} in List.length imgs = 2 end` *)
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
end
