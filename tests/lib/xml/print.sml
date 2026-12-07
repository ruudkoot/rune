(* libraries: test/unit *)
(* M8 tests: lossless serialization, Pretty layout safety on mixed content and
   xml:space="preserve", James Clark canonical XML, and W3C C14N 1.0/1.1. *)
structure XmlPrintTests =
struct
  val check = Expect.that

  fun testLossless () =
    let
      val src10 = "<r a=\"x&#x9;y&#xA;z&#xD;w&quot;&lt;&amp;\">a &lt; b &amp; ]]&gt; end&#xD;</r>"
      val d10 = Xml.parse src10
      val src11 = "<?xml version=\"1.1\"?><r a=\"&#x1;&#x7F;&#x85;&#x2028;\">&#x1;&#x80;&#x85;&#x2028;</r>"
      val d11 = Xml.parse src11
    in
      check ("XML 1.0 lossless roundtrip", Xml.parse (Xml.toString d10) = d10);
      check ("XML 1.1 lossless roundtrip", Xml.parse (Xml.toString d11) = d11)
    end

  fun testPrettySafety () =
    let
      val mixed = Xml.parse "<doc><p>Hello <em>world</em>!</p><pre xml:space=\"preserve\">  <a>  x  </a>\n</pre><box><a/><b/></box></doc>"
      val out = Xml.pretty 40 mixed
      val reparsed = Xml.parse out
      val cur = XmlCursor.fromDocument reparsed
      val chs = XmlCursor.childElements cur
      val pEl = valOf (XmlCursor.currentElement (List.nth (chs, 0)))
      val preEl = valOf (XmlCursor.currentElement (List.nth (chs, 1)))
    in
      check ("mixed content preserved verbatim",
        #children pEl = [Xml.Text "Hello ", Xml.Element (XmlBuild.el "em" [] [XmlBuild.txt "world"]), Xml.Text "!"]);
      check ("xml:space=preserve preserved verbatim",
        #children preEl = [Xml.Text "  ", Xml.Element (XmlBuild.el "a" [] [XmlBuild.txt "  x  "]), Xml.Text "\n"]);
      check ("element-only indented", String.isSubstring "\n" out)
    end

  fun testCanonical () =
    let
      val doc = Xml.parse "<?xml version=\"1.0\"?><!-- c --><?pi?>\n<a b=\"2\" a=\"1&#x9;&#xA;\" xmlns:z=\"urn:z\" xmlns=\"urn:d\"><b xmlns=\"urn:d\" z:k=\"v\"/></a>"
      val jc = Xml.canonical Xml.JamesClarkXmlTest doc
      val c14nNoCom = Xml.canonical (Xml.W3cC14n1_0 {withComments = false}) doc
      val c14nWithCom = Xml.canonical (Xml.W3cC14n1_1 {withComments = true}) doc
    in
      check ("JamesClarkXmlTest",
        jc = "<?pi ?><a a=\"1&#9;&#10;\" b=\"2\" xmlns=\"urn:d\" xmlns:z=\"urn:z\"><b xmlns=\"urn:d\" z:k=\"v\"></b></a>");
      check ("W3C C14N 1.0 without comments",
        c14nNoCom = "<?pi?>\n<a xmlns=\"urn:d\" xmlns:z=\"urn:z\" a=\"1&#x9;&#xA;\" b=\"2\"><b z:k=\"v\"></b></a>");
      check ("W3C C14N 1.1 with comments",
        c14nWithCom = "<!-- c -->\n<?pi?>\n<a xmlns=\"urn:d\" xmlns:z=\"urn:z\" a=\"1&#x9;&#xA;\" b=\"2\"><b z:k=\"v\"></b></a>")
    end

  val tests =
    Test.describe "xml/print"
      [Test.it "lossless-roundtrip" testLossless,
       Test.it "pretty-safety" testPrettySafety,
       Test.it "canonical-forms" testCanonical]
end

structure XmlPrintTestsMain = Main (struct val name = "xml/print" val tests = XmlPrintTests.tests end)
val () = XmlPrintTestsMain.main ()
