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
      val nonCharStr = "A\239\191\190B\239\191\191C"
      val encNonChar = OoxmlNs.encodeXstring nonCharStr
      val aTrans = XmlBuild.ns {prefix = SOME "a", uri = OoxmlNs.nsUri (OoxmlNs.Transitional, OoxmlNs.NsDml)}
      val gdDoc : Xml.document = {
        version = XmlName.V1_0, encoding = SOME "UTF-8", standalone = SOME true,
        baseUri = NONE, prolog = [], doctype = NONE,
        root = #el aTrans "graphicData" [#decl aTrans, XmlBuild.attr ("uri", OoxmlNs.nsUri (OoxmlNs.Transitional, OoxmlNs.NsDmlPic))] [],
        epilog = []
      }
      val gdStrict = OoxmlNs.convertXmlConformance OoxmlNs.Strict gdDoc
    in
      check ("Strict vs Transitional WML URI",
             OoxmlNs.nsUri (OoxmlNs.Strict, OoxmlNs.NsWml) = "http://purl.oclc.org/ooxml/wordprocessingml/main"
             andalso OoxmlNs.nsUri (OoxmlNs.Transitional, OoxmlNs.NsWml) = "http://schemas.openxmlformats.org/wordprocessingml/2006/main");
      check ("classifyNs recognizes both Strict & Transitional",
             OoxmlNs.classifyNs (OoxmlNs.nsUri (OoxmlNs.Strict, OoxmlNs.NsSml)) = SOME (OoxmlNs.NsSml, SOME OoxmlNs.Strict)
             andalso OoxmlNs.classifyNs (OoxmlNs.nsUri (OoxmlNs.Transitional, OoxmlNs.NsSml)) = SOME (OoxmlNs.NsSml, SOME OoxmlNs.Transitional));
      check ("ST_Xstring decode", OoxmlNs.decodeXstring x1 = "Hello\rWorld_x0041_");
      check ("ST_Xstring encode/decode roundtrip", OoxmlNs.decodeXstring enc = orig);
      check ("ST_Xstring escapes U+FFFE and U+FFFF and roundtrips",
             encNonChar = "A_xFFFE_B_xFFFF_C" andalso OoxmlNs.decodeXstring encNonChar = nonCharStr);
      check ("ST_Xstring surrogate pair & lone high surrogate",
             OoxmlNs.decodeXstring "_xD83D__xDE00_" = "\240\159\152\128"
             andalso OoxmlNs.decodeXstring "_xD800__xD83D__xDE00_" = "_xD800_\240\159\152\128");
      check ("convertXmlConformance rewrites graphicData/@uri",
             Xml.attrVal (#root gdStrict, "uri") = SOME (OoxmlNs.nsUri (OoxmlNs.Strict, OoxmlNs.NsDmlPic)));
      check ("OoxmlUnit conversions",
             OoxmlUnit.parseUniversalMeasure "1in" = SOME OoxmlUnit.emuPerInch
             andalso OoxmlUnit.parseUniversalMeasure "12.5pt" = SOME (IntInf.fromInt 158750)
             andalso OoxmlUnit.parseUniversalMeasure "2.54cm" = SOME (IntInf.fromInt 914400)
             andalso OoxmlUnit.parseUniversalMeasure "-1.5in" = SOME (IntInf.fromInt ~1371600)
             andalso OoxmlUnit.parseUniversalMeasure "2pc" = SOME (IntInf.fromInt 304800)
             andalso OoxmlUnit.twipToEmu (IntInf.fromInt 1440) = OoxmlUnit.emuPerInch
             andalso OoxmlUnit.emuToTwip (IntInf.fromInt ~1) = IntInf.fromInt 0
             andalso OoxmlUnit.emuToTwip (IntInf.fromInt ~635) = IntInf.fromInt ~1
             andalso OoxmlUnit.formatOnOff OoxmlNs.Strict true = "true"
             andalso OoxmlUnit.formatOnOff OoxmlNs.Transitional true = "1");
      check ("OoxmlUnit.parseUniversalMeasure rejects SML tilde, junk, nan, inf, overflow",
             not (isSome (OoxmlUnit.parseUniversalMeasure "~1in"))
             andalso not (isSome (OoxmlUnit.parseUniversalMeasure "1.e5in"))
             andalso not (isSome (OoxmlUnit.parseUniversalMeasure "1.in"))
             andalso not (isSome (OoxmlUnit.parseUniversalMeasure ".5in"))
             andalso not (isSome (OoxmlUnit.parseUniversalMeasure "1abcpt"))
             andalso not (isSome (OoxmlUnit.parseUniversalMeasure "nanin"))
             andalso not (isSome (OoxmlUnit.parseUniversalMeasure "infin"))
             andalso not (isSome (OoxmlUnit.parseUniversalMeasure "-infpt"))
             andalso not (isSome (OoxmlUnit.parseUniversalMeasure "100000000000000000000000000000000000000000000000000000000000000000in")))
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
      val comp = OoxmlColor.resolve ctx (OoxmlColor.Srgb ("FF8000", [OoxmlColor.Comp]))
      val prst = OoxmlColor.presetColor "cornflowerBlue"
      val dkBlue = OoxmlColor.presetColor "dkBlue"
      val idx2 = OoxmlColor.excelIndexedColor 2
      val cyclicTheme : OoxmlColor.theme = {
        name = "Cyclic", clrSchemeName = "Cyclic",
        colors = [
          (OoxmlColor.Dk1, OoxmlColor.Scheme (OoxmlColor.Accent1, [])),
          (OoxmlColor.Accent1, OoxmlColor.Scheme (OoxmlColor.Dk1, []))
        ],
        fontSchemeName = "Office",
        majorFont = #majorFont OoxmlColor.defaultOfficeTheme,
        minorFont = #minorFont OoxmlColor.defaultOfficeTheme,
        raw = NONE
      }
      val cycResolved = OoxmlColor.resolve {theme = SOME cyclicTheme, colorMap = [], phClr = NONE} (OoxmlColor.Scheme (OoxmlColor.Dk1, []))
      val argb = OoxmlColor.resolve ctx (OoxmlColor.Srgb ("80FF0000", []))
      val sysWin = OoxmlColor.resolve ctx (OoxmlColor.System {name = "window", lastClr = NONE, transforms = []})
      val nanVal = 0.0 / 0.0
      val infVal = 1.0 / 0.0
      val nanClr = OoxmlColor.resolve ctx (OoxmlColor.Srgb ("4472C4", [OoxmlColor.Tint nanVal, OoxmlColor.HueOff infVal]))
      val nanEl = OoxmlColor.writeColorElement OoxmlNs.Transitional (OoxmlColor.Srgb ("4472C4", [OoxmlColor.LumMod nanVal, OoxmlColor.Hue infVal]))
      val nanXml = Xml.write {writeXmlDecl = false, emptyElementSyntax = true, escapeNonAscii = false}
                     {version = XmlName.V1_0, encoding = NONE, standalone = NONE, baseUri = NONE, prolog = [], doctype = NONE, root = nanEl, epilog = []}
      val strictPctXml = Xml.parseWith XmlConfig.default
        "<a:srgbClr xmlns:a=\"http://schemas.openxmlformats.org/drawingml/2006/main\" val=\"4472C4\">\
        \<a:lumMod val=\"1.e1%\"/><a:alpha val=\"~50000\"/><a:satMod val=\"50abc%\"/><a:tint val=\"nan%\"/></a:srgbClr>"
      val parsedPct = OoxmlColor.parseColorElement (#root strictPctXml)
    in
      check ("Theme write/parse roundtrip", #name th2 = "Office Theme" andalso #latin (#minorFont th2) = "Calibri");
      check ("Accent1 resolves to #4472c4", Color.toHex6 acc1 = "#4472c4");
      check ("Tint 0.5 black matches IEC 61966 linear->sRGB oracle (~0.735357)",
             Real.abs (#r (Color.toSrgb tinted) - 0.735357) < 0.001);
      check ("Shade 0.5 white matches IEC 61966 linear->sRGB oracle (~0.735357)",
             Real.abs (#r (Color.toSrgb shaded) - 0.735357) < 0.001);
      check ("Inv turns red to cyan", Color.toHex6 inv = "#00ffff");
      check ("Comp turns #FF8000 to #007fff", Color.toHex6 comp = "#007fff");
      check ("Preset & Office alias colors", isSome prst andalso isSome dkBlue);
      check ("presetColor rejects CSS hex/func/transparent",
             not (isSome (OoxmlColor.presetColor "#ff0000"))
             andalso not (isSome (OoxmlColor.presetColor "rgb(255,0,0)"))
             andalso not (isSome (OoxmlColor.presetColor "transparent")));
      check ("Excel indexed color 2 is red", Option.map Color.toHex6 idx2 = SOME "#ff0000");
      check ("Cyclic theme scheme resolution terminates safely", Color.toHex6 cycResolved = "#000000");
      check ("8-digit AARRGGBB preserves alpha",
             Color.toHex6 argb = "#ff0000" andalso Real.abs (Color.alpha argb - (128.0 / 255.0)) < 0.01);
      check ("System window color defaults to white", Color.toHex6 sysWin = "#ffffff");
      check ("NaN/Inf transforms clamp safely and writeColorElement emits finite XML",
             Real.isFinite (#r (Color.toSrgb nanClr))
             andalso not (String.isSubstring "nan" nanXml)
             andalso not (String.isSubstring "inf" nanXml)
             andalso not (String.isSubstring "~" nanXml));
      check ("parseColorElement handles 1.e1% and rejects tilde/junk/nan",
             case parsedPct of
               SOME (OoxmlColor.Srgb ("4472C4", [OoxmlColor.LumMod v])) => Real.abs (v - 0.1) < 1e~9
             | _ => false)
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
      end;

      (* Audit regression tests: DrawingML overflow/anchor/roundRect/depth, OMML argPr/degHide/nor/depth, Chart strict/axis/NaN/scatter *)
      let
        (* DrawingML: overflow id, WpAnchor roundtrip, negative id formatting, roundRect & NaN guard, deep grpSp *)
        val badSpDoc = Xml.parseWith XmlConfig.default
          "<p:sp xmlns:p=\"http://schemas.openxmlformats.org/presentationml/2006/main\" xmlns:a=\"http://schemas.openxmlformats.org/drawingml/2006/main\">\
          \<p:nvSpPr><p:cNvPr id=\"999999999999999999999999\" name=\"Bad\"/><p:cNvSpPr/><p:nvPr/></p:nvSpPr>\
          \<p:spPr><a:gradFill><a:gsLst><a:gs pos=\"50%\"><a:srgbClr val=\"FF0000\"/></a:gs></a:gsLst></a:gradFill></p:spPr></p:sp>"
        val badSp = OoxmlDrawing.parseShapeNode (#root badSpDoc)
        val anchorWd = OoxmlDrawing.WpAnchor {
          cx = OoxmlUnit.inchToEmu 2.0, cy = OoxmlUnit.inchToEmu 1.0,
          behindDoc = true, wrapKind = "wrapSquare", id = ~3, name = "Float", descr = "Anchored",
          content = OoxmlDrawing.Picture {
            id = ~3, name = "Float", descr = "Anchored",
            blip = OoxmlDrawing.BlipFill {embedRelId = SOME "rId5", linkRelId = NONE, svgRelId = NONE, stretch = true},
            spPr = {xfrm = NONE, geometry = NONE, fill = NONE, line = NONE, has3d = false, raw = NONE},
            raw = NONE
          },
          raw = NONE
        }
        val anchorEl = OoxmlDrawing.writeWordDrawing OoxmlNs.Transitional anchorWd
        val anchorXml = Xml.write {writeXmlDecl = false, emptyElementSyntax = true, escapeNonAscii = false}
                          {version = XmlName.V1_0, encoding = NONE, standalone = NONE, baseUri = NONE, prolog = [], doctype = NONE, root = anchorEl, epilog = []}
        val anchorReparsed = OoxmlDrawing.parseWordDrawing anchorEl
        val rrSegs = OoxmlDrawing.evalPresetGeometry {name = "roundRect", guides = [("adj", IntInf.fromInt 20000)], width = 100.0, height = 50.0}
        val nanGeom = OoxmlDrawing.evalPresetGeometry {name = "rect", guides = [], width = 0.0 / 0.0, height = 50.0}
        val pNs = XmlBuild.ns {prefix = SOME "p", uri = OoxmlNs.nsUri (OoxmlNs.Transitional, OoxmlNs.NsPml)}
        fun mkDeepGrp 0 = #el pNs "sp" [] []
          | mkDeepGrp d = #el pNs "grpSp" [] [Xml.Element (mkDeepGrp (d - 1))]
        val deepGrpRes = OoxmlDrawing.parseShapeNode (mkDeepGrp 180)
        val sheetDoc = OoxmlDrawing.writeSheetDrawing OoxmlNs.Transitional [
          OoxmlDrawing.OneCellAnchor {
            from = {col = 1, colOff = IntInf.fromInt 0, row = 2, rowOff = IntInf.fromInt 0},
            cx = OoxmlUnit.inchToEmu 1.0, cy = OoxmlUnit.inchToEmu 1.0,
            content = OoxmlDrawing.Picture {
              id = 7, name = "P1", descr = "Pic",
              blip = OoxmlDrawing.BlipFill {embedRelId = SOME "rId1", linkRelId = NONE, svgRelId = NONE, stretch = true},
              spPr = {xfrm = NONE, geometry = NONE, fill = NONE, line = NONE, has3d = false, raw = NONE},
              raw = NONE
            },
            raw = NONE
          }
        ]
        val sheetAnchors = OoxmlDrawing.parseSheetDrawing sheetDoc

        (* OMML: argPr/degHide/nor="0"/Maction minInt/deep nesting *)
        val radXml = Xml.parseWith XmlConfig.default
          "<m:oMath xmlns:m=\"http://schemas.openxmlformats.org/officeDocument/2006/math\">\
          \<m:rad><m:radPr><m:degHide m:val=\"1\"/></m:radPr><m:deg><m:argPr/></m:deg>\
          \<m:e><m:argPr/><m:r><m:rPr><m:nor m:val=\"0\"/></m:rPr><m:t>x</m:t></m:r></m:e></m:rad></m:oMath>"
        val radParsed = Option.valOf (OoxmlMath.parseElement (#root radXml))
        val dotMml = OoxmlMath.toMathml {isParagraph = false, nodes = [OoxmlMath.MRun {text = ".", script = NONE, style = NONE, normal = false}], raw = NONE}
        val minSel = Option.getOpt (Int.minInt, ~1073741824)
        val minActOmml = OoxmlMath.fromMathml (MathmlBuild.math MathmlTypes.Inline [
          MathmlTypes.Maction {attrs = MathmlTypes.emptyAttrs, actiontype = "toggle", selection = minSel, children = [MathmlBuild.mi "z"]}
        ])
        fun mkDeepFrac 0 = OoxmlMath.MRun {text = "x", script = NONE, style = NONE, normal = false}
          | mkDeepFrac d = OoxmlMath.MFrac {kind = OoxmlMath.BarFrac, num = [mkDeepFrac (d - 1)], den = [OoxmlMath.MRun {text = "1", script = NONE, style = NONE, normal = false}]}
        val deepMathExpr = {isParagraph = false, nodes = [mkDeepFrac 160], raw = NONE}
        val deepMathTxt = OoxmlMath.toPlainText deepMathExpr
        val _ = OoxmlMath.toMathml deepMathExpr
        val _ = OoxmlMath.writeElement OoxmlNs.Strict deepMathExpr

        (* Chart: strict real "1.e2", overflow idx, axis title & numFmt roundtrip, NaN/Inf/neg serialization, scatter axes, 1000-point update *)
        val cDoc = Xml.parseWith XmlConfig.default
          "<c:chartSpace xmlns:c=\"http://schemas.openxmlformats.org/drawingml/2006/chart\">\
          \<c:chart><c:plotArea><c:barChart><c:ser><c:idx val=\"999999999999999999999\"/><c:order val=\"0\"/>\
          \<c:cat><c:numRef><c:f>Sheet1!$A$1:$A$2</c:f><c:numCache><c:pt idx=\"0\"><c:v>2025</c:v></c:pt><c:pt idx=\"1\"><c:v>2026</c:v></c:pt></c:numCache></c:numRef></c:cat>\
          \<c:val><c:numLit><c:pt idx=\"0\"><c:v>1.e2</c:v></c:pt><c:pt idx=\"1\"><c:v>~5</c:v></c:pt><c:pt idx=\"2\"><c:v>nan</c:v></c:pt></c:numLit></c:val>\
          \</c:ser></c:barChart></c:plotArea></c:chart></c:chartSpace>"
        val cParsed = OoxmlChart.parse cDoc
        val scatterCh : OoxmlChart.chart = {
          title = SOME "Scatter",
          plots = [(OoxmlChart.ScatterChart {style = "lineMarker"}, [{
            idx = ~1, order = 0, name = NONE, categories = NONE,
            xValues = SOME {formula = NONE, formatCode = NONE, values = [(0, 1.0), (1, 0.0 / 0.0)]},
            values = SOME {formula = NONE, formatCode = NONE, values = [(0, 2.0), (1, 1.0 / 0.0)]},
            bubbleSizes = NONE, raw = NONE
          }])],
          axes = [{id = 10, kind = "valAx", position = "b", title = SOME "X Axis", numFmt = SOME "0.00", crossAx = 20, minVal = SOME (0.0 / 0.0), maxVal = SOME 10.0, raw = NONE}],
          legendPos = NONE, externalDataRelId = NONE, raw = NONE
        }
        val scatterDoc = OoxmlChart.write OoxmlNs.Strict scatterCh
        val scatterXml = Xml.write {writeXmlDecl = false, emptyElementSyntax = true, escapeNonAscii = false} scatterDoc
        val scatterReparsed = OoxmlChart.parse scatterDoc
        val scatterDefAxes = OoxmlChart.parse (OoxmlChart.write OoxmlNs.Transitional {
          title = NONE, plots = [(OoxmlChart.ScatterChart {style = "lineMarker"}, [])],
          axes = [], legendPos = NONE, externalDataRelId = NONE, raw = NONE
        })
        val bigUpdated = OoxmlChart.updateSeriesValues {
          seriesIdx = 0, values = List.tabulate (1000, fn i => Real.fromInt i), formula = NONE
        } ch1
      in
        check ("DrawingML overflow id safe and gradFill 50% parsed",
               case badSp of
                 SOME (OoxmlDrawing.Shape {id = 0, spPr = {fill = SOME (OoxmlDrawing.GradFill {stops = [(p, _)], ...}), ...}, ...}) =>
                   Real.abs (p - 0.5) < 1e~9
               | _ => false);
        check ("writeWordDrawing roundtrips WpAnchor without tilde",
               not (String.isSubstring "~" anchorXml)
               andalso (case anchorReparsed of
                          SOME (OoxmlDrawing.WpAnchor {behindDoc = true, wrapKind = "wrapSquare", ...}) => true
                        | _ => false));
        check ("evalPresetGeometry roundRect emits 8 segments & rejects NaN",
               (case rrSegs of SOME [segs] => length segs = 8 | _ => false)
               andalso not (isSome nanGeom));
        check ("Deep grpSp nesting terminates safely", isSome deepGrpRes);
        check ("writeSheetDrawing roundtrips OneCellAnchor Picture",
               case sheetAnchors of [OoxmlDrawing.OneCellAnchor {content = OoxmlDrawing.Picture {name = "P1", ...}, ...}] => true | _ => false);
        check ("OMML skips argPr, respects degHide and nor=0",
               case #nodes radParsed of
                 [OoxmlMath.MRad {deg = NONE, base = [OoxmlMath.MRun {text = "x", normal = false, ...}]}] => true
               | _ => false);
        check ("OMML toMathml does not classify bare '.' as Mn",
               case #body dotMml of MathmlTypes.Mn _ :: _ => false | _ => true);
        check ("OMML fromMathml Maction Int.minInt safe & deep nesting terminates",
               OoxmlMath.toPlainText minActOmml = "z" andalso size deepMathTxt > 0);
        check ("Chart parses 1.e2, numRef categories, rejects tilde/nan/overflow",
               case #plots cParsed of
                 [(_, [ser])] =>
                   #idx ser = 0
                   andalso (case #categories ser of SOME {values = [(0, "2025"), (1, "2026")], ...} => true | _ => false)
                   andalso (case #values ser of SOME {values = [(0, v)], ...} => Real.abs (v - 100.0) < 1e~9 | _ => false)
               | _ => false);
        check ("Chart write preserves axis title & numFmt and never emits nan/inf/tilde",
               not (String.isSubstring "nan" scatterXml)
               andalso not (String.isSubstring "inf" scatterXml)
               andalso not (String.isSubstring "~" scatterXml)
               andalso (case #axes scatterReparsed of
                          [ax] => #title ax = SOME "X Axis" andalso #numFmt ax = SOME "0.00"
                        | _ => false));
        check ("ScatterChart default axes are both valAx",
               case #axes scatterDefAxes of
                 [a1, a2] => #kind a1 = "valAx" andalso #kind a2 = "valAx"
               | _ => false);
        check ("Chart updateSeriesValues 1000 points succeeds linearly",
               case #plots bigUpdated of
                 [(_, [ser])] => (case #values ser of SOME {values, ...} => length values = 1000 | NONE => false)
               | _ => false)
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
