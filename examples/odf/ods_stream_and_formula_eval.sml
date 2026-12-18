(* Example: Create an .ods workbook with OpenFormula expressions, recalculate
   cached values, and stream a large worksheet with OdfOdsStream. *)
structure OdsStreamAndFormulaEval =
struct
  fun main () =
    let
      val ed = OdfOds.createEditor {version = OdfNs.V1_3}
      val () = OdfOds.addSheet ed "Budget"
      val () = OdfOds.setCell ed {sheet = "Budget", row = 1, col = 1, value = OdfOds.CellFloat 120.0}
      val () = OdfOds.setCell ed {sheet = "Budget", row = 2, col = 1, value = OdfOds.CellFloat 80.0}
      val () = OdfOds.setFormula ed {sheet = "Budget", row = 3, col = 1, formula = "of:=SUM([.A1:.A2])", cachedValue = NONE}
      val n = OdfOds.recalculate ed
      val bv = OdfOds.commitToBytes OdfPackage.defaultWriteOptions ed
      val () = OdfOds.closeEditor ed

      val wb = OdfOds.openBytes bv
      val total = OdfOds.evaluateCell (wb, "Budget", 3, 1)
      val () = OdfOds.close wb

      val (sw, done) = OdfOdsStream.writeToBytes {version = OdfNs.V1_3, zipOptions = Zip.defaultWriteOptions}
      val shw = OdfOdsStream.beginSheet sw "Log"
      val () = OdfOdsStream.writeRow shw [OdfOds.CellString "Entry", OdfOds.CellFloat 1.0]
      val () = OdfOdsStream.endSheet shw
      val () = OdfOdsStream.finishWriter sw
      val sp = OdfPackage.openBytes (done ())
      val rows = OdfOdsStream.foldRows OdfOds.defaultReadLimits sp (fn (_, k) => k + 1) 0
      val () = OdfPackage.close sp
    in
      print ("recalc=" ^ Int.toString n ^ " sum=" ^
             (case total of OdfFormula.VNum r => OdfUnit.formatReal r | _ => "?") ^
             " streamed_rows=" ^ Int.toString rows ^ "\n")
    end
end
val () = OdsStreamAndFormulaEval.main ()
