(* libraries: test/unit xml uri *)
(* Unit tests for Xdm TinyTree nodes (docs/plans/lib/xml-part2.md, M4):
   fromDocument, single-pass fromStream with source spans, all 7 node kinds,
   O(1) identity and document order across same/distinct trees, all 13 axes
   including attribute/namespace axes, xml:base inheritance, DTD unparsed
   entities and ID/IDREF typing, constructive builders, copySubtree and PSVI. *)
structure XdmTreeTests =
struct
  val check = Expect.that

  fun tagOf n =
    case Xdm.nodeKind n of
      Xdm.DocumentNode => "#doc"
    | Xdm.ElementNode => #localName (valOf (Xdm.nodeName n))
    | Xdm.AttributeNode => "@" ^ #localName (valOf (Xdm.nodeName n))
    | Xdm.NamespaceNode => "ns:" ^ Option.getOpt (Xdm.nsPrefix n, "")
    | Xdm.TextNode => "#text:" ^ Xdm.stringValue n
    | Xdm.CommentNode => "#comment:" ^ Xdm.stringValue n
    | Xdm.PINode => "#pi:" ^ valOf (Xdm.piTarget n)

  fun testAxesAndOrder () =
    let
      val xmlStr = "<!--pro--><r xmlns:p=\"urn:p\"><a k=\"1\"><a1>hi</a1><a2/></a><b id=\"2\"><b1/></b><c/></r><?ep d?>"
      val docNode = Xdm.fromDocument (Xml.parse xmlStr)
      val docChildren = Xdm.children docNode
      val r = List.nth (docChildren, 1)
      val rChs = Xdm.children r
      val a = List.nth (rChs, 0)
      val b = List.nth (rChs, 1)
      val c = List.nth (rChs, 2)
      val aAttr = List.hd (Xdm.attributes a)
      val aNsNodes = Xdm.namespaceNodes a
      val a1 = List.nth (Xdm.children a, 0)
      val a1Text = List.hd (Xdm.children a1)
      val b1 = List.hd (Xdm.children b)
      val doc2 = Xdm.fromDocument (Xml.parse xmlStr)
    in
      check ("doc kind and parent", Xdm.nodeKind docNode = Xdm.DocumentNode andalso not (isSome (Xdm.parent docNode)));
      check ("doc children include prolog/epilog",
        List.map tagOf docChildren = ["#comment:pro", "r", "#pi:ep"]);
      check ("root from deep leaf", Xdm.sameNode (Xdm.root a1Text, docNode));
      check ("distinct trees not sameNode", not (Xdm.sameNode (docNode, doc2)));
      check ("compareOrder cross-tree antisymmetric",
        Xdm.compareOrder (docNode, doc2) = LESS andalso Xdm.compareOrder (doc2, docNode) = GREATER);
      check ("element < ns < attr < child",
        Xdm.compareOrder (a, List.hd aNsNodes) = LESS andalso
        Xdm.compareOrder (List.hd aNsNodes, aAttr) = LESS andalso
        Xdm.compareOrder (aAttr, a1) = LESS);
      check ("ancestors of b (doc order)", List.map tagOf (Xdm.ancestors b) = ["#doc", "r"]);
      check ("ancestors of aAttr", List.map tagOf (Xdm.ancestors aAttr) = ["#doc", "r", "a"]);
      check ("descendants of a", List.map tagOf (Xdm.descendants a) = ["a1", "#text:hi", "a2"]);
      check ("precedingSiblings of b", List.map tagOf (Xdm.precedingSiblings b) = ["a"]);
      check ("followingSiblings of b", List.map tagOf (Xdm.followingSiblings b) = ["c"]);
      check ("preceding of b (excludes #doc and r)",
        List.map tagOf (Xdm.preceding b) = ["#comment:pro", "a", "a1", "#text:hi", "a2"]);
      check ("following of a", List.map tagOf (Xdm.following a) = ["b", "b1", "c", "#pi:ep"]);
      check ("following of attribute includes owner's descendants",
        List.map tagOf (Xdm.following aAttr) = ["a1", "#text:hi", "a2", "b", "b1", "c", "#pi:ep"]);
      check ("preceding of attribute matches owner",
        List.map tagOf (Xdm.preceding aAttr) = ["#comment:pro"]);
      check ("attribute has no siblings or descendants",
        null (Xdm.precedingSiblings aAttr) andalso
        null (Xdm.followingSiblings aAttr) andalso
        null (Xdm.descendants aAttr));
      check ("stringValue of document", Xdm.stringValue docNode = "hi");
      check ("stringValue of attr", Xdm.stringValue aAttr = "1");
      check ("nodeName of PI", Option.map #localName (Xdm.nodeName (List.nth (docChildren, 2))) = SOME "ep");
      check ("typedValue of comment is xs:string",
        case Xdm.typedValue (List.hd docChildren) of
          [{builtin = XdmAtomic.String, value = XdmAtomic.AString "pro", ...}] => true
        | _ => false);
      check ("typedValue of text is xs:untypedAtomic",
        case Xdm.typedValue a1Text of
          [{builtin = XdmAtomic.UntypedAtomic, value = XdmAtomic.AUntyped "hi", ...}] => true
        | _ => false)
    end

  fun testStreamSpansBaseAndDtd () =
    let
      val xmlStr =
        "<!DOCTYPE root [\n" ^
        "  <!NOTATION gif SYSTEM \"image/gif\">\n" ^
        "  <!ENTITY logo PUBLIC \"-//Ex//LOGO\" \"logo.gif\" NDATA gif>\n" ^
        "  <!ATTLIST item id ID #IMPLIED refs IDREFS #IMPLIED>\n" ^
        "]>\n" ^
        "<root xml:base=\"sub/\">\n" ^
        "  <item xml:base=\"page.xml\" id=\"x1\" refs=\"x1 x2\">ab<![CDATA[cd]]>ef</item>\n" ^
        "</root>"
      val cfg = XmlConfig.withBaseUri (SOME "http://example.org/dir/doc.xml") XmlConfig.default
      val reader = XmlStream.fromString cfg xmlStr
      val docStream = Xdm.fromStream {keepSpans = true, baseUri = SOME "http://example.org/dir/doc.xml"} reader
      val docTree = Xdm.fromDocument (Xml.parseWith cfg xmlStr)
      val rootEl = List.hd (Xdm.children docStream)
      val itemEl = List.nth (Xdm.children rootEl, 1)
      val itemAttrs = Xdm.attributes itemEl
      val idAttr = List.nth (itemAttrs, 1)
      val refsAttr = List.nth (itemAttrs, 2)
    in
      check ("documentUri on doc", Option.map Uri.toString (Xdm.documentUri docStream) = SOME "http://example.org/dir/doc.xml");
      check ("documentUri NONE on element", not (isSome (Xdm.documentUri rootEl)));
      check ("stacked xml:base resolved",
        Option.map Uri.toString (Xdm.baseUri itemEl) = SOME "http://example.org/dir/sub/page.xml");
      check ("CDATA coalesced with adjacent text",
        Xdm.stringValue itemEl = "abcdef" andalso List.length (Xdm.children itemEl) = 1);
      check ("sourceSpan recorded with line > 1",
        case Xdm.sourceSpan itemEl of
          SOME sp => #line (#startPos sp) = 7
        | NONE => false);
      check ("unparsed entity systemId", Xdm.unparsedEntitySystemId (docStream, "logo") = SOME "logo.gif");
      check ("unparsed entity publicId", Xdm.unparsedEntityPublicId (docStream, "logo") = SOME "-//Ex//LOGO");
      check ("DTD ID attr isId and typed",
        Xdm.isId idAttr andalso #localName (Xdm.typeName idAttr) = "ID");
      check ("DTD IDREFS attr isIdrefs and multi-item typedValue",
        Xdm.isIdrefs refsAttr andalso List.length (Xdm.typedValue refsAttr) = 2);
      check ("fromStream matches fromDocument stringValue",
        Xdm.stringValue docStream = Xdm.stringValue docTree)
    end

  fun testConstructiveAndPsvi () =
    let
      val qParent = {uri = SOME "urn:def", localName = "p", prefix = NONE}
      val qChild = {uri = NONE, localName = "c", prefix = NONE}
      val childEl = Xdm.makeElement {
        name = qChild,
        attributes = [Xdm.makeAttribute {name = {uri = NONE, localName = "k", prefix = NONE}, value = "v"}],
        namespaces = [],
        children = [Xdm.makeText "hello", Xdm.makeText "", Xdm.makeText " world"],
        baseUri = NONE
      }
      val parentEl = Xdm.makeElement {
        name = qParent,
        attributes = [],
        namespaces = [(NONE, "urn:def")],
        children = [childEl, Xdm.makeComment "note", Xdm.makePI {target = "pi", data = "d"}],
        baseUri = NONE
      }
      val doc = Xdm.makeDocument {baseUri = NONE, children = [parentEl]}
      val xmlRoundtrip = Xml.toString (Xdm.toXmlDocument doc)
      val copiedChild = List.hd (Xdm.children (List.hd (Xdm.children doc)))

      val psviDoc =
        Xdm.withPsvi
          (fn n =>
            case (Xdm.nodeKind n, Xdm.nodeName n) of
              (Xdm.ElementNode, SOME {localName = "c", ...}) =>
                SOME {
                  typeName = {uri = SOME XdmAtomic.xsNamespace, localName = "integer", prefix = SOME "xs"},
                  typedValue = [XdmAtomic.parseLexical (XdmAtomic.Integer, "42")],
                  nilled = false,
                  isId = false,
                  isIdrefs = false
                }
            | (Xdm.ElementNode, SOME {localName = "p", ...}) =>
                SOME {
                  typeName = {uri = SOME XdmAtomic.xsNamespace, localName = "anyType", prefix = SOME "xs"},
                  typedValue = [],
                  nilled = true,
                  isId = false,
                  isIdrefs = false
                }
            | _ => NONE)
          doc
      val psviRoot = List.hd (Xdm.children psviDoc)
      val psviChild = List.hd (Xdm.children psviRoot)
      val nsNode = Xdm.makeNamespace {prefix = SOME "ex", uri = "urn:ex"}
    in
      check ("coalesced text in makeElement",
        Xdm.stringValue childEl = "hello world" andalso List.length (Xdm.children childEl) = 1);
      check ("unnamespaced child undeclares default ns",
        not (List.exists (fn (NONE, _) => true | _ => false) (Xdm.namespaces copiedChild)));
      check ("toXmlDocument roundtrip preserves xmlns=\"\"",
        String.isSubstring "xmlns=\"\"" xmlRoundtrip);
      check ("standalone namespace node accessors",
        Xdm.nodeKind nsNode = Xdm.NamespaceNode andalso
        Xdm.nsPrefix nsNode = SOME "ex" andalso
        Xdm.nsUri nsNode = SOME "urn:ex" andalso
        Xdm.stringValue nsNode = "urn:ex");
      check ("withPsvi creates fresh treeId", Xdm.treeId psviDoc <> Xdm.treeId doc);
      check ("withPsvi sets nilled and empties typedValue",
        Xdm.isNilled psviRoot andalso null (Xdm.typedValue psviRoot));
      check ("withPsvi sets typedValue and typeName on child",
        #localName (Xdm.typeName psviChild) = "integer" andalso
        List.map XdmAtomic.canonicalString (Xdm.typedValue psviChild) = ["42"]);
      check ("original doc remains untyped",
        not (Xdm.isNilled (List.hd (Xdm.children doc))) andalso
        #localName (Xdm.typeName copiedChild) = "untyped")
    end

  fun testBaseAndDeepTree () =
    let
      (* Schemeless relative xml:base without document baseUri *)
      val relBaseDoc = Xdm.fromDocument (Xml.parse "<doc xml:base=\"sub/\"><child xml:base=\"page.xml#frag\"/></doc>")
      val relRoot = List.hd (Xdm.children relBaseDoc)
      val relChild = List.hd (Xdm.children relRoot)

      (* Document baseUri with fragment stripped *)
      val fragCfg = XmlConfig.withBaseUri (SOME "https://example.org/a/doc.xml#top") XmlConfig.default
      val fragDoc = Xdm.fromDocument (Xml.parseWith fragCfg "<r/>")

      (* Deeply nested 3000-level tree: fromDocument, copySubtree, toXmlDocument *)
      fun mkDeep (0, acc) = acc
        | mkDeep (k, acc) =
            mkDeep (k - 1, Xml.Element {
              name = {uri = NONE, localName = "n", prefix = NONE},
              namespaces = [],
              attributes = [],
              children = [acc]
            })
      val deepRoot =
        case mkDeep (3000, Xml.Text "leaf") of
          Xml.Element e => e
        | _ => raise Domain
      val deepXmlDoc : Xml.document = {
        version = XmlName.V1_0,
        encoding = NONE,
        standalone = NONE,
        baseUri = NONE,
        prolog = [],
        doctype = NONE,
        root = deepRoot,
        epilog = []
      }
      val deepXdm = Xdm.fromDocument deepXmlDoc
      val deepCopy = Xdm.copySubtree deepXdm
      val deepBack = Xdm.toXmlDocument deepCopy
    in
      check ("schemeless stacked xml:base resolves sub/ + page.xml#frag -> sub/page.xml",
        Option.map Uri.toString (Xdm.baseUri relChild) = SOME "sub/page.xml");
      check ("doc baseUri strips fragment",
        Option.map Uri.toString (Xdm.documentUri fragDoc) = SOME "https://example.org/a/doc.xml");
      check ("3000-level deep tree fromDocument/copySubtree/toXmlDocument without stack overflow",
        Xdm.stringValue deepXdm = "leaf" andalso
        Xdm.stringValue deepCopy = "leaf" andalso
        #localName (#name (#root deepBack)) = "n")
    end

  val tests =
    Test.describe "xdm/tree"
      [Test.it "axes-and-order" testAxesAndOrder,
       Test.it "stream-spans-base-dtd" testStreamSpansBaseAndDtd,
       Test.it "constructive-and-psvi" testConstructiveAndPsvi,
       Test.it "base-and-deep-tree" testBaseAndDeepTree]
end

structure XdmTreeTestsMain = Main (struct val name = "xdm/tree" val tests = XdmTreeTests.tests end)
val () = XdmTreeTestsMain.main ()
