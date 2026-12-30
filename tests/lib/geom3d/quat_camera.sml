(* libraries: test/unit geom2d *)
(* Geom3d: unit quaternions, SLERP shortest-arc and poles, lookAt/orbitCamera
   orthonormality, Perspective/Orthographic/Isometric projections, projectPoint,
   and exact inverse unprojectRay. *)
structure Geom3dQuatCameraTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun approxPt2 (eps, p1 : Geom2d.point, p2 : Geom2d.point) =
    approx (eps, #x p1, #x p2) andalso approx (eps, #y p1, #y p2)

  fun approxPt3 (eps, p1 : Geom3d.point3, p2 : Geom3d.point3) =
    approx (eps, #x p1, #x p2)
    andalso approx (eps, #y p1, #y p2)
    andalso approx (eps, #z p1, #z p2)

  fun approxVec3 (eps, v1 : Geom3d.vec3, v2 : Geom3d.vec3) =
    approx (eps, #dx v1, #dx v2)
    andalso approx (eps, #dy v1, #dy v2)
    andalso approx (eps, #dz v1, #dz v2)

  fun quatNorm ({w, x, y, z} : Geom3d.quat) =
    Math.sqrt (w * w + x * x + y * y + z * z)

  (* Verify that the upper-left 3x3 block of m is right-handed orthonormal (R^T R = I, det R = +1). *)
  fun isOrthonormal3x3 (eps, m : Geom3d.mat4) =
    let
      val c0 = Geom3d.transformVec4 (m, Geom3d.unitX)
      val c1 = Geom3d.transformVec4 (m, Geom3d.unitY)
      val c2 = Geom3d.transformVec4 (m, Geom3d.unitZ)
      val det3 = Geom3d.dot3 (Geom3d.cross3 (c0, c1), c2)
    in
      approx (eps, Geom3d.norm3 c0, 1.0)
      andalso approx (eps, Geom3d.norm3 c1, 1.0)
      andalso approx (eps, Geom3d.norm3 c2, 1.0)
      andalso approx (eps, Geom3d.dot3 (c0, c1), 0.0)
      andalso approx (eps, Geom3d.dot3 (c0, c2), 0.0)
      andalso approx (eps, Geom3d.dot3 (c1, c2), 0.0)
      andalso approx (eps, det3, 1.0)
    end

  fun quaternionBasics () =
    let
      val qi : Geom3d.quat = {w = 0.0, x = 1.0, y = 0.0, z = 0.0}
      val qj : Geom3d.quat = {w = 0.0, x = 0.0, y = 1.0, z = 0.0}
      val qk : Geom3d.quat = {w = 0.0, x = 0.0, y = 0.0, z = 1.0}
      val ij = Geom3d.quatMul (qi, qj)
      val ji = Geom3d.quatMul (qj, qi)
      val qx90 = Geom3d.quatFromAxisAngle (Geom3d.unitX, Math.pi / 2.0)
      val qy90 = Geom3d.quatFromAxisAngle (Geom3d.unitY, Math.pi / 2.0)
      val qz90 = Geom3d.quatFromAxisAngle (Geom3d.unitZ, Math.pi / 2.0)
      val qArb = Geom3d.quatFromAxisAngle (Geom3d.vec3 (1.0, 2.0, ~3.0), 1.23)
      val qUnnorm = {w = 2.0 * #w qArb, x = 2.0 * #x qArb, y = 2.0 * #y qArb, z = 2.0 * #z qArb}
      val qProd = Geom3d.quatMul (qArb, Geom3d.quatConj qArb)
      val v = Geom3d.vec3 (3.0, ~1.5, 4.25)
      val mArb = Geom3d.quatToMat4 qArb
    in
      check ("quatIdentity norm", approx (1.0e~12, quatNorm Geom3d.quatIdentity, 1.0));
      check ("quatNormalize zero -> identity",
        let val q = Geom3d.quatNormalize {w = 0.0, x = 0.0, y = 0.0, z = 0.0}
        in approx (0.0, #w q, 1.0) andalso approx (0.0, #x q, 0.0) end);
      check ("quatNormalize huge no overflow",
        approx (1.0e~12, quatNorm (Geom3d.quatNormalize {w = 1.0e200, x = 2.0e200, y = 2.0e200, z = 0.0}), 1.0));
      check ("quatFromAxisAngle zero axis -> identity",
        let val q = Geom3d.quatFromAxisAngle (Geom3d.zeroVec3, 1.5)
        in approx (0.0, #w q, 1.0) andalso approx (0.0, #x q, 0.0) end);
      check ("Hamilton i*j = k",
        approx (1.0e~12, #w ij, 0.0) andalso approx (1.0e~12, #z ij, 1.0));
      check ("Hamilton j*i = -k",
        approx (1.0e~12, #w ji, 0.0) andalso approx (1.0e~12, #z ji, ~1.0));
      check ("q * conj(q) = identity",
        approx (1.0e~12, #w qProd, 1.0)
        andalso approx (1.0e~12, #x qProd, 0.0)
        andalso approx (1.0e~12, #y qProd, 0.0)
        andalso approx (1.0e~12, #z qProd, 0.0));
      check ("quatRotateVec X90 matches rotateX4",
        approxVec3 (1.0e~12,
          Geom3d.quatRotateVec (qx90, v),
          Geom3d.transformVec4 (Geom3d.rotateX4 (Math.pi / 2.0), v)));
      check ("quatRotateVec Y90 matches rotateY4",
        approxVec3 (1.0e~12,
          Geom3d.quatRotateVec (qy90, v),
          Geom3d.transformVec4 (Geom3d.rotateY4 (Math.pi / 2.0), v)));
      check ("quatRotateVec Z90 matches rotateZ4",
        approxVec3 (1.0e~12,
          Geom3d.quatRotateVec (qz90, v),
          Geom3d.transformVec4 (Geom3d.rotateZ4 (Math.pi / 2.0), v)));
      check ("quatRotateVec normalizes input",
        approxVec3 (1.0e~12, Geom3d.quatRotateVec (qUnnorm, v), Geom3d.quatRotateVec (qArb, v)));
      check ("quatToMat4 orthonormal right-handed", isOrthonormal3x3 (1.0e~12, mArb));
      check ("quatToMat4 matches quatRotateVec",
        approxVec3 (1.0e~12, Geom3d.transformVec4 (mArb, v), Geom3d.quatRotateVec (qArb, v)));
      check ("quatMul matches matrix composition",
        approxVec3 (1.0e~12,
          Geom3d.quatRotateVec (Geom3d.quatMul (qx90, qz90), v),
          Geom3d.transformVec4 (Geom3d.mul4 (Geom3d.quatToMat4 qx90, Geom3d.quatToMat4 qz90), v)))
    end

  fun quaternionSlerp () =
    let
      val q0 = Geom3d.quatIdentity
      val q90 = Geom3d.quatFromAxisAngle (Geom3d.unitZ, Math.pi / 2.0)
      val q270 = Geom3d.quatFromAxisAngle (Geom3d.unitZ, 1.5 * Math.pi)
      val q180 = Geom3d.quatFromAxisAngle (Geom3d.unitZ, Math.pi)
      val qNeg = {w = ~1.0, x = 0.0, y = 0.0, z = 0.0}
      val qTiny = Geom3d.quatFromAxisAngle (Geom3d.unitZ, 0.001)
      val qHalf = Geom3d.quatSlerp (q0, q90, 0.5)
      val qShort = Geom3d.quatSlerp (q0, q270, 0.5)
      val qAnti = Geom3d.quatSlerp (q0, qNeg, 0.5)
      val qNlerp = Geom3d.quatSlerp (q0, qTiny, 0.5)
      val qMid180 = Geom3d.quatSlerp (q0, q180, 0.5)
      val vHalf = Geom3d.quatRotateVec (qHalf, Geom3d.unitX)
      val vShort = Geom3d.quatRotateVec (qShort, Geom3d.unitX)
      val vAnti = Geom3d.quatRotateVec (qAnti, Geom3d.unitX)
      val vNlerp = Geom3d.quatRotateVec (qNlerp, Geom3d.unitX)
      val vMid180 = Geom3d.quatRotateVec (qMid180, Geom3d.unitX)
      val s2 = Math.sqrt 0.5
    in
      check ("slerp t=0",
        approxVec3 (1.0e~12, Geom3d.quatRotateVec (Geom3d.quatSlerp (q0, q90, 0.0), Geom3d.unitX), Geom3d.unitX));
      check ("slerp t=1",
        approxVec3 (1.0e~12, Geom3d.quatRotateVec (Geom3d.quatSlerp (q0, q90, 1.0), Geom3d.unitX), Geom3d.unitY));
      check ("slerp midpoint 45 deg",
        approxVec3 (1.0e~12, vHalf, Geom3d.vec3 (s2, s2, 0.0)));
      check ("slerp shortest arc flips q1 when dot < 0 (270 deg -> -45 deg)",
        approxVec3 (1.0e~12, vShort, Geom3d.vec3 (s2, ~s2, 0.0)));
      check ("slerp antipodal q and -q stays identity",
        approx (1.0e~12, quatNorm qAnti, 1.0)
        andalso approxVec3 (1.0e~12, vAnti, Geom3d.unitX));
      check ("slerp near-identical NLERP fallback",
        approx (1.0e~12, quatNorm qNlerp, 1.0)
        andalso approxVec3 (1.0e~9, vNlerp, Geom3d.vec3 (Math.cos 0.0005, Math.sin 0.0005, 0.0)));
      check ("slerp 180 deg midpoint is 90 deg",
        approxVec3 (1.0e~12, vMid180, Geom3d.unitY))
    end

  fun camerasAndProjections () =
    let
      val vStd = Geom3d.lookAt {
        eye = Geom3d.pt3 (3.0, 4.0, 5.0),
        target = Geom3d.pt3 (1.0, ~1.0, 0.0),
        up = Geom3d.unitY
      }
      val vPar = Geom3d.lookAt {
        eye = Geom3d.pt3 (0.0, 0.0, 5.0),
        target = Geom3d.origin3,
        up = Geom3d.unitZ
      }
      val vDegen = Geom3d.lookAt {
        eye = Geom3d.pt3 (2.0, 3.0, 4.0),
        target = Geom3d.pt3 (2.0, 3.0, 4.0),
        up = Geom3d.unitY
      }
      val projPersp = Geom3d.Perspective {fovYRad = Math.pi / 2.0, aspect = 2.0, near = 1.0, far = 11.0}
      val projOrtho = Geom3d.Orthographic {left = ~4.0, right = 4.0, bottom = ~2.0, top = 2.0, near = 1.0, far = 11.0}
      val projIso = Geom3d.Isometric {scale = 2.0, aspect = 2.0, near = 1.0, far = 11.0}
      val camNorth = Geom3d.orbitCamera {
        target = Geom3d.pt3 (1.0, 2.0, 3.0),
        distance = 10.0,
        azimuthDeg = 35.0,
        elevationDeg = 120.0,
        projection = projPersp
      }
      val camSouth = Geom3d.orbitCamera {
        target = Geom3d.origin3,
        distance = 8.0,
        azimuthDeg = ~45.0,
        elevationDeg = ~90.0,
        projection = projIso
      }
      val camEq = Geom3d.orbitCamera {
        target = Geom3d.origin3,
        distance = 5.0,
        azimuthDeg = 90.0,
        elevationDeg = 0.0,
        projection = projOrtho
      }
      val pPersp = Geom3d.projMatrix {eye = Geom3d.origin3, target = Geom3d.pt3 (0.0, 0.0, ~1.0), up = Geom3d.unitY, projection = projPersp}
      val pOrtho = Geom3d.projMatrix {eye = Geom3d.origin3, target = Geom3d.pt3 (0.0, 0.0, ~1.0), up = Geom3d.unitY, projection = projOrtho}
      val pIso = Geom3d.projMatrix {eye = Geom3d.origin3, target = Geom3d.pt3 (0.0, 0.0, ~1.0), up = Geom3d.unitY, projection = projIso}
    in
      check ("lookAt orthonormal right-handed", isOrthonormal3x3 (1.0e~12, vStd));
      check ("lookAt maps eye to origin",
        approxPt3 (1.0e~12, Geom3d.transformPoint4 (vStd, Geom3d.pt3 (3.0, 4.0, 5.0)), Geom3d.origin3));
      check ("lookAt maps target onto -Z",
        let
          val d = Geom3d.dist3 (Geom3d.pt3 (3.0, 4.0, 5.0), Geom3d.pt3 (1.0, ~1.0, 0.0))
          val tView = Geom3d.transformPoint4 (vStd, Geom3d.pt3 (1.0, ~1.0, 0.0))
        in
          approxPt3 (1.0e~12, tView, Geom3d.pt3 (0.0, 0.0, ~d))
        end);
      check ("lookAt parallel up fallback orthonormal", isOrthonormal3x3 (1.0e~12, vPar));
      check ("lookAt eye=target fallback orthonormal", isOrthonormal3x3 (1.0e~12, vDegen));
      check ("orbitCamera north pole clamped and orthonormal",
        approx (1.0e~9, Geom3d.dist3 (#eye camNorth, #target camNorth), 10.0)
        andalso (#z (#eye camNorth) - #z (#target camNorth)) < 10.0
        andalso isOrthonormal3x3 (1.0e~10, Geom3d.viewMatrix camNorth));
      check ("orbitCamera south pole clamped and orthonormal",
        approx (1.0e~9, Geom3d.dist3 (#eye camSouth, #target camSouth), 8.0)
        andalso isOrthonormal3x3 (1.0e~10, Geom3d.viewMatrix camSouth));
      check ("orbitCamera az=90 el=0 sits on +Y",
        approxPt3 (1.0e~12, #eye camEq, Geom3d.pt3 (0.0, 5.0, 0.0)));
      check ("Perspective near center -> (0, 0, -1)",
        approxPt3 (1.0e~12, Geom3d.transformPoint4 (pPersp, Geom3d.pt3 (0.0, 0.0, ~1.0)), Geom3d.pt3 (0.0, 0.0, ~1.0)));
      check ("Perspective far center -> (0, 0, +1)",
        approxPt3 (1.0e~12, Geom3d.transformPoint4 (pPersp, Geom3d.pt3 (0.0, 0.0, ~11.0)), Geom3d.pt3 (0.0, 0.0, 1.0)));
      check ("Perspective FOV top-right corner on near plane -> (1, 1, -1)",
        approxPt3 (1.0e~12, Geom3d.transformPoint4 (pPersp, Geom3d.pt3 (2.0, 1.0, ~1.0)), Geom3d.pt3 (1.0, 1.0, ~1.0)));
      check ("Orthographic near min corner -> (-1, -1, -1)",
        approxPt3 (1.0e~12, Geom3d.transformPoint4 (pOrtho, Geom3d.pt3 (~4.0, ~2.0, ~1.0)), Geom3d.pt3 (~1.0, ~1.0, ~1.0)));
      check ("Orthographic far max corner -> (1, 1, 1)",
        approxPt3 (1.0e~12, Geom3d.transformPoint4 (pOrtho, Geom3d.pt3 (4.0, 2.0, ~11.0)), Geom3d.pt3 (1.0, 1.0, 1.0)));
      check ("Orthographic w_c = 1",
        let val (_, _, _, w) = Geom3d.transformHomogeneous4 (pOrtho, Geom3d.pt3 (1.0, ~1.0, ~5.0))
        in approx (1.0e~12, w, 1.0) end);
      check ("Isometric matches symmetric Orthographic",
        approxPt3 (1.0e~12,
          Geom3d.transformPoint4 (pIso, Geom3d.pt3 (3.0, ~1.5, ~6.0)),
          Geom3d.transformPoint4 (pOrtho, Geom3d.pt3 (3.0, ~1.5, ~6.0))))
    end

  fun projectAndUnproject () =
    let
      val viewport : Geom2d.box = {minX = 40.0, minY = 20.0, maxX = 440.0, maxY = 220.0}
      val camPersp : Geom3d.camera = {
        eye = Geom3d.pt3 (4.0, ~5.0, 6.0),
        target = Geom3d.pt3 (0.5, 0.25, ~0.5),
        up = Geom3d.unitZ,
        projection = Geom3d.Perspective {fovYRad = Math.pi / 3.0, aspect = 2.0, near = 0.5, far = 50.0}
      }
      val camOrtho : Geom3d.camera = {
        eye = Geom3d.pt3 (4.0, ~5.0, 6.0),
        target = Geom3d.origin3,
        up = Geom3d.unitZ,
        projection = Geom3d.Orthographic {left = ~6.0, right = 6.0, bottom = ~3.0, top = 3.0, near = 0.5, far = 50.0}
      }
      val camIso : Geom3d.camera = Geom3d.orbitCamera {
        target = Geom3d.origin3,
        distance = 12.0,
        azimuthDeg = 45.0,
        elevationDeg = 35.264,
        projection = Geom3d.Isometric {scale = 4.0, aspect = 2.0, near = 0.5, far = 50.0}
      }
      fun checkRoundTrip (label, cam, p) =
        let
          val vp = Geom3d.viewProjMatrix cam
        in
          case Geom3d.projectPoint (vp, viewport) p of
            NONE => check (label ^ " projectPoint SOME", false)
          | SOME (screenPt, depth) =>
              (case Geom3d.unprojectRay (vp, viewport) screenPt of
                 NONE => check (label ^ " unprojectRay SOME", false)
               | SOME {origin, dir} =>
                   let
                     val rel = Geom3d.diff3 (p, origin)
                     val t = Geom3d.dot3 (rel, dir)
                     val onRay = Geom3d.add3 (origin, Geom3d.scale3 (t, dir))
                     val reProj = Geom3d.projectPoint (vp, viewport) (Geom3d.add3 (origin, Geom3d.scale3 (3.5, dir)))
                   in
                     check (label ^ " ray dir unit", approx (1.0e~12, Geom3d.norm3 dir, 1.0));
                     check (label ^ " point lies on unprojected ray",
                       t >= ~1.0e~9 andalso approxPt3 (1.0e~9, onRay, p));
                     check (label ^ " ray point projects back to same pixel",
                       case reProj of
                         SOME (pt2, _) => approxPt2 (1.0e~9, pt2, screenPt)
                       | NONE => false);
                     check (label ^ " depth finite in [-1, 1]",
                       Real.isFinite depth andalso depth >= ~1.0001 andalso depth <= 1.0001)
                   end)
        end
      val vpSimple = Geom3d.viewProjMatrix {
        eye = Geom3d.pt3 (0.0, 0.0, 5.0),
        target = Geom3d.origin3,
        up = Geom3d.unitY,
        projection = Geom3d.Perspective {fovYRad = Math.pi / 2.0, aspect = 2.0, near = 1.0, far = 10.0}
      }
      val zeroViewport : Geom2d.box = {minX = 10.0, minY = 10.0, maxX = 10.0, maxY = 100.0}
    in
      check ("projectPoint top-down Y (+Y world -> minY screen)",
        case Geom3d.projectPoint (vpSimple, viewport) (Geom3d.pt3 (0.0, 1.0, 4.0)) of
          SOME (pt2, z) => approxPt2 (1.0e~12, pt2, Geom2d.pt (240.0, 20.0)) andalso approx (1.0e~12, z, ~1.0)
        | NONE => false);
      check ("projectPoint behind camera returns NONE",
        not (isSome (Geom3d.projectPoint (vpSimple, viewport) (Geom3d.pt3 (0.0, 0.0, 6.0)))));
      check ("projectPoint at eye (w=0) returns NONE",
        not (isSome (Geom3d.projectPoint (vpSimple, viewport) (Geom3d.pt3 (0.0, 0.0, 5.0)))));
      checkRoundTrip ("perspective", camPersp, Geom3d.pt3 (1.2, ~0.7, 0.4));
      checkRoundTrip ("orthographic", camOrtho, Geom3d.pt3 (~1.5, 0.8, ~0.6));
      checkRoundTrip ("isometric", camIso, Geom3d.pt3 (0.9, 1.1, ~0.3));
      check ("unprojectRay singular vp returns NONE",
        not (isSome (Geom3d.unprojectRay (Geom3d.scale4 (1.0, 0.0, 1.0), viewport) (Geom2d.pt (200.0, 100.0)))));
      check ("unprojectRay degenerate viewport returns NONE",
        not (isSome (Geom3d.unprojectRay (vpSimple, zeroViewport) (Geom2d.pt (10.0, 50.0)))))
    end

  fun auditRegressions () =
    let
      val nan = 0.0 / 0.0
      fun raisesDomain f = (ignore (f ()); false) handle Domain => true
      fun mkCam proj : Geom3d.camera = {
        eye = Geom3d.origin3,
        target = Geom3d.pt3 (0.0, 0.0, ~1.0),
        up = Geom3d.unitY,
        projection = proj
      }
      val qPartialNan = Geom3d.quatNormalize {w = nan, x = 1.0, y = 0.0, z = 0.0}
      val vTinyUp = Geom3d.lookAt {
        eye = Geom3d.pt3 (0.0, 0.0, 5.0),
        target = Geom3d.origin3,
        up = Geom3d.vec3 (0.0, 1.0e~15, 0.0)
      }
      val vHugeCollinearUp = Geom3d.lookAt {
        eye = Geom3d.pt3 (0.0, 0.0, 5.0),
        target = Geom3d.origin3,
        up = Geom3d.vec3 (0.0, 1.0e~10, ~1.0e6)
      }
      val vHugeSpan = Geom3d.lookAt {
        eye = Geom3d.pt3 (1.0e308, 0.0, 0.0),
        target = Geom3d.pt3 (~1.0e308, 0.0, 0.0),
        up = Geom3d.unitY
      }
      val pHugeNearFar = Geom3d.projMatrix (mkCam (Geom3d.Perspective {
        fovYRad = Math.pi / 2.0, aspect = 1.0, near = 1.0e199, far = 1.0e200
      }))
    in
      check ("quatNormalize partial NaN returns quatIdentity",
        approx (0.0, #w qPartialNan, 1.0)
        andalso approx (0.0, #x qPartialNan, 0.0)
        andalso approx (0.0, #y qPartialNan, 0.0)
        andalso approx (0.0, #z qPartialNan, 0.0));
      check ("lookAt tiny orthogonal up preserves +Y up",
        isOrthonormal3x3 (1.0e~12, vTinyUp)
        andalso approxVec3 (1.0e~12, Geom3d.transformVec4 (vTinyUp, Geom3d.unitY), Geom3d.unitY));
      check ("lookAt huge near-collinear up uses orthonormal fallback",
        isOrthonormal3x3 (1.0e~12, vHugeCollinearUp));
      check ("lookAt huge opposite eye/target stays orthonormal looking -X",
        isOrthonormal3x3 (1.0e~12, vHugeSpan)
        andalso approxVec3 (1.0e~12, Geom3d.transformVec4 (vHugeSpan, Geom3d.vec3 (~1.0, 0.0, 0.0)), Geom3d.vec3 (0.0, 0.0, ~1.0)));
      check ("projMatrix rejects invalid Perspective parameters",
        raisesDomain (fn () => Geom3d.projMatrix (mkCam (Geom3d.Perspective {fovYRad = 0.0, aspect = 1.0, near = 1.0, far = 10.0})))
        andalso raisesDomain (fn () => Geom3d.projMatrix (mkCam (Geom3d.Perspective {fovYRad = ~0.5, aspect = 1.0, near = 1.0, far = 10.0})))
        andalso raisesDomain (fn () => Geom3d.projMatrix (mkCam (Geom3d.Perspective {fovYRad = Math.pi, aspect = 1.0, near = 1.0, far = 10.0})))
        andalso raisesDomain (fn () => Geom3d.projMatrix (mkCam (Geom3d.Perspective {fovYRad = 4.0, aspect = 1.0, near = 1.0, far = 10.0})))
        andalso raisesDomain (fn () => Geom3d.projMatrix (mkCam (Geom3d.Perspective {fovYRad = 1.0, aspect = 0.0, near = 1.0, far = 10.0})))
        andalso raisesDomain (fn () => Geom3d.projMatrix (mkCam (Geom3d.Perspective {fovYRad = 1.0, aspect = 1.0, near = 0.0, far = 10.0})))
        andalso raisesDomain (fn () => Geom3d.projMatrix (mkCam (Geom3d.Perspective {fovYRad = 1.0, aspect = 1.0, near = 5.0, far = 5.0})))
        andalso raisesDomain (fn () => Geom3d.projMatrix (mkCam (Geom3d.Perspective {fovYRad = 1.0, aspect = 1.0, near = 10.0, far = 1.0})))
        andalso raisesDomain (fn () => Geom3d.projMatrix (mkCam (Geom3d.Perspective {fovYRad = nan, aspect = 1.0, near = 1.0, far = 10.0}))));
      check ("projMatrix rejects degenerate Orthographic and Isometric parameters",
        raisesDomain (fn () => Geom3d.projMatrix (mkCam (Geom3d.Orthographic {left = 1.0, right = 1.0, bottom = ~1.0, top = 1.0, near = 1.0, far = 10.0})))
        andalso raisesDomain (fn () => Geom3d.projMatrix (mkCam (Geom3d.Orthographic {left = ~1.0, right = 1.0, bottom = 2.0, top = 2.0, near = 1.0, far = 10.0})))
        andalso raisesDomain (fn () => Geom3d.projMatrix (mkCam (Geom3d.Orthographic {left = ~1.0, right = 1.0, bottom = ~1.0, top = 1.0, near = 3.0, far = 3.0})))
        andalso raisesDomain (fn () => Geom3d.projMatrix (mkCam (Geom3d.Isometric {scale = 0.0, aspect = 1.0, near = 1.0, far = 10.0})))
        andalso raisesDomain (fn () => Geom3d.projMatrix (mkCam (Geom3d.Isometric {scale = 2.0, aspect = ~1.0, near = 1.0, far = 10.0})))
        andalso raisesDomain (fn () => Geom3d.projMatrix (mkCam (Geom3d.Isometric {scale = 2.0, aspect = 1.0, near = 4.0, far = 4.0}))));
      check ("projMatrix Perspective with huge near/far avoids 2*far*near overflow",
        approxPt3 (1.0e~12,
          Geom3d.transformPoint4 (pHugeNearFar, Geom3d.pt3 (0.0, 0.0, ~1.0e199)),
          Geom3d.pt3 (0.0, 0.0, ~1.0))
        andalso approxPt3 (1.0e~12,
          Geom3d.transformPoint4 (pHugeNearFar, Geom3d.pt3 (0.0, 0.0, ~1.0e200)),
          Geom3d.pt3 (0.0, 0.0, 1.0)))
    end

  val tests =
    Test.describe "geom3d/quat_camera"
      [Test.it "quaternion-basics" quaternionBasics,
       Test.it "quaternion-slerp" quaternionSlerp,
       Test.it "cameras-and-projections" camerasAndProjections,
       Test.it "project-and-unproject" projectAndUnproject,
       Test.it "audit-regressions" auditRegressions]
end

structure Geom3dQuatCameraTestsMain =
  Main (struct val name = "geom3d/quat_camera" val tests = Geom3dQuatCameraTests.tests end)
val () = Geom3dQuatCameraTestsMain.main ()
