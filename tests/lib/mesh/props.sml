(* libraries: test/unit test/property random geom2d geom3d math/float mesh mesh/csg mesh/geom *)
(* QuickCheck property suites across lib/mesh covering:
   1. Mesh MikkTSpace tangent orthonormality & negative-det transform volume sign.
   2. PolyMesh.toMesh Earcut area conservation (< 1e-12).
   3. MeshBvh (rayCast, closestPoint, queryBox, windingNumber) vs brute-force.
   4. MeshSpatial KD-tree & Octree queries vs brute-force.
   5. HalfEdge random Euler-op sequence invariant & Euler chi preservation.
   6. MeshHull exact orient3d >= 0 & Delaunay3D orient3d > 0 / insphere <= 0.
   7. MeshRepair Mirtich mass properties rigid-transform invariance (< 1e-10).
   8. MeshCsg exact inclusion-exclusion volume identity (< 1e-9) on overlapping,
      coplanar-touching, and edge-grazing solids.
   9. MeshDiffGeom Gauss-Bonnet (< 1e-11) & Heat Method geodesic properties.
  10. MeshParam LSCM 0 flipped triangles on randomized curved disks.
  11. MeshPointCloud ICP rigid-transform recovery (< 1e-8).
  12. MeshScene skinning & Hermite AnimCubicSpline boundary/midpoint accuracy. *)
structure MeshPropsTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun runProp (name : string, seedW : Word64.word, testsN : int, prop : Prop.prop) : unit =
    let
      val cfg : Check.config = {
        seed = SOME seedW,
        tests = testsN,
        maxSize = 20,
        maxDiscards = testsN * 5,
        maxShrinks = 100,
        exhaustiveBelow = 0,
        smallScope = 10
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then check (name, true)
      else Expect.fail (Check.report name res)
    end

  fun genReal (lo, hi) : real Gen.gen =
    Gen.map (fn k => lo + (hi - lo) * (Real.fromInt k / 10000.0)) (Gen.intRange (0, 10000))

  val genUnitAxis : Geom3d.vec3 Gen.gen =
    Gen.map (fn (ax, ay, az) =>
      let val v = Geom3d.vec3 (ax, ay, az)
      in if Geom3d.norm3 v < 0.05 then Geom3d.unitZ else Geom3d.normalize3 v end)
      (Gen.triple (genReal (~1.0, 1.0), genReal (~1.0, 1.0), genReal (~1.0, 1.0)))

  val genUnitQuat : Geom3d.quat Gen.gen =
    Gen.map2 (fn (axis, ang) => Geom3d.quatFromAxisAngle (axis, ang))
      (genUnitAxis, genReal (~Math.pi, Math.pi))

  fun genPt3 (lo, hi) : Geom3d.point3 Gen.gen =
    Gen.map (fn (x, y, z) => Geom3d.pt3 (x, y, z))
      (Gen.triple (genReal (lo, hi), genReal (lo, hi), genReal (lo, hi)))

  fun genVec3 (lo, hi) : Geom3d.vec3 Gen.gen =
    Gen.map (fn (dx, dy, dz) => Geom3d.vec3 (dx, dy, dz))
      (Gen.triple (genReal (lo, hi), genReal (lo, hi), genReal (lo, hi)))

  fun sortInts (xs : int list) : int list =
    let
      fun ins (x, []) = [x]
        | ins (x, y :: ys) = if x <= y then x :: y :: ys else y :: ins (x, ys)
    in
      List.foldl ins [] xs
    end

  fun dedupSorted [] = []
    | dedupSorted [x] = [x]
    | dedupSorted (x :: (rest as y :: _)) =
        if x = y then dedupSorted rest else x :: dedupSorted rest

  (* 1. Mesh MikkTSpace tangents & negative-det transform *)
  fun lawMeshTangentsAndTransform () =
    let
      val baseBox = MeshPrim.box {width = 1.5, height = 2.0, depth = 2.5}
      val gen = Gen.triple (
        Gen.pair (genReal (~3.0, 3.0), genReal (0.4, 2.5)),
        genUnitQuat,
        Gen.triple (genReal (0.5, 2.0), genReal (0.5, 2.0), genReal (0.5, 2.0)))
      fun show ((_, _), _, _) = "<xform>"
    in
      runProp ("mesh-tangents-and-negative-det-transform", 0w1001, 12,
        Prop.forAllGen (gen, show) (fn ((tx, sNeg), q, (sx, sy, sz)) =>
          let
            val xf = Geom3d.mat4Compose {
              translation = Geom3d.vec3 (tx, ~tx, 0.5 * tx),
              rotation = q,
              scale = Geom3d.vec3 (~sNeg * sx, sy, sz)
            }
            val m = Mesh.computeTangents (Mesh.transform (xf, baseBox))
            val norms = valOf (Mesh.normals m)
            val tans = valOf (Mesh.tangents m)
            val nv = Mesh.vertexCount m
            val tanOk =
              List.all (fn i =>
                let
                  val nx = RealVector.sub (norms, 3 * i)
                  val ny = RealVector.sub (norms, 3 * i + 1)
                  val nz = RealVector.sub (norms, 3 * i + 2)
                  val txv = RealVector.sub (tans, 4 * i)
                  val tyv = RealVector.sub (tans, 4 * i + 1)
                  val tzv = RealVector.sub (tans, 4 * i + 2)
                  val w = RealVector.sub (tans, 4 * i + 3)
                  val tLen = Math.sqrt (txv * txv + tyv * tyv + tzv * tzv)
                  val dotTN = txv * nx + tyv * ny + tzv * nz
                in
                  approx (1.0e~12, tLen, 1.0)
                  andalso Real.abs dotTN < 1.0e~12
                  andalso (Real.== (w, 1.0) orelse Real.== (w, ~1.0))
                end) (List.tabulate (nv, fn i => i))
            val volOk = MeshRepair.signedVolume m > 0.0
          in
            Prop.holds (tanOk andalso volOk)
          end))
    end

  (* 2. PolyMesh.toMesh Earcut area conservation *)
  fun lawPolyMeshEarcutArea () =
    let
      val gen = Gen.listOf (Gen.intRange (5, 12)) (genReal (0.4, 2.5))
      fun show rs = "n=" ^ Int.toString (List.length rs)
    in
      runProp ("polymesh-earcut-area-conservation", 0w1002, 12,
        Prop.forAllGen (gen, show) (fn radii =>
          let
            val n = List.length radii
            val pts2 = Vector.fromList (List.tabulate (n, fn i =>
              let
                val ang = 2.0 * Math.pi * Real.fromInt i / Real.fromInt n
                val r = List.nth (radii, i)
              in
                Geom2d.pt (r * Math.cos ang, r * Math.sin ang)
              end))
            (* Exact shoelace area *)
            val shoelace =
              0.5 * List.foldl (fn (i, acc) =>
                let
                  val p0 = Vector.sub (pts2, i)
                  val p1 = Vector.sub (pts2, (i + 1) mod n)
                in
                  acc + (#x p0 * #y p1 - #x p1 * #y p0)
                end) 0.0 (List.tabulate (n, fn i => i))
            val posList = List.concat (List.tabulate (n, fn i =>
              let val p = Vector.sub (pts2, i) in [#x p, #y p, 0.0] end))
            val pm = PolyMesh.fromRaw {
              name = NONE,
              positions = RealVector.fromList posList,
              normals = NONE, texcoords = NONE, colors = NONE,
              faceOffsets = Vector.fromList [0, n],
              facePositions = Vector.tabulate (n, fn i => i),
              faceNormals = NONE, faceTexcoords = NONE, faceColors = NONE,
              faceMaterialIds = NONE, faceSmoothingGroups = NONE
            }
            val tm = MeshRepair.surfaceArea (PolyMesh.toMesh PolyMesh.Earcut pm)
          in
            Prop.holds (approx (1.0e~12, tm, Real.abs shoelace))
          end))
    end

  (* 3. MeshBvh vs brute-force *)
  fun lawBvhVsBruteForce () =
    let
      val sph = MeshRepair.weldVertices {tolerance = 1.0e~9, preserveAttributes = false}
                  (MeshPrim.icoSphere {radius = 1.0, subdivisions = 1}) (* 80 tris *)
      val bvh = MeshBvh.build MeshBvh.defaultMode sph
      val nt = Mesh.triangleCount sph
      val gen = Gen.pair (genPt3 (~2.5, 2.5), genUnitAxis)
      fun show (p, d) = "p=(" ^ Real.toString (#x p) ^ ",...)" ^ " d=(" ^ Real.toString (#dx d) ^ ",...)"
    in
      runProp ("bvh-queries-match-brute-force", 0w1003, 14,
        Prop.forAllGen (gen, show) (fn (qPt, dir) =>
          let
            val ray : Geom3d.ray3 = {origin = qPt, dir = dir}
            (* Brute-force rayCast *)
            val bfBestT = ref Real.posInf
            val () =
              List.app (fn t =>
                let
                  val (a, b, c) = Mesh.trianglePositions (sph, t)
                in
                  case Geom3d.rayTriangle3 {
                    ray = ray, v0 = a, v1 = b, v2 = c, tMin = 0.0, tMax = 50.0, cullBackface = false
                  } of
                    SOME h => if #t h < !bfBestT then bfBestT := #t h else ()
                  | NONE => ()
                end) (List.tabulate (nt, fn i => i))
            val bvhHit = MeshBvh.rayCast {ray = ray, tMin = 0.0, tMax = 50.0, cullBackface = false} bvh
            val rayOk =
              case bvhHit of
                NONE => not (Real.isFinite (!bfBestT))
              | SOME h => Real.isFinite (!bfBestT) andalso approx (1.0e~11, #t h, !bfBestT)

            (* Brute-force closestPoint *)
            val bfMinD2 =
              List.foldl (fn (t, best) =>
                let val res = Geom3d.closestPointTriangle3 (Mesh.trianglePositions (sph, t), qPt)
                in Real.min (best, #distSq res) end) Real.posInf (List.tabulate (nt, fn i => i))
            val bvhCp = MeshBvh.closestPoint (bvh, qPt)
            val cpOk =
              case bvhCp of
                SOME ch => approx (1.0e~11, #dist ch, Math.sqrt bfMinD2)
              | NONE => false

            (* Brute-force queryBox *)
            val qBox : Geom3d.box3 = {
              minX = #x qPt - 0.6, minY = #y qPt - 0.6, minZ = #z qPt - 0.6,
              maxX = #x qPt + 0.6, maxY = #y qPt + 0.6, maxZ = #z qPt + 0.6
            }
            val bvhBoxIds = sortInts (MeshBvh.queryBox (bvh, qBox))
            val bfBoxIds =
              List.filter (fn t =>
                let
                  val (a, b, c) = Mesh.trianglePositions (sph, t)
                  val tb : Geom3d.box3 = {
                    minX = Real.min (#x a, Real.min (#x b, #x c)),
                    minY = Real.min (#y a, Real.min (#y b, #y c)),
                    minZ = Real.min (#z a, Real.min (#z b, #z c)),
                    maxX = Real.max (#x a, Real.max (#x b, #x c)),
                    maxY = Real.max (#y a, Real.max (#y b, #y c)),
                    maxZ = Real.max (#z a, Real.max (#z b, #z c))
                  }
                in
                  #maxX tb >= #minX qBox andalso #minX tb <= #maxX qBox
                  andalso #maxY tb >= #minY qBox andalso #minY tb <= #maxY qBox
                  andalso #maxZ tb >= #minZ qBox andalso #minZ tb <= #maxZ qBox
                end) (List.tabulate (nt, fn i => i))

            (* Winding number on point outside vs inside *)
            val r2 = #x qPt * #x qPt + #y qPt * #y qPt + #z qPt * #z qPt
            val w = MeshBvh.windingNumber (bvh, qPt)
            val wOk =
              if r2 < 0.5 then approx (1.0e~12, w, 1.0)
              else if r2 > 1.5 then approx (1.0e~12, w, 0.0)
              else true
          in
            Prop.holds (rayOk andalso cpOk andalso bvhBoxIds = bfBoxIds andalso wOk)
          end))
    end

  (* 4. MeshSpatial KD-tree & Octree vs brute-force *)
  fun lawSpatialVsBruteForce () =
    let
      val gen = Gen.pair (
        Gen.listOf (Gen.intRange (5, 25)) (genPt3 (~4.0, 4.0)),
        Gen.pair (genPt3 (~4.0, 4.0), genReal (0.5, 3.0)))
      fun show (pts, _) = "n=" ^ Int.toString (List.length pts)
    in
      runProp ("spatial-kdtree-octree-match-brute-force", 0w1004, 14,
        Prop.forAllGen (gen, show) (fn (ptList, (qPt, rad)) =>
          let
            val pts = Vector.mapi (fn (i, p) => (i, p)) (Vector.fromList ptList)
            val kd = MeshSpatial.buildKdTree pts
            val oct = MeshSpatial.buildPointOctree MeshSpatial.defaultOctreeConfig pts
            val k = Int.min (4, Vector.length pts)
            val kdK = MeshSpatial.kdNearestK (kd, qPt, k)
            val kdR = MeshSpatial.kdQueryRadius (kd, qPt, rad)
            val qBox : Geom3d.box3 = {
              minX = #x qPt - rad, minY = #y qPt - rad, minZ = #z qPt - rad,
              maxX = #x qPt + rad, maxY = #y qPt + rad, maxZ = #z qPt + rad
            }
            val kdB = sortInts (MeshSpatial.kdQueryBox (kd, qBox))
            val octB = sortInts (MeshSpatial.octreeQueryBox (oct, qBox))

            fun ins ((i1, d1), []) = [(i1, d1)]
              | ins (x as (i1, d1), (y as (i2, d2)) :: ys) =
                  if d1 < d2 orelse (Real.== (d1, d2) andalso i1 < i2) then x :: y :: ys
                  else y :: ins (x, ys)
            val bfAll = Vector.foldli (fn (i, (_, p), acc) => ins ((i, Geom3d.dist3 (qPt, p)), acc)) [] pts
            val bfK = List.take (bfAll, k)
            val bfR = List.filter (fn (_, d) => d <= rad) bfAll
            val bfB = List.map #1 (List.filter (fn (i, _) => Geom3d.containsPoint3 (qBox, #2 (Vector.sub (pts, i)))) (List.tabulate (Vector.length pts, fn i => (i, 0))))

            fun samePairs (xs, ys) =
              List.length xs = List.length ys
              andalso ListPair.all (fn ((i1, d1), (i2, d2)) => i1 = i2 andalso approx (1.0e~12, d1, d2)) (xs, ys)
          in
            Prop.holds (samePairs (kdK, bfK) andalso samePairs (kdR, bfR) andalso kdB = bfB andalso octB = bfB)
          end))
    end

  (* 5. HalfEdge random Euler-op invariant preservation *)
  fun lawHalfEdgeEulerOps () =
    let
      val oct = MeshRepair.weldVertices {tolerance = 1.0e~9, preserveAttributes = false}
                  (MeshPrim.platonic {solid = MeshPrim.Octahedron, radius = 1.0})
      val gen = Gen.listOf (Gen.intRange (4, 10)) (Gen.intRange (0, 100))
      fun show ops = "ops=" ^ Int.toString (List.length ops)
    in
      runProp ("halfedge-random-euler-ops-preserve-invariants", 0w1005, 12,
        Prop.forAllGen (gen, show) (fn seeds =>
          let
            fun step (s, he) =
              let
                val mode = s mod 4
              in
                if mode = 0 then
                  let
                    val f = s mod HalfEdge.faceCount he
                    val h = HalfEdge.faceHalfEdge (he, f)
                    val p0 = HalfEdge.position (he, HalfEdge.origin (he, h))
                    val p1 = HalfEdge.position (he, HalfEdge.target (he, h))
                    val p2 = HalfEdge.position (he, HalfEdge.target (he, HalfEdge.next (he, h)))
                    val cen = Geom3d.pt3 ((#x p0 + #x p1 + #x p2) / 3.0, (#y p0 + #y p1 + #y p2) / 3.0, (#z p0 + #z p1 + #z p2) / 3.0)
                    val (he', _) = HalfEdge.splitFace (he, f, cen)
                  in
                    HalfEdge.verifyInvariants he';
                    he'
                  end
                else if mode = 1 then
                  let
                    val e = s mod HalfEdge.edgeCount he
                    val (h0, _) = HalfEdge.edgeHalfEdges (he, e)
                    val mid = Geom3d.lerp3 (
                      HalfEdge.position (he, HalfEdge.origin (he, h0)),
                      HalfEdge.position (he, HalfEdge.target (he, h0)), 0.5)
                    val (he', _) = HalfEdge.splitEdge (he, e, mid)
                  in
                    HalfEdge.verifyInvariants he';
                    he'
                  end
                else if mode = 2 then
                  let
                    val ec = HalfEdge.edgeCount he
                    val cand = List.find (fn k => HalfEdge.canFlipEdge (he, (s + k) mod ec)) (List.tabulate (ec, fn k => k))
                  in
                    case cand of
                      SOME k =>
                        let val he' = HalfEdge.flipEdge (he, (s + k) mod ec)
                        in HalfEdge.verifyInvariants he'; he' end
                    | NONE => he
                  end
                else
                  let
                    val ec = HalfEdge.edgeCount he
                    val cand = List.find (fn k => HalfEdge.canCollapseEdge (he, (s + k) mod ec)) (List.tabulate (ec, fn k => k))
                  in
                    case cand of
                      SOME k =>
                        let
                          val e = (s + k) mod ec
                          val (h0, _) = HalfEdge.edgeHalfEdges (he, e)
                          val mid = Geom3d.lerp3 (
                            HalfEdge.position (he, HalfEdge.origin (he, h0)),
                            HalfEdge.position (he, HalfEdge.target (he, h0)), 0.5)
                          val (he', _) = HalfEdge.collapseEdge (he, e, mid)
                        in
                          HalfEdge.verifyInvariants he';
                          he'
                        end
                    | NONE => he
                  end
              end
            val heFinal = List.foldl step (HalfEdge.fromMesh oct) seeds
          in
            Prop.holds (
              HalfEdge.isClosed heFinal
              andalso HalfEdge.eulerCharacteristic heFinal = 2
              andalso HalfEdge.genus heFinal = SOME 0)
          end))
    end

  (* 6. MeshHull orient3d >= 0 & Delaunay insphere <= 0 *)
  fun lawHullAndDelaunayPredicates () =
    let
      val gen = Gen.listOf (Gen.intRange (6, 10)) (genPt3 (~3.0, 3.0))
      fun show pts = "n=" ^ Int.toString (List.length pts)
    in
      runProp ("hull-orient3d-and-delaunay-insphere", 0w1006, 6,
        Prop.forAllGen (gen, show) (fn ptList =>
          let
            val pts = Vector.fromList ptList
            val hullOpt =
              (SOME (MeshHull.convexHull pts))
              handle MeshError.MeshError {category = MeshError.Degenerate, ...} => NONE
          in
            case hullOpt of
              NONE => Prop.==> (false, fn () => Prop.holds true)
            | SOME hull =>
                let
                  val tets = MeshHull.delaunay3d pts
                  val hm = #mesh hull
                  val np = Vector.length pts
                  val hullOk =
                    List.all (fn t =>
                      let val (a, b, c) = Mesh.trianglePositions (hm, t)
                      in List.all (fn i => Geom3d.orient3d (a, b, c, Vector.sub (pts, i)) >= 0.0) (List.tabulate (np, fn i => i)) end)
                      (List.tabulate (Mesh.triangleCount hm, fn t => t))
                  val ts = #tetrahedra tets
                  val tpts = #points tets
                  val npT = Vector.length tpts
                  val delOk =
                    Vector.length ts >= 1
                    andalso List.all (fn t =>
                      let
                        val (i, j, k, l) = Vector.sub (ts, t)
                        val a = Vector.sub (tpts, i)
                        val b = Vector.sub (tpts, j)
                        val c = Vector.sub (tpts, k)
                        val d = Vector.sub (tpts, l)
                      in
                        Geom3d.orient3d (a, b, c, d) > 0.0
                        andalso List.all (fn p =>
                          p = i orelse p = j orelse p = k orelse p = l
                          orelse Geom3d.insphere (a, b, c, d, Vector.sub (tpts, p)) <= 0.0)
                          (List.tabulate (npT, fn p => p))
                      end) (List.tabulate (Vector.length ts, fn t => t))
                in
                  Prop.holds (hullOk andalso delOk)
                end
          end))
    end

  (* 7. MeshRepair Mirtich mass properties under rigid transforms *)
  fun lawMassPropertiesRigidInvariance () =
    let
      val cyl = MeshRepair.weldVertices {tolerance = 1.0e~9, preserveAttributes = false}
                  (MeshPrim.cylinder {radiusBottom = 1.0, radiusTop = 0.6, height = 2.5, slices = 16, stacks = 2, capped = true})
      val mp0 = MeshRepair.massProperties {density = 1.7} cyl
      val (m0a, m0b, m0c) = #principalMoments mp0
      val gen = Gen.pair (genVec3 (~8.0, 8.0), genUnitQuat)
      fun show _ = "<rigid>"
    in
      runProp ("mass-properties-rigid-transform-invariance", 0w1007, 10,
        Prop.forAllGen (gen, show) (fn (tr, q) =>
          let
            val xf = Geom3d.mat4Compose {
              translation = tr, rotation = q, scale = Geom3d.vec3 (1.0, 1.0, 1.0)
            }
            val mp1 = MeshRepair.massProperties {density = 1.7} (Mesh.transform (xf, cyl))
            val (m1a, m1b, m1c) = #principalMoments mp1
            val comExp = Geom3d.transformPoint4 (xf, #centerOfMass mp0)
          in
            Prop.holds (
              approx (1.0e~10, #surfaceArea mp1, #surfaceArea mp0)
              andalso approx (1.0e~10, #signedVolume mp1, #signedVolume mp0)
              andalso approx (1.0e~10, Geom3d.dist3 (#centerOfMass mp1, comExp), 0.0)
              andalso approx (1.0e~9, m1a, m0a)
              andalso approx (1.0e~9, m1b, m0b)
              andalso approx (1.0e~9, m1c, m0c))
          end))
    end

  (* 8. MeshCsg inclusion-exclusion volume identity (< 1e-9) on overlapping, coplanar, grazing *)
  fun lawCsgInclusionExclusion () =
    let
      val baseBox = MeshRepair.weldVertices {tolerance = 1.0e~9, preserveAttributes = false}
                      (MeshPrim.box {width = 2.0, height = 2.0, depth = 2.0})
      val gen = Gen.triple (
        Gen.oneOf [Gen.return 0.0, Gen.return 1.0, Gen.return 2.0, genReal (0.2, 1.6)],
        Gen.oneOf [Gen.return 0.0, Gen.return 1.0, Gen.return 2.0, genReal (~1.5, 1.5)],
        Gen.oneOf [Gen.return 0.0, genReal (~1.2, 1.2)])
      fun show (x, y, z) = "(" ^ Real.toString x ^ "," ^ Real.toString y ^ "," ^ Real.toString z ^ ")"
    in
      runProp ("csg-inclusion-exclusion-volume-identity", 0w1008, 4,
        Prop.forAllGen (gen, show) (fn (dx, dy, dz) =>
          let
            val boxB = Mesh.transform (Geom3d.translate4 (dx, dy, dz), baseBox)
            val va = MeshRepair.signedVolume baseBox
            val vb = MeshRepair.signedVolume boxB
            val vu = MeshRepair.signedVolume (MeshCsg.union (baseBox, boxB))
            val vi = MeshRepair.signedVolume (MeshCsg.intersect (baseBox, boxB))
            val vd = MeshRepair.signedVolume (MeshCsg.difference (baseBox, boxB))
            val vx = MeshRepair.signedVolume (MeshCsg.xor (baseBox, boxB))
          in
            Prop.holds (
              approx (1.0e~9, vu, va + vb - vi)
              andalso approx (1.0e~9, vd, va - vi)
              andalso approx (1.0e~9, vx, va + vb - 2.0 * vi))
          end))
    end

  (* 9. MeshDiffGeom Gauss-Bonnet & Heat Method *)
  fun lawDiffGeomGaussBonnetAndHeat () =
    let
      val torus = MeshRepair.weldVertices {tolerance = 1.0e~9, preserveAttributes = false}
                    (MeshPrim.torus {majorRadius = 2.0, minorRadius = 0.6, majorSegments = 12, minorSegments = 8})
      val totalK = MeshDiffGeom.totalGaussianCurvature torus
      val heat = MeshDiffGeom.prepareHeatSolver {timeFactor = 1.0} torus
      val nv = Mesh.vertexCount torus
      val gen = Gen.pair (Gen.intRange (0, nv - 1), Gen.intRange (0, nv - 1))
      fun show (a, b) = Int.toString a ^ " <-> " ^ Int.toString b
    in
      runProp ("diffgeom-gauss-bonnet-and-heat", 0w1009, 6,
        Prop.forAllGen (gen, show) (fn (src, dst) =>
          let
            val dSrc = MeshDiffGeom.heatDistances (heat, [src])
            val dDst = MeshDiffGeom.heatDistances (heat, [dst])
            val allNonNeg = RealVector.foldl (fn (v, ok) => ok andalso Real.isFinite v andalso v >= ~1.0e~9) true dSrc
          in
            Prop.holds (
              approx (1.0e~11, totalK, 0.0)
              andalso approx (1.0e~9, RealVector.sub (dSrc, src), 0.0)
              andalso allNonNeg
              andalso Real.isFinite (RealVector.sub (dDst, src)))
          end))
    end

  (* 10. MeshParam LSCM 0 flipped triangles *)
  fun lawLscmZeroFlips () =
    let
      val grid = MeshPrim.plane {width = 2.0, depth = 2.0, segX = 3, segZ = 3}
      val pos0 = Mesh.positions grid
      val nv = Mesh.vertexCount grid
      val gen = Gen.pair (genReal (0.1, 0.5), genReal (0.5, 2.5))
      fun show (amp, freq) = "amp=" ^ Real.toString amp ^ " freq=" ^ Real.toString freq
    in
      runProp ("param-lscm-zero-flips", 0w1010, 10,
        Prop.forAllGen (gen, show) (fn (amp, freq) =>
          let
            val warped = RealVector.tabulate (3 * nv, fn idx =>
              let val v = idx div 3
              in
                if idx mod 3 = 1 then
                  amp * Math.sin (freq * RealVector.sub (pos0, 3 * v)) * Math.cos (freq * RealVector.sub (pos0, 3 * v + 2))
                else RealVector.sub (pos0, idx)
              end)
            val disk = Mesh.fromRaw {
              name = NONE, positions = warped, indices = Mesh.indices grid,
              normals = NONE, tangents = NONE, texcoords0 = NONE, texcoords1 = NONE,
              colors = NONE, joints = NONE, weights = NONE, materialIds = NONE,
              morphTargets = Vector.fromList [], customVertexAttrs = [], customFaceAttrs = []
            }
            val uvDisk = MeshParam.lscm {pinA = NONE, pinB = NONE} disk
            val rep = MeshParam.uvDistortion uvDisk
          in
            Prop.holds (#flippedTriangles rep = 0 andalso #zeroAreaUvTriangles rep = 0)
          end))
    end

  (* 11. MeshPointCloud ICP transform recovery < 1e-8 *)
  fun lawIcpTransformRecovery () =
    let
      val asymBox = MeshPrim.box {width = 2.0, height = 3.0, depth = 5.0}
      val target = MeshPointCloud.sampleMeshSurface {count = 90, seed = 0w55} asymBox
      val gen = Gen.pair (genVec3 (~0.15, 0.15), Gen.pair (genUnitAxis, genReal (~0.25, 0.25)))
      fun show _ = "<icp-rigid>"
    in
      runProp ("pointcloud-icp-recovery", 0w1011, 4,
        Prop.forAllGen (gen, show) (fn (tr, (axis, ang)) =>
          let
            val xf = Geom3d.mat4Compose {
              translation = tr,
              rotation = Geom3d.quatFromAxisAngle (axis, ang),
              scale = Geom3d.vec3 (1.0, 1.0, 1.0)
            }
            val invXf = valOf (Geom3d.invert4 xf)
            val src = MeshPointCloud.transform (invXf, target)
            val res = MeshPointCloud.icp {
              metric = MeshPointCloud.PointToPoint,
              maxIterations = 80,
              tolerance = 1.0e~12,
              maxCorrespondenceDist = NONE,
              trimFraction = 1.0,
              initialTransform = Geom3d.identity4
            } {source = src, target = target}
          in
            Prop.holds (#converged res andalso #rmse res < 1.0e~8)
          end))
    end

  (* 12. MeshScene skinning & Hermite cubic spline *)
  fun lawSceneCubicSplineAndSkin () =
    let
      val box = MeshPrim.box {width = 1.0, height = 1.0, depth = 1.0}
      val nv = Mesh.vertexCount box
      val jointsVec = Vector.tabulate (4 * nv, fn _ => 0)
      val weightsVec = RealVector.tabulate (4 * nv, fn i => if i mod 4 = 0 then 1.0 else 0.0)
      val skinned = Mesh.fromRaw {
        name = NONE, positions = Mesh.positions box, indices = Mesh.indices box,
        normals = Mesh.normals box, tangents = NONE, texcoords0 = NONE, texcoords1 = NONE,
        colors = NONE, joints = SOME jointsVec, weights = SOME weightsVec,
        materialIds = NONE, morphTargets = Vector.fromList [],
        customVertexAttrs = [], customFaceAttrs = []
      }
      val gen = Gen.pair (
        Gen.triple (genReal (~5.0, 5.0), genReal (~5.0, 5.0), genReal (0.0, 1.0)),
        Gen.pair (genVec3 (~3.0, 3.0), genUnitQuat))
      fun show ((x0, x1, t), _) = Real.toString x0 ^ "->" ^ Real.toString x1 ^ " @" ^ Real.toString t
    in
      runProp ("scene-hermite-cubic-spline-and-skin", 0w1012, 12,
        Prop.forAllGen (gen, show) (fn ((x0, x1, t), (ibmTr, qRot)) =>
          let
            val ibm = Geom3d.translate4 (#dx ibmTr, #dy ibmTr, #dz ibmTr)
            val skinRec : MeshScene.skin = {
              name = NONE, skeletonRoot = SOME 0,
              joints = Vector.fromList [0],
              inverseBindMatrices = Vector.fromList [ibm]
            }
            val sc : MeshScene.scene = {
              name = NONE, meshes = Vector.fromList [skinned],
              materials = Vector.fromList [MeshScene.defaultMaterial],
              images = Vector.fromList [], textures = Vector.fromList [], samplers = Vector.fromList [],
              cameras = Vector.fromList [], lights = Vector.fromList [],
              nodes = Vector.fromList [
                {name = NONE,
                 transform = MeshScene.TransformTrs {
                   translation = Geom3d.vec3 (x0, 0.0, 0.0),
                   rotation = qRot,
                   scale = Geom3d.vec3 (1.0, 1.0, 1.0)
                 },
                 children = Vector.fromList [],
                 meshIndex = NONE, skinIndex = NONE, cameraIndex = NONE, lightIndex = NONE,
                 morphWeights = NONE, instanceTransforms = NONE},
                {name = NONE, transform = MeshScene.identityTransform, children = Vector.fromList [0],
                 meshIndex = SOME 0, skinIndex = SOME 0, cameraIndex = NONE, lightIndex = NONE,
                 morphWeights = NONE, instanceTransforms = NONE}
              ],
              roots = Vector.fromList [1],
              skins = Vector.fromList [skinRec],
              animations = Vector.fromList [{
                name = NONE,
                channels = Vector.fromList [{
                  targetNode = 0,
                  path = MeshScene.AnimTranslation,
                  interp = MeshScene.AnimCubicSpline,
                  times = RealVector.fromList [0.0, 1.0],
                  values = RealVector.fromList [
                    0.0, 0.0, 0.0,  x0, 0.0, 0.0,  0.0, 0.0, 0.0,
                    0.0, 0.0, 0.0,  x1, 0.0, 0.0,  0.0, 0.0, 0.0
                  ]
                }]
              }]
            }
            val pose = MeshScene.evaluateAnimation {animIndex = 0, timeSec = t, loop = false} sc
            (* Hermite h00(t) = 2t^3 - 3t^2 + 1, h01(t) = -2t^3 + 3t^2 *)
            val t2 = t * t
            val t3 = t2 * t
            val h00 = 2.0 * t3 - 3.0 * t2 + 1.0
            val h01 = ~2.0 * t3 + 3.0 * t2
            val expX = h00 * x0 + h01 * x1
            val worldBone = Vector.sub (#worldTransforms pose, 0)
            val skinOut = MeshScene.evaluateSkin {
              mesh = skinned, skin = SOME skinRec, pose = pose, morphWeights = NONE
            }
            val refOut = Mesh.transform (Geom3d.mul4 (worldBone, ibm), skinned)
            val sPos = Mesh.positions skinOut
            val rPos = Mesh.positions refOut
            val sNrm = valOf (Mesh.normals skinOut)
            val rNrm = valOf (Mesh.normals refOut)
            val skinExact =
              List.all (fn i =>
                approx (1.0e~12, RealVector.sub (sPos, i), RealVector.sub (rPos, i))
                andalso approx (1.0e~12, RealVector.sub (sNrm, i), RealVector.sub (rNrm, i)))
                (List.tabulate (3 * nv, fn i => i))
            val expectedPos0 = Geom3d.transformPoint4 (
              Geom3d.mul4 (Geom3d.mat4Compose {
                translation = Geom3d.vec3 (expX, 0.0, 0.0),
                rotation = qRot,
                scale = Geom3d.vec3 (1.0, 1.0, 1.0)
              }, ibm),
              Mesh.vertexPos (skinned, 0))
          in
            Prop.holds (
              skinExact
              andalso approx (1.0e~9, RealVector.sub (sPos, 0), #x expectedPos0)
              andalso approx (1.0e~9, RealVector.sub (sPos, 1), #y expectedPos0)
              andalso approx (1.0e~9, RealVector.sub (sPos, 2), #z expectedPos0))
          end))
    end

  val tests =
    Test.describe "mesh/props"
      [Test.it "law-mesh-tangents-and-transform" lawMeshTangentsAndTransform,
       Test.it "law-polymesh-earcut-area" lawPolyMeshEarcutArea,
       Test.it "law-bvh-vs-bruteforce" lawBvhVsBruteForce,
       Test.it "law-spatial-vs-bruteforce" lawSpatialVsBruteForce,
       Test.it "law-halfedge-euler-ops" lawHalfEdgeEulerOps,
       Test.it "law-hull-and-delaunay-predicates" lawHullAndDelaunayPredicates,
       Test.it "law-mass-properties-rigid-invariance" lawMassPropertiesRigidInvariance,
       Test.it "law-csg-inclusion-exclusion" lawCsgInclusionExclusion,
       Test.it "law-diffgeom-gauss-bonnet-and-heat" lawDiffGeomGaussBonnetAndHeat,
       Test.it "law-lscm-zero-flips" lawLscmZeroFlips,
       Test.it "law-icp-transform-recovery" lawIcpTransformRecovery,
       Test.it "law-scene-cubic-spline-and-skin" lawSceneCubicSplineAndSkin]
end

structure MeshPropsTestsMain =
  Main (struct val name = "mesh/props" val tests = MeshPropsTests.tests end)
val () = MeshPropsTestsMain.main ()
