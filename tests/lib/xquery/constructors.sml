(* libraries: test/unit xml xdm xpath xsd uri *)
(* Unit tests for XQuery 3.1 direct and computed XML constructors,
   boundary-space, copy-namespaces, distinct node identity, constructor
   errors, and validate strict/lax/type over lib/xsd
   (docs/plans/lib/xml-part2.md, M8). *)
structure XQueryConstructorsTests =
struct
  val check = Expect.that

  fun evalXmlCfg (cfg, docOpt, src) =
    let
      val q = XQuery.compile cfg src
      val dc =
        case docOpt of
          NONE => XPath.defaultDynamic
        | SOME n => XPath.withContextItem (Xdm.Node n) XPath.defaultDynamic
      val res = XQuery.evaluate dc q
    in
      XdmSerialize.serializeString (XdmSerialize.withOmitXmlDecl true XdmSerialize.default) (#value res)
    end

  fun evalStrCfg (cfg, docOpt, src) =
    let
      val q = XQuery.compile cfg src
      val dc =
        case docOpt of
          NONE => XPath.defaultDynamic
        | SOME n => XPath.withContextItem (Xdm.Node n) XPath.defaultDynamic
      val res = XQuery.evaluate dc q
    in
      XdmSerialize.serializeString (XdmSerialize.withMethod XdmSerialize.Text XdmSerialize.default) (#value res)
    end

  fun expectError (label, cfg, src, expectedCode) =
    let
      val got =
        (ignore (XQuery.evaluate XPath.defaultDynamic (XQuery.compile cfg src)); NONE)
        handle XQuery.XQueryError {code, ...} => SOME (#localName code)
    in
      check (label ^ " (expected " ^ expectedCode ^ ", got " ^ Option.getOpt (got, "OK") ^ ")",
        got = SOME expectedCode)
    end

  fun testDirectConstructors () =
    let
      val qBasic =
        "let $id := 42, $v := 'ok' return <item id=\"k-{$id}\" note=\"{{{$v}}}\"><!-- note --><![CDATA[<raw>&]]><?pi data?><sub/></item>"
      val qNs =
        "<p:root xmlns:p=\"urn:p\" xmlns=\"urn:def\" p:a=\"1\"><child>{namespace-uri(<x/>)}</child></p:root>"
      val qBoundaryStrip =
        "declare boundary-space strip; count((<a>   <b/>   </a>)/node())"
      val qBoundaryPreserve =
        "declare boundary-space preserve; count((<a>   <b/>   </a>)/node())"
      val qBoundaryCharRef =
        "declare boundary-space strip; string-length(string(<a>&#32;</a>))"
      val qDistinctIdentity =
        "let $f := function() { <a/> } return not($f() is $f()) and not(<a/> is <a/>)"
    in
      check ("direct element with enclosed attr, escaped braces, comment, CDATA, PI",
        evalXmlCfg (XQuery.defaultConfig, NONE, qBasic) =
          "<item id=\"k-42\" note=\"{ok}\"><!-- note -->&lt;raw&gt;&amp;<?pi data?><sub/></item>");
      check ("direct element namespace declarations affect enclosed expressions",
        evalStrCfg (XQuery.defaultConfig, NONE, "string((" ^ qNs ^ ")/*[1])") = "urn:def");
      check ("boundary-space strip removes whitespace-only boundary text",
        evalStrCfg (XQuery.defaultConfig, NONE, qBoundaryStrip) = "1");
      check ("boundary-space preserve keeps whitespace-only boundary text",
        evalStrCfg (XQuery.defaultConfig, NONE, qBoundaryPreserve) = "3");
      check ("character reference &#32; is never stripped as boundary space",
        evalStrCfg (XQuery.defaultConfig, NONE, qBoundaryCharRef) = "1");
      check ("each evaluation constructs fresh distinct node identity",
        evalStrCfg (XQuery.defaultConfig, NONE, qDistinctIdentity) = "true")
    end

  fun testCopyNamespaces () =
    let
      val doc = Xdm.fromDocument (Xml.parse "<outer xmlns:a=\"urn:a\"><inner/></outer>")
      val qPreserveInherit =
        "declare copy-namespaces preserve, inherit; " ^
        "let $x := <wrap xmlns:b=\"urn:b\">{/outer/inner}</wrap> " ^
        "return string-join(sort(in-scope-prefixes($x/inner)), ',')"
      val qNoPreserveNoInherit =
        "declare copy-namespaces no-preserve, no-inherit; " ^
        "let $x := <wrap xmlns:b=\"urn:b\">{/outer/inner}</wrap> " ^
        "return string-join(sort(in-scope-prefixes($x/inner)), ',')"
      val qNoPreserveInherit =
        "declare copy-namespaces no-preserve, inherit; " ^
        "let $x := <wrap xmlns:b=\"urn:b\">{/outer/inner}</wrap> " ^
        "return string-join(sort(in-scope-prefixes($x/inner)), ',')"
      val qPreserveNoInherit =
        "declare copy-namespaces preserve, no-inherit; " ^
        "let $x := <wrap xmlns:b=\"urn:b\">{/outer/inner}</wrap> " ^
        "return string-join(sort(in-scope-prefixes($x/inner)), ',')"
    in
      check ("copy-namespaces preserve, inherit keeps both a and b",
        evalStrCfg (XQuery.defaultConfig, SOME doc, qPreserveInherit) = "a,b,xml");
      check ("copy-namespaces no-preserve, no-inherit keeps only xml",
        evalStrCfg (XQuery.defaultConfig, SOME doc, qNoPreserveNoInherit) = "xml");
      check ("copy-namespaces no-preserve, inherit keeps b and xml",
        evalStrCfg (XQuery.defaultConfig, SOME doc, qNoPreserveInherit) = "b,xml");
      check ("copy-namespaces preserve, no-inherit keeps a and xml",
        evalStrCfg (XQuery.defaultConfig, SOME doc, qPreserveNoInherit) = "a,xml")
    end

  fun testComputedConstructorsAndErrors () =
    let
      val qAllComp =
        "document { " ^
        "  element { 'box' } { " ^
        "    attribute id { 1, 2 }, " ^
        "    namespace p { 'urn:p' }, " ^
        "    comment { 'hi' }, " ^
        "    processing-instruction target { '  val' }, " ^
        "    text { 'a', 'b' }, " ^
        "    element p:sub { 3, 4 } " ^
        "  } " ^
        "}"
    in
      check ("all 7 computed constructors work together",
        evalXmlCfg (XQuery.defaultConfig, NONE, "declare namespace p = 'urn:p'; " ^ qAllComp) =
          "<box xmlns:p=\"urn:p\" id=\"1 2\"><!--hi--><?target val?>a b<p:sub>3 4</p:sub></box>");
      check ("computed text of empty sequence returns empty sequence",
        evalStrCfg (XQuery.defaultConfig, NONE, "count(text { () })") = "0");
      expectError ("attribute after content raises XQTY0024", XQuery.defaultConfig,
        "element a { 'text', attribute k { '1' } }", "XQTY0024");
      expectError ("duplicate attribute raises XQDY0025", XQuery.defaultConfig,
        "element a { attribute k { '1' }, attribute k { '2' } }", "XQDY0025");
      expectError ("xmlns attribute raises XQDY0044", XQuery.defaultConfig,
        "attribute xmlns { 'urn:x' }", "XQDY0044");
      expectError ("PI target xml raises XQDY0064", XQuery.defaultConfig,
        "processing-instruction xml { 'x' }", "XQDY0064");
      expectError ("PI data ?> raises XQDY0026", XQuery.defaultConfig,
        "processing-instruction p { 'a?>b' }", "XQDY0026");
      expectError ("comment with -- raises XQDY0072", XQuery.defaultConfig,
        "comment { 'a--b' }", "XQDY0072");
      expectError ("mismatched direct end tag raises XQST0118", XQuery.defaultConfig,
        "<a></b>", "XQST0118")
    end

  fun testValidateWithXsd () =
    let
      val xsdDoc = Xml.parse
        ("<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
         "  <xs:simpleType name=\"posEven\">" ^
         "    <xs:restriction base=\"xs:integer\">" ^
         "      <xs:minInclusive value=\"2\"/>" ^
         "      <xs:assertion test=\"$value mod 2 eq 0\"/>" ^
         "    </xs:restriction>" ^
         "  </xs:simpleType>" ^
         "  <xs:element name=\"order\">" ^
         "    <xs:complexType>" ^
         "      <xs:sequence>" ^
         "        <xs:element name=\"qty\" type=\"posEven\"/>" ^
         "      </xs:sequence>" ^
         "    </xs:complexType>" ^
         "  </xs:element>" ^
         "</xs:schema>")
      val schema = Xsd.compileDocument Xsd.defaultConfig xsdDoc
      val cfg = XQuery.withSchema schema XQuery.defaultConfig
    in
      check ("validate strict succeeds and attaches PSVI typed value",
        evalStrCfg (cfg, NONE, "let $v := validate strict { <order><qty>4</qty></order> } return ($v/qty + 6)") = "10");
      check ("validate lax accepts undeclared element",
        evalStrCfg (cfg, NONE, "local-name(validate lax { <unknown>hi</unknown> })") = "unknown");
      check ("validate type validates against named simpleType",
        evalStrCfg (cfg, NONE, "string(validate type posEven { <n>8</n> })") = "8");
      expectError ("validate strict rejects assertion violation with XQDY0027", cfg,
        "validate strict { <order><qty>3</qty></order> }", "XQDY0027");
      expectError ("validate without schema raises XQST0009", XQuery.defaultConfig,
        "validate strict { <order/> }", "XQST0009")
    end

  fun testConstructorHardeningAndFixup () =
    let
      val dcSmallDepth =
        XPath.withLimits {maxSteps = SOME 100000, maxCallDepth = SOME 12, maxRegexSteps = SOME 10000} XPath.defaultDynamic
      val recElemCode =
        (ignore (XQuery.evaluate dcSmallDepth
          (XQuery.compile XQuery.defaultConfig
            "declare function local:nest($n) { <a>{local:nest($n + 1)}</a> }; local:nest(0)")); NONE)
        handle XQuery.XQueryError {code, ...} => SOME (#localName code)
      val c0Char = str (chr 1)
    in
      check ("doubled quotes in direct attribute unescape properly",
        evalStrCfg (XQuery.defaultConfig, NONE, "string((<a x=\"a\"\"b\"/>)/@x)") = "a\"b");
      expectError ("literal < in direct attribute raises XPST0003", XQuery.defaultConfig,
        "<a x=\"a<b\"/>", "XPST0003");
      check ("comment containing '}' inside direct attr expr does not break xmlns prescan",
        evalXmlCfg (XQuery.defaultConfig, NONE, "<p:a x=\"{(: } :) 1}\" xmlns:p=\"urn:p\"/>") =
          "<p:a xmlns:p=\"urn:p\" x=\"1\"/>");
      check ("boundary-space strip preserves whitespace adjacent to CDATA",
        evalStrCfg (XQuery.defaultConfig, NONE, "declare boundary-space strip; string(<a>  <![CDATA[x]]>  </a>)") = "  x  ");
      expectError ("forbidden XML 1.0 C0 control char rejected in direct element text", XQuery.defaultConfig,
        "<a>" ^ c0Char ^ "</a>", "XPST0003");
      expectError ("computed element with xmlns URI raises XQDY0096", XQuery.defaultConfig,
        "element { QName('http://www.w3.org/2000/xmlns/', 'x') } {}", "XQDY0096");
      expectError ("computed element with xml prefix mismatch raises XQDY0096", XQuery.defaultConfig,
        "element { QName('urn:not-xml', 'xml:x') } {}", "XQDY0096");
      expectError ("computed attribute with xmlns URI raises XQDY0044", XQuery.defaultConfig,
        "attribute { QName('http://www.w3.org/2000/xmlns/', 'a') } { 'v' }", "XQDY0044");
      expectError ("computed namespace with xmlns URI raises XQDY0101", XQuery.defaultConfig,
        "namespace p { 'http://www.w3.org/2000/xmlns/' }", "XQDY0101");
      expectError ("conflicting computed namespaces on element raise XQDY0102", XQuery.defaultConfig,
        "element a { namespace p { 'urn:a' }, namespace p { 'urn:b' } }", "XQDY0102");
      check ("namespace fixup synthesizes prefix for unprefixed namespaced attribute",
        evalXmlCfg (XQuery.defaultConfig, NONE,
          "element a { attribute { QName('urn:b', 'k') } { 'v' } }") =
          "<a xmlns:ns0=\"urn:b\" ns0:k=\"v\"/>");
      check ("recursive element constructor bounded by maxCallDepth (FOER0000)",
        recElemCode = SOME "FOER0000")
    end

  val tests =
    Test.describe "xquery/constructors"
      [Test.it "direct-constructors-and-boundary-space" testDirectConstructors,
       Test.it "copy-namespaces" testCopyNamespaces,
       Test.it "computed-constructors-and-errors" testComputedConstructorsAndErrors,
       Test.it "validate-with-xsd" testValidateWithXsd,
       Test.it "constructor-hardening-and-fixup" testConstructorHardeningAndFixup]
end

structure XQueryConstructorsTestsMain = Main (struct val name = "xquery/constructors" val tests = XQueryConstructorsTests.tests end)
val () = XQueryConstructorsTestsMain.main ()
