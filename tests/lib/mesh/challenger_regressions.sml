(* libraries: test/unit geom2d geom3d pretty mesh mesh/csg mesh/geom *)
(* Challenger regression tests for M1 Geom2dMesh.triangulatePolygon,
   M8 MeshCsg.corefine / MeshCsg.union, and Wave 8 MeshPointCloud / MeshRepl edge cases. *)
structure MeshChallengerRegressions =
struct
  val check = Expect.that

  fun triangulatedArea (pts : Geom2d.point vector, tris : (int * int * int) vector) : real =
    Vector.foldl (fn ((i, j, k), acc) =>
      let
        val a = Vector.sub (pts, i)
        val b = Vector.sub (pts, j)
        val c = Vector.sub (pts, k)
      in
        acc + 0.5 * ((#x b - #x a) * (#y c - #y a) - (#y b - #y a) * (#x c - #x a))
      end) 0.0 tris

  fun testTriangulatePolygonTouchingEdge () =
    let
      val ext = Vector.fromList [
        Geom2d.pt (0.0, 0.0), Geom2d.pt (10.0, 0.0),
        Geom2d.pt (10.0, 10.0), Geom2d.pt (0.0, 10.0)
      ]
      (* Hole rightmost vertex (10, 5) lies strictly on exterior edge (10,0)-(10,10). *)
      val holeExtEdge = Vector.fromList [
        Geom2d.pt (4.0, 4.0), Geom2d.pt (4.0, 6.0), Geom2d.pt (10.0, 5.0)
      ]
      val res1 = Geom2dMesh.triangulatePolygon {
        exterior = ext,
        holes = Vector.fromList [holeExtEdge]
      }
      val area1 = triangulatedArea (#points res1, #triangles res1)
      val ccw1 = Vector.all (fn (i, j, k) =>
        Geom2dMesh.orient2d (
          Vector.sub (#points res1, i),
          Vector.sub (#points res1, j),
          Vector.sub (#points res1, k)) > 0.0) (#triangles res1)

      (* Hole 2 rightmost/leftmost vertex (5, 5) lies on hole 1 edge (5,2)-(5,8). *)
      val h1 = Vector.fromList [
        Geom2d.pt (2.0, 2.0), Geom2d.pt (2.0, 8.0),
        Geom2d.pt (5.0, 8.0), Geom2d.pt (5.0, 2.0)
      ]
      val h2 = Vector.fromList [
        Geom2d.pt (5.0, 5.0), Geom2d.pt (7.0, 6.0), Geom2d.pt (7.0, 4.0)
      ]
      val res2 = Geom2dMesh.triangulatePolygon {
        exterior = ext,
        holes = Vector.fromList [h1, h2]
      }
      val area2 = triangulatedArea (#points res2, #triangles res2)
      val ccw2 = Vector.all (fn (i, j, k) =>
        Geom2dMesh.orient2d (
          Vector.sub (#points res2, i),
          Vector.sub (#points res2, j),
          Vector.sub (#points res2, k)) > 0.0) (#triangles res2)
    in
      check ("hole vertex touching exterior edge preserves area = 94.0",
        ccw1 andalso Real.abs (area1 - 94.0) < 1.0e~9);
      check ("hole vertex touching another hole edge preserves area = 80.0",
        ccw2 andalso Real.abs (area2 - 80.0) < 1.0e~9)
    end

  fun testOverlappingCylindersCorefineAndUnion () =
    let
      val cyl1 = MeshRepair.weldVertices {tolerance = 1.0e~9, preserveAttributes = false}
                   (MeshPrim.cylinder {
                     radiusBottom = 1.0, radiusTop = 1.0, height = 2.0,
                     slices = 16, stacks = 1, capped = true
                   })
      val cyl2 = MeshRepair.weldVertices {tolerance = 1.0e~9, preserveAttributes = false}
                   (Mesh.transform (Geom3d.translate4 (1.0, 0.0, 0.0),
                     MeshPrim.cylinder {
                       radiusBottom = 1.0, radiusTop = 1.0, height = 2.0,
                       slices = 12, stacks = 1, capped = true
                     }))
      val cor = MeshCsg.corefine MeshLimits.default (cyl1, cyl2)
      val repA = MeshRepair.inspect {checkSelfIntersections = false} (#meshA cor)
      val repB = MeshRepair.inspect {checkSelfIntersections = false} (#meshB cor)
      val u = MeshCsg.union (cyl1, cyl2)
      val repU = MeshRepair.inspect {checkSelfIntersections = true} u
    in
      check ("corefine overlapping coplanar-cap cylinders has zero boundary edges",
        #boundaryEdges repA = 0 andalso #boundaryEdges repB = 0
        andalso #nonManifoldEdges repA = 0 andalso #nonManifoldEdges repB = 0);
      check ("union overlapping coplanar-cap cylinders is watertight with zero self-intersections",
        #isWatertight repU andalso #isManifold repU
        andalso #boundaryEdges repU = 0 andalso #nonManifoldEdges repU = 0
        andalso #selfIntersections repU = SOME 0)
    end

  fun testPointCloudAndReplRegressions () =
    let
      (* 1. sampleMeshSurface skips leading zero-area degenerate triangles even at u = 0 *)
      val leadDegMesh = Mesh.fromRaw {
        name = SOME "leading-degen",
        positions = RealVector.fromList [
          0.0, 0.0, 0.0,  1.0, 0.0, 0.0,  0.5, 0.0, 0.0,  0.0, 1.0, 0.0
        ],
        indices = Vector.fromList [
          0, 1, 2,  (* zero-area degenerate leading triangle *)
          0, 1, 3   (* valid unit right triangle with normal +Z *)
        ],
        normals = NONE, tangents = NONE, texcoords0 = NONE, texcoords1 = NONE,
        colors = NONE, joints = NONE, weights = NONE, materialIds = NONE,
        morphTargets = Vector.fromList [],
        customVertexAttrs = [], customFaceAttrs = []
      }
      val sampledDeg = MeshPointCloud.sampleMeshSurface {count = 64, seed = 0w1} leadDegMesh
      val degNormals = valOf (#normals (MeshPointCloud.toRaw sampledDeg))
      val allDegNormalsUnitZ =
        List.all (fn i =>
          Real.abs (RealVector.sub (degNormals, 3 * i + 2) - 1.0) < 1.0e~12)
          (List.tabulate (64, fn i => i))

      (* 2. voxelDownsample handles extreme coord/voxelSize ratios > 2^63 via IntInf *)
      val hugePc = MeshPointCloud.fromPoints (Vector.fromList [
        Geom3d.pt3 (1.0e15, 0.0, 0.0),
        Geom3d.pt3 (1.0e15 + 1.0e~6, 0.0, 0.0),
        Geom3d.pt3 (1.0e15 + 1.0, 0.0, 0.0)
      ])
      val voxHuge = MeshPointCloud.voxelDownsample {voxelSize = 1.0e~5} hugePc

      (* 3. Micro-scale (1e-7) estimateNormals, ballPivoting, screenedPoisson (+ huge samplesPerNode) *)
      val microS = 1.0e~7
      val unitSph = MeshRepair.weldVertices {tolerance = 1.0e~9, preserveAttributes = false}
                      (MeshPrim.icoSphere {radius = 1.0, subdivisions = 2})
      val microSph = Mesh.transform (Geom3d.scale4 (microS, microS, microS), unitSph)
      val microSampled = MeshPointCloud.sampleMeshSurface {count = 200, seed = 0w42} microSph
      val microNoNorms = MeshPointCloud.fromPoints (Vector.tabulate (
        MeshPointCloud.pointCount microSampled, fn i => MeshPointCloud.pointAt (microSampled, i)))
      val microEst = MeshPointCloud.estimateNormals {kNeighbors = 10, orientMst = true} microNoNorms
      val microNorms = valOf (#normals (MeshPointCloud.toRaw microEst))
      val microOutward =
        List.all (fn i =>
          let
            val p = MeshPointCloud.pointAt (microEst, i)
            val d = #x p * RealVector.sub (microNorms, 3 * i)
                  + #y p * RealVector.sub (microNorms, 3 * i + 1)
                  + #z p * RealVector.sub (microNorms, 3 * i + 2)
          in d > 0.0 end) (List.tabulate (MeshPointCloud.pointCount microEst, fn i => i))
      val microBpa = MeshPointCloud.ballPivoting {
        radii = [0.3 * microS, 0.5 * microS], maxAngleRad = 1.2
      } microSampled
      val microPois = MeshPointCloud.screenedPoisson {
        limits = MeshLimits.default, depth = 4, pointWeight = 2.0,
        samplesPerNode = 1.0e20, isoTrimDensity = NONE
      } microSampled
      val microPoisRep = MeshRepair.inspect {checkSelfIntersections = false} microPois

      (* 4. Point-to-Plane ICP: micro-scale (1e-7), off-origin (1e5), & rank-deficient flat plane *)
      val asymBox = MeshPrim.box {width = 2.0, height = 3.0, depth = 5.0}
      val microBox = Mesh.transform (Geom3d.scale4 (microS, microS, microS), asymBox)
      val icpMicroTgt = MeshPointCloud.sampleMeshSurface {count = 200, seed = 0w77} microBox
      val icpMicroSrc = MeshPointCloud.transform (Geom3d.translate4 (0.1 * microS, ~0.05 * microS, 0.08 * microS), icpMicroTgt)
      val icpMicro = MeshPointCloud.icp {
        metric = MeshPointCloud.PointToPlane, maxIterations = 40,
        tolerance = 1.0e~12 * microS, maxCorrespondenceDist = NONE,
        trimFraction = 1.0, initialTransform = Geom3d.identity4
      } {source = icpMicroSrc, target = icpMicroTgt}

      val offBox = Mesh.transform (Geom3d.translate4 (1.0e5, ~1.0e5, 1.0e5), asymBox)
      val icpOffTgt = MeshPointCloud.sampleMeshSurface {count = 200, seed = 0w79} offBox
      val icpOffSrc = MeshPointCloud.transform (Geom3d.translate4 (0.1, ~0.05, 0.08), icpOffTgt)
      val icpOff = MeshPointCloud.icp {
        metric = MeshPointCloud.PointToPlane, maxIterations = 40,
        tolerance = 1.0e~9, maxCorrespondenceDist = NONE,
        trimFraction = 1.0, initialTransform = Geom3d.identity4
      } {source = icpOffSrc, target = icpOffTgt}

      val flatPlane = MeshPrim.plane {width = 4.0, depth = 4.0, segX = 4, segZ = 4}
      val planeTgt = MeshPointCloud.sampleMeshSurface {count = 80, seed = 0w5} flatPlane
      val planeSrc = MeshPointCloud.transform (Geom3d.translate4 (0.0, 0.05, 0.0), planeTgt)
      val icpPlane = MeshPointCloud.icp {
        metric = MeshPointCloud.PointToPlane, maxIterations = 25,
        tolerance = 1.0e~9, maxCorrespondenceDist = NONE,
        trimFraction = 1.0, initialTransform = Geom3d.identity4
      } {source = planeSrc, target = planeTgt}

      (* 5. MeshRepl formats huge macro-scale (1e20) bounds concisely with scientific notation *)
      val macroBox = Mesh.transform (Geom3d.scale4 (1.0e20, 1.0e20, 1.0e20), asymBox)
      val replOut = Pretty.render 80 (MeshRepl.prettyMesh macroBox)
    in
      check ("sampleMeshSurface never picks leading zero-area degenerate triangle",
        allDegNormalsUnitZ);
      check ("voxelDownsample handles coord/voxelSize > 2^63 without Int overflow",
        MeshPointCloud.pointCount voxHuge = 2);
      check ("micro-scale (1e-7) estimateNormals, ballPivoting, and screenedPoisson (huge samplesPerNode) succeed",
        microOutward
        andalso Mesh.triangleCount microBpa > 50
        andalso Mesh.triangleCount microPois > 50
        andalso #isWatertight microPoisRep);
      check ("Point-to-Plane ICP handles micro-scale, off-origin (1e5), & rank-deficient flat plane stably",
        #converged icpMicro andalso #rmse icpMicro < 1.0e~6 * microS
        andalso #converged icpOff andalso #rmse icpOff < 1.0e~6
        andalso Real.isFinite (#rmse icpPlane) andalso #rmse icpPlane < 1.0e~4);
      check ("MeshRepl formats macro-scale 1e20 mesh concisely without huge fixed-point lines",
        String.size replOut > 0 andalso String.size replOut < 250)
    end

  val tests =
    Test.describe "mesh/challenger_regressions"
      [Test.it "triangulatePolygon-hole-touching-edge" testTriangulatePolygonTouchingEdge,
       Test.it "MeshCsg-overlapping-coplanar-cap-cylinders" testOverlappingCylindersCorefineAndUnion,
       Test.it "MeshPointCloud-and-MeshRepl-regressions" testPointCloudAndReplRegressions]
end

structure MeshChallengerRegressionsMain =
  Main (struct val name = "mesh/challenger_regressions" val tests = MeshChallengerRegressions.tests end)
val () = MeshChallengerRegressionsMain.main ()
