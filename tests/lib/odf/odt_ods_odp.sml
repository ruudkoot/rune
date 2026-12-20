(* libraries: test/unit binary xml calendar color geom2d image png zip relaxng pretty formula odf/package *)
(* End-to-end tests for OdfOdt, OdfOds, OdfOdsStream, Formula, OdfOdp,
   OdfDraw, OdfChart, OdfMath, OdfStyle, OdfDataStyle, OdfValidate (with
   pure-SML lib/relaxng!), and Odf facade (docs/plans/lib/odf.md, M4-M11). *)
structure OdfOdtOdsOdpTests =
struct
  fun check msg b = Expect.that (msg, b)

  fun testOdtCreateReadAndSurgicalEdit () =
    let
      val ed = OdfOdt.createEditor {version = OdfNs.V1_3}
      val () = OdfOdt.setHeader ed "Header Banner"
      val () = OdfOdt.setFooter ed "Footer Page"
      val () = OdfOdt.appendHeading ed {level = 1, text = "Quarterly Review", styleName = NONE}
      val () = OdfOdt.appendParagraph ed {text = "Hello   world\tline1\nline2", styleName = NONE}
      val () = OdfOdt.appendList ed {items = ["Alpha", "Beta"], styleName = NONE}
      val () = OdfOdt.appendTable ed {name = "Metrics", rows = [["Metric", "Val"], ["Latency", "12ms"]]}
      val () = OdfOdt.setUserField ed {name = "Author", value = "Rune"}
      val () = OdfOdt.addComment ed {creator = "Alice", date = SOME "2026-12-14T00:00:00Z", text = "Looks good!"}
      val () = OdfOdt.addFootnote ed {id = "ftn1", citation = "1", text = "Footnote details."}
      val img = Image.fromBytes {width = 2, height = 2, layout = Image.Rgb8, colorSpace = Image.SRgb, alpha = Image.Opaque,
                                 bytes = Word8Vector.tabulate (12, fn _ => 0wx80)}
      val pngBytes = Png.encode img
      val picPath = OdfOdt.addImage ed {bytes = pngBytes, widthMm = NONE, heightMm = NONE, caption = SOME "Fig 1"}
      val mathPrefix = OdfOdt.addMath ed {formula = OdfMath.fromLatex "\\frac{a^2 + b^2}{c}", widthMm = 30.0, heightMm = 12.0}
      (* Embed a synthetic StarBasic macro entry to prove surgical raw-copy preservation! *)
      val () = OdfPackage.setEntryBytes (OdfOdt.packageEditor ed) {
        path = "Basic/Standard/Module1.xml", mediaType = "text/xml",
        data = Byte.stringToBytes "<script:module>REM keep me</script:module>"
      }
      val odt1 = OdfOdt.commitToBytes OdfPackage.defaultWriteOptions ed
      val () = OdfOdt.closeEditor ed

      (* Surgical edit: update table cell & replace text, verify macro + image survive raw! *)
      val ed2 = OdfOdt.editBytes odt1
      val cellOk = OdfOdt.setTableCellText ed2 {tableIdx = 0, row = 1, col = 1, text = "8ms"}
      val repCnt = OdfOdt.replaceText ed2 {find = "Quarterly", replace = "Annual"}
      val odt2 = OdfOdt.commitToBytes OdfPackage.defaultWriteOptions ed2
      val () = OdfOdt.closeEditor ed2

      val doc = OdfOdt.openBytes odt2
      val pkg = OdfOdt.packageOf doc
      val txt = OdfOdt.extractText doc
      val sec = OdfValidate.auditSecurity pkg
      val mathDoc = OdfPackage.readEntryXml (pkg, mathPrefix ^ "content.xml")
      val mathAst = OdfMath.parseDocument mathDoc
      val revCount = OdfOdt.acceptAllRevisions ed2
      val prettyS = Pretty.render 80 (OdfOdt.toPretty doc)
      val () = OdfOdt.close doc
    in
      check "table cell updated" cellOk;
      check "replaceText matched" (repCnt = 1);
      check "text reflects edits and section 6.1.2 whitespace"
        (String.isSubstring "Annual Review" txt andalso String.isSubstring "Hello   world\tline1\nline2" txt andalso String.isSubstring "8ms" txt);
      check "headers/footers/notes/annotations/userFields read back"
        (OdfOdt.headers (OdfOdt.openBytes odt2) = ["Header Banner"]
         andalso OdfOdt.footers (OdfOdt.openBytes odt2) = ["Footer Page"]
         andalso length (OdfOdt.notes (OdfOdt.openBytes odt2)) = 1
         andalso length (OdfOdt.annotations (OdfOdt.openBytes odt2)) = 1
         andalso OdfOdt.userFields (OdfOdt.openBytes odt2) = [("Author", "Rune")]);
      check "Pictures + Basic macro preserved losslessly"
        (OdfPackage.hasEntry (OdfPackage.openBytes odt2, picPath) andalso #hasMacros sec);
      check "MathML roundtrip + acceptAllRevisions + toPretty"
        (String.isSubstring "a^2" (OdfMath.toPlainText mathAst)
         andalso revCount = 0
         andalso String.isSubstring "ODT (" prettyS)
    end

  fun testOdsFormulaRepeatSplitAndStream () =
    let
      (* Build an .ods with a repeated row block & repeated cell block, then surgically edit the middle! *)
      val ed = OdfOds.createEditor {version = OdfNs.V1_3}
      val () = OdfOds.addSheet ed "Data"
      val () = OdfOds.setCell ed {sheet = "Data", row = 1, col = 1, value = OdfOds.CellFloat 10.0}
      val () = OdfOds.setCell ed {sheet = "Data", row = 2, col = 1, value = OdfOds.CellFloat 20.0}
      val () = OdfOds.setCell ed {sheet = "Data", row = 3, col = 1, value = OdfOds.CellFloat 30.0}
      val () = OdfOds.setFormula ed {sheet = "Data", row = 4, col = 1, formula = "of:=SUM([.A1:.A3])", cachedValue = NONE}
      val () = OdfOds.setFormula ed {sheet = "Data", row = 5, col = 1, formula = "of:=AVERAGE([.A1:.A3])", cachedValue = NONE}
      val () = OdfOds.setFormula ed {sheet = "Data", row = 6, col = 1, formula = "of:=IF([.A4]>50;\"BIG\";\"SMALL\")", cachedValue = NONE}
      val () = OdfOds.setCell ed {sheet = "Data", row = 10, col = 5, value = OdfOds.CellCurrency {amount = 42.5, currency = "EUR"}}
      val () = OdfOds.addComment ed {sheet = "Data", row = 1, col = 1, creator = "Tester", text = "Initial input"}
      val () = OdfOds.setNamedRange ed {name = "Inputs", range = "$Data.$A$1:$Data.$A$3", baseCell = "$Data.$A$1"}
      val recalcN = OdfOds.recalculate ed
      val odsBytes = OdfOds.commitToBytes OdfPackage.defaultWriteOptions ed
      val () = OdfOds.closeEditor ed

      (* Surgically edit row 7 (inside the repeated empty row span 7..9!) and col 3 (inside repeated empty col span!) *)
      val ed2 = OdfOds.editBytes odsBytes
      val () = OdfOds.setCell ed2 {sheet = "Data", row = 7, col = 3, value = OdfOds.CellString "SplitOk"}
      val odsBytes2 = OdfOds.commitToBytes OdfPackage.defaultWriteOptions ed2
      val () = OdfOds.closeEditor ed2

      val wb = OdfOds.openBytes odsBytes2
      val vSum = OdfOds.evaluateCell (wb, "Data", 4, 1)
      val vAvg = OdfOds.evaluateCell (wb, "Data", 5, 1)
      val vIf  = OdfOds.evaluateCell (wb, "Data", 6, 1)
      val cSplit = OdfOds.readCell (wb, "Data", 7, 3)
      val cAfter = OdfOds.readCell (wb, "Data", 10, 5)
      val () = OdfOds.close wb

      (* O(1) Streaming writer + reader roundtrip *)
      val (sw, done) = OdfOdsStream.writeToBytes {version = OdfNs.V1_3, zipOptions = Zip.defaultWriteOptions}
      val shw = OdfOdsStream.beginSheet sw "Streamed"
      val () = OdfOdsStream.writeRow shw [OdfOds.CellString "Key", OdfOds.CellString "Val"]
      val () = OdfOdsStream.writeRow shw [OdfOds.CellString "A", OdfOds.CellFloat 123.5]
      val () = OdfOdsStream.endSheet shw
      val () = OdfOdsStream.finishWriter sw
      val streamOds = done ()
      val sPkg = OdfPackage.openBytes streamOds
      val rowCnt = OdfOdsStream.foldRows OdfOds.defaultReadLimits sPkg (fn (_, n) => n + 1) 0
      val sMimeOk = OdfPackage.mimetypeOffset30Ok sPkg
      val () = OdfPackage.close sPkg

      (* OpenFormula Excel A1 bridge + shift + B45 duration > 34y *)
      val fAst = Formula.parse Formula.ExcelA1 "SUM(A1:A3, 5)"
      val fShifted = Formula.shift {dRow = 2, dCol = 1} fAst
      val longDur = DateTime.durationFromSeconds (Option.valOf (IntInf.fromString "2000000000"))
      val durXml = Xml.parseBytes XmlConfig.default (Byte.stringToBytes
        ("<office:document-styles xmlns:office=\"" ^ OdfNs.nsOffice ^ "\" xmlns:style=\"" ^ OdfNs.nsStyle ^ "\" xmlns:number=\"" ^ OdfNs.nsNumber ^ "\"><office:styles>"
         ^ "<number:time-style style:name=\"T1\"><number:hours/><number:text>:</number:text><number:minutes number:style=\"long\"/><number:text>:</number:text><number:seconds number:style=\"long\"/></number:time-style></office:styles></office:document-styles>"))
      val durReg = OdfDataStyle.parseRegistry {stylesXml = SOME durXml, contentXml = NONE}
      val durFmt = Option.valOf (OdfDataStyle.find (durReg, "T1"))
      val odsPretty = Pretty.render 80 (OdfOds.toPretty wb)
    in
      check "recalculate updated 3 formulas" (recalcN = 3);
      check "SUM evaluates to 60" (case vSum of Formula.VNum r => Real.abs (r - 60.0) < 1.0e~9 | _ => false);
      check "AVERAGE evaluates to 20" (case vAvg of Formula.VNum r => Real.abs (r - 20.0) < 1.0e~9 | _ => false);
      check "IF evaluates to BIG" (case vIf of Formula.VStr "BIG" => true | _ => false);
      check "repeated row/col split preserves neighbors"
        (isSome cSplit andalso #displayText (valOf cSplit) = "SplitOk"
         andalso isSome cAfter andalso (case #value (valOf cAfter) of OdfOds.CellCurrency {currency = "EUR", ...} => true | _ => false));
      check "OdfOdsStream writes offset-30 mimetype & streams back 2 rows" (sMimeOk andalso rowCnt = 2);
      check "OpenFormula <-> Excel A1 + shift"
        (Formula.toString Formula.ExcelA1 fAst = "SUM(A1:A3,5)" andalso Formula.toString Formula.OpenFormula fShifted = "of:=SUM([.B3:.B5];5)");
      check "B45: formatDuration handles >34y without overflow + OdfOds.toPretty"
        (String.isSubstring "555555:" (OdfDataStyle.formatDuration durFmt longDur)
         andalso String.isSubstring "ODS (" odsPretty)
    end

  fun testOdpDrawChartAndRelaxNgValidate () =
    let
      val ed = OdfOdp.createPresentationEditor {version = OdfNs.V1_3}
      val _ = OdfOdp.addTitleAndBodySlide ed {
        name = "Slide1", title = "OpenDocument Deck",
        bullets = ["Pure SML", "RELAX NG validated"], notes = SOME "Speaker notes for slide 1"
      }
      val _ = OdfOdp.addPathShape ed {
        pageIdx = 0, name = "Arrow",
        box = {x = 20.0, y = 20.0, width = 50.0, height = 30.0},
        viewBox = "0 0 100 100", svgD = "M 0 0 L 100 50 L 0 100 Z"
      }
      val _ = OdfOdp.clonePage ed {pageIdx = 0, newName = "Slide2"}
      val _ = OdfOdp.reorderPages ed [1, 0]
      val odpBytes = OdfOdp.commitToBytes OdfPackage.defaultWriteOptions ed
      val () = OdfOdp.closeEditor ed

      val deck = OdfOdp.openBytes odpBytes
      val pgs = OdfOdp.pages deck
      val hasPathSegs =
        List.exists (fn OdfDraw.Path {segs, ...} => length segs = 3 | _ => false) (#shapes (hd pgs))

      (* Chart roundtrip *)
      val ch0 : OdfChart.chart = {
        chartClass = "chart:bar", title = SOME "Sales", subtitle = NONE,
        categories = ["Q1", "Q2"], series = [{label = SOME "2026", valuesRange = NONE, values = [10.0, 25.0], styleName = NONE}],
        raw = NONE
      }
      val ch1 = OdfChart.updateSeriesValues {seriesIdx = 0, values = [15.0, 30.0]} ch0
      val chParsed = OdfChart.parse (OdfChart.write OdfNs.V1_3 ch1)

      (* Tier 3 pure-SML RELAX NG validation via lib/relaxng! *)
      val miniManifestRng =
        "namespace manifest = \"urn:oasis:names:tc:opendocument:xmlns:manifest:1.0\"\n" ^
        "start = element manifest:manifest {\n" ^
        "  attribute manifest:version { text }?,\n" ^
        "  element manifest:file-entry {\n" ^
        "    attribute manifest:full-path { text },\n" ^
        "    attribute manifest:media-type { text },\n" ^
        "    attribute manifest:version { text }?\n" ^
        "  }+\n" ^
        "}\n"
      val mfSchema = RelaxNg.compileCompactString RngConfig.default miniManifestRng
      val valRep = OdfValidate.validateWithRelaxNg {contentSchema = NONE, manifestSchema = SOME mfSchema} (OdfOdp.packageOf deck)
      val odpPretty = Pretty.render 80 (OdfOdp.toPretty deck)
      val () = OdfOdp.close deck
    in
      check "ODP has 2 reordered slides with notes" (length pgs = 2 andalso #name (hd pgs) = "Slide2" andalso isSome (#notes (hd pgs)));
      check "draw:path svg:d bridged to 3 Geom2d segments" hasPathSegs;
      check "OdfChart roundtrip" (#title chParsed = SOME "Sales" andalso length (#series chParsed) = 1);
      check "OdfValidate Tier 3 pure-SML RelaxNg passes & OdfOdp.toPretty"
        (#valid valRep andalso String.isSubstring "ODP (" odpPretty)
    end

  val tests =
    Test.describe "odf/odt-ods-odp"
      [Test.it "odt-create-read-and-surgical-edit" testOdtCreateReadAndSurgicalEdit,
       Test.it "ods-formula-repeat-split-and-stream" testOdsFormulaRepeatSplitAndStream,
       Test.it "odp-draw-chart-and-relaxng-validate" testOdpDrawChartAndRelaxNgValidate]
end

structure OdfOdtOdsOdpTestsMain = Main (struct val name = "odf/odt-ods-odp" val tests = OdfOdtOdsOdpTests.tests end)
val () = OdfOdtOdsOdpTestsMain.main ()
