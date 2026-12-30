(* libraries: test/unit encoding unicode xml sgml *)
(* TC2 Annex K WebSGML, ESIS, ISO/IEC 13673 RAST, and bidirectional lib/xml
   bridge test suite (docs/plans/lib/sgml.md, M11). *)
structure SgmlWebSgmlSuite =
struct
  val check = Expect.that

  fun testWebSgmlImplydefAndHexRefs () =
    let
      (* DTD-less WebSGML using IMPLYDEF DOCTYPE/ELEMENT/ATTLIST + NETENABL IMMEDNET + HCRO *)
      val src = "<doc lang=\"en\"><empty/><item id=\"a\">&#x41;&#x20AC; &amp; &lt;ok&gt;</item></doc>"
      val d = Sgml.parseWith SgmlConfig.webSgml src
      val () = check ("WebSGML case-sensitive root", #gi (Sgml.rootOf d) = "doc")
      val item = valOf (SgmlPath.findFirst (SgmlPath.parse "/doc/item") d)
      val () = check ("HCRO hex refs + syntax ENTITIES",
        Sgml.textContent item = "A\226\130\172 & <ok>")
      val () = check ("EMPTYNRM self-closing empty element",
        case SgmlPath.findFirst (SgmlPath.parse "/doc/empty") d of
          SOME e => null (#children e)
        | NONE => false)

      (* #ALL and #IMPLICIT attlists + multiple merged ATTLISTs + DATA attr *)
      val tc2Dtd =
        "<!DOCTYPE doc [\n" ^
        "<!NOTATION json SYSTEM \"application/json\">\n" ^
        "<!ELEMENT doc - - (a, b)>\n" ^
        "<!ELEMENT (a|b) - - (#PCDATA)>\n" ^
        "<!ATTLIST #ALL role CDATA \"generic\">\n" ^
        "<!ATTLIST a payload DATA json #IMPLIED>\n" ^
        "<!ATTLIST a x CDATA \"1\">\n" ^
        "<!ATTLIST a x CDATA \"ignored\" y CDATA \"2\">\n" ^
        "]><doc><a payload=\"{}\">hi</a><b>there</b></doc>"
      val dt = Sgml.parse tc2Dtd
      val ea = valOf (SgmlPath.findFirst (SgmlPath.parse "/doc/a") dt)
      val eb = valOf (SgmlPath.findFirst (SgmlPath.parse "/doc/b") dt)
      val () = check ("#ALL role defaulted on b", Sgml.attrOf (eb, "ROLE") = SOME "generic")
      val () = check ("merged ATTLIST first wins on x", Sgml.attrOf (ea, "X") = SOME "1")
      val () = check ("merged ATTLIST adds y", Sgml.attrOf (ea, "Y") = SOME "2")
      val () = check ("DATA notation attr value", Sgml.attrOf (ea, "PAYLOAD") = SOME "{}")
    in ()
    end

  fun testEsisRastAndXmlBridge () =
    let
      val src =
        "<!DOCTYPE doc [\n" ^
        "<!ELEMENT doc - - (p+, br?)>\n" ^
        "<!ELEMENT p - O (#PCDATA | em)*>\n" ^
        "<!ELEMENT em - - (#PCDATA)>\n" ^
        "<!ELEMENT br - O EMPTY>\n" ^
        "<!ATTLIST p id ID #IMPLIED class CDATA \"std\" mode (a|b) #IMPLIED>\n" ^
        "<!ENTITY eac SDATA \"[eacute]\">\n" ^
        "]>\n" ^
        "<doc><?target data><p id=\"p1\">Hello <em/world/&eac;\n" ^
        "line2<br></doc>"
      val d = Sgml.parse src
      val esis = Sgml.toEsis d
      val expectedEsis =
        "(DOC\n" ^
        "?target data\n" ^
        "AID TOKEN P1\n" ^
        "ACLASS CDATA std\n" ^
        "AMODE IMPLIED\n" ^
        "(P\n" ^
        "-Hello \n" ^
        "(EM\n" ^
        "-world\n" ^
        ")EM\n" ^
        "-\\|[eacute]\\|\\nline2\n" ^
        ")P\n" ^
        "(BR\n" ^
        ")BR\n" ^
        ")DOC\n" ^
        "C\n"
      val () = check ("ESIS exact match with onsgmls", esis = expectedEsis)

      val rast = Sgml.toRast d
      val expectedRast =
        "[DOC]\n" ^
        "[?\n" ^
        "|target data|\n" ^
        "]\n" ^
        "[P\n" ^
        "CLASS=\n" ^
        "!std!\n" ^
        "ID=\n" ^
        "!P1!\n" ^
        "MODE=\n" ^
        "#IMPLIED\n" ^
        "]\n" ^
        "|Hello |\n" ^
        "[EM]\n" ^
        "|world|\n" ^
        "[/EM]\n" ^
        "#SDATA-TEXT\n" ^
        "![eacute]!\n" ^
        "#END-SDATA\n" ^
        "#RE\n" ^
        "|line2|\n" ^
        "[/P]\n" ^
        "[BR]\n" ^
        "[/BR]\n" ^
        "[/DOC]\n"
      val () = check ("ISO/IEC 13673 RAST exact match with onsgmls -t", rast = expectedRast)

      (* ESIS parse round-trip *)
      val dFromEsis = Sgml.parseEsis esis
      val () = check ("parseEsis root GI", #gi (Sgml.rootOf dFromEsis) = "DOC")

      (* Bidirectional lib/xml bridge *)
      val xdoc = Sgml.toXml Sgml.defaultXmlBridgeConfig d
      val xstr = Xml.toString xdoc
      val () = check ("toXml maps SDATA eacute to UTF-8",
        String.isSubstring "\195\169" xstr)
      val xreparsed = Xml.parse xstr
      val backToSgml = Sgml.fromXml xreparsed
      val () = check ("fromXml preserves structure",
        #gi (Sgml.rootOf backToSgml) = "doc")

      (* XML 1.0 document parsed under SgmlConfig.xml10 *)
      val xmlSrc = "<!DOCTYPE a [<!ELEMENT a (b)><!ELEMENT b (#PCDATA)>]><a><b>hello\nworld</b></a>"
      val dXml = Sgml.parseWith SgmlConfig.xml10 xmlSrc
      val () = check ("xml10 KEEPRSRE keeps newlines",
        Sgml.textContent (valOf (SgmlPath.findFirst (SgmlPath.parse "/a/b") dXml)) = "hello\nworld")
    in ()
    end

  fun testEsisRastPrettyRegressions () =
    let
      (* ESIS octal escape for tab & attr newline + parseEsis round-trip & CRLF + validation *)
      val tabDoc = Sgml.parse "<!DOCTYPE d [<!ELEMENT d - - (#PCDATA)><!ATTLIST d a CDATA #IMPLIED>]><d a=\"x&#10;y&#9;z\">u\tv</d>"
      val esisTab = Sgml.toEsis tabDoc
      val () = check ("ESIS escapes attr LF as \\012 and tab as \\011",
        String.isSubstring "AA CDATA x\\012y\\011z\n" esisTab
        andalso String.isSubstring "-u\\011v\n" esisTab)
      val repTab = Sgml.parseEsis (String.translate (fn #"\n" => "\r\n" | c => String.str c) esisTab)
      val () = check ("parseEsis decodes octal escapes and CRLF",
        Sgml.attrOf (Sgml.rootOf repTab, "A") = SOME "x\ny\tz"
        andalso Sgml.textContent (Sgml.rootOf repTab) = "u\tv")
      val () = check ("parseEsis rejects mismatched end-tag",
        ((ignore (Sgml.parseEsis "(A\n)B\nC\n"); false) handle SgmlPos.SgmlError _ => true))
      val () = check ("parseEsis handles huge \\#9999... without Overflow",
        #gi (Sgml.rootOf (Sgml.parseEsis "(A\n-\\#9999999999999999999999999;ok\n)A\nC\n")) = "A")

      (* RAST UTF-8-safe wrapping at 60 chars (never splits multi-byte UTF-8) + attr #RS/#TAB *)
      val rastTab = Sgml.toRast tabDoc
      val () = check ("RAST emits #RS and #TAB in attribute value",
        String.isSubstring "!x!\n#RS\n!y!\n#TAB\n!z!\n" rastTab)
      val longUtf8 = String.concat (List.tabulate (40, fn _ => "a\195\169")) (* 80 chars, 120 bytes *)
      val u8Doc = Sgml.parse ("<!DOCTYPE d [<!ELEMENT d - - (#PCDATA)>]><d>" ^ longUtf8 ^ "</d>")
      val rastU8 = Sgml.toRast u8Doc
      val () = check ("RAST UTF-8 wrapping yields valid UTF-8", Utf8.isValid rastU8)

      (* Sgml.pretty preserves inline space between mixed-content elements *)
      val mixedSp = Sgml.parse
        "<!DOCTYPE p [<!ELEMENT p - - (#PCDATA | em)*><!ELEMENT em - - (#PCDATA)>]><p><em>a</em> <em>b</em></p>"
      val prettyOut = Sgml.pretty 60 mixedSp
      val () = check ("Sgml.pretty preserves inline space in mixed content",
        String.isSubstring "</EM> <EM>" prettyOut)

      (* Sgml.write escapes ]]> in text and rejects -- in comments *)
      val msTextDoc = SgmlBuild.doc (SgmlBuild.el "d" [] [SgmlBuild.txt "a]]>b"])
      val () = check ("Sgml.write escapes ]]>",
        not (String.isSubstring "]]>" (Sgml.toString msTextDoc)))
    in ()
    end

  val suite =
    Test.describe "sgml/websgml" [
      Test.it "websgml_implydef_and_tc2" testWebSgmlImplydefAndHexRefs,
      Test.it "esis_rast_and_xml_bridge" testEsisRastAndXmlBridge,
      Test.it "esis_rast_pretty_regressions" testEsisRastPrettyRegressions
    ]
end

structure SgmlWebSgmlMain = Main (struct val name = "sgml/websgml" val tests = SgmlWebSgmlSuite.suite end)
val () = SgmlWebSgmlMain.main ()
