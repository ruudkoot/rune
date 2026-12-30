(* libraries: test/unit uri xml xdm xpath *)
(* Unit and differential tests for XSD 1.1 schema composition (include,
   chameleon targetNamespace, import, circular import termination, redefine,
   override), complex types, derivation, substitution groups, xsi:type/xsi:nil,
   defaultAttributes, vc:minVersion, and XSD 1.0 vs 1.1 mode
   (docs/plans/lib/xml-part2.md, M7). *)
structure XsdStructuresTests =
struct
  val check = Expect.that

  fun parseWithBase (base : string, src : string) : Xml.document =
    Xml.parseWith (XmlConfig.withBaseUri (SOME base) XmlConfig.default) src

  fun makeMapResolver (entries : (string * string) list) : Uri.t -> Xml.document option =
    fn u =>
      let val key = Uri.toString u
      in
        case List.find (fn (k, _) => k = key) entries of
          SOME (_, src) => SOME (parseWithBase (key, src))
        | NONE => NONE
      end

  fun expectSchemaError (label : string, thunk : unit -> 'a) =
    let
      val raised =
        (ignore (thunk ()); false)
        handle Xsd.SchemaError _ => true
    in
      check (label, raised)
    end

  fun testIncludeAndChameleon () =
    let
      val childSrc =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:simpleType name=\"Code\">" ^
        "    <xs:restriction base=\"xs:string\"><xs:pattern value=\"[A-Z]{3}\"/></xs:restriction>" ^
        "  </xs:simpleType>" ^
        "  <xs:complexType name=\"ItemType\">" ^
        "    <xs:sequence><xs:element name=\"code\" type=\"Code\"/></xs:sequence>" ^
        "  </xs:complexType>" ^
        "</xs:schema>"
      val mainSrc =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\" " ^
        "  targetNamespace=\"urn:ex:shop\" xmlns:tns=\"urn:ex:shop\" elementFormDefault=\"qualified\">" ^
        "  <xs:include schemaLocation=\"types.xsd\"/>" ^
        "  <xs:element name=\"item\" type=\"tns:ItemType\"/>" ^
        "</xs:schema>"
      val res = makeMapResolver [("urn:mem:dir/types.xsd", childSrc)]
      val cfg = Xsd.withSchemaResolver res Xsd.defaultConfig
      val schema = Xsd.compileDocument cfg (parseWithBase ("urn:mem:dir/main.xsd", mainSrc))
      val ok = Xsd.validateDocument schema (Xml.parse "<item xmlns=\"urn:ex:shop\"><code xmlns=\"\">ABC</code></item>")
      val bad = Xsd.validateDocument schema (Xml.parse "<item xmlns=\"urn:ex:shop\"><code xmlns=\"\">123</code></item>")
    in
      check ("chameleon include valid", #valid ok);
      check ("chameleon include invalid code rejected", not (#valid bad))
    end

  fun testCircularImport () =
    let
      val aSrc =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\" " ^
        "  targetNamespace=\"urn:a\" xmlns:a=\"urn:a\" xmlns:b=\"urn:b\" elementFormDefault=\"qualified\">" ^
        "  <xs:import namespace=\"urn:b\" schemaLocation=\"b.xsd\"/>" ^
        "  <xs:element name=\"root\"><xs:complexType><xs:sequence>" ^
        "    <xs:element ref=\"b:child\" minOccurs=\"0\"/>" ^
        "  </xs:sequence></xs:complexType></xs:element>" ^
        "</xs:schema>"
      val bSrc =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\" " ^
        "  targetNamespace=\"urn:b\" xmlns:a=\"urn:a\" xmlns:b=\"urn:b\" elementFormDefault=\"qualified\">" ^
        "  <xs:import namespace=\"urn:a\" schemaLocation=\"a.xsd\"/>" ^
        "  <xs:element name=\"child\"><xs:complexType><xs:sequence>" ^
        "    <xs:element ref=\"a:root\" minOccurs=\"0\"/>" ^
        "  </xs:sequence></xs:complexType></xs:element>" ^
        "</xs:schema>"
      val res = makeMapResolver [("http://ex.org/a.xsd", aSrc), ("http://ex.org/b.xsd", bSrc)]
      val cfg = Xsd.withSchemaResolver res Xsd.defaultConfig
      val schema = Xsd.compileDocument cfg (parseWithBase ("http://ex.org/a.xsd", aSrc))
      val ok = Xsd.validateDocument schema
        (Xml.parse "<a:root xmlns:a=\"urn:a\" xmlns:b=\"urn:b\"><b:child><a:root/></b:child></a:root>")
      val bad = Xsd.validateDocument schema
        (Xml.parse "<a:root xmlns:a=\"urn:a\" xmlns:b=\"urn:b\"><b:other/></a:root>")
    in
      check ("circular import terminates and validates recursive tree", #valid ok);
      check ("circular import rejects unknown element", not (#valid bad))
    end

  fun testRedefineAndOverride () =
    let
      val baseSrc =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:simpleType name=\"Rating\">" ^
        "    <xs:restriction base=\"xs:integer\">" ^
        "      <xs:minInclusive value=\"1\"/>" ^
        "      <xs:maxInclusive value=\"10\"/>" ^
        "    </xs:restriction>" ^
        "  </xs:simpleType>" ^
        "  <xs:element name=\"score\" type=\"Rating\"/>" ^
        "</xs:schema>"
      val redefSrc =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:redefine schemaLocation=\"base.xsd\">" ^
        "    <xs:simpleType name=\"Rating\">" ^
        "      <xs:restriction base=\"Rating\">" ^
        "        <xs:maxInclusive value=\"5\"/>" ^
        "      </xs:restriction>" ^
        "    </xs:simpleType>" ^
        "  </xs:redefine>" ^
        "</xs:schema>"
      val overSrc =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:override schemaLocation=\"base.xsd\">" ^
        "    <xs:simpleType name=\"Rating\">" ^
        "      <xs:restriction base=\"xs:string\">" ^
        "        <xs:enumeration value=\"A\"/>" ^
        "        <xs:enumeration value=\"B\"/>" ^
        "      </xs:restriction>" ^
        "    </xs:simpleType>" ^
        "  </xs:override>" ^
        "</xs:schema>"
      val res = makeMapResolver [("http://ex.org/base.xsd", baseSrc)]
      val cfg = Xsd.withSchemaResolver res Xsd.defaultConfig
      val sRedef = Xsd.compileDocument cfg (parseWithBase ("http://ex.org/redef.xsd", redefSrc))
      val sOver = Xsd.compileDocument cfg (parseWithBase ("http://ex.org/over.xsd", overSrc))
      val cfg10 = Xsd.withXsdVersion1_0 true cfg
    in
      check ("redefine accepts 4", #valid (Xsd.validateDocument sRedef (Xml.parse "<score>4</score>")));
      check ("redefine rejects 7", not (#valid (Xsd.validateDocument sRedef (Xml.parse "<score>7</score>"))));
      check ("redefine preserves base minInclusive=1", not (#valid (Xsd.validateDocument sRedef (Xml.parse "<score>0</score>"))));
      check ("override replaces Rating with enum A/B", #valid (Xsd.validateDocument sOver (Xml.parse "<score>A</score>")));
      check ("override rejects old integer 4", not (#valid (Xsd.validateDocument sOver (Xml.parse "<score>4</score>"))));
      expectSchemaError ("override rejected in XSD 1.0 mode", fn () =>
        Xsd.compileDocument cfg10 (parseWithBase ("http://ex.org/over.xsd", overSrc)))
    end

  fun testSubstitutionGroupsAndMultiHead () =
    let
      val xsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:element name=\"fruit\" type=\"xs:string\" abstract=\"true\"/>" ^
        "  <xs:element name=\"snack\" type=\"xs:string\" abstract=\"true\"/>" ^
        "  <xs:element name=\"apple\" type=\"xs:token\" substitutionGroup=\"fruit snack\"/>" ^
        "  <xs:element name=\"banana\" type=\"xs:string\" substitutionGroup=\"fruit\"/>" ^
        "  <xs:element name=\"basket\"><xs:complexType><xs:sequence>" ^
        "    <xs:element ref=\"fruit\"/>" ^
        "    <xs:element ref=\"snack\"/>" ^
        "  </xs:sequence></xs:complexType></xs:element>" ^
        "</xs:schema>"
      val schema = Xsd.compileDocument Xsd.defaultConfig (Xml.parse xsd)
      val ok1 = Xsd.validateDocument schema (Xml.parse "<basket><banana>yellow</banana><apple>red</apple></basket>")
      val ok2 = Xsd.validateDocument schema (Xml.parse "<basket><apple>green</apple><apple>red</apple></basket>")
      val badAbstract = Xsd.validateDocument schema (Xml.parse "<basket><fruit>x</fruit><apple>y</apple></basket>")
      val badWrongHead = Xsd.validateDocument schema (Xml.parse "<basket><apple>x</apple><banana>y</banana></basket>")
      val fruitMems = Xsd.substitutionGroupMembers (schema, {uri = NONE, localName = "fruit", prefix = NONE})
      val snackMems = Xsd.substitutionGroupMembers (schema, {uri = NONE, localName = "snack", prefix = NONE})
    in
      check ("multi-head subst valid 1", #valid ok1);
      check ("multi-head subst valid 2", #valid ok2);
      check ("abstract head rejected in instance", not (#valid badAbstract));
      check ("banana cannot substitute for snack", not (#valid badWrongHead));
      check ("fruit subst group has 2 concrete members", List.length fruitMems = 2);
      check ("snack subst group has 1 concrete member", List.length snackMems = 1);
      expectSchemaError ("multi-head subst rejected in XSD 1.0", fn () =>
        Xsd.compileDocument (Xsd.withXsdVersion1_0 true Xsd.defaultConfig) (Xml.parse xsd))
    end

  fun testDerivationXsiTypeNilBlockFinal () =
    let
      val xsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\" defaultAttributes=\"commonAttrs\">" ^
        "  <xs:attributeGroup name=\"commonAttrs\">" ^
        "    <xs:attribute name=\"ver\" type=\"xs:int\" default=\"1\"/>" ^
        "  </xs:attributeGroup>" ^
        "  <xs:group name=\"pairGroup\">" ^
        "    <xs:sequence><xs:element name=\"x\" type=\"xs:int\"/><xs:element name=\"y\" type=\"xs:int\"/></xs:sequence>" ^
        "  </xs:group>" ^
        "  <xs:complexType name=\"Base\" abstract=\"true\">" ^
        "    <xs:sequence><xs:group ref=\"pairGroup\"/></xs:sequence>" ^
        "  </xs:complexType>" ^
        "  <xs:complexType name=\"Ext\">" ^
        "    <xs:complexContent><xs:extension base=\"Base\">" ^
        "      <xs:sequence><xs:element name=\"z\" type=\"xs:int\"/></xs:sequence>" ^
        "    </xs:extension></xs:complexContent>" ^
        "  </xs:complexType>" ^
        "  <xs:complexType name=\"BlockedBase\" block=\"extension\">" ^
        "    <xs:sequence><xs:element name=\"k\" type=\"xs:string\"/></xs:sequence>" ^
        "  </xs:complexType>" ^
        "  <xs:complexType name=\"BlockedSub\">" ^
        "    <xs:complexContent><xs:extension base=\"BlockedBase\">" ^
        "      <xs:sequence><xs:element name=\"m\" type=\"xs:string\"/></xs:sequence>" ^
        "    </xs:extension></xs:complexContent>" ^
        "  </xs:complexType>" ^
        "  <xs:element name=\"shape\" type=\"Base\" nillable=\"true\"/>" ^
        "  <xs:element name=\"blk\" type=\"BlockedBase\"/>" ^
        "  <xs:element name=\"price\">" ^
        "    <xs:complexType><xs:simpleContent><xs:extension base=\"xs:decimal\">" ^
        "      <xs:attribute name=\"ccy\" type=\"xs:string\" use=\"required\"/>" ^
        "    </xs:extension></xs:simpleContent></xs:complexType>" ^
        "  </xs:element>" ^
        "</xs:schema>"
      val schema = Xsd.compileDocument Xsd.defaultConfig (Xml.parse xsd)
      val okExt = Xsd.validateDocument schema
        (Xml.parse "<shape xmlns:xsi=\"http://www.w3.org/2001/XMLSchema-instance\" xsi:type=\"Ext\"><x>1</x><y>2</y><z>3</z></shape>")
      val badAbstract = Xsd.validateDocument schema (Xml.parse "<shape><x>1</x><y>2</y></shape>")
      val okNil = Xsd.validateDocument schema
        (Xml.parse "<shape xmlns:xsi=\"http://www.w3.org/2001/XMLSchema-instance\" xsi:type=\"Ext\" xsi:nil=\"true\"/>")
      val badNilNonEmpty = Xsd.validateDocument schema
        (Xml.parse "<shape xmlns:xsi=\"http://www.w3.org/2001/XMLSchema-instance\" xsi:type=\"Ext\" xsi:nil=\"true\"><x>1</x></shape>")
      val badBlocked = Xsd.validateDocument schema
        (Xml.parse "<blk xmlns:xsi=\"http://www.w3.org/2001/XMLSchema-instance\" xsi:type=\"BlockedSub\"><k>a</k><m>b</m></blk>")
      val okPrice = Xsd.validateDocument schema (Xml.parse "<price ccy=\"EUR\" ver=\"2\">19.95</price>")
      val badPriceMissingAttr = Xsd.validateDocument schema (Xml.parse "<price>19.95</price>")
      val finalFailXsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:complexType name=\"F\" final=\"extension\"><xs:sequence/></xs:complexType>" ^
        "  <xs:complexType name=\"Sub\"><xs:complexContent><xs:extension base=\"F\"/></xs:complexContent></xs:complexType>" ^
        "</xs:schema>"
    in
      check ("xsi:type concrete extension valid", #valid okExt);
      check ("abstract complexType rejected", not (#valid badAbstract));
      check ("xsi:nil on nillable element valid", #valid okNil);
      check ("xsi:nil with child rejected", not (#valid badNilNonEmpty));
      check ("block=extension rejects xsi:type extension", not (#valid badBlocked));
      check ("simpleContent extension with defaultAttributes valid", #valid okPrice);
      check ("missing required attribute rejected", not (#valid badPriceMissingAttr));
      expectSchemaError ("final=extension rejects derived complexType", fn () =>
        Xsd.compileDocument Xsd.defaultConfig (Xml.parse finalFailXsd))
    end

  fun testVcConditionalInclusion () =
    let
      val xsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\" " ^
        "  xmlns:vc=\"http://www.w3.org/2007/XMLSchema-versioning\">" ^
        "  <xs:element name=\"v\" type=\"xs:string\" vc:maxVersion=\"1.1\"/>" ^
        "  <xs:element name=\"v\" type=\"xs:int\" vc:minVersion=\"1.1\"/>" ^
        "</xs:schema>"
      val schema = Xsd.compileDocument Xsd.defaultConfig (Xml.parse xsd)
    in
      check ("vc:minVersion=1.1 selects xs:int", #valid (Xsd.validateDocument schema (Xml.parse "<v>42</v>")));
      check ("vc:maxVersion=1.1 excluded so non-int fails", not (#valid (Xsd.validateDocument schema (Xml.parse "<v>abc</v>"))))
    end

  fun writeText (path, content) =
    let val outs = TextIO.openOut path
    in TextIO.output (outs, content); TextIO.closeOut outs end

  fun testDifferentialXmllint () =
    if not (OS.FileSys.access ("/usr/bin/xmllint", [OS.FileSys.A_EXEC]) handle OS.SysErr _ => false) then
      check ("xmllint absent (skipped)", true)
    else
      let
        val dir = "/tmp/rune-xsd-diff-struct-" ^ Int.toString (SysWord.toInt (Posix.Process.pidToWord (Posix.ProcEnv.getpid ())))
        val _ = OS.FileSys.mkDir dir handle OS.SysErr _ => ()
        val xsdStr =
          "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
          "  <xs:complexType name=\"Order\">" ^
          "    <xs:sequence>" ^
          "      <xs:element name=\"id\" type=\"xs:positiveInteger\"/>" ^
          "      <xs:element name=\"item\" maxOccurs=\"3\">" ^
          "        <xs:complexType><xs:simpleContent><xs:extension base=\"xs:decimal\">" ^
          "          <xs:attribute name=\"sku\" type=\"xs:token\" use=\"required\"/>" ^
          "        </xs:extension></xs:simpleContent></xs:complexType>" ^
          "      </xs:element>" ^
          "    </xs:sequence>" ^
          "    <xs:attribute name=\"currency\" type=\"xs:string\" fixed=\"USD\"/>" ^
          "  </xs:complexType>" ^
          "  <xs:element name=\"order\" type=\"Order\"/>" ^
          "</xs:schema>"
        val xsdPath = dir ^ "/order.xsd"
        val () = writeText (xsdPath, xsdStr)
        val schema = Xsd.compileDocument Xsd.defaultConfig (Xml.parse xsdStr)
        val cases = [
          ("valid1", "<order currency=\"USD\"><id>1</id><item sku=\"A1\">10.50</item></order>"),
          ("valid2", "<order><id>99</id><item sku=\"A\">1</item><item sku=\"B\">2</item><item sku=\"C\">3</item></order>"),
          ("bad_zero_id", "<order><id>0</id><item sku=\"A\">1.0</item></order>"),
          ("bad_too_many", "<order><id>1</id><item sku=\"A\">1</item><item sku=\"B\">2</item><item sku=\"C\">3</item><item sku=\"D\">4</item></order>"),
          ("bad_fixed_attr", "<order currency=\"EUR\"><id>1</id><item sku=\"A\">1.0</item></order>"),
          ("bad_missing_sku", "<order><id>1</id><item>1.0</item></order>"),
          ("bad_decimal", "<order><id>1</id><item sku=\"A\">notnum</item></order>")
        ]
        fun runOne (nm, xmlStr) =
          let
            val xmlPath = dir ^ "/" ^ nm ^ ".xml"
            val () = writeText (xmlPath, xmlStr)
            val st = OS.Process.system ("/usr/bin/xmllint --noout --schema " ^ xsdPath ^ " " ^ xmlPath ^ " >/dev/null 2>&1")
            val xmllintOk = OS.Process.isSuccess st
            val runeOk = #valid (Xsd.validateDocument schema (Xml.parse xmlStr))
          in
            check ("xmllint agrees on " ^ nm, xmllintOk = runeOk)
          end
        val () = List.app runOne cases
        val _ = OS.Process.system ("rm -rf " ^ dir)
      in
        ()
      end

  fun testB54LargeAttrGroupsAndExtensions () =
    let
      val nAttrs = 300
      val groupAttrs = String.concat (List.tabulate (nAttrs, fn i =>
        "<xs:attribute name=\"a" ^ Int.toString i ^ "\" type=\"xs:int\"/>"))
      val extAttrs = String.concat (List.tabulate (nAttrs, fn i =>
        "<xs:attribute name=\"b" ^ Int.toString i ^ "\" type=\"xs:string\"/>"))
      val xsdStr =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:attributeGroup name=\"G\">" ^ groupAttrs ^ "</xs:attributeGroup>" ^
        "  <xs:complexType name=\"Base\"><xs:sequence/><xs:attributeGroup ref=\"G\"/></xs:complexType>" ^
        "  <xs:complexType name=\"Ext\"><xs:complexContent><xs:extension base=\"Base\">" ^
        "    <xs:sequence/>" ^ extAttrs ^ "<xs:attribute name=\"a0\" type=\"xs:int\" use=\"required\"/>" ^
        "  </xs:extension></xs:complexContent></xs:complexType>" ^
        "  <xs:element name=\"r\" type=\"Ext\"/>" ^
        "</xs:schema>"
      val schema = Xsd.compileDocument Xsd.defaultConfig (Xml.parse xsdStr)
      val ok = Xsd.validateDocument schema (Xml.parse "<r a0=\"1\" a299=\"2\" b299=\"hi\"/>")
      val missingReq = Xsd.validateDocument schema (Xml.parse "<r a299=\"2\"/>")
    in
      check ("B54 large attributeGroup + extension compiles and validates", #valid ok);
      check ("B54 overridden attribute use=required enforced", not (#valid missingReq))
    end

  fun testAuditHardeningStructures () =
    let
      (* 1. Self & mutual <xs:override> cycles terminate cleanly without stack overflow *)
      val selfOvSrc =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:override schemaLocation=\"self.xsd\">" ^
        "    <xs:simpleType name=\"T\"><xs:restriction base=\"xs:string\"/></xs:simpleType>" ^
        "  </xs:override>" ^
        "  <xs:simpleType name=\"T\"><xs:restriction base=\"xs:int\"/></xs:simpleType>" ^
        "  <xs:element name=\"r\" type=\"T\"/>" ^
        "</xs:schema>"
      val selfRes = makeMapResolver [("http://ex.org/self.xsd", selfOvSrc)]
      val sSelf = Xsd.compileDocument (Xsd.withSchemaResolver selfRes Xsd.defaultConfig)
                    (parseWithBase ("http://ex.org/self.xsd", selfOvSrc))

      val mutA =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:override schemaLocation=\"b.xsd\">" ^
        "    <xs:simpleType name=\"B\"><xs:restriction base=\"xs:string\"/></xs:simpleType>" ^
        "  </xs:override>" ^
        "  <xs:simpleType name=\"A\"><xs:restriction base=\"xs:int\"/></xs:simpleType>" ^
        "  <xs:element name=\"r\" type=\"B\"/>" ^
        "</xs:schema>"
      val mutB =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:override schemaLocation=\"a.xsd\">" ^
        "    <xs:simpleType name=\"A\"><xs:restriction base=\"xs:string\"/></xs:simpleType>" ^
        "  </xs:override>" ^
        "  <xs:simpleType name=\"B\"><xs:restriction base=\"xs:int\"/></xs:simpleType>" ^
        "</xs:schema>"
      val mutRes = makeMapResolver [("http://ex.org/a.xsd", mutA), ("http://ex.org/b.xsd", mutB)]
      val sMut = Xsd.compileDocument (Xsd.withSchemaResolver mutRes Xsd.defaultConfig)
                   (parseWithBase ("http://ex.org/a.xsd", mutA))

      (* 2. Chained override precedence: outer override A beats inner override B *)
      val chainC =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:simpleType name=\"T\"><xs:restriction base=\"xs:int\"/></xs:simpleType>" ^
        "  <xs:element name=\"v\" type=\"T\"/>" ^
        "</xs:schema>"
      val chainB =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:override schemaLocation=\"c.xsd\">" ^
        "    <xs:simpleType name=\"T\"><xs:restriction base=\"xs:string\"><xs:enumeration value=\"B\"/></xs:restriction></xs:simpleType>" ^
        "  </xs:override>" ^
        "</xs:schema>"
      val chainA =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:override schemaLocation=\"b.xsd\">" ^
        "    <xs:simpleType name=\"T\"><xs:restriction base=\"xs:string\"><xs:enumeration value=\"A\"/></xs:restriction></xs:simpleType>" ^
        "  </xs:override>" ^
        "</xs:schema>"
      val chainRes = makeMapResolver [
        ("http://ex.org/a.xsd", chainA),
        ("http://ex.org/b.xsd", chainB),
        ("http://ex.org/c.xsd", chainC)
      ]
      val sChain = Xsd.compileDocument (Xsd.withSchemaResolver chainRes Xsd.defaultConfig)
                     (parseWithBase ("http://ex.org/a.xsd", chainA))

      (* 3. Unbounded include chain DoS bounded by include depth cap *)
      val chainIdx = ref 0
      val infResolver : Uri.t -> Xml.document option = fn u =>
        let
          val k = !chainIdx + 1
          val () = chainIdx := k
          val nextName = "s" ^ Int.toString k ^ ".xsd"
          val src =
            "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
            "  <xs:include schemaLocation=\"" ^ nextName ^ "\"/>" ^
            "</xs:schema>"
        in
          SOME (parseWithBase (Uri.toString u, src))
        end
      val infRoot =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:include schemaLocation=\"s0.xsd\"/>" ^
        "</xs:schema>"

      (* 4. Duplicate simpleType / complexType name rejected *)
      val dupTypeXsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:simpleType name=\"T\"><xs:restriction base=\"xs:int\"/></xs:simpleType>" ^
        "  <xs:complexType name=\"T\"><xs:sequence/></xs:complexType>" ^
        "</xs:schema>"

      (* 5. Redefine complexType containing <xs:element ref="SameName"/> preserves element ref *)
      val rdBase =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:element name=\"Item\" type=\"xs:string\"/>" ^
        "  <xs:complexType name=\"Item\"><xs:sequence>" ^
        "    <xs:element name=\"a\" type=\"xs:int\"/>" ^
        "  </xs:sequence></xs:complexType>" ^
        "  <xs:element name=\"box\" type=\"Item\"/>" ^
        "</xs:schema>"
      val rdMain =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:redefine schemaLocation=\"base.xsd\">" ^
        "    <xs:complexType name=\"Item\"><xs:complexContent><xs:extension base=\"Item\">" ^
        "      <xs:sequence><xs:element ref=\"Item\" minOccurs=\"0\"/></xs:sequence>" ^
        "    </xs:extension></xs:complexContent></xs:complexType>" ^
        "  </xs:redefine>" ^
        "</xs:schema>"
      val rdRes = makeMapResolver [("http://ex.org/base.xsd", rdBase)]
      val sRd = Xsd.compileDocument (Xsd.withSchemaResolver rdRes Xsd.defaultConfig)
                  (parseWithBase ("http://ex.org/main.xsd", rdMain))

      (* 6. xsi:type on union types & complexType NOT subtype of anySimpleType *)
      val unionXsiXsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:simpleType name=\"IntOrStr\"><xs:union memberTypes=\"xs:int xs:string\"/></xs:simpleType>" ^
        "  <xs:complexType name=\"CT\"><xs:sequence/></xs:complexType>" ^
        "  <xs:element name=\"u\" type=\"IntOrStr\"/>" ^
        "  <xs:element name=\"s\" type=\"xs:anySimpleType\"/>" ^
        "</xs:schema>"
      val sUnionXsi = Xsd.compileDocument Xsd.defaultConfig (Xml.parse unionXsiXsd)
      val xsIntQ = {uri = SOME XdmAtomic.xsNamespace, localName = "int", prefix = SOME "xs"}
      val xsAnySimpleQ = {uri = SOME XdmAtomic.xsNamespace, localName = "anySimpleType", prefix = SOME "xs"}
      val ctQ = {uri = NONE, localName = "CT", prefix = NONE}
      val unionQ = {uri = NONE, localName = "IntOrStr", prefix = NONE}

      (* 7. ComplexType restriction adding anyAttribute / prohibiting required attr / mixed mismatch *)
      val addAnyAttrXsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:complexType name=\"B\"><xs:sequence/></xs:complexType>" ^
        "  <xs:complexType name=\"R\"><xs:complexContent><xs:restriction base=\"B\">" ^
        "    <xs:sequence/><xs:anyAttribute/>" ^
        "  </xs:restriction></xs:complexContent></xs:complexType>" ^
        "</xs:schema>"
      val prohibReqXsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:complexType name=\"B\"><xs:sequence/><xs:attribute name=\"a\" use=\"required\"/></xs:complexType>" ^
        "  <xs:complexType name=\"R\"><xs:complexContent><xs:restriction base=\"B\">" ^
        "    <xs:sequence/><xs:attribute name=\"a\" use=\"prohibited\"/>" ^
        "  </xs:restriction></xs:complexContent></xs:complexType>" ^
        "</xs:schema>"
      val mixedMismatchXsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:complexType name=\"B\"><xs:sequence><xs:element name=\"a\"/></xs:sequence></xs:complexType>" ^
        "  <xs:complexType name=\"E\" mixed=\"true\"><xs:complexContent><xs:extension base=\"B\">" ^
        "    <xs:sequence><xs:element name=\"b\"/></xs:sequence>" ^
        "  </xs:extension></xs:complexContent></xs:complexType>" ^
        "</xs:schema>"
      val fixedElemOnlyXsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:element name=\"e\" fixed=\"abc\"><xs:complexType>" ^
        "    <xs:sequence><xs:element name=\"a\"/></xs:sequence>" ^
        "  </xs:complexType></xs:element>" ^
        "</xs:schema>"
      val attrRefFixedConflictXsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:attribute name=\"g\" type=\"xs:string\" fixed=\"X\"/>" ^
        "  <xs:complexType name=\"C\"><xs:attribute ref=\"g\" fixed=\"Y\"/></xs:complexType>" ^
        "</xs:schema>"

      (* 8. Instance checks: xs:error+xsi:nil, mixed+fixed+child, unknown xsi:attr,
            xsi:schemaLocation parity, schema-scoped QName fixed attribute *)
      val instXsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\" xmlns:s=\"urn:qns\">" ^
        "  <xs:element name=\"n\" type=\"xs:anyType\" nillable=\"true\"/>" ^
        "  <xs:element name=\"m\" fixed=\"hello\"><xs:complexType mixed=\"true\">" ^
        "    <xs:sequence><xs:element name=\"a\" minOccurs=\"0\"/></xs:sequence>" ^
        "  </xs:complexType></xs:element>" ^
        "  <xs:element name=\"q\"><xs:complexType>" ^
        "    <xs:attribute name=\"ref\" type=\"xs:QName\" fixed=\"s:item\"/>" ^
        "  </xs:complexType></xs:element>" ^
        "  <xs:element name=\"plain\" type=\"xs:string\"/>" ^
        "</xs:schema>"
      val sInst = Xsd.compileDocument Xsd.defaultConfig (Xml.parse instXsd)
    in
      check ("self-override cycle compiles and terminates",
        #valid (Xsd.validateDocument sSelf (Xml.parse "<r>42</r>")));
      check ("mutual-override cycle compiles and terminates",
        #valid (Xsd.validateDocument sMut (Xml.parse "<r>hello</r>")));
      check ("chained override outer A wins over inner B",
        #valid (Xsd.validateDocument sChain (Xml.parse "<v>A</v>")) andalso
        not (#valid (Xsd.validateDocument sChain (Xml.parse "<v>B</v>"))));
      expectSchemaError ("unbounded include chain stopped by depth limit", fn () =>
        Xsd.compileDocument (Xsd.withSchemaResolver infResolver Xsd.defaultConfig)
          (parseWithBase ("http://ex.org/root.xsd", infRoot)));
      expectSchemaError ("duplicate simpleType/complexType name rejected", fn () =>
        Xsd.compileDocument Xsd.defaultConfig (Xml.parse dupTypeXsd));
      check ("redefine complexType preserves <xs:element ref> with same name",
        #valid (Xsd.validateDocument sRd (Xml.parse "<box><a>1</a><Item>hi</Item></box>")));
      check ("isSubtype: xs:int is subtype of union IntOrStr",
        Xsd.isSubtype (sUnionXsi, xsIntQ, unionQ));
      check ("isSubtype: complexType CT is NOT subtype of xs:anySimpleType",
        not (Xsd.isSubtype (sUnionXsi, ctQ, xsAnySimpleQ)));
      check ("xsi:type=xs:int accepted on union element",
        #valid (Xsd.validateDocument sUnionXsi
          (Xml.parse "<u xmlns:xsi=\"http://www.w3.org/2001/XMLSchema-instance\" xmlns:xs=\"http://www.w3.org/2001/XMLSchema\" xsi:type=\"xs:int\">42</u>")));
      check ("xsi:type=xs:decimal rejected on union(int,string)",
        not (#valid (Xsd.validateDocument sUnionXsi
          (Xml.parse "<u xmlns:xsi=\"http://www.w3.org/2001/XMLSchema-instance\" xmlns:xs=\"http://www.w3.org/2001/XMLSchema\" xsi:type=\"xs:decimal\">1.5</u>"))));
      check ("xsi:type=CT rejected on xs:anySimpleType element",
        not (#valid (Xsd.validateDocument sUnionXsi
          (Xml.parse "<s xmlns:xsi=\"http://www.w3.org/2001/XMLSchema-instance\" xsi:type=\"CT\"/>"))));
      expectSchemaError ("restriction adding anyAttribute rejected", fn () =>
        Xsd.compileDocument Xsd.defaultConfig (Xml.parse addAnyAttrXsd));
      expectSchemaError ("restriction prohibiting required attr rejected", fn () =>
        Xsd.compileDocument Xsd.defaultConfig (Xml.parse prohibReqXsd));
      expectSchemaError ("extension with mismatched mixed rejected", fn () =>
        Xsd.compileDocument Xsd.defaultConfig (Xml.parse mixedMismatchXsd));
      expectSchemaError ("fixed on element-only complexType rejected", fn () =>
        Xsd.compileDocument Xsd.defaultConfig (Xml.parse fixedElemOnlyXsd));
      expectSchemaError ("attribute ref conflicting fixed rejected", fn () =>
        Xsd.compileDocument Xsd.defaultConfig (Xml.parse attrRefFixedConflictXsd));
      check ("xs:error rejected even when xsi:nil=true",
        not (#valid (Xsd.validateDocument sInst
          (Xml.parse "<n xmlns:xsi=\"http://www.w3.org/2001/XMLSchema-instance\" xmlns:xs=\"http://www.w3.org/2001/XMLSchema\" xsi:type=\"xs:error\" xsi:nil=\"true\"/>"))));
      check ("mixed+fixed accepts matching text and empty, rejects child element",
        #valid (Xsd.validateDocument sInst (Xml.parse "<m>hello</m>")) andalso
        #valid (Xsd.validateDocument sInst (Xml.parse "<m/>")) andalso
        not (#valid (Xsd.validateDocument sInst (Xml.parse "<m><a/></m>"))) andalso
        not (#valid (Xsd.validateDocument sInst (Xml.parse "<m>hel<a/>lo</m>"))));
      check ("unknown xsi:bogus attribute rejected on simple element",
        not (#valid (Xsd.validateDocument sInst
          (Xml.parse "<plain xmlns:xsi=\"http://www.w3.org/2001/XMLSchema-instance\" xsi:bogus=\"1\">hi</plain>"))));
      check ("xsi:schemaLocation odd token count rejected, even accepted",
        not (#valid (Xsd.validateDocument sInst
          (Xml.parse "<plain xmlns:xsi=\"http://www.w3.org/2001/XMLSchema-instance\" xsi:schemaLocation=\"urn:a\">hi</plain>"))) andalso
        #valid (Xsd.validateDocument sInst
          (Xml.parse "<plain xmlns:xsi=\"http://www.w3.org/2001/XMLSchema-instance\" xsi:schemaLocation=\"urn:a a.xsd\">hi</plain>")));
      check ("schema-scoped QName fixed attr matches different instance prefix for same URI",
        #valid (Xsd.validateDocument sInst (Xml.parse "<q xmlns:i=\"urn:qns\" ref=\"i:item\"/>")) andalso
        not (#valid (Xsd.validateDocument sInst (Xml.parse "<q xmlns:i=\"urn:other\" ref=\"i:item\"/>"))))
    end

  val tests =
    Test.describe "xsd/structures"
      [Test.it "include-and-chameleon" testIncludeAndChameleon,
       Test.it "circular-import" testCircularImport,
       Test.it "redefine-and-override" testRedefineAndOverride,
       Test.it "substitution-groups-multi-head" testSubstitutionGroupsAndMultiHead,
       Test.it "derivation-xsi-type-nil-block-final" testDerivationXsiTypeNilBlockFinal,
       Test.it "vc-conditional-inclusion" testVcConditionalInclusion,
       Test.it "differential-xmllint" testDifferentialXmllint,
       Test.it "b54-large-attr-groups-extensions" testB54LargeAttrGroupsAndExtensions,
       Test.it "audit-hardening-structures" testAuditHardeningStructures]
end

structure XsdStructuresTestsMain = Main (struct val name = "xsd/structures" val tests = XsdStructuresTests.tests end)
val () = XsdStructuresTestsMain.main ()
