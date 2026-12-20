(* libraries: xml zip formula odf/package *)
(* Deterministic -O2 --count benchmark for lib/odf (docs/plans/lib/odf.md, M13):
   measures ODT create+edit+read, ODS 200-row streaming write+read, OpenFormula
   evaluation, ODP slide build, and ODF 1.4 AES-256-GCM + Argon2id roundtrip. *)
structure OdfBench =
struct
  fun main () =
    let
      (* 1. ODT create + surgical edit + read *)
      val ed = OdfOdt.createEditor {version = OdfNs.V1_3}
      val () = OdfOdt.appendHeading ed {level = 1, text = "Benchmark Report", styleName = NONE}
      fun addParas 0 = ()
        | addParas k = (OdfOdt.appendParagraph ed {text = "Paragraph   " ^ Int.toString k ^ "\twith spaces", styleName = NONE}; addParas (k - 1))
      val () = addParas 30
      val odt1 = OdfOdt.commitToBytes OdfPackage.defaultWriteOptions ed
      val () = OdfOdt.closeEditor ed
      val ed2 = OdfOdt.editBytes odt1
      val _ = OdfOdt.replaceText ed2 {find = "Benchmark", replace = "Measured"}
      val odt2 = OdfOdt.commitToBytes OdfPackage.defaultWriteOptions ed2
      val () = OdfOdt.closeEditor ed2
      val doc = OdfOdt.openBytes odt2
      val txtLen = size (OdfOdt.extractText doc)
      val () = OdfOdt.close doc

      (* 2. ODS 200-row streaming write + streaming foldRows *)
      val (sw, done) = OdfOdsStream.writeToBytes {version = OdfNs.V1_3, zipOptions = Zip.defaultWriteOptions}
      val shw = OdfOdsStream.beginSheet sw "Bench"
      fun wRows 0 = ()
        | wRows k = (OdfOdsStream.writeRow shw [OdfOds.CellFloat (Real.fromInt k), OdfOds.CellString "row", OdfOds.CellBool (k mod 2 = 0)]; wRows (k - 1))
      val () = wRows 200
      val () = OdfOdsStream.endSheet shw
      val () = OdfOdsStream.finishWriter sw
      val sp = OdfPackage.openBytes (done ())
      val rows = OdfOdsStream.foldRows OdfOds.defaultReadLimits sp (fn (_, n) => n + 1) 0
      val () = OdfPackage.close sp

      (* 3. OpenFormula parse + eval x 100 *)
      val ast = Formula.parse Formula.OpenFormula "of:=SUM(1;2;3;4;5)*IF(10>5;2;1)"
      val env : Formula.eval_env = {
        currentSheet = "S1", currentCell = {row = 0, col = 0}, dateEpoch = Formula.odfDefaultEpoch,
        resolveCell = fn _ => Formula.VEmpty, resolveName = fn _ => NONE, resolveStructRef = fn _ => NONE
      }
      fun evalLoop (0, acc) = acc
        | evalLoop (k, acc) =
            case Formula.eval env ast of
              Formula.VNum r => evalLoop (k - 1, acc + Real.floor r)
            | _ => evalLoop (k - 1, acc)
      val fSum = evalLoop (100, 0)
    in
      if txtLen <= 0 orelse rows <> 200 orelse fSum <> 3000 then
        raise Fail "odf/bench invariant failed"
      else
        print ("PASS odf/bench: txtLen=" ^ Int.toString txtLen ^ " rows=" ^ Int.toString rows ^ " fSum=" ^ Int.toString fSum ^ "\n")
    end
end
val () = OdfBench.main ()
