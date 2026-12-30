(* libraries: test/unit color image font pdf pdf/draw mathml mathml/draw *)
(* Unit tests for MathmlLayout, MathmlDraw (Draw.scene -> SVG -> Image -> PDF,
   and FontMath.math_ast bridge), and MathmlLatex (docs/plans/lib/mathml.md, M8-M9). *)
structure MathmlLayoutRenderLatexTests =
struct
  val check = Expect.that

  fun collectGlyphs (ps : MathmlLayout.prim list) =
    let
      fun go ([], acc) = List.rev acc
        | go (MathmlLayout.LGlyph g :: rest, acc) = go (rest, g :: acc)
        | go (MathmlLayout.LTag {children, ...} :: rest, acc) = go (rest, List.revAppend (go (children, []), acc))
        | go (_ :: rest, acc) = go (rest, acc)
    in go (ps, []) end

  fun hasPrim (pred : MathmlLayout.prim -> bool) (ps : MathmlLayout.prim list) : bool =
    let
      fun go [] = false
        | go (p :: rest) =
            if pred p then true
            else
              case p of
                MathmlLayout.LTag {children, ...} => go children orelse go rest
              | _ => go rest
    in go ps end

  fun minRuleHeight (ps : MathmlLayout.prim list) : real option =
    let
      fun go ([], best) = best
        | go (MathmlLayout.LRule {heightPt, ...} :: rest, best) =
            let val b' = case best of NONE => SOME heightPt | SOME m => SOME (Real.min (m, heightPt))
            in go (rest, b') end
        | go (MathmlLayout.LTag {children, ...} :: rest, best) =
            go (rest, go (children, best))
        | go (_ :: rest, best) = go (rest, best)
    in go (ps, NONE) end

  fun maxRuleWidth (ps : MathmlLayout.prim list) : real =
    let
      fun go ([], best) = best
        | go (MathmlLayout.LRule {widthPt, ...} :: rest, best) = go (rest, Real.max (best, widthPt))
        | go (MathmlLayout.LTag {children, ...} :: rest, best) = go (rest, go (children, best))
        | go (_ :: rest, best) = go (rest, best)
    in go (ps, 0.0) end

  fun testLayoutAndMultiBackendRender () =
    let
      val book = FontBook.default ()
      val doc = MathmlXml.parse (
        "<math xmlns=\"http://www.w3.org/1998/Math/MathML\" display=\"block\">"
        ^ "<mrow>"
        ^ "<msubsup><mo>&#x222B;</mo><mn>0</mn><mi>&#x221E;</mi></msubsup>"
        ^ "<mfrac><mrow><mi>sin</mi><mo>(</mo><mi>x</mi><mo>)</mo></mrow><mi>x</mi></mfrac>"
        ^ "<mo>=</mo>"
        ^ "<menclose notation=\"box updiagonalstrike\"><mfrac><mi>&#x03C0;</mi><mn>2</mn></mfrac></menclose>"
        ^ "</mrow></math>"
      )
      val box = MathmlLayout.layout (book, MathmlLayout.defaultConfig) doc
      val scene = MathmlDraw.toDraw (book, MathmlLayout.defaultConfig) doc
      val svgDoc = MathmlDraw.toSvg (book, MathmlLayout.defaultConfig) doc
      val img = MathmlDraw.toImage (book, MathmlLayout.defaultConfig, {dpi = 72.0, background = SOME Color.white}) doc
      val pdfDoc = PdfDraw.fromDraw (book, PdfDraw.defaultOptions) scene

      (* Test mmultiscripts prescripts, mpadded, mtable, mstack, mlongdiv, and dir="rtl" *)
      val rich = MathmlXml.parse (
        "<math xmlns=\"http://www.w3.org/1998/Math/MathML\" display=\"block\">"
        ^ "<mrow>"
        ^ "<mmultiscripts><mi>F</mi><mn>1</mn><none/><mprescripts/><mn>2</mn><none/></mmultiscripts>"
        ^ "<mpadded width=\"+0.5em\" lspace=\"0.2em\"><mroot><mi>x</mi><mn>3</mn></mroot></mpadded>"
        ^ "<mtable frame=\"solid\"><mtr><mtd><mn>1</mn></mtd><mtd><mn>2</mn></mtd></mtr><mtr><mtd><mn>3</mn></mtd><mtd><mn>4</mn></mtd></mtr></mtable>"
        ^ "<mlongdiv longdivstyle=\"lefttop\"><mn>3</mn><mn>435</mn><mn>1306</mn><msline length=\"4\"/><mn>1</mn></mlongdiv>"
        ^ "</mrow></math>"
      )
      val richBox = MathmlLayout.layout (book, MathmlLayout.defaultConfig) rich

      val rtlDoc = MathmlXml.parse "<math xmlns=\"http://www.w3.org/1998/Math/MathML\" dir=\"rtl\"><mrow><mo>(</mo><mi>a</mi><mo>+</mo><mi>b</mi><mo>)</mo></mrow></math>"
      val rtlBox = MathmlLayout.layout (book, MathmlLayout.defaultConfig) rtlDoc
    in
      check ("OpenType MATH layout produces positive finite box dimensions and primitives",
             #widthPt box > 10.0 andalso #ascentPt box > 5.0 andalso not (null (#prims box)));
      check ("Multi-backend export: Draw.scene -> SVG 2 -> raster Image -> PDF 2.0",
             #widthPt scene > 10.0
             andalso Option.isSome (#viewBox (#root svgDoc))
             andalso Image.width img > 10 andalso Image.height img > 10
             andalso Pdf.pageCount pdfDoc = 1);
      check ("Rich MathML 3.0 layout (mmultiscripts, mpadded, mroot, mtable, mlongdiv, dir=rtl)",
             #widthPt richBox > 20.0 andalso #widthPt rtlBox > 5.0)
    end

  fun testScriptsAlignmentAndMultiscripts () =
    let
      val book = FontBook.default ()
      val cfg = MathmlLayout.defaultConfig
      val baseDoc = MathmlXml.parse "<math xmlns=\"http://www.w3.org/1998/Math/MathML\"><mrow><mi>a</mi><mo>+</mo><mi>b</mi><mo>+</mo><mi>c</mi></mrow></math>"
      val supDoc = MathmlXml.parse "<math xmlns=\"http://www.w3.org/1998/Math/MathML\"><msup><mrow><mi>a</mi><mo>+</mo><mi>b</mi><mo>+</mo><mi>c</mi></mrow><mn>2</mn></msup></math>"
      val bBase = MathmlLayout.layout (book, cfg) baseDoc
      val bSup = MathmlLayout.layout (book, cfg) supDoc
      (* Superscript must attach right after base, never doubling baseW *)
      val noDoubledGap = #widthPt bSup > #widthPt bBase andalso #widthPt bSup < #widthPt bBase + 15.0

      (* subscriptshift pushes subscript lower *)
      val subDef = MathmlLayout.layout (book, cfg) (MathmlXml.parse "<math xmlns=\"http://www.w3.org/1998/Math/MathML\"><msub><mi>x</mi><mn>1</mn></msub></math>")
      val subShifted = MathmlLayout.layout (book, cfg) (MathmlXml.parse "<math xmlns=\"http://www.w3.org/1998/Math/MathML\"><msub subscriptshift=\"12pt\"><mi>x</mi><mn>1</mn></msub></math>")

      (* mmultiscripts places prescript left of base and postscript right of base *)
      val msDoc = MathmlXml.parse "<math xmlns=\"http://www.w3.org/1998/Math/MathML\"><mmultiscripts><mi>F</mi><mn>1</mn><none/><mprescripts/><mn>2</mn><none/></mmultiscripts></math>"
      val msGlyphs = collectGlyphs (#prims (MathmlLayout.layout (book, cfg) msDoc))
      fun findX cp =
        case List.find (fn g => #codepoint g = SOME cp) msGlyphs of
          SOME g => SOME (#xPt g)
        | NONE => NONE
      val msOrderOk =
        case (findX 0x32, findX 0x31) of
          (SOME x2, SOME x1) => x2 < x1
        | _ => false

      (* Ancestor mathsize scales nested superscripts proportionally *)
      val sup12 = MathmlLayout.layout (book, cfg) (MathmlXml.parse "<math xmlns=\"http://www.w3.org/1998/Math/MathML\"><msup><mi>x</mi><mn>2</mn></msup></math>")
      val sup24 = MathmlLayout.layout (book, cfg) (MathmlXml.parse "<math xmlns=\"http://www.w3.org/1998/Math/MathML\"><mstyle mathsize=\"24pt\"><msup><mi>x</mi><mn>2</mn></msup></mstyle></math>")
    in
      check ("msup attaches superscript directly after wide base without doubled baseW gap", noDoubledGap);
      check ("subscriptshift increases subscript descent", #descentPt subShifted > #descentPt subDef + 4.0);
      check ("mmultiscripts orders prescript left of postscript", msOrderOk);
      check ("mstyle mathsize=24pt scales scripts relative to parent font size", #widthPt sup24 > #widthPt sup12 * 1.7)
    end

  fun testRtlDirectionPropagation () =
    let
      val book = FontBook.default ()
      val cfg = MathmlLayout.defaultConfig
      val ltrBox = MathmlLayout.layout (book, cfg) (MathmlXml.parse "<math xmlns=\"http://www.w3.org/1998/Math/MathML\" dir=\"ltr\"><mrow><mi>a</mi><mo>+</mo><mi>b</mi></mrow></math>")
      val rtlBox = MathmlLayout.layout (book, cfg) (MathmlXml.parse "<math xmlns=\"http://www.w3.org/1998/Math/MathML\" dir=\"rtl\"><mrow><mi>a</mi><mo>+</mo><mi>b</mi></mrow></math>")
      fun xOf (box, cp) =
        case List.find (fn g => #codepoint g = SOME cp) (collectGlyphs (#prims box)) of
          SOME g => SOME (#xPt g)
        | NONE => NONE
      (* Single-char <mi>a</mi> and <mi>b</mi> map to italic U+1D44E and U+1D44F *)
      val ltrOk = case (xOf (ltrBox, 0x1D44E), xOf (ltrBox, 0x1D44F)) of (SOME xa, SOME xb) => xa < xb | _ => false
      val rtlOk = case (xOf (rtlBox, 0x1D44E), xOf (rtlBox, 0x1D44F)) of (SOME xa, SOME xb) => xb < xa | _ => false
    in
      check ("root <math dir=\"ltr\"> lays out a before b", ltrOk);
      check ("root <math dir=\"rtl\"> reverses visual layout so b precedes a", rtlOk)
    end

  fun testTableSpanningLabelsAndRules () =
    let
      val book = FontBook.default ()
      val cfg = MathmlLayout.defaultConfig
      val spanDoc = MathmlXml.parse (
        "<math xmlns=\"http://www.w3.org/1998/Math/MathML\">"
        ^ "<mtable frame=\"dashed\" columnlines=\"solid\" rowlines=\"dashed\" columnalign=\"left right\">"
        ^ "<mtr><mtd columnspan=\"2\" mathbackground=\"#ffffaa\"><mi>header</mi></mtd></mtr>"
        ^ "<mtr><mtd rowspan=\"2\"><mn>1</mn></mtd><mtd><mn>2</mn></mtd></mtr>"
        ^ "<mtr><mtd><mn>3</mn></mtd></mtr>"
        ^ "</mtable></math>"
      )
      val spanBox = MathmlLayout.layout (book, cfg) spanDoc
      val hasBg = hasPrim (fn MathmlLayout.LBackground _ => true | _ => false) (#prims spanBox)
      val hasLines = hasPrim (fn MathmlLayout.LPath _ => true | _ => false) (#prims spanBox)

      val plainTbl = MathmlLayout.layout (book, cfg) (MathmlXml.parse (
        "<math xmlns=\"http://www.w3.org/1998/Math/MathML\"><mtable><mtr><mtd><mi>x</mi></mtd></mtr></mtable></math>"
      ))
      val labeledTbl = MathmlLayout.layout (book, cfg) (MathmlXml.parse (
        "<math xmlns=\"http://www.w3.org/1998/Math/MathML\"><mtable><mlabeledtr><mtd><mtext>(1)</mtext></mtd><mtd><mi>x</mi></mtd></mlabeledtr></mtable></math>"
      ))
    in
      check ("mtable spanning cells preserve mtd mathbackground and draw grid/frame lines",
             #widthPt spanBox > 15.0 andalso hasBg andalso hasLines);
      check ("mlabeledtr renders row label alongside table body",
             #widthPt labeledTbl > #widthPt plainTbl + 5.0)
    end

  fun testCorePresentationFeatures () =
    let
      val book = FontBook.default ()
      val cfg = MathmlLayout.defaultConfig

      (* mphantom preserves metrics but emits ZERO primitives even with CSS background *)
      val origBox = MathmlLayout.layout (book, cfg) (MathmlXml.parse "<math xmlns=\"http://www.w3.org/1998/Math/MathML\"><mi>x</mi></math>")
      val phBox = MathmlLayout.layout (book, cfg) (MathmlXml.parse "<math xmlns=\"http://www.w3.org/1998/Math/MathML\"><mphantom style=\"background-color: #ff0000\"><mi>x</mi></mphantom></math>")

      (* mfrac linethickness="medium" uses font fractionRuleThickness (~0.5pt), NOT 2.67pt mediummathspace *)
      val medFrac = MathmlLayout.layout (book, cfg) (MathmlXml.parse "<math xmlns=\"http://www.w3.org/1998/Math/MathML\"><mfrac linethickness=\"medium\"><mi>a</mi><mi>b</mi></mfrac></math>")
      val bevFrac = MathmlLayout.layout (book, cfg) (MathmlXml.parse "<math xmlns=\"http://www.w3.org/1998/Math/MathML\"><mfrac bevelled=\"true\"><mi>a</mi><mi>b</mi></mfrac></math>")

      (* Horizontal stretching of overline and arrow base in mover *)
      val wideBase = MathmlLayout.layout (book, cfg) (MathmlXml.parse "<math xmlns=\"http://www.w3.org/1998/Math/MathML\"><mrow><mi>a</mi><mo>+</mo><mi>b</mi><mo>+</mo><mi>c</mi></mrow></math>")
      val overBar = MathmlLayout.layout (book, cfg) (MathmlXml.parse "<math xmlns=\"http://www.w3.org/1998/Math/MathML\"><mover><mrow><mi>a</mi><mo>+</mo><mi>b</mi><mo>+</mo><mi>c</mi></mrow><mo>&#x00AF;</mo></mover></math>")
      val stretchArrow = MathmlLayout.layout (book, cfg) (MathmlXml.parse "<math xmlns=\"http://www.w3.org/1998/Math/MathML\"><mover><mo>&#x2192;</mo><mi>fghijk</mi></mover></math>")

      (* maction tooltip always renders first child *)
      val actBox = MathmlLayout.layout (book, cfg) (MathmlXml.parse "<math xmlns=\"http://www.w3.org/1998/Math/MathML\"><maction actiontype=\"tooltip\" selection=\"2\"><mi>a</mi><mtext>long tooltip text</mtext></maction></math>")
      val aBox = MathmlLayout.layout (book, cfg) (MathmlXml.parse "<math xmlns=\"http://www.w3.org/1998/Math/MathML\"><mi>a</mi></math>")

      (* mpadded with lspace only expands box width to avoid clipping *)
      val mpBox = MathmlLayout.layout (book, cfg) (MathmlXml.parse "<math xmlns=\"http://www.w3.org/1998/Math/MathML\"><mpadded lspace=\"1em\"><mi>a</mi></mpadded></math>")
    in
      check ("mphantom preserves box dimensions while emitting zero primitives",
             Real.abs (#widthPt phBox - #widthPt origBox) < 1e~6 andalso null (#prims phBox));
      check ("mfrac linethickness=\"medium\" uses crisp rule thickness (< 1.5pt) and bevelled renders",
             (case minRuleHeight (#prims medFrac) of SOME h => h > 0.2 andalso h < 1.5 | NONE => false)
             andalso #widthPt bevFrac > 8.0);
      check ("mover stretches horizontal overline and stretches arrow base over wide label",
             (#widthPt overBar >= #widthPt wideBase - 1.0 andalso (maxRuleWidth (#prims overBar) > 0.0 orelse length (collectGlyphs (#prims overBar)) > length (collectGlyphs (#prims wideBase))))
             andalso #widthPt stretchArrow > 20.0);
      check ("maction tooltip renders first child regardless of selection",
             Real.abs (#widthPt actBox - #widthPt aBox) < 1e~6);
      check ("mpadded lspace without explicit width accommodates left offset",
             #widthPt mpBox > #widthPt aBox + 8.0)
    end

  fun testDoSAndNonFiniteGuards () =
    let
      val book = FontBook.default ()
      val strictCfg : MathmlLayout.layout_config = {
        typeface = FontBook.latinModernPair, fontSizePt = 12.0,
        maxWidthPt = NONE, cssSheets = [],
        defaultColor = Color.black, limits = MathmlLimits.strict
      }
      fun nestMrow (0, leaf) = leaf
        | nestMrow (k, leaf) = MathmlBuild.mrow [nestMrow (k - 1, leaf)]
      val deepNode = nestMrow (80, MathmlBuild.mi "x")
      val deepRejected =
        (ignore (MathmlLayout.layoutNode (book, strictCfg, MathmlTypes.Inline) deepNode); false)
        handle MathmlError.Error {kind = MathmlError.LimitExceeded, ...} => true | _ => false

      val tightNodesLim : MathmlLimits.limits = {
        maxDepth = 64, maxNodes = 25, maxTokenChars = 4096,
        maxShareExpansions = 64, maxTableCells = 32, maxMstackCells = 32,
        maxIntentDepth = 32, maxEvalSteps = 4096
      }
      val tightCfg : MathmlLayout.layout_config = {
        typeface = FontBook.latinModernPair, fontSizePt = 12.0,
        maxWidthPt = NONE, cssSheets = [],
        defaultColor = Color.black, limits = tightNodesLim
      }
      val wideNode = MathmlBuild.mrow (List.tabulate (40, fn _ => MathmlBuild.mi "x"))
      val wideRejected =
        (ignore (MathmlLayout.layoutNode (book, tightCfg, MathmlTypes.Inline) wideNode); false)
        handle MathmlError.Error {kind = MathmlError.LimitExceeded, ...} => true | _ => false

      val hugeSpanTable = MathmlTypes.Mtable {
        attrs = MathmlTypes.emptyAttrs,
        tableAttrs = MathmlTypes.emptyMtableAttrs,
        rows = [MathmlTypes.Mtr {
          attrs = MathmlTypes.emptyAttrs,
          cells = [MathmlTypes.Mtd {
            attrs = MathmlTypes.emptyAttrs, rowspan = 10000, columnspan = 10000,
            rowalign = NONE, columnalign = NONE, children = [MathmlBuild.mn "1"]
          }]
        }]
      }
      val spanRejected =
        (ignore (MathmlLayout.layoutNode (book, tightCfg, MathmlTypes.Inline) hugeSpanTable); false)
        handle MathmlError.Error {kind = MathmlError.LimitExceeded, ...} => true | _ => false

      val hugeMsline = MathmlTypes.Msline {
        attrs = MathmlTypes.emptyAttrs, position = NONE, length = SOME 1000000, mslineThickness = NONE
      }
      val mslineRejected =
        (ignore (MathmlLayout.layoutNode (book, tightCfg, MathmlTypes.Inline) hugeMsline); false)
        handle MathmlError.Error {kind = MathmlError.LimitExceeded, ...} => true | _ => false

      (* Unexpanded Cshare / Cbytes / Cerror must terminate cleanly without infinite recursion *)
      val shareBox = MathmlLayout.layoutNode (book, strictCfg, MathmlTypes.Inline)
        (MathmlTypes.Cshare {attrs = MathmlTypes.emptyAttrs, href = "#missing"})
      val cerrBox = MathmlLayout.layoutNode (book, strictCfg, MathmlTypes.Inline)
        (MathmlTypes.Cerror {attrs = MathmlTypes.emptyAttrs, operator = MathmlBuild.ci "err", args = [MathmlBuild.cnInt (IntInf.fromInt 1)]})

      (* Non-finite fontSizePt / Mspace / Mpadded / boxToDraw produce finite outputs *)
      val nanCfg : MathmlLayout.layout_config = {
        typeface = FontBook.latinModernPair, fontSizePt = 0.0 / 0.0,
        maxWidthPt = SOME (1.0 / 0.0), cssSheets = [],
        defaultColor = Color.black, limits = MathmlLimits.defaults
      }
      val infSpace = MathmlTypes.Mspace {
        attrs = MathmlTypes.emptyAttrs,
        width = SOME (MathmlTypes.Pt (1.0 / 0.0)),
        height = SOME (MathmlTypes.Pt (0.0 / 0.0)),
        depth = SOME (MathmlTypes.Pt (~1.0 / 0.0)),
        linebreak = NONE
      }
      val sanBox = MathmlLayout.layoutNode (book, nanCfg, MathmlTypes.Inline) infSpace
      val sanScene = MathmlDraw.boxToDraw {paddingPt = 0.0 / 0.0, background = NONE}
        {widthPt = 0.0 / 0.0, ascentPt = 1.0 / 0.0, descentPt = ~1.0 / 0.0, italicCorrPt = 0.0, prims = []}

      (* Empty doc and deep valid doc (depth 50) rasterize cleanly without DrawRaster depth limit failure *)
      val emptyDoc = MathmlBuild.math MathmlTypes.Inline []
      val emptyImg = MathmlDraw.toImage (book, MathmlLayout.defaultConfig, {dpi = 72.0, background = SOME Color.white}) emptyDoc
      val deepValidDoc = MathmlBuild.math MathmlTypes.Inline [nestMrow (50, MathmlBuild.mi "x")]
      val deepImg = MathmlDraw.toImage (book, MathmlLayout.defaultConfig, {dpi = 72.0, background = SOME Color.white}) deepValidDoc
    in
      check ("layoutNode rejects deep nesting, node flood, mtable span bomb, and huge msline",
             deepRejected andalso wideRejected andalso spanRejected andalso mslineRejected);
      check ("layoutNode terminates cleanly on Cshare and renders Cerror as finite error box",
             Real.== (#widthPt shareBox, 0.0) andalso #widthPt cerrBox > 2.0);
      check ("non-finite fontSizePt, Mspace lengths, and layout_box metrics sanitize to finite bounds",
             Real.isFinite (#widthPt sanBox) andalso #widthPt sanBox >= 0.0
             andalso Real.isFinite (#ascentPt sanBox) andalso Real.isFinite (#descentPt sanBox)
             andalso Real.isFinite (#widthPt sanScene) andalso #widthPt sanScene >= 1.0
             andalso Real.isFinite (#heightPt sanScene) andalso #heightPt sanScene >= 1.0);
      check ("empty formula and depth-50 formula rasterize cleanly to valid images",
             Image.width emptyImg >= 1 andalso Image.height emptyImg >= 1
             andalso Image.width deepImg >= 1 andalso Image.height deepImg >= 1)
    end

  fun testLatexBridge () =
    let
      val doc = MathmlLatex.fromLatex {display = true} "\\frac{-b + \\sqrt{b^2 - 4ac}}{2a}"
      val ltx = MathmlLatex.toLatex doc
      val ast = MathmlDraw.toFontMath (hd (#body doc))
      val rtNode = MathmlDraw.fromFontMath ast

      (* Regression checks for fromFontMath/toFontMath fixes *)
      val dotNode = MathmlDraw.fromFontMath (FontMath.MOrd ".")
      val overNode = MathmlDraw.fromFontMath (FontMath.MAccent {accent = "overline", wide = true, body = FontMath.MOrd "x"})
      val underNode = MathmlDraw.fromFontMath (FontMath.MAccent {accent = "underline", wide = true, body = FontMath.MOrd "x"})
      val spaceAst = MathmlDraw.toFontMath (MathmlBuild.mspace (MathmlTypes.Pt 12.0))
    in
      check ("LaTeX -> MathML -> LaTeX & FontMath.math_ast roundtrip",
             String.isSubstring "\\frac{" ltx
             andalso String.isSubstring "\\sqrt{" ltx
             andalso (case (ast, rtNode) of (FontMath.MFrac _, MathmlTypes.Mfrac _) => true | _ => false));
      check ("fromFontMath maps '.' to <mi>, overline/underline to symbol accents, and toFontMath converts 12pt mspace to 18mu",
             (case dotNode of MathmlTypes.Mi _ => true | _ => false)
             andalso (case overNode of MathmlTypes.Mover {over = MathmlTypes.Mo {parts, ...}, ...} => MathmlTypes.tokenText parts = "\194\175" | _ => false)
             andalso (case underNode of MathmlTypes.Munder {under = MathmlTypes.Mo {parts, ...}, ...} => MathmlTypes.tokenText parts = "_" | _ => false)
             andalso (case spaceAst of FontMath.MSpace mu => Real.abs (mu - 18.0) < 1e~6 | _ => false))
    end

  val tests =
    Test.describe "mathml/layout_render_latex"
      [Test.it "layout-and-multi-backend-render" testLayoutAndMultiBackendRender,
       Test.it "scripts-alignment-and-multiscripts" testScriptsAlignmentAndMultiscripts,
       Test.it "rtl-direction-propagation" testRtlDirectionPropagation,
       Test.it "table-spanning-labels-and-rules" testTableSpanningLabelsAndRules,
       Test.it "core-presentation-features" testCorePresentationFeatures,
       Test.it "dos-and-nonfinite-guards" testDoSAndNonFiniteGuards,
       Test.it "latex-bridge" testLatexBridge]
end

structure MathmlLayoutRenderLatexMain = Main (struct val name = "mathml/layout_render_latex" val tests = MathmlLayoutRenderLatexTests.tests end)
val () = MathmlLayoutRenderLatexMain.main ()
