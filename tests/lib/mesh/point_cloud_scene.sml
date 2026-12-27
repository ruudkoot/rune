(* libraries: test/unit geom3d pretty mesh mesh/geom *)
(* Unit tests for MeshPointCloud, MeshScene, and MeshRepl. *)
structure MeshPointCloudSceneTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun approxPt3 (eps, p1 : Geom3d.point3, p2 : Geom3d.point3) =
    approx (eps, #x p1, #x p2)
    andalso approx (eps, #y p1, #y p2)
    andalso approx (eps, #z p1, #z p2)

  fun testPointCloudAndReconstruction () =
    let
      val () = ()
      val emptyPc = MeshPointCloud.empty
      val pts = Vector.fromList [
        Geom3d.pt3 (0.0, 0.0, 0.0),
        Geom3d.pt3 (1.0, 0.0, 0.0),
        Geom3d.pt3 (0.0, 1.0, 0.0)
      ]
      val pcPts = MeshPointCloud.fromPoints pts
      val rawBack = MeshPointCloud.toRaw pcPts
      val pcRaw = MeshPointCloud.fromRaw rawBack

      val sph = MeshRepair.weldVertices {tolerance = 1.0e~9, preserveAttributes = false}
                  (MeshPrim.icoSphere {radius = 1.0, subdivisions = 2})
      val pcVerts = MeshPointCloud.fromMeshVertices sph
      val sampled = MeshPointCloud.sampleMeshSurface {count = 250, seed = 0w42} sph

      (* Outliers + filtering *)
      val sampledRaw = MeshPointCloud.toRaw sampled
      val withOutliers = MeshPointCloud.fromRaw {
        positions = RealVector.concat [#positions sampledRaw, RealVector.fromList [50.0, 50.0, 50.0, ~40.0, 30.0, 20.0]],
        normals = NONE, colors = NONE, intensities = NONE, customAttrs = []
      }
      val sor = MeshPointCloud.statisticalOutlierRemoval {kNeighbors = 8, stdRatio = 1.5} withOutliers
      val ror = MeshPointCloud.radiusOutlierRemoval {radius = 0.5, minNeighbors = 3} withOutliers
      val vox = MeshPointCloud.voxelDownsample {voxelSize = 0.4} sampled

      (* Estimate normals + MST orientation *)
      val estPc = MeshPointCloud.estimateNormals {kNeighbors = 10, orientMst = true}
                    (MeshPointCloud.fromPoints (Vector.tabulate (MeshPointCloud.pointCount sampled, fn i => MeshPointCloud.pointAt (sampled, i))))
      val estNormals = valOf (#normals (MeshPointCloud.toRaw estPc))
      val normalsUnit =
        List.all (fn i =>
          let
            val nx = RealVector.sub (estNormals, 3 * i)
            val ny = RealVector.sub (estNormals, 3 * i + 1)
            val nz = RealVector.sub (estNormals, 3 * i + 2)
          in
            approx (1.0e~9, Math.sqrt (nx * nx + ny * ny + nz * nz), 1.0)
          end) (List.tabulate (MeshPointCloud.pointCount estPc, fn i => i))

      (* Ball-Pivoting & Screened Poisson *)
      val bpaMesh = MeshPointCloud.ballPivoting {radii = [0.25, 0.45], maxAngleRad = 1.2} sampled
      val poisMesh = MeshPointCloud.screenedPoisson {
        limits = MeshLimits.default,
        depth = 4,
        pointWeight = 2.0,
        samplesPerNode = 1.0,
        isoTrimDensity = NONE
      } sampled
      val poisRep = MeshRepair.inspect {checkSelfIntersections = false} poisMesh

      (* ICP PointToPoint & PointToPlane on asymmetric 2x3x5 box: recover rigid transform to RMSE < 1e-8 *)
      val asymBox = MeshPrim.box {width = 2.0, height = 3.0, depth = 5.0}
      val icpTarget = MeshPointCloud.sampleMeshSurface {count = 250, seed = 0w99} asymBox
      val qTrue = Geom3d.quatFromAxisAngle (Geom3d.normalize3 (Geom3d.vec3 (0.3, 1.0, ~0.4)), 0.25)
      val xfTrue = Geom3d.mat4Compose {
        translation = Geom3d.vec3 (0.12, ~0.08, 0.15),
        rotation = qTrue,
        scale = Geom3d.vec3 (1.0, 1.0, 1.0)
      }
      val invTrue = valOf (Geom3d.invert4 xfTrue)
      val sourcePc = MeshPointCloud.transform (invTrue, icpTarget)
      val icpP2P = MeshPointCloud.icp {
        metric = MeshPointCloud.PointToPoint,
        maxIterations = 80,
        tolerance = 1.0e~12,
        maxCorrespondenceDist = NONE,
        trimFraction = 1.0,
        initialTransform = Geom3d.identity4
      } {source = sourcePc, target = icpTarget}
      val icpP2Pl = MeshPointCloud.icp {
        metric = MeshPointCloud.PointToPlane,
        maxIterations = 80,
        tolerance = 1.0e~12,
        maxCorrespondenceDist = NONE,
        trimFraction = 1.0,
        initialTransform = Geom3d.identity4
      } {source = sourcePc, target = icpTarget}
    in
      check ("PointCloud construction, access, bounds",
        MeshPointCloud.pointCount emptyPc = 0
        andalso MeshPointCloud.pointCount pcRaw = 3
        andalso approxPt3 (1.0e~12, MeshPointCloud.pointAt (pcRaw, 1), Geom3d.pt3 (1.0, 0.0, 0.0))
        andalso MeshPointCloud.pointCount pcVerts = Mesh.vertexCount sph
        andalso MeshPointCloud.pointCount sampled = 250
        andalso (case MeshPointCloud.bounds sampled of Geom3d.Box3 _ => true | _ => false));
      check ("PointCloud SOR, ROR, and voxelDownsample",
        MeshPointCloud.pointCount sor <= 250
        andalso MeshPointCloud.pointCount ror <= 250
        andalso MeshPointCloud.pointCount vox < 250
        andalso MeshPointCloud.pointCount vox > 10);
      check ("PointCloud estimateNormals unit length", normalsUnit);
      check ("Ball-Pivoting & Screened Poisson produce non-empty meshes (Poisson watertight)",
        Mesh.triangleCount bpaMesh > 100
        andalso Mesh.triangleCount poisMesh > 50
        andalso #isWatertight poisRep);
      check ("ICP PointToPoint & PointToPlane recover rigid transform with RMSE < 1e-8",
        #converged icpP2P andalso #rmse icpP2P < 1.0e~8
        andalso #inlierCount icpP2P = 250
        andalso #converged icpP2Pl andalso #rmse icpP2Pl < 1.0e~8)
    end

  fun testSceneSkinAnimAndRepl () =
    let
      val box = MeshPrim.box {width = 1.0, height = 1.0, depth = 1.0}
      val s0 = MeshScene.fromMesh box
      val s1 = MeshScene.fromMeshWithMaterial (box, MeshScene.defaultMaterial)
      val () = MeshScene.validate MeshLimits.default MeshScene.empty
      val () = MeshScene.validate MeshLimits.default s0

      (* Morph target + 2-joint skin + Step/Linear/CubicSpline animation *)
      val nv = Mesh.vertexCount box
      val morphDeltas = RealVector.tabulate (3 * nv, fn i => if i mod 3 = 1 then 1.0 else 0.0)
      val jointsVec = Vector.tabulate (4 * nv, fn i => if i mod 4 = 0 then 0 else 0)
      val weightsVec = RealVector.tabulate (4 * nv, fn i => if i mod 4 = 0 then 1.0 else 0.0)
      val skinnedMesh = Mesh.fromRaw {
        name = SOME "skinned",
        positions = Mesh.positions box,
        indices = Mesh.indices box,
        normals = Mesh.normals box,
        tangents = NONE,
        texcoords0 = Mesh.texcoords0 box,
        texcoords1 = NONE,
        colors = NONE,
        joints = SOME jointsVec,
        weights = SOME weightsVec,
        materialIds = NONE,
        morphTargets = Vector.fromList [{
          name = SOME "stretchY",
          positionDeltas = morphDeltas,
          normalDeltas = NONE,
          tangentDeltas = NONE
        }],
        customVertexAttrs = [], customFaceAttrs = []
      }

      val nodeJoint : MeshScene.scene_node = {
        name = SOME "joint0",
        transform = MeshScene.TransformTrs {
          translation = Geom3d.vec3 (2.0, 0.0, 0.0),
          rotation = {w = 1.0, x = 0.0, y = 0.0, z = 0.0},
          scale = Geom3d.vec3 (1.0, 1.0, 1.0)
        },
        children = Vector.fromList [],
        meshIndex = NONE, skinIndex = NONE, cameraIndex = NONE, lightIndex = NONE,
        morphWeights = NONE, instanceTransforms = NONE
      }
      val nodeMesh : MeshScene.scene_node = {
        name = SOME "body",
        transform = MeshScene.identityTransform,
        children = Vector.fromList [],
        meshIndex = SOME 0, skinIndex = SOME 0, cameraIndex = SOME 0, lightIndex = SOME 0,
        morphWeights = SOME (Vector.fromList [0.0]),
        instanceTransforms = NONE
      }
      val skin0 : MeshScene.skin = {
        name = SOME "skin0",
        skeletonRoot = SOME 0,
        joints = Vector.fromList [0],
        inverseBindMatrices = Vector.fromList [Geom3d.identity4]
      }
      (* Hermite cubic spline translation from x=2 to x=6 over t=[0, 1] with zero tangents *)
      val anim0 : MeshScene.animation = {
        name = SOME "move",
        channels = Vector.fromList [
          {
            targetNode = 0,
            path = MeshScene.AnimTranslation,
            interp = MeshScene.AnimCubicSpline,
            times = RealVector.fromList [0.0, 1.0],
            values = RealVector.fromList [
              0.0, 0.0, 0.0,  2.0, 0.0, 0.0,  0.0, 0.0, 0.0,
              0.0, 0.0, 0.0,  6.0, 0.0, 0.0,  0.0, 0.0, 0.0
            ]
          },
          {
            targetNode = 1,
            path = MeshScene.AnimWeights,
            interp = MeshScene.AnimLinear,
            times = RealVector.fromList [0.0, 1.0],
            values = RealVector.fromList [0.0, 0.5]
          },
          {
            targetNode = 1,
            path = MeshScene.AnimScale,
            interp = MeshScene.AnimStep,
            times = RealVector.fromList [0.0, 1.0],
            values = RealVector.fromList [1.0, 1.0, 1.0, 1.0, 1.0, 1.0]
          }
        ]
      }
      val sc : MeshScene.scene = {
        name = SOME "anim-scene",
        meshes = Vector.fromList [skinnedMesh],
        materials = Vector.fromList [MeshScene.defaultMaterial],
        images = Vector.fromList [],
        textures = Vector.fromList [],
        samplers = Vector.fromList [MeshScene.defaultSampler],
        cameras = Vector.fromList [MeshScene.CameraPerspective {
          name = SOME "cam", fovYRad = Math.pi / 3.0, aspect = SOME 1.5, zNear = 0.1, zFar = SOME 50.0
        }],
        lights = Vector.fromList [MeshScene.LightDirectional {
          name = SOME "sun", color = (1.0, 1.0, 1.0), intensity = 2.0
        }],
        nodes = Vector.fromList [nodeJoint, nodeMesh],
        roots = Vector.fromList [0, 1],
        skins = Vector.fromList [skin0],
        animations = Vector.fromList [anim0]
      }
      val () = MeshScene.validate MeshLimits.default sc
      val rp = MeshScene.restPose sc
      val poseMid = MeshScene.evaluateAnimation {animIndex = 0, timeSec = 0.5, loop = false} sc
      val poseEnd = MeshScene.evaluateAnimation {animIndex = 0, timeSec = 1.0, loop = false} sc

      val flatMid = MeshScene.flattenToMesh poseMid sc
      val skinMid = MeshScene.evaluateSkin {
        mesh = skinnedMesh,
        skin = SOME skin0,
        pose = poseMid,
        morphWeights = SOME (Vector.fromList [0.5])
      }
      (* M12 gate: rigid-bone skinning (weight 1.0, zero morph weights) matches
         Mesh.transform (worldBone * ibm) vertex-by-vertex on positions and normals < 1e-12 *)
      val rigidRot = Geom3d.quatFromAxisAngle (Geom3d.normalize3 (Geom3d.vec3 (1.0, 2.0, ~1.0)), 0.95)
      val rigidTrs = MeshScene.TransformTrs {
        translation = Geom3d.vec3 (3.0, ~2.5, 4.25),
        rotation = rigidRot,
        scale = Geom3d.vec3 (1.0, 1.0, 1.0)
      }
      val ibm = Geom3d.translate4 (~0.5, 0.25, ~0.75)
      val rigidSkin : MeshScene.skin = {
        name = SOME "rigidSkin",
        skeletonRoot = SOME 0,
        joints = Vector.fromList [0],
        inverseBindMatrices = Vector.fromList [ibm]
      }
      val rigidScene : MeshScene.scene = {
        name = SOME "rigid-skin-scene",
        meshes = Vector.fromList [skinnedMesh],
        materials = Vector.fromList [MeshScene.defaultMaterial],
        images = Vector.fromList [],
        textures = Vector.fromList [],
        samplers = Vector.fromList [],
        cameras = Vector.fromList [],
        lights = Vector.fromList [],
        nodes = Vector.fromList [{
          name = SOME "bone0",
          transform = rigidTrs,
          children = Vector.fromList [],
          meshIndex = NONE, skinIndex = NONE, cameraIndex = NONE, lightIndex = NONE,
          morphWeights = NONE, instanceTransforms = NONE
        }],
        roots = Vector.fromList [0],
        skins = Vector.fromList [rigidSkin],
        animations = Vector.fromList []
      }
      val rigidPose = MeshScene.restPose rigidScene
      val worldBone = Vector.sub (#worldTransforms rigidPose, 0)
      val skinRigid = MeshScene.evaluateSkin {
        mesh = skinnedMesh,
        skin = SOME rigidSkin,
        pose = rigidPose,
        morphWeights = SOME (Vector.fromList [0.0])
      }
      val xformRef = Mesh.transform (Geom3d.mul4 (worldBone, ibm), skinnedMesh)
      val skinPos = Mesh.positions skinRigid
      val refPos = Mesh.positions xformRef
      val skinNorm = valOf (Mesh.normals skinRigid)
      val refNorm = valOf (Mesh.normals xformRef)
      val rigidVertsMatch =
        Mesh.vertexCount skinRigid = nv
        andalso RealVector.length skinPos = 3 * nv
        andalso RealVector.length skinNorm = 3 * nv
        andalso List.all (fn i =>
          approx (1.0e~12, RealVector.sub (skinPos, i), RealVector.sub (refPos, i))
          andalso approx (1.0e~12, RealVector.sub (skinNorm, i), RealVector.sub (refNorm, i)))
          (List.tabulate (3 * nv, fn i => i))
      val scBounds = MeshScene.bounds poseEnd sc
      val gCam = MeshScene.toGeom3dCamera {
        camera = Vector.sub (#cameras sc, 0),
        worldTransform = Vector.sub (#worldTransforms rp, 1),
        aspectFallback = 1.0
      }

      (* Cycle rejection in validate *)
      val cyclicScene : MeshScene.scene = {
        name = NONE, meshes = Vector.fromList [], materials = Vector.fromList [],
        images = Vector.fromList [], textures = Vector.fromList [], samplers = Vector.fromList [],
        cameras = Vector.fromList [], lights = Vector.fromList [],
        nodes = Vector.fromList [
          {name = NONE, transform = MeshScene.identityTransform, children = Vector.fromList [1],
           meshIndex = NONE, skinIndex = NONE, cameraIndex = NONE, lightIndex = NONE,
           morphWeights = NONE, instanceTransforms = NONE},
          {name = NONE, transform = MeshScene.identityTransform, children = Vector.fromList [0],
           meshIndex = NONE, skinIndex = NONE, cameraIndex = NONE, lightIndex = NONE,
           morphWeights = NONE, instanceTransforms = NONE}
        ],
        roots = Vector.fromList [0],
        skins = Vector.fromList [], animations = Vector.fromList []
      }
      val cycleRejected =
        (MeshScene.validate MeshLimits.default cyclicScene; false)
        handle MeshError.MeshError _ => true

      (* MeshRepl pretty printers *)
      val () = MeshRepl.installPrinters ()
      val he = HalfEdge.fromMesh (MeshRepair.weldVertices {tolerance = 1.0e~9, preserveAttributes = false} box)
      val bvh = MeshBvh.build MeshBvh.defaultMode box
      val pm = MeshPrim.polyBox {width = 1.0, height = 1.0, depth = 1.0}
      val pc = MeshPointCloud.fromMeshVertices box
      val rep = MeshRepair.inspect {checkSelfIntersections = false} box
      val replStrings = [
        Pretty.render 80 (MeshRepl.prettyMesh box),
        Pretty.render 80 (MeshRepl.prettyPolyMesh pm),
        Pretty.render 80 (MeshRepl.prettyHalfEdge he),
        Pretty.render 80 (MeshRepl.prettyBvh bvh),
        Pretty.render 80 (MeshRepl.prettyPointCloud pc),
        Pretty.render 80 (MeshRepl.prettyScene sc),
        Pretty.render 80 (MeshRepl.prettyReport rep)
      ]
    in
      check ("MeshScene restPose, Hermite cubic spline midpoint (x=4), skin + morph flattening",
        Mesh.triangleCount (Vector.sub (#meshes s1, 0)) = Mesh.triangleCount box
        andalso Mesh.triangleCount skinMid = Mesh.triangleCount box
        andalso rigidVertsMatch
        andalso (case MeshScene.bounds poseMid sc of
                   Geom3d.Box3 b => approx (1.0e~9, #minX b, 3.5) andalso approx (1.0e~9, #maxX b, 4.5)
                 | Geom3d.EmptyBox3 => false)
        andalso (case scBounds of
                   Geom3d.Box3 b => approx (1.0e~9, #minX b, 5.5) andalso approx (1.0e~9, #maxX b, 6.5)
                 | Geom3d.EmptyBox3 => false)
        andalso Mesh.triangleCount flatMid = Mesh.triangleCount box
        andalso Geom3d.norm3 (Geom3d.diff3 (#target gCam, #eye gCam)) > 0.0);
      check ("MeshScene.validate rejects cyclic node graphs", cycleRejected);
      check ("MeshRepl all 7 pretty printers produce non-empty summaries",
        List.all (fn s => String.size s > 0) replStrings
        andalso !MeshRepl.maxItems > 0)
    end

  fun testSceneAuditRegressions () =
    let
      val box = MeshPrim.box {width = 1.0, height = 1.0, depth = 1.0}
      (* 1. evaluateAnimation with huge timeSec = 1e20 (loop = true), negative wrap, and NaN rejection *)
      val animScene : MeshScene.scene = {
        name = SOME "loop_anim",
        meshes = Vector.fromList [box],
        materials = Vector.fromList [MeshScene.defaultMaterial],
        images = Vector.fromList [],
        textures = Vector.fromList [],
        samplers = Vector.fromList [],
        cameras = Vector.fromList [],
        lights = Vector.fromList [],
        nodes = Vector.fromList [{
          name = SOME "mover",
          transform = MeshScene.identityTransform,
          children = Vector.fromList [],
          meshIndex = SOME 0, skinIndex = NONE, cameraIndex = NONE, lightIndex = NONE,
          morphWeights = NONE, instanceTransforms = NONE
        }],
        roots = Vector.fromList [0],
        skins = Vector.fromList [],
        animations = Vector.fromList [{
          name = SOME "slide",
          channels = Vector.fromList [
            {
              targetNode = 0,
              path = MeshScene.AnimTranslation,
              interp = MeshScene.AnimLinear,
              times = RealVector.fromList [0.0, 2.0],
              values = RealVector.fromList [0.0, 0.0, 0.0,  2.0, 0.0, 0.0]
            },
            {
              targetNode = 0,
              path = MeshScene.AnimRotation,
              interp = MeshScene.AnimLinear,
              times = RealVector.fromList [0.0, 2.0],
              values = RealVector.fromList [0.0, 0.0, 0.0, 1.0,  0.0, 0.0, 0.0, 1.0]
            }
          ]
        }]
      }
      val poseHuge = MeshScene.evaluateAnimation {animIndex = 0, timeSec = 1.0e20, loop = true} animScene
      val poseNeg = MeshScene.evaluateAnimation {animIndex = 0, timeSec = ~0.5, loop = true} animScene
      val nanRejected =
        (ignore (MeshScene.evaluateAnimation {animIndex = 0, timeSec = 0.0 / 0.0, loop = true} animScene); false)
        handle MeshError.MeshError {category = MeshError.Degenerate, ...} => true
      val negBoundsOk =
        case MeshScene.bounds poseNeg animScene of
          Geom3d.Box3 b => approx (1.0e~9, #minX b, 1.0) andalso approx (1.0e~9, #maxX b, 2.0)
        | Geom3d.EmptyBox3 => false
      val hugeBoundsOk =
        case MeshScene.bounds poseHuge animScene of
          Geom3d.Box3 b => approx (1.0e~9, #minX b, ~0.5) andalso approx (1.0e~9, #maxX b, 0.5)
        | Geom3d.EmptyBox3 => false

      (* 2. Deep 500-node hierarchy validated, posed, and flattened iteratively without stack overflow *)
      val chainLen = 500
      val stepTrs = MeshScene.TransformTrs {
        translation = Geom3d.vec3 (1.0, 0.0, 0.0),
        rotation = Geom3d.quatIdentity,
        scale = Geom3d.vec3 (1.0, 1.0, 1.0)
      }
      val chainNodes = Vector.tabulate (chainLen, fn i => {
        name = NONE,
        transform = stepTrs,
        children = if i + 1 < chainLen then Vector.fromList [i + 1] else Vector.fromList [],
        meshIndex = if i + 1 = chainLen then SOME 0 else NONE,
        skinIndex = NONE, cameraIndex = NONE, lightIndex = NONE,
        morphWeights = NONE, instanceTransforms = NONE
      })
      val chainScene : MeshScene.scene = {
        name = SOME "deep_chain",
        meshes = Vector.fromList [box],
        materials = Vector.fromList [MeshScene.defaultMaterial],
        images = Vector.fromList [],
        textures = Vector.fromList [],
        samplers = Vector.fromList [],
        cameras = Vector.fromList [],
        lights = Vector.fromList [],
        nodes = chainNodes,
        roots = Vector.fromList [0],
        skins = Vector.fromList [],
        animations = Vector.fromList []
      }
      val () = MeshScene.validate MeshLimits.unlimited chainScene
      val chainPose = MeshScene.restPose chainScene
      val chainFlat = MeshScene.flattenToMesh chainPose chainScene
      val chainOk =
        Mesh.triangleCount chainFlat = Mesh.triangleCount box
        andalso (case Mesh.bounds chainFlat of
                   Geom3d.Box3 b => approx (1.0e~9, #minX b, 499.5) andalso approx (1.0e~9, #maxX b, 500.5)
                 | Geom3d.EmptyBox3 => false)
    in
      check ("MeshScene.evaluateAnimation handles timeSec=1e20 loop, negative wrap, and rejects NaN",
        hugeBoundsOk andalso negBoundsOk andalso nanRejected);
      check ("MeshScene iterative validate/restPose/flattenToMesh handles 500-node deep chain",
        chainOk)
    end

  val tests =
    Test.describe "mesh/point_cloud_scene"
      [Test.it "MeshPointCloud-filters-normals-recon-icp" testPointCloudAndReconstruction,
       Test.it "MeshScene-skin-anim-validate-and-MeshRepl" testSceneSkinAnimAndRepl,
       Test.it "MeshScene-audit-regressions" testSceneAuditRegressions]
end

structure MeshPointCloudSceneTestsMain =
  Main (struct val name = "mesh/point_cloud_scene" val tests = MeshPointCloudSceneTests.tests end)
val () = MeshPointCloudSceneTestsMain.main ()
