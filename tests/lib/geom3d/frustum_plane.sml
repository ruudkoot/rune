(* libraries: test/unit geom2d *)
(* Geom3d: 6-plane homogeneous clip-space frustum clipping (near-plane crossing
   wc <= 0, all 6 faces, segments, polygons, triangles) and 3D plane splitting
   (planeFromTriangle, signedPlaneDist, splitPolygonByPlane, splitSegmentByPlane). *)
structure Geom3dFrustumPlaneTests =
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

  (* Signed vector area of a 3D polygon: 0.5 * sum (v_i - v_0) x (v_{i+1} - v_0). *)
  fun polygonNormalArea (pts : Geom3d.point3 list) : Geom3d.vec3 =
    case pts of
      v0 :: v1 :: rest =>
        let
          fun loop (prev, [], acc) = Geom3d.scale3 (0.5, acc)
            | loop (prev, cur :: tl, acc) =
                let
                  val c = Geom3d.cross3 (Geom3d.diff3 (prev, v0), Geom3d.diff3 (cur, v0))
                in
                  loop (cur, tl, Geom3d.addVec3 (acc, c))
                end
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

  (* Standard perspective camera: eye (0, 0, 5), looking at origin along -Z,
     fovY = 90 deg, aspect = 1, near = 1 (z = 4), far = 11 (z = -6).
     At any world z in [-6, 4], frustum half-width = half-height = 5 - z. *)
  val perspCam : Geom3d.camera = {
    eye = Geom3d.pt3 (0.0, 0.0, 5.0),
    target = Geom3d.origin3,
    up = Geom3d.unitY,
    projection = Geom3d.Perspective {fovYRad = Math.pi / 2.0, aspect = 1.0, near = 1.0, far = 11.0}
  }
  val vpPersp = Geom3d.viewProjMatrix perspCam

  fun clipSegmentsAllSixFaces () =
    let
      val inside = (Geom3d.pt3 (~1.0, 1.0, 0.0), Geom3d.pt3 (1.0, ~1.0, ~2.0))
      (* Crossing near plane (z = 4), starting behind the eye at z = 8 (wc = -3 < 0)! *)
      val crossNear = (Geom3d.pt3 (0.0, 0.0, 8.0), Geom3d.pt3 (0.0, 0.0, 0.0))
      (* Crossing exact eye plane (wc = 0) *)
      val crossEye = (Geom3d.pt3 (0.0, 0.0, 5.0), Geom3d.pt3 (0.0, 0.0, 0.0))
      (* Crossing far plane (z = -6) *)
      val crossFar = (Geom3d.pt3 (0.0, 0.0, 0.0), Geom3d.pt3 (0.0, 0.0, ~12.0))
      (* At z = 0, frustum spans x in [-5, 5], y in [-5, 5] *)
      val crossLeftRight = (Geom3d.pt3 (~10.0, 0.0, 0.0), Geom3d.pt3 (10.0, 0.0, 0.0))
      val crossBottomTop = (Geom3d.pt3 (0.0, ~10.0, 0.0), Geom3d.pt3 (0.0, 10.0, 0.0))
      (* Completely outside each of the 6 planes *)
      val outNear = (Geom3d.pt3 (0.0, 0.0, 4.5), Geom3d.pt3 (0.0, 0.0, 9.0))
      val outFar = (Geom3d.pt3 (0.0, 0.0, ~7.0), Geom3d.pt3 (0.0, 0.0, ~20.0))
      val outLeft = (Geom3d.pt3 (~8.0, 0.0, 0.0), Geom3d.pt3 (~6.0, 0.0, 0.0))
      val outRight = (Geom3d.pt3 (6.0, 0.0, 0.0), Geom3d.pt3 (8.0, 0.0, 0.0))
      val outBottom = (Geom3d.pt3 (0.0, ~8.0, 0.0), Geom3d.pt3 (0.0, ~6.0, 0.0))
      val outTop = (Geom3d.pt3 (0.0, 6.0, 0.0), Geom3d.pt3 (0.0, 8.0, 0.0))
      (* Behind eye completely (both wc < 0) *)
      val bothBehind = (Geom3d.pt3 (~1.0, 0.0, 8.0), Geom3d.pt3 (1.0, 0.0, 9.0))
    in
      check ("segment inside unchanged",
        case Geom3d.clipSegmentFrustum vpPersp inside of
          SOME (a, b) => approxPt3 (1.0e~12, a, #1 inside) andalso approxPt3 (1.0e~12, b, #2 inside)
        | NONE => false);
      check ("segment crossing near from wc < 0 clipped to z = 4",
        case Geom3d.clipSegmentFrustum vpPersp crossNear of
          SOME (a, b) =>
            approxPt3 (1.0e~12, a, Geom3d.pt3 (0.0, 0.0, 4.0))
            andalso approxPt3 (1.0e~12, b, Geom3d.pt3 (0.0, 0.0, 0.0))
            andalso pointInNdc (1.0e~10, vpPersp, a)
            andalso pointInNdc (1.0e~10, vpPersp, b)
        | NONE => false);
      check ("segment starting at eye wc = 0 clipped cleanly to z = 4",
        case Geom3d.clipSegmentFrustum vpPersp crossEye of
          SOME (a, b) =>
            approxPt3 (1.0e~12, a, Geom3d.pt3 (0.0, 0.0, 4.0))
            andalso approxPt3 (1.0e~12, b, Geom3d.pt3 (0.0, 0.0, 0.0))
        | NONE => false);
      check ("segment crossing far clipped to z = -6",
        case Geom3d.clipSegmentFrustum vpPersp crossFar of
          SOME (a, b) =>
            approxPt3 (1.0e~12, a, Geom3d.pt3 (0.0, 0.0, 0.0))
            andalso approxPt3 (1.0e~12, b, Geom3d.pt3 (0.0, 0.0, ~6.0))
        | NONE => false);
      check ("segment crossing left & right clipped to x = +/-5",
        case Geom3d.clipSegmentFrustum vpPersp crossLeftRight of
          SOME (a, b) =>
            approxPt3 (1.0e~12, a, Geom3d.pt3 (~5.0, 0.0, 0.0))
            andalso approxPt3 (1.0e~12, b, Geom3d.pt3 (5.0, 0.0, 0.0))
        | NONE => false);
      check ("segment crossing bottom & top clipped to y = +/-5",
        case Geom3d.clipSegmentFrustum vpPersp crossBottomTop of
          SOME (a, b) =>
            approxPt3 (1.0e~12, a, Geom3d.pt3 (0.0, ~5.0, 0.0))
            andalso approxPt3 (1.0e~12, b, Geom3d.pt3 (0.0, 5.0, 0.0))
        | NONE => false);
      check ("segment outside near rejected", not (isSome (Geom3d.clipSegmentFrustum vpPersp outNear)));
      check ("segment outside far rejected", not (isSome (Geom3d.clipSegmentFrustum vpPersp outFar)));
      check ("segment outside left rejected", not (isSome (Geom3d.clipSegmentFrustum vpPersp outLeft)));
      check ("segment outside right rejected", not (isSome (Geom3d.clipSegmentFrustum vpPersp outRight)));
      check ("segment outside bottom rejected", not (isSome (Geom3d.clipSegmentFrustum vpPersp outBottom)));
      check ("segment outside top rejected", not (isSome (Geom3d.clipSegmentFrustum vpPersp outTop)));
      check ("segment fully behind eye rejected", not (isSome (Geom3d.clipSegmentFrustum vpPersp bothBehind)))
    end

  fun clipPolygonsAndTriangles () =
    let
      (* Triangle with 1 vertex behind eye (z = 7, wc = -2) and 2 vertices in front (z = 0, wc = 5). *)
      val triOneBehind = (
        Geom3d.pt3 (0.0, 0.0, 7.0),
        Geom3d.pt3 (~0.5, ~0.5, 0.0),
        Geom3d.pt3 (0.5, ~0.5, 0.0)
      )
      val polyOneBehind = Geom3d.clipPolygonFrustum vpPersp [#1 triOneBehind, #2 triOneBehind, #3 triOneBehind]
      val trisOneBehind = Geom3d.clipTriangleFrustum vpPersp triOneBehind
      val origNormalOne = Geom3d.normalize3 (polygonNormalArea [#1 triOneBehind, #2 triOneBehind, #3 triOneBehind])

      (* Triangle with 2 vertices behind eye (wc < 0) and 1 vertex inside (z = 0). *)
      val triTwoBehind = (
        Geom3d.pt3 (~0.5, 0.0, 7.0),
        Geom3d.pt3 (0.5, 0.0, 7.0),
        Geom3d.pt3 (0.0, 0.0, 0.0)
      )
      val polyTwoBehind = Geom3d.clipPolygonFrustum vpPersp [#1 triTwoBehind, #2 triTwoBehind, #3 triTwoBehind]
      val trisTwoBehind = Geom3d.clipTriangleFrustum vpPersp triTwoBehind

      (* Triangle with a vertex right at the eye (wc = 0). *)
      val triAtEye = (
        Geom3d.pt3 (0.0, 0.0, 5.0),
        Geom3d.pt3 (~1.0, 0.0, 0.0),
        Geom3d.pt3 (1.0, 0.0, 0.0)
      )
      val trisAtEye = Geom3d.clipTriangleFrustum vpPersp triAtEye

      (* Huge quad at z = 0 spanning [-20, 20]^2 -> clips to exact [-5, 5]^2 (area = 100). *)
      val hugeQuad = [
        Geom3d.pt3 (~20.0, ~20.0, 0.0),
        Geom3d.pt3 (20.0, ~20.0, 0.0),
        Geom3d.pt3 (20.0, 20.0, 0.0),
        Geom3d.pt3 (~20.0, 20.0, 0.0)
      ]
      val clippedQuad = Geom3d.clipPolygonFrustum vpPersp hugeQuad
      val clippedQuad2 = Geom3d.clipPolygonFrustum vpPersp clippedQuad

      (* Triangle with a vertex sitting right on the left frustum boundary x = -5 at z = 0. *)
      val boundaryTri = [
        Geom3d.pt3 (~5.0, 0.0, 0.0),
        Geom3d.pt3 (0.0, ~2.0, 0.0),
        Geom3d.pt3 (0.0, 2.0, 0.0)
      ]
      val clippedBoundary = Geom3d.clipPolygonFrustum vpPersp boundaryTri

      (* Polygon completely outside behind camera. *)
      val behindPoly = [
        Geom3d.pt3 (~1.0, ~1.0, 6.0),
        Geom3d.pt3 (1.0, ~1.0, 6.0),
        Geom3d.pt3 (0.0, 1.0, 8.0)
      ]

      (* Orthographic camera frustum [-2, 2] x [-2, 2] x [-5, 3] *)
      val vpOrtho = Geom3d.viewProjMatrix {
        eye = Geom3d.pt3 (0.0, 0.0, 5.0),
        target = Geom3d.origin3,
        up = Geom3d.unitY,
        projection = Geom3d.Orthographic {left = ~2.0, right = 2.0, bottom = ~2.0, top = 2.0, near = 2.0, far = 10.0}
      }
      (* Quad sitting directly on the orthographic near plane z = 3.0 *)
      val nearFaceQuad = [
        Geom3d.pt3 (~4.0, ~4.0, 3.0),
        Geom3d.pt3 (4.0, ~4.0, 3.0),
        Geom3d.pt3 (4.0, 4.0, 3.0),
        Geom3d.pt3 (~4.0, 4.0, 3.0)
      ]
      val clippedOrtho = Geom3d.clipPolygonFrustum vpOrtho nearFaceQuad
    in
      check ("1 vertex behind eye clips to quad (4 verts)", List.length polyOneBehind = 4);
      check ("1 vertex behind eye fan-triangulates to 2 triangles", List.length trisOneBehind = 2);
      check ("1 vertex behind eye all verts in NDC with wc > 0",
        List.all (fn p => pointInNdc (1.0e~10, vpPersp, p)) polyOneBehind);
      check ("1 vertex behind eye preserves winding normal",
        approxVec3 (1.0e~10, Geom3d.normalize3 (polygonNormalArea polyOneBehind), origNormalOne));
      check ("1 vertex behind eye fan triangles sum to clipped quad area",
        let
          val sumA = List.foldl (fn ((a, b, c), s) => s + polygonArea [a, b, c]) 0.0 trisOneBehind
        in
          approx (1.0e~10, sumA, polygonArea polyOneBehind)
        end);
      check ("2 vertices behind eye clips to triangle (3 verts)", List.length polyTwoBehind = 3);
      check ("2 vertices behind eye fan-triangulates to 1 triangle", List.length trisTwoBehind = 1);
      check ("2 vertices behind eye all verts in NDC",
        List.all (fn p => pointInNdc (1.0e~10, vpPersp, p)) polyTwoBehind);
      check ("vertex at eye (wc=0) clips cleanly without blowup",
        List.length trisAtEye >= 1
        andalso List.all (fn (a, b, c) =>
          pointInNdc (1.0e~10, vpPersp, a)
          andalso pointInNdc (1.0e~10, vpPersp, b)
          andalso pointInNdc (1.0e~10, vpPersp, c)) trisAtEye);
      check ("huge quad clips to exact 10x10 frustum slice (area 100)",
        List.length clippedQuad = 4
        andalso approx (1.0e~9, polygonArea clippedQuad, 100.0)
        andalso List.all (fn p => pointInNdc (1.0e~10, vpPersp, p)) clippedQuad);
      check ("clipPolygonFrustum idempotent",
        List.length clippedQuad2 = 4
        andalso approx (1.0e~9, polygonArea clippedQuad2, 100.0));
      check ("orthographic near-face quad survives and clips to 4x4 (area 16)",
        List.length clippedOrtho = 4
        andalso approx (1.0e~10, polygonArea clippedOrtho, 16.0)
        andalso List.all (fn p => pointInNdc (1.0e~10, vpOrtho, p)) clippedOrtho);
      check ("boundary vertex produces no duplicate vertices", List.length clippedBoundary = 3);
      check ("fully behind-camera polygon returns empty", null (Geom3d.clipPolygonFrustum vpPersp behindPoly));
      check ("degenerate < 3 vertices returns empty",
        null (Geom3d.clipPolygonFrustum vpPersp [Geom3d.origin3, Geom3d.pt3 (1.0, 0.0, 0.0)]))
    end

  fun planesAndSplitting () =
    let
      val a = Geom3d.pt3 (1.0, 0.0, 2.0)
      val b = Geom3d.pt3 (4.0, 0.0, 2.0)
      val c = Geom3d.pt3 (1.0, 3.0, 2.0)
      val plOpt = Geom3d.planeFromTriangle (a, b, c)
      val plX : Geom3d.plane3 = {normal = Geom3d.unitX, d = 0.0}
      val eps = 1.0e~7

      (* Square [-2, 2] x [0, 3] in XY plane, area = 12, normal = +Z *)
      val sq = [
        Geom3d.pt3 (~2.0, 0.0, 0.0),
        Geom3d.pt3 (2.0, 0.0, 0.0),
        Geom3d.pt3 (2.0, 3.0, 0.0),
        Geom3d.pt3 (~2.0, 3.0, 0.0)
      ]
      (* Triangle with one vertex ON the plane y = x *)
      val diagPlane : Geom3d.plane3 = {normal = Geom3d.normalize3 (Geom3d.vec3 (~1.0, 1.0, 0.0)), d = 0.0}
      val diagTri = [
        Geom3d.pt3 (0.0, 0.0, 0.0),
        Geom3d.pt3 (2.0, 0.0, 0.0),
        Geom3d.pt3 (0.0, 2.0, 0.0)
      ]
      (* Touching square strictly on front side except an edge on x = 0 *)
      val frontTouch = [
        Geom3d.pt3 (0.0, 0.0, 0.0),
        Geom3d.pt3 (2.0, 0.0, 0.0),
        Geom3d.pt3 (2.0, 2.0, 0.0),
        Geom3d.pt3 (0.0, 2.0, 0.0)
      ]
      val backPoly = [
        Geom3d.pt3 (~3.0, 0.0, 0.0),
        Geom3d.pt3 (~1.0, 0.0, 0.0),
        Geom3d.pt3 (~1.0, 2.0, 0.0)
      ]
      val coplanarPoly = [
        Geom3d.pt3 (0.5e~7, 0.0, 0.0),
        Geom3d.pt3 (~0.5e~7, 1.0, 0.0),
        Geom3d.pt3 (0.0, 1.0, 1.0)
      ]
    in
      check ("planeFromTriangle valid unit normal +Z, d = -2",
        case plOpt of
          SOME pl =>
            approxVec3 (1.0e~12, #normal pl, Geom3d.unitZ)
            andalso approx (1.0e~12, #d pl, ~2.0)
            andalso approx (1.0e~12, Geom3d.signedPlaneDist (pl, a), 0.0)
            andalso approx (1.0e~12, Geom3d.signedPlaneDist (pl, b), 0.0)
            andalso approx (1.0e~12, Geom3d.signedPlaneDist (pl, c), 0.0)
            andalso approx (1.0e~12, Geom3d.signedPlaneDist (pl, Geom3d.pt3 (0.0, 0.0, 5.0)), 3.0)
            andalso approx (1.0e~12, Geom3d.signedPlaneDist (pl, Geom3d.pt3 (0.0, 0.0, ~1.0)), ~3.0)
        | NONE => false);
      check ("planeFromTriangle collinear returns NONE",
        not (isSome (Geom3d.planeFromTriangle (Geom3d.origin3, Geom3d.pt3 (1.0, 1.0, 1.0), Geom3d.pt3 (3.0, 3.0, 3.0)))));
      check ("splitPolygonByPlane AllFront with touching edge",
        case Geom3d.splitPolygonByPlane (plX, eps) frontTouch of
          Geom3d.AllFront => true | _ => false);
      check ("splitPolygonByPlane AllBack",
        case Geom3d.splitPolygonByPlane (plX, eps) backPoly of
          Geom3d.AllBack => true | _ => false);
      check ("splitPolygonByPlane AllCoplanar within eps",
        case Geom3d.splitPolygonByPlane (plX, eps) coplanarPoly of
          Geom3d.AllCoplanar => true | _ => false);
      check ("splitPolygonByPlane straddling square preserves area & winding",
        case Geom3d.splitPolygonByPlane (plX, eps) sq of
          Geom3d.Split {front, back} =>
            List.length front = 4 andalso List.length back = 4
            andalso approx (1.0e~10, polygonArea front, 6.0)
            andalso approx (1.0e~10, polygonArea back, 6.0)
            andalso approxVec3 (1.0e~10, Geom3d.normalize3 (polygonNormalArea front), Geom3d.unitZ)
            andalso approxVec3 (1.0e~10, Geom3d.normalize3 (polygonNormalArea back), Geom3d.unitZ)
            andalso List.all (fn p => Geom3d.signedPlaneDist (plX, p) >= ~eps) front
            andalso List.all (fn p => Geom3d.signedPlaneDist (plX, p) <= eps) back
        | _ => false);
      check ("splitPolygonByPlane through-vertex diagonal split",
        case Geom3d.splitPolygonByPlane (diagPlane, eps) diagTri of
          Geom3d.Split {front, back} =>
            List.length front = 3 andalso List.length back = 3
            andalso approx (1.0e~10, polygonArea front + polygonArea back, polygonArea diagTri)
            andalso approxVec3 (1.0e~10, Geom3d.normalize3 (polygonNormalArea front), Geom3d.unitZ)
            andalso approxVec3 (1.0e~10, Geom3d.normalize3 (polygonNormalArea back), Geom3d.unitZ)
        | _ => false)
    end

  fun splitSegments () =
    let
      val plX : Geom3d.plane3 = {normal = Geom3d.unitX, d = 0.0}
      val eps = 1.0e~7
      val sFB = Geom3d.splitSegmentByPlane (plX, eps) (Geom3d.pt3 (3.0, 1.0, 0.0), Geom3d.pt3 (~1.0, 5.0, 0.0))
      val sBF = Geom3d.splitSegmentByPlane (plX, eps) (Geom3d.pt3 (~1.0, 5.0, 0.0), Geom3d.pt3 (3.0, 1.0, 0.0))
      val sFF = Geom3d.splitSegmentByPlane (plX, eps) (Geom3d.pt3 (1.0, 0.0, 0.0), Geom3d.pt3 (4.0, 0.0, 0.0))
      val sBB = Geom3d.splitSegmentByPlane (plX, eps) (Geom3d.pt3 (~4.0, 0.0, 0.0), Geom3d.pt3 (~1.0, 0.0, 0.0))
      val sFOn = Geom3d.splitSegmentByPlane (plX, eps) (Geom3d.pt3 (2.0, 0.0, 0.0), Geom3d.pt3 (0.0, 1.0, 0.0))
      val sBOn = Geom3d.splitSegmentByPlane (plX, eps) (Geom3d.pt3 (~2.0, 0.0, 0.0), Geom3d.pt3 (0.0, 1.0, 0.0))
      val sOnOn = Geom3d.splitSegmentByPlane (plX, eps) (Geom3d.pt3 (0.0, 0.0, 0.0), Geom3d.pt3 (0.0, 3.0, 0.0))
    in
      check ("splitSegment Front->Back",
        case (#front sFB, #back sFB) of
          (SOME (f0, f1), SOME (b0, b1)) =>
            approxPt3 (1.0e~12, f0, Geom3d.pt3 (3.0, 1.0, 0.0))
            andalso approxPt3 (1.0e~12, f1, Geom3d.pt3 (0.0, 4.0, 0.0))
            andalso approxPt3 (1.0e~12, b0, Geom3d.pt3 (0.0, 4.0, 0.0))
            andalso approxPt3 (1.0e~12, b1, Geom3d.pt3 (~1.0, 5.0, 0.0))
        | _ => false);
      check ("splitSegment Back->Front",
        case (#front sBF, #back sBF) of
          (SOME (f0, f1), SOME (b0, b1)) =>
            approxPt3 (1.0e~12, b0, Geom3d.pt3 (~1.0, 5.0, 0.0))
            andalso approxPt3 (1.0e~12, b1, Geom3d.pt3 (0.0, 4.0, 0.0))
            andalso approxPt3 (1.0e~12, f0, Geom3d.pt3 (0.0, 4.0, 0.0))
            andalso approxPt3 (1.0e~12, f1, Geom3d.pt3 (3.0, 1.0, 0.0))
        | _ => false);
      check ("splitSegment Front->Front", isSome (#front sFF) andalso not (isSome (#back sFF)));
      check ("splitSegment Back->Back", not (isSome (#front sBB)) andalso isSome (#back sBB));
      check ("splitSegment Front->On", isSome (#front sFOn) andalso not (isSome (#back sFOn)));
      check ("splitSegment Back->On", not (isSome (#front sBOn)) andalso isSome (#back sBOn));
      check ("splitSegment On->On goes to front only", isSome (#front sOnOn) andalso not (isSome (#back sOnOn)))
    end

  fun auditRegressions () =
    let
      val plX : Geom3d.plane3 = {normal = Geom3d.unitX, d = 0.0}
      val eps = 1.0e~7

      val hugeTriPl =
        Geom3d.planeFromTriangle (
          Geom3d.origin3,
          Geom3d.pt3 (1.0e200, 0.0, 0.0),
          Geom3d.pt3 (0.0, 1.0e200, 0.0))
      val hugeCollinear1 =
        Geom3d.planeFromTriangle (
          Geom3d.origin3,
          Geom3d.pt3 (1.0e10, 2.0e10, 3.0e10),
          Geom3d.pt3 (3.0e10, 6.0e10, 9.0e10))
      val hugeCollinear2 =
        Geom3d.planeFromTriangle (
          Geom3d.pt3 (1.0e5, ~2.0e5, 3.0e5),
          Geom3d.pt3 (1.0e5 + 1.0e10, ~2.0e5 + 2.0e10, 3.0e5 + 3.0e10),
          Geom3d.pt3 (1.0e5 + 3.0e10, ~2.0e5 + 6.0e10, 3.0e5 + 9.0e10))

      val hugeSeg =
        Geom3d.splitSegmentByPlane (plX, eps)
          (Geom3d.pt3 (~1.0e308, 2.0, 0.0), Geom3d.pt3 (1.0e308, 6.0, 0.0))

      val hugeQuad = [
        Geom3d.pt3 (~1.0e308, 0.0, 0.0),
        Geom3d.pt3 (1.0e308, 0.0, 0.0),
        Geom3d.pt3 (1.0e308, 10.0, 0.0),
        Geom3d.pt3 (~1.0e308, 10.0, 0.0)
      ]
      val hugeSplit = Geom3d.splitPolygonByPlane (plX, eps) hugeQuad

      fun isFinitePt ({x, y, z} : Geom3d.point3) =
        Real.isFinite x andalso Real.isFinite y andalso Real.isFinite z
    in
      check ("planeFromTriangle huge scale 1e200 returns unit +Z plane",
        case hugeTriPl of
          SOME pl => approxVec3 (1.0e~12, #normal pl, Geom3d.unitZ) andalso approx (1.0e~12, #d pl, 0.0)
        | NONE => false);
      check ("planeFromTriangle huge collinear triangles return NONE",
        not (isSome hugeCollinear1) andalso not (isSome hugeCollinear2));
      check ("splitSegmentByPlane avoids sA - sB overflow on +/-1e308",
        case (#front hugeSeg, #back hugeSeg) of
          (SOME (f0, f1), SOME (b0, b1)) =>
            approxPt3 (1.0e~12, f0, Geom3d.pt3 (0.0, 4.0, 0.0))
            andalso approxPt3 (1.0e~12, b1, Geom3d.pt3 (0.0, 4.0, 0.0))
            andalso isFinitePt f1 andalso isFinitePt b0
        | _ => false);
      check ("splitPolygonByPlane avoids sA - sB overflow on +/-1e308 quad",
        case hugeSplit of
          Geom3d.Split {front, back} =>
            List.length front = 4 andalso List.length back = 4
            andalso List.all isFinitePt front
            andalso List.all isFinitePt back
            andalso List.all (fn p => #x p >= ~eps) front
            andalso List.all (fn p => #x p <= eps) back
        | _ => false)
    end

  val tests =
    Test.describe "geom3d/frustum_plane"
      [Test.it "clip-segments-all-six-faces" clipSegmentsAllSixFaces,
       Test.it "clip-polygons-and-triangles" clipPolygonsAndTriangles,
       Test.it "planes-and-splitting" planesAndSplitting,
       Test.it "split-segments" splitSegments,
       Test.it "audit-regressions" auditRegressions]
end

structure Geom3dFrustumPlaneTestsMain =
  Main (struct val name = "geom3d/frustum_plane" val tests = Geom3dFrustumPlaneTests.tests end)
val () = Geom3dFrustumPlaneTestsMain.main ()
