(* Convert minimized SGML (OMITTAG, SHORTTAG, SHORTREF, SDATA) to strict XML
   via `lib/xml` and render syntax-annotated `lib/pretty` normalized SGML. *)
structure SgmlToXmlAndPretty =
struct
  val sample =
    "<!DOCTYPE article [\n" ^
    "  <!ELEMENT article - - (title, para+)>\n" ^
    "  <!ELEMENT title - - (#PCDATA)>\n" ^
    "  <!ELEMENT para - O (#PCDATA | quote)*>\n" ^
    "  <!ELEMENT quote - - (#PCDATA)>\n" ^
    "  <!ENTITY qs STARTTAG \"quote\">\n" ^
    "  <!ENTITY qe ENDTAG \"quote\">\n" ^
    "  <!ENTITY eacute SDATA \"[eacute]\">\n" ^
    "  <!SHORTREF pm '\"' qs>\n" ^
    "  <!SHORTREF qm '\"' qe>\n" ^
    "  <!USEMAP pm para>\n" ^
    "  <!USEMAP qm quote>\n" ^
    "]>\n" ^
    "<article><title>Caf&eacute; Notes</title><para>She said \"Hello SGML\"</article>\n"

  fun main () =
    let
      val doc = Sgml.parse sample
      val xdoc = Sgml.toXml Sgml.defaultXmlBridgeConfig doc
      val prettySgml = Sgml.pretty 60 doc
    in
      print ("=== XML ===\n" ^ Xml.toString xdoc ^ "\n");
      print ("=== PRETTY SGML ===\n" ^ prettySgml ^ "\n")
    end
end

val () = SgmlToXmlAndPretty.main ()
