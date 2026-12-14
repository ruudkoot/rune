(* Example: Create a styled .odt report with table, PNG image, and MathML
   formula, then surgically update it while preserving all unrelated parts. *)
structure OdtReportAndSurgicalEdit =
struct
  fun main () =
    let
      val ed = OdfOdt.createEditor {version = OdfNs.V1_3}
      val () = OdfOdt.setHeader ed "Rune ODT Report"
      val () = OdfOdt.appendHeading ed {level = 1, text = "System Summary", styleName = NONE}
      val () = OdfOdt.appendTable ed {name = "Metrics", rows = [["Stage", "Status"], ["Build", "Pending"]]}
      val _ = OdfOdt.addMath ed {formula = OdfMath.fromLatex "\\frac{1}{n}", widthMm = 20.0, heightMm = 10.0}
      val img = Image.fromBytes {width = 2, height = 2, layout = Image.Rgb8, colorSpace = Image.SRgb, alpha = Image.Opaque,
                                 bytes = Word8Vector.tabulate (12, fn _ => 0wx60)}
      val _ = OdfOdt.addImage ed {bytes = Png.encode img, widthMm = NONE, heightMm = NONE, caption = SOME "Diagram"}
      val odt1 = OdfOdt.commitToBytes OdfPackage.defaultWriteOptions ed
      val () = OdfOdt.closeEditor ed

      val ed2 = OdfOdt.editBytes odt1
      val _ = OdfOdt.setTableCellText ed2 {tableIdx = 0, row = 1, col = 1, text = "Passing"}
      val odt2 = OdfOdt.commitToBytes OdfPackage.defaultWriteOptions ed2
      val () = OdfOdt.closeEditor ed2

      val doc = OdfOdt.openBytes odt2
      val txt = OdfOdt.extractText doc
      val () = OdfOdt.close doc
    in
      print ("edited_contains_passing=" ^ Bool.toString (String.isSubstring "Passing" txt) ^ "\n")
    end
end
val () = OdtReportAndSurgicalEdit.main ()
