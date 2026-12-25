(* libraries: test/unit geom2d geom3d math/float sparse mesh mesh/geom *)
(* Unit tests for MeshRemesh, MeshDiffGeom, and MeshParam. *)
structure MeshRemeshDiffParamTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun testRemeshing () =
    let
      val sph = MeshRepair.weldVertices {tolerance = 1.0e~9, preserveAttributes = false}
                  (MeshPrim.icoSphere {radius = 1.0, subdivisions = 2}) (* 320 tris *)
      val decRes = MeshRemesh.decimate {
        targetTriangles = SOME 80,
        maxError = NONE,
        preserveBoundary = true,
        boundaryWeight = 10.0,
        preserveAttributes = false,
        attributeWeight = 1.0,
        checkFoldover = true
      } sph
      val defOpt = MeshRemesh.defaultDecimateOptions
      val decRep = MeshRepair.inspect {checkSelfIntersections = false} (#mesh decRes)

      (* Check zero inverted normals after decimation (all outward against sphere origin) *)
      val faceNormals = Mesh.computeFaceNormals (#mesh decRes)
      val noInverted =
        List.all (fn f =>
          let
            val (a, b, c) = Mesh.trianglePositions (#mesh decRes, f)
            val cen = Geom3d.vec3 ((#x a + #x b + #x c) / 3.0, (#y a + #y b + #y c) / 3.0, (#z a + #z b + #z c) / 3.0)
          in
            Geom3d.dot3 (Vector.sub (faceNormals, f), cen) > 0.0
          end) (List.tabulate (Mesh.triangleCount (#mesh decRes), fn i => i))

      (* Subdivision *)
      val tet = MeshRepair.weldVertices {tolerance = 1.0e~9, preserveAttributes = false}
                  (MeshPrim.platonic {solid = MeshPrim.Tetrahedron, radius = 1.0})
      val loop1 = MeshRemesh.subdivideLoop {levels = 1, preserveBoundary = true} tet
      val sqrt3_1 = MeshRemesh.subdivideSqrt3 {levels = 1} tet
      val mid1 = MeshRemesh.subdivideMidpoint {levels = 1} tet
      val pBox = MeshPrim.polyBox {width = 2.0, height = 2.0, depth = 2.0}
      val cc1 = MeshRemesh.subdivideCatmullClark {levels = 1, preserveBoundary = true} pBox

      (* Isotropic remeshing *)
      val iso = MeshRemesh.remeshIsotropic {
        targetEdgeLength = 0.5,
        iterations = 2,
        preserveBoundary = true,
        featureAngleRad = NONE,
        reproject = true
      } sph
      val isoRep = MeshRepair.inspect {checkSelfIntersections = false} iso

      (* Smoothing modes *)
      val smUnif = MeshRemesh.smooth (MeshRemesh.LaplacianUniform {lambda = 0.25, iterations = 2, preserveBoundary = true}) sph
      val smCot = MeshRemesh.smooth (MeshRemesh.LaplacianCotangent {lambda = 0.1, iterations = 2, preserveBoundary = true}) sph
      val smTaub = MeshRemesh.smooth (MeshRemesh.Taubin {lambda = 0.5, mu = ~0.53, iterations = 4, preserveBoundary = true}) sph
      val smImp = MeshRemesh.smooth (MeshRemesh.ImplicitMeanCurvature {timeStep = 0.02, iterations = 1}) sph
      val smBil = MeshRemesh.smooth (MeshRemesh.Bilateral {sigmaC = 0.5, sigmaS = 0.5, iterations = 1}) sph

      val vOrig = MeshRepair.signedVolume sph
      val vUnif = MeshRepair.signedVolume smUnif
      val vTaub = MeshRepair.signedVolume smTaub
    in
      check ("defaultDecimateOptions valid & QEM decimation hits target without foldovers",
        #checkFoldover defOpt
        andalso Mesh.triangleCount (#mesh decRes) <= 84
        andalso #collapses decRes > 0
        andalso Real.isFinite (#maxCollapseError decRes)
        andalso #isWatertight decRep
        andalso noInverted);
      check ("Loop (4x), Sqrt3 (3x), Midpoint (4x), Catmull-Clark (4x) face counts",
        Mesh.triangleCount loop1 = 16
        andalso Mesh.triangleCount sqrt3_1 = 12
        andalso Mesh.triangleCount mid1 = 16
        andalso PolyMesh.faceCount cc1 = 24
        andalso PolyMesh.isPureQuads cc1);
      check ("remeshIsotropic preserves closed manifold",
        #isWatertight isoRep andalso #isManifold isoRep andalso Mesh.triangleCount iso > 20);
      check ("all 5 smoothing modes run cleanly & Taubin preserves volume better than Laplacian",
        Mesh.vertexCount smCot = Mesh.vertexCount sph
        andalso Mesh.vertexCount smImp = Mesh.vertexCount sph
        andalso Mesh.vertexCount smBil = Mesh.vertexCount sph
        andalso Real.abs (vTaub - vOrig) <= Real.abs (vUnif - vOrig) + 1.0e~6)
    end

  fun testDiffGeom () =
    let
      val sph = MeshRepair.weldVertices {tolerance = 1.0e~9, preserveAttributes = false}
                  (MeshPrim.icoSphere {radius = 1.0, subdivisions = 3}) (* 1280 tris *)
      val torus = MeshRepair.weldVertices {tolerance = 1.0e~9, preserveAttributes = false}
                    (MeshPrim.torus {majorRadius = 2.0, minorRadius = 0.6, majorSegments = 18, minorSegments = 12})

      val lap = MeshDiffGeom.cotangentLaplacian sph
      val nv = Mesh.vertexCount sph
      val ones = RealVector.tabulate (nv, fn _ => 1.0)
      val lOnes = SparseMat.matVecReal (#stiffness lap, ones)
      val lOnesNorm = RealVector.foldl (fn (x, acc) => acc + Real.abs x) 0.0 lOnes
      val massPos = RealVector.foldl (fn (a, ok) => ok andalso a > 0.0) true (#massDiag lap)

      val curvSph = MeshDiffGeom.curvature sph
      val totalKSph = MeshDiffGeom.totalGaussianCurvature sph
      val totalKTorus = MeshDiffGeom.totalGaussianCurvature torus

      (* Crane Heat Method geodesics on refined unit sphere: compare against great-circle angle *)
      val sph4 = MeshRepair.weldVertices {tolerance = 1.0e~9, preserveAttributes = false}
                   (MeshPrim.icoSphere {radius = 1.0, subdivisions = 4})
      val nv4 = Mesh.vertexCount sph4
      val heat = MeshDiffGeom.prepareHeatSolver {timeFactor = 1.0} sph4
      val dists = MeshDiffGeom.heatDistances (heat, [0])
      val p0 = Mesh.vertexPos (sph4, 0)
      val v0 = Geom3d.normalize3 (Geom3d.vec3 (#x p0, #y p0, #z p0))
      val maxRelErr =
        List.foldl (fn (i, mx) =>
          let
            val pi = Mesh.vertexPos (sph4, i)
            val vi = Geom3d.normalize3 (Geom3d.vec3 (#x pi, #y pi, #z pi))
            val c = Real.max (~1.0, Real.min (1.0, Geom3d.dot3 (v0, vi)))
            val exact = Math.acos c
            val est = RealVector.sub (dists, i)
          in
            if exact > 0.5 then Real.max (mx, Real.abs (est - exact) / exact) else mx
          end) 0.0 (List.tabulate (nv4, fn i => i))

      (* Dijkstra geodesics *)
      val dijk = MeshDiffGeom.dijkstraDistances (sph, [0])
      val pathOpt = MeshDiffGeom.dijkstraPath (sph, 0, nv div 2)

      (* Spectral modes & harmonic field on coarse mesh *)
      val sphCoarse = MeshRepair.weldVertices {tolerance = 1.0e~9, preserveAttributes = false}
                        (MeshPrim.icoSphere {radius = 1.0, subdivisions = 1})
      val modes = MeshDiffGeom.spectralModes {k = 4, tol = 1.0e~7, maxIter = 500, seed = 0w11} sphCoarse
      val harm = MeshDiffGeom.harmonicField {constraints = [(0, 0.0), (1, 1.0)]} sphCoarse
      val harmBounded =
        RealVector.foldl (fn (u, ok) => ok andalso u >= ~1.0e~9 andalso u <= 1.0 + 1.0e~9) true harm
    in
      check ("cotangentLaplacian constant nullspace & positive mixed Voronoi areas",
        lOnesNorm < 1.0e~9 andalso massPos
        andalso RealVector.length (#gaussian curvSph) = nv
        andalso RealVector.length (#mean curvSph) = nv);
      check ("Gauss-Bonnet totalGaussianCurvature < 1e-11 on sphere (4pi) & torus (0)",
        approx (1.0e~11, totalKSph, 4.0 * Math.pi)
        andalso approx (1.0e~11, totalKTorus, 0.0));
      check ("Heat Method geodesics within < 2% of exact great-circle distance on unit sphere",
        approx (1.0e~9, RealVector.sub (dists, 0), 0.0)
        andalso maxRelErr < 0.02);
      check ("dijkstraDistances & dijkstraPath valid",
        approx (1.0e~12, RealVector.sub (dijk, 0), 0.0)
        andalso (case pathOpt of
                   SOME gp => Vector.length (#vertices gp) >= 2
                              andalso approx (1.0e~10, #length gp, RealVector.sub (dijk, nv div 2))
                 | NONE => false));
      check ("spectralModes & harmonicField satisfy bounds & constraints",
        #converged modes
        andalso Vector.length (#eigenvalues modes) = 4
        andalso Vector.length (#eigenfunctions modes) = 4
        andalso approx (1.0e~9, RealVector.sub (harm, 0), 0.0)
        andalso approx (1.0e~9, RealVector.sub (harm, 1), 1.0)
        andalso harmBounded)
    end

  fun testParameterization () =
    let
      (* Curved open patch (top hemisphere of subdivided box/plane) *)
      val grid = MeshPrim.plane {width = 3.0, depth = 3.0, segX = 4, segZ = 4}
      (* Perturb Y smoothly to create non-planar 3D surface disk *)
      val pos = Mesh.positions grid
      val nv = Mesh.vertexCount grid
      val warpedPos = RealVector.tabulate (3 * nv, fn idx =>
        let
          val v = idx div 3
          val c = idx mod 3
        in
          if c = 1 then
            let
              val x = RealVector.sub (pos, 3 * v)
              val z = RealVector.sub (pos, 3 * v + 2)
            in
              0.3 * Math.cos x * Math.cos z
            end
          else RealVector.sub (pos, idx)
        end)
      val disk = Mesh.fromRaw {
        name = SOME "curved-disk",
        positions = warpedPos,
        indices = Mesh.indices grid,
        normals = NONE, tangents = NONE, texcoords0 = NONE, texcoords1 = NONE,
        colors = NONE, joints = NONE, weights = NONE, materialIds = NONE,
        morphTargets = Vector.fromList [],
        customVertexAttrs = [], customFaceAttrs = []
      }

      val tUnif = MeshParam.tutteEmbed {weight = MeshParam.TutteUniform, circleBoundary = true} disk
      val tCot = MeshParam.tutteEmbed {weight = MeshParam.TutteCotangent, circleBoundary = false} disk
      val lscmDisk = MeshParam.lscm {pinA = NONE, pinB = NONE} disk

      val dUnif = MeshParam.uvDistortion tUnif
      val dCot = MeshParam.uvDistortion tCot
      val dLscm = MeshParam.uvDistortion lscmDisk

      (* Closed box -> autoSeamCut, packAtlas, unwrap *)
      val box = MeshRepair.weldVertices {tolerance = 1.0e~9, preserveAttributes = false}
                  (MeshPrim.box {width = 2.0, height = 2.0, depth = 2.0})
      val charts = MeshParam.autoSeamCut {angleThresholdRad = 0.7, maxCharts = NONE} box
      val unwrapped = MeshParam.unwrap {
        angleThresholdRad = 0.7,
        maxCharts = NONE,
        paddingPx = 2,
        resolutionPx = 256,
        allowRotate90 = true
      } box
      val packedOnly = MeshParam.packAtlas {
        paddingPx = 2, resolutionPx = 256, allowRotate90 = true
      } (Vector.map (fn ch => MeshParam.lscm {pinA = NONE, pinB = NONE} (#mesh ch)) charts)

      val uvs = valOf (Mesh.texcoords0 (#mesh unwrapped))
      val inUnitSquare =
        RealVector.foldl (fn (u, ok) => ok andalso u >= ~1.0e~9 andalso u <= 1.0 + 1.0e~9) true uvs
    in
      check ("Tutte uniform & cotangent embeddings have 0 flipped UV triangles",
        #flippedTriangles dUnif = 0 andalso #zeroAreaUvTriangles dUnif = 0
        andalso #flippedTriangles dCot = 0 andalso #zeroAreaUvTriangles dCot = 0);
      check ("LSCM produces 0 flipped triangles on topological disk",
        #flippedTriangles dLscm = 0
        andalso #zeroAreaUvTriangles dLscm = 0
        andalso Real.isFinite (#meanConformalError dLscm));
      check ("autoSeamCut, packAtlas, unwrap produce valid non-flipped atlas in [0,1]^2",
        Vector.length charts >= 1
        andalso #chartCount unwrapped = Vector.length charts
        andalso #flippedTriangles (#distortion unwrapped) = 0
        andalso #efficiency packedOnly > 0.0
        andalso #atlasEfficiency (#distortion unwrapped) > 0.0
        andalso inUnitSquare)
    end

  val tests =
    Test.describe "mesh/remesh_diff_param"
      [Test.it "MeshRemesh-decimate-subdivide-remesh-smooth" testRemeshing,
       Test.it "MeshDiffGeom-laplacian-curvature-heat-spectral" testDiffGeom,
       Test.it "MeshParam-tutte-lscm-seams-atlas" testParameterization]
end

structure MeshRemeshDiffParamTestsMain =
  Main (struct val name = "mesh/remesh_diff_param" val tests = MeshRemeshDiffParamTests.tests end)
val () = MeshRemeshDiffParamTestsMain.main ()
