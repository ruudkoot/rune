(* libraries: test/unit geom3d mesh mesh/csg *)
(* Unit tests for MeshImplicit (SDFs, Marching Cubes 33, Dual Contouring,
   voxelization) and MeshCsg (ExactCorefine booleans, VoxelSdf, plane slicing). *)
structure MeshImplicitCsgTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun checkClosedNoSelfIntersections (m : Mesh.t) : bool =
    let
      val rep = MeshRepair.inspect {checkSelfIntersections = true} m
    in
      #boundaryEdges rep = 0
      andalso #selfIntersections rep = SOME 0
    end

  fun checkWatertightManifold (m : Mesh.t) : bool =
    let
      val rep = MeshRepair.inspect {checkSelfIntersections = true} m
    in
      #isWatertight rep andalso #isManifold rep
      andalso #boundaryEdges rep = 0
      andalso #nonManifoldEdges rep = 0
      andalso #selfIntersections rep = SOME 0
    end

  fun testImplicitSdfAndExtraction () =
    let
      val sph = MeshImplicit.sdfSphere {center = Geom3d.origin3, radius = 1.0}
      val bx = MeshImplicit.sdfBox {center = Geom3d.origin3, halfExtents = Geom3d.vec3 (1.0, 1.0, 1.0)}
      val tor = MeshImplicit.sdfTorus {center = Geom3d.origin3, majorRadius = 1.5, minorRadius = 0.5}
      val cap = MeshImplicit.sdfCapsule {a = Geom3d.pt3 (0.0, ~1.0, 0.0), b = Geom3d.pt3 (0.0, 1.0, 0.0), radius = 0.5}

      val u = MeshImplicit.sdfUnion (sph, bx)
      val i = MeshImplicit.sdfIntersect (sph, bx)
      val d = MeshImplicit.sdfDiff (bx, sph)
      val su = MeshImplicit.sdfSmoothUnion 0.25 (sph, bx)
      val si = MeshImplicit.sdfSmoothIntersect 0.25 (sph, bx)
      val sd = MeshImplicit.sdfSmoothDiff 0.25 (bx, sph)

      val dom : Geom3d.box3 = {minX = ~1.6, minY = ~1.6, minZ = ~1.6, maxX = 1.6, maxY = 1.6, maxZ = 1.6}
      val grid = MeshImplicit.sampleSdf {
        limits = MeshLimits.default, bounds = dom, nx = 25, ny = 25, nz = 25
      } sph
      val evalCenter = MeshImplicit.evalGrid (grid, Geom3d.origin3)
      val gradX = MeshImplicit.gradGrid (grid, Geom3d.pt3 (1.0, 0.0, 0.0))

      (* Marching Cubes 33 on sphere SDF *)
      val mcMesh = MeshImplicit.marchingCubes {isoLevel = 0.0} grid
      val mcRep = MeshRepair.inspect {checkSelfIntersections = false} mcMesh
      val mcVol = MeshRepair.signedVolume mcMesh
      val expectedSphVol = 4.0 / 3.0 * Math.pi

      (* Dual Contouring on box SDF (analytical + grid) *)
      fun boxGrad p =
        let
          val eps = 1.0e~4
          val gx = bx (Geom3d.pt3 (#x p + eps, #y p, #z p)) - bx (Geom3d.pt3 (#x p - eps, #y p, #z p))
          val gy = bx (Geom3d.pt3 (#x p, #y p + eps, #z p)) - bx (Geom3d.pt3 (#x p, #y p - eps, #z p))
          val gz = bx (Geom3d.pt3 (#x p, #y p, #z p + eps)) - bx (Geom3d.pt3 (#x p, #y p, #z p - eps))
          val v = Geom3d.vec3 (gx, gy, gz)
        in
          if Geom3d.norm3 v > 1.0e~12 then Geom3d.normalize3 v else Geom3d.unitY
        end
      val dcBox = MeshImplicit.dualContouring {
        limits = MeshLimits.default,
        bounds = dom, nx = 18, ny = 18, nz = 18,
        isoLevel = 0.0, svdThreshold = 0.1,
        evalValue = bx, evalNormal = boxGrad
      }
      val dcRep = MeshRepair.inspect {checkSelfIntersections = false} dcBox
      val dcGrid = MeshImplicit.dualContouringGrid {isoLevel = 0.0, svdThreshold = 0.1} grid
      val dcGridRep = MeshRepair.inspect {checkSelfIntersections = false} dcGrid

      (* meshToSdf & voxelize *)
      val unitBox = MeshRepair.weldVertices {tolerance = 1.0e~9, preserveAttributes = false}
                      (MeshPrim.box {width = 2.0, height = 2.0, depth = 2.0})
      val bvh = MeshBvh.build MeshBvh.defaultMode unitBox
      val sdfFromMesh = MeshImplicit.meshToSdf {
        limits = MeshLimits.default, resolution = 16, padding = 0.3, bounds = NONE
      } bvh
      val vox = MeshImplicit.voxelize {limits = MeshLimits.default, resolution = 10, solid = true} unitBox
      val voxMesh = MeshImplicit.voxelGridToMesh vox
    in
      check ("analytical SDF primitives & CSG combinators",
        approx (1.0e~12, sph Geom3d.origin3, ~1.0)
        andalso approx (1.0e~12, sph (Geom3d.pt3 (2.0, 0.0, 0.0)), 1.0)
        andalso approx (1.0e~12, bx (Geom3d.pt3 (1.5, 0.0, 0.0)), 0.5)
        andalso approx (1.0e~12, tor (Geom3d.pt3 (1.5, 0.0, 0.0)), ~0.5)
        andalso approx (1.0e~12, cap (Geom3d.pt3 (0.0, 0.0, 0.0)), ~0.5)
        andalso u (Geom3d.pt3 (1.0, 1.0, 1.0)) <= 0.0
        andalso i (Geom3d.pt3 (1.0, 1.0, 1.0)) > 0.0
        andalso d (Geom3d.origin3) > 0.0
        andalso su Geom3d.origin3 <= u Geom3d.origin3
        andalso si Geom3d.origin3 >= i Geom3d.origin3
        andalso Real.isFinite (sd Geom3d.origin3));
      check ("sampleSdf, evalGrid, gradGrid",
        approx (0.05, evalCenter, ~1.0)
        andalso Geom3d.dot3 (gradX, Geom3d.unitX) > 0.9);
      check ("Marching Cubes 33 produces watertight manifold sphere",
        #isWatertight mcRep andalso #isManifold mcRep
        andalso #boundaryEdges mcRep = 0 andalso #nonManifoldEdges mcRep = 0
        andalso Real.abs (mcVol - expectedSphVol) < 0.35);
      check ("Dual Contouring (QEF SVD) produces watertight manifold surfaces",
        #isWatertight dcRep andalso #isManifold dcRep
        andalso #boundaryEdges dcRep = 0 andalso #nonManifoldEdges dcRep = 0
        andalso Real.abs (MeshRepair.signedVolume dcBox - 8.0) < 0.2
        andalso #isWatertight dcGridRep andalso #isManifold dcGridRep);
      check ("meshToSdf & voxelize + voxelGridToMesh",
        MeshImplicit.evalGrid (sdfFromMesh, Geom3d.origin3) < ~0.8
        andalso MeshRepair.signedVolume voxMesh > 4.0)
    end

  fun checkCsgPair (label : string, expectManifoldUnion : bool, a : Mesh.t, b : Mesh.t, expInterVol : real) : unit =
    let
      val va = MeshRepair.signedVolume a
      val vb = MeshRepair.signedVolume b
      val mU = MeshCsg.union (a, b)
      val mI = MeshCsg.intersect (a, b)
      val mD = MeshCsg.difference (a, b)
      val mX = MeshCsg.xor (a, b)
      val vu = MeshRepair.signedVolume mU
      val vi = MeshRepair.signedVolume mI
      val vd = MeshRepair.signedVolume mD
      val vx = MeshRepair.signedVolume mX
    in
      check (label ^ ": inclusion-exclusion & boolean volumes < 1e-9",
        approx (1.0e~9, vi, expInterVol)
        andalso approx (1.0e~9, vu, va + vb - vi)
        andalso approx (1.0e~9, vd, va - vi)
        andalso approx (1.0e~9, vx, va + vb - 2.0 * vi));
      check (label ^ ": closed, 0 boundary edges & 0 self-intersections",
        (if expectManifoldUnion then checkWatertightManifold mU else checkClosedNoSelfIntersections mU)
        andalso (expInterVol < 1.0e~12 orelse checkWatertightManifold mI)
        andalso checkWatertightManifold mD
        andalso checkClosedNoSelfIntersections mX)
    end

  fun testExactCsgAndSlicing () =
    let
      fun unitBoxAt (x, y, z) =
        MeshRepair.weldVertices {tolerance = 1.0e~9, preserveAttributes = false}
          (Mesh.transform (Geom3d.translate4 (x, y, z),
             MeshPrim.box {width = 2.0, height = 2.0, depth = 2.0}))

      val boxA = unitBoxAt (0.0, 0.0, 0.0) (* [-1,1]^3, Vol=8 *)
      (* 1. Overlapping box: [0,2] x [0,2] x [0,2] -> intersection [0,1]^3 Vol=1 *)
      val boxOverlap = unitBoxAt (1.0, 1.0, 1.0)
      (* 2. Coplanar face-touching box: [1,3] x [-1,1] x [-1,1] -> Vol(A^B)=0 *)
      val boxFaceTouch = unitBoxAt (2.0, 0.0, 0.0)
      (* 3. Coplanar-shifted overlapping: [0,2] x [-1,1] x [-1,1] -> Vol(A^B)=4 *)
      val boxCoplanarOverlap = unitBoxAt (1.0, 0.0, 0.0)
      (* 4. Edge-grazing box: [1,3] x [1,3] x [-1,1] -> shares edge x=1,y=1, Vol(A^B)=0 *)
      val boxEdgeGraze = unitBoxAt (2.0, 2.0, 0.0)

      val () = checkCsgPair ("overlapping", true, boxA, boxOverlap, 1.0)
      val () = checkCsgPair ("coplanar-touching", true, boxA, boxFaceTouch, 0.0)
      val () = checkCsgPair ("coplanar-overlapping", true, boxA, boxCoplanarOverlap, 4.0)
      val () = checkCsgPair ("edge-grazing", false, boxA, boxEdgeGraze, 0.0)

      (* Corefine *)
      val cor = MeshCsg.corefine MeshLimits.default (boxA, boxOverlap)

      (* CSG expression tree with CsgTransform & CsgOp *)
      val expr = MeshCsg.CsgOp (MeshCsg.Difference, [
        MeshCsg.CsgMesh boxA,
        MeshCsg.CsgTransform (Geom3d.translate4 (1.0, 1.0, 1.0), MeshCsg.CsgMesh boxA)
      ])
      val exprMesh = MeshCsg.evaluate {mode = MeshCsg.ExactCorefine, limits = MeshLimits.default} expr

      (* VoxelSdf fallback *)
      val voxCsg = MeshCsg.boolean {
        operation = MeshCsg.Union,
        mode = MeshCsg.VoxelSdf {resolution = 20, dualContour = true},
        limits = MeshLimits.default
      } (boxA, boxOverlap)

      (* Watertight plane slicing *)
      val cutPlane : Geom3d.plane3 = {normal = Geom3d.normalize3 (Geom3d.vec3 (1.0, 0.3, 0.0)), d = ~0.2}
      val contours = MeshCsg.slicePlane (cutPlane, boxA)
      val splitRes = MeshCsg.splitByPlane {plane = cutPlane, cap = true} boxA
      val clipped = MeshCsg.clipPlane {plane = cutPlane, cap = true} boxA
      val vFront = MeshRepair.signedVolume (#front splitRes)
      val vBack = MeshRepair.signedVolume (#back splitRes)
    in
      check ("corefine produces subdivided meshes and intersection polylines",
        Mesh.triangleCount (#meshA cor) > Mesh.triangleCount boxA
        andalso Mesh.triangleCount (#meshB cor) > Mesh.triangleCount boxOverlap
        andalso not (List.null (#intersectionPolylines cor)));
      check ("CSG expression tree matches difference volume = 7.0",
        approx (1.0e~9, MeshRepair.signedVolume exprMesh, 7.0));
      check ("VoxelSdf CSG fallback produces watertight solid",
        #isWatertight (MeshRepair.inspect {checkSelfIntersections = false} voxCsg)
        andalso Real.abs (MeshRepair.signedVolume voxCsg - 15.0) < 1.0);
      check ("splitByPlane & clipPlane with earcut caps conserve volume = 8.0",
        not (List.null contours)
        andalso not (List.null (#sectionContours splitRes))
        andalso #isWatertight (MeshRepair.inspect {checkSelfIntersections = false} (#front splitRes))
        andalso #isWatertight (MeshRepair.inspect {checkSelfIntersections = false} (#back splitRes))
        andalso approx (1.0e~9, vFront + vBack, 8.0)
        andalso approx (1.0e~9, MeshRepair.signedVolume clipped, vFront))
    end

  fun testAffineTriclinicMc33 () =
    let
      val n = 22
      val span = 3.6
      val h = span / Real.fromInt (n - 1)
      val ax = Geom3d.vec3 (h, 0.0, 0.0)
      val ay = Geom3d.vec3 (0.35 * h, h, 0.0)
      val az = Geom3d.vec3 (0.2 * h, ~0.25 * h, h)
      val origin = Geom3d.vec3 (
        ~0.5 * Real.fromInt (n - 1) * (#dx ax + #dx ay + #dx az),
        ~0.5 * Real.fromInt (n - 1) * (#dy ax + #dy ay + #dy az),
        ~0.5 * Real.fromInt (n - 1) * (#dz ax + #dz ay + #dz az)
      )
      fun sampleGrid (axV, ayV, azV, orgV) =
        RealVector.tabulate (n * n * n, fn idx =>
          let
            val ix = idx mod n
            val rem = idx div n
            val iy = rem mod n
            val iz = rem div n
            val fx = Real.fromInt ix
            val fy = Real.fromInt iy
            val fz = Real.fromInt iz
            val px = #dx orgV + fx * #dx axV + fy * #dx ayV + fz * #dx azV
            val py = #dy orgV + fx * #dy axV + fy * #dy ayV + fz * #dy azV
            val pz = #dz orgV + fx * #dz axV + fy * #dz ayV + fz * #dz azV
          in
            Math.sqrt (px * px + py * py + pz * pz) - 1.0
          end)
      val valsPos = sampleGrid (ax, ay, az, origin)
      val mPos = MeshImplicit.marchingCubesAffine {isoLevel = 0.0} {
        counts = (n, n, n),
        origin = origin,
        axes = (ax, ay, az),
        values = valsPos,
        limits = MeshLimits.default
      }
      val repPos = MeshRepair.inspect {checkSelfIntersections = false} mPos
      val volPos = MeshRepair.signedVolume mPos
      val expectedVol = 4.0 / 3.0 * Math.pi
      val nvPos = Mesh.vertexCount mPos
      val radOk =
        nvPos > 0 andalso
        List.all (fn i =>
          let val p = Mesh.vertexPos (mPos, i)
          in Real.abs (Geom3d.dist3 (p, Geom3d.origin3) - 1.0) < 0.08 end)
          (List.tabulate (nvPos, fn i => i))

      (* Negative-determinant left-handed triclinic basis should still orient outward (+vol) *)
      val axNeg = Geom3d.vec3 (~h, 0.0, 0.0)
      val orgNeg = Geom3d.vec3 (
        ~0.5 * Real.fromInt (n - 1) * (#dx axNeg + #dx ay + #dx az),
        ~0.5 * Real.fromInt (n - 1) * (#dy axNeg + #dy ay + #dy az),
        ~0.5 * Real.fromInt (n - 1) * (#dz axNeg + #dz ay + #dz az)
      )
      val valsNeg = sampleGrid (axNeg, ay, az, orgNeg)
      val mNeg = MeshImplicit.marchingCubesAffine {isoLevel = 0.0} {
        counts = (n, n, n),
        origin = orgNeg,
        axes = (axNeg, ay, az),
        values = valsNeg,
        limits = MeshLimits.default
      }
      val repNeg = MeshRepair.inspect {checkSelfIntersections = false} mNeg
      val volNeg = MeshRepair.signedVolume mNeg

      val singularErr =
        (ignore (MeshImplicit.marchingCubesAffine {isoLevel = 0.0} {
           counts = (2, 2, 2),
           origin = Geom3d.zeroVec3,
           axes = (Geom3d.unitX, Geom3d.unitX, Geom3d.unitZ),
           values = RealVector.tabulate (8, fn _ => 1.0),
           limits = MeshLimits.default
         }); false)
        handle MeshError.MeshError {category = MeshError.Degenerate, ...} => true

      val limitErr =
        (ignore (MeshImplicit.marchingCubesAffine {isoLevel = 0.0} {
           counts = (1000, 1000, 1000),
           origin = Geom3d.zeroVec3,
           axes = (Geom3d.unitX, Geom3d.unitY, Geom3d.unitZ),
           values = RealVector.fromList [0.0],
           limits = MeshLimits.default
         }); false)
        handle MeshError.MeshError {category = MeshError.LimitExceeded, ...} => true
    in
      check ("marchingCubesAffine skewed triclinic sphere is watertight, manifold, and accurate",
        #isWatertight repPos andalso #isManifold repPos
        andalso #boundaryEdges repPos = 0 andalso #nonManifoldEdges repPos = 0
        andalso Real.abs (volPos - expectedVol) < 0.35
        andalso radOk);
      check ("marchingCubesAffine negative-det triclinic basis keeps outward winding",
        #isWatertight repNeg andalso #isManifold repNeg
        andalso Real.abs (volNeg - expectedVol) < 0.35);
      check ("marchingCubesAffine rejects singular axes & overflow grid limits",
        singularErr andalso limitErr)
    end

  fun testAuditRegressions () =
    let
      (* 1. Solid voxelization of odd-resolution axis-aligned box must fill center voxel (1,1,1) *)
      val box = MeshPrim.box {width = 2.0, height = 2.0, depth = 2.0}
      val vg = MeshImplicit.voxelize {limits = MeshLimits.default, resolution = 3, solid = true} box
      val centerIdx = 1 + (#nx vg) * (1 + (#ny vg) * 1)
      val all27Filled =
        #nx vg = 3 andalso #ny vg = 3 andalso #nz vg = 3
        andalso Word8Vector.sub (#occupied vg, centerIdx) = 0w1
        andalso Word8Vector.foldl (fn (b, acc) => if b <> 0w0 then acc + 1 else acc) 0 (#occupied vg) = 27

      (* 2. marchingCubesAffine works at Angstrom scale (1e-10) without false singular rejection *)
      val nA = 12
      val ang = 1.0e~10
      val hA = (3.2 * ang) / Real.fromInt (nA - 1)
      val axA = Geom3d.vec3 (hA, 0.0, 0.0)
      val ayA = Geom3d.vec3 (0.2 * hA, hA, 0.0)
      val azA = Geom3d.vec3 (0.0, ~0.15 * hA, hA)
      val orgA = Geom3d.vec3 (
        ~0.5 * Real.fromInt (nA - 1) * (#dx axA + #dx ayA + #dx azA),
        ~0.5 * Real.fromInt (nA - 1) * (#dy axA + #dy ayA + #dy azA),
        ~0.5 * Real.fromInt (nA - 1) * (#dz axA + #dz ayA + #dz azA)
      )
      val valsA = RealVector.tabulate (nA * nA * nA, fn idx =>
        let
          val ix = idx mod nA
          val rem = idx div nA
          val iy = rem mod nA
          val iz = rem div nA
          val fx = Real.fromInt ix val fy = Real.fromInt iy val fz = Real.fromInt iz
          val px = #dx orgA + fx * #dx axA + fy * #dx ayA + fz * #dx azA
          val py = #dy orgA + fx * #dy axA + fy * #dy ayA + fz * #dy azA
          val pz = #dz orgA + fx * #dz axA + fy * #dz ayA + fz * #dz azA
        in
          Geom3d.norm3 {dx = px, dy = py, dz = pz} - ang
        end)
      val mAng = MeshImplicit.marchingCubesAffine {isoLevel = 0.0} {
        counts = (nA, nA, nA), origin = orgA, axes = (axA, ayA, azA),
        values = valsA, limits = MeshLimits.default
      }
      val repAng = MeshRepair.inspect {checkSelfIntersections = false} mAng

      (* 3. Tiny-scale (1e-14) SDF marchingCubes avoids 1e-12 zero-shift distortion *)
      val sTiny = 1.0e~14
      val tinySdf = MeshImplicit.sampleSdf {
        limits = MeshLimits.default,
        bounds = {minX = ~1.5 * sTiny, minY = ~1.5 * sTiny, minZ = ~1.5 * sTiny,
                  maxX =  1.5 * sTiny, maxY =  1.5 * sTiny, maxZ =  1.5 * sTiny},
        nx = 11, ny = 11, nz = 11
      } (MeshImplicit.sdfSphere {center = Geom3d.origin3, radius = sTiny})
      val mTinyMc = MeshImplicit.marchingCubes {isoLevel = 0.0} tinySdf
      val repTinyMc = MeshRepair.inspect {checkSelfIntersections = false} mTinyMc

      (* 4. MC33 cell where trilinear saddle connects already-connected corners must NOT create false tunnel *)
      val noTunnelGrid : MeshImplicit.sdf_grid = {
        bounds = {minX = 0.0, minY = 0.0, minZ = 0.0, maxX = 1.0, maxY = 1.0, maxZ = 1.0},
        nx = 2, ny = 2, nz = 2,
        (* Corners in (ix, iy, iz) order: [v0, v1, v3, v2, v4, v5, v7, v6] *)
        values = RealVector.fromList [~0.04, ~0.147, ~0.735, 0.492, 4.276, 0.939, 4.628, ~0.641]
      }
      val mNoTunnel = MeshImplicit.marchingCubes {isoLevel = 0.0} noTunnelGrid
      val repNoTunnel = MeshRepair.inspect {checkSelfIntersections = false} mNoTunnel
    in
      check ("voxelize solid=true fills center voxel of odd-resolution box (27/27)", all27Filled);
      check ("marchingCubesAffine succeeds on Angstrom-scale (1e-10) triclinic sphere",
        #isWatertight repAng andalso #isManifold repAng andalso Mesh.triangleCount mAng > 0);
      check ("marchingCubes extracts watertight tiny-scale (1e-14) sphere cleanly",
        #isWatertight repTinyMc andalso Mesh.triangleCount mTinyMc > 0);
      check ("MC33 avoids false interior tunnel when bilinear saddle joins same component",
        #connectedComponents repNoTunnel = 2)
    end

  val tests =
    Test.describe "mesh/implicit_csg"
      [Test.it "MeshImplicit-SDF-MC33-DualContouring" testImplicitSdfAndExtraction,
       Test.it "MeshImplicit-marchingCubesAffine-triclinic" testAffineTriclinicMc33,
       Test.it "MeshCsg-exact-corefine-and-plane-slicing" testExactCsgAndSlicing,
       Test.it "audit-regressions" testAuditRegressions]
end

structure MeshImplicitCsgTestsMain =
  Main (struct val name = "mesh/implicit_csg" val tests = MeshImplicitCsgTests.tests end)
val () = MeshImplicitCsgTestsMain.main ()
