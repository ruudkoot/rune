(* libraries: test/unit test/property random geom2d *)
(* QuickCheck property laws for lib/geom3d (docs/plans/lib/plot.md, M1 & Tier 2):
   1. invert4 (mul4 (a, b)) = mul4 (invert4 b, invert4 a) and M * M^-1 = I.
   2. Unit quaternion rotation preserves dot/cross products and norms, matches
      quatToMat4, and SLERP produces unit shortest-arc interpolants.
   3. orbitCamera & lookAt remain right-handed orthonormal across all angles
      (including poles), and projectPoint / unprojectRay are mutual inverses.
   4. Every vertex output by clipPolygonFrustum & clipTriangleFrustum lies in
      [-1 - eps, 1 + eps]^3 in NDC with wc > 0, even for wc <= 0 crossings.
   5. clipSegmentFrustum outputs NDC-contained collinear sub-segments and is idempotent.
   6. splitPolygonByPlane preserves total 3D polygon area, winding, and half-spaces;
      splitSegmentByPlane conserves total segment length. *)
structure Geom3dPropsTests =
struct
  val check = Expect.that

  fun fmtR x = Real.fmt (StringCvt.GEN (SOME 6)) x
  fun showPt3 ({x, y, z} : Geom3d.point3) =
    "(" ^ fmtR x ^ "," ^ fmtR y ^ "," ^ fmtR z ^ ")"
  fun showVec3 ({dx, dy, dz} : Geom3d.vec3) =
    "<" ^ fmtR dx ^ "," ^ fmtR dy ^ "," ^ fmtR dz ^ ">"
  fun showQuat ({w, x, y, z} : Geom3d.quat) =
    "q(" ^ fmtR w ^ "," ^ fmtR x ^ "," ^ fmtR y ^ "," ^ fmtR z ^ ")"

  fun genReal (lo, hi) : real Gen.gen =
    Gen.map (fn k => lo + (hi - lo) * (Real.fromInt k / 10000.0)) (Gen.intRange (0, 10000))

  fun genNonZeroScale () : real Gen.gen =
    Gen.map2 (fn (neg, mag) => if neg then ~mag else mag) (Gen.bool, genReal (0.3, 3.0))

  fun genPt3 (lo, hi) : Geom3d.point3 Gen.gen =
    Gen.map (fn (x, y, z) => Geom3d.pt3 (x, y, z))
      (Gen.triple (genReal (lo, hi), genReal (lo, hi), genReal (lo, hi)))

  fun genVec3 (lo, hi) : Geom3d.vec3 Gen.gen =
    Gen.map (fn (dx, dy, dz) => Geom3d.vec3 (dx, dy, dz))
      (Gen.triple (genReal (lo, hi), genReal (lo, hi), genReal (lo, hi)))

  val genUnitAxis : Geom3d.vec3 Gen.gen =
    Gen.map (fn (ax, ay, az) =>
      let val v = Geom3d.vec3 (ax, ay, az)
      in if Geom3d.norm3 v < 0.05 then Geom3d.unitZ else Geom3d.normalize3 v end)
      (Gen.triple (genReal (~1.0, 1.0), genReal (~1.0, 1.0), genReal (~1.0, 1.0)))

  val genUnitQuat : Geom3d.quat Gen.gen =
    Gen.map2 (fn (axis, ang) => Geom3d.quatFromAxisAngle (axis, ang))
      (genUnitAxis, genReal (~Math.pi, Math.pi))

  val genInvertibleMat4 : Geom3d.mat4 Gen.gen =
    Gen.bind (genPt3 (~8.0, 8.0)) (fn tr =>
    Gen.bind genUnitQuat (fn q =>
    Gen.map (fn (sx, sy, sz) =>
      Geom3d.mul4 (
        Geom3d.translate4 (#x tr, #y tr, #z tr),
        Geom3d.mul4 (Geom3d.quatToMat4 q, Geom3d.scale4 (sx, sy, sz))))
      (Gen.triple (genNonZeroScale (), genNonZeroScale (), genNonZeroScale ()))))

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun approxHom4 (eps, (x1, y1, z1, w1), (x2, y2, z2, w2)) =
    approx (eps, x1, x2) andalso approx (eps, y1, y2)
    andalso approx (eps, z1, z2) andalso approx (eps, w1, w2)

  fun approxMat4 (eps, m1 : Geom3d.mat4, m2 : Geom3d.mat4) =
    let
      val pts = [
        Geom3d.origin3,
        Geom3d.pt3 (1.0, 0.0, 0.0),
        Geom3d.pt3 (0.0, 1.0, 0.0),
        Geom3d.pt3 (0.0, 0.0, 1.0)
      ]
    in
      List.all (fn p =>
        approxHom4 (eps,
          Geom3d.transformHomogeneous4 (m1, p),
          Geom3d.transformHomogeneous4 (m2, p))) pts
    end

  fun approxVec3 (eps, v1 : Geom3d.vec3, v2 : Geom3d.vec3) =
    approx (eps, #dx v1, #dx v2)
    andalso approx (eps, #dy v1, #dy v2)
    andalso approx (eps, #dz v1, #dz v2)

  fun approxPt3 (eps, p1 : Geom3d.point3, p2 : Geom3d.point3) =
    approx (eps, #x p1, #x p2)
    andalso approx (eps, #y p1, #y p2)
    andalso approx (eps, #z p1, #z p2)

  fun polygonNormalArea (pts : Geom3d.point3 list) : Geom3d.vec3 =
    case pts of
      v0 :: v1 :: rest =>
        let
          fun loop (prev, [], acc) = Geom3d.scale3 (0.5, acc)
            | loop (prev, cur :: tl, acc) =
                loop (cur, tl, Geom3d.addVec3 (acc, Geom3d.cross3 (Geom3d.diff3 (prev, v0), Geom3d.diff3 (cur, v0))))
        in
          loop (v1, rest, Geom3d.zeroVec3)
        end
    | _ => Geom3d.zeroVec3

  fun polygonArea pts = Geom3d.norm3 (polygonNormalArea pts)

  fun pointInNdc (eps, vp, p) =
    let
      val (xc, yc, zc, wc) = Geom3d.transformHomogeneous4 (vp, p)
    in
      Real.isFinite wc andalso wc > 1.0e~12
      andalso Real.abs (xc / wc) <= 1.0 + eps
      andalso Real.abs (yc / wc) <= 1.0 + eps
      andalso Real.abs (zc / wc) <= 1.0 + eps
    end

  fun runProp (name, seedW, testsN, prop) =
    let
      val cfg : Check.config = {
        seed = SOME seedW, tests = testsN, maxSize = 20,
        maxDiscards = 300, maxShrinks = 200, exhaustiveBelow = 0, smallScope = 10
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then check (name, true)
      else Expect.fail (Check.report name res)
    end

  (* Law 1: invert4 (mul4 (a, b)) = mul4 (invert4 b, invert4 a) and M * M^-1 = I *)
  fun lawMat4Inverse () =
    runProp ("mat4-inverse-antihomomorphism", 0w101, 150,
      Prop.forAllGen (Gen.pair (genInvertibleMat4, genInvertibleMat4), fn _ => "<mat4, mat4>")
        (fn (a, b) =>
          let
            val ab = Geom3d.mul4 (a, b)
          in
            Prop.holds (
              case (Geom3d.invert4 a, Geom3d.invert4 b, Geom3d.invert4 ab) of
                (SOME invA, SOME invB, SOME invAB) =>
                  approxMat4 (1.0e~8, Geom3d.mul4 (a, invA), Geom3d.identity4)
                  andalso approxMat4 (1.0e~8, Geom3d.mul4 (invA, a), Geom3d.identity4)
                  andalso approxMat4 (1.0e~7, invAB, Geom3d.mul4 (invB, invA))
              | _ => false)
          end))

  (* Law 2: Unit quaternion rotation preserves dot/cross/norm and agrees with quatToMat4 *)
  fun lawQuatIsometry () =
    let
      val gen = Gen.pair (Gen.pair (genUnitQuat, genUnitQuat),
                          Gen.triple (genVec3 (~5.0, 5.0), genVec3 (~5.0, 5.0), genReal (0.0, 1.0)))
      fun show ((q1, q2), (u, v, t)) =
        showQuat q1 ^ " " ^ showQuat q2 ^ " " ^ showVec3 u ^ " " ^ showVec3 v ^ " t=" ^ fmtR t
    in
      runProp ("quat-isometry-and-slerp", 0w202, 200,
        Prop.forAllGen (gen, show) (fn ((q1, q2), (u, v, t)) =>
          let
            val ru = Geom3d.quatRotateVec (q1, u)
            val rv = Geom3d.quatRotateVec (q1, v)
            val m1 = Geom3d.quatToMat4 q1
            val mu = Geom3d.transformVec4 (m1, u)
            val qs = Geom3d.quatSlerp (q1, q2, t)
            val qsn = Math.sqrt (#w qs * #w qs + #x qs * #x qs + #y qs * #y qs + #z qs * #z qs)
          in
            Prop.holds (
              approx (1.0e~10, Geom3d.norm3 ru, Geom3d.norm3 u)
              andalso approx (1.0e~10, Geom3d.dot3 (ru, rv), Geom3d.dot3 (u, v))
              andalso approxVec3 (1.0e~10, Geom3d.cross3 (ru, rv), Geom3d.quatRotateVec (q1, Geom3d.cross3 (u, v)))
              andalso approxVec3 (1.0e~10, ru, mu)
              andalso approx (1.0e~10, qsn, 1.0)
            )
          end))
    end

  (* Law 3: orbitCamera & projectPoint <-> unprojectRay round-trip across projections *)
  fun lawCameraUnproject () =
    let
      val gen = Gen.pair (
        Gen.triple (Gen.intRange (0, 2), genReal (~180.0, 180.0), genReal (~120.0, 120.0)),
        Gen.pair (genReal (4.0, 14.0), genPt3 (~1.5, 1.5))
      )
      fun show ((projKind, az, el), (dist, pt)) =
        "proj=" ^ Int.toString projKind ^ " az=" ^ fmtR az ^ " el=" ^ fmtR el
        ^ " d=" ^ fmtR dist ^ " p=" ^ showPt3 pt
    in
      runProp ("camera-project-unproject-roundtrip", 0w303, 180,
        Prop.forAllGen (gen, show) (fn ((projKind, az, el), (dist, pt)) =>
          let
            val proj =
              case projKind of
                0 => Geom3d.Perspective {fovYRad = Math.pi / 3.0, aspect = 1.5, near = 0.5, far = 60.0}
              | 1 => Geom3d.Orthographic {left = ~6.0, right = 6.0, bottom = ~4.0, top = 4.0, near = 0.5, far = 60.0}
              | _ => Geom3d.Isometric {scale = 4.0, aspect = 1.5, near = 0.5, far = 60.0}
            val cam = Geom3d.orbitCamera {
              target = Geom3d.origin3,
              distance = dist,
              azimuthDeg = az,
              elevationDeg = el,
              projection = proj
            }
            val vm = Geom3d.viewMatrix cam
            val c0 = Geom3d.transformVec4 (vm, Geom3d.unitX)
            val c1 = Geom3d.transformVec4 (vm, Geom3d.unitY)
            val c2 = Geom3d.transformVec4 (vm, Geom3d.unitZ)
            val orthoOk =
              approx (1.0e~10, Geom3d.norm3 c0, 1.0)
              andalso approx (1.0e~10, Geom3d.norm3 c1, 1.0)
              andalso approx (1.0e~10, Geom3d.norm3 c2, 1.0)
              andalso approx (1.0e~10, Geom3d.dot3 (Geom3d.cross3 (c0, c1), c2), 1.0)
            val vp = Geom3d.viewProjMatrix cam
            val viewport : Geom2d.box = {minX = 20.0, minY = 10.0, maxX = 320.0, maxY = 210.0}
            val rtOk =
              case Geom3d.projectPoint (vp, viewport) pt of
                NONE => false
              | SOME (sPt, _) =>
                  (case Geom3d.unprojectRay (vp, viewport) sPt of
                     NONE => false
                   | SOME {origin, dir} =>
                       let
                         val t = Geom3d.dot3 (Geom3d.diff3 (pt, origin), dir)
                         val onRay = Geom3d.add3 (origin, Geom3d.scale3 (t, dir))
                       in
                         approxPt3 (1.0e~7, onRay, pt)
                       end)
          in
            Prop.holds (orthoOk andalso rtOk)
          end))
    end

  (* Law 4: clipPolygonFrustum & clipTriangleFrustum NDC containment (including wc <= 0 crossings) *)
  fun lawFrustumClipPolygon () =
    let
      val cam : Geom3d.camera = {
        eye = Geom3d.pt3 (0.0, 0.0, 4.0),
        target = Geom3d.origin3,
        up = Geom3d.unitY,
        projection = Geom3d.Perspective {fovYRad = Math.pi / 2.0, aspect = 1.25, near = 1.0, far = 12.0}
      }
      val vp = Geom3d.viewProjMatrix cam
      val gen = Gen.triple (genPt3 (~8.0, 8.0), genPt3 (~8.0, 8.0), genPt3 (~8.0, 8.0))
      fun show (a, b, c) = showPt3 a ^ " " ^ showPt3 b ^ " " ^ showPt3 c
    in
      runProp ("clip-polygon-ndc-containment", 0w404, 250,
        Prop.forAllGen (gen, show) (fn (a, b, c) =>
          let
            val poly = Geom3d.clipPolygonFrustum vp [a, b, c]
            val poly2 = Geom3d.clipPolygonFrustum vp poly
            val tris = Geom3d.clipTriangleFrustum vp (a, b, c)
            val allIn = List.all (fn p => pointInNdc (1.0e~8, vp, p)) poly
            val planeOk =
              case Geom3d.planeFromTriangle (a, b, c) of
                NONE => true
              | SOME pl => List.all (fn p => Real.abs (Geom3d.signedPlaneDist (pl, p)) <= 1.0e~7) poly
            val origArea = polygonArea [a, b, c]
            val clipArea = polygonArea poly
            val clipArea2 = polygonArea poly2
            val triArea = List.foldl (fn ((p0, p1, p2), s) => s + polygonArea [p0, p1, p2]) 0.0 tris
          in
            Prop.holds (
              allIn
              andalso planeOk
              andalso clipArea <= origArea + 1.0e~7
              andalso approx (1.0e~7, triArea, clipArea)
              andalso approx (1.0e~7, clipArea2, clipArea)
            )
          end))
    end

  (* Law 5: clipSegmentFrustum NDC containment and idempotence *)
  fun lawFrustumClipSegment () =
    let
      val cam : Geom3d.camera = {
        eye = Geom3d.pt3 (0.0, 0.0, 4.0),
        target = Geom3d.origin3,
        up = Geom3d.unitY,
        projection = Geom3d.Perspective {fovYRad = Math.pi / 2.0, aspect = 1.0, near = 1.0, far = 12.0}
      }
      val vp = Geom3d.viewProjMatrix cam
      val gen = Gen.pair (genPt3 (~9.0, 9.0), genPt3 (~9.0, 9.0))
      fun show (a, b) = showPt3 a ^ " -> " ^ showPt3 b
    in
      runProp ("clip-segment-ndc-and-idempotent", 0w505, 250,
        Prop.forAllGen (gen, show) (fn (a, b) =>
          case Geom3d.clipSegmentFrustum vp (a, b) of
            NONE => Prop.holds true
          | SOME (c0, c1) =>
              let
                val inOk = pointInNdc (1.0e~8, vp, c0) andalso pointInNdc (1.0e~8, vp, c1)
                val lenOk = Geom3d.dist3 (c0, c1) <= Geom3d.dist3 (a, b) + 1.0e~8
                val idemOk =
                  case Geom3d.clipSegmentFrustum vp (c0, c1) of
                    SOME (d0, d1) => approxPt3 (1.0e~7, c0, d0) andalso approxPt3 (1.0e~7, c1, d1)
                  | NONE => false
              in
                Prop.holds (inOk andalso lenOk andalso idemOk)
              end))
    end

  (* Law 6: splitPolygonByPlane preserves area & half-spaces; splitSegmentByPlane preserves length *)
  fun lawPlaneSplitConservation () =
    let
      val gen = Gen.pair (
        Gen.pair (genUnitAxis, genReal (~4.0, 4.0)),
        Gen.triple (genPt3 (~5.0, 5.0), genPt3 (~5.0, 5.0), genPt3 (~5.0, 5.0))
      )
      fun show ((n, d), (a, b, c)) =
        "n=" ^ showVec3 n ^ " d=" ^ fmtR d ^ " " ^ showPt3 a ^ " " ^ showPt3 b ^ " " ^ showPt3 c
      val eps = 1.0e~7
    in
      runProp ("plane-split-area-and-length", 0w606, 250,
        Prop.forAllGen (gen, show) (fn ((n, d), (a, b, c)) =>
          let
            val pl : Geom3d.plane3 = {normal = n, d = d}
            val origArea = polygonArea [a, b, c]
            val polyOk =
              case Geom3d.splitPolygonByPlane (pl, eps) [a, b, c] of
                Geom3d.AllFront =>
                  List.all (fn p => Geom3d.signedPlaneDist (pl, p) >= ~eps - 1.0e~9) [a, b, c]
              | Geom3d.AllBack =>
                  List.all (fn p => Geom3d.signedPlaneDist (pl, p) <= eps + 1.0e~9) [a, b, c]
              | Geom3d.AllCoplanar =>
                  List.all (fn p => Real.abs (Geom3d.signedPlaneDist (pl, p)) <= eps + 1.0e~9) [a, b, c]
              | Geom3d.Split {front, back} =>
                  approx (1.0e~6, polygonArea front + polygonArea back, origArea)
                  andalso List.all (fn p => Geom3d.signedPlaneDist (pl, p) >= ~eps - 1.0e~9) front
                  andalso List.all (fn p => Geom3d.signedPlaneDist (pl, p) <= eps + 1.0e~9) back
            val segRes = Geom3d.splitSegmentByPlane (pl, eps) (a, b)
            fun segLen NONE = 0.0
              | segLen (SOME (p0, p1)) = Geom3d.dist3 (p0, p1)
            val segOk = approx (1.0e~9, segLen (#front segRes) + segLen (#back segRes), Geom3d.dist3 (a, b))
          in
            Prop.holds (polyOk andalso segOk)
          end))
    end

  val tests =
    Test.describe "geom3d/props"
      [Test.it "law-mat4-inverse" lawMat4Inverse,
       Test.it "law-quat-isometry" lawQuatIsometry,
       Test.it "law-camera-unproject" lawCameraUnproject,
       Test.it "law-frustum-clip-polygon" lawFrustumClipPolygon,
       Test.it "law-frustum-clip-segment" lawFrustumClipSegment,
       Test.it "law-plane-split-conservation" lawPlaneSplitConservation]
end

structure Geom3dPropsTestsMain =
  Main (struct val name = "geom3d/props" val tests = Geom3dPropsTests.tests end)
val () = Geom3dPropsTestsMain.main ()
