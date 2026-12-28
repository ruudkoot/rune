(* libraries: test/unit xml xdm xsd *)
(* Core unit tests for lib/relaxng: RngNameClass algebra, RngDatatype registry
   (builtin + XSD + custom), RngXml 28 elements + spans + annotations,
   22-step simplification, section 7.1-7.4 static restrictions, and Clark
   Brzozowski derivative validation (docs/plans/lib/relaxng.md, M2-M4, M8). *)
structure RelaxNgCoreTests =
struct
  structure NC = RngNameClass
  fun check msg b = Expect.that (msg, b)

  fun compilesOk (cfg, rng) =
    (ignore (RelaxNg.compileXmlString cfg rng); true)
    handle RelaxNg.SchemaError _ => false

  fun rejectsWithCode (cfg, rng, prefix) =
    (ignore (RelaxNg.compileXmlString cfg rng); false)
    handle RelaxNg.SchemaError {code, ...} => String.isPrefix prefix code

  fun testNameClassAlgebra () =
    let
      val a = NC.NcName {uri = "urn:a", localName = "x"}
      val b = NC.NcName {uri = "urn:b", localName = "x"}
      val nsA = NC.NcNsName "urn:a"
      val anyButNsA = NC.NcAnyNameExcept nsA
      val nsAButX = NC.NcNsNameExcept ("urn:a", a)
      val emptyNs = NC.NcNsNameExcept ("urn:a", nsA)
    in
      check "contains exact" (NC.contains (a, {uri = "urn:a", localName = "x"})
                              andalso not (NC.contains (a, {uri = "urn:b", localName = "x"})));
      check "contains except" (NC.contains (nsAButX, {uri = "urn:a", localName = "y"})
                               andalso not (NC.contains (nsAButX, {uri = "urn:a", localName = "x"})));
      check "overlap disjoint" (not (NC.overlap (nsA, anyButNsA))
                                andalso not (NC.overlap (a, nsAButX))
                                andalso not (NC.overlap (a, b)));
      check "overlap positive" (NC.overlap (nsA, a)
                                andalso NC.overlap (NC.NcAnyName, anyButNsA)
                                andalso NC.overlap (nsA, nsAButX));
      check "isInfinite" (NC.isInfinite NC.NcAnyName
                          andalso NC.isInfinite nsA
                          andalso NC.isInfinite anyButNsA
                          andalso NC.isInfinite nsAButX
                          andalso not (NC.isInfinite a)
                          andalso not (NC.isInfinite emptyNs));
      check "format" (NC.format a = "{urn:a}x" andalso NC.format NC.NcAnyName = "*")
    end

  fun testCustomDatatypeLibrary () =
    let
      val evenLib : RngDatatype.library = {
        uri = "urn:example:even",
        isKnownType = fn t => t = "evenInt",
        idKindOf = fn _ => RngDatatype.IdNone,
        isContextDependent = fn _ => false,
        checkParams = fn {params, ...} => if null params then Xsd.Ok () else Xsd.Err "no params",
        validate = fn _ => fn s =>
          (case Int.fromString s of
             SOME n => if n mod 2 = 0 then Xsd.Ok () else Xsd.Err "odd"
           | NONE => Xsd.Err "not int"),
        valueEqual = fn {value1, value2, ...} =>
          (case (Int.fromString value1, Int.fromString value2) of
             (SOME a, SOME b) => a = b
           | _ => false)
      }
      val cfg = RngConfig.withDatatypeLibrary evenLib RngConfig.default
      val s = RelaxNg.compileXmlString cfg
        "<element name='n' xmlns='http://relaxng.org/ns/structure/1.0' datatypeLibrary='urn:example:even'><data type='evenInt'/></element>"
    in
      check "custom evenInt accepts 42" (#valid (RelaxNg.validateString s "<n>42</n>"));
      check "custom evenInt rejects 43" (not (#valid (RelaxNg.validateString s "<n>43</n>")))
    end

  fun testSimplificationAndStaticRestrictions () =
    let
      val ns = "xmlns='http://relaxng.org/ns/structure/1.0'"
      val xsd = "datatypeLibrary='http://www.w3.org/2001/XMLSchema-datatypes'"
    in
      (* Section 4.8: <attribute name="x"/> defaults to ns="" *)
      let
        val s = RelaxNg.compileXmlString RngConfig.default
          ("<element name='a' ns='urn:doc' " ^ ns ^ "><attribute name='x'/><empty/></element>")
      in
        check "sec 4.8 unprefixed attr has ns=''" (#valid (RelaxNg.validateString s "<a xmlns='urn:doc' x='1'/>"));
        check "sec 4.8 rejects namespaced attr" (not (#valid (RelaxNg.validateString s "<a xmlns='urn:doc' xmlns:d='urn:doc' d:x='1'/>")))
      end;
      (* Section 4.4: untyped <value> uses token + datatypeLibrary="" even under xsd *)
      let
        val s = RelaxNg.compileXmlString RngConfig.default
          ("<element name='a' " ^ ns ^ " " ^ xsd ^ "><value>hello world</value></element>")
      in
        check "sec 4.4 untyped value collapses token ws" (#valid (RelaxNg.validateString s "<a>  hello   world  </a>"))
      end;
      (* Section 4.19: illegal non-element recursion rejected *)
      check "sec 4.19 non-elem recursion rejected"
        (rejectsWithCode (RngConfig.default,
          "<grammar " ^ ns ^ "><start><ref name='a'/></start><define name='a'><choice><ref name='b'/><element name='x'><empty/></element></choice></define><define name='b'><ref name='a'/></define></grammar>",
          "RNG-SIMP-RECUR"));
      (* Section 7.1 prohibited paths *)
      check "sec 7.1 start//empty rejected"
        (rejectsWithCode (RngConfig.default, "<empty " ^ ns ^ "/>", "RNG-SEC7.1"));
      check "sec 7.1 list//interleave rejected"
        (rejectsWithCode (RngConfig.default,
          "<element name='a' " ^ ns ^ "><list><interleave><value>x</value><value>y</value></interleave></list></element>",
          "RNG-SEC7.1"));
      check "sec 7.1 oneOrMore//group//attribute rejected"
        (rejectsWithCode (RngConfig.default,
          "<element name='a' " ^ ns ^ "><oneOrMore><group><attribute><anyName/></attribute><element name='b'><empty/></element></group></oneOrMore></element>",
          "RNG-SEC7.1"));
      (* Section 7.2 contentType *)
      check "sec 7.2 Simple + Complex in group rejected"
        (rejectsWithCode (RngConfig.default,
          "<element name='a' " ^ ns ^ " " ^ xsd ^ "><data type='int'/><element name='b'><empty/></element></element>",
          "RNG-SEC7.2"));
      (* Section 7.3 attribute restrictions *)
      check "sec 7.3 duplicate attr in group rejected"
        (rejectsWithCode (RngConfig.default,
          "<element name='a' " ^ ns ^ "><attribute name='x'/><attribute name='x'/></element>",
          "RNG-SEC7.3"));
      check "sec 7.3 nsName attr outside oneOrMore rejected"
        (rejectsWithCode (RngConfig.default,
          "<element name='a' " ^ ns ^ "><attribute><nsName ns='urn:a'/></attribute></element>",
          "RNG-SEC7.3"));
      check "sec 4.16 xmlns attr rejected"
        (rejectsWithCode (RngConfig.default,
          "<element name='a' " ^ ns ^ "><attribute name='xmlns'/></element>",
          "RNG-SEC4.16"));
      (* Section 7.4 interleave restrictions *)
      check "sec 7.4 overlapping elem in interleave rejected"
        (rejectsWithCode (RngConfig.default,
          "<element name='a' " ^ ns ^ "><interleave><element name='b'><empty/></element><element name='b'><empty/></element></interleave></element>",
          "RNG-SEC7.4"));
      check "sec 7.4 double text in interleave rejected"
        (rejectsWithCode (RngConfig.default,
          "<element name='a' " ^ ns ^ "><interleave><text/><text/></interleave></element>",
          "RNG-SEC7.4"))
    end

  fun testValidationFeaturesAndRecovery () =
    let
      val rng =
        "<grammar xmlns='http://relaxng.org/ns/structure/1.0' datatypeLibrary='http://www.w3.org/2001/XMLSchema-datatypes'>" ^
        "  <start><ref name='doc'/></start>" ^
        "  <define name='doc'>" ^
        "    <element name='doc'>" ^
        "      <interleave>" ^
        "        <element name='num'><data type='integer'><param name='minInclusive'>1</param><except><value type='integer'>13</value></except></data></element>" ^
        "        <element name='coords'><list><oneOrMore><data type='double'/></oneOrMore></list></element>" ^
        "        <optional><element name='mixed'><mixed><zeroOrMore><element name='b'><text/></element></zeroOrMore></mixed></element></optional>" ^
        "      </interleave>" ^
        "    </element>" ^
        "  </define>" ^
        "</grammar>"
      val s = RelaxNg.compileXmlString RngConfig.default rng
      (* Comment/PI splitting character content inside <num> and <coords>! *)
      val okXml = "<doc><coords>1.5 <!-- mid --> 2.5</coords><num>4<!-- c -->2</num><mixed>hi <b>bold</b>!</mixed></doc>"
      val badExcept = "<doc><coords>1.0</coords><num>13</num></doc>"
      val badMulti = "<doc><coords>abc</coords><num>notanint</num></doc>"
      val rOk = RelaxNg.validateString s okXml
      val rDoc = RelaxNg.validateDocument s (Xml.parse okXml)
      val rXdm = RelaxNg.validateXdmNode s (Xdm.fromDocument (Xml.parse okXml))
      val rExc = RelaxNg.validateString s badExcept
      val rMul = RelaxNg.validateString s badMulti
      val simpXml = Xml.toString (RelaxNg.simplifiedXml s)
    in
      check "interleave + list + comment coalescing valid (stream)" (#valid rOk);
      check "validateDocument parity" (#valid rDoc);
      check "validateXdmNode parity" (#valid rXdm);
      check "data/except rejects 13" (not (#valid rExc));
      check "multi-error recovery reports both errors" (not (#valid rMul) andalso length (#errors rMul) >= 2);
      check "simplifiedXml emits grammar" (String.isSubstring "<grammar" simpXml andalso String.isSubstring "<start>" simpXml)
    end

  fun testIncludeOverridesAndResolverDeny () =
    let
      val mainRng =
        "<grammar xmlns='http://relaxng.org/ns/structure/1.0'>" ^
        "  <include href='base.rng'>" ^
        "    <define name='val'><text/></define>" ^
        "  </include>" ^
        "</grammar>"
      val baseRng =
        "<grammar xmlns='http://relaxng.org/ns/structure/1.0'>" ^
        "  <start><element name='r'><ref name='val'/></element></start>" ^
        "  <define name='val'><empty/></define>" ^
        "</grammar>"
      val res = fn u =>
        if String.isSuffix "base.rng" u then SOME (RngConfig.ResolvedXml (Xml.parse baseRng))
        else NONE
      val cfgOk = RngConfig.withSchemaResolver res RngConfig.default
      val s = RelaxNg.compileXmlString cfgOk mainRng
    in
      check "default config denies external include"
        (rejectsWithCode (RngConfig.default, mainRng, "RNG-RESOLVE-DENY"));
      check "include override replaces define" (#valid (RelaxNg.validateString s "<r>overridden</r>"))
    end

  fun testSecurityAndHardening () =
    let
      val ns = "xmlns='http://relaxng.org/ns/structure/1.0'"
      val xsd = "datatypeLibrary='http://www.w3.org/2001/XMLSchema-datatypes'"
      val baseLim = RngConfig.defaultLimits
      (* 1. Canonical ACI mkChoice keeps ambiguous (a | (a, b))+ bounded under tight maxPatternNodes *)
      val ambigRng =
        "<element name='r' " ^ ns ^ "><oneOrMore><choice>" ^
        "<element name='a'><empty/></element>" ^
        "<group><element name='a'><empty/></element><element name='b'><empty/></element></group>" ^
        "</choice></oneOrMore></element>"
      val tightLim = {
        maxIncludeDepth = #maxIncludeDepth baseLim,
        maxPatternNodes = 128,
        maxMemoEntries = #maxMemoEntries baseLim,
        maxListTokens = #maxListTokens baseLim,
        maxTextBytes = #maxTextBytes baseLim,
        maxIdEntries = #maxIdEntries baseLim,
        maxErrors = #maxErrors baseLim
      }
      val sAmbig = RelaxNg.compileXmlString (RngConfig.withLimits tightLim RngConfig.default) ambigRng
      fun repStr (0, _) = ""
        | repStr (k, s) = s ^ repStr (k - 1, s)
      val longAmbigXml = "<r>" ^ repStr (60, "<a/><a/><b/>") ^ "</r>"
      (* 2. Pathological interleave hitting tiny maxPatternNodes reports RNG-LIMIT-STATES cleanly *)
      val interRng =
        "<element name='r' " ^ ns ^ "><interleave>" ^
        "<optional><element name='a'><empty/></element></optional>" ^
        "<optional><element name='b'><empty/></element></optional>" ^
        "<optional><element name='c'><empty/></element></optional>" ^
        "<optional><element name='d'><empty/></element></optional>" ^
        "<optional><element name='e'><empty/></element></optional>" ^
        "<optional><element name='f'><empty/></element></optional>" ^
        "<optional><element name='g'><empty/></element></optional>" ^
        "<optional><element name='h'><empty/></element></optional>" ^
        "</interleave></element>"
      val tinyLim = {
        maxIncludeDepth = #maxIncludeDepth baseLim,
        maxPatternNodes = 35,
        maxMemoEntries = #maxMemoEntries baseLim,
        maxListTokens = #maxListTokens baseLim,
        maxTextBytes = #maxTextBytes baseLim,
        maxIdEntries = #maxIdEntries baseLim,
        maxErrors = #maxErrors baseLim
      }
      val interHitLimit =
        let
          val sInter = RelaxNg.compileXmlString (RngConfig.withLimits tinyLim RngConfig.default) interRng
          val res = RelaxNg.validateString sInter "<r><a/><b/><c/><d/><e/><f/><g/><h/></r>"
        in
          not (#valid res) andalso List.exists (fn e => #code e = "RNG-LIMIT-STATES") (#errors res)
        end
        handle RelaxNg.SchemaError {code, ...} => code = "RNG-LIMIT-STATES"
      (* 3. Cyclic include & cyclic externalRef rejected with RNG-SIMP-CYCLE *)
      val cycIncA = "<grammar " ^ ns ^ "><include href='b.rng'/></grammar>"
      val cycIncB = "<grammar " ^ ns ^ "><include href='a.rng'/></grammar>"
      val cycRes = fn u =>
        if String.isSuffix "a.rng" u then SOME (RngConfig.ResolvedXml (Xml.parse cycIncA))
        else if String.isSuffix "b.rng" u then SOME (RngConfig.ResolvedXml (Xml.parse cycIncB))
        else NONE
      val cycCfg = RngConfig.withBaseUri (SOME "file:///a.rng") (RngConfig.withSchemaResolver cycRes RngConfig.default)
      val cycExtA = "<externalRef " ^ ns ^ " href='b.rng'/>"
      val cycExtB = "<externalRef " ^ ns ^ " href='a.rng'/>"
      val cycExtRes = fn u =>
        if String.isSuffix "a.rng" u then SOME (RngConfig.ResolvedXml (Xml.parse cycExtA))
        else if String.isSuffix "b.rng" u then SOME (RngConfig.ResolvedXml (Xml.parse cycExtB))
        else NONE
      val cycExtCfg = RngConfig.withBaseUri (SOME "file:///a.rng") (RngConfig.withSchemaResolver cycExtRes RngConfig.default)
      (* 4. withDirectoryResolver blocks traversal, percent-encoded traversal, non-file scheme, NUL *)
      val dirCfg = RngConfig.withDirectoryResolver "/tmp" RngConfig.default
      val dirRes = valOf (RngConfig.schemaResolverOf dirCfg)
      (* 5. <value type="NOTATION"> compiles without false compile-time failure *)
      val notRng = "<element name='r' " ^ ns ^ " " ^ xsd ^ "><value type='NOTATION'>n1</value></element>"
      (* 6. Fragmented comment-split text inside <value> coalesces in O(N) *)
      val fragText = repStr (300, "a<!--x-->")
      val fragRng = "<element name='r' " ^ ns ^ "><value type='string'>" ^ fragText ^ "</value></element>"
      val sFrag = RelaxNg.compileXmlString RngConfig.default fragRng
    in
      check "canonical ACI choice validates 180-elem ambiguous doc within 128 nodes"
        (#valid (RelaxNg.validateString sAmbig longAmbigXml));
      check "tiny maxPatternNodes triggers RNG-LIMIT-STATES cleanly" interHitLimit;
      check "cyclic include rejected with RNG-SIMP-CYCLE"
        (rejectsWithCode (cycCfg, cycIncA, "RNG-SIMP-CYCLE"));
      check "cyclic externalRef rejected with RNG-SIMP-CYCLE"
        (rejectsWithCode (cycExtCfg, cycExtA, "RNG-SIMP-CYCLE"));
      check "dir resolver rejects .." (not (isSome (dirRes "../etc/passwd")));
      check "dir resolver rejects %2e%2e" (not (isSome (dirRes "%2e%2e/etc/passwd")));
      check "dir resolver rejects http scheme" (not (isSome (dirRes "http://evil.example/a.rng")));
      check "dir resolver rejects NUL byte" (not (isSome (dirRes "file:///tmp/a\000.rng")));
      check "NOTATION value compiles cleanly" (compilesOk (RngConfig.default, notRng));
      check "fragmented <value> coalesces accurately"
        (#valid (RelaxNg.validateString sFrag ("<r>" ^ repStr (300, "a") ^ "</r>")))
    end

  val tests =
    Test.describe "relaxng/core"
      [Test.it "name-class-algebra" testNameClassAlgebra,
       Test.it "custom-datatype-library" testCustomDatatypeLibrary,
       Test.it "simplification-and-static-restrictions" testSimplificationAndStaticRestrictions,
       Test.it "validation-features-and-recovery" testValidationFeaturesAndRecovery,
       Test.it "include-overrides-and-resolver-deny" testIncludeOverridesAndResolverDeny,
       Test.it "security-and-hardening" testSecurityAndHardening]
end

structure RelaxNgCoreTestsMain = Main (struct val name = "relaxng/core" val tests = RelaxNgCoreTests.tests end)
val () = RelaxNgCoreTestsMain.main ()
