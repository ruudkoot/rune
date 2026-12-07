(* libraries: test/unit *)
(* M7 tests: Infoset SML '97 ADT equality, XDM text coalescing, parseFragment,
   prolog/epilog misc items, doctype notations & unparsed entities. *)
structure XmlInfosetTests =
struct
  val check = Expect.that

  fun testEqualityAndCoalescing () =
    let
      val d1 = Xml.parse "<a>hello <![CDATA[world]]>&#33;</a>"
      val d2 = Xml.parse "<a>hello world!</a>"
      val d3 = Xml.parse "<a><![CDATA[]]><b/><![CDATA[]]></a>"
    in
      check ("document equality =", d1 = d2);
      check ("text coalesced", #children (#root d1) = [Xml.Text "hello world!"]);
      check ("empty CDATA dropped", List.length (#children (#root d3)) = 1)
    end

  fun testPrologDoctypeEpilog () =
    let
      val src =
        "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"no\"?>\n" ^
        "<!-- p1 --><?pi1 data1?>\n" ^
        "<!DOCTYPE doc [\n" ^
        "  <!NOTATION png SYSTEM \"image/png\">\n" ^
        "  <!NOTATION gif PUBLIC \"-//CompuServe//GIF\">\n" ^
        "  <!ENTITY pic SYSTEM \"pic.png\" NDATA png>\n" ^
        "]>\n" ^
        "<doc>ok</doc>\n" ^
        "<?pi2?><!-- e1 -->"
      val d = Xml.parse src
    in
      check ("version", #version d = XmlName.V1_0);
      check ("encoding", #encoding d = SOME "UTF-8");
      check ("standalone", #standalone d = SOME false);
      check ("prolog", #prolog d = [Xml.PrologComment " p1 ", Xml.PrologPI {target = "pi1", data = "data1"}]);
      check ("epilog", #epilog d = [Xml.PrologPI {target = "pi2", data = ""}, Xml.PrologComment " e1 "]);
      check ("doctype notations & unparsed entities",
        case #doctype d of
          NONE => false
        | SOME dt =>
            #name dt = "doc"
            andalso List.length (#notations dt) = 2
            andalso #name (List.nth (#notations dt, 0)) = "gif"
            andalso #name (List.nth (#notations dt, 1)) = "png"
            andalso List.length (#unparsedEntities dt) = 1
            andalso #name (List.nth (#unparsedEntities dt, 0)) = "pic"
            andalso #notationName (List.nth (#unparsedEntities dt, 0)) = "png")
    end

  fun testFragments () =
    let
      val nodes = Xml.parseFragment XmlConfig.default "alpha<b/>beta<!-- c --><?p d?>gamma"
      val empty = Xml.parseFragment XmlConfig.default ""
    in
      check ("fragment nodes",
        case nodes of
          [Xml.Text "alpha", Xml.Element _, Xml.Text "beta", Xml.Comment " c ",
           Xml.PI {target = "p", data = "d"}, Xml.Text "gamma"] => true
        | _ => false);
      check ("empty fragment", null empty)
    end

  val tests =
    Test.describe "xml/infoset"
      [Test.it "equality-and-coalescing" testEqualityAndCoalescing,
       Test.it "prolog-doctype-epilog" testPrologDoctypeEpilog,
       Test.it "fragments" testFragments]
end

structure XmlInfosetTestsMain = Main (struct val name = "xml/infoset" val tests = XmlInfosetTests.tests end)
val () = XmlInfosetTestsMain.main ()
