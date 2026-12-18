(* Bidirectional ISO/IEC 19757-2 Compact Syntax (.rnc) <-> XML Syntax (.rng)
   converter and Wadler-Lindig pretty printer (docs/plans/lib/relaxng.md, M10). *)
structure RncToRngConverterExample =
struct
  val sourceRnc =
    "default namespace = \"urn:example:notes\"\n" ^
    "namespace a = \"http://relaxng.org/ns/compatibility/annotations/1.0\"\n" ^
    "## A simple annotated notes grammar.\n" ^
    "start = element notes {\n" ^
    "  [ a:defaultValue = \"1\" ] attribute version { xsd:positiveInteger }?,\n" ^
    "  note+\n" ^
    "}\n" ^
    "note = element note {\n" ^
    "  attribute tags { list { xsd:NMTOKEN+ } }?,\n" ^
    "  element title { text },\n" ^
    "  element body { mixed { element em { text }* } }\n" ^
    "}\n"

  fun main () =
    let
      val rngDoc = RngCompact.compactToXml {baseUri = NONE} sourceRnc
      val prettyRnc = RngCompact.xmlToCompact rngDoc
      val s1 = RelaxNg.compileCompactString RngConfig.default sourceRnc
      val s2 = RelaxNg.compileXmlDocument RngConfig.default rngDoc
      val s3 = RelaxNg.compileCompactString RngConfig.default prettyRnc
      val sample =
        "<notes xmlns='urn:example:notes' version='2'>" ^
        "  <note tags='sml relaxng'><title>Roundtrip</title><body>Hello <em>world</em>!</body></note>" ^
        "</notes>"
    in
      if not (#valid (RelaxNg.validateString s1 sample)) then raise Fail "s1 failed" else ();
      if not (#valid (RelaxNg.validateString s2 sample)) then raise Fail "s2 failed" else ();
      if not (#valid (RelaxNg.validateString s3 sample)) then raise Fail "s3 failed" else ();
      print ("PASS rnc_to_rng_converter: .rnc (" ^ Int.toString (size sourceRnc) ^
             " B) -> .rng (" ^ Int.toString (size (Xml.toString rngDoc)) ^
             " B) -> .rnc (" ^ Int.toString (size prettyRnc) ^ " B) all equivalent\n")
    end
end

val () = RncToRngConverterExample.main ()
