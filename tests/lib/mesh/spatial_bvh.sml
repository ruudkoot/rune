(* libraries: test/unit geom3d random mesh *)
(* Unit tests for MeshBvh and MeshSpatial (KD-tree and adaptive Octree). *)
structure MeshSpatialBvhTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun approxPt3 (eps, p1 : Geom3d.point3, p2 : Geom3d.point3) =
    approx (eps, #x p1, #x p2)
    andalso approx (eps, #y p1, #y p2)
    andalso approx (eps, #z p1, #z p2)

  fun testBvhModesAndQueries () =
    let
      val box = MeshPrim.box {width = 2.0, height = 2.0, depth = 2.0}
      val sph = MeshPrim.icoSphere {radius = 1.0, subdivisions = 2}
      val bvhSah = MeshBvh.build MeshBvh.defaultMode sph
      val bvhLbvh = MeshBvh.build (MeshBvh.LbvhMorton {maxLeafSize = 4}) sph
      val bvhBox = MeshBvh.buildWithLimits MeshLimits.default MeshBvh.defaultMode box

      val stSah = MeshBvh.stats bvhSah
      val stLbvh = MeshBvh.stats bvhLbvh
      val boxes = MeshBvh.nodeBoxes {maxDepth = 2} bvhSah

      (* Ray queries through off-edge interior point (0.13, -0.27) *)
      val ray : Geom3d.ray3 = {origin = Geom3d.pt3 (0.13, ~0.27, 5.0), dir = Geom3d.vec3 (0.0, 0.0, ~1.0)}
      val hitSah = MeshBvh.rayCast {ray = ray, tMin = 0.0, tMax = 20.0, cullBackface = true} bvhSah
      val hitLbvh = MeshBvh.rayCast {ray = ray, tMin = 0.0, tMax = 20.0, cullBackface = true} bvhLbvh
      val anyTrue = MeshBvh.rayAnyHit {ray = ray, tMin = 0.0, tMax = 20.0, cullBackface = false} bvhSah
      val anyFalse = MeshBvh.rayAnyHit {
        ray = {origin = Geom3d.pt3 (5.0, 5.0, 5.0), dir = Geom3d.vec3 (0.0, 0.0, ~1.0)},
        tMin = 0.0, tMax = 20.0, cullBackface = false
      } bvhSah
      val allHits = MeshBvh.rayAllHits {ray = ray, tMin = 0.0, tMax = 20.0, cullBackface = false} bvhBox
      val hitsSorted =
        case allHits of
          [h1, h2] => #t h1 < #t h2 andalso approx (1.0e~12, #t h1, 4.0) andalso approx (1.0e~12, #t h2, 6.0)
        | _ => false

      (* Watertight diagonal ray sweep across box face *)
      val diagOk =
        List.all (fn i =>
          let
            val s = ~0.95 + 1.9 * (Real.fromInt i / 40.0)
            val r : Geom3d.ray3 = {
              origin = Geom3d.pt3 (s, s, 4.0),
              dir = Geom3d.vec3 (0.0, 0.0, ~1.0)
            }
          in
            isSome (MeshBvh.rayCast {ray = r, tMin = 0.0, tMax = 10.0, cullBackface = false} bvhBox)
          end) (List.tabulate (41, fn i => i))

      (* Closest point, winding number, signed distance, pointInMesh *)
      val cpOut = MeshBvh.closestPoint (bvhBox, Geom3d.pt3 (3.0, 0.0, 0.0))
      val cpWithinMiss = MeshBvh.closestPointWithin (bvhBox, Geom3d.pt3 (3.0, 0.0, 0.0), 1.5)
      val cpWithinHit = MeshBvh.closestPointWithin (bvhBox, Geom3d.pt3 (3.0, 0.0, 0.0), 2.5)

      val wIn = MeshBvh.windingNumber (bvhBox, Geom3d.pt3 (0.1, ~0.2, 0.3))
      val wOut = MeshBvh.windingNumber (bvhBox, Geom3d.pt3 (3.0, 0.0, 0.0))
      val wSphIn = MeshBvh.windingNumber (bvhSah, Geom3d.pt3 (0.2, 0.1, ~0.1))
      val wSphOut = MeshBvh.windingNumber (bvhSah, Geom3d.pt3 (2.5, 0.0, 0.0))
      val sdIn = MeshBvh.signedDistance (bvhBox, Geom3d.pt3 (0.0, 0.0, 0.0))
      val sdOut = MeshBvh.signedDistance (bvhBox, Geom3d.pt3 (3.0, 0.0, 0.0))
    in
      check ("BVH SAH and LBVH stats & bounds",
        #triangleCount stSah = Mesh.triangleCount sph
        andalso #triangleCount stLbvh = Mesh.triangleCount sph
        andalso #nodeCount stSah >= 1 andalso #leafCount stSah >= 1
        andalso Mesh.triangleCount (MeshBvh.mesh bvhSah) = Mesh.triangleCount sph
        andalso (case MeshBvh.bounds bvhBox of
                   Geom3d.Box3 b => approx (1.0e~12, #minX b, ~1.0) andalso approx (1.0e~12, #maxX b, 1.0)
                 | Geom3d.EmptyBox3 => false)
        andalso not (List.null boxes));
      check ("BVH SAH & LBVH rayCast agree",
        case (hitSah, hitLbvh) of
          (SOME h1, SOME h2) =>
            #triIndex h1 = #triIndex h2
            andalso approx (1.0e~11, #t h1, #t h2)
            andalso #frontFace h1
        | _ => false);
      check ("BVH rayAnyHit, rayAllHits, and watertight diagonal sweep",
        anyTrue andalso not anyFalse andalso hitsSorted andalso diagOk);
      check ("BVH closestPoint & closestPointWithin",
        (case cpOut of
           SOME h => approx (1.0e~12, #dist h, 2.0) andalso approxPt3 (1.0e~12, #point h, Geom3d.pt3 (1.0, 0.0, 0.0))
         | NONE => false)
        andalso not (isSome cpWithinMiss)
        andalso isSome cpWithinHit);
      check ("BVH windingNumber exact inside/outside < 1e-12 & signedDistance",
        approx (1.0e~12, wIn, 1.0)
        andalso approx (1.0e~12, wOut, 0.0)
        andalso approx (1.0e~12, wSphIn, 1.0)
        andalso approx (1.0e~12, wSphOut, 0.0)
        andalso approx (1.0e~12, sdIn, ~1.0)
        andalso approx (1.0e~12, sdOut, 2.0)
        andalso MeshBvh.pointInMesh (bvhBox, Geom3d.pt3 (0.0, 0.0, 0.0))
        andalso not (MeshBvh.pointInMesh (bvhBox, Geom3d.pt3 (2.0, 0.0, 0.0))))
    end

  fun testBvhRangeAndIntersections () =
    let
      val box = MeshPrim.box {width = 2.0, height = 2.0, depth = 2.0}
      val bvhBox = MeshBvh.build MeshBvh.defaultMode box

      val qBox = MeshBvh.queryBox (bvhBox, {minX = 0.5, minY = ~2.0, minZ = ~2.0, maxX = 2.0, maxY = 2.0, maxZ = 2.0})
      val qSph = MeshBvh.querySphere (bvhBox, Geom3d.pt3 (1.2, 0.0, 0.0), 0.5)
      val cam : Geom3d.camera = {
        eye = Geom3d.pt3 (0.0, 0.0, 5.0),
        target = Geom3d.origin3,
        up = Geom3d.unitY,
        projection = Geom3d.Perspective {fovYRad = Math.pi / 3.0, aspect = 1.0, near = 0.5, far = 20.0}
      }
      val qFrus = MeshBvh.queryFrustum (bvhBox, Geom3d.viewProjMatrix cam)

      (* BVH-vs-BVH overlap with transform *)
      val pairsOverlap = MeshBvh.intersectBvh {
        bvhA = bvhBox, bvhB = bvhBox, bToA = Geom3d.translate4 (1.0, 0.0, 0.0)
      }
      val pairsDisjoint = MeshBvh.intersectBvh {
        bvhA = bvhBox, bvhB = bvhBox, bToA = Geom3d.translate4 (5.0, 0.0, 0.0)
      }

      (* Self-intersection detection *)
      val cleanSelf = MeshBvh.selfIntersections bvhBox
      val crossMesh = Mesh.fromPointsAndTriangles {
        positions = Vector.fromList [
          Geom3d.pt3 (~1.0, ~1.0, 0.0), Geom3d.pt3 (1.0, ~1.0, 0.0), Geom3d.pt3 (0.0, 1.0, 0.0),
          Geom3d.pt3 (0.0, ~0.5, ~1.0), Geom3d.pt3 (0.0, ~0.5, 1.0), Geom3d.pt3 (0.0, 0.8, 0.0)
        ],
        triangles = Vector.fromList [(0, 1, 2), (3, 4, 5)]
      }
      val crossSelf = MeshBvh.selfIntersections (MeshBvh.build MeshBvh.defaultMode crossMesh)
    in
      check ("BVH queryBox, querySphere, queryFrustum",
        not (List.null qBox)
        andalso not (List.null qSph)
        andalso List.length qFrus = Mesh.triangleCount box);
      check ("BVH intersectBvh overlapping vs disjoint",
        not (List.null pairsOverlap) andalso List.null pairsDisjoint);
      check ("BVH selfIntersections clean vs crossing",
        List.null cleanSelf andalso crossSelf = [(0, 1)])
    end

  fun testKdTreeAndOctree () =
    let
      val rng0 = ref (Random.fromSeed 0w42)
      fun nextCoord () =
        let val (r, g') = Random.real (!rng0)
        in rng0 := g'; ~5.0 + 10.0 * r end
      val pts = Vector.tabulate (80, fn i =>
        (i + 100, Geom3d.pt3 (nextCoord (), nextCoord (), nextCoord ())))

      val kd = MeshSpatial.buildKdTree pts
      val queryPt = Geom3d.pt3 (0.5, ~0.75, 1.25)
      val kdN = MeshSpatial.kdNearest (kd, queryPt)
      val kdK = MeshSpatial.kdNearestK (kd, queryPt, 7)
      val kdRad = MeshSpatial.kdQueryRadius (kd, queryPt, 3.5)
      val qBox : Geom3d.box3 = {minX = ~2.0, minY = ~2.0, minZ = ~2.0, maxX = 2.0, maxY = 2.0, maxZ = 2.0}
      val kdB = MeshSpatial.kdQueryBox (kd, qBox)

      (* Brute-force oracle checks *)
      val allSorted =
        List.map (fn (id, p) => (id, Geom3d.dist3 (queryPt, p))) (Vector.foldr op:: [] pts)
      fun sortPairs xs =
        let
          fun ins (x as (i1, d1), []) = [x]
            | ins (x as (i1, d1), (y as (i2, d2)) :: ys) =
                if d1 < d2 orelse (Real.== (d1, d2) andalso i1 < i2) then x :: y :: ys
                else y :: ins (x, ys)
        in
          List.foldl ins [] xs
        end
      val bfSorted = sortPairs allSorted
      val bfTop7 = List.take (bfSorted, 7)
      val bfRad = List.filter (fn (_, d) => d <= 3.5) bfSorted
      val bfBoxCount = Vector.foldl (fn ((_, p), acc) => if Geom3d.containsPoint3 (qBox, p) then acc + 1 else acc) 0 pts

      fun samePairs (xs, ys) =
        List.length xs = List.length ys
        andalso ListPair.all (fn ((i1, d1), (i2, d2)) => i1 = i2 andalso approx (1.0e~12, d1, d2)) (xs, ys)

      (* Adaptive Octrees *)
      val octPt = MeshSpatial.buildPointOctree MeshSpatial.defaultOctreeConfig pts
      val octStats = MeshSpatial.octreeStats octPt
      val octLeaves = MeshSpatial.octreeLeafBoxes octPt
      val octBoxIds = MeshSpatial.octreeQueryBox (octPt, qBox)
      val octSphIds = MeshSpatial.octreeQuerySphere (octPt, queryPt, 3.5)

      val boxMesh = MeshPrim.box {width = 2.0, height = 2.0, depth = 2.0}
      val octMesh = MeshSpatial.buildMeshOctree MeshSpatial.defaultOctreeConfig boxMesh
      val octMeshRay = MeshSpatial.octreeQueryRay (
        octMesh,
        {origin = Geom3d.pt3 (0.0, 0.0, 5.0), dir = Geom3d.vec3 (0.0, 0.0, ~1.0)},
        (0.0, 20.0))

      val octBoxes = MeshSpatial.buildBoxOctree MeshSpatial.defaultOctreeConfig
        (Vector.tabulate (10, fn i =>
          let val c = Real.fromInt i * 0.5
          in (i, {minX = c, minY = 0.0, minZ = 0.0, maxX = c + 0.4, maxY = 1.0, maxZ = 1.0}) end))
      val octBoxesHit = MeshSpatial.octreeQueryBox (octBoxes, {minX = 0.9, minY = ~1.0, minZ = ~1.0, maxX = 1.6, maxY = 2.0, maxZ = 2.0})
    in
      check ("KD-tree size, bounds, nearest, nearestK, queryRadius, queryBox match brute force",
        MeshSpatial.kdSize kd = 80
        andalso (case MeshSpatial.kdBounds kd of Geom3d.Box3 _ => true | _ => false)
        andalso (case (kdN, bfSorted) of
                   (SOME (i1, d1), (i2, d2) :: _) => i1 = i2 andalso approx (1.0e~12, d1, d2)
                 | _ => false)
        andalso samePairs (kdK, bfTop7)
        andalso samePairs (kdRad, bfRad)
        andalso List.length kdB = bfBoxCount);
      check ("Octree stats, leafBoxes, box/sphere queries contain brute-force hits",
        #itemCount octStats = 80
        andalso #nodeCount octStats >= 1
        andalso #leafCount octStats >= 1
        andalso not (List.null octLeaves)
        andalso (case MeshSpatial.octreeBounds octPt of Geom3d.Box3 _ => true | _ => false)
        andalso List.all (fn id => List.exists (fn x => x = id) octBoxIds) kdB
        andalso List.all (fn (id, _) => List.exists (fn x => x = id) octSphIds) bfRad);
      check ("Mesh Octree ray query and Box Octree box query",
        not (List.null octMeshRay)
        andalso List.exists (fn x => x = 2) octBoxesHit
        andalso List.exists (fn x => x = 3) octBoxesHit)
    end

  val tests =
    Test.describe "mesh/spatial_bvh"
      [Test.it "MeshBvh-modes-and-queries" testBvhModesAndQueries,
       Test.it "MeshBvh-range-and-intersections" testBvhRangeAndIntersections,
       Test.it "MeshSpatial-kdtree-and-octree" testKdTreeAndOctree]
end

structure MeshSpatialBvhTestsMain =
  Main (struct val name = "mesh/spatial_bvh" val tests = MeshSpatialBvhTests.tests end)
val () = MeshSpatialBvhTestsMain.main ()
