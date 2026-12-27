(* Image-free glTF 2.0-complete 3D scene graph, Metallic-Roughness PBR and
   Khronos extension material descriptors, cameras, punctual lights, skeletal
   skins with CPU linear-blend skinning, and keyframe animations. *)

(* Implements: MESH_SCENE *)
structure MeshScene :> MESH_SCENE =
struct
  type rgba = real * real * real * real
  type rgb = real * real * real

  datatype wrap_mode =
      WrapRepeat
    | WrapClampToEdge
    | WrapMirroredRepeat

  datatype filter_mode =
      FilterNearest
    | FilterLinear
    | FilterNearestMipmapNearest
    | FilterLinearMipmapNearest
    | FilterNearestMipmapLinear
    | FilterLinearMipmapLinear

  type sampler = {
    magFilter : filter_mode option,
    minFilter : filter_mode option,
    wrapS : wrap_mode,
    wrapT : wrap_mode
  }

  type texture_transform = {
    offset : real * real,
    rotationRad : real,
    scale : real * real,
    texCoord : int option
  }

  type texture_info = {
    textureIndex : int,
    texCoord : int,
    scale : real,
    transform : texture_transform option
  }

  type image_slot = {
    name : string option,
    uri : string option,
    mimeType : string option
  }

  type texture_slot = {
    name : string option,
    imageIndex : int,
    samplerIndex : int option
  }

  datatype alpha_mode =
      AlphaOpaque
    | AlphaMask of real
    | AlphaBlend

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

  datatype node_transform =
      TransformTrs of {translation : Geom3d.vec3, rotation : Geom3d.quat, scale : Geom3d.vec3}
    | TransformMatrix of Geom3d.mat4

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

  type skin = {
    name : string option,
    skeletonRoot : int option,
    joints : int vector,
    inverseBindMatrices : Geom3d.mat4 vector
  }

  datatype anim_interp =
      AnimStep
    | AnimLinear
    | AnimCubicSpline

  datatype anim_path =
      AnimTranslation
    | AnimRotation
    | AnimScale
    | AnimWeights

  type anim_channel = {
    targetNode : int,
    path : anim_path,
    interp : anim_interp,
    times : RealVector.vector,
    values : RealVector.vector
  }

  type animation = {
    name : string option,
    channels : anim_channel vector
  }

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

  type pose = {
    localTransforms : node_transform vector,
    worldTransforms : Geom3d.mat4 vector,
    morphWeights : real vector option vector
  }

  (* ---- Defaults and construction ---- *)

  val defaultMaterial : pbr_material = {
    name = NONE,
    baseColorFactor = (1.0, 1.0, 1.0, 1.0),
    baseColorTexture = NONE,
    metallicFactor = 0.0,
    roughnessFactor = 1.0,
    metallicRoughnessTexture = NONE,
    normalTexture = NONE,
    occlusionTexture = NONE,
    emissiveFactor = (0.0, 0.0, 0.0),
    emissiveStrength = 1.0,
    emissiveTexture = NONE,
    alphaMode = AlphaOpaque,
    doubleSided = false,
    unlit = false,
    ior = 1.5,
    specularFactor = 1.0,
    specularColorFactor = (1.0, 1.0, 1.0),
    transmissionFactor = 0.0,
    clearcoatFactor = 0.0,
    clearcoatRoughnessFactor = 0.0,
    sheenColorFactor = (0.0, 0.0, 0.0),
    sheenRoughnessFactor = 0.0
  }

  val defaultSampler : sampler = {
    magFilter = SOME FilterLinear,
    minFilter = SOME FilterLinear,
    wrapS = WrapRepeat,
    wrapT = WrapRepeat
  }

  val identityTransform : node_transform =
    TransformTrs {
      translation = Geom3d.zeroVec3,
      rotation = Geom3d.quatIdentity,
      scale = Geom3d.vec3 (1.0, 1.0, 1.0)
    }

  val empty : scene = {
    name = NONE,
    meshes = Vector.fromList [],
    materials = Vector.fromList [],
    images = Vector.fromList [],
    textures = Vector.fromList [],
    samplers = Vector.fromList [],
    cameras = Vector.fromList [],
    lights = Vector.fromList [],
    nodes = Vector.fromList [],
    roots = Vector.fromList [],
    skins = Vector.fromList [],
    animations = Vector.fromList []
  }

  fun fromMeshWithMaterial (m : Mesh.t, mat : pbr_material) : scene =
    let
      val node : scene_node = {
        name = Mesh.name m,
        transform = identityTransform,
        children = Vector.fromList [],
        meshIndex = SOME 0,
        skinIndex = NONE,
        cameraIndex = NONE,
        lightIndex = NONE,
        morphWeights = NONE,
        instanceTransforms = NONE
      }
    in
      {
        name = Mesh.name m,
        meshes = Vector.fromList [m],
        materials = Vector.fromList [mat],
        images = Vector.fromList [],
        textures = Vector.fromList [],
        samplers = Vector.fromList [],
        cameras = Vector.fromList [],
        lights = Vector.fromList [],
        nodes = Vector.fromList [node],
        roots = Vector.fromList [0],
        skins = Vector.fromList [],
        animations = Vector.fromList []
      }
    end

  fun fromMesh (m : Mesh.t) : scene =
    fromMeshWithMaterial (m, defaultMaterial)

  fun nodeToMat4 (TransformTrs trs) : Geom3d.mat4 = Geom3d.mat4Compose trs
    | nodeToMat4 (TransformMatrix m) = m

  (* ---- Internal validation helpers ---- *)

  fun checkFinite (code, what, x : real) =
    if Real.isFinite x then ()
    else MeshError.fail (MeshError.Degenerate, code, what ^ " is non-finite")

  fun checkFiniteVec3 (code, what, {dx, dy, dz} : Geom3d.vec3) =
    if Real.isFinite dx andalso Real.isFinite dy andalso Real.isFinite dz then ()
    else MeshError.fail (MeshError.Degenerate, code, what ^ " contains non-finite component")

  fun checkFiniteQuat (code, what, {w, x, y, z} : Geom3d.quat) =
    if Real.isFinite w andalso Real.isFinite x andalso Real.isFinite y andalso Real.isFinite z then ()
    else MeshError.fail (MeshError.Degenerate, code, what ^ " contains non-finite component")

  fun checkFiniteMat4 (code, what, m : Geom3d.mat4) =
    let
      val cols = Geom3d.toCols4 m
      fun lp i =
        if i >= 16 then ()
        else if Real.isFinite (Vector.sub (cols, i)) then lp (i + 1)
        else MeshError.fail (MeshError.Degenerate, code, what ^ " contains non-finite matrix entry")
    in
      lp 0
    end

  fun checkIndex (code, what, idx : int, bound : int) =
    if idx >= 0 andalso idx < bound then ()
    else
      MeshError.fail (MeshError.InvalidIndex, code,
        what ^ " index " ^ Int.toString idx ^ " out of bounds [0, " ^ Int.toString bound ^ ")")

  fun checkOptIndex (code, what, opt : int option, bound : int) =
    case opt of
      NONE => ()
    | SOME idx => checkIndex (code, what, idx, bound)

  fun checkFiniteNodeTransform (what, xform : node_transform) =
    case xform of
      TransformTrs {translation, rotation, scale} =>
        (checkFiniteVec3 ("SCENE_NONFINITE_TRANS", what ^ ".translation", translation);
         checkFiniteQuat ("SCENE_NONFINITE_ROT", what ^ ".rotation", rotation);
         checkFiniteVec3 ("SCENE_NONFINITE_SCALE", what ^ ".scale", scale))
    | TransformMatrix m =>
        checkFiniteMat4 ("SCENE_NONFINITE_MAT", what ^ ".matrix", m)

  fun checkTexInfo (nTextures : int, label : string, opt : texture_info option) =
    case opt of
      NONE => ()
    | SOME ti =>
        (checkIndex ("SCENE_TEXTURE_OOB", label ^ ".textureIndex", #textureIndex ti, nTextures);
         if #texCoord ti < 0 then
           MeshError.fail (MeshError.InvalidIndex, "SCENE_TEXCOORD_NEG",
             label ^ ".texCoord is negative")
         else ();
         checkFinite ("SCENE_TEX_SCALE", label ^ ".scale", #scale ti);
         case #transform ti of
           NONE => ()
         | SOME xf =>
             let
               val (ox, oy) = #offset xf
               val (sx, sy) = #scale xf
             in
               checkFinite ("SCENE_TEX_XFORM", label ^ ".offset.x", ox);
               checkFinite ("SCENE_TEX_XFORM", label ^ ".offset.y", oy);
               checkFinite ("SCENE_TEX_XFORM", label ^ ".rotationRad", #rotationRad xf);
               checkFinite ("SCENE_TEX_XFORM", label ^ ".scale.x", sx);
               checkFinite ("SCENE_TEX_XFORM", label ^ ".scale.y", sy);
               case #texCoord xf of
                 NONE => ()
               | SOME tc =>
                   if tc < 0 then
                     MeshError.fail (MeshError.InvalidIndex, "SCENE_TEXCOORD_NEG",
                       label ^ ".transform.texCoord is negative")
                   else ()
             end)

  fun validate (limits : MeshLimits.limits) (sc : scene) : unit =
    let
      val () = MeshLimits.validate limits
      val nMeshes = Vector.length (#meshes sc)
      val nMats = Vector.length (#materials sc)
      val nImages = Vector.length (#images sc)
      val nTextures = Vector.length (#textures sc)
      val nSamplers = Vector.length (#samplers sc)
      val nCameras = Vector.length (#cameras sc)
      val nLights = Vector.length (#lights sc)
      val nNodes = Vector.length (#nodes sc)
      val nSkins = Vector.length (#skins sc)
      val nAnims = Vector.length (#animations sc)
      val () =
        if nNodes > #maxSceneNodes limits then
          MeshError.fail (MeshError.LimitExceeded, "LIMIT_SCENE_NODES",
            "scene node count (" ^ Int.toString nNodes ^ ") exceeds limit ("
            ^ Int.toString (#maxSceneNodes limits) ^ ")")
        else ()
      val () =
        Vector.appi (fn (i, tex) =>
          (checkIndex ("SCENE_IMAGE_OOB", "texture[" ^ Int.toString i ^ "].imageIndex",
             #imageIndex tex, nImages);
           checkOptIndex ("SCENE_SAMPLER_OOB", "texture[" ^ Int.toString i ^ "].samplerIndex",
             #samplerIndex tex, nSamplers)))
          (#textures sc)
      val () =
        Vector.appi (fn (i, mat) =>
          let
            val pfx = "material[" ^ Int.toString i ^ "]"
            val (r, g, b, a) = #baseColorFactor mat
            val (er, eg, eb) = #emissiveFactor mat
            val (sr, sg, sb) = #specularColorFactor mat
            val (shr, shg, shb) = #sheenColorFactor mat
          in
            checkFinite ("SCENE_MAT_FINITE", pfx ^ ".baseColor.r", r);
            checkFinite ("SCENE_MAT_FINITE", pfx ^ ".baseColor.g", g);
            checkFinite ("SCENE_MAT_FINITE", pfx ^ ".baseColor.b", b);
            checkFinite ("SCENE_MAT_FINITE", pfx ^ ".baseColor.a", a);
            checkFinite ("SCENE_MAT_FINITE", pfx ^ ".metallicFactor", #metallicFactor mat);
            checkFinite ("SCENE_MAT_FINITE", pfx ^ ".roughnessFactor", #roughnessFactor mat);
            checkFinite ("SCENE_MAT_FINITE", pfx ^ ".emissive.r", er);
            checkFinite ("SCENE_MAT_FINITE", pfx ^ ".emissive.g", eg);
            checkFinite ("SCENE_MAT_FINITE", pfx ^ ".emissive.b", eb);
            checkFinite ("SCENE_MAT_FINITE", pfx ^ ".emissiveStrength", #emissiveStrength mat);
            checkFinite ("SCENE_MAT_FINITE", pfx ^ ".ior", #ior mat);
            checkFinite ("SCENE_MAT_FINITE", pfx ^ ".specularFactor", #specularFactor mat);
            checkFinite ("SCENE_MAT_FINITE", pfx ^ ".specularColor.r", sr);
            checkFinite ("SCENE_MAT_FINITE", pfx ^ ".specularColor.g", sg);
            checkFinite ("SCENE_MAT_FINITE", pfx ^ ".specularColor.b", sb);
            checkFinite ("SCENE_MAT_FINITE", pfx ^ ".transmissionFactor", #transmissionFactor mat);
            checkFinite ("SCENE_MAT_FINITE", pfx ^ ".clearcoatFactor", #clearcoatFactor mat);
            checkFinite ("SCENE_MAT_FINITE", pfx ^ ".clearcoatRoughnessFactor", #clearcoatRoughnessFactor mat);
            checkFinite ("SCENE_MAT_FINITE", pfx ^ ".sheenColor.r", shr);
            checkFinite ("SCENE_MAT_FINITE", pfx ^ ".sheenColor.g", shg);
            checkFinite ("SCENE_MAT_FINITE", pfx ^ ".sheenColor.b", shb);
            checkFinite ("SCENE_MAT_FINITE", pfx ^ ".sheenRoughnessFactor", #sheenRoughnessFactor mat);
            (case #alphaMode mat of
               AlphaMask c => checkFinite ("SCENE_MAT_FINITE", pfx ^ ".alphaCutoff", c)
             | _ => ());
            checkTexInfo (nTextures, pfx ^ ".baseColorTexture", #baseColorTexture mat);
            checkTexInfo (nTextures, pfx ^ ".metallicRoughnessTexture", #metallicRoughnessTexture mat);
            checkTexInfo (nTextures, pfx ^ ".normalTexture", #normalTexture mat);
            checkTexInfo (nTextures, pfx ^ ".occlusionTexture", #occlusionTexture mat);
            checkTexInfo (nTextures, pfx ^ ".emissiveTexture", #emissiveTexture mat)
          end)
          (#materials sc)
      val () =
        Vector.appi (fn (i, m) =>
          case Mesh.materialIds m of
            NONE => ()
          | SOME mids =>
              Vector.app (fn mid =>
                if mid < 0 orelse (nMats > 0 andalso mid >= nMats) then
                  MeshError.fail (MeshError.InvalidIndex, "SCENE_MATID_OOB",
                    "mesh[" ^ Int.toString i ^ "] materialId " ^ Int.toString mid ^ " out of bounds")
                else ()) mids)
          (#meshes sc)
      val () =
        Vector.appi (fn (i, cam) =>
          let val pfx = "camera[" ^ Int.toString i ^ "]"
          in
            case cam of
              CameraPerspective {fovYRad, aspect, zNear, zFar, ...} =>
                (checkFinite ("SCENE_CAM_FINITE", pfx ^ ".fovYRad", fovYRad);
                 checkFinite ("SCENE_CAM_FINITE", pfx ^ ".zNear", zNear);
                 Option.app (fn a => checkFinite ("SCENE_CAM_FINITE", pfx ^ ".aspect", a)) aspect;
                 Option.app (fn f => checkFinite ("SCENE_CAM_FINITE", pfx ^ ".zFar", f)) zFar)
            | CameraOrthographic {xMag, yMag, zNear, zFar, ...} =>
                (checkFinite ("SCENE_CAM_FINITE", pfx ^ ".xMag", xMag);
                 checkFinite ("SCENE_CAM_FINITE", pfx ^ ".yMag", yMag);
                 checkFinite ("SCENE_CAM_FINITE", pfx ^ ".zNear", zNear);
                 checkFinite ("SCENE_CAM_FINITE", pfx ^ ".zFar", zFar))
          end)
          (#cameras sc)
      val () =
        Vector.appi (fn (i, lgt) =>
          let val pfx = "light[" ^ Int.toString i ^ "]"
          in
            case lgt of
              LightDirectional {color = (r, g, b), intensity, ...} =>
                (checkFinite ("SCENE_LGT_FINITE", pfx ^ ".r", r);
                 checkFinite ("SCENE_LGT_FINITE", pfx ^ ".g", g);
                 checkFinite ("SCENE_LGT_FINITE", pfx ^ ".b", b);
                 checkFinite ("SCENE_LGT_FINITE", pfx ^ ".intensity", intensity))
            | LightPoint {color = (r, g, b), intensity, range, ...} =>
                (checkFinite ("SCENE_LGT_FINITE", pfx ^ ".r", r);
                 checkFinite ("SCENE_LGT_FINITE", pfx ^ ".g", g);
                 checkFinite ("SCENE_LGT_FINITE", pfx ^ ".b", b);
                 checkFinite ("SCENE_LGT_FINITE", pfx ^ ".intensity", intensity);
                 Option.app (fn rg => checkFinite ("SCENE_LGT_FINITE", pfx ^ ".range", rg)) range)
            | LightSpot {color = (r, g, b), intensity, range, innerConeRad, outerConeRad, ...} =>
                (checkFinite ("SCENE_LGT_FINITE", pfx ^ ".r", r);
                 checkFinite ("SCENE_LGT_FINITE", pfx ^ ".g", g);
                 checkFinite ("SCENE_LGT_FINITE", pfx ^ ".b", b);
                 checkFinite ("SCENE_LGT_FINITE", pfx ^ ".intensity", intensity);
                 checkFinite ("SCENE_LGT_FINITE", pfx ^ ".innerConeRad", innerConeRad);
                 checkFinite ("SCENE_LGT_FINITE", pfx ^ ".outerConeRad", outerConeRad);
                 Option.app (fn rg => checkFinite ("SCENE_LGT_FINITE", pfx ^ ".range", rg)) range)
          end)
          (#lights sc)
      val () =
        Vector.appi (fn (i, sk) =>
          let
            val pfx = "skin[" ^ Int.toString i ^ "]"
            val nJ = Vector.length (#joints sk)
            val nIbm = Vector.length (#inverseBindMatrices sk)
          in
            checkOptIndex ("SCENE_SKIN_ROOT_OOB", pfx ^ ".skeletonRoot", #skeletonRoot sk, nNodes);
            Vector.app (fn j =>
              checkIndex ("SCENE_SKIN_JOINT_OOB", pfx ^ ".joint", j, nNodes))
              (#joints sk);
            if nIbm <> 0 andalso nIbm <> nJ then
              MeshError.fail (MeshError.InvalidAttribute, "SCENE_SKIN_IBM_LEN",
                pfx ^ ".inverseBindMatrices length (" ^ Int.toString nIbm
                ^ ") does not match joints length (" ^ Int.toString nJ ^ ")")
            else ();
            Vector.app (fn m => checkFiniteMat4 ("SCENE_SKIN_IBM_FINITE", pfx ^ ".ibm", m))
              (#inverseBindMatrices sk)
          end)
          (#skins sc)
      val isRoot = Array.array (nNodes, false)
      val parentCount = Array.array (nNodes, 0)
      val () =
        Vector.app (fn r =>
          (checkIndex ("SCENE_ROOT_OOB", "roots", r, nNodes);
           if Array.sub (isRoot, r) then
             MeshError.fail (MeshError.Topology, "SCENE_DUPLICATE_ROOT",
               "root node " ^ Int.toString r ^ " appears multiple times")
           else Array.update (isRoot, r, true)))
          (#roots sc)
      val () =
        Vector.appi (fn (i, node) =>
          let val pfx = "node[" ^ Int.toString i ^ "]"
          in
            checkFiniteNodeTransform (pfx, #transform node);
            checkOptIndex ("SCENE_MESH_OOB", pfx ^ ".meshIndex", #meshIndex node, nMeshes);
            checkOptIndex ("SCENE_SKIN_OOB", pfx ^ ".skinIndex", #skinIndex node, nSkins);
            checkOptIndex ("SCENE_CAMERA_OOB", pfx ^ ".cameraIndex", #cameraIndex node, nCameras);
            checkOptIndex ("SCENE_LIGHT_OOB", pfx ^ ".lightIndex", #lightIndex node, nLights);
            (case #morphWeights node of
               NONE => ()
             | SOME ws =>
                 Vector.app (fn w => checkFinite ("SCENE_MORPH_FINITE", pfx ^ ".morphWeights", w)) ws);
            (case #instanceTransforms node of
               NONE => ()
             | SOME xs =>
                 Vector.app (fn m => checkFiniteMat4 ("SCENE_INST_FINITE", pfx ^ ".instanceTransform", m)) xs);
            Vector.app (fn c =>
              (checkIndex ("SCENE_CHILD_OOB", pfx ^ ".child", c, nNodes);
               if Array.sub (isRoot, c) then
                 MeshError.fail (MeshError.Topology, "SCENE_ROOT_HAS_PARENT",
                   "root node " ^ Int.toString c ^ " is also referenced as child of node " ^ Int.toString i)
               else
                 let val pc = Array.sub (parentCount, c) + 1
                 in
                   if pc > 1 then
                     MeshError.fail (MeshError.Topology, "SCENE_MULTI_PARENT",
                       "node " ^ Int.toString c ^ " has multiple parents")
                   else Array.update (parentCount, c, pc)
                 end))
              (#children node)
          end)
          (#nodes sc)
      (* Iterative 3-color DFS across all roots and any unvisited nodes to catch cycles and depth overflow. *)
      val color = Array.array (nNodes, 0)
      fun dfsIter (startNode : int) : unit =
        let
          fun pushNode (u : int, depth : int, stack) =
            (MeshLimits.checkSceneDepth (limits, depth);
             Array.update (color, u, 1);
             (u, depth, 0) :: stack)
          fun loop [] = ()
            | loop ((u, depth, k) :: rest) =
                let
                  val children = #children (Vector.sub (#nodes sc, u))
                in
                  if k >= Vector.length children then
                    (Array.update (color, u, 2); loop rest)
                  else
                    let
                      val c = Vector.sub (children, k)
                      val st = Array.sub (color, c)
                    in
                      if st = 1 then
                        MeshError.fail (MeshError.Topology, "SCENE_CYCLE",
                          "cycle detected in scene node hierarchy involving node " ^ Int.toString c)
                      else if st = 0 then
                        loop (pushNode (c, depth + 1, (u, depth, k + 1) :: rest))
                      else
                        loop ((u, depth, k + 1) :: rest)
                    end
                end
        in
          loop (pushNode (startNode, 0, []))
        end
      val () = Vector.app (fn r => if Array.sub (color, r) = 0 then dfsIter r else ()) (#roots sc)
      val () =
        let
          fun scan u =
            if u >= nNodes then ()
            else (if Array.sub (color, u) = 0 then dfsIter u else (); scan (u + 1))
        in
          scan 0
        end
      val () =
        Vector.appi (fn (ai, anim) =>
          Vector.appi (fn (ci, ch) =>
            let
              val pfx = "animation[" ^ Int.toString ai ^ "].channel[" ^ Int.toString ci ^ "]"
              val times = #times ch
              val values = #values ch
              val nT = RealVector.length times
              val nV = RealVector.length values
              fun checkTimes k =
                if k >= nT then ()
                else
                  let val tk = RealVector.sub (times, k)
                  in
                    checkFinite ("SCENE_ANIM_TIME", pfx ^ ".times", tk);
                    if k > 0 andalso tk < RealVector.sub (times, k - 1) then
                      MeshError.fail (MeshError.Format, "SCENE_ANIM_TIME_ORDER",
                        pfx ^ ".times is not monotonically non-decreasing")
                    else checkTimes (k + 1)
                  end
              fun checkValues k =
                if k >= nV then ()
                else
                  (checkFinite ("SCENE_ANIM_VAL", pfx ^ ".values", RealVector.sub (values, k));
                   checkValues (k + 1))
              val mult = case #interp ch of AnimCubicSpline => 3 | _ => 1
            in
              checkIndex ("SCENE_ANIM_NODE_OOB", pfx ^ ".targetNode", #targetNode ch, nNodes);
              checkTimes 0;
              checkValues 0;
              if nT > 0 then
                case #path ch of
                  AnimTranslation =>
                    if nV <> nT * mult * 3 then
                      MeshError.fail (MeshError.InvalidAttribute, "SCENE_ANIM_LEN",
                        pfx ^ ".values length mismatch for translation")
                    else ()
                | AnimScale =>
                    if nV <> nT * mult * 3 then
                      MeshError.fail (MeshError.InvalidAttribute, "SCENE_ANIM_LEN",
                        pfx ^ ".values length mismatch for scale")
                    else ()
                | AnimRotation =>
                    if nV <> nT * mult * 4 then
                      MeshError.fail (MeshError.InvalidAttribute, "SCENE_ANIM_LEN",
                        pfx ^ ".values length mismatch for rotation")
                    else ()
                | AnimWeights =>
                    let val stride = nT * mult
                    in
                      if nV < stride orelse nV mod stride <> 0 then
                        MeshError.fail (MeshError.InvalidAttribute, "SCENE_ANIM_LEN",
                          pfx ^ ".values length mismatch for morph weights")
                      else ()
                    end
              else ()
            end)
            (#channels anim))
          (#animations sc)
      val _ = nAnims
    in
      ()
    end

  (* ---- Pose & world transform propagation ---- *)

  fun computeWorldTransforms (sc : scene, localTransforms : node_transform vector) : Geom3d.mat4 vector =
    let
      val nNodes = Vector.length (#nodes sc)
      val worldArr = Array.array (nNodes, Geom3d.identity4)
      val visited = Array.array (nNodes, false)
      fun visitIter (startNode : int) : unit =
        let
          fun loop [] = ()
            | loop ((u, parentWorld) :: rest) =
                if u < 0 orelse u >= nNodes orelse Array.sub (visited, u) then
                  loop rest
                else
                  let
                    val () = Array.update (visited, u, true)
                    val localMat = nodeToMat4 (Vector.sub (localTransforms, u))
                    val worldMat = Geom3d.mul4 (parentWorld, localMat)
                    val () = Array.update (worldArr, u, worldMat)
                    val children = #children (Vector.sub (#nodes sc, u))
                    fun pushRev (k, st) =
                      if k < 0 then st
                      else pushRev (k - 1, (Vector.sub (children, k), worldMat) :: st)
                  in
                    loop (pushRev (Vector.length children - 1, rest))
                  end
        in
          loop [(startNode, Geom3d.identity4)]
        end
      val () = Vector.app visitIter (#roots sc)
      val () =
        let
          fun scan u =
            if u >= nNodes then ()
            else
              (if not (Array.sub (visited, u)) then visitIter u else ();
               scan (u + 1))
        in
          scan 0
        end
    in
      Array.vector worldArr
    end

  fun restPose (sc : scene) : pose =
    let
      val locals = Vector.map #transform (#nodes sc)
      val morphs = Vector.map #morphWeights (#nodes sc)
      val worlds = computeWorldTransforms (sc, locals)
    in
      {
        localTransforms = locals,
        worldTransforms = worlds,
        morphWeights = morphs
      }
    end

  (* ---- Keyframe animation sampling ---- *)

  fun findInterval (times : RealVector.vector, t : real) : int * real =
    let
      val n = RealVector.length times
      fun bsearch (lo, hi) =
        if lo + 1 >= hi then lo
        else
          let val mid = lo + (hi - lo) div 2
          in
            if RealVector.sub (times, mid) <= t then bsearch (mid, hi)
            else bsearch (lo, mid)
          end
      val k = bsearch (0, n - 1)
      val t0 = RealVector.sub (times, k)
      val t1 = RealVector.sub (times, k + 1)
      val dt = t1 - t0
    in
      (k, dt)
    end

  fun wrapAnimTime (timeSec : real, tFirst : real, tLast : real, loop : bool) : real =
    if not loop then
      if timeSec <= tFirst then tFirst
      else if timeSec >= tLast then tLast
      else timeSec
    else
      let
        val dur = tLast - tFirst
      in
        if dur <= 0.0 orelse not (Real.isFinite dur) then tFirst
        else
          let
            val offset = Real.rem (timeSec - tFirst, dur)
            val w0 = if offset < 0.0 then offset + dur else offset
            val w = tFirst + w0
          in
            if not (Real.isFinite w) orelse w < tFirst then tFirst
            else if w > tLast then tLast
            else w
          end
      end

  fun sampleRealChannel (interp : anim_interp,
                         times : RealVector.vector,
                         values : RealVector.vector,
                         dims : int,
                         timeSec : real,
                         loop : bool) : RealVector.vector option =
    let
      val nT = RealVector.length times
      val nV = RealVector.length values
      val mult = case interp of AnimCubicSpline => 3 | _ => 1
    in
      if nT = 0 orelse dims <= 0 orelse nV < nT * mult * dims then NONE
      else
        let
          val tFirst = RealVector.sub (times, 0)
          val tLast = RealVector.sub (times, nT - 1)
          fun exactKeyframe k =
            let
              val base =
                case interp of
                  AnimCubicSpline => k * 3 * dims + dims
                | _ => k * dims
            in
              RealVector.tabulate (dims, fn c => RealVector.sub (values, base + c))
            end
        in
          if nT = 1 orelse tLast <= tFirst then SOME (exactKeyframe 0)
          else
            let
              val tEff = wrapAnimTime (timeSec, tFirst, tLast, loop)
            in
              if tEff <= tFirst then SOME (exactKeyframe 0)
              else if tEff >= tLast then SOME (exactKeyframe (nT - 1))
              else
                let
                  val (k, dt) = findInterval (times, tEff)
                in
                  if dt <= 0.0 then SOME (exactKeyframe k)
                  else
                    let
                      val s = (tEff - RealVector.sub (times, k)) / dt
                    in
                      case interp of
                        AnimStep => SOME (exactKeyframe k)
                      | AnimLinear =>
                          let
                            val b0 = k * dims
                            val b1 = (k + 1) * dims
                            val om = 1.0 - s
                          in
                            SOME (RealVector.tabulate (dims, fn c =>
                              om * RealVector.sub (values, b0 + c)
                              + s * RealVector.sub (values, b1 + c)))
                          end
                      | AnimCubicSpline =>
                          let
                            val b0 = k * 3 * dims
                            val b1 = (k + 1) * 3 * dims
                            val v0Off = b0 + dims
                            val out0Off = b0 + 2 * dims
                            val in1Off = b1
                            val v1Off = b1 + dims
                            val s2 = s * s
                            val s3 = s2 * s
                            val h00 = 2.0 * s3 - 3.0 * s2 + 1.0
                            val h10 = s3 - 2.0 * s2 + s
                            val h01 = ~2.0 * s3 + 3.0 * s2
                            val h11 = s3 - s2
                          in
                            SOME (RealVector.tabulate (dims, fn c =>
                              h00 * RealVector.sub (values, v0Off + c)
                              + h10 * dt * RealVector.sub (values, out0Off + c)
                              + h01 * RealVector.sub (values, v1Off + c)
                              + h11 * dt * RealVector.sub (values, in1Off + c)))
                          end
                    end
                end
            end
        end
    end

  fun sampleRotationChannel (interp : anim_interp,
                             times : RealVector.vector,
                             values : RealVector.vector,
                             timeSec : real,
                             loop : bool) : Geom3d.quat option =
    let
      val nT = RealVector.length times
      val nV = RealVector.length values
      val mult = case interp of AnimCubicSpline => 3 | _ => 1
      fun readQuat base =
        Geom3d.quatNormalize {
          x = RealVector.sub (values, base),
          y = RealVector.sub (values, base + 1),
          z = RealVector.sub (values, base + 2),
          w = RealVector.sub (values, base + 3)
        }
    in
      if nT = 0 orelse nV < nT * mult * 4 then NONE
      else
        case interp of
          AnimLinear =>
            let
              val tFirst = RealVector.sub (times, 0)
              val tLast = RealVector.sub (times, nT - 1)
            in
              if nT = 1 orelse tLast <= tFirst then SOME (readQuat 0)
              else
                let
                  val tEff = wrapAnimTime (timeSec, tFirst, tLast, loop)
                in
                  if tEff <= tFirst then SOME (readQuat 0)
                  else if tEff >= tLast then SOME (readQuat ((nT - 1) * 4))
                  else
                    let
                      val (k, dt) = findInterval (times, tEff)
                    in
                      if dt <= 0.0 then SOME (readQuat (k * 4))
                      else
                        let
                          val s = (tEff - RealVector.sub (times, k)) / dt
                          val q0 = readQuat (k * 4)
                          val q1 = readQuat ((k + 1) * 4)
                        in
                          SOME (Geom3d.quatSlerp (q0, q1, s))
                        end
                    end
                end
            end
        | _ =>
            (case sampleRealChannel (interp, times, values, 4, timeSec, loop) of
               NONE => NONE
             | SOME rv =>
                 SOME (Geom3d.quatNormalize {
                   x = RealVector.sub (rv, 0),
                   y = RealVector.sub (rv, 1),
                   z = RealVector.sub (rv, 2),
                   w = RealVector.sub (rv, 3)
                 }))
    end

  fun toTrs (TransformTrs trs) = trs
    | toTrs (TransformMatrix m) =
        case Geom3d.mat4Decompose m of
          SOME trs => trs
        | NONE => {
            translation = Geom3d.zeroVec3,
            rotation = Geom3d.quatIdentity,
            scale = Geom3d.vec3 (1.0, 1.0, 1.0)
          }

  fun evaluateAnimation {animIndex, timeSec, loop} (sc : scene) : pose =
    let
      val () = checkFinite ("SCENE_ANIM_NONFINITE_TIME", "timeSec", timeSec)
      val nAnims = Vector.length (#animations sc)
      val () = checkIndex ("SCENE_ANIM_OOB", "animation", animIndex, nAnims)
      val nNodes = Vector.length (#nodes sc)
      val localArr = Array.tabulate (nNodes, fn i => #transform (Vector.sub (#nodes sc, i)))
      val morphArr = Array.tabulate (nNodes, fn i => #morphWeights (Vector.sub (#nodes sc, i)))
      val anim = Vector.sub (#animations sc, animIndex)
      val () =
        Vector.app (fn ch =>
          let
            val u = #targetNode ch
          in
            checkIndex ("SCENE_ANIM_NODE_OOB", "animation channel targetNode", u, nNodes);
            case #path ch of
              AnimTranslation =>
                (case sampleRealChannel (#interp ch, #times ch, #values ch, 3, timeSec, loop) of
                   NONE => ()
                 | SOME rv =>
                     let val {rotation, scale, ...} = toTrs (Array.sub (localArr, u))
                     in
                       Array.update (localArr, u, TransformTrs {
                         translation = Geom3d.vec3 (RealVector.sub (rv, 0), RealVector.sub (rv, 1), RealVector.sub (rv, 2)),
                         rotation = rotation,
                         scale = scale
                       })
                     end)
            | AnimScale =>
                (case sampleRealChannel (#interp ch, #times ch, #values ch, 3, timeSec, loop) of
                   NONE => ()
                 | SOME rv =>
                     let val {translation, rotation, ...} = toTrs (Array.sub (localArr, u))
                     in
                       Array.update (localArr, u, TransformTrs {
                         translation = translation,
                         rotation = rotation,
                         scale = Geom3d.vec3 (RealVector.sub (rv, 0), RealVector.sub (rv, 1), RealVector.sub (rv, 2))
                       })
                     end)
            | AnimRotation =>
                (case sampleRotationChannel (#interp ch, #times ch, #values ch, timeSec, loop) of
                   NONE => ()
                 | SOME q =>
                     let val {translation, scale, ...} = toTrs (Array.sub (localArr, u))
                     in
                       Array.update (localArr, u, TransformTrs {
                         translation = translation,
                         rotation = q,
                         scale = scale
                       })
                     end)
            | AnimWeights =>
                let
                  val nT = RealVector.length (#times ch)
                  val nV = RealVector.length (#values ch)
                  val mult = case #interp ch of AnimCubicSpline => 3 | _ => 1
                in
                  if nT > 0 andalso nV >= nT * mult then
                    let val dims = nV div (nT * mult)
                    in
                      case sampleRealChannel (#interp ch, #times ch, #values ch, dims, timeSec, loop) of
                        NONE => ()
                      | SOME rv =>
                          let val wVec = Vector.tabulate (dims, fn c => RealVector.sub (rv, c))
                          in Array.update (morphArr, u, SOME wVec) end
                    end
                  else ()
                end
          end)
          (#channels anim)
      val locals = Array.vector localArr
      val worlds = computeWorldTransforms (sc, locals)
    in
      {
        localTransforms = locals,
        worldTransforms = worlds,
        morphWeights = Array.vector morphArr
      }
    end

  (* ---- Morph target blending and CPU linear-blend skinning ---- *)

  fun evaluateSkin {mesh, skin, pose, morphWeights} : Mesh.t =
    let
      val raw = Mesh.toRaw mesh
      val vCount = Mesh.vertexCount mesh
    in
      if vCount = 0 then mesh
      else
        let
          val posArr = RealArray.tabulate (3 * vCount, fn i => RealVector.sub (#positions raw, i))
          val normArrOpt =
            Option.map (fn ns => RealArray.tabulate (3 * vCount, fn i => RealVector.sub (ns, i))) (#normals raw)
          val tangArrOpt =
            Option.map (fn ts => RealArray.tabulate (4 * vCount, fn i => RealVector.sub (ts, i))) (#tangents raw)
          val morphTargets = #morphTargets raw
          val morphApplied =
            case morphWeights of
              NONE => false
            | SOME mw =>
                let
                  val nM = Int.min (Vector.length mw, Vector.length morphTargets)
                  val anyNonZero = ref false
                  fun applyTarget k =
                    if k >= nM then ()
                    else
                      let
                        val w = Vector.sub (mw, k)
                      in
                        if not (Real.isFinite w) then
                          MeshError.fail (MeshError.Degenerate, "SCENE_MORPH_NONFINITE",
                            "morph weight is non-finite")
                        else if Real.== (w, 0.0) then ()
                        else
                          let
                            val () = anyNonZero := true
                            val mt = Vector.sub (morphTargets, k)
                            val dp = #positionDeltas mt
                            fun addPos i =
                              if i >= 3 * vCount then ()
                              else
                                (RealArray.update (posArr, i,
                                   RealArray.sub (posArr, i) + w * RealVector.sub (dp, i));
                                 addPos (i + 1))
                            val () = addPos 0
                            val () =
                              case (normArrOpt, #normalDeltas mt) of
                                (SOME nArr, SOME dn) =>
                                  let
                                    fun addN i =
                                      if i >= 3 * vCount then ()
                                      else
                                        (RealArray.update (nArr, i,
                                           RealArray.sub (nArr, i) + w * RealVector.sub (dn, i));
                                         addN (i + 1))
                                  in addN 0 end
                              | _ => ()
                            val () =
                              case (tangArrOpt, #tangentDeltas mt) of
                                (SOME tArr, SOME dt) =>
                                  let
                                    fun addT v =
                                      if v >= vCount then ()
                                      else
                                        (RealArray.update (tArr, 4 * v,
                                           RealArray.sub (tArr, 4 * v) + w * RealVector.sub (dt, 3 * v));
                                         RealArray.update (tArr, 4 * v + 1,
                                           RealArray.sub (tArr, 4 * v + 1) + w * RealVector.sub (dt, 3 * v + 1));
                                         RealArray.update (tArr, 4 * v + 2,
                                           RealArray.sub (tArr, 4 * v + 2) + w * RealVector.sub (dt, 3 * v + 2));
                                         addT (v + 1))
                                  in addT 0 end
                              | _ => ()
                          in
                            ()
                          end;
                        applyTarget (k + 1)
                      end
                in
                  applyTarget 0;
                  !anyNonZero
                end
          val () =
            if not morphApplied then ()
            else
              (case normArrOpt of
                 NONE => ()
               | SOME nArr =>
                   let
                     fun normV v =
                       if v >= vCount then ()
                       else
                         let
                           val n = Geom3d.normalize3 {
                             dx = RealArray.sub (nArr, 3 * v),
                             dy = RealArray.sub (nArr, 3 * v + 1),
                             dz = RealArray.sub (nArr, 3 * v + 2)
                           }
                         in
                           RealArray.update (nArr, 3 * v, #dx n);
                           RealArray.update (nArr, 3 * v + 1, #dy n);
                           RealArray.update (nArr, 3 * v + 2, #dz n);
                           normV (v + 1)
                         end
                   in normV 0 end;
               case tangArrOpt of
                 NONE => ()
               | SOME tArr =>
                   let
                     fun tangV v =
                       if v >= vCount then ()
                       else
                         let
                           val t0 = {
                             dx = RealArray.sub (tArr, 4 * v),
                             dy = RealArray.sub (tArr, 4 * v + 1),
                             dz = RealArray.sub (tArr, 4 * v + 2)
                           }
                           val t1 =
                             case normArrOpt of
                               NONE => Geom3d.normalize3 t0
                             | SOME nArr =>
                                 let
                                   val n = {
                                     dx = RealArray.sub (nArr, 3 * v),
                                     dy = RealArray.sub (nArr, 3 * v + 1),
                                     dz = RealArray.sub (nArr, 3 * v + 2)
                                   }
                                   val ortho = Geom3d.subVec3 (t0, Geom3d.scale3 (Geom3d.dot3 (n, t0), n))
                                 in
                                   if Geom3d.normSq3 ortho <= 1.0e~24 then Geom3d.normalize3 t0
                                   else Geom3d.normalize3 ortho
                                 end
                         in
                           RealArray.update (tArr, 4 * v, #dx t1);
                           RealArray.update (tArr, 4 * v + 1, #dy t1);
                           RealArray.update (tArr, 4 * v + 2, #dz t1);
                           tangV (v + 1)
                         end
                   in tangV 0 end)
          val () =
            case skin of
              NONE => ()
            | SOME sk =>
                let
                  val nJoints = Vector.length (#joints sk)
                in
                  if nJoints = 0 then ()
                  else
                    case (#joints raw, #weights raw) of
                      (SOME jointIds, SOME jointWeights) =>
                        let
                          val worlds = #worldTransforms pose
                          val nWorlds = Vector.length worlds
                          val ibms = #inverseBindMatrices sk
                          val nIbms = Vector.length ibms
                          val () =
                            if nIbms <> 0 andalso nIbms <> nJoints then
                              MeshError.fail (MeshError.InvalidAttribute, "SCENE_SKIN_IBM_LEN",
                                "skin inverseBindMatrices length does not match joints length")
                            else ()
                          val jointCols =
                            Vector.tabulate (nJoints, fn j =>
                              let
                                val nodeIdx = Vector.sub (#joints sk, j)
                                val () = checkIndex ("SCENE_SKIN_JOINT_OOB", "skin.joint", nodeIdx, nWorlds)
                                val wMat = Vector.sub (worlds, nodeIdx)
                                val ibm = if nIbms = 0 then Geom3d.identity4 else Vector.sub (ibms, j)
                                val jMat = Geom3d.mul4 (wMat, ibm)
                              in
                                Geom3d.toCols4 jMat
                              end)
                          val acc = RealArray.array (16, 0.0)
                          fun skinVert v =
                            if v >= vCount then ()
                            else
                              let
                                val base = 4 * v
                                val w0 = RealVector.sub (jointWeights, base)
                                val w1 = RealVector.sub (jointWeights, base + 1)
                                val w2 = RealVector.sub (jointWeights, base + 2)
                                val w3 = RealVector.sub (jointWeights, base + 3)
                                val wSum = w0 + w1 + w2 + w3
                              in
                                if Real.abs wSum <= 1.0e~24 then ()
                                else
                                  let
                                    fun zeroAcc k =
                                      if k >= 16 then ()
                                      else (RealArray.update (acc, k, 0.0); zeroAcc (k + 1))
                                    fun addJoint (jIdx, w) =
                                      if Real.== (w, 0.0) then ()
                                      else
                                        let
                                          val () = checkIndex ("SCENE_VERT_JOINT_OOB", "vertex joint", jIdx, nJoints)
                                          val jc = Vector.sub (jointCols, jIdx)
                                          fun addCol k =
                                            if k >= 16 then ()
                                            else
                                              (RealArray.update (acc, k,
                                                 RealArray.sub (acc, k) + w * Vector.sub (jc, k));
                                               addCol (k + 1))
                                        in
                                          addCol 0
                                        end
                                    val () = zeroAcc 0
                                    val () = addJoint (Vector.sub (jointIds, base), w0)
                                    val () = addJoint (Vector.sub (jointIds, base + 1), w1)
                                    val () = addJoint (Vector.sub (jointIds, base + 2), w2)
                                    val () = addJoint (Vector.sub (jointIds, base + 3), w3)
                                    val px = RealArray.sub (posArr, 3 * v)
                                    val py = RealArray.sub (posArr, 3 * v + 1)
                                    val pz = RealArray.sub (posArr, 3 * v + 2)
                                    val m00 = RealArray.sub (acc, 0) val m10 = RealArray.sub (acc, 1) val m20 = RealArray.sub (acc, 2)
                                    val m01 = RealArray.sub (acc, 4) val m11 = RealArray.sub (acc, 5) val m21 = RealArray.sub (acc, 6)
                                    val m02 = RealArray.sub (acc, 8) val m12 = RealArray.sub (acc, 9) val m22 = RealArray.sub (acc, 10)
                                    val m03 = RealArray.sub (acc, 12) val m13 = RealArray.sub (acc, 13) val m23 = RealArray.sub (acc, 14)
                                    val nxPos = m00 * px + m01 * py + m02 * pz + m03
                                    val nyPos = m10 * px + m11 * py + m12 * pz + m13
                                    val nzPos = m20 * px + m21 * py + m22 * pz + m23
                                  in
                                    RealArray.update (posArr, 3 * v, nxPos);
                                    RealArray.update (posArr, 3 * v + 1, nyPos);
                                    RealArray.update (posArr, 3 * v + 2, nzPos);
                                    if isSome normArrOpt orelse isSome tangArrOpt then
                                      let
                                        val skinMat = Geom3d.fromCols4 (Vector.tabulate (16, fn k => RealArray.sub (acc, k)))
                                      in
                                        (case normArrOpt of
                                           NONE => ()
                                         | SOME nArr =>
                                             let
                                               val nMat = Option.getOpt (Geom3d.normalMatrix4 skinMat, skinMat)
                                               val n0 = {
                                                 dx = RealArray.sub (nArr, 3 * v),
                                                 dy = RealArray.sub (nArr, 3 * v + 1),
                                                 dz = RealArray.sub (nArr, 3 * v + 2)
                                               }
                                               val n1 = Geom3d.normalize3 (Geom3d.transformVec4 (nMat, n0))
                                             in
                                               RealArray.update (nArr, 3 * v, #dx n1);
                                               RealArray.update (nArr, 3 * v + 1, #dy n1);
                                               RealArray.update (nArr, 3 * v + 2, #dz n1)
                                             end);
                                        (case tangArrOpt of
                                           NONE => ()
                                         | SOME tArr =>
                                             let
                                               val t0 = {
                                                 dx = RealArray.sub (tArr, 4 * v),
                                                 dy = RealArray.sub (tArr, 4 * v + 1),
                                                 dz = RealArray.sub (tArr, 4 * v + 2)
                                               }
                                               val t1 = Geom3d.transformVec4 (skinMat, t0)
                                               val t2 =
                                                 case normArrOpt of
                                                   NONE => Geom3d.normalize3 t1
                                                 | SOME nArr =>
                                                     let
                                                       val n = {
                                                         dx = RealArray.sub (nArr, 3 * v),
                                                         dy = RealArray.sub (nArr, 3 * v + 1),
                                                         dz = RealArray.sub (nArr, 3 * v + 2)
                                                       }
                                                       val ortho = Geom3d.subVec3 (t1, Geom3d.scale3 (Geom3d.dot3 (n, t1), n))
                                                     in
                                                       if Geom3d.normSq3 ortho <= 1.0e~24 then Geom3d.normalize3 t1
                                                       else Geom3d.normalize3 ortho
                                                     end
                                             in
                                               RealArray.update (tArr, 4 * v, #dx t2);
                                               RealArray.update (tArr, 4 * v + 1, #dy t2);
                                               RealArray.update (tArr, 4 * v + 2, #dz t2)
                                             end)
                                      end
                                    else ()
                                  end;
                                skinVert (v + 1)
                              end
                        in
                          skinVert 0
                        end
                    | _ => ()
                end
        in
          Mesh.fromRaw {
            name = #name raw,
            positions = RealArray.vector posArr,
            indices = #indices raw,
            normals = Option.map RealArray.vector normArrOpt,
            tangents = Option.map RealArray.vector tangArrOpt,
            texcoords0 = #texcoords0 raw,
            texcoords1 = #texcoords1 raw,
            colors = #colors raw,
            joints = #joints raw,
            weights = #weights raw,
            materialIds = #materialIds raw,
            morphTargets = #morphTargets raw,
            customVertexAttrs = #customVertexAttrs raw,
            customFaceAttrs = #customFaceAttrs raw
          }
        end
    end

  (* ---- Flattening, bounds, and camera conversion ---- *)

  fun collectNodeMeshes (pose : pose, sc : scene) : Mesh.t list =
    let
      val nNodes = Vector.length (#nodes sc)
      val nMeshes = Vector.length (#meshes sc)
      val nSkins = Vector.length (#skins sc)
      val nWorlds = Vector.length (#worldTransforms pose)
      val nMorphs = Vector.length (#morphWeights pose)
      val visited = Array.array (nNodes, false)
      fun bakeIter (startNode : int, initAcc : Mesh.t list) : Mesh.t list =
        let
          fun loop ([], acc) = acc
            | loop (u :: stack, acc) =
                if u < 0 orelse u >= nNodes orelse Array.sub (visited, u) then
                  loop (stack, acc)
                else
                  let
                    val () = Array.update (visited, u, true)
                    val node = Vector.sub (#nodes sc, u)
                    val acc' =
                      case #meshIndex node of
                        NONE => acc
                      | SOME mi =>
                          let
                            val () = checkIndex ("SCENE_MESH_OOB", "node.meshIndex", mi, nMeshes)
                            val baseMesh = Vector.sub (#meshes sc, mi)
                            val mw =
                              if u < nMorphs then Vector.sub (#morphWeights pose, u)
                              else #morphWeights node
                          in
                            case #skinIndex node of
                              SOME si =>
                                let
                                  val () = checkIndex ("SCENE_SKIN_OOB", "node.skinIndex", si, nSkins)
                                  val sk = Vector.sub (#skins sc, si)
                                  val skinned = evaluateSkin {
                                    mesh = baseMesh,
                                    skin = SOME sk,
                                    pose = pose,
                                    morphWeights = mw
                                  }
                                in
                                  case #instanceTransforms node of
                                    NONE => skinned :: acc
                                  | SOME insts =>
                                      Vector.foldl (fn (im, a) => Mesh.transform (im, skinned) :: a) acc insts
                                end
                            | NONE =>
                                let
                                  val morphed =
                                    case mw of
                                      NONE => baseMesh
                                    | SOME _ =>
                                        evaluateSkin {
                                          mesh = baseMesh,
                                          skin = NONE,
                                          pose = pose,
                                          morphWeights = mw
                                        }
                                  val worldMat =
                                    if u < nWorlds then Vector.sub (#worldTransforms pose, u)
                                    else Geom3d.identity4
                                in
                                  case #instanceTransforms node of
                                    NONE => Mesh.transform (worldMat, morphed) :: acc
                                  | SOME insts =>
                                      Vector.foldl (fn (im, a) =>
                                        Mesh.transform (Geom3d.mul4 (worldMat, im), morphed) :: a)
                                        acc insts
                                end
                          end
                    val children = #children node
                    fun pushRev (k, st) =
                      if k < 0 then st
                      else pushRev (k - 1, Vector.sub (children, k) :: st)
                  in
                    loop (pushRev (Vector.length children - 1, stack), acc')
                  end
        in
          loop ([startNode], initAcc)
        end
      val revList = Vector.foldl (fn (r, acc) => bakeIter (r, acc)) [] (#roots sc)
    in
      List.rev revList
    end

  fun flattenToMesh (pose : pose) (sc : scene) : Mesh.t =
    Mesh.merge (collectNodeMeshes (pose, sc))

  fun bounds (pose : pose) (sc : scene) : Geom3d.bbox3 =
    List.foldl (fn (m, bb) => Geom3d.unionBox3 (bb, Mesh.bounds m))
      Geom3d.EmptyBox3
      (collectNodeMeshes (pose, sc))

  fun toGeom3dCamera ({camera, worldTransform, aspectFallback} : {
        camera : scene_camera,
        worldTransform : Geom3d.mat4,
        aspectFallback : real
      }) : Geom3d.camera =
    let
      val eye = Geom3d.transformPoint4 (worldTransform, Geom3d.origin3)
      val fwdRaw = Geom3d.transformVec4 (worldTransform, Geom3d.vec3 (0.0, 0.0, ~1.0))
      val fwd =
        if Real.== (Geom3d.normSq3 fwdRaw, 0.0) then Geom3d.vec3 (0.0, 0.0, ~1.0)
        else Geom3d.normalize3 fwdRaw
      val upRaw = Geom3d.transformVec4 (worldTransform, Geom3d.unitY)
      val up =
        if Real.== (Geom3d.normSq3 upRaw, 0.0) then Geom3d.unitY
        else Geom3d.normalize3 upRaw
      val target = Geom3d.add3 (eye, fwd)
      val proj =
        case camera of
          CameraPerspective {fovYRad, aspect, zNear, zFar, ...} =>
            Geom3d.Perspective {
              fovYRad = fovYRad,
              aspect = Option.getOpt (aspect, aspectFallback),
              near = zNear,
              far = Option.getOpt (zFar, Real.max (zNear + 1000.0, zNear * 1000.0))
            }
        | CameraOrthographic {xMag, yMag, zNear, zFar, ...} =>
            Geom3d.Orthographic {
              left = ~xMag,
              right = xMag,
              bottom = ~yMag,
              top = yMag,
              near = zNear,
              far = zFar
            }
    in
      {
        eye = eye,
        target = target,
        up = up,
        projection = proj
      }
    end
end
