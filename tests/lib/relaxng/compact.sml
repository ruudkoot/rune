(* libraries: test/unit xml *)
(* Compact Syntax (ISO/IEC 19757-2 Annex C) tests: \x{H+} pre-lex escapes,
   declarations, quoted keywords, triple-quoted strings, ~ concatenation,
   ## doc comments, [...] and >> annotations, lib/pretty layout, and
   bidirectional .rng <-> .rnc semantic round-trips (docs/plans/lib/relaxng.md, M5, M8). *)
structure RelaxNgCompactTests =
struct
  fun check msg b = Expect.that (msg, b)

  fun testEscapesAndLiterals () =
    let
      (* \x{65}lement is keyword 'element'; \x{A} inside double-quoted literal is legal! *)
      val rnc =
        "\\x{65}lement root {\n" ^
        "  attribute a { \"hi\" ~ \" \" ~ \"there\" },\n" ^
        "  (element p { \"line1\\x{A}line2\" } | element q { \"\"\"multi\nline\"\"\" })\n" ^
        "}\n"
      val s = RelaxNg.compileCompactString RngConfig.default rnc
    in
      check "escaped keyword + ~ + \\x{A}" (#valid (RelaxNg.validateString s "<root a='hi there'><p>line1\nline2</p></root>"));
      check "triple-quoted literal" (#valid (RelaxNg.validateString s "<root a='hi there'><q>multi\nline</q></root>"));
      check "rejects wrong text" (not (#valid (RelaxNg.validateString s "<root a='hi there'><p>nope</p></root>")))
    end

  fun testNamespacesCombineAndAnnotations () =
    let
      val rnc =
        "default namespace = \"urn:demo\"\n" ^
        "namespace a = \"http://relaxng.org/ns/compatibility/annotations/1.0\"\n" ^
        "namespace ext = \"urn:ext\"\n" ^
        "## Root documentation block\n" ^
        "## spanning two lines.\n" ^
        "start = doc\n" ^
        "doc = element doc {\n" ^
        "  [ a:defaultValue = \"1\" ] attribute version { xsd:int }?,\n" ^
        "  item+\n" ^
        "}\n" ^
        "item |= element \\element { text } >> ext:note [ \"quoted keyword\" ]\n" ^
        "item |= element extra { xsd:decimal { minInclusive = \"0.0\" } }\n"
      val ast = RngCompact.parseString {baseUri = NONE} rnc
      val s = RelaxNg.compileAst RngConfig.default ast
      val xmlDoc = RngXml.toXmlDocument ast
      val sFromXml = RelaxNg.compileXmlDocument RngConfig.default xmlDoc
      val rnc2 = RngCompact.xmlToCompact xmlDoc
      val sRound = RelaxNg.compileCompactString RngConfig.default rnc2
      val good = "<doc xmlns='urn:demo' version='2'><element>ok</element><extra>3.5</extra></doc>"
      val bad = "<doc xmlns='urn:demo'><extra>-1.0</extra></doc>"
    in
      check "compact compiles & validates" (#valid (RelaxNg.validateString s good) andalso not (#valid (RelaxNg.validateString s bad)));
      check ".rnc -> .rng preserves semantics" (#valid (RelaxNg.validateString sFromXml good) andalso not (#valid (RelaxNg.validateString sFromXml bad)));
      check ".rnc -> .rng -> .rnc preserves semantics" (#valid (RelaxNg.validateString sRound good) andalso not (#valid (RelaxNg.validateString sRound bad)));
      check "doc comments preserved in pretty output" (String.isSubstring "## Root documentation block" rnc2)
    end

  fun testSyntaxRejections () =
    let
      fun rejects rnc =
        (ignore (RngCompact.parseString {baseUri = NONE} rnc); false)
        handle RelaxNg.SchemaError _ => true
    in
      check "mixed , and | without parens rejected"
        (rejects "element a { element b { empty }, element c { empty } | element d { empty } }");
      check "chained postfix ?? rejected"
        (rejects "element a { element b { empty }?? }");
      check "top-level >> rejected"
        (rejects "element a { empty } >> x[]");
      check "duplicate annotation attr rejected"
        (rejects "namespace e = \"urn:e\"\n[ e:k = \"1\" e:k = \"2\" ] element a { empty }");
      check "raw newline in single-quoted string rejected"
        (rejects "element a { \"bad\nline\" }");
      (* B17: malformed UTF-8 and invalid \x{...} scalar escapes rejected cleanly *)
      check "B17 rejects lone UTF-8 surrogate in raw input"
        (rejects "element \237\160\128 { empty }");
      check "B17 rejects > U+10FFFF UTF-8 sequence in raw input"
        (rejects "element \244\144\128\128 { empty }");
      check "B17 rejects truncated UTF-8 sequence in raw input"
        (rejects "element \195 { empty }");
      check "B17 rejects surrogate \\x{D800} escape"
        (rejects "element a { \"\\x{D800}\" }");
      check "B17 rejects > U+10FFFF \\x{110000} escape"
        (rejects "element a { \"\\x{110000}\" }")
    end

  fun testAnnexCAndRoundtripHardening () =
    let
      fun rejectsCode (rnc, want) =
        (ignore (RngCompact.parseString {baseUri = NONE} rnc); false)
        handle RelaxNg.SchemaError {code, ...} => code = want
      (* 1. Annex C §1: \xx{61} -> literal \x{61}, \xxx{61} -> literal \xx{61} *)
      val sEsc = RelaxNg.compileCompactString RngConfig.default
        "element r { \"\\xx{61}\" | \"\\xxx{61}\" }"
      val roundEscRnc = RngCompact.xmlToCompact (RngCompact.compactToXml {baseUri = NONE} "element r { \"\\xx{61}\" }")
      val sEscRound = RelaxNg.compileCompactString RngConfig.default roundEscRnc
      (* 2. Triple-quoted strings: escaped quotes, 4/5 trailing quotes, reject 6+ *)
      val sQ = RelaxNg.compileCompactString RngConfig.default
        ("element r { " ^
         "  element a { \"\"\"\\x{22}\\x{22}\\x{22}\"\"\" }, " ^
         "  element b { \"\"\"x\"\"\"\" }, " ^
         "  element c { \"\"\"y\"\"\"\"\" }, " ^
         "  element d { \"\\x{22}\\x{22}\" } " ^
         "}")
      (* 3. Deep nesting cap *)
      fun nestParens (0, inner) = inner
        | nestParens (k, inner) = "(" ^ nestParens (k - 1, inner) ^ ")"
      val deepRnc = "element r { " ^ nestParens (560, "empty") ^ " }"
      (* 4. xmlToCompact namespace round-trip for ns="", <nsName ns=""/>, and namespaced attr matching defaultNs *)
      val rngNs =
        "<grammar ns='urn:doc' xmlns='http://relaxng.org/ns/structure/1.0'>" ^
        "  <start><element name='root'>" ^
        "    <attribute name='ext' ns='urn:doc'/>" ^
        "    <element name='local' ns=''><empty/></element>" ^
        "    <element><nsName ns=''/><empty/></element>" ^
        "  </element></start>" ^
        "</grammar>"
      val rncNs = RngCompact.xmlToCompact (Xml.parse rngNs)
      val sNsRound = RelaxNg.compileCompactString RngConfig.default rncNs
      val okNsXml = "<root xmlns='urn:doc' xmlns:d='urn:doc' d:ext='1'><local xmlns=''/><anyloc xmlns=''/></root>"
      val badLocalNs = "<root xmlns='urn:doc' xmlns:d='urn:doc' d:ext='1'><local/><anyloc xmlns=''/></root>"
      val badNsName = "<root xmlns='urn:doc' xmlns:d='urn:doc' d:ext='1'><local xmlns=''/><other xmlns='urn:other'/></root>"
      val badAttrNs = "<root xmlns='urn:doc' ext='1'><local xmlns=''/><anyloc xmlns=''/></root>"
    in
      check "Annex C \\xx{61} yields literal \\x{61}"
        (#valid (RelaxNg.validateString sEsc "<r>\\x{61}</r>")
         andalso not (#valid (RelaxNg.validateString sEsc "<r>a</r>")));
      check "Annex C \\xxx{61} yields literal \\xx{61}"
        (#valid (RelaxNg.validateString sEsc "<r>\\xx{61}</r>"));
      check "pretty-printer preserves literal \\x{61} across round-trip"
        (#valid (RelaxNg.validateString sEscRound "<r>\\x{61}</r>")
         andalso not (#valid (RelaxNg.validateString sEscRound "<r>a</r>")));
      check "triple-quoted escaped quotes & 4/5 trailing quotes & escaped single-quoted"
        (#valid (RelaxNg.validateString sQ "<r><a>\"\"\"</a><b>x\"</b><c>y\"\"</c><d>\"\"</d></r>"));
      check "6 trailing unescaped quotes rejected"
        (rejectsCode ("element r { \"\"\"a\"\"\"\"\"\" }", "RNG-RNC-LEX"));
      check "raw NUL byte rejected"
        (rejectsCode ("element r { \"a\000b\" }", "RNG-RNC-CHAR"));
      check "raw U+FFFF rejected"
        (rejectsCode ("element r { \"\239\191\191\" }", "RNG-RNC-CHAR"));
      check "deep nesting (>512) rejected with RNG-LIMIT-DEPTH"
        (rejectsCode (deepRnc, "RNG-LIMIT-DEPTH"));
      check "xmlToCompact ns='' & nsName & attr-in-defNs valid round-trip"
        (#valid (RelaxNg.validateString sNsRound okNsXml));
      check "xmlToCompact preserves ns='' on local element"
        (not (#valid (RelaxNg.validateString sNsRound badLocalNs)));
      check "xmlToCompact preserves <nsName ns=''/> (not widened to *)"
        (not (#valid (RelaxNg.validateString sNsRound badNsName)));
      check "xmlToCompact preserves attribute ns matching defaultNs"
        (not (#valid (RelaxNg.validateString sNsRound badAttrNs)))
    end

  val tests =
    Test.describe "relaxng/compact"
      [Test.it "escapes-and-literals" testEscapesAndLiterals,
       Test.it "namespaces-combine-annotations-roundtrip" testNamespacesCombineAndAnnotations,
       Test.it "syntax-rejections" testSyntaxRejections,
       Test.it "annex-c-and-roundtrip-hardening" testAnnexCAndRoundtripHardening]
end

structure RelaxNgCompactTestsMain = Main (struct val name = "relaxng/compact" val tests = RelaxNgCompactTests.tests end)
val () = RelaxNgCompactTestsMain.main ()
