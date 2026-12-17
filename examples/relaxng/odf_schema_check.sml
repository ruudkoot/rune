(* OpenDocument-style multi-namespace RELAX NG schema featuring <interleave>,
   XSD Part 2 datatypes, and OASIS DTD Compatibility ID/IDREF checking
   (docs/plans/lib/relaxng.md, M10). *)
structure OdfSchemaCheckExample =
struct
  val odfSubsetRnc =
    "namespace office = \"urn:oasis:names:tc:opendocument:xmlns:office:1.0\"\n" ^
    "namespace style  = \"urn:oasis:names:tc:opendocument:xmlns:style:1.0\"\n" ^
    "namespace text   = \"urn:oasis:names:tc:opendocument:xmlns:text:1.0\"\n" ^
    "start = element office:document-content {\n" ^
    "  attribute office:version { \"1.3\" | \"1.4\" },\n" ^
    "  element office:automatic-styles {\n" ^
    "    element style:style {\n" ^
    "      attribute style:name { xsd:ID },\n" ^
    "      attribute style:family { \"paragraph\" | \"text\" }\n" ^
    "    }*\n" ^
    "  }?,\n" ^
    "  element office:body {\n" ^
    "    element office:text {\n" ^
    "      ( element text:h { attribute text:outline-level { xsd:positiveInteger }, text }\n" ^
    "      | element text:p { attribute text:style-name { xsd:IDREF }?, text } )*\n" ^
    "    }\n" ^
    "  }\n" ^
    "}\n"

  val validOdf =
    "<office:document-content xmlns:office='urn:oasis:names:tc:opendocument:xmlns:office:1.0'" ^
    " xmlns:style='urn:oasis:names:tc:opendocument:xmlns:style:1.0'" ^
    " xmlns:text='urn:oasis:names:tc:opendocument:xmlns:text:1.0'" ^
    " office:version='1.3'>" ^
    "  <office:automatic-styles><style:style style:name='P1' style:family='paragraph'/></office:automatic-styles>" ^
    "  <office:body><office:text><text:h text:outline-level='1'>Title</text:h><text:p text:style-name='P1'>Body</text:p></office:text></office:body>" ^
    "</office:document-content>"

  val badRefOdf =
    "<office:document-content xmlns:office='urn:oasis:names:tc:opendocument:xmlns:office:1.0'" ^
    " xmlns:text='urn:oasis:names:tc:opendocument:xmlns:text:1.0'" ^
    " office:version='1.3'>" ^
    "  <office:body><office:text><text:p text:style-name='MissingStyle'>Body</text:p></office:text></office:body>" ^
    "</office:document-content>"

  fun main () =
    let
      val cfg = RngConfig.withCheckIdIdref true RngConfig.default
      val schema = RelaxNg.compileCompactString cfg odfSubsetRnc
      val rOk = RelaxNg.validateString schema validOdf
      val rBad = RelaxNg.validateString schema badRefOdf
    in
      if not (#valid rOk) then raise Fail "valid ODF subset rejected" else ();
      if #valid rBad then raise Fail "dangling style IDREF accepted" else ();
      print ("PASS odf_schema_check: valid ODF 1.3 accepted, dangling style IDREF caught (" ^
             RelaxNg.formatError (hd (#errors rBad)) ^ ")\n")
    end
end

val () = OdfSchemaCheckExample.main ()
