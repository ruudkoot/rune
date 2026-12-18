(* libraries: test/unit binary collections unicode encoding uri entities pretty xml relaxng color geom2d css opentype image font draw svg svg/draw pdf pdf/draw rational math realinf logic mathml *)
(* Unit tests for MathmlLayout, MathmlDraw (Draw.scene -> SVG -> Image -> PDF),
   and MathmlLatex (docs/plans/lib/mathml.md, M8-M9). *)
structure MathmlLayoutRenderLatexTests =
struct
  val check = Expect.that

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

  fun testLatexBridge () =
    let
      val doc = MathmlLatex.fromLatex {display = true} "\\frac{-b + \\sqrt{b^2 - 4ac}}{2a}"
      val ltx = MathmlLatex.toLatex doc
      val ast = MathmlLatex.toFontMath (hd (#body doc))
    in
      check ("LaTeX -> MathML -> LaTeX & FontMath.math_ast roundtrip",
             String.isSubstring "\\frac{" ltx
             andalso String.isSubstring "\\sqrt{" ltx
             andalso (case ast of FontMath.MFrac _ => true | _ => false))
    end

  val tests =
    Test.describe "mathml/layout_render_latex"
      [Test.it "layout-and-multi-backend-render" testLayoutAndMultiBackendRender,
       Test.it "latex-bridge" testLatexBridge]
end

structure MathmlLayoutRenderLatexMain = Main (struct val name = "mathml/layout_render_latex" val tests = MathmlLayoutRenderLatexTests.tests end)
val () = MathmlLayoutRenderLatexMain.main ()
