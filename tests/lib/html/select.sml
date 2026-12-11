(* libraries: test/unit html css uri *)
(* Unit tests for HtmlSelect: CSS Selector Level 3 & Level 4 matching over HtmlCursor,
   HTML §4.16.3 case-insensitivity, SVG/MathML sensitivity, quirks mode,
   pseudo-classes, inert <template> exclusion, combinators, and error propagation. *)

structure HtmlSelectTests =
struct
  val check = Expect.that

  fun tagOf c =
    case HtmlCursor.currentElement c of
      SOME e => #tag e
    | NONE => "#non-elem"

  fun idOf c =
    case HtmlCursor.currentElement c of
      SOME e => Html.getAttr (e, "id")
    | NONE => NONE

  fun idsOf cs =
    List.mapPartial idOf cs

  (* 1. Tag selectors: HTML case-insensitive, SVG/MathML case-sensitive *)
  fun testTagSelectors () =
    let
      val doc =
        HtmlBuild.page {
          lang = NONE,
          title = "Tag Selectors Test",
          head = [],
          bodyAttrs = [],
          body = [
            HtmlBuild.el "DIV" [HtmlBuild.id "d1"] [HtmlBuild.p [HtmlBuild.id "p1"] [HtmlBuild.txt "Para"]],
            HtmlBuild.svgEl "svg" [HtmlBuild.id "s1"] [
              HtmlBuild.svgEl "path" [HtmlBuild.id "path1"] [],
              HtmlBuild.svgEl "linearGradient" [HtmlBuild.id "lg1"] []
            ]
          ]
        }

      (* HTML tag case-insensitivity *)
      val () = check ("div matches DIV", idsOf (HtmlSelect.select "div" doc) = ["d1"])
      val () = check ("DIV matches DIV", idsOf (HtmlSelect.select "DIV" doc) = ["d1"])
      val () = check ("DiV matches DIV", idsOf (HtmlSelect.select "DiV" doc) = ["d1"])
      val () = check ("p matches p", idsOf (HtmlSelect.select "p" doc) = ["p1"])
      val () = check ("P matches p", idsOf (HtmlSelect.select "P" doc) = ["p1"])

      (* SVG tag case-sensitivity *)
      val () = check ("svg tag matches", idsOf (HtmlSelect.select "svg" doc) = ["s1"])
      val () = check ("path matches svg path", idsOf (HtmlSelect.select "path" doc) = ["path1"])
      val () = check ("PATH does not match svg path", idsOf (HtmlSelect.select "PATH" doc) = [])
      val () = check ("linearGradient matches exact case", idsOf (HtmlSelect.select "linearGradient" doc) = ["lg1"])
      val () = check ("lineargradient rejects wrong case", idsOf (HtmlSelect.select "lineargradient" doc) = [])

      (* Universal selector *)
      val allCs = HtmlSelect.select "*" doc
      val () = check ("universal selector matches all elements", List.length allCs >= 6)
    in
      ()
    end

  (* 2. ID and Class selectors, including quirks mode *)
  fun testIdAndClassSelectors () =
    let
      val stdSrc = "<!DOCTYPE html><html><body><div id=\"myId\" class=\"foo BAR baz\"><span id=\"s1\" class=\"foo\">Text</span></div></body></html>"
      val stdDoc = Html.parse stdSrc

      (* Standard mode: case-sensitive *)
      val () = check ("std #myId matches", idsOf (HtmlSelect.select "#myId" stdDoc) = ["myId"])
      val () = check ("std #MYID rejects wrong case", idsOf (HtmlSelect.select "#MYID" stdDoc) = [])
      val () = check ("std .foo matches", idsOf (HtmlSelect.select ".foo" stdDoc) = ["myId", "s1"])
      val () = check ("std .BAR matches", idsOf (HtmlSelect.select ".BAR" stdDoc) = ["myId"])
      val () = check ("std .bar rejects wrong case", idsOf (HtmlSelect.select ".bar" stdDoc) = [])

      (* Quirks mode document: ASCII case-insensitive *)
      val quirksSrc = "<!DOCTYPE quirks><html><body><div id=\"myId\" class=\"foo BAR baz\"><span id=\"s1\" class=\"foo\">Text</span></div></body></html>"
      val quirksDoc = Html.parse quirksSrc
      val () = check ("doc is quirks mode", #quirks quirksDoc = Html.Quirks)

      val () = check ("quirks #myId matches", idsOf (HtmlSelect.select "#myId" quirksDoc) = ["myId"])
      val () = check ("quirks #MYID matches case-insensitively", idsOf (HtmlSelect.select "#MYID" quirksDoc) = ["myId"])
      val () = check ("quirks #myid matches case-insensitively", idsOf (HtmlSelect.select "#myid" quirksDoc) = ["myId"])
      val () = check ("quirks .bar matches BAR", idsOf (HtmlSelect.select ".bar" quirksDoc) = ["myId"])
      val () = check ("quirks .BAR matches BAR", idsOf (HtmlSelect.select ".BAR" quirksDoc) = ["myId"])
      val () = check ("quirks .FOO matches foo", idsOf (HtmlSelect.select ".FOO" quirksDoc) = ["myId", "s1"])

      (* Explicit quirks mode override via match_env *)
      val envQuirks = {
        namespaces = [],
        targetId = NONE,
        activeStates = [],
        quirks = SOME Html.Quirks
      }
      val envStd = {
        namespaces = [],
        targetId = NONE,
        activeStates = [],
        quirks = SOME Html.NoQuirks
      }
      val selsBar = CssSelect.parse ".bar"
      val () = check ("env override to Quirks matches .bar on stdDoc",
                      idsOf (HtmlSelect.queryAll envQuirks (selsBar, stdDoc)) = ["myId"])
      val () = check ("env override to NoQuirks rejects .bar on quirksDoc",
                      idsOf (HtmlSelect.queryAll envStd (selsBar, quirksDoc)) = [])
    in
      ()
    end

  (* 3. Attribute selectors: case sensitivity and HTML §4.16.3 *)
  fun testAttributeSelectors () =
    let
      val src = "<!DOCTYPE html><html><body>" ^
                "<input id=\"i1\" type=\"TEXT\" dir=\"RTL\" rel=\"NEXT\"/>" ^
                "<form id=\"f1\" method=\"POST\" action=\"/submit\">" ^
                "  <input id=\"i2\" type=\"checkbox\" checked/>" ^
                "</form>" ^
                "<div id=\"d1\" data-state=\"ACTIVE\" title=\"Greetings\">Hello</div>" ^
                "<a id=\"a1\" href=\"https://example.com/page.png\" hreflang=\"EN\">Link</a>" ^
                "<svg id=\"s1\"><rect id=\"r1\" fill=\"RED\"/></svg>" ^
                "</body></html>"
      val doc = Html.parse src

      (* HTML attribute name case-insensitivity *)
      val () = check ("[TYPE] matches type", idsOf (HtmlSelect.select "[TYPE]" doc) = ["i1", "i2"])
      val () = check ("[DiR] matches dir", idsOf (HtmlSelect.select "[DiR]" doc) = ["i1"])

      (* HTML §4.16.3 attribute value case-insensitivity: type, dir, rel, method, hreflang *)
      val () = check ("[type=\"text\"] matches type=TEXT", idsOf (HtmlSelect.select "[type=\"text\"]" doc) = ["i1"])
      val () = check ("[type=\"TEXT\"] matches type=TEXT", idsOf (HtmlSelect.select "[type=\"TEXT\"]" doc) = ["i1"])
      val () = check ("[type=\"CHECKBOX\"] matches type=checkbox", idsOf (HtmlSelect.select "[type=\"CHECKBOX\"]" doc) = ["i2"])
      val () = check ("[dir=\"rtl\"] matches dir=RTL", idsOf (HtmlSelect.select "[dir=\"rtl\"]" doc) = ["i1"])
      val () = check ("[rel=\"next\"] matches rel=NEXT", idsOf (HtmlSelect.select "[rel=\"next\"]" doc) = ["i1"])
      val () = check ("[method=\"post\"] matches method=POST", idsOf (HtmlSelect.select "[method=\"post\"]" doc) = ["f1"])
      val () = check ("[hreflang=\"en\"] matches hreflang=EN", idsOf (HtmlSelect.select "[hreflang=\"en\"]" doc) = ["a1"])

      (* Non-4.16.3 attributes: case-sensitive by default *)
      val () = check ("[data-state=\"ACTIVE\"] matches exact", idsOf (HtmlSelect.select "[data-state=\"ACTIVE\"]" doc) = ["d1"])
      val () = check ("[data-state=\"active\"] rejects mismatch", idsOf (HtmlSelect.select "[data-state=\"active\"]" doc) = [])
      val () = check ("[title=\"Greetings\"] matches exact", idsOf (HtmlSelect.select "[title=\"Greetings\"]" doc) = ["d1"])
      val () = check ("[title=\"greetings\"] rejects mismatch", idsOf (HtmlSelect.select "[title=\"greetings\"]" doc) = [])

      (* Explicit 'i' flag forces case-insensitivity *)
      val () = check ("[data-state=\"active\" i] matches", idsOf (HtmlSelect.select "[data-state=\"active\" i]" doc) = ["d1"])
      val () = check ("[title=\"greetings\" i] matches", idsOf (HtmlSelect.select "[title=\"greetings\" i]" doc) = ["d1"])

      (* Attribute operators: prefix, suffix, substring *)
      val () = check ("[href^=\"https\"] matches", idsOf (HtmlSelect.select "[href^=\"https\"]" doc) = ["a1"])
      val () = check ("[href$=\".png\"] matches", idsOf (HtmlSelect.select "[href$=\".png\"]" doc) = ["a1"])
      val () = check ("[href*=\"example\"] matches", idsOf (HtmlSelect.select "[href*=\"example\"]" doc) = ["a1"])

      (* SVG attributes: always case-sensitive without 'i' *)
      val () = check ("svg [fill=\"RED\"] matches", idsOf (HtmlSelect.select "[fill=\"RED\"]" doc) = ["r1"])
      val () = check ("svg [fill=\"red\"] rejects", idsOf (HtmlSelect.select "[fill=\"red\"]" doc) = [])
      val () = check ("svg [fill=\"red\" i] matches", idsOf (HtmlSelect.select "[fill=\"red\" i]" doc) = ["r1"])
    in
      ()
    end

  (* 4. Pseudo-classes: structural, form, state, logical *)
  fun testPseudoClasses () =
    let
      val src = "<!DOCTYPE html><html lang=\"en\"><body>" ^
                "<div id=\"container\">" ^
                "  <p id=\"p1\">First</p>" ^
                "  <p id=\"p2\">Second</p>" ^
                "  <p id=\"p3\">Third</p>" ^
                "  <span id=\"s1\">Only span</span>" ^
                "  <div id=\"empty1\"><!-- comment only --></div>" ^
                "  <div id=\"nonempty\">Text</div>" ^
                "</div>" ^
                "<form id=\"f1\">" ^
                "  <input id=\"textIn\" type=\"text\"/>" ^
                "  <input id=\"disIn\" type=\"text\" disabled/>" ^
                "  <input id=\"chkIn\" type=\"checkbox\" checked/>" ^
                "  <fieldset id=\"fs1\" disabled>" ^
                "    <input id=\"fsIn\" type=\"text\"/>" ^
                "  </fieldset>" ^
                "  <select id=\"sel1\">" ^
                "    <option id=\"opt1\" value=\"1\">One</option>" ^
                "    <option id=\"opt2\" value=\"2\" selected>Two</option>" ^
                "  </select>" ^
                "</form>" ^
                "<a id=\"link1\" href=\"#target1\">Target Link</a>" ^
                "<div id=\"target1\">Target Element</div>" ^
                "<div id=\"frDiv\" lang=\"fr-CA\"><p id=\"pFr\">Bonjour</p></div>" ^
                "</body></html>"
      val doc = Html.parse src

      (* :root *)
      val () = check (":root matches html", idsOf (HtmlSelect.select ":root" doc) = [])
      val rootCur = valOf (HtmlCursor.fromDocument doc)
      val () = check (":root matches root cursor", HtmlSelect.matches HtmlSelect.defaultMatchEnv (CssSelect.parse ":root", rootCur))

      (* :empty *)
      val () = check (":empty matches empty div ignoring comments", idsOf (HtmlSelect.select "div:empty" doc) = ["empty1"])

      (* :first-child, :last-child, :only-child *)
      val () = check (":first-child under container", idsOf (HtmlSelect.select "#container > :first-child" doc) = ["p1"])
      val () = check (":last-child under container", idsOf (HtmlSelect.select "#container > :last-child" doc) = ["nonempty"])
      val () = check (":only-of-type for span", idsOf (HtmlSelect.select "#container > span:only-of-type" doc) = ["s1"])

      (* :nth-child and :nth-of-type *)
      val () = check (":nth-child(2)", idsOf (HtmlSelect.select "#container > :nth-child(2)" doc) = ["p2"])
      val () = check (":nth-of-type(3)", idsOf (HtmlSelect.select "#container > p:nth-of-type(3)" doc) = ["p3"])

      (* Form pseudo-classes: :disabled, :enabled, :checked *)
      val () = check (":disabled finds direct and inherited", idsOf (HtmlSelect.select ":disabled" doc) = ["disIn", "fs1", "fsIn"])
      val () = check (":checked finds checkbox and selected option", idsOf (HtmlSelect.select ":checked" doc) = ["chkIn", "opt2"])

      (* Link pseudo-classes: :link, :visited *)
      val () = check (":link matches unvisited a[href]", idsOf (HtmlSelect.select ":link" doc) = ["link1"])
      val envVisited = {
        namespaces = [],
        targetId = NONE,
        activeStates = ["visited"],
        quirks = NONE
      }
      val () = check (":visited matches when visited active",
                      idsOf (HtmlSelect.queryAll envVisited (CssSelect.parse ":visited", doc)) = ["link1"])
      val () = check (":link rejects when visited active",
                      idsOf (HtmlSelect.queryAll envVisited (CssSelect.parse ":link", doc)) = [])

      (* :target *)
      val envTarget = {
        namespaces = [],
        targetId = SOME "target1",
        activeStates = [],
        quirks = NONE
      }
      val () = check (":target matches targetId",
                      idsOf (HtmlSelect.queryAll envTarget (CssSelect.parse ":target", doc)) = ["target1"])

      (* :lang *)
      val () = check (":lang(en) matches container p", idsOf (HtmlSelect.select "#container > p:lang(en)" doc) = ["p1", "p2", "p3"])
      val () = check (":lang(fr) matches pFr", idsOf (HtmlSelect.select "p:lang(fr)" doc) = ["pFr"])

      (* Logical: :is, :where, :not, :has *)
      val () = check (":is(p, span)", idsOf (HtmlSelect.select "#container > :is(p, span)" doc) = ["p1", "p2", "p3", "s1"])
      val () = check (":where(p, span)", idsOf (HtmlSelect.select "#container > :where(p, span)" doc) = ["p1", "p2", "p3", "s1"])
      val () = check (":not(p)", idsOf (HtmlSelect.select "#container > :not(p)" doc) = ["s1", "empty1", "nonempty"])
      val () = check (":has(> span)", idsOf (HtmlSelect.select "div:has(> span)" doc) = ["container"])
    in
      ()
    end

  (* 5. Inert <template> exclusion and explicit entry *)
  fun testInertTemplateExclusion () =
    let
      val src = "<!DOCTYPE html><html><body><div id=\"outside\"><p id=\"pOut\">Out</p></div><template id=\"tpl\"><div id=\"tplRoot\"><p id=\"pIn\">In</p><span id=\"sIn\">Span</span></div></template></body></html>"
      val doc = Html.parse src

      (* p inside template must NOT be returned by document-level select *)
      val () = check ("select p finds only outside", idsOf (HtmlSelect.select "p" doc) = ["pOut"])
      val () = check ("select #pIn returns nothing", idsOf (HtmlSelect.select "#pIn" doc) = [])

      (* Find template cursor and enter template content *)
      val tplCur = valOf (HtmlSelect.selectFirst "template" doc)
      val () = check ("tpl found", idOf tplCur = SOME "tpl")

      val insideCurOpt = HtmlCursor.enterTemplate tplCur
      val () = check ("enterTemplate succeeds", Option.isSome insideCurOpt)
      val insideCur = valOf insideCurOpt
      val () = check ("insideCur is tplRoot", idOf insideCur = SOME "tplRoot")

      (* Query inside template using queryFrom / selectCursor *)
      val insideMatches = HtmlSelect.selectCursor "p" insideCur
      val () = check ("queryFrom inside template finds pIn", idsOf insideMatches = ["pIn"])

      val spanMatches = HtmlSelect.selectCursor "span" insideCur
      val () = check ("queryFrom inside template finds sIn", idsOf spanMatches = ["sIn"])
    in
      ()
    end

  (* 6. Combinators: descendant, child, next sibling, subsequent sibling *)
  fun testCombinators () =
    let
      val src = "<!DOCTYPE html><html><body>" ^
                "<div id=\"grandparent\">" ^
                "  <div id=\"parent\">" ^
                "    <h1 id=\"h1\">Title</h1>" ^
                "    <p id=\"p1\">First para</p>" ^
                "    <p id=\"p2\">Second para</p>" ^
                "    <div id=\"child\"><p id=\"p3\">Nested para</p></div>" ^
                "  </div>" ^
                "</div>" ^
                "</body></html>"
      val doc = Html.parse src

      (* Descendant (space) *)
      val () = check ("#grandparent p finds all three paras",
                      idsOf (HtmlSelect.select "#grandparent p" doc) = ["p1", "p2", "p3"])

      (* Child (>) *)
      val () = check ("#parent > p finds direct child paras only",
                      idsOf (HtmlSelect.select "#parent > p" doc) = ["p1", "p2"])

      (* Next sibling (+) *)
      val () = check ("h1 + p finds immediately following p",
                      idsOf (HtmlSelect.select "h1 + p" doc) = ["p1"])
      val () = check ("h1 + div rejects non-immediate sibling",
                      idsOf (HtmlSelect.select "h1 + div" doc) = [])

      (* Subsequent sibling (~) *)
      val () = check ("h1 ~ p finds all following sibling paras",
                      idsOf (HtmlSelect.select "h1 ~ p" doc) = ["p1", "p2"])
      val () = check ("h1 ~ div finds following sibling div",
                      idsOf (HtmlSelect.select "h1 ~ div" doc) = ["child"])
    in
      ()
    end

  (* 7. Convenience functions and error propagation *)
  fun testConvenienceAndErrors () =
    let
      val src = "<!DOCTYPE html><html><body><div id=\"d1\" class=\"box red\"><p id=\"p1\" class=\"red\">One</p></div><div id=\"d2\" class=\"box blue\"><p id=\"p2\">Two</p></div></body></html>"
      val doc = Html.parse src

      (* selectFirst *)
      val firstBox = HtmlSelect.selectFirst ".box" doc
      val () = check ("selectFirst returns first match",
                      Option.isSome firstBox andalso idOf (valOf firstBox) = SOME "d1")
      val () = check ("selectFirst returns NONE on no match",
                      not (Option.isSome (HtmlSelect.selectFirst ".nonexistent" doc)))

      (* selectFirstCursor *)
      val d1Cur = valOf firstBox
      val firstP = HtmlSelect.selectFirstCursor "p" d1Cur
      val () = check ("selectFirstCursor returns p1",
                      Option.isSome firstP andalso idOf (valOf firstP) = SOME "p1")

      (* filter *)
      val allBoxes = HtmlSelect.select ".box" doc
      val redBoxes = HtmlSelect.filter ".red" allBoxes
      val () = check ("filter keeps matching cursors", idsOf redBoxes = ["d1"])

      (* Error propagation: empty selector *)
      val emptyRaised =
        (HtmlSelect.select "" doc; false)
        handle CssSelect.SelectorError _ => true
             | _ => false
      val () = check ("select empty string raises SelectorError", emptyRaised)

      (* Error propagation: invalid syntax *)
      val syntaxRaised =
        (HtmlSelect.select "div >>> span" doc; false)
        handle CssSelect.SelectorError _ => true
             | _ => false
      val () = check ("select invalid syntax raises SelectorError", syntaxRaised)

      val unclosedRaised =
        (HtmlSelect.selectFirst "[attr=" doc; false)
        handle CssSelect.SelectorError _ => true
             | _ => false
      val () = check ("selectFirst unclosed attr raises SelectorError", unclosedRaised)

      val filterSyntaxRaised =
        (HtmlSelect.filter "::invalid-pseudo(" allBoxes; false)
        handle CssSelect.SelectorError _ => true
             | _ => false
      val () = check ("filter invalid syntax raises SelectorError", filterSyntaxRaised)
    in
      ()
    end

  val tests =
    Test.describe "html/select"
      [Test.it "tag-selectors" testTagSelectors,
       Test.it "id-and-class-selectors" testIdAndClassSelectors,
       Test.it "attribute-selectors" testAttributeSelectors,
       Test.it "pseudo-classes" testPseudoClasses,
       Test.it "inert-template-exclusion" testInertTemplateExclusion,
       Test.it "combinators" testCombinators,
       Test.it "convenience-and-errors" testConvenienceAndErrors]
end

structure HtmlSelectTestsMain = Main (struct val name = "html/select" val tests = HtmlSelectTests.tests end)
val () = HtmlSelectTestsMain.main ()
