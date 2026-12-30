(* libraries: test/unit unicode encoding uri pretty compress xml xlink color geom2d css *)
(* M9 tests for SvgValidate: duplicate IDs, dangling local #id / url(#id) refs,
   reference cycles across <use>/<linearGradient>/<radialGradient>/<pattern>,
   <clipPath> restricted content model, SVG 1.1 profile errors & warnings, and
   SVG 2 removed 1.1 / pruned WD warnings. *)
structure SvgValidateTests =
struct
  val check = Expect.that

  fun hasDiag (sev : SvgValidate.severity, code : string, ds : SvgValidate.diagnostic list) : bool =
    List.exists (fn d => #severity d = sev andalso #code d = code) ds

  fun testDuplicateIdAndDanglingRef () =
    let
      val dDup =
        SvgBuild.doc {width = 50.0, height = 50.0} [
          SvgBuild.rect [SvgBuild.id "dup"] {x = 0.0, y = 0.0, width = 10.0, height = 10.0},
          SvgBuild.circle [SvgBuild.id "dup"] {cx = 20.0, cy = 20.0, r = 5.0}
        ]
      val dDangle =
        SvgBuild.doc {width = 50.0, height = 50.0} [
          SvgBuild.rect [SvgBuild.fillRef "noGrad", SvgBuild.clipPath "noClip"]
            {x = 0.0, y = 0.0, width = 10.0, height = 10.0},
          SvgBuild.use [] {href = "#noTarget", x = 0.0, y = 0.0}
        ]
      val dupDiags = SvgValidate.validate Svg.Svg2 dDup
      val dangleDiags = SvgValidate.validate Svg.Svg2 dDangle
    in
      check ("duplicate ID produces Error SVG-DUPLICATE-ID",
             hasDiag (SvgValidate.Error, "SVG-DUPLICATE-ID", dupDiags)
             andalso not (SvgValidate.isValid Svg.Svg2 dDup));
      check ("dangling refs produce 3 SVG-DANGLING-REF errors",
             List.length (List.filter (fn d => #code d = "SVG-DANGLING-REF" andalso #severity d = SvgValidate.Error) dangleDiags) = 3
             andalso not (SvgValidate.isValid Svg.Svg2 dDangle))
    end

  fun testCyclesAndClipPathContentModel () =
    let
      val dUseCycle =
        Svg.parse (String.concat [
          "<svg xmlns=\"http://www.w3.org/2000/svg\">",
          "<defs>",
          "<g id=\"a\"><use href=\"#b\"/></g>",
          "<g id=\"b\"><use href=\"#a\"/></g>",
          "</defs>",
          "<use href=\"#a\"/>",
          "</svg>"
        ])
      val dGradCycle =
        Svg.parse (String.concat [
          "<svg xmlns=\"http://www.w3.org/2000/svg\">",
          "<defs>",
          "<linearGradient id=\"lg1\" href=\"#lg2\"/>",
          "<linearGradient id=\"lg2\" href=\"#lg1\"/>",
          "<pattern id=\"p1\" href=\"#p1\"/>",
          "</defs>",
          "</svg>"
        ])
      val dBadClip =
        Svg.parse (String.concat [
          "<svg xmlns=\"http://www.w3.org/2000/svg\">",
          "<defs>",
          "<clipPath id=\"bad1\">",
          "<g><rect width=\"10\" height=\"10\"/></g>",
          "<svg width=\"10\" height=\"10\"/>",
          "<filter id=\"f1\"/>",
          "<defs/>",
          "</clipPath>",
          "<clipPath id=\"good1\">",
          "<rect width=\"10\" height=\"10\"/>",
          "<text x=\"0\" y=\"10\">ok</text>",
          "<title>Allowed</title>",
          "</clipPath>",
          "</defs>",
          "</svg>"
        ])
      val useDiags = SvgValidate.validate Svg.Svg2 dUseCycle
      val gradDiags = SvgValidate.validate Svg.Svg2 dGradCycle
      val clipDiags = SvgValidate.validate Svg.Svg2 dBadClip
    in
      check ("<use> mutual cycle triggers SVG-REF-CYCLE",
             hasDiag (SvgValidate.Error, "SVG-REF-CYCLE", useDiags)
             andalso not (SvgValidate.isValid Svg.Svg2 dUseCycle));
      check ("<linearGradient> and <pattern> cycles trigger SVG-REF-CYCLE",
             List.length (List.filter (fn d => #code d = "SVG-REF-CYCLE") gradDiags) >= 2
             andalso not (SvgValidate.isValid Svg.Svg2 dGradCycle));
      check ("<clipPath> forbids <g>, <svg>, <filter>, <defs> (4 errors)",
             List.length (List.filter (fn d => #code d = "SVG-CLIPPATH-CHILD" andalso #severity d = SvgValidate.Error) clipDiags) = 4
             andalso not (SvgValidate.isValid Svg.Svg2 dBadClip))
    end

  fun testSvg11ProfileChecks () =
    let
      val dSvg2Features =
        Svg.parse (String.concat [
          "<svg xmlns=\"http://www.w3.org/2000/svg\">",
          "<defs>",
          "<marker id=\"m1\" orient=\"auto-start-reverse\"><path d=\"M 0 0 L 4 2 L 0 4 Z\" fill=\"context-stroke\"/></marker>",
          "<filter id=\"f1\"><feDropShadow dx=\"2\" dy=\"2\" stdDeviation=\"2\"/></filter>",
          "<radialGradient id=\"rg1\" cx=\"0.5\" cy=\"0.5\" r=\"0.5\" fr=\"0.1\"/>",
          "</defs>",
          "<rect width=\"10\" height=\"10\" paint-order=\"stroke fill\" vector-effect=\"non-scaling-stroke\"/>",
          "<text><textPath path=\"M 0 0 L 20 0\">Curved</textPath></text>",
          "</svg>"
        ])
      val d11 = SvgValidate.validate Svg.Svg1_1 dSvg2Features
      val d2 = SvgValidate.validate Svg.Svg2 dSvg2Features
      (* Warning-only SVG 1.1 document (vector-effect only) is still isValid = true *)
      val dWarnOnly =
        SvgBuild.doc {width = 20.0, height = 20.0} [
          SvgBuild.rect [SvgBuild.nonScalingStroke] {x = 0.0, y = 0.0, width = 10.0, height = 10.0}
        ]
      val warnDiags = SvgValidate.validate Svg.Svg1_1 dWarnOnly
    in
      check ("Svg1_1 flags context-paint error", hasDiag (SvgValidate.Error, "SVG11-CONTEXT-PAINT", d11));
      check ("Svg1_1 flags auto-start-reverse error", hasDiag (SvgValidate.Error, "SVG11-MARKER-ORIENT", d11));
      check ("Svg1_1 flags paint-order error", hasDiag (SvgValidate.Error, "SVG11-PAINT-ORDER", d11));
      check ("Svg1_1 flags feDropShadow error", hasDiag (SvgValidate.Error, "SVG11-FE-DROPSHADOW", d11));
      check ("Svg1_1 flags textPath path error", hasDiag (SvgValidate.Error, "SVG11-TEXTPATH-PATH", d11));
      check ("Svg1_1 flags radialGradient fr error", hasDiag (SvgValidate.Error, "SVG11-RADIAL-FR", d11));
      check ("Svg1_1 warns on non-scaling-stroke", hasDiag (SvgValidate.Warning, "SVG11-VECTOR-EFFECT", d11));
      check ("same document is valid under Svg2", SvgValidate.isValid Svg.Svg2 dSvg2Features andalso List.null d2);
      check ("warning-only document still satisfies isValid",
             hasDiag (SvgValidate.Warning, "SVG11-VECTOR-EFFECT", warnDiags)
             andalso SvgValidate.isValid Svg.Svg1_1 dWarnOnly)
    end

  fun testSvg2ProfileWarnings () =
    let
      val dLegacy =
        Svg.parse (String.concat [
          "<svg xmlns=\"http://www.w3.org/2000/svg\">",
          "<font id=\"fnt\"><glyph unicode=\"a\"/></font>",
          "<cursor id=\"cur\"/>",
          "<text><tref/><altGlyph>A</altGlyph></text>",
          "<meshgradient id=\"mg\"/>",
          "<hatch id=\"ht\"/>",
          "<solidcolor id=\"sc\"/>",
          "</svg>"
        ])
      val d2 = SvgValidate.validate Svg.Svg2 dLegacy
      val removedCount =
        List.length (List.filter (fn d => #severity d = SvgValidate.Warning andalso #code d = "SVG2-REMOVED-11") d2)
      val prunedCount =
        List.length (List.filter (fn d => #severity d = SvgValidate.Warning andalso #code d = "SVG2-PRUNED-WD") d2)
    in
      check ("Svg2 warns on all 5 removed SVG 1.1 elements", removedCount = 5);
      check ("Svg2 warns on all 3 pruned WD elements", prunedCount = 3);
      check ("warnings do not make isValid false", SvgValidate.isValid Svg.Svg2 dLegacy)
    end

  fun testAuditRegressions () =
    let
      (* 1. Cycles through clipPath, mask, filter/feImage, pattern fill, marker, textPath *)
      val dClipCycle =
        Svg.parse "<svg xmlns=\"http://www.w3.org/2000/svg\"><defs><clipPath id=\"c1\"><rect clip-path=\"url(#c1)\" width=\"10\" height=\"10\"/></clipPath></defs></svg>"
      val dMaskCycle =
        Svg.parse "<svg xmlns=\"http://www.w3.org/2000/svg\"><defs><mask id=\"m1\"><rect mask=\"url(#m2)\" width=\"10\" height=\"10\"/></mask><mask id=\"m2\"><rect mask=\"url(#m1)\" width=\"10\" height=\"10\"/></mask></defs></svg>"
      val dFilterCycle =
        Svg.parse "<svg xmlns=\"http://www.w3.org/2000/svg\"><defs><filter id=\"f1\"><feImage href=\"#g1\"/></filter></defs><g id=\"g1\" filter=\"url(#f1)\"><rect width=\"10\" height=\"10\"/></g></svg>"
      val dPatFillCycle =
        Svg.parse "<svg xmlns=\"http://www.w3.org/2000/svg\"><defs><pattern id=\"p1\" width=\"10\" height=\"10\"><rect fill=\"url(#p1)\" width=\"10\" height=\"10\"/></pattern></defs></svg>"
      val dMarkerCycle =
        Svg.parse "<svg xmlns=\"http://www.w3.org/2000/svg\"><defs><marker id=\"mk1\"><path marker-end=\"url(#mk1)\" d=\"M 0 0 L 10 10\"/></marker></defs></svg>"
      val dTextPathCycle =
        Svg.parse "<svg xmlns=\"http://www.w3.org/2000/svg\"><text id=\"t1\"><textPath href=\"#t1\">hi</textPath></text></svg>"

      (* 2. Benign nested <defs> inside filtered <g> has NO false positive *)
      val dBenignDefs =
        Svg.parse (String.concat [
          "<svg xmlns=\"http://www.w3.org/2000/svg\" id=\"root\">",
          "<g id=\"panel\" filter=\"url(#f1)\">",
          "<defs><filter id=\"f1\"><feGaussianBlur stdDeviation=\"2\"/></filter></defs>",
          "<rect width=\"10\" height=\"10\"/>",
          "</g>",
          "</svg>"
        ])

      (* 3. Negative viewBox width/height flagged as Error SVG-VIEWBOX; 0 width/height valid *)
      val dNegRootVb =
        Svg.parse "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 -10 20\"/>"
      val dNegSymVb =
        Svg.parse "<svg xmlns=\"http://www.w3.org/2000/svg\"><defs><symbol id=\"s1\" viewBox=\"0 0 10 -5\"/></defs></svg>"
      val dZeroVb =
        Svg.parse "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 0 20\"><defs><symbol id=\"s1\" viewBox=\"0 0 10 0\"/></defs></svg>"

      (* 4. 1600-deep <g> tree validates iteratively and detects deep cycle *)
      fun buildDeepG (0, acc) = acc
        | buildDeepG (k, acc) =
            buildDeepG (k - 1, Svg.Group {common = Svg.emptyCommon, children = [acc]})
      val deepOk =
        SvgBuild.doc {width = 20.0, height = 20.0} [
          buildDeepG (1600, SvgBuild.rect [SvgBuild.id "leaf"] {x = 0.0, y = 0.0, width = 5.0, height = 5.0})
        ]
      val deepCycle =
        SvgBuild.doc {width = 20.0, height = 20.0} [
          SvgBuild.g [SvgBuild.id "outer"] [
            buildDeepG (1600, SvgBuild.use [] {href = "#outer", x = 0.0, y = 0.0})
          ]
        ]
    in
      check ("clipPath self-cycle triggers SVG-REF-CYCLE",
             hasDiag (SvgValidate.Error, "SVG-REF-CYCLE", SvgValidate.validate Svg.Svg2 dClipCycle));
      check ("mask mutual cycle triggers SVG-REF-CYCLE",
             hasDiag (SvgValidate.Error, "SVG-REF-CYCLE", SvgValidate.validate Svg.Svg2 dMaskCycle));
      check ("filter/feImage mutual cycle triggers SVG-REF-CYCLE",
             hasDiag (SvgValidate.Error, "SVG-REF-CYCLE", SvgValidate.validate Svg.Svg2 dFilterCycle));
      check ("pattern fill self-cycle triggers SVG-REF-CYCLE",
             hasDiag (SvgValidate.Error, "SVG-REF-CYCLE", SvgValidate.validate Svg.Svg2 dPatFillCycle));
      check ("marker self-cycle triggers SVG-REF-CYCLE",
             hasDiag (SvgValidate.Error, "SVG-REF-CYCLE", SvgValidate.validate Svg.Svg2 dMarkerCycle));
      check ("textPath self-cycle triggers SVG-REF-CYCLE",
             hasDiag (SvgValidate.Error, "SVG-REF-CYCLE", SvgValidate.validate Svg.Svg2 dTextPathCycle));
      check ("benign nested <defs> inside filtered <g> has no false cycle",
             SvgValidate.isValid Svg.Svg2 dBenignDefs);
      check ("negative root viewBox width triggers SVG-VIEWBOX Error",
             hasDiag (SvgValidate.Error, "SVG-VIEWBOX", SvgValidate.validate Svg.Svg2 dNegRootVb)
             andalso not (SvgValidate.isValid Svg.Svg2 dNegRootVb));
      check ("negative symbol viewBox height triggers SVG-VIEWBOX Error",
             hasDiag (SvgValidate.Error, "SVG-VIEWBOX", SvgValidate.validate Svg.Svg2 dNegSymVb)
             andalso not (SvgValidate.isValid Svg.Svg2 dNegSymVb));
      check ("zero viewBox width/height remains valid per SVG spec",
             SvgValidate.isValid Svg.Svg2 dZeroVb);
      check ("1600-deep valid <g> tree validates cleanly",
             SvgValidate.isValid Svg.Svg2 deepOk);
      check ("1600-deep cyclic <g> -> <use> triggers SVG-REF-CYCLE",
             hasDiag (SvgValidate.Error, "SVG-REF-CYCLE", SvgValidate.validate Svg.Svg2 deepCycle))
    end

  val tests =
    Test.describe "svg/validate"
      [Test.it "duplicate-id-and-dangling-ref" testDuplicateIdAndDanglingRef,
       Test.it "cycles-and-clippath-content-model" testCyclesAndClipPathContentModel,
       Test.it "svg11-profile-checks" testSvg11ProfileChecks,
       Test.it "svg2-profile-warnings" testSvg2ProfileWarnings,
       Test.it "audit-regressions" testAuditRegressions]
end

structure SvgValidateTestsMain = Main (struct val name = "svg/validate" val tests = SvgValidateTests.tests end)
val () = SvgValidateTestsMain.main ()
