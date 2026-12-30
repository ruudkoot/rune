(* libraries: test/unit *)
(* Geom2d: points, vectors, monoidal bounding boxes, and 3x3 affine matrices
   (composition, determinant, inversion, applyPoint/Vec/Box/BBox, decompose). *)
structure Geom2dMatrixTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun approxPt (eps, p1 : Geom2d.point, p2 : Geom2d.point) =
    approx (eps, #x p1, #x p2) andalso approx (eps, #y p1, #y p2)

  fun approxVec (eps, v1 : Geom2d.vec, v2 : Geom2d.vec) =
    approx (eps, #dx v1, #dx v2) andalso approx (eps, #dy v1, #dy v2)

  fun approxBox (eps, b1 : Geom2d.box, b2 : Geom2d.box) =
    approx (eps, #minX b1, #minX b2) andalso approx (eps, #minY b1, #minY b2)
    andalso approx (eps, #maxX b1, #maxX b2) andalso approx (eps, #maxY b1, #maxY b2)

  fun approxMat (eps, m1 : Geom2d.matrix, m2 : Geom2d.matrix) =
    approx (eps, #a m1, #a m2) andalso approx (eps, #b m1, #b m2)
    andalso approx (eps, #c m1, #c m2) andalso approx (eps, #d m1, #d m2)
    andalso approx (eps, #e m1, #e m2) andalso approx (eps, #f m1, #f m2)

  fun pointsAndVectors () =
    let
      val p1 = Geom2d.pt (1.0, 2.0)
      val p2 = Geom2d.pt (4.0, 6.0)
      val v = Geom2d.subPt (p2, p1)
      val v2 = Geom2d.vec (~4.0, 3.0)
    in
      check ("origin", approxPt (0.0, Geom2d.origin, Geom2d.pt (0.0, 0.0)));
      check ("subPt", approxVec (1.0e~12, v, Geom2d.vec (3.0, 4.0)));
      check ("addVec", approxPt (1.0e~12, Geom2d.addVec (p1, v), p2));
      check ("scaleVec", approxVec (1.0e~12, Geom2d.scaleVec (~2.0, v), Geom2d.vec (~6.0, ~8.0)));
      check ("dot orthogonal", approx (1.0e~12, Geom2d.dot (v, v2), 0.0));
      check ("cross", approx (1.0e~12, Geom2d.cross (v, v2), 25.0));
      check ("cross anticommutative", approx (1.0e~12, Geom2d.cross (v2, v), ~25.0));
      check ("norm 3-4-5", approx (1.0e~12, Geom2d.norm v, 5.0));
      check ("norm zero", approx (0.0, Geom2d.norm (Geom2d.vec (0.0, 0.0)), 0.0));
      check ("norm huge no overflow", approx (1.0e145, Geom2d.norm (Geom2d.vec (3.0e155, 4.0e155)), 5.0e155));
      check ("norm tiny no underflow", approx (1.0e~165, Geom2d.norm (Geom2d.vec (3.0e~155, 4.0e~155)), 5.0e~155));
      check ("dist", approx (1.0e~12, Geom2d.dist (p1, p2), 5.0));
      check ("lerpPt 0", approxPt (0.0, Geom2d.lerpPt 0.0 (p1, p2), p1));
      check ("lerpPt 1", approxPt (0.0, Geom2d.lerpPt 1.0 (p1, p2), p2));
      check ("lerpPt 0.25", approxPt (1.0e~12, Geom2d.lerpPt 0.25 (p1, p2), Geom2d.pt (1.75, 3.0)))
    end

  fun boundingBoxes () =
    let
      val r1 = Geom2d.boxFromRect {x = 10.0, y = 20.0, width = 30.0, height = 40.0}
      val rNeg = Geom2d.boxFromRect {x = 40.0, y = 60.0, width = ~30.0, height = ~40.0}
      val r2 = Geom2d.boxFromRect {x = 25.0, y = 10.0, width = 30.0, height = 20.0}
      val rTouch = Geom2d.boxFromRect {x = 40.0, y = 20.0, width = 10.0, height = 10.0}
      val rDisjoint = Geom2d.boxFromRect {x = 100.0, y = 100.0, width = 5.0, height = 5.0}
      val u = Geom2d.unionBox (r1, r2)
      val p = Geom2d.padBox 5.0 r1
      val pShrink = Geom2d.padBox ~100.0 r1
      val sz = Geom2d.boxSize r1
      val ctr = Geom2d.boxCenter r1
    in
      check ("boxFromPoints empty",
             case Geom2d.boxFromPoints [] of Geom2d.EmptyBox => true | Geom2d.Box _ => false);
      check ("boxFromPoints multi",
             case Geom2d.boxFromPoints [Geom2d.pt (3.0, ~2.0), Geom2d.pt (~5.0, 7.0), Geom2d.pt (1.0, 4.0)] of
               Geom2d.Box b => approxBox (1.0e~12, b, {minX = ~5.0, minY = ~2.0, maxX = 3.0, maxY = 7.0})
             | Geom2d.EmptyBox => false);
      check ("boxFromRect normalizes negative dims", approxBox (1.0e~12, r1, rNeg));
      check ("unionBox", approxBox (1.0e~12, u, {minX = 10.0, minY = 10.0, maxX = 55.0, maxY = 60.0}));
      check ("unionBBox left identity",
             case Geom2d.unionBBox (Geom2d.EmptyBox, Geom2d.Box r1) of
               Geom2d.Box b => approxBox (1.0e~12, b, r1)
             | Geom2d.EmptyBox => false);
      check ("unionBBox right identity",
             case Geom2d.unionBBox (Geom2d.Box r1, Geom2d.EmptyBox) of
               Geom2d.Box b => approxBox (1.0e~12, b, r1)
             | Geom2d.EmptyBox => false);
      check ("unionBBox both empty",
             case Geom2d.unionBBox (Geom2d.EmptyBox, Geom2d.EmptyBox) of
               Geom2d.EmptyBox => true | Geom2d.Box _ => false);
      check ("intersectBox overlap",
             case Geom2d.intersectBox (r1, r2) of
               SOME b => approxBox (1.0e~12, b, {minX = 25.0, minY = 20.0, maxX = 40.0, maxY = 30.0})
             | NONE => false);
      check ("intersectBox touching edge",
             case Geom2d.intersectBox (r1, rTouch) of
               SOME b => approxBox (1.0e~12, b, {minX = 40.0, minY = 20.0, maxX = 40.0, maxY = 30.0})
             | NONE => false);
      check ("intersectBox disjoint", not (isSome (Geom2d.intersectBox (r1, rDisjoint))));
      check ("padBox positive", approxBox (1.0e~12, p, {minX = 5.0, minY = 15.0, maxX = 45.0, maxY = 65.0}));
      check ("padBox over-shrink collapses to center",
             approxBox (1.0e~12, pShrink, {minX = 25.0, minY = 40.0, maxX = 25.0, maxY = 40.0}));
      check ("padBBox empty stays empty",
             case Geom2d.padBBox 3.0 Geom2d.EmptyBox of Geom2d.EmptyBox => true | Geom2d.Box _ => false);
      check ("containsPoint interior and boundary",
             Geom2d.containsPoint (r1, Geom2d.pt (25.0, 40.0))
             andalso Geom2d.containsPoint (r1, Geom2d.pt (10.0, 20.0))
             andalso Geom2d.containsPoint (r1, Geom2d.pt (40.0, 60.0))
             andalso not (Geom2d.containsPoint (r1, Geom2d.pt (40.1, 40.0))));
      check ("boxSize", approx (1.0e~12, #width sz, 30.0) andalso approx (1.0e~12, #height sz, 40.0));
      check ("boxCenter", approxPt (1.0e~12, ctr, Geom2d.pt (25.0, 40.0)))
    end

  fun affineBasics () =
    let
      val t = Geom2d.translate (10.0, ~5.0)
      val s = Geom2d.scale (2.0, 3.0)
      val r90 = Geom2d.rotateDeg 90.0
      val rPivot = Geom2d.rotateAroundDeg (90.0, 5.0, 5.0)
      val kx = Geom2d.skewXDeg 45.0
      val ky = Geom2d.skewYDeg 45.0
      val p = Geom2d.pt (3.0, 4.0)
      val v = Geom2d.vec (3.0, 4.0)
      val ts = Geom2d.mul (t, s)
      val st = Geom2d.mul (s, t)
      val r1 = Geom2d.mul (Geom2d.mul (t, r90), s)
      val r2 = Geom2d.mul (t, Geom2d.mul (r90, s))
    in
      check ("identity det", approx (1.0e~12, Geom2d.det Geom2d.identity, 1.0));
      check ("mul identity", approxMat (1.0e~12, Geom2d.mul (Geom2d.identity, ts), ts));
      check ("mul associativity", approxMat (1.0e~12, r1, r2));
      check ("mul order T*S", approxPt (1.0e~12, Geom2d.applyPoint (ts, p), Geom2d.pt (16.0, 7.0)));
      check ("mul order S*T", approxPt (1.0e~12, Geom2d.applyPoint (st, p), Geom2d.pt (26.0, ~3.0)));
      check ("rotateDeg 90", approxPt (1.0e~12, Geom2d.applyPoint (r90, Geom2d.pt (1.0, 0.0)), Geom2d.pt (0.0, 1.0)));
      check ("rotateRad pi", approxPt (1.0e~12, Geom2d.applyPoint (Geom2d.rotateRad Math.pi, Geom2d.pt (2.0, 3.0)), Geom2d.pt (~2.0, ~3.0)));
      check ("rotateAroundDeg pivot fixed",
             approxPt (1.0e~12, Geom2d.applyPoint (rPivot, Geom2d.pt (5.0, 5.0)), Geom2d.pt (5.0, 5.0)));
      check ("rotateAroundDeg point",
             approxPt (1.0e~12, Geom2d.applyPoint (rPivot, Geom2d.pt (7.0, 5.0)), Geom2d.pt (5.0, 7.0)));
      check ("skewXDeg 45", approxPt (1.0e~12, Geom2d.applyPoint (kx, Geom2d.pt (1.0, 4.0)), Geom2d.pt (5.0, 4.0)));
      check ("skewYDeg 45", approxPt (1.0e~12, Geom2d.applyPoint (ky, Geom2d.pt (4.0, 1.0)), Geom2d.pt (4.0, 5.0)));
      check ("applyVec ignores translation",
             approxVec (1.0e~12, Geom2d.applyVec (ts, v), Geom2d.vec (6.0, 12.0)));
      check ("det multiplicative",
             approx (1.0e~12, Geom2d.det (Geom2d.mul (s, kx)), Geom2d.det s * Geom2d.det kx));
      check ("applyBox rotated 45 deg",
             let
               val b = Geom2d.boxFromRect {x = ~1.0, y = ~1.0, width = 2.0, height = 2.0}
               val rb = Geom2d.applyBox (Geom2d.rotateDeg 45.0, b)
               val s2 = Math.sqrt 2.0
             in
               approxBox (1.0e~12, rb, {minX = ~s2, minY = ~s2, maxX = s2, maxY = s2})
             end);
      check ("applyBBox empty",
             case Geom2d.applyBBox (r90, Geom2d.EmptyBox) of Geom2d.EmptyBox => true | Geom2d.Box _ => false)
    end

  fun recompose (d : Geom2d.decomposed) : Geom2d.matrix =
    let
      val skewDeg = #skewXRad d * (180.0 / Math.pi)
    in
      Geom2d.mul (Geom2d.translate (#tx d, #ty d),
        Geom2d.mul (Geom2d.rotateRad (#angleRad d),
          Geom2d.mul (Geom2d.skewXDeg skewDeg,
                      Geom2d.scale (#scaleX d, #scaleY d))))
    end

  fun inverseAndDecompose () =
    let
      val samples = [
        ("identity", Geom2d.identity),
        ("translate", Geom2d.translate (12.5, ~7.25)),
        ("scale-pos", Geom2d.scale (3.0, 0.5)),
        ("reflect-x", Geom2d.scale (1.0, ~1.0)),
        ("reflect-y", Geom2d.scale (~1.0, 1.0)),
        ("rotate-37", Geom2d.rotateDeg 37.0),
        ("skewX-30", Geom2d.skewXDeg 30.0),
        ("skewY-minus-25", Geom2d.skewYDeg ~25.0),
        ("composite-pos",
         Geom2d.mul (Geom2d.translate (15.0, ~20.0),
           Geom2d.mul (Geom2d.rotateDeg 53.0,
             Geom2d.mul (Geom2d.skewXDeg 22.0, Geom2d.scale (2.5, 0.75))))),
        ("composite-reflect",
         Geom2d.mul (Geom2d.translate (~8.0, 4.0),
           Geom2d.mul (Geom2d.rotateDeg ~115.0,
             Geom2d.mul (Geom2d.skewXDeg ~18.0, Geom2d.scale (1.5, ~3.25)))))
      ]
      val singular1 = Geom2d.scale (1.0, 0.0)
      val singular2 : Geom2d.matrix = {a = 2.0, b = 4.0, c = 1.0, d = 2.0, e = 5.0, f = 6.0}
      val nearSingular : Geom2d.matrix = {a = 1.0, b = 0.0, c = 0.0, d = 1.0e~13, e = 0.0, f = 0.0}
    in
      List.app (fn (name, m) =>
        let
          val () =
            case Geom2d.inverse m of
              NONE => check ("inverse exists: " ^ name, false)
            | SOME mInv =>
                (check ("M * inv M = I: " ^ name,
                        approxMat (1.0e~11, Geom2d.mul (m, mInv), Geom2d.identity));
                 check ("inv M * M = I: " ^ name,
                        approxMat (1.0e~11, Geom2d.mul (mInv, m), Geom2d.identity)))
          val () =
            case Geom2d.decompose m of
              NONE => check ("decompose exists: " ^ name, false)
            | SOME d =>
                check ("decompose reconstructs: " ^ name,
                       approxMat (1.0e~11, recompose d, m))
        in () end) samples;
      check ("singular scale inverse = NONE", not (isSome (Geom2d.inverse singular1)));
      check ("singular rank-1 inverse = NONE", not (isSome (Geom2d.inverse singular2)));
      check ("near-singular |det| < 1e-12 inverse = NONE", not (isSome (Geom2d.inverse nearSingular)));
      check ("singular decompose = NONE", not (isSome (Geom2d.decompose singular1)));
      check ("near-singular decompose = NONE", not (isSome (Geom2d.decompose nearSingular)));
      check ("isFinitePoint/isFiniteMatrix/isIdentityMatrix",
             Geom2d.isFinitePoint (Geom2d.pt (1.0, ~2.0))
             andalso not (Geom2d.isFinitePoint (Geom2d.pt (0.0 / 0.0, 0.0)))
             andalso not (Geom2d.isFinitePoint (Geom2d.pt (0.0, Real.posInf)))
             andalso Geom2d.isFiniteMatrix Geom2d.identity
             andalso not (Geom2d.isFiniteMatrix {a = 1.0, b = 0.0, c = 0.0, d = 1.0, e = 0.0, f = Real.negInf})
             andalso Geom2d.isIdentityMatrix Geom2d.identity
             andalso Geom2d.isIdentityMatrix {a = 1.0 + 1.0e~13, b = 0.0, c = 0.0, d = 1.0, e = ~1.0e~13, f = 0.0}
             andalso not (Geom2d.isIdentityMatrix (Geom2d.translate (1.0, 0.0)))
             andalso not (Geom2d.isIdentityMatrix {a = 0.0 / 0.0, b = 0.0, c = 0.0, d = 1.0, e = 0.0, f = 0.0}))
    end

  fun edgeCaseRegressions () =
    let
      val nan = 0.0 / 0.0
      val bigVec = Geom2d.vec (1.0e308, 1.0e308)
      val subVec = Geom2d.vec (3.0e~310, 4.0e~310)
      val deepSubVec = Geom2d.vec (3.0e~315, 4.0e~315)
      val nBig = Geom2d.normalize bigVec
      val nSub = Geom2d.normalize subVec
      val nDeepSub = Geom2d.normalize deepSubVec
      val invSqrt2 = 1.0 / Math.sqrt 2.0
      val okBox : Geom2d.box = {minX = 0.0, minY = 0.0, maxX = 10.0, maxY = 10.0}
      val nanBox : Geom2d.box = {minX = nan, minY = 0.0, maxX = 10.0, maxY = 10.0}
      val hugeBox : Geom2d.box = {minX = 1.0e308, minY = 1.0e308, maxX = 1.5e308, maxY = 1.5e308}
      val hugeCenter = Geom2d.boxCenter hugeBox
      val hugeShrink = Geom2d.padBox ~1.0e308 hugeBox
      val nanTrans : Geom2d.matrix = {a = 1.0, b = 0.0, c = 0.0, d = 1.0, e = nan, f = 0.0}
      val infTrans : Geom2d.matrix = {a = 1.0, b = 0.0, c = 0.0, d = 1.0, e = 0.0, f = Real.posInf}
      val bigTrans = Geom2d.translate (1.0e300, ~1.0e300)
    in
      check ("norm(NaN, 3) is NaN", Real.isNan (Geom2d.norm (Geom2d.vec (nan, 3.0))));
      check ("norm(3, NaN) is NaN", Real.isNan (Geom2d.norm (Geom2d.vec (3.0, nan))));
      check ("norm(posInf, NaN) is posInf", Real.== (Geom2d.norm (Geom2d.vec (Real.posInf, nan)), Real.posInf));
      check ("norm(negInf, 0) is posInf", Real.== (Geom2d.norm (Geom2d.vec (Real.negInf, 0.0)), Real.posInf));
      check ("normalize(1e308, 1e308) stays unit",
             approxVec (1.0e~12, nBig, Geom2d.vec (invSqrt2, invSqrt2)));
      check ("normalize subnormal (3e-310, 4e-310) and deep subnormal (3e-315, 4e-315) stay unit",
             approxVec (1.0e~12, nSub, Geom2d.vec (0.6, 0.8))
             andalso approxVec (1.0e~9, nDeepSub, Geom2d.vec (0.6, 0.8)));
      check ("normalize non-finite yields zeroVec",
             approxVec (0.0, Geom2d.normalize (Geom2d.vec (Real.posInf, 1.0)), Geom2d.zeroVec)
             andalso approxVec (0.0, Geom2d.normalize (Geom2d.vec (nan, 1.0)), Geom2d.zeroVec));
      check ("intersectBox rejects NaN in either box",
             not (isSome (Geom2d.intersectBox (nanBox, okBox)))
             andalso not (isSome (Geom2d.intersectBox (okBox, nanBox))));
      check ("boxCenter avoids overflow at 1e308",
             approxPt (1.0e296, hugeCenter, Geom2d.pt (1.25e308, 1.25e308)));
      check ("padBox over-shrink avoids overflow at 1e308",
             approxBox (1.0e296, hugeShrink,
                        {minX = 1.25e308, minY = 1.25e308, maxX = 1.25e308, maxY = 1.25e308}));
      check ("inverse rejects non-finite translation",
             not (isSome (Geom2d.inverse nanTrans))
             andalso not (isSome (Geom2d.inverse infTrans)));
      check ("decompose rejects non-finite translation",
             not (isSome (Geom2d.decompose nanTrans))
             andalso not (isSome (Geom2d.decompose infTrans)));
      check ("inverse handles huge translation without overflow",
             case Geom2d.inverse bigTrans of
               SOME m => approx (1.0e288, #e m, ~1.0e300) andalso approx (1.0e288, #f m, 1.0e300)
             | NONE => false)
    end

  val tests =
    Test.describe "geom2d/matrix"
      [Test.it "points-and-vectors" pointsAndVectors,
       Test.it "bounding-boxes" boundingBoxes,
       Test.it "affine-basics" affineBasics,
       Test.it "inverse-and-decompose" inverseAndDecompose,
       Test.it "edge-case-regressions" edgeCaseRegressions]
end

structure Geom2dMatrixTestsMain = Main (struct val name = "geom2d/matrix" val tests = Geom2dMatrixTests.tests end)
val () = Geom2dMatrixTestsMain.main ()
