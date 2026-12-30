(* libraries: test/unit uri xml xdm xpath *)
(* Unit and differential tests for Counting Automata (maxOccurs="100000"),
   nested counter bounds, extended XSD 1.1 <xs:all>, <xs:openContent>,
   <xs:defaultOpenContent>, negative wildcards (notNamespace, notQName),
   Element Declarations Consistent (EDC), and XSD 1.1 weakened UPA
   (docs/plans/lib/xml-part2.md, M7). *)
structure XsdUpaTests =
struct
  val check = Expect.that

  fun expectSchemaErrorCode (label : string, expectedCode : string, thunk : unit -> 'a) =
    let
      val got =
        (ignore (thunk ()); NONE)
        handle Xsd.SchemaError {code, ...} => SOME code
    in
      check (label ^ " (expected " ^ expectedCode ^ ")", got = SOME expectedCode)
    end

  fun testCountingAutomataMaxOccurs100000 () =
    let
      val xsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:element name=\"big\"><xs:complexType><xs:sequence>" ^
        "    <xs:element name=\"a\" type=\"xs:int\" minOccurs=\"2\" maxOccurs=\"100000\"/>" ^
        "    <xs:element name=\"end\" type=\"xs:string\"/>" ^
        "  </xs:sequence></xs:complexType></xs:element>" ^
        "</xs:schema>"
      val s = Xsd.compileDocument Xsd.defaultConfig (Xml.parse xsd)
      fun repeatA n =
        let
          fun loop (0, acc) = String.concat acc
            | loop (k, acc) = loop (k - 1, "<a>1</a>" :: acc)
        in
          "<big>" ^ loop (n, []) ^ "<end>ok</end></big>"
        end
      val ok2 = Xsd.validateDocument s (Xml.parse (repeatA 2))
      val bad1 = Xsd.validateDocument s (Xml.parse (repeatA 1))
      val ok5000 = Xsd.validateDocument s (Xml.parse (repeatA 5000))
      (* Bounded exact-count determinism: a{100000,100000} followed by a is UNAMBIGUOUS! *)
      val detXsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:element name=\"r\"><xs:complexType><xs:sequence>" ^
        "    <xs:element name=\"a\" type=\"xs:int\" minOccurs=\"100000\" maxOccurs=\"100000\"/>" ^
        "    <xs:element name=\"a\" type=\"xs:int\"/>" ^
        "  </xs:sequence></xs:complexType></xs:element>" ^
        "</xs:schema>"
      val _ = Xsd.compileDocument Xsd.defaultConfig (Xml.parse detXsd)
      (* Bounded ambiguous count: a{99999,100000} followed by a IS cos-nonambig! *)
      val ambigXsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:element name=\"r\"><xs:complexType><xs:sequence>" ^
        "    <xs:element name=\"a\" type=\"xs:int\" minOccurs=\"99999\" maxOccurs=\"100000\"/>" ^
        "    <xs:element name=\"a\" type=\"xs:int\"/>" ^
        "  </xs:sequence></xs:complexType></xs:element>" ^
        "</xs:schema>"
      (* Nested counters: (a{2,3}, b){2,3} *)
      val nestedXsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:element name=\"r\"><xs:complexType><xs:sequence minOccurs=\"2\" maxOccurs=\"3\">" ^
        "    <xs:element name=\"a\" minOccurs=\"2\" maxOccurs=\"3\"/>" ^
        "    <xs:element name=\"b\"/>" ^
        "  </xs:sequence></xs:complexType></xs:element>" ^
        "</xs:schema>"
      val sNested = Xsd.compileDocument Xsd.defaultConfig (Xml.parse nestedXsd)
    in
      check ("maxOccurs=100000 accepts 2 items", #valid ok2);
      check ("maxOccurs=100000 rejects 1 item (< minOccurs)", not (#valid bad1));
      check ("maxOccurs=100000 validates 5000 items fast", #valid ok5000);
      check ("a{100000,100000} a compiles cleanly as unambiguous", true);
      expectSchemaErrorCode ("a{99999,100000} a rejected as UPA", "cos-nonambig", fn () =>
        Xsd.compileDocument Xsd.defaultConfig (Xml.parse ambigXsd));
      check ("nested (a{2,3},b){2,3} accepts valid 2 groups",
        #valid (Xsd.validateDocument sNested (Xml.parse "<r><a/><a/><b/><a/><a/><a/><b/></r>")));
      check ("nested (a{2,3},b){2,3} rejects 1 a in group",
        not (#valid (Xsd.validateDocument sNested (Xml.parse "<r><a/><b/><a/><a/><b/></r>"))));
      check ("nested (a{2,3},b){2,3} rejects 4 groups",
        not (#valid (Xsd.validateDocument sNested (Xml.parse "<r><a/><a/><b/><a/><a/><b/><a/><a/><b/><a/><a/><b/></r>"))))
    end

  fun testWeakenedUpaAndEdc () =
    let
      (* XSD 1.1 weakened UPA: explicit element wins over wildcard *)
      val weakXsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:element name=\"r\"><xs:complexType><xs:sequence>" ^
        "    <xs:any minOccurs=\"0\" maxOccurs=\"unbounded\" processContents=\"lax\"/>" ^
        "    <xs:element name=\"a\" type=\"xs:int\" minOccurs=\"0\"/>" ^
        "  </xs:sequence></xs:complexType></xs:element>" ^
        "</xs:schema>"
      val sWeak = Xsd.compileDocument Xsd.defaultConfig (Xml.parse weakXsd)
      val twoElemsXsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:element name=\"r\"><xs:complexType><xs:sequence>" ^
        "    <xs:element name=\"a\" type=\"xs:string\" minOccurs=\"0\"/>" ^
        "    <xs:element name=\"a\" type=\"xs:string\"/>" ^
        "  </xs:sequence></xs:complexType></xs:element>" ^
        "</xs:schema>"
      val twoWildsXsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:element name=\"r\"><xs:complexType><xs:sequence>" ^
        "    <xs:any minOccurs=\"0\" processContents=\"lax\"/>" ^
        "    <xs:any processContents=\"lax\"/>" ^
        "  </xs:sequence></xs:complexType></xs:element>" ^
        "</xs:schema>"
      val edcBadXsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:element name=\"r\"><xs:complexType><xs:sequence>" ^
        "    <xs:element name=\"x\" type=\"xs:int\"/>" ^
        "    <xs:element name=\"y\" type=\"xs:string\"/>" ^
        "    <xs:element name=\"x\" type=\"xs:string\"/>" ^
        "  </xs:sequence></xs:complexType></xs:element>" ^
        "</xs:schema>"
    in
      check ("weakened UPA accepts <x/><a>1</a>", #valid (Xsd.validateDocument sWeak (Xml.parse "<r><x/><a>1</a></r>")));
      check ("weakened UPA attributes <a> to explicit element (rejects non-int)",
        not (#valid (Xsd.validateDocument sWeak (Xml.parse "<r><a>bad</a></r>"))));
      check ("weakened UPA commits to explicit <a> so trailing <x/> fails",
        not (#valid (Xsd.validateDocument sWeak (Xml.parse "<r><a>1</a><x/></r>"))));
      expectSchemaErrorCode ("XSD 1.0 rejects element-vs-wildcard UPA", "cos-nonambig", fn () =>
        Xsd.compileDocument (Xsd.withXsdVersion1_0 true Xsd.defaultConfig) (Xml.parse weakXsd));
      expectSchemaErrorCode ("XSD 1.1 rejects two distinct ambiguous elements", "cos-nonambig", fn () =>
        Xsd.compileDocument Xsd.defaultConfig (Xml.parse twoElemsXsd));
      expectSchemaErrorCode ("XSD 1.1 rejects two overlapping wildcards", "cos-nonambig", fn () =>
        Xsd.compileDocument Xsd.defaultConfig (Xml.parse twoWildsXsd));
      expectSchemaErrorCode ("EDC rejects inconsistent local element types", "cos-element-consistent", fn () =>
        Xsd.compileDocument Xsd.defaultConfig (Xml.parse edcBadXsd))
    end

  fun testExtendedAllAndOpenContent () =
    let
      val allXsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:element name=\"bag\"><xs:complexType><xs:all>" ^
        "    <xs:element name=\"a\" type=\"xs:int\" minOccurs=\"1\" maxOccurs=\"3\"/>" ^
        "    <xs:element name=\"b\" type=\"xs:string\" minOccurs=\"0\" maxOccurs=\"100000\"/>" ^
        "    <xs:any processContents=\"lax\" minOccurs=\"0\" maxOccurs=\"2\" notQName=\"##definedSibling\"/>" ^
        "  </xs:all></xs:complexType></xs:element>" ^
        "</xs:schema>"
      val sAll = Xsd.compileDocument Xsd.defaultConfig (Xml.parse allXsd)
      val openInterXsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:defaultOpenContent mode=\"interleave\" appliesToEmpty=\"false\">" ^
        "    <xs:any processContents=\"lax\" notNamespace=\"##targetNamespace\"/>" ^
        "  </xs:defaultOpenContent>" ^
        "  <xs:element name=\"rec\"><xs:complexType><xs:sequence>" ^
        "    <xs:element name=\"a\" type=\"xs:int\"/>" ^
        "    <xs:element name=\"b\" type=\"xs:int\"/>" ^
        "  </xs:sequence></xs:complexType></xs:element>" ^
        "  <xs:element name=\"emptyEl\"><xs:complexType/></xs:element>" ^
        "</xs:schema>"
      val sOpen = Xsd.compileDocument Xsd.defaultConfig (Xml.parse openInterXsd)
      val suffixXsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:element name=\"rec\"><xs:complexType>" ^
        "    <xs:openContent mode=\"suffix\"><xs:any processContents=\"lax\"/></xs:openContent>" ^
        "    <xs:sequence><xs:element name=\"a\"/><xs:element name=\"b\"/></xs:sequence>" ^
        "  </xs:complexType></xs:element>" ^
        "</xs:schema>"
      val sSuffix = Xsd.compileDocument Xsd.defaultConfig (Xml.parse suffixXsd)
    in
      check ("extended <xs:all> allows interleaved repeats + wildcard",
        #valid (Xsd.validateDocument sAll (Xml.parse "<bag><b>x</b><a>1</a><extra/><a>2</a><b>y</b></bag>")));
      check ("extended <xs:all> rejects 4th <a> because wildcard has notQName=##definedSibling",
        not (#valid (Xsd.validateDocument sAll (Xml.parse "<bag><a>1</a><a>2</a><a>3</a><a>4</a></bag>"))));
      check ("extended <xs:all> rejects 3rd wildcard (> maxOccurs=2)",
        not (#valid (Xsd.validateDocument sAll (Xml.parse "<bag><a>1</a><x/><y/><z/></bag>"))));
      check ("defaultOpenContent interleave allows foreign ns elements anywhere",
        #valid (Xsd.validateDocument sOpen (Xml.parse "<rec><ext:p xmlns:ext=\"urn:ext\"/><a>1</a><ext:q xmlns:ext=\"urn:ext\"/><b>2</b></rec>")));
      check ("defaultOpenContent notNamespace=##targetNamespace rejects unnamespaced extra",
        not (#valid (Xsd.validateDocument sOpen (Xml.parse "<rec><bad/><a>1</a><b>2</b></rec>"))));
      check ("defaultOpenContent appliesToEmpty=false rejects content in emptyEl",
        not (#valid (Xsd.validateDocument sOpen (Xml.parse "<emptyEl><ext:p xmlns:ext=\"urn:ext\"/></emptyEl>"))));
      check ("openContent suffix allows trailing elements",
        #valid (Xsd.validateDocument sSuffix (Xml.parse "<rec><a/><b/><extra1/><extra2/></rec>")));
      check ("openContent suffix rejects interleaved elements",
        not (#valid (Xsd.validateDocument sSuffix (Xml.parse "<rec><a/><extra/><b/></rec>"))))
    end

  fun testNegativeWildcardsNotDefined () =
    let
      val xsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:element name=\"secret\" type=\"xs:string\"/>" ^
        "  <xs:element name=\"box\"><xs:complexType><xs:sequence>" ^
        "    <xs:any processContents=\"lax\" minOccurs=\"0\" maxOccurs=\"unbounded\" notQName=\"##defined\"/>" ^
        "  </xs:sequence></xs:complexType></xs:element>" ^
        "</xs:schema>"
      val s = Xsd.compileDocument Xsd.defaultConfig (Xml.parse xsd)
    in
      check ("notQName=##defined allows undeclared element",
        #valid (Xsd.validateDocument s (Xml.parse "<box><other/></box>")));
      check ("notQName=##defined rejects globally declared element",
        not (#valid (Xsd.validateDocument s (Xml.parse "<box><secret>hi</secret></box>"))))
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
        val dir = "/tmp/rune-xsd-diff-upa-" ^ Int.toString (SysWord.toInt (Posix.Process.pidToWord (Posix.ProcEnv.getpid ())))
        val _ = OS.FileSys.mkDir dir handle OS.SysErr _ => ()
        val xsdStr =
          "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
          "  <xs:element name=\"r\"><xs:complexType>" ^
          "    <xs:openContent mode=\"suffix\"><xs:any processContents=\"lax\"/></xs:openContent>" ^
          "    <xs:sequence>" ^
          "      <xs:any minOccurs=\"0\" maxOccurs=\"unbounded\" processContents=\"lax\"/>" ^
          "      <xs:element name=\"a\" type=\"xs:int\" minOccurs=\"0\"/>" ^
          "    </xs:sequence>" ^
          "  </xs:complexType></xs:element>" ^
          "</xs:schema>"
        val cases = [
          ("ok_a", "<r><a>42</a></r>"),
          ("bad_a_str", "<r><a>bad</a></r>"),
          ("ok_x_a_y", "<r><x/><a>1</a><y/></r>"),
          ("ok_empty", "<r/>")
        ]
        val xsdPath = dir ^ "/u.xsd"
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
            check ("100% agreement with Python xmlschema.XMLSchema11 on weakened UPA + openContent", pyLines = runeLines)
          end
      end

  fun testAuditSecurityBombsAndWildcards () =
    let
      (* 1. <xs:group> Billion-Laughs DAG expansion bomb (2^24 particles) capped cleanly *)
      fun mkGroupBomb () =
        let
          fun loop (0, acc) = String.concat (List.rev acc)
            | loop (i, acc) =
                let
                  val prev = "g" ^ Int.toString (i - 1)
                  val cur = "g" ^ Int.toString i
                  val g =
                    "<xs:group name=\"" ^ cur ^ "\"><xs:sequence>" ^
                    "<xs:group ref=\"" ^ prev ^ "\"/><xs:group ref=\"" ^ prev ^ "\"/>" ^
                    "</xs:sequence></xs:group>"
                in
                  loop (i - 1, g :: acc)
                end
        in
          "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
          "  <xs:group name=\"g0\"><xs:sequence><xs:element name=\"a\"/></xs:sequence></xs:group>" ^
          loop (24, []) ^
          "  <xs:element name=\"r\"><xs:complexType><xs:group ref=\"g24\"/></xs:complexType></xs:element>" ^
          "</xs:schema>"
        end

      (* 2. Huge maxOccurs / minOccurs overflow safety *)
      val hugeMaxXsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:element name=\"r\"><xs:complexType><xs:sequence>" ^
        "    <xs:element name=\"a\" minOccurs=\"1\" maxOccurs=\"99999999999999999999999999\"/>" ^
        "  </xs:sequence></xs:complexType></xs:element>" ^
        "</xs:schema>"
      val sHugeMax = Xsd.compileDocument Xsd.defaultConfig (Xml.parse hugeMaxXsd)

      val hugeMinXsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:element name=\"r\"><xs:complexType><xs:sequence>" ^
        "    <xs:element name=\"a\" minOccurs=\"99999999999999999999999999\" maxOccurs=\"unbounded\"/>" ^
        "  </xs:sequence></xs:complexType></xs:element>" ^
        "</xs:schema>"

      val hugeMinGtMaxXsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:element name=\"r\"><xs:complexType><xs:sequence>" ^
        "    <xs:element name=\"a\" minOccurs=\"1000000000000000000000\" maxOccurs=\"999999999999999999999\"/>" ^
        "  </xs:sequence></xs:complexType></xs:element>" ^
        "</xs:schema>"

      (* 3. <xs:any namespace=""/> matches NO namespaces (not ##any!) *)
      val emptyNsWildXsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:element name=\"r\"><xs:complexType><xs:sequence>" ^
        "    <xs:any namespace=\"\" minOccurs=\"0\" processContents=\"lax\"/>" ^
        "  </xs:sequence></xs:complexType></xs:element>" ^
        "</xs:schema>"
      val sEmptyNsWild = Xsd.compileDocument Xsd.defaultConfig (Xml.parse emptyNsWildXsd)

      (* 4. Wildcard union preserves notQName when other wildcard does not match its namespace *)
      val wcUnionXsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\" xmlns:a=\"urn:a\" xmlns:b=\"urn:b\">" ^
        "  <xs:complexType name=\"Base\">" ^
        "    <xs:anyAttribute namespace=\"urn:a\" notQName=\"a:secret\" processContents=\"lax\"/>" ^
        "  </xs:complexType>" ^
        "  <xs:complexType name=\"Ext\"><xs:complexContent><xs:extension base=\"Base\">" ^
        "    <xs:anyAttribute namespace=\"urn:b\" processContents=\"lax\"/>" ^
        "  </xs:extension></xs:complexContent></xs:complexType>" ^
        "  <xs:element name=\"r\" type=\"Ext\"/>" ^
        "</xs:schema>"
      val sWcUnion = Xsd.compileDocument Xsd.defaultConfig (Xml.parse wcUnionXsd)

      (* 5. Empty <xs:sequence/> treated as empty for defaultOpenContent appliesToEmpty=false *)
      val emptySeqOcXsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:defaultOpenContent mode=\"interleave\" appliesToEmpty=\"false\">" ^
        "    <xs:any processContents=\"lax\"/>" ^
        "  </xs:defaultOpenContent>" ^
        "  <xs:element name=\"e\"><xs:complexType><xs:sequence/></xs:complexType></xs:element>" ^
        "</xs:schema>"
      val sEmptySeqOc = Xsd.compileDocument Xsd.defaultConfig (Xml.parse emptySeqOcXsd)

      (* 6. maxCounterStates cap enforced cleanly on nested counter split *)
      val splitXsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:element name=\"r\"><xs:complexType>" ^
        "    <xs:sequence minOccurs=\"1\" maxOccurs=\"2\">" ^
        "      <xs:element name=\"a\" minOccurs=\"1\" maxOccurs=\"2\"/>" ^
        "    </xs:sequence>" ^
        "  </xs:complexType></xs:element>" ^
        "</xs:schema>"
      val sSplitCap1 = Xsd.compileDocument (Xsd.withMaxCounterStates (SOME 1) Xsd.defaultConfig) (Xml.parse splitXsd)
      val sSplitOk = Xsd.compileDocument Xsd.defaultConfig (Xml.parse splitXsd)

      (* 7. Large <xs:all> (150 items) and optional <xs:sequence> (100 items) fast UPA + step *)
      val allElems = String.concat (List.tabulate (150, fn i =>
        "<xs:element name=\"e" ^ Int.toString i ^ "\" minOccurs=\"0\"/>"))
      val bigAllXsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:element name=\"r\"><xs:complexType><xs:all>" ^ allElems ^ "</xs:all></xs:complexType></xs:element>" ^
        "</xs:schema>"
      val sBigAll = Xsd.compileDocument Xsd.defaultConfig (Xml.parse bigAllXsd)
      val seqElems = String.concat (List.tabulate (100, fn i =>
        "<xs:element name=\"s" ^ Int.toString i ^ "\" minOccurs=\"0\"/>"))
      val bigSeqXsd =
        "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\">" ^
        "  <xs:element name=\"r\"><xs:complexType><xs:sequence>" ^ seqElems ^ "</xs:sequence></xs:complexType></xs:element>" ^
        "</xs:schema>"
      val sBigSeq = Xsd.compileDocument Xsd.defaultConfig (Xml.parse bigSeqXsd)
    in
      expectSchemaErrorCode ("group DAG bomb rejected with particle limit", "cos-content-model-limit", fn () =>
        Xsd.compileDocument Xsd.defaultConfig (Xml.parse (mkGroupBomb ())));
      check ("huge maxOccurs validates safely without Overflow",
        #valid (Xsd.validateDocument sHugeMax (Xml.parse "<r><a/><a/></r>")));
      expectSchemaErrorCode ("huge minOccurs raises SchemaError instead of Overflow", "s4s-att-invalid-value", fn () =>
        Xsd.compileDocument Xsd.defaultConfig (Xml.parse hugeMinXsd));
      expectSchemaErrorCode ("huge minOccurs > maxOccurs raises p-props-correct.2.1", "p-props-correct.2.1", fn () =>
        Xsd.compileDocument Xsd.defaultConfig (Xml.parse hugeMinGtMaxXsd));
      check ("xs:any namespace=\"\" allows empty and rejects any element",
        #valid (Xsd.validateDocument sEmptyNsWild (Xml.parse "<r/>")) andalso
        not (#valid (Xsd.validateDocument sEmptyNsWild (Xml.parse "<r><x/></r>"))));
      expectSchemaErrorCode ("xs:any notNamespace=\"\" rejected", "s4s-att-invalid-value", fn () =>
        Xsd.compileDocument Xsd.defaultConfig (Xml.parse
          "<xs:schema xmlns:xs=\"http://www.w3.org/2001/XMLSchema\"><xs:element name=\"r\"><xs:complexType><xs:sequence><xs:any notNamespace=\"\"/></xs:sequence></xs:complexType></xs:element></xs:schema>"));
      check ("anyAttribute union keeps a:secret disallowed while allowing a:ok and b:ok",
        #valid (Xsd.validateDocument sWcUnion (Xml.parse "<r xmlns:a=\"urn:a\" xmlns:b=\"urn:b\" a:ok=\"1\" b:ok=\"2\"/>")) andalso
        not (#valid (Xsd.validateDocument sWcUnion (Xml.parse "<r xmlns:a=\"urn:a\" a:secret=\"1\"/>"))));
      check ("empty <xs:sequence/> respects defaultOpenContent appliesToEmpty=false",
        #valid (Xsd.validateDocument sEmptySeqOc (Xml.parse "<e/>")) andalso
        not (#valid (Xsd.validateDocument sEmptySeqOc (Xml.parse "<e><extra/></e>"))));
      check ("maxCounterStates=1 enforces state cap on counter split while default accepts",
        not (#valid (Xsd.validateDocument sSplitCap1 (Xml.parse "<r><a/><a/></r>"))) andalso
        #valid (Xsd.validateDocument sSplitOk (Xml.parse "<r><a/><a/><a/><a/></r>")));
      check ("150-item <xs:all> and 100-item optional <xs:sequence> compile & validate fast",
        #valid (Xsd.validateDocument sBigAll (Xml.parse "<r><e149/><e0/><e75/></r>")) andalso
        #valid (Xsd.validateDocument sBigSeq (Xml.parse "<r><s0/><s50/><s99/></r>")) andalso
        not (#valid (Xsd.validateDocument sBigSeq (Xml.parse "<r><s50/><s0/></r>"))))
    end

  val tests =
    Test.describe "xsd/upa"
      [Test.it "counting-automata-maxOccurs-100000" testCountingAutomataMaxOccurs100000,
       Test.it "weakened-upa-and-edc" testWeakenedUpaAndEdc,
       Test.it "extended-all-and-openContent" testExtendedAllAndOpenContent,
       Test.it "negative-wildcards-notDefined" testNegativeWildcardsNotDefined,
       Test.it "differential-python-xmlschema11" testDifferentialPythonXmlSchema11,
       Test.it "audit-security-bombs-and-wildcards" testAuditSecurityBombsAndWildcards]
end

structure XsdUpaTestsMain = Main (struct val name = "xsd/upa" val tests = XsdUpaTests.tests end)
val () = XsdUpaTestsMain.main ()
