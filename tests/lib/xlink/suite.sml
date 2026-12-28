(* libraries: test/unit uri xml *)
(* XLink 1.1 test suite (docs/plans/lib/xml-part2.md, M3): implicit simple
   links, type="none" suppression, extended/locator/resource/arc/title links,
   xml:base inheritance, validation diagnostics and stream/document parity. *)
structure XLinkSuite =
struct
  val check = Expect.that

  val xl = "xmlns:xl=\"http://www.w3.org/1999/xlink\""

  fun raisesXLink (label, expectCode, f) =
    Expect.raises
      (label,
       fn XLink.XLinkError {code, ...} => code = expectCode | _ => false,
       f)

  fun testSimpleLinks () =
    let
      val doc1 = Xml.parse (
        "<doc " ^ xl ^ ">" ^
        "  <a xl:type=\"simple\" xl:href=\"https://example.org/1\"" ^
        "     xl:role=\"https://example.org/role\"" ^
        "     xl:arcrole=\"https://example.org/arc\"" ^
        "     xl:title=\"First\" xl:show=\"new\" xl:actuate=\"onRequest\"/>" ^
        "  <b xl:href=\"relative.xml\" xl:show=\"embed\" xl:actuate=\"onLoad\"/>" ^
        "  <c xl:type=\"simple\" xl:show=\"replace\" xl:actuate=\"other\"/>" ^
        "  <d xl:href=\"u2\" xl:show=\"other\" xl:actuate=\"none\"/>" ^
        "  <e xl:href=\"u3\" xl:show=\"none\"/>" ^
        "  <suppressed xl:type=\"none\" xl:href=\"ignored.xml\" xl:show=\"invalid\">" ^
        "    <inner xl:href=\"kept.xml\"/>" ^
        "  </suppressed>" ^
        "</doc>")
      val links = XLink.extractDocument doc1
    in
      check ("extracted 6 simple links (suppressed ignored, inner kept)", List.length links = 6);
      check ("explicit simple link fields",
        case List.nth (links, 0) of
          XLink.SimpleLink s =>
            #href s = SOME "https://example.org/1"
            andalso #role s = SOME "https://example.org/role"
            andalso #arcrole s = SOME "https://example.org/arc"
            andalso #title s = SOME "First"
            andalso #show s = SOME XLink.New
            andalso #actuate s = SOME XLink.OnRequest
            andalso #localName (#element s) = "a"
        | _ => false);
      check ("XLink 1.1 implicit simple link from xlink:href",
        case List.nth (links, 1) of
          XLink.SimpleLink s =>
            #href s = SOME "relative.xml"
            andalso #show s = SOME XLink.Embed
            andalso #actuate s = SOME XLink.OnLoad
            andalso #localName (#element s) = "b"
        | _ => false);
      check ("explicit simple without href",
        case List.nth (links, 2) of
          XLink.SimpleLink s =>
            #href s = NONE
            andalso #show s = SOME XLink.Replace
            andalso #actuate s = SOME XLink.OtherActuate
        | _ => false);
      check ("show=other and actuate=none",
        case List.nth (links, 3) of
          XLink.SimpleLink s =>
            #show s = SOME XLink.OtherShow andalso #actuate s = SOME XLink.NoneActuate
        | _ => false);
      check ("show=none",
        case List.nth (links, 4) of
          XLink.SimpleLink s => #show s = SOME XLink.NoneShow andalso #actuate s = NONE
        | _ => false);
      check ("descendant inside type=none still extracted",
        case List.nth (links, 5) of
          XLink.SimpleLink s => #href s = SOME "kept.xml" andalso #localName (#element s) = "inner"
        | _ => false);
      check ("valid simple links pass validation", null (XLink.validateDocument doc1))
    end

  fun testExtendedLinks () =
    let
      val doc = Xml.parse (
        "<graph " ^ xl ^ ">" ^
        "  <link xl:type=\"extended\" xl:role=\"urn:example:graph\">" ^
        "    <t xl:type=\"title\">Graph <b>Title</b></t>" ^
        "    <loc xl:type=\"locator\" xl:href=\"node1.xml\" xl:label=\"n1\" xl:role=\"urn:example:node\">" ^
        "      <lt xl:type=\"title\">Node One</lt>" ^
        "    </loc>" ^
        "    <loc xl:type=\"locator\" xl:href=\"node2.xml\" xl:label=\"n2\" xl:title=\"Attr Title\">" ^
        "      <lt xl:type=\"title\">Fallback Child Title</lt>" ^
        "    </loc>" ^
        "    <res xl:type=\"resource\" xl:label=\"local\" xl:role=\"urn:example:res\" xl:title=\"Local\">" ^
        "      <nested xl:href=\"nested.xml\"/>" ^
        "    </res>" ^
        "    <edge xl:type=\"arc\" xl:from=\"local\" xl:to=\"n1\" xl:arcrole=\"urn:example:edge\"" ^
        "          xl:show=\"replace\" xl:actuate=\"onRequest\">" ^
        "      <at xl:type=\"title\">Arc Title</at>" ^
        "    </edge>" ^
        "    <edge xl:type=\"arc\" xl:from=\"n1\" xl:to=\"n2\" xl:show=\"new\" xl:actuate=\"onLoad\"/>" ^
        "  </link>" ^
        "</graph>")
      val links = XLink.extractDocument doc
    in
      check ("extended link + nested simple link in start-element order", List.length links = 2);
      check ("extended link structure",
        case List.nth (links, 0) of
          XLink.ExtendedLink e =>
            #role e = SOME "urn:example:graph"
            andalso #title e = SOME "Graph Title"
            andalso #localName (#element e) = "link"
            andalso List.length (#locators e) = 2
            andalso #href (List.nth (#locators e, 0)) = "node1.xml"
            andalso #label (List.nth (#locators e, 0)) = SOME "n1"
            andalso #title (List.nth (#locators e, 0)) = SOME "Node One"
            andalso #title (List.nth (#locators e, 1)) = SOME "Attr Title"
            andalso List.length (#resources e) = 1
            andalso #label (List.nth (#resources e, 0)) = SOME "local"
            andalso #title (List.nth (#resources e, 0)) = SOME "Local"
            andalso List.length (#arcs e) = 2
            andalso #fromLabel (List.nth (#arcs e, 0)) = SOME "local"
            andalso #toLabel (List.nth (#arcs e, 0)) = SOME "n1"
            andalso #title (List.nth (#arcs e, 0)) = SOME "Arc Title"
            andalso #show (List.nth (#arcs e, 0)) = SOME XLink.Replace
            andalso #fromLabel (List.nth (#arcs e, 1)) = SOME "n1"
            andalso #toLabel (List.nth (#arcs e, 1)) = SOME "n2"
            andalso #show (List.nth (#arcs e, 1)) = SOME XLink.New
            andalso #actuate (List.nth (#arcs e, 1)) = SOME XLink.OnLoad
        | _ => false);
      check ("nested simple link inside resource",
        case List.nth (links, 1) of
          XLink.SimpleLink s => #href s = SOME "nested.xml" andalso #localName (#element s) = "nested"
        | _ => false);
      check ("valid extended link passes validation", null (XLink.validateDocument doc))
    end

  fun testXmlBaseInheritance () =
    let
      val xml =
        "<doc " ^ xl ^ " xml:base=\"sub/\">" ^
        "  <a xl:href=\"p1.xml\"/>" ^
        "  <sec xml:base=\"nested/file.xml\">" ^
        "    <b xl:type=\"extended\"><loc xl:type=\"locator\" xl:href=\"x.xml\"/></b>" ^
        "    <c xml:base=\"https://cdn.example/assets/\" xl:href=\"img.png\"/>" ^
        "  </sec>" ^
        "  <d xml:base=\"../top.xml\" xl:href=\"q.xml\"/>" ^
        "</doc>"
      val cfg = XmlConfig.withBaseUri (SOME "https://example.org/root/index.xml") XmlConfig.default
      val doc = Xml.parseWith cfg xml
      val links = XLink.extractDocument doc
      fun baseOf l =
        case l of
          XLink.SimpleLink s => Option.map Uri.toString (#baseUri s)
        | XLink.ExtendedLink e => Option.map Uri.toString (#baseUri e)
    in
      check ("4 links extracted", List.length links = 4);
      check ("a inherits doc + sub/", baseOf (List.nth (links, 0)) = SOME "https://example.org/root/sub/");
      check ("b inherits sub/nested/file.xml", baseOf (List.nth (links, 1)) = SOME "https://example.org/root/sub/nested/file.xml");
      check ("c overrides with absolute base", baseOf (List.nth (links, 2)) = SOME "https://cdn.example/assets/");
      check ("d resolves ../top.xml", baseOf (List.nth (links, 3)) = SOME "https://example.org/root/top.xml")
    end

  fun testStreamDocumentParity () =
    let
      val samples = [
        "<empty/>",
        "<a " ^ xl ^ " xl:href=\"https://example.org/a\"/>",
        "<r " ^ xl ^ " xml:base=\"https://example.org/base/\"><a xl:href=\"1\"/><b xml:base=\"sub/\" xl:href=\"2\"/></r>",
        "<r " ^ xl ^ "><n xl:type=\"none\" xl:href=\"no\"><y xl:href=\"yes\"/></n></r>",
        "<r " ^ xl ^ "><e xl:type=\"extended\"><t xl:type=\"title\">T<![CDATA[1]]>2</t><l xl:type=\"locator\" xl:href=\"h\" xl:label=\"a\"/><rs xl:type=\"resource\" xl:label=\"b\"><s xl:href=\"in\"/></rs><ar xl:type=\"arc\" xl:from=\"a\" xl:to=\"b\"/></e></r>",
        "<r " ^ xl ^ "><e1 xl:type=\"extended\"><e2 xl:type=\"extended\"><l xl:type=\"locator\" xl:href=\"inner\"/></e2><l xl:type=\"locator\" xl:href=\"outer\"/></e1></r>",
        "<r " ^ xl ^ "><orphan xl:type=\"locator\" xl:href=\"u\"/><a xl:href=\"ok\"/></r>"
      ]
      fun checkOne s =
        let
          val fromDoc = XLink.extractDocument (Xml.parse s)
          val fromStrm = XLink.extractStream (XmlStream.fromString XmlConfig.default s)
        in
          fromDoc = fromStrm
        end
    in
      check ("extractDocument equals extractStream across all samples", List.all checkOne samples)
    end

  fun testErrorsAndValidation () =
    let
      val badType = "<a " ^ xl ^ " xl:type=\"bogus\"/>"
      val badShow = "<a " ^ xl ^ " xl:href=\"u\" xl:show=\"popup\"/>"
      val badActuate = "<a " ^ xl ^ " xl:href=\"u\" xl:actuate=\"onClick\"/>"
      val badLabel = "<r " ^ xl ^ "><e xl:type=\"extended\"><l xl:type=\"locator\" xl:href=\"u\" xl:label=\"a:b\"/></e></r>"
      val badFrom = "<r " ^ xl ^ "><e xl:type=\"extended\"><a xl:type=\"arc\" xl:from=\"1bad\"/></e></r>"
      val badTo = "<r " ^ xl ^ "><e xl:type=\"extended\"><a xl:type=\"arc\" xl:to=\"\"/></e></r>"
      val noHrefLoc = "<r " ^ xl ^ "><e xl:type=\"extended\"><l xl:type=\"locator\"/></e></r>"

      fun checkBoth (label, code, xml) =
        ( raisesXLink (label ^ " (doc)", code, fn () => ignore (XLink.extractDocument (Xml.parse xml)));
          Expect.raises
            (label ^ " (stream with span)",
             fn XLink.XLinkError {code = c, span = SOME _, ...} => c = code | _ => false,
             fn () => ignore (XLink.extractStream (XmlStream.fromString XmlConfig.default xml))) )

      val dupArcDoc = Xml.parse (
        "<e " ^ xl ^ " xl:type=\"extended\">" ^
        "  <a xl:type=\"arc\" xl:from=\"x\" xl:to=\"y\"/>" ^
        "  <b xl:type=\"arc\" xl:from=\"x\" xl:to=\"y\"/>" ^
        "</e>")
      val misplacedDoc = Xml.parse (
        "<r " ^ xl ^ ">" ^
        "  <l xl:type=\"locator\" xl:href=\"u\"/>" ^
        "  <t xl:type=\"title\">bad</t>" ^
        "</r>")
      val badRoleAndAttrsDoc = Xml.parse (
        "<r " ^ xl ^ ">" ^
        "  <a xl:href=\"http://[bad\" xl:role=\"relative-role\" xl:arcrole=\"relative-arc\" xl:label=\"lbl\" xl:unknown=\"1\"/>" ^
        "</r>")

      fun hasCode (errs : {code : string, message : string} list, c : string) =
        List.exists (fn e => #code e = c) errs
    in
      checkBoth ("bad xlink:type", "XLINK-INVALID-TYPE", badType);
      checkBoth ("bad xlink:show", "XLINK-INVALID-SHOW", badShow);
      checkBoth ("bad xlink:actuate", "XLINK-INVALID-ACTUATE", badActuate);
      checkBoth ("non-NCName label", "XLINK-INVALID-NCNAME", badLabel);
      checkBoth ("non-NCName from", "XLINK-INVALID-NCNAME", badFrom);
      checkBoth ("non-NCName to", "XLINK-INVALID-NCNAME", badTo);
      checkBoth ("locator missing href", "XLINK-MISSING-HREF", noHrefLoc);

      check ("validate detects duplicate arc", hasCode (XLink.validateDocument dupArcDoc, "XLINK-DUPLICATE-ARC"));
      let val errs = XLink.validateDocument misplacedDoc
      in
        check ("validate detects misplaced locator", hasCode (errs, "XLINK-MISPLACED-CHILD"));
        check ("validate detects misplaced title", hasCode (errs, "XLINK-MISPLACED-TITLE"))
      end;
      let val errs = XLink.validateDocument badRoleAndAttrsDoc
      in
        check ("validate detects bad href IRI", hasCode (errs, "XLINK-INVALID-HREF"));
        check ("validate detects non-absolute role", hasCode (errs, "XLINK-INVALID-ROLE"));
        check ("validate detects non-absolute arcrole", hasCode (errs, "XLINK-INVALID-ARCROLE"));
        check ("validate detects disallowed label on simple", hasCode (errs, "XLINK-DISALLOWED-ATTR"));
        check ("validate detects unknown xlink attr", hasCode (errs, "XLINK-UNKNOWN-ATTR"))
      end
    end

  fun testDuplicateArcsAndTraversal () =
    let
      val dupExact =
        "<e " ^ xl ^ " xl:type=\"extended\">" ^
        "  <a xl:type=\"arc\" xl:from=\"x\" xl:to=\"y\"/>" ^
        "  <b xl:type=\"arc\" xl:from=\"x\" xl:to=\"y\"/>" ^
        "</e>"
      val dupWildBoth =
        "<e " ^ xl ^ " xl:type=\"extended\">" ^
        "  <a xl:type=\"arc\"/>" ^
        "  <b xl:type=\"arc\"/>" ^
        "</e>"
      val dupWildOverlap1 =
        "<e " ^ xl ^ " xl:type=\"extended\">" ^
        "  <l xl:type=\"locator\" xl:href=\"u1\" xl:label=\"a\"/>" ^
        "  <l xl:type=\"locator\" xl:href=\"u2\" xl:label=\"b\"/>" ^
        "  <a xl:type=\"arc\" xl:to=\"b\"/>" ^
        "  <b xl:type=\"arc\" xl:from=\"a\" xl:to=\"b\"/>" ^
        "</e>"
      val dupWildOverlap2 =
        "<e " ^ xl ^ " xl:type=\"extended\">" ^
        "  <l xl:type=\"locator\" xl:href=\"u1\" xl:label=\"a\"/>" ^
        "  <l xl:type=\"locator\" xl:href=\"u2\" xl:label=\"b\"/>" ^
        "  <a xl:type=\"arc\" xl:from=\"a\"/>" ^
        "  <b xl:type=\"arc\" xl:to=\"b\"/>" ^
        "</e>"
      val revArcsValid =
        "<e " ^ xl ^ " xl:type=\"extended\">" ^
        "  <l xl:type=\"locator\" xl:href=\"u1\" xl:label=\"a\"/>" ^
        "  <l xl:type=\"locator\" xl:href=\"u2\" xl:label=\"b\"/>" ^
        "  <r xl:type=\"resource\" xl:label=\"b\"/>" ^
        "  <u xl:type=\"locator\" xl:href=\"unlabeled\"/>" ^
        "  <a xl:type=\"arc\" xl:from=\"a\" xl:to=\"b\"/>" ^
        "  <b xl:type=\"arc\" xl:from=\"b\" xl:to=\"a\"/>" ^
        "</e>"
      val wildArcDoc =
        "<e " ^ xl ^ " xl:type=\"extended\">" ^
        "  <l xl:type=\"locator\" xl:href=\"u1\" xl:label=\"a\"/>" ^
        "  <l xl:type=\"locator\" xl:href=\"unlabeled\"/>" ^
        "  <r xl:type=\"resource\" xl:label=\"b\"/>" ^
        "  <a xl:type=\"arc\" xl:to=\"b\"/>" ^
        "</e>"
      fun checkDupBoth (label, xml) =
        ( raisesXLink (label ^ " (doc)", "XLINK-DUPLICATE-ARC", fn () => ignore (XLink.extractDocument (Xml.parse xml)));
          Expect.raises
            (label ^ " (stream)",
             fn XLink.XLinkError {code = "XLINK-DUPLICATE-ARC", span = SOME _, ...} => true | _ => false,
             fn () => ignore (XLink.extractStream (XmlStream.fromString XmlConfig.default xml)));
          check (label ^ " (validate)",
            List.exists (fn e => #code e = "XLINK-DUPLICATE-ARC") (XLink.validateDocument (Xml.parse xml))) )

      (* Large extended link: 400 locators + 400 distinct arcs (O(n log n) check) *)
      val largeN = 400
      val largeXml =
        "<e " ^ xl ^ " xl:type=\"extended\">" ^
        String.concat (List.tabulate (largeN, fn i =>
          "<l xl:type=\"locator\" xl:href=\"u" ^ Int.toString i ^ "\" xl:label=\"L" ^ Int.toString i ^ "\"/>")) ^
        String.concat (List.tabulate (largeN, fn i =>
          "<a xl:type=\"arc\" xl:from=\"L" ^ Int.toString i ^ "\" xl:to=\"L" ^ Int.toString ((i + 1) mod largeN) ^ "\"/>")) ^
        "</e>"
      val largeDoc = Xml.parse largeXml
      val largeLinks = XLink.extractDocument largeDoc
      val largeTravs =
        case largeLinks of
          [XLink.ExtendedLink e] => XLink.resolveArcs e
        | _ => []

      (* Fragment stripping in xml:base and resolveHref *)
      val baseFragDoc = Xml.parseWith
        (XmlConfig.withBaseUri (SOME "https://example.org/dir/index.xml#sec") XmlConfig.default)
        ("<doc " ^ xl ^ " xml:base=\"sub/page.xml#top\"><a xl:href=\"../target.xml#h1\"/></doc>")
      val fragLink = XLink.extractDocument baseFragDoc
      val resolvedOpt =
        case fragLink of
          [XLink.SimpleLink s] => XLink.resolveHref (#baseUri s, valOf (#href s))
        | _ => NONE

      (* Deeply nested XML document (iterative walk stack-safety test) *)
      fun makeNested (0, acc) = acc
        | makeNested (k, acc) =
            makeNested (k - 1, Xml.Element {
              name = {uri = NONE, localName = "n", prefix = NONE},
              namespaces = [],
              attributes = [],
              children = [acc]
            })
      val leafLink = Xml.Element {
        name = {uri = NONE, localName = "a", prefix = NONE},
        namespaces = [],
        attributes = [{
          name = {uri = SOME XLink.xlinkNamespace, localName = "href", prefix = SOME "xl"},
          value = "deep.xml",
          attrType = XmlDtd.CData,
          specified = true
        }],
        children = []
      }
      val deepRoot =
        case makeNested (4000, leafLink) of
          Xml.Element e => e
        | _ => raise Domain
      val deepDoc : Xml.document = {
        version = XmlName.V1_0,
        encoding = NONE,
        standalone = NONE,
        baseUri = NONE,
        prolog = [],
        doctype = NONE,
        root = deepRoot,
        epilog = []
      }
    in
      checkDupBoth ("duplicate explicit (x, y)", dupExact);
      checkDupBoth ("duplicate omitted (NONE, NONE)", dupWildBoth);
      checkDupBoth ("wildcard from=NONE overlaps explicit from=a", dupWildOverlap1);
      checkDupBoth ("wildcard from=a/to=NONE overlaps from=NONE/to=b", dupWildOverlap2);
      check ("reverse arcs valid", null (XLink.validateDocument (Xml.parse revArcsValid)));
      check ("resolveArcs matches multiple endpoints per label",
        case XLink.extractDocument (Xml.parse revArcsValid) of
          [XLink.ExtendedLink e] =>
            (* arc a->b hits 2 targets (loc b, res b); arc b->a hits 2 starts -> 1 target = 4 total *)
            List.length (XLink.resolveArcs e) = 4
        | _ => false);
      check ("resolveArcs omitted from matches unlabeled endpoints too",
        case XLink.extractDocument (Xml.parse wildArcDoc) of
          [XLink.ExtendedLink e] => List.length (XLink.resolveArcs e) = 3
        | _ => false);
      check ("400-arc extended link validates and resolves cleanly",
        null (XLink.validateDocument largeDoc) andalso List.length largeTravs = largeN);
      check ("xml:base strips fragment and resolveHref resolves relative",
        (case fragLink of
           [XLink.SimpleLink s] => Option.map Uri.toString (#baseUri s) = SOME "https://example.org/dir/sub/page.xml"
         | _ => false)
        andalso Option.map Uri.toString resolvedOpt = SOME "https://example.org/dir/target.xml#h1");
      check ("resolveHref returns NONE on invalid IRI",
        not (isSome (XLink.resolveHref (NONE, "http://[bad"))));
      check ("deeply nested 4000-level doc extracts and validates without stack overflow",
        List.length (XLink.extractDocument deepDoc) = 1 andalso null (XLink.validateDocument deepDoc))
    end

  val tests =
    Test.describe "xlink"
      [Test.it "simple-links" testSimpleLinks,
       Test.it "extended-links" testExtendedLinks,
       Test.it "xml-base-inheritance" testXmlBaseInheritance,
       Test.it "stream-document-parity" testStreamDocumentParity,
       Test.it "errors-and-validation" testErrorsAndValidation,
       Test.it "duplicate-arcs-and-traversal" testDuplicateArcsAndTraversal]
end

structure XLinkSuiteMain = Main (struct val name = "xlink" val tests = XLinkSuite.tests end)
val () = XLinkSuiteMain.main ()
