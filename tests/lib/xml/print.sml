(* libraries: test/unit encoding *)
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

  fun testExcCanonicalAndBytes () =
    let
      (* W3C Exclusive XML Canonicalization 1.0 example (xml-exc-c14n# section 2.2):
         outer <n0:local> declares xmlns:n0, xmlns:n1, xmlns:n2;
         inner <n1:elem2> visibly uses only n1 and n2 (via attribute), NOT n0,
         unless n0 is listed in inclusivePrefixes! *)
      val doc = Xml.parse
        "<n0:local xmlns:n0=\"http://a\" xmlns:n1=\"http://b\" xmlns:n2=\"http://c\"><n1:elem2 n2:attr=\"v\"><n1:inner/></n1:elem2></n0:local>"
      val cur = XmlCursor.fromDocument doc
      val elem2Cur = List.hd (XmlCursor.childElements cur)
      val elem2 = valOf (XmlCursor.currentElement elem2Cur)
      val inh = XmlCursor.inScopeNamespaces (valOf (XmlCursor.parent elem2Cur))
      val excDefault =
        Xml.canonicalElement (Xml.W3cExcC14n1_0 {withComments = false, inclusivePrefixes = []}, inh) elem2
      val excWithN0 =
        Xml.canonicalElement (Xml.W3cExcC14n1_0 {withComments = false, inclusivePrefixes = ["n0"]}, inh) elem2
      val inclSubtree =
        Xml.canonicalElement (Xml.W3cC14n1_0 {withComments = false}, inh) elem2
      (* Test writeBytes + parseChunks + writerToByteSink across UTF-8 and UTF-16LE *)
      val srcDoc = Xml.parse "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?><root a=\"1\"><child>hi</child></root>"
      val bytes16 = Xml.writeBytes ({writeXmlDecl = true, emptyElementSyntax = true, escapeNonAscii = false}, Encoding.Utf16LE) srcDoc
      val idxRef = ref 0
      fun next1Byte () =
        if !idxRef >= Word8Vector.length bytes16 then NONE
        else let val i = !idxRef in idxRef := i + 1; SOME (Word8VectorSlice.slice (bytes16, i, SOME 1)) end
      val reparsed16 = Xml.parseChunks XmlConfig.default next1Byte
      val chunksRev = ref ([] : Word8Vector.vector list)
      val sw = XmlStream.writerToByteSink
                 {version = XmlName.V1_0, writeXmlDecl = true, encoding = Encoding.Utf8, emptyElementSyntax = true}
                 (fn sl => chunksRev := Word8VectorSlice.vector sl :: !chunksRev)
      val () = XmlStream.writeEvent (sw, XmlStream.StartElement {
                 name = XmlBuild.uname "ok", namespaces = [], attributes = [], empty = true})
      val () = XmlStream.writeEvent (sw, XmlStream.EndElement (XmlBuild.uname "ok"))
      val () = XmlStream.finishWriter sw
      val streamedDoc = Xml.parseBytes XmlConfig.default (Word8Vector.concat (List.rev (!chunksRev)))
      val qDoc = Xml.parse "<r xmlns:p=\"urn:p\" k=\"1\" p:a=\"2\"><p:c>he</p:c><p:c>llo</p:c></r>"
    in
      check ("Exc-C14N omits unused n0 on subtree",
        excDefault = "<n1:elem2 xmlns:n1=\"http://b\" xmlns:n2=\"http://c\" n2:attr=\"v\"><n1:inner></n1:inner></n1:elem2>");
      check ("Exc-C14N inclusivePrefixes includes n0",
        excWithN0 = "<n1:elem2 xmlns:n0=\"http://a\" xmlns:n1=\"http://b\" xmlns:n2=\"http://c\" n2:attr=\"v\"><n1:inner></n1:inner></n1:elem2>");
      check ("Inclusive C14N includes all inherited namespaces on subtree",
        inclSubtree = "<n1:elem2 xmlns:n0=\"http://a\" xmlns:n1=\"http://b\" xmlns:n2=\"http://c\" n2:attr=\"v\"><n1:inner></n1:inner></n1:elem2>");
      check ("UTF-16LE writeBytes + 1-byte parseChunks roundtrip",
        Xml.textContent (#root reparsed16) = "hi" andalso Xml.attrVal (#root reparsed16, "a") = SOME "1");
      check ("writerToByteSink roundtrip",
        #localName (#name (#root streamedDoc)) = "ok");
      check ("Xml query helpers",
        Xml.attrVal (#root qDoc, "k") = SOME "1"
        andalso Xml.attrValQ (#root qDoc, {uri = SOME "urn:p", localName = "a"}) = SOME "2"
        andalso length (Xml.findChildren (#root qDoc, {uri = SOME "urn:p", localName = "c"})) = 2
        andalso Xml.textContent (#root qDoc) = "hello")
    end

  val tests =
    Test.describe "xml/print"
      [Test.it "lossless-roundtrip" testLossless,
       Test.it "pretty-safety" testPrettySafety,
       Test.it "canonical-forms" testCanonical,
       Test.it "exc-c14n-and-bytes" testExcCanonicalAndBytes]
end

structure XmlPrintTestsMain = Main (struct val name = "xml/print" val tests = XmlPrintTests.tests end)
val () = XmlPrintTestsMain.main ()
