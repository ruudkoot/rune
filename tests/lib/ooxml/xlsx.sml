(* libraries: test/unit binary xml calendar zip opc *)
(* Unit tests for OoxmlNumFmt (1900/Lotus bug/1904/4-section formats),
   OoxmlFormula (A1<->R1C1, shift, evaluation), OoxmlXlsx (create/read/
   surgical edit/recalculate/calcChain drop), and OoxmlXlsxStream. *)
structure OoxmlXlsxTests =
struct
  val check = Expect.that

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
             OoxmlNumFmt.formatNumber {dateSystem = OoxmlNumFmt.Date1900} cfPct 0.125 = "12.5%")
    end

  fun testFormulaAndWorkbook () =
    let
      val cr = Option.valOf (OoxmlFormula.parseA1 "$B$12")
      val r1c1 = OoxmlFormula.formatR1C1 {baseRow = 0, baseCol = 0} {row = 2, col = 3, rowAbs = false, colAbs = false}
      val backA1 = Option.valOf (OoxmlFormula.parseR1C1 {baseRow = 0, baseCol = 0} r1c1)
      val shifted = OoxmlFormula.toString (OoxmlFormula.shift {dRow = 2, dCol = 1} (OoxmlFormula.parse "SUM($A$1:A2)+B1"))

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
      check ("VLOOKUP evaluates to 250.5", case vlookVal of OoxmlFormula.VNum r => Real.abs (r - 250.5) < 1e~9 | _ => false);
      check ("IF + ROUND + PMT evaluates accurately", case pmtVal of OoxmlFormula.VNum r => Real.abs (r - 30.01) < 0.02 | _ => false);
      check ("mergedRanges, definedNames, comments present",
             OoxmlXlsx.mergedRanges (wb, sh) = ["A6:B6"]
             andalso length (OoxmlXlsx.definedNames wb) = 1
             andalso length (OoxmlXlsx.sheetComments (wb, sh)) = 1);
      check ("surgical edit updates SUM to 450.5",
             case sum2 of OoxmlFormula.VNum r => Real.abs (r - 450.5) < 1e~9 | _ => false);
      check ("OoxmlXlsxStream 500-row write & foldRows exact",
             rowCnt = 500 andalso Real.abs (col1Sum - 374250.0) < 1e~6
             andalso #valid (OoxmlValidate.validate (OoxmlXlsx.packageOf streamWb)));
      OoxmlXlsx.close wb; OoxmlXlsx.close wb2; OoxmlXlsx.close streamWb
    end

  val tests =
    Test.describe "ooxml/xlsx" [
      Test.it "numfmt-and-dates" testNumFmtAndDates,
      Test.it "formula-workbook-and-streaming" testFormulaAndWorkbook
    ]
end

structure OoxmlXlsxMain = Main (struct val name = "ooxml/xlsx" val tests = OoxmlXlsxTests.tests end)
val () = OoxmlXlsxMain.main ()
