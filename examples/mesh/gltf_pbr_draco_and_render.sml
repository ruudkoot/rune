(* Standalone Rune-only example: Hierarchical glTF 2.0 PBR scene with
   procedural albedo and tangent-space normal maps, MikkTSpace tangents,
   EXT_meshopt_compression & KHR_draco_mesh_compression GLB encoding,
   validation/reload, keyframe animation, PBR software rasterization, and
   APNG turntable export.
   Supports optional --out DIR (or --out=DIR) and -h/--help. *)
structure GltfPbrDracoAndRenderExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("gltf_pbr_draco_and_render: " ^ msg)

  fun fmt2 (x : real) : string =
    if not (Real.isFinite x) then "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 2)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 2)) x

  fun writeBytes (path : string, bytes : Word8Vector.vector) : unit =
    let
      val outs = BinIO.openOut path
      val () = (BinIO.output (outs, bytes); BinIO.closeOut outs)
               handle ex => (BinIO.closeOut outs; raise ex)
    in () end

  fun withTempDir (f : string -> 'a) : 'a =
    let
      val base = OS.FileSys.tmpName ()
      val () = (OS.FileSys.remove base handle OS.SysErr _ => ())
      val () = OS.FileSys.mkDir base
      fun cleanup () =
        (let
           val ds = OS.FileSys.openDir base
           fun lp () =
             case OS.FileSys.readDir ds of
               NONE => ()
             | SOME nm =>
                 (if nm <> "." andalso nm <> ".." then
                    (OS.FileSys.remove (OS.Path.concat (base, nm))
                     handle OS.SysErr _ => ())
                  else ();
                  lp ())
           val () = (lp () handle ex => (OS.FileSys.closeDir ds; raise ex))
           val () = OS.FileSys.closeDir ds
         in
           OS.FileSys.rmDir base
         end)
        handle OS.SysErr _ => ()
    in
      (let val r = f base val () = cleanup () in r end)
      handle ex => (cleanup (); raise ex)
    end

  fun ensureDir (dir : string) : unit =
    let
      val exists = (OS.FileSys.isDir dir handle OS.SysErr _ => false)
    in
      if exists then ()
      else
        let
          val parent = OS.Path.dir dir
          val () =
            if String.size parent > 0 andalso parent <> dir
               andalso parent <> "." andalso parent <> "/" then
              ensureDir parent
            else ()
        in
          OS.FileSys.mkDir dir
        end
    end

  fun withOutputDir (outOpt : string option, f : string -> 'a) : 'a =
    case outOpt of
      NONE => withTempDir f
    | SOME dir => (ensureDir dir; f dir)

  datatype cli_mode = Help | Run of string option

  fun parseArgs (args : string list) : cli_mode =
    let
      fun loop ([], outOpt) = Run outOpt
        | loop ("-h" :: _, _) = Help
        | loop ("--help" :: _, _) = Help
        | loop ("--out" :: dir :: rest, _) =
            if String.size dir = 0 then raise Fail "empty --out directory"
            else loop (rest, SOME dir)
        | loop (["--out"], _) = raise Fail "missing directory after --out"
        | loop (arg :: rest, outOpt) =
            if String.isPrefix "--out=" arg then
              let val dir = String.extract (arg, 6, NONE)
              in
                if String.size dir = 0 then raise Fail "empty --out directory"
                else loop (rest, SOME dir)
              end
            else raise Fail ("unknown argument: " ^ arg ^ " (use --out DIR or --help)")
    in
      loop (args, NONE)
    end

  fun makeCheckerTexture (size : int) : Image.t =
    Image.tabulate {
      width = size, height = size,
      layout = Image.Rgba8, colorSpace = Image.SRgb, alpha = Image.Unassociated
    } (fn (x, y) =>
      let
        val cx = (x * 8) div size
        val cy = (y * 8) div size
        val odd = ((cx + cy) mod 2) = 1
      in
        if odd then (0.88, 0.42, 0.16, 1.0)
        else (0.14, 0.24, 0.44, 1.0)
      end)

  fun makeNormalMapTexture (size : int) : Image.t =
    Image.tabulate {
      width = size, height = size,
      layout = Image.Rgb8, colorSpace = Image.LinearSRgb, alpha = Image.Opaque
    } (fn (x, y) =>
      let
        val u = Real.fromInt x / Real.fromInt size
        val v = Real.fromInt y / Real.fromInt size
        val fx = 0.25 * Math.sin (2.0 * Math.pi * 6.0 * u)
        val fy = 0.25 * Math.cos (2.0 * Math.pi * 6.0 * v)
        val invLen = 1.0 / Math.sqrt (fx * fx + fy * fy + 1.0)
        val nx = fx * invLen
        val ny = fy * invLen
        val nz = invLen
      in
        (0.5 * nx + 0.5, 0.5 * ny + 0.5, 0.5 * nz + 0.5, 1.0)
      end)

  fun runExample (outOpt : string option) : unit =
    let
      (* 1. Procedural textures + UV-mapped meshes with MikkTSpace tangents *)
      val albedoImg = makeCheckerTexture 64
      val normalImg = makeNormalMapTexture 64

      val torusRaw = MeshPrim.torus {
        majorRadius = 1.0, minorRadius = 0.34,
        majorSegments = 28, minorSegments = 16
      }
      val torusMesh = Mesh.computeTangents (Mesh.withName (torusRaw, SOME "pbr_torus"))
      val () = need (Option.isSome (Mesh.tangents torusMesh), "expected MikkTSpace tangents")

      val coreRaw = MeshPrim.uvSphere {radius = 0.42, slices = 20, stacks = 12}
      val coreMesh = Mesh.computeTangents (Mesh.withName (coreRaw, SOME "metal_core"))

      val baseMat = MeshScene.defaultMaterial
      val torusMat : MeshScene.pbr_material = {
        name = SOME "checker_clearcoat",
        baseColorFactor = (1.0, 1.0, 1.0, 1.0),
        baseColorTexture = SOME {textureIndex = 0, texCoord = 0, scale = 1.0, transform = NONE},
        metallicFactor = 0.25,
        roughnessFactor = 0.35,
        metallicRoughnessTexture = NONE,
        normalTexture = SOME {textureIndex = 1, texCoord = 0, scale = 0.8, transform = NONE},
        occlusionTexture = NONE,
        emissiveFactor = (0.0, 0.0, 0.0),
        emissiveStrength = 1.0,
        emissiveTexture = NONE,
        alphaMode = MeshScene.AlphaOpaque,
        doubleSided = false,
        unlit = false,
        ior = 1.5,
        specularFactor = 1.0,
        specularColorFactor = (1.0, 1.0, 1.0),
        transmissionFactor = 0.0,
        clearcoatFactor = 0.7,
        clearcoatRoughnessFactor = 0.15,
        sheenColorFactor = (0.0, 0.0, 0.0),
        sheenRoughnessFactor = 0.0
      }
      val coreMat : MeshScene.pbr_material = {
        name = SOME "brushed_gold",
        baseColorFactor = (0.95, 0.78, 0.35, 1.0),
        baseColorTexture = NONE,
        metallicFactor = 0.92,
        roughnessFactor = 0.22,
        metallicRoughnessTexture = NONE,
        normalTexture = NONE,
        occlusionTexture = NONE,
        emissiveFactor = (0.0, 0.0, 0.0),
        emissiveStrength = 1.0,
        emissiveTexture = NONE,
        alphaMode = MeshScene.AlphaOpaque,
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

      (* 2. Hierarchical scene with keyframe rotation + punctual key light *)
      val q0 = Geom3d.quatIdentity
      val q1 = Geom3d.quatFromAxisAngle (Geom3d.unitY, Math.pi)
      val q2 = Geom3d.quatFromAxisAngle (Geom3d.unitY, 2.0 * Math.pi)
      val scene : MeshScene.scene = {
        name = SOME "pbr_assembly",
        meshes = Vector.fromList [torusMesh, coreMesh],
        materials = Vector.fromList [torusMat, coreMat],
        images = Vector.fromList [
          {name = SOME "albedo", uri = NONE, mimeType = SOME "image/png"},
          {name = SOME "normal", uri = NONE, mimeType = SOME "image/png"}
        ],
        textures = Vector.fromList [
          {name = SOME "albedo_tex", imageIndex = 0, samplerIndex = SOME 0},
          {name = SOME "normal_tex", imageIndex = 1, samplerIndex = SOME 0}
        ],
        samplers = Vector.fromList [MeshScene.defaultSampler],
        cameras = Vector.fromList [],
        lights = Vector.fromList [
          MeshScene.LightDirectional {
            name = SOME "key_sun",
            color = (1.0, 0.96, 0.90),
            intensity = 2.6
          }
        ],
        nodes = Vector.fromList [
          {
            name = SOME "root_spin",
            transform = MeshScene.identityTransform,
            children = Vector.fromList [1, 2],
            meshIndex = SOME 0,
            skinIndex = NONE,
            cameraIndex = NONE,
            lightIndex = NONE,
            morphWeights = NONE,
            instanceTransforms = NONE
          },
          {
            name = SOME "inner_core",
            transform = MeshScene.TransformTrs {
              translation = Geom3d.vec3 (0.0, 0.0, 0.0),
              rotation = Geom3d.quatIdentity,
              scale = Geom3d.vec3 (1.0, 1.0, 1.0)
            },
            children = Vector.fromList [],
            meshIndex = SOME 1,
            skinIndex = NONE,
            cameraIndex = NONE,
            lightIndex = NONE,
            morphWeights = NONE,
            instanceTransforms = NONE
          },
          {
            name = SOME "sun_node",
            transform = MeshScene.TransformTrs {
              translation = Geom3d.vec3 (3.0, 4.0, 3.0),
              rotation = Geom3d.quatFromAxisAngle (Geom3d.normalize3 (Geom3d.vec3 (~1.0, 1.0, 0.0)), 0.7),
              scale = Geom3d.vec3 (1.0, 1.0, 1.0)
            },
            children = Vector.fromList [],
            meshIndex = NONE,
            skinIndex = NONE,
            cameraIndex = NONE,
            lightIndex = SOME 0,
            morphWeights = NONE,
            instanceTransforms = NONE
          }
        ],
        roots = Vector.fromList [0],
        skins = Vector.fromList [],
        animations = Vector.fromList [
          {
            name = SOME "spin_y",
            channels = Vector.fromList [
              {
                targetNode = 0,
                path = MeshScene.AnimRotation,
                interp = MeshScene.AnimLinear,
                times = RealVector.fromList [0.0, 1.0, 2.0],
                values = RealVector.fromList [
                  #x q0, #y q0, #z q0, #w q0,
                  #x q1, #y q1, #z q1, #w q1,
                  #x q2, #y q2, #z q2, #w q2
                ]
              }
            ]
          }
        ]
      }
      val () = MeshScene.validate MeshLimits.default scene
      val images = Vector.fromList [SOME albedoImg, SOME normalImg]
      val asset : MeshGltf.gltf_asset = {
        scene = scene,
        images = images,
        extensionsUsed = [],
        extensionsRequired = [],
        assetVersion = "2.0",
        generator = SOME "Rune Mesh Example",
        copyright = NONE,
        extras = NONE
      }
      val () = need (List.null (MeshGltf.validateAsset asset), "source gltf_asset validation failed")

      (* 3. Encode both EXT_meshopt_compression and KHR_draco_mesh_compression GLBs *)
      val wOpt = MeshGltf.defaultWriteOptions
      val optMeshopt : MeshGltf.write_options = {
        binaryGlb = true,
        embedDataUris = #embedDataUris wOpt,
        prettyJson = false,
        imageCodec = MeshGltf.EncodePng,
        compression = MeshGltf.CompressMeshopt {filterNormals = true},
        quantizePositions = false,
        generator = "Rune MeshGltf"
      }
      val optDraco : MeshGltf.write_options = {
        binaryGlb = true,
        embedDataUris = #embedDataUris wOpt,
        prettyJson = false,
        imageCodec = MeshGltf.EncodePng,
        compression = MeshGltf.CompressDraco MeshDraco.defaultEncodeOptions,
        quantizePositions = false,
        generator = "Rune MeshGltf"
      }

      val glbMeshopt = MeshGltf.encode optMeshopt asset
      val glbDraco = MeshGltf.encode optDraco asset
      val decodedMeshopt = MeshGltf.decode MeshGltf.defaultReadOptions glbMeshopt
      val decodedDraco = MeshGltf.decode MeshGltf.defaultReadOptions glbDraco
      val () = need (List.null (MeshGltf.validateAsset decodedMeshopt)
                     andalso List.null (MeshGltf.validateAsset decodedDraco),
                     "decoded GLB validation failed")
      val () = need (Vector.length (#meshes (#scene decodedDraco)) = 2,
                     "expected 2 meshes in decoded Draco GLB")

      (* 4. Evaluate animation & render PBR preview + APNG turntable *)
      val poseMid = MeshScene.evaluateAnimation {
        animIndex = 0, timeSec = 0.5, loop = true
      } (#scene decodedDraco)
      val cam = MeshDraw.autoOrbitCamera {
        azimuthDeg = 35.0, elevationDeg = 25.0,
        aspect = 1.0, fovYRad = SOME (Math.pi / 4.0), margin = 1.25
      } (MeshScene.bounds poseMid (#scene decodedDraco))
      val baseCfg = MeshRender.defaultRasterConfig cam
      val rCfg : MeshRender.raster_config = {
        width = 160, height = 160, supersample = 1,
        camera = cam,
        background = SOME (Color.fromRgb8 (242, 245, 250)),
        skyColor = #skyColor baseCfg,
        groundColor = #groundColor baseCfg,
        envIntensity = 1.0,
        mode = MeshRender.RenderPbr,
        tonemap = MeshRender.TonemapAces,
        exposure = 1.0,
        hdrOutput = false,
        backfaceCull = true
      }
      val previewImg = MeshRender.rasterizeScene rCfg {
        scene = #scene decodedDraco, pose = poseMid, images = #images decodedDraco
      }
      val previewPng = Png.encode previewImg

      val turnCfg : MeshRender.raster_config = {
        width = 96, height = 96, supersample = 1,
        camera = cam,
        background = SOME (Color.fromRgb8 (242, 245, 250)),
        skyColor = #skyColor baseCfg,
        groundColor = #groundColor baseCfg,
        envIntensity = 1.0,
        mode = MeshRender.RenderPbr,
        tonemap = MeshRender.TonemapAces,
        exposure = 1.0,
        hdrOutput = false,
        backfaceCull = true
      }
      val turnFrames = MeshRender.renderTurntable {
        baseConfig = turnCfg, frames = 6, elevationDeg = 22.0, margin = 1.25
      } {
        scene = #scene decodedDraco,
        pose = MeshScene.restPose (#scene decodedDraco),
        images = #images decodedDraco
      }
      val () = need (List.length turnFrames = 6, "expected 6 turntable frames")
      val apngBytes = Png.encodeAnimation Png.defaultEncodeOptions {
        numPlays = 0,
        trimSubRects = true,
        frames = Vector.fromList (List.map (fn img => {
          delayNum = 1, delayDen = 8, image = img
        }) turnFrames)
      }

      val (mSize, dSize, pSize, aSize) = withOutputDir (outOpt, fn dir =>
        let
          val mPath = OS.Path.concat (dir, "pbr_meshopt.glb")
          val dPath = OS.Path.concat (dir, "pbr_draco.glb")
          val pPath = OS.Path.concat (dir, "pbr_preview.png")
          val aPath = OS.Path.concat (dir, "pbr_turntable.apng")
          val () = writeBytes (mPath, glbMeshopt)
          val () = writeBytes (dPath, glbDraco)
          val () = writeBytes (pPath, previewPng)
          val () = writeBytes (aPath, apngBytes)
        in
          (Position.toInt (OS.FileSys.fileSize mPath),
           Position.toInt (OS.FileSys.fileSize dPath),
           Position.toInt (OS.FileSys.fileSize pPath),
           Position.toInt (OS.FileSys.fileSize aPath))
        end)
      val () = need (mSize > 0 andalso dSize > 0 andalso pSize > 0 andalso aSize > 0,
                     "empty GLB or PNG artifacts")
      val _ = baseMat
    in
      print "Mesh Example 2: glTF 2.0 PBR, Meshopt & Draco GLB, and APNG Turntable\n";
      print ("  meshes: torus(T=" ^ Int.toString (Mesh.triangleCount torusMesh)
             ^ ") core(T=" ^ Int.toString (Mesh.triangleCount coreMesh) ^ ")\n");
      print ("  GLB sizes: meshopt=" ^ Int.toString mSize
             ^ "B draco=" ^ Int.toString dSize
             ^ "B ratio=" ^ fmt2 (Real.fromInt dSize / Real.fromInt mSize) ^ "\n");
      print ("  renders: preview(160x160)=" ^ Int.toString pSize
             ^ "B turntable(6x96x96 APNG)=" ^ Int.toString aSize ^ "B\n");
      case outOpt of
        NONE => ()
      | SOME dir =>
          print ("  saved: " ^ dir ^ " (pbr_meshopt.glb, pbr_draco.glb, pbr_preview.png, pbr_turntable.apng)\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: gltf_pbr_draco_and_render [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = GltfPbrDracoAndRenderExample.main ()
