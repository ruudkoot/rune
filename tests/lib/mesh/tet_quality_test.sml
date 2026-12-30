(* libraries: test/unit geom2d geom3d random mesh mesh/geom *)
(* Unit and invariant tests for MeshTetQuality: 3D tetrahedral quality metrics,
   sliver detection, inversion-free 3D Laplacian/SmartLaplacian/SliverOpt
   interior smoothing, and Chew/Si 3D Delaunay circumcenter Steiner refinement. *)
structure MeshTetQualityTests =
struct
  val check = Expect.that
  structure G = Geom3d
  structure H = MeshHull
  structure Q = MeshTetQuality
  structure E = MeshError

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun makePositiveTet (a : G.point3, b : G.point3, c : G.point3, d : G.point3) =
    if G.orient3d (a, b, c, d) >= 0.0 then (a, b, c, d)
    else (a, c, b, d)

  fun testTetMetrics () =
    let
      (* Regular tetrahedron of side sqrt(2) inscribed in unit cube [0,1]^3 *)
      val reg = makePositiveTet (
        G.pt3 (0.0, 0.0, 0.0), G.pt3 (1.0, 1.0, 0.0),
        G.pt3 (1.0, 0.0, 1.0), G.pt3 (0.0, 1.0, 1.0))
      val mReg = Q.tetMetrics {sliverDihedralDeg = 10.0} reg
      val expRegDihedral = Math.acos (1.0 / 3.0) * (180.0 / Math.pi) (* ~70.5288 deg *)
      val expRegRE = Math.sqrt 6.0 / 4.0 (* ~0.612372 *)

      (* Right-angle corner tetrahedron *)
      val rightTet = makePositiveTet (
        G.pt3 (0.0, 0.0, 0.0), G.pt3 (1.0, 0.0, 0.0),
        G.pt3 (0.0, 1.0, 0.0), G.pt3 (0.0, 0.0, 1.0))
      val mRight = Q.tetMetrics {sliverDihedralDeg = 10.0} rightTet
      val expRightMinD = Math.acos (1.0 / Math.sqrt 3.0) * (180.0 / Math.pi) (* ~54.7356 deg *)

      (* Flat sliver tetrahedron: 4 near-coplanar points on unit circle *)
      val sliverTet = makePositiveTet (
        G.pt3 (1.0, 0.0, 0.0), G.pt3 (0.0, 1.0, 0.0),
        G.pt3 (~1.0, 0.0, 0.0), G.pt3 (0.0, ~1.0, 1.0e~3))
      val mSliv = Q.tetMetrics {sliverDihedralDeg = 10.0} sliverTet

      (* Inverted tetrahedron *)
      val (ra, rb, rc, rd) = reg
      val mInv = Q.tetMetrics {sliverDihedralDeg = 10.0} (ra, rc, rb, rd)
    in
      check ("tetMetrics regular tet: vol=1/3, R/l=sqrt(6)/4, AR=1, dihedral~70.53, not sliver",
             approx (1.0e~12, #volume mReg, 1.0 / 3.0)
             andalso approx (1.0e~12, #radiusEdgeRatio mReg, expRegRE)
             andalso approx (1.0e~12, #aspectRatio mReg, 1.0)
             andalso approx (1.0e~10, #minDihedralDeg mReg, expRegDihedral)
             andalso approx (1.0e~10, #maxDihedralDeg mReg, expRegDihedral)
             andalso not (#isSliver mReg));
      check ("tetMetrics right corner tet: vol=1/6, minDihedral~54.74, maxDihedral=90",
             approx (1.0e~12, #volume mRight, 1.0 / 6.0)
             andalso approx (1.0e~10, #minDihedralDeg mRight, expRightMinD)
             andalso approx (1.0e~10, #maxDihedralDeg mRight, 90.0)
             andalso not (#isSliver mRight));
      check ("tetMetrics detects flat sliver tetrahedron",
             #volume mSliv > 0.0
             andalso #minDihedralDeg mSliv < 1.0
             andalso #maxDihedralDeg mSliv > 175.0
             andalso #isSliver mSliv);
      check ("tetMetrics flags inverted tetrahedron as sliver with negative volume",
             #volume mInv < 0.0 andalso #isSliver mInv)
    end

  fun testQualityAndSliverDetection () =
    let
      val cubePts = Vector.fromList [
        G.pt3 (~1.0, ~1.0, ~1.0), G.pt3 (1.0, ~1.0, ~1.0),
        G.pt3 (1.0, 1.0, ~1.0),   G.pt3 (~1.0, 1.0, ~1.0),
        G.pt3 (~1.0, ~1.0, 1.0),  G.pt3 (1.0, ~1.0, 1.0),
        G.pt3 (1.0, 1.0, 1.0),    G.pt3 (~1.0, 1.0, 1.0),
        G.pt3 (0.0, 0.0, 0.0)
      ]
      val cubeMesh = H.delaunay3d cubePts
      val rep = Q.meshQuality {sliverDihedralDeg = 5.0, checkDelaunay = true} cubeMesh

      (* Hand-constructed 1-tet sliver mesh *)
      val sliverMesh : H.tet_mesh = {
        points = Vector.fromList [
          G.pt3 (1.0, 0.0, 0.0), G.pt3 (0.0, 1.0, 0.0),
          G.pt3 (~1.0, 0.0, 0.0), G.pt3 (0.0, ~1.0, ~1.0e~3)
        ],
        tetrahedra = Vector.fromList [(0, 1, 2, 3)],
        boundaryTriangles = Vector.fromList [(0, 2, 1), (0, 1, 3), (1, 2, 3), (2, 0, 3)]
      }
      val slivIdx = Q.detectSlivers {minDihedralDeg = 5.0, maxDihedralDeg = 175.0} sliverMesh
    in
      check ("meshQuality on centered cube: vol=8, positive, Delaunay=true, 0 slivers",
             approx (1.0e~11, #totalVolume rep, 8.0)
             andalso #allPositiveOrientation rep
             andalso #invertedCount rep = 0
             andalso #isDelaunay rep
             andalso #sliverCount rep = 0);
      check ("detectSlivers flags sliver tetrahedron at index 0",
             Vector.length slivIdx = 1 andalso Vector.sub (slivIdx, 0) = 0)
    end

  fun testSmoothTetMesh () =
    let
      (* Cube [-1,1]^3 with an interior vertex pushed right up near corner (1,1,1) *)
      val skewedPts = Vector.fromList [
        G.pt3 (~1.0, ~1.0, ~1.0), G.pt3 (1.0, ~1.0, ~1.0),
        G.pt3 (1.0, 1.0, ~1.0),   G.pt3 (~1.0, 1.0, ~1.0),
        G.pt3 (~1.0, ~1.0, 1.0),  G.pt3 (1.0, ~1.0, 1.0),
        G.pt3 (1.0, 1.0, 1.0),    G.pt3 (~1.0, 1.0, 1.0),
        G.pt3 (0.88, 0.86, 0.84)
      ]
      val base = H.delaunay3d skewedPts
      val q0 = Q.meshQuality {sliverDihedralDeg = 10.0, checkDelaunay = false} base

      val smLap = Q.smoothTetMesh {mode = Q.Laplacian, iterations = 10, relaxation = 0.7, freezeBoundary = true} base
      val smSmart = Q.smoothTetMesh {mode = Q.SmartLaplacian, iterations = 10, relaxation = 0.7, freezeBoundary = true} base
      val smOpt = Q.smoothTetMesh {mode = Q.SliverOpt, iterations = 10, relaxation = 0.7, freezeBoundary = true} base

      val qLap = Q.meshQuality {sliverDihedralDeg = 10.0, checkDelaunay = false} smLap
      val qSmart = Q.meshQuality {sliverDihedralDeg = 10.0, checkDelaunay = false} smSmart
      val qOpt = Q.meshQuality {sliverDihedralDeg = 10.0, checkDelaunay = false} smOpt

      (* Boundary vertices 0..7 must be frozen identically *)
      fun bndPreserved m =
        let
          fun ck i =
            if i >= 8 then true
            else
              G.dist3 (Vector.sub (#points base, i), Vector.sub (#points m, i)) <= 1.0e~15
              andalso ck (i + 1)
        in ck 0 end
    in
      check ("smoothTetMesh preserves volume=8, zero inversions, and frozen boundary across all 3 modes",
             #allPositiveOrientation qLap andalso approx (1.0e~11, #totalVolume qLap, 8.0) andalso bndPreserved smLap
             andalso #allPositiveOrientation qSmart andalso approx (1.0e~11, #totalVolume qSmart, 8.0) andalso bndPreserved smSmart
             andalso #allPositiveOrientation qOpt andalso approx (1.0e~11, #totalVolume qOpt, 8.0) andalso bndPreserved smOpt);
      check ("smoothTetMesh SmartLaplacian & SliverOpt strictly improve minimum dihedral angle",
             #minDihedralDeg qSmart > #minDihedralDeg q0 + 10.0
             andalso #minDihedralDeg qOpt > #minDihedralDeg q0 + 12.0)
    end

  fun testRefineDelaunay3d () =
    let
      (* 1. Elongated box [0, 4] x [0, 1] x [0, 1] (bad initial radius-edge > 2.1, vol=4) *)
      val slabPts = Vector.fromList [
        G.pt3 (0.0, 0.0, 0.0), G.pt3 (4.0, 0.0, 0.0),
        G.pt3 (4.0, 1.0, 0.0), G.pt3 (0.0, 1.0, 0.0),
        G.pt3 (0.0, 0.0, 1.0), G.pt3 (4.0, 0.0, 1.0),
        G.pt3 (4.0, 1.0, 1.0), G.pt3 (0.0, 1.0, 1.0)
      ]
      val slab0 = H.delaunay3d slabPts
      val q0 = Q.meshQuality {sliverDihedralDeg = 5.0, checkDelaunay = true} slab0

      val slabRef = Q.refineDelaunay3d {
        maxRadiusEdgeRatio = 1.6,
        maxVolume = SOME 0.25,
        maxEdgeLength = NONE,
        minDihedralDeg = NONE,
        maxVertices = 400,
        maxTetrahedra = 3000,
        smoothIterations = 0
      } slab0
      val qRef = Q.meshQuality {sliverDihedralDeg = 5.0, checkDelaunay = true} slabRef

      (* 2. Unit cube [0,1]^3 with maxEdgeLength + post-smoothing *)
      val unitCubePts = Vector.fromList [
        G.pt3 (0.0, 0.0, 0.0), G.pt3 (1.0, 0.0, 0.0),
        G.pt3 (1.0, 1.0, 0.0), G.pt3 (0.0, 1.0, 0.0),
        G.pt3 (0.0, 0.0, 1.0), G.pt3 (1.0, 0.0, 1.0),
        G.pt3 (1.0, 1.0, 1.0), G.pt3 (0.0, 1.0, 1.0)
      ]
      val cube0 = H.delaunay3d unitCubePts
      val cubeRef = Q.refineDelaunay3d {
        maxRadiusEdgeRatio = 1.5,
        maxVolume = SOME 0.08,
        maxEdgeLength = SOME 0.85,
        minDihedralDeg = SOME 10.0,
        maxVertices = 300,
        maxTetrahedra = 2500,
        smoothIterations = 3
      } cube0
      val qCube = Q.meshQuality {sliverDihedralDeg = 5.0, checkDelaunay = false} cubeRef

      (* 3. Impossible radius-edge ratio <= 0.65 raises MeshError.Degenerate *)
      val badRatioErr =
        (ignore (Q.refineDelaunay3d {
          maxRadiusEdgeRatio = 0.5,
          maxVolume = NONE,
          maxEdgeLength = NONE,
          minDihedralDeg = NONE,
          maxVertices = 100,
          maxTetrahedra = 500,
          smoothIterations = 0
        } cube0); false)
        handle E.Error {category = E.Degenerate, ...} => true

      (* 4. Over-refinement bomb raises MeshError.LimitExceeded cleanly *)
      val bombErr =
        (ignore (Q.refineDelaunay3d {
          maxRadiusEdgeRatio = 1.5,
          maxVolume = SOME 1.0e~7,
          maxEdgeLength = NONE,
          minDihedralDeg = NONE,
          maxVertices = 25,
          maxTetrahedra = 200,
          smoothIterations = 0
        } cube0); false)
        handle E.Error {category = E.LimitExceeded, ...} => true
    in
      check ("refineDelaunay3d on 4x1x1 slab improves radius-edge <= 1.6, maxVol <= 0.25, exact Delaunay & vol=4",
             #maxRadiusEdgeRatio q0 > 2.0
             andalso #allPositiveOrientation qRef
             andalso #isDelaunay qRef
             andalso approx (1.0e~10, #totalVolume qRef, 4.0)
             andalso #maxRadiusEdgeRatio qRef <= 1.601
             andalso #maxVolume qRef <= 0.2501);
      check ("refineDelaunay3d on unit cube with maxEdge + SliverOpt preserves vol=1, 0 inverted",
             #allPositiveOrientation qCube
             andalso #invertedCount qCube = 0
             andalso approx (1.0e~10, #totalVolume qCube, 1.0)
             andalso #numTetrahedra qCube > #numTetrahedra (Q.meshQuality {sliverDihedralDeg = 5.0, checkDelaunay = false} cube0));
      check ("refineDelaunay3d rejects impossible radius-edge ratio <= 0.65 with Degenerate", badRatioErr);
      check ("refineDelaunay3d caps over-refinement bomb cleanly with LimitExceeded", bombErr)
    end

  val tests =
    Test.describe "mesh/tet_quality"
      [Test.it "tet-metrics" testTetMetrics,
       Test.it "quality-and-slivers" testQualityAndSliverDetection,
       Test.it "smooth-tet-mesh" testSmoothTetMesh,
       Test.it "refine-delaunay-3d" testRefineDelaunay3d]
end

structure MeshTetQualityTestsMain =
  Main (struct val name = "mesh/tet_quality" val tests = MeshTetQualityTests.tests end)
val () = MeshTetQualityTestsMain.main ()
