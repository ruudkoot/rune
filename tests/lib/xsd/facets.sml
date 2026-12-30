(* libraries: test/unit uri xml xdm xpath *)
(* Unit and differential tests for XSD 1.1 Part 2 user-defined simple types,
   restriction/list/union, all twelve constraining facets, explicitTimezone,
   <xs:assertion>, QName/NOTATION enumerations, and Python xmlschema.XMLSchema11
   differential checks (docs/plans/lib/xml-part2.md, M7). *)
structure XsdFacetsTests =
struct
  val check = Expect.that

  fun uq s : XmlName.qname = {uri = NONE, localName = s, prefix = NONE}

  fun isOk (Xsd.Ok _) = true
    | isOk (Xsd.Err _) = false

  fun testLengthPatternAndWhitespace () =
    let
      val xsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:simpleType name=\"Tag3\">" ^
        "    <xs:restriction base=\"xs:string\">" ^
        "      <xs:whiteSpace value=\"collapse\"/>" ^
        "      <xs:length value=\"3\"/>" ^
        "    </xs:restriction>" ^
        "  </xs:simpleType>" ^
        "  <xs:simpleType name=\"Bin2\">" ^
        "    <xs:restriction base=\"xs:hexBinary\">" ^
        "      <xs:minLength value=\"2\"/><xs:maxLength value=\"3\"/>" ^
        "    </xs:restriction>" ^
        "  </xs:simpleType>" ^
        "  <xs:simpleType name=\"B64Len\">" ^
        "    <xs:restriction base=\"xs:base64Binary\"><xs:length value=\"3\"/></xs:restriction>" ^
        "  </xs:simpleType>" ^
        "  <xs:simpleType name=\"PatBase\">" ^
        "    <xs:restriction base=\"xs:string\">" ^
        "      <xs:pattern value=\"[a-z]+\"/>" ^
        "      <xs:pattern value=\"[0-9]+\"/>" ^
        "    </xs:restriction>" ^
        "  </xs:simpleType>" ^
        "  <xs:simpleType name=\"PatSub\">" ^
        "    <xs:restriction base=\"PatBase\">" ^
        "      <xs:pattern value=\"[a-z-[aeiou]]+\"/>" ^
        "    </xs:restriction>" ^
        "  </xs:simpleType>" ^
        "</xs:schema>"
      val s = Xsd.compileDocument Xsd.defaultConfig (Xml.parse xsd)
      val badWsLoosen =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:simpleType name=\"Bad\"><xs:restriction base=\"xs:token\">" ^
        "    <xs:whiteSpace value=\"preserve\"/>" ^
        "  </xs:restriction></xs:simpleType></xs:schema>"
      val wsLoosenErr =
        (ignore (Xsd.compileDocument Xsd.defaultConfig (Xml.parse badWsLoosen)); false)
        handle Xsd.SchemaError _ => true
      (* 3 UTF-8 scalar values: 'a', e-acute (0xC3 0xA9), 'z' = 4 bytes, 3 codepoints *)
      val utf8Str3 = "a\195\169z"
    in
      check ("whiteSpace collapse + length=3 accepts padded", isOk (Xsd.validateSimpleType (s, uq "Tag3", "  abc  ")));
      check ("UTF-8 length counts scalar values not bytes", isOk (Xsd.validateSimpleType (s, uq "Tag3", utf8Str3)));
      check ("length=3 rejects 4 chars", not (isOk (Xsd.validateSimpleType (s, uq "Tag3", "abcd"))));
      check ("hexBinary 2 octets valid", isOk (Xsd.validateSimpleType (s, uq "Bin2", "0A1B")));
      check ("hexBinary 1 octet invalid", not (isOk (Xsd.validateSimpleType (s, uq "Bin2", "0A"))));
      check ("hexBinary 4 octets invalid", not (isOk (Xsd.validateSimpleType (s, uq "Bin2", "0A1B2C3D"))));
      check ("base64Binary 3 octets (YWJj = abc) valid", isOk (Xsd.validateSimpleType (s, uq "B64Len", "YWJj")));
      check ("base64Binary 2 octets invalid", not (isOk (Xsd.validateSimpleType (s, uq "B64Len", "YWI="))));
      check ("pattern OR within step accepts letters", isOk (Xsd.validateSimpleType (s, uq "PatBase", "hello")));
      check ("pattern OR within step accepts digits", isOk (Xsd.validateSimpleType (s, uq "PatBase", "12345")));
      check ("pattern AND across steps accepts consonants", isOk (Xsd.validateSimpleType (s, uq "PatSub", "bcdfg")));
      check ("pattern AND across steps rejects digits from base", not (isOk (Xsd.validateSimpleType (s, uq "PatSub", "123"))));
      check ("pattern subtraction rejects vowels", not (isOk (Xsd.validateSimpleType (s, uq "PatSub", "abc"))));
      check ("cannot loosen whiteSpace from collapse to preserve", wsLoosenErr)
    end

  fun testNumericDigitsBoundsAndEnum () =
    let
      val xsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:simpleType name=\"Price\">" ^
        "    <xs:restriction base=\"xs:decimal\">" ^
        "      <xs:minExclusive value=\"0\"/>" ^
        "      <xs:maxInclusive value=\"99.99\"/>" ^
        "      <xs:totalDigits value=\"4\"/>" ^
        "      <xs:fractionDigits value=\"2\"/>" ^
        "    </xs:restriction>" ^
        "  </xs:simpleType>" ^
        "  <xs:simpleType name=\"TwoDig\">" ^
        "    <xs:restriction base=\"xs:decimal\"><xs:totalDigits value=\"2\"/></xs:restriction>" ^
        "  </xs:simpleType>" ^
        "  <xs:simpleType name=\"AllowedNums\">" ^
        "    <xs:restriction base=\"xs:decimal\">" ^
        "      <xs:enumeration value=\"1\"/>" ^
        "      <xs:enumeration value=\"2.5\"/>" ^
        "    </xs:restriction>" ^
        "  </xs:simpleType>" ^
        "  <xs:simpleType name=\"StrictRange\">" ^
        "    <xs:restriction base=\"xs:integer\">" ^
        "      <xs:minInclusive value=\"-10\"/>" ^
        "      <xs:maxExclusive value=\"10\"/>" ^
        "    </xs:restriction>" ^
        "  </xs:simpleType>" ^
        "</xs:schema>"
      val s = Xsd.compileDocument Xsd.defaultConfig (Xml.parse xsd)
    in
      check ("Price 12.34 valid", isOk (Xsd.validateSimpleType (s, uq "Price", "12.34")));
      check ("Price 12.300 valid (trailing zero stripped)", isOk (Xsd.validateSimpleType (s, uq "Price", "12.300")));
      check ("Price 0 violates minExclusive", not (isOk (Xsd.validateSimpleType (s, uq "Price", "0"))));
      check ("Price 99.99 satisfies maxInclusive", isOk (Xsd.validateSimpleType (s, uq "Price", "99.99")));
      check ("Price 100 violates maxInclusive", not (isOk (Xsd.validateSimpleType (s, uq "Price", "100"))));
      check ("Price 1.234 violates fractionDigits=2", not (isOk (Xsd.validateSimpleType (s, uq "Price", "1.234"))));
      check ("TwoDig 0.05 valid (2 digits)", isOk (Xsd.validateSimpleType (s, uq "TwoDig", "0.05")));
      check ("TwoDig 0.005 invalid (3 digits)", not (isOk (Xsd.validateSimpleType (s, uq "TwoDig", "0.005"))));
      check ("enumeration matches 1.00 to 1 by value equality", isOk (Xsd.validateSimpleType (s, uq "AllowedNums", "1.00")));
      check ("enumeration matches +2.50 to 2.5", isOk (Xsd.validateSimpleType (s, uq "AllowedNums", "+2.50")));
      check ("enumeration rejects 3", not (isOk (Xsd.validateSimpleType (s, uq "AllowedNums", "3"))));
      check ("StrictRange accepts -10 and 9", isOk (Xsd.validateSimpleType (s, uq "StrictRange", "-10")) andalso
                                              isOk (Xsd.validateSimpleType (s, uq "StrictRange", "9")));
      check ("StrictRange rejects 10 (maxExclusive)", not (isOk (Xsd.validateSimpleType (s, uq "StrictRange", "10"))))
    end

  fun testDatesDurationsExplicitTimezoneAndYearZero () =
    let
      val xsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:simpleType name=\"ReqTz\">" ^
        "    <xs:restriction base=\"xs:dateTime\"><xs:explicitTimezone value=\"required\"/></xs:restriction>" ^
        "  </xs:simpleType>" ^
        "  <xs:simpleType name=\"NoTz\">" ^
        "    <xs:restriction base=\"xs:date\"><xs:explicitTimezone value=\"prohibited\"/></xs:restriction>" ^
        "  </xs:simpleType>" ^
        "  <xs:simpleType name=\"DurRange\">" ^
        "    <xs:restriction base=\"xs:duration\">" ^
        "      <xs:minInclusive value=\"P1M\"/>" ^
        "      <xs:maxInclusive value=\"P1Y\"/>" ^
        "    </xs:restriction>" ^
        "  </xs:simpleType>" ^
        "  <xs:element name=\"dt\" type=\"xs:date\"/>" ^
        "</xs:schema>"
      val s11 = Xsd.compileDocument Xsd.defaultConfig (Xml.parse xsd)
      val xsd10 =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:element name=\"dt\" type=\"xs:date\"/>" ^
        "</xs:schema>"
      val s10 = Xsd.compileDocument (Xsd.withXsdVersion1_0 true Xsd.defaultConfig) (Xml.parse xsd10)
    in
      check ("explicitTimezone required accepts Z", isOk (Xsd.validateSimpleType (s11, uq "ReqTz", "2026-12-07T10:00:00Z")));
      check ("explicitTimezone required rejects untimezoned", not (isOk (Xsd.validateSimpleType (s11, uq "ReqTz", "2026-12-07T10:00:00"))));
      check ("explicitTimezone prohibited accepts untimezoned", isOk (Xsd.validateSimpleType (s11, uq "NoTz", "2026-12-07")));
      check ("explicitTimezone prohibited rejects Z", not (isOk (Xsd.validateSimpleType (s11, uq "NoTz", "2026-12-07Z"))));
      check ("xs:dateTimeStamp requires timezone",
        isOk (Xsd.validateSimpleType (s11, {uri = SOME XdmAtomic.xsNamespace, localName = "dateTimeStamp", prefix = SOME "xs"}, "2026-01-01T00:00:00+02:00"))
        andalso not (isOk (Xsd.validateSimpleType (s11, {uri = SOME XdmAtomic.xsNamespace, localName = "dateTimeStamp", prefix = SOME "xs"}, "2026-01-01T00:00:00"))));
      check ("duration P6M in [P1M, P1Y]", isOk (Xsd.validateSimpleType (s11, uq "DurRange", "P6M")));
      check ("duration P30D incomparable with P1M -> rejected", not (isOk (Xsd.validateSimpleType (s11, uq "DurRange", "P30D"))));
      check ("duration P2Y > P1Y -> rejected", not (isOk (Xsd.validateSimpleType (s11, uq "DurRange", "P2Y"))));
      check ("XSD 1.1 accepts year 0000", #valid (Xsd.validateDocument s11 (Xml.parse "<dt>0000-01-01</dt>")));
      check ("XSD 1.0 rejects year 0000", not (#valid (Xsd.validateDocument s10 (Xml.parse "<dt>0000-01-01</dt>"))));
      check ("xs:error always fails", not (isOk (Xsd.validateSimpleType (s11, {uri = SOME XdmAtomic.xsNamespace, localName = "error", prefix = SOME "xs"}, ""))))
    end

  fun testListUnionAndSimpleAssertions () =
    let
      val xsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:simpleType name=\"IntList\">" ^
        "    <xs:list itemType=\"xs:integer\"/>" ^
        "  </xs:simpleType>" ^
        "  <xs:simpleType name=\"SortedPair\">" ^
        "    <xs:restriction base=\"IntList\">" ^
        "      <xs:length value=\"2\"/>" ^
        "      <xs:assertion test=\"$value[1] lt $value[2]\"/>" ^
        "    </xs:restriction>" ^
        "  </xs:simpleType>" ^
        "  <xs:simpleType name=\"SizeOrAuto\">" ^
        "    <xs:union memberTypes=\"xs:positiveInteger\">" ^
        "      <xs:simpleType><xs:restriction base=\"xs:token\">" ^
        "        <xs:enumeration value=\"auto\"/>" ^
        "      </xs:restriction></xs:simpleType>" ^
        "    </xs:union>" ^
        "  </xs:simpleType>" ^
        "  <xs:simpleType name=\"EvenInt\">" ^
        "    <xs:restriction base=\"xs:integer\">" ^
        "      <xs:assertion test=\"$value mod 2 eq 0\"/>" ^
        "    </xs:restriction>" ^
        "  </xs:simpleType>" ^
        "</xs:schema>"
      val s = Xsd.compileDocument Xsd.defaultConfig (Xml.parse xsd)
      val pairRes = Xsd.validateSimpleType (s, uq "SortedPair", " 10   25 ")
    in
      check ("SortedPair 10 25 valid with 2 atomics",
        case pairRes of Xsd.Ok [_, _] => true | _ => false);
      check ("SortedPair 25 10 fails assertion", not (isOk (Xsd.validateSimpleType (s, uq "SortedPair", "25 10"))));
      check ("SortedPair 10 20 30 fails length=2", not (isOk (Xsd.validateSimpleType (s, uq "SortedPair", "10 20 30"))));
      check ("Union accepts positiveInteger 42", isOk (Xsd.validateSimpleType (s, uq "SizeOrAuto", "42")));
      check ("Union accepts token auto", isOk (Xsd.validateSimpleType (s, uq "SizeOrAuto", "auto")));
      check ("Union rejects 0 and manual",
        not (isOk (Xsd.validateSimpleType (s, uq "SizeOrAuto", "0"))) andalso
        not (isOk (Xsd.validateSimpleType (s, uq "SizeOrAuto", "manual"))));
      check ("EvenInt assertion accepts 42 and rejects 43",
        isOk (Xsd.validateSimpleType (s, uq "EvenInt", "42")) andalso
        not (isOk (Xsd.validateSimpleType (s, uq "EvenInt", "43"))))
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
        val dir = "/tmp/rune-xsd-diff-facets-" ^ Int.toString (SysWord.toInt (Posix.Process.pidToWord (Posix.ProcEnv.getpid ())))
        val _ = OS.FileSys.mkDir dir handle OS.SysErr _ => ()
        val xsdStr =
          "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
          "  <xs:simpleType name=\"EvenInRange\">" ^
          "    <xs:restriction base=\"xs:integer\">" ^
          "      <xs:minInclusive value=\"2\"/>" ^
          "      <xs:maxInclusive value=\"20\"/>" ^
          "      <xs:assertion test=\"$value mod 2 eq 0\"/>" ^
          "    </xs:restriction>" ^
          "  </xs:simpleType>" ^
          "  <xs:simpleType name=\"TzStamp\">" ^
          "    <xs:restriction base=\"xs:dateTime\"><xs:explicitTimezone value=\"required\"/></xs:restriction>" ^
          "  </xs:simpleType>" ^
          "  <xs:element name=\"root\"><xs:complexType><xs:sequence>" ^
          "    <xs:element name=\"n\" type=\"EvenInRange\"/>" ^
          "    <xs:element name=\"ts\" type=\"TzStamp\"/>" ^
          "  </xs:sequence></xs:complexType></xs:element>" ^
          "</xs:schema>"
        val cases = [
          ("ok1", "<root><n>4</n><ts>2026-12-07T09:00:00Z</ts></root>"),
          ("bad_odd", "<root><n>5</n><ts>2026-12-07T09:00:00Z</ts></root>"),
          ("bad_low", "<root><n>0</n><ts>2026-12-07T09:00:00Z</ts></root>"),
          ("bad_high", "<root><n>22</n><ts>2026-12-07T09:00:00Z</ts></root>"),
          ("bad_notz", "<root><n>10</n><ts>2026-12-07T09:00:00</ts></root>"),
          ("ok_offset", "<root><n>20</n><ts>2026-12-07T09:00:00+01:00</ts></root>")
        ]
        val xsdPath = dir ^ "/f.xsd"
        val pyPath = dir ^ "/check.py"
        val outPath = dir ^ "/out.txt"
        val () = writeText (xsdPath, xsdStr)
        val () = List.app (fn (nm, xml) => writeText (dir ^ "/" ^ nm ^ ".xml", xml)) cases
        val caseListPy =
          String.concatWith ", " (List.map (fn (nm, _) => "\"" ^ nm ^ "\"") cases)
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
            val rawOut = readText outPath
            val pyLines = List.filter (fn l => size l > 0) (String.fields (fn c => c = #"\n") rawOut)
            val runeLines =
              List.map (fn (nm, xml) =>
                nm ^ "=" ^ (if #valid (Xsd.validateDocument schema (Xml.parse xml)) then "1" else "0")) cases
            val _ = OS.Process.system ("rm -rf " ^ dir)
          in
            check ("100% agreement with Python xmlschema.XMLSchema11 on facets & assertions", pyLines = runeLines)
          end
      end

  fun expectSchemaErr (label : string, xsd : string) =
    let
      val failed =
        (ignore (Xsd.compileDocument Xsd.defaultConfig (Xml.parse xsd)); false)
        handle Xsd.SchemaError _ => true
    in
      check (label, failed)
    end

  fun testAuditFacetChecksUnionDagAndSelfAssert () =
    let
      (* 1. Union restriction pattern uses winning member whitespace normalization *)
      val unionPatXsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:simpleType name=\"U\"><xs:union memberTypes=\"xs:int xs:string\"/></xs:simpleType>" ^
        "  <xs:simpleType name=\"UR\"><xs:restriction base=\"U\">" ^
        "    <xs:pattern value=\"[0-9]+\"/>" ^
        "  </xs:restriction></xs:simpleType>" ^
        "</xs:schema>"
      val sUnionPat = Xsd.compileDocument Xsd.defaultConfig (Xml.parse unionPatXsd)

      (* 2. 25-level union diamond DoS resistance *)
      fun mkUnionLevels () =
        let
          fun loop (0, acc) = String.concat (List.rev acc)
            | loop (i, acc) =
                let
                  val prev = "U" ^ Int.toString (i - 1)
                  val cur = "U" ^ Int.toString i
                  val decl =
                    "<xs:simpleType name=\"" ^ cur ^ "\"><xs:union memberTypes=\"" ^
                    prev ^ " " ^ prev ^ "\"/></xs:simpleType>"
                in
                  loop (i - 1, decl :: acc)
                end
        in
          "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
          "  <xs:simpleType name=\"U0\"><xs:restriction base=\"xs:int\"/></xs:simpleType>" ^
          loop (25, []) ^
          "</xs:schema>"
        end
      val sUnionDag = Xsd.compileDocument Xsd.defaultConfig (Xml.parse (mkUnionLevels ()))

      (* 3. Self-referential castable-as and mutually recursive instance-of assertion guards *)
      val selfAssertXsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:simpleType name=\"Self\"><xs:restriction base=\"xs:integer\">" ^
        "    <xs:assertion test=\"$value castable as Self\"/>" ^
        "  </xs:restriction></xs:simpleType>" ^
        "  <xs:simpleType name=\"MutA\"><xs:restriction base=\"xs:integer\">" ^
        "    <xs:assertion test=\"$value instance of MutB\"/>" ^
        "  </xs:restriction></xs:simpleType>" ^
        "  <xs:simpleType name=\"MutB\"><xs:restriction base=\"xs:integer\">" ^
        "    <xs:assertion test=\"$value instance of MutA\"/>" ^
        "  </xs:restriction></xs:simpleType>" ^
        "</xs:schema>"
      val sSelfAssert = Xsd.compileDocument Xsd.defaultConfig (Xml.parse selfAssertXsd)

      (* 4. integer fractionDigits=0 allowed, fractionDigits=2 rejected *)
      val intFrac0 =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:simpleType name=\"I0\"><xs:restriction base=\"xs:integer\"><xs:fractionDigits value=\"0\"/></xs:restriction></xs:simpleType>" ^
        "</xs:schema>"
      val _ = Xsd.compileDocument Xsd.defaultConfig (Xml.parse intFrac0)
    in
      check ("union restriction pattern matches whitespace-collapsed int member",
        isOk (Xsd.validateSimpleType (sUnionPat, uq "UR", "  42  ")) andalso
        not (isOk (Xsd.validateSimpleType (sUnionPat, uq "UR", "  abc  "))));
      check ("25-level union diamond rejects invalid input cleanly without exponential blowup",
        not (isOk (Xsd.validateSimpleType (sUnionDag, uq "U25", "not-an-int"))) andalso
        isOk (Xsd.validateSimpleType (sUnionDag, uq "U25", "7")));
      check ("self-referential and mutually recursive assertions terminate safely without stack overflow",
        not (isOk (Xsd.validateSimpleType (sSelfAssert, uq "Self", "42"))) andalso
        not (isOk (Xsd.validateSimpleType (sSelfAssert, uq "MutA", "42"))));
      expectSchemaErr ("duplicate minInclusive in same restriction rejected",
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\"><xs:simpleType name=\"T\"><xs:restriction base=\"xs:int\"><xs:minInclusive value=\"1\"/><xs:minInclusive value=\"2\"/></xs:restriction></xs:simpleType></xs:schema>");
      expectSchemaErr ("minInclusive + minExclusive in same restriction rejected",
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\"><xs:simpleType name=\"T\"><xs:restriction base=\"xs:int\"><xs:minInclusive value=\"1\"/><xs:minExclusive value=\"2\"/></xs:restriction></xs:simpleType></xs:schema>");
      expectSchemaErr ("minInclusive on string rejected as inapplicable",
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\"><xs:simpleType name=\"T\"><xs:restriction base=\"xs:string\"><xs:minInclusive value=\"5\"/></xs:restriction></xs:simpleType></xs:schema>");
      expectSchemaErr ("length on integer rejected as inapplicable",
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\"><xs:simpleType name=\"T\"><xs:restriction base=\"xs:integer\"><xs:length value=\"3\"/></xs:restriction></xs:simpleType></xs:schema>");
      expectSchemaErr ("length on union rejected as inapplicable",
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\"><xs:simpleType name=\"U\"><xs:union memberTypes=\"xs:int xs:string\"/></xs:simpleType><xs:simpleType name=\"T\"><xs:restriction base=\"U\"><xs:length value=\"2\"/></xs:restriction></xs:simpleType></xs:schema>");
      expectSchemaErr ("loosening minLength rejected",
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\"><xs:simpleType name=\"A\"><xs:restriction base=\"xs:string\"><xs:minLength value=\"5\"/></xs:restriction></xs:simpleType><xs:simpleType name=\"B\"><xs:restriction base=\"A\"><xs:minLength value=\"2\"/></xs:restriction></xs:simpleType></xs:schema>");
      expectSchemaErr ("loosening maxInclusive rejected",
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\"><xs:simpleType name=\"A\"><xs:restriction base=\"xs:int\"><xs:maxInclusive value=\"10\"/></xs:restriction></xs:simpleType><xs:simpleType name=\"B\"><xs:restriction base=\"A\"><xs:maxInclusive value=\"20\"/></xs:restriction></xs:simpleType></xs:schema>");
      expectSchemaErr ("loosening explicitTimezone required -> optional rejected",
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\"><xs:simpleType name=\"A\"><xs:restriction base=\"xs:dateTime\"><xs:explicitTimezone value=\"required\"/></xs:restriction></xs:simpleType><xs:simpleType name=\"B\"><xs:restriction base=\"A\"><xs:explicitTimezone value=\"optional\"/></xs:restriction></xs:simpleType></xs:schema>");
      expectSchemaErr ("integer fractionDigits=2 rejected",
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\"><xs:simpleType name=\"T\"><xs:restriction base=\"xs:integer\"><xs:fractionDigits value=\"2\"/></xs:restriction></xs:simpleType></xs:schema>");
      expectSchemaErr ("invalid minInclusive literal rejected at compile time",
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\"><xs:simpleType name=\"T\"><xs:restriction base=\"xs:integer\"><xs:minInclusive value=\"abc\"/></xs:restriction></xs:simpleType></xs:schema>");
      expectSchemaErr ("NaN minInclusive rejected at compile time",
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\"><xs:simpleType name=\"T\"><xs:restriction base=\"xs:double\"><xs:minInclusive value=\"NaN\"/></xs:restriction></xs:simpleType></xs:schema>");
      expectSchemaErr ("list of union containing list rejected",
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\"><xs:simpleType name=\"U\"><xs:union memberTypes=\"xs:int xs:NMTOKENS\"/></xs:simpleType><xs:simpleType name=\"L\"><xs:list itemType=\"U\"/></xs:simpleType></xs:schema>")
    end

  val tests =
    Test.describe "xsd/facets"
      [Test.it "length-pattern-whitespace" testLengthPatternAndWhitespace,
       Test.it "numeric-digits-bounds-enum" testNumericDigitsBoundsAndEnum,
       Test.it "dates-durations-explicitTimezone-year0" testDatesDurationsExplicitTimezoneAndYearZero,
       Test.it "list-union-simple-assertions" testListUnionAndSimpleAssertions,
       Test.it "differential-python-xmlschema11" testDifferentialPythonXmlSchema11,
       Test.it "audit-facet-checks-union-dag-self-assert" testAuditFacetChecksUnionDagAndSelfAssert]
end

structure XsdFacetsTestsMain = Main (struct val name = "xsd/facets" val tests = XsdFacetsTests.tests end)
val () = XsdFacetsTestsMain.main ()
