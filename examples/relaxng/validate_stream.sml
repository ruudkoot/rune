(* Streaming RELAX NG validation with a:defaultValue Infoset augmentation and
   pinpoint multi-error diagnostics (docs/plans/lib/relaxng.md, M10). *)
structure RelaxNgValidateStreamExample =
struct
  val schemaRng =
    "<element name='catalog' xmlns='http://relaxng.org/ns/structure/1.0'\n" ^
    "         xmlns:a='http://relaxng.org/ns/compatibility/annotations/1.0'\n" ^
    "         datatypeLibrary='http://www.w3.org/2001/XMLSchema-datatypes'>\n" ^
    "  <optional><attribute name='currency' a:defaultValue='USD'/></optional>\n" ^
    "  <oneOrMore>\n" ^
    "    <element name='product'>\n" ^
    "      <attribute name='sku'><data type='NCName'/></attribute>\n" ^
    "      <interleave>\n" ^
    "        <element name='name'><text/></element>\n" ^
    "        <element name='price'><data type='decimal'><param name='minInclusive'>0.01</param></data></element>\n" ^
    "      </interleave>\n" ^
    "    </element>\n" ^
    "  </oneOrMore>\n" ^
    "</element>\n"

  val validXml =
    "<catalog><product sku='BK-01'><price>29.95</price><name>Pure SML</name></product></catalog>"

  val invalidXml =
    "<catalog><product sku='BK-02'><price>-5.00</price><name>Broken</name></product></catalog>"

  fun main () =
    let
      val cfg = RngConfig.withApplyDefaultValues true RngConfig.default
      val schema = RelaxNg.compileXmlString cfg schemaRng
      val r1 = RelaxNg.validateDocument schema (Xml.parse validXml)
      val r2 = RelaxNg.validateStream schema (XmlStream.fromString XmlConfig.default invalidXml)
      val augStr = case #augmented r1 of SOME d => Xml.toString d | NONE => ""
    in
      if not (#valid r1) then raise Fail "valid catalog failed" else ();
      if not (String.isSubstring "currency=\"USD\"" augStr) then raise Fail "defaultValue missing" else ();
      if #valid r2 orelse null (#errors r2) then raise Fail "invalid catalog accepted" else ();
      print ("PASS validate_stream: augmented=" ^ augStr ^ "\n");
      print ("  caught error: " ^ RelaxNg.formatError (hd (#errors r2)) ^ "\n")
    end
end

val () = RelaxNgValidateStreamExample.main ()
