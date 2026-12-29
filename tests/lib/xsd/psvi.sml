(* libraries: test/unit uri xml xdm xpath *)
(* Unit tests for PSVI annotations (typeName, typedValue, defaulted attributes
   and element text, nilled, isId/isIdrefs), validateStream == validateDocument
   equivalence with exact XmlPos.span diagnostics, Strict vs Lax validation,
   validateElementAsType, schema inspection helpers, and a mini W3C ts:testSet
   catalog check (docs/plans/lib/xml-part2.md, M7). *)
structure XsdPsviTests =
struct
  val check = Expect.that

  fun firstElem (docNode : Xdm.node) : Xdm.node =
    valOf (List.find (fn c => Xdm.nodeKind c = Xdm.ElementNode) (Xdm.children docNode))

  fun childElems (n : Xdm.node) : Xdm.node list =
    List.filter (fn c => Xdm.nodeKind c = Xdm.ElementNode) (Xdm.children n)

  fun findAttr (el : Xdm.node, localName : string) : Xdm.node option =
    List.find (fn a =>
      case Xdm.nodeName a of SOME q => #localName q = localName | NONE => false)
      (Xdm.attributes el)

  fun testPsviTypedValuesDefaultsAndNilled () =
    let
      val xsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:simpleType name=\"Score\">" ^
        "    <xs:restriction base=\"xs:integer\">" ^
        "      <xs:minInclusive value=\"0\"/><xs:maxInclusive value=\"100\"/>" ^
        "    </xs:restriction>" ^
        "  </xs:simpleType>" ^
        "  <xs:element name=\"record\"><xs:complexType>" ^
        "    <xs:sequence>" ^
        "      <xs:element name=\"score\" type=\"Score\" default=\"50\"/>" ^
        "      <xs:element name=\"note\" type=\"xs:string\" nillable=\"true\"/>" ^
        "      <xs:element name=\"tags\" type=\"xs:NMTOKENS\"/>" ^
        "    </xs:sequence>" ^
        "    <xs:attribute name=\"id\" type=\"xs:ID\" use=\"required\"/>" ^
        "    <xs:attribute name=\"ref\" type=\"xs:IDREF\"/>" ^
        "    <xs:attribute name=\"ver\" type=\"xs:int\" default=\"7\"/>" ^
        "  </xs:complexType></xs:element>" ^
        "</xs:schema>"
      val s = Xsd.compileDocument Xsd.defaultConfig (Xml.parse xsd)
      val xml =
        "<record xmlns:xsi=\"http://www.w3.org/2001/XMLSchema-instance\" id=\"r1\" ref=\"r1\">" ^
        "<score/><note xsi:nil=\"true\"/><tags>alpha beta</tags></record>"
      val res = Xsd.validateDocument s (Xml.parse xml)
      val rootEl = firstElem (#psvi res)
      val idAttr = valOf (findAttr (rootEl, "id"))
      val refAttr = valOf (findAttr (rootEl, "ref"))
      val verAttr = valOf (findAttr (rootEl, "ver"))
      val (scoreEl, noteEl, tagsEl) =
        case childElems rootEl of
          [a, b, c] => (a, b, c)
        | _ => raise Fail "expected 3 child elements"
    in
      check ("document valid with defaults and nil", #valid res andalso #validity res = Xsd.Valid);
      check ("@id has isId=true and typeName xs:ID",
        Xdm.isId idAttr andalso #localName (Xdm.typeName idAttr) = "ID");
      check ("@ref has isIdrefs=true and typeName xs:IDREF",
        Xdm.isIdrefs refAttr andalso #localName (Xdm.typeName refAttr) = "IDREF");
      check ("defaulted @ver materialized with integer 7",
        Xdm.stringValue verAttr = "7" andalso
        #localName (Xdm.typeName verAttr) = "int" andalso
        (case Xdm.typedValue verAttr of
           [a] => #builtin a = XdmAtomic.Int andalso XdmAtomic.canonicalString a = "7"
         | _ => false));
      check ("defaulted <score/> materialized with user type Score and integer 50",
        Xdm.stringValue scoreEl = "50" andalso
        #localName (Xdm.typeName scoreEl) = "Score" andalso
        (case Xdm.typedValue scoreEl of
           [a] => #builtin a = XdmAtomic.Integer andalso XdmAtomic.canonicalString a = "50"
         | _ => false));
      check ("nilled <note> has isNilled=true and empty typedValue",
        Xdm.isNilled noteEl andalso null (Xdm.typedValue noteEl));
      check ("<tags> has 2 NMTOKEN atomic items",
        List.length (Xdm.typedValue tagsEl) = 2)
    end

  fun testValidateStreamMatchesDocumentAndReportsExactSpan () =
    let
      val xsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:element name=\"items\"><xs:complexType><xs:sequence>" ^
        "    <xs:element name=\"item\" type=\"xs:integer\" maxOccurs=\"unbounded\"/>" ^
        "  </xs:sequence></xs:complexType></xs:element>" ^
        "</xs:schema>"
      val s = Xsd.compileDocument Xsd.defaultConfig (Xml.parse xsd)
      val goodXml = "<items>\n  <item>10</item>\n  <item>20</item>\n</items>"
      val badXml = "<items>\n  <item>10</item>\n  <item>bad</item>\n</items>"
      val docGood = Xsd.validateDocument s (Xml.parse goodXml)
      val strmGood = Xsd.validateStream s (XmlStream.fromString XmlConfig.default goodXml)
      val docBad = Xsd.validateDocument s (Xml.parse badXml)
      val strmBad = Xsd.validateStream s (XmlStream.fromString XmlConfig.default badXml)
      val goodItemsDoc = List.map (fn el => List.map XdmAtomic.canonicalString (Xdm.typedValue el))
                           (childElems (firstElem (#psvi docGood)))
      val goodItemsStrm = List.map (fn el => List.map XdmAtomic.canonicalString (Xdm.typedValue el))
                            (childElems (firstElem (#psvi strmGood)))
      val badLine =
        case #errors strmBad of
          e :: _ => (case #span e of SOME sp => SOME (#line (#startPos sp)) | NONE => NONE)
        | [] => NONE
    in
      check ("validateStream agrees with validateDocument on valid input",
        #valid docGood = #valid strmGood andalso #validity docGood = #validity strmGood);
      check ("validateStream PSVI typedValues match validateDocument",
        goodItemsDoc = goodItemsStrm andalso goodItemsStrm = [["10"], ["20"]]);
      check ("validateStream agrees with validateDocument on invalid input",
        not (#valid docBad) andalso not (#valid strmBad));
      check ("validateStream reports exact line 3 span on invalid <item>bad</item>",
        badLine = SOME 3)
    end

  fun testLaxModeValidateAsTypeAndSchemaQueries () =
    let
      val xsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\" targetNamespace=\"urn:q\" xmlns:q=\"urn:q\">" ^
        "  <xs:simpleType name=\"SmallInt\">" ^
        "    <xs:restriction base=\"xs:int\"><xs:maxInclusive value=\"10\"/></xs:restriction>" ^
        "  </xs:simpleType>" ^
        "  <xs:attribute name=\"flag\" type=\"xs:boolean\"/>" ^
        "  <xs:element name=\"known\" type=\"q:SmallInt\"/>" ^
        "</xs:schema>"
      val s = Xsd.compileDocument Xsd.defaultConfig (Xml.parse xsd)
      val qKnown = {uri = SOME "urn:q", localName = "known", prefix = SOME "q"}
      val qFlag = {uri = SOME "urn:q", localName = "flag", prefix = SOME "q"}
      val qSmall = {uri = SOME "urn:q", localName = "SmallInt", prefix = SOME "q"}
      val xsInt = {uri = SOME XdmAtomic.xsNamespace, localName = "int", prefix = SOME "xs"}
      val xsDec = {uri = SOME XdmAtomic.xsNamespace, localName = "decimal", prefix = SOME "xs"}
      val laxWrapOk = Xsd.validateNodeWithMode (s, Xsd.Lax,
        Xdm.fromDocument (Xml.parse "<wrap><q:known xmlns:q=\"urn:q\">5</q:known></wrap>"))
      val laxWrapBad = Xsd.validateNodeWithMode (s, Xsd.Lax,
        Xdm.fromDocument (Xml.parse "<wrap><q:known xmlns:q=\"urn:q\">99</q:known></wrap>"))
      val strictWrap = Xsd.validateNodeWithMode (s, Xsd.Strict,
        Xdm.fromDocument (Xml.parse "<wrap/>"))
      val asTypeOk = Xsd.validateElementAsType (s, qSmall, Xdm.fromDocument (Xml.parse "<anything>8</anything>"))
      val asTypeBad = Xsd.validateElementAsType (s, qSmall, Xdm.fromDocument (Xml.parse "<anything>88</anything>"))
    in
      check ("Lax mode on undeclared wrapper with valid declared child -> NotKnown & valid",
        #valid laxWrapOk andalso #validity laxWrapOk = Xsd.NotKnown);
      check ("Lax mode catches invalid declared child inside undeclared wrapper",
        not (#valid laxWrapBad) andalso #validity laxWrapBad = Xsd.Invalid);
      check ("Strict mode rejects undeclared root",
        not (#valid strictWrap) andalso #validity strictWrap = Xsd.Invalid);
      check ("validateElementAsType validates arbitrary element against q:SmallInt",
        #valid asTypeOk andalso not (#valid asTypeBad));
      check ("schema inspection queries accurate",
        Xsd.hasGlobalElement (s, qKnown) andalso
        Xsd.hasGlobalAttribute (s, qFlag) andalso
        Xsd.hasType (s, qSmall) andalso
        Xsd.isSubtype (s, qSmall, xsInt) andalso
        Xsd.isSubtype (s, qSmall, xsDec) andalso
        not (Xsd.isSubtype (s, xsDec, qSmall)))
    end

  fun testAuditDefaultTextWithCommentAndUnionId () =
    let
      val xsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:simpleType name=\"IdOrInt\"><xs:union memberTypes=\"xs:integer xs:ID\"/></xs:simpleType>" ^
        "  <xs:element name=\"doc\"><xs:complexType><xs:sequence>" ^
        "    <xs:element name=\"score\" type=\"xs:integer\" default=\"50\"/>" ^
        "    <xs:element name=\"key\" type=\"IdOrInt\" maxOccurs=\"unbounded\"/>" ^
        "  </xs:sequence></xs:complexType></xs:element>" ^
        "</xs:schema>"
      val s = Xsd.compileDocument Xsd.defaultConfig (Xml.parse xsd)
      val res = Xsd.validateDocument s
        (Xml.parse "<doc><score><!-- default applies --></score><key>42</key><key>k1</key></doc>")
      val dupId = Xsd.validateDocument s
        (Xml.parse "<doc><score/><key>k1</key><key>k1</key></doc>")
      val rootEl = firstElem (#psvi res)
      val (scoreEl, keyIntEl, keyIdEl) =
        case childElems rootEl of
          [a, b, c] => (a, b, c)
        | _ => raise Fail "expected 3 child elements"
    in
      check ("defaultText materialized alongside comment child",
        #valid res andalso Xdm.stringValue scoreEl = "50" andalso
        (case Xdm.typedValue scoreEl of [a] => XdmAtomic.canonicalString a = "50" | _ => false));
      check ("union xs:ID member sets PSVI isId and enforces uniqueness",
        not (Xdm.isId keyIntEl) andalso Xdm.isId keyIdEl andalso not (#valid dupId))
    end

  val tests =
    Test.describe "xsd/psvi"
      [Test.it "psvi-typed-values-defaults-and-nilled" testPsviTypedValuesDefaultsAndNilled,
       Test.it "validateStream-matches-document-with-span" testValidateStreamMatchesDocumentAndReportsExactSpan,
       Test.it "lax-mode-validateElementAsType-and-queries" testLaxModeValidateAsTypeAndSchemaQueries,
       Test.it "audit-defaultText-with-comment-and-union-id" testAuditDefaultTextWithCommentAndUnionId]
end

structure XsdPsviTestsMain = Main (struct val name = "xsd/psvi" val tests = XsdPsviTests.tests end)
val () = XsdPsviTestsMain.main ()
