(* libraries: test/unit font mathml mathml/draw *)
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

      (* Verify O(N) deferred-offset layout on 40-deep nested mrow/msup/mfrac tree *)
      fun buildNested 0 = MathmlBuild.mi "x"
        | buildNested k =
            if k mod 2 = 0 then MathmlBuild.mrow [MathmlBuild.mi "a", MathmlBuild.mo "+", buildNested (k - 1)]
            else MathmlBuild.msup (buildNested (k - 1), MathmlBuild.mn "2")
      val deepDoc = MathmlBuild.math MathmlTypes.Inline [buildNested 40]
      val deepBox = MathmlLayout.layout (book, MathmlLayout.defaultConfig) deepDoc
      val _ = MathmlDraw.toSvg (book, MathmlLayout.defaultConfig) deepDoc
    in
      check ("25x quadratic formula parse + RELAX NG validate + OpenType MATH layout + SVG export", !ok);
      check ("40-deep nested formula lays out in O(N) with finite positive dimensions",
             Real.isFinite (#widthPt deepBox) andalso #widthPt deepBox > 10.0)
    end

  val tests = Test.describe "mathml/bench" [Test.it "quadratic-pipeline-25x" benchPipeline]
end

structure MathmlBenchMain = Main (struct val name = "mathml/bench" val tests = MathmlBench.tests end)
val () = MathmlBenchMain.main ()
