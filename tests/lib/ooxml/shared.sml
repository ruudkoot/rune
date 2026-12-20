(* libraries: test/unit binary xml color geom2d image png opc mathml *)
(* Unit tests for OoxmlNs, OoxmlUnit, OoxmlColor (themes + 28 transforms),
   OoxmlDrawing (preset/custom geom + PNG EMU probing), OoxmlMath (OMML <->
   MathML/LaTeX), and OoxmlChart. *)
structure OoxmlSharedTests =
struct
  val check = Expect.that

  fun testNsAndUnits () =
    let
      val x1 = "Hello_x000D_World_x005F_x0041_"
      val orig = "Literal _x0041_ and ctrl \001\002 end"
      val enc = OoxmlNs.encodeXstring orig
    in
      check ("Strict vs Transitional WML URI",
             OoxmlNs.nsUri (OoxmlNs.Strict, OoxmlNs.NsWml) = "http://purl.oclc.org/ooxml/wordprocessingml/main"
             andalso OoxmlNs.nsUri (OoxmlNs.Transitional, OoxmlNs.NsWml) = "http://schemas.openxmlformats.org/wordprocessingml/2006/main");
      check ("classifyNs recognizes both Strict & Transitional",
             OoxmlNs.classifyNs (OoxmlNs.nsUri (OoxmlNs.Strict, OoxmlNs.NsSml)) = SOME (OoxmlNs.NsSml, SOME OoxmlNs.Strict)
             andalso OoxmlNs.classifyNs (OoxmlNs.nsUri (OoxmlNs.Transitional, OoxmlNs.NsSml)) = SOME (OoxmlNs.NsSml, SOME OoxmlNs.Transitional));
      check ("ST_Xstring decode", OoxmlNs.decodeXstring x1 = "Hello\rWorld_x0041_");
      check ("ST_Xstring encode/decode roundtrip", OoxmlNs.decodeXstring enc = orig);
      check ("OoxmlUnit conversions",
             OoxmlUnit.parseUniversalMeasure "1in" = SOME OoxmlUnit.emuPerInch
             andalso OoxmlUnit.twipToEmu (IntInf.fromInt 1440) = OoxmlUnit.emuPerInch
             andalso OoxmlUnit.formatOnOff OoxmlNs.Strict true = "true"
             andalso OoxmlUnit.formatOnOff OoxmlNs.Transitional true = "1")
    end

  fun testColorsAndTheme () =
    let
      val thDoc = OoxmlColor.writeTheme OoxmlNs.Transitional OoxmlColor.defaultOfficeTheme
      val th2 = OoxmlColor.parseTheme thDoc
      val ctx = {theme = SOME th2, colorMap = [], phClr = NONE}
      val acc1 = OoxmlColor.resolve ctx (OoxmlColor.Scheme (OoxmlColor.Accent1, []))
      val tinted = OoxmlColor.resolve ctx (OoxmlColor.Srgb ("000000", [OoxmlColor.Tint 0.5]))
      val shaded = OoxmlColor.resolve ctx (OoxmlColor.Srgb ("FFFFFF", [OoxmlColor.Shade 0.5]))
      val inv = OoxmlColor.resolve ctx (OoxmlColor.Srgb ("FF0000", [OoxmlColor.Inv]))
      val prst = OoxmlColor.presetColor "cornflowerBlue"
      val dkBlue = OoxmlColor.presetColor "dkBlue"
      val idx2 = OoxmlColor.excelIndexedColor 2
    in
      check ("Theme write/parse roundtrip", #name th2 = "Office Theme" andalso #latin (#minorFont th2) = "Calibri");
      check ("Accent1 resolves to #4472c4", Color.toHex6 acc1 = "#4472c4");
      check ("Tint lightens black", #r (Color.toSrgb tinted) > 0.5);
      check ("Shade darkens white", #r (Color.toSrgb shaded) < 0.8);
      check ("Inv turns red to cyan", Color.toHex6 inv = "#00ffff");
      check ("Preset & Office alias colors", isSome prst andalso isSome dkBlue);
      check ("Excel indexed color 2 is red", Option.map Color.toHex6 idx2 = SOME "#ff0000")
    end

  fun testDrawingMathChart () =
    let
      (* Create a tiny 4x2 PNG via lib/image + lib/png and probe its EMU size *)
      val img = Image.fromBytes {width = 4, height = 2, layout = Image.Rgb8, colorSpace = Image.SRgb, alpha = Image.Opaque,
                                 bytes = Word8Vector.tabulate (4 * 2 * 3, fn _ => 0wx80)}
      val pngBytes = Png.encode img
      val probed = OoxmlDrawing.probeImageEmu pngBytes
      val rectSegs = OoxmlDrawing.evalPresetGeometry {name = "rect", guides = [], width = 100.0, height = 50.0}
      val ellSegs = OoxmlDrawing.evalPresetGeometry {name = "ellipse", guides = [], width = 100.0, height = 50.0}

      (* OMML <-> LaTeX <-> MathML roundtrip *)
      val omml = OoxmlMath.fromLatex {isParagraph = true} "\\frac{a^2 + b^2}{c}"
      val ommlEl = OoxmlMath.writeElement OoxmlNs.Transitional omml
      val reparsed = Option.valOf (OoxmlMath.parseElement ommlEl)
      val mmlDoc = OoxmlMath.toMathml reparsed

      (* Chart create / parse / updateSeriesValues *)
      val ch0 : OoxmlChart.chart = {
        title = SOME "Quarterly Revenue",
        plots = [(OoxmlChart.BarChart {direction = "col", grouping = "clustered"}, [{
          idx = 0, order = 0,
          name = SOME {formula = SOME "Sheet1!$B$1", values = [(0, "2026")]},
          categories = SOME {formula = SOME "Sheet1!$A$2:$A$5", values = [(0, "Q1"), (1, "Q2"), (2, "Q3"), (3, "Q4")]},
          values = SOME {formula = SOME "Sheet1!$B$2:$B$5", formatCode = SOME "#,##0", values = [(0, 10.0), (1, 20.0), (2, 30.0), (3, 40.0)]},
          xValues = NONE, bubbleSizes = NONE, raw = NONE
        }])],
        axes = [], legendPos = SOME "b", externalDataRelId = NONE, raw = NONE
      }
      val chDoc = OoxmlChart.write OoxmlNs.Transitional ch0
      val ch1 = OoxmlChart.parse chDoc
      val ch2 = OoxmlChart.updateSeriesValues {seriesIdx = 0, values = [15.0, 25.0, 35.0, 45.0], formula = NONE} ch1
      val ch2Reparsed = OoxmlChart.parse (OoxmlChart.write OoxmlNs.Transitional ch2)
    in
      check ("PNG EMU probe 4x2 at 96 DPI",
             case probed of SOME {extension = "png", cx, cy, ...} => cx = IntInf.fromInt 38100 andalso cy = IntInf.fromInt 19050 | _ => false);
      check ("Preset rect & ellipse -> Geom2d", isSome rectSegs andalso isSome ellSegs);
      check ("OMML write/parse roundtrip & linearization",
             #isParagraph reparsed andalso String.isSubstring "/" (OoxmlMath.toPlainText reparsed));
      check ("OMML -> MathML AST produces Mfrac",
             case #body mmlDoc of MathmlTypes.Mfrac _ :: _ => true | MathmlTypes.Mrow {children = [MathmlTypes.Mfrac _], ...} :: _ => true | _ => false);
      check ("Chart write/parse roundtrip",
             #title ch1 = SOME "Quarterly Revenue" andalso #legendPos ch1 = SOME "b" andalso length (#plots ch1) = 1);
      check ("Chart updateSeriesValues persists",
             case #plots ch2Reparsed of
               (_, [ser]) :: _ =>
                 (case #values ser of SOME {values = (0, v0) :: _, ...} => Real.abs (v0 - 15.0) < 1e~9 | _ => false)
             | _ => false);
      (* Bug #15: OoxmlMath.fromMathml terminates on all Presentation & Content variants *)
      let
        val edgeDoc = MathmlBuild.math MathmlTypes.Block [
          MathmlBuild.mspace (MathmlTypes.Em 0.5),
          MathmlTypes.Ms {attrs = MathmlTypes.emptyAttrs, parts = [MathmlTypes.TokText "lit"], lquote = NONE, rquote = NONE},
          MathmlTypes.Merror {attrs = MathmlTypes.emptyAttrs, children = [MathmlBuild.mi "e"]},
          MathmlTypes.Mpadded {attrs = MathmlTypes.emptyAttrs, width = NONE, height = NONE, depth = NONE, lspace = NONE, voffset = NONE, children = [MathmlBuild.mn "7"]},
          MathmlTypes.Mmultiscripts {attrs = MathmlTypes.emptyAttrs, base = MathmlBuild.mi "x", postScripts = [(SOME (MathmlBuild.mn "1"), NONE)], preScripts = []},
          MathmlTypes.Cs {attrs = MathmlTypes.emptyAttrs, value = "cs"},
          MathmlTypes.Capply {attrs = MathmlTypes.emptyAttrs, operator = MathmlTypes.Cbuiltin {attrs = MathmlTypes.emptyAttrs, name = "plus"}, qualifiers = [], args = [MathmlBuild.mi "a", MathmlBuild.mi "b"]}
        ]
        val edgeOmml = OoxmlMath.fromMathml edgeDoc
        val edgeTxt = OoxmlMath.toPlainText edgeOmml
      in
        check ("Bug #15 OoxmlMath.fromMathml terminates on all edge MathML nodes",
               String.isSubstring "lit" edgeTxt andalso String.isSubstring "cs" edgeTxt)
      end
    end

  val tests =
    Test.describe "ooxml/shared" [
      Test.it "ns-and-units" testNsAndUnits,
      Test.it "colors-and-theme" testColorsAndTheme,
      Test.it "drawing-math-chart" testDrawingMathChart
    ]
end

structure OoxmlSharedMain = Main (struct val name = "ooxml/shared" val tests = OoxmlSharedTests.tests end)
val () = OoxmlSharedMain.main ()
