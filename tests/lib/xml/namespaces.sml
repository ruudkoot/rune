(* libraries: test/unit uri *)
(* M5 tests: Namespaces 1.0 (3e) & 1.1 (2e), xml:* attributes, XML 1.1 §2.13
   full normalization checking. *)
structure XmlNamespacesTests =
struct
  val check = Expect.that
  fun expectCat (label, cat, f) =
    Expect.raises (label, fn XmlPos.XmlError e => #category e = cat | _ => false, f)

  fun testScoping () =
    let
      val doc = Xml.parse "<p:root a=\"1\" p:b=\"2\" xmlns=\"urn:def\" xmlns:p=\"urn:p\"><child c=\"3\"/></p:root>"
      val r = #root doc
      val a0 = List.nth (#attributes r, 0)
      val a1 = List.nth (#attributes r, 1)
    in
      check ("root uri", #uri (#name r) = SOME "urn:p");
      check ("root local", #localName (#name r) = "root");
      check ("root prefix", #prefix (#name r) = SOME "p");
      check ("ns count", List.length (#namespaces r) = 2);
      check ("attr count", List.length (#attributes r) = 2);
      check ("unprefixed attr has no ns", #uri (#name a0) = NONE andalso #localName (#name a0) = "a");
      check ("prefixed attr before xmlns:p resolves", #uri (#name a1) = SOME "urn:p" andalso #localName (#name a1) = "b");
      check ("child inherits default ns",
        case #children r of [Xml.Element ch] => #uri (#name ch) = SOME "urn:def" | _ => false)
    end

  fun testUndeclareAndReserved () =
    let
      val doc10 = Xml.parse "<a xmlns=\"urn:u\"><b xmlns=\"\"/></a>"
      val doc11 = Xml.parse "<?xml version=\"1.1\"?><a xmlns:p=\"urn:u\"><b xmlns:p=\"\"/></a>"
      val _ = Xml.parse "<a xmlns:xml=\"http://www.w3.org/XML/1998/namespace\" xml:lang=\"en\"/>"
      val _ = Xml.parse "<a xmlns=\"not a valid uri\"/>"
      val cfgUri = XmlConfig.withCheckNamespaceUris true XmlConfig.default
    in
      check ("default ns undeclare",
        case #children (#root doc10) of [Xml.Element b] => #uri (#name b) = NONE | _ => false);
      expectCat ("NS 1.0 forbids xmlns:p=\"\"", XmlPos.Namespace,
        fn () => Xml.parse "<a xmlns:p=\"urn:u\"><b xmlns:p=\"\"/></a>");
      check ("NS 1.1 accepts xmlns:p=\"\"", #version doc11 = XmlName.V1_1);
      expectCat ("NS 1.1 undeclared prefix fails on use", XmlPos.Namespace,
        fn () => Xml.parse "<?xml version=\"1.1\"?><a xmlns:p=\"urn:u\"><b xmlns:p=\"\"><p:c/></b></a>");
      expectCat ("xml wrong URI", XmlPos.Namespace,
        fn () => Xml.parse "<a xmlns:xml=\"urn:wrong\"/>");
      expectCat ("other bound to xml URI", XmlPos.Namespace,
        fn () => Xml.parse "<a xmlns:other=\"http://www.w3.org/XML/1998/namespace\"/>");
      expectCat ("declaring xmlns prefix", XmlPos.Namespace,
        fn () => Xml.parse "<a xmlns:xmlns=\"http://www.w3.org/2000/xmlns/\"/>");
      expectCat ("default ns bound to xmlns URI", XmlPos.Namespace,
        fn () => Xml.parse "<a xmlns=\"http://www.w3.org/2000/xmlns/\"/>");
      expectCat ("NSC: Attributes Unique", XmlPos.Namespace,
        fn () => Xml.parse "<a xmlns:p=\"urn:u\" xmlns:q=\"urn:u\" p:x=\"1\" q:x=\"2\"/>");
      expectCat ("colon in PI target", XmlPos.Namespace, fn () => Xml.parse "<?a:b?><doc/>");
      expectCat ("double colon in element", XmlPos.Namespace, fn () => Xml.parse "<a:b:c/>");
      expectCat ("strict namespace URI check", XmlPos.Namespace,
        fn () => Xml.parseWith cfgUri "<a xmlns=\"http://[::1\"/>")
    end

  fun testXmlIdAndNorm () =
    let
      val d = Xml.parse "<a xml:id=\"  my_id  \"/>"
      val dAttlist = Xml.parse "<!DOCTYPE a [<!ATTLIST a other CDATA \"x\">]><a xml:id=\"  id2  \"/>"
      val vcfg = XmlConfig.withValidation XmlConfig.Validating XmlConfig.default
      val dValidId = Xml.parseWith vcfg "<!DOCTYPE a [<!ELEMENT a EMPTY><!ATTLIST a xml:id ID #IMPLIED>]><a xml:id=\"ok1\"/>"
      val cfgNorm = XmlConfig.withCheckNormalization true XmlConfig.default
      val _ = Xml.parseWith cfgNorm "<?xml version=\"1.1\"?><a x=\"\195\169\">\195\169</a>"
    in
      check ("xml:id normalized and typed Id",
        case #attributes (#root d) of
          [a] => #value a = "my_id" andalso #attrType a = XmlDtd.Id
        | _ => false);
      check ("xml:id normalized when element has ATTLIST",
        Xml.attrValQ (#root dAttlist, {uri = SOME XmlName.xmlNamespace, localName = "id"}) = SOME "id2");
      check ("xml:id valid in Validating mode without double registration",
        Xml.attrValQ (#root dValidId, {uri = SOME XmlName.xmlNamespace, localName = "id"}) = SOME "ok1");
      expectCat ("xml:id declared CDATA in DTD rejected", XmlPos.Validity,
        fn () => Xml.parse "<!DOCTYPE a [<!ATTLIST a xml:id CDATA #IMPLIED>]><a xml:id=\"x1\"/>");
      expectCat ("duplicate xml:id with ATTLIST", XmlPos.Validity,
        fn () => Xml.parse "<!DOCTYPE a [<!ATTLIST b other CDATA \"x\">]><a><b xml:id=\"dup\"/><b xml:id=\"dup\"/></a>");
      expectCat ("duplicate xml:id", XmlPos.Validity,
        fn () => Xml.parse "<a><b xml:id=\"dup\"/><c xml:id=\"dup\"/></a>");
      expectCat ("non-NCName xml:id", XmlPos.Validity,
        fn () => Xml.parse "<a xml:id=\"123-bad\"/>");
      expectCat ("NFD text rejected under checkNormalization", XmlPos.Normalization,
        fn () => Xml.parseWith cfgNorm "<?xml version=\"1.1\"?><a>e\204\129</a>");
      expectCat ("composing char at start rejected", XmlPos.Normalization,
        fn () => Xml.parseWith cfgNorm "<?xml version=\"1.1\"?><a>\204\129</a>")
    end

  val tests =
    Test.describe "xml/namespaces"
      [Test.it "two-pass-scoping" testScoping,
       Test.it "undeclare-and-reserved" testUndeclareAndReserved,
       Test.it "xmlid-and-normalization" testXmlIdAndNorm]
end

structure XmlNamespacesTestsMain = Main (struct val name = "xml/namespaces" val tests = XmlNamespacesTests.tests end)
val () = XmlNamespacesTestsMain.main ()
