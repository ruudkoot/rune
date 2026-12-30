(* libraries: test/unit encoding uri xml *)
(* XInclude 1.0/1.1 and W3C XPointer Framework test suite
   (docs/plans/lib/xml-part2.md, M3): xml/text inclusion, media types,
   fragid/xpointer, set-xml-id, local-attributes, xi:fallback, loop/depth
   detection, xml:base/xml:lang/namespace fixup, XPointer Framework,
   differential checks against xmllint --xinclude, and a self-contained W3C
   testdescr.xml catalog test. *)
structure XIncludeSuite =
struct
  val check = Expect.that

  val xi = "xmlns:xi=\"http://www.w3.org/2001/XInclude\""
  val xila = "xmlns:xila=\"http://www.w3.org/2001/XInclude/local-attributes\""

  fun raisesCode (label, expectCode, f) =
    Expect.raises
      (label,
       fn XInclude.XIncludeError {code, ...} => code = expectCode | _ => false,
       f)

  fun memResolver (entries : (string * XInclude.resource_content) list) : XInclude.resource_request -> XInclude.resource_content option =
    fn req =>
      let val k = Uri.toString (#uri req)
      in
        case List.find (fn (u, _) => u = k) entries of
          SOME (_, c) => SOME c
        | NONE => NONE
      end

  fun xmlRes (s : string) : XInclude.resource_content =
    XInclude.XmlBytes {bytes = Byte.stringToBytes s, encoding = NONE, baseUri = NONE}

  fun textRes (s : string) : XInclude.resource_content =
    XInclude.TextBytes {bytes = Byte.stringToBytes s, encoding = NONE}

  fun parseAt (base : string, xml : string) : Xml.document =
    Xml.parseWith (XmlConfig.withBaseUri (SOME base) XmlConfig.default) xml

  fun readBytesFile (path : string) : Word8Vector.vector =
    let
      val ins = BinIO.openIn path
      fun loop acc =
        let val v = BinIO.inputN (ins, 16384)
        in if Word8Vector.length v = 0 then Word8Vector.concat (List.rev acc) else loop (v :: acc) end
      val res = loop [] handle ex => (BinIO.closeIn ins; raise ex)
      val () = BinIO.closeIn ins
    in res end

  fun writeTextFile (path : string, s : string) : unit =
    let val outs = TextIO.openOut path
    in TextIO.output (outs, s); TextIO.closeOut outs end

  fun fileExists (path : string) : bool =
    OS.FileSys.access (path, [OS.FileSys.A_READ]) handle OS.SysErr _ => false

  fun uriToPath (u : Uri.t) : string =
    let val s = Uri.toString u
    in
      if String.isPrefix "file://" s then String.extract (s, 7, NONE)
      else s
    end

  fun fileResolver (req : XInclude.resource_request) : XInclude.resource_content option =
    let val p = uriToPath (#uri req)
    in
      if fileExists p then
        SOME (XInclude.XmlBytes {bytes = readBytesFile p, encoding = NONE, baseUri = SOME (#uri req)})
      else NONE
    end

  fun testBasicXmlAndMediaTypes () =
    let
      val lastReq = ref (NONE : XInclude.resource_request option)
      val res =
        fn req =>
          (lastReq := SOME req;
           memResolver [
             ("http://ex.org/part.xml", xmlRes "<!-- pre --><p>one</p><!-- post -->"),
             ("http://ex.org/svg.svg", xmlRes "<svg><rect/></svg>"),
             ("http://ex.org/root.xml", xmlRes "<!-- rpre --><newroot>ok</newroot><!-- rpost -->")
           ] req)
      val cfg = XInclude.withBaseFixup false (XInclude.withResolver res XInclude.default)
      val doc = parseAt ("http://ex.org/main.xml",
        "<doc " ^ xi ^ ">" ^
        "<xi:include href=\"part.xml\" accept=\"application/xml\" accept-language=\"en-US\"/>" ^
        "<xi:include href=\"svg.svg\" parse=\"image/svg+xml\"/>" ^
        "<xi:include href=\"part.xml\" parse=\"application/xml; charset=utf-8\"><ignored>x</ignored><!-- c --></xi:include>" ^
        "</doc>")
      val out = XInclude.process cfg doc
      val rootDoc = parseAt ("http://ex.org/main.xml",
        "<!-- docpre --><xi:include " ^ xi ^ " href=\"root.xml\"/><!-- docpost -->")
      val outRoot = XInclude.process cfg rootDoc
    in
      check ("accept and accept-language forwarded",
        case !lastReq of
          SOME _ => true
        | NONE => false);
      let
        val _ = XInclude.process cfg (parseAt ("http://ex.org/main.xml",
          "<d " ^ xi ^ "><xi:include href=\"part.xml\" accept=\"application/xml\" accept-language=\"en-US\"/></d>"))
      in
        check ("exact accept/accept-language values",
          case !lastReq of
            SOME r => #accept r = SOME "application/xml" andalso #acceptLanguage r = SOME "en-US"
          | NONE => false)
      end;
      check ("prolog/epilog comments and media types included",
        Xml.toString out =
        "<doc " ^ xi ^ "><!-- pre --><p>one</p><!-- post --><svg><rect/></svg><!-- pre --><p>one</p><!-- post --></doc>");
      check ("root xi:include replacement preserves prolog/epilog",
        #localName (#name (#root outRoot)) = "newroot"
        andalso #prolog outRoot = [Xml.PrologComment " docpre ", Xml.PrologComment " rpre "]
        andalso #epilog outRoot = [Xml.PrologComment " rpost ", Xml.PrologComment " docpost "]);
      raisesCode ("root replacement with text is fatal", "XI-ROOT-REPLACEMENT", fn () =>
        ignore (XInclude.process cfg (parseAt ("http://ex.org/main.xml",
          "<xi:include " ^ xi ^ " href=\"part.xml\" parse=\"text\"/>"))))
    end

  fun testTextInclusionAndEncodings () =
    let
      val utf8BomBytes = Word8Vector.concat [
        Word8Vector.fromList [0wxEF, 0wxBB, 0wxBF],
        Byte.stringToBytes "line0\nline1\ncaf\195\169\nline3\n"
      ]
      val latin1Bytes = Word8Vector.fromList [0wx63, 0wx61, 0wx66, 0wxE9]
      val utf16Bytes = Encoding.encodeString (Encoding.Utf16, "hi\195\169")
      val badUtf8Bytes = Word8Vector.fromList [0wxFF, 0wxFE, 0wxFF]
      val nulBytes = Word8Vector.fromList [0wx41, 0wx00, 0wx42]
      val res = memResolver [
        ("http://ex.org/plain.txt", textRes "<raw & text>"),
        ("http://ex.org/bom.txt", XInclude.TextBytes {bytes = utf8BomBytes, encoding = NONE}),
        ("http://ex.org/latin1.txt", XInclude.TextBytes {bytes = latin1Bytes, encoding = NONE}),
        ("http://ex.org/utf16.txt", XInclude.TextBytes {bytes = utf16Bytes, encoding = NONE}),
        ("http://ex.org/badutf8.txt", XInclude.TextBytes {bytes = badUtf8Bytes, encoding = SOME Encoding.Utf8}),
        ("http://ex.org/nul.txt", XInclude.TextBytes {bytes = nulBytes, encoding = NONE})
      ]
      val cfg = XInclude.withResolver res XInclude.default
      val d1 = XInclude.process cfg (parseAt ("http://ex.org/m.xml",
        "<d " ^ xi ^ ">A<xi:include href=\"plain.txt\" parse=\"text\"/>B</d>"))
      val d2 = XInclude.process cfg (parseAt ("http://ex.org/m.xml",
        "<d " ^ xi ^ "><xi:include href=\"latin1.txt\" parse=\"text\" encoding=\"ISO-8859-1\"/></d>"))
      val d3 = XInclude.process cfg (parseAt ("http://ex.org/m.xml",
        "<d " ^ xi ^ "><xi:include href=\"latin1.txt\" parse=\"text/plain; charset=iso-8859-1\"/></d>"))
      val d4 = XInclude.process cfg (parseAt ("http://ex.org/m.xml",
        "<d " ^ xi ^ "><xi:include href=\"utf16.txt\" parse=\"text\"/></d>"))
      val d5 = XInclude.process cfg (parseAt ("http://ex.org/m.xml",
        "<d " ^ xi ^ "><xi:include href=\"bom.txt\" parse=\"text/plain\" fragid=\"line=1,3\"/></d>"))
      val d6 = XInclude.process cfg (parseAt ("http://ex.org/m.xml",
        "<d " ^ xi ^ "><xi:include href=\"bom.txt\" parse=\"text\" fragid=\"char=12,16\"/></d>"))
      val d7 = XInclude.process cfg (parseAt ("http://ex.org/m.xml",
        "<d " ^ xi ^ "><xi:include href=\"badutf8.txt\" parse=\"text\"><xi:fallback>fb</xi:fallback></xi:include></d>"))
      val d8 = XInclude.process cfg (parseAt ("http://ex.org/m.xml",
        "<d " ^ xi ^ "><xi:include href=\"plain.txt\" parse=\"text\" encoding=\"no-such-charset\"><xi:fallback>enc-fb</xi:fallback></xi:include></d>"))
    in
      check ("text coalesced with adjacent text",
        #children (#root d1) = [Xml.Text "A<raw & text>B"]);
      check ("ISO-8859-1 encoding attr decoded",
        #children (#root d2) = [Xml.Text "caf\195\169"]);
      check ("text/plain; charset= media param decoded",
        #children (#root d3) = [Xml.Text "caf\195\169"]);
      check ("UTF-16 BOM sniffed and decoded",
        #children (#root d4) = [Xml.Text "hi\195\169"]);
      check ("UTF-8 BOM stripped + RFC 5147 line=1,3",
        #children (#root d5) = [Xml.Text "line1\ncaf\195\169\n"]);
      check ("RFC 5147 char=12,16 over UTF-8 codepoints",
        #children (#root d6) = [Xml.Text "caf\195\169"]);
      check ("decode error triggers fallback",
        #children (#root d7) = [Xml.Text "fb"]);
      check ("unknown encoding triggers fallback",
        #children (#root d8) = [Xml.Text "enc-fb"]);
      raisesCode ("NUL byte in text is FATAL even with fallback", "XI-INVALID-XML-CHAR", fn () =>
        ignore (XInclude.process cfg (parseAt ("http://ex.org/m.xml",
          "<d " ^ xi ^ "><xi:include href=\"nul.txt\" parse=\"text\"><xi:fallback>nope</xi:fallback></xi:include></d>"))))
    end

  fun testXInclude11Features () =
    let
      val res = memResolver [
        ("http://ex.org/target.xml", xmlRes (
          "<book><chap xml:id=\"c1\" role=\"orig\" xmlns:p=\"urn:inner\"><p:t>One</p:t></chap>" ^
          "<chap xml:id=\"c2\">Two</chap></book>"))
      ]
      val cfg = XInclude.withBaseFixup false (XInclude.withResolver res XInclude.default)
      (* fragid overrides xpointer; set-xml-id replaces xml:id; xila copies local attr; foreign attr copies with collision handling *)
      val doc1 = parseAt ("http://ex.org/m.xml",
        "<doc " ^ xi ^ " " ^ xila ^ ">" ^
        "  <xi:include href=\"target.xml\" fragid=\"c1\" xpointer=\"c2\"" ^
        "              set-xml-id=\"renamed\" xila:role=\"overridden\" xila:class=\"hi\"" ^
        "              xmlns:p=\"urn:outer-p\" p:tag=\"v\"/>" ^
        "  <xi:include href=\"target.xml\" fragid=\"c2\" set-xml-id=\"\"/>" ^
        "</doc>")
      val out1 = XInclude.process cfg doc1
      val elems = List.mapPartial (fn Xml.Element e => SOME e | _ => NONE) (#children (#root out1))
      fun findAttr (e : Xml.element, uriOpt, loc) =
        List.find (fn a => #uri (#name a) = uriOpt andalso #localName (#name a) = loc) (#attributes e)
    in
      check ("two top-level included chapters", List.length elems = 2);
      let val c1 = List.nth (elems, 0)
      in
        check ("fragid took precedence over xpointer",
          case #children c1 of [Xml.Element ch] => #localName (#name ch) = "t" | _ => false);
        check ("set-xml-id replaced xml:id",
          case findAttr (c1, SOME XmlName.xmlNamespace, "id") of
            SOME a => #value a = "renamed" andalso #attrType a = XmlDtd.Id
          | NONE => false);
        check ("xila:role overwrote local role",
          case findAttr (c1, NONE, "role") of SOME a => #value a = "overridden" | NONE => false);
        check ("xila:class added local class",
          case findAttr (c1, NONE, "class") of SOME a => #value a = "hi" | NONE => false);
        check ("foreign attr copied and re-serialized cleanly despite prefix collision",
          case findAttr (c1, SOME "urn:outer-p", "tag") of
            SOME a => #value a = "v" andalso #prefix (#name a) <> SOME "p"
          | NONE => false);
        (* Round-trip parse of serialized output guarantees valid namespace declarations *)
        check ("output round-trips through Xml.parse",
          (ignore (Xml.parse (Xml.toString out1)); true))
      end;
      let val c2 = List.nth (elems, 1)
      in
        check ("set-xml-id=\"\" removed xml:id",
          not (isSome (findAttr (c2, SOME XmlName.xmlNamespace, "id"))))
      end
    end

  fun testFallbackAndStaticErrors () =
    let
      val res = memResolver [
        ("http://ex.org/good.xml", xmlRes "<ok/>"),
        ("http://ex.org/badxml.xml", xmlRes "<unclosed>")
      ]
      val cfg = XInclude.withBaseFixup false (XInclude.withResolver res XInclude.default)

      (* Nested fallback chain *)
      val nestedFb = XInclude.process cfg (parseAt ("http://ex.org/m.xml",
        "<d " ^ xi ^ "><xi:include href=\"m1.xml\"><xi:fallback>" ^
        "<xi:include href=\"m2.xml\"><xi:fallback><recovered/></xi:fallback></xi:include>" ^
        "</xi:fallback></xi:include></d>"))

      (* Untaken fallback with valid missing include succeeds *)
      val untakenValid = XInclude.process cfg (parseAt ("http://ex.org/m.xml",
        "<d " ^ xi ^ "><xi:include href=\"good.xml\"><xi:fallback>" ^
        "<xi:include href=\"missing.xml\"/>" ^
        "</xi:fallback></xi:include></d>"))
    in
      check ("nested fallback chain recovered",
        Xml.toString nestedFb = "<d " ^ xi ^ "><recovered/></d>");
      check ("untaken valid fallback not executed",
        Xml.toString untakenValid = "<d " ^ xi ^ "><ok/></d>");

      (* Fatal XML parse error MUST NOT trigger fallback *)
      raisesCode ("bad XML in acquired resource is fatal despite fallback", "XI-XML-PARSE", fn () =>
        ignore (XInclude.process cfg (parseAt ("http://ex.org/m.xml",
          "<d " ^ xi ^ "><xi:include href=\"badxml.xml\"><xi:fallback><no/></xi:fallback></xi:include></d>"))));

      (* Untaken fallback with syntactically malformed xi:include MUST fail *)
      raisesCode ("malformed xi:include inside untaken fallback fails", "XI-BAD-PARSE", fn () =>
        ignore (XInclude.process cfg (parseAt ("http://ex.org/m.xml",
          "<d " ^ xi ^ "><xi:include href=\"good.xml\"><xi:fallback><xi:include href=\"x.xml\" parse=\"bogus\"/></xi:fallback></xi:include></d>"))));

      raisesCode ("misplaced xi:fallback outside xi:include", "XI-MISPLACED-FALLBACK", fn () =>
        ignore (XInclude.process cfg (Xml.parse ("<d " ^ xi ^ "><xi:fallback/></d>"))));

      raisesCode ("misplaced xi:fallback nested in non-xi child of xi:include", "XI-MISPLACED-FALLBACK", fn () =>
        ignore (XInclude.process cfg (parseAt ("http://ex.org/m.xml",
          "<d " ^ xi ^ "><xi:include href=\"good.xml\"><wrap><xi:fallback/></wrap></xi:include></d>"))));

      raisesCode ("multiple xi:fallback children", "XI-MULTIPLE-FALLBACK", fn () =>
        ignore (XInclude.process cfg (parseAt ("http://ex.org/m.xml",
          "<d " ^ xi ^ "><xi:include href=\"good.xml\"><xi:fallback/><xi:fallback/></xi:include></d>"))));

      raisesCode ("direct xi:include child of xi:include", "XI-BAD-CHILD", fn () =>
        ignore (XInclude.process cfg (parseAt ("http://ex.org/m.xml",
          "<d " ^ xi ^ "><xi:include href=\"good.xml\"><xi:include href=\"good.xml\"/></xi:include></d>"))));

      raisesCode ("non-fallback xi:* child of xi:include", "XI-BAD-CHILD", fn () =>
        ignore (XInclude.process cfg (parseAt ("http://ex.org/m.xml",
          "<d " ^ xi ^ "><xi:include href=\"good.xml\"><xi:other/></xi:include></d>"))));

      raisesCode ("fragment '#' in href is fatal", "XI-HREF-FRAGMENT", fn () =>
        ignore (XInclude.process cfg (Xml.parse ("<d " ^ xi ^ "><xi:include href=\"a.xml#id1\"/></d>"))));

      raisesCode ("xpointer with parse=text is fatal", "XI-XPOINTER-ON-TEXT", fn () =>
        ignore (XInclude.process cfg (Xml.parse ("<d " ^ xi ^ "><xi:include href=\"a.txt\" parse=\"text\" xpointer=\"foo\"/></d>"))));

      raisesCode ("missing href with parse=text is fatal", "XI-MISSING-HREF", fn () =>
        ignore (XInclude.process cfg (Xml.parse ("<d " ^ xi ^ "><xi:include parse=\"text\"/></d>"))));

      raisesCode ("missing href and xpointer/fragid is fatal", "XI-MISSING-HREF", fn () =>
        ignore (XInclude.process cfg (Xml.parse ("<d " ^ xi ^ "><xi:include/></d>"))));

      raisesCode ("invalid accept char outside #x20-#x7E", "XI-BAD-ACCEPT", fn () =>
        ignore (XInclude.process cfg (Xml.parse ("<d " ^ xi ^ "><xi:include href=\"a.xml\" accept=\"text&#10;bad\"/></d>"))));

      raisesCode ("invalid parse media type", "XI-BAD-PARSE", fn () =>
        ignore (XInclude.process cfg (Xml.parse ("<d " ^ xi ^ "><xi:include href=\"a.bin\" parse=\"application/octet-stream\"/></d>"))))
    end

  fun testLoopsAndDepth () =
    let
      val res = memResolver [
        ("http://ex.org/self.xml", xmlRes ("<a " ^ xi ^ "><xi:include href=\"self.xml\"/></a>")),
        ("http://ex.org/loopA.xml", xmlRes ("<a " ^ xi ^ "><xi:include href=\"loopB.xml\"/></a>")),
        ("http://ex.org/loopB.xml", xmlRes ("<b " ^ xi ^ "><xi:include href=\"loopA.xml\"/></b>")),
        ("http://ex.org/shared.xml", xmlRes "<s/>"),
        ("http://ex.org/left.xml", xmlRes ("<l " ^ xi ^ "><xi:include href=\"shared.xml\"/></l>")),
        ("http://ex.org/right.xml", xmlRes ("<r " ^ xi ^ "><xi:include href=\"shared.xml\"/></r>")),
        ("http://ex.org/d1.xml", xmlRes ("<d1 " ^ xi ^ "><xi:include href=\"d2.xml\"/></d1>")),
        ("http://ex.org/d2.xml", xmlRes ("<d2 " ^ xi ^ "><xi:include href=\"d3.xml\"/></d2>")),
        ("http://ex.org/d3.xml", xmlRes ("<d3 " ^ xi ^ "><xi:include href=\"d4.xml\"/></d3>")),
        ("http://ex.org/d4.xml", xmlRes "<leaf/>")
      ]
      val cfg = XInclude.withBaseFixup false (XInclude.withResolver res XInclude.default)
      val diamond = XInclude.process cfg (parseAt ("http://ex.org/main.xml",
        "<m " ^ xi ^ "><xi:include href=\"left.xml\"/><xi:include href=\"right.xml\"/></m>"))
      val intraReuse = XInclude.process cfg (Xml.parse (
        "<m " ^ xi ^ "><p xml:id=\"p1\">hi</p><xi:include xpointer=\"p1\"/><xi:include xpointer=\"p1\"/></m>"))
    in
      raisesCode ("direct self-inclusion loop", "XI-LOOP", fn () =>
        ignore (XInclude.process cfg (parseAt ("http://ex.org/self.xml",
          "<a " ^ xi ^ "><xi:include href=\"self.xml\"/></a>"))));
      raisesCode ("mutual A->B->A loop", "XI-LOOP", fn () =>
        ignore (XInclude.process cfg (parseAt ("http://ex.org/loopA.xml",
          "<a " ^ xi ^ "><xi:include href=\"loopB.xml\"/></a>"))));
      raisesCode ("intra-document self-inclusion loop", "XI-LOOP", fn () =>
        ignore (XInclude.process cfg (Xml.parse (
          "<m " ^ xi ^ "><a xml:id=\"x\"><xi:include xpointer=\"x\"/></a></m>"))));
      raisesCode ("empty href without xpointer is self-loop", "XI-LOOP", fn () =>
        ignore (XInclude.process cfg (Xml.parse (
          "<m " ^ xi ^ "><xi:include href=\"\"/></m>"))));
      check ("diamond DAG inclusion succeeds",
        Xml.toString diamond = "<m " ^ xi ^ "><l " ^ xi ^ "><s/></l><r " ^ xi ^ "><s/></r></m>");
      check ("sibling intra-document reuse succeeds",
        List.length (#children (#root intraReuse)) = 3);
      raisesCode ("maxDepth 3 rejects depth-4 chain", "XI-MAX-DEPTH", fn () =>
        ignore (XInclude.process (XInclude.withMaxDepth (SOME 3) cfg)
          (parseAt ("http://ex.org/m.xml", "<m " ^ xi ^ "><xi:include href=\"d1.xml\"/></m>"))));
      check ("maxDepth 4 accepts depth-4 chain",
        Xml.toString (XInclude.process (XInclude.withMaxDepth (SOME 4) cfg)
          (parseAt ("http://ex.org/m.xml", "<m " ^ xi ^ "><xi:include href=\"d1.xml\"/></m>")))
        = "<m " ^ xi ^ "><d1 " ^ xi ^ "><d2 " ^ xi ^ "><d3 " ^ xi ^ "><leaf/></d3></d2></d1></m>")
    end

  fun testBaseLangAndNamespaceFixup () =
    let
      val res = memResolver [
        ("http://ex.org/dir/sub/b.xml", xmlRes "<b>hi</b>"),
        ("http://ex.org/dir/sub/withbase.xml", xmlRes "<b xml:base=\"img/\">hi</b>"),
        ("http://ex.org/dir/sub/absbase.xml", xmlRes "<b xml:base=\"https://cdn.example/a/\">hi</b>"),
        ("http://ex.org/dir/sub/chain.xml", xmlRes ("<xi:include " ^ xi ^ " href=\"leaf.xml\"/>")),
        ("http://ex.org/dir/sub/leaf.xml", xmlRes "<leaf/>"),
        ("http://ex.org/dir/lang.xml", xmlRes "<wrap xml:lang=\"fr\"><p xml:id=\"p1\">bonjour</p></wrap>"),
        ("http://ex.org/dir/nolang.xml", xmlRes "<p>plain</p>"),
        ("http://ex.org/dir/unqual.xml", xmlRes "<item/>"),
        ("http://ex.org/dir/prefixed.xml", xmlRes "<w xmlns:q=\"urn:q\"><q:item xml:id=\"qi\"/></w>")
      ]
      val cfg = XInclude.withResolver res XInclude.default
      fun firstElemAttr (doc : Xml.document, uriOpt, loc) =
        case #children (#root doc) of
          Xml.Element e :: _ =>
            Option.map #value
              (List.find (fn a => #uri (#name a) = uriOpt andalso #localName (#name a) = loc) (#attributes e))
        | _ => NONE

      val b1 = XInclude.process cfg (parseAt ("http://ex.org/dir/a.xml",
        "<r " ^ xi ^ "><xi:include href=\"sub/b.xml\"/></r>"))
      val b2 = XInclude.process cfg (parseAt ("http://ex.org/dir/a.xml",
        "<r " ^ xi ^ "><xi:include href=\"sub/withbase.xml\"/></r>"))
      val b3 = XInclude.process cfg (parseAt ("http://ex.org/dir/a.xml",
        "<r " ^ xi ^ "><xi:include href=\"sub/absbase.xml\"/></r>"))
      val b4 = XInclude.process cfg (parseAt ("http://ex.org/dir/a.xml",
        "<r " ^ xi ^ "><xi:include href=\"sub/chain.xml\"/></r>"))
      val bNoFix = XInclude.process (XInclude.withBaseFixup false cfg) (parseAt ("http://ex.org/dir/a.xml",
        "<r " ^ xi ^ "><xi:include href=\"sub/b.xml\"/></r>"))

      val l1 = XInclude.process cfg (parseAt ("http://ex.org/dir/a.xml",
        "<r " ^ xi ^ " xml:lang=\"en\"><xi:include href=\"nolang.xml\"/></r>"))
      val l2 = XInclude.process cfg (parseAt ("http://ex.org/dir/a.xml",
        "<r " ^ xi ^ "><xi:include href=\"lang.xml\" xpointer=\"p1\"/></r>"))
      val l3 = XInclude.process cfg (parseAt ("http://ex.org/dir/a.xml",
        "<r " ^ xi ^ " xml:lang=\"FR\"><xi:include href=\"lang.xml\" xpointer=\"p1\"/></r>"))
      val lNoFix = XInclude.process (XInclude.withLangFixup false cfg) (parseAt ("http://ex.org/dir/a.xml",
        "<r " ^ xi ^ " xml:lang=\"en\"><xi:include href=\"nolang.xml\"/></r>"))

      val ns1 = XInclude.process (XInclude.withBaseFixup false cfg) (parseAt ("http://ex.org/dir/a.xml",
        "<r xmlns=\"urn:outer\" " ^ xi ^ "><xi:include href=\"unqual.xml\"/></r>"))
      val ns1RoundTrip = Xml.parse (Xml.toString ns1)
      val ns2 = XInclude.process (XInclude.withBaseFixup false cfg) (parseAt ("http://ex.org/dir/a.xml",
        "<r " ^ xi ^ "><xi:include href=\"prefixed.xml\" xpointer=\"qi\"/></r>"))
      val ns2RoundTrip = Xml.parse (Xml.toString ns2)
    in
      check ("xml:base added as sub/b.xml", firstElemAttr (b1, SOME XmlName.xmlNamespace, "base") = SOME "sub/b.xml");
      check ("explicit relative xml:base preserved & rebased to sub/img/",
        firstElemAttr (b2, SOME XmlName.xmlNamespace, "base") = SOME "sub/img/");
      check ("explicit absolute xml:base preserved verbatim",
        firstElemAttr (b3, SOME XmlName.xmlNamespace, "base") = SOME "https://cdn.example/a/");
      check ("chained root include rebased to sub/leaf.xml",
        firstElemAttr (b4, SOME XmlName.xmlNamespace, "base") = SOME "sub/leaf.xml");
      check ("withBaseFixup false suppresses xml:base",
        firstElemAttr (bNoFix, SOME XmlName.xmlNamespace, "base") = NONE);

      check ("xml:lang=\"\" added when parent has en and included has none",
        firstElemAttr (l1, SOME XmlName.xmlNamespace, "lang") = SOME "");
      check ("xml:lang=\"fr\" inherited from included ancestor",
        firstElemAttr (l2, SOME XmlName.xmlNamespace, "lang") = SOME "fr");
      check ("case-insensitive matching xml:lang FR vs fr adds no duplicate",
        firstElemAttr (l3, SOME XmlName.xmlNamespace, "lang") = NONE);
      check ("withLangFixup false suppresses xml:lang",
        firstElemAttr (lNoFix, SOME XmlName.xmlNamespace, "lang") = NONE);

      check ("unqualified element inside default ns gets xmlns=\"\" on round-trip",
        case #children (#root ns1RoundTrip) of
          [Xml.Element e] => #uri (#name e) = NONE andalso #localName (#name e) = "item"
        | _ => false);
      check ("xpointer-selected prefixed element keeps its xmlns binding on round-trip",
        case #children (#root ns2RoundTrip) of
          [Xml.Element e] => #uri (#name e) = SOME "urn:q" andalso #localName (#name e) = "item"
        | _ => false)
    end

  fun testXPointerFramework () =
    let
      val doc = Xml.parse (
        "<!DOCTYPE root [<!ATTLIST sec dtdid ID #IMPLIED>]>" ^
        "<root><!-- skip --><sec dtdid=\"s1\"><p>a</p><p xml:id=\"p2\">b</p></sec><sec xml:id=\"s2\"><p>c</p></sec></root>")
      val captured = ref (NONE : ((string * string) list * string) option)
      val customHandlers : XInclude.scheme_handler list = [
        {scheme = "xpath",
         select = fn (d, ns, expr) =>
           (captured := SOME (ns, expr);
            if expr = "fail()" then []
            else [Xml.Element (#root d)])},
        {scheme = "{http://example.org/xptr}pick",
         select = fn (d, ns, expr) =>
           (captured := SOME (ns, expr);
            XInclude.evaluateXPointer [] (d, "element(" ^ expr ^ ")"))}
      ]
    in
      check ("shorthand xml:id",
        case XInclude.evaluateXPointer [] (doc, "p2") of
          [Xml.Element e] => #children e = [Xml.Text "b"]
        | _ => false);
      check ("shorthand DTD ID",
        case XInclude.evaluateXPointer [] (doc, "s1") of
          [Xml.Element e] => #localName (#name e) = "sec" andalso List.length (#children e) = 2
        | _ => false);
      check ("shorthand miss returns empty",
        null (XInclude.evaluateXPointer [] (doc, "noSuchId")));
      check ("element(/1/1/2) skips comment and selects p2",
        case XInclude.evaluateXPointer [] (doc, "element(/1/1/2)") of
          [Xml.Element e] => #children e = [Xml.Text "b"]
        | _ => false);
      check ("element(s1/1) selects first child of s1",
        case XInclude.evaluateXPointer [] (doc, "element(s1/1)") of
          [Xml.Element e] => #children e = [Xml.Text "a"]
        | _ => false);
      check ("element(/1/2/1) selects c",
        case XInclude.evaluateXPointer [] (doc, "element(/1/2/1)") of
          [Xml.Element e] => #children e = [Xml.Text "c"]
        | _ => false);
      check ("invalid tumbler /0 or /01 or /2 falls through to next part",
        case XInclude.evaluateXPointer [] (doc, "unknown(x) element(/0) element(/01) element(/2) element(/1/2)") of
          [Xml.Element e] => #localName (#name e) = "sec"
        | _ => false);
      check ("circumflex escaping and balanced parens in scheme data",
        case XInclude.evaluateXPointer customHandlers (doc, "xmlns(a=urn:a) xpath(fn(1,2) ^(hi^) ^^)") of
          [Xml.Element _] =>
            (case !captured of
               SOME (ns, data) =>
                 data = "fn(1,2) (hi) ^"
                 andalso List.exists (fn (k, v) => k = "a" andalso v = "urn:a") ns
             | NONE => false)
        | _ => false);
      check ("namespace-qualified custom scheme via xmlns() + fallthrough from failing xpath",
        case XInclude.evaluateXPointer customHandlers
               (doc, "xmlns(x=http://example.org/xptr) xpath(fail()) x:pick(/1/2/1)") of
          [Xml.Element e] => #children e = [Xml.Text "c"]
        | _ => false);
      check ("unbound prefixed scheme skipped gracefully",
        case XInclude.evaluateXPointer customHandlers (doc, "unbound:pick(/1) element(/1/2/1)") of
          [Xml.Element e] => #children e = [Xml.Text "c"]
        | _ => false);
      raisesCode ("empty xpointer is syntax error", "XPTR-SYNTAX", fn () =>
        ignore (XInclude.evaluateXPointer [] (doc, "")));
      raisesCode ("unbalanced paren is syntax error", "XPTR-SYNTAX", fn () =>
        ignore (XInclude.evaluateXPointer [] (doc, "element(/1")));
      raisesCode ("invalid circumflex escape is syntax error", "XPTR-SYNTAX", fn () =>
        ignore (XInclude.evaluateXPointer [] (doc, "element(^a)")))
    end

  fun testDifferentialXmllint () =
    let
      val hasXmllint =
        OS.FileSys.access ("/usr/bin/xmllint", [OS.FileSys.A_EXEC])
        handle OS.SysErr _ => false
    in
      if not hasXmllint then check ("xmllint absent (skipped)", true)
      else
        let
          val baseTmp = OS.FileSys.tmpName ()
          val () = (OS.FileSys.remove baseTmp handle _ => ())
          val dir = baseTmp ^ "_xidiff"
          val subDir = dir ^ "/sub"
          val () = OS.FileSys.mkDir dir
          val () = OS.FileSys.mkDir subDir
          val () = writeTextFile (subDir ^ "/b.xml", "<!-- c1 --><b xml:base=\"img/\">hello</b><!-- c2 -->")
          val () = writeTextFile (subDir ^ "/plain.txt", "alpha & beta < 3")
          val () = writeTextFile (subDir ^ "/target.xml", "<wrap><first/><second>picked</second></wrap>")
          val cases = [
            ("subdir-xml-base-rebase",
             "<root " ^ xi ^ "><xi:include href=\"sub/b.xml\"/></root>"),
            ("parse-text",
             "<root " ^ xi ^ ">pre-<xi:include href=\"sub/plain.txt\" parse=\"text\"/>-post</root>"),
            ("xpointer-element",
             "<root " ^ xi ^ "><xi:include href=\"sub/target.xml\" xpointer=\"element(/1/2)\"/></root>"),
            ("fallback-on-missing",
             "<root " ^ xi ^ "><xi:include href=\"sub/nope.xml\"><xi:fallback><fb>ok</fb></xi:fallback></xi:include></root>")
          ]
          val cfg = XInclude.withLangFixup false (XInclude.withResolver fileResolver XInclude.default)
          fun runOne (name, xmlSrc) =
            let
              val inPath = dir ^ "/" ^ name ^ ".xml"
              val outPath = dir ^ "/" ^ name ^ ".out"
              val () = writeTextFile (inPath, xmlSrc)
              val st = OS.Process.system ("/usr/bin/xmllint --xinclude " ^ inPath ^ " > " ^ outPath ^ " 2>/dev/null")
              val okRun = OS.Process.isSuccess st
              val xlDoc = if okRun then Xml.parseFile XmlConfig.default outPath else Xml.parse "<err/>"
              val runeDoc = XInclude.process cfg (Xml.parseFile (XmlConfig.withBaseUri (SOME ("file://" ^ inPath)) XmlConfig.default) inPath)
              val c14n = Xml.canonical (Xml.W3cC14n1_0 {withComments = true})
            in
              okRun andalso c14n runeDoc = c14n xlDoc
            end
          val allMatch = List.all runOne cases
          val _ = OS.Process.system ("rm -rf " ^ dir)
        in
          check ("100% C14N agreement with xmllint --xinclude across differential cases", allMatch)
        end
    end

  fun testSelfContainedW3cCatalog () =
    let
      val baseTmp = OS.FileSys.tmpName ()
      val () = (OS.FileSys.remove baseTmp handle _ => ())
      val dir = baseTmp ^ "_xicat"
      val sub = dir ^ "/ents"
      val () = OS.FileSys.mkDir dir
      val () = OS.FileSys.mkDir sub
      val () = writeTextFile (sub ^ "/inc.xml", "<part>hello</part>")
      val () = writeTextFile (sub ^ "/inc.txt", "raw <text>")
      val () = writeTextFile (dir ^ "/t_ok.xml",
        "<doc " ^ xi ^ "><xi:include href=\"ents/inc.xml\"/><xi:include href=\"ents/inc.txt\" parse=\"text\"/></doc>")
      val () = writeTextFile (dir ^ "/t_ok_res.xml",
        "<doc " ^ xi ^ "><part xml:base=\"ents/inc.xml\">hello</part>raw &lt;text&gt;</doc>")
      val () = writeTextFile (dir ^ "/t_err.xml",
        "<doc " ^ xi ^ "><xi:include href=\"ents/inc.xml#bad\"/></doc>")
      val () = writeTextFile (dir ^ "/testdescr.xml",
        "<testsuite>" ^
        "  <testcases basedir=\".\">" ^
        "    <testcase id=\"cat-1\" href=\"t_ok.xml\" type=\"success\">" ^
        "      <output>t_ok_res.xml</output>" ^
        "    </testcase>" ^
        "    <testcase id=\"cat-2\" href=\"t_err.xml\" type=\"error\"/>" ^
        "  </testcases>" ^
        "</testsuite>")

      val catDoc = Xml.parseFile XmlConfig.default (dir ^ "/testdescr.xml")
      fun attrOf (e : Xml.element, k : string) =
        Option.map #value (List.find (fn a => #uri (#name a) = NONE andalso #localName (#name a) = k) (#attributes e))
      fun elemText (e : Xml.element) =
        String.concat (List.mapPartial (fn Xml.Text t => SOME t | _ => NONE) (#children e))
      val cfg = XInclude.withResolver fileResolver XInclude.default
      val c14n = Xml.canonical (Xml.W3cC14n1_0 {withComments = true})
      fun checkCase (tc : Xml.element) : bool =
        let
          val href = valOf (attrOf (tc, "href"))
          val ty = valOf (attrOf (tc, "type"))
          val inPath = dir ^ "/" ^ href
          val doc = Xml.parseFile (XmlConfig.withBaseUri (SOME ("file://" ^ inPath)) XmlConfig.default) inPath
        in
          if ty = "success" then
            let
              val outName =
                case List.find (fn Xml.Element ch => #localName (#name ch) = "output" | _ => false) (#children tc) of
                  SOME (Xml.Element oe) => elemText oe
                | _ => ""
              val expected = Xml.parseFile XmlConfig.default (dir ^ "/" ^ outName)
              val actual = XInclude.process cfg doc
            in
              c14n actual = c14n expected
            end
          else if ty = "error" then
            (ignore (XInclude.process cfg doc); false)
            handle XInclude.XIncludeError _ => true
          else false
        end
      val testCases =
        List.concat
          (List.mapPartial
             (fn Xml.Element tcs =>
                   if #localName (#name tcs) = "testcases" then
                     SOME (List.mapPartial (fn Xml.Element tc => if #localName (#name tc) = "testcase" then SOME tc else NONE | _ => NONE) (#children tcs))
                   else NONE
               | _ => NONE)
             (#children (#root catDoc)))
      val ok = List.length testCases = 2 andalso List.all checkCase testCases
      val _ = OS.Process.system ("rm -rf " ^ dir)
    in
      check ("self-contained W3C testdescr.xml catalog passes all cases", ok)
    end

  fun testStrictUtf8Rejection () =
    let
      fun mkBytes xs = Word8Vector.fromList (List.map Word8.fromInt xs)
      val badCases = [
        ("overlong 2-byte slash", [0xC0, 0xAF]),
        ("overlong 2-byte max", [0xC1, 0xBF]),
        ("overlong 3-byte slash", [0xE0, 0x80, 0xAF]),
        ("overlong 3-byte 0x7FF", [0xE0, 0x9F, 0xBF]),
        ("overlong 4-byte slash", [0xF0, 0x80, 0x80, 0xAF]),
        ("overlong 4-byte 0xFFFF", [0xF0, 0x8F, 0xBF, 0xBF]),
        ("UTF-8 high surrogate U+D800", [0xED, 0xA0, 0x80]),
        ("UTF-8 low surrogate U+DFFF", [0xED, 0xBF, 0xBF]),
        ("UTF-8 above U+10FFFF", [0xF4, 0x90, 0x80, 0x80]),
        ("invalid 2-byte continuation", [0xC2, 0x20]),
        ("invalid 3-byte continuation", [0xE2, 0x20, 0x80]),
        ("invalid 4-byte continuation", [0xF0, 0x9F, 0x20, 0x80]),
        ("truncated 2-byte tail", [0x41, 0xC2]),
        ("truncated 3-byte tail", [0x41, 0xE2, 0x82]),
        ("truncated 4-byte tail", [0x41, 0xF0, 0x9F, 0x98])
      ]
      val validMulti = Byte.stringToBytes "A\195\169\226\130\172\240\159\152\128Z"
      val illegalXmlChar = mkBytes [0xEF, 0xBF, 0xBE] (* U+FFFE: valid UTF-8, illegal XML 1.0 Char *)
      val resEntries =
        ("http://ex.org/multi.txt", XInclude.TextBytes {bytes = validMulti, encoding = SOME Encoding.Utf8})
        :: ("http://ex.org/fffe.txt", XInclude.TextBytes {bytes = illegalXmlChar, encoding = SOME Encoding.Utf8})
        :: List.map (fn (nm, bs) =>
             ("http://ex.org/" ^ nm, XInclude.TextBytes {bytes = mkBytes bs, encoding = SOME Encoding.Utf8}))
             badCases
      fun mkResolver () =
        fn req =>
          let val k = Uri.toString (#uri req)
          in
            case List.find (fn (u, _) => u = k) resEntries of
              SOME (_, c) => SOME c
            | NONE => NONE
          end
      val cfg = XInclude.withResolver (mkResolver ()) XInclude.default
      fun checkBad (nm, bs) =
        let
          val uri = "http://ex.org/bad.txt"
          val oneCfg =
            XInclude.withResolver
              (memResolver [(uri, XInclude.TextBytes {bytes = mkBytes bs, encoding = SOME Encoding.Utf8})])
              XInclude.default
          val docNoFb = parseAt ("http://ex.org/m.xml",
            "<d " ^ xi ^ "><xi:include href=\"bad.txt\" parse=\"text\"/></d>")
          val docFb = parseAt ("http://ex.org/m.xml",
            "<d " ^ xi ^ "><xi:include href=\"bad.txt\" parse=\"text\"><xi:fallback>fb</xi:fallback></xi:include></d>")
          val outFb = XInclude.process oneCfg docFb
        in
          raisesCode ("strict UTF-8 rejects " ^ nm, "XI-DECODE-ERROR", fn () =>
            ignore (XInclude.process oneCfg docNoFb));
          check ("strict UTF-8 triggers fallback on " ^ nm,
                 #children (#root outFb) = [Xml.Text "fb"])
        end
      val dSlice = XInclude.process cfg (parseAt ("http://ex.org/m.xml",
        "<d " ^ xi ^ "><xi:include href=\"multi.txt\" parse=\"text\" fragid=\"char=1,4\"/></d>"))
    in
      List.app checkBad badCases;
      check ("RFC 5147 char=1,4 slices 2/3/4-byte UTF-8 code points cleanly",
             #children (#root dSlice) = [Xml.Text "\195\169\226\130\172\240\159\152\128"]);
      raisesCode ("U+FFFE valid UTF-8 is fatal XI-INVALID-XML-CHAR even with fallback",
                  "XI-INVALID-XML-CHAR", fn () =>
        ignore (XInclude.process cfg (parseAt ("http://ex.org/m.xml",
          "<d " ^ xi ^ "><xi:include href=\"fffe.txt\" parse=\"text\"><xi:fallback>no</xi:fallback></xi:include></d>"))))
    end

  fun testSecurityAndAuditRegressions () =
    let
      (* 1. Diamond exponential inclusion bomb (depth 10 -> 2^10 * 120 > 100,000 nodes, well under maxDepth=64) *)
      val bigLeaf = "<leaf>" ^ String.concat (List.tabulate (120, fn _ => "<i/>")) ^ "</leaf>"
      fun mkLevel i =
        if i = 10 then ("http://ex.org/b10.xml", xmlRes bigLeaf)
        else
          let val nxt = "b" ^ Int.toString (i + 1) ^ ".xml"
          in
            ("http://ex.org/b" ^ Int.toString i ^ ".xml",
             xmlRes ("<n " ^ xi ^ "><xi:include href=\"" ^ nxt ^ "\"/><xi:include href=\"" ^ nxt ^ "\"/></n>"))
          end
      val bombEntries = List.tabulate (11, mkLevel)
      val bombCfg = XInclude.withBaseFixup false (XInclude.withResolver (memResolver bombEntries) XInclude.default)
      val bombDoc = parseAt ("http://ex.org/main.xml",
        "<m " ^ xi ^ "><xi:include href=\"b0.xml\"><xi:fallback><safe/></xi:fallback></xi:include></m>")

      (* 2. Intra-document diamond bomb (no external resolver needed!) *)
      val intraBombDoc = Xml.parse (
        "<m " ^ xi ^ ">" ^
        "<a xml:id=\"L0\"><xi:include xpointer=\"L1\"/><xi:include xpointer=\"L1\"/></a>" ^
        "<a xml:id=\"L1\"><xi:include xpointer=\"L2\"/><xi:include xpointer=\"L2\"/></a>" ^
        "<a xml:id=\"L2\"><xi:include xpointer=\"L3\"/><xi:include xpointer=\"L3\"/></a>" ^
        "<a xml:id=\"L3\"><xi:include xpointer=\"L4\"/><xi:include xpointer=\"L4\"/></a>" ^
        "<a xml:id=\"L4\"><xi:include xpointer=\"L5\"/><xi:include xpointer=\"L5\"/></a>" ^
        "<a xml:id=\"L5\"><leaf/></a>" ^
        "</m>")

      (* 3. Expanded byte budget on repeated text inclusions *)
      val chunk200 = String.implode (List.tabulate (200, fn _ => #"a"))
      val byteRes = memResolver [("http://ex.org/chunk.txt", textRes chunk200)]
      val byteCfg = XInclude.withMaxExpandedBytes (SOME 500) (XInclude.withResolver byteRes XInclude.default)
      val byteDoc = parseAt ("http://ex.org/m.xml",
        "<d " ^ xi ^ ">" ^
        "<xi:include href=\"chunk.txt\" parse=\"text\"/>" ^
        "<xi:include href=\"chunk.txt\" parse=\"text\"/>" ^
        "<xi:include href=\"chunk.txt\" parse=\"text\"><xi:fallback>no</xi:fallback></xi:include>" ^
        "</d>")

      (* 4. Redirect circular inclusion (baseUri differs from requested targetUri) *)
      val redirRes =
        fn req =>
          let val u = Uri.toString (#uri req)
          in
            if u = "http://ex.org/alias.xml" then
              SOME (XInclude.XmlBytes {
                bytes = Byte.stringToBytes ("<a " ^ xi ^ "><xi:include href=\"real.xml\"/></a>"),
                encoding = NONE,
                baseUri = SOME (Uri.parse (Uri.Rfc3987, "http://ex.org/real.xml"))
              })
            else if u = "http://ex.org/real.xml" then
              SOME (XInclude.XmlBytes {
                bytes = Byte.stringToBytes ("<a " ^ xi ^ "><xi:include href=\"real.xml\"/></a>"),
                encoding = NONE,
                baseUri = SOME (Uri.parse (Uri.Rfc3987, "http://ex.org/real.xml"))
              })
            else NONE
          end
      val redirCfg = XInclude.withBaseFixup false (XInclude.withResolver redirRes XInclude.default)

      (* 5. Whole-doc include of ancestor currently included via xpointer *)
      val wholeLoopRes = memResolver [
        ("http://ex.org/a.xml", xmlRes ("<a " ^ xi ^ "><p xml:id=\"p1\"><xi:include href=\"b.xml\"/></p></a>")),
        ("http://ex.org/b.xml", xmlRes ("<b " ^ xi ^ "><xi:include href=\"a.xml\"/></b>"))
      ]
      val wholeLoopCfg = XInclude.withBaseFixup false (XInclude.withResolver wholeLoopRes XInclude.default)

      (* 6. Strict parse attribute checks (case-sensitive xml/text, no params on shorthand) *)
      val okRes = memResolver [("http://ex.org/ok.xml", xmlRes "<ok/>"), ("http://ex.org/ok.txt", textRes "ok")]
      val strictCfg = XInclude.withBaseFixup false (XInclude.withResolver okRes XInclude.default)

      (* 7. Illegal XML 1.0 control characters (0x01, 0x0B, 0x1F) in parse=text *)
      val ctrlRes = memResolver [
        ("http://ex.org/c1.txt", XInclude.TextBytes {bytes = Word8Vector.fromList [0wx41, 0wx01, 0wx42], encoding = NONE}),
        ("http://ex.org/c1f.txt", XInclude.TextBytes {bytes = Word8Vector.fromList [0wx41, 0wx1F, 0wx42], encoding = NONE})
      ]
      val ctrlCfg = XInclude.withResolver ctrlRes XInclude.default

      (* 8. Custom XPointer scheme inherits ancestor xmlns/xml:base/xml:lang *)
      val customRes = memResolver [
        ("http://ex.org/nsdoc.xml",
         xmlRes "<wrap xmlns:p=\"urn:p\" xml:base=\"sub/\" xml:lang=\"de\"><p:item>hallo</p:item></wrap>")
      ]
      val pickFirstChild : XInclude.scheme_handler = {
        scheme = "pick",
        select = fn (d, _, _) => #children (#root d)
      }
      val customCfg =
        XInclude.withSchemeHandlers [pickFirstChild]
          (XInclude.withResolver customRes XInclude.default)
      val customOut = XInclude.process customCfg (parseAt ("http://ex.org/m.xml",
        "<r " ^ xi ^ "><xi:include href=\"nsdoc.xml\" xpointer=\"pick(first)\"/></r>"))
      val customRoundTrip = Xml.parse (Xml.toString customOut)

      (* 9. Relativize URI with colon in directory segment *)
      val colonRes = memResolver [
        ("http://ex.org/dir/foo:bar/item.xml", xmlRes "<item/>")
      ]
      val colonOut = XInclude.process (XInclude.withResolver colonRes XInclude.default)
        (parseAt ("http://ex.org/dir/main.xml",
          "<r " ^ xi ^ "><xi:include href=\"./foo:bar/item.xml\"/></r>"))
      val colonBase =
        case #children (#root colonOut) of
          Xml.Element e :: _ =>
            Option.map #value
              (List.find (fn a => #uri (#name a) = SOME XmlName.xmlNamespace andalso #localName (#name a) = "base") (#attributes e))
        | _ => NONE

      (* 10. Deeply nested non-XInclude XML (stack safety) *)
      fun mkDeep (0, acc) = acc
        | mkDeep (k, acc) =
            mkDeep (k - 1, Xml.Element {
              name = {uri = NONE, localName = "n", prefix = NONE},
              namespaces = [],
              attributes = [],
              children = [acc]
            })
      val deepRoot =
        case mkDeep (3000, Xml.Text "ok") of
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
      val deepOut = XInclude.process XInclude.default deepDoc
    in
      raisesCode ("diamond bomb hits default maxNodes (fatal despite fallback)", "XI-LIMIT-EXCEEDED", fn () =>
        ignore (XInclude.process bombCfg bombDoc));
      raisesCode ("diamond bomb hits custom maxNodes=200", "XI-LIMIT-EXCEEDED", fn () =>
        ignore (XInclude.process (XInclude.withMaxNodes (SOME 200) bombCfg) bombDoc));
      raisesCode ("intra-document diamond bomb hits maxNodes=50", "XI-LIMIT-EXCEEDED", fn () =>
        ignore (XInclude.process (XInclude.withMaxNodes (SOME 50) XInclude.default) intraBombDoc));
      raisesCode ("repeated text inclusion hits maxExpandedBytes (fatal despite fallback)", "XI-LIMIT-EXCEEDED", fn () =>
        ignore (XInclude.process byteCfg byteDoc));
      raisesCode ("redirected baseUri loop caught", "XI-LOOP", fn () =>
        ignore (XInclude.process redirCfg (parseAt ("http://ex.org/m.xml",
          "<m " ^ xi ^ "><xi:include href=\"alias.xml\"/></m>"))));
      raisesCode ("whole-document include of active xpointer ancestor caught", "XI-LOOP", fn () =>
        ignore (XInclude.process wholeLoopCfg (parseAt ("http://ex.org/m.xml",
          "<m " ^ xi ^ "><xi:include href=\"a.xml\" xpointer=\"p1\"/></m>"))));
      raisesCode ("uppercase parse=\"XML\" rejected (fatal despite fallback)", "XI-BAD-PARSE", fn () =>
        ignore (XInclude.process strictCfg (parseAt ("http://ex.org/m.xml",
          "<m " ^ xi ^ "><xi:include href=\"ok.xml\" parse=\"XML\"><xi:fallback>no</xi:fallback></xi:include></m>"))));
      raisesCode ("shorthand parse=\"xml; charset=utf-8\" rejected", "XI-BAD-PARSE", fn () =>
        ignore (XInclude.process strictCfg (parseAt ("http://ex.org/m.xml",
          "<m " ^ xi ^ "><xi:include href=\"ok.xml\" parse=\"xml; charset=utf-8\"/></m>"))));
      raisesCode ("shorthand parse=\"text; charset=utf-8\" rejected", "XI-BAD-PARSE", fn () =>
        ignore (XInclude.process strictCfg (parseAt ("http://ex.org/m.xml",
          "<m " ^ xi ^ "><xi:include href=\"ok.txt\" parse=\"text; charset=utf-8\"/></m>"))));
      raisesCode ("XML 1.0 control char 0x01 in text is fatal despite fallback", "XI-INVALID-XML-CHAR", fn () =>
        ignore (XInclude.process ctrlCfg (parseAt ("http://ex.org/m.xml",
          "<m " ^ xi ^ "><xi:include href=\"c1.txt\" parse=\"text\"><xi:fallback>no</xi:fallback></xi:include></m>"))));
      raisesCode ("XML 1.0 control char 0x1F in text is fatal", "XI-INVALID-XML-CHAR", fn () =>
        ignore (XInclude.process ctrlCfg (parseAt ("http://ex.org/m.xml",
          "<m " ^ xi ^ "><xi:include href=\"c1f.txt\" parse=\"text\"/></m>"))));
      check ("custom XPointer scheme preserves ancestor xmlns, xml:base, xml:lang on round-trip",
        case #children (#root customRoundTrip) of
          [Xml.Element e] =>
            #uri (#name e) = SOME "urn:p"
            andalso Option.map #value (List.find (fn a => #localName (#name a) = "lang") (#attributes e)) = SOME "de"
            andalso Option.map #value (List.find (fn a => #localName (#name a) = "base") (#attributes e)) = SOME "sub/"
        | _ => false);
      check ("relativizeUri prefixes ./ when directory segment contains colon",
        colonBase = SOME "./foo:bar/item.xml");
      check ("3000-level deep XML processes cleanly without stack overflow",
        #localName (#name (#root deepOut)) = "n")
    end

  val tests =
    Test.describe "xinclude"
      [Test.it "basic-xml-and-media-types" testBasicXmlAndMediaTypes,
       Test.it "text-inclusion-and-encodings" testTextInclusionAndEncodings,
       Test.it "strict-utf8-rejection" testStrictUtf8Rejection,
       Test.it "xinclude-11-features" testXInclude11Features,
       Test.it "fallback-and-static-errors" testFallbackAndStaticErrors,
       Test.it "loops-and-depth" testLoopsAndDepth,
       Test.it "base-lang-and-namespace-fixup" testBaseLangAndNamespaceFixup,
       Test.it "xpointer-framework" testXPointerFramework,
       Test.it "differential-xmllint" testDifferentialXmllint,
       Test.it "self-contained-w3c-catalog" testSelfContainedW3cCatalog,
       Test.it "security-and-audit-regressions" testSecurityAndAuditRegressions]
end

structure XIncludeSuiteMain = Main (struct val name = "xinclude" val tests = XIncludeSuite.tests end)
val () = XIncludeSuiteMain.main ()
