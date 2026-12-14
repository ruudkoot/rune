(* libraries: test/unit xml xdm xpath xsd uri *)
(* Unit tests for Schema-Aware XSLT 3.0 over lib/xsd: withSchema,
   <xsl:import-schema> (inline and external), default-validation,
   validation="strict|lax|preserve|strip", type="QName" with PSVI,
   schema-aware patterns (element/attribute typed tests, schema-element,
   substitution groups), and XTSE1505/XTTE1510/1512/1515/1540 errors
   (docs/plans/lib/xml-part2.md, M11). *)

structure XsltSchemaAwareTests =
struct
  val check = Expect.that

  val orderSchemaStr =
    "<xs:schema xmlns:xs='http://www.w3.org/2001/XMLSchema'" ^
    "  targetNamespace='urn:ord' xmlns:ord='urn:ord' elementFormDefault='qualified'>" ^
    "  <xs:simpleType name='PosInt'>" ^
    "    <xs:restriction base='xs:integer'><xs:minInclusive value='1'/></xs:restriction>" ^
    "  </xs:simpleType>" ^
    "  <xs:complexType name='VehicleType'>" ^
    "    <xs:attribute name='wheels' type='xs:integer' use='required'/>" ^
    "  </xs:complexType>" ^
    "  <xs:complexType name='ElectricCarType'>" ^
    "    <xs:complexContent>" ^
    "      <xs:extension base='ord:VehicleType'>" ^
    "        <xs:attribute name='kwh' type='xs:integer' use='required'/>" ^
    "      </xs:extension>" ^
    "    </xs:complexContent>" ^
    "  </xs:complexType>" ^
    "  <xs:element name='vehicle' type='ord:VehicleType' abstract='true'/>" ^
    "  <xs:element name='car' type='ord:VehicleType' substitutionGroup='ord:vehicle'/>" ^
    "  <xs:element name='ev' type='ord:ElectricCarType' substitutionGroup='ord:vehicle'/>" ^
    "  <xs:element name='qty' type='ord:PosInt'/>" ^
    "  <xs:element name='order'>" ^
    "    <xs:complexType>" ^
    "      <xs:sequence>" ^
    "        <xs:element ref='ord:qty'/>" ^
    "        <xs:element ref='ord:vehicle' minOccurs='0' maxOccurs='unbounded'/>" ^
    "      </xs:sequence>" ^
    "    </xs:complexType>" ^
    "  </xs:element>" ^
    "</xs:schema>"

  fun expectCode (label : string, codeExpected : string, thunk : unit -> 'a) : unit =
    let
      val got =
        (ignore (thunk ()); NONE)
        handle Xslt.XsltError {code, ...} => SOME (#localName code)
    in
      check (label ^ " (" ^ codeExpected ^ ")", got = SOME codeExpected)
    end

  fun testWithSchemaAndSubstitutionGroupPatterns () =
    let
      val schema = Xsd.compileDocument Xsd.defaultConfig (Xml.parse orderSchemaStr)
      val ccfg = Xslt.withSchema schema Xslt.defaultCompile

      val xsl =
        "<xsl:stylesheet version='3.0'" ^
        "  xmlns:xsl='http://www.w3.org/1999/XSL/Transform'" ^
        "  xmlns:xs='http://www.w3.org/2001/XMLSchema'" ^
        "  xmlns:ord='urn:ord'>" ^
        "  <xsl:output method='text'/>" ^
        "  <xsl:template match='/'>" ^
        "    <xsl:text>SA=</xsl:text><xsl:value-of select=\"system-property('xsl:is-schema-aware')\"/>" ^
        "    <xsl:text>;</xsl:text><xsl:apply-templates select='ord:order/*'/>" ^
        "  </xsl:template>" ^
        "  <xsl:template match='element(ord:qty, ord:PosInt)'>" ^
        "    <xsl:text>QTY=</xsl:text><xsl:value-of select='. * 2'/><xsl:text>;</xsl:text>" ^
        "  </xsl:template>" ^
        "  <xsl:template match='element(*, ord:ElectricCarType)' priority='2'>" ^
        "    <xsl:text>EV(w=</xsl:text><xsl:value-of select='@wheels'/><xsl:text>,kwh=</xsl:text><xsl:value-of select='@kwh'/><xsl:text>);</xsl:text>" ^
        "  </xsl:template>" ^
        "  <xsl:template match='schema-element(ord:vehicle)' priority='1'>" ^
        "    <xsl:text>VEH(</xsl:text><xsl:value-of select='local-name()'/><xsl:text>,w=</xsl:text><xsl:value-of select='@wheels'/><xsl:text>);</xsl:text>" ^
        "  </xsl:template>" ^
        "</xsl:stylesheet>"

      val instanceXml =
        "<ord:order xmlns:ord='urn:ord'>" ^
        "  <ord:qty>7</ord:qty>" ^
        "  <ord:car wheels='4'/>" ^
        "  <ord:ev wheels='4' kwh='75'/>" ^
        "</ord:order>"

      val vres = Xsd.validateDocument schema (Xml.parse instanceXml)
      val () = check ("test instance is valid against order schema", #valid vres)
      val ss = Xslt.compileStylesheet ccfg (Xml.parse xsl)
      val out = Xslt.transform Xslt.defaultRun ss (SOME (#psvi vres))
      val s = XdmSerialize.serializeString (#principalFormat out) (#principal out)
    in
      check ("schema-aware patterns match element(ord:qty, ord:PosInt), element(*, ord:ElectricCarType), and schema-element(ord:vehicle)",
        s = "SA=yes;QTY=14;VEH(car,w=4);EV(w=4,kwh=75);")
    end

  fun testInlineAndExternalImportSchemaWithValidation () =
    let
      (* 1. Inline <xsl:import-schema> + strict validation + type= on element & attribute *)
      val inlineXsl =
        "<xsl:stylesheet version='3.0'" ^
        "  xmlns:xsl='http://www.w3.org/1999/XSL/Transform'" ^
        "  xmlns:xs='http://www.w3.org/2001/XMLSchema'" ^
        "  xmlns:ord='urn:ord' exclude-result-prefixes='xs'>" ^
        "  <xsl:import-schema namespace='urn:ord'>" ^ orderSchemaStr ^ "</xsl:import-schema>" ^
        "  <xsl:output method='text'/>" ^
        "  <xsl:template match='/'>" ^
        "    <xsl:variable name='built'>" ^
        "      <ord:order xsl:validation='strict'>" ^
        "        <ord:qty>12</ord:qty>" ^
        "        <ord:car wheels='4'/>" ^
        "      </ord:order>" ^
        "    </xsl:variable>" ^
        "    <xsl:variable name='typedEl'>" ^
        "      <xsl:element name='num' type='ord:PosInt'>99</xsl:element>" ^
        "    </xsl:variable>" ^
        "    <xsl:variable name='typedAttr'>" ^
        "      <wrap><xsl:attribute name='n' type='ord:PosInt'>5</xsl:attribute></wrap>" ^
        "    </xsl:variable>" ^
        "    <xsl:apply-templates select='$built/ord:order/ord:qty' mode='chk'/>" ^
        "    <xsl:apply-templates select='$typedEl/num' mode='chk'/>" ^
        "    <xsl:apply-templates select='$typedAttr/wrap/@n' mode='chk'/>" ^
        "  </xsl:template>" ^
        "  <xsl:template match='element(*, ord:PosInt)' mode='chk'>" ^
        "    <xsl:text>E:</xsl:text><xsl:value-of select='local-name()'/><xsl:text>=</xsl:text><xsl:value-of select='.'/><xsl:text>;</xsl:text>" ^
        "  </xsl:template>" ^
        "  <xsl:template match='attribute(*, ord:PosInt)' mode='chk'>" ^
        "    <xsl:text>A:</xsl:text><xsl:value-of select='local-name()'/><xsl:text>=</xsl:text><xsl:value-of select='.'/><xsl:text>;</xsl:text>" ^
        "  </xsl:template>" ^
        "</xsl:stylesheet>"
      val ss1 = Xslt.compileStylesheet Xslt.defaultCompile (Xml.parse inlineXsl)
      val r1 = Xslt.transform Xslt.defaultRun ss1 (SOME (Xdm.fromDocument (Xml.parse "<r/>")))
      val out1 = XdmSerialize.serializeString (#principalFormat r1) (#principal r1)

      (* 2. External <xsl:import-schema schema-location="urn:schemas:ord.xsd"> via importResolver *)
      fun resolver u =
        if Uri.toString u = "urn:schemas:ord.xsd" then SOME (Xml.parse orderSchemaStr)
        else NONE
      val extXsl =
        "<xsl:stylesheet version='3.0'" ^
        "  xmlns:xsl='http://www.w3.org/1999/XSL/Transform'" ^
        "  xmlns:ord='urn:ord' default-validation='strict'>" ^
        "  <xsl:import-schema namespace='urn:ord' schema-location='urn:schemas:ord.xsd'/>" ^
        "  <xsl:output method='xml' omit-xml-declaration='yes'/>" ^
        "  <xsl:template match='/'><ord:qty>42</ord:qty></xsl:template>" ^
        "</xsl:stylesheet>"
      val ss2 = Xslt.compileStylesheet (Xslt.withImportResolver resolver Xslt.defaultCompile) (Xml.parse extXsl)
      val r2 = Xslt.transform Xslt.defaultRun ss2 (SOME (Xdm.fromDocument (Xml.parse "<r/>")))
      val out2 = XdmSerialize.serializeString (#principalFormat r2) (#principal r2)
    in
      check ("inline import-schema attaches PSVI matching element(*, ord:PosInt) and attribute(*, ord:PosInt)",
        out1 = "E:qty=12;E:num=99;A:n=5;");
      check ("external import-schema + default-validation='strict' succeeds on valid output",
        String.isSubstring "<ord:qty" out2 andalso String.isSubstring ">42</ord:qty>" out2)
    end

  fun testValidationErrorCodes () =
    let
      val schema = Xsd.compileDocument Xsd.defaultConfig (Xml.parse orderSchemaStr)
      val ccfg = Xslt.withSchema schema Xslt.defaultCompile
      val doc = Xdm.fromDocument (Xml.parse "<r/>")

      (* XTSE1505: both validation and type on same element *)
      val () = expectCode ("validation + type together raises XTSE1505", "XTSE1505", fn () =>
        Xslt.compileStylesheet ccfg (Xml.parse
          "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform' xmlns:ord='urn:ord'><xsl:template match='/'><xsl:element name='ord:qty' validation='strict' type='ord:PosInt'>1</xsl:element></xsl:template></xsl:stylesheet>"))

      (* XTTE1510: strict validation fails on invalid element content (0 violates minInclusive 1) *)
      val ssInvalidStrict = Xslt.compileStylesheet ccfg (Xml.parse
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform' xmlns:ord='urn:ord'><xsl:template match='/'><ord:qty xsl:validation='strict'>0</ord:qty></xsl:template></xsl:stylesheet>")
      val () = expectCode ("strict validation invalid content raises XTTE1510", "XTTE1510", fn () =>
        Xslt.transform Xslt.defaultRun ssInvalidStrict (SOME doc))

      (* XTTE1512: strict validation on undeclared element *)
      val ssUndeclStrict = Xslt.compileStylesheet ccfg (Xml.parse
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'><xsl:template match='/'><unknown xsl:validation='strict'>1</unknown></xsl:template></xsl:stylesheet>")
      val () = expectCode ("strict validation undeclared element raises XTTE1512", "XTTE1512", fn () =>
        Xslt.transform Xslt.defaultRun ssUndeclStrict (SOME doc))

      (* XTTE1515: lax validation succeeds on undeclared element, fails on declared-but-invalid element *)
      val ssLaxUndecl = Xslt.compileStylesheet ccfg (Xml.parse
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'><xsl:output method='xml' omit-xml-declaration='yes'/><xsl:template match='/'><unknown xsl:validation='lax'>ok</unknown></xsl:template></xsl:stylesheet>")
      val laxOk = Xslt.transform Xslt.defaultRun ssLaxUndecl (SOME doc)
      val () = check ("lax validation allows undeclared element",
        XdmSerialize.serializeString (#principalFormat laxOk) (#principal laxOk) = "<unknown>ok</unknown>")

      val ssLaxInvalid = Xslt.compileStylesheet ccfg (Xml.parse
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform' xmlns:ord='urn:ord'><xsl:template match='/'><ord:qty xsl:validation='lax'>-5</ord:qty></xsl:template></xsl:stylesheet>")
      val () = expectCode ("lax validation invalid declared element raises XTTE1515", "XTTE1515", fn () =>
        Xslt.transform Xslt.defaultRun ssLaxInvalid (SOME doc))

      (* XTTE1540: type= validation failure on element and attribute *)
      val ssBadTypeEl = Xslt.compileStylesheet ccfg (Xml.parse
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform' xmlns:ord='urn:ord'><xsl:template match='/'><xsl:element name='x' type='ord:PosInt'>0</xsl:element></xsl:template></xsl:stylesheet>")
      val () = expectCode ("type='ord:PosInt' element failure raises XTTE1540", "XTTE1540", fn () =>
        Xslt.transform Xslt.defaultRun ssBadTypeEl (SOME doc))

      val ssBadTypeAttr = Xslt.compileStylesheet ccfg (Xml.parse
        "<xsl:stylesheet version='3.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform' xmlns:ord='urn:ord'><xsl:template match='/'><x><xsl:attribute name='k' type='ord:PosInt'>abc</xsl:attribute></x></xsl:template></xsl:stylesheet>")
      val () = expectCode ("type='ord:PosInt' attribute failure raises XTTE1540", "XTTE1540", fn () =>
        Xslt.transform Xslt.defaultRun ssBadTypeAttr (SOME doc))
    in
      ()
    end

  val tests =
    Test.describe "xslt/schema_aware"
      [Test.it "with-schema-and-substitution-group-patterns" testWithSchemaAndSubstitutionGroupPatterns,
       Test.it "inline-and-external-import-schema-validation" testInlineAndExternalImportSchemaWithValidation,
       Test.it "validation-error-codes" testValidationErrorCodes]
end

structure XsltSchemaAwareTestsMain = Main (struct val name = "xslt/schema_aware" val tests = XsltSchemaAwareTests.tests end)
val () = XsltSchemaAwareTestsMain.main ()
