(* libraries: test/unit binary collections encoding unicode compress geom2d opentype *)
(* Unit tests for ISO/IEC 14496-22 section 6.3.6 OpenTypeMath binary table
   builder and reader (docs/plans/lib/mathml.md, M1). *)
structure OpenTypeMathTests =
struct
  val check = Expect.that

  fun testRoundtripAndFallback () =
    let
      val fb = OpenTypeMath.fallbackConstants 1000
      val rawMath = OpenTypeMath.buildMathTable {
        constants = fb,
        italicsCorrections = [(1, 120), (5, 85)],
        topAccents = [(1, 350), (5, 410)],
        vertVariants = [
          (10, [(11, 1200), (12, 1800)], [(13, 0, 200, 500, false), (14, 150, 150, 400, true), (15, 200, 0, 500, false)])
        ],
        minConnectorOverlap = 75
      }
      val baseFont = OpenTypeOutline.createTrueType {
        familyName = "MathTest", styleName = "Regular", postScriptName = "MathTest-Regular",
        unitsPerEm = 1000, ascender = 800, descender = ~200, lineGap = 0, glyphs = []
      }
      val fontWithMath = OpenType.withRawTable (baseFont, "MATH", rawMath)
      val mt = OpenTypeMath.readMathTable fontWithMath
      val c = OpenTypeMath.constants mt
      val vc = OpenTypeMath.verticalConstruction (mt, 10)
    in
      check ("hasMathTable detects absence and presence",
             not (OpenTypeMath.hasMathTable baseFont) andalso OpenTypeMath.hasMathTable fontWithMath);
      check ("MathConstants roundtrip",
             #scriptPercentScaleDown c = 70
             andalso #axisHeight c = 250
             andalso #fractionRuleThickness c = 40
             andalso #radicalDegreeBottomRaisePercent c = 60);
      check ("MathItalicsCorrectionInfo & MathTopAccentAttachment lookup",
             OpenTypeMath.italicCorrection (mt, 1) = SOME 120
             andalso OpenTypeMath.italicCorrection (mt, 5) = SOME 85
             andalso OpenTypeMath.italicCorrection (mt, 2) = NONE
             andalso OpenTypeMath.topAccentAttachment (mt, 1) = SOME 350
             andalso OpenTypeMath.topAccentAttachment (mt, 5) = SOME 410);
      check ("MathVariants vertical construction + glyph assembly + minConnectorOverlap",
             OpenTypeMath.minConnectorOverlap mt = 75
             andalso (case vc of
                        SOME {variants, assembly = SOME {parts, ...}} =>
                          length variants = 2 andalso length parts = 3 andalso #isExtender (List.nth (parts, 1))
                      | _ => false))
    end

  val tests =
    Test.describe "opentype/math_table"
      [Test.it "roundtrip-and-fallback" testRoundtripAndFallback]
end

structure OpenTypeMathMain = Main (struct val name = "opentype/math_table" val tests = OpenTypeMathTests.tests end)
val () = OpenTypeMathMain.main ()
