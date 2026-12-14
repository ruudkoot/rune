(* End-to-end XProc 3.0 documentation publishing pipeline chaining:
     p:xinclude -> p:validate-with-xml-schema -> p:xslt -> HTML5 + JSON manifest

   Usage:
     publish        -- run built-in documentation publishing demo *)
structure XProcPublishExample =
struct
  val chapterXml =
    "<chapter id='ch1'><title>Getting Started</title><p>Welcome to Rune XML Part 2.</p></chapter>"

  val bookXml =
    "<book xmlns:xi='http://www.w3.org/2001/XInclude' title='Rune XML Guide'>\n" ^
    "  <xi:include href='chapter1.xml'/>\n" ^
    "</book>"

  val pipelineXml =
    "<p:declare-step xmlns:p='http://www.w3.org/ns/xproc' xmlns:xs='http://www.w3.org/2001/XMLSchema' version='3.0' name='pub'>\n" ^
    "  <p:input port='source' primary='true'/>\n" ^
    "  <p:output port='html' primary='true'>\n" ^
    "    <p:pipe step='render' port='result'/>\n" ^
    "  </p:output>\n" ^
    "  <p:output port='manifest'>\n" ^
    "    <p:pipe step='meta' port='result'/>\n" ^
    "  </p:output>\n" ^
    "  <p:xinclude name='inc'/>\n" ^
    "  <p:validate-with-xml-schema name='val' assert-valid='true'>\n" ^
    "    <p:with-input port='schema'>\n" ^
    "      <p:inline>\n" ^
    "        <xs:schema>\n" ^
    "          <xs:element name='book'>\n" ^
    "            <xs:complexType>\n" ^
    "              <xs:sequence>\n" ^
    "                <xs:element name='chapter' maxOccurs='unbounded'>\n" ^
    "                  <xs:complexType>\n" ^
    "                    <xs:sequence>\n" ^
    "                      <xs:element name='title' type='xs:string'/>\n" ^
    "                      <xs:element name='p' type='xs:string' maxOccurs='unbounded'/>\n" ^
    "                    </xs:sequence>\n" ^
    "                    <xs:attribute name='id' type='xs:string' use='required'/>\n" ^
    "                  </xs:complexType>\n" ^
    "                </xs:element>\n" ^
    "              </xs:sequence>\n" ^
    "              <xs:attribute name='title' type='xs:string' use='required'/>\n" ^
    "            </xs:complexType>\n" ^
    "          </xs:element>\n" ^
    "        </xs:schema>\n" ^
    "      </p:inline>\n" ^
    "    </p:with-input>\n" ^
    "  </p:validate-with-xml-schema>\n" ^
    "  <p:xslt name='render'>\n" ^
    "    <p:with-input port='stylesheet'>\n" ^
    "      <p:inline expand-text='false'>\n" ^
    "        <xsl:stylesheet xmlns:xsl='http://www.w3.org/1999/XSL/Transform' version='3.0'>\n" ^
    "          <xsl:template match='/book'>\n" ^
    "            <article><h1><xsl:value-of select='@title'/></h1><xsl:apply-templates select='chapter'/></article>\n" ^
    "          </xsl:template>\n" ^
    "          <xsl:template match='chapter'>\n" ^
    "            <section id='{@id}'><h2><xsl:value-of select='title'/></h2><p><xsl:value-of select='p'/></p></section>\n" ^
    "          </xsl:template>\n" ^
    "        </xsl:stylesheet>\n" ^
    "      </p:inline>\n" ^
    "    </p:with-input>\n" ^
    "  </p:xslt>\n" ^
    "  <p:xquery name='meta'>\n" ^
    "    <p:with-input port='source'><p:pipe step='val' port='result'/></p:with-input>\n" ^
    "    <p:with-input port='query'>\n" ^
    "      <p:inline content-type='text/plain' expand-text='false'>map { 'title': string(/book/@title), 'chapters': count(/book/chapter) }</p:inline>\n" ^
    "    </p:with-input>\n" ^
    "  </p:xquery>\n" ^
    "</p:declare-step>"

  fun renderPortDoc (d : XProc.port_doc) =
    case #payload d of
      XProc.XmlPayload n =>
        XdmSerialize.serializeString
          (XdmSerialize.withMethod XdmSerialize.Html (XdmSerialize.withHtmlVersion "5.0" XdmSerialize.default))
          (Xdm.singleton (Xdm.Node n))
    | XProc.JsonPayload it =>
        XdmSerialize.serializeString
          (XdmSerialize.withMethod XdmSerialize.Json XdmSerialize.default)
          (Xdm.singleton it)
    | XProc.TextPayload s => s
    | XProc.BinaryPayload v => "<binary:" ^ Int.toString (Word8Vector.length v) ^ " bytes>"

  fun main () =
    let
      val resolver : XPath.resource_resolver = {
        loadDoc = fn u =>
          if String.isSuffix "chapter1.xml" (Uri.toString u) then
            SOME (Xdm.fromDocument (Xml.parse chapterXml))
          else NONE,
        loadText = fn _ => NONE,
        loadCollection = fn _ => NONE
      }
      val cfg = XProc.withResolver resolver XProc.defaultConfig
      val pipe = XProc.compile cfg (Xml.parse pipelineXml)
      val srcDoc = XProc.xmlDoc (Xdm.fromDocument (Xml.parse bookXml))
      val outs = XProc.run pipe {inputs = [("source", [srcDoc])], options = []}
      fun showPort name =
        case List.find (fn (k, _) => k = name) outs of
          SOME (_, d :: _) => print (name ^ ": " ^ renderPortDoc d ^ "\n")
        | _ => print (name ^ ": <empty>\n")
    in
      showPort "html";
      showPort "manifest"
    end
end

val () = XProcPublishExample.main ()
