(* libraries: test/unit html css uri *)
(* Unit tests for HtmlCursor: Huet zipper navigation, XPath axes,
   inert <template> isolation/entry, contextual lang/dir/baseUri resolution,
   functional edits, and round-trip identity. *)

structure HtmlCursorTests =
struct
  val check = Expect.that

  fun elemTag c =
    case HtmlCursor.currentElement c of
      SOME e => #tag e
    | NONE => "#non-elem"

  fun elemId c =
    case HtmlCursor.currentElement c of
      SOME e => Html.getAttr (e, "id")
    | NONE => NONE

  fun testNavigationAndAxes () =
    let
      val src = "<!DOCTYPE html><html><head><title>Test</title></head><body><div id=\"d1\"><p id=\"p1\">One</p><p id=\"p2\">Two</p></div><div id=\"d2\"><span id=\"s1\">Three</span></div></body></html>"
      val doc = Html.parse src
      val r = valOf (HtmlCursor.fromDocument doc)
      val () = check ("root tag is html", elemTag r = "html")
      val () = check ("root parent is NONE", not (Option.isSome (HtmlCursor.parent r)))

      val bodyC = valOf (HtmlCursor.lastChild r)
      val () = check ("body element", elemTag bodyC = "body")

      val divs = HtmlCursor.childElements bodyC
      val () = check ("body child elements count", List.length divs = 2)
      val d1 = List.nth (divs, 0)
      val d2 = List.nth (divs, 1)
      val () = check ("d1 id", elemId d1 = SOME "d1")
      val () = check ("d2 id", elemId d2 = SOME "d2")

      val p1 = valOf (HtmlCursor.firstChild d1)
      val () = check ("p1 id", elemId p1 = SOME "p1")

      val p2 = valOf (HtmlCursor.nextSibling p1)
      val () = check ("p2 id", elemId p2 = SOME "p2")
      val () = check ("p2 prev is p1", elemId (valOf (HtmlCursor.prevSibling p2)) = SOME "p1")
      val () = check ("p2 next is NONE", not (Option.isSome (HtmlCursor.nextSibling p2)))

      val () = check ("ancestors of p1",
                 List.map elemTag (HtmlCursor.ancestors p1) = ["div", "body", "html"])
      val () = check ("ancestorsOrSelf of p1",
                 List.map elemTag (HtmlCursor.ancestorsOrSelf p1) = ["p", "div", "body", "html"])
      val () = check ("precedingSiblings of p2",
                 List.map (fn c => valOf (elemId c)) (HtmlCursor.precedingSiblings p2) = ["p1"])
      val () = check ("followingSiblings of p1",
                 List.map (fn c => valOf (elemId c)) (HtmlCursor.followingSiblings p1) = ["p2"])

      val p2Ancestors = HtmlCursor.ancestorsOrSelf p2
      val () = check ("root from leaf", elemTag (HtmlCursor.root p2) = "html")
    in
      ()
    end

  fun testPrecedingAndFollowingAxes () =
    let
      val src = "<!DOCTYPE html><html><head><title>Test</title></head><body><div id=\"d1\"><p id=\"p1\">One</p><p id=\"p2\">Two</p></div><div id=\"d2\"><span id=\"s1\">Three</span></div></body></html>"
      val doc = Html.parse src
      val p1 = valOf (HtmlCursor.findById (doc, "p1"))
      val p2 = valOf (HtmlCursor.findById (doc, "p2"))
      val d1 = valOf (HtmlCursor.findById (doc, "d1"))
      val d2 = valOf (HtmlCursor.findById (doc, "d2"))

      fun elemTags cs = List.map elemTag cs
      fun elemIds cs = List.mapPartial elemId cs

      (* following of p1: p#p2, div#d2, span#s1 *)
      val fP1 = HtmlCursor.following p1
      val () = check ("following p1 element ids",
                 elemIds fP1 = ["p2", "d2", "s1"])
      val () = check ("following p1 does not include p1 itself",
                 not (List.exists (fn c => elemId c = SOME "p1") fP1))
      val () = check ("following p1 does not include ancestors",
                 not (List.exists (fn c => elemTag c = "div" andalso elemId c = SOME "d1") fP1) andalso
                 not (List.exists (fn c => elemTag c = "body") fP1) andalso
                 not (List.exists (fn c => elemTag c = "html") fP1))

      (* following of d1: div#d2, span#s1 *)
      val fD1 = HtmlCursor.following d1
      val () = check ("following d1 element ids",
                 elemIds fD1 = ["d2", "s1"])

      (* preceding of p2: head, title, p#p1 *)
      val pP2 = HtmlCursor.preceding p2
      val () = check ("preceding p2 element ids",
                 elemIds pP2 = ["p1"])
      val () = check ("preceding p2 element tags",
                 elemTags (List.filter (fn c => Option.isSome (HtmlCursor.currentElement c)) pP2) = ["head", "title", "p"])
      val () = check ("preceding p2 does not include ancestors",
                 not (List.exists (fn c => elemTag c = "div" andalso elemId c = SOME "d1") pP2) andalso
                 not (List.exists (fn c => elemTag c = "body") pP2) andalso
                 not (List.exists (fn c => elemTag c = "html") pP2))

      (* preceding of d2: head, title, div#d1, p#p1, p#p2 *)
      val pD2 = HtmlCursor.preceding d2
      val () = check ("preceding d2 element ids",
                 elemIds pD2 = ["d1", "p1", "p2"])

      (* following of last element (s1) has no following elements *)
      val s1 = valOf (HtmlCursor.findById (doc, "s1"))
      val () = check ("following of last leaf element has no following elements",
                 elemIds (HtmlCursor.following s1) = [])
    in
      ()
    end

  fun testInertTemplateHandling () =
    let
      val src = "<!DOCTYPE html><html><body><template id=\"tmpl\"><p id=\"secret\">Inside</p></template><div id=\"outside\"><p id=\"normal\">Outside</p></div></body></html>"
      val doc = Html.parse src

      (* findById must strictly exclude inert <template> content *)
      val () = check ("findById excludes inert template content",
                 not (Option.isSome (HtmlCursor.findById (doc, "secret"))))
      val () = check ("findById finds normal element",
                 Option.isSome (HtmlCursor.findById (doc, "normal")))
      val () = check ("findById finds template element",
                 Option.isSome (HtmlCursor.findById (doc, "tmpl")))

      val tmplC = valOf (HtmlCursor.findById (doc, "tmpl"))
      val () = check ("not inside template before enter", not (HtmlCursor.isInsideTemplate tmplC))
      val () = check ("template children is empty", not (Option.isSome (HtmlCursor.firstChild tmplC)))

      (* Enter template *)
      val insideC = valOf (HtmlCursor.enterTemplate tmplC)
      val () = check ("inside template after enter", HtmlCursor.isInsideTemplate insideC)
      val () = check ("inside node tag is p", elemTag insideC = "p")
      val () = check ("inside node id is secret", elemId insideC = SOME "secret")

      (* Leaving template via parent returns to template element *)
      val parentC = valOf (HtmlCursor.parent insideC)
      val () = check ("parent is template element", elemId parentC = SOME "tmpl")
      val () = check ("not inside template after exiting", not (HtmlCursor.isInsideTemplate parentC))
    in
      ()
    end

  fun testContextualResolution () =
    let
      val src = "<!DOCTYPE html><html lang=\"en\" dir=\"ltr\"><head><base href=\"https://example.com/docs/api/\"></head><body><div id=\"d1\" dir=\"rtl\"><span id=\"s1\" lang=\"fr\">Bonjour</span><span id=\"s2\">Hello</span><span id=\"s3\" lang=\"\">Reset</span></div></body></html>"
      val doc = Html.parse src

      val s1 = valOf (HtmlCursor.findById (doc, "s1"))
      val s2 = valOf (HtmlCursor.findById (doc, "s2"))
      val s3 = valOf (HtmlCursor.findById (doc, "s3"))

      val () = check ("lang on s1 is fr", HtmlCursor.lang s1 = SOME "fr")
      val () = check ("lang on s2 inherited en", HtmlCursor.lang s2 = SOME "en")
      val () = check ("lang on s3 reset to NONE", HtmlCursor.lang s3 = NONE)

      val () = check ("dir on s1 inherited rtl", HtmlCursor.dir s1 = SOME "rtl")
      val () = check ("dir on s2 inherited rtl", HtmlCursor.dir s2 = SOME "rtl")

      val bodyC = valOf (HtmlCursor.parent (valOf (HtmlCursor.parent s1)))
      val () = check ("dir on body inherited ltr", HtmlCursor.dir bodyC = SOME "ltr")

      (* baseUri and resolveHref *)
      val baseU = valOf (HtmlCursor.baseUri s1)
      val () = check ("baseUri matches <base href>", Uri.toString baseU = "https://example.com/docs/api/")

      val resolved1 = valOf (HtmlCursor.resolveHref (s1, "methods.html"))
      val () = check ("resolveHref relative", Uri.toString resolved1 = "https://example.com/docs/api/methods.html")

      val resolved2 = valOf (HtmlCursor.resolveHref (s1, "/root.html"))
      val () = check ("resolveHref absolute path", Uri.toString resolved2 = "https://example.com/root.html")

      val resolved3 = valOf (HtmlCursor.resolveHref (s1, "https://other.org/x"))
      val () = check ("resolveHref absolute URI", Uri.toString resolved3 = "https://other.org/x")
    in
      ()
    end

  fun testFunctionalEdits () =
    let
      val src = "<!DOCTYPE html><html><body><div id=\"main\"><p id=\"p1\">First</p><p id=\"p2\">Second</p></div></body></html>"
      val doc = Html.parse src
      val p1 = valOf (HtmlCursor.findById (doc, "p1"))

      (* replace *)
      val p1New = HtmlBuild.h2 [HtmlBuild.id "h2"] [HtmlBuild.txt "Replaced"]
      val cRep = HtmlCursor.replace p1New p1
      val () = check ("replace changed tag", elemTag cRep = "h2")
      val () = check ("replace changed id", elemId cRep = SOME "h2")

      (* insertBefore *)
      val pBefore = HtmlBuild.p [HtmlBuild.id "p0"] [HtmlBuild.txt "Before"]
      val cBefore = valOf (HtmlCursor.insertBefore pBefore p1)
      val parentDiv = valOf (HtmlCursor.parent cBefore)
      val chs = HtmlCursor.childElements parentDiv
      val () = check ("insertBefore count", List.length chs = 3)
      val () = check ("insertBefore first id", elemId (List.nth (chs, 0)) = SOME "p0")

      (* insertAfter *)
      val pAfter = HtmlBuild.p [HtmlBuild.id "p1b"] [HtmlBuild.txt "After"]
      val cAfter = valOf (HtmlCursor.insertAfter pAfter p1)
      val parentDiv2 = valOf (HtmlCursor.parent cAfter)
      val chs2 = HtmlCursor.childElements parentDiv2
      val () = check ("insertAfter count", List.length chs2 = 3)
      val () = check ("insertAfter middle id", elemId (List.nth (chs2, 1)) = SOME "p1b")

      (* appendChild & prependChild *)
      val mainDiv = valOf (HtmlCursor.findById (doc, "main"))
      val cApp = valOf (HtmlCursor.appendChild (HtmlBuild.p [HtmlBuild.id "p3"] [HtmlBuild.txt "Third"]) mainDiv)
      val appChs = HtmlCursor.childElements cApp
      val () = check ("appendChild count", List.length appChs = 3)
      val () = check ("appendChild last id", elemId (List.last appChs) = SOME "p3")

      val cPrep = valOf (HtmlCursor.prependChild (HtmlBuild.p [HtmlBuild.id "p-pre"] [HtmlBuild.txt "Zero"]) mainDiv)
      val prepChs = HtmlCursor.childElements cPrep
      val () = check ("prependChild count", List.length prepChs = 3)
      val () = check ("prependChild first id", elemId (List.hd prepChs) = SOME "p-pre")

      (* remove / delete *)
      val cRem = valOf (HtmlCursor.remove p1)
      val () = check ("remove focused next sibling p2", elemId cRem = SOME "p2")
      val divAfterRem = valOf (HtmlCursor.parent cRem)
      val () = check ("div child count after remove", List.length (HtmlCursor.childElements divAfterRem) = 1)

      (* setAttr & removeAttr *)
      val p2 = valOf (HtmlCursor.findById (doc, "p2"))
      val cAttr = valOf (HtmlCursor.setAttr (HtmlBuild.cls "highlight") p2)
      val elAttr = valOf (HtmlCursor.currentElement cAttr)
      val () = check ("setAttr class added", Html.getAttr (elAttr, "class") = SOME "highlight")

      val cAttr2 = valOf (HtmlCursor.setAttr (HtmlBuild.cls "dimmed") cAttr)
      val elAttr2 = valOf (HtmlCursor.currentElement cAttr2)
      val () = check ("setAttr class replaced", Html.getAttr (elAttr2, "class") = SOME "dimmed")

      val cAttrRem = valOf (HtmlCursor.removeAttr "class" cAttr2)
      val elAttrRem = valOf (HtmlCursor.currentElement cAttrRem)
      val () = check ("removeAttr class removed", not (Html.hasAttr (elAttrRem, "class")))
    in
      ()
    end

  fun testRoundTripIdentity () =
    let
      val src = "<!DOCTYPE html><!-- comment 1 --><html><head><title>Identity</title></head><body><p>Hello world</p></body></html><!-- comment 2 -->"
      val doc = Html.parse src
      val curOpt = HtmlCursor.fromDocument doc
      val () = check ("fromDocument succeeds", Option.isSome curOpt)
      val cur = valOf curOpt
      val docOpt = HtmlCursor.toDocument cur
      val () = check ("toDocument succeeds", Option.isSome docOpt)
      val doc' = valOf docOpt
      val () = check ("round-trip identity document equality", doc = doc')
    in
      ()
    end

  fun testHtmlDocAndCascade () =
    let
      val src =
        "<!DOCTYPE html>\n" ^
        "<html><head><style>:root { --brand: #123456; } body { color: var(--brand); } p.note { font-weight: bold; }</style></head>\n" ^
        "<body>\n" ^
        "  <div id=\"header\" class=\"bar\">Keep me untouched byte-for-byte</div>\n" ^
        "  <p id=\"msg\" class=\"note\">Old text</p>\n" ^
        "</body></html>\n"
      val d0 = HtmlDoc.parse src
      val pMsg = valOf (HtmlDoc.findById (d0, "msg"))
      val d1 = HtmlDoc.setAttr (d0, pMsg, "data-x", "1")
      val d2 = HtmlDoc.setText (d1, pMsg, "New text")
      val d3 = HtmlDoc.removeAttr (d2, pMsg, "class")
      val out = HtmlDoc.toString d3
      val stats = HtmlDoc.diffStats d3

      val () = check ("HtmlDoc CST edit preserves untouched header verbatim",
                      String.isSubstring "<div id=\"header\" class=\"bar\">Keep me untouched byte-for-byte</div>" out)
      val () = check ("HtmlDoc CST edit updates attr and text cleanly",
                      String.isSubstring "data-x=\"1\"" out
                      andalso String.isSubstring ">New text</p>" out
                      andalso not (String.isSubstring "class=\"note\"" (HtmlDoc.toString (HtmlDoc.removeAttr (d0, pMsg, "class")))))
      val () = check ("HtmlDoc diffStats counts preserved bytes and rewritten nodes",
                      #totalBytes stats > 0 andalso #preservedBytes stats > 0
                      andalso #rewrittenNodes stats >= 1 andalso #deletedNodes stats = 0)
      val () = check ("HtmlDoc toBytes matches UTF-8 output",
                      Byte.bytesToString (HtmlDoc.toBytes d3) = out)
      val () = check ("HtmlDoc findElements locates p elements",
                      length (HtmlDoc.findElements (d0, "p")) = 1)

      val parsedDoc = HtmlDoc.toDocument d0
      val msgCur = valOf (HtmlCursor.findById (parsedDoc, "msg"))
      val baseCfg = CssCascade.defaultConfig
      val sheetCfg : CssCascade.config = {
        registry = #registry baseCfg,
        media = #media baseCfg,
        matchEnv = #matchEnv baseCfg,
        userAgentSheets = [],
        authorSheets = [CssSheet.parse ":root { --brand: #123456; } body { color: var(--brand); } p.note { font-weight: bold; }"],
        importResolver = NONE,
        presAttrNames = #presAttrNames baseCfg
      }
      val st = HtmlCascade.cascadeElement sheetCfg msgCur
      val allStyles = HtmlCascade.cascadeDocument baseCfg parsedDoc
      val docMsgStyle = Vector.sub (allStyles, Vector.length allStyles - 1)
    in
      check ("HtmlCascade.cascadeElement inherits CSS custom var(--brand) color",
             CssCascade.get (st, "color") = SOME "#123456");
      check ("HtmlCascade.cascadeElement resolves p.note font-weight",
             CssCascade.get (st, "font-weight") = SOME "bold");
      check ("HtmlCascade.cascadeDocument reads embedded <style> for all elements",
             Vector.length allStyles >= 6
             andalso CssCascade.get (docMsgStyle, "color") = SOME "#123456"
             andalso CssCascade.get (docMsgStyle, "font-weight") = SOME "bold")
    end

  fun testCursorAndDocAuditFixes () =
    let
      (* HtmlCursor.dir ignores invalid dir values and inherits parent dir *)
      val dirDoc = Html.parse "<html dir=\"rtl\"><body><div dir=\"bogus\"><span id=\"s\">hi</span></div></body></html>"
      val spanCur = valOf (HtmlCursor.findById (dirDoc, "s"))
      val () = check ("HtmlCursor.dir ignores invalid dir='bogus' and inherits 'rtl'",
                      HtmlCursor.dir spanCur = SOME "rtl")

      (* HtmlCursor.findById returns NONE for empty id *)
      val emptyIdDoc = Html.parse "<html><body><div id=\"\">empty</div></body></html>"
      val () = check ("HtmlCursor.findById rejects empty id string",
                      not (Option.isSome (HtmlCursor.findById (emptyIdDoc, ""))))

      (* HtmlDoc decodeAttrValue handles huge numeric ref & surrogate without Overflow *)
      val refDoc = HtmlDoc.parse "<html><body><p id=\"&#9999999999999999999999999;\">a</p><p id=\"&#xD800;\">b</p></body></html>"
      val () = check ("HtmlDoc huge numeric char ref maps to U+FFFD without Overflow",
                      Option.isSome (HtmlDoc.findById (refDoc, "\239\191\189")))

      (* HtmlDoc abrupt comment <!--> does not swallow subsequent elements *)
      val abruptDoc = HtmlDoc.parse "<html><body><!--><p id=\"after\">ok</p></body></html>"
      val () = check ("HtmlDoc scans abrupt <!--> comment without swallowing <p>",
                      Option.isSome (HtmlDoc.findById (abruptDoc, "after")))

      (* HtmlDoc setText escapes RCDATA (<title>) and rejects raw-text breakout (<script>) *)
      val rcDoc = HtmlDoc.parse "<html><head><title id=\"t\">old</title><script id=\"sc\">var a=1;</script></head><body></body></html>"
      val tPath = valOf (HtmlDoc.findById (rcDoc, "t"))
      val rcDoc1 = HtmlDoc.setText (rcDoc, tPath, "<b>&</b>")
      val () = check ("HtmlDoc setText escapes RCDATA <title> content",
                      String.isSubstring "<title id=\"t\">&lt;b&gt;&amp;&lt;/b&gt;</title>" (HtmlDoc.toString rcDoc1))
      val scPath = valOf (HtmlDoc.findById (rcDoc, "sc"))
      val rawRejected =
        (ignore (HtmlDoc.setText (rcDoc, scPath, "</script><img src=x>")); false)
        handle HtmlPos.HtmlError e => #code e = "combinator-breakout"
      val () = check ("HtmlDoc setText rejects </script breakout in <script>", rawRejected)

      (* HtmlDoc setText / appendChild on self-closing element clears /> *)
      val selfDoc = HtmlDoc.parse "<html><body><div id=\"box\"/></body></html>"
      val boxPath = valOf (HtmlDoc.findById (selfDoc, "box"))
      val selfText = HtmlDoc.toString (HtmlDoc.setText (selfDoc, boxPath, "hi"))
      val () = check ("HtmlDoc setText on <div/> strips self-closing slash",
                      String.isSubstring "<div id=\"box\">hi</div>" selfText
                      andalso not (String.isSubstring "/>hi" selfText))
      val selfApp = HtmlDoc.toString (HtmlDoc.appendChild (selfDoc, boxPath, HtmlBuild.span [] [HtmlBuild.txt "x"]))
      val () = check ("HtmlDoc appendChild on <div/> strips self-closing slash",
                      String.isSubstring "<div id=\"box\"><span>x</span></div>" selfApp)

      (* HtmlDoc setAttr rejects invalid attribute name with whitespace or = *)
      val badAttrRejected =
        (ignore (HtmlDoc.setAttr (selfDoc, boxPath, "a=b", "1")); false)
        handle HtmlPos.HtmlError e => #code e = "invalid-attr-name"
      val () = check ("HtmlDoc setAttr rejects attribute name containing =", badAttrRejected)
    in
      ()
    end

  val tests =
    Test.describe "html/cursor"
      [Test.it "navigation-and-axes" testNavigationAndAxes,
       Test.it "preceding-and-following-axes" testPrecedingAndFollowingAxes,
       Test.it "inert-template-handling" testInertTemplateHandling,
       Test.it "contextual-resolution" testContextualResolution,
       Test.it "functional-edits" testFunctionalEdits,
       Test.it "round-trip-identity" testRoundTripIdentity,
       Test.it "htmldoc-and-cascade" testHtmlDocAndCascade,
       Test.it "cursor-and-doc-audit-fixes" testCursorAndDocAuditFixes]
end

structure HtmlCursorTestsMain = Main (struct val name = "html/cursor" val tests = HtmlCursorTests.tests end)
val () = HtmlCursorTestsMain.main ()
