(* libraries: test/unit unicode encoding uri pretty compress xml xlink color geom2d css *)
(* M9 tests for SvgEdit exact analytical bounding boxes: tight transformed
   curves (rotated circle/ellipse/cubic), stroke & non-scaling-stroke expansion,
   nested <svg> viewBoxMatrix, <symbol>/<use> instantiation & cycle breaking,
   <use> exponential DAG bomb guard, display="none" & <defs> exclusion,
   optional textMeasurer / heuristicTextMeasurer, and fitViewBox. *)
structure SvgBoundsTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun checkBox (label : string, eps : real, bb : Geom2d.bbox, minX, minY, maxX, maxY) =
    check (label,
      case bb of
        Geom2d.EmptyBox => false
      | Geom2d.Box b =>
          approx (eps, #minX b, minX)
          andalso approx (eps, #minY b, minY)
          andalso approx (eps, #maxX b, maxX)
          andalso approx (eps, #maxY b, maxY))

  fun testExactTransformedCurves () =
    let
      (* Circle of radius 10 rotated 45 deg: exact tight bounds MUST be [-10, 10] x [-10, 10],
         NOT the loose rotated AABB [-14.142, 14.142]! *)
      val dRotCircle =
        SvgBuild.doc {width = 100.0, height = 100.0} [
          SvgBuild.circle [SvgBuild.rotate 45.0] {cx = 0.0, cy = 0.0, r = 10.0}
        ]
      (* Ellipse (rx=20, ry=10) rotated 30 deg:
         maxX = sqrt((20 cos 30)^2 + (10 sin 30)^2) = sqrt(300 + 25) = sqrt(325)
         maxY = sqrt((20 sin 30)^2 + (10 cos 30)^2) = sqrt(100 + 75) = sqrt(175) *)
      val dRotEllipse =
        SvgBuild.doc {width = 100.0, height = 100.0} [
          SvgBuild.ellipse [SvgBuild.rotate 30.0] {cx = 0.0, cy = 0.0, rx = 20.0, ry = 10.0}
        ]
      val exMaxX = Math.sqrt 325.0
      val exMaxY = Math.sqrt 175.0
      (* Quadratic Bezier M 0 0 Q 50 100 100 0 -> tight apex at y = 50, NOT control point y = 100! *)
      val dQuad =
        SvgBuild.doc {width = 100.0, height = 100.0} [
          SvgBuild.path [] (SvgPath.parse "M 0 0 Q 50 100 100 0")
        ]
    in
      checkBox ("rotated circle has exact tight bounds [-10,10]^2",
                1.0e~6, SvgEdit.bounds dRotCircle, ~10.0, ~10.0, 10.0, 10.0);
      checkBox ("rotated ellipse has exact analytical extrema",
                1.0e~6, SvgEdit.bounds dRotEllipse, ~exMaxX, ~exMaxY, exMaxX, exMaxY);
      checkBox ("quadratic Bezier has exact apex at y=50",
                1.0e~9, SvgEdit.bounds dQuad, 0.0, 0.0, 100.0, 50.0)
    end

  fun testStrokeAndNestedViewBox () =
    let
      val dStroke =
        SvgBuild.doc {width = 100.0, height = 100.0} [
          SvgBuild.rect [SvgBuild.scale (2.0, 3.0), SvgBuild.strokeColor Color.black, SvgBuild.strokeWidth 4.0]
            {x = 10.0, y = 10.0, width = 10.0, height = 10.0}
        ]
      val dNonScaling =
        SvgBuild.doc {width = 100.0, height = 100.0} [
          SvgBuild.rect [SvgBuild.scale (2.0, 3.0), SvgBuild.strokeColor Color.black,
                         SvgBuild.strokeWidth 4.0, SvgBuild.nonScalingStroke]
            {x = 10.0, y = 10.0, width = 10.0, height = 10.0}
        ]
      val strokeCfg : SvgEdit.bounds_config = {
        includeStroke = true, dpi = 96.0, maxUseExpansion = 10000, maxRefDepth = 64, textMeasurer = NONE
      }
      (* Nested <svg x=10 y=20 width=100 height=100 viewBox="0 0 50 50"> scales 2x and shifts (10,20) *)
      val dNested =
        Svg.parse (String.concat [
          "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"200\" height=\"200\">",
          "<svg x=\"10\" y=\"20\" width=\"100\" height=\"100\" viewBox=\"0 0 50 50\">",
          "<rect x=\"5\" y=\"10\" width=\"10\" height=\"15\"/>",
          "</svg>",
          "<image x=\"150\" y=\"0\" width=\"20\" height=\"10\" href=\"#img\"/>",
          "</svg>"
        ])
    in
      (* Geometry only: [20, 40] x [30, 60] *)
      checkBox ("geometry-only scaled rect", 1.0e~9, SvgEdit.bounds dStroke, 20.0, 30.0, 40.0, 60.0);
      (* Scaled stroke (hw=2): dx=4, dy=6 -> [16, 44] x [24, 66] *)
      checkBox ("includeStroke scales half-width by CTM", 1.0e~9, SvgEdit.boundsWith strokeCfg dStroke, 16.0, 24.0, 44.0, 66.0);
      (* NonScalingStroke (hw=2): unscaled dx=2, dy=2 -> [18, 42] x [28, 62] *)
      checkBox ("includeStroke respects non-scaling-stroke", 1.0e~9, SvgEdit.boundsWith strokeCfg dNonScaling, 18.0, 28.0, 42.0, 62.0);
      (* Nested <svg>: rect [5,15]x[10,25] -> *2 + (10,20) = [20,40]x[40,70]; image [150,170]x[0,10]
         Union: [20, 170] x [0, 70] *)
      checkBox ("nested <svg> viewBoxMatrix + <image>", 1.0e~9, SvgEdit.bounds dNested, 20.0, 0.0, 170.0, 70.0)
    end

  fun testNonRenderedUseCyclesAndBomb () =
    let
      val dHiddenAndUse =
        Svg.parse (String.concat [
          "<svg xmlns=\"http://www.w3.org/2000/svg\">",
          "<defs><rect id=\"r\" x=\"0\" y=\"0\" width=\"10\" height=\"5\"/></defs>",
          "<symbol id=\"sym\" viewBox=\"0 0 10 10\"><rect x=\"0\" y=\"0\" width=\"10\" height=\"10\"/></symbol>",
          "<clipPath id=\"cp\"><rect x=\"0\" y=\"0\" width=\"999\" height=\"999\"/></clipPath>",
          "<mask id=\"mk\"><rect x=\"0\" y=\"0\" width=\"999\" height=\"999\"/></mask>",
          "<marker id=\"mr\"><rect x=\"0\" y=\"0\" width=\"999\" height=\"999\"/></marker>",
          "<pattern id=\"pt\"><rect x=\"0\" y=\"0\" width=\"999\" height=\"999\"/></pattern>",
          "<g display=\"none\"><rect x=\"0\" y=\"0\" width=\"999\" height=\"999\"/></g>",
          "<use href=\"#r\" x=\"10\" y=\"20\"/>",
          "<use href=\"#sym\" x=\"50\" y=\"0\" width=\"20\" height=\"20\"/>",
          "</svg>"
        ])
      (* Cycle: #a -> #b -> #a must terminate without infinite recursion *)
      val dCycle =
        Svg.parse (String.concat [
          "<svg xmlns=\"http://www.w3.org/2000/svg\">",
          "<g id=\"a\"><rect x=\"0\" y=\"0\" width=\"10\" height=\"10\"/><use href=\"#b\" x=\"5\" y=\"0\"/></g>",
          "<defs><g id=\"b\"><use href=\"#a\" x=\"5\" y=\"0\"/></g></defs>",
          "</svg>"
        ])
      (* Exponential DAG bomb: 2^22 = 4,194,304 virtual instances in 25 lines *)
      fun buildDagBomb (levels : int) : Svg.document =
        let
          fun mkLevel 0 =
                SvgBuild.g [SvgBuild.id "n0"]
                  [SvgBuild.rect [] {x = 0.0, y = 0.0, width = 1.0, height = 1.0}]
            | mkLevel k =
                let val prev = "#n" ^ Int.toString (k - 1)
                in
                  SvgBuild.g [SvgBuild.id ("n" ^ Int.toString k)] [
                    SvgBuild.use [] {href = prev, x = 0.0, y = 0.0},
                    SvgBuild.use [] {href = prev, x = 1.0, y = 0.0}
                  ]
                end
          val defsList = List.tabulate (levels + 1, mkLevel)
        in
          SvgBuild.doc {width = 100.0, height = 100.0} [
            SvgBuild.defs defsList,
            SvgBuild.use [] {href = "#n" ^ Int.toString levels, x = 0.0, y = 0.0}
          ]
        end
      val bomb = buildDagBomb 22
      val bombStopped =
        (ignore (SvgEdit.bounds bomb); false)
        handle Svg.SvgError {code = "USE-EXPANSION-LIMIT", ...} => true
    in
      (* #r at [10,20]x[20,25], #sym at [50,70]x[0,20] -> union [10,70]x[0,25] *)
      checkBox ("non-rendered containers ignored; <use> #r & #sym included",
                1.0e~9, SvgEdit.bounds dHiddenAndUse, 10.0, 0.0, 70.0, 25.0);
      checkBox ("cyclic <use> terminates cleanly with exact base bounds",
                1.0e~9, SvgEdit.bounds dCycle, 0.0, 0.0, 10.0, 10.0);
      check ("2^22 <use> DAG bomb stopped with USE-EXPANSION-LIMIT", bombStopped)
    end

  fun testTextMeasurerAndFitViewBox () =
    let
      val dText =
        SvgBuild.doc {width = 200.0, height = 100.0} [
          SvgBuild.text [SvgBuild.fontSize 10.0, SvgBuild.anchorMiddle] {x = 50.0, y = 40.0} "Hello"
        ]
      val cfgHeur : SvgEdit.bounds_config = {
        includeStroke = false, dpi = 96.0, maxUseExpansion = 10000, maxRefDepth = 64,
        textMeasurer = SOME SvgEdit.heuristicTextMeasurer
      }
      (* "Hello" = 5 chars * 0.6 * 10 = 30px wide; AnchorMiddle -> [-15, 15] around x=50 => [35, 65]
         ascent = 8, descent = 2 around y=40 => [32, 42] *)
      val fitted = SvgEdit.fitViewBox {padding = 5.0, config = cfgHeur} dText
    in
      check ("bounds ignores <text> when textMeasurer = NONE",
             case SvgEdit.bounds dText of Geom2d.EmptyBox => true | Geom2d.Box _ => false);
      checkBox ("heuristicTextMeasurer computes anchorMiddle box",
                1.0e~9, SvgEdit.boundsWith cfgHeur dText, 35.0, 32.0, 65.0, 42.0);
      check ("fitViewBox updates viewBox and sized width/height with padding",
             case (#viewBox (#root fitted), #width (#root fitted), #height (#root fitted)) of
               (SOME vb, SOME (CssValue.DimLen (w, CssValue.Px)), SOME (CssValue.DimLen (h, CssValue.Px))) =>
                 approx (1e~9, #minX vb, 30.0) andalso approx (1e~9, #minY vb, 27.0)
                 andalso approx (1e~9, #width vb, 40.0) andalso approx (1e~9, #height vb, 20.0)
                 andalso approx (1e~9, w, 40.0) andalso approx (1e~9, h, 20.0)
             | _ => false)
    end

  fun testAuditRegressions () =
    let
      (* 1. <use> -> <symbol> with width=0 or negative width produces EmptyBox *)
      val dUseZeroSym =
        Svg.parse (String.concat [
          "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"100\" height=\"100\">",
          "<defs><symbol id=\"s1\" viewBox=\"0 0 10 10\"><rect width=\"10\" height=\"10\"/></symbol></defs>",
          "<use href=\"#s1\" width=\"0\" height=\"10\"/>",
          "</svg>"
        ])
      val dUseNegSym =
        Svg.parse (String.concat [
          "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"100\" height=\"100\">",
          "<defs><symbol id=\"s1\" viewBox=\"0 0 10 10\"><rect width=\"10\" height=\"10\"/></symbol></defs>",
          "<use href=\"#s1\" width=\"-5\" height=\"10\"/>",
          "</svg>"
        ])

      (* 2. <use> -> nested <svg> overrides width/height *)
      val dUseSvg =
        Svg.parse (String.concat [
          "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"100\" height=\"100\">",
          "<defs><svg id=\"inner\" width=\"10\" height=\"10\" viewBox=\"0 0 10 10\"><rect width=\"10\" height=\"10\"/></svg></defs>",
          "<use href=\"#inner\" x=\"5\" y=\"10\" width=\"40\" height=\"20\"/>",
          "</svg>"
        ])
      val dUseSvgZero =
        Svg.parse (String.concat [
          "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"100\" height=\"100\">",
          "<defs><svg id=\"inner\" width=\"10\" height=\"10\" viewBox=\"0 0 10 10\"><rect width=\"10\" height=\"10\"/></svg></defs>",
          "<use href=\"#inner\" width=\"0\" height=\"20\"/>",
          "</svg>"
        ])

      (* 3. fitViewBox rejects NaN and +inf padding *)
      val baseDoc =
        SvgBuild.doc {width = 50.0, height = 50.0} [
          SvgBuild.rect [] {x = 1.0, y = 2.0, width = 10.0, height = 20.0}
        ]
      val nanRejected =
        (ignore (SvgEdit.fitViewBox {padding = 0.0 / 0.0, config = SvgEdit.defaultBoundsConfig} baseDoc); false)
        handle Svg.SvgError {code = "NON-FINITE-NUMBER", ...} => true
      val infRejected =
        (ignore (SvgEdit.fitViewBox {padding = Real.posInf, config = SvgEdit.defaultBoundsConfig} baseDoc); false)
        handle Svg.SvgError {code = "NON-FINITE-NUMBER", ...} => true

      (* 4. 1600-deep <g> tree computes exact bounds iteratively *)
      fun buildDeepG (0, acc) = acc
        | buildDeepG (k, acc) =
            buildDeepG (k - 1, Svg.Group {common = Svg.emptyCommon, children = [acc]})
      val deepDoc =
        SvgBuild.doc {width = 100.0, height = 100.0} [
          buildDeepG (1600, SvgBuild.rect [] {x = 3.0, y = 4.0, width = 10.0, height = 20.0})
        ]
    in
      check ("<use> to <symbol> with width=0 returns EmptyBox",
             case SvgEdit.bounds dUseZeroSym of Geom2d.EmptyBox => true | Geom2d.Box _ => false);
      check ("<use> to <symbol> with negative width returns EmptyBox",
             case SvgEdit.bounds dUseNegSym of Geom2d.EmptyBox => true | Geom2d.Box _ => false);
      checkBox ("<use> to nested <svg> overrides width/height (xMidYMid meet scales 10x10 into 40x20 -> 20x20 centered at x=15..35)",
                1.0e~9, SvgEdit.bounds dUseSvg, 15.0, 10.0, 35.0, 30.0);
      check ("<use> to nested <svg> with width=0 returns EmptyBox",
             case SvgEdit.bounds dUseSvgZero of Geom2d.EmptyBox => true | Geom2d.Box _ => false);
      check ("fitViewBox rejects NaN padding", nanRejected);
      check ("fitViewBox rejects +inf padding", infRejected);
      checkBox ("1600-deep <g> tree bounds matches leaf rect",
                1.0e~9, SvgEdit.bounds deepDoc, 3.0, 4.0, 13.0, 24.0)
    end

  val tests =
    Test.describe "svg/bounds"
      [Test.it "exact-transformed-curves" testExactTransformedCurves,
       Test.it "stroke-and-nested-viewbox" testStrokeAndNestedViewBox,
       Test.it "non-rendered-use-cycles-and-bomb" testNonRenderedUseCyclesAndBomb,
       Test.it "text-measurer-and-fit-viewbox" testTextMeasurerAndFitViewBox,
       Test.it "audit-regressions" testAuditRegressions]
end

structure SvgBoundsTestsMain = Main (struct val name = "svg/bounds" val tests = SvgBoundsTests.tests end)
val () = SvgBoundsTestsMain.main ()
