(* libraries: test/unit encoding *)
(* Curated offline regression suite capturing subtle W3C xmlts20130923
   conformance cases verified in M9 (2,240/2,240 pass). *)
structure XmlConformanceTests =
struct
  val check = Expect.that
  val vcfg = XmlConfig.withValidation XmlConfig.Validating XmlConfig.default
  fun expectCat (label, cat, f) =
    Expect.raises (label, fn XmlPos.XmlError e => #category e = cat | _ => false, f)

  fun testXml10Subtle () =
    let
      (* valid-sa-110: &#13;&#10; inside internal entity normalizes to TWO spaces in attr *)
      val d110 = Xml.parse "<!DOCTYPE doc [<!ELEMENT doc (#PCDATA)><!ENTITY e \"&#13;&#10;\"><!ATTLIST doc a CDATA #IMPLIED>]><doc a=\"x&e;y\"></doc>"
      val () = check ("valid-sa-110 two spaces", Xml.canonical Xml.JamesClarkXmlTest d110 = "<doc a=\"x  y\"></doc>")

      (* valid-sa-070: PE declaration and top-level PE ref in internal subset *)
      val d070 = Xml.parseWith vcfg "<!DOCTYPE doc [<!ENTITY % e \"<!ELEMENT doc (#PCDATA)>\">%e;]><doc/>"
      val () = check ("valid-sa-070", #localName (#name (#root d070)) = "doc")

      (* notation01: PubidLiteral whitespace normalization *)
      val dNot = Xml.parse "<!DOCTYPE test [<!NOTATION GIF PUBLIC '+//A\n   B//EN'>]><test/>"
      val () = check ("notation01 pubid norm",
        Xml.canonical Xml.JamesClarkXmlTest dNot = "<!DOCTYPE test [\n<!NOTATION GIF PUBLIC '+//A B//EN'>\n]>\n<test></test>")

      (* E9a / E06i: unused ATTLIST ENTITY default referencing undeclared unparsed entity *)
      val dE9a = Xml.parseWith vcfg
        "<!DOCTYPE foo [<!ELEMENT foo ANY><!NOTATION g SYSTEM \"x\"><!ENTITY dec SYSTEM \"y\" NDATA g><!ATTLIST foo bar ENTITY \"undeclared\">]><foo bar=\"dec\"/>"
      val () = check ("rmt-e2e-9a unused ENTITY default valid", #localName (#name (#root dE9a)) = "foo")

      (* E15a: empty entity reference inside EMPTY element is invalid *)
      val () = expectCat ("rmt-e2e-15a empty entity in EMPTY", XmlPos.Validity,
        fn () => Xml.parseWith vcfg "<!DOCTYPE foo [<!ELEMENT foo EMPTY><!ENTITY empty \"\">]><foo>&empty;</foo>")

      (* E13: internal PE ref downgrades undeclared GE from WFC to VC in non-standalone doc *)
      val dE13 = Xml.parse "<!DOCTYPE foo [<!ENTITY % pe \"<!ENTITY e1 't'>\">%pe;<!ELEMENT foo ANY>]><foo>&e2;</foo>"
      val () = check ("rmt-e3e-13 unexpanded in NonValidating", #children (#root dE13) = [Xml.UnexpandedEntity "e2"])
      val () = expectCat ("rmt-e3e-13 invalid in Validating", XmlPos.Validity,
        fn () => Xml.parseWith vcfg "<!DOCTYPE foo [<!ENTITY % pe \"<!ENTITY e1 't'>\">%pe;<!ELEMENT foo ANY>]><foo>&e2;</foo>")

      (* hst-bh-001..004: >64-bit charref overflow rejected cleanly without Overflow exn *)
      val () = expectCat ("hst-bh-003 huge decimal charref", XmlPos.WellFormedness,
        fn () => Xml.parse "<a/>" before ignore (Xml.parse "<a>&#999999999999999999999999;</a>"))
      val () = expectCat ("hst-bh-004 huge hex charref", XmlPos.WellFormedness,
        fn () => Xml.parse "<a>&#xFFFFFFFFFFFFFFFFFFFF;</a>")

      (* hst-bh-006: undeclared xmlns:foo fails validation *)
      val () = expectCat ("hst-bh-006 undeclared xmlns:foo", XmlPos.Validity,
        fn () => Xml.parseWith vcfg "<!DOCTYPE a [<!ELEMENT a EMPTY>]><a xmlns:foo=\"urn:x\"/>")
    in () end

  fun testPeNestingAndXml11Ext () =
    let
      fun mkRes entries =
        XmlConfig.Custom (fn {systemId, ...} =>
          case List.find (fn (k, _) => k = systemId) entries of
            SOME (_, v) => SOME (XmlConfig.Bytes {bytes = Byte.stringToBytes v, encoding = NONE, systemId = SOME systemId})
          | NONE => NONE)

      (* ibm49i01: improper PE group nesting across two different PEs at same depth *)
      val cfg49 = XmlConfig.withResolver (mkRes [("d.dtd", "<!ELEMENT a EMPTY><!ELEMENT b EMPTY><!ELEMENT c EMPTY><!ENTITY % c1 \"(a|b\"><!ENTITY % c2 \"|c)\"><!ELEMENT r %c1;%c2;>")]) vcfg
      val () = expectCat ("ibm49i01 VC: Proper Group/PE Nesting", XmlPos.Validity,
        fn () => Xml.parseWith cfg49 "<!DOCTYPE r SYSTEM \"d.dtd\"><r><a/></r>")

      (* not-wf-not-sa-009: WFC: PE Between Declarations across comment *)
      val cfg009 = XmlConfig.withResolver (mkRes [("e.ent", "<!ELEMENT doc EMPTY><!ENTITY % e \"<!--\">%e; -->")]) XmlConfig.default
      val () = expectCat ("not-wf-not-sa-009 WFC: PE Between Declarations", XmlPos.WellFormedness,
        fn () => Xml.parseWith cfg009 "<!DOCTYPE doc SYSTEM \"e.ent\"><doc/>")

      (* ibm62v01: comment ending at exact EOF of external DTD *)
      val cfg62 = XmlConfig.withResolver (mkRes [("d.dtd", "<!ELEMENT a EMPTY><!-- eof comment -->")]) vcfg
      val d62 = Xml.parseWith cfg62 "<!DOCTYPE a SYSTEM \"d.dtd\"><a/>"
      val () = check ("ibm62v01 comment at exact EOF", #localName (#name (#root d62)) = "a")

      (* ibm03v01: XML 1.1 CR+NEL in external entity normalizes to single LF *)
      val cfg03 = XmlConfig.withResolver (mkRes [("e.ent", "Data\r\194\133")]) vcfg
      val d03 = Xml.parseWith cfg03 "<?xml version=\"1.1\"?><!DOCTYPE doc [<!ELEMENT doc (#PCDATA)><!ENTITY e SYSTEM \"e.ent\">]><doc>&e;</doc>"
      val () = check ("ibm03v01 CR+NEL single LF", Xml.canonical Xml.JamesClarkXmlTest d03 = "<?xml version=\"1.1\"?><doc>Data&#10;</doc>")

      (* ibm77n02: raw C1 #x80 in version='1.0' external DTD inside XML 1.1 doc rejected *)
      val cfg77n = XmlConfig.withResolver (mkRes [("d.dtd", "<?xml version='1.0' encoding='UTF-8'?><!ELEMENT r EMPTY><!-- \194\128 -->")]) XmlConfig.default
      val () = expectCat ("ibm77n02 1.1 RestrictedChar in 1.0 external DTD", XmlPos.WellFormedness,
        fn () => Xml.parseWith cfg77n "<?xml version=\"1.1\"?><!DOCTYPE r SYSTEM \"d.dtd\"><r/>")

      (* ibm77v30: &#x1; inside external entity without version in XML 1.1 doc accepted *)
      val cfg77v = XmlConfig.withResolver (mkRes [("e.ent", "<?xml encoding='UTF-8'?>&#x0001;&#x007F;")]) vcfg
      val d77v = Xml.parseWith cfg77v "<?xml version=\"1.1\"?><!DOCTYPE doc [<!ELEMENT doc (#PCDATA)><!ENTITY e SYSTEM \"e.ent\">]><doc>&e;</doc>"
      val () = check ("ibm77v30 XML 1.1 charref in external entity",
        Xml.canonical Xml.JamesClarkXmlTest d77v = "<?xml version=\"1.1\"?><doc>&#1;&#127;</doc>")
    in () end

  fun testAuditRegressions () =
    let
      (* Reject SYSTEMFOO / PUBLICFOO / NDATAFOO prefix matches *)
      val () = expectCat ("reject SYSTEMFOO", XmlPos.WellFormedness,
        fn () => Xml.parse "<!DOCTYPE r SYSTEMFOO \"a.dtd\"><r/>")
      val () = expectCat ("reject PUBLICFOO", XmlPos.WellFormedness,
        fn () => Xml.parse "<!DOCTYPE r PUBLICFOO \"pub\" \"sys\"><r/>")
      val () = expectCat ("reject NDATAFOO", XmlPos.WellFormedness,
        fn () => Xml.parse "<!DOCTYPE r [<!ENTITY e SYSTEM \"x\" NDATAFOO gif>]><r/>")

      (* Empty CDATA forbidden in EMPTY and element-only ChildrenSpec under Validating *)
      val () = expectCat ("empty CDATA invalid in EMPTY", XmlPos.Validity,
        fn () => Xml.parseWith vcfg "<!DOCTYPE r [<!ELEMENT r EMPTY>]><r><![CDATA[]]></r>")
      val () = expectCat ("empty CDATA invalid in ChildrenSpec", XmlPos.Validity,
        fn () => Xml.parseWith vcfg "<!DOCTYPE r [<!ELEMENT r (a)><!ELEMENT a EMPTY>]><r><![CDATA[]]><a/></r>")

      (* Ignored duplicate ATTLIST ID decl does not trigger false VC-ONE-ID-PER-ELEM *)
      val dDupAtt = Xml.parseWith vcfg
        "<!DOCTYPE r [<!ELEMENT r EMPTY><!ATTLIST r a CDATA #IMPLIED><!ATTLIST r a ID #IMPLIED><!ATTLIST r b ID #IMPLIED>]><r a=\"123\" b=\"id1\"/>"
      val () = check ("ignored duplicate ATTLIST ID valid", #localName (#name (#root dDupAtt)) = "r")

      (* Namespaces 1.0 section 7: invalid QNames in DTD rejected when namespaces = true *)
      val () = expectCat ("DOCTYPE double colon under NS", XmlPos.Namespace,
        fn () => Xml.parse "<!DOCTYPE a:b:c><r/>")
      val () = expectCat ("ELEMENT double colon under NS", XmlPos.Namespace,
        fn () => Xml.parse "<!DOCTYPE r [<!ELEMENT a:b:c EMPTY>]><r/>")
      val () = expectCat ("ATTLIST leading colon under NS", XmlPos.Namespace,
        fn () => Xml.parse "<!DOCTYPE r [<!ATTLIST r :bad CDATA #IMPLIED>]><r/>")
      val noNsCfg = XmlConfig.withNamespaces false XmlConfig.default
      val dNoNs = Xml.parseWith noNsCfg "<!DOCTYPE a:b:c [<!ELEMENT a:b:c EMPTY>]><a:b:c/>"
      val () = check ("double colon allowed with namespaces = false", #localName (#name (#root dNoNs)) = "a:b:c")

      (* Unterminated literal inside external PE rejected cleanly *)
      fun mkBytesRes entries =
        XmlConfig.Custom (fn {systemId, ...} =>
          case List.find (fn (k, _, _) => k = systemId) entries of
            SOME (_, bs, encOpt) => SOME (XmlConfig.Bytes {bytes = bs, encoding = encOpt, systemId = SOME systemId})
          | NONE => NONE)
      val cfgBadPe = XmlConfig.withResolver
        (mkBytesRes [
          ("d.dtd", Byte.stringToBytes "<!ENTITY % q '\"unclosed'><!ELEMENT r EMPTY><!ATTLIST r a CDATA %q; \"tail\">", NONE),
          ("d2.dtd", Byte.stringToBytes "<!ENTITY % q '\"unclosed'><!ENTITY e SYSTEM %q; swallowed\">", NONE)
        ])
        XmlConfig.default
      val () = expectCat ("unterminated AttValue inside PE rejected", XmlPos.WellFormedness,
        fn () => Xml.parseWith cfgBadPe "<!DOCTYPE r SYSTEM \"d.dtd\"><r/>")
      val () = expectCat ("unterminated SystemLiteral inside PE rejected", XmlPos.WellFormedness,
        fn () => Xml.parseWith cfgBadPe "<!DOCTYPE r SYSTEM \"d2.dtd\"><r/>")

      (* Force1_1 permits XML 1.0 external entity per XML 1.1 section 4.3.4 *)
      val cfgF11 = XmlConfig.withVersionMode XmlConfig.Force1_1
        (XmlConfig.withResolver (mkBytesRes [("e.ent", Byte.stringToBytes "<?xml version=\"1.0\" encoding=\"UTF-8\"?>ok", NONE)]) XmlConfig.default)
      val dF11 = Xml.parseWith cfgF11 "<?xml version=\"1.1\"?><!DOCTYPE r [<!ENTITY e SYSTEM \"e.ent\">]><r>&e;</r>"
      val () = check ("Force1_1 allows XML 1.0 external entity", Xml.textContent (#root dF11) = "ok")

      (* ISO-8859-1 external entity starting with 0xFE 0xFF is valid Latin-1 text, not UTF-16 BOM *)
      val latinExt = Word8Vector.fromList [0wxFE, 0wxFF]
      val cfgLatin = XmlConfig.withResolver (mkBytesRes [("l.ent", latinExt, SOME Encoding.Iso8859_1)]) XmlConfig.default
      val dLatin = Xml.parseWith cfgLatin "<!DOCTYPE r [<!ENTITY e SYSTEM \"l.ent\">]><r>&e;</r>"
      val () = check ("ISO-8859-1 external entity starting with FE FF", Xml.textContent (#root dLatin) = "\195\190\195\191")

      (* Accurate line tracking on illegal character in chunk 2+ *)
      val d0 = XmlStream.pushDecoder XmlConfig.default
      val (_, d1) = XmlStream.feed (d0, Word8VectorSlice.full (Byte.stringToBytes "<a>\nline2\n"))
      val errLine =
        (ignore (XmlStream.feed (d1, Word8VectorSlice.full (Byte.stringToBytes "ok\001bad</a>"))); 0)
        handle XmlPos.XmlError e => #line (#startPos (#span e))
      val () = check ("chunk 2 illegal char reports line 3", errLine = 3)

      (* XmlDtd.stepDfa / isAcceptingDfa bounds safety *)
      val dfaRes = XmlDtd.compileGlushkov {maxStates = SOME 16, particle = XmlDtd.NameCp "a", nullableTok = NONE}
      val () =
        case dfaRes of
          XmlDtd.DfaOk dfa =>
            (check ("stepDfa out-of-range negative", XmlDtd.stepDfa (dfa, ~1, "a") = NONE);
             check ("stepDfa out-of-range high", XmlDtd.stepDfa (dfa, 99, "a") = NONE);
             check ("isAcceptingDfa out-of-range", not (XmlDtd.isAcceptingDfa (dfa, ~1)) andalso not (XmlDtd.isAcceptingDfa (dfa, 99))))
        | _ => Expect.fail "expected DfaOk"
    in () end

  val tests =
    Test.describe "xml/conformance"
      [Test.it "xml10-errata-and-eduni" testXml10Subtle,
       Test.it "pe-nesting-and-xml11-external" testPeNestingAndXml11Ext,
       Test.it "audit-conformance-regressions" testAuditRegressions]
end

structure XmlConformanceTestsMain = Main (struct val name = "xml/conformance" val tests = XmlConformanceTests.tests end)
val () = XmlConformanceTestsMain.main ()
