(* libraries: test/unit geom2d *)
(* Geom3d: constants, 3D points/vectors, monoidal bounding boxes, column-major
   4x4 affine/projective transforms, and Gauss-Jordan matrix inversion. *)
structure Geom3dVecMatTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun approxPt3 (eps, p1 : Geom3d.point3, p2 : Geom3d.point3) =
    approx (eps, #x p1, #x p2)
    andalso approx (eps, #y p1, #y p2)
    andalso approx (eps, #z p1, #z p2)

  fun approxVec3 (eps, v1 : Geom3d.vec3, v2 : Geom3d.vec3) =
    approx (eps, #dx v1, #dx v2)
    andalso approx (eps, #dy v1, #dy v2)
    andalso approx (eps, #dz v1, #dz v2)

  fun approxBox3 (eps, b1 : Geom3d.box3, b2 : Geom3d.box3) =
    approx (eps, #minX b1, #minX b2) andalso approx (eps, #minY b1, #minY b2)
    andalso approx (eps, #minZ b1, #minZ b2) andalso approx (eps, #maxX b1, #maxX b2)
    andalso approx (eps, #maxY b1, #maxY b2) andalso approx (eps, #maxZ b1, #maxZ b2)

  fun approxHom4 (eps, (x1, y1, z1, w1), (x2, y2, z2, w2)) =
    approx (eps, x1, x2) andalso approx (eps, y1, y2)
    andalso approx (eps, z1, z2) andalso approx (eps, w1, w2)

  (* Compare two mat4 values by probing all 4 homogeneous basis vectors. *)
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

  fun pointsAndVectors () =
    let
      val p1 = Geom3d.pt3 (1.0, 2.0, 3.0)
      val p2 = Geom3d.pt3 (3.0, 5.0, 9.0)
      val d = Geom3d.diff3 (p2, p1)
      val u = Geom3d.vec3 (1.0, 2.0, 3.0)
      val v = Geom3d.vec3 (4.0, ~5.0, 6.0)
      val w = Geom3d.vec3 (~2.0, 3.0, 1.0)
      (* Jacobi identity: u x (v x w) + v x (w x u) + w x (u x v) = 0 *)
      val jacobi =
        Geom3d.addVec3 (
          Geom3d.cross3 (u, Geom3d.cross3 (v, w)),
          Geom3d.addVec3 (
            Geom3d.cross3 (v, Geom3d.cross3 (w, u)),
            Geom3d.cross3 (w, Geom3d.cross3 (u, v))))
    in
      check ("origin3", approxPt3 (0.0, Geom3d.origin3, Geom3d.pt3 (0.0, 0.0, 0.0)));
      check ("zeroVec3", approxVec3 (0.0, Geom3d.zeroVec3, Geom3d.vec3 (0.0, 0.0, 0.0)));
      check ("unitX", approxVec3 (0.0, Geom3d.unitX, Geom3d.vec3 (1.0, 0.0, 0.0)));
      check ("unitY", approxVec3 (0.0, Geom3d.unitY, Geom3d.vec3 (0.0, 1.0, 0.0)));
      check ("unitZ", approxVec3 (0.0, Geom3d.unitZ, Geom3d.vec3 (0.0, 0.0, 1.0)));
      check ("diff3", approxVec3 (1.0e~12, d, Geom3d.vec3 (2.0, 3.0, 6.0)));
      check ("add3 inverse of diff3", approxPt3 (1.0e~12, Geom3d.add3 (p1, d), p2));
      check ("sub3 inverse of add3", approxPt3 (1.0e~12, Geom3d.sub3 (p2, d), p1));
      check ("addVec3", approxVec3 (1.0e~12, Geom3d.addVec3 (u, v), Geom3d.vec3 (5.0, ~3.0, 9.0)));
      check ("subVec3", approxVec3 (1.0e~12, Geom3d.subVec3 (u, v), Geom3d.vec3 (~3.0, 7.0, ~3.0)));
      check ("negVec3", approxVec3 (1.0e~12, Geom3d.negVec3 u, Geom3d.vec3 (~1.0, ~2.0, ~3.0)));
      check ("scale3", approxVec3 (1.0e~12, Geom3d.scale3 (~2.5, d), Geom3d.vec3 (~5.0, ~7.5, ~15.0)));
      check ("dot3", approx (1.0e~12, Geom3d.dot3 (u, v), 12.0));
      check ("cross3 right-handed X x Y = Z",
        approxVec3 (1.0e~12, Geom3d.cross3 (Geom3d.unitX, Geom3d.unitY), Geom3d.unitZ));
      check ("cross3 right-handed Y x Z = X",
        approxVec3 (1.0e~12, Geom3d.cross3 (Geom3d.unitY, Geom3d.unitZ), Geom3d.unitX));
      check ("cross3 right-handed Z x X = Y",
        approxVec3 (1.0e~12, Geom3d.cross3 (Geom3d.unitZ, Geom3d.unitX), Geom3d.unitY));
      check ("cross3 anticommutative",
        approxVec3 (1.0e~12, Geom3d.cross3 (u, v), Geom3d.negVec3 (Geom3d.cross3 (v, u))));
      check ("cross3 orthogonal to inputs",
        approx (1.0e~12, Geom3d.dot3 (Geom3d.cross3 (u, v), u), 0.0)
        andalso approx (1.0e~12, Geom3d.dot3 (Geom3d.cross3 (u, v), v), 0.0));
      check ("cross3 Jacobi identity", approxVec3 (1.0e~12, jacobi, Geom3d.zeroVec3));
      check ("normSq3 2-3-6", approx (1.0e~12, Geom3d.normSq3 d, 49.0));
      check ("norm3 2-3-6", approx (1.0e~12, Geom3d.norm3 d, 7.0));
      check ("norm3 zero", approx (0.0, Geom3d.norm3 Geom3d.zeroVec3, 0.0));
      check ("norm3 huge no overflow",
        approx (1.0e190, Geom3d.norm3 (Geom3d.vec3 (2.0e200, 3.0e200, 6.0e200)), 7.0e200));
      check ("norm3 tiny no underflow",
        approx (1.0e~210, Geom3d.norm3 (Geom3d.vec3 (2.0e~200, 3.0e~200, 6.0e~200)), 7.0e~200));
      check ("normalize3 unit length",
        approx (1.0e~12, Geom3d.norm3 (Geom3d.normalize3 d), 1.0));
      check ("normalize3 zero safe",
        approxVec3 (0.0, Geom3d.normalize3 Geom3d.zeroVec3, Geom3d.zeroVec3));
      check ("normalize3 huge no overflow",
        approxVec3 (1.0e~12,
          Geom3d.normalize3 (Geom3d.vec3 (2.0e200, 3.0e200, 6.0e200)),
          Geom3d.vec3 (2.0 / 7.0, 3.0 / 7.0, 6.0 / 7.0)));
      check ("normalize3 tiny no underflow",
        approxVec3 (1.0e~12,
          Geom3d.normalize3 (Geom3d.vec3 (2.0e~200, 3.0e~200, 6.0e~200)),
          Geom3d.vec3 (2.0 / 7.0, 3.0 / 7.0, 6.0 / 7.0)));
      check ("dist3", approx (1.0e~12, Geom3d.dist3 (p1, p2), 7.0));
      check ("lerp3 t=0 exact", approxPt3 (0.0, Geom3d.lerp3 (p1, p2, 0.0), p1));
      check ("lerp3 t=1 exact", approxPt3 (0.0, Geom3d.lerp3 (p1, p2, 1.0), p2));
      check ("lerp3 t=0.5", approxPt3 (1.0e~12, Geom3d.lerp3 (p1, p2, 0.5), Geom3d.pt3 (2.0, 3.5, 6.0)));
      check ("lerp3 extrapolate t=2",
        approxPt3 (1.0e~12, Geom3d.lerp3 (p1, p2, 2.0), Geom3d.pt3 (5.0, 8.0, 15.0)))
    end

  fun boundingBoxes () =
    let
      val p1 = Geom3d.pt3 (1.0, ~2.0, 3.0)
      val p2 = Geom3d.pt3 (~4.0, 5.0, ~1.0)
      val p3 = Geom3d.pt3 (2.0, 0.0, 7.0)
      val b1 = Geom3d.pointBox3 p1
      val b2 = Geom3d.pointBox3 p2
      val b3 = Geom3d.pointBox3 p3
      val u12 = Geom3d.unionBox3 (b1, b2)
      val u123 = Geom3d.unionBox3 (u12, b3)
      val u1_23 = Geom3d.unionBox3 (b1, Geom3d.unionBox3 (b2, b3))
      val exp = Geom3d.expandBox3 (Geom3d.expandBox3 (Geom3d.expandBox3 (Geom3d.emptyBox3, p1), p2), p3)
      val expected : Geom3d.box3 = {
        minX = ~4.0, minY = ~2.0, minZ = ~1.0,
        maxX = 2.0, maxY = 5.0, maxZ = 7.0
      }
    in
      check ("emptyBox3",
        case Geom3d.emptyBox3 of Geom3d.EmptyBox3 => true | Geom3d.Box3 _ => false);
      check ("pointBox3",
        case b1 of
          Geom3d.Box3 b => approxBox3 (0.0, b, {minX = 1.0, minY = ~2.0, minZ = 3.0, maxX = 1.0, maxY = ~2.0, maxZ = 3.0})
        | Geom3d.EmptyBox3 => false);
      check ("unionBox3 left identity",
        case Geom3d.unionBox3 (Geom3d.emptyBox3, b1) of
          Geom3d.Box3 b => approxBox3 (0.0, b, {minX = 1.0, minY = ~2.0, minZ = 3.0, maxX = 1.0, maxY = ~2.0, maxZ = 3.0})
        | Geom3d.EmptyBox3 => false);
      check ("unionBox3 right identity",
        case Geom3d.unionBox3 (b1, Geom3d.emptyBox3) of
          Geom3d.Box3 b => approxBox3 (0.0, b, {minX = 1.0, minY = ~2.0, minZ = 3.0, maxX = 1.0, maxY = ~2.0, maxZ = 3.0})
        | Geom3d.EmptyBox3 => false);
      check ("unionBox3 both empty",
        case Geom3d.unionBox3 (Geom3d.emptyBox3, Geom3d.emptyBox3) of
          Geom3d.EmptyBox3 => true | Geom3d.Box3 _ => false);
      check ("unionBox3 associative",
        case (u123, u1_23) of
          (Geom3d.Box3 a, Geom3d.Box3 b) => approxBox3 (1.0e~12, a, expected) andalso approxBox3 (1.0e~12, a, b)
        | _ => false);
      check ("expandBox3 matches unionBox3",
        case exp of
          Geom3d.Box3 b => approxBox3 (1.0e~12, b, expected)
        | Geom3d.EmptyBox3 => false);
      check ("boxCenter3",
        approxPt3 (1.0e~12, Geom3d.boxCenter3 expected, Geom3d.pt3 (~1.0, 1.5, 3.0)))
    end

  fun matricesAndTransforms () =
    let
      val halfPi = Math.pi / 2.0
      val t = Geom3d.translate4 (10.0, ~5.0, 2.0)
      val s = Geom3d.scale4 (2.0, 3.0, 4.0)
      val rx = Geom3d.rotateX4 halfPi
      val ry = Geom3d.rotateY4 halfPi
      val rz = Geom3d.rotateZ4 halfPi
      val p = Geom3d.pt3 (1.0, 2.0, 3.0)
      val v = Geom3d.vec3 (1.0, 2.0, 3.0)
      val m1 = Geom3d.mul4 (Geom3d.mul4 (t, rz), s)
      val m2 = Geom3d.mul4 (t, Geom3d.mul4 (rz, s))
    in
      check ("identity4 point", approxPt3 (0.0, Geom3d.transformPoint4 (Geom3d.identity4, p), p));
      check ("identity4 vec", approxVec3 (0.0, Geom3d.transformVec4 (Geom3d.identity4, v), v));
      check ("translate4 point",
        approxPt3 (1.0e~12, Geom3d.transformPoint4 (t, p), Geom3d.pt3 (11.0, ~3.0, 5.0)));
      check ("translate4 ignores vec",
        approxVec3 (1.0e~12, Geom3d.transformVec4 (t, v), v));
      check ("scale4 point",
        approxPt3 (1.0e~12, Geom3d.transformPoint4 (s, p), Geom3d.pt3 (2.0, 6.0, 12.0)));
      check ("scale4 vec",
        approxVec3 (1.0e~12, Geom3d.transformVec4 (s, v), Geom3d.vec3 (2.0, 6.0, 12.0)));
      check ("rotateX4 90deg Y->Z",
        approxVec3 (1.0e~12, Geom3d.transformVec4 (rx, Geom3d.unitY), Geom3d.unitZ));
      check ("rotateX4 90deg Z->-Y",
        approxVec3 (1.0e~12, Geom3d.transformVec4 (rx, Geom3d.unitZ), Geom3d.negVec3 Geom3d.unitY));
      check ("rotateY4 90deg Z->X",
        approxVec3 (1.0e~12, Geom3d.transformVec4 (ry, Geom3d.unitZ), Geom3d.unitX));
      check ("rotateY4 90deg X->-Z",
        approxVec3 (1.0e~12, Geom3d.transformVec4 (ry, Geom3d.unitX), Geom3d.negVec3 Geom3d.unitZ));
      check ("rotateZ4 90deg X->Y",
        approxVec3 (1.0e~12, Geom3d.transformVec4 (rz, Geom3d.unitX), Geom3d.unitY));
      check ("rotateZ4 90deg Y->-X",
        approxVec3 (1.0e~12, Geom3d.transformVec4 (rz, Geom3d.unitY), Geom3d.negVec3 Geom3d.unitX));
      check ("mul4 associative", approxMat4 (1.0e~12, m1, m2));
      check ("mul4 applies right-to-left",
        approxPt3 (1.0e~12,
          Geom3d.transformPoint4 (Geom3d.mul4 (t, s), p),
          Geom3d.transformPoint4 (t, Geom3d.transformPoint4 (s, p))));
      check ("mul4 non-commutative T*S <> S*T",
        not (approxPt3 (1.0e~6,
          Geom3d.transformPoint4 (Geom3d.mul4 (t, s), p),
          Geom3d.transformPoint4 (Geom3d.mul4 (s, t), p))));
      check ("transformHomogeneous4 affine w=1",
        approxHom4 (1.0e~12,
          Geom3d.transformHomogeneous4 (t, p),
          (11.0, ~3.0, 5.0, 1.0)))
    end

  fun matrixInversion () =
    let
      val trs =
        Geom3d.mul4 (
          Geom3d.translate4 (7.0, ~3.5, 12.25),
          Geom3d.mul4 (
            Geom3d.rotateX4 0.7,
            Geom3d.mul4 (
              Geom3d.rotateY4 ~1.1,
              Geom3d.mul4 (Geom3d.rotateZ4 0.4, Geom3d.scale4 (2.0, ~1.5, 0.5)))))
      val cam : Geom3d.camera = {
        eye = Geom3d.pt3 (3.0, 4.0, 5.0),
        target = Geom3d.pt3 (0.0, 1.0, 0.0),
        up = Geom3d.unitY,
        projection = Geom3d.Perspective {
          fovYRad = Math.pi / 3.0, aspect = 1.6, near = 0.1, far = 250.0
        }
      }
      val vp = Geom3d.viewProjMatrix cam
      val tinySingular = Geom3d.scale4 (1.0e~5, 1.0e~5, 1.0e~5)
      val zeroAxis = Geom3d.scale4 (2.0, 0.0, 3.0)
      val nonFinite = Geom3d.translate4 (0.0 / 0.0, 1.0, 2.0)
      fun checkInv (label, m) =
        case Geom3d.invert4 m of
          NONE => check (label ^ " invertible", false)
        | SOME inv =>
            (check (label ^ " M * M^-1 = I",
               approxMat4 (1.0e~10, Geom3d.mul4 (m, inv), Geom3d.identity4));
             check (label ^ " M^-1 * M = I",
               approxMat4 (1.0e~10, Geom3d.mul4 (inv, m), Geom3d.identity4)))
    in
      checkInv ("identity4", Geom3d.identity4);
      checkInv ("composed TRS with reflection", trs);
      checkInv ("perspective viewProjMatrix", vp);
      check ("singular zero-scale returns NONE", not (isSome (Geom3d.invert4 zeroAxis)));
      check ("singular |det| < 1e-12 returns NONE", not (isSome (Geom3d.invert4 tinySingular)));
      check ("non-finite matrix returns NONE", not (isSome (Geom3d.invert4 nonFinite)))
    end

  fun geom2dAlignedAliases () =
    let
      val p0 = Geom3d.pt3 (1.0, 2.0, 3.0)
      val p1 = Geom3d.pt3 (5.0, 6.0, 7.0)
      val bb = Geom3d.unionBBox3 (Geom3d.pointBox3 p0, Geom3d.boxFromPoints3 [p1])
      val b1 = {minX = 0.0, minY = 0.0, minZ = 0.0, maxX = 4.0, maxY = 4.0, maxZ = 4.0}
      val b2 = {minX = 2.0, minY = 1.0, minZ = 3.0, maxX = 6.0, maxY = 3.0, maxZ = 5.0}
      val t = Geom3d.translate4 (1.0, 2.0, 3.0)
    in
      check ("subPt3 and lerpPt3 aliases",
        approxVec3 (1.0e~12, Geom3d.subPt3 (p1, p0), Geom3d.diff3 (p1, p0))
        andalso approxPt3 (1.0e~12, Geom3d.lerpPt3 0.25 (p0, p1), Geom3d.pt3 (2.0, 3.0, 4.0)));
      check ("boxFromPoints3, unionBBox3, intersectBox3, padBox3, padBBox3, containsPoint3",
        (case bb of Geom3d.Box3 b => approxBox3 (1.0e~12, b, {minX = 1.0, minY = 2.0, minZ = 3.0, maxX = 5.0, maxY = 6.0, maxZ = 7.0})
                  | Geom3d.EmptyBox3 => false)
        andalso (case Geom3d.intersectBox3 (b1, b2) of
                   SOME b => approxBox3 (1.0e~12, b, {minX = 2.0, minY = 1.0, minZ = 3.0, maxX = 4.0, maxY = 3.0, maxZ = 4.0})
                 | NONE => false)
        andalso approxBox3 (1.0e~12, Geom3d.padBox3 1.0 b1, {minX = ~1.0, minY = ~1.0, minZ = ~1.0, maxX = 5.0, maxY = 5.0, maxZ = 5.0})
        andalso (case Geom3d.padBBox3 1.0 Geom3d.emptyBox3 of Geom3d.EmptyBox3 => true | Geom3d.Box3 _ => false)
        andalso Geom3d.containsPoint3 (b1, Geom3d.pt3 (2.0, 4.0, 0.0)));
      check ("inverse4, applyPoint4, applyVec4",
        Option.isSome (Geom3d.inverse4 t)
        andalso approxPt3 (1.0e~12, Geom3d.applyPoint4 (t, p0), Geom3d.pt3 (2.0, 4.0, 6.0))
        andalso approxVec3 (1.0e~12, Geom3d.applyVec4 (t, Geom3d.unitX), Geom3d.unitX))
    end

  fun anglesDihedralsAndRodrigues () =
    let
      val p0 = Geom3d.pt3 (0.0, 1.0, 0.0)
      val p1 = Geom3d.origin3
      val p2 = Geom3d.pt3 (0.0, 0.0, 1.0)
      val dCis = Geom3d.dihedral3 (p0, p1, p2, Geom3d.pt3 (0.0, 1.0, 1.0))
      val dTrans = Geom3d.dihedral3 (p0, p1, p2, Geom3d.pt3 (0.0, ~1.0, 1.0))
      val dPlus90 = Geom3d.dihedral3 (p0, p1, p2, Geom3d.pt3 (~1.0, 0.0, 1.0))
      val dMinus90 = Geom3d.dihedral3 (p0, p1, p2, Geom3d.pt3 (1.0, 0.0, 1.0))
      val dCollinear = Geom3d.dihedral3 (p0, p1, p2, Geom3d.pt3 (0.0, 0.0, 2.0))
      val piv = Geom3d.pt3 (2.0, 3.0, 4.0)
      val rot90 = Geom3d.rodriguesRotate3 {pivot = piv, axis = Geom3d.vec3 (0.0, 0.0, 5.0), angleRad = Math.pi / 2.0}
      val rotZero = Geom3d.rodriguesRotate3 {pivot = piv, axis = Geom3d.zeroVec3, angleRad = 1.2}
      val testPt = Geom3d.pt3 (5.0, 3.0, 7.0)
    in
      check ("angle3 orthogonal", approx (1.0e~12, Geom3d.angle3 (Geom3d.unitX, Geom3d.unitY), Math.pi / 2.0));
      check ("angle3 parallel", approx (1.0e~12, Geom3d.angle3 (Geom3d.vec3 (2.0, 3.0, 4.0), Geom3d.vec3 (4.0, 6.0, 8.0)), 0.0));
      check ("angle3 antiparallel", approx (1.0e~12, Geom3d.angle3 (Geom3d.unitX, Geom3d.negVec3 Geom3d.unitX), Math.pi));
      check ("angle3 zero vector safe", approx (0.0, Geom3d.angle3 (Geom3d.zeroVec3, Geom3d.unitZ), 0.0));
      check ("angle3 huge/tiny no overflow/underflow",
        approx (1.0e~12,
          Geom3d.angle3 (Geom3d.vec3 (1.0e200, 0.0, 0.0), Geom3d.vec3 (1.0e~200, 1.0e~200, 0.0)),
          Math.pi / 4.0));
      check ("dihedral3 cis = 0", approx (1.0e~12, dCis, 0.0));
      check ("dihedral3 trans = +pi in (~pi, pi]",
        approx (1.0e~12, dTrans, Math.pi) andalso dTrans > ~Math.pi andalso dTrans <= Math.pi);
      check ("dihedral3 IUPAC +pi/2", approx (1.0e~12, dPlus90, Math.pi / 2.0));
      check ("dihedral3 IUPAC -pi/2", approx (1.0e~12, dMinus90, ~(Math.pi / 2.0)));
      check ("dihedral3 collinear safe", approx (0.0, dCollinear, 0.0));
      check ("rodriguesRotate3 about pivot",
        approxPt3 (1.0e~12, rot90 testPt, Geom3d.pt3 (2.0, 6.0, 7.0)));
      check ("rodriguesRotate3 zero axis identity",
        approxPt3 (0.0, rotZero testPt, testPt))
    end

  fun det3OfMat4 (m : Geom3d.mat4) : real =
    let
      val c0 = Geom3d.transformVec4 (m, Geom3d.unitX)
      val c1 = Geom3d.transformVec4 (m, Geom3d.unitY)
      val c2 = Geom3d.transformVec4 (m, Geom3d.unitZ)
    in
      Geom3d.dot3 (c0, Geom3d.cross3 (c1, c2))
    end

  fun centroidAndKabsch () =
    let
      val emptyRes = Geom3d.kabschAlign (Vector.fromList [], Vector.fromList [])
      val cEmpty = Geom3d.centroid3 (Vector.fromList [])
      val pts = Vector.fromList [
        Geom3d.pt3 (1.0, 0.0, 0.0),
        Geom3d.pt3 (0.0, 2.0, 0.0),
        Geom3d.pt3 (0.0, 0.0, 3.0),
        Geom3d.pt3 (1.5, ~1.0, 2.5)
      ]
      val cPts = Geom3d.centroid3 pts
      val qTrue = Geom3d.quatFromAxisAngle (Geom3d.normalize3 (Geom3d.vec3 (1.0, ~2.0, 3.0)), 1.15)
      val xformTrue = Geom3d.mul4 (Geom3d.translate4 (4.0, ~7.0, 2.5), Geom3d.quatToMat4 qTrue)
      val target = Vector.map (fn p => Geom3d.transformPoint4 (xformTrue, p)) pts
      val res = Geom3d.kabschAlign (pts, target)
      val resXform = Geom3d.mul4 (
        Geom3d.translate4 (#dx (#translation res), #dy (#translation res), #dz (#translation res)),
        #rotation res)
      val alignedOk =
        Vector.foldli (fn (i, p, ok) =>
          ok andalso approxPt3 (1.0e~10,
            Geom3d.transformPoint4 (resXform, p),
            Vector.sub (target, i))) true pts

      (* Single-point alignment *)
      val singleM = Vector.fromList [Geom3d.pt3 (1.0, 2.0, 3.0)]
      val singleT = Vector.fromList [Geom3d.pt3 (5.0, ~1.0, 8.0)]
      val resSingle = Geom3d.kabschAlign (singleM, singleT)
      val singleXform = Geom3d.mul4 (
        Geom3d.translate4 (#dx (#translation resSingle), #dy (#translation resSingle), #dz (#translation resSingle)),
        #rotation resSingle)

      (* Improper reflection of chiral tetrahedron must still yield proper rotation det = +1 *)
      val chiralM = Vector.fromList [
        Geom3d.pt3 (0.0, 0.0, 0.0),
        Geom3d.pt3 (2.0, 0.0, 0.0),
        Geom3d.pt3 (0.0, 3.0, 0.0),
        Geom3d.pt3 (0.0, 0.0, 4.0)
      ]
      val chiralRefl = Vector.map (fn {x, y, z} => Geom3d.pt3 (~x, y, z)) chiralM
      val resRefl = Geom3d.kabschAlign (chiralM, chiralRefl)

      (* Error handling *)
      val mismatchRaised =
        (ignore (Geom3d.kabschAlign (singleM, pts)); false) handle Domain => true
      val nanRaised =
        (ignore (Geom3d.kabschAlign (
          Vector.fromList [Geom3d.pt3 (0.0 / 0.0, 0.0, 0.0)],
          Vector.fromList [Geom3d.origin3])); false) handle Domain => true
    in
      check ("centroid3 empty = origin3", approxPt3 (0.0, cEmpty, Geom3d.origin3));
      check ("centroid3 4 points", approxPt3 (1.0e~12, cPts, Geom3d.pt3 (0.625, 0.25, 1.375)));
      check ("kabschAlign empty",
        approxMat4 (0.0, #rotation emptyRes, Geom3d.identity4)
        andalso approx (0.0, #rmsd emptyRes, 0.0)
        andalso approxVec3 (0.0, #translation emptyRes, Geom3d.zeroVec3));
      check ("kabschAlign exact recovery",
        approx (1.0e~10, #rmsd res, 0.0)
        andalso approx (1.0e~10, det3OfMat4 (#rotation res), 1.0)
        andalso alignedOk);
      check ("kabschAlign single point",
        approx (1.0e~10, #rmsd resSingle, 0.0)
        andalso approxPt3 (1.0e~10,
          Geom3d.transformPoint4 (singleXform, Vector.sub (singleM, 0)),
          Vector.sub (singleT, 0)));
      check ("kabschAlign reflection keeps det R = +1 and positive rmsd",
        approx (1.0e~10, det3OfMat4 (#rotation resRefl), 1.0)
        andalso #rmsd resRefl > 0.1);
      check ("kabschAlign raises Domain on length mismatch", mismatchRaised);
      check ("kabschAlign raises Domain on non-finite coords", nanRaised)
    end

  fun smallMatLinalg () =
    let
      fun mul3 (((a00, a01, a02), (a10, a11, a12), (a20, a21, a22)) : Geom3d.mat3,
                ((b00, b01, b02), (b10, b11, b12), (b20, b21, b22)) : Geom3d.mat3) : Geom3d.mat3 =
        ((a00*b00 + a01*b10 + a02*b20, a00*b01 + a01*b11 + a02*b21, a00*b02 + a01*b12 + a02*b22),
         (a10*b00 + a11*b10 + a12*b20, a10*b01 + a11*b11 + a12*b21, a10*b02 + a11*b12 + a12*b22),
         (a20*b00 + a21*b10 + a22*b20, a20*b01 + a21*b11 + a22*b21, a20*b02 + a21*b12 + a22*b22))

      fun trans3 (((a00, a01, a02), (a10, a11, a12), (a20, a21, a22)) : Geom3d.mat3) : Geom3d.mat3 =
        ((a00, a10, a20), (a01, a11, a21), (a02, a12, a22))

      val id3 : Geom3d.mat3 = ((1.0, 0.0, 0.0), (0.0, 1.0, 0.0), (0.0, 0.0, 1.0))

      fun approxMat3 (eps, ((a00, a01, a02), (a10, a11, a12), (a20, a21, a22)) : Geom3d.mat3,
                           ((b00, b01, b02), (b10, b11, b12), (b20, b21, b22)) : Geom3d.mat3) : bool =
        approx (eps, a00, b00) andalso approx (eps, a01, b01) andalso approx (eps, a02, b02)
        andalso approx (eps, a10, b10) andalso approx (eps, a11, b11) andalso approx (eps, a12, b12)
        andalso approx (eps, a20, b20) andalso approx (eps, a21, b21) andalso approx (eps, a22, b22)

      fun maxAbs3 (((a00, a01, a02), (a10, a11, a12), (a20, a21, a22)) : Geom3d.mat3) : real =
        Real.max (
          Real.max (Real.max (Real.abs a00, Real.abs a01), Real.abs a02),
          Real.max (
            Real.max (Real.max (Real.abs a10, Real.abs a11), Real.abs a12),
            Real.max (Real.max (Real.abs a20, Real.abs a21), Real.abs a22)))

      (* det3x3 *)
      val dId = Geom3d.det3x3 id3
      val dPerm = Geom3d.det3x3 ((0.0, 1.0, 0.0), (1.0, 0.0, 0.0), (0.0, 0.0, 1.0))
      val dGen = Geom3d.det3x3 ((6.0, 1.0, 1.0), (4.0, ~2.0, 5.0), (2.0, 8.0, 7.0))
      val dRank2 = Geom3d.det3x3 ((1.0, 2.0, 3.0), (0.0, 1.0, ~1.0), (1.0, 4.0, 1.0))
      val dDiag = Geom3d.det3x3 ((0.5, 0.0, 0.0), (0.0, ~4.0, 0.0), (0.0, 0.0, 2.0))

      (* svd2x2 *)
      fun checkSvd2 (label, a, b, c, d) =
        let
          val {u = (u00, u01, u10, u11), s1, s2, vt = (v00, v01, v10, v11)} =
            Geom3d.svd2x2 (a, b, c, d)
          fun mm ((x00, x01, x10, x11), (y00, y01, y10, y11)) =
            (x00*y00 + x01*y10, x00*y01 + x01*y11, x10*y00 + x11*y10, x10*y01 + x11*y11)
          fun mt (x00, x01, x10, x11) = (x00, x10, x01, x11)
          fun m2Approx (eps, (x00, x01, x10, x11), (y00, y01, y10, y11)) =
            approx (eps, x00, y00) andalso approx (eps, x01, y01)
            andalso approx (eps, x10, y10) andalso approx (eps, x11, y11)
          val uMat = (u00, u01, u10, u11)
          val sMat = (s1, 0.0, 0.0, s2)
          val vtMat = (v00, v01, v10, v11)
          val recM = mm (mm (uMat, sMat), vtMat)
          val scale = Real.max (1.0, Real.abs a + Real.abs b + Real.abs c + Real.abs d)
        in
          check (label ^ " s1 >= s2 >= 0", s1 >= s2 andalso s2 >= 0.0);
          check (label ^ " U^T U = I", m2Approx (1.0e~13, mm (mt uMat, uMat), (1.0, 0.0, 0.0, 1.0)));
          check (label ^ " Vt Vt^T = I", m2Approx (1.0e~13, mm (vtMat, mt vtMat), (1.0, 0.0, 0.0, 1.0)));
          check (label ^ " U S Vt = M", m2Approx (1.0e~13 * scale, recM, (a, b, c, d)))
        end

      (* symEigen3x3 *)
      val sym = ((6.0, ~2.0, 2.0), (~2.0, 3.0, ~1.0), (2.0, ~1.0, 3.0))
      val {values = (l0, l1, l2), vectors = vecs} = Geom3d.symEigen3x3 sym
      val diagSym : Geom3d.mat3 = ((l0, 0.0, 0.0), (0.0, l1, 0.0), (0.0, 0.0, l2))
      val symZero : Geom3d.mat3 = ((0.0, 0.0, 0.0), (0.0, 0.0, 0.0), (0.0, 0.0, 0.0))
      val eigZero = Geom3d.symEigen3x3 symZero
      val symHuge = ((1.0e100, ~2.0e100, 0.5e100), (~2.0e100, 4.0e100, 1.0e100), (0.5e100, 1.0e100, 3.0e100))
      val {values = (lh0, lh1, lh2), vectors = vecsHuge} = Geom3d.symEigen3x3 symHuge
      val diagHuge : Geom3d.mat3 = ((lh0, 0.0, 0.0), (0.0, lh1, 0.0), (0.0, 0.0, lh2))

      (* svd3x3 *)
      fun checkSvd3 (label, a : Geom3d.mat3) =
        let
          val {u, s = (s1, s2, s3), vt} = Geom3d.svd3x3 a
          val sMat : Geom3d.mat3 = ((s1, 0.0, 0.0), (0.0, s2, 0.0), (0.0, 0.0, s3))
          val recon = mul3 (mul3 (u, sMat), vt)
          val scale = Real.max (1.0, maxAbs3 a)
        in
          check (label ^ " s1 >= s2 >= s3 >= 0",
            s1 >= s2 andalso s2 >= s3 andalso s3 >= 0.0);
          check (label ^ " U^T U = I", approxMat3 (1.0e~12, mul3 (trans3 u, u), id3));
          check (label ^ " Vt Vt^T = I", approxMat3 (1.0e~12, mul3 (vt, trans3 vt), id3));
          check (label ^ " U S Vt = A", approxMat3 (1.0e~12 * scale, recon, a))
        end

      val aGen : Geom3d.mat3 = ((3.0, 1.0, ~2.0), (~1.0, 4.0, 2.5), (2.0, ~3.0, 5.0))
      val aDiag : Geom3d.mat3 = ((0.5, 0.0, 0.0), (0.0, ~4.0, 0.0), (0.0, 0.0, 2.0))
      val aZero : Geom3d.mat3 = ((0.0, 0.0, 0.0), (0.0, 0.0, 0.0), (0.0, 0.0, 0.0))
      val aRank2 : Geom3d.mat3 = ((1.0, 2.0, 3.0), (0.0, 1.0, ~1.0), (1.0, 4.0, 1.0))
      val aRank1 : Geom3d.mat3 = ((2.0, ~4.0, 6.0), (~1.0, 2.0, ~3.0), (3.0, ~6.0, 9.0))
      val aHuge : Geom3d.mat3 = ((1.0e100, ~2.0e100, 0.5e100), (3.0e100, 1.0e100, ~1.0e100), (0.0, 4.0e100, 2.0e100))
      val aTiny : Geom3d.mat3 = ((1.0e~100, ~2.0e~100, 0.5e~100), (3.0e~100, 1.0e~100, ~1.0e~100), (0.0, 4.0e~100, 2.0e~100))

      val svdDiag = Geom3d.svd3x3 aDiag
      val svdRank2 = Geom3d.svd3x3 aRank2
      val svdRank1 = Geom3d.svd3x3 aRank1
      val svdTiny = Geom3d.svd3x3 aTiny

      val nan2Raised =
        (ignore (Geom3d.svd2x2 (1.0, 0.0 / 0.0, 0.0, 1.0)); false) handle Domain => true
      val asymEigRaised =
        (ignore (Geom3d.symEigen3x3 ((2.0, 1.0e~4, 0.0), (0.0, 3.0, 0.0), (0.0, 0.0, 1.0))); false)
        handle Domain => true
      val nanEigRaised =
        (ignore (Geom3d.symEigen3x3 ((1.0, 0.0, 0.0), (0.0, 0.0 / 0.0, 0.0), (0.0, 0.0, 1.0))); false)
        handle Domain => true
      val nan3Raised =
        (ignore (Geom3d.svd3x3 ((1.0, 0.0, 0.0), (0.0, 0.0 / 0.0, 0.0), (0.0, 0.0, 1.0))); false)
        handle Domain => true
    in
      check ("det3x3 identity = 1", approx (1.0e~14, dId, 1.0));
      check ("det3x3 swap = -1", approx (1.0e~14, dPerm, ~1.0));
      check ("det3x3 general = -306", approx (1.0e~11, dGen, ~306.0));
      check ("det3x3 rank2 = 0", approx (1.0e~14, dRank2, 0.0));
      check ("det3x3 diag = -4", approx (1.0e~14, dDiag, ~4.0));

      checkSvd2 ("svd2x2 general", 3.0, 1.0, ~2.0, 4.0);
      checkSvd2 ("svd2x2 reflection", 2.0, 0.0, 0.0, ~5.0);
      checkSvd2 ("svd2x2 singular", 1.0, 2.0, 2.0, 4.0);
      checkSvd2 ("svd2x2 zero", 0.0, 0.0, 0.0, 0.0);
      checkSvd2 ("svd2x2 huge", 1.0e100, ~2.0e100, 3.0e100, 4.0e100);
      check ("svd2x2 NaN raises Domain", nan2Raised);

      check ("symEigen3x3 sorted ascending", l0 <= l1 andalso l1 <= l2);
      check ("symEigen3x3 exact eigenvalues [2, 2, 8]",
        approx (1.0e~12, l0, 2.0) andalso approx (1.0e~12, l1, 2.0) andalso approx (1.0e~12, l2, 8.0));
      check ("symEigen3x3 V^T V = I", approxMat3 (1.0e~13, mul3 (trans3 vecs, vecs), id3));
      check ("symEigen3x3 A V = V D", approxMat3 (1.0e~12, mul3 (sym, vecs), mul3 (vecs, diagSym)));
      check ("symEigen3x3 zero matrix",
        approx (0.0, #1 (#values eigZero), 0.0)
        andalso approx (0.0, #2 (#values eigZero), 0.0)
        andalso approx (0.0, #3 (#values eigZero), 0.0)
        andalso approxMat3 (0.0, #vectors eigZero, id3));
      check ("symEigen3x3 huge A V = V D",
        lh0 <= lh1 andalso lh1 <= lh2
        andalso approxMat3 (1.0e~12, mul3 (trans3 vecsHuge, vecsHuge), id3)
        andalso approxMat3 (1.0e88, mul3 (symHuge, vecsHuge), mul3 (vecsHuge, diagHuge)));
      check ("symEigen3x3 asymmetric raises Domain", asymEigRaised);
      check ("symEigen3x3 NaN raises Domain", nanEigRaised);

      checkSvd3 ("svd3x3 general", aGen);
      checkSvd3 ("svd3x3 diag", aDiag);
      checkSvd3 ("svd3x3 zero", aZero);
      checkSvd3 ("svd3x3 rank2", aRank2);
      checkSvd3 ("svd3x3 rank1", aRank1);
      checkSvd3 ("svd3x3 huge", aHuge);
      checkSvd3 ("svd3x3 tiny", aTiny);
      check ("svd3x3 diag values [4, 2, 0.5]",
        approx (1.0e~13, #1 (#s svdDiag), 4.0)
        andalso approx (1.0e~13, #2 (#s svdDiag), 2.0)
        andalso approx (1.0e~13, #3 (#s svdDiag), 0.5));
      check ("svd3x3 rank2 has zero s3",
        #1 (#s svdRank2) > 1.0 andalso #2 (#s svdRank2) > 0.1 andalso #3 (#s svdRank2) < 1.0e~12);
      check ("svd3x3 rank1 has zero s2, s3",
        approx (1.0e~12, #1 (#s svdRank1), 14.0)
        andalso #2 (#s svdRank1) < 1.0e~12 andalso #3 (#s svdRank1) < 1.0e~12);
      check ("svd3x3 tiny positive s1", #1 (#s svdTiny) > 1.0e~100);
      check ("svd3x3 NaN raises Domain", nan3Raised);

      (* mat3Identity, mat3RotX/Y/Z, mat3Mul, mat3Transpose, mat3ApplyVec3 *)
      let
        val halfPi = Math.pi / 2.0
        val rx3 = Geom3d.mat3RotX halfPi
        val ry3 = Geom3d.mat3RotY halfPi
        val rz3 = Geom3d.mat3RotZ halfPi
        val rx4 = Geom3d.rotateX4 halfPi
        val ry4 = Geom3d.rotateY4 halfPi
        val rz4 = Geom3d.rotateZ4 halfPi
        val vTest = Geom3d.vec3 (1.25, ~2.5, 3.75)
        val a3 : Geom3d.mat3 = ((1.0, 2.0, ~1.0), (0.0, 3.0, 4.0), (~2.0, 1.0, 5.0))
        val b3 : Geom3d.mat3 = ((2.0, ~1.0, 3.0), (4.0, 0.5, ~2.0), (1.0, 2.0, ~1.0))
        val c3 : Geom3d.mat3 = ((0.5, 1.5, ~2.0), (~1.0, 2.0, 1.0), (3.0, ~0.5, 2.5))
      in
        check ("mat3Identity preserves vec3",
          approxVec3 (0.0, Geom3d.mat3ApplyVec3 (Geom3d.mat3Identity, vTest), vTest));
        check ("mat3RotX 90deg Y->Z and Z->-Y",
          approxVec3 (1.0e~12, Geom3d.mat3ApplyVec3 (rx3, Geom3d.unitY), Geom3d.unitZ)
          andalso approxVec3 (1.0e~12, Geom3d.mat3ApplyVec3 (rx3, Geom3d.unitZ), Geom3d.negVec3 Geom3d.unitY));
        check ("mat3RotY 90deg Z->X and X->-Z",
          approxVec3 (1.0e~12, Geom3d.mat3ApplyVec3 (ry3, Geom3d.unitZ), Geom3d.unitX)
          andalso approxVec3 (1.0e~12, Geom3d.mat3ApplyVec3 (ry3, Geom3d.unitX), Geom3d.negVec3 Geom3d.unitZ));
        check ("mat3RotZ 90deg X->Y and Y->-X",
          approxVec3 (1.0e~12, Geom3d.mat3ApplyVec3 (rz3, Geom3d.unitX), Geom3d.unitY)
          andalso approxVec3 (1.0e~12, Geom3d.mat3ApplyVec3 (rz3, Geom3d.unitY), Geom3d.negVec3 Geom3d.unitX));
        check ("mat3RotX/Y/Z match rotateX4/Y4/Z4 on arbitrary vector",
          approxVec3 (1.0e~12, Geom3d.mat3ApplyVec3 (rx3, vTest), Geom3d.transformVec4 (rx4, vTest))
          andalso approxVec3 (1.0e~12, Geom3d.mat3ApplyVec3 (ry3, vTest), Geom3d.transformVec4 (ry4, vTest))
          andalso approxVec3 (1.0e~12, Geom3d.mat3ApplyVec3 (rz3, vTest), Geom3d.transformVec4 (rz4, vTest)));
        check ("mat3Mul associative",
          approxMat3 (1.0e~12,
            Geom3d.mat3Mul (Geom3d.mat3Mul (a3, b3), c3),
            Geom3d.mat3Mul (a3, Geom3d.mat3Mul (b3, c3))));
        check ("mat3Mul applies right-to-left matching mul4",
          approxVec3 (1.0e~12,
            Geom3d.mat3ApplyVec3 (Geom3d.mat3Mul (rz3, rx3), vTest),
            Geom3d.transformVec4 (Geom3d.mul4 (rz4, rx4), vTest)));
        check ("mat3Transpose involution and (A*B)^T = B^T * A^T",
          approxMat3 (0.0, Geom3d.mat3Transpose (Geom3d.mat3Transpose a3), a3)
          andalso approxMat3 (1.0e~12,
            Geom3d.mat3Transpose (Geom3d.mat3Mul (a3, b3)),
            Geom3d.mat3Mul (Geom3d.mat3Transpose b3, Geom3d.mat3Transpose a3)));
        check ("mat3Transpose orthogonal rotation equals inverse",
          approxMat3 (1.0e~12,
            Geom3d.mat3Mul (rx3, Geom3d.mat3Transpose rx3),
            Geom3d.mat3Identity)
          andalso approxVec3 (1.0e~12,
            Geom3d.mat3ApplyVec3 (Geom3d.mat3Transpose rx3, vTest),
            Geom3d.transformVec4 (Geom3d.transpose4 rx4, vTest)))
      end
    end

  fun auditRegressions () =
    let
      val nan = 0.0 / 0.0
      val inf = 1.0 / 0.0
      val unitBox : Geom3d.box3 = {minX = 0.0, minY = 0.0, minZ = 0.0, maxX = 2.0, maxY = 2.0, maxZ = 2.0}
      val nanBox : Geom3d.box3 = {minX = nan, minY = 0.0, minZ = 0.0, maxX = 2.0, maxY = 2.0, maxZ = 2.0}
      val hugeBox : Geom3d.box3 = {
        minX = 1.0e308, minY = 1.0e308, minZ = 1.0e308,
        maxX = 1.5e308, maxY = 1.5e308, maxZ = 1.5e308
      }
      val padNan = Geom3d.padBox3 nan unitBox
      val padHuge = Geom3d.padBox3 ~0.5e308 hugeBox
      val centerHuge = Geom3d.boxCenter3 hugeBox
      val lerpHuge = Geom3d.lerp3 (Geom3d.pt3 (~1.0e308, 0.0, 0.0), Geom3d.pt3 (1.0e308, 0.0, 0.0), 0.5)

      (* Extreme scale matrix inversion *)
      val hugeScaleM = Geom3d.scale4 (1.0e150, 1.0e150, 1.0e150)
      val mixedScaleM = Geom3d.fromCols4 (Vector.fromList [
        1.0e~200, 0.0, 0.0, 0.0,
        0.0, 1.0e~200, 0.0, 0.0,
        0.0, 0.0, 1.0e200, 0.0,
        0.0, 0.0, 0.0, 1.0e200
      ])

      (* Collinear non-axis-aligned dihedral3 must return 0.0, not amplified 1e-16 roundoff *)
      val q0 = Geom3d.pt3 (0.1, ~0.2, 0.3)
      val dv = Geom3d.vec3 (1.1, 2.3, ~3.7)
      val q1 = Geom3d.add3 (q0, Geom3d.scale3 (0.3, dv))
      val q2 = Geom3d.add3 (q1, Geom3d.scale3 (0.51, dv))
      val q3 = Geom3d.add3 (q2, Geom3d.vec3 (0.0, 1.0, 0.0))

      (* Overflow-safe centroid3 *)
      val cHuge = Geom3d.centroid3 (Vector.fromList [
        Geom3d.pt3 (1.0e308, 1.0e308, 1.0e308),
        Geom3d.pt3 (1.0e308, 1.0e308, 1.0e308)
      ])

      (* Extreme-scale Kabsch alignment (1e200 and 1e-200) *)
      val basePts = Vector.fromList [
        Geom3d.pt3 (1.0, 0.0, 0.0),
        Geom3d.pt3 (0.0, 2.0, 0.0),
        Geom3d.pt3 (0.0, 0.0, 3.0),
        Geom3d.pt3 (1.5, ~1.0, 2.5)
      ]
      val qTrue = Geom3d.quatFromAxisAngle (Geom3d.normalize3 (Geom3d.vec3 (1.0, ~2.0, 3.0)), 1.15)
      val rTrue = Geom3d.quatToMat4 qTrue
      fun scalePts s = Vector.map (fn {x, y, z} => Geom3d.pt3 (s * x, s * y, s * z)) basePts
      val mobHuge = scalePts 1.0e200
      val tgtHuge = Vector.map (fn p => Geom3d.transformPoint4 (rTrue, p)) mobHuge
      val resHuge = Geom3d.kabschAlign (mobHuge, tgtHuge)
      val mobTiny = scalePts 1.0e~200
      val tgtTiny = Vector.map (fn p => Geom3d.transformPoint4 (rTrue, p)) mobTiny
      val resTiny = Geom3d.kabschAlign (mobTiny, tgtTiny)

      (* svd2x2 high condition number and tiny negative singular value *)
      val s2Small = Geom3d.svd2x2 (1.0, 0.0, 0.0, 1.0e~15)
      val s2NegTiny = Geom3d.svd2x2 (1.0, 0.0, 0.0, ~1.0e~20)
      val {u = (_, _, u10, u11), s1 = st1, s2 = st2, vt = (_, v01, _, v11)} = s2NegTiny
      val rec11 = u10 * st1 * v01 + u11 * st2 * v11

      (* svd3x3 ill-conditioned rotated diag(1, 1e-9, 1e-14) and extreme aspect diag(1, 1e-200, 1e-250) *)
      val rA = Geom3d.mat3Mul (Geom3d.mat3RotX 0.7, Geom3d.mat3RotY ~1.1)
      val rB = Geom3d.mat3Mul (Geom3d.mat3RotZ 0.9, Geom3d.mat3RotX ~0.4)
      val dIll : Geom3d.mat3 = ((1.0, 0.0, 0.0), (0.0, 1.0e~9, 0.0), (0.0, 0.0, 1.0e~14))
      val mIll = Geom3d.mat3Mul (rA, Geom3d.mat3Mul (dIll, Geom3d.mat3Transpose rB))
      val svdIll = Geom3d.svd3x3 mIll
      val (is1, is2, is3) = #s svdIll
      val svdExt = Geom3d.svd3x3 ((1.0, 0.0, 0.0), (0.0, 1.0e~200, 0.0), (0.0, 0.0, 1.0e~250))
      val (es1, es2, es3) = #s svdExt
    in
      check ("norm3 propagates NaN even with zero siblings",
        Real.isNan (Geom3d.norm3 (Geom3d.vec3 (0.0, nan, 0.0)))
        andalso Real.isNan (Geom3d.dist3 (Geom3d.pt3 (0.0, nan, 0.0), Geom3d.origin3)));
      check ("normalize3 returns zeroVec3 on any non-finite component",
        approxVec3 (0.0, Geom3d.normalize3 (Geom3d.vec3 (nan, 1.0, 0.0)), Geom3d.zeroVec3)
        andalso approxVec3 (0.0, Geom3d.normalize3 (Geom3d.vec3 (inf, 1.0, 0.0)), Geom3d.zeroVec3));
      check ("intersectBox3 rejects NaN box",
        not (isSome (Geom3d.intersectBox3 (nanBox, unitBox))));
      check ("boxFromPoints3/unionBox3/expandBox3 propagate NaN",
        (case Geom3d.boxFromPoints3 [Geom3d.origin3, Geom3d.pt3 (nan, 1.0, 1.0)] of
           Geom3d.Box3 b => Real.isNan (#minX b) andalso Real.isNan (#maxX b)
         | Geom3d.EmptyBox3 => false)
        andalso (case Geom3d.unionBox3 (Geom3d.Box3 nanBox, Geom3d.Box3 unitBox) of
                   Geom3d.Box3 b => Real.isNan (#minX b)
                 | Geom3d.EmptyBox3 => false)
        andalso (case Geom3d.expandBox3 (Geom3d.Box3 unitBox, Geom3d.pt3 (nan, 1.0, 1.0)) of
                   Geom3d.Box3 b => Real.isNan (#minX b) andalso Real.isNan (#maxX b)
                 | Geom3d.EmptyBox3 => false));
      check ("padBox3 propagates NaN d and avoids huge midpoint overflow",
        Real.isNan (#minX padNan) andalso Real.isNan (#maxX padNan)
        andalso Real.isFinite (#minX padHuge) andalso approx (1.0e296, #minX padHuge, 1.25e308));
      check ("boxCenter3 and lerp3 avoid huge coordinate overflow",
        approxPt3 (1.0e296, centerHuge, Geom3d.pt3 (1.25e308, 1.25e308, 1.25e308))
        andalso approxPt3 (1.0e~12, lerpHuge, Geom3d.origin3));
      check ("invert4 handles extreme scales without det overflow/underflow",
        (case Geom3d.invert4 hugeScaleM of
           SOME inv => approxMat4 (1.0e~10, Geom3d.mul4 (hugeScaleM, inv), Geom3d.identity4)
         | NONE => false)
        andalso (case Geom3d.invert4 mixedScaleM of
                   SOME inv => approxMat4 (1.0e~10, Geom3d.mul4 (mixedScaleM, inv), Geom3d.identity4)
                 | NONE => false));
      check ("dihedral3 collinear non-axis-aligned returns 0.0",
        Real.== (Geom3d.dihedral3 (q0, q1, q2, q3), 0.0));
      check ("centroid3 huge coordinates avoid overflow",
        approxPt3 (1.0e296, cHuge, Geom3d.pt3 (1.0e308, 1.0e308, 1.0e308)));
      check ("kabschAlign works at extreme scales 1e200 and 1e-200",
        approxMat4 (1.0e~10, #rotation resHuge, rTrue)
        andalso Real.isFinite (#rmsd resHuge) andalso #rmsd resHuge <= 1.0e188
        andalso approxMat4 (1.0e~10, #rotation resTiny, rTrue)
        andalso Real.isFinite (#rmsd resTiny) andalso #rmsd resTiny <= 1.0e~210);
      check ("svd2x2 preserves tiny s2 and reflection sign",
        Real.abs (#s2 s2Small - 1.0e~15) <= 1.0e~28
        andalso Real.abs (st2 - 1.0e~20) <= 1.0e~33
        andalso Real.abs (rec11 + 1.0e~20) <= 1.0e~33);
      check ("svd3x3 accurate on ill-conditioned and extreme aspect matrices",
        Real.abs (is1 - 1.0) <= 1.0e~12
        andalso Real.abs (is2 - 1.0e~9) / 1.0e~9 <= 1.0e~5
        andalso Real.abs (is3 - 1.0e~14) <= 1.0e~13
        andalso approx (1.0e~14, es1, 1.0)
        andalso Real.abs (es2 - 1.0e~200) <= 1.0e~212
        andalso Real.abs (es3 - 1.0e~250) <= 1.0e~262)
    end

  val tests =
    Test.describe "geom3d/vec_mat"
      [Test.it "points-and-vectors" pointsAndVectors,
       Test.it "bounding-boxes" boundingBoxes,
       Test.it "matrices-and-transforms" matricesAndTransforms,
       Test.it "matrix-inversion" matrixInversion,
       Test.it "geom2d-aligned-aliases" geom2dAlignedAliases,
       Test.it "angles-dihedrals-and-rodrigues" anglesDihedralsAndRodrigues,
       Test.it "centroid-and-kabsch" centroidAndKabsch,
       Test.it "small-mat-linalg" smallMatLinalg,
       Test.it "audit-regressions" auditRegressions]
end

structure Geom3dVecMatTestsMain =
  Main (struct val name = "geom3d/vec_mat" val tests = Geom3dVecMatTests.tests end)
val () = Geom3dVecMatTestsMain.main ()
