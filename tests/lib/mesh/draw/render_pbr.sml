(* libraries: test/unit color font geom2d geom3d image mesh *)
(* Unit and property tests for MeshRender: all 6 render_modes, all 4 tonemaps,
   Float32x4 HDR vs Rgba8 output, white-furnace energy conservation (<= 1.0)
   for both rasterizeMesh and rayTraceMesh, procedural textured pbr_material +
   KHR_texture_transform + normal map + AlphaMask / AlphaBlend, rasterizeScene
   and rayTraceScene with punctual lights & deterministic seed pixel-identity,
   and renderTurntable / renderAnimation sequences. *)
structure MeshRenderPbrTests =
struct
  val check = Expect.that
  structure G3 = Geom3d

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun isInvalidAttr (ex : exn) : bool =
    case ex of
      MeshError.MeshError {category = MeshError.InvalidAttribute, ...} => true
    | _ => false

  fun isInvalidIndex (ex : exn) : bool =
    case ex of
      MeshError.MeshError {category = MeshError.InvalidIndex, ...} => true
    | _ => false

  (* Front-facing XY quad at z = z0 spanning [-half, half]^2 with UVs in [0, 1]^2 and MikkTSpace tangents. *)
  fun makeFrontQuad (half : real, z0 : real) : Mesh.t =
    let
      val pos = RealVector.fromList [
        ~half, ~half, z0,
         half, ~half, z0,
         half,  half, z0,
        ~half,  half, z0
      ]
      val nrm = RealVector.fromList [
        0.0, 0.0, 1.0,
        0.0, 0.0, 1.0,
        0.0, 0.0, 1.0,
        0.0, 0.0, 1.0
      ]
      val uv = RealVector.fromList [
        0.0, 1.0,
        1.0, 1.0,
        1.0, 0.0,
        0.0, 0.0
      ]
      val idx = Vector.fromList [0, 1, 2, 0, 2, 3]
      val raw : Mesh.raw_mesh = {
        name = SOME "quad",
        positions = pos,
        indices = idx,
        normals = SOME nrm,
        tangents = NONE,
        texcoords0 = SOME uv,
        texcoords1 = NONE,
        colors = NONE,
        joints = NONE,
        weights = NONE,
        materialIds = NONE,
        morphTargets = Vector.fromList [],
        customVertexAttrs = [],
        customFaceAttrs = []
      }
    in
      Mesh.computeTangents (Mesh.fromRaw raw)
    end

  fun frontOrthoCam (halfExtent : real) : G3.camera = {
    eye = G3.pt3 (0.0, 0.0, 3.0),
    target = G3.origin3,
    up = G3.unitY,
    projection = G3.Orthographic {
      left = ~halfExtent, right = halfExtent,
      bottom = ~halfExtent, top = halfExtent,
      near = 0.1, far = 20.0
    }
  }

  fun imagesByteEqual (a : Image.t, b : Image.t) : bool =
    let
      val w = Image.width a
      val h = Image.height a
      val ba = Image.toCompactBytes a
      val bb = Image.toCompactBytes b
    in
      w = Image.width b andalso h = Image.height b
      andalso Image.layout a = Image.layout b
      andalso Word8Vector.length ba = Word8Vector.length bb
      andalso ba = bb
    end

  fun countDistinctRgba8 (img : Image.t) : int =
    let
      val w = Image.width img
      val h = Image.height img
      fun pack (x, y) =
        let val (r, g, b, a) = Image.getRgba8 (img, x, y)
        in
          Word8.toInt r * 16777216 + Word8.toInt g * 65536
          + Word8.toInt b * 256 + Word8.toInt a
        end
      val seen = ref ([] : int list)
      fun add v =
        if List.exists (fn x => x = v) (!seen) then ()
        else seen := v :: !seen
      fun loopY y =
        if y >= h then ()
        else
          let
            fun loopX x =
              if x >= w then ()
              else (add (pack (x, y)); loopX (x + 1))
          in
            loopX 0;
            loopY (y + 1)
          end
    in
      loopY 0;
      List.length (!seen)
    end

  fun maxChannelF64 (img : Image.t) : real =
    let
      val w = Image.width img
      val h = Image.height img
      val mx = ref 0.0
      fun loopY y =
        if y >= h then ()
        else
          let
            fun loopX x =
              if x >= w then ()
              else
                let val (r, g, b, _) = Image.getChannelsF64 (img, x, y)
                in
                  mx := Real.max (!mx, Real.max (r, Real.max (g, b)));
                  loopX (x + 1)
                end
          in
            loopX 0;
            loopY (y + 1)
          end
    in
      loopY 0;
      !mx
    end

  fun meanRgbF64 (img : Image.t) : real * real * real =
    let
      val w = Image.width img
      val h = Image.height img
      val n = Real.fromInt (w * h)
      val sr = ref 0.0
      val sg = ref 0.0
      val sb = ref 0.0
      fun loopY y =
        if y >= h then ()
        else
          let
            fun loopX x =
              if x >= w then ()
              else
                let val (r, g, b, _) = Image.getChannelsF64 (img, x, y)
                in
                  sr := !sr + r;
                  sg := !sg + g;
                  sb := !sb + b;
                  loopX (x + 1)
                end
          in
            loopX 0;
            loopY (y + 1)
          end
    in
      loopY 0;
      (!sr / n, !sg / n, !sb / n)
    end

  fun testConfigDefaultsAndValidation () =
    let
      val sphere = MeshPrim.uvSphere {radius = 1.0, slices = 8, stacks = 6}
      val cam = MeshDraw.autoOrbitCamera {
        azimuthDeg = 30.0, elevationDeg = 20.0, aspect = 1.0,
        fovYRad = SOME (Math.pi / 4.0), margin = 1.2
      } (Mesh.bounds sphere)
      val rc0 = MeshRender.defaultRasterConfig cam
      val rt0 = MeshRender.defaultRaytraceConfig cam
      val badRc : MeshRender.raster_config = {
        width = 0, height = 8, supersample = 1, camera = cam,
        background = SOME Color.black, skyColor = #skyColor rc0,
        groundColor = #groundColor rc0, envIntensity = 1.0,
        mode = MeshRender.RenderPbr, tonemap = MeshRender.TonemapAces,
        exposure = 1.0, hdrOutput = false, backfaceCull = true
      }
      val badRt : MeshRender.raytrace_config = {
        width = 8, height = ~2, samplesPerPixel = 1, maxBounces = 1,
        aoSamples = 0, aoRadius = 0.5, softShadowRadius = 0.0,
        camera = cam, background = Color.black, skyColor = Color.white,
        groundColor = Color.white, envIntensity = 1.0,
        tonemap = MeshRender.TonemapLinear, exposure = 1.0,
        hdrOutput = false, seed = 0w1
      }
      val bvh = MeshBvh.build MeshBvh.defaultMode sphere
    in
      check ("defaultRasterConfig and defaultRaytraceConfig expose documented defaults",
        #width rc0 = 512 andalso #height rc0 = 512 andalso #supersample rc0 = 2
        andalso #mode rc0 = MeshRender.RenderPbr andalso #tonemap rc0 = MeshRender.TonemapAces
        andalso #samplesPerPixel rt0 = 4 andalso #maxBounces rt0 = 3
        andalso #aoSamples rt0 = 8 andalso #seed rt0 = 0w1);
      Expect.raises ("rasterizeMesh rejects non-positive width", isInvalidAttr, fn () =>
        MeshRender.rasterizeMesh badRc {
          mesh = sphere, material = MeshScene.defaultMaterial, images = Vector.fromList []
        });
      Expect.raises ("rayTraceMesh rejects non-positive height", isInvalidAttr, fn () =>
        MeshRender.rayTraceMesh badRt {
          bvh = bvh, material = MeshScene.defaultMaterial, images = Vector.fromList []
        })
    end

  fun testAllSixRenderModes () =
    let
      val sphere = MeshPrim.uvSphere {radius = 1.0, slices = 10, stacks = 8}
      val cam = MeshDraw.autoOrbitCamera {
        azimuthDeg = 35.0, elevationDeg = 20.0, aspect = 1.0,
        fovYRad = SOME (Math.pi / 4.0), margin = 1.25
      } (Mesh.bounds sphere)
      val base = MeshRender.defaultRasterConfig cam
      fun renderMode m =
        MeshRender.rasterizeMesh {
          width = 20, height = 20, supersample = 1, camera = cam,
          background = SOME Color.black, skyColor = #skyColor base,
          groundColor = #groundColor base, envIntensity = 1.0,
          mode = m, tonemap = MeshRender.TonemapAces,
          exposure = 1.0, hdrOutput = false, backfaceCull = true
        } {mesh = sphere, material = MeshScene.defaultMaterial, images = Vector.fromList []}
      val imgPbr = renderMode MeshRender.RenderPbr
      val imgNrm = renderMode MeshRender.RenderNormals
      val imgUv = renderMode MeshRender.RenderUvChecker
      val imgMat = renderMode MeshRender.RenderMatCap
      val imgDep = renderMode MeshRender.RenderDepth
      val imgWire = renderMode MeshRender.RenderWireframe
      val modes = [imgPbr, imgNrm, imgUv, imgMat, imgDep, imgWire]
    in
      check ("all 6 render_modes produce 20x20 Rgba8 images with multi-color output",
        List.all (fn img =>
          Image.width img = 20 andalso Image.height img = 20
          andalso Image.layout img = Image.Rgba8
          andalso countDistinctRgba8 img >= 4) modes);
      check ("render_modes produce visually distinct outputs",
        not (imagesByteEqual (imgPbr, imgNrm))
        andalso not (imagesByteEqual (imgPbr, imgUv))
        andalso not (imagesByteEqual (imgPbr, imgMat))
        andalso not (imagesByteEqual (imgPbr, imgDep))
        andalso not (imagesByteEqual (imgPbr, imgWire))
        andalso not (imagesByteEqual (imgNrm, imgUv)))
    end

  fun testTonemapsAndHdrVsRgba8 () =
    let
      val quad = makeFrontQuad (1.0, 0.0)
      val cam = frontOrthoCam 1.0
      val bvh = MeshBvh.build MeshBvh.defaultMode quad
      val brightMat : MeshScene.pbr_material = {
        name = #name MeshScene.defaultMaterial,
        baseColorFactor = (0.8, 0.5, 0.2, 1.0),
        baseColorTexture = NONE,
        metallicFactor = 0.0,
        roughnessFactor = 0.5,
        metallicRoughnessTexture = NONE,
        normalTexture = NONE,
        occlusionTexture = NONE,
        emissiveFactor = (2.5, 1.5, 0.5),
        emissiveStrength = 1.0,
        emissiveTexture = NONE,
        alphaMode = MeshScene.AlphaOpaque,
        doubleSided = true,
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

      fun rasterTm (tm, hdr, exp) =
        MeshRender.rasterizeMesh {
          width = 8, height = 8, supersample = 1, camera = cam,
          background = SOME Color.black, skyColor = Color.white,
          groundColor = Color.white, envIntensity = 1.0,
          mode = MeshRender.RenderPbr, tonemap = tm,
          exposure = exp, hdrOutput = hdr, backfaceCull = false
        } {mesh = quad, material = brightMat, images = Vector.fromList []}

      fun traceTm (tm, hdr, exp) =
        MeshRender.rayTraceMesh {
          width = 6, height = 6, samplesPerPixel = 1, maxBounces = 1,
          aoSamples = 0, aoRadius = 0.5, softShadowRadius = 0.0,
          camera = cam, background = Color.black, skyColor = Color.white,
          groundColor = Color.white, envIntensity = 1.0,
          tonemap = tm, exposure = exp, hdrOutput = hdr, seed = 0w1
        } {bvh = bvh, material = brightMat, images = Vector.fromList []}

      val tmList = [
        MeshRender.TonemapAces,
        MeshRender.TonemapAgx,
        MeshRender.TonemapReinhard,
        MeshRender.TonemapLinear
      ]
      val rastImgs = List.map (fn tm => rasterTm (tm, false, 1.0)) tmList
      val rtImgs = List.map (fn tm => traceTm (tm, false, 1.0)) tmList
      val rastHdr = rasterTm (MeshRender.TonemapLinear, true, 1.0)
      val rtHdr = traceTm (MeshRender.TonemapLinear, true, 1.0)
      val (rLo, _, _, _) = Image.getRgba8 (rasterTm (MeshRender.TonemapReinhard, false, 0.25), 4, 4)
      val (rHi, _, _, _) = Image.getRgba8 (rasterTm (MeshRender.TonemapReinhard, false, 2.0), 4, 4)
      fun isSRgb img =
        case Image.colorSpace img of
          Image.SRgb => true
        | _ => false
      fun isLinearSRgb img =
        case Image.colorSpace img of
          Image.LinearSRgb => true
        | _ => false
    in
      check ("all 4 tonemaps produce Rgba8 SRgb images for rasterizeMesh and rayTraceMesh",
        List.all (fn img =>
          Image.layout img = Image.Rgba8
          andalso isSRgb img) (rastImgs @ rtImgs));
      check ("hdrOutput=true yields Float32x4 LinearSRgb preserving values > 1.0",
        Image.layout rastHdr = Image.Float32x4
        andalso isLinearSRgb rastHdr
        andalso maxChannelF64 rastHdr > 1.5
        andalso Image.layout rtHdr = Image.Float32x4
        andalso isLinearSRgb rtHdr
        andalso maxChannelF64 rtHdr > 1.5);
      check ("higher exposure increases tonemapped pixel luminance",
        Word8.toInt rHi > Word8.toInt rLo);
      check ("ACES, AgX, Reinhard, Linear produce distinct highlights on bright HDR surface",
        not (imagesByteEqual (List.nth (rastImgs, 0), List.nth (rastImgs, 2)))
        andalso not (imagesByteEqual (List.nth (rastImgs, 1), List.nth (rastImgs, 3))))
    end

  fun testWhiteFurnaceEnergyConservation () =
    let
      val sphere = MeshPrim.uvSphere {radius = 1.0, slices = 10, stacks = 8}
      val bvh = MeshBvh.build MeshBvh.defaultMode sphere
      val cam = MeshDraw.autoOrbitCamera {
        azimuthDeg = 20.0, elevationDeg = 15.0, aspect = 1.0,
        fovYRad = SOME (Math.pi / 4.0), margin = 1.2
      } (Mesh.bounds sphere)
      fun furnaceMat (metallic, roughness) : MeshScene.pbr_material = {
        name = NONE,
        baseColorFactor = (1.0, 1.0, 1.0, 1.0),
        baseColorTexture = NONE,
        metallicFactor = metallic,
        roughnessFactor = roughness,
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
      val cases = [(0.0, 0.1), (0.0, 0.8), (1.0, 0.15), (1.0, 0.6), (1.0, 1.0)]
      fun checkCase (met, rough) =
        let
          val mat = furnaceMat (met, rough)
          val rImg = MeshRender.rasterizeMesh {
            width = 12, height = 12, supersample = 1, camera = cam,
            background = SOME Color.white, skyColor = Color.white,
            groundColor = Color.white, envIntensity = 1.0,
            mode = MeshRender.RenderPbr, tonemap = MeshRender.TonemapLinear,
            exposure = 1.0, hdrOutput = true, backfaceCull = true
          } {mesh = sphere, material = mat, images = Vector.fromList []}
          val rtImg = MeshRender.rayTraceMesh {
            width = 10, height = 10, samplesPerPixel = 1, maxBounces = 2,
            aoSamples = 0, aoRadius = 0.5, softShadowRadius = 0.0,
            camera = cam, background = Color.white, skyColor = Color.white,
            groundColor = Color.white, envIntensity = 1.0,
            tonemap = MeshRender.TonemapLinear, exposure = 1.0,
            hdrOutput = true, seed = 0w42
          } {bvh = bvh, material = mat, images = Vector.fromList []}
          val rMax = maxChannelF64 rImg
          val rtMax = maxChannelF64 rtImg
        in
          rMax <= 1.0 + 1.0e~6 andalso rtMax <= 1.0 + 1.0e~6
          andalso rMax > 0.2 andalso rtMax > 0.2
        end
    in
      check ("white-furnace energy conservation (<= 1.0) holds across metallic & roughness for rasterizer and ray tracer",
        List.all checkCase cases)
    end

  fun testProceduralTexturesTransformNormalMapAndAlpha () =
    let
      val quad = makeFrontQuad (1.0, 0.0)
      val bgQuad = makeFrontQuad (1.0, ~0.5)
      val cam = frontOrthoCam 1.0

      (* 16x16 quadrant color texture: left half red, right half blue; alpha=0 in bottom half *)
      val texColorAlpha = Image.tabulate {
        width = 16, height = 16, layout = Image.Rgba8,
        colorSpace = Image.SRgb, alpha = Image.Unassociated
      } (fn (x, y) =>
        let
          val isLeft = x < 8
          val isTop = y < 8
          val r = if isLeft then 0.95 else 0.05
          val b = if isLeft then 0.05 else 0.95
          val a = if isTop then 0.9 else 0.1
        in
          (r, 0.05, b, a)
        end)

      (* 8x8 tilted tangent-space normal map (+X tilted normal) *)
      val texNormal = Image.tabulate {
        width = 8, height = 8, layout = Image.Rgba8,
        colorSpace = Image.SRgb, alpha = Image.Unassociated
      } (fn _ => (0.95, 0.5, 0.72, 1.0))

      val images = Vector.fromList [SOME texColorAlpha, SOME texNormal]

      val baseTexInfo : MeshScene.texture_info = {
        textureIndex = 0, texCoord = 0, scale = 1.0, transform = NONE
      }
      val shiftedTexInfo : MeshScene.texture_info = {
        textureIndex = 0, texCoord = 0, scale = 1.0,
        transform = SOME {
          offset = (0.5, 0.0),
          rotationRad = 0.0,
          scale = (1.0, 1.0),
          texCoord = NONE
        }
      }
      val normalTexInfo : MeshScene.texture_info = {
        textureIndex = 1, texCoord = 0, scale = 1.0, transform = NONE
      }

      fun mkMat (baseTex, nrmTex, alphaMode, baseColor) : MeshScene.pbr_material = {
        name = NONE,
        baseColorFactor = baseColor,
        baseColorTexture = baseTex,
        metallicFactor = 0.0,
        roughnessFactor = 0.5,
        metallicRoughnessTexture = NONE,
        normalTexture = nrmTex,
        occlusionTexture = NONE,
        emissiveFactor = (0.0, 0.0, 0.0),
        emissiveStrength = 1.0,
        emissiveTexture = NONE,
        alphaMode = alphaMode,
        doubleSided = true,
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

      fun rast (mat, mode) =
        MeshRender.rasterizeMesh {
          width = 16, height = 16, supersample = 1, camera = cam,
          background = SOME Color.black, skyColor = Color.white,
          groundColor = Color.fromRgb8 (40, 40, 40), envIntensity = 1.0,
          mode = mode, tonemap = MeshRender.TonemapLinear,
          exposure = 1.0, hdrOutput = false, backfaceCull = false
        } {mesh = quad, material = mat, images = images}

      (* 1. KHR_texture_transform shifts left red to blue *)
      val imgBase = rast (mkMat (SOME baseTexInfo, NONE, MeshScene.AlphaOpaque, (1.0, 1.0, 1.0, 1.0)), MeshRender.RenderPbr)
      val imgShift = rast (mkMat (SOME shiftedTexInfo, NONE, MeshScene.AlphaOpaque, (1.0, 1.0, 1.0, 1.0)), MeshRender.RenderPbr)
      val (rBaseL, _, bBaseL, _) = Image.getRgba8 (imgBase, 3, 4)
      val (rShiftL, _, bShiftL, _) = Image.getRgba8 (imgShift, 3, 4)

      (* 2. Normal map perturbs normals in RenderNormals & RenderPbr *)
      val imgNrmFlat = rast (mkMat (NONE, NONE, MeshScene.AlphaOpaque, (1.0, 1.0, 1.0, 1.0)), MeshRender.RenderNormals)
      val imgNrmMapped = rast (mkMat (NONE, SOME normalTexInfo, MeshScene.AlphaOpaque, (1.0, 1.0, 1.0, 1.0)), MeshRender.RenderNormals)
      val (rnFlat, _, _, _) = Image.getRgba8 (imgNrmFlat, 8, 8)
      val (rnMap, _, _, _) = Image.getRgba8 (imgNrmMapped, 8, 8)

      (* 3. AlphaMask discards bottom half (a=0.1 < 0.5) to background black while keeping top half *)
      val imgMask = rast (mkMat (SOME baseTexInfo, NONE, MeshScene.AlphaMask 0.5, (1.0, 1.0, 1.0, 1.0)), MeshRender.RenderPbr)
      val (rmTop, _, _, amTop) = Image.getRgba8 (imgMask, 3, 3)
      val (rmBot, gmBot, bmBot, _) = Image.getRgba8 (imgMask, 3, 13)

      (* 4. AlphaBlend composites translucent green foreground quad over opaque blue background quad *)
      val bgMat = mkMat (NONE, NONE, MeshScene.AlphaOpaque, (0.0, 0.0, 0.9, 1.0))
      val fgMat = mkMat (NONE, NONE, MeshScene.AlphaBlend, (0.0, 0.9, 0.0, 0.5))
      val fgQuad = Mesh.withMaterialIds (quad, SOME (Vector.fromList [1, 1]))
      val blendScene : MeshScene.scene = {
        name = NONE,
        meshes = Vector.fromList [bgQuad, fgQuad],
        materials = Vector.fromList [bgMat, fgMat],
        images = Vector.fromList [],
        textures = Vector.fromList [],
        samplers = Vector.fromList [],
        cameras = Vector.fromList [],
        lights = Vector.fromList [],
        nodes = Vector.fromList [
          {
            name = SOME "bg", transform = MeshScene.identityTransform,
            children = Vector.fromList [], meshIndex = SOME 0, skinIndex = NONE,
            cameraIndex = NONE, lightIndex = NONE, morphWeights = NONE, instanceTransforms = NONE
          },
          {
            name = SOME "fg", transform = MeshScene.identityTransform,
            children = Vector.fromList [], meshIndex = SOME 1, skinIndex = NONE,
            cameraIndex = NONE, lightIndex = NONE, morphWeights = NONE, instanceTransforms = NONE
          }
        ],
        roots = Vector.fromList [0, 1],
        skins = Vector.fromList [],
        animations = Vector.fromList []
      }
      val imgBlend = MeshRender.rasterizeScene {
        width = 12, height = 12, supersample = 1, camera = cam,
        background = SOME Color.black, skyColor = Color.white,
        groundColor = Color.white, envIntensity = 1.0,
        mode = MeshRender.RenderPbr, tonemap = MeshRender.TonemapLinear,
        exposure = 1.0, hdrOutput = false, backfaceCull = false
      } {scene = blendScene, pose = MeshScene.restPose blendScene, images = Vector.fromList []}
      val (rb, gb, bb, _) = Image.getRgba8 (imgBlend, 6, 6)
      val imgBgOnly = MeshRender.rasterizeMesh {
        width = 12, height = 12, supersample = 1, camera = cam,
        background = SOME Color.black, skyColor = Color.white,
        groundColor = Color.white, envIntensity = 1.0,
        mode = MeshRender.RenderPbr, tonemap = MeshRender.TonemapLinear,
        exposure = 1.0, hdrOutput = false, backfaceCull = false
      } {mesh = bgQuad, material = bgMat, images = Vector.fromList []}
      val (_, gbOnly, bbOnly, _) = Image.getRgba8 (imgBgOnly, 6, 6)
    in
      check ("KHR_texture_transform offset shifts sampled color from red to blue",
        Word8.toInt rBaseL > Word8.toInt bBaseL
        andalso Word8.toInt bShiftL > Word8.toInt rShiftL);
      check ("normalTexture perturbs surface normal in RenderNormals",
        Word8.toInt rnMap > Word8.toInt rnFlat + 40);
      check ("AlphaMask discards low-alpha fragments to background and keeps high-alpha fragments",
        Word8.toInt rmTop > 50 andalso Word8.toInt amTop = 255
        andalso Word8.toInt rmBot = 0 andalso Word8.toInt gmBot = 0 andalso Word8.toInt bmBot = 0);
      check ("AlphaBlend composites translucent green foreground over opaque blue background",
        Word8.toInt gb > Word8.toInt gbOnly + 50
        andalso Word8.toInt bb < Word8.toInt bbOnly - 20
        andalso Word8.toInt gb > Word8.toInt rb + 40
        andalso Word8.toInt bb > Word8.toInt rb + 40)
    end

  fun testSceneLightsAndDeterministicSeed () =
    let
      val quad = makeFrontQuad (1.0, 0.0)
      val cam = frontOrthoCam 1.0
      val whiteMat = MeshScene.defaultMaterial
      val redDirLight = MeshScene.LightDirectional {
        name = SOME "sun", color = (1.0, 0.05, 0.05), intensity = 3.0
      }
      val sc : MeshScene.scene = {
        name = NONE,
        meshes = Vector.fromList [quad],
        materials = Vector.fromList [whiteMat],
        images = Vector.fromList [],
        textures = Vector.fromList [],
        samplers = Vector.fromList [],
        cameras = Vector.fromList [],
        lights = Vector.fromList [redDirLight],
        nodes = Vector.fromList [
          {
            name = SOME "quad", transform = MeshScene.identityTransform,
            children = Vector.fromList [], meshIndex = SOME 0, skinIndex = NONE,
            cameraIndex = NONE, lightIndex = NONE, morphWeights = NONE, instanceTransforms = NONE
          },
          {
            name = SOME "light",
            transform = MeshScene.TransformTrs {
              translation = G3.vec3 (0.0, 0.0, 2.0),
              rotation = G3.quatIdentity,
              scale = G3.vec3 (1.0, 1.0, 1.0)
            },
            children = Vector.fromList [], meshIndex = NONE, skinIndex = NONE,
            cameraIndex = NONE, lightIndex = SOME 0, morphWeights = NONE, instanceTransforms = NONE
          }
        ],
        roots = Vector.fromList [0, 1],
        skins = Vector.fromList [],
        animations = Vector.fromList []
      }
      val pose = MeshScene.restPose sc
      val rastCfg : MeshRender.raster_config = {
        width = 10, height = 10, supersample = 1, camera = cam,
        background = SOME Color.black, skyColor = Color.black,
        groundColor = Color.black, envIntensity = 0.0,
        mode = MeshRender.RenderPbr, tonemap = MeshRender.TonemapLinear,
        exposure = 1.0, hdrOutput = true, backfaceCull = false
      }
      fun rtCfg seed : MeshRender.raytrace_config = {
        width = 8, height = 8, samplesPerPixel = 2, maxBounces = 2,
        aoSamples = 2, aoRadius = 0.5, softShadowRadius = 0.05,
        camera = cam, background = Color.black, skyColor = Color.black,
        groundColor = Color.black, envIntensity = 0.0,
        tonemap = MeshRender.TonemapLinear, exposure = 1.0,
        hdrOutput = true, seed = seed
      }
      val imgRast = MeshRender.rasterizeScene rastCfg {
        scene = sc, pose = pose, images = Vector.fromList []
      }
      val imgRt1 = MeshRender.rayTraceScene (rtCfg 0w12345) {
        scene = sc, pose = pose, images = Vector.fromList []
      }
      val imgRt2 = MeshRender.rayTraceScene (rtCfg 0w12345) {
        scene = sc, pose = pose, images = Vector.fromList []
      }
      val (rr, rg, rb) = meanRgbF64 imgRast
      val (tr, tg, tb) = meanRgbF64 imgRt1
    in
      check ("rasterizeScene and rayTraceScene respond to red directional punctual light",
        rr > rb * 5.0 andalso rr > rg * 5.0
        andalso tr > tb * 5.0 andalso tr > tg * 5.0);
      check ("rayTraceScene with identical seed is pixel-for-pixel deterministic",
        imagesByteEqual (imgRt1, imgRt2))
    end

  fun testTurntableAndAnimation () =
    let
      (* Asymmetric translated box so turntable rotation visibly moves it *)
      val box = Mesh.transform (
        G3.translate4 (0.4, 0.0, 0.0),
        MeshPrim.box {width = 0.6, height = 0.6, depth = 0.6})
      val ch : MeshScene.anim_channel = {
        targetNode = 0,
        path = MeshScene.AnimTranslation,
        interp = MeshScene.AnimLinear,
        times = RealVector.fromList [0.0, 1.0],
        values = RealVector.fromList [~0.8, 0.0, 0.0, 0.8, 0.0, 0.0]
      }
      val sc0 = MeshScene.fromMesh box
      val sc : MeshScene.scene = {
        name = #name sc0, meshes = #meshes sc0, materials = #materials sc0,
        images = #images sc0, textures = #textures sc0, samplers = #samplers sc0,
        cameras = #cameras sc0, lights = #lights sc0, nodes = #nodes sc0,
        roots = #roots sc0, skins = #skins sc0,
        animations = Vector.fromList [{name = SOME "slide", channels = Vector.fromList [ch]}]
      }
      val pose = MeshScene.restPose sc
      val cam = MeshDraw.autoOrbitCamera {
        azimuthDeg = 0.0, elevationDeg = 15.0, aspect = 1.0,
        fovYRad = SOME (Math.pi / 4.0), margin = 1.3
      } (MeshScene.bounds pose sc)
      val base = MeshRender.defaultRasterConfig cam
      val rc : MeshRender.raster_config = {
        width = 12, height = 12, supersample = 1, camera = cam,
        background = SOME Color.white, skyColor = #skyColor base,
        groundColor = #groundColor base, envIntensity = 1.0,
        mode = MeshRender.RenderPbr, tonemap = MeshRender.TonemapAces,
        exposure = 1.0, hdrOutput = false, backfaceCull = true
      }

      val ttFrames = MeshRender.renderTurntable {
        baseConfig = rc, frames = 3, elevationDeg = 20.0, margin = 1.25
      } {scene = sc, pose = pose, images = Vector.fromList []}
      val animFrames = MeshRender.renderAnimation {
        baseConfig = rc, animIndex = 0, startSec = 0.0, endSec = 1.0, frames = 3
      } {scene = sc, images = Vector.fromList []}
    in
      check ("renderTurntable produces 3 distinct orbit frames",
        List.length ttFrames = 3
        andalso List.all (fn img => Image.width img = 12 andalso Image.height img = 12) ttFrames
        andalso not (imagesByteEqual (List.nth (ttFrames, 0), List.nth (ttFrames, 1))));
      check ("renderAnimation evaluates channel over [startSec, endSec] producing distinct frames",
        List.length animFrames = 3
        andalso List.all (fn img => Image.width img = 12 andalso Image.height img = 12) animFrames
        andalso not (imagesByteEqual (List.nth (animFrames, 0), List.nth (animFrames, 2))));
      Expect.raises ("renderTurntable rejects frames < 0", isInvalidAttr, fn () =>
        MeshRender.renderTurntable {
          baseConfig = rc, frames = ~1, elevationDeg = 20.0, margin = 1.2
        } {scene = sc, pose = pose, images = Vector.fromList []});
      Expect.raises ("renderAnimation rejects out-of-bounds animIndex", isInvalidIndex, fn () =>
        MeshRender.renderAnimation {
          baseConfig = rc, animIndex = 3, startSec = 0.0, endSec = 1.0, frames = 2
        } {scene = sc, images = Vector.fromList []})
    end

  fun allPixelsFinite (img : Image.t) : bool =
    let
      val w = Image.width img
      val h = Image.height img
      fun loopY y =
        if y >= h then true
        else
          let
            fun loopX x =
              if x >= w then true
              else
                let val (r, g, b, a) = Image.getChannelsF64 (img, x, y)
                in
                  Real.isFinite r andalso Real.isFinite g
                  andalso Real.isFinite b andalso Real.isFinite a
                  andalso loopX (x + 1)
                end
          in
            loopX 0 andalso loopY (y + 1)
          end
    in
      loopY 0
    end

  fun testHardeningRegressions () =
    let
      val nan = 0.0 / 0.0
      val posInf = 1.0 / 0.0
      val quad = makeFrontQuad (1.0, 0.0)
      val bvh = MeshBvh.build MeshBvh.defaultMode quad
      val cam = frontOrthoCam 1.0

      (* 1. OOM / Int overflow caps reject oversized width*height cleanly *)
      val hugeRc : MeshRender.raster_config = {
        width = 100000, height = 100000, supersample = 4, camera = cam,
        background = SOME Color.black, skyColor = Color.white, groundColor = Color.black,
        envIntensity = 1.0, mode = MeshRender.RenderPbr, tonemap = MeshRender.TonemapAces,
        exposure = 1.0, hdrOutput = false, backfaceCull = true
      }
      val hugeRt : MeshRender.raytrace_config = {
        width = 100000, height = 100000, samplesPerPixel = 1, maxBounces = 1,
        aoSamples = 0, aoRadius = 0.5, softShadowRadius = 0.0, camera = cam,
        background = Color.black, skyColor = Color.white, groundColor = Color.black,
        envIntensity = 1.0, tonemap = MeshRender.TonemapAces, exposure = 1.0,
        hdrOutput = false, seed = 0w1
      }

      (* 2. Degenerate cameras (near <= 0, fov = 0, NaN eye) raise MeshError.InvalidAttribute *)
      val badCamNear : G3.camera = {
        eye = G3.pt3 (0.0, 0.0, 3.0), target = G3.origin3, up = G3.unitY,
        projection = G3.Perspective {fovYRad = 0.8, aspect = 1.0, near = ~0.1, far = 10.0}
      }
      val badCamFov : G3.camera = {
        eye = G3.pt3 (0.0, 0.0, 3.0), target = G3.origin3, up = G3.unitY,
        projection = G3.Perspective {fovYRad = 0.0, aspect = 1.0, near = 0.1, far = 10.0}
      }
      val badCamNan : G3.camera = {
        eye = G3.pt3 (nan, 0.0, 3.0), target = G3.origin3, up = G3.unitY,
        projection = G3.Perspective {fovYRad = 0.8, aspect = 1.0, near = 0.1, far = 10.0}
      }
      fun rcWithCam c : MeshRender.raster_config = {
        width = 8, height = 8, supersample = 1, camera = c,
        background = SOME Color.black, skyColor = Color.white, groundColor = Color.black,
        envIntensity = 1.0, mode = MeshRender.RenderPbr, tonemap = MeshRender.TonemapAces,
        exposure = 1.0, hdrOutput = false, backfaceCull = false
      }
      fun rtWithCam c : MeshRender.raytrace_config = {
        width = 6, height = 6, samplesPerPixel = 1, maxBounces = 1,
        aoSamples = 0, aoRadius = 0.5, softShadowRadius = 0.0, camera = c,
        background = Color.black, skyColor = Color.white, groundColor = Color.black,
        envIntensity = 1.0, tonemap = MeshRender.TonemapAces, exposure = 1.0,
        hdrOutput = false, seed = 0w1
      }

      (* 3. Extreme PBR params, huge UVs (1e20), NaN HDR texture, negative/Inf lights *)
      val hugeUvRaw = Mesh.toRaw quad
      val hugeUvQuad = Mesh.fromRaw {
        name = #name hugeUvRaw, positions = #positions hugeUvRaw, indices = #indices hugeUvRaw,
        normals = #normals hugeUvRaw, tangents = #tangents hugeUvRaw,
        texcoords0 = SOME (RealVector.fromList [~1.0e20, 1.0e20, 1.0e20, 1.0e20, 1.0e20, ~1.0e20, ~1.0e20, ~1.0e20]),
        texcoords1 = NONE, colors = NONE, joints = NONE, weights = NONE, materialIds = NONE,
        morphTargets = Vector.fromList [], customVertexAttrs = [], customFaceAttrs = []
      }
      val nanHdrTex = Image.tabulate {
        width = 4, height = 4, layout = Image.Float32x4,
        colorSpace = Image.LinearSRgb, alpha = Image.Unassociated
      } (fn (x, _) => if x = 0 then (nan, posInf, ~1.0, 1.0) else (0.5, 0.5, 0.5, 1.0))
      val extremeMat : MeshScene.pbr_material = {
        name = NONE,
        baseColorFactor = (1.0, 1.0, 1.0, 1.0),
        baseColorTexture = SOME {textureIndex = 0, texCoord = 0, scale = 1.0, transform = NONE},
        metallicFactor = 1.0,
        roughnessFactor = 0.0,
        metallicRoughnessTexture = NONE,
        normalTexture = SOME {textureIndex = 0, texCoord = 0, scale = nan, transform = NONE},
        occlusionTexture = NONE,
        emissiveFactor = (1.0, 0.0, 0.0),
        emissiveStrength = posInf,
        emissiveTexture = NONE,
        alphaMode = MeshScene.AlphaOpaque,
        doubleSided = true,
        unlit = false,
        ior = posInf,
        specularFactor = 1.0,
        specularColorFactor = (nan, 2.0, ~1.0),
        transmissionFactor = 0.0,
        clearcoatFactor = 1.0,
        clearcoatRoughnessFactor = 0.0,
        sheenColorFactor = (5.0, nan, ~1.0),
        sheenRoughnessFactor = 0.0
      }
      val nastyScene : MeshScene.scene = {
        name = NONE,
        meshes = Vector.fromList [hugeUvQuad],
        materials = Vector.fromList [extremeMat],
        images = Vector.fromList [],
        textures = Vector.fromList [{name = NONE, imageIndex = 0, samplerIndex = SOME 0}],
        samplers = Vector.fromList [{
          magFilter = SOME MeshScene.FilterLinear,
          minFilter = SOME MeshScene.FilterLinearMipmapLinear,
          wrapS = MeshScene.WrapMirroredRepeat,
          wrapT = MeshScene.WrapRepeat
        }],
        cameras = Vector.fromList [],
        lights = Vector.fromList [
          MeshScene.LightDirectional {name = NONE, color = (~1.0, nan, posInf), intensity = ~5.0},
          MeshScene.LightPoint {name = NONE, color = (1.0, 1.0, 1.0), intensity = posInf, range = SOME nan}
        ],
        nodes = Vector.fromList [
          {name = SOME "q", transform = MeshScene.identityTransform, children = Vector.fromList [],
           meshIndex = SOME 0, skinIndex = NONE, cameraIndex = NONE, lightIndex = NONE,
           morphWeights = NONE, instanceTransforms = NONE},
          {name = SOME "l0", transform = MeshScene.identityTransform, children = Vector.fromList [],
           meshIndex = NONE, skinIndex = NONE, cameraIndex = NONE, lightIndex = SOME 0,
           morphWeights = NONE, instanceTransforms = NONE},
          {name = SOME "l1", transform = MeshScene.identityTransform, children = Vector.fromList [],
           meshIndex = NONE, skinIndex = NONE, cameraIndex = NONE, lightIndex = SOME 1,
           morphWeights = NONE, instanceTransforms = NONE}
        ],
        roots = Vector.fromList [0, 1, 2],
        skins = Vector.fromList [],
        animations = Vector.fromList []
      }
      val pose = MeshScene.restPose nastyScene
      val imgs = Vector.fromList [SOME nanHdrTex]
      val rastPbr = MeshRender.rasterizeScene (rcWithCam cam) {scene = nastyScene, pose = pose, images = imgs}
      val rastUv = MeshRender.rasterizeMesh {
        width = 8, height = 8, supersample = 1, camera = cam,
        background = SOME Color.black, skyColor = Color.white, groundColor = Color.black,
        envIntensity = 1.0, mode = MeshRender.RenderUvChecker, tonemap = MeshRender.TonemapReinhard,
        exposure = 1.0, hdrOutput = false, backfaceCull = false
      } {mesh = hugeUvQuad, material = extremeMat, images = imgs}
      val rtImg = MeshRender.rayTraceScene {
        width = 6, height = 6, samplesPerPixel = 1, maxBounces = 200,
        aoSamples = 1, aoRadius = 0.5, softShadowRadius = 0.0, camera = cam,
        background = Color.black, skyColor = Color.white, groundColor = Color.black,
        envIntensity = 1.0, tonemap = MeshRender.TonemapAgx, exposure = 1.0,
        hdrOutput = true, seed = 0w1
      } {scene = nastyScene, pose = pose, images = imgs}
    in
      Expect.raises ("rasterizeMesh rejects OOM/overflow width*height", isInvalidAttr, fn () =>
        MeshRender.rasterizeMesh hugeRc {mesh = quad, material = MeshScene.defaultMaterial, images = Vector.fromList []});
      Expect.raises ("rayTraceMesh rejects OOM/overflow width*height", isInvalidAttr, fn () =>
        MeshRender.rayTraceMesh hugeRt {bvh = bvh, material = MeshScene.defaultMaterial, images = Vector.fromList []});
      Expect.raises ("rasterizeMesh rejects near <= 0 with MeshError.InvalidAttribute", isInvalidAttr, fn () =>
        MeshRender.rasterizeMesh (rcWithCam badCamNear) {mesh = quad, material = MeshScene.defaultMaterial, images = Vector.fromList []});
      Expect.raises ("rasterizeMesh rejects fov = 0 with MeshError.InvalidAttribute", isInvalidAttr, fn () =>
        MeshRender.rasterizeMesh (rcWithCam badCamFov) {mesh = quad, material = MeshScene.defaultMaterial, images = Vector.fromList []});
      Expect.raises ("rayTraceMesh rejects NaN camera eye with MeshError.InvalidAttribute", isInvalidAttr, fn () =>
        MeshRender.rayTraceMesh (rtWithCam badCamNan) {bvh = bvh, material = MeshScene.defaultMaterial, images = Vector.fromList []});
      check ("extreme PBR params, huge UVs, NaN HDR texels, bad lights, and high maxBounces yield all-finite pixels",
        allPixelsFinite rastPbr andalso allPixelsFinite rastUv andalso allPixelsFinite rtImg)
    end

  val tests =
    Test.describe "mesh/draw/render_pbr"
      [Test.it "config-defaults-and-validation" testConfigDefaultsAndValidation,
       Test.it "all-six-render-modes" testAllSixRenderModes,
       Test.it "tonemaps-and-hdr-vs-rgba8" testTonemapsAndHdrVsRgba8,
       Test.it "white-furnace-energy-conservation" testWhiteFurnaceEnergyConservation,
       Test.it "procedural-textures-transform-normal-and-alpha" testProceduralTexturesTransformNormalMapAndAlpha,
       Test.it "scene-lights-and-deterministic-seed" testSceneLightsAndDeterministicSeed,
       Test.it "turntable-and-animation" testTurntableAndAnimation,
       Test.it "hardening-regressions" testHardeningRegressions]
end

structure MeshRenderPbrTestsMain =
  Main (struct val name = "mesh/draw/render_pbr" val tests = MeshRenderPbrTests.tests end)
val () = MeshRenderPbrTestsMain.main ()
