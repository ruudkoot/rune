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

  val tests =
    Test.describe "svg/validate"
      [Test.it "duplicate-id-and-dangling-ref" testDuplicateIdAndDanglingRef,
       Test.it "cycles-and-clippath-content-model" testCyclesAndClipPathContentModel,
       Test.it "svg11-profile-checks" testSvg11ProfileChecks,
       Test.it "svg2-profile-warnings" testSvg2ProfileWarnings]
end

structure SvgValidateTestsMain = Main (struct val name = "svg/validate" val tests = SvgValidateTests.tests end)
val () = SvgValidateTestsMain.main ()
