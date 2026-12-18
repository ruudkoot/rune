(* libraries: test/unit xml xdm *)
(* Tests for XProc 3.0 p:validate-with-relax-ng step (XML .rng & Compact .rnc,
   assert-valid, XVRL report, dtd-attribute-values, dtd-id-idref-warnings;
   docs/plans/lib/relaxng.md, M7). *)
structure XProcRelaxNgTests =
struct
  fun check msg b = Expect.that (msg, b)

  fun serializePortDoc (d : XProc.port_doc) : string =
    case #payload d of
      XProc.XmlPayload n =>
        XdmSerialize.serializeString (XdmSerialize.withOmitXmlDecl true XdmSerialize.default) (Xdm.singleton (Xdm.Node n))
    | XProc.TextPayload s => s
    | _ => ""

  fun findPort (outs : (string * XProc.port_doc list) list, name : string) : XProc.port_doc =
    case List.find (fn (k, _) => k = name) outs of
      SOME (_, d :: _) => d
    | _ => raise Fail ("missing port " ^ name)

  fun testXmlRngValidAndInvalid () =
    let
      val pipeXml =
        "<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
        "  <p:input port='source' primary='true'/>" ^
        "  <p:output port='result' primary='true' pipe='result@v'/>" ^
        "  <p:output port='report' pipe='report@v'/>" ^
        "  <p:validate-with-relax-ng name='v' assert-valid='false'>" ^
        "    <p:with-input port='schema'><p:inline>" ^
        "      <element name='item' xmlns='http://relaxng.org/ns/structure/1.0' datatypeLibrary='http://www.w3.org/2001/XMLSchema-datatypes'>" ^
        "        <attribute name='qty'><data type='integer'/></attribute>" ^
        "        <text/>" ^
        "      </element>" ^
        "    </p:inline></p:with-input>" ^
        "  </p:validate-with-relax-ng>" ^
        "</p:declare-step>"
      val p = XProc.compile XProc.defaultConfig (Xml.parse pipeXml)
      val okOut = XProc.run p {inputs = [("source", [XProc.xmlDoc (Xdm.fromDocument (Xml.parse "<item qty='5'>bolt</item>"))])], options = []}
      val okRep = serializePortDoc (findPort (okOut, "report"))
      val badOut = XProc.run p {inputs = [("source", [XProc.xmlDoc (Xdm.fromDocument (Xml.parse "<item qty='nope'>bolt</item>"))])], options = []}
      val badRep = serializePortDoc (findPort (badOut, "report"))
    in
      check "valid xml .rng report true" (String.isSubstring "<xvrl:valid>true</xvrl:valid>" okRep);
      check "invalid xml .rng report false" (String.isSubstring "<xvrl:valid>false</xvrl:valid>" badRep);
      check "invalid xml .rng detection present" (String.isSubstring "xvrl:detection" badRep)
    end

  fun testCompactRncAndAssertValid () =
    let
      val pipeXml =
        "<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
        "  <p:input port='source' primary='true'/>" ^
        "  <p:input port='schema'/>" ^
        "  <p:output port='result' primary='true'/>" ^
        "  <p:validate-with-relax-ng assert-valid='true'>" ^
        "    <p:with-input port='schema' pipe='schema'/>" ^
        "  </p:validate-with-relax-ng>" ^
        "</p:declare-step>"
      val p = XProc.compile XProc.defaultConfig (Xml.parse pipeXml)
      val rncSchema = XProc.textDoc "element pair { element a { xsd:int }, element b { text } }"
      val okOut = XProc.run p {
        inputs = [
          ("source", [XProc.xmlDoc (Xdm.fromDocument (Xml.parse "<pair><a>10</a><b>hi</b></pair>"))]),
          ("schema", [rncSchema])
        ],
        options = []
      }
      val raisedXC0155 =
        (ignore (XProc.run p {
           inputs = [
             ("source", [XProc.xmlDoc (Xdm.fromDocument (Xml.parse "<pair><a>bad</a><b>hi</b></pair>"))]),
             ("schema", [rncSchema])
           ],
           options = []
         }); false)
        handle XProc.XProcError {code, ...} => #localName code = "XC0155"
    in
      check "compact .rnc valid passes" (String.isSubstring "<a>10</a>" (serializePortDoc (findPort (okOut, "result"))));
      check "compact .rnc invalid raises XC0155" raisedXC0155
    end

  fun testDtdCompatDefaultValuesAndIdRef () =
    let
      val pipeXml =
        "<p:declare-step version='3.0' xmlns:p='http://www.w3.org/ns/xproc'>" ^
        "  <p:input port='source' primary='true'/>" ^
        "  <p:output port='result' primary='true'/>" ^
        "  <p:validate-with-relax-ng dtd-attribute-values='true' dtd-id-idref-warnings='true' assert-valid='true'>" ^
        "    <p:with-input port='schema'><p:inline>" ^
        "      <element name='doc' xmlns='http://relaxng.org/ns/structure/1.0' xmlns:a='http://relaxng.org/ns/compatibility/annotations/1.0' datatypeLibrary='http://www.w3.org/2001/XMLSchema-datatypes'>" ^
        "        <optional><attribute name='ver' a:defaultValue='1.0'/></optional>" ^
        "        <oneOrMore><element name='node'><attribute name='id'><data type='ID'/></attribute><optional><attribute name='ref'><data type='IDREF'/></attribute></optional></element></oneOrMore>" ^
        "      </element>" ^
        "    </p:inline></p:with-input>" ^
        "  </p:validate-with-relax-ng>" ^
        "</p:declare-step>"
      val p = XProc.compile XProc.defaultConfig (Xml.parse pipeXml)
      val out = XProc.run p {
        inputs = [("source", [XProc.xmlDoc (Xdm.fromDocument (Xml.parse "<doc><node id='n1'/><node id='n2' ref='n1'/></doc>"))])],
        options = []
      }
      val outXml = serializePortDoc (findPort (out, "result"))
      val badRef =
        (ignore (XProc.run p {
           inputs = [("source", [XProc.xmlDoc (Xdm.fromDocument (Xml.parse "<doc><node id='n1' ref='missing'/></doc>"))])],
           options = []
         }); false)
        handle XProc.XProcError {code, ...} => #localName code = "XC0155"
    in
      check "default attribute augmented onto result" (String.isSubstring "ver=\"1.0\"" outXml);
      check "dangling IDREF rejected with XC0155" badRef
    end

  val tests =
    Test.describe "xproc/relaxng"
      [Test.it "xml-rng-valid-and-invalid" testXmlRngValidAndInvalid,
       Test.it "compact-rnc-and-assert-valid" testCompactRncAndAssertValid,
       Test.it "dtd-compat-defaults-and-idref" testDtdCompatDefaultValuesAndIdRef]
end

structure XProcRelaxNgTestsMain = Main (struct val name = "xproc/relaxng" val tests = XProcRelaxNgTests.tests end)
val () = XProcRelaxNgTestsMain.main ()
