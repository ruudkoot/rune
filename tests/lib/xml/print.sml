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

  fun testSerializerAndC14nRegressions () =
    let
      fun expectSer (label, f) =
        Expect.raises (label, fn XmlPos.XmlError e => #category e = XmlPos.Serialization | _ => false, f)

      (* Adjacent Text nodes forming "]]>" must escape '>' in write, writeFragment, and pretty *)
      val adjElem : Xml.element = {
        name = XmlBuild.uname "r", namespaces = [], attributes = [],
        children = [Xml.Text "]]", Xml.Text ">"]
      }
      val adjDoc = XmlBuild.doc adjElem
      val adjStr = Xml.toString adjDoc
      val adjFrag = Xml.writeFragment Xml.defaultWriteConfig XmlName.V1_0 [Xml.Text "]]", Xml.Text ">"]
      val adjPretty = Xml.pretty 40 adjDoc
      val () = check ("adjacent Text ]]+> escapes in toString",
        adjStr = "<r>]]&gt;</r>" andalso Xml.textContent (#root (Xml.parse adjStr)) = "]]>")
      val () = check ("adjacent Text ]]+> escapes in writeFragment", adjFrag = "]]&gt;")
      val () = check ("adjacent Text ]]+> escapes in pretty",
        Xml.textContent (#root (Xml.parse adjPretty)) = "]]>")

      (* XML 1.1 RestrictedChar rejected in comments and PIs *)
      val bad11CommentDoc : Xml.document = {
        version = XmlName.V1_1, encoding = NONE, standalone = NONE, baseUri = NONE,
        prolog = [], doctype = NONE,
        root = {name = XmlBuild.uname "r", namespaces = [], attributes = [], children = [Xml.Comment "a\001b"]},
        epilog = []
      }
      val bad11PiDoc : Xml.document = {
        version = XmlName.V1_1, encoding = NONE, standalone = NONE, baseUri = NONE,
        prolog = [], doctype = NONE,
        root = {name = XmlBuild.uname "r", namespaces = [], attributes = [],
                children = [Xml.PI {target = "p", data = "a\127b"}]},
        epilog = []
      }
      val () = expectSer ("XML 1.1 RestrictedChar in Comment rejected", fn () => Xml.toString bad11CommentDoc)
      val () = expectSer ("XML 1.1 RestrictedChar in PI rejected", fn () => Xml.toString bad11PiDoc)

      (* Invalid encoding name and DOCTYPE pubid rejected *)
      val badEncDoc : Xml.document = {
        version = XmlName.V1_0, encoding = SOME "UTF-8\"?>", standalone = NONE, baseUri = NONE,
        prolog = [], doctype = NONE, root = XmlBuild.el "r" [] [], epilog = []
      }
      val badPubDoc : Xml.document = {
        version = XmlName.V1_0, encoding = NONE, standalone = NONE, baseUri = NONE,
        prolog = [],
        doctype = SOME {name = "r", publicId = SOME "bad\tpubid", systemId = SOME "a.dtd", notations = [], unparsedEntities = []},
        root = XmlBuild.el "r" [] [], epilog = []
      }
      val () = expectSer ("invalid encoding name rejected by write", fn () => Xml.toString badEncDoc)
      val () = expectSer ("invalid encoding name rejected by pretty", fn () => Xml.pretty 40 badEncDoc)
      val () = expectSer ("invalid DOCTYPE pubid rejected by write", fn () => Xml.toString badPubDoc)

      (* Duplicate attribute rejected by pretty *)
      val dupAttrDoc = XmlBuild.doc {
        name = XmlBuild.uname "r", namespaces = [],
        attributes = [
          {name = XmlBuild.uname "k", value = "1", attrType = XmlDtd.CData, specified = true},
          {name = XmlBuild.uname "k", value = "2", attrType = XmlDtd.CData, specified = true}
        ],
        children = []
      }
      val () = expectSer ("duplicate attribute rejected by pretty", fn () => Xml.pretty 40 dupAttrDoc)

      (* writeBytes with ISO-8859-1 and ASCII emits encoding decl and escapes non-ASCII for ASCII *)
      val cafeDoc = Xml.parse "<r>caf\195\169</r>"
      val latinBytes = Xml.writeBytes (Xml.defaultWriteConfig, Encoding.Iso8859_1) cafeDoc
      val asciiBytes = Xml.writeBytes (Xml.defaultWriteConfig, Encoding.Ascii) cafeDoc
      val () = check ("writeBytes ISO-8859-1 round-trips",
        Xml.textContent (#root (Xml.parseBytes XmlConfig.default latinBytes)) = "caf\195\169")
      val () = check ("writeBytes ASCII escapes non-ASCII and round-trips",
        Xml.textContent (#root (Xml.parseBytes XmlConfig.default asciiBytes)) = "caf\195\169")

      (* XmlStream.writer rejects XmlDecl after Comment and duplicate Doctype, and escapes ASCII *)
      val () = expectSer ("writer rejects XmlDecl after Comment", fn () =>
        let val w = XmlStream.writerToSink XmlStream.defaultWriteOptions (fn _ => ())
        in XmlStream.writeEvent (w, XmlStream.Comment "hi");
           XmlStream.writeEvent (w, XmlStream.XmlDecl {version = XmlName.V1_0, encoding = NONE, standalone = NONE})
        end)
      val () = expectSer ("writer rejects duplicate Doctype", fn () =>
        let val w = XmlStream.writerToSink XmlStream.defaultWriteOptions (fn _ => ())
        in XmlStream.writeEvent (w, XmlStream.Doctype {name = "r", publicId = NONE, systemId = NONE, dtd = XmlDtd.empty});
           XmlStream.writeEvent (w, XmlStream.Doctype {name = "r", publicId = NONE, systemId = NONE, dtd = XmlDtd.empty})
        end)
      val asciiChunks = ref ([] : Word8Vector.vector list)
      val wAsc = XmlStream.writerToByteSink
        {version = XmlName.V1_0, writeXmlDecl = true, encoding = Encoding.Ascii, emptyElementSyntax = true}
        (fn sl => asciiChunks := Word8VectorSlice.vector sl :: !asciiChunks)
      val () = XmlStream.writeEvent (wAsc, XmlStream.StartElement {
        name = XmlBuild.uname "r", namespaces = [], attributes = [], empty = false})
      val () = XmlStream.writeEvent (wAsc, XmlStream.Characters {text = "caf\195\169", ignorable = false, cdata = false})
      val () = XmlStream.writeEvent (wAsc, XmlStream.EndElement (XmlBuild.uname "r"))
      val () = XmlStream.finishWriter wAsc
      val () = check ("streaming writer ASCII round-trips",
        Xml.textContent (#root (Xml.parseBytes XmlConfig.default (Word8Vector.concat (List.rev (!asciiChunks))))) = "caf\195\169")

      (* Oracle-verified W3C C14N / Exc-C14N cases (cross-checked against lxml 5.2.1) *)
      val d1 = Xml.parse "<root xmlns=\"http://def\"><p:mid xmlns:p=\"http://p\" xmlns=\"\"><leaf/></p:mid></root>"
      val () = check ("Exc-C14N default ns undeclare deferred to leaf",
        Xml.canonical (Xml.W3cExcC14n1_0 {withComments = false, inclusivePrefixes = []}) d1
        = "<root xmlns=\"http://def\"><p:mid xmlns:p=\"http://p\"><leaf xmlns=\"\"></leaf></p:mid></root>")
      val () = check ("Inc-C14N default ns undeclare on mid",
        Xml.canonical (Xml.W3cC14n1_0 {withComments = false}) d1
        = "<root xmlns=\"http://def\"><p:mid xmlns=\"\" xmlns:p=\"http://p\"><leaf></leaf></p:mid></root>")

      val d2 = Xml.parse "<p:root xmlns:p=\"http://p\" xmlns=\"http://def\"><p:child xmlns=\"\"><leaf/></p:child></p:root>"
      val () = check ("Exc-C14N inclusive #default",
        Xml.canonical (Xml.W3cExcC14n1_0 {withComments = false, inclusivePrefixes = ["#default"]}) d2
        = "<p:root xmlns=\"http://def\" xmlns:p=\"http://p\"><p:child xmlns=\"\"><leaf></leaf></p:child></p:root>")

      val d5 = Xml.parse "<r xmlns:a=\"http://b\" xmlns:b=\"http://a\" a:x=\"1\" b:x=\"2\" z=\"3\" a=\"4\" xml:lang=\"en\" xml:space=\"preserve\"/>"
      val () = check ("C14N attribute URI+localName sort order",
        Xml.canonical (Xml.W3cC14n1_0 {withComments = false}) d5
        = "<r xmlns:a=\"http://b\" xmlns:b=\"http://a\" a=\"4\" z=\"3\" b:x=\"2\" a:x=\"1\" xml:lang=\"en\" xml:space=\"preserve\"></r>")

      val d14 = Xml.parse "<p:a xmlns:p=\"http://p\"><b xmlns:p=\"http://p2\"><p:c/></b></p:a>"
      val () = check ("Exc-C14N rebinding across unused intermediate",
        Xml.canonical (Xml.W3cExcC14n1_0 {withComments = false, inclusivePrefixes = []}) d14
        = "<p:a xmlns:p=\"http://p\"><b><p:c xmlns:p=\"http://p2\"></p:c></b></p:a>")

      val d16 = Xml.parse "<a xmlns=\"http://a\"><p:b xmlns:p=\"http://p\" xmlns=\"http://b\"><c xmlns=\"http://a\"/></p:b></a>"
      val () = check ("Exc-C14N omits superfluous default ns restored to rendered ancestor",
        Xml.canonical (Xml.W3cExcC14n1_0 {withComments = false, inclusivePrefixes = []}) d16
        = "<a xmlns=\"http://a\"><p:b xmlns:p=\"http://p\"><c></c></p:b></a>")

      (* XML 1.1 prefix undeclaration preserved in C14N 1.1 and Exc-C14N with inclusivePrefixes *)
      val d11Undecl = Xml.parse "<?xml version=\"1.1\"?><a xmlns:p=\"http://p\"><b xmlns:p=\"\"/></a>"
      val () = check ("C14N 1.1 emits XML 1.1 prefix undeclaration",
        Xml.canonical (Xml.W3cC14n1_1 {withComments = false}) d11Undecl
        = "<a xmlns:p=\"http://p\"><b xmlns:p=\"\"></b></a>")
      val () = check ("Exc-C14N with inclusive prefix emits XML 1.1 prefix undeclaration",
        Xml.canonical (Xml.W3cExcC14n1_0 {withComments = false, inclusivePrefixes = ["p"]}) d11Undecl
        = "<a xmlns:p=\"http://p\"><b xmlns:p=\"\"></b></a>")

      (* canonicalNodes JamesClarkXmlTest uses James Clark escaping *)
      val () = check ("canonicalNodes JamesClarkXmlTest format",
        Xml.canonicalNodes (Xml.JamesClarkXmlTest, []) [Xml.Text "a\tb\nc\"d", Xml.PI {target = "p", data = ""}]
        = "a&#9;b&#10;c&quot;d<?p ?>")
    in () end

  val tests =
    Test.describe "xml/print"
      [Test.it "lossless-roundtrip" testLossless,
       Test.it "pretty-safety" testPrettySafety,
       Test.it "canonical-forms" testCanonical,
       Test.it "exc-c14n-and-bytes" testExcCanonicalAndBytes,
       Test.it "serializer-and-c14n-regressions" testSerializerAndC14nRegressions]
end

structure XmlPrintTestsMain = Main (struct val name = "xml/print" val tests = XmlPrintTests.tests end)
val () = XmlPrintTestsMain.main ()
