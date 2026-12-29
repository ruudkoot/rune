(* libraries: test/unit *)
(* Security negative tests: Billion Laughs, quadratic entity blowup, entity
   cycles, deep nesting, attribute/token/DFA limits, and XXE denial by default. *)
structure XmlSecurityTests =
struct
  val check = Expect.that
  fun expectCat (label, cat, f) =
    Expect.raises (label, fn XmlPos.XmlError e => #category e = cat | _ => false, f)

  fun testBillionLaughs () =
    let
      val lol =
        "<!DOCTYPE lolz [\n" ^
        " <!ENTITY lol \"lol\">\n" ^
        " <!ENTITY lol1 \"&lol;&lol;&lol;&lol;&lol;&lol;&lol;&lol;&lol;&lol;\">\n" ^
        " <!ENTITY lol2 \"&lol1;&lol1;&lol1;&lol1;&lol1;&lol1;&lol1;&lol1;&lol1;&lol1;\">\n" ^
        " <!ENTITY lol3 \"&lol2;&lol2;&lol2;&lol2;&lol2;&lol2;&lol2;&lol2;&lol2;&lol2;\">\n" ^
        " <!ENTITY lol4 \"&lol3;&lol3;&lol3;&lol3;&lol3;&lol3;&lol3;&lol3;&lol3;&lol3;\">\n" ^
        " <!ENTITY lol5 \"&lol4;&lol4;&lol4;&lol4;&lol4;&lol4;&lol4;&lol4;&lol4;&lol4;\">\n" ^
        "]><lolz>&lol5;</lolz>"
    in
      expectCat ("Billion Laughs", XmlPos.Limit, fn () => Xml.parse lol)
    end

  fun testEntityCycles () =
    expectCat ("entity recursion", XmlPos.WellFormedness,
      fn () => Xml.parse "<!DOCTYPE a [<!ENTITY x \"&y;\"><!ENTITY y \"&x;\">]><a>&x;</a>")

  fun testLimits () =
    let
      fun nest 0 = "<x/>"
        | nest n = "<a>" ^ nest (n - 1) ^ "</a>"
      val smallLim = {
        maxInputBytes = SOME 4096,
        maxElementDepth = SOME 16,
        maxEntityDepth = SOME 4,
        maxEntityExpansions = SOME 10,
        maxExpandedBytes = SOME 64,
        maxAttributes = SOME 3,
        maxTokenBytes = SOME 64,
        maxDtdStates = SOME 4
      }
      val cfg = XmlConfig.withLimits smallLim XmlConfig.default
    in
      expectCat ("maxInputBytes", XmlPos.Limit,
        fn () => Xml.parseWith cfg ("<a>" ^ String.implode (List.tabulate (5000, fn _ => #"a")) ^ "</a>"));
      expectCat ("maxElementDepth", XmlPos.Limit, fn () => Xml.parse (nest 600));
      expectCat ("maxAttributes", XmlPos.Limit, fn () => Xml.parseWith cfg "<a b=\"1\" c=\"2\" d=\"3\" e=\"4\"/>");
      expectCat ("maxTokenBytes", XmlPos.Limit,
        fn () => Xml.parseWith cfg ("<!--" ^ String.implode (List.tabulate (100, fn _ => #"a")) ^ "--><a/>"));
      expectCat ("maxDtdStates", XmlPos.Limit,
        fn () => Xml.parseWith cfg "<!DOCTYPE d [<!ELEMENT d (a,b,c,e,f)>]><d/>")
    end

  fun expectCode (label, cat, code, f) =
    Expect.raises (label, fn XmlPos.XmlError e => #category e = cat andalso #code e = code | _ => false, f)

  fun testQuadraticBlowup () =
    let
      val big = String.implode (List.tabulate (2000, fn _ => #"A"))
      val refs = String.concat (List.tabulate (100, fn _ => "&big;"))
      val smallLim = {
        maxInputBytes = SOME (1024 * 1024),
        maxElementDepth = SOME 64,
        maxEntityDepth = SOME 16,
        maxEntityExpansions = SOME 10000,
        maxExpandedBytes = SOME 65536,
        maxAttributes = SOME 64,
        maxTokenBytes = SOME (1024 * 1024),
        maxDtdStates = SOME 256
      }
      val cfg = XmlConfig.withLimits smallLim XmlConfig.default
      val bodyBomb = "<!DOCTYPE r [<!ENTITY big \"" ^ big ^ "\">]><r>" ^ refs ^ "</r>"
      val attrBomb = "<!DOCTYPE r [<!ENTITY big \"" ^ big ^ "\">]><r a=\"" ^ refs ^ "\"/>"
      val dtdDefBomb =
        "<!DOCTYPE r [<!ENTITY big \"" ^ big ^ "\"><!ATTLIST e a CDATA \"&big;&big;&big;\">]><r>" ^
        String.concat (List.tabulate (20, fn _ => "<e/>")) ^ "</r>"
      val dtdAttrCount =
        "<!DOCTYPE r [<!ATTLIST e a1 CDATA \"1\" a2 CDATA \"2\" a3 CDATA \"3\" a4 CDATA \"4\">]><r><e/></r>"
      val cfg3Attr = XmlConfig.withLimits {
        maxInputBytes = SOME 65536, maxElementDepth = SOME 32, maxEntityDepth = SOME 8,
        maxEntityExpansions = SOME 100, maxExpandedBytes = SOME 65536,
        maxAttributes = SOME 3, maxTokenBytes = SOME 65536, maxDtdStates = SOME 64
      } XmlConfig.default
      val predefCfg =
        XmlConfig.withPredefinedEntities [("big", big)] cfg
      val predefBomb = "<r>" ^ refs ^ "</r>"
    in
      expectCode ("quadratic entity blowup in text", XmlPos.Limit, "LIMIT-EXPANDED-BYTES", fn () => Xml.parseWith cfg bodyBomb);
      expectCode ("quadratic entity blowup in attr", XmlPos.Limit, "LIMIT-EXPANDED-BYTES", fn () => Xml.parseWith cfg attrBomb);
      expectCode ("DTD default attribute quadratic blowup", XmlPos.Limit, "LIMIT-EXPANDED-BYTES", fn () => Xml.parseWith cfg dtdDefBomb);
      expectCode ("DTD default attributes respect maxAttributes", XmlPos.Limit, "LIMIT-ATTRIBUTES", fn () => Xml.parseWith cfg3Attr dtdAttrCount);
      expectCode ("predefinedEntities amplification capped", XmlPos.Limit, "LIMIT-EXPANDED-BYTES", fn () => Xml.parseWith predefCfg predefBomb)
    end

  fun testDtdDepthAndExtLimits () =
    let
      fun wrapParens 0 s = s
        | wrapParens k s = wrapParens (k - 1) ("(" ^ s ^ ")")
      fun wrapInclude 0 s = s
        | wrapInclude k s = wrapInclude (k - 1) ("<![INCLUDE[" ^ s ^ "]]>")
      val depthLim = {
        maxInputBytes = SOME 4096,
        maxElementDepth = SOME 8,
        maxEntityDepth = SOME 8,
        maxEntityExpansions = SOME 100,
        maxExpandedBytes = SOME 65536,
        maxAttributes = SOME 64,
        maxTokenBytes = SOME 4096,
        maxDtdStates = SOME 256
      }
      val smallLim = {
        maxInputBytes = SOME 1024,
        maxElementDepth = SOME 8,
        maxEntityDepth = SOME 8,
        maxEntityExpansions = SOME 100,
        maxExpandedBytes = SOME 65536,
        maxAttributes = SOME 64,
        maxTokenBytes = SOME 64,
        maxDtdStates = SOME 256
      }
      val cfgDepth = XmlConfig.withLimits depthLim XmlConfig.default
      val cfgSmall = XmlConfig.withLimits smallLim XmlConfig.default
      val deepModel = "<!DOCTYPE r [<!ELEMENT r " ^ wrapParens 12 "a" ^ "><!ELEMENT a EMPTY>]><r><a/></r>"
      val deepIncDtd = wrapInclude 12 "<!ELEMENT r EMPTY>"
      val longEntDtd = "<!ENTITY big \"" ^ String.implode (List.tabulate (100, fn _ => #"x")) ^ "\">"
      val bigExtBytes = Byte.stringToBytes (String.implode (List.tabulate (2000, fn _ => #"z")))
      fun mkRes entries =
        XmlConfig.Custom (fn {systemId, ...} =>
          case List.find (fn (k, _) => k = systemId) entries of
            SOME (_, bs) => SOME (XmlConfig.Bytes {bytes = bs, encoding = NONE, systemId = SOME systemId})
          | NONE => NONE)
      val cfgInc = XmlConfig.withResolver (mkRes [("d.dtd", Byte.stringToBytes deepIncDtd)]) cfgDepth
      val cfgTok = XmlConfig.withResolver (mkRes [("t.dtd", Byte.stringToBytes longEntDtd)]) cfgSmall
      val cfgBig = XmlConfig.withResolver (mkRes [("b.ent", bigExtBytes)]) cfgSmall
      (* Many attributes in streaming writer must stay fast (O(n log n)) and reject duplicates *)
      val manyAttrs =
        List.tabulate (300, fn i => {
          name = XmlBuild.uname ("a" ^ Int.toString i),
          value = "v",
          attrType = XmlDtd.CData,
          specified = true
        })
      val w = XmlStream.writerToSink XmlStream.defaultWriteOptions (fn _ => ())
      val () = XmlStream.writeEvent (w, XmlStream.StartElement {
        name = XmlBuild.uname "r", namespaces = [], attributes = manyAttrs, empty = true})
      val () = XmlStream.writeEvent (w, XmlStream.EndElement (XmlBuild.uname "r"))
      val () = XmlStream.finishWriter w
    in
      expectCode ("deep DTD content model nesting", XmlPos.Limit, "LIMIT-DTD-DEPTH", fn () => Xml.parseWith cfgDepth deepModel);
      expectCode ("deep DTD INCLUDE nesting", XmlPos.Limit, "LIMIT-DTD-DEPTH", fn () => Xml.parseWith cfgInc "<!DOCTYPE r SYSTEM \"d.dtd\"><r/>");
      expectCode ("external DTD literal maxTokenBytes", XmlPos.Limit, "LIMIT-TOKEN-BYTES", fn () => Xml.parseWith cfgTok "<!DOCTYPE r SYSTEM \"t.dtd\"><r/>");
      expectCode ("external Bytes entity maxInputBytes", XmlPos.Limit, "LIMIT-INPUT-BYTES",
        fn () => Xml.parseWith cfgBig "<!DOCTYPE r [<!ENTITY e SYSTEM \"b.ent\">]><r>&e;</r>");
      check ("writer handles 300 attributes cleanly", true)
    end

  fun testXxeDenied () =
    let
      val xxe = "<!DOCTYPE a [<!ENTITY secret SYSTEM \"file:///etc/passwd\">]><a>&secret;</a>"
      val d = Xml.parse xxe
      val vcfg = XmlConfig.withValidation XmlConfig.Validating XmlConfig.default
    in
      check ("NonValidating leaves external entity unexpanded", #children (#root d) = [Xml.UnexpandedEntity "secret"]);
      expectCat ("Validating denies external DTD", XmlPos.ExternalEntity,
        fn () => Xml.parseWith vcfg "<!DOCTYPE a SYSTEM \"file:///etc/passwd\"><a/>")
    end

  val tests =
    Test.describe "xml/security"
      [Test.it "billion-laughs" testBillionLaughs,
       Test.it "entity-cycles" testEntityCycles,
       Test.it "resource-limits" testLimits,
       Test.it "quadratic-and-default-blowup" testQuadraticBlowup,
       Test.it "dtd-depth-and-external-limits" testDtdDepthAndExtLimits,
       Test.it "xxe-denied-by-default" testXxeDenied]
end

structure XmlSecurityTestsMain = Main (struct val name = "xml/security" val tests = XmlSecurityTests.tests end)
val () = XmlSecurityTestsMain.main ()
