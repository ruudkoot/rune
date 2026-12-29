(* libraries: test/unit geom3d random mesh *)
(* Unit tests for MeshHull: 3D Convex Hull, Bowyer-Watson 3D Delaunay
   tetrahedralization, Alpha Shapes, Welzl minBoundingSphere, OBB, GJK/EPA, SAT. *)
structure MeshHullDelaunayTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun verifyHullPredicates (pts : Geom3d.point3 vector, hull : MeshHull.convex_hull) : bool =
    let
      val m = #mesh hull
      val nt = Mesh.triangleCount m
      val np = Vector.length pts
      fun checkTri t =
        if t >= nt then true
        else
          let
            val (a, b, c) = Mesh.trianglePositions (m, t)
            fun checkPt i =
              if i >= np then true
              else
                let val q = Vector.sub (pts, i)
                in Geom3d.orient3d (a, b, c, q) >= 0.0 andalso checkPt (i + 1) end
          in
            checkPt 0 andalso checkTri (t + 1)
          end
    in
      nt >= 4 andalso checkTri 0
    end

  fun verifyDelaunayPredicates (tets : MeshHull.tet_mesh) : bool =
    let
      val pts = #points tets
      val ts = #tetrahedra tets
      val nt = Vector.length ts
      val np = Vector.length pts
      fun checkTet t =
        if t >= nt then true
        else
          let
            val (i, j, k, l) = Vector.sub (ts, t)
            val a = Vector.sub (pts, i)
            val b = Vector.sub (pts, j)
            val c = Vector.sub (pts, k)
            val d = Vector.sub (pts, l)
            val pos = Geom3d.orient3d (a, b, c, d) > 0.0
            fun checkPt p =
              if p >= np then true
              else if p = i orelse p = j orelse p = k orelse p = l then checkPt (p + 1)
              else Geom3d.insphere (a, b, c, d, Vector.sub (pts, p)) <= 0.0 andalso checkPt (p + 1)
          in
            pos andalso checkPt 0 andalso checkTet (t + 1)
          end
    in
      nt >= 1 andalso checkTet 0
    end

  fun testConvexHullAndDelaunay () =
    let
      (* Cube corners + interior points -> hull volume = 8, surfaceArea = 24 *)
      val cubeAndInner = Vector.fromList [
        Geom3d.pt3 (~1.0, ~1.0, ~1.0), Geom3d.pt3 (1.0, ~1.0, ~1.0),
        Geom3d.pt3 (1.0, 1.0, ~1.0),   Geom3d.pt3 (~1.0, 1.0, ~1.0),
        Geom3d.pt3 (~1.0, ~1.0, 1.0),  Geom3d.pt3 (1.0, ~1.0, 1.0),
        Geom3d.pt3 (1.0, 1.0, 1.0),    Geom3d.pt3 (~1.0, 1.0, 1.0),
        Geom3d.pt3 (0.0, 0.0, 0.0),    Geom3d.pt3 (0.3, ~0.4, 0.2)
      ]
      val hull = MeshHull.convexHull cubeAndInner
      val hullSphere = MeshHull.convexHullMesh (MeshPrim.icoSphere {radius = 1.5, subdivisions = 1})

      (* Coplanar points must raise MeshError.Degenerate *)
      val coplanarErr =
        (ignore (MeshHull.convexHull (Vector.fromList [
          Geom3d.pt3 (0.0, 0.0, 0.0), Geom3d.pt3 (1.0, 0.0, 0.0),
          Geom3d.pt3 (0.0, 1.0, 0.0), Geom3d.pt3 (1.0, 1.0, 0.0)
        ])); false)
        handle MeshError.MeshError {category = MeshError.Degenerate, ...} => true

      (* Delaunay 3D on cospherical cube + center + random jittered cloud *)
      val tetsCube = MeshHull.delaunay3d cubeAndInner
      val rng0 = ref (Random.fromSeed 0w777)
      fun nextR () =
        let val (r, g') = Random.real (!rng0)
        in rng0 := g'; ~2.0 + 4.0 * r end
      val randPts = Vector.tabulate (32, fn _ => Geom3d.pt3 (nextR (), nextR (), nextR ()))
      val tetsRand = MeshHull.delaunay3d randPts

      (* Sum of tetrahedron volumes in cube Delaunay must equal 8.0 *)
      val tetVolSum =
        Vector.foldl (fn ((i, j, k, l), acc) =>
          let
            val pts = #points tetsCube
            val o3 = Geom3d.orient3d (
              Vector.sub (pts, i), Vector.sub (pts, j),
              Vector.sub (pts, k), Vector.sub (pts, l))
          in
            acc + o3 / 6.0
          end) 0.0 (#tetrahedra tetsCube)

      (* Alpha shapes *)
      val alphaBig = MeshHull.alphaShapeFromTets {alpha = 10.0} tetsCube
      val alphaDirect = MeshHull.alphaShape {alpha = 10.0} cubeAndInner
      val alphaTiny = MeshHull.alphaShapeFromTets {alpha = 0.01} tetsCube
      val repAlpha = MeshRepair.inspect {checkSelfIntersections = false} alphaBig
    in
      check ("convexHull exact orient3d <= 0 and volume=8, area=24",
        verifyHullPredicates (cubeAndInner, hull)
        andalso Vector.length (#inputVertexIndices hull) >= 8
        andalso approx (1.0e~11, #volume hull, 8.0)
        andalso approx (1.0e~11, #surfaceArea hull, 24.0)
        andalso Mesh.triangleCount (#mesh hullSphere) = Mesh.triangleCount (MeshPrim.icoSphere {radius = 1.5, subdivisions = 1}));
      check ("convexHull rejects coplanar points with Degenerate", coplanarErr);
      check ("delaunay3d cospherical cube + center: orient3d>0, insphere<=0, volume=8",
        verifyDelaunayPredicates tetsCube
        andalso Vector.length (#boundaryTriangles tetsCube) >= 12
        andalso approx (1.0e~11, tetVolSum, 8.0));
      check ("delaunay3d random 32-point cloud satisfies empty-circumsphere",
        verifyDelaunayPredicates tetsRand);
      check ("alphaShape large alpha watertight, tiny alpha empty",
        #isWatertight repAlpha
        andalso Mesh.triangleCount alphaBig = Mesh.triangleCount alphaDirect
        andalso approx (1.0e~11, MeshRepair.signedVolume alphaBig, 8.0)
        andalso Mesh.triangleCount alphaTiny = 0)
    end

  fun testBoundsAndCollision () =
    let
      val emptyBs = MeshHull.minBoundingSphere 0w1 (Vector.fromList [])
      val emptyObb = MeshHull.orientedBoundingBox (Vector.fromList [])

      (* Rotated box vertices *)
      val xf = Geom3d.mul4 (
        Geom3d.translate4 (3.0, ~2.0, 5.0),
        Geom3d.mul4 (Geom3d.rotateX4 0.6, Geom3d.rotateZ4 ~0.4))
      val box = Mesh.transform (xf, MeshPrim.box {width = 2.0, height = 4.0, depth = 6.0})
      val rawPos = Mesh.positions box
      val nv = Mesh.vertexCount box
      val pts = Vector.tabulate (nv, fn i => Mesh.vertexPos (box, i))

      val bs = valOf (MeshHull.minBoundingSphere 0w99 pts)
      val allInsideBs =
        Vector.foldl (fn (p, ok) => ok andalso Geom3d.dist3 (p, #center bs) <= #radius bs + 1.0e~11) true pts
      val expectedR = Math.sqrt (1.0 + 4.0 + 9.0) (* half diagonal of 2x4x6 box *)

      val obb = valOf (MeshHull.orientedBoundingBox pts)
      val corners = MeshHull.obbCorners obb
      val obbMesh = MeshHull.obbToMesh obb
      val obbVol = 8.0 * #dx (#halfExtents obb) * #dy (#halfExtents obb) * #dz (#halfExtents obb)
      val allInsideObb =
        Vector.foldl (fn (p, ok) =>
          let
            val d = Geom3d.diff3 (p, #center obb)
            val lx = Real.abs (Geom3d.dot3 (d, #axisX obb))
            val ly = Real.abs (Geom3d.dot3 (d, #axisY obb))
            val lz = Real.abs (Geom3d.dot3 (d, #axisZ obb))
            val h = #halfExtents obb
          in
            ok andalso lx <= #dx h + 1.0e~9 andalso ly <= #dy h + 1.0e~9 andalso lz <= #dz h + 1.0e~9
          end) true pts

      (* GJK / EPA on unit boxes *)
      val unitBoxPts = Vector.fromList [
        Geom3d.pt3 (~1.0, ~1.0, ~1.0), Geom3d.pt3 (1.0, ~1.0, ~1.0),
        Geom3d.pt3 (1.0, 1.0, ~1.0),   Geom3d.pt3 (~1.0, 1.0, ~1.0),
        Geom3d.pt3 (~1.0, ~1.0, 1.0),  Geom3d.pt3 (1.0, ~1.0, 1.0),
        Geom3d.pt3 (1.0, 1.0, 1.0),    Geom3d.pt3 (~1.0, 1.0, 1.0)
      ]
      val gjkSep = MeshHull.gjkDistance {
        vertsA = unitBoxPts, xformA = Geom3d.identity4,
        vertsB = unitBoxPts, xformB = Geom3d.translate4 (3.5, 0.0, 0.0)
      }
      val gjkOverlap = MeshHull.gjkDistance {
        vertsA = unitBoxPts, xformA = Geom3d.identity4,
        vertsB = unitBoxPts, xformB = Geom3d.translate4 (1.5, 0.0, 0.0)
      }
      val epaSep = MeshHull.gjkEpa {
        vertsA = unitBoxPts, xformA = Geom3d.identity4,
        vertsB = unitBoxPts, xformB = Geom3d.translate4 (3.5, 0.0, 0.0)
      }
      val epaHit = MeshHull.gjkEpa {
        vertsA = unitBoxPts, xformA = Geom3d.identity4,
        vertsB = unitBoxPts, xformB = Geom3d.translate4 (1.5, 0.0, 0.0)
      }

      (* SAT tests *)
      val aabb : Geom3d.box3 = {minX = ~1.0, minY = ~1.0, minZ = ~1.0, maxX = 1.0, maxY = 1.0, maxZ = 1.0}
      val triHit = (Geom3d.pt3 (0.0, 0.0, 0.0), Geom3d.pt3 (2.0, 0.0, 0.0), Geom3d.pt3 (0.0, 2.0, 0.0))
      val triMiss = (Geom3d.pt3 (1.5, 0.0, 0.0), Geom3d.pt3 (3.0, 0.0, 0.0), Geom3d.pt3 (1.5, 2.0, 0.0))
      val triDiagMiss = (Geom3d.pt3 (1.5, 1.5, ~1.0), Geom3d.pt3 (1.5, 1.5, 1.0), Geom3d.pt3 (2.5, 0.5, 0.0))

      val obbA : MeshHull.obb = {
        center = Geom3d.origin3,
        axisX = Geom3d.unitX, axisY = Geom3d.unitY, axisZ = Geom3d.unitZ,
        halfExtents = Geom3d.vec3 (1.0, 1.0, 1.0)
      }
      val obbBHit : MeshHull.obb = {
        center = Geom3d.pt3 (1.5, 0.0, 0.0),
        axisX = Geom3d.unitX, axisY = Geom3d.unitY, axisZ = Geom3d.unitZ,
        halfExtents = Geom3d.vec3 (1.0, 1.0, 1.0)
      }
      val obbBMiss : MeshHull.obb = {
        center = Geom3d.pt3 (2.5, 0.0, 0.0),
        axisX = Geom3d.unitX, axisY = Geom3d.unitY, axisZ = Geom3d.unitZ,
        halfExtents = Geom3d.vec3 (1.0, 1.0, 1.0)
      }
    in
      check ("empty minBoundingSphere & orientedBoundingBox return NONE",
        not (isSome emptyBs) andalso not (isSome emptyObb));
      check ("Welzl minBoundingSphere tight radius on rotated 2x4x6 box",
        allInsideBs andalso approx (1.0e~9, #radius bs, expectedR));
      check ("OBB encloses all points, volume >= 48, obbToMesh has 12 tris",
        allInsideObb
        andalso Vector.length corners = 8
        andalso Mesh.triangleCount obbMesh = 12
        andalso obbVol >= 48.0 - 1.0e~6 andalso obbVol <= 60.0);
      check ("GJK distance separated = 1.5, overlapping = 0.0 (< 1e-9)",
        not (#intersecting gjkSep) andalso approx (1.0e~9, #distance gjkSep, 1.5)
        andalso #intersecting gjkOverlap andalso approx (1.0e~9, #distance gjkOverlap, 0.0));
      check ("EPA penetration depth = 0.5 (< 1e-9), NONE when disjoint",
        not (isSome epaSep)
        andalso (case epaHit of
                   SOME e => approx (1.0e~9, #penetrationDepth e, 0.5)
                             andalso approx (1.0e~9, Geom3d.norm3 (#normal e), 1.0)
                 | NONE => false));
      check ("SAT box-triangle & obb-obb",
        MeshHull.satBoxTriangle (aabb, triHit)
        andalso not (MeshHull.satBoxTriangle (aabb, triMiss))
        andalso not (MeshHull.satBoxTriangle (aabb, triDiagMiss))
        andalso MeshHull.satObbObb (obbA, obbBHit)
        andalso not (MeshHull.satObbObb (obbA, obbBMiss)))
    end

  fun testAuditRegressions () =
    let
      val s = 1.0e~8
      val tinyBoxPts = Vector.fromList [
        Geom3d.pt3 (~s, ~s, ~s), Geom3d.pt3 (s, ~s, ~s),
        Geom3d.pt3 (s, s, ~s),   Geom3d.pt3 (~s, s, ~s),
        Geom3d.pt3 (~s, ~s, s),  Geom3d.pt3 (s, ~s, s),
        Geom3d.pt3 (s, s, s),    Geom3d.pt3 (~s, s, s)
      ]
      val gjkSmallSep = MeshHull.gjkDistance {
        vertsA = tinyBoxPts, xformA = Geom3d.identity4,
        vertsB = tinyBoxPts, xformB = Geom3d.translate4 (3.5 * s, 0.0, 0.0)
      }
      val gjkSmallHit = MeshHull.gjkDistance {
        vertsA = tinyBoxPts, xformA = Geom3d.identity4,
        vertsB = tinyBoxPts, xformB = Geom3d.translate4 (1.5 * s, 0.0, 0.0)
      }
      val epaSmallHit = MeshHull.gjkEpa {
        vertsA = tinyBoxPts, xformA = Geom3d.identity4,
        vertsB = tinyBoxPts, xformB = Geom3d.translate4 (1.5 * s, 0.0, 0.0)
      }

      (* Extreme scales: 1e-90 and 1e90 for convexHull, minBoundingSphere, alphaShape, OBB *)
      fun cubeAt scale =
        Vector.fromList [
          Geom3d.pt3 (~scale, ~scale, ~scale), Geom3d.pt3 (scale, ~scale, ~scale),
          Geom3d.pt3 (scale, scale, ~scale),   Geom3d.pt3 (~scale, scale, ~scale),
          Geom3d.pt3 (~scale, ~scale, scale),  Geom3d.pt3 (scale, ~scale, scale),
          Geom3d.pt3 (scale, scale, scale),    Geom3d.pt3 (~scale, scale, scale)
        ]
      val sLo = 1.0e~90
      val sHi = 1.0e90
      val ptsLo = cubeAt sLo
      val ptsHi = cubeAt sHi
      val hullLo = MeshHull.convexHull ptsLo
      val hullHi = MeshHull.convexHull ptsHi
      val bsLo = valOf (MeshHull.minBoundingSphere 0w7 ptsLo)
      val bsHi = valOf (MeshHull.minBoundingSphere 0w7 ptsHi)
      val sqrt3 = Math.sqrt 3.0
      val alphaLoKeep = MeshHull.alphaShape {alpha = 2.0 * sLo} ptsLo
      val alphaLoDrop = MeshHull.alphaShape {alpha = 0.5 * sLo} ptsLo
      val alphaHiKeep = MeshHull.alphaShape {alpha = 2.0 * sHi} ptsHi
      val alphaHiDrop = MeshHull.alphaShape {alpha = 0.5 * sHi} ptsHi
      val obbLo = valOf (MeshHull.orientedBoundingBox ptsLo)
      val obbHi = valOf (MeshHull.orientedBoundingBox ptsHi)

      (* SAT NaN / invalid input rejection & tiny (1e-16) diagonal separation *)
      val nan = 0.0 / 0.0
      val nanBox : Geom3d.box3 = {minX = nan, minY = ~1.0, minZ = ~1.0, maxX = 1.0, maxY = 1.0, maxZ = 1.0}
      val invBox : Geom3d.box3 = {minX = 2.0, minY = ~1.0, minZ = ~1.0, maxX = 1.0, maxY = 1.0, maxZ = 1.0}
      val unitBox : Geom3d.box3 = {minX = ~1.0, minY = ~1.0, minZ = ~1.0, maxX = 1.0, maxY = 1.0, maxZ = 1.0}
      val triOrigin = (Geom3d.origin3, Geom3d.pt3 (1.0, 0.0, 0.0), Geom3d.pt3 (0.0, 1.0, 0.0))
      val triNan = (Geom3d.pt3 (nan, 0.0, 0.0), Geom3d.pt3 (1.0, 0.0, 0.0), Geom3d.pt3 (0.0, 1.0, 0.0))
      val e = 1.0e~16
      val tinyAabb : Geom3d.box3 = {minX = ~e, minY = ~e, minZ = ~e, maxX = e, maxY = e, maxZ = e}
      val tinyDiagMiss = (
        Geom3d.pt3 (1.5 * e, 1.5 * e, ~e),
        Geom3d.pt3 (1.5 * e, 1.5 * e, e),
        Geom3d.pt3 (2.5 * e, 0.5 * e, 0.0)
      )
      val negObb : MeshHull.obb = {
        center = Geom3d.origin3,
        axisX = Geom3d.unitX, axisY = Geom3d.unitY, axisZ = Geom3d.unitZ,
        halfExtents = Geom3d.vec3 (~1.0, 1.0, 1.0)
      }
      val okObb : MeshHull.obb = {
        center = Geom3d.origin3,
        axisX = Geom3d.unitX, axisY = Geom3d.unitY, axisZ = Geom3d.unitZ,
        halfExtents = Geom3d.vec3 (1.0, 1.0, 1.0)
      }
      val nanObb : MeshHull.obb = {
        center = Geom3d.pt3 (nan, 0.0, 0.0),
        axisX = Geom3d.unitX, axisY = Geom3d.unitY, axisZ = Geom3d.unitZ,
        halfExtents = Geom3d.vec3 (1.0, 1.0, 1.0)
      }
    in
      check ("GJK & EPA stay exact at 1e-8 scale",
        not (#intersecting gjkSmallSep)
        andalso approx (1.0e~15, #distance gjkSmallSep, 1.5 * s)
        andalso #intersecting gjkSmallHit
        andalso (case epaSmallHit of
                   SOME ep => approx (1.0e~15, #penetrationDepth ep, 0.5 * s)
                 | NONE => false));
      check ("convexHull, minBoundingSphere, alphaShape, OBB work at 1e-90 and 1e90",
        Mesh.triangleCount (#mesh hullLo) = 12
        andalso Mesh.triangleCount (#mesh hullHi) = 12
        andalso approx (1.0e~98, #radius bsLo, sqrt3 * sLo)
        andalso approx (1.0e82, #radius bsHi, sqrt3 * sHi)
        andalso Mesh.triangleCount alphaLoKeep = 12
        andalso Mesh.triangleCount alphaLoDrop = 0
        andalso Mesh.triangleCount alphaHiKeep = 12
        andalso Mesh.triangleCount alphaHiDrop = 0
        andalso approx (1.0e~98, #dx (#halfExtents obbLo), sLo)
        andalso approx (1.0e82, #dx (#halfExtents obbHi), sHi));
      check ("SAT rejects NaN/inverted/negative extents and separates tiny 1e-16 triangle",
        not (MeshHull.satBoxTriangle (nanBox, triOrigin))
        andalso not (MeshHull.satBoxTriangle (invBox, triOrigin))
        andalso not (MeshHull.satBoxTriangle (unitBox, triNan))
        andalso not (MeshHull.satBoxTriangle (tinyAabb, tinyDiagMiss))
        andalso not (MeshHull.satObbObb (negObb, okObb))
        andalso not (MeshHull.satObbObb (nanObb, okObb)))
    end

  val tests =
    Test.describe "mesh/hull_delaunay"
      [Test.it "convexHull-delaunay3d-alphaShape" testConvexHullAndDelaunay,
       Test.it "bounding-volumes-and-GJK-EPA-SAT" testBoundsAndCollision,
       Test.it "audit-regressions" testAuditRegressions]
end

structure MeshHullDelaunayTestsMain =
  Main (struct val name = "mesh/hull_delaunay" val tests = MeshHullDelaunayTests.tests end)
val () = MeshHullDelaunayTestsMain.main ()
