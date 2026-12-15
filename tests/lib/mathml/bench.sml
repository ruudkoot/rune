(* libraries: test/unit binary collections unicode encoding uri entities pretty xml relaxng color geom2d css opentype image font draw svg rational math realinf logic mathml *)
(* Deterministic micro-benchmark for lib/mathml: XML parse, RELAX NG
   validation, OpenType MATH layout, and SVG export (docs/plans/lib/mathml.md, M11). *)
structure MathmlBench =
struct
  val check = Expect.that

  fun benchPipeline () =
    let
      val book = FontBook.default ()
      val src =
        "<math xmlns=\"http://www.w3.org/1998/Math/MathML\" display=\"block\">"
        ^ "<mrow><mi>x</mi><mo>=</mo><mfrac><mrow><mo>-</mo><mi>b</mi><mo>&#x00B1;</mo>"
        ^ "<msqrt><mrow><msup><mi>b</mi><mn>2</mn></msup><mo>-</mo><mn>4</mn><mi>a</mi><mi>c</mi></mrow></msqrt></mrow>"
        ^ "<mrow><mn>2</mn><mi>a</mi></mrow></mfrac></mrow></math>"
      val ok = ref true
      fun lp 0 = ()
        | lp k =
            let
              val doc = MathmlXml.parse src
              val v = MathmlValidate.isValid MathmlTypes.MathmlCore doc
              val box = MathmlLayout.layout (book, MathmlLayout.defaultConfig) doc
              val _ = MathmlDraw.toSvg (book, MathmlLayout.defaultConfig) doc
            in
              if not v orelse #widthPt box <= 0.0 then ok := false else ();
              lp (k - 1)
            end
      val () = lp 25
    in
      check ("25x quadratic formula parse + RELAX NG validate + OpenType MATH layout + SVG export", !ok)
    end

  val tests = Test.describe "mathml/bench" [Test.it "quadratic-pipeline-25x" benchPipeline]
end

structure MathmlBenchMain = Main (struct val name = "mathml/bench" val tests = MathmlBench.tests end)
val () = MathmlBenchMain.main ()
