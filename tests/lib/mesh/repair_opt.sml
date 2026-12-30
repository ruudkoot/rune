(* libraries: test/unit geom3d math/float mesh *)
(* Unit tests for MeshRepair and MeshOpt. *)
structure MeshRepairOptTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun approxPt3 (eps, p1 : Geom3d.point3, p2 : Geom3d.point3) =
    approx (eps, #x p1, #x p2)
    andalso approx (eps, #y p1, #y p2)
    andalso approx (eps, #z p1, #z p2)

  fun testInspectionAndMassProperties () =
    let
      val box = MeshPrim.box {width = 2.0, height = 4.0, depth = 6.0}
      val weldedBox = MeshRepair.weldVertices {tolerance = 1.0e~9, preserveAttributes = false} box
      val repBox = MeshRepair.inspect {checkSelfIntersections = true} weldedBox

      val torus = MeshRepair.weldVertices {tolerance = 1.0e~9, preserveAttributes = false}
                    (MeshPrim.torus {majorRadius = 2.0, minorRadius = 0.5, majorSegments = 16, minorSegments = 10})
      val repTorus = MeshRepair.inspect {checkSelfIntersections = true} torus

      (* Analytical mass properties of 2x4x6 box with density = 2.5:
         V = 48, M = 120, Ixx = M/12*(16+36)=520, Iyy = M/12*(4+36)=400, Izz = M/12*(4+16)=200 *)
      val mpBox = MeshRepair.massProperties {density = 2.5} weldedBox
      val (pm0, pm1, pm2) = #principalMoments mpBox

      (* Rigid transform: translation (3, -5, 7) + arbitrary rotation *)
      val q = Geom3d.quatFromAxisAngle (Geom3d.normalize3 (Geom3d.vec3 (1.0, 2.0, ~3.0)), 0.85)
      val xf = Geom3d.mat4Compose {
        translation = Geom3d.vec3 (3.0, ~5.0, 7.0),
        rotation = q,
        scale = Geom3d.vec3 (1.0, 1.0, 1.0)
      }
      val xfBox = Mesh.transform (xf, weldedBox)
      val mpXf = MeshRepair.massProperties {density = 2.5} xfBox
      val (xpm0, xpm1, xpm2) = #principalMoments mpXf
      val (pa0, pa1, pa2) = #principalAxes mpXf
      val axesOrtho =
        approx (1.0e~11, Geom3d.norm3 pa0, 1.0)
        andalso approx (1.0e~11, Geom3d.norm3 pa1, 1.0)
        andalso approx (1.0e~11, Geom3d.norm3 pa2, 1.0)
        andalso Real.abs (Geom3d.dot3 (pa0, pa1)) < 1.0e~11
        andalso Real.abs (Geom3d.dot3 (pa1, pa2)) < 1.0e~11
        andalso Real.abs (Geom3d.dot3 (pa0, pa2)) < 1.0e~11
    in
      check ("inspect welded box: manifold, watertight, chi=2, genus=0, 0 self-intersections",
        #isManifold repBox andalso #isWatertight repBox andalso #isConsistentlyOriented repBox
        andalso #eulerCharacteristic repBox = 2
        andalso #genus repBox = SOME 0
        andalso #selfIntersections repBox = SOME 0
        andalso #boundaryEdges repBox = 0
        andalso #nonManifoldEdges repBox = 0);
      check ("inspect welded torus: manifold, watertight, chi=0, genus=1",
        #isManifold repTorus andalso #isWatertight repTorus
        andalso #eulerCharacteristic repTorus = 0
        andalso #genus repTorus = SOME 1
        andalso #selfIntersections repTorus = SOME 0);
      check ("Mirtich/Eberly massProperties on 2x4x6 box < 1e-11",
        approx (1.0e~11, MeshRepair.surfaceArea weldedBox, 88.0)
        andalso approx (1.0e~11, MeshRepair.signedVolume weldedBox, 48.0)
        andalso approx (1.0e~11, #surfaceArea mpBox, 88.0)
        andalso approx (1.0e~11, #signedVolume mpBox, 48.0)
        andalso approxPt3 (1.0e~11, #centerOfMass mpBox, Geom3d.origin3)
        andalso approx (1.0e~11, pm0, 200.0)
        andalso approx (1.0e~11, pm1, 400.0)
        andalso approx (1.0e~11, pm2, 520.0)
        andalso approx (1.0e~11, #1 (#1 (#inertiaCentroid mpBox)), 520.0)
        andalso approx (1.0e~11, #2 (#2 (#inertiaCentroid mpBox)), 400.0)
        andalso approx (1.0e~11, #3 (#3 (#inertiaCentroid mpBox)), 200.0));
      check ("Mirtich/Eberly massProperties invariant under rigid transform < 1e-11",
        approx (1.0e~11, #surfaceArea mpXf, 88.0)
        andalso approx (1.0e~11, #signedVolume mpXf, 48.0)
        andalso approxPt3 (1.0e~11, #centerOfMass mpXf, Geom3d.pt3 (3.0, ~5.0, 7.0))
        andalso approx (1.0e~10, xpm0, 200.0)
        andalso approx (1.0e~10, xpm1, 400.0)
        andalso approx (1.0e~10, xpm2, 520.0)
        andalso axesOrtho)
    end

  fun testRepairPipeline () =
    let
      (* Build a mesh with: unreferenced vertex, degenerate triangle, duplicate triangle, flipped winding *)
      val box = MeshRepair.weldVertices {tolerance = 1.0e~9, preserveAttributes = false}
                  (MeshPrim.box {width = 2.0, height = 2.0, depth = 2.0})
      val nt = Mesh.triangleCount box
      val nv = Mesh.vertexCount box
      val pos = RealVector.concat [Mesh.positions box, RealVector.fromList [99.0, 99.0, 99.0]]
      val (a0, b0, c0) = Mesh.triangleIndices (box, 0)
      val restTris = List.tabulate (nt - 1, fn i => Mesh.triangleIndices (box, i + 1))
      (* Flip triangle 0, add duplicate of triangle 1, add degenerate (0,0,1) *)
      val dirtyIdx =
        List.concat (
          [a0, c0, b0] ::
          [a0, c0, b0] ::
          [0, 0, 1] ::
          List.map (fn (x, y, z) => [x, y, z]) restTris)
      val dirty = Mesh.fromRaw {
        name = SOME "dirty",
        positions = pos,
        indices = Vector.fromList dirtyIdx,
        normals = NONE, tangents = NONE, texcoords0 = NONE, texcoords1 = NONE,
        colors = NONE, joints = NONE, weights = NONE, materialIds = NONE,
        morphTargets = Vector.fromList [],
        customVertexAttrs = [], customFaceAttrs = []
      }
      val noDeg = MeshRepair.removeDegenerateFaces {areaEps = 1.0e~12} dirty
      val noDup = MeshRepair.removeDuplicateFaces noDeg
      val noUnref = MeshRepair.removeUnreferencedVertices noDup
      val fixedWind = MeshRepair.fixWinding {orientOutward = true} noUnref

      (* Two disconnected welded solids -> splitConnectedComponents & keepLargestComponent *)
      val bigBox = MeshRepair.weldVertices {tolerance = 1.0e~9, preserveAttributes = false}
                     (MeshPrim.box {width = 4.0, height = 4.0, depth = 4.0})
      val smallTet = MeshRepair.weldVertices {tolerance = 1.0e~9, preserveAttributes = false}
                       (Mesh.transform (Geom3d.translate4 (10.0, 0.0, 0.0),
                          MeshPrim.platonic {solid = MeshPrim.Tetrahedron, radius = 0.5}))
      val twoComps = Mesh.merge [smallTet, bigBox]
      val comps = MeshRepair.splitConnectedComponents twoComps
      val largest = MeshRepair.keepLargestComponent twoComps

      (* Hole filling: remove 2 triangles on a face of subdivided box and fill with Liepa DP *)
      val sph = MeshRepair.weldVertices {tolerance = 1.0e~9, preserveAttributes = false}
                  (MeshPrim.icoSphere {radius = 1.0, subdivisions = 1})
      val keepTris = Vector.tabulate (Mesh.triangleCount sph - 2, fn i => i + 2)
      val punctured = Mesh.extractSubmesh (sph, keepTris)
      val repPunc = MeshRepair.inspect {checkSelfIntersections = false} punctured
      val filled = MeshRepair.fillHoles {maxHoleEdges = 32, fair = true} punctured
      val repFilled = MeshRepair.inspect {checkSelfIntersections = false} filled

      (* Full one-shot repair pipeline *)
      val fullRep = MeshRepair.repair MeshRepair.defaultRepairOptions (Mesh.flipWinding punctured)
    in
      check ("individual repair filters restore clean welded box",
        Mesh.triangleCount noDeg = nt + 1
        andalso Mesh.triangleCount noDup = nt
        andalso Mesh.vertexCount noUnref = nv
        andalso approx (1.0e~11, MeshRepair.signedVolume fixedWind, 8.0));
      check ("splitConnectedComponents & keepLargestComponent",
        List.length comps = 2
        andalso Mesh.triangleCount (hd comps) = 12
        andalso Mesh.triangleCount largest = 12);
      check ("fillHoles closes punctured sphere to watertight manifold",
        not (#isWatertight repPunc)
        andalso #boundaryLoops repPunc = 1
        andalso #isWatertight repFilled
        andalso #isManifold repFilled
        andalso #boundaryEdges repFilled = 0);
      check ("one-shot repair restores watertight outward mesh",
        #isWatertight (#report fullRep)
        andalso MeshRepair.signedVolume (#mesh fullRep) > 3.0)
    end

  fun testMeshOpt () =
    let
      val raw = MeshPrim.icoSphere {radius = 1.0, subdivisions = 2}
      val reindexed = MeshOpt.reindex raw
      val stBefore = MeshOpt.computeCacheStats {cacheSize = 16} reindexed
      val cached = MeshOpt.optimizeVertexCache {cacheSize = 16} reindexed
      val overdrawn = MeshOpt.optimizeOverdraw {threshold = 1.05} cached
      val fetched = MeshOpt.optimizeVertexFetch overdrawn
      val allOpt = MeshOpt.optimizeAll {cacheSize = 16, overdrawThreshold = 1.05} raw
      val stAfter = MeshOpt.computeCacheStats {cacheSize = 16} allOpt

      val meshlets = MeshOpt.buildMeshlets {maxVertices = 64, maxTriangles = 32, coneWeight = 0.5} allOpt
      val triSum = Vector.foldl (fn (ml, acc) => acc + Vector.length (#localTriangles ml)) 0 meshlets
      val capsOk =
        Vector.foldl (fn (ml, ok) =>
          ok
          andalso Vector.length (#vertexIndices ml) <= 64
          andalso Vector.length (#localTriangles ml) <= 32
          andalso #boundRadius ml > 0.0
          andalso Real.isFinite (#coneCutoff ml)) true meshlets
    in
      check ("MeshOpt reindex/cache/overdraw/fetch/all preserve volume & triangle count",
        Mesh.triangleCount cached = Mesh.triangleCount reindexed
        andalso Mesh.triangleCount fetched = Mesh.triangleCount reindexed
        andalso Mesh.triangleCount allOpt = Mesh.triangleCount raw
        andalso approx (1.0e~10, MeshRepair.signedVolume allOpt, MeshRepair.signedVolume raw)
        andalso #acmr stAfter <= #acmr stBefore + 1.0e~9
        andalso #atvr stAfter >= 1.0 - 1.0e~9
        andalso #fetchBytesRatio stAfter >= 1.0 - 1.0e~9);
      check ("MeshOpt buildMeshlets covers all triangles within vertex/tri caps",
        Vector.length meshlets >= 1
        andalso triSum = Mesh.triangleCount allOpt
        andalso capsOk)
    end

  fun testAuditRegressions () =
    let
      val unitCube = MeshRepair.weldVertices {tolerance = 1.0e~9, preserveAttributes = false}
                       (MeshPrim.box {width = 1.0, height = 1.0, depth = 1.0})

      (* 1. signedVolume far from origin has no catastrophic cancellation *)
      val farCube = Mesh.transform (Geom3d.translate4 (1.0e7, 1.0e7, 1.0e7), unitCube)
      val farVol = MeshRepair.signedVolume farCube

      (* 2. massProperties on tiny (1e-12) and huge (1e50) cubes *)
      val tinyCube = Mesh.transform (Geom3d.scale4 (1.0e~12, 1.0e~12, 1.0e~12), unitCube)
      val hugeCube = Mesh.transform (Geom3d.scale4 (1.0e50, 1.0e50, 1.0e50), unitCube)
      val mpTiny = MeshRepair.massProperties {density = 1.0} tinyCube
      val mpHuge = MeshRepair.massProperties {density = 1.0} hugeCube
      val ((tinyIxx, _, _), _, _) = #inertiaCentroid mpTiny
      val ((hugeIxx, _, _), _, _) = #inertiaCentroid mpHuge
      val tinyMassOk =
        approx (1.0e~44, #signedVolume mpTiny, 1.0e~36)
        andalso approx (1.0e~68, tinyIxx, (1.0 / 6.0) * 1.0e~60)
      val hugeMassOk =
        approx (1.0e140, #signedVolume mpHuge, 1.0e150)
        andalso approx (1.0e240, hugeIxx, (1.0 / 6.0) * 1.0e250)

      (* 3. weldVertices at tolerance = 0.0 far from origin and small scale *)
      val rawBox = MeshPrim.box {width = 1.0, height = 1.0, depth = 1.0}
      val farRaw = Mesh.transform (Geom3d.translate4 (1.0e9, 1.0e9, 1.0e9), rawBox)
      val farWelded = MeshRepair.weldVertices {tolerance = 0.0, preserveAttributes = false} farRaw
      val microRaw = Mesh.transform (Geom3d.scale4 (1.0e~10, 1.0e~10, 1.0e~10), rawBox)
      val microWelded = MeshRepair.weldVertices {tolerance = 1.0e~14, preserveAttributes = false} microRaw

      (* 4. fixWinding orients tiny (1e-6) inverted cube outward & flips tangent w *)
      val smallBox = Mesh.computeTangents (Mesh.transform (Geom3d.scale4 (1.0e~6, 1.0e~6, 1.0e~6), unitCube))
      val smallInv = Mesh.flipWinding smallBox
      val tanInv = valOf (Mesh.tangents smallInv)
      val smallFixed = MeshRepair.fixWinding {orientOutward = true} smallInv
      val tanFixed = valOf (Mesh.tangents smallFixed)
      val smallWindOk =
        approx (1.0e~26, MeshRepair.signedVolume smallFixed, 1.0e~18)
        andalso approx (1.0e~12, RealVector.sub (tanFixed, 3), ~(RealVector.sub (tanInv, 3)))

      (* 5. fillHoles skips oversized boundary loop cleanly while filling small hole + fairing *)
      val subCube = MeshRepair.weldVertices {tolerance = 1.0e~9, preserveAttributes = false}
                      (MeshPrim.boxSubdivided {width = 2.0, height = 2.0, depth = 2.0, segX = 2, segY = 2, segZ = 2})
      val nSubT = Mesh.triangleCount subCube
      (* Remove 2 triangles forming a 4-edge hole on +Z face (z = +1, x > 0, y > 0)
         and 4 triangles forming a 6-edge or 8-edge hole on -Z face (z = -1). *)
      val keepList =
        List.filter (fn f =>
          let
            val (p0, p1, p2) = Mesh.trianglePositions (subCube, f)
            val cz = (#z p0 + #z p1 + #z p2) / 3.0
            val cx = (#x p0 + #x p1 + #x p2) / 3.0
            val cy = (#y p0 + #y p1 + #y p2) / 3.0
            val inSmallHole = cz > 0.99 andalso cx > 0.0 andalso cy > 0.0
            val inLargeHole = cz < ~0.99
          in
            not inSmallHole andalso not inLargeHole
          end) (List.tabulate (nSubT, fn i => i))
      val twoHoles = Mesh.extractSubmesh (subCube, Vector.fromList keepList)
      val filledSmallOnly = MeshRepair.fillHoles {maxHoleEdges = 4, fair = true} twoHoles
      val repTwo = MeshRepair.inspect {checkSelfIntersections = false} filledSmallOnly
      (* Large -Z hole has 8 boundary edges; small +Z hole had 4 boundary edges and is now filled! *)
      val selectiveFillOk =
        #boundaryLoops repTwo = 1 andalso #boundaryEdges repTwo = 8

      (* 6. MeshOpt at extreme scales (1e-100 and 1e100) *)
      val tinyOptSrc = Mesh.transform (Geom3d.scale4 (1.0e~100, 1.0e~100, 1.0e~100), rawBox)
      val hugeOptSrc = Mesh.transform (Geom3d.scale4 (1.0e100, 1.0e100, 1.0e100), rawBox)
      val tinyOver = MeshOpt.optimizeOverdraw {threshold = 1.05} tinyOptSrc
      val hugeOver = MeshOpt.optimizeOverdraw {threshold = 1.05} hugeOptSrc
      val tinyMls = MeshOpt.buildMeshlets {maxVertices = 16, maxTriangles = 8, coneWeight = 0.5} tinyOver
      val hugeMls = MeshOpt.buildMeshlets {maxVertices = 16, maxTriangles = 8, coneWeight = 0.5} hugeOver
      val extremeOptOk =
        Mesh.triangleCount tinyOver = 12
        andalso Mesh.triangleCount hugeOver = 12
        andalso Vector.foldl (fn (ml, a) => a + Vector.length (#localTriangles ml)) 0 tinyMls = 12
        andalso Vector.foldl (fn (ml, a) => a + Vector.length (#localTriangles ml)) 0 hugeMls = 12
        andalso Vector.foldl (fn (ml, ok) => ok andalso #boundRadius ml > 0.0 andalso Real.isFinite (#boundRadius ml)) true tinyMls
        andalso Vector.foldl (fn (ml, ok) => ok andalso #boundRadius ml > 0.0 andalso Real.isFinite (#boundRadius ml)) true hugeMls
    in
      check ("signedVolume exact on closed cube translated to (1e7, 1e7, 1e7)",
        approx (1.0e~12, farVol, 1.0));
      check ("massProperties accurate on tiny (1e-12) and huge (1e50) cubes",
        tinyMassOk andalso hugeMassOk);
      check ("weldVertices exact at tol=0 far from origin and small scale",
        Mesh.vertexCount farWelded = 8 andalso Mesh.vertexCount microWelded = 8);
      check ("fixWinding orients tiny (1e-6) inverted cube outward & updates tangent w",
        smallWindOk);
      check ("fillHoles skips oversized 8-edge loop cleanly while filling & fairing 4-edge hole",
        selectiveFillOk);
      check ("MeshOpt optimizeOverdraw & buildMeshlets succeed at 1e-100 and 1e100",
        extremeOptOk)
    end

  val tests =
    Test.describe "mesh/repair_opt"
      [Test.it "inspection-and-massProperties" testInspectionAndMassProperties,
       Test.it "repair-pipeline-and-hole-filling" testRepairPipeline,
       Test.it "MeshOpt-cache-overdraw-fetch-meshlets" testMeshOpt,
       Test.it "audit-regressions" testAuditRegressions]
end

structure MeshRepairOptTestsMain =
  Main (struct val name = "mesh/repair_opt" val tests = MeshRepairOptTests.tests end)
val () = MeshRepairOptTestsMain.main ()
