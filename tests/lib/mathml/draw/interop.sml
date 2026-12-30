(* libraries: test/unit xml css color font markdown odf ooxml mathml mathml/draw *)
(* Cross-library integration tests for M1, M9, and M10:
   MathmlCss.mathmlRegistry + linebreaking in MathmlLayout, Md.toHtmlWithMath,
   OdfMath delegation onto lib/mathml, and bidirectional OoxmlMath <-> MathML
   (docs/plans/lib/mathml.md, M1/M9/M10). *)
structure MathmlInteropTests =
struct
  val check = Expect.that

  fun testCssCascadeAndLinebreaking () =
    let
      val book = FontBook.default ()
      val sheet = CssSheet.parse "mi { color: #0044cc; } mrow.hi { background-color: #ffeeaa; }"
      val doc = MathmlXml.parse
        "<math xmlns=\"http://www.w3.org/1998/Math/MathML\"><mrow class=\"hi\"><mi>a</mi><mo>+</mo><mi>b</mi><mo>+</mo><mi>c</mi><mo>+</mo><mi>d</mi><mo>+</mo><mi>e</mi><mo>+</mo><mi>f</mi></mrow></math>"
      val cfgSingle : MathmlLayout.layout_config = {
        typeface = FontBook.latinModernPair, fontSizePt = 12.0,
        maxWidthPt = NONE, cssSheets = [sheet],
        defaultColor = Color.black, limits = MathmlLimits.defaults
      }
      val cfgWrap : MathmlLayout.layout_config = {
        typeface = FontBook.latinModernPair, fontSizePt = 12.0,
        maxWidthPt = SOME 45.0, cssSheets = [sheet],
        defaultColor = Color.black, limits = MathmlLimits.defaults
      }
      val b1 = MathmlLayout.layout (book, cfgSingle) doc
      val b2 = MathmlLayout.layout (book, cfgWrap) doc
      val blue = Option.valOf (Color.parse "#0044cc")
      fun sameColor (c1, c2) = Color.toHex c1 = Color.toHex c2
      fun hasBlue [] = false
        | hasBlue (MathmlLayout.LGlyph {color, ...} :: rest) = sameColor (color, blue) orelse hasBlue rest
        | hasBlue (MathmlLayout.LTag {children, ...} :: rest) = hasBlue children orelse hasBlue rest
        | hasBlue (_ :: rest) = hasBlue rest
      fun hasBg [] = false
        | hasBg (MathmlLayout.LBackground _ :: _) = true
        | hasBg (MathmlLayout.LTag {children, ...} :: rest) = hasBg children orelse hasBg rest
        | hasBg (_ :: rest) = hasBg rest
    in
      check ("MathmlCss.mathmlRegistry styles MathML glyph color and class background-color",
             hasBlue (#prims b1) andalso hasBg (#prims b1));
      check ("maxWidthPt linebreaking narrows formula width and increases vertical extent",
             #widthPt b2 < #widthPt b1 andalso (#ascentPt b2 + #descentPt b2) > (#ascentPt b1 + #descentPt b1))
    end

  fun testCssPreservesDisplayBlockAndRtl () =
    let
      val book = FontBook.default ()
      val colorSheet = CssSheet.parse "mi { color: #0044cc; }"
      val fracDoc = MathmlXml.parse
        "<math xmlns=\"http://www.w3.org/1998/Math/MathML\" display=\"block\"><mfrac><mi>a</mi><mi>b</mi></mfrac></math>"
      val bNoCss = MathmlLayout.layout (book, MathmlLayout.defaultConfig) fracDoc
      val bWithCss = MathmlLayout.layout (book, {
        typeface = FontBook.latinModernPair, fontSizePt = 12.0,
        maxWidthPt = NONE, cssSheets = [colorSheet],
        defaultColor = Color.black, limits = MathmlLimits.defaults
      }) fracDoc

      (* Inline style="color: ..." inside dir="rtl" must not clobber inherited RTL direction *)
      val rtlStyled = MathmlXml.parse
        "<math xmlns=\"http://www.w3.org/1998/Math/MathML\" dir=\"rtl\"><mrow style=\"color: #0044cc\"><mi>a</mi><mo>+</mo><mi>b</mi></mrow></math>"
      val bRtl = MathmlLayout.layout (book, MathmlLayout.defaultConfig) rtlStyled
      fun collectGlyphs [] = []
        | collectGlyphs (MathmlLayout.LGlyph g :: rest) = g :: collectGlyphs rest
        | collectGlyphs (MathmlLayout.LTag {children, ...} :: rest) = collectGlyphs children @ collectGlyphs rest
        | collectGlyphs (_ :: rest) = collectGlyphs rest
      val gs = collectGlyphs (#prims bRtl)
      fun xOf cp = Option.map #xPt (List.find (fn g => #codepoint g = SOME cp) gs)
      val rtlPreserved =
        case (xOf 0x1D44E, xOf 0x1D44F) of (SOME xa, SOME xb) => xb < xa | _ => false

      (* Explicit CSS color: black overrides inherited red mathcolor *)
      val blackOverrideDoc = MathmlXml.parse
        "<math xmlns=\"http://www.w3.org/1998/Math/MathML\"><mstyle mathcolor=\"#ff0000\"><mi style=\"color: black\">x</mi></mstyle></math>"
      val bBlack = MathmlLayout.layout (book, MathmlLayout.defaultConfig) blackOverrideDoc
      val gsBlack = collectGlyphs (#prims bBlack)
      val isBlack =
        case gsBlack of
          g :: _ => Color.toHex (#color g) = Color.toHex Color.black
        | [] => false
    in
      check ("unrelated CSS stylesheet preserves display=\"block\" fraction metrics",
             Real.abs ((#ascentPt bWithCss + #descentPt bWithCss) - (#ascentPt bNoCss + #descentPt bNoCss)) < 1e~6);
      check ("inline style color preserves inherited dir=\"rtl\" direction", rtlPreserved);
      check ("explicit CSS color: black overrides inherited mathcolor", isBlack)
    end

  fun testMarkdownToHtmlWithMath () =
    let
      val mdSrc = "Euler: $e^{i\\pi} + 1 = 0$.\n\n$$\n\\frac{1}{2}\n$$\n"
      val mdDoc = Md.parseWith (MdConfig.withMath true MdConfig.gfm) mdSrc
      val html = Md.toHtmlWithMath (MdConfig.gfmHtml, fn {display, tex} =>
        MathmlXml.toHtmlString (MathmlLatex.fromLatex {display = display} tex)) mdDoc
    in
      check ("Md.toHtmlWithMath emits native inline and display <math> elements",
             String.isSubstring "<math" html
             andalso String.isSubstring "<msup>" html
             andalso String.isSubstring "<mfrac>" html)
    end

  fun testOdfAndOoxmlBridge () =
    let
      (* ODF MathML delegation: OdfMath.fromLatex returns MathmlTypes.document directly *)
      val odfM = OdfMath.fromLatex "\\frac{x^2 + 1}{\\sqrt{y}}"
      val odfXml = OdfMath.writeDocument odfM
      val odfParsed = OdfMath.parseDocument odfXml

      (* OOXML OMML <-> W3C MathML bidirectional bridge *)
      val mmlSrc = MathmlXml.parse (
        "<math xmlns=\"http://www.w3.org/1998/Math/MathML\" display=\"block\">"
        ^ "<mrow><mfrac><msup><mi>a</mi><mn>2</mn></msup><msqrt><mi>b</mi></msqrt></mfrac>"
        ^ "<mo>+</mo><mtable><mtr><mtd><mn>1</mn></mtd><mtd><mn>0</mn></mtd></mtr>"
        ^ "<mtr><mtd><mn>0</mn></mtd><mtd><mn>1</mn></mtd></mtr></mtable></mrow></math>"
      )
      val omml = OoxmlMath.fromMathml mmlSrc
      val ommlEl = OoxmlMath.writeElement OoxmlNs.Transitional omml
      val ommlBack = Option.valOf (OoxmlMath.parseElement ommlEl)
      val mmlBack = OoxmlMath.toMathml ommlBack
    in
      check ("OdfMath delegated to lib/mathml preserves structure and XML roundtrip",
             OdfMath.toPlainText odfM = OdfMath.toPlainText odfParsed
             andalso MathmlValidate.isValid MathmlTypes.MathmlCore odfM);
      check ("OoxmlMath <-> MathML ISO/IEC 29500-1 roundtrip produces valid MathML Core",
             #isParagraph omml
             andalso String.isSubstring "a" (OoxmlMath.toPlainText ommlBack)
             andalso MathmlValidate.isValid MathmlTypes.MathmlCore mmlBack)
    end

  val tests =
    Test.describe "mathml/interop"
      [Test.it "css-cascade-and-linebreaking" testCssCascadeAndLinebreaking,
       Test.it "css-preserves-display-block-and-rtl" testCssPreservesDisplayBlockAndRtl,
       Test.it "markdown-to-html-with-math" testMarkdownToHtmlWithMath,
       Test.it "odf-and-ooxml-bridge" testOdfAndOoxmlBridge]
end

structure MathmlInteropMain = Main (struct val name = "mathml/interop" val tests = MathmlInteropTests.tests end)
val () = MathmlInteropMain.main ()
