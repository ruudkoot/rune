(* libraries: test/unit test/property random geom2d *)
(* Black-box unit and QuickCheck property tests for M1 Geom3d additions:
   - adaptive-exact orient3d & insphere (coplanar/cospherical, permutations,
     catastrophic cancellation, non-finite inputs)
   - fromCols4, toCols4, transpose4, det4, mat4Compose, mat4Decompose,
     normalMatrix4, quatFromMat4
   - boxSurfaceArea3, boxVolume3, triangleNormal3, triangleArea3, barycentric3,
     rayBox3, watertight Woop rayTriangle3, Ericson closestPointTriangle3 *)
structure Geom3dMeshQueriesTests =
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

  fun approxHom4 (eps, (x1, y1, z1, w1), (x2, y2, z2, w2)) =
    approx (eps, x1, x2) andalso approx (eps, y1, y2)
    andalso approx (eps, z1, z2) andalso approx (eps, w1, w2)

  fun approxMat4 (eps, m1 : Geom3d.mat4, m2 : Geom3d.mat4) =
    let
      val c1 = Geom3d.toCols4 m1
      val c2 = Geom3d.toCols4 m2
    in
      Vector.length c1 = 16 andalso Vector.length c2 = 16
      andalso List.all (fn i => approx (eps, Vector.sub (c1, i), Vector.sub (c2, i)))
                (List.tabulate (16, fn i => i))
    end

  fun approxMat4Pts (eps, m1 : Geom3d.mat4, m2 : Geom3d.mat4) =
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
    Gen.map2 (fn (neg, mag) => if neg then ~mag else mag) (Gen.bool, genReal (0.25, 4.0))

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

  fun signR x =
    if Real.== (x, 0.0) then 0
    else if x > 0.0 then 1
    else ~1

  (* ---- 1. orient3d unit tests ---- *)

  fun orient3dTests () =
    let
      val nanV = 0.0 / 0.0
      val infV = 1.0 / 0.0
      val ninfV = ~1.0 / 0.0

      val a = Geom3d.pt3 (0.0, 0.0, 0.0)
      val b = Geom3d.pt3 (1.0, 0.0, 0.0)
      val c = Geom3d.pt3 (0.0, 1.0, 0.0)
      val dBelow = Geom3d.pt3 (0.0, 0.0, ~1.0)
      val dAbove = Geom3d.pt3 (0.0, 0.0, 1.0)
      val dCoplanar = Geom3d.pt3 (3.5, ~2.25, 0.0)

      (* Arbitrary tilted coplanar points with exact dyadic coordinates *)
      val tp0 = Geom3d.pt3 (1.25, 2.5, 3.75)
      val tp1 = Geom3d.pt3 (3.25, 1.5, 6.75)
      val tp2 = Geom3d.pt3 (0.25, 5.5, 2.75)
      val tp3 = Geom3d.pt3 (2.25, 4.5, 5.75) (* tp1 + tp2 - tp0 *)

      (* Permutations of canonical tetrahedron *)
      val oBase = Geom3d.orient3d (a, b, c, dBelow)
      val oEven1 = Geom3d.orient3d (b, c, a, dBelow)
      val oEven2 = Geom3d.orient3d (b, a, dBelow, c)
      val oEven3 = Geom3d.orient3d (dBelow, c, b, a)
      val oOdd1 = Geom3d.orient3d (b, a, c, dBelow)
      val oOdd2 = Geom3d.orient3d (a, c, b, dBelow)
      val oOdd3 = Geom3d.orient3d (a, b, dBelow, c)

      (* Catastrophic cancellation: naive float64 loses precision *)
      val shift = 1.0e5
      val ca = Geom3d.pt3 (shift, shift, shift)
      val cb = Geom3d.pt3 (shift + 1.0, shift + 1.0, shift)
      val cc = Geom3d.pt3 (shift + 2.0, shift + 2.0 + 1.0e~10, shift)
      val cdPos = Geom3d.pt3 (shift, shift, shift - 1.0)
      val cdNeg = Geom3d.pt3 (shift, shift, shift + 1.0)
      val cdZero = Geom3d.pt3 (shift + 3.0, shift + 3.0 + 1.5e~10, shift)

      (* Ultra-tiny perturbations around 1e-16 and 1e-40 *)
      val tinyA = Geom3d.origin3
      val tinyB = Geom3d.pt3 (1.0e~16, 1.0e~16, 0.0)
      val tinyC = Geom3d.pt3 (1.0, 1.0 + 1.0e~15, 0.0)
      val tinyDPos = Geom3d.pt3 (0.0, 0.0, ~1.0e~10) (* det = +1e-41 *)
      val tinyDNeg = Geom3d.pt3 (0.0, 0.0, 1.0e~10)  (* det = -1e-41 *)
      val tiny40DPos = Geom3d.pt3 (0.5, 0.5, ~1.0e~40)
      val tiny40DNeg = Geom3d.pt3 (0.5, 0.5, 1.0e~40)
      val tiny16DPos = Geom3d.pt3 (0.5, 0.5, ~1.0e~16)
      val tiny16DNeg = Geom3d.pt3 (0.5, 0.5, 1.0e~16)
    in
      check ("orient3d canonical below > 0", oBase > 0.0);
      check ("orient3d canonical above < 0", Geom3d.orient3d (a, b, c, dAbove) < 0.0);
      check ("orient3d coplanar XY = 0.0", Real.== (Geom3d.orient3d (a, b, c, dCoplanar), 0.0));
      check ("orient3d tilted coplanar = 0.0", Real.== (Geom3d.orient3d (tp0, tp1, tp2, tp3), 0.0));
      check ("orient3d duplicate points = 0.0", Real.== (Geom3d.orient3d (a, b, c, b), 0.0));
      check ("orient3d even permutations preserve sign & magnitude",
        Real.== (oEven1, oBase) andalso Real.== (oEven2, oBase) andalso Real.== (oEven3, oBase));
      check ("orient3d odd permutations negate",
        Real.== (oOdd1, ~oBase) andalso Real.== (oOdd2, ~oBase) andalso Real.== (oOdd3, ~oBase));
      check ("orient3d large shift cancellation positive/negative/exact zero",
        Geom3d.orient3d (ca, cb, cc, cdPos) > 0.0
        andalso Geom3d.orient3d (ca, cb, cc, cdNeg) < 0.0
        andalso Real.== (Geom3d.orient3d (ca, cb, cc, cdZero), 0.0));
      check ("orient3d 1e-16 perturbation exact sign",
        Geom3d.orient3d (a, b, c, tiny16DPos) > 0.0
        andalso Geom3d.orient3d (a, b, c, tiny16DNeg) < 0.0);
      check ("orient3d 1e-40 perturbation exact sign",
        Geom3d.orient3d (a, b, c, tiny40DPos) > 0.0
        andalso Geom3d.orient3d (a, b, c, tiny40DNeg) < 0.0);
      check ("orient3d 1e-41 combined cancellation exact sign & antisymmetry",
        Geom3d.orient3d (tinyA, tinyB, tinyC, tinyDPos) > 0.0
        andalso Geom3d.orient3d (tinyA, tinyB, tinyC, tinyDNeg) < 0.0
        andalso Geom3d.orient3d (tinyB, tinyA, tinyC, tinyDPos) < 0.0);
      check ("orient3d non-finite NaN/Inf/-Inf returns 0.0",
        Real.== (Geom3d.orient3d (Geom3d.pt3 (nanV, 0.0, 0.0), b, c, dBelow), 0.0)
        andalso Real.== (Geom3d.orient3d (a, Geom3d.pt3 (0.0, infV, 0.0), c, dBelow), 0.0)
        andalso Real.== (Geom3d.orient3d (a, b, c, Geom3d.pt3 (0.0, 0.0, ninfV)), 0.0))
    end

  (* ---- 2. insphere unit tests ---- *)

  fun insphereTests () =
    let
      val nanV = 0.0 / 0.0
      val infV = 1.0 / 0.0

      (* Unit cube vertices: all 8 lie on sphere centered at (0.5, 0.5, 0.5) *)
      val c000 = Geom3d.pt3 (0.0, 0.0, 0.0)
      val c100 = Geom3d.pt3 (1.0, 0.0, 0.0)
      val c010 = Geom3d.pt3 (0.0, 1.0, 0.0)
      val c001 = Geom3d.pt3 (0.0, 0.0, 1.0)
      val c111 = Geom3d.pt3 (1.0, 1.0, 1.0)
      val c110 = Geom3d.pt3 (1.0, 1.0, 0.0)
      val c101 = Geom3d.pt3 (1.0, 0.0, 1.0)
      val c011 = Geom3d.pt3 (0.0, 1.0, 1.0)

      (* Unit octahedron vertices: all 6 lie on unit sphere at origin *)
      val oxp = Geom3d.pt3 (1.0, 0.0, 0.0)
      val oxn = Geom3d.pt3 (~1.0, 0.0, 0.0)
      val oyp = Geom3d.pt3 (0.0, 1.0, 0.0)
      val oyn = Geom3d.pt3 (0.0, ~1.0, 0.0)
      val ozp = Geom3d.pt3 (0.0, 0.0, 1.0)
      val ozn = Geom3d.pt3 (0.0, 0.0, ~1.0)

      (* Positively oriented tetrahedron on unit sphere: orient3d(oxp, oyp, oxn, ozn) > 0 *)
      val posOrient = Geom3d.orient3d (oxp, oyp, oxn, ozn)
      val negOrient = Geom3d.orient3d (oyp, oxp, oxn, ozn)

      (* Inside and outside points relative to unit sphere *)
      val insidePt = Geom3d.pt3 (0.0, 0.0, 0.5)
      val outsidePt = Geom3d.pt3 (0.0, 0.0, 1.5)
      val nearIn15 = Geom3d.pt3 (0.0, 0.0, 1.0 - 1.0e~15)
      val nearOut15 = Geom3d.pt3 (0.0, 0.0, 1.0 + 1.0e~15)

      (* 1e-40+ perturbation test on scaled octahedron (s = 1e-8 -> s^4 * 1e-16 = 1e-48) *)
      val s = 1.0e~8
      val sa = Geom3d.pt3 (s, 0.0, 0.0)
      val sb = Geom3d.pt3 (0.0, s, 0.0)
      val sc = Geom3d.pt3 (~s, 0.0, 0.0)
      val sd = Geom3d.pt3 (0.0, 0.0, ~s)
      val seZero = Geom3d.pt3 (0.0, 0.0, s)
      val seIn = Geom3d.pt3 (0.0, 0.0, s - 1.0e~16)
      val seOut = Geom3d.pt3 (0.0, 0.0, s + 1.0e~16)

      val sBase = Geom3d.insphere (oxp, oyp, oxn, ozn, insidePt)
      val sEven = Geom3d.insphere (oyp, oxn, oxp, ozn, insidePt)
      val sOdd = Geom3d.insphere (oyp, oxp, oxn, ozn, insidePt)
      val sOddE = Geom3d.insphere (oxp, oyp, oxn, insidePt, ozn)
    in
      check ("insphere unit cube corners exact 0.0",
        Real.== (Geom3d.insphere (c000, c100, c010, c001, c111), 0.0)
        andalso Real.== (Geom3d.insphere (c000, c100, c010, c001, c110), 0.0)
        andalso Real.== (Geom3d.insphere (c000, c100, c010, c001, c101), 0.0)
        andalso Real.== (Geom3d.insphere (c000, c100, c010, c001, c011), 0.0));
      check ("insphere unit octahedron exact 0.0",
        Real.== (Geom3d.insphere (oxp, oyp, oxn, ozn, ozp), 0.0)
        andalso Real.== (Geom3d.insphere (oxp, oyp, oxn, ozn, oyn), 0.0));
      check ("insphere orient3d > 0: positive inside, negative outside",
        posOrient > 0.0
        andalso sBase > 0.0
        andalso Geom3d.insphere (oxp, oyp, oxn, ozn, outsidePt) < 0.0);
      check ("insphere orient3d < 0: flips sign",
        negOrient < 0.0
        andalso Geom3d.insphere (oyp, oxp, oxn, ozn, insidePt) < 0.0
        andalso Geom3d.insphere (oyp, oxp, oxn, ozn, outsidePt) > 0.0);
      check ("insphere 1e-15 perturbation exactness",
        Geom3d.insphere (oxp, oyp, oxn, ozn, nearIn15) > 0.0
        andalso Geom3d.insphere (oxp, oyp, oxn, ozn, nearOut15) < 0.0);
      check ("insphere scaled ~1e-48 perturbation exactness",
        Geom3d.orient3d (sa, sb, sc, sd) > 0.0
        andalso Real.== (Geom3d.insphere (sa, sb, sc, sd, seZero), 0.0)
        andalso Geom3d.insphere (sa, sb, sc, sd, seIn) > 0.0
        andalso Geom3d.insphere (sa, sb, sc, sd, seOut) < 0.0);
      check ("insphere even permutation invariance & odd permutation antisymmetry",
        signR sEven = signR sBase andalso approx (1.0e~12, sEven, sBase)
        andalso signR sOdd = ~(signR sBase) andalso approx (1.0e~12, sOdd, ~sBase)
        andalso signR sOddE = ~(signR sBase) andalso approx (1.0e~12, sOddE, ~sBase));
      check ("insphere non-finite returns 0.0",
        Real.== (Geom3d.insphere (Geom3d.pt3 (nanV, 0.0, 0.0), oyp, oxn, ozn, insidePt), 0.0)
        andalso Real.== (Geom3d.insphere (oxp, oyp, oxn, ozn, Geom3d.pt3 (0.0, infV, 0.0)), 0.0))
    end

  (* ---- 3. Matrix4 & quaternion extensions tests ---- *)

  fun mat4ExtensionsTests () =
    let
      val cols = Vector.fromList [
        1.0, 2.0, 3.0, 0.0,
        4.0, 5.0, 6.0, 0.0,
        7.0, 8.0, 9.0, 0.0,
        10.0, 11.0, 12.0, 1.0
      ]
      val m = Geom3d.fromCols4 cols
      val colsBack = Geom3d.toCols4 m
      val colsOk =
        Vector.length colsBack = 16
        andalso List.all (fn i => Real.== (Vector.sub (cols, i), Vector.sub (colsBack, i)))
                  (List.tabulate (16, fn i => i))

      val badLen15 = (ignore (Geom3d.fromCols4 (Vector.tabulate (15, Real.fromInt))); false)
                     handle Domain => true
      val badLen17 = (ignore (Geom3d.fromCols4 (Vector.tabulate (17, Real.fromInt))); false)
                     handle Domain => true
      val badLen0 = (ignore (Geom3d.fromCols4 (Vector.fromList [])); false)
                    handle Domain => true

      val mt = Geom3d.transpose4 m
      val mtCols = Geom3d.toCols4 mt
      val expMtCols = Vector.fromList [
        1.0, 4.0, 7.0, 10.0,
        2.0, 5.0, 8.0, 11.0,
        3.0, 6.0, 9.0, 12.0,
        0.0, 0.0, 0.0, 1.0
      ]
      val mtOk =
        List.all (fn i => Real.== (Vector.sub (mtCols, i), Vector.sub (expMtCols, i)))
          (List.tabulate (16, fn i => i))

      (* Invertible TRS + reflection matrices *)
      val q = Geom3d.quatFromAxisAngle (Geom3d.normalize3 (Geom3d.vec3 (1.0, 2.0, ~1.5)), 1.23)
      val trsPos = Geom3d.mat4Compose {
        translation = Geom3d.vec3 (3.5, ~7.25, 11.0),
        rotation = {w = 2.0 * #w q, x = 2.0 * #x q, y = 2.0 * #y q, z = 2.0 * #z q}, (* unnormalized input *)
        scale = Geom3d.vec3 (2.0, 0.5, 4.0)
      }
      val trsReflX = Geom3d.mat4Compose {
        translation = Geom3d.vec3 (~1.0, 2.0, 3.0),
        rotation = q,
        scale = Geom3d.vec3 (~2.0, 3.0, 1.5)
      }
      val trsReflY = Geom3d.mat4Compose {
        translation = Geom3d.vec3 (4.0, ~5.0, 6.0),
        rotation = q,
        scale = Geom3d.vec3 (2.0, ~3.0, 1.5)
      }
      val trsRefl3 = Geom3d.mat4Compose {
        translation = Geom3d.vec3 (0.0, 1.0, ~2.0),
        rotation = q,
        scale = Geom3d.vec3 (~1.5, ~2.5, ~3.5)
      }

      fun checkDecompRoundtrip (label, mat) =
        case Geom3d.mat4Decompose mat of
          NONE => check (label ^ " decompose SOME", false)
        | SOME d =>
            let val rebuilt = Geom3d.mat4Compose d
            in check (label ^ " compose(decompose m) == m", approxMat4 (1.0e~12, rebuilt, mat)) end

      (* Singular and projective rejections *)
      val singularScale = Geom3d.scale4 (2.0, 0.0, 3.0)
      val tinyScale = Geom3d.scale4 (1.0e~13, 1.0, 1.0)
      val projPersp = Geom3d.projMatrix {
        eye = Geom3d.pt3 (0.0, 0.0, 5.0),
        target = Geom3d.origin3,
        up = Geom3d.unitY,
        projection = Geom3d.Perspective {fovYRad = Math.pi / 3.0, aspect = 1.0, near = 1.0, far = 10.0}
      }
      val projRow = Geom3d.fromCols4 (Vector.fromList [
        1.0, 0.0, 0.0, 0.1,
        0.0, 1.0, 0.0, 0.0,
        0.0, 0.0, 1.0, 0.0,
        0.0, 0.0, 0.0, 1.0
      ])
      val projW2 = Geom3d.fromCols4 (Vector.fromList [
        1.0, 0.0, 0.0, 0.0,
        0.0, 1.0, 0.0, 0.0,
        0.0, 0.0, 1.0, 0.0,
        0.0, 0.0, 0.0, 2.0
      ])
      val nanMat = Geom3d.translate4 (0.0 / 0.0, 0.0, 0.0)

      (* normalMatrix4: (M3^T)^-1 * M3^T = I *)
      val shearTrs = Geom3d.mul4 (trsPos, Geom3d.rotateY4 0.4)
      val normMatOk =
        case Geom3d.normalMatrix4 shearTrs of
          NONE => false
        | SOME nm =>
            let
              (* Strip translation from shearTrs before transposing *)
              val c = Geom3d.toCols4 shearTrs
              val m3 = Geom3d.fromCols4 (Vector.fromList [
                Vector.sub (c, 0), Vector.sub (c, 1), Vector.sub (c, 2), 0.0,
                Vector.sub (c, 4), Vector.sub (c, 5), Vector.sub (c, 6), 0.0,
                Vector.sub (c, 8), Vector.sub (c, 9), Vector.sub (c, 10), 0.0,
                0.0, 0.0, 0.0, 1.0
              ])
              val prod = Geom3d.mul4 (nm, Geom3d.transpose4 m3)
            in
              approxMat4 (1.0e~12, prod, Geom3d.identity4)
            end

      (* quatFromMat4 across all 4 Shepperd trace/diagonal branches *)
      val rTrace = Geom3d.identity4
      val rDiagX = Geom3d.rotateX4 Math.pi
      val rDiagY = Geom3d.rotateY4 Math.pi
      val rDiagZ = Geom3d.rotateZ4 Math.pi
      fun checkQuatMat (label, rm) =
        let
          val qr = Geom3d.quatFromMat4 rm
          val n2 = #w qr * #w qr + #x qr * #x qr + #y qr * #y qr + #z qr * #z qr
        in
          check (label ^ " unit norm", approx (1.0e~12, n2, 1.0));
          check (label ^ " quatToMat4 equivalence",
            approxMat4Pts (1.0e~12, Geom3d.quatToMat4 qr, rm))
        end
    in
      check ("fromCols4/toCols4 round-trip", colsOk);
      check ("fromCols4 raises Domain on length 0, 15, 17", badLen0 andalso badLen15 andalso badLen17);
      check ("transpose4 entry mapping", mtOk);
      check ("transpose4 involution", approxMat4 (0.0, Geom3d.transpose4 mt, m));
      check ("det4 identity=1, scale=24, singular=0",
        approx (1.0e~12, Geom3d.det4 Geom3d.identity4, 1.0)
        andalso approx (1.0e~12, Geom3d.det4 (Geom3d.scale4 (2.0, 3.0, 4.0)), 24.0)
        andalso approx (1.0e~12, Geom3d.det4 m, 0.0)
        andalso approx (1.0e~12, Geom3d.det4 trsPos, 4.0)
        andalso approx (1.0e~12, Geom3d.det4 trsReflX, ~9.0)
        andalso approx (1.0e~12, Geom3d.det4 (Geom3d.transpose4 trsPos), Geom3d.det4 trsPos));
      checkDecompRoundtrip ("trsPos", trsPos);
      checkDecompRoundtrip ("trsReflX", trsReflX);
      checkDecompRoundtrip ("trsReflY", trsReflY);
      checkDecompRoundtrip ("trsRefl3", trsRefl3);
      check ("mat4Decompose rejects singular / projective / non-finite",
        not (isSome (Geom3d.mat4Decompose singularScale))
        andalso not (isSome (Geom3d.mat4Decompose tinyScale))
        andalso not (isSome (Geom3d.mat4Decompose projPersp))
        andalso not (isSome (Geom3d.mat4Decompose projRow))
        andalso not (isSome (Geom3d.mat4Decompose projW2))
        andalso not (isSome (Geom3d.mat4Decompose nanMat)));
      check ("normalMatrix4 (M3^T)^-1 * M3^T = I", normMatOk);
      check ("normalMatrix4 rejects singular & non-finite",
        not (isSome (Geom3d.normalMatrix4 singularScale))
        andalso not (isSome (Geom3d.normalMatrix4 m))
        andalso not (isSome (Geom3d.normalMatrix4 nanMat)));
      checkQuatMat ("trace>0", rTrace);
      checkQuatMat ("r00 max", rDiagX);
      checkQuatMat ("r11 max", rDiagY);
      checkQuatMat ("r22 max", rDiagZ);
      checkQuatMat ("arbitrary", Geom3d.quatToMat4 q)
    end

  (* ---- 4. Primitive geometry & ray/closest-point tests ---- *)

  fun boxAndTrianglePrimitivesTests () =
    let
      val b = {minX = 1.0, minY = 2.0, minZ = 3.0, maxX = 4.0, maxY = 6.0, maxZ = 8.0}
      val flatB = {minX = 0.0, minY = 0.0, minZ = 2.0, maxX = 3.0, maxY = 4.0, maxZ = 2.0}
      val invX = {minX = 5.0, minY = 0.0, minZ = 0.0, maxX = 2.0, maxY = 1.0, maxZ = 1.0}
      val invAll = {minX = 5.0, minY = 3.0, minZ = 4.0, maxX = 2.0, maxY = 1.0, maxZ = 1.0}

      val a = Geom3d.pt3 (0.0, 0.0, 0.0)
      val bPt = Geom3d.pt3 (3.0, 0.0, 0.0)
      val c = Geom3d.pt3 (0.0, 4.0, 0.0)
      val n = Geom3d.triangleNormal3 (a, bPt, c)
      val nFlip = Geom3d.triangleNormal3 (a, c, bPt)

      val baryA = Geom3d.barycentric3 ((a, bPt, c), a)
      val baryB = Geom3d.barycentric3 ((a, bPt, c), bPt)
      val baryC = Geom3d.barycentric3 ((a, bPt, c), c)
      val baryMid = Geom3d.barycentric3 ((a, bPt, c), Geom3d.pt3 (1.0, 4.0 / 3.0, 0.0))
      val baryOut = Geom3d.barycentric3 ((a, bPt, c), Geom3d.pt3 (3.0, 4.0, 0.0))
      fun approxBary ((u, v, w), (eu, ev, ew)) =
        approx (1.0e~12, u, eu) andalso approx (1.0e~12, v, ev) andalso approx (1.0e~12, w, ew)
    in
      check ("boxSurfaceArea3 standard", approx (1.0e~12, Geom3d.boxSurfaceArea3 b, 94.0));
      check ("boxVolume3 standard", approx (1.0e~12, Geom3d.boxVolume3 b, 60.0));
      check ("boxSurfaceArea3/Volume3 flat box",
        approx (1.0e~12, Geom3d.boxSurfaceArea3 flatB, 24.0)
        andalso approx (1.0e~12, Geom3d.boxVolume3 flatB, 0.0));
      check ("boxSurfaceArea3/Volume3 inverted box clamped",
        approx (1.0e~12, Geom3d.boxSurfaceArea3 invX, 2.0)
        andalso approx (0.0, Geom3d.boxVolume3 invX, 0.0)
        andalso approx (0.0, Geom3d.boxSurfaceArea3 invAll, 0.0)
        andalso approx (0.0, Geom3d.boxVolume3 invAll, 0.0));
      check ("triangleNormal3 right-handed unnormalized",
        approxVec3 (1.0e~12, n, Geom3d.vec3 (0.0, 0.0, 12.0))
        andalso approxVec3 (1.0e~12, nFlip, Geom3d.vec3 (0.0, 0.0, ~12.0)));
      check ("triangleArea3 3-4-5 right triangle = 6",
        approx (1.0e~12, Geom3d.triangleArea3 (a, bPt, c), 6.0));
      check ("triangleArea3 degenerate collinear = 0",
        approx (0.0, Geom3d.triangleArea3 (a, bPt, Geom3d.pt3 (6.0, 0.0, 0.0)), 0.0));
      check ("barycentric3 vertices",
        approxBary (baryA, (1.0, 0.0, 0.0))
        andalso approxBary (baryB, (0.0, 1.0, 0.0))
        andalso approxBary (baryC, (0.0, 0.0, 1.0)));
      check ("barycentric3 centroid = (1/3, 1/3, 1/3)",
        approxBary (baryMid, (1.0 / 3.0, 1.0 / 3.0, 1.0 / 3.0)));
      check ("barycentric3 outside sums to 1",
        approx (1.0e~12, #1 baryOut + #2 baryOut + #3 baryOut, 1.0)
        andalso approxBary (baryOut, (~1.0, 1.0, 1.0)))
    end

  fun rayBoxAndRayTriangleTests () =
    let
      val box = {minX = 1.0, minY = 2.0, minZ = 3.0, maxX = 3.0, maxY = 4.0, maxZ = 5.0}
      val hitBox = Geom3d.rayBox3 ({origin = Geom3d.pt3 (0.0, 3.0, 4.0), dir = Geom3d.unitX}, box, (0.0, 100.0))
      val clipBox = Geom3d.rayBox3 ({origin = Geom3d.pt3 (2.0, 3.0, 4.0), dir = Geom3d.unitX}, box, (0.5, 10.0))
      val missBox = Geom3d.rayBox3 ({origin = Geom3d.pt3 (0.0, 5.0, 4.0), dir = Geom3d.unitX}, box, (0.0, 100.0))
      val parInBox = Geom3d.rayBox3 ({origin = Geom3d.pt3 (2.0, 3.0, 0.0), dir = Geom3d.unitZ}, box, (0.0, 100.0))
      val parOutBox = Geom3d.rayBox3 ({origin = Geom3d.pt3 (4.0, 3.0, 0.0), dir = Geom3d.unitZ}, box, (0.0, 100.0))

      val v0 = Geom3d.pt3 (0.0, 0.0, 0.0)
      val v1 = Geom3d.pt3 (2.0, 0.0, 0.0)
      val v2 = Geom3d.pt3 (0.0, 2.0, 0.0)
      val frontRay : Geom3d.ray3 = {origin = Geom3d.pt3 (0.5, 0.5, 3.0), dir = Geom3d.vec3 (0.0, 0.0, ~1.0)}
      val backRay : Geom3d.ray3 = {origin = Geom3d.pt3 (0.5, 0.5, ~3.0), dir = Geom3d.vec3 (0.0, 0.0, 1.0)}
      val missRay : Geom3d.ray3 = {origin = Geom3d.pt3 (1.5, 1.5, 3.0), dir = Geom3d.vec3 (0.0, 0.0, ~1.0)}

      val hFront = Geom3d.rayTriangle3 {
        ray = frontRay, v0 = v0, v1 = v1, v2 = v2, tMin = 0.0, tMax = 10.0, cullBackface = true
      }
      val hBackCulled = Geom3d.rayTriangle3 {
        ray = backRay, v0 = v0, v1 = v1, v2 = v2, tMin = 0.0, tMax = 10.0, cullBackface = true
      }
      val hBackUnculled = Geom3d.rayTriangle3 {
        ray = backRay, v0 = v0, v1 = v1, v2 = v2, tMin = 0.0, tMax = 10.0, cullBackface = false
      }
      val hOutRange = Geom3d.rayTriangle3 {
        ray = frontRay, v0 = v0, v1 = v1, v2 = v2, tMin = 0.0, tMax = 2.0, cullBackface = false
      }
      val hMiss = Geom3d.rayTriangle3 {
        ray = missRay, v0 = v0, v1 = v1, v2 = v2, tMin = 0.0, tMax = 10.0, cullBackface = false
      }

      (* Watertight Woop rayTriangle3 shared-diagonal sweep across two rotated/shifted triangles *)
      val xf = Geom3d.mul4 (
        Geom3d.translate4 (123.45, ~67.89, 10.25),
        Geom3d.mul4 (Geom3d.rotateX4 0.53, Geom3d.rotateY4 ~0.81))
      val q00 = Geom3d.transformPoint4 (xf, Geom3d.pt3 (0.0, 0.0, 0.0))
      val q10 = Geom3d.transformPoint4 (xf, Geom3d.pt3 (1.0, 0.0, 0.0))
      val q11 = Geom3d.transformPoint4 (xf, Geom3d.pt3 (1.0, 1.0, 0.0))
      val q01 = Geom3d.transformPoint4 (xf, Geom3d.pt3 (0.0, 1.0, 0.0))
      val diagCount = 250
      val sweepOk =
        List.all (fn i =>
          let
            val s = 0.02 + 0.96 * (Real.fromInt i / Real.fromInt diagCount)
            val targetPt = Geom3d.transformPoint4 (xf, Geom3d.pt3 (s, s, 0.0))
            val origOffset = Geom3d.transformVec4 (xf, Geom3d.vec3 (0.31, ~0.17, 4.5))
            val rayOrig = Geom3d.add3 (targetPt, origOffset)
            val rayDir = Geom3d.normalize3 (Geom3d.diff3 (targetPt, rayOrig))
            val r : Geom3d.ray3 = {origin = rayOrig, dir = rayDir}
            val h1 = Geom3d.rayTriangle3 {
              ray = r, v0 = q00, v1 = q10, v2 = q11, tMin = 0.0, tMax = 100.0, cullBackface = false
            }
            val h2 = Geom3d.rayTriangle3 {
              ray = r, v0 = q00, v1 = q11, v2 = q01, tMin = 0.0, tMax = 100.0, cullBackface = false
            }
          in
            isSome h1 orelse isSome h2
          end) (List.tabulate (diagCount + 1, fn i => i))
    in
      check ("rayBox3 hit",
        case hitBox of SOME (t0, t1) => approx (1.0e~12, t0, 1.0) andalso approx (1.0e~12, t1, 3.0)
                  | NONE => false);
      check ("rayBox3 tMin clamp from inside",
        case clipBox of SOME (t0, t1) => approx (1.0e~12, t0, 0.5) andalso approx (1.0e~12, t1, 1.0)
                   | NONE => false);
      check ("rayBox3 miss", not (isSome missBox));
      check ("rayBox3 parallel inside/outside",
        (case parInBox of SOME (t0, t1) => approx (1.0e~12, t0, 3.0) andalso approx (1.0e~12, t1, 5.0)
                        | NONE => false)
        andalso not (isSome parOutBox));
      check ("rayTriangle3 frontFace hit",
        case hFront of
          SOME {t, u, v, frontFace} =>
            frontFace andalso approx (1.0e~12, t, 3.0)
            andalso approx (1.0e~12, u, 0.25) andalso approx (1.0e~12, v, 0.25)
        | NONE => false);
      check ("rayTriangle3 backface culled", not (isSome hBackCulled));
      check ("rayTriangle3 backface unculled hit with frontFace=false",
        case hBackUnculled of
          SOME {t, u, v, frontFace} =>
            not frontFace andalso approx (1.0e~12, t, 3.0)
            andalso approx (1.0e~12, u, 0.25) andalso approx (1.0e~12, v, 0.25)
        | NONE => false);
      check ("rayTriangle3 outside tMax returns NONE", not (isSome hOutRange));
      check ("rayTriangle3 miss returns NONE", not (isSome hMiss));
      check ("rayTriangle3 Woop watertight shared-diagonal sweep (0 misses)", sweepOk)
    end

  fun closestPointTriangleTests () =
    let
      val a = Geom3d.pt3 (0.0, 0.0, 0.0)
      val b = Geom3d.pt3 (4.0, 0.0, 0.0)
      val c = Geom3d.pt3 (0.0, 4.0, 0.0)
      val tri = (a, b, c)

      fun evalBary (u, v, w) =
        Geom3d.pt3 (
          u * #x a + v * #x b + w * #x c,
          u * #y a + v * #y b + w * #y c,
          u * #z a + v * #z b + w * #z c)

      fun checkVoronoi (label, q, expPt, expBary as (eu, ev, ew), expDistSq) =
        let
          val res = Geom3d.closestPointTriangle3 (tri, q)
          val (u, v, w) = #bary res
          val bOk =
            u >= ~1.0e~12 andalso v >= ~1.0e~12 andalso w >= ~1.0e~12
            andalso approx (1.0e~12, u + v + w, 1.0)
            andalso approx (1.0e~12, u, eu) andalso approx (1.0e~12, v, ev) andalso approx (1.0e~12, w, ew)
        in
          check (label ^ " point, bary & distSq",
            approxPt3 (1.0e~12, #point res, expPt)
            andalso approxPt3 (1.0e~12, evalBary (#bary res), #point res)
            andalso bOk
            andalso approx (1.0e~12, #distSq res, expDistSq))
        end

      (* Degenerate collinear triangle *)
      val degTri = (Geom3d.pt3 (0.0, 0.0, 0.0), Geom3d.pt3 (2.0, 0.0, 0.0), Geom3d.pt3 (4.0, 0.0, 0.0))
      val degRes = Geom3d.closestPointTriangle3 (degTri, Geom3d.pt3 (3.0, 2.0, 0.0))
    in
      (* 1. Vertex A *)
      checkVoronoi ("Voronoi vertex A", Geom3d.pt3 (~1.0, ~2.0, 3.0), a, (1.0, 0.0, 0.0), 14.0);
      (* 2. Vertex B *)
      checkVoronoi ("Voronoi vertex B", Geom3d.pt3 (6.0, ~1.0, 2.0), b, (0.0, 1.0, 0.0), 9.0);
      (* 3. Vertex C *)
      checkVoronoi ("Voronoi vertex C", Geom3d.pt3 (~1.0, 6.0, ~2.0), c, (0.0, 0.0, 1.0), 9.0);
      (* 4. Edge AB *)
      checkVoronoi ("Voronoi edge AB", Geom3d.pt3 (1.0, ~3.0, 4.0), Geom3d.pt3 (1.0, 0.0, 0.0), (0.75, 0.25, 0.0), 25.0);
      (* 5. Edge AC *)
      checkVoronoi ("Voronoi edge AC", Geom3d.pt3 (~2.0, 3.0, 1.0), Geom3d.pt3 (0.0, 3.0, 0.0), (0.25, 0.0, 0.75), 5.0);
      (* 6. Edge BC *)
      checkVoronoi ("Voronoi edge BC", Geom3d.pt3 (3.0, 3.0, 2.0), Geom3d.pt3 (2.0, 2.0, 0.0), (0.0, 0.5, 0.5), 6.0);
      (* 7. Face interior *)
      checkVoronoi ("Voronoi face interior", Geom3d.pt3 (1.0, 1.0, 5.0), Geom3d.pt3 (1.0, 1.0, 0.0), (0.5, 0.25, 0.25), 25.0);
      check ("closestPointTriangle3 degenerate collinear fallback",
        approxPt3 (1.0e~12, #point degRes, Geom3d.pt3 (3.0, 0.0, 0.0))
        andalso approx (1.0e~12, #distSq degRes, 4.0))
    end

  (* ---- 5. QuickCheck properties ---- *)

  fun lawOrient3dPermutations () =
    let
      val gen = Gen.pair (
        Gen.pair (genPt3 (~10.0, 10.0), genPt3 (~10.0, 10.0)),
        Gen.pair (genPt3 (~10.0, 10.0), genPt3 (~10.0, 10.0)))
      fun show ((a, b), (c, d)) = showPt3 a ^ " " ^ showPt3 b ^ " " ^ showPt3 c ^ " " ^ showPt3 d
    in
      runProp ("orient3d-permutation-antisymmetry", 0w1101, 200,
        Prop.forAllGen (gen, show) (fn ((a, b), (c, d)) =>
          let
            val o0 = Geom3d.orient3d (a, b, c, d)
            val oEven = Geom3d.orient3d (b, c, a, d)
            val oEven2 = Geom3d.orient3d (c, d, a, b)
            val oOdd = Geom3d.orient3d (b, a, c, d)
            val oOdd2 = Geom3d.orient3d (a, b, d, c)
          in
            Prop.holds (
              signR oEven = signR o0
              andalso signR oEven2 = signR o0
              andalso signR oOdd = ~(signR o0)
              andalso signR oOdd2 = ~(signR o0))
          end))
    end

  fun lawInspherePermutations () =
    let
      val gen = Gen.pair (
        Gen.triple (genPt3 (~5.0, 5.0), genPt3 (~5.0, 5.0), genPt3 (~5.0, 5.0)),
        Gen.pair (genPt3 (~5.0, 5.0), genPt3 (~5.0, 5.0)))
      fun show ((a, b, c), (d, e)) = showPt3 a ^ " " ^ showPt3 e
    in
      runProp ("insphere-permutation-antisymmetry", 0w1102, 200,
        Prop.forAllGen (gen, show) (fn ((a, b, c), (d, e)) =>
          let
            val s0 = Geom3d.insphere (a, b, c, d, e)
            val sEven = Geom3d.insphere (b, c, a, d, e)
            val sOdd = Geom3d.insphere (a, b, c, e, d)
          in
            Prop.holds (
              signR sEven = signR s0
              andalso signR sOdd = ~(signR s0))
          end))
    end

  fun lawMat4ComposeDecomposeRoundtrip () =
    let
      val gen = Gen.triple (genVec3 (~20.0, 20.0), genUnitQuat,
                  Gen.triple (genNonZeroScale (), genNonZeroScale (), genNonZeroScale ()))
      fun show (t, q, (sx, sy, sz)) =
        showVec3 t ^ " " ^ showQuat q ^ " s=(" ^ fmtR sx ^ "," ^ fmtR sy ^ "," ^ fmtR sz ^ ")"
    in
      runProp ("mat4-compose-decompose-roundtrip", 0w1103, 200,
        Prop.forAllGen (gen, show) (fn (t, q, (sx, sy, sz)) =>
          let
            val m = Geom3d.mat4Compose {
              translation = t,
              rotation = q,
              scale = Geom3d.vec3 (sx, sy, sz)
            }
          in
            Prop.holds (
              case Geom3d.mat4Decompose m of
                NONE => false
              | SOME d =>
                  let val m2 = Geom3d.mat4Compose d
                  in approxMat4 (1.0e~12, m2, m) end)
          end))
    end

  fun lawNormalMatrixAndQuatFromMat4 () =
    let
      val gen = Gen.pair (genUnitQuat,
                  Gen.triple (genNonZeroScale (), genNonZeroScale (), genNonZeroScale ()))
      fun show (q, (sx, sy, sz)) =
        showQuat q ^ " s=(" ^ fmtR sx ^ "," ^ fmtR sy ^ "," ^ fmtR sz ^ ")"
    in
      runProp ("normal-matrix-and-quat-from-mat4", 0w1104, 200,
        Prop.forAllGen (gen, show) (fn (q, (sx, sy, sz)) =>
          let
            val m = Geom3d.mat4Compose {
              translation = Geom3d.vec3 (3.0, ~4.0, 5.0),
              rotation = q,
              scale = Geom3d.vec3 (sx, sy, sz)
            }
            val nmOk =
              case Geom3d.normalMatrix4 m of
                NONE => false
              | SOME nm =>
                  let
                    val c = Geom3d.toCols4 m
                    val m3 = Geom3d.fromCols4 (Vector.fromList [
                      Vector.sub (c, 0), Vector.sub (c, 1), Vector.sub (c, 2), 0.0,
                      Vector.sub (c, 4), Vector.sub (c, 5), Vector.sub (c, 6), 0.0,
                      Vector.sub (c, 8), Vector.sub (c, 9), Vector.sub (c, 10), 0.0,
                      0.0, 0.0, 0.0, 1.0
                    ])
                  in
                    approxMat4 (1.0e~10, Geom3d.mul4 (nm, Geom3d.transpose4 m3), Geom3d.identity4)
                  end
            val rotM = Geom3d.quatToMat4 q
            val qExt = Geom3d.quatFromMat4 rotM
            val qNorm2 = #w qExt * #w qExt + #x qExt * #x qExt + #y qExt * #y qExt + #z qExt * #z qExt
            val qOk =
              approx (1.0e~12, qNorm2, 1.0)
              andalso approxMat4Pts (1.0e~10, Geom3d.quatToMat4 qExt, rotM)
          in
            Prop.holds (nmOk andalso qOk)
          end))
    end

  fun lawClosestPointTriangleOptimal () =
    let
      val gen = Gen.pair (
        Gen.triple (genPt3 (~5.0, 5.0), genPt3 (~5.0, 5.0), genPt3 (~5.0, 5.0)),
        Gen.pair (genPt3 (~8.0, 8.0), Gen.pair (genReal (0.0, 1.0), genReal (0.0, 1.0))))
      fun show ((a, b, c), (p, _)) =
        showPt3 a ^ " " ^ showPt3 b ^ " " ^ showPt3 c ^ " p=" ^ showPt3 p
    in
      runProp ("closest-point-triangle-optimality", 0w1105, 250,
        Prop.forAllGen (gen, show) (fn (tri as (a, b, c), (p, (r1, r2))) =>
          let
            val res = Geom3d.closestPointTriangle3 (tri, p)
            val (u, v, w) = #bary res
            val interp = Geom3d.pt3 (
              u * #x a + v * #x b + w * #x c,
              u * #y a + v * #y b + w * #y c,
              u * #z a + v * #z b + w * #z c)
            val sq1 = Math.sqrt r1
            val su = 1.0 - sq1
            val sv = sq1 * (1.0 - r2)
            val sw = sq1 * r2
            val sample = Geom3d.pt3 (
              su * #x a + sv * #x b + sw * #x c,
              su * #y a + sv * #y b + sw * #y c,
              su * #z a + sv * #z b + sw * #z c)
            val sampleDistSq = Geom3d.normSq3 (Geom3d.diff3 (sample, p))
          in
            Prop.holds (
              u >= ~1.0e~12 andalso v >= ~1.0e~12 andalso w >= ~1.0e~12
              andalso approx (1.0e~11, u + v + w, 1.0)
              andalso approxPt3 (1.0e~10, #point res, interp)
              andalso approx (1.0e~10, #distSq res, Geom3d.normSq3 (Geom3d.diff3 (#point res, p)))
              andalso #distSq res <= sampleDistSq + 1.0e~9)
          end))
    end

  fun auditRegressions () =
    let
      val nanV = 0.0 / 0.0

      (* Exact subnormal-product filter counterexample for orient3d & insphere:
         b = a + c and d = 2*a lie in span(a, c) through origin, so both are
         identically 0; naive float64 fast paths misclassify due to subnormal
         rounding of bx*cy vs by*cx at scale 2^-544. *)
      val sSub = Real.fromManExp {man = 1.0, exp = ~544}
      val cxSub = 49.0 * sSub
      val cySub = 51.0 * sSub
      val axSub = 73.0 * sSub
      val aySub = 122.0 * sSub
      val bxSub = axSub + cxSub
      val bySub = aySub + cySub
      val oSubA = Geom3d.pt3 (axSub, aySub, 1.0e200)
      val oSubB = Geom3d.pt3 (bxSub, bySub, 1.0e200)
      val oSubC = Geom3d.pt3 (cxSub, cySub, 0.0)
      val iSubA = Geom3d.pt3 (axSub, aySub, 1.0e100)
      val iSubB = Geom3d.pt3 (bxSub, bySub, 1.0e100)
      val iSubC = Geom3d.pt3 (cxSub, cySub, 0.0)
      val iSubD = Geom3d.pt3 (2.0 * axSub, 2.0 * aySub, 2.0e100)

      val nanBox : Geom3d.box3 = {
        minX = nanV, minY = 0.0, minZ = 0.0,
        maxX = 1.0, maxY = 1.0, maxZ = 1.0
      }

      (* Needle right triangle: legs 1.0 and 1e-13 *)
      val needleTri = (
        Geom3d.pt3 (0.0, 0.0, 0.0),
        Geom3d.pt3 (1.0, 0.0, 0.0),
        Geom3d.pt3 (0.0, 1.0e~13, 0.0)
      )
      val (nu, nv, nw) = Geom3d.barycentric3 (needleTri, Geom3d.pt3 (0.25, 0.5e~13, 0.0))

      (* rayBox3 with subnormal dir starting ON a box face: no 0 * inf = NaN miss *)
      val box = {minX = 1.0, minY = 2.0, minZ = 3.0, maxX = 3.0, maxY = 4.0, maxZ = 5.0}
      val subDirRayBox = Geom3d.rayBox3 (
        {origin = Geom3d.pt3 (1.0, 3.0, 4.0), dir = Geom3d.vec3 (Real.minPos, 0.0, 0.0)},
        box, (0.0, 100.0))

      (* rayTriangle3 with subnormal dir, huge 1e200 scale, and tiny 1e-200 scale *)
      val hitSubDirTri = Geom3d.rayTriangle3 {
        ray = {origin = Geom3d.pt3 (0.5, 0.5, 0.0), dir = Geom3d.vec3 (0.0, 0.0, ~Real.minPos)},
        v0 = Geom3d.origin3, v1 = Geom3d.pt3 (2.0, 0.0, 0.0), v2 = Geom3d.pt3 (0.0, 2.0, 0.0),
        tMin = 0.0, tMax = 10.0, cullBackface = true
      }
      val hitHugeTri = Geom3d.rayTriangle3 {
        ray = {origin = Geom3d.pt3 (0.5e200, 0.5e200, 3.0e200), dir = Geom3d.vec3 (0.0, 0.0, ~1.0)},
        v0 = Geom3d.origin3, v1 = Geom3d.pt3 (2.0e200, 0.0, 0.0), v2 = Geom3d.pt3 (0.0, 2.0e200, 0.0),
        tMin = 0.0, tMax = 10.0e200, cullBackface = true
      }
      val hitTinyTri = Geom3d.rayTriangle3 {
        ray = {origin = Geom3d.pt3 (0.5e~200, 0.5e~200, 3.0e~200), dir = Geom3d.vec3 (0.0, 0.0, ~1.0)},
        v0 = Geom3d.origin3, v1 = Geom3d.pt3 (2.0e~200, 0.0, 0.0), v2 = Geom3d.pt3 (0.0, 2.0e~200, 0.0),
        tMin = 0.0, tMax = 10.0e~200, cullBackface = true
      }

      (* closestPointTriangle3 at scale 1e-85 (L^4 underflow) and 1e+85 (L^4 overflow) *)
      val sLo = 1.0e~85
      val rLo = Geom3d.closestPointTriangle3 (
        (Geom3d.origin3, Geom3d.pt3 (4.0 * sLo, 0.0, 0.0), Geom3d.pt3 (0.0, 4.0 * sLo, 0.0)),
        Geom3d.pt3 (sLo, sLo, 5.0 * sLo))
      val sHi = 1.0e85
      val rHi = Geom3d.closestPointTriangle3 (
        (Geom3d.origin3, Geom3d.pt3 (4.0 * sHi, 0.0, 0.0), Geom3d.pt3 (0.0, 4.0 * sHi, 0.0)),
        Geom3d.pt3 (sHi, sHi, 5.0 * sHi))
      val rNan = Geom3d.closestPointTriangle3 (
        (Geom3d.origin3, Geom3d.pt3 (1.0, 0.0, 0.0), Geom3d.pt3 (0.0, 1.0, 0.0)),
        Geom3d.pt3 (nanV, 0.0, 0.0))

      (* quatFromMat4 with collinear upper-3x3 columns returns quatIdentity *)
      val collinMat = Geom3d.fromCols4 (Vector.fromList [
        1.0, 0.0, 0.0, 0.0,
        2.0, 0.0, 0.0, 0.0,
        0.0, 0.0, 1.0, 0.0,
        0.0, 0.0, 0.0, 1.0
      ])
      val qCollin = Geom3d.quatFromMat4 collinMat
    in
      check ("orient3d subnormal product filter falls back to exact 0.0",
        Real.== (Geom3d.orient3d (oSubA, oSubB, oSubC, Geom3d.origin3), 0.0));
      check ("insphere subnormal product filter falls back to exact 0.0",
        Real.== (Geom3d.insphere (iSubA, iSubB, iSubC, iSubD, Geom3d.origin3), 0.0));
      check ("boxSurfaceArea3 and boxVolume3 propagate NaN",
        Real.isNan (Geom3d.boxSurfaceArea3 nanBox)
        andalso Real.isNan (Geom3d.boxVolume3 nanBox));
      check ("barycentric3 accurate on 1 : 1e-13 needle triangle",
        approx (1.0e~12, nu, 0.25)
        andalso approx (1.0e~12, nv, 0.25)
        andalso approx (1.0e~12, nw, 0.5));
      check ("rayBox3 subnormal dir on box face hits without 0*inf NaN",
        case subDirRayBox of
          SOME (t0, t1) => approx (1.0e~12, t0, 0.0) andalso approx (1.0e~12, t1, 100.0)
        | NONE => false);
      check ("rayTriangle3 subnormal dir hits accurately",
        case hitSubDirTri of
          SOME {t, u, v, frontFace} =>
            frontFace andalso approx (1.0e~12, t, 0.0)
            andalso approx (1.0e~12, u, 0.25) andalso approx (1.0e~12, v, 0.25)
        | NONE => false);
      check ("rayTriangle3 huge 1e200 scale hits accurately",
        case hitHugeTri of
          SOME {t, u, v, frontFace} =>
            frontFace andalso approx (1.0e~12 * 3.0e200, t, 3.0e200)
            andalso approx (1.0e~12, u, 0.25) andalso approx (1.0e~12, v, 0.25)
        | NONE => false);
      check ("rayTriangle3 tiny 1e-200 scale hits accurately",
        case hitTinyTri of
          SOME {t, u, v, frontFace} =>
            frontFace andalso approx (1.0e~12 * 3.0e~200, t, 3.0e~200)
            andalso approx (1.0e~12, u, 0.25) andalso approx (1.0e~12, v, 0.25)
        | NONE => false);
      check ("closestPointTriangle3 avoids L^4 underflow at 1e-85",
        let val (u, v, w) = #bary rLo
        in
          approx (1.0e~12, u, 0.5) andalso approx (1.0e~12, v, 0.25) andalso approx (1.0e~12, w, 0.25)
          andalso approxPt3 (1.0e~12 * sLo, #point rLo, Geom3d.pt3 (sLo, sLo, 0.0))
        end);
      check ("closestPointTriangle3 avoids L^4 overflow at 1e+85",
        let val (u, v, w) = #bary rHi
        in
          approx (1.0e~12, u, 0.5) andalso approx (1.0e~12, v, 0.25) andalso approx (1.0e~12, w, 0.25)
          andalso approxPt3 (1.0e~12 * sHi, #point rHi, Geom3d.pt3 (sHi, sHi, 0.0))
          andalso approx (1.0e~12 * 25.0 * sHi * sHi, #distSq rHi, 25.0 * sHi * sHi)
        end);
      check ("closestPointTriangle3 propagates NaN",
        Real.isNan (#x (#point rNan)) andalso Real.isNan (#distSq rNan));
      check ("quatFromMat4 returns quatIdentity on collinear columns",
        approx (1.0e~12, #w qCollin, 1.0)
        andalso approx (1.0e~12, #x qCollin, 0.0)
        andalso approx (1.0e~12, #y qCollin, 0.0)
        andalso approx (1.0e~12, #z qCollin, 0.0))
    end

  val tests =
    Test.describe "geom3d/mesh_queries"
      [Test.it "orient3d" orient3dTests,
       Test.it "insphere" insphereTests,
       Test.it "mat4-extensions" mat4ExtensionsTests,
       Test.it "box-and-triangle-primitives" boxAndTrianglePrimitivesTests,
       Test.it "rayBox3-and-watertight-rayTriangle3" rayBoxAndRayTriangleTests,
       Test.it "closestPointTriangle3-all-voronoi" closestPointTriangleTests,
       Test.it "law-orient3d-permutations" lawOrient3dPermutations,
       Test.it "law-insphere-permutations" lawInspherePermutations,
       Test.it "law-mat4-compose-decompose" lawMat4ComposeDecomposeRoundtrip,
       Test.it "law-normal-matrix-and-quat" lawNormalMatrixAndQuatFromMat4,
       Test.it "law-closest-point-triangle-optimal" lawClosestPointTriangleOptimal,
       Test.it "audit-regressions" auditRegressions]
end

structure Geom3dMeshQueriesTestsMain =
  Main (struct val name = "geom3d/mesh_queries" val tests = Geom3dMeshQueriesTests.tests end)
val () = Geom3dMeshQueriesTestsMain.main ()
