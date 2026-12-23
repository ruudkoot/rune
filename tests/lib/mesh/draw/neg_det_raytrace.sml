(* libraries: test/unit color font geom2d geom3d image mesh *)
(* Regression test for MeshRender.rayTraceScene under negative-determinant
   reflection transforms (det4 < 0, e.g. scale = (~1.0, 1.0, 1.0)). *)
structure MeshDrawNegDetRaytraceTests =
struct
  val check = Expect.that
  structure G3 = Geom3d

  fun makeQuad () : Mesh.t =
    Mesh.fromRaw {
      name = SOME "quad",
      positions = RealVector.fromList [
        ~1.0, ~1.0, 0.0,
         1.0, ~1.0, 0.0,
         1.0,  1.0, 0.0,
        ~1.0,  1.0, 0.0
      ],
      indices = Vector.fromList [0, 1, 2, 0, 2, 3],
      normals = SOME (RealVector.fromList [
        0.0, 0.0, 1.0,
        0.0, 0.0, 1.0,
        0.0, 0.0, 1.0,
        0.0, 0.0, 1.0
      ]),
      tangents = NONE,
      texcoords0 = NONE,
      texcoords1 = NONE,
      colors = NONE,
      joints = NONE,
      weights = NONE,
      materialIds = NONE,
      morphTargets = Vector.fromList [],
      customVertexAttrs = [],
      customFaceAttrs = []
    }

  fun makeScene (mesh : Mesh.t, doubleSided : bool, scaleVec : G3.vec3) : MeshScene.scene =
    let
      val mat : MeshScene.pbr_material = {
        name = NONE,
        baseColorFactor = (0.8, 0.8, 0.8, 1.0),
        baseColorTexture = NONE,
        metallicFactor = 0.0,
        roughnessFactor = 0.5,
        metallicRoughnessTexture = NONE,
        normalTexture = NONE,
        occlusionTexture = NONE,
        emissiveFactor = (0.0, 0.0, 0.0),
        emissiveStrength = 1.0,
        emissiveTexture = NONE,
        alphaMode = MeshScene.AlphaOpaque,
        doubleSided = doubleSided,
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
      val dirLight = MeshScene.LightDirectional {
        name = SOME "sun",
        color = (1.0, 1.0, 1.0),
        intensity = 2.0
      }
    in
      {
        name = NONE,
        meshes = Vector.fromList [mesh],
        materials = Vector.fromList [mat],
        images = Vector.fromList [],
        textures = Vector.fromList [],
        samplers = Vector.fromList [],
        cameras = Vector.fromList [],
        lights = Vector.fromList [dirLight],
        nodes = Vector.fromList [
          {
            name = SOME "mesh",
            transform = MeshScene.TransformTrs {
              translation = G3.vec3 (0.0, 0.0, 0.0),
              rotation = G3.quatIdentity,
              scale = scaleVec
            },
            children = Vector.fromList [],
            meshIndex = SOME 0,
            skinIndex = NONE,
            cameraIndex = NONE,
            lightIndex = NONE,
            morphWeights = NONE,
            instanceTransforms = NONE
          },
          {
            name = SOME "sun",
            transform = MeshScene.TransformTrs {
              translation = G3.vec3 (0.0, 0.0, 3.0),
              rotation = G3.quatIdentity,
              scale = G3.vec3 (1.0, 1.0, 1.0)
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
        roots = Vector.fromList [0, 1],
        skins = Vector.fromList [],
        animations = Vector.fromList []
      }
    end

  fun testNegativeDetDoubleSidedQuad () =
    let
      val quad = makeQuad ()
      val scPos = makeScene (quad, true, G3.vec3 (1.0, 1.0, 1.0))
      val scNeg = makeScene (quad, true, G3.vec3 (~1.0, 1.0, 1.0))
      val cam : G3.camera = {
        eye = G3.pt3 (0.0, 0.0, 3.0),
        target = G3.origin3,
        up = G3.unitY,
        projection = G3.Orthographic {
          left = ~1.5, right = 1.5, bottom = ~1.5, top = 1.5, near = 0.1, far = 20.0
        }
      }
      fun rt sc =
        MeshRender.rayTraceScene {
          width = 8, height = 8, samplesPerPixel = 1, maxBounces = 0,
          aoSamples = 0, aoRadius = 0.5, softShadowRadius = 0.0,
          camera = cam, background = Color.black, skyColor = Color.black,
          groundColor = Color.black, envIntensity = 0.0,
          tonemap = MeshRender.TonemapLinear, exposure = 1.0,
          hdrOutput = true, seed = 0w1
        } {scene = sc, pose = MeshScene.restPose sc, images = Vector.fromList []}
      val (rtPosR, _, _, _) = Image.getChannelsF64 (rt scPos, 4, 4)
      val (rtNegR, _, _, _) = Image.getChannelsF64 (rt scNeg, 4, 4)
    in
      check ("rayTraceScene negative-det double-sided quad matches positive-det direct lighting",
        rtPosR > 0.4 andalso Real.abs (rtPosR - rtNegR) < 0.05)
    end

  fun testNegativeDetClosedSphere () =
    let
      val sphere = MeshPrim.uvSphere {radius = 1.0, slices = 12, stacks = 8}
      val scPos = makeScene (sphere, false, G3.vec3 (1.0, 1.0, 1.0))
      val scNeg = makeScene (sphere, false, G3.vec3 (~1.0, 1.0, 1.0))
      val cam = MeshDraw.autoOrbitCamera {
        azimuthDeg = 0.0, elevationDeg = 0.0, aspect = 1.0,
        fovYRad = SOME (Math.pi / 4.0), margin = 1.2
      } (Mesh.bounds sphere)
      fun rt sc =
        MeshRender.rayTraceScene {
          width = 12, height = 12, samplesPerPixel = 1, maxBounces = 0,
          aoSamples = 0, aoRadius = 0.5, softShadowRadius = 0.0,
          camera = cam, background = Color.black, skyColor = Color.black,
          groundColor = Color.black, envIntensity = 0.0,
          tonemap = MeshRender.TonemapLinear, exposure = 1.0,
          hdrOutput = true, seed = 0w1
        } {scene = sc, pose = MeshScene.restPose sc, images = Vector.fromList []}
      val (rtPosR, _, _, _) = Image.getChannelsF64 (rt scPos, 6, 6)
      val (rtNegR, _, _, _) = Image.getChannelsF64 (rt scNeg, 6, 6)
    in
      check ("rayTraceScene negative-det closed sphere matches positive-det direct lighting",
        rtPosR > 0.4 andalso Real.abs (rtPosR - rtNegR) < 0.05)
    end

  val tests =
    Test.describe "mesh/draw/neg_det_raytrace"
      [Test.it "negative-det-double-sided-quad" testNegativeDetDoubleSidedQuad,
       Test.it "negative-det-closed-sphere" testNegativeDetClosedSphere]
end

structure MeshDrawNegDetRaytraceTestsMain =
  Main (struct val name = "mesh/draw/neg_det_raytrace" val tests = MeshDrawNegDetRaytraceTests.tests end)
val () = MeshDrawNegDetRaytraceTestsMain.main ()
