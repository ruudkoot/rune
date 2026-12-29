(* libraries: test/unit *)
(* M8 tests: XmlBuild validating smart constructors and injection resistance. *)
structure XmlCombinatorsTests =
struct
  val check = Expect.that
  fun expectSer (label, f) =
    Expect.raises (label, fn XmlPos.XmlError e => #category e = XmlPos.Serialization | _ => false, f)

  fun testBuild () =
    let
      val svg = XmlBuild.ns {prefix = NONE, uri = "http://www.w3.org/2000/svg"}
      val xlink = XmlBuild.ns {prefix = SOME "xlink", uri = "http://www.w3.org/1999/xlink"}
      val tree =
        #el svg "svg" [#decl svg, #decl xlink, XmlBuild.xmlLang "en", XmlBuild.xmlSpace true, XmlBuild.xmlId "s1"]
          [#node svg "rect" [XmlBuild.attr ("width", "10"), #attr xlink ("href", "#s1")] [],
           #node svg "text" [] (XmlBuild.frag [XmlBuild.txt "v=", XmlBuild.txt "", XmlBuild.intText ~7])]
      val d = XmlBuild.doc tree
      val parsed = Xml.parse (Xml.toString d)
    in
      check ("built tree roundtrips", d = parsed);
      check ("intText negative", XmlBuild.intText ~42 = Xml.Text "-42")
    end

  fun testRejection () =
    (expectSer ("name starts with digit", fn () => XmlBuild.uname "123");
     expectSer ("colon in uname", fn () => XmlBuild.uname "a:b");
     expectSer ("-- in comment", fn () => XmlBuild.comment "a -- b");
     expectSer ("trailing - in comment", fn () => XmlBuild.comment "trailing-");
     expectSer ("xml PI target", fn () => XmlBuild.pi ("xml", "x"));
     expectSer ("XML PI target", fn () => XmlBuild.pi ("XML", "x"));
     expectSer ("?> in PI data", fn () => XmlBuild.pi ("ok", "bad ?> data"));
     expectSer ("NUL in text", fn () => XmlBuild.txt "a\000b");
     expectSer ("invalid xml:id", fn () => XmlBuild.xmlId "123bad");
     expectSer ("xmlns prefix", fn () => XmlBuild.xmlnsPrefix ("xmlns", "urn:x"));
     expectSer ("dup attr", fn () => XmlBuild.el "a" [XmlBuild.attr ("x", "1"), XmlBuild.attr ("x", "2")] []);
     expectSer ("dup default xmlns", fn () => XmlBuild.el "a" [XmlBuild.xmlns "urn:1", XmlBuild.xmlns "urn:2"] []);
     expectSer ("dup prefixed xmlns", fn () => XmlBuild.el "a" [XmlBuild.xmlnsPrefix ("p", "urn:1"), XmlBuild.xmlnsPrefix ("p", "urn:2")] []);
     expectSer ("dup raw prefixed attr", fn () =>
       XmlBuild.el "a"
         [XmlBuild.attrQ ({uri = SOME "urn:1", prefix = SOME "p", localName = "x"}, "1"),
          XmlBuild.attrQ ({uri = SOME "urn:2", prefix = SOME "p", localName = "x"}, "2")] []);
     expectSer ("attrQ xmlns prefix", fn () =>
       XmlBuild.attrQ ({uri = SOME "urn:1", prefix = SOME "xmlns", localName = "p"}, "v"));
     expectSer ("C0 control in comment", fn () => XmlBuild.comment "bad\001c");
     expectSer ("C0 control in PI", fn () => XmlBuild.pi ("ok", "bad\001pi")))

  val tests =
    Test.describe "xml/combinators"
      [Test.it "build-and-roundtrip" testBuild,
       Test.it "wellformedness-rejection" testRejection]
end

structure XmlCombinatorsTestsMain = Main (struct val name = "xml/combinators" val tests = XmlCombinatorsTests.tests end)
val () = XmlCombinatorsTestsMain.main ()
