(* Example: Streaming a large SpreadsheetML workbook in O(1) memory, then
   surgically adding summary formulas and evaluating them with OoxmlFormula. *)
structure XlsxStreamExample =
struct
  fun run () =
    let
      val (sw, done) = OoxmlXlsxStream.writeToBytes {
        conformance = OoxmlNs.Transitional, dateSystem = OoxmlNumFmt.Date1900,
        zipOptions = Zip.reproducibleWriteOptions
      }
      val shw = OoxmlXlsxStream.beginSheet sw "Sales"
      val () = OoxmlXlsxStream.writeRow shw {rowIndex = 0, cells = [(0, OoxmlXlsx.CString "Unit"), (1, OoxmlXlsx.CString "Revenue")]}
      val () = List.app (fn i =>
        OoxmlXlsxStream.writeRow shw {rowIndex = i + 1, cells = [(0, OoxmlXlsx.CString ("U" ^ Int.toString (i + 1))), (1, OoxmlXlsx.CNumber (Real.fromInt ((i + 1) * 10)))]})
        (List.tabulate (10, fn i => i))
      val () = OoxmlXlsxStream.endSheet shw
      val () = OoxmlXlsxStream.finishWriter sw

      val ed = OoxmlXlsx.editBytes (done ())
      val () = OoxmlXlsx.setCell ed {sheet = "Sales", row = 11, col = 0, value = OoxmlXlsx.CString "Total", styleIdx = NONE}
      val () = OoxmlXlsx.setFormula ed {sheet = "Sales", row = 11, col = 1, formula = "SUM(B2:B11)", cachedValue = NONE, styleIdx = NONE}
      val () = OoxmlXlsx.recalculate ed
      val wb = OoxmlXlsx.openBytes (OoxmlXlsx.commitToBytes Opc.reproducibleWriteOptions ed)
      val () = OoxmlXlsx.closeEditor ed
      val totalVal = OoxmlXlsx.evaluateCell (wb, "Sales", {row = 11, col = 1})
      val ok = case totalVal of OoxmlFormula.VNum r => Real.abs (r - 550.0) < 1e~9 | _ => false
      val () = OoxmlXlsx.close wb
    in
      if ok then print "OK xlsx_stream_and_formula_eval: SUM(B2:B11)=550\n"
      else (print "FAIL xlsx_stream_and_formula_eval\n"; Posix.Process.exit 0w1)
    end
end

val () = XlsxStreamExample.run ()
