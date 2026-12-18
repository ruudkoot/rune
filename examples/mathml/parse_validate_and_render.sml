(* Parse MathML 3.0 with W3C DTD named entities, validate against W3C RELAX NG,
   lay out via OpenType MATH, and render to SVG 2, PNG, and PDF 2.0. *)
structure ParseValidateAndRender =
struct
  fun main () =
    let
      val src =
        "<!DOCTYPE math PUBLIC \"-//W3C//DTD MathML 3.0//EN\" \"http://www.w3.org/Math/DTD/mathml3/mathml3.dtd\">"
        ^ "<math xmlns=\"http://www.w3.org/1998/Math/MathML\" display=\"block\">"
        ^ "<mrow>"
        ^ "<msubsup><mo>&Integral;</mo><mn>0</mn><mi>&infin;</mi></msubsup>"
        ^ "<mfrac><mrow><mi>sin</mi><mo>&ApplyFunction;</mo><mo>(</mo><mi>x</mi><mo>)</mo></mrow><mi>x</mi></mfrac>"
        ^ "<mo>&DifferentialD;</mo><mi>x</mi><mo>=</mo>"
        ^ "<mfrac><mi>&pi;</mi><mn>2</mn></mfrac>"
        ^ "</mrow></math>"
      val doc = MathmlXml.parse src
      val validCore = MathmlValidate.isValid MathmlTypes.MathmlCore doc
      val book = FontBook.default ()
      val box = MathmlLayout.layout (book, MathmlLayout.defaultConfig) doc
      val scene = MathmlDraw.toDraw (book, MathmlLayout.defaultConfig) doc
      val svgXml = Svg.toString (MathmlDraw.toSvg (book, MathmlLayout.defaultConfig) doc)
      val img = MathmlDraw.toImage (book, MathmlLayout.defaultConfig, {dpi = 96.0, background = SOME Color.white}) doc
      val pngBytes = Png.encode img
      val pdfDoc = PdfDraw.fromDraw (book, PdfDraw.defaultOptions) scene
    in
      if not validCore orelse #widthPt box <= 0.0 orelse Word8Vector.length pngBytes = 0 orelse Pdf.pageCount pdfDoc <> 1 then
        raise Fail "parse_validate_and_render: check failed"
      else
        print ("mathml/parse_validate_and_render: valid=" ^ Bool.toString validCore
               ^ " box=" ^ Real.fmt (StringCvt.FIX (SOME 1)) (#widthPt box) ^ "pt"
               ^ " svg=" ^ Int.toString (String.size svgXml) ^ "B"
               ^ " png=" ^ Int.toString (Word8Vector.length pngBytes) ^ "B"
               ^ " pdfPages=" ^ Int.toString (Pdf.pageCount pdfDoc) ^ "\n")
    end
end

val () = ParseValidateAndRender.main ()
