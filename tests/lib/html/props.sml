(* libraries: test/unit test/property test/property/basis html encoding random uri *)
(* M10 property-based laws on lib/test/property (docs/plans/lib/html.md):
   1. Chunk-size invariance of HtmlStream.pushDecoder across random splits.
   2. Serializer -> parser round-trip stability.
   3. Sanitizer idempotence and safety.
   4. Zipper identity. *)

structure HtmlPropsTests =
struct
  val check = Expect.that

  fun runProp (name, testsN, prop) =
    let
      val cfg : Check.config = {
        seed = SOME 0w20261211, tests = testsN, maxSize = 20,
        maxDiscards = 200, maxShrinks = 200, exhaustiveBelow = 0, smallScope = 10
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then check (name, true)
      else Expect.fail (Check.report name res)
    end

  fun runPropWithSeed (seedVal, name, testsN, prop) =
    let
      val cfg : Check.config = {
        seed = SOME seedVal, tests = testsN, maxSize = 20,
        maxDiscards = 200, maxShrinks = 200, exhaustiveBelow = 0, smallScope = 10
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then check (name, true)
      else Expect.fail (Check.report name res)
    end

  (* ====================================================================
     Law 1: Chunk-Size Invariance of HtmlStream.pushDecoder
     ==================================================================== *)

  fun parseWhole (cfg, bv) =
    let
      val (toks0, dec') = HtmlStream.feed (HtmlStream.pushDecoder cfg, Word8VectorSlice.full bv)
      val (tail, _) = HtmlStream.finishPush dec'
    in
      List.map #1 (toks0 @ tail)
    end

  fun parseSplit (cfg, bv, sizes) =
    let
      val n = Word8Vector.length bv
      fun loop (i, dec, ss, accRev) =
        case ss of
          0 :: rest =>
            let
              val sl = if n = 0 then Word8VectorSlice.full bv
                       else Word8VectorSlice.slice (bv, i, SOME 0)
              val (toks, dec') = HtmlStream.feed (dec, sl)
            in
              loop (i, dec', rest, List.revAppend (toks, accRev))
            end
        | _ =>
            if i >= n then
              let val (tail, _) = HtmlStream.finishPush dec
              in List.map #1 (List.revAppend (accRev, tail)) end
            else
              let
                val (sz, rest) =
                  case ss of
                    [] => (7, [])
                  | s :: rest' => (Int.max (1, s), rest')
                val take = Int.min (sz, n - i)
                val sl = Word8VectorSlice.slice (bv, i, SOME take)
                val (toks, dec') = HtmlStream.feed (dec, sl)
              in
                loop (i + take, dec', rest, List.revAppend (toks, accRev))
              end
    in
      loop (0, HtmlStream.pushDecoder cfg, sizes, [])
    end

  val htmlAtoms = Vector.fromList [
    (* Basic structure *)
    "<!DOCTYPE html>", "<!doctype html>", "<html>", "</html>",
    "<head>", "</head>", "<body>", "</body>", "<title>", "</title>",
    (* Common elements *)
    "<div>", "</div>", "<p>", "</p>", "<span>", "</span>",
    "<h1>", "</h1>", "<ul>", "<li>", "</li>", "</ul>",
    "<table>", "<tbody>", "<tr>", "<td>", "</td>", "</tr>", "</tbody>", "</table>",
    "<blockquote>", "</blockquote>", "<pre>", "</pre>", "<code>", "</code>",
    (* Void elements *)
    "<br>", "<br/>", "<hr>", "<hr/>", "<img src=\"img.png\" alt=\"pic\">",
    "<input type=\"text\" value=\"hi\" disabled>", "<wbr>",
    (* Attributes with various quotings and spacing *)
    " id=\"main\"", " class='c1 c2'", " data-val=123", " hidden",
    " href=\"http://example.com/test?a=1&amp;b=2\"",
    " title=\"Hello &quot;World&quot;\"",
    "   empty = \"\"  ", " unquoted=hello ",
    (* Character references (named, decimal, hex, unclosed, broken) *)
    "&amp;", "&lt;", "&gt;", "&quot;", "&apos;", "&copy;", "&cent;", "&nbsp;",
    "&amp", "&copy", "&not",
    "&#60;", "&#62;", "&#38;", "&#128512;", "&#0;",
    "&#x3c;", "&#x3C;", "&#x26;", "&#x1F600;", "&#x0;",
    "&#", "&#x", "&#x;", "&#;", "&notanentity;",
    (* Multibyte UTF-8 sequences (2-byte, 3-byte, 4-byte) *)
    "caf\195\169", (* café *)
    "\194\163",     (* £ *)
    "\194\169",     (* © *)
    "\226\130\172", (* € *)
    "\230\151\165\230\156\172", (* 日本 *)
    "\240\159\152\128", (* 😀 *)
    "\240\159\140\141", (* 🌍 *)
    "\240\157\132\162", (* 𝄢 *)
    (* Raw/invalid UTF-8 byte sequences *)
    "\128", "\192\128", "\255", "\240\144",
    (* CR / LF variations and lone CR *)
    "\r\n", "\r", "\n", "\r\r\n", "\r\r", "\t", "   ",
    (* Comments and CDATA *)
    "<!-- comment -->", "<!--->", "<!-->", "<!-- -- -->",
    "<!-- <script>alert(1)</script> -->",
    "<![CDATA[cdata section]]>",
    (* Script and rawtext / rcdata elements *)
    "<script>var x = 1 < 2;</script>",
    "<script><!-- <script>var x = 1;</script> -->alert(1);</script>",
    "<style>body { color: red; } &amp; <b></style>",
    "<script>foo</scr", "<script>foo</script",
    (* Malformed or unclosed markup *)
    "</>", "<!>", "<?xml version=\"1.0\"?>",
    "<div", "<span class=", "<a href=\"abc",
    (* Regular text *)
    "abc", "xyz", "hello world", "12345", "test text"
  ]

  val genFromAtoms : string Gen.gen =
    Gen.map String.concat (Gen.resize 12 (Gen.list (Gen.elements htmlAtoms)))

  val genStructured : string Gen.gen =
    Gen.bind (Gen.resize 4 (Gen.list (Gen.elements htmlAtoms))) (fn headParts =>
    Gen.bind (Gen.resize 6 (Gen.list (Gen.elements htmlAtoms))) (fn bodyParts =>
      Gen.return ("<!DOCTYPE html><html><head><title>Test</title>" ^
                  String.concat headParts ^
                  "</head><body>" ^
                  String.concat bodyParts ^
                  "</body></html>")))

  val edgeStrings = Vector.fromList [
    "",
    " ",
    "<",
    "</",
    "<!--",
    "<!-->",
    "<!--->",
    "<!-- --!>",
    "<!DOCTYPE html>",
    "&",
    "&#",
    "&#x",
    "&amp;",
    "&#1234;",
    "&#x1F600;",
    "\r",
    "\r\n",
    "\n\r",
    "\r\r\n",
    "caf\195\169",
    "\240\159\152\128",
    "<script>foo</script>",
    "<script><!-- <script>var x = 1;</script> -->alert(1);</script>",
    "<style>a < b & c</style>",
    "<div class=\"foo\" id='bar' hidden data-x=123>hello</div>",
    "<a href=\"http://example.com/test?a=1&amp;b=2\">link</a>",
    "<![CDATA[foo]]>",
    "<?xml test?>",
    "</br>",
    "<div\r\nclass=\r\n\"val\">test</div>"
  ]

  val genEdge : string Gen.gen =
    Gen.map String.concat (Gen.resize 5 (Gen.list (Gen.elements edgeStrings)))

  val genRandomBytes : Word8Vector.vector Gen.gen =
    Gen.map (fn bs => Word8Vector.fromList (List.map Word8.fromInt bs))
      (Gen.resize 32 (Gen.list (Gen.intRange (0, 255))))

  val genByteStream : Word8Vector.vector Gen.gen =
    Gen.frequency [
      (4, Gen.map Byte.stringToBytes genFromAtoms),
      (2, Gen.map Byte.stringToBytes genStructured),
      (2, Gen.map Byte.stringToBytes genEdge),
      (1, genRandomBytes)
    ]

  val genChunkSize : int Gen.gen =
    Gen.frequency [
      (4, Gen.return 1),
      (3, Gen.intRange (1, 8)),
      (2, Gen.return 0),
      (2, Gen.intRange (8, 64)),
      (1, Gen.intRange (64, 512))
    ]

  val genChunkSizes : int list Gen.gen =
    Gen.resize 40 (Gen.list genChunkSize)

  fun showBytes bv =
    let
      val n = Word8Vector.length bv
      val hex = "0123456789ABCDEF"
      fun byteHex w =
        let val i = Word8.toInt w
        in String.str (String.sub (hex, i div 16)) ^ String.str (String.sub (hex, i mod 16)) end
      val take = Int.min (n, 32)
      val preview = List.tabulate (take, fn i => byteHex (Word8Vector.sub (bv, i)))
    in
      "bytes[" ^ Int.toString n ^ "]: " ^ String.concatWith " " preview ^
      (if n > take then "..." else "")
    end

  fun showSizes ss =
    let
      val take = List.take (ss, Int.min (List.length ss, 20)) handle _ => ss
    in
      "[" ^ String.concatWith "," (List.map Int.toString take) ^ "]"
    end

  val splitGen = Gen.pair (genByteStream, genChunkSizes)
  fun showSplit (bv, ss) = showBytes bv ^ " / splits " ^ showSizes ss

  val explicitEdgeCases = [
    (* Multibyte UTF-8 boundaries *)
    "caf\195\169",
    "\226\130\172",
    "\240\159\152\128",
    "Hello \240\159\140\141 World \226\130\172 100",
    (* CR / LF variations *)
    "\r\n",
    "\r",
    "\n",
    "line1\r\nline2\rline3\nline4",
    "<div\r\nclass=\r\n\"foo\">text\r\n</div>",
    (* Character references *)
    "&amp;",
    "&lt;&gt;&quot;&apos;",
    "&copy; 2026",
    "&#60;&#62;&#x1F600;",
    "&amp",
    "&notanentity;",
    "&#x",
    "&#",
    (* Tag names & attributes *)
    "<div class=\"container\" id='main' hidden data-x=123>hello</div>",
    "<a href=\"http://example.com?a=1&amp;b=2\">click</a>",
    "<img src=\"pic.png\" alt=\"image\"/>",
    "<input type=\"text\" disabled value=\"\">",
    (* Comment boundaries *)
    "<!-- comment -->",
    "<!-->",
    "<!--->",
    "<!-- -- -->",
    "<!---->",
    (* Script and rawtext *)
    "<script>var x = 1 < 2;</script>",
    "<script><!-- <script>var x = 1;</script> -->alert(1);</script>",
    "<style>body { color: red; } &amp; <b></style>",
    "<title>Page &amp; Title</title>",
    (* Malformed / partial *)
    "<div",
    "<div class=",
    "<!DOCTYPE html>",
    "<!DOCTYPE HTML PUBLIC \"-//W3C//DTD HTML 4.01//EN\">",
    "</br>",
    "</head>",
    "<![CDATA[some data]]>",
    ""
  ]

  fun lawChunkInvariance () =
    let
      val cfg = HtmlConfig.default

      (* Test explicit edge cases across 1-byte, 2-byte, 3-byte and 0-split chunks *)
      fun verifyExplicit s =
        let
          val bv = Byte.stringToBytes s
          val whole = parseWhole (cfg, bv)
          val s1 = parseSplit (cfg, bv, [1])
          val s2 = parseSplit (cfg, bv, [2])
          val s3 = parseSplit (cfg, bv, [3])
          val s0 = parseSplit (cfg, bv, [0, 1, 0, 2, 0])
        in
          whole = s1 andalso whole = s2 andalso whole = s3 andalso whole = s0
        end

      val () = check ("explicit-edge-cases-invariance", List.all verifyExplicit explicitEdgeCases)
    in
      runProp ("chunk-size-invariance", 100,
        Prop.forAllGen (splitGen, showSplit) (fn (bv, sizes) =>
          let
            val wholeToks = parseWhole (cfg, bv)
            val splitToks = parseSplit (cfg, bv, sizes)
          in
            Prop.holds (wholeToks = splitToks)
          end))
    end

  (* ====================================================================
     Law 2: Serializer -> Parser Round-Trip Stability
     ==================================================================== *)

  val textAtoms = Vector.fromList [
    "hello", "world", "test", "Rune", "HTML5", "42",
    " ", " - ", ": ",
    "&", "<", ">", "\"", "'",
    "caf\195\169", "\226\130\172", "\240\159\152\128"
  ]

  val genSafeText : string Gen.gen =
    Gen.map (fn xs =>
      let val s = String.concat xs in
        if size s = 0 then "safe" else s
      end)
      (Gen.resize 5 (Gen.list (Gen.elements textAtoms)))

  val commentAtoms = Vector.fromList [
    "comment", "notes", "todo", "hello", "world", "abc"
  ]

  val genSafeComment : string Gen.gen =
    Gen.map (fn xs =>
      let val s = String.concatWith " " xs in
        if size s = 0 then "note" else s
      end)
      (Gen.resize 3 (Gen.list (Gen.elements commentAtoms)))

  (* Processing instructions the parser accepts, so that they round-trip. *)
  val piTargets = Vector.fromList ["php", "a", "note-1", "x_y", "Target"]
  val piData = Vector.fromList ["", "data", "a b", "x?y", "echo 1;", "k=\"v\""]
  val genSafePi : Html.node Gen.gen =
    Gen.bind (Gen.elements piTargets) (fn t =>
    Gen.map (fn d => HtmlBuild.processingInstruction t d) (Gen.elements piData))

  val standardAttrs = Vector.fromList [
    ("id", false),
    ("class", false),
    ("title", false),
    ("data-val", false),
    ("role", false),
    ("disabled", true),
    ("hidden", true),
    ("required", true),
    ("checked", true)
  ]

  fun genAttrs () : Html.attribute list Gen.gen =
    Gen.bind (Gen.resize 3 (Gen.list (Gen.elements standardAttrs))) (fn picked =>
      let
        fun dedup ([], seen, acc) = List.rev acc
          | dedup ((name, isBool) :: rest, seen, acc) =
              if List.exists (fn s => s = name) seen then
                dedup (rest, seen, acc)
              else
                let
                  val attr =
                    if isBool then HtmlBuild.boolAttr name
                    else HtmlBuild.attr (name, "val_" ^ name)
                in
                  dedup (rest, name :: seen, attr :: acc)
                end
      in
        Gen.return (dedup (picked, [], []))
      end)

  fun genPhrasing (depth : int) : Html.node Gen.gen =
    if depth <= 0 then
      Gen.oneOf [
        Gen.map HtmlBuild.txt genSafeText,
        Gen.map HtmlBuild.comment genSafeComment,
        genSafePi,
        Gen.return (HtmlBuild.br []),
        Gen.return (HtmlBuild.wbr [])
      ]
    else
      Gen.frequency [
        (4, Gen.map HtmlBuild.txt genSafeText),
        (2, Gen.bind (genAttrs ()) (fn attrs =>
             Gen.bind (Gen.resize 2 (Gen.list (genPhrasing (depth - 1)))) (fn cs =>
               Gen.return (HtmlBuild.span attrs (HtmlBuild.frag cs))))),
        (2, Gen.bind (genAttrs ()) (fn attrs =>
             Gen.bind (Gen.resize 2 (Gen.list (genPhrasing (depth - 1)))) (fn cs =>
               Gen.return (HtmlBuild.em attrs (HtmlBuild.frag cs))))),
        (2, Gen.bind (genAttrs ()) (fn attrs =>
             Gen.bind (Gen.resize 2 (Gen.list (genPhrasing (depth - 1)))) (fn cs =>
               Gen.return (HtmlBuild.strong attrs (HtmlBuild.frag cs))))),
        (2, Gen.bind (genAttrs ()) (fn attrs =>
             Gen.bind (Gen.resize 2 (Gen.list (genPhrasing (depth - 1)))) (fn cs =>
               Gen.return (HtmlBuild.code attrs (HtmlBuild.frag cs))))),
        (1, Gen.bind (Gen.resize 2 (Gen.list (genPhrasing (depth - 1)))) (fn cs =>
             Gen.return (HtmlBuild.a [HtmlBuild.href "http://example.com"] (HtmlBuild.frag cs)))),
        (1, Gen.map HtmlBuild.comment genSafeComment),
        (1, genSafePi),
        (1, Gen.return (HtmlBuild.br [])),
        (1, Gen.return (HtmlBuild.wbr []))
      ]

  fun genTable (depth : int) : Html.node Gen.gen =
    Gen.bind (genAttrs ()) (fn tAttrs =>
    Gen.bind (genAttrs ()) (fn tbAttrs =>
    Gen.bind (genAttrs ()) (fn trAttrs =>
    Gen.bind (genAttrs ()) (fn tdAttrs =>
    Gen.bind genSafeText (fn cellText =>
      let
        val td = HtmlBuild.el "td" tdAttrs [HtmlBuild.txt cellText]
        val tr = HtmlBuild.el "tr" trAttrs [td]
        val tbody = HtmlBuild.el "tbody" tbAttrs [tr]
      in
        Gen.return (HtmlBuild.el "table" tAttrs [tbody])
      end)))))

  fun genList (depth : int) : Html.node Gen.gen =
    Gen.bind (genAttrs ()) (fn ulAttrs =>
    Gen.bind (genAttrs ()) (fn liAttrs =>
    Gen.bind (Gen.resize 2 (Gen.list (genPhrasing (depth - 1)))) (fn cs =>
      let
        val li = HtmlBuild.li liAttrs (HtmlBuild.frag cs)
      in
        Gen.return (HtmlBuild.ul ulAttrs [li])
      end)))

  fun genFlow (depth : int) : Html.node Gen.gen =
    if depth <= 0 then
      Gen.oneOf [
        Gen.map HtmlBuild.txt genSafeText,
        Gen.bind (genAttrs ()) (fn attrs =>
          Gen.bind genSafeText (fn t =>
            Gen.return (HtmlBuild.p attrs [HtmlBuild.txt t]))),
        Gen.return (HtmlBuild.hr []),
        Gen.return (HtmlBuild.img [HtmlBuild.src "pic.png", HtmlBuild.alt "pic"]),
        Gen.return (HtmlBuild.br [])
      ]
    else
      Gen.frequency [
        (4, Gen.bind (genAttrs ()) (fn attrs =>
             Gen.bind (Gen.resize 3 (Gen.list (genPhrasing (depth - 1)))) (fn cs =>
               Gen.return (HtmlBuild.p attrs (HtmlBuild.frag cs))))),
        (3, Gen.bind (genAttrs ()) (fn attrs =>
             Gen.bind (Gen.resize 3 (Gen.list (genFlow (depth - 1)))) (fn cs =>
               Gen.return (HtmlBuild.el "div" attrs (HtmlBuild.frag cs))))),
        (2, Gen.bind (genAttrs ()) (fn attrs =>
             Gen.bind genSafeText (fn t =>
               Gen.return (HtmlBuild.h1 attrs [HtmlBuild.txt t])))),
        (2, Gen.bind (genAttrs ()) (fn attrs =>
             Gen.bind genSafeText (fn t =>
               Gen.return (HtmlBuild.h2 attrs [HtmlBuild.txt t])))),
        (2, genList depth),
        (2, genTable depth),
        (1, Gen.bind (genAttrs ()) (fn attrs =>
             Gen.bind genSafeText (fn t =>
               Gen.return (HtmlBuild.pre attrs [HtmlBuild.txt t])))),
        (1, Gen.bind (genAttrs ()) (fn attrs =>
             Gen.bind (Gen.resize 2 (Gen.list (genPhrasing (depth - 1)))) (fn cs =>
               Gen.return (HtmlBuild.blockquote attrs (HtmlBuild.frag cs))))),
        (1, Gen.return (HtmlBuild.hr [])),
        (1, Gen.return (HtmlBuild.img [HtmlBuild.src "pic.png", HtmlBuild.alt "pic"])),
        (1, Gen.return (HtmlBuild.voidEl "input" [HtmlBuild.attr ("type", "text"), HtmlBuild.disabled])),
        (1, Gen.bind (Gen.resize 2 (Gen.list (genPhrasing (depth - 1)))) (fn cs =>
             Gen.return (HtmlBuild.template [] (HtmlBuild.frag cs)))),
        (1, Gen.map HtmlBuild.comment genSafeComment),
        (1, genSafePi)
      ]

  val genTitleText : string Gen.gen =
    Gen.bind (Gen.elements (Vector.fromList ["Page", "Home", "Index", "Test", "Rune Doc", "Article"])) (fn base =>
      Gen.return (base ^ " Title"))

  val genHeadExtra : Html.node Gen.gen =
    Gen.oneOf [
      Gen.return (HtmlBuild.meta [HtmlBuild.charset "utf-8"]),
      Gen.return (HtmlBuild.meta [HtmlBuild.attr ("name", "viewport"), HtmlBuild.attr ("content", "width=device-width")]),
      Gen.return (HtmlBuild.link [HtmlBuild.rel "stylesheet", HtmlBuild.href "style.css"]),
      Gen.return (HtmlBuild.style [] "body { color: black; }")
    ]

  val genValidDoc : Html.document Gen.gen =
    Gen.bind genTitleText (fn titleStr =>
    Gen.bind (Gen.resize 2 (Gen.list genHeadExtra)) (fn headExtras =>
    Gen.bind (genAttrs ()) (fn bAttrs =>
    Gen.bind (Gen.resize 3 (Gen.list (genFlow 2))) (fn bodyChildren =>
      let
        val doc0 = HtmlBuild.page {
          lang = SOME "en",
          title = titleStr,
          head = headExtras,
          bodyAttrs = bAttrs,
          body = HtmlBuild.frag bodyChildren
        }
        val canonicalDoc = Html.parse (Html.write Html.defaultWriteConfig doc0)
      in
        Gen.return canonicalDoc
      end))))

  fun docArb () : Html.document Arb.arb =
    {gen = genValidDoc,
     show = Html.toString,
     co = fn d => Co.string (Html.toString d),
     eq = SOME (op =)}

  fun lawRoundTrip () =
    runProp ("serializer-parser-roundtrip", 80,
      Prop.forAll (docArb ()) (fn doc =>
        let
          val serialized = Html.write Html.defaultWriteConfig doc
          val reparsed = Html.parse serialized
        in
          Prop.holds (reparsed = doc)
        end))

  (* ====================================================================
     Law 3: Sanitizer Idempotence & Safety
     ==================================================================== *)

  val xssSnippets = Vector.fromList [
    (* Script tags *)
    "<script>alert(1)</script>",
    "<script src=\"http://evil.com/xss.js\"></script>",
    "<sCrIpT>alert('xss')</ScRiPt>",
    "<SCRIPT>alert(1)</SCRIPT>",
    "<script 123>alert(1)</script>",
    "<<SCRIPT>alert(1);//<</SCRIPT>",
    "<script/xss src=\"evil.js\"></script>",
    "<script\n>alert(1)</script>",
    "<script\t>alert(1)</script>",
    "<script>/*comment*/alert(1)</script>",
    "<script><!--<script>alert(1)</script>--></script>",
    (* Event handlers *)
    "<img src=x onerror=alert(1)>",
    "<img src=\"pic.png\" ONERROR=\"alert(1)\">",
    "<img src=\"x\" onload=\"bad()\" onerror=\"bad()\">",
    "<div onclick=\"alert(1)\">click me</div>",
    "<p onmouseover=\"steal()\">hover</p>",
    "<b onfocus=\"run()\">bold</b>",
    "<body onload=\"alert(1)\">",
    "<svg onload=\"alert(1)\"><circle r=5/></svg>",
    "<input onchange=\"alert(1)\" oninput=\"alert(2)\">",
    "<a href=\"#\" onclick=\"alert(1)\">link</a>",
    "<button onkeydown=\"bad()\">btn</button>",
    (* URL schemes *)
    "<a href=\"javascript:alert(1)\">js link</a>",
    "<a href=\"JAVASCRIPT:alert(1)\">js link</a>",
    "<a href=\"java\000script:alert(1)\">null js</a>",
    "<a href=\"java\tscript:alert(1)\">tab js</a>",
    "<a href=\"java\nscript:alert(1)\">newline js</a>",
    "<a href=\"java\r\nscript:alert(1)\">cr newline js</a>",
    "<a href=\" &#14; javascript:alert(1)\">space js</a>",
    "<a href=\"vbscript:msgbox(1)\">vbs link</a>",
    "<a href=\"data:text/html,<script>alert(1)</script>\">data link</a>",
    "<a href=\"data:text/html;base64,PHNjcmlwdD5hbGVydCgxKTwvc2NyaXB0Pg==\">data b64</a>",
    "<a href=\"file:///etc/passwd\">file link</a>",
    "<img src=\"javascript:alert(1)\">",
    "<iframe src=\"javascript:alert(1)\"></iframe>",
    (* Dangerous elements *)
    "<style>body { background: url('javascript:alert(1)'); }</style>",
    "<style>@import 'evil.css';</style>",
    "<object data=\"evil.swf\"></object>",
    "<embed src=\"evil.swf\">",
    "<applet code=\"evil.class\"></applet>",
    "<base href=\"http://evil.com/\">",
    "<meta http-equiv=\"refresh\" content=\"0;url=javascript:alert(1)\">",
    "<link rel=\"stylesheet\" href=\"javascript:alert(1)\">",
    "<template><script>alert(1)</script></template>",
    "<noscript><p>secret</p><script>alert(1)</script></noscript>",
    (* Malformed and breakout markup *)
    "<img \"\"\"><script>alert(\"XSS\")</script>\">",
    "<a href=\"https://example.com\" title=\"\"><script>alert(1)</script>\">safe</a>",
    "<!--<script>alert(1)</script>-->",
    "<!-- --!><img src=x onerror=alert(1)>",
    "</script><script>alert(1)</script>",
    "<div class=\"foo\"><p>Safe paragraph</p></div>",
    "<a href=\"https://safe.example.com/test?a=1&b=2\">safe link</a>",
    "<img src=\"https://example.com/pic.png\" alt=\"pic\" width=\"100\" height=\"50\">",
    "<b>bold</b> <i>italic</i> <code>int x = 1;</code>"
  ]

  val genAdversarialSnippet : string Gen.gen =
    Gen.elements xssSnippets

  val genRandomPunct : string Gen.gen =
    Gen.map String.concat (Gen.resize 10 (Gen.list (Gen.elements (Vector.fromList [
      "<", ">", "/", "=", "\"", "'", " ", ";", "&", "!", "-", "?", "x", "a", "1"
    ]))))

  val genAdversarialHtml : string Gen.gen =
    Gen.frequency [
      (4, Gen.map String.concat (Gen.resize 4 (Gen.list genAdversarialSnippet))),
      (2, Gen.bind genAdversarialSnippet (fn snippet =>
            Gen.return ("<div class=\"wrapper\"><p>Text: " ^ snippet ^ "</p></div>"))),
      (2, Gen.bind genAdversarialSnippet (fn s1 =>
          Gen.bind genAdversarialSnippet (fn s2 =>
            Gen.return ("<ul><li>" ^ s1 ^ "</li><li>" ^ s2 ^ "</li></ul>")))),
      (1, genRandomPunct),
      (1, Gen.map String.concat (Gen.resize 6 (Gen.list (Gen.elements htmlAtoms))))
    ]

  val genPolicy : HtmlSanitize.policy Gen.gen =
    Gen.frequency [
      (4, Gen.return HtmlSanitize.defaultPolicy),
      (3, Gen.return HtmlSanitize.strictPolicy),
      (2, Gen.return HtmlSanitize.emptyPolicy),
      (2, Gen.return (HtmlSanitize.allowDataAttrs true HtmlSanitize.defaultPolicy)),
      (2, Gen.return (HtmlSanitize.allowComments true HtmlSanitize.defaultPolicy)),
      (2, Gen.return (HtmlSanitize.withRelForLinks NONE HtmlSanitize.defaultPolicy)),
      (1, Gen.return (HtmlSanitize.withRelForLinks (SOME "nofollow") HtmlSanitize.defaultPolicy)),
      (1, Gen.return (HtmlSanitize.allowAriaAttrs false HtmlSanitize.defaultPolicy)),
      (1, Gen.return (HtmlSanitize.removeElements ["a", "img"] HtmlSanitize.defaultPolicy)),
      (1, Gen.return (HtmlSanitize.allowElements ["custom-elem"] HtmlSanitize.emptyPolicy))
    ]

  fun checkSafeNode (Html.Text _) = true
    | checkSafeNode (Html.Comment _) = true
    | checkSafeNode (Html.ProcessingInstruction _) = false
    | checkSafeNode (Html.Element el) =
        let
          val tagLower = String.map Char.toLower (#tag el)
          val noScript = (tagLower <> "script")
          val noOnHandler = not (List.exists (fn a =>
            String.isPrefix "on" (String.map Char.toLower (#localName a))) (#attributes el))
          val childrenSafe = List.all checkSafeNode (#children el)
          val templateSafe =
            case #templateContent el of
                NONE => true
              | SOME tc => List.all checkSafeNode tc
        in
          noScript andalso noOnHandler andalso childrenSafe andalso templateSafe
        end

  fun checkFragmentSafety (nodes : Html.node list) : bool =
    List.all checkSafeNode nodes

  val sanitizeArb = Gen.pair (genPolicy, genAdversarialHtml)
  fun showSanitize (_, s) =
    let val take = Int.min (size s, 40) in
      "\"" ^ String.substring (s, 0, take) ^ (if size s > take then "..." else "") ^ "\""
    end

  fun lawSanitizerIdempotenceAndSafety () =
    let
      (* Permanent regression test for Gate 2 nested body / html in body bug *)
      val regInput = "<ul><li><body onload=\"alert(1)\"></li><li><p onmouseover=\"steal()\">hover</p></li></ul>"
      val regClean1 = HtmlSanitize.sanitizeHtml HtmlSanitize.strictPolicy regInput
      val regClean2 = HtmlSanitize.sanitizeHtml HtmlSanitize.strictPolicy regClean1
      val () = check ("regression-nested-body-strict-idempotence", regClean1 = regClean2)
      val () = check ("regression-nested-body-safety", checkFragmentSafety (Html.parseFragment HtmlConfig.default {contextNs = Html.HtmlNs, contextTag = "body"} regClean1))

      val regDefault1 = HtmlSanitize.sanitizeHtml HtmlSanitize.defaultPolicy regInput
      val regDefault2 = HtmlSanitize.sanitizeHtml HtmlSanitize.defaultPolicy regDefault1
      val () = check ("regression-nested-body-default-idempotence", regDefault1 = regDefault2)

      val prop =
        Prop.forAllGen (sanitizeArb, showSanitize) (fn (policy, rawHtml) =>
          let
            val clean1 = HtmlSanitize.sanitizeHtml policy rawHtml
            val clean2 = HtmlSanitize.sanitizeHtml policy clean1
            val idempotent = (clean1 = clean2)
            val parsedNodes = Html.parseFragment HtmlConfig.default {contextNs = Html.HtmlNs, contextTag = "body"} clean1
            val safe = checkFragmentSafety parsedNodes
          in
            Prop.holds (idempotent andalso safe)
          end)
    in
      runProp ("sanitizer-idempotence-and-safety", 100, prop);
      runPropWithSeed (0w1, "sanitizer-idempotence-and-safety-seed-1", 100, prop)
    end

  (* ====================================================================
     Law 4: Zipper Identity
     ==================================================================== *)

  datatype cursor_move =
      MoveFirstChild
    | MoveLastChild
    | MoveNextSibling
    | MovePrevSibling
    | MoveParent
    | MoveRoot
    | MoveEnterTemplate

  fun applyMove (move : cursor_move, c : HtmlCursor.cursor) : HtmlCursor.cursor =
    case move of
        MoveFirstChild => (case HtmlCursor.firstChild c of SOME c' => c' | NONE => c)
      | MoveLastChild => (case HtmlCursor.lastChild c of SOME c' => c' | NONE => c)
      | MoveNextSibling => (case HtmlCursor.nextSibling c of SOME c' => c' | NONE => c)
      | MovePrevSibling => (case HtmlCursor.prevSibling c of SOME c' => c' | NONE => c)
      | MoveParent => (case HtmlCursor.parent c of SOME c' => c' | NONE => c)
      | MoveRoot => HtmlCursor.root c
      | MoveEnterTemplate => (case HtmlCursor.enterTemplate c of SOME c' => c' | NONE => c)

  fun walkCursor (c : HtmlCursor.cursor, moves : cursor_move list) : HtmlCursor.cursor =
    List.foldl applyMove c moves

  val genCursorMove : cursor_move Gen.gen =
    Gen.elements (Vector.fromList [
      MoveFirstChild,
      MoveLastChild,
      MoveNextSibling,
      MovePrevSibling,
      MoveParent,
      MoveRoot,
      MoveEnterTemplate
    ])

  val genCursorWalk : cursor_move list Gen.gen =
    Gen.resize 25 (Gen.list genCursorMove)

  val genDocWithComments : Html.document Gen.gen =
    Gen.bind genValidDoc (fn doc =>
    Gen.bind (Gen.resize 2 (Gen.list genSafeComment)) (fn prologs =>
    Gen.bind (Gen.resize 2 (Gen.list genSafeComment)) (fn epilogs =>
      let
        val rootEl =
          case List.find (fn Html.DocElement _ => true | _ => false) (#nodes doc) of
              SOME (Html.DocElement el) => el
            | _ => raise Fail "no root element in doc"
        val dt = HtmlBuild.html5Doctype
      in
        Gen.return (HtmlBuild.docWith {
          doctype = SOME dt,
          quirks = #quirks doc,
          baseUri = #baseUri doc,
          prologComments = prologs,
          epilogComments = epilogs
        } rootEl)
      end)))

  val genStandaloneElem : Html.element Gen.gen =
    Gen.bind (genAttrs ()) (fn attrs =>
    Gen.bind (Gen.resize 3 (Gen.list (genFlow 2))) (fn cs =>
      Gen.return (HtmlBuild.elem "div" attrs (HtmlBuild.frag cs))))

  fun lawZipperIdentity () =
    let
      val docWalkArb = Gen.pair (genDocWithComments, genCursorWalk)
      fun showDocWalk (doc, _) = Html.toString doc

      val elemWalkArb = Gen.pair (genStandaloneElem, genCursorWalk)
      fun showElemWalk (el, _) = Html.writeElement Html.defaultWriteConfig el
    in
      runProp ("zipper-identity-document", 80,
        Prop.forAllGen (docWalkArb, showDocWalk) (fn (doc, moves) =>
          case HtmlCursor.fromDocument doc of
              NONE => Prop.holds false
            | SOME cur0 =>
                let
                  val curNav = walkCursor (cur0, moves)
                in
                  case HtmlCursor.toDocument curNav of
                      NONE => Prop.holds false
                    | SOME doc' => Prop.holds (doc' = doc)
                end));
      runProp ("zipper-identity-element", 80,
        Prop.forAllGen (elemWalkArb, showElemWalk) (fn (elem, moves) =>
          let
            val cur0 = HtmlCursor.fromElement elem
            val curNav = walkCursor (cur0, moves)
            val elem' = HtmlCursor.toElement curNav
          in
            Prop.holds (elem' = elem)
          end))
    end

  val tests =
    Test.describe "html/props"
      [Test.it "law-chunk-size-invariance" lawChunkInvariance,
       Test.it "law-serializer-parser-roundtrip" lawRoundTrip,
       Test.it "law-sanitizer-idempotence-and-safety" lawSanitizerIdempotenceAndSafety,
       Test.it "law-zipper-identity" lawZipperIdentity]
end

structure HtmlPropsTestsMain = Main (struct val name = "html/props" val tests = HtmlPropsTests.tests end)
val () = HtmlPropsTestsMain.main ()
