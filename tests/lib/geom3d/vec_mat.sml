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

  val tests =
    Test.describe "geom3d/vec_mat"
      [Test.it "points-and-vectors" pointsAndVectors,
       Test.it "bounding-boxes" boundingBoxes,
       Test.it "matrices-and-transforms" matricesAndTransforms,
       Test.it "matrix-inversion" matrixInversion,
       Test.it "geom2d-aligned-aliases" geom2dAlignedAliases,
       Test.it "angles-dihedrals-and-rodrigues" anglesDihedralsAndRodrigues,
       Test.it "centroid-and-kabsch" centroidAndKabsch]
end

structure Geom3dVecMatTestsMain =
  Main (struct val name = "geom3d/vec_mat" val tests = Geom3dVecMatTests.tests end)
val () = Geom3dVecMatTestsMain.main ()
