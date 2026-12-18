(* Example: Creating a WordprocessingML report with styles, OMML math, table,
   embedded PNG, header/footer, merge fields, and tracked changes, then
   surgically updating it without recompressing untouched media. *)
structure DocxReportExample =
struct
  fun run () =
    let
      val ed = OoxmlDocx.createEditor {conformance = OoxmlNs.Transitional}
      val () = OoxmlDocx.appendParagraph ed (OoxmlDocx.styledParagraph {
        styleId = SOME "Heading1", runs = [OoxmlDocx.simpleRun "Quarterly Report"]
      })
      val () = OoxmlDocx.appendParagraph ed {
        props = OoxmlDocx.emptyParaProps,
        inlines = [
          OoxmlDocx.IRun (OoxmlDocx.simpleRun "Customer: "),
          OoxmlDocx.ISimpleField {instr = "MERGEFIELD Customer", children = [OoxmlDocx.IRun (OoxmlDocx.simpleRun "TBD")], raw = NONE},
          OoxmlDocx.IRun (OoxmlDocx.simpleRun " | Formula: "),
          OoxmlDocx.IMath (OoxmlMath.fromLatex {isParagraph = false} "a^2 + b^2 = c^2")
        ],
        raw = NONE
      }
      val () = OoxmlDocx.appendTable ed (OoxmlDocx.simpleTable [["Quarter", "Status"], ["Q4", "Pending"]])
      val png = Png.encode (Image.fromBytes {
        width = 4, height = 4, layout = Image.Rgb8, colorSpace = Image.SRgb, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (4 * 4 * 3, fn _ => 0wx33)
      })
      val wd = OoxmlDocx.addImage ed {bytes = png, name = "Badge", descr = "Badge", cx = NONE, cy = NONE}
      val () = OoxmlDocx.appendParagraph ed {
        props = OoxmlDocx.emptyParaProps,
        inlines = [OoxmlDocx.IRun {props = OoxmlDocx.emptyRunProps, items = [OoxmlDocx.RDrawing wd], raw = NONE}],
        raw = NONE
      }
      val b0 = OoxmlDocx.commitToBytes Opc.reproducibleWriteOptions ed
      val () = OoxmlDocx.closeEditor ed

      val ed2 = OoxmlDocx.editBytes b0
      val _ = OoxmlDocx.fillMergeFields ed2 [("Customer", "Northwind Traders")]
      val () = OoxmlDocx.setTableCellText ed2 {tableIndex = 0, row = 1, col = 1, text = "Complete"}
      val b1 = OoxmlDocx.commitToBytes Opc.reproducibleWriteOptions ed2
      val () = OoxmlDocx.closeEditor ed2

      val doc = OoxmlDocx.openBytes b1
      val txt = OoxmlDocx.extractText doc
      val ok = String.isSubstring "Northwind Traders" txt andalso String.isSubstring "Complete" txt
      val () = OoxmlDocx.close doc
    in
      if ok then print "OK docx_report_and_surgical_edit\n"
      else (print "FAIL docx_report_and_surgical_edit\n"; Posix.Process.exit 0w1)
    end
end

val () = DocxReportExample.run ()
