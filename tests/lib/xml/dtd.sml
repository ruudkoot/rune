(* libraries: test/unit entities *)
(* M6 tests: internal/external DTDs, W3cCatalog, Custom resolver, attribute
   normalization/defaulting, standalone checks, and Glushkov DFA validation. *)
structure XmlDtdTests =
struct
  val check = Expect.that
  fun expectCat (label, cat, f) =
    Expect.raises (label, fn XmlPos.XmlError e => #category e = cat | _ => false, f)

  val validCfg = XmlConfig.withValidation XmlConfig.Validating XmlConfig.default

  fun testInternalDtd () =
    let
      val xml =
        "<!DOCTYPE doc [\n" ^
        "  <!ENTITY greet \"hello &who;\">\n" ^
        "  <!ENTITY who \"world\">\n" ^
        "  <!ATTLIST doc cd CDATA \"def\" nm NMTOKEN #IMPLIED>\n" ^
        "]><doc nm=\"  a\t\n  b  \" raw=\"a\t\nb&#x9;&#xA;&#xD;\">&greet;</doc>"
      val d = Xml.parse xml
      val r = #root d
      fun findAttr k = List.find (fn a => #localName (#name a) = k) (#attributes r)
    in
      check ("nm collapsed", Option.map #value (findAttr "nm") = SOME "a b");
      check ("raw char refs preserved", Option.map #value (findAttr "raw") = SOME "a  b\t\n\r");
      check ("cd defaulted", Option.map (fn a => (#value a, #specified a)) (findAttr "cd") = SOME ("def", false));
      check ("nested entity expanded", #children r = [Xml.Text "hello world"])
    end

  fun testW3cCatalog () =
    let
      val xml =
        "<!DOCTYPE doc PUBLIC \"-//W3C//ENTITIES HTML MathML Set//EN//XML\" " ^
        "\"http://www.w3.org/2003/entities/2007/htmlmathml-f.ent\">" ^
        "<doc>&alpha;&nbsp;&fjlig;</doc>"
      val cfg = XmlConfig.withResolver XmlConfig.W3cCatalog XmlConfig.default
      val d = Xml.parseWith cfg xml
    in
      check ("W3C catalog entities", #children (#root d) = [Xml.Text "\206\177\194\160fj"])
    end

  fun testGlushkovAndValidation () =
    let
      val okDoc =
        "<!DOCTYPE doc [\n" ^
        "  <!ELEMENT doc (head, item+, tail?)>\n" ^
        "  <!ELEMENT head (#PCDATA)>\n" ^
        "  <!ELEMENT item EMPTY>\n" ^
        "  <!ATTLIST item id ID #REQUIRED ref IDREF #IMPLIED kind (a|b) \"a\" fixed CDATA #FIXED \"v\">\n" ^
        "  <!ELEMENT tail (#PCDATA | note)*>\n" ^
        "  <!ELEMENT note ANY>\n" ^
        "]><doc>\n  <head>hi</head>\n  <item id=\"i1\" ref=\"i2\"/>\n  <item id=\"i2\" kind=\"b\" fixed=\"v\"/>\n</doc>"
      val _ = Xml.parseWith validCfg okDoc
      val badOrder =
        "<!DOCTYPE doc [<!ELEMENT doc (head, item+)><!ELEMENT head EMPTY><!ELEMENT item EMPTY>]><doc><head/></doc>"
      val badIdRef =
        "<!DOCTYPE doc [<!ELEMENT doc EMPTY><!ATTLIST doc r IDREF #IMPLIED>]><doc r=\"missing\"/>"
      val ambig1 =
        "<!DOCTYPE doc [<!ELEMENT doc ((a, b) | (a, c))><!ELEMENT a EMPTY><!ELEMENT b EMPTY><!ELEMENT c EMPTY>]><doc><a/><b/></doc>"
      val ambig2 =
        "<!DOCTYPE doc [<!ELEMENT doc (a?, a)><!ELEMENT a EMPTY>]><doc><a/></doc>"
      val ambig3 =
        "<!DOCTYPE doc [<!ELEMENT doc ((a | b)*, a)><!ELEMENT a EMPTY><!ELEMENT b EMPTY>]><doc><a/></doc>"
      val badPeInt =
        "<!DOCTYPE doc [<!ENTITY % pe \"EMPTY\"><!ELEMENT doc %pe;>]><doc/>"
    in
      check ("valid doc accepted", true);
      expectCat ("missing required item", XmlPos.Validity, fn () => Xml.parseWith validCfg badOrder);
      expectCat ("dangling IDREF", XmlPos.Validity, fn () => Xml.parseWith validCfg badIdRef);
      expectCat ("ambiguous (a,b)|(a,c)", XmlPos.Validity, fn () => Xml.parseWith validCfg ambig1);
      expectCat ("ambiguous (a?,a)", XmlPos.Validity, fn () => Xml.parseWith validCfg ambig2);
      expectCat ("ambiguous (a|b)*,a", XmlPos.Validity, fn () => Xml.parseWith validCfg ambig3);
      expectCat ("PE in internal subset decl", XmlPos.WellFormedness, fn () => Xml.parse badPeInt)
    end

  fun testExternalSubset () =
    let
      val extDtd =
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n" ^
        "<!ENTITY % inc \"INCLUDE\">\n" ^
        "<!ENTITY % ign \"IGNORE\">\n" ^
        "<![%inc;[ <!ELEMENT doc (a)> <!ELEMENT a (#PCDATA)> ]]>\n" ^
        "<![%ign;[ <!ELEMENT doc EMPTY> ]]>\n"
      fun resolver ({systemId, ...} : XmlConfig.external_id) =
        if systemId = "test.dtd" then
          SOME (XmlConfig.Bytes {bytes = Byte.stringToBytes extDtd, encoding = NONE, systemId = SOME "test.dtd"})
        else if systemId = "v11.ent" then
          SOME (XmlConfig.Bytes {bytes = Byte.stringToBytes "<?xml version=\"1.1\" encoding=\"UTF-8\"?>hi", encoding = NONE, systemId = SOME "v11.ent"})
        else NONE
      val cfg = XmlConfig.withResolver (XmlConfig.Custom resolver) validCfg
      val d = Xml.parseWith cfg "<!DOCTYPE doc SYSTEM \"test.dtd\"><doc><a>ok</a></doc>"
      val cfg10 = XmlConfig.withResolver (XmlConfig.Custom resolver) XmlConfig.default
    in
      check ("external DTD with conditional sections", #localName (#name (#root d)) = "doc");
      expectCat ("1.0 doc rejects 1.1 external entity", XmlPos.WellFormedness,
        fn () => Xml.parseWith cfg10 "<!DOCTYPE doc [<!ENTITY ext SYSTEM \"v11.ent\">]><doc>&ext;</doc>")
    end

  val tests =
    Test.describe "xml/dtd"
      [Test.it "internal-dtd-and-normalization" testInternalDtd,
       Test.it "w3c-catalog" testW3cCatalog,
       Test.it "glushkov-and-validation" testGlushkovAndValidation,
       Test.it "external-subset-and-versions" testExternalSubset]
end

structure XmlDtdTestsMain = Main (struct val name = "xml/dtd" val tests = XmlDtdTests.tests end)
val () = XmlDtdTestsMain.main ()
