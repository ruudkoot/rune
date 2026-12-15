(* Round-trip equations across LaTeX, W3C MathML, ISO/IEC 29500-1 OOXML OMML
   (OoxmlMath), and OASIS OpenDocument Format (OdfMath). *)
structure OfficeOmmlOdfBridge =
struct
  fun main () =
    let
      val tex = "\\frac{-b + \\sqrt{b^2 - 4ac}}{2a}"
      val mml = MathmlLatex.fromLatex {display = true} tex
      val omml = OoxmlMath.fromMathml mml
      val ommlEl = OoxmlMath.writeElement OoxmlNs.Strict omml
      val ommlBack = Option.valOf (OoxmlMath.parseElement ommlEl)
      val mmlFromOmml = OoxmlMath.toMathml ommlBack
      val odfM = OdfMath.fromMathml mmlFromOmml
      val odfXml = OdfMath.writeDocument odfM
      val odfRound = OdfMath.parseDocument odfXml
      val finalMml = OdfMath.toMathml odfRound
    in
      if not (MathmlValidate.isValid MathmlTypes.MathmlCore finalMml) then
        raise Fail "office_omml_odf_bridge: invalid roundtrip MathML"
      else
        print ("mathml/office_omml_odf_bridge: omml=\"" ^ OoxmlMath.toPlainText ommlBack
               ^ "\" odf=\"" ^ OdfMath.toPlainText odfRound ^ "\"\n")
    end
end

val () = OfficeOmmlOdfBridge.main ()
