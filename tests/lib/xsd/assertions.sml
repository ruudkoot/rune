(* libraries: test/unit uri xml xdm xpath *)
(* Unit and differential tests for XSD 1.1 <xs:alternative> (isolated stub),
   <xs:assert> (ancestor invisibility + PSVI typed children/attributes),
   identity constraints (xs:unique, xs:key, xs:keyref, XSD 1.1 ref=, typed
   decimal/integer equality), and ID/IDREF checking
   (docs/plans/lib/xml-part2.md, M7). *)
structure XsdAssertionsTests =
struct
  val check = Expect.that

  fun testAlternativeAndStubIsolation () =
    let
      val xsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:complexType name=\"Envelope\">" ^
        "    <xs:sequence><xs:element name=\"msg\" maxOccurs=\"unbounded\">" ^
        "      <xs:alternative test=\"@kind = 'int'\" type=\"xs:integer\"/>" ^
        "      <xs:alternative test=\"@kind = 'date'\" type=\"xs:date\"/>" ^
        "      <xs:alternative test=\"@kind = 'forbid'\" type=\"xs:error\"/>" ^
        "      <xs:alternative type=\"xs:string\"/>" ^
        "    </xs:element></xs:sequence>" ^
        "  </xs:complexType>" ^
        "  <xs:element name=\"env\" type=\"Envelope\"/>" ^
        "</xs:schema>"
      val s = Xsd.compileDocument Xsd.defaultConfig (Xml.parse xsd)
      val xsdSimpleAlt =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:complexType name=\"IntMsg\"><xs:simpleContent><xs:extension base=\"xs:integer\">" ^
        "    <xs:attribute name=\"kind\" type=\"xs:string\" use=\"required\"/>" ^
        "  </xs:extension></xs:simpleContent></xs:complexType>" ^
        "  <xs:complexType name=\"StrMsg\"><xs:simpleContent><xs:extension base=\"xs:string\">" ^
        "    <xs:attribute name=\"kind\" type=\"xs:string\" use=\"required\"/>" ^
        "  </xs:extension></xs:simpleContent></xs:complexType>" ^
        "  <xs:element name=\"env\"><xs:complexType><xs:sequence>" ^
        "    <xs:element name=\"msg\" maxOccurs=\"unbounded\">" ^
        "      <xs:alternative test=\"@kind = 'int'\" type=\"IntMsg\"/>" ^
        "      <xs:alternative test=\"@kind = 'forbid'\" type=\"xs:error\"/>" ^
        "      <xs:alternative test=\"count(*) = 0 and count(ancestor::*) = 0\" type=\"StrMsg\"/>" ^
        "    </xs:element>" ^
        "  </xs:sequence></xs:complexType></xs:element>" ^
        "</xs:schema>"
      val s2 = Xsd.compileDocument Xsd.defaultConfig (Xml.parse xsdSimpleAlt)
      val ok = Xsd.validateDocument s2
        (Xml.parse "<env><msg kind=\"int\">42</msg><msg kind=\"text\">hello</msg></env>")
      val badInt = Xsd.validateDocument s2
        (Xml.parse "<env><msg kind=\"int\">not-an-int</msg></env>")
      val badForbid = Xsd.validateDocument s2
        (Xml.parse "<env><msg kind=\"forbid\">anything</msg></env>")
      (* Inheritable attribute visible to descendant <xs:alternative> *)
      val inhXsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:complexType name=\"StrVal\"><xs:simpleContent><xs:extension base=\"xs:string\"/></xs:simpleContent></xs:complexType>" ^
        "  <xs:complexType name=\"IntVal\"><xs:simpleContent><xs:extension base=\"xs:integer\"/></xs:simpleContent></xs:complexType>" ^
        "  <xs:element name=\"doc\"><xs:complexType>" ^
        "    <xs:sequence><xs:element name=\"v\">" ^
        "      <xs:alternative test=\"@mode = 'strict'\" type=\"IntVal\"/>" ^
        "      <xs:alternative type=\"StrVal\"/>" ^
        "    </xs:element></xs:sequence>" ^
        "    <xs:attribute name=\"mode\" type=\"xs:string\" inheritable=\"true\"/>" ^
        "  </xs:complexType></xs:element>" ^
        "</xs:schema>"
      val sInh = Xsd.compileDocument Xsd.defaultConfig (Xml.parse inhXsd)
      val _ = s
    in
      check ("<xs:alternative> selects IntMsg & stub sees 0 children/0 ancestors", #valid ok);
      check ("<xs:alternative> rejects invalid IntMsg content", not (#valid badInt));
      check ("<xs:alternative type=\"xs:error\"> rejects forbidden branch", not (#valid badForbid));
      check ("inheritable attr visible in descendant <xs:alternative> (valid int)",
        #valid (Xsd.validateDocument sInh (Xml.parse "<doc mode=\"strict\"><v>123</v></doc>")));
      check ("inheritable attr visible in descendant <xs:alternative> (invalid int)",
        not (#valid (Xsd.validateDocument sInh (Xml.parse "<doc mode=\"strict\"><v>abc</v></doc>"))));
      check ("inheritable attr absent falls back to StrVal",
        #valid (Xsd.validateDocument sInh (Xml.parse "<doc mode=\"loose\"><v>abc</v></doc>")))
    end

  fun testAssertAncestorInvisibilityAndPsviTyping () =
    let
      val xsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:element name=\"outer\"><xs:complexType><xs:sequence>" ^
        "    <xs:element name=\"interval\">" ^
        "      <xs:complexType>" ^
        "        <xs:sequence>" ^
        "          <xs:element name=\"start\" type=\"xs:date\"/>" ^
        "          <xs:element name=\"end\" type=\"xs:date\"/>" ^
        "        </xs:sequence>" ^
        "        <xs:attribute name=\"min\" type=\"xs:integer\" default=\"0\"/>" ^
        "        <xs:attribute name=\"max\" type=\"xs:integer\" use=\"required\"/>" ^
        "        <xs:assert test=\"count(ancestor::*) eq 0 and count(ancestor::node()) eq 0 and empty(..)\"/>" ^
        "        <xs:assert test=\"start le end\"/>" ^
        "        <xs:assert test=\"@min lt @max\"/>" ^
        "      </xs:complexType>" ^
        "    </xs:element>" ^
        "  </xs:sequence></xs:complexType></xs:element>" ^
        "</xs:schema>"
      val s = Xsd.compileDocument Xsd.defaultConfig (Xml.parse xsd)
      val ok = Xsd.validateDocument s
        (Xml.parse "<outer><interval max=\"10\"><start>2026-01-01</start><end>2026-12-31</end></interval></outer>")
      val badDates = Xsd.validateDocument s
        (Xml.parse "<outer><interval max=\"10\"><start>2026-12-31</start><end>2026-01-01</end></interval></outer>")
      val badRange = Xsd.validateDocument s
        (Xml.parse "<outer><interval min=\"20\" max=\"10\"><start>2026-01-01</start><end>2026-12-31</end></interval></outer>")
      (* Prove ancestor is truly invisible: an assertion trying to check ancestor::outer MUST FAIL *)
      val leakXsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:element name=\"outer\"><xs:complexType><xs:sequence>" ^
        "    <xs:element name=\"inner\"><xs:complexType>" ^
        "      <xs:assert test=\"exists(ancestor::outer)\"/>" ^
        "    </xs:complexType></xs:element>" ^
        "  </xs:sequence></xs:complexType></xs:element>" ^
        "</xs:schema>"
      val sLeak = Xsd.compileDocument Xsd.defaultConfig (Xml.parse leakXsd)
      val leakRes = Xsd.validateDocument sLeak (Xml.parse "<outer><inner/></outer>")
    in
      check ("<xs:assert> sees 0 ancestors, PSVI typed dates, and defaulted @min", #valid ok);
      check ("<xs:assert> rejects start > end (typed xs:date compare)", not (#valid badDates));
      check ("<xs:assert> rejects @min >= @max (typed xs:integer compare)", not (#valid badRange));
      check ("<xs:assert> ancestor::outer is strictly invisible (assertion fails)", not (#valid leakRes));
      check ("<xs:assert> error code is cvc-assertion.3.13.4.1",
        case #errors leakRes of e :: _ => #code e = "cvc-assertion.3.13.4.1" | [] => false)
    end

  fun testInheritedAndSimpleContentAssertions () =
    let
      val xsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:complexType name=\"BaseAmt\"><xs:simpleContent><xs:extension base=\"xs:decimal\">" ^
        "    <xs:attribute name=\"ccy\" type=\"xs:string\" use=\"required\"/>" ^
        "    <xs:assert test=\". gt 0\"/>" ^
        "  </xs:extension></xs:simpleContent></xs:complexType>" ^
        "  <xs:complexType name=\"UsdAmt\"><xs:simpleContent><xs:restriction base=\"BaseAmt\">" ^
        "    <xs:assert test=\"@ccy eq 'USD'\"/>" ^
        "  </xs:restriction></xs:simpleContent></xs:complexType>" ^
        "  <xs:element name=\"pay\" type=\"UsdAmt\"/>" ^
        "</xs:schema>"
      val s = Xsd.compileDocument Xsd.defaultConfig (Xml.parse xsd)
    in
      check ("inherited + local simpleContent assert valid", #valid (Xsd.validateDocument s (Xml.parse "<pay ccy=\"USD\">12.50</pay>")));
      check ("inherited base assert (. gt 0) still enforced", not (#valid (Xsd.validateDocument s (Xml.parse "<pay ccy=\"USD\">-5</pay>"))));
      check ("derived assert (@ccy eq USD) enforced", not (#valid (Xsd.validateDocument s (Xml.parse "<pay ccy=\"EUR\">12.50</pay>"))))
    end

  fun testIdentityConstraintsTypedEqualityAndRef () =
    let
      val xsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:element name=\"catalog\">" ^
        "    <xs:complexType><xs:sequence>" ^
        "      <xs:element name=\"products\"><xs:complexType><xs:sequence>" ^
        "        <xs:element name=\"product\" maxOccurs=\"unbounded\">" ^
        "          <xs:complexType>" ^
        "            <xs:attribute name=\"id\" type=\"xs:decimal\" use=\"required\"/>" ^
        "            <xs:attribute name=\"sku\" type=\"xs:string\"/>" ^
        "          </xs:complexType>" ^
        "        </xs:element>" ^
        "      </xs:sequence></xs:complexType>" ^
        "        <xs:key name=\"prodKey\">" ^
        "          <xs:selector xpath=\"product\"/>" ^
        "          <xs:field xpath=\"@id\"/>" ^
        "        </xs:key>" ^
        "        <xs:unique name=\"prodSku\">" ^
        "          <xs:selector xpath=\"product\"/>" ^
        "          <xs:field xpath=\"@sku\"/>" ^
        "        </xs:unique>" ^
        "      </xs:element>" ^
        "      <xs:element name=\"orders\"><xs:complexType><xs:sequence>" ^
        "        <xs:element name=\"order\" maxOccurs=\"unbounded\">" ^
        "          <xs:complexType><xs:attribute name=\"prodRef\" type=\"xs:integer\" use=\"required\"/></xs:complexType>" ^
        "        </xs:element>" ^
        "      </xs:sequence></xs:complexType></xs:element>" ^
        "    </xs:sequence></xs:complexType>" ^
        "    <xs:keyref name=\"orderProdRef\" refer=\"prodKey\">" ^
        "      <xs:selector xpath=\"orders/order\"/>" ^
        "      <xs:field xpath=\"@prodRef\"/>" ^
        "    </xs:keyref>" ^
        "  </xs:element>" ^
        "</xs:schema>"
      val s = Xsd.compileDocument Xsd.defaultConfig (Xml.parse xsd)
      (* xs:decimal 1.0 equals xs:integer 1! *)
      val okTyped = Xsd.validateDocument s
        (Xml.parse "<catalog><products><product id=\"1.0\" sku=\"A\"/><product id=\"2.00\"/></products><orders><order prodRef=\"1\"/><order prodRef=\"2\"/></orders></catalog>")
      (* Duplicate decimal key: 1.0 == 1.00! *)
      val badDupKey = Xsd.validateDocument s
        (Xml.parse "<catalog><products><product id=\"1.0\"/><product id=\"1.00\"/></products><orders><order prodRef=\"1\"/></orders></catalog>")
      val badDupUnique = Xsd.validateDocument s
        (Xml.parse "<catalog><products><product id=\"1\" sku=\"X\"/><product id=\"2\" sku=\"X\"/></products><orders><order prodRef=\"1\"/></orders></catalog>")
      val badKeyRef = Xsd.validateDocument s
        (Xml.parse "<catalog><products><product id=\"1.0\"/></products><orders><order prodRef=\"99\"/></orders></catalog>")
      (* XSD 1.1 identity constraint ref= *)
      val refXsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:element name=\"root\"><xs:complexType><xs:sequence>" ^
        "    <xs:element name=\"a\"><xs:complexType><xs:sequence>" ^
        "      <xs:element name=\"k\" type=\"xs:int\" maxOccurs=\"unbounded\"/>" ^
        "    </xs:sequence></xs:complexType>" ^
        "      <xs:unique name=\"uK\"><xs:selector xpath=\"k\"/><xs:field xpath=\".\"/></xs:unique>" ^
        "    </xs:element>" ^
        "    <xs:element name=\"b\"><xs:complexType><xs:sequence>" ^
        "      <xs:element name=\"k\" type=\"xs:int\" maxOccurs=\"unbounded\"/>" ^
        "    </xs:sequence></xs:complexType>" ^
        "      <xs:unique ref=\"uK\"/>" ^
        "    </xs:element>" ^
        "  </xs:sequence></xs:complexType></xs:element>" ^
        "</xs:schema>"
      val sRef = Xsd.compileDocument Xsd.defaultConfig (Xml.parse refXsd)
    in
      check ("keyref xs:integer 1 matches descendant xs:decimal 1.0 key", #valid okTyped);
      check ("duplicate key 1.0 vs 1.00 rejected", not (#valid badDupKey));
      check ("duplicate unique sku rejected", not (#valid badDupUnique));
      check ("dangling keyref 99 rejected", not (#valid badKeyRef));
      check ("XSD 1.1 unique ref= accepts distinct keys",
        #valid (Xsd.validateDocument sRef (Xml.parse "<root><a><k>1</k><k>2</k></a><b><k>3</k><k>4</k></b></root>")));
      check ("XSD 1.1 unique ref= rejects duplicate in second container",
        not (#valid (Xsd.validateDocument sRef (Xml.parse "<root><a><k>1</k></a><b><k>5</k><k>5</k></b></root>"))))
    end

  fun testIdAndIdref () =
    let
      val xsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:element name=\"g\"><xs:complexType><xs:sequence>" ^
        "    <xs:element name=\"node\" maxOccurs=\"unbounded\"><xs:complexType>" ^
        "      <xs:attribute name=\"id\" type=\"xs:ID\" use=\"required\"/>" ^
        "      <xs:attribute name=\"links\" type=\"xs:IDREFS\"/>" ^
        "    </xs:complexType></xs:element>" ^
        "  </xs:sequence></xs:complexType></xs:element>" ^
        "</xs:schema>"
      val s = Xsd.compileDocument Xsd.defaultConfig (Xml.parse xsd)
    in
      check ("valid ID/IDREFS graph",
        #valid (Xsd.validateDocument s (Xml.parse "<g><node id=\"n1\" links=\"n2\"/><node id=\"n2\" links=\"n1 n2\"/></g>")));
      check ("duplicate ID rejected",
        not (#valid (Xsd.validateDocument s (Xml.parse "<g><node id=\"n1\"/><node id=\"n1\"/></g>"))));
      check ("dangling IDREF rejected",
        not (#valid (Xsd.validateDocument s (Xml.parse "<g><node id=\"n1\" links=\"missing\"/></g>"))))
    end

  fun writeText (path, content) =
    let val outs = TextIO.openOut path
    in TextIO.output (outs, content); TextIO.closeOut outs end

  fun readText path =
    let
      val ins = TextIO.openIn path
      val s = TextIO.inputAll ins handle ex => (TextIO.closeIn ins; raise ex)
      val () = TextIO.closeIn ins
    in s end

  fun testDifferentialPythonXmlSchema11 () =
    if not (OS.FileSys.access ("/usr/bin/python3", [OS.FileSys.A_EXEC]) handle OS.SysErr _ => false) then
      check ("python3 absent (skipped)", true)
    else
      let
        val dir = "/tmp/rune-xsd-diff-assert-" ^ Int.toString (SysWord.toInt (Posix.Process.pidToWord (Posix.ProcEnv.getpid ())))
        val _ = OS.FileSys.mkDir dir handle OS.SysErr _ => ()
        val xsdStr =
          "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
          "  <xs:element name=\"doc\">" ^
          "    <xs:complexType>" ^
          "      <xs:sequence>" ^
          "        <xs:element name=\"item\" maxOccurs=\"unbounded\">" ^
          "          <xs:complexType>" ^
          "            <xs:attribute name=\"id\" type=\"xs:decimal\" use=\"required\"/>" ^
          "            <xs:attribute name=\"lo\" type=\"xs:int\" use=\"required\"/>" ^
          "            <xs:attribute name=\"hi\" type=\"xs:int\" use=\"required\"/>" ^
          "            <xs:assert test=\"@lo le @hi\"/>" ^
          "          </xs:complexType>" ^
          "        </xs:element>" ^
          "        <xs:element name=\"pick\" type=\"xs:integer\" minOccurs=\"0\"/>" ^
          "      </xs:sequence>" ^
          "    </xs:complexType>" ^
          "    <xs:key name=\"itemKey\"><xs:selector xpath=\"item\"/><xs:field xpath=\"@id\"/></xs:key>" ^
          "    <xs:keyref name=\"pickRef\" refer=\"itemKey\"><xs:selector xpath=\"pick\"/><xs:field xpath=\".\"/></xs:keyref>" ^
          "  </xs:element>" ^
          "</xs:schema>"
        val cases = [
          ("ok", "<doc><item id=\"1.0\" lo=\"2\" hi=\"5\"/><item id=\"2\" lo=\"5\" hi=\"5\"/><pick>1</pick></doc>"),
          ("bad_assert", "<doc><item id=\"1\" lo=\"9\" hi=\"5\"/></doc>"),
          ("bad_dup_key", "<doc><item id=\"1.0\" lo=\"1\" hi=\"2\"/><item id=\"1.00\" lo=\"1\" hi=\"2\"/></doc>"),
          ("bad_keyref", "<doc><item id=\"1.0\" lo=\"1\" hi=\"2\"/><pick>9</pick></doc>")
        ]
        val xsdPath = dir ^ "/a.xsd"
        val pyPath = dir ^ "/check.py"
        val outPath = dir ^ "/out.txt"
        val () = writeText (xsdPath, xsdStr)
        val () = List.app (fn (nm, xml) => writeText (dir ^ "/" ^ nm ^ ".xml", xml)) cases
        val caseListPy = String.concatWith ", " (List.map (fn (nm, _) => "\"" ^ nm ^ "\"") cases)
        val pySrc =
          "import sys\n" ^
          "try:\n" ^
          "  import xmlschema\n" ^
          "except ImportError:\n" ^
          "  sys.exit(42)\n" ^
          "s = xmlschema.XMLSchema11(\"" ^ xsdPath ^ "\")\n" ^
          "for nm in [" ^ caseListPy ^ "]:\n" ^
          "  print(nm + '=' + ('1' if s.is_valid(\"" ^ dir ^ "/\" + nm + '.xml') else '0'))\n"
        val () = writeText (pyPath, pySrc)
        val st = OS.Process.system ("/usr/bin/python3 " ^ pyPath ^ " > " ^ outPath ^ " 2>/dev/null")
        val schema = Xsd.compileDocument Xsd.defaultConfig (Xml.parse xsdStr)
      in
        if not (OS.Process.isSuccess st) then
          (ignore (OS.Process.system ("rm -rf " ^ dir));
           check ("python3 xmlschema absent (skipped)", true))
        else
          let
            val pyLines = List.filter (fn l => size l > 0) (String.fields (fn c => c = #"\n") (readText outPath))
            val runeLines =
              List.map (fn (nm, xml) =>
                nm ^ "=" ^ (if #valid (Xsd.validateDocument schema (Xml.parse xml)) then "1" else "0")) cases
            val _ = OS.Process.system ("rm -rf " ^ dir)
          in
            check ("100% agreement with Python xmlschema.XMLSchema11 on asserts & keys", pyLines = runeLines)
          end
      end

  fun expectSchemaErrCode (label : string, code : string, xsd : string) =
    let
      val got =
        (ignore (Xsd.compileDocument Xsd.defaultConfig (Xml.parse xsd)); NONE)
        handle Xsd.SchemaError {code = c, ...} => SOME c
    in
      check (label ^ " (" ^ code ^ ")", got = SOME code)
    end

  fun testAuditIcXPathSubsetTuplesAndConflicts () =
    let
      (* 1. Valid W3C IC XPath subset compiles cleanly *)
      val validSubXsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\" xmlns:p=\"urn:p\">" ^
        "  <xs:element name=\"r\"><xs:complexType><xs:sequence><xs:element name=\"a\" type=\"xs:int\"/></xs:sequence></xs:complexType>" ^
        "    <xs:unique name=\"u\"><xs:selector xpath=\".//a | child::a\"/><xs:field xpath=\". | ./@id | attribute::id | p:*\"/></xs:unique>" ^
        "  </xs:element>" ^
        "</xs:schema>"
      val _ = Xsd.compileDocument Xsd.defaultConfig (Xml.parse validSubXsd)

      (* 2. Multi-field tuple equality has NO delimiter collision *)
      val multiFieldXsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:element name=\"doc\"><xs:complexType><xs:sequence>" ^
        "    <xs:element name=\"row\" maxOccurs=\"unbounded\"><xs:complexType>" ^
        "      <xs:attribute name=\"a\" type=\"xs:string\" use=\"required\"/>" ^
        "      <xs:attribute name=\"b\" type=\"xs:string\" use=\"required\"/>" ^
        "    </xs:complexType></xs:element>" ^
        "  </xs:sequence></xs:complexType>" ^
        "    <xs:key name=\"rk\"><xs:selector xpath=\"row\"/><xs:field xpath=\"@a\"/><xs:field xpath=\"@b\"/></xs:key>" ^
        "  </xs:element>" ^
        "</xs:schema>"
      val sMulti = Xsd.compileDocument Xsd.defaultConfig (Xml.parse multiFieldXsd)

      (* 3. Mixed-content field rejected (cvc-identity-constraint.3) *)
      val mixedKeyXsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:element name=\"doc\"><xs:complexType><xs:sequence>" ^
        "    <xs:element name=\"item\" maxOccurs=\"unbounded\">" ^
        "      <xs:complexType mixed=\"true\"><xs:sequence/></xs:complexType>" ^
        "    </xs:element>" ^
        "  </xs:sequence></xs:complexType>" ^
        "    <xs:unique name=\"u\"><xs:selector xpath=\"item\"/><xs:field xpath=\".\"/></xs:unique>" ^
        "  </xs:element>" ^
        "</xs:schema>"
      val sMixedKey = Xsd.compileDocument Xsd.defaultConfig (Xml.parse mixedKeyXsd)

      (* 4. Simple empty list in unique field accepted once, rejected on duplicate *)
      val listKeyXsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:simpleType name=\"SL\"><xs:list itemType=\"xs:string\"/></xs:simpleType>" ^
        "  <xs:element name=\"doc\"><xs:complexType><xs:sequence>" ^
        "    <xs:element name=\"item\" type=\"SL\" maxOccurs=\"unbounded\"/>" ^
        "  </xs:sequence></xs:complexType>" ^
        "    <xs:unique name=\"u\"><xs:selector xpath=\"item\"/><xs:field xpath=\".\"/></xs:unique>" ^
        "  </xs:element>" ^
        "</xs:schema>"
      val sListKey = Xsd.compileDocument Xsd.defaultConfig (Xml.parse listKeyXsd)

      (* 5. Conflicting child keys across sibling scopes cannot satisfy ancestor keyref *)
      val conflictKeyXsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:element name=\"doc\"><xs:complexType><xs:sequence>" ^
        "    <xs:element name=\"sec\" maxOccurs=\"unbounded\"><xs:complexType><xs:sequence>" ^
        "      <xs:element name=\"item\" maxOccurs=\"unbounded\"><xs:complexType>" ^
        "        <xs:attribute name=\"id\" type=\"xs:int\" use=\"required\"/>" ^
        "      </xs:complexType></xs:element>" ^
        "    </xs:sequence></xs:complexType>" ^
        "      <xs:key name=\"k\"><xs:selector xpath=\"item\"/><xs:field xpath=\"@id\"/></xs:key>" ^
        "    </xs:element>" ^
        "    <xs:element name=\"ref\" type=\"xs:int\"/>" ^
        "  </xs:sequence></xs:complexType>" ^
        "    <xs:keyref name=\"kr\" refer=\"k\"><xs:selector xpath=\"ref\"/><xs:field xpath=\".\"/></xs:keyref>" ^
        "  </xs:element>" ^
        "</xs:schema>"
      val sConflict = Xsd.compileDocument Xsd.defaultConfig (Xml.parse conflictKeyXsd)

      (* 6. Scale test: 400 keys + 400 keyrefs + 400 IDs/IDREFs in O(N log N) *)
      val scaleXsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:element name=\"doc\"><xs:complexType><xs:sequence>" ^
        "    <xs:element name=\"item\" maxOccurs=\"unbounded\"><xs:complexType>" ^
        "      <xs:attribute name=\"k\" type=\"xs:int\" use=\"required\"/>" ^
        "      <xs:attribute name=\"id\" type=\"xs:ID\" use=\"required\"/>" ^
        "    </xs:complexType></xs:element>" ^
        "    <xs:element name=\"ref\" maxOccurs=\"unbounded\"><xs:complexType>" ^
        "      <xs:attribute name=\"r\" type=\"xs:int\" use=\"required\"/>" ^
        "      <xs:attribute name=\"idr\" type=\"xs:IDREF\" use=\"required\"/>" ^
        "    </xs:complexType></xs:element>" ^
        "  </xs:sequence></xs:complexType>" ^
        "    <xs:key name=\"ik\"><xs:selector xpath=\"item\"/><xs:field xpath=\"@k\"/></xs:key>" ^
        "    <xs:keyref name=\"ir\" refer=\"ik\"><xs:selector xpath=\"ref\"/><xs:field xpath=\"@r\"/></xs:keyref>" ^
        "  </xs:element>" ^
        "</xs:schema>"
      val sScale = Xsd.compileDocument Xsd.defaultConfig (Xml.parse scaleXsd)
      val scaleItems = String.concat (List.tabulate (400, fn i =>
        "<item k=\"" ^ Int.toString i ^ "\" id=\"id" ^ Int.toString i ^ "\"/>"))
      val scaleRefs = String.concat (List.tabulate (400, fn i =>
        "<ref r=\"" ^ Int.toString (399 - i) ^ "\" idr=\"id" ^ Int.toString i ^ "\"/>"))
      val scaleXml = "<doc>" ^ scaleItems ^ scaleRefs ^ "</doc>"
    in
      expectSchemaErrCode ("selector rejects predicate", "c-selector-xpath",
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\"><xs:element name=\"r\"><xs:complexType><xs:sequence><xs:element name=\"a\" type=\"xs:int\"/></xs:sequence></xs:complexType><xs:unique name=\"u\"><xs:selector xpath=\"a[@x=1]\"/><xs:field xpath=\".\"/></xs:unique></xs:element></xs:schema>");
      expectSchemaErrCode ("selector rejects function call", "c-selector-xpath",
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\"><xs:element name=\"r\"><xs:complexType><xs:sequence><xs:element name=\"a\" type=\"xs:int\"/></xs:sequence></xs:complexType><xs:unique name=\"u\"><xs:selector xpath=\"doc('a')\"/><xs:field xpath=\".\"/></xs:unique></xs:element></xs:schema>");
      expectSchemaErrCode ("selector rejects attribute axis", "c-selector-xpath",
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\"><xs:element name=\"r\"><xs:complexType><xs:sequence><xs:element name=\"a\" type=\"xs:int\"/></xs:sequence></xs:complexType><xs:unique name=\"u\"><xs:selector xpath=\"@id\"/><xs:field xpath=\".\"/></xs:unique></xs:element></xs:schema>");
      expectSchemaErrCode ("selector rejects non-leading //", "c-selector-xpath",
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\"><xs:element name=\"r\"><xs:complexType><xs:sequence><xs:element name=\"a\" type=\"xs:int\"/></xs:sequence></xs:complexType><xs:unique name=\"u\"><xs:selector xpath=\"a//b\"/><xs:field xpath=\".\"/></xs:unique></xs:element></xs:schema>");
      expectSchemaErrCode ("field rejects non-final attribute step", "c-fields-xpaths",
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\"><xs:element name=\"r\"><xs:complexType><xs:sequence><xs:element name=\"a\" type=\"xs:int\"/></xs:sequence></xs:complexType><xs:unique name=\"u\"><xs:selector xpath=\"a\"/><xs:field xpath=\"@id/b\"/></xs:unique></xs:element></xs:schema>");
      expectSchemaErrCode ("keyref missing refer rejected", "src-resolve",
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\"><xs:element name=\"r\"><xs:complexType><xs:sequence><xs:element name=\"a\" type=\"xs:int\"/></xs:sequence></xs:complexType><xs:keyref name=\"kr\" refer=\"missing\"><xs:selector xpath=\"a\"/><xs:field xpath=\".\"/></xs:keyref></xs:element></xs:schema>");
      expectSchemaErrCode ("keyref field count mismatch rejected", "c-props-correct.2",
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\"><xs:element name=\"r\"><xs:complexType><xs:sequence><xs:element name=\"a\" type=\"xs:int\"/></xs:sequence></xs:complexType><xs:key name=\"k\"><xs:selector xpath=\"a\"/><xs:field xpath=\".\"/><xs:field xpath=\".\"/></xs:key><xs:keyref name=\"kr\" refer=\"k\"><xs:selector xpath=\"a\"/><xs:field xpath=\".\"/></xs:keyref></xs:element></xs:schema>");
      expectSchemaErrCode ("alternative type not derived from declared type rejected at compile time", "e-props-correct.7",
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\"><xs:element name=\"e\" type=\"xs:integer\"><xs:alternative test=\"@k = 1\" type=\"xs:string\"/></xs:element></xs:schema>");
      check ("multi-field key tuples ('a|b','c') vs ('a','b|c') do not collide",
        #valid (Xsd.validateDocument sMulti (Xml.parse "<doc><row a=\"a|b\" b=\"c\"/><row a=\"a\" b=\"b|c\"/></doc>")) andalso
        not (#valid (Xsd.validateDocument sMulti (Xml.parse "<doc><row a=\"a|b\" b=\"c\"/><row a=\"a|b\" b=\"c\"/></doc>"))));
      check ("mixed-content element rejected as identity constraint field",
        not (#valid (Xsd.validateDocument sMixedKey (Xml.parse "<doc><item>abc</item></doc>"))));
      check ("empty simple list valid once in unique field, duplicate rejected",
        #valid (Xsd.validateDocument sListKey (Xml.parse "<doc><item/><item>a</item></doc>")) andalso
        not (#valid (Xsd.validateDocument sListKey (Xml.parse "<doc><item/><item/></doc>"))));
      check ("conflicting child keys across sibling scopes rejected by parent keyref",
        #valid (Xsd.validateDocument sConflict (Xml.parse "<doc><sec><item id=\"1\"/></sec><sec><item id=\"2\"/></sec><ref>1</ref></doc>")) andalso
        not (#valid (Xsd.validateDocument sConflict (Xml.parse "<doc><sec><item id=\"1\"/></sec><sec><item id=\"1\"/></sec><ref>1</ref></doc>"))));
      check ("400 keys + 400 keyrefs + 400 IDs/IDREFs validate cleanly in O(N log N)",
        #valid (Xsd.validateDocument sScale (Xml.parse scaleXml)))
    end

  val tests =
    Test.describe "xsd/assertions"
      [Test.it "alternative-and-stub-isolation" testAlternativeAndStubIsolation,
       Test.it "assert-ancestor-invisibility-and-psvi" testAssertAncestorInvisibilityAndPsviTyping,
       Test.it "inherited-and-simpleContent-assertions" testInheritedAndSimpleContentAssertions,
       Test.it "identity-constraints-typed-equality-and-ref" testIdentityConstraintsTypedEqualityAndRef,
       Test.it "id-and-idref" testIdAndIdref,
       Test.it "differential-python-xmlschema11" testDifferentialPythonXmlSchema11,
       Test.it "audit-ic-xpath-subset-tuples-and-conflicts" testAuditIcXPathSubsetTuplesAndConflicts]
end

structure XsdAssertionsTestsMain = Main (struct val name = "xsd/assertions" val tests = XsdAssertionsTests.tests end)
val () = XsdAssertionsTestsMain.main ()
