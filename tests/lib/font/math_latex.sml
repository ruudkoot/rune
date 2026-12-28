(* libraries: test/unit unicode color geom2d opentype icc image font *)
(* FontMath unit tests: LaTeX math parsing, OpenType MATH table & Knuth
   Appendix G layout, 8-state cramped style lattice, 8x8 mu-spacing, unary +/-
   demotion (-x, f(-x), x=-1, 2^{-k}), script Bin/Rel glue collapse (2^{n-1}),
   fractions, radicals, stacked limits vs side scripts, extensible delimiters,
   matrices, ssty/dtls substitutions, \text{...} paired prose shaping, and
   toOutlinesPt vector export. *)
structure FontMathTests =
struct
  val check = Expect.that

  fun cfg (st : FontMath.math_style) = {
    typeface = FontBook.latinModernPair,
    sizePt = 12.0,
    style = st
  }

  fun extractGlyphs (b : FontMath.math_box) =
    List.mapPartial (fn FontMath.MathGlyph g => SOME g | FontMath.MathRule _ => NONE) (#prims b)

  fun extractRules (b : FontMath.math_box) =
    List.mapPartial (fn FontMath.MathRule r => SOME r | FontMath.MathGlyph _ => NONE) (#prims b)

  fun testParserCoverage () =
    let
      val astFrac = FontMath.parseLatex "\\frac{a+b}{c-d}"
      val astSqrt = FontMath.parseLatex "\\sqrt[3]{x^2 + 1}"
      val astDelim = FontMath.parseLatex "\\left( \\frac{1}{n} \\right]"
      val astMat = FontMath.parseLatex "\\begin{pmatrix} a & b \\\\ c & d \\end{pmatrix}"
      val astAcc = FontMath.parseLatex "\\widehat{x} + \\overline{y} + \\vec{v}"
      val astLim = FontMath.parseLatex "\\sum\\limits_{i=1}^{n} x_i"
      val astFont = FontMath.parseLatex "\\mathbf{A} \\mathbb{R} \\mathrm{d}x \\text{ for all } x"
      val astErr =
        (ignore (FontMath.parseLatex "\\frac{a}"); false)
        handle FontMath.MathParseError _ => true
      val astUnmatched =
        (ignore (FontMath.parseLatex "\\left( x + 1"); false)
        handle FontMath.MathParseError _ => true
    in
      check ("parseLatex parses \\frac", case astFrac of FontMath.MFrac _ => true | _ => false);
      check ("parseLatex parses \\sqrt[3]{...}",
             case astSqrt of FontMath.MSqrt {index = SOME _, ...} => true | _ => false);
      check ("parseLatex parses \\left( ... \\right]",
             case astDelim of FontMath.MDelim {left = "(", right = "]", ...} => true | _ => false);
      check ("parseLatex parses pmatrix 2x2",
             case astMat of FontMath.MMatrix {left = "(", right = ")", rows = [_, _]} => true | _ => false);
      check ("parseLatex parses accents", case astAcc of FontMath.MRow _ => true | _ => false);
      check ("parseLatex parses \\sum\\limits_{...}^{...}",
             case astLim of
               FontMath.MRow (FontMath.MScript {base = FontMath.MOp {limits = SOME true, ...}, ...} :: _) => true
             | _ => false);
      check ("parseLatex parses font styles and \\text{...}",
             case astFont of FontMath.MRow _ => true | _ => false);
      check ("parseLatex raises MathParseError on missing \\frac denominator", astErr);
      check ("parseLatex raises MathParseError on unclosed \\left", astUnmatched)
    end

  fun testSpacingUnaryDemotionAndCrampedLattice () =
    let
      val book = FontBook.default ()
      (* Binary minus vs unary minus *)
      val binMinus = FontMath.typeset (book, cfg FontMath.TextStyle) "a - b"
      val unaryStart = FontMath.typeset (book, cfg FontMath.TextStyle) "-x"
      val unaryParen = FontMath.typeset (book, cfg FontMath.TextStyle) "f(-x)"
      val unaryRel = FontMath.typeset (book, cfg FontMath.TextStyle) "x = -1"

      (* Measure gap between '-' and 'x' in "-x" vs between '-' and 'b' in "a - b" *)
      fun glyphXs b = List.map #xPt (extractGlyphs b)
      val xsBin = glyphXs binMinus (* [a, -, b] *)
      val xsUn = glyphXs unaryStart (* [-, x] *)
      val gBinMinus = List.nth (extractGlyphs binMinus, 1)
      val gapBinAfterMinus =
        (List.nth (xsBin, 2) - List.nth (xsBin, 1))
        - (List.nth (xsUn, 1) - List.nth (xsUn, 0))
      (* In "a - b", '-' has 4 mu (~2.67pt at 12pt) after it; in "-x", '-' is demoted to Ord (0 mu) *)

      (* Script style Bin glue collapse: 2^{n-1} vs text style n-1 *)
      val textSub = FontMath.typeset (book, cfg FontMath.TextStyle) "n - 1"
      val scriptSub = FontMath.typeset (book, cfg FontMath.ScriptStyle) "n - 1"
      val powSub = FontMath.typeset (book, cfg FontMath.TextStyle) "2^{n-1}"
      val gsTextSub = extractGlyphs textSub
      val gsScriptSub = extractGlyphs scriptSub
      (* Ratio of (x[2] - x[0]) / sizePt should be smaller in ScriptStyle because 8 mu glue collapses! *)
      val normTextSpan = (#xPt (List.nth (gsTextSub, 2)) - #xPt (List.nth (gsTextSub, 0))) / #sizePt (List.hd gsTextSub)
      val normScriptSpan = (#xPt (List.nth (gsScriptSub, 2)) - #xPt (List.nth (gsScriptSub, 0))) / #sizePt (List.hd gsScriptSub)

      (* Cramped style lattice: superscript inside denominator of \frac{1}{x^2} sits lower than in x^2 *)
      val uncrampedSup = FontMath.typeset (book, cfg FontMath.TextStyle) "x^2"
      val crampedDen = FontMath.typeset (book, cfg FontMath.DisplayStyle) "\\frac{1}{x^2}"
      val uncrampedY = #yPt (List.nth (extractGlyphs uncrampedSup, 1))
      (* Inside \frac{1}{x^2} in DisplayStyle, denominator is TextStyle Cramped (T'):
         find 'x' and '2' in denominator (both have yPt < 0, and delta y = y('2') - y('x')) *)
      val denGs = List.filter (fn g => #yPt g < 0.0) (extractGlyphs crampedDen)
      val crampedDeltaY =
        case denGs of
          gx :: g2 :: _ => #yPt g2 - #yPt gx
        | _ => 999.0
      val _ = (unaryParen, unaryRel, gBinMinus, powSub)
    in
      check ("binary 'a - b' inserts positive medspace (4 mu) compared to unary '-x' (0 mu)",
             gapBinAfterMinus > 1.5 andalso gapBinAfterMinus < 4.5);
      check ("unary demotion in f(-x) and x = -1 produces exact glyph counts",
             List.length (extractGlyphs unaryParen) = 5
             andalso List.length (extractGlyphs unaryRel) = 4);
      check ("ScriptStyle collapses Bin mu-spacing compared to TextStyle (2^{n-1})",
             normScriptSpan < normTextSpan - 0.2);
      check ("cramped denominator T' raises superscript less than uncramped T",
             crampedDeltaY > 0.0 andalso crampedDeltaY < uncrampedY)
    end

  fun testFormulasDelimitersAndSystemMath () =
    let
      val book = FontBook.default ()
      val fracBox = FontMath.typeset (book, cfg FontMath.DisplayStyle) "\\frac{x^2 + 1}{\\sqrt{y + 2}}"
      val sumDisp = FontMath.typeset (book, cfg FontMath.DisplayStyle) "\\sum_{i=1}^{n} i^2"
      val sumText = FontMath.typeset (book, cfg FontMath.TextStyle) "\\sum_{i=1}^{n} i^2"
      val delimTall = FontMath.typeset (book, cfg FontMath.DisplayStyle) "\\left( \\frac{\\frac{a}{b}}{\\frac{c}{d}} \\right)"
      val matBox = FontMath.typeset (book, cfg FontMath.DisplayStyle) "\\begin{pmatrix} 1 & 0 \\\\ 0 & 1 \\end{pmatrix}"
      val outlines = FontMath.toOutlinesPt fracBox
    in
      check ("nested \\frac + \\sqrt emits >= 2 rules (fraction bar + radical vinculum)",
             List.length (extractRules fracBox) >= 2);
      check ("DisplayStyle \\sum stacks limits taller than TextStyle side-scripts",
             #ascentPt sumDisp + #descentPt sumDisp > #ascentPt sumText + #descentPt sumText + 2.0);
      check ("extensible \\left(...\\right) stretches tall around nested fraction",
             #ascentPt delimTall + #descentPt delimTall > 24.0);
      check ("pmatrix emits enclosing delimiters and 4 entries",
             List.length (extractGlyphs matBox) >= 6 andalso #ascentPt matBox > 10.0);
      check ("toOutlinesPt converts glyphs and rules to closed vector contours",
             List.length outlines >= 6);

      (* Live Latin Modern Math + Latin Modern Roman unity test *)
      if OS.FileSys.access ("/usr/share/texmf/fonts/opentype/public/lm-math/latinmodern-math.otf",
                            [OS.FileSys.A_READ]) handle OS.SysErr _ => false
      then
        let
          val sysBook = FontBook.withSystemFonts ()
          (* \text{for fi} inside math must use paired prose font (LM Roman) with 'fi' ligature *)
          val txtMath = FontMath.typeset (sysBook, cfg FontMath.DisplayStyle) "x + \\text{if fi}"
          val proseGlyphs =
            List.filter (fn g => OpenType.postScriptName (#font g) = SOME "LMRoman12-Regular")
                        (extractGlyphs txtMath)
          val mathGlyphs =
            List.filter (fn g => OpenType.familyName (#font g) = SOME "Latin Modern Math")
                        (extractGlyphs txtMath)
          (* dtls check on \hat{i} vs plain i *)
          val plainI = FontMath.typeset (sysBook, cfg FontMath.TextStyle) "i"
          val hatI = FontMath.typeset (sysBook, cfg FontMath.TextStyle) "\\hat{i}"
          val gidPlainI = #glyphId (List.hd (extractGlyphs plainI))
          val gidHatBase = #glyphId (List.hd (extractGlyphs hatI))
          (* ssty check on x^2 vs x^{x^2} *)
          val supBox = FontMath.typeset (sysBook, cfg FontMath.TextStyle) "x^x"
          val gsSup = extractGlyphs supBox
        in
          check ("\\text{...} inside math shapes on paired Latin Modern Roman prose font with 'fi' ligature",
                 List.length proseGlyphs = 4 andalso List.length mathGlyphs = 2);
          check ("\\hat{i} applies GSUB dtls to select dotless math italic i",
                 gidHatBase <> gidPlainI);
          check ("x^x applies GSUB ssty=1 to superscript x (distinct glyphId)",
                 List.length gsSup = 2
                 andalso #glyphId (List.nth (gsSup, 0)) <> #glyphId (List.nth (gsSup, 1)))
        end
      else
        check ("host Latin Modern Math absent (skipped)", true)
    end

  fun testStretchAssemblyInterpolationAndSpaceUnary () =
    let
      (* Synthetic vertical GlyphAssembly with full-connector extender (500/500/500):
         must interpolate overlaps smoothly to hit targetPt = 30.0 pt (not collapse to 0.1 pt/step!). *)
      val partBox = [
        Geom2d.SegLine (Geom2d.pt (0.0, 0.0), Geom2d.pt (0.0, 500.0)),
        Geom2d.SegLine (Geom2d.pt (0.0, 500.0), Geom2d.pt (200.0, 500.0)),
        Geom2d.SegLine (Geom2d.pt (200.0, 500.0), Geom2d.pt (200.0, 0.0)),
        Geom2d.SegLine (Geom2d.pt (200.0, 0.0), Geom2d.pt (0.0, 0.0))
      ]
      val baseFont = OpenTypeOutline.createTrueType {
        familyName = "StretchAsmTest", styleName = "Regular", postScriptName = "StretchAsmTest-Regular",
        unitsPerEm = 1000, ascender = 800, descender = ~200, lineGap = 0,
        glyphs = [
          {name = "lparen", codepoints = [40], advanceWidth = 200, lsb = 0, contours = [partBox]},
          {name = "ext", codepoints = [0x239C], advanceWidth = 200, lsb = 0, contours = [partBox]},
          {name = "top", codepoints = [0x239B], advanceWidth = 200, lsb = 0, contours = [partBox]}
        ]
      }
      val mathBytes = OpenTypeMath.buildMathTable {
        constants = OpenTypeMath.fallbackConstants 1000,
        italicsCorrections = [],
        topAccents = [],
        vertVariants = [
          (1, [], [
            (1, 0, 200, 500, false),
            (2, 500, 500, 500, true),
            (3, 200, 0, 500, false)
          ])
        ],
        minConnectorOverlap = 50
      }
      val mFont = OpenType.withRawTable (baseFont, "MATH", mathBytes)
      val mt = OpenTypeMath.readMathTable mFont
      val stretched = FontMath.stretchGlyph {
        mathFont = mFont, mathTable = mt, codepoint = 40, glyphId = 1,
        sizePt = 10.0, isVertical = true, targetPt = 30.0, centerOnAxis = true
      }
      val stretchedH = #ascentPt stretched + #descentPt stretched
      val stretchedZero = FontMath.stretchGlyph {
        mathFont = mFont, mathTable = mt, codepoint = 40, glyphId = 1,
        sizePt = 0.0, isVertical = true, targetPt = 30.0, centerOnAxis = true
      }
      val stretchedHuge = FontMath.stretchGlyph {
        mathFont = mFont, mathTable = mt, codepoint = 40, glyphId = 1,
        sizePt = 10.0, isVertical = true, targetPt = 1.0e20, centerOnAxis = true
      }

      (* Unary minus after explicit \, space: "x = \, -1" must demote '-' to Ord (0 mu before '1'),
         matching the '-' -> '1' spacing of "x = -1" rather than binary "x - 1". *)
      val book = FontBook.default ()
      val boxPlain = FontMath.typeset (book, cfg FontMath.TextStyle) "x = -1"
      val boxSpaced = FontMath.typeset (book, cfg FontMath.TextStyle) "x = \\, -1"
      val gsPlain = extractGlyphs boxPlain
      val gsSpaced = extractGlyphs boxSpaced
      val gapPlain = #xPt (List.nth (gsPlain, 3)) - #xPt (List.nth (gsPlain, 2))
      val gapSpaced = #xPt (List.nth (gsSpaced, 3)) - #xPt (List.nth (gsSpaced, 2))
    in
      check ("stretchGlyph GlyphAssembly interpolates overlaps to hit targetPt = 30.0 pt exactly",
             Real.abs (stretchedH - 30.0) < 0.2 andalso List.length (extractGlyphs stretched) = 7);
      check ("stretchGlyph handles sizePt=0 and targetPt=1e20 safely without Overflow",
             List.null (#prims stretchedZero) andalso Real.isFinite (#ascentPt stretchedHuge)
             andalso List.length (extractGlyphs stretchedHuge) <= 70);
      check ("unary minus after explicit \\, space still demotes to Ord (same '-' to '1' gap as x = -1)",
             Real.abs (gapSpaced - gapPlain) < 0.05)
    end

  val tests =
    Test.describe "font/math_latex"
      [Test.it "parser-coverage" testParserCoverage,
       Test.it "spacing-unary-demotion-cramped-lattice" testSpacingUnaryDemotionAndCrampedLattice,
       Test.it "formulas-delimiters-and-system-math" testFormulasDelimitersAndSystemMath,
       Test.it "stretch-assembly-interpolation-and-space-unary" testStretchAssemblyInterpolationAndSpaceUnary]
end

structure FontMathTestsMain =
  Main (struct val name = "font/math_latex" val tests = FontMathTests.tests end)
val () = FontMathTestsMain.main ()
