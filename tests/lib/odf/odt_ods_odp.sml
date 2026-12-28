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
      val odsPretty = Pretty.render 80 (OdfOds.toPretty wb)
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

  fun makeRawOdf (mime : string, extraEntries : (string * string) list) : Word8Vector.vector =
    let
      val (zw, done) = ZipStream.writeToBytes Zip.defaultWriteOptions
      val () = ZipStream.addStoredRaw zw {name = "mimetype", data = Byte.stringToBytes mime, dosTime = NONE}
      val mfEntriesXml =
        String.concat (List.map (fn (p, _) =>
          "<manifest:file-entry manifest:full-path=\"" ^ p ^ "\" manifest:media-type=\"text/xml\"/>") extraEntries)
      val mfXml =
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?>" ^
        "<manifest:manifest xmlns:manifest=\"" ^ OdfNs.nsManifest ^ "\" manifest:version=\"1.3\">" ^
        "<manifest:file-entry manifest:full-path=\"/\" manifest:version=\"1.3\" manifest:media-type=\"" ^ mime ^ "\"/>" ^
        mfEntriesXml ^
        "</manifest:manifest>"
      val () = ZipStream.addEntry zw (Zip.makeEntryHeader "META-INF/manifest.xml", Byte.stringToBytes mfXml)
      val () = List.app (fn (p, body) =>
        ZipStream.addEntry zw (Zip.makeEntryHeader p, Byte.stringToBytes body)) extraEntries
      val () = ZipStream.finishWriter zw
    in done () end

  fun expectOdfError (f : unit -> 'a, pred : OdfPackage.error_kind -> bool) : bool =
    (ignore (f ()); false)
    handle OdfPackage.OdfError {kind, ...} => pred kind
         | _ => false

  fun testSecurityHardening () =
    let
      val nsDecl =
        "xmlns:office=\"" ^ OdfNs.nsOffice ^ "\" xmlns:table=\"" ^ OdfNs.nsTable ^
        "\" xmlns:text=\"" ^ OdfNs.nsText ^ "\" xmlns:style=\"" ^ OdfNs.nsStyle ^
        "\" xmlns:fo=\"" ^ OdfNs.nsFo ^ "\" xmlns:draw=\"" ^ OdfNs.nsDraw ^
        "\" xmlns:svg=\"" ^ OdfNs.nsSvg ^ "\" xmlns:xlink=\"" ^ OdfNs.nsXlink ^
        "\" xmlns:number=\"" ^ OdfNs.nsNumber ^ "\" xmlns:script=\"" ^ OdfNs.nsScript ^ "\""

      (* 1. OdfOdsStream MUST forbid <!DOCTYPE> / entity expansion just like OdfPackage.readEntryXml *)
      val doctypeContent =
        "<!DOCTYPE x [<!ENTITY a \"boom\">]>" ^
        "<office:document-content " ^ nsDecl ^ " office:version=\"1.3\">" ^
        "<office:body><office:spreadsheet><table:table table:name=\"S1\">" ^
        "<table:table-row><table:table-cell office:value-type=\"string\"><text:p>&a;</text:p></table:table-cell></table:table-row>" ^
        "</table:table></office:spreadsheet></office:body></office:document-content>"
      val doctypePkg = OdfPackage.openBytes (makeRawOdf (OdfNs.mimeTypeOf OdfNs.Spreadsheet, [("content.xml", doctypeContent)]))
      val streamForbidsDoctype =
        expectOdfError (fn () => OdfOdsStream.foldRows OdfOds.defaultReadLimits doctypePkg (fn (_, n) => n + 1) 0,
          fn OdfPackage.ForbiddenDoctype _ => true | _ => false)
      val () = OdfPackage.close doctypePkg

      (* 2. Huge >64-bit repeat counts raise SecurityLimitExceeded (not Overflow), while trailing empty repeats succeed *)
      val hugeNonEmptyContent =
        "<office:document-content " ^ nsDecl ^ " office:version=\"1.3\">" ^
        "<office:body><office:spreadsheet><table:table table:name=\"Huge\">" ^
        "<table:table-row table:number-rows-repeated=\"999999999999999999999999999999999\">" ^
        "<table:table-cell office:value-type=\"float\" office:value=\"1\"><text:p>1</text:p></table:table-cell>" ^
        "</table:table-row></table:table></office:spreadsheet></office:body></office:document-content>"
      val hugePkg = OdfPackage.openBytes (makeRawOdf (OdfNs.mimeTypeOf OdfNs.Spreadsheet, [("content.xml", hugeNonEmptyContent)]))
      val domRejectsHugeRep =
        expectOdfError (fn () => OdfOds.readSheetCells (OdfOds.fromPackage hugePkg, "Huge"),
          fn OdfPackage.SecurityLimitExceeded => true | _ => false)
      val streamRejectsHugeRep =
        expectOdfError (fn () => OdfOdsStream.foldRows OdfOds.defaultReadLimits hugePkg (fn (_, n) => n + 1) 0,
          fn OdfPackage.SecurityLimitExceeded => true | _ => false)
      val () = OdfPackage.close hugePkg

      val singleRowColBomb =
        "<office:document-content " ^ nsDecl ^ " office:version=\"1.3\">" ^
        "<office:body><office:spreadsheet><table:table table:name=\"Wide\">" ^
        "<table:table-row><table:table-cell table:number-columns-repeated=\"999999999999999\" office:value-type=\"string\"><text:p>x</text:p></table:table-cell></table:table-row>" ^
        "</table:table></office:spreadsheet></office:body></office:document-content>"
      val widePkg = OdfPackage.openBytes (makeRawOdf (OdfNs.mimeTypeOf OdfNs.Spreadsheet, [("content.xml", singleRowColBomb)]))
      val streamRejectsWide =
        expectOdfError (fn () => OdfOdsStream.foldRows OdfOds.defaultReadLimits widePkg (fn (_, n) => n + 1) 0,
          fn OdfPackage.SecurityLimitExceeded => true | _ => false)
      val () = OdfPackage.close widePkg

      val trailingEmptyContent =
        "<office:document-content " ^ nsDecl ^ " office:version=\"1.3\">" ^
        "<office:body><office:spreadsheet><table:table table:name=\"Calc\">" ^
        "<table:table-row><table:table-cell office:value-type=\"float\" office:value=\"7\"><text:p>7</text:p></table:table-cell>" ^
        "<table:table-cell table:number-columns-repeated=\"16383\"/></table:table-row>" ^
        "<table:table-row table:number-rows-repeated=\"1048575\"><table:table-cell table:number-columns-repeated=\"16384\"/></table:table-row>" ^
        "</table:table></office:spreadsheet></office:body></office:document-content>"
      val emptyTailPkg = OdfPackage.openBytes (makeRawOdf (OdfNs.mimeTypeOf OdfNs.Spreadsheet, [("content.xml", trailingEmptyContent)]))
      val tailDomCnt = length (OdfOds.readSheetCells (OdfOds.fromPackage emptyTailPkg, "Calc"))
      val tailStreamCnt = OdfOdsStream.foldRows OdfOds.defaultReadLimits emptyTailPkg (fn (_, n) => n + 1) 0
      val () = OdfPackage.close emptyTailPkg

      (* 3. OdfOdt <text:s> huge c overflow & cumulative space-expansion cap *)
      val hugeSpaceXml = Xml.parseBytes XmlConfig.default (Byte.stringToBytes (
        "<text:p " ^ nsDecl ^ ">a<text:s text:c=\"999999999999999999999999\"/>b</text:p>"))
      val hugeSpaceDecoded = OdfOdt.decodeWhitespaceNodes (#children (#root hugeSpaceXml))
      val repeatedSpaces = String.concat (List.tabulate (24, fn _ => "<text:s text:c=\"4096\"/>"))
      val cumSpaceXml = Xml.parseBytes XmlConfig.default (Byte.stringToBytes (
        "<text:p " ^ nsDecl ^ ">" ^ repeatedSpaces ^ "</text:p>"))
      val cumSpaceLen = String.size (OdfOdt.decodeWhitespaceNodes (#children (#root cumSpaceXml)))

      (* 4. OdfStyle cycle, deep chain (1200 styles), auto/common same-name parent, % font-size, fo:margin shorthand *)
      val deepStylesBody =
        String.concat (List.tabulate (1200, fn i =>
          "<style:style style:name=\"D" ^ Int.toString i ^ "\" style:family=\"paragraph\"" ^
          (if i = 0 then "><style:text-properties fo:font-size=\"10pt\" fo:font-weight=\"bold\"/></style:style>"
           else " style:parent-style-name=\"D" ^ Int.toString (i - 1) ^ "\"/>")))
      val styleXmlDoc = Xml.parseBytes XmlConfig.default (Byte.stringToBytes (
        "<office:document-styles " ^ nsDecl ^ "><office:styles>" ^
        "<style:style style:name=\"CycA\" style:family=\"paragraph\" style:parent-style-name=\"CycB\"><style:text-properties fo:font-style=\"italic\"/></style:style>" ^
        "<style:style style:name=\"CycB\" style:family=\"paragraph\" style:parent-style-name=\"CycA\"/>" ^
        "<style:style style:name=\"P1\" style:family=\"paragraph\"><style:text-properties fo:font-weight=\"bold\" fo:font-size=\"12pt\"/><style:paragraph-properties fo:margin=\"10pt\"/></style:style>" ^
        "<style:style style:name=\"Big\" style:family=\"paragraph\" style:parent-style-name=\"P1\"><style:text-properties fo:font-size=\"150%\"/></style:style>" ^
        deepStylesBody ^
        "</office:styles></office:document-styles>"))
      val contentAutoStyleDoc = Xml.parseBytes XmlConfig.default (Byte.stringToBytes (
        "<office:document-content " ^ nsDecl ^ "><office:automatic-styles>" ^
        "<style:style style:name=\"P1\" style:family=\"paragraph\" style:parent-style-name=\"P1\"><style:text-properties fo:font-style=\"italic\"/></style:style>" ^
        "</office:automatic-styles></office:document-content>"))
      val sh = OdfStyle.parseStyleSheet {stylesXml = SOME styleXmlDoc, contentXml = SOME contentAutoStyleDoc}
      val cycTp = OdfStyle.resolveTextProps (sh, OdfStyle.FamParagraph, SOME "CycA")
      val deepMidTp = OdfStyle.resolveTextProps (sh, OdfStyle.FamParagraph, SOME "D500")
      val deepTp = OdfStyle.resolveTextProps (sh, OdfStyle.FamParagraph, SOME "D1199")
      val shadowTp = OdfStyle.resolveTextProps (sh, OdfStyle.FamParagraph, SOME "P1")
      val pctTp = OdfStyle.resolveTextProps (sh, OdfStyle.FamParagraph, SOME "Big")
      val marginPp = OdfStyle.resolveParaProps (sh, SOME "P1")

      (* 5. OdfDataStyle OOM/Overflow/NaN/Inf/negative-zero/negative-duration/fractional-seconds/negative-year *)
      val dsXml = Xml.parseBytes XmlConfig.default (Byte.stringToBytes (
        "<office:document-styles " ^ nsDecl ^ "><office:styles>" ^
        "<number:number-style style:name=\"NBomb\"><number:number number:min-integer-digits=\"999999999999999\" number:decimal-places=\"999999999999999\"/></number:number-style>" ^
        "<number:number-style style:name=\"NInt\"><number:number number:decimal-places=\"0\" number:grouping=\"true\"/></number:number-style>" ^
        "<number:number-style style:name=\"NDec2\"><number:number number:decimal-places=\"2\" number:grouping=\"true\"/></number:number-style>" ^
        "<number:number-style style:name=\"NK\"><number:number number:decimal-places=\"1\" number:display-factor=\"1000\"/></number:number-style>" ^
        "<number:time-style style:name=\"TSec2\"><number:hours number:style=\"long\"/><number:text>:</number:text><number:minutes number:style=\"long\"/><number:text>:</number:text><number:seconds number:style=\"long\" number:decimal-places=\"2\"/></number:time-style>" ^
        "<number:date-style style:name=\"DFull\"><number:year number:style=\"long\"/><number:text>-</number:text><number:quarter/><number:text>-</number:text><number:day-of-week/></number:date-style>" ^
        "</office:styles></office:document-styles>"))
      val dsReg = OdfDataStyle.parseRegistry {stylesXml = SOME dsXml, contentXml = NONE}
      val dsBomb = valOf (OdfDataStyle.find (dsReg, "NBomb"))
      val dsInt = valOf (OdfDataStyle.find (dsReg, "NInt"))
      val dsDec2 = valOf (OdfDataStyle.find (dsReg, "NDec2"))
      val dsK = valOf (OdfDataStyle.find (dsReg, "NK"))
      val dsSec2 = valOf (OdfDataStyle.find (dsReg, "TSec2"))
      val dsFull = valOf (OdfDataStyle.find (dsReg, "DFull"))
      val bombFmtOk = String.size (OdfDataStyle.formatNumber dsBomb 42.0) <= 100
      val bigIntFmt = OdfDataStyle.formatNumber dsInt 1.0e20
      val nanFmt = OdfDataStyle.formatNumber dsDec2 (Real.posInf / Real.posInf)
      val negZeroFmt = OdfDataStyle.formatNumber dsDec2 ~0.001
      val dispFactorFmt = OdfDataStyle.formatNumber dsK 2500.0
      val negDurFmt = OdfDataStyle.formatDuration dsSec2 (DateTime.durationFromNanos (IntInf.~ (valOf (IntInf.fromString "3723450000000"))))
      val bceDate = DateTime.makePlain (CivilDate.fromYmd {year = ~5, month = 1, day = 15}, TimeOfDay.fromHmsNano {hour = 0, minute = 0, second = 0, nanosecond = 0})
      val bceFmt = OdfDataStyle.formatDate dsFull bceDate

      (* 6. OdfDraw href traversal sanitization + ODF 6.1.2 / <text:list> inside shapes *)
      val drawXml = Xml.parseBytes XmlConfig.default (Byte.stringToBytes (
        "<draw:page " ^ nsDecl ^ ">" ^
        "<draw:frame draw:name=\"Evil\"><draw:image xlink:href=\"../../etc/passwd\"/><draw:object xlink:href=\"/etc/shadow\"/></draw:frame>" ^
        "<draw:frame draw:name=\"Good\"><draw:text-box><text:list><text:list-item><text:p>Bullet <text:s text:c=\"2\"/>text</text:p></text:list-item></text:list></draw:text-box>" ^
        "<draw:image xlink:href=\"Pictures/ok.png\"/><draw:object xlink:href=\"./Object 1/\"/></draw:frame>" ^
        "</draw:page>"))
      val parsedShapes = OdfDraw.parseShapes (#root drawXml)
      val (evilSanitized, goodKeptAndBulletOk) =
        case parsedShapes of
          [OdfDraw.Frame f1, OdfDraw.Frame f2] =>
            (not (isSome (#imageHref f1)) andalso not (isSome (#objectHref f1)),
             #imageHref f2 = SOME "Pictures/ok.png"
             andalso #objectHref f2 = SOME "./Object 1/"
             andalso #text f2 = SOME "Bullet   text")
        | _ => (false, false)

      (* 7. OdfValidate security audit (case-insensitive links, event-listeners, embedded XML, href traversal, corrupt styles/sig) *)
      val evilContent =
        "<office:document-content " ^ nsDecl ^ " office:version=\"1.3\">" ^
        "<office:body><office:text>" ^
        "<text:p><text:a xlink:href=\"HTTPS://Evil.Example/exfil\">x</text:a></text:p>" ^
        "<draw:frame><draw:image xlink:href=\"../secret.png\"/></draw:frame>" ^
        "<office:event-listeners><script:event-listener script:event-name=\"dom:load\" xlink:href=\"vnd.sun.star.script:Standard.Mod.Run\"/></office:event-listeners>" ^
        "</office:text></office:body></office:document-content>"
      val subObjContent =
        "<office:document-content " ^ nsDecl ^ " office:version=\"1.3\">" ^
        "<office:body><office:text><text:p><text:a xlink:href=\"FILE:///etc/passwd\">sub</text:a></text:p></office:text></office:body></office:document-content>"
      val evilPkg = OdfPackage.openBytes (makeRawOdf (OdfNs.mimeTypeOf OdfNs.Text, [
        ("content.xml", evilContent),
        ("Object 1/content.xml", subObjContent),
        ("styles.xml", "<broken-xml"),
        (OdfSig.documentSignaturesPath, "<broken-sig")
      ]))
      val evilVal = OdfValidate.validate evilPkg
      val evilAudit = OdfValidate.auditSecurity evilPkg
      val () = OdfPackage.close evilPkg
    in
      check "OdfOdsStream forbids DOCTYPE/XXE" streamForbidsDoctype;
      check "DOM & streaming reject >64-bit non-empty repeat bombs with SecurityLimitExceeded"
        (domRejectsHugeRep andalso streamRejectsHugeRep andalso streamRejectsWide);
      check "DOM & streaming skip 1048576x16384 empty trailing repeats cleanly"
        (tailDomCnt = 1 andalso tailStreamCnt = 1);
      check "OdfOdt <text:s> handles huge c without Overflow & caps cumulative expansion"
        (String.size hugeSpaceDecoded = 4098 andalso cumSpaceLen = 65536);
      check "OdfStyle handles cycles, deep chains, auto/common shadowing, % font-size, fo:margin"
        (#italic cycTp = SOME true
         andalso #bold deepMidTp = SOME true
         andalso (not (isSome (#bold deepTp)))
         andalso #bold shadowTp = SOME true andalso #italic shadowTp = SOME true
         andalso (case #fontSizePt pctTp of SOME pt => Real.abs (pt - 18.0) < 1.0e~6 | NONE => false)
         andalso (case #marginTopPt marginPp of SOME m => Real.abs (m - 10.0) < 1.0e~6 | NONE => false));
      check "OdfDataStyle hardened against OOM/Overflow/NaN/-0/negative durations/BCE years"
        (bombFmtOk
         andalso String.size bigIntFmt > 20
         andalso nanFmt = "NaN"
         andalso negZeroFmt = "0.00"
         andalso dispFactorFmt = "2.5"
         andalso negDurFmt = "-01:02:03.45"
         andalso String.isPrefix "-0005-Q1-" bceFmt);
      check "OdfDraw sanitizes traversal hrefs & decodes <text:list> + <text:s> inside shapes"
        (evilSanitized andalso goodKeptAndBulletOk);
      check "OdfValidate detects traversal hrefs, corrupt styles/sig, uppercase external links, event-listeners & subdoc links"
        (not (#valid evilVal)
         andalso List.exists (fn d => #code d = "ODF-SEC-XLINK-TRAVERSAL") (#diagnostics evilVal)
         andalso List.exists (fn d => #code d = "ODF-PART-XML") (#diagnostics evilVal)
         andalso List.exists (fn d => #code d = "ODF-SIG-READ") (#diagnostics evilVal)
         andalso #hasMacros evilAudit
         andalso List.exists (fn u => u = "HTTPS://Evil.Example/exfil") (#externalLinks evilAudit)
         andalso List.exists (fn u => u = "FILE:///etc/passwd") (#externalLinks evilAudit))
    end

  fun testOdtOdsOdpConformance () =
    let
      val nsDecl =
        "xmlns:office=\"" ^ OdfNs.nsOffice ^ "\" xmlns:table=\"" ^ OdfNs.nsTable ^
        "\" xmlns:text=\"" ^ OdfNs.nsText ^ "\" xmlns:style=\"" ^ OdfNs.nsStyle ^
        "\" xmlns:draw=\"" ^ OdfNs.nsDraw ^ "\" xmlns:svg=\"" ^ OdfNs.nsSvg ^
        "\" xmlns:xlink=\"" ^ OdfNs.nsXlink ^ "\" xmlns:presentation=\"" ^ OdfNs.nsPresentation ^
        "\" xmlns:smil=\"" ^ OdfNs.nsSmil ^ "\" xmlns:dc=\"" ^ OdfNs.nsDc ^ "\""

      (* 1. ODT surgical replaceText preserves <text:span>, <text:note>, <draw:frame>, AND rejectAllRevisions across nested/cross-para changes *)
      val richOdtContent =
        "<office:document-content " ^ nsDecl ^ " office:version=\"1.3\">" ^
        "<office:body><office:text>" ^
        "<text:tracked-changes>" ^
        "<text:changed-region text:id=\"c1\"><text:insertion><office:change-info><dc:creator>A</dc:creator></office:change-info></text:insertion></text:changed-region>" ^
        "<text:changed-region text:id=\"c2\"><text:format-change><office:change-info><dc:creator>A</dc:creator></office:change-info></text:format-change></text:changed-region>" ^
        "<text:changed-region text:id=\"d1\"><text:deletion><office:change-info><dc:creator>A</dc:creator></office:change-info><text:p>RESTORED</text:p></text:deletion></text:changed-region>" ^
        "</text:tracked-changes>" ^
        "<text:p>See <text:span text:style-name=\"Bold\">Quarterly</text:span> report<text:note text:id=\"n1\" text:note-class=\"footnote\"><text:note-citation>1</text:note-citation><text:note-body><text:p>KeepNote</text:p></text:note-body></text:note></text:p>" ^
        "<text:p>Keep1 <text:change-start text:change-id=\"c1\"/>DROP1 <text:change-start text:change-id=\"c2\"/>DROP2<text:change-end text:change-id=\"c2\"/> DROP3</text:p>" ^
        "<text:p>DROP4<text:change-end text:change-id=\"c1\"/> Keep2 <text:change text:change-id=\"d1\"/></text:p>" ^
        "<text:p>Keep3</text:p>" ^
        "</office:text></office:body></office:document-content>"
      val richOdtBv = makeRawOdf (OdfNs.mimeTypeOf OdfNs.Text, [("content.xml", richOdtContent), ("Pictures/img2.png", "fake")])
      val odtEd = OdfOdt.editBytes richOdtBv
      val repN = OdfOdt.replaceText odtEd {find = "Quarterly", replace = "Annual"}
      val rejN = OdfOdt.rejectAllRevisions odtEd
      val pngImg = Png.encode (Image.fromBytes {width = 1, height = 1, layout = Image.Rgb8, colorSpace = Image.SRgb, alpha = Image.Opaque,
                                                bytes = Word8Vector.tabulate (3, fn _ => 0w1)})
      val addedPicPath = OdfOdt.addImage odtEd {bytes = pngImg, widthMm = NONE, heightMm = NONE, caption = NONE}
      val odtOut = OdfOdt.commitToBytes OdfPackage.defaultWriteOptions odtEd
      val () = OdfOdt.closeEditor odtEd

      val odtDoc = OdfOdt.openBytes odtOut
      val odtTxt = OdfOdt.extractText odtDoc
      val odtNotes = OdfOdt.notes odtDoc
      val odtContentStr = Xml.toString (OdfPackage.readEntryXml (OdfOdt.packageOf odtDoc, "content.xml"))
      val () = OdfOdt.close odtDoc

      (* 2. ODS 1904 null-date in recalculate, oooc:/msoxl: formulas, header-rows edit, style/annotation preservation, circular ref, strict real parsing *)
      val odsRichContent =
        "<office:document-content " ^ nsDecl ^ " office:version=\"1.3\">" ^
        "<office:body><office:spreadsheet>" ^
        "<table:calculation-settings><table:null-date table:date-value=\"1904-01-01\"/></table:calculation-settings>" ^
        "<table:table table:name=\"S1\">" ^
        "<table:table-header-rows><table:table-row>" ^
        "<table:table-cell office:value-type=\"float\" office:value=\"1.e2\"><text:p>100</text:p></table:table-cell>" ^
        "<table:table-cell office:value-type=\"float\" office:value=\"~5\"><text:p>bad</text:p></table:table-cell>" ^
        "</table:table-row></table:table-header-rows>" ^
        "<table:table-row>" ^
        "<table:table-cell office:value-type=\"date\" office:date-value=\"1904-01-02T12:00:00\"><text:p>1904-01-02</text:p></table:table-cell>" ^
        "<table:table-cell table:style-name=\"BoldCell\" table:formula=\"oooc:=SUM([.A1:.A2])\"><office:annotation><dc:creator>Me</dc:creator><text:p>KeepAnn</text:p></office:annotation><text:p>0</text:p></table:table-cell>" ^
        "<table:table-cell table:formula=\"msoxl:=A1*2\"><text:p>0</text:p></table:table-cell>" ^
        "</table:table-row>" ^
        "<table:table-row>" ^
        "<table:table-cell table:formula=\"of:=[.B3]+1\"/><table:table-cell table:formula=\"of:=[.A3]+1\"/>" ^
        "</table:table-row>" ^
        "</table:table></office:spreadsheet></office:body></office:document-content>"
      val odsRichBv = makeRawOdf (OdfNs.mimeTypeOf OdfNs.Spreadsheet, [("content.xml", odsRichContent)])
      val odsEd = OdfOds.editBytes odsRichBv
      val recCnt = OdfOds.recalculate odsEd
      val () = OdfOds.setCell odsEd {sheet = "S1", row = 1, col = 2, value = OdfOds.CellFloat 50.0}
      val odsOut = OdfOds.commitToBytes OdfPackage.defaultWriteOptions odsEd
      val () = OdfOds.closeEditor odsEd

      val wb0 = OdfOds.openBytes odsRichBv
      val cSci = OdfOds.readCell (wb0, "S1", 1, 1)
      val cTilde = OdfOds.readCell (wb0, "S1", 1, 2)
      val vDate = OdfOds.evaluateCell (wb0, "S1", 2, 1)
      val vOooc = OdfOds.evaluateCell (wb0, "S1", 2, 2)
      val vMsoxl = OdfOds.evaluateCell (wb0, "S1", 2, 3)
      val vCirc = OdfOds.evaluateCell (wb0, "S1", 3, 1)
      val () = OdfOds.close wb0

      val wb1 = OdfOds.openBytes odsOut
      val cHdrEdited = OdfOds.readCell (wb1, "S1", 1, 2)
      val cFormulaAfterRecalc = OdfOds.readCell (wb1, "S1", 2, 2)
      val () = OdfOds.close wb1

      (* 3. OdfOdsStream preserves ODF 6.1.2 whitespace and ignores <office:annotation> & nested sub-tables *)
      val (sw, sDone) = OdfOdsStream.writeToBytes {version = OdfNs.V1_3, zipOptions = Zip.defaultWriteOptions}
      val shw = OdfOdsStream.beginSheet sw "WsSheet"
      val tricky = "  lead   mid\ttab\nline"
      val () = OdfOdsStream.writeRow shw [OdfOds.CellString tricky]
      val () = OdfOdsStream.endSheet shw
      val () = OdfOdsStream.finishWriter sw
      val wsOds = sDone ()
      val wsPkg = OdfPackage.openBytes wsOds
      val streamGot =
        OdfOdsStream.foldRows OdfOds.defaultReadLimits wsPkg
          (fn (r, _) => case #cells r of c :: _ => #displayText c | [] => "") ""
      val domGot =
        case OdfOds.readCell (OdfOds.fromPackage wsPkg, "WsSheet", 1, 1) of
          SOME c => #displayText c | NONE => ""
      val () = OdfPackage.close wsPkg

      val nestedAndAnnOds = makeRawOdf (OdfNs.mimeTypeOf OdfNs.Spreadsheet, [(
        "content.xml",
        "<office:document-content " ^ nsDecl ^ " office:version=\"1.3\">" ^
        "<office:body><office:spreadsheet><table:table table:name=\"Main\">" ^
        "<table:table-row><table:table-cell office:value-type=\"string\"><office:annotation><text:p>SecretComment</text:p></office:annotation><text:p>Visible</text:p></table:table-cell></table:table-row>" ^
        "<table:table-row><table:table-cell office:value-type=\"string\"><text:p>Row2</text:p><table:table table:name=\"Inner\"><table:table-row><table:table-cell office:value-type=\"string\"><text:p>Sub</text:p></table:table-cell></table:table-row></table:table></table:table-cell></table:table-row>" ^
        "</table:table></office:spreadsheet></office:body></office:document-content>"
      )])
      val naPkg = OdfPackage.openBytes nestedAndAnnOds
      val naRows =
        List.rev (OdfOdsStream.foldRows OdfOds.defaultReadLimits naPkg (fn (r, acc) => r :: acc) [])
      val () = OdfPackage.close naPkg

      (* 4. ODP clonePage strips duplicate xml:id, reorderPages keeps schema order, transition from style:drawing-page-properties *)
      val odpRichContent =
        "<office:document-content " ^ nsDecl ^ " office:version=\"1.3\">" ^
        "<office:automatic-styles><style:style style:name=\"dp1\" style:family=\"drawing-page\"><style:drawing-page-properties smil:type=\"fade\"/></style:style></office:automatic-styles>" ^
        "<office:body><office:presentation>" ^
        "<presentation:header-decl presentation:name=\"hdr1\">H</presentation:header-decl>" ^
        "<draw:page draw:name=\"P1\" draw:style-name=\"dp1\" xml:id=\"pg1\"><draw:frame><draw:text-box><text:p>One</text:p></draw:text-box></draw:frame></draw:page>" ^
        "<presentation:settings presentation:endless=\"false\"/>" ^
        "</office:presentation></office:body></office:document-content>"
      val odpRichBv = makeRawOdf (OdfNs.mimeTypeOf OdfNs.Presentation, [("content.xml", odpRichContent)])
      val odpEd = OdfOdp.editBytes odpRichBv
      val clonedIdx = OdfOdp.clonePage odpEd {pageIdx = 0, newName = "P2"}
      val () = OdfOdp.reorderPages odpEd [1, 0]
      val odpOut = OdfOdp.commitToBytes OdfPackage.defaultWriteOptions odpEd
      val () = OdfOdp.closeEditor odpEd
      val deck2 = OdfOdp.openBytes odpOut
      val pgs2 = OdfOdp.pages deck2
      val odpContentDoc = OdfPackage.readEntryXml (OdfOdp.packageOf deck2, "content.xml")
      val presChildrenLocs =
        case Xml.findChild (#root odpContentDoc, {uri = SOME OdfNs.nsOffice, localName = "body"}) of
          SOME b =>
            (case Xml.findChild (b, {uri = SOME OdfNs.nsOffice, localName = "presentation"}) of
               SOME p => List.map (fn c => #localName (#name c)) (Xml.childElements p)
             | NONE => [])
        | NONE => []
      val () = OdfOdp.close deck2

      (* 5. OdfMath preScripts & multi-byte UTF-8 mfenced separators & OdfChart/Odf.extractText *)
      val mathDoc = OdfMath.parseDocument (Xml.parseBytes XmlConfig.default (Byte.stringToBytes (
        "<math xmlns=\"http://www.w3.org/1998/Math/MathML\">" ^
        "<mfenced separators=\"\216\140;\"><mi>x</mi><mi>y</mi><mi>z</mi></mfenced>" ^
        "<mmultiscripts><mi>X</mi><mn>1</mn><mn>2</mn><mprescripts/><mn>3</mn><mn>4</mn></mmultiscripts>" ^
        "</math>")))
      val mathTxt = OdfMath.toPlainText mathDoc
      val chartDoc = OdfChart.write OdfNs.V1_3 {
        chartClass = "chart:line", title = SOME "My   Chart", subtitle = SOME "Sub",
        categories = ["C1", "C2"], series = [{label = SOME "S1", valuesRange = NONE, values = [1.5, 2.5], styleName = NONE}],
        raw = NONE
      }
      val chartRound = OdfChart.parse chartDoc
      val chartPkg = OdfPackage.openBytes (makeRawOdf (OdfNs.mimeTypeOf OdfNs.Chart, [("content.xml", Xml.toString chartDoc)]))
      val chartFacadeTxt = Odf.extractText chartPkg
      val () = OdfPackage.close chartPkg
    in
      check "ODT surgical replaceText preserves <text:span> & <text:note>, addImage avoids collision"
        (repN = 1 andalso String.isSubstring "Annual" odtTxt
         andalso String.isSubstring "style-name=\"Bold\"" odtContentStr
         andalso length odtNotes = 1 andalso #text (hd odtNotes) = "KeepNote"
         andalso addedPicPath <> "Pictures/img2.png");
      check "ODT rejectAllRevisions handles nested change-end, cross-para insertion, & inline deletion"
        (rejN = 3
         andalso String.isSubstring "Keep1" odtTxt
         andalso String.isSubstring "Keep2 RESTORED" odtTxt
         andalso String.isSubstring "Keep3" odtTxt
         andalso not (String.isSubstring "DROP1" odtTxt)
         andalso not (String.isSubstring "DROP3" odtTxt)
         andalso not (String.isSubstring "DROP4" odtTxt));
      check "ODS strict real parsing (1.e2 ok, ~5 rejected), 1904 date+time, oooc:/msoxl:, circular ref"
        ((case cSci of SOME c => (case #value c of OdfOds.CellFloat r => Real.abs (r - 100.0) < 1.0e~6 | _ => false) | NONE => false)
         andalso not (isSome cTilde)
         andalso (case vDate of Formula.VNum r => Real.abs (r - 1.5) < 1.0e~6 | _ => false)
         andalso (case vOooc of Formula.VNum r => Real.abs (r - 101.5) < 1.0e~6 | _ => false)
         andalso (case vMsoxl of Formula.VNum r => Real.abs (r - 200.0) < 1.0e~6 | _ => false)
         andalso (case vCirc of Formula.VErr (Formula.ErrCode 522) => true | _ => false));
      check "ODS recalculate respects 1904 null-date & preserves style/annotation, setCell edits table-header-rows"
        (recCnt = 4
         andalso (case cHdrEdited of SOME c => (case #value c of OdfOds.CellFloat r => Real.abs (r - 50.0) < 1.0e~6 | _ => false) | NONE => false)
         andalso (case cFormulaAfterRecalc of
                    SOME c =>
                      #styleName c = SOME "BoldCell"
                      andalso #annotation c = SOME "KeepAnn"
                      andalso (case #value c of OdfOds.CellFloat r => Real.abs (r - 101.5) < 1.0e~6 | _ => false)
                  | NONE => false));
      check "OdfOdsStream round-trips ODF 6.1.2 whitespace and ignores annotations & nested tables"
        (streamGot = tricky andalso domGot = tricky
         andalso length naRows = 2
         andalso #sheetName (hd naRows) = "Main"
         andalso #displayText (hd (#cells (hd naRows))) = "Visible"
         andalso #row (List.nth (naRows, 1)) = 2
         andalso #displayText (hd (#cells (List.nth (naRows, 1)))) = "Row2");
      check "ODP clonePage strips xml:id, reorderPages keeps header-decl/settings order, transition from style"
        (clonedIdx = 1 andalso length pgs2 = 2
         andalso #transition (hd pgs2) = SOME "fade"
         andalso presChildrenLocs = ["header-decl", "page", "page", "settings"]);
      check "OdfMath UTF-8 mfenced + preScripts & OdfChart whitespace + Odf.extractText"
        (String.isSubstring "\216\140 " mathTxt andalso String.isSubstring "; " mathTxt
         andalso String.isSubstring "_3^4X_1^2" mathTxt
         andalso #title chartRound = SOME "My   Chart"
         andalso String.isSubstring "My   Chart" chartFacadeTxt)
    end

  val tests =
    Test.describe "odf/odt-ods-odp"
      [Test.it "odt-create-read-and-surgical-edit" testOdtCreateReadAndSurgicalEdit,
       Test.it "ods-formula-repeat-split-and-stream" testOdsFormulaRepeatSplitAndStream,
       Test.it "odp-draw-chart-and-relaxng-validate" testOdpDrawChartAndRelaxNgValidate,
       Test.it "security-hardening-regressions" testSecurityHardening,
       Test.it "odt-ods-odp-conformance-regressions" testOdtOdsOdpConformance]
end

structure OdfOdtOdsOdpTestsMain = Main (struct val name = "odf/odt-ods-odp" val tests = OdfOdtOdsOdpTests.tests end)
val () = OdfOdtOdsOdpTestsMain.main ()
