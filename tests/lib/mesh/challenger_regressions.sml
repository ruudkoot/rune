(* libraries: test/unit geom2d geom3d mesh mesh/csg *)
(* Challenger regression tests for M1 Geom2dMesh.triangulatePolygon and
   M8 MeshCsg.corefine / MeshCsg.union edge cases. *)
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

  val tests =
    Test.describe "mesh/challenger_regressions"
      [Test.it "triangulatePolygon-hole-touching-edge" testTriangulatePolygonTouchingEdge,
       Test.it "MeshCsg-overlapping-coplanar-cap-cylinders" testOverlappingCylindersCorefineAndUnion]
end

structure MeshChallengerRegressionsMain =
  Main (struct val name = "mesh/challenger_regressions" val tests = MeshChallengerRegressions.tests end)
val () = MeshChallengerRegressionsMain.main ()
