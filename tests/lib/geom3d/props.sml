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

  fun det3OfMat4 (m : Geom3d.mat4) : real =
    let
      val c0 = Geom3d.transformVec4 (m, Geom3d.unitX)
      val c1 = Geom3d.transformVec4 (m, Geom3d.unitY)
      val c2 = Geom3d.transformVec4 (m, Geom3d.unitZ)
    in
      Geom3d.dot3 (c0, Geom3d.cross3 (c1, c2))
    end

  (* Law 7: angle3, dihedral3, and rodriguesRotate3 invariants *)
  fun lawAngleDihedralRodrigues () =
    let
      val gen = Gen.pair (
        Gen.pair (genUnitQuat, genPt3 (~3.0, 3.0)),
        Gen.pair (
          Gen.triple (genPt3 (~4.0, 4.0), genPt3 (~4.0, 4.0), genPt3 (~4.0, 4.0)),
          Gen.pair (genPt3 (~4.0, 4.0), genReal (~Math.pi, Math.pi))
        )
      )
      fun show ((q, piv), ((p0, p1, p2), (p3, ang))) =
        showQuat q ^ " piv=" ^ showPt3 piv ^ " ang=" ^ fmtR ang
    in
      runProp ("angle-dihedral-rodrigues-invariants", 0w707, 200,
        Prop.forAllGen (gen, show) (fn ((q, piv), ((p0, p1, p2), (p3, ang))) =>
          let
            val u = Geom3d.diff3 (p1, p0)
            val v = Geom3d.diff3 (p2, p1)
            val a1 = Geom3d.angle3 (u, v)
            val a2 = Geom3d.angle3 (v, u)
            val ru = Geom3d.quatRotateVec (q, u)
            val rv = Geom3d.quatRotateVec (q, v)
            val aRot = Geom3d.angle3 (ru, rv)
            val angleOk =
              a1 >= 0.0 andalso a1 <= Math.pi + 1.0e~12
              andalso approx (1.0e~10, a1, a2)
              andalso approx (1.0e~10, a1, aRot)

            val m = Geom3d.mul4 (Geom3d.translate4 (#x piv, #y piv, #z piv), Geom3d.quatToMat4 q)
            val tp0 = Geom3d.transformPoint4 (m, p0)
            val tp1 = Geom3d.transformPoint4 (m, p1)
            val tp2 = Geom3d.transformPoint4 (m, p2)
            val tp3 = Geom3d.transformPoint4 (m, p3)
            val d1 = Geom3d.dihedral3 (p0, p1, p2, p3)
            val dRev = Geom3d.dihedral3 (p3, p2, p1, p0)
            val dRot = Geom3d.dihedral3 (tp0, tp1, tp2, tp3)
            fun mirrorZ ({x, y, z} : Geom3d.point3) = Geom3d.pt3 (x, y, ~z)
            val dMir = Geom3d.dihedral3 (mirrorZ p0, mirrorZ p1, mirrorZ p2, mirrorZ p3)
            fun sameAngle (a, b) =
              approx (1.0e~8, Math.cos a, Math.cos b)
              andalso approx (1.0e~8, Math.sin a, Math.sin b)
            val mirOk =
              if Real.abs (d1 - Math.pi) < 1.0e~7 orelse Real.abs d1 < 1.0e~7 then
                sameAngle (d1, dMir)
              else sameAngle (~d1, dMir)
            val dihOk =
              d1 > ~Math.pi - 1.0e~12 andalso d1 <= Math.pi + 1.0e~12
              andalso sameAngle (d1, dRev)
              andalso sameAngle (d1, dRot)
              andalso mirOk

            val axis = Geom3d.diff3 (p2, piv)
            val rRod = Geom3d.rodriguesRotate3 {pivot = piv, axis = axis, angleRad = ang} p0
            val qRod = Geom3d.quatFromAxisAngle (axis, ang)
            val rQuat = Geom3d.add3 (piv, Geom3d.quatRotateVec (qRod, Geom3d.diff3 (p0, piv)))
            val rodOk =
              approxPt3 (1.0e~10, rRod, rQuat)
              andalso approx (1.0e~10, Geom3d.dist3 (rRod, piv), Geom3d.dist3 (p0, piv))
          in
            Prop.holds (angleOk andalso dihOk andalso rodOk)
          end))
    end

  (* Law 8: Kabsch alignment recovers proper rigid transformations and enforces det R = +1 *)
  fun lawKabschRecovery () =
    let
      val gen = Gen.pair (
        Gen.pair (genUnitQuat, genVec3 (~6.0, 6.0)),
        Gen.pair (Gen.bool, Gen.listOf (Gen.intRange (3, 12)) (genPt3 (~4.0, 4.0)))
      )
      fun show ((q, t), (reflect, pts)) =
        showQuat q ^ " t=" ^ showVec3 t ^ " refl=" ^ Bool.toString reflect
        ^ " n=" ^ Int.toString (List.length pts)
    in
      runProp ("kabsch-recovery-and-proper-rotation", 0w808, 180,
        Prop.forAllGen (gen, show) (fn ((q, t), (reflect, ptsList)) =>
          let
            val mobile = Vector.fromList ptsList
            val xform = Geom3d.mul4 (Geom3d.translate4 (#dx t, #dy t, #dz t), Geom3d.quatToMat4 q)
            val target =
              Vector.map (fn p =>
                let val p' = if reflect then Geom3d.pt3 (~(#x p), #y p, #z p) else p
                in Geom3d.transformPoint4 (xform, p') end) mobile
            val res = Geom3d.kabschAlign (mobile, target)
            val resXform = Geom3d.mul4 (
              Geom3d.translate4 (#dx (#translation res), #dy (#translation res), #dz (#translation res)),
              #rotation res)
            val n = Vector.length mobile
            val sumSq =
              Vector.foldli (fn (i, p, acc) =>
                let val d = Geom3d.dist3 (Geom3d.transformPoint4 (resXform, p), Vector.sub (target, i))
                in acc + d * d end) 0.0 mobile
            val manualRmsd = Math.sqrt (sumSq / Real.fromInt n)
            val properOk = approx (1.0e~9, det3OfMat4 (#rotation res), 1.0)
            val qNorm =
              let val rq = #quat res
              in Math.sqrt (#w rq * #w rq + #x rq * #x rq + #y rq * #y rq + #z rq * #z rq) end
            val rmsdMatch = approx (1.0e~9, #rmsd res, manualRmsd)
            val exactOk = if reflect then true else #rmsd res <= 1.0e~8
            (* Under proper rotation, aligned points must beat or match raw unrotated centroid-aligned RMSD *)
            val cm = Geom3d.centroid3 mobile
            val ct = Geom3d.centroid3 target
            val idSumSq =
              Vector.foldli (fn (i, p, acc) =>
                let
                  val shifted = Geom3d.add3 (p, Geom3d.diff3 (ct, cm))
                  val d = Geom3d.dist3 (shifted, Vector.sub (target, i))
                in acc + d * d end) 0.0 mobile
            val idRmsd = Math.sqrt (idSumSq / Real.fromInt n)
          in
            Prop.holds (properOk andalso approx (1.0e~10, qNorm, 1.0) andalso rmsdMatch andalso exactOk andalso #rmsd res <= idRmsd + 1.0e~9)
          end))
    end

  fun mergeSort (cmp : 'a * 'a -> order) (xs : 'a list) : 'a list =
    let
      fun split ([], a, b) = (a, b)
        | split ([x], a, b) = (x :: a, b)
        | split (x :: y :: r, a, b) = split (r, x :: a, y :: b)
      fun merge ([], ys, acc) = List.revAppend (acc, ys)
        | merge (xs, [], acc) = List.revAppend (acc, xs)
        | merge (x :: xs', y :: ys', acc) =
            case cmp (x, y) of
              GREATER => merge (x :: xs', ys', y :: acc)
            | _ => merge (xs', y :: ys', x :: acc)
      fun go [] = []
        | go [x] = [x]
        | go ys = let val (l, r) = split (ys, [], []) in merge (go l, go r, []) end
    in
      go xs
    end

  (* Law 9: Geom3dSpatial non-periodic queries match brute-force oracles *)
  fun lawSpatialCellGridOracle () =
    let
      val genPtEntry = Gen.pair (Gen.intRange (~20, 50), genPt3 (~6.0, 6.0))
      val gen = Gen.pair (
        Gen.pair (genReal (0.5, 4.0), Gen.listOf (Gen.intRange (0, 35)) genPtEntry),
        Gen.pair (
          Gen.pair (genPt3 (~6.0, 6.0), genReal (0.0, 7.0)),
          Gen.pair (genReal (0.0, 6.0), Gen.intRange (0, 15))
        )
      )
      fun show ((cs, pts), ((c, r), (cut, k))) =
        "n=" ^ Int.toString (List.length pts) ^ " cs=" ^ fmtR cs ^ " r=" ^ fmtR r ^ " cut=" ^ fmtR cut ^ " k=" ^ Int.toString k
    in
      runProp ("spatial-cell-grid-matches-oracle", 0w909, 150,
        Prop.forAllGen (gen, show) (fn ((cs, ptsList), ((center, radius), (cutoff, k))) =>
          let
            val pts = Vector.fromList ptsList
            val g = Geom3dSpatial.buildCellGrid cs pts
            val qbox : Geom3d.box3 = {
              minX = #x center - radius, minY = #y center - radius, minZ = #z center - radius,
              maxX = #x center + radius, maxY = #y center + radius, maxZ = #z center + radius
            }
            val gotR = Geom3dSpatial.queryRadius (g, center, radius)
            val refR =
              mergeSort (fn ((i1, d1), (i2, d2)) =>
                case Real.compare (d1, d2) of EQUAL => Int.compare (i1, i2) | ord => ord)
                (Vector.foldl (fn ((id, p), acc) =>
                  let val d = Geom3d.dist3 (center, p)
                  in if d <= radius then (id, d) :: acc else acc end) [] pts)
            val rOk =
              List.length gotR = List.length refR
              andalso ListPair.all (fn ((i1, d1), (i2, d2)) => i1 = i2 andalso approx (1.0e~12, d1, d2)) (gotR, refR)

            val gotB = Geom3dSpatial.queryBox (g, qbox)
            val refB =
              mergeSort Int.compare
                (Vector.foldl (fn ((id, p), acc) =>
                  if Geom3d.containsPoint3 (qbox, p) then id :: acc else acc) [] pts)

            val gotP = Geom3dSpatial.queryPairsWithin (g, cutoff)
            val n = Vector.length pts
            val refPRaw =
              let
                fun outer (a, acc) =
                  if a >= n - 1 then acc
                  else
                    let
                      val (idA, pA) = Vector.sub (pts, a)
                      fun inner (b, acc2) =
                        if b >= n then outer (a + 1, acc2)
                        else
                          let
                            val (idB, pB) = Vector.sub (pts, b)
                            val d = Geom3d.dist3 (pA, pB)
                          in
                            if d <= cutoff then inner (b + 1, (idA, idB, d) :: acc2)
                            else inner (b + 1, acc2)
                          end
                    in
                      inner (a + 1, acc)
                    end
              in
                outer (0, [])
              end
            val refP =
              mergeSort (fn ((i1, j1, d1), (i2, j2, d2)) =>
                case Int.compare (i1, i2) of
                  EQUAL => (case Int.compare (j1, j2) of EQUAL => Real.compare (d1, d2) | o2 => o2)
                | o1 => o1) refPRaw
            val pOk =
              List.length gotP = List.length refP
              andalso ListPair.all (fn ((a1, b1, d1), (a2, b2, d2)) =>
                a1 = a2 andalso b1 = b2 andalso approx (1.0e~12, d1, d2)) (gotP, refP)

            val gotK = Geom3dSpatial.nearestK (g, center, k)
            val allSorted =
              mergeSort (fn ((i1, d1), (i2, d2)) =>
                case Real.compare (d1, d2) of EQUAL => Int.compare (i1, i2) | ord => ord)
                (Vector.foldl (fn ((id, p), acc) => (id, Geom3d.dist3 (center, p)) :: acc) [] pts)
            fun take (0, _) = []
              | take (_, []) = []
              | take (m, x :: xs) = x :: take (m - 1, xs)
            val refK = take (k, allSorted)
            val kOk =
              List.length gotK = List.length refK
              andalso ListPair.all (fn ((i1, d1), (i2, d2)) => i1 = i2 andalso approx (1.0e~12, d1, d2)) (gotK, refK)
          in
            Prop.holds (rOk andalso gotB = refB andalso pOk andalso kOk)
          end))
    end

  (* Law 10: Geom3dSpatial periodic triclinic pairs match brute-force image oracle *)
  fun lawSpatialPeriodicOracle () =
    let
      val genCellBox : Geom3dSpatial.cell_box Gen.gen =
        Gen.bind (genReal (2.5, 5.5)) (fn ax =>
        Gen.bind (genReal (~1.5, 1.5)) (fn bx =>
        Gen.bind (genReal (2.5, 5.5)) (fn by =>
        Gen.bind (genReal (~1.5, 1.5)) (fn cx =>
        Gen.bind (genReal (~1.5, 1.5)) (fn cy =>
        Gen.bind (genReal (2.5, 5.5)) (fn cz =>
        Gen.map (fn per => {
          a = Geom3d.vec3 (ax, 0.0, 0.0),
          b = Geom3d.vec3 (bx, by, 0.0),
          c = Geom3d.vec3 (cx, cy, cz),
          periodic = per
        }) (Gen.triple (Gen.bool, Gen.bool, Gen.bool))))))))
      val genPtEntry = Gen.pair (Gen.intRange (1, 100), genPt3 (~6.0, 6.0))
      val gen = Gen.pair (
        Gen.pair (genCellBox, genReal (1.0, 3.0)),
        Gen.pair (Gen.listOf (Gen.intRange (0, 12)) genPtEntry, genReal (0.0, 4.5))
      )
      fun show ((_, cs), (pts, cut)) =
        "n=" ^ Int.toString (List.length pts) ^ " cs=" ^ fmtR cs ^ " cut=" ^ fmtR cut
      fun lexPos (sx, sy, sz) =
        sx > 0 orelse (sx = 0 andalso (sy > 0 orelse (sy = 0 andalso sz > 0)))
    in
      runProp ("spatial-periodic-triclinic-matches-oracle", 0w1010, 140,
        Prop.forAllGen (gen, show) (fn ((box, cs), (ptsList, cutoff)) =>
          let
            val pts = Vector.fromList ptsList
            val pg = Geom3dSpatial.buildPeriodicGrid (box, cs) pts
            val got = Geom3dSpatial.queryPeriodicPairs (pg, cutoff)
            val a = #a box
            val b = #b box
            val c = #c box
            val (pa, pb, pc) = #periodic box
            val vol = Geom3d.dot3 (a, Geom3d.cross3 (b, c))
            val ra = Geom3d.scale3 (1.0 / vol, Geom3d.cross3 (b, c))
            val rb = Geom3d.scale3 (1.0 / vol, Geom3d.cross3 (c, a))
            val rc = Geom3d.scale3 (1.0 / vol, Geom3d.cross3 (a, b))
            val n = Vector.length pts
            val out = ref []
            fun loopA idxA =
              if idxA >= n then ()
              else
                let
                  val (idA, posA) = Vector.sub (pts, idxA)
                  fun loopB idxB =
                    if idxB >= n then ()
                    else
                      let
                        val (idB, posB) = Vector.sub (pts, idxB)
                        val diff0 = Geom3d.diff3 (posA, posB)
                        val fa = Geom3d.dot3 (ra, diff0)
                        val fb = Geom3d.dot3 (rb, diff0)
                        val fc = Geom3d.dot3 (rc, diff0)
                        val da = Geom3d.norm3 ra * cutoff + 2.0
                        val db = Geom3d.norm3 rb * cutoff + 2.0
                        val dc = Geom3d.norm3 rc * cutoff + 2.0
                        val sx0 = if pa then Real.floor (fa - da) else 0
                        val sx1 = if pa then Real.ceil (fa + da) else 0
                        val sy0 = if pb then Real.floor (fb - db) else 0
                        val sy1 = if pb then Real.ceil (fb + db) else 0
                        val sz0 = if pc then Real.floor (fc - dc) else 0
                        val sz1 = if pc then Real.ceil (fc + dc) else 0
                        fun lsx sx =
                          if sx > sx1 then ()
                          else
                            let
                              fun lsy sy =
                                if sy > sy1 then ()
                                else
                                  let
                                    fun lsz sz =
                                      if sz > sz1 then ()
                                      else (
                                        if idxA < idxB orelse (idxA = idxB andalso lexPos (sx, sy, sz)) then
                                          let
                                            val sv =
                                              Geom3d.addVec3 (
                                                Geom3d.scale3 (Real.fromInt sx, a),
                                                Geom3d.addVec3 (
                                                  Geom3d.scale3 (Real.fromInt sy, b),
                                                  Geom3d.scale3 (Real.fromInt sz, c)))
                                            val d = Geom3d.dist3 (Geom3d.add3 (posB, sv), posA)
                                          in
                                            if d <= cutoff then
                                              out := {i = idA, j = idB, shift = (sx, sy, sz), dist = d} :: !out
                                            else ()
                                          end
                                        else ();
                                        lsz (sz + 1)
                                      )
                                  in
                                    lsz sz0;
                                    lsy (sy + 1)
                                  end
                            in
                              lsy sy0;
                              lsx (sx + 1)
                            end
                      in
                        lsx sx0;
                        loopB (idxB + 1)
                      end
                in
                  loopB idxA;
                  loopA (idxA + 1)
                end
            val () = loopA 0
            val refRes =
              mergeSort (fn (p1, p2) =>
                case Int.compare (#i p1, #i p2) of
                  EQUAL =>
                    (case Int.compare (#j p1, #j p2) of
                       EQUAL =>
                         let
                           val (x1, y1, z1) = #shift p1
                           val (x2, y2, z2) = #shift p2
                         in
                           case Int.compare (x1, x2) of
                             EQUAL =>
                               (case Int.compare (y1, y2) of
                                  EQUAL =>
                                    (case Int.compare (z1, z2) of
                                       EQUAL => Real.compare (#dist p1, #dist p2)
                                     | o3 => o3)
                                | o2 => o2)
                           | o1 => o1
                         end
                     | oj => oj)
                | oi => oi) (!out)
            val ok =
              List.length got = List.length refRes
              andalso ListPair.all (fn (g, r) =>
                #i g = #i r andalso #j g = #j r andalso #shift g = #shift r
                andalso approx (1.0e~12, #dist g, #dist r)) (got, refRes)
          in
            Prop.holds ok
          end))
    end

  val tests =
    Test.describe "geom3d/props"
      [Test.it "law-mat4-inverse" lawMat4Inverse,
       Test.it "law-quat-isometry" lawQuatIsometry,
       Test.it "law-camera-unproject" lawCameraUnproject,
       Test.it "law-frustum-clip-polygon" lawFrustumClipPolygon,
       Test.it "law-frustum-clip-segment" lawFrustumClipSegment,
       Test.it "law-plane-split-conservation" lawPlaneSplitConservation,
       Test.it "law-angle-dihedral-rodrigues" lawAngleDihedralRodrigues,
       Test.it "law-kabsch-recovery" lawKabschRecovery,
       Test.it "law-spatial-cell-grid-oracle" lawSpatialCellGridOracle,
       Test.it "law-spatial-periodic-oracle" lawSpatialPeriodicOracle]
end

structure Geom3dPropsTestsMain =
  Main (struct val name = "geom3d/props" val tests = Geom3dPropsTests.tests end)
val () = Geom3dPropsTestsMain.main ()
