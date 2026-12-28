(* libraries: test/unit unicode encoding uri pretty compress xml xlink color geom2d css *)
(* SvgTransform: SVG 1.1 unitless and CSS Transforms 1 unit syntax parsing,
   error diagnostics, SVG 1.1 unitless serialization, and left-to-right 2D
   affine matrix composition per SVG 1.1 section 7.6. *)
structure SvgTransformTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun approxPt (eps, p1 : Geom2d.point, p2 : Geom2d.point) =
    approx (eps, #x p1, #x p2) andalso approx (eps, #y p1, #y p2)

  fun approxMat (eps, m1 : Geom2d.matrix, m2 : Geom2d.matrix) =
    approx (eps, #a m1, #a m2) andalso approx (eps, #b m1, #b m2)
    andalso approx (eps, #c m1, #c m2) andalso approx (eps, #d m1, #d m2)
    andalso approx (eps, #e m1, #e m2) andalso approx (eps, #f m1, #f m2)

  fun raisesTransformErr (s : string) : int option =
    (ignore (SvgTransform.parse s); NONE)
    handle SvgTransform.TransformError {offset, ...} => SOME offset

  fun parseSvg11AndCssUnits () =
    let
      val tEmpty = SvgTransform.parse ""
      val tWsp = SvgTransform.parse "  \t\n\r  "
      val tAll =
        SvgTransform.parse
          "matrix(1, 2, 3, 4, 5, 6), translate(10-20) translate (30) scale(2) scale(2, -3) rotate(45) rotate(90, 50, 60) skewX(30) skewY(-15)"
      val tCss =
        SvgTransform.parse
          "TRANSLATE(10px, -20px) rotate(0.25turn) rotate(100grad, 50px, 60px) skewx(1.5707963267948966rad) skewY(45DEG)"
    in
      check ("empty parses to []", List.null tEmpty);
      check ("whitespace parses to []", List.null tWsp);
      check ("all 6 SVG 1.1 forms parsed",
             case tAll of
               [SvgTransform.Matrix {a, b, c, d, e, f},
                SvgTransform.Translate (tx1, SOME ty1),
                SvgTransform.Translate (tx2, NONE),
                SvgTransform.Scale (sx1, NONE),
                SvgTransform.Scale (sx2, SOME sy2),
                SvgTransform.Rotate {angleDeg = r1, center = NONE},
                SvgTransform.Rotate {angleDeg = r2, center = SOME (cx, cy)},
                SvgTransform.SkewX kx,
                SvgTransform.SkewY ky] =>
                 approx (1.0e~12, a, 1.0) andalso approx (1.0e~12, b, 2.0)
                 andalso approx (1.0e~12, c, 3.0) andalso approx (1.0e~12, d, 4.0)
                 andalso approx (1.0e~12, e, 5.0) andalso approx (1.0e~12, f, 6.0)
                 andalso approx (1.0e~12, tx1, 10.0) andalso approx (1.0e~12, ty1, ~20.0)
                 andalso approx (1.0e~12, tx2, 30.0)
                 andalso approx (1.0e~12, sx1, 2.0)
                 andalso approx (1.0e~12, sx2, 2.0) andalso approx (1.0e~12, sy2, ~3.0)
                 andalso approx (1.0e~12, r1, 45.0)
                 andalso approx (1.0e~12, r2, 90.0)
                 andalso approx (1.0e~12, cx, 50.0) andalso approx (1.0e~12, cy, 60.0)
                 andalso approx (1.0e~12, kx, 30.0)
                 andalso approx (1.0e~12, ky, ~15.0)
             | _ => false);
      check ("CSS Transforms 1 units (px, turn, grad, rad, deg)",
             case tCss of
               [SvgTransform.Translate (tx, SOME ty),
                SvgTransform.Rotate {angleDeg = a1, center = NONE},
                SvgTransform.Rotate {angleDeg = a2, center = SOME (cx, cy)},
                SvgTransform.SkewX kx,
                SvgTransform.SkewY ky] =>
                 approx (1.0e~12, tx, 10.0) andalso approx (1.0e~12, ty, ~20.0)
                 andalso approx (1.0e~12, a1, 90.0)
                 andalso approx (1.0e~12, a2, 90.0)
                 andalso approx (1.0e~12, cx, 50.0) andalso approx (1.0e~12, cy, 60.0)
                 andalso approx (1.0e~10, kx, 90.0)
                 andalso approx (1.0e~12, ky, 45.0)
             | _ => false);
      check ("adjacent transforms without space",
             List.length (SvgTransform.parse "translate(5)rotate(10)scale(2)") = 3)
    end

  fun formattingAndRoundTrip () =
    let
      val ts = [
        SvgTransform.Matrix {a = 1.0, b = 0.0, c = 0.0, d = 1.0, e = ~5.5, f = 0.0},
        SvgTransform.Translate (10.0, NONE),
        SvgTransform.Translate (10.0, SOME (~20.25)),
        SvgTransform.Scale (2.0, NONE),
        SvgTransform.Scale (2.0, SOME (~3.5)),
        SvgTransform.Rotate {angleDeg = 45.0, center = NONE},
        SvgTransform.Rotate {angleDeg = ~90.0, center = SOME (50.0, 50.0)},
        SvgTransform.SkewX 15.0,
        SvgTransform.SkewY (~12.5)
      ]
      val s = SvgTransform.toString ts
      val reparsed = SvgTransform.parse s
      val nanRejected =
        (ignore (SvgTransform.toString [SvgTransform.SkewX (0.0 / 0.0)]); false)
        handle SvgNum.SvgNumberError _ => true
      val infRejected =
        (ignore (SvgTransform.toString [SvgTransform.Translate (Real.posInf, NONE)]); false)
        handle SvgNum.SvgNumberError _ => true
    in
      check ("empty toString = \"\"", SvgTransform.toString [] = "");
      check ("toString exact unitless SVG 1.1",
             s = "matrix(1 0 0 1 -5.5 0) translate(10) translate(10 -20.25) scale(2) scale(2 -3.5) rotate(45) rotate(-90 50 50) skewX(15) skewY(-12.5)");
      check ("toStringWith precision 2",
             SvgTransform.toStringWith 2 [SvgTransform.Scale (1.234, SOME (~0.001)), SvgTransform.Rotate {angleDeg = 33.333, center = NONE}]
             = "scale(1.23 0) rotate(33.33)");
      check ("round-trip preserves composed matrix",
             approxMat (1.0e~12, SvgTransform.toMatrix reparsed, SvgTransform.toMatrix ts));
      check ("toString rejects NaN", nanRejected);
      check ("toString rejects +inf", infRejected)
    end

  fun matrixComposition () =
    let
      val mEmpty = SvgTransform.toMatrix []
      val mTS = SvgTransform.toMatrix (SvgTransform.parse "translate(10 0) scale(2)")
      val mST = SvgTransform.toMatrix (SvgTransform.parse "scale(2) translate(10 0)")
      val p = Geom2d.pt (3.0, 0.0)
      val mPivot = SvgTransform.toMatrix (SvgTransform.parse "rotate(90 10 10)")
      val mChain = SvgTransform.toMatrix (SvgTransform.parse "translate(5, 10) rotate(30deg) skewX(15deg) scale(2, -1)")
      val expectedChain =
        Geom2d.mul (Geom2d.translate (5.0, 10.0),
          Geom2d.mul (Geom2d.rotateDeg 30.0,
            Geom2d.mul (Geom2d.skewXDeg 15.0, Geom2d.scale (2.0, ~1.0))))
      val mDeg = SvgTransform.toMatrix (SvgTransform.parse "rotate(90deg)")
      val mGrad = SvgTransform.toMatrix (SvgTransform.parse "rotate(100grad)")
      val mTurn = SvgTransform.toMatrix (SvgTransform.parse "rotate(0.25turn)")
      val mRad = SvgTransform.toMatrix (SvgTransform.parse "rotate(1.5707963267948966rad)")
      val mSingleScale = SvgTransform.toMatrix (SvgTransform.parse "scale(3)")
      val mSingleTrans = SvgTransform.toMatrix (SvgTransform.parse "translate(7)")
    in
      check ("empty -> identity", approxMat (1.0e~12, mEmpty, Geom2d.identity));
      check ("left-to-right: translate(10 0) scale(2) maps (3,0) -> (16,0)",
             approxPt (1.0e~12, Geom2d.applyPoint (mTS, p), Geom2d.pt (16.0, 0.0)));
      check ("left-to-right: scale(2) translate(10 0) maps (3,0) -> (26,0)",
             approxPt (1.0e~12, Geom2d.applyPoint (mST, p), Geom2d.pt (26.0, 0.0)));
      check ("rotate(90 10 10) fixes pivot (10,10) and maps (20,10) -> (10,20)",
             approxPt (1.0e~12, Geom2d.applyPoint (mPivot, Geom2d.pt (10.0, 10.0)), Geom2d.pt (10.0, 10.0))
             andalso approxPt (1.0e~12, Geom2d.applyPoint (mPivot, Geom2d.pt (20.0, 10.0)), Geom2d.pt (10.0, 20.0)));
      check ("4-transform chain matches M1*M2*M3*M4",
             approxMat (1.0e~12, mChain, expectedChain));
      check ("angle units deg/grad/turn/rad agree",
             approxMat (1.0e~12, mDeg, mGrad)
             andalso approxMat (1.0e~12, mDeg, mTurn)
             andalso approxMat (1.0e~12, mDeg, mRad));
      check ("scale(3) defaults sy = 3", approxMat (1.0e~12, mSingleScale, Geom2d.scale (3.0, 3.0)));
      check ("translate(7) defaults ty = 0", approxMat (1.0e~12, mSingleTrans, Geom2d.translate (7.0, 0.0)))
    end

  fun parseErrors () =
    let
      fun expectErr (label, s) =
        check ("rejects " ^ label, isSome (raisesTransformErr s))
    in
      expectErr ("unknown function", "skew(10)");
      expectErr ("missing paren", "translate 10 20");
      expectErr ("unclosed paren", "translate(10, 20");
      expectErr ("stray closing paren", "translate(10) )");
      expectErr ("translate 0 args", "translate()");
      expectErr ("translate 3 args", "translate(1, 2, 3)");
      expectErr ("scale 0 args", "scale()");
      expectErr ("scale 3 args", "scale(1, 2, 3)");
      expectErr ("rotate 0 args", "rotate()");
      expectErr ("rotate 2 args", "rotate(45 50)");
      expectErr ("rotate 4 args", "rotate(45 50 50 1)");
      expectErr ("skewX 0 args", "skewX()");
      expectErr ("skewX 2 args", "skewX(10 20)");
      expectErr ("skewY 2 args", "skewY(10 20)");
      expectErr ("matrix 5 args", "matrix(1 0 0 1 0)");
      expectErr ("matrix 7 args", "matrix(1 0 0 1 0 0 0)");
      expectErr ("translate em unit", "translate(10em)");
      expectErr ("translate percent unit", "translate(10%)");
      expectErr ("translate deg unit", "translate(10deg)");
      expectErr ("translate bogus unit px2", "translate(10px2)");
      expectErr ("rotate px unit", "rotate(45px)");
      expectErr ("rotate bogus unit deg2", "rotate(45deg2)");
      expectErr ("scale px unit", "scale(2px)");
      expectErr ("matrix px unit", "matrix(1 0 0 1 0 0px)");
      expectErr ("space before unit", "translate(10 px)");
      expectErr ("leading comma in list", ", translate(10)");
      expectErr ("trailing comma in list", "translate(10),");
      expectErr ("double comma in list", "translate(10),,rotate(45)");
      expectErr ("leading comma in args", "translate(, 10)");
      expectErr ("trailing comma in args", "translate(10, )");
      expectErr ("double comma in args", "translate(10,,20)");
      expectErr ("SML tilde", "translate(~10)");
      expectErr ("non-finite overflow", "translate(1e309)");
      expectErr ("rotate turn overflow", "rotate(1e308turn)");
      expectErr ("rotate rad overflow", "rotate(1e308rad)");
      expectErr ("skewX turn overflow", "skewX(1e308turn)");
      expectErr ("skewY rad overflow", "skewY(1e308rad)")
    end

  val tests =
    Test.describe "svg/transform"
      [Test.it "parse-svg11-and-css-units" parseSvg11AndCssUnits,
       Test.it "formatting-and-roundtrip" formattingAndRoundTrip,
       Test.it "matrix-composition" matrixComposition,
       Test.it "parse-errors" parseErrors]
end

structure SvgTransformTestsMain = Main (struct val name = "svg/transform" val tests = SvgTransformTests.tests end)
val () = SvgTransformTestsMain.main ()
