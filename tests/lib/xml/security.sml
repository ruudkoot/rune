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
       Test.it "xxe-denied-by-default" testXxeDenied]
end

structure XmlSecurityTestsMain = Main (struct val name = "xml/security" val tests = XmlSecurityTests.tests end)
val () = XmlSecurityTestsMain.main ()
