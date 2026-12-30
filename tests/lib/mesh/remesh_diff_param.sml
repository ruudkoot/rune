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

  fun expectMeshErrorCat (cat : MeshError.category, f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle MeshError.MeshError {category, ...} => category = cat

  fun testScaleInvarianceAndEdgeCases () =
    let
      val unitSph = MeshRepair.weldVertices {tolerance = 1.0e~9, preserveAttributes = false}
                      (MeshPrim.icoSphere {radius = 1.0, subdivisions = 2}) (* 320 tris *)
      val microScale = 1.0e~7
      val macroScale = 1.0e6
      val microSph = Mesh.transform (Geom3d.scale4 (microScale, microScale, microScale), unitSph)
      val macroSph = Mesh.transform (Geom3d.scale4 (macroScale, macroScale, macroScale), unitSph)

      (* 1. MeshDiffGeom scale invariance (1e-7 and 1e6): Gauss-Bonnet & Heat Method *)
      val kMicro = MeshDiffGeom.totalGaussianCurvature microSph
      val kMacro = MeshDiffGeom.totalGaussianCurvature macroSph
      val heatUnit = MeshDiffGeom.prepareHeatSolver {timeFactor = 1.0} unitSph
      val dUnit = MeshDiffGeom.heatDistances (heatUnit, [0])
      val heatMicro = MeshDiffGeom.prepareHeatSolver {timeFactor = 1.0} microSph
      val dMicro = MeshDiffGeom.heatDistances (heatMicro, [0])
      val heatMacro = MeshDiffGeom.prepareHeatSolver {timeFactor = 1.0} macroSph
      val dMacro = MeshDiffGeom.heatDistances (heatMacro, [0])

      fun maxScaledDrift (scale : real, dScaled : RealVector.vector) : real =
        let
          val nv = RealVector.length dUnit
          fun lp (i, mx) =
            if i >= nv then mx
            else
              let
                val refD = RealVector.sub (dUnit, i)
                val normD = RealVector.sub (dScaled, i) / scale
              in lp (i + 1, Real.max (mx, Real.abs (normD - refD))) end
        in lp (0, 0.0) end
      val driftMicro = maxScaledDrift (microScale, dMicro)
      val driftMacro = maxScaledDrift (macroScale, dMacro)

      fun sphereHeatMaxRelErr (sph : Mesh.t, radius : real, dists : RealVector.vector) : real =
        let
          val nv = Mesh.vertexCount sph
          val p0 = Mesh.vertexPos (sph, 0)
          val v0 = Geom3d.normalize3 (Geom3d.vec3 (#x p0, #y p0, #z p0))
          fun lp (i, mx) =
            if i >= nv then mx
            else
              let
                val pi = Mesh.vertexPos (sph, i)
                val vi = Geom3d.normalize3 (Geom3d.vec3 (#x pi, #y pi, #z pi))
                val c = Real.max (~1.0, Real.min (1.0, Geom3d.dot3 (v0, vi)))
                val exact = radius * Math.acos c
                val est = RealVector.sub (dists, i)
                val mx' =
                  if exact > 0.5 * radius then Real.max (mx, Real.abs (est - exact) / exact)
                  else mx
              in lp (i + 1, mx') end
        in lp (0, 0.0) end
      val errMicro = sphereHeatMaxRelErr (microSph, microScale, dMicro)
      val errMacro = sphereHeatMaxRelErr (macroSph, macroScale, dMacro)

      (* 2. True Laplace-Beltrami spectralModes on unit sphere (l(l+1) = 2,2,2,6) + maxIter = 0 *)
      val sphModes = MeshDiffGeom.spectralModes {k = 4, tol = 1.0e~7, maxIter = 500, seed = 0w11} unitSph
      val lam0 = Vector.sub (#eigenvalues sphModes, 0)
      val lam2 = Vector.sub (#eigenvalues sphModes, 2)
      val lam3 = Vector.sub (#eigenvalues sphModes, 3)
      val modesZeroIter = MeshDiffGeom.spectralModes {k = 2, tol = 1.0e~6, maxIter = 0, seed = 0w1} unitSph

      (* 3. Disconnected 2-component mesh for heatDistances (source in comp 0 -> +Inf in comp 1) *)
      val sphShift = Mesh.transform (Geom3d.translate4 (5.0, 0.0, 0.0), unitSph)
      val twoSphs = Mesh.merge [unitSph, sphShift]
      val nvOne = Mesh.vertexCount unitSph
      val heatTwo = MeshDiffGeom.prepareHeatSolver {timeFactor = 1.0} twoSphs
      val dTwo = MeshDiffGeom.heatDistances (heatTwo, [0])
      val comp0Fin =
        List.all (fn i =>
          let val d = RealVector.sub (dTwo, i)
          in Real.isFinite d andalso d >= 0.0 end) (List.tabulate (nvOne, fn i => i))
      val comp1Inf =
        List.all (fn i => Real.== (RealVector.sub (dTwo, nvOne + i), Real.posInf))
          (List.tabulate (nvOne, fn i => i))

      (* 4. Mesh with a degenerate zero-area triangle -> no NaN/Inf in curvature or heat *)
      val degMesh = Mesh.fromRaw {
        name = SOME "with-degen",
        positions = RealVector.fromList [
          0.0, 0.0, 0.0,  1.0, 0.0, 0.0,  0.0, 1.0, 0.0,  0.5, 0.0, 0.0
        ],
        indices = Vector.fromList [0, 1, 2,  0, 3, 1],
        normals = NONE, tangents = NONE, texcoords0 = NONE, texcoords1 = NONE,
        colors = NONE, joints = NONE, weights = NONE, materialIds = NONE,
        morphTargets = Vector.fromList [],
        customVertexAttrs = [], customFaceAttrs = []
      }
      val curvDeg = MeshDiffGeom.curvature degMesh
      val curvDegFin =
        RealVector.foldl (fn (x, ok) => ok andalso Real.isFinite x) true (#gaussian curvDeg)
        andalso RealVector.foldl (fn (x, ok) => ok andalso Real.isFinite x) true (#mean curvDeg)
      val dDeg = MeshDiffGeom.heatDistances (MeshDiffGeom.prepareHeatSolver {timeFactor = 1.0} degMesh, [0])
      val dDegFin = RealVector.foldl (fn (x, ok) => ok andalso Real.isFinite x andalso x >= 0.0) true dDeg

      (* 5. MeshParam scale invariance (1e-7 & 1e6), disk+torus rejection, coincident pin rejection *)
      val planeBase = MeshPrim.plane {width = 2.0, depth = 2.0, segX = 3, segZ = 3}
      val microDisk = Mesh.transform (Geom3d.scale4 (microScale, microScale, microScale), planeBase)
      val macroDisk = Mesh.transform (Geom3d.scale4 (macroScale, macroScale, macroScale), planeBase)
      val lscmMicro = MeshParam.lscm {pinA = NONE, pinB = NONE} microDisk
      val lscmMacro = MeshParam.lscm {pinA = NONE, pinB = NONE} macroDisk
      val dMicroUv = MeshParam.uvDistortion lscmMicro
      val dMacroUv = MeshParam.uvDistortion lscmMacro
      val torusClosed = MeshRepair.weldVertices {tolerance = 1.0e~9, preserveAttributes = false}
                          (MeshPrim.torus {majorRadius = 2.0, minorRadius = 0.5, majorSegments = 12, minorSegments = 8})
      (* disk (chi=1, 1 loop) + torus (chi=0, 0 loops) has total chi=1 and 1 loop, but is NOT a single disk *)
      val diskPlusTorus = Mesh.merge [planeBase, Mesh.transform (Geom3d.translate4 (10.0, 0.0, 0.0), torusClosed)]
      val unwrappedTorus = MeshParam.unwrap {
        angleThresholdRad = 1.2, maxCharts = SOME 1, paddingPx = 2, resolutionPx = 256, allowRotate90 = true
      } torusClosed

      (* 6. MeshRemesh limits DoS, Catmull-Clark smoothing groups, and micro/off-origin scale invariance *)
      val tet = MeshRepair.weldVertices {tolerance = 1.0e~9, preserveAttributes = false}
                  (MeshPrim.platonic {solid = MeshPrim.Tetrahedron, radius = 1.0})
      val pBoxRaw = PolyMesh.toRaw (MeshPrim.polyBox {width = 2.0, height = 2.0, depth = 2.0})
      val pBoxWithSg = PolyMesh.fromRaw {
        name = #name pBoxRaw,
        positions = #positions pBoxRaw,
        normals = #normals pBoxRaw,
        texcoords = #texcoords pBoxRaw,
        colors = #colors pBoxRaw,
        faceOffsets = #faceOffsets pBoxRaw,
        facePositions = #facePositions pBoxRaw,
        faceNormals = #faceNormals pBoxRaw,
        faceTexcoords = #faceTexcoords pBoxRaw,
        faceColors = #faceColors pBoxRaw,
        faceMaterialIds = #faceMaterialIds pBoxRaw,
        faceSmoothingGroups = SOME (Vector.tabulate (PolyMesh.faceCount (MeshPrim.polyBox {width = 2.0, height = 2.0, depth = 2.0}), fn i => i + 1))
      }
      val ccSg = MeshRemesh.subdivideCatmullClark {levels = 1, preserveBoundary = true} pBoxWithSg
      val ccSgOk =
        PolyMesh.faceCount ccSg = 24
        andalso (case #faceSmoothingGroups (PolyMesh.toRaw ccSg) of
                   SOME sgs => Vector.length sgs = 24
                 | NONE => false)

      val offOriginSph = Mesh.transform (Geom3d.translate4 (1.0e6, ~1.0e6, 1.0e6), unitSph)
      val decMicro = MeshRemesh.decimate {
        targetTriangles = SOME 100, maxError = NONE,
        preserveBoundary = true, boundaryWeight = 10.0,
        preserveAttributes = false, attributeWeight = 1.0, checkFoldover = true
      } microSph
      val decOff = MeshRemesh.decimate {
        targetTriangles = SOME 100, maxError = NONE,
        preserveBoundary = true, boundaryWeight = 10.0,
        preserveAttributes = false, attributeWeight = 1.0, checkFoldover = true
      } offOriginSph
      val isoMicro = MeshRemesh.remeshIsotropic {
        targetEdgeLength = 0.5 * microScale, iterations = 2,
        preserveBoundary = true, featureAngleRad = NONE, reproject = true
      } microSph
      val smImpMicro = MeshRemesh.smooth (MeshRemesh.ImplicitMeanCurvature {timeStep = 0.02 * microScale * microScale, iterations = 1}) microSph
      val smBilMicro = MeshRemesh.smooth (MeshRemesh.Bilateral {sigmaC = 0.5 * microScale, sigmaS = 0.5 * microScale, iterations = 1}) microSph
      val microDecRep = MeshRepair.inspect {checkSelfIntersections = false} (#mesh decMicro)
      val offDecRep = MeshRepair.inspect {checkSelfIntersections = false} (#mesh decOff)
      val isoMicroRep = MeshRepair.inspect {checkSelfIntersections = false} isoMicro
    in
      check ("MeshDiffGeom Gauss-Bonnet & Heat Method scale-invariant at 1e-7 and 1e6",
        approx (1.0e~10, kMicro, 4.0 * Math.pi)
        andalso approx (1.0e~10, kMacro, 4.0 * Math.pi)
        andalso driftMicro < 1.0e~10
        andalso driftMacro < 1.0e~10
        andalso errMicro < 0.10
        andalso errMacro < 0.10);
      check ("MeshDiffGeom spectralModes computes true Laplace-Beltrami eigenvalues (~2,2,2,6) & maxIter=0 safe",
        #converged sphModes
        andalso lam0 > 1.7 andalso lam0 < 2.3
        andalso lam2 > 1.7 andalso lam2 < 2.3
        andalso lam3 > 5.0 andalso lam3 < 7.0
        andalso Vector.length (#eigenvalues modesZeroIter) = 2);
      check ("MeshDiffGeom heatDistances handles disconnected components & degenerate zero-area triangles",
        comp0Fin andalso comp1Inf andalso curvDegFin andalso dDegFin);
      check ("MeshParam scale-invariant LSCM/uvDistortion at 1e-7 and 1e6 & rejects non-disk/coincident pins",
        #flippedTriangles dMicroUv = 0 andalso #zeroAreaUvTriangles dMicroUv = 0
        andalso #meanConformalError dMicroUv < 1.0e~6
        andalso #flippedTriangles dMacroUv = 0 andalso #zeroAreaUvTriangles dMacroUv = 0
        andalso #meanConformalError dMacroUv < 1.0e~6
        andalso expectMeshErrorCat (MeshError.Topology, fn () =>
          MeshParam.tutteEmbed {weight = MeshParam.TutteUniform, circleBoundary = true} diskPlusTorus)
        andalso expectMeshErrorCat (MeshError.Degenerate, fn () =>
          MeshParam.lscm {pinA = SOME (0, Geom2d.pt (0.5, 0.5)), pinB = SOME (1, Geom2d.pt (0.5, 0.5))} planeBase)
        andalso #chartCount unwrappedTorus = 1 andalso Mesh.triangleCount (#mesh unwrappedTorus) = Mesh.triangleCount torusClosed);
      check ("MeshRemesh enforces MeshLimits DoS guards on huge subdivision levels & tiny targetEdgeLength",
        expectMeshErrorCat (MeshError.LimitExceeded, fn () => MeshRemesh.subdivideMidpoint {levels = 20} tet)
        andalso expectMeshErrorCat (MeshError.LimitExceeded, fn () => MeshRemesh.subdivideLoop {levels = 20, preserveBoundary = true} tet)
        andalso expectMeshErrorCat (MeshError.LimitExceeded, fn () => MeshRemesh.subdivideSqrt3 {levels = 25} tet)
        andalso expectMeshErrorCat (MeshError.LimitExceeded, fn () => MeshRemesh.subdivideCatmullClark {levels = 20, preserveBoundary = true} pBoxWithSg)
        andalso expectMeshErrorCat (MeshError.LimitExceeded, fn () => MeshRemesh.remeshIsotropic {
          targetEdgeLength = 1.0e~9, iterations = 1, preserveBoundary = true, featureAngleRad = NONE, reproject = false
        } unitSph));
      check ("MeshRemesh Catmull-Clark propagates faceSmoothingGroups & micro/off-origin remesh/smooth work",
        ccSgOk
        andalso #isWatertight microDecRep andalso #collapses decMicro > 0
        andalso #isWatertight offDecRep andalso #collapses decOff > 0
        andalso #isWatertight isoMicroRep andalso #isManifold isoMicroRep
        andalso Mesh.vertexCount smImpMicro = Mesh.vertexCount microSph
        andalso Mesh.vertexCount smBilMicro = Mesh.vertexCount microSph)
    end

  val tests =
    Test.describe "mesh/remesh_diff_param"
      [Test.it "MeshRemesh-decimate-subdivide-remesh-smooth" testRemeshing,
       Test.it "MeshDiffGeom-laplacian-curvature-heat-spectral" testDiffGeom,
       Test.it "MeshParam-tutte-lscm-seams-atlas" testParameterization,
       Test.it "Scale-invariance-limits-topology-regressions" testScaleInvarianceAndEdgeCases]
end

structure MeshRemeshDiffParamTestsMain =
  Main (struct val name = "mesh/remesh_diff_param" val tests = MeshRemeshDiffParamTests.tests end)
val () = MeshRemeshDiffParamTestsMain.main ()
