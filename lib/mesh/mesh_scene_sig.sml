(* Image-free glTF 2.0-complete 3D scene graph, Metallic-Roughness PBR and
   Khronos extension material descriptors, cameras, punctual lights, skeletal
   skins with CPU linear-blend skinning, and keyframe animations.

   Textures are referenced by integer index slots so `lib/mesh` remains completely
   free of `lib/image`, `lib/png`, `lib/jpeg`, and `lib/draw` dependencies.

   Area: Graphics *)
signature MESH_SCENE =
sig
  (* ---- Types ---- *)

  (* Linear RGBA color quadruple `(r, g, b, a)`. *)
  type rgba = real * real * real * real

  (* Linear RGB triple `(r, g, b)`. *)
  type rgb = real * real * real

  (* Texture address wrap mode matching glTF 2.0 / OpenGL. *)
  datatype wrap_mode =
      WrapRepeat         (* Tile texture modulo 1.0 (`10497`). *)
    | WrapClampToEdge    (* Clamp coordinates to `[0, 1]` (`33071`). *)
    | WrapMirroredRepeat (* Mirror texture on alternating tiles (`33648`). *)

  (* Texture magnification/minification filter mode. *)
  datatype filter_mode =
      FilterNearest              (* Nearest texel (`9728`). *)
    | FilterLinear               (* Bilinear interpolation (`9729`). *)
    | FilterNearestMipmapNearest (* Nearest mip, nearest texel (`9984`). *)
    | FilterLinearMipmapNearest  (* Nearest mip, bilinear texel (`9985`). *)
    | FilterNearestMipmapLinear  (* Linear mip blend, nearest texel (`9986`). *)
    | FilterLinearMipmapLinear   (* Trilinear mipmap filtering (`9987`). *)

  (* Texture sampling configuration. *)
  type sampler = {
    magFilter : filter_mode option,
    minFilter : filter_mode option,
    wrapS : wrap_mode,
    wrapT : wrap_mode
  }

  (* `KHR_texture_transform` 2D UV affine offset, rotation, and scale. *)
  type texture_transform = {
    offset : real * real,
    rotationRad : real,
    scale : real * real,
    texCoord : int option
  }

  (* Reference to an indexed texture slot with UV set index and optional scale/transform. *)
  type texture_info = {
    textureIndex : int,
    texCoord : int,
    scale : real,
    transform : texture_transform option
  }

  (* Metadata for an image slot referenced by textures (actual image pixels live in `lib/mesh/io` or `lib/mesh/draw`). *)
  type image_slot = {
    name : string option,
    uri : string option,
    mimeType : string option
  }

  (* Logical texture pairing an `image_slot` index with an optional `sampler` index. *)
  type texture_slot = {
    name : string option,
    imageIndex : int,
    samplerIndex : int option
  }

  (* Alpha compositing mode for PBR materials. *)
  datatype alpha_mode =
      AlphaOpaque       (* Ignore alpha channel; treat surface as fully opaque. *)
    | AlphaMask of real (* Discard fragments with `alpha < cutoff` (default `0.5`). *)
    | AlphaBlend        (* Porter-Duff source-over alpha blending. *)

  (* Complete glTF 2.0 Metallic-Roughness PBR material plus Khronos material extensions. *)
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

  (* Scene camera descriptor matching glTF 2.0 cameras. *)
  datatype scene_camera =
      CameraPerspective of {
        name : string option,
        fovYRad : real,
        aspect : real option,
        zNear : real,
        zFar : real option
      } (* Perspective pinhole camera. *)
    | CameraOrthographic of {
        name : string option,
        xMag : real,
        yMag : real,
        zNear : real,
        zFar : real
      } (* Parallel orthographic camera. *)

  (* `KHR_lights_punctual` light source definition. *)
  datatype punctual_light =
      LightDirectional of {name : string option, color : rgb, intensity : real} (* Infinite directional sun light along local `-Z`. *)
    | LightPoint of {name : string option, color : rgb, intensity : real, range : real option} (* Omnidirectional point light. *)
    | LightSpot of {
        name : string option,
        color : rgb,
        intensity : real,
        range : real option,
        innerConeRad : real,
        outerConeRad : real
      } (* Conical spot light along local `-Z`. *)

  (* Local node transform representation (TRS or explicit 4x4 matrix). *)
  datatype node_transform =
      TransformTrs of {translation : Geom3d.vec3, rotation : Geom3d.quat, scale : Geom3d.vec3} (* Decomposed `T * R * S` transform. *)
    | TransformMatrix of Geom3d.mat4                                                           (* Explicit column-major 4x4 matrix. *)

  (* One node in the acyclic scene transform hierarchy. *)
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

  (* Skeletal skin binding joints to inverse-bind matrices. *)
  type skin = {
    name : string option,
    skeletonRoot : int option,
    joints : int vector,
    inverseBindMatrices : Geom3d.mat4 vector
  }

  (* Keyframe interpolation mode. *)
  datatype anim_interp =
      AnimStep        (* Piecewise-constant step interpolation. *)
    | AnimLinear      (* Linear interpolation (`quatSlerp` for rotations). *)
    | AnimCubicSpline (* Hermite cubic spline with in-tangent, value, and out-tangent triples. *)

  (* Animated node property target. *)
  datatype anim_path =
      AnimTranslation (* 3-component translation vector `(tx, ty, tz)`. *)
    | AnimRotation    (* 4-component unit quaternion `(x, y, z, w)` in glTF order. *)
    | AnimScale       (* 3-component non-uniform scale `(sx, sy, sz)`. *)
    | AnimWeights     (* Morph-target scalar weights vector. *)

  (* Single keyframe animation track driving one property of `targetNode`. *)
  type anim_channel = {
    targetNode : int,
    path : anim_path,
    interp : anim_interp,
    times : RealVector.vector,
    values : RealVector.vector
  }

  (* Named keyframe animation clip. *)
  type animation = {
    name : string option,
    channels : anim_channel vector
  }

  (* Complete validated 3D scene graph. *)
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

  (* Evaluated pose state at a given animation timestamp. *)
  type pose = {
    localTransforms : node_transform vector,
    worldTransforms : Geom3d.mat4 vector,
    morphWeights : real vector option vector
  }

  (* ---- Defaults, construction, and validation ---- *)

  (* Default neutral glTF 2.0 Metallic-Roughness PBR material (`baseColor = white`, `metallic = 0`, `roughness = 1`). *)
  val defaultMaterial : pbr_material

  (* Default linear repeat texture sampler. *)
  val defaultSampler : sampler

  (* Identity TRS node transform. *)
  val identityTransform : node_transform

  (* Empty 3D scene with zero nodes and zero meshes. *)
  val empty : scene

  (* `fromMesh m` wraps a single `Mesh.t` with `defaultMaterial` into a one-node scene. *)
  val fromMesh : Mesh.t -> scene

  (* `fromMeshWithMaterial (m, mat)` wraps `m` with `mat` into a one-node scene. *)
  val fromMeshWithMaterial : Mesh.t * pbr_material -> scene

  (* `nodeToMat4 xform` converts a `node_transform` to its equivalent `Geom3d.mat4`. *)
  val nodeToMat4 : node_transform -> Geom3d.mat4

  (* `validate limits sc` verifies index bounds, single-parent tree structure, acyclicity, and `maxSceneDepth`. *)
  val validate : MeshLimits.limits -> scene -> unit

  (* ---- Evaluation, skinning, and flattening ---- *)

  (* `restPose sc` computes local and world transforms of `sc` at bind/rest pose. *)
  val restPose : scene -> pose

  (* `evaluateAnimation {animIndex, timeSec, loop} sc` evaluates animation `animIndex` at `timeSec` and updates all world transforms. *)
  val evaluateAnimation : {
    animIndex : int,
    timeSec : real,
    loop : bool
  } -> scene -> pose

  (* `evaluateSkin {mesh, skin, pose, morphWeights}` applies morph targets and CPU linear-blend skinning returning a posed `Mesh.t`. *)
  val evaluateSkin : {
    mesh : Mesh.t,
    skin : skin option,
    pose : pose,
    morphWeights : real vector option
  } -> Mesh.t

  (* `flattenToMesh pose sc` bakes every visible instanced/skinned mesh node in `sc` into one world-space `Mesh.t`. *)
  val flattenToMesh : pose -> scene -> Mesh.t

  (* `bounds pose sc` returns the tight world-space `Geom3d.bbox3` across all positioned mesh nodes in `sc`. *)
  val bounds : pose -> scene -> Geom3d.bbox3

  (* `toGeom3dCamera {camera, worldTransform, aspectFallback}` converts a scene camera node into a `Geom3d.camera`. *)
  val toGeom3dCamera : {
    camera : scene_camera,
    worldTransform : Geom3d.mat4,
    aspectFallback : real
  } -> Geom3d.camera
end
