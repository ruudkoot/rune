(* libraries: test/unit binary xml calendar zip opc formula *)
(* Unit, security, conformance, and DOM-vs-streaming parity tests for
   OoxmlNumFmt (1900/Lotus bug/1904/4-section formats), Formula (A1<->R1C1,
   shift, evaluation), OoxmlXlsx (create/read/surgical edit/recalculate/
   calcChain drop/styles/comments/defined names/security limits), and
   OoxmlXlsxStream. *)
structure OoxmlXlsxTests =
struct
  val check = Expect.that

  fun expectExn (pred : exn -> bool) (f : unit -> 'a) : bool =
    (ignore (f ()); false) handle ex => pred ex

  fun isForbiddenDoctype (Opc.OpcError {kind = Opc.ForbiddenDoctype _, ...}) = true
    | isForbiddenDoctype _ = false

  fun isSecurityLimit (Opc.OpcError {kind = Opc.SecurityLimitExceeded, ...}) = true
    | isSecurityLimit _ = false

  fun isFail (Fail _) = true
    | isFail _ = false

  fun isErrRef (Formula.VErr Formula.ErrRef) = true
    | isErrRef _ = false

  fun cellValEq (a : OoxmlXlsx.cell_value, b : OoxmlXlsx.cell_value) : bool =
    case (a, b) of
      (OoxmlXlsx.CEmpty, OoxmlXlsx.CEmpty) => true
    | (OoxmlXlsx.CNumber x, OoxmlXlsx.CNumber y) =>
        Real.isFinite x andalso Real.isFinite y andalso Real.abs (x - y) <= 1e~9 * Real.max (1.0, Real.abs y)
    | (OoxmlXlsx.CString x, OoxmlXlsx.CString y) => x = y
    | (OoxmlXlsx.CBool x, OoxmlXlsx.CBool y) => x = y
    | (OoxmlXlsx.CError x, OoxmlXlsx.CError y) => x = y
    | (OoxmlXlsx.CDate x, OoxmlXlsx.CDate y) => x = y
    | _ => false

  fun formulaKindEq (a : OoxmlXlsx.formula_kind, b : OoxmlXlsx.formula_kind) : bool =
    case (a, b) of
      (OoxmlXlsx.FNormal, OoxmlXlsx.FNormal) => true
    | (OoxmlXlsx.FArray x, OoxmlXlsx.FArray y) => x = y
    | (OoxmlXlsx.FSharedMaster x, OoxmlXlsx.FSharedMaster y) => #si x = #si y andalso #refRange x = #refRange y
    | (OoxmlXlsx.FSharedRef x, OoxmlXlsx.FSharedRef y) => x = y
    | (OoxmlXlsx.FDataTable x, OoxmlXlsx.FDataTable y) => x = y
    | _ => false

  fun formulaOptEq (a : OoxmlXlsx.cell_formula option, b : OoxmlXlsx.cell_formula option) : bool =
    case (a, b) of
      (NONE, NONE) => true
    | (SOME x, SOME y) => #text x = #text y andalso formulaKindEq (#kind x, #kind y)
    | _ => false

  fun cellEqNoRaw (a : OoxmlXlsx.cell, b : OoxmlXlsx.cell) : bool =
    #row a = #row b
    andalso #col a = #col b
    andalso cellValEq (#value a, #value b)
    andalso #styleIdx a = #styleIdx b
    andalso formulaOptEq (#formula a, #formula b)

  fun cellListsEq (xs : OoxmlXlsx.cell list, ys : OoxmlXlsx.cell list) : bool =
    case (xs, ys) of
      ([], []) => true
    | (x :: xt, y :: yt) => cellEqNoRaw (x, y) andalso cellListsEq (xt, yt)
    | _ => false

  fun streamAllCells (wb : OoxmlXlsx.workbook, sh : OoxmlXlsx.sheet_info) : OoxmlXlsx.cell list =
    List.concat (List.rev (OoxmlXlsxStream.foldRows (wb, sh) (fn ({cells, ...}, acc) => cells :: acc) []))

  (* Build a minimal raw .xlsx ZIP with custom XML parts for conformance/adversarial testing *)
  fun makeRawXlsx {sheetXml : string, sstXml : string option, stylesXml : string option, wbXml : string option} : Word8Vector.vector =
    let
      val smlNs = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
      val relNs = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
      val pkgRelNs = "http://schemas.openxmlformats.org/package/2006/relationships"
      val ctNs = "http://schemas.openxmlformats.org/package/2006/content-types"
      val defaultWb =
        "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>"
        ^ "<workbook xmlns=\"" ^ smlNs ^ "\" xmlns:r=\"" ^ relNs ^ "\">"
        ^ "<workbookPr/>"
        ^ "<sheets><sheet name=\"S1\" sheetId=\"1\" r:id=\"rId1\"/></sheets>"
        ^ "</workbook>"
      val wbRels =
        "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>"
        ^ "<Relationships xmlns=\"" ^ pkgRelNs ^ "\">"
        ^ "<Relationship Id=\"rId1\" Type=\"" ^ relNs ^ "/worksheet\" Target=\"worksheets/sheet1.xml\"/>"
        ^ (if isSome sstXml then "<Relationship Id=\"rId2\" Type=\"" ^ relNs ^ "/sharedStrings\" Target=\"sharedStrings.xml\"/>" else "")
        ^ (if isSome stylesXml then "<Relationship Id=\"rId3\" Type=\"" ^ relNs ^ "/styles\" Target=\"styles.xml\"/>" else "")
        ^ "</Relationships>"
      val rootRels =
        "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>"
        ^ "<Relationships xmlns=\"" ^ pkgRelNs ^ "\">"
        ^ "<Relationship Id=\"rId1\" Type=\"" ^ relNs ^ "/officeDocument\" Target=\"xl/workbook.xml\"/>"
        ^ "</Relationships>"
      val ctXml =
        "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>"
        ^ "<Types xmlns=\"" ^ ctNs ^ "\">"
        ^ "<Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/>"
        ^ "<Default Extension=\"xml\" ContentType=\"application/xml\"/>"
        ^ "<Override PartName=\"/xl/workbook.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml\"/>"
        ^ "<Override PartName=\"/xl/worksheets/sheet1.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml\"/>"
        ^ (if isSome sstXml then "<Override PartName=\"/xl/sharedStrings.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.sharedStrings+xml\"/>" else "")
        ^ (if isSome stylesXml then "<Override PartName=\"/xl/styles.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml\"/>" else "")
        ^ "</Types>"
      fun mkEntry (nm, txt) = {header = Zip.makeEntryHeader nm, data = Byte.stringToBytes txt}
      val entries =
        [mkEntry ("[Content_Types].xml", ctXml),
         mkEntry ("_rels/.rels", rootRels),
         mkEntry ("xl/workbook.xml", Option.getOpt (wbXml, defaultWb)),
         mkEntry ("xl/_rels/workbook.xml.rels", wbRels),
         mkEntry ("xl/worksheets/sheet1.xml", sheetXml)]
        @ (case sstXml of SOME s => [mkEntry ("xl/sharedStrings.xml", s)] | NONE => [])
        @ (case stylesXml of SOME s => [mkEntry ("xl/styles.xml", s)] | NONE => [])
    in
      Zip.createBytes Zip.reproducibleWriteOptions entries
    end

  fun testNumFmtAndDates () =
    let
      val d2025 = DateTime.makePlain (CivilDate.fromYmd {year = 2025, month = 1, day = 1}, TimeOfDay.midnight)
      val s1900 = OoxmlNumFmt.dateTimeToSerial OoxmlNumFmt.Date1900 d2025
      val back1900 = OoxmlNumFmt.serialToDateTime OoxmlNumFmt.Date1900 s1900
      val s1904 = OoxmlNumFmt.dateTimeToSerial OoxmlNumFmt.Date1904 d2025
      val back1904 = OoxmlNumFmt.serialToDateTime OoxmlNumFmt.Date1904 s1904
      val cfMoney = OoxmlNumFmt.compile "$#,##0.00;($#,##0.00);\"-\""
      val cfDate = OoxmlNumFmt.compile "yyyy-mm-dd"
      val cfPct = OoxmlNumFmt.compile "0.0%"

      (* Strict workbook with Date1904 and formatted CDate *)
      val ed1904 = OoxmlXlsx.createEditor {conformance = OoxmlNs.Strict, dateSystem = OoxmlNumFmt.Date1904}
      val () = OoxmlXlsx.addSheet ed1904 "Dates"
      val stDate = OoxmlXlsx.addStyle ed1904 {
        numFmtId = 0, numFmtCode = SOME "yyyy-mm-dd", fontName = NONE, fontSizePt = NONE,
        bold = false, italic = false, fontColor = NONE, fillColor = NONE,
        hAlign = NONE, vAlign = NONE, wrapText = false
      }
      val () = OoxmlXlsx.setCell ed1904 {sheet = "Dates", row = 0, col = 0, value = OoxmlXlsx.CDate d2025, styleIdx = SOME stDate}
      val () = OoxmlXlsx.setCell ed1904 {sheet = "Dates", row = 1, col = 0, value = OoxmlXlsx.CDate d2025, styleIdx = NONE}
      val b1904 = OoxmlXlsx.commitToBytes Opc.reproducibleWriteOptions ed1904
      val () = OoxmlXlsx.closeEditor ed1904
      val wb1904 = OoxmlXlsx.openBytes b1904
      val sh1904 = Option.valOf (OoxmlXlsx.findSheet (wb1904, "Dates"))
      val cDateStyled = Option.valOf (OoxmlXlsx.readCell (wb1904, sh1904, {row = 0, col = 0}))
      val cDatePlain = Option.valOf (OoxmlXlsx.readCell (wb1904, sh1904, {row = 1, col = 0}))
    in
      check ("2025-01-01 serial 1900 = 45658", Real.abs (s1900 - 45658.0) < 1e~9 andalso back1900 = SOME d2025);
      check ("2025-01-01 serial 1904 roundtrip", back1904 = SOME d2025 andalso Real.abs ((s1900 - s1904) - 1462.0) < 1e~9);
      check ("Lotus 1900-02-29 bug serial 60 detected",
             OoxmlNumFmt.isLotusLeapBugSerial OoxmlNumFmt.Date1900 60.0
             andalso OoxmlNumFmt.serialToDateTime OoxmlNumFmt.Date1900 60.0 = NONE);
      check ("positive/negative/zero custom currency",
             OoxmlNumFmt.formatNumber {dateSystem = OoxmlNumFmt.Date1900} cfMoney 1234.5 = "$1,234.50"
             andalso OoxmlNumFmt.formatNumber {dateSystem = OoxmlNumFmt.Date1900} cfMoney ~42.1 = "($42.10)"
             andalso OoxmlNumFmt.formatNumber {dateSystem = OoxmlNumFmt.Date1900} cfMoney 0.0 = "-");
      check ("date format yyyy-mm-dd",
             OoxmlNumFmt.formatNumber {dateSystem = OoxmlNumFmt.Date1900} cfDate 45658.0 = "2025-01-01");
      check ("percentage format",
             OoxmlNumFmt.formatNumber {dateSystem = OoxmlNumFmt.Date1900} cfPct 0.125 = "12.5%");
      check ("Strict Date1904 workbook & CDate formatting",
             OoxmlXlsx.conformanceOf wb1904 = OoxmlNs.Strict
             andalso OoxmlXlsx.dateSystemOf wb1904 = OoxmlNumFmt.Date1904
             andalso OoxmlXlsx.formatCell wb1904 cDateStyled = "2025-01-01"
             andalso OoxmlXlsx.formatCell wb1904 cDatePlain = "2025-01-01T00:00:00"
             andalso #valid (OoxmlValidate.validate (OoxmlXlsx.packageOf wb1904)));
      OoxmlXlsx.close wb1904
    end

  fun testFormulaAndWorkbook () =
    let
      val cr = Option.valOf (Formula.parseA1 "$B$12")
      val r1c1 = Formula.formatR1C1 {baseRow = 0, baseCol = 0} {row = 2, col = 3, rowAbs = false, colAbs = false}
      val backA1 = Option.valOf (Formula.parseR1C1 {baseRow = 0, baseCol = 0} r1c1)
      val shifted = Formula.toString Formula.ExcelA1 (Formula.shift {dRow = 2, dCol = 1} (Formula.parse Formula.ExcelA1 "SUM($A$1:A2)+B1"))

      (* Create workbook with formulas, styles, merge cells, defined names, comments *)
      val ed = OoxmlXlsx.createEditor {conformance = OoxmlNs.Transitional, dateSystem = OoxmlNumFmt.Date1900}
      val () = OoxmlXlsx.addSheet ed "Data"
      val stCurr = OoxmlXlsx.addStyle ed {
        numFmtId = 0, numFmtCode = SOME "$#,##0.00", fontName = NONE, fontSizePt = NONE,
        bold = false, italic = false, fontColor = NONE, fillColor = NONE,
        hAlign = SOME "right", vAlign = NONE, wrapText = false
      }
      val () = OoxmlXlsx.setCell ed {sheet = "Data", row = 0, col = 0, value = OoxmlXlsx.CString "Item", styleIdx = NONE}
      val () = OoxmlXlsx.setCell ed {sheet = "Data", row = 0, col = 1, value = OoxmlXlsx.CString "Price", styleIdx = NONE}
      val () = OoxmlXlsx.setCell ed {sheet = "Data", row = 1, col = 0, value = OoxmlXlsx.CString "Alpha", styleIdx = NONE}
      val () = OoxmlXlsx.setCell ed {sheet = "Data", row = 1, col = 1, value = OoxmlXlsx.CNumber 100.0, styleIdx = SOME stCurr}
      val () = OoxmlXlsx.setCell ed {sheet = "Data", row = 2, col = 0, value = OoxmlXlsx.CString "Beta", styleIdx = NONE}
      val () = OoxmlXlsx.setCell ed {sheet = "Data", row = 2, col = 1, value = OoxmlXlsx.CNumber 250.5, styleIdx = SOME stCurr}
      val () = OoxmlXlsx.setFormula ed {sheet = "Data", row = 3, col = 1, formula = "SUM(B2:B3)", cachedValue = NONE, styleIdx = SOME stCurr}
      val () = OoxmlXlsx.setFormula ed {sheet = "Data", row = 4, col = 1, formula = "VLOOKUP(\"Beta\",A2:B3,2,FALSE)", cachedValue = NONE, styleIdx = NONE}
      val () = OoxmlXlsx.setFormula ed {sheet = "Data", row = 5, col = 1, formula = "IF(B4>300,ROUND(PMT(0.05/12,12,-B4),2),0)", cachedValue = NONE, styleIdx = NONE}
      val () = OoxmlXlsx.setDefinedName ed {name = "TotalSales", formula = "Data!$B$4", localSheetId = NONE, hidden = false}
      val () = OoxmlXlsx.mergeCells ed {sheet = "Data", refRange = "A6:B6"}
      val () = OoxmlXlsx.addComment ed {sheet = "Data", cellRef = "B4", author = "Analyst", text = "Auto-summed"}
      val () = OoxmlXlsx.recalculate ed
      val xlsxBytes = OoxmlXlsx.commitToBytes Opc.reproducibleWriteOptions ed
      val () = OoxmlXlsx.closeEditor ed

      val wb = OoxmlXlsx.openBytes xlsxBytes
      val rep = OoxmlValidate.validate (OoxmlXlsx.packageOf wb)
      val sh = Option.valOf (OoxmlXlsx.findSheet (wb, "Data"))
      val sumCell = Option.valOf (OoxmlXlsx.readCell (wb, sh, {row = 3, col = 1}))
      val vlookVal = OoxmlXlsx.evaluateCell (wb, "Data", {row = 4, col = 1})
      val pmtVal = OoxmlXlsx.evaluateCell (wb, "Data", {row = 5, col = 1})

      (* Surgical edit: update B2 to 200 -> recalculate -> verify SUM = 450.5 *)
      val ed2 = OoxmlXlsx.editBytes xlsxBytes
      val () = OoxmlXlsx.setCell ed2 {sheet = "Data", row = 1, col = 1, value = OoxmlXlsx.CNumber 200.0, styleIdx = SOME stCurr}
      val () = OoxmlXlsx.recalculate ed2
      val wb2 = OoxmlXlsx.openBytes (OoxmlXlsx.commitToBytes Opc.defaultWriteOptions ed2)
      val () = OoxmlXlsx.closeEditor ed2
      val sum2 = OoxmlXlsx.evaluateCell (wb2, "Data", {row = 3, col = 1})

      (* Constant-memory streaming write & streaming read parity *)
      val (sw, doneStream) = OoxmlXlsxStream.writeToBytes {
        conformance = OoxmlNs.Transitional, dateSystem = OoxmlNumFmt.Date1900, zipOptions = Zip.reproducibleWriteOptions
      }
      val shw = OoxmlXlsxStream.beginSheet sw "Big"
      val () = List.app (fn r =>
        OoxmlXlsxStream.writeRow shw {rowIndex = r, cells = [(0, OoxmlXlsx.CString ("row-" ^ Int.toString r)), (1, OoxmlXlsx.CNumber (Real.fromInt (r * 3)))]})
        (List.tabulate (500, fn i => i))
      val () = OoxmlXlsxStream.endSheet shw
      val () = OoxmlXlsxStream.finishWriter sw
      val streamWb = OoxmlXlsx.openBytes (doneStream ())
      val bigSh = Option.valOf (OoxmlXlsx.findSheet (streamWb, "Big"))
      val (rowCnt, col1Sum) =
        OoxmlXlsxStream.foldRows (streamWb, bigSh)
          (fn ({cells, ...}, (n, acc)) =>
            let val v = case cells of [_, c1] => (case #value c1 of OoxmlXlsx.CNumber r => r | _ => 0.0) | _ => 0.0
            in (n + 1, acc + v) end) (0, 0.0)
    in
      check ("A1 / R1C1 roundtrip", #row cr = 11 andalso #col cr = 1 andalso #row backA1 = 2 andalso #col backA1 = 3);
      check ("shared formula shift respects $ locks", shifted = "SUM($A$1:B4)+C3");
      check ("XLSX validates cleanly", #valid rep);
      check ("recalculated SUM(B2:B3) = 350.5 & formatted $350.50",
             (case #value sumCell of OoxmlXlsx.CNumber r => Real.abs (r - 350.5) < 1e~9 | _ => false)
             andalso OoxmlXlsx.formatCell wb sumCell = "$350.50");
      check ("VLOOKUP evaluates to 250.5", case vlookVal of Formula.VNum r => Real.abs (r - 250.5) < 1e~9 | _ => false);
      check ("IF + ROUND + PMT evaluates accurately", case pmtVal of Formula.VNum r => Real.abs (r - 30.01) < 0.02 | _ => false);
      check ("mergedRanges, definedNames, comments present",
             OoxmlXlsx.mergedRanges (wb, sh) = ["A6:B6"]
             andalso length (OoxmlXlsx.definedNames wb) = 1
             andalso length (OoxmlXlsx.sheetComments (wb, sh)) = 1);
      check ("surgical edit updates SUM to 450.5",
             case sum2 of Formula.VNum r => Real.abs (r - 450.5) < 1e~9 | _ => false);
      check ("OoxmlXlsxStream 500-row write & foldRows exact",
             rowCnt = 500 andalso Real.abs (col1Sum - 374250.0) < 1e~6
             andalso #valid (OoxmlValidate.validate (OoxmlXlsx.packageOf streamWb)));
      OoxmlXlsx.close wb; OoxmlXlsx.close wb2; OoxmlXlsx.close streamWb
    end

  fun testSecurityAndDos () =
    let
      val smlNs = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"

      (* 1. DOCTYPE & Billion Laughs XXE rejected in BOTH DOM and streaming *)
      val xxeSheet =
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?>"
        ^ "<!DOCTYPE worksheet [<!ENTITY a \"aaaaaaaaaa\"><!ENTITY b \"&a;&a;&a;&a;\">]>"
        ^ "<worksheet xmlns=\"" ^ smlNs ^ "\"><sheetData><row r=\"1\"><c r=\"A1\" t=\"str\"><v>&b;</v></c></row></sheetData></worksheet>"
      val plainDoctypeSheet =
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?>"
        ^ "<!DOCTYPE worksheet>"
        ^ "<worksheet xmlns=\"" ^ smlNs ^ "\"><sheetData><row r=\"1\"><c r=\"A1\"><v>1</v></c></row></sheetData></worksheet>"
      val wbXxe = OoxmlXlsx.openBytes (makeRawXlsx {sheetXml = xxeSheet, sstXml = NONE, stylesXml = NONE, wbXml = NONE})
      val shXxe = Option.valOf (OoxmlXlsx.findSheet (wbXxe, "S1"))
      val wbDt = OoxmlXlsx.openBytes (makeRawXlsx {sheetXml = plainDoctypeSheet, sstXml = NONE, stylesXml = NONE, wbXml = NONE})
      val shDt = Option.valOf (OoxmlXlsx.findSheet (wbDt, "S1"))

      val sstDoctypeBytes = makeRawXlsx {
        sheetXml = "<worksheet xmlns=\"" ^ smlNs ^ "\"><sheetData/></worksheet>",
        sstXml = SOME ("<!DOCTYPE sst><sst xmlns=\"" ^ smlNs ^ "\"><si><t>x</t></si></sst>"),
        stylesXml = NONE, wbXml = NONE
      }

      (* 2. Malicious huge <sst count="2000000000"> + OOB / overflow / junk SST indices *)
      val sstBombXml =
        "<sst xmlns=\"" ^ smlNs ^ "\" count=\"2000000000\" uniqueCount=\"2000000000\">"
        ^ "<si><t>only-one</t></si></sst>"
      val sstIdxSheet =
        "<worksheet xmlns=\"" ^ smlNs ^ "\"><sheetData><row r=\"1\">"
        ^ "<c r=\"A1\" t=\"s\"><v>0</v></c>"
        ^ "<c r=\"B1\" t=\"s\"><v>-1</v></c>"
        ^ "<c r=\"C1\" t=\"s\"><v>999999999</v></c>"
        ^ "<c r=\"D1\" t=\"s\"><v>999999999999999999999999999</v></c>"
        ^ "<c r=\"E1\" t=\"s\"><v>0junk</v></c>"
        ^ "<c r=\"F1\" t=\"s\"><v>~0</v></c>"
        ^ "<c r=\"G1\" t=\"s\"><v/></c>"
        ^ "</row></sheetData></worksheet>"
      val wbSst = OoxmlXlsx.openBytes (makeRawXlsx {sheetXml = sstIdxSheet, sstXml = SOME sstBombXml, stylesXml = NONE, wbXml = NONE})
      val shSst = Option.valOf (OoxmlXlsx.findSheet (wbSst, "S1"))
      val domSstCells = OoxmlXlsx.readSheetCells (wbSst, shSst)
      val stmSstCells = streamAllCells (wbSst, shSst)

      (* 3. Sparse max Excel coord XFD1048576 + huge dimension/col/mergeCell ranges (must NOT OOM!) *)
      val sparseMaxSheet =
        "<worksheet xmlns=\"" ^ smlNs ^ "\">"
        ^ "<dimension ref=\"A1:XFD1048576\"/>"
        ^ "<cols><col min=\"1\" max=\"1000000000\" width=\"10\"/></cols>"
        ^ "<sheetData><row r=\"1048576\"><c r=\"XFD1048576\"><v>42</v></c></row></sheetData>"
        ^ "<mergeCells count=\"1\"><mergeCell ref=\"A1:XFD1048576\"/></mergeCells>"
        ^ "</worksheet>"
      val wbMax = OoxmlXlsx.openBytes (makeRawXlsx {sheetXml = sparseMaxSheet, sstXml = NONE, stylesXml = NONE, wbXml = NONE})
      val shMax = Option.valOf (OoxmlXlsx.findSheet (wbMax, "S1"))
      val domMax = OoxmlXlsx.readSheetCells (wbMax, shMax)
      val stmMax = streamAllCells (wbMax, shMax)

      (* 4. Out-of-bounds / overflowing row & cell coordinates MUST reject cleanly *)
      fun mkBadSheet s =
        let
          val wb = OoxmlXlsx.openBytes (makeRawXlsx {sheetXml = s, sstXml = NONE, stylesXml = NONE, wbXml = NONE})
          val sh = Option.valOf (OoxmlXlsx.findSheet (wb, "S1"))
        in (wb, sh) end
      val (wbBadRowOvf, shBadRowOvf) = mkBadSheet ("<worksheet xmlns=\"" ^ smlNs ^ "\"><sheetData><row r=\"99999999999999999999\"><c r=\"A1\"><v>1</v></c></row></sheetData></worksheet>")
      val (wbBadRowHi, shBadRowHi) = mkBadSheet ("<worksheet xmlns=\"" ^ smlNs ^ "\"><sheetData><row r=\"1048577\"><c r=\"A1\"><v>1</v></c></row></sheetData></worksheet>")
      val (wbBadRowZero, shBadRowZero) = mkBadSheet ("<worksheet xmlns=\"" ^ smlNs ^ "\"><sheetData><row r=\"0\"><c r=\"A1\"><v>1</v></c></row></sheetData></worksheet>")
      val (wbBadCellRef, shBadCellRef) = mkBadSheet ("<worksheet xmlns=\"" ^ smlNs ^ "\"><sheetData><row r=\"1\"><c r=\"ZZZ999999999\"><v>1</v></c></row></sheetData></worksheet>")
      val (wbImpRowOvf, shImpRowOvf) = mkBadSheet ("<worksheet xmlns=\"" ^ smlNs ^ "\"><sheetData><row r=\"1048576\"/><row><c><v>1</v></c></row></sheetData></worksheet>")

      (* 5. Formula cycles, deep chain (>128), diamond DAG (O(N)), and missing sheet *)
      val edF = OoxmlXlsx.createEditor {conformance = OoxmlNs.Transitional, dateSystem = OoxmlNumFmt.Date1900}
      val () = OoxmlXlsx.addSheet edF "Dag"
      (* Mutual cycle A1 <-> B1 *)
      val () = OoxmlXlsx.setFormula edF {sheet = "Dag", row = 0, col = 0, formula = "B1+1", cachedValue = NONE, styleIdx = NONE}
      val () = OoxmlXlsx.setFormula edF {sheet = "Dag", row = 0, col = 1, formula = "A1+1", cachedValue = NONE, styleIdx = NONE}
      (* Missing sheet ref C1 *)
      val () = OoxmlXlsx.setFormula edF {sheet = "Dag", row = 0, col = 2, formula = "NoSuchSheet!A1", cachedValue = NONE, styleIdx = NONE}
      (* Diamond DAG in col D (col=3): D1 = D2+D2, ..., D35 = 1 => 2^34 = 17179869184 *)
      val () = List.app (fn r =>
        OoxmlXlsx.setFormula edF {sheet = "Dag", row = r, col = 3,
          formula = "D" ^ Int.toString (r + 2) ^ "+D" ^ Int.toString (r + 2),
          cachedValue = NONE, styleIdx = NONE}) (List.tabulate (34, fn i => i))
      val () = OoxmlXlsx.setCell edF {sheet = "Dag", row = 34, col = 3, value = OoxmlXlsx.CNumber 1.0, styleIdx = NONE}
      (* Deep chain in col E (col=4): E1 = E2+1, ..., E160 = 1 => depth > 128 returns ErrRef without stack overflow *)
      val () = List.app (fn r =>
        OoxmlXlsx.setFormula edF {sheet = "Dag", row = r, col = 4,
          formula = "E" ^ Int.toString (r + 2) ^ "+1",
          cachedValue = NONE, styleIdx = NONE}) (List.tabulate (159, fn i => i))
      val () = OoxmlXlsx.setCell edF {sheet = "Dag", row = 159, col = 4, value = OoxmlXlsx.CNumber 1.0, styleIdx = NONE}
      val wbF = OoxmlXlsx.openBytes (OoxmlXlsx.commitToBytes Opc.defaultWriteOptions edF)
      val () = OoxmlXlsx.closeEditor edF
      val cycVal = OoxmlXlsx.evaluateCell (wbF, "Dag", {row = 0, col = 0})
      val missShVal = OoxmlXlsx.evaluateCell (wbF, "Dag", {row = 0, col = 2})
      val dagVal = OoxmlXlsx.evaluateCell (wbF, "Dag", {row = 0, col = 3})
      val deepVal = OoxmlXlsx.evaluateCell (wbF, "Dag", {row = 0, col = 4})

      (* 6. Serialization safety: reject NaN/Inf, negative/OOB coords, bad sheet names; normalize ~0.0 *)
      val edSafe = OoxmlXlsx.createEditor {conformance = OoxmlNs.Transitional, dateSystem = OoxmlNumFmt.Date1900}
      val () = OoxmlXlsx.addSheet edSafe "Ok"
      val nanVal = 0.0 / 0.0
      val rejNanDom = expectExn isFail (fn () => OoxmlXlsx.setCell edSafe {sheet = "Ok", row = 0, col = 0, value = OoxmlXlsx.CNumber nanVal, styleIdx = NONE})
      val rejInfDom = expectExn isFail (fn () => OoxmlXlsx.setCell edSafe {sheet = "Ok", row = 0, col = 0, value = OoxmlXlsx.CNumber Real.posInf, styleIdx = NONE})
      val rejNegRow = expectExn isFail (fn () => OoxmlXlsx.setCell edSafe {sheet = "Ok", row = ~1, col = 0, value = OoxmlXlsx.CNumber 1.0, styleIdx = NONE})
      val rejOobCol = expectExn isFail (fn () => OoxmlXlsx.setCell edSafe {sheet = "Ok", row = 0, col = 16384, value = OoxmlXlsx.CNumber 1.0, styleIdx = NONE})
      val rejNegSty = expectExn isFail (fn () => OoxmlXlsx.setCell edSafe {sheet = "Ok", row = 0, col = 0, value = OoxmlXlsx.CNumber 1.0, styleIdx = SOME ~1})
      val rejEmptySh = expectExn isFail (fn () => OoxmlXlsx.addSheet edSafe "")
      val rejLongSh = expectExn isFail (fn () => OoxmlXlsx.addSheet edSafe "12345678901234567890123456789012")
      val rejBadCharSh = expectExn isFail (fn () => OoxmlXlsx.addSheet edSafe "Bad/Name")
      val rejQuoteSh = expectExn isFail (fn () => OoxmlXlsx.addSheet edSafe "'Leading")
      val rejDupSh = expectExn isFail (fn () => OoxmlXlsx.addSheet edSafe "ok")
      val () = OoxmlXlsx.setCell edSafe {sheet = "Ok", row = 0, col = 0, value = OoxmlXlsx.CNumber (~0.0), styleIdx = NONE}
      val () = OoxmlXlsx.setCell edSafe {sheet = "Ok", row = 0, col = 1, value = OoxmlXlsx.CNumber (~1.5e~5), styleIdx = NONE}
      val safeBytes = OoxmlXlsx.commitToBytes Opc.reproducibleWriteOptions edSafe
      val () = OoxmlXlsx.closeEditor edSafe
      val safePkg = Opc.openBytes safeBytes
      val safeXmlTxt = Byte.bytesToString (Opc.readPartBytes (safePkg, OpcUri.parse "/xl/worksheets/sheet1.xml"))
      val () = Opc.close safePkg

      val (stw, doneStw) = OoxmlXlsxStream.writeToBytes {
        conformance = OoxmlNs.Transitional, dateSystem = OoxmlNumFmt.Date1900, zipOptions = Zip.reproducibleWriteOptions
      }
      val rejStBadSh = expectExn isFail (fn () => OoxmlXlsxStream.beginSheet stw "Bad:Sheet")
      val shStw = OoxmlXlsxStream.beginSheet stw "S1"
      val rejStNan = expectExn isFail (fn () => OoxmlXlsxStream.writeRow shStw {rowIndex = 0, cells = [(0, OoxmlXlsx.CNumber nanVal)]})
      val rejStDupCol = expectExn isFail (fn () => OoxmlXlsxStream.writeRow shStw {rowIndex = 0, cells = [(1, OoxmlXlsx.CNumber 1.0), (1, OoxmlXlsx.CNumber 2.0)]})
      (* Unsorted columns in a row are automatically sorted! *)
      val () = OoxmlXlsxStream.writeRow shStw {rowIndex = 2, cells = [(2, OoxmlXlsx.CNumber (~2.5e~4)), (0, OoxmlXlsx.CNumber (~0.0))]}
      val rejStBackRow = expectExn isFail (fn () => OoxmlXlsxStream.writeRow shStw {rowIndex = 1, cells = [(0, OoxmlXlsx.CNumber 1.0)]})
      val () = OoxmlXlsxStream.endSheet shStw
      val rejStAfterEnd = expectExn isFail (fn () => OoxmlXlsxStream.writeRow shStw {rowIndex = 3, cells = []})
      val () = OoxmlXlsxStream.finishWriter stw
      val stWb = OoxmlXlsx.openBytes (doneStw ())
      val stSh = Option.valOf (OoxmlXlsx.findSheet (stWb, "S1"))
      val stCells = OoxmlXlsx.readSheetCells (stWb, stSh)
    in
      check ("XXE entity bomb rejected in DOM readSheetCells",
             expectExn isForbiddenDoctype (fn () => OoxmlXlsx.readSheetCells (wbXxe, shXxe)));
      check ("XXE entity bomb rejected in OoxmlXlsxStream.foldRows",
             expectExn isForbiddenDoctype (fn () => streamAllCells (wbXxe, shXxe)));
      check ("plain DOCTYPE rejected in DOM & streaming",
             expectExn isForbiddenDoctype (fn () => OoxmlXlsx.readSheetCells (wbDt, shDt))
             andalso expectExn isForbiddenDoctype (fn () => streamAllCells (wbDt, shDt)));
      check ("DOCTYPE in sharedStrings.xml rejected on open",
             expectExn isForbiddenDoctype (fn () => OoxmlXlsx.openBytes sstDoctypeBytes));
      check ("huge sst count + OOB/overflow/junk SST indices safe in DOM & streaming",
             Vector.length (OoxmlXlsx.sharedStrings wbSst) = 1
             andalso length domSstCells = 7
             andalso cellListsEq (domSstCells, stmSstCells)
             andalso cellValEq (#value (List.nth (domSstCells, 0)), OoxmlXlsx.CString "only-one")
             andalso List.all (fn c => cellValEq (#value c, OoxmlXlsx.CEmpty)) (List.tl domSstCells));
      check ("sparse XFD1048576 + huge dimension/col/mergeCell handled in O(1)",
             length domMax = 1
             andalso cellListsEq (domMax, stmMax)
             andalso #row (hd domMax) = 1048575 andalso #col (hd domMax) = 16383
             andalso OoxmlXlsx.mergedRanges (wbMax, shMax) = ["A1:XFD1048576"]);
      check ("out-of-bounds/overflowing row & cell coords rejected in DOM & streaming",
             expectExn isSecurityLimit (fn () => OoxmlXlsx.readSheetCells (wbBadRowOvf, shBadRowOvf))
             andalso expectExn isSecurityLimit (fn () => streamAllCells (wbBadRowOvf, shBadRowOvf))
             andalso expectExn isSecurityLimit (fn () => OoxmlXlsx.readSheetCells (wbBadRowHi, shBadRowHi))
             andalso expectExn isSecurityLimit (fn () => streamAllCells (wbBadRowHi, shBadRowHi))
             andalso expectExn isSecurityLimit (fn () => OoxmlXlsx.readSheetCells (wbBadRowZero, shBadRowZero))
             andalso expectExn isSecurityLimit (fn () => streamAllCells (wbBadRowZero, shBadRowZero))
             andalso expectExn isSecurityLimit (fn () => OoxmlXlsx.readSheetCells (wbBadCellRef, shBadCellRef))
             andalso expectExn isSecurityLimit (fn () => streamAllCells (wbBadCellRef, shBadCellRef))
             andalso expectExn isSecurityLimit (fn () => OoxmlXlsx.readSheetCells (wbImpRowOvf, shImpRowOvf))
             andalso expectExn isSecurityLimit (fn () => streamAllCells (wbImpRowOvf, shImpRowOvf)));
      check ("formula cycle, missing sheet, diamond DAG O(N), and depth cap",
             isErrRef cycVal
             andalso isErrRef missShVal
             andalso (case dagVal of Formula.VNum r => Real.abs (r - 17179869184.0) < 1.0 | _ => false)
             andalso isErrRef deepVal);
      check ("serialization rejects NaN/Inf/bad coords/bad sheet names & emits no ~",
             rejNanDom andalso rejInfDom andalso rejNegRow andalso rejOobCol andalso rejNegSty
             andalso rejEmptySh andalso rejLongSh andalso rejBadCharSh andalso rejQuoteSh andalso rejDupSh
             andalso not (String.isSubstring "~" safeXmlTxt)
             andalso not (String.isSubstring "-0<" safeXmlTxt));
      check ("streaming writer guards & column sorting",
             rejStBadSh andalso rejStNan andalso rejStDupCol andalso rejStBackRow andalso rejStAfterEnd
             andalso length stCells = 2
             andalso #col (List.nth (stCells, 0)) = 0
             andalso #col (List.nth (stCells, 1)) = 2
             andalso cellValEq (#value (List.nth (stCells, 1)), OoxmlXlsx.CNumber (~2.5e~4)));
      List.app OoxmlXlsx.close [wbXxe, wbDt, wbSst, wbMax, wbBadRowOvf, wbBadRowHi, wbBadRowZero,
                                wbBadCellRef, wbImpRowOvf, wbF, stWb]
    end

  fun testConformanceAndParity () =
    let
      val smlNs = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"

      (* 1. Strict numeric parsing + all cell types + rich text inlineStr + rPh + extLst noise + omitted r *)
      val richSheet =
        "<worksheet xmlns=\"" ^ smlNs ^ "\"><sheetData>"
        (* Row 1 (omitted r => row 0): strict numeric formats *)
        ^ "<row>"
        ^ "<c><v>1.e5</v></c>"
        ^ "<c><v>1.E-5</v></c>"
        ^ "<c><v>1.</v></c>"
        ^ "<c><v>.5</v></c>"
        ^ "<c><v>~5</v></c>"
        ^ "<c><v>12abc</v></c>"
        ^ "<c><v>NaN</v></c>"
        ^ "<c><v>1e999</v></c>"
        ^ "<c><v/></c>"
        ^ "</row>"
        (* Row 2 (omitted r => row 1): inlineStr rich text, per-<t> _xHHHH_, rPh skipped, extLst noise skipped *)
        ^ "<row>"
        ^ "<c t=\"inlineStr\"><is><r><rPr><b/></rPr><t xml:space=\"preserve\"> A_x005F_</t></r>"
        ^ "<r><t>x0041_ </t></r><rPh sb=\"0\" eb=\"1\"><t>RUBY</t></rPh></is>"
        ^ "<extLst><ext><t>NOISE</t><v>999</v></ext></extLst></c>"
        ^ "<c t=\"inlineStr\"/>"
        ^ "<c t=\"str\"><v>line1_x000D_line2</v></c>"
        ^ "<c t=\"str\"><v/></c>"
        ^ "<c t=\"str\"/>"
        ^ "</row>"
        (* Row 3 (omitted r => row 2): b, e, d with ISO plain / date-only / RFC3339 Z / missing <v> *)
        ^ "<row>"
        ^ "<c t=\"b\"><v>1</v></c>"
        ^ "<c t=\"b\"><v>false</v></c>"
        ^ "<c t=\"b\"/>"
        ^ "<c t=\"e\"><v>#DIV/0!</v></c>"
        ^ "<c t=\"e\"/>"
        ^ "<c t=\"d\"><v>2025-01-01</v></c>"
        ^ "<c t=\"d\"><v>2025-06-15T14:30:00Z</v></c>"
        ^ "<c t=\"d\"/>"
        ^ "</row>"
        (* Row 5 (explicit r=5 => row 4) then omitted r => row 5: shared & array formulas *)
        ^ "<row r=\"5\">"
        ^ "<c r=\"A5\"><v>10</v></c>"
        ^ "<c r=\"B5\"><v>3</v></c>"
        ^ "<c r=\"C5\"><f t=\"shared\" ref=\"C5:C6\" si=\"0\">SUM(A5,$B$5,A$5,$A5)</f><v>33</v></c>"
        ^ "<c r=\"D5\"><f t=\"array\" ref=\"D5:D6\">A5:A6*2</f><v>20</v></c>"
        ^ "</row>"
        ^ "<row>"
        ^ "<c><v>20</v></c>"
        ^ "<c><v>4</v></c>"
        ^ "<c><f t=\"shared\" si=\"0\"/><v>53</v></c>"
        ^ "</row>"
        ^ "</sheetData></worksheet>"
      val wbRich = OoxmlXlsx.openBytes (makeRawXlsx {sheetXml = richSheet, sstXml = NONE, stylesXml = NONE, wbXml = NONE})
      val shRich = Option.valOf (OoxmlXlsx.findSheet (wbRich, "S1"))
      val domRich = OoxmlXlsx.readSheetCells (wbRich, shRich)
      val stmRich = streamAllCells (wbRich, shRich)
      fun cellAt (cells : OoxmlXlsx.cell list, r, c) =
        Option.valOf (List.find (fn x => #row x = r andalso #col x = c) cells)
      val dJan1 = DateTime.makePlain (CivilDate.fromYmd {year = 2025, month = 1, day = 1}, TimeOfDay.midnight)
      val dJun15 = DateTime.makePlain (CivilDate.fromYmd {year = 2025, month = 6, day = 15}, TimeOfDay.fromHms {hour = 14, minute = 30, second = 0})

      (* 2. Surgical edit on omitted-r sheet: clearing A1 must NOT shift B1 left to A1! *)
      val edOm = OoxmlXlsx.editBytes (makeRawXlsx {sheetXml = richSheet, sstXml = NONE, stylesXml = NONE, wbXml = NONE})
      val () = OoxmlXlsx.clearCell edOm {sheet = "S1", row = 0, col = 0}
      val () = OoxmlXlsx.setCell edOm {sheet = "S1", row = 0, col = 10, value = OoxmlXlsx.CNumber 777.0, styleIdx = NONE}
      val wbOm = OoxmlXlsx.openBytes (OoxmlXlsx.commitToBytes Opc.defaultWriteOptions edOm)
      val () = OoxmlXlsx.closeEditor edOm
      val shOm = Option.valOf (OoxmlXlsx.findSheet (wbOm, "S1"))
      val omA1 = OoxmlXlsx.readCell (wbOm, shOm, {row = 0, col = 0})
      val omB1 = OoxmlXlsx.readCell (wbOm, shOm, {row = 0, col = 1})
      val omK1 = OoxmlXlsx.readCell (wbOm, shOm, {row = 0, col = 10})

      (* 3. Styles: <b val="0"/> / <i val="false"/>, theme+tint, and addStyle font/fill/custom numFmt *)
      val customStylesXml =
        "<styleSheet xmlns=\"" ^ smlNs ^ "\">\n"
        ^ "  <numFmts count=\"1\">\n    <numFmt numFmtId=\"164\" formatCode=\"0.000\"/>\n  </numFmts>\n"
        ^ "  <fonts count=\"2\">\n"
        ^ "    <font><sz val=\"11\"/><name val=\"Calibri\"/></font>\n"
        ^ "    <font><b val=\"0\"/><i val=\"false\"/><color theme=\"4\" tint=\"0.5\"/><name val=\"Arial\"/></font>\n"
        ^ "  </fonts>\n"
        ^ "  <fills count=\"2\">\n"
        ^ "    <fill><patternFill patternType=\"none\"/></fill>\n"
        ^ "    <fill><patternFill patternType=\"gray125\"/></fill>\n"
        ^ "  </fills>\n"
        ^ "  <borders count=\"1\"><border/></borders>\n"
        ^ "  <cellXfs count=\"2\">\n"
        ^ "    <xf numFmtId=\"0\" fontId=\"0\" fillId=\"0\" borderId=\"0\"/>\n"
        ^ "    <xf numFmtId=\"164\" fontId=\"1\" fillId=\"0\" borderId=\"0\"/>\n"
        ^ "  </cellXfs>\n"
        ^ "</styleSheet>"
      val richSstXml =
        "<sst xmlns=\"" ^ smlNs ^ "\" count=\"1\" uniqueCount=\"1\">"
        ^ "<si><r><rPr><b/></rPr><t>RichEntry</t></r></si></sst>"
      val styledRawBytes = makeRawXlsx {
        sheetXml = "<worksheet xmlns=\"" ^ smlNs ^ "\"><sheetData><row r=\"1\"><c r=\"A1\" t=\"s\" s=\"1\"><v>0</v></c></row></sheetData></worksheet>",
        sstXml = SOME richSstXml, stylesXml = SOME customStylesXml, wbXml = NONE
      }
      val wbSt = OoxmlXlsx.openBytes styledRawBytes
      val st1 = Option.valOf (OoxmlXlsx.styleOf (wbSt, 1))
      val () = OoxmlXlsx.close wbSt

      (* Edit styledRawBytes: add a new rich style + new string + 2 comments + sheet-scoped definedNames *)
      val edSt = OoxmlXlsx.editBytes styledRawBytes
      val stNewIdx = OoxmlXlsx.addStyle edSt {
        numFmtId = 0, numFmtCode = SOME "0.0000",
        fontName = SOME "Courier New", fontSizePt = SOME 13.5,
        bold = true, italic = true,
        fontColor = SOME (OoxmlColor.Srgb ("CC0000", [])),
        fillColor = SOME (OoxmlColor.Srgb ("FFFF00", [])),
        hAlign = SOME "center", vAlign = SOME "top", wrapText = true
      }
      val () = OoxmlXlsx.setCell edSt {sheet = "S1", row = 1, col = 0, value = OoxmlXlsx.CString "\t padded \n", styleIdx = SOME stNewIdx}
      val () = OoxmlXlsx.addComment edSt {sheet = "S1", cellRef = "A1", author = "Alice", text = " First comment "}
      val () = OoxmlXlsx.addComment edSt {sheet = "S1", cellRef = "A2", author = "Bob", text = "Second _x0041_"}
      val () = OoxmlXlsx.addComment edSt {sheet = "S1", cellRef = "A1", author = "Alice", text = "Updated first"}
      val () = OoxmlXlsx.addSheet edSt "S2"
      val () = OoxmlXlsx.setDefinedName edSt {name = "Rate", formula = "10", localSheetId = SOME 0, hidden = false}
      val () = OoxmlXlsx.setDefinedName edSt {name = "Rate", formula = "20", localSheetId = SOME 1, hidden = false}
      val () = OoxmlXlsx.setDefinedName edSt {name = "GlobalK", formula = "100", localSheetId = NONE, hidden = false}
      val () = OoxmlXlsx.setFormula edSt {sheet = "S1", row = 2, col = 0, formula = "=Rate+GlobalK", cachedValue = NONE, styleIdx = NONE}
      val () = OoxmlXlsx.setFormula edSt {sheet = "S2", row = 0, col = 0, formula = "Rate+GlobalK", cachedValue = NONE, styleIdx = NONE}
      val () = OoxmlXlsx.recalculate edSt
      val editedStBytes = OoxmlXlsx.commitToBytes Opc.reproducibleWriteOptions edSt
      val () = OoxmlXlsx.closeEditor edSt

      val wbEd = OoxmlXlsx.openBytes editedStBytes
      val stNew = Option.valOf (OoxmlXlsx.styleOf (wbEd, stNewIdx))
      val stOld1 = Option.valOf (OoxmlXlsx.styleOf (wbEd, 1))
      val shEd1 = Option.valOf (OoxmlXlsx.findSheet (wbEd, "S1"))
      val edComments = OoxmlXlsx.sheetComments (wbEd, shEd1)
      val edSstXml = Byte.bytesToString (Opc.readPartBytes (OoxmlXlsx.packageOf wbEd, OpcUri.parse "/xl/sharedStrings.xml"))
      val s1Val = OoxmlXlsx.evaluateCell (wbEd, "S1", {row = 2, col = 0})
      val s2Val = OoxmlXlsx.evaluateCell (wbEd, "S2", {row = 0, col = 0})
      val paddedCell = Option.valOf (OoxmlXlsx.readCell (wbEd, shEd1, {row = 1, col = 0}))
    in
      check ("DOM and OoxmlXlsxStream.foldRows exact parity on rich sheet",
             cellListsEq (domRich, stmRich));
      check ("strict numeric parsing: 1.e5, 1.E-5, 1., .5 accepted; ~5/12abc/NaN/1e999/empty rejected",
             cellValEq (#value (cellAt (domRich, 0, 0)), OoxmlXlsx.CNumber 100000.0)
             andalso cellValEq (#value (cellAt (domRich, 0, 1)), OoxmlXlsx.CNumber 0.00001)
             andalso cellValEq (#value (cellAt (domRich, 0, 2)), OoxmlXlsx.CNumber 1.0)
             andalso cellValEq (#value (cellAt (domRich, 0, 3)), OoxmlXlsx.CNumber 0.5)
             andalso cellValEq (#value (cellAt (domRich, 0, 4)), OoxmlXlsx.CEmpty)
             andalso cellValEq (#value (cellAt (domRich, 0, 5)), OoxmlXlsx.CEmpty)
             andalso cellValEq (#value (cellAt (domRich, 0, 6)), OoxmlXlsx.CEmpty)
             andalso cellValEq (#value (cellAt (domRich, 0, 7)), OoxmlXlsx.CEmpty)
             andalso cellValEq (#value (cellAt (domRich, 0, 8)), OoxmlXlsx.CEmpty));
      check ("inlineStr per-<t> _xHHHH_, rPh/extLst ignored, str missing <v> vs empty <v/>",
             cellValEq (#value (cellAt (domRich, 1, 0)), OoxmlXlsx.CString " A_x0041_ ")
             andalso cellValEq (#value (cellAt (domRich, 1, 1)), OoxmlXlsx.CEmpty)
             andalso cellValEq (#value (cellAt (domRich, 1, 2)), OoxmlXlsx.CString "line1\rline2")
             andalso cellValEq (#value (cellAt (domRich, 1, 3)), OoxmlXlsx.CString "")
             andalso cellValEq (#value (cellAt (domRich, 1, 4)), OoxmlXlsx.CEmpty));
      check ("b, e, d cell types & missing <v> => CEmpty",
             cellValEq (#value (cellAt (domRich, 2, 0)), OoxmlXlsx.CBool true)
             andalso cellValEq (#value (cellAt (domRich, 2, 1)), OoxmlXlsx.CBool false)
             andalso cellValEq (#value (cellAt (domRich, 2, 2)), OoxmlXlsx.CEmpty)
             andalso cellValEq (#value (cellAt (domRich, 2, 3)), OoxmlXlsx.CError Formula.ErrDiv0)
             andalso cellValEq (#value (cellAt (domRich, 2, 4)), OoxmlXlsx.CEmpty)
             andalso cellValEq (#value (cellAt (domRich, 2, 5)), OoxmlXlsx.CDate dJan1)
             andalso cellValEq (#value (cellAt (domRich, 2, 6)), OoxmlXlsx.CDate dJun15)
             andalso cellValEq (#value (cellAt (domRich, 2, 7)), OoxmlXlsx.CEmpty));
      check ("shared formula shifting & array formula preserved in DOM & streaming",
             formulaOptEq (#formula (cellAt (domRich, 5, 2)),
                           SOME {text = "SUM(A6,$B$5,A$5,$A6)", kind = OoxmlXlsx.FSharedRef 0})
             andalso (case OoxmlXlsx.evaluateCell (wbRich, "S1", {row = 5, col = 2}) of
                        Formula.VNum r => Real.abs (r - 53.0) < 1e~9
                      | _ => false)
             andalso formulaOptEq (#formula (cellAt (domRich, 4, 3)),
                                   SOME {text = "A5:A6*2", kind = OoxmlXlsx.FArray "D5:D6"}));
      check ("surgical edit on omitted-r sheet keeps B1 at col 1 after clearing A1",
             not (isSome omA1)
             andalso (case omB1 of SOME c => cellValEq (#value c, OoxmlXlsx.CNumber 0.00001) | NONE => false)
             andalso (case omK1 of SOME c => cellValEq (#value c, OoxmlXlsx.CNumber 777.0) | NONE => false));
      check ("<b val=\"0\"/> and <i val=\"false\"/> parsed false; theme+tint preserved",
             not (#bold st1) andalso not (#italic st1)
             andalso #fontName st1 = SOME "Arial"
             andalso (case #fontColor st1 of SOME (OoxmlColor.Scheme (OoxmlColor.Accent1, _ :: _)) => true | _ => false));
      check ("addStyle roundtrips font/fill/numFmt without colliding existing numFmtId 164",
             #numFmtCode stOld1 = SOME "0.000"
             andalso #numFmtId stNew >= 165
             andalso #numFmtCode stNew = SOME "0.0000"
             andalso #bold stNew andalso #italic stNew
             andalso #fontName stNew = SOME "Courier New"
             andalso (case #fontSizePt stNew of SOME pt => Real.abs (pt - 13.5) < 1e~9 | NONE => false)
             andalso isSome (#fontColor stNew) andalso isSome (#fillColor stNew)
             andalso #hAlign stNew = SOME "center" andalso #vAlign stNew = SOME "top" andalso #wrapText stNew);
      check ("multiple comments preserved & updated; rich SST & xml:space preserved; sheet-scoped definedNames exact",
             length edComments = 2
             andalso List.exists (fn cm => #cellRef cm = "A1" andalso #author cm = "Alice" andalso #text cm = "Updated first") edComments
             andalso List.exists (fn cm => #cellRef cm = "A2" andalso #author cm = "Bob" andalso #text cm = "Second _x0041_") edComments
             andalso String.isSubstring "<rPr><b/></rPr>" edSstXml
             andalso cellValEq (#value paddedCell, OoxmlXlsx.CString "\t padded \n")
             andalso (case s1Val of Formula.VNum r => Real.abs (r - 110.0) < 1e~9 | _ => false)
             andalso (case s2Val of Formula.VNum r => Real.abs (r - 120.0) < 1e~9 | _ => false)
             andalso #valid (OoxmlValidate.validate (OoxmlXlsx.packageOf wbEd)));
      OoxmlXlsx.close wbRich; OoxmlXlsx.close wbOm; OoxmlXlsx.close wbEd
    end

  val tests =
    Test.describe "ooxml/xlsx" [
      Test.it "numfmt-and-dates" testNumFmtAndDates,
      Test.it "formula-workbook-and-streaming" testFormulaAndWorkbook,
      Test.it "security-and-dos" testSecurityAndDos,
      Test.it "conformance-and-parity" testConformanceAndParity
    ]
end

structure OoxmlXlsxMain = Main (struct val name = "ooxml/xlsx" val tests = OoxmlXlsxTests.tests end)
val () = OoxmlXlsxMain.main ()
