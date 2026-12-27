(* libraries: test/unit uri *)
(* M7 tests: XmlCursor Huet zipper movement, XPath axes, inherited namespaces,
   resolveQName, stacked xml:base via Uri.resolve, xml:lang, xml:space, findById,
   and pure functional editing. *)
structure XmlCursorTests =
struct
  val check = Expect.that

  fun elemLocal c =
    case XmlCursor.currentElement c of
      SOME e => #localName (#name e)
    | NONE => "#non-elem"

  fun testAxes () =
    let
      val doc = Xml.parse "<r><a id=\"1\"><a1/><a2/></a><b id=\"2\"><b1/></b><c id=\"3\"/></r>"
      val r = XmlCursor.fromDocument doc
      val chs = XmlCursor.childElements r
      val b = List.nth (chs, 1)
      val a2 = valOf (XmlCursor.lastChild (List.nth (chs, 0)))
    in
      check ("root name", elemLocal r = "r");
      check ("root has no parent", not (isSome (XmlCursor.parent r)));
      check ("childElements", List.map elemLocal chs = ["a", "b", "c"]);
      check ("ancestors", List.map elemLocal (XmlCursor.ancestors b) = ["r"]);
      check ("ancestorsOrSelf", List.map elemLocal (XmlCursor.ancestorsOrSelf b) = ["b", "r"]);
      check ("precedingSiblings", List.map elemLocal (XmlCursor.precedingSiblings b) = ["a"]);
      check ("followingSiblings", List.map elemLocal (XmlCursor.followingSiblings b) = ["c"]);
      check ("preceding", List.map elemLocal (XmlCursor.preceding b) = ["a", "a1", "a2"]);
      check ("following", List.map elemLocal (XmlCursor.following b) = ["c"]);
      check ("descendants", List.map elemLocal (XmlCursor.descendants b) = ["b1"]);
      check ("descendantsOrSelf",
        List.map elemLocal (XmlCursor.descendantsOrSelf r) = ["r", "a", "a1", "a2", "b", "b1", "c"]);
      check ("lastChild", elemLocal a2 = "a2");
      check ("prevSibling", elemLocal (valOf (XmlCursor.prevSibling a2)) = "a1");
      check ("root from leaf", elemLocal (XmlCursor.root a2) = "r")
    end

  fun testInheritedContext () =
    let
      val cfg = XmlConfig.withBaseUri (SOME "http://example.org/dir/doc.xml") XmlConfig.default
      val doc = Xml.parseWith cfg
        ("<root xmlns=\"urn:def\" xmlns:p=\"urn:p\" xml:lang=\"en\" xml:space=\"preserve\" xml:base=\"sub/\">" ^
         "  <inner xmlns:q=\"urn:q\" xml:base=\"page.xml\" xml:space=\"default\" xml:id=\"target\">" ^
         "    <leaf xml:lang=\"\"/>" ^
         "  </inner>" ^
         "</root>")
      val inner = valOf (XmlCursor.findById (doc, "target"))
      val qDef = valOf (XmlCursor.resolveQName (inner, {useDefault = true}, "foo"))
      val qNoDef = valOf (XmlCursor.resolveQName (inner, {useDefault = false}, "foo"))
      val qPref = valOf (XmlCursor.resolveQName (inner, {useDefault = false}, "p:bar"))
      val leaf = List.hd (XmlCursor.childElements inner)
    in
      check ("findById", elemLocal inner = "inner");
      check ("default ns", XmlCursor.lookupNamespaceUri (inner, NONE) = SOME "urn:def");
      check ("p ns", XmlCursor.lookupNamespaceUri (inner, SOME "p") = SOME "urn:p");
      check ("q ns", XmlCursor.lookupNamespaceUri (inner, SOME "q") = SOME "urn:q");
      check ("xml ns", XmlCursor.lookupNamespaceUri (inner, SOME "xml") = SOME XmlName.xmlNamespace);
      check ("resolveQName useDefault=true", #uri qDef = SOME "urn:def");
      check ("resolveQName useDefault=false", #uri qNoDef = NONE);
      check ("resolveQName prefixed", #uri qPref = SOME "urn:p");
      check ("resolveQName unbound", not (isSome (XmlCursor.resolveQName (inner, {useDefault = true}, "unbound:x"))));
      check ("stacked xml:base", Option.map Uri.toString (XmlCursor.baseUri inner) = SOME "http://example.org/dir/sub/page.xml");
      check ("preserveSpace root", XmlCursor.preserveSpace (XmlCursor.fromDocument doc));
      check ("preserveSpace override", not (XmlCursor.preserveSpace inner));
      check ("xmlLang inherited", XmlCursor.xmlLang inner = SOME "en");
      check ("xmlLang reset", XmlCursor.xmlLang leaf = NONE);
      let
        val relDoc = Xml.parse "<a xml:base=\"dir/sub/\"><b xml:base=\"../page.xml\"/></a>"
        val bRel = List.hd (XmlCursor.childElements (XmlCursor.fromDocument relDoc))
      in
        check ("stacked relative xml:base without docBaseUri",
          Option.map Uri.toString (XmlCursor.baseUri bRel) = SOME "dir/page.xml");
        check ("findById missing returns NONE", not (isSome (XmlCursor.findById (relDoc, "nope"))))
      end
    end

  fun testEditing () =
    let
      val doc = Xml.parse "<?xml version=\"1.0\" standalone=\"yes\"?><a><b>old</b><c/></a>"
      val bCur = List.hd (XmlCursor.childElements (XmlCursor.fromDocument doc))
      val txtCur = valOf (XmlCursor.firstChild bCur)
      val edited = XmlCursor.replace (Xml.Text "new") txtCur
      val newDoc = XmlCursor.toDocument (doc, edited)
      val bCur0 = List.hd (XmlCursor.childElements (XmlCursor.fromDocument doc))
      val c2 =
        XmlCursor.prependChild (Xml.Text ">")
          (XmlCursor.appendChild (Xml.Text "!")
            (XmlCursor.setAttr (XmlBuild.uname "k", "1")
              (XmlCursor.insertAfter (Xml.Element (XmlBuild.el "mid" [] []))
                (XmlCursor.insertBefore (Xml.Element (XmlBuild.el "pre" [] [])) bCur0))))
      val doc2 = XmlCursor.toDocument (doc, c2)
      val cDel = valOf (XmlCursor.delete (List.nth (XmlCursor.childElements (XmlCursor.fromDocument doc2), 1)))
      val doc3 = XmlCursor.toDocument (doc2, XmlCursor.removeAttr (XmlBuild.uname "k") cDel)
    in
      check ("edited doc", Xml.toString newDoc = "<?xml version=\"1.0\" standalone=\"yes\"?><a><b>new</b><c/></a>");
      check ("original immutable", Xml.toString doc = "<?xml version=\"1.0\" standalone=\"yes\"?><a><b>old</b><c/></a>");
      check ("insert/prepend/append/setAttr",
             Xml.toString doc2 = "<?xml version=\"1.0\" standalone=\"yes\"?><a><pre/><b k=\"1\">>old!</b><mid/><c/></a>");
      check ("delete focuses next sibling",
             Xml.toString doc3 = "<?xml version=\"1.0\" standalone=\"yes\"?><a><pre/><mid/><c/></a>")
    end

  val tests =
    Test.describe "xml/cursor"
      [Test.it "axes" testAxes,
       Test.it "inherited-context" testInheritedContext,
       Test.it "functional-editing" testEditing]
end

structure XmlCursorTestsMain = Main (struct val name = "xml/cursor" val tests = XmlCursorTests.tests end)
val () = XmlCursorTestsMain.main ()
