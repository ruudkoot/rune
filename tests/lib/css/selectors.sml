(* libraries: test/unit unicode uri pretty color xml *)
(* M5 tests for CssSelect: Selectors Level 3 and Level 4 parsing, namespaces,
   attribute operators and case flags, An+B, :is/:where/:not/:has/:lang,
   combinators, Level 4 specificity, and XmlCursor matching. *)
structure CssSelectTests =
struct
  val check = Expect.that

  fun idsOf cursors =
    List.map (fn c =>
      case XmlCursor.currentElement c of
        NONE => "?"
      | SOME e =>
          (case List.find (fn a => #localName (#name a) = "id") (#attributes e) of
             SOME a => #value a
           | NONE => #localName (#name e))) cursors

  fun queryIds (env, selStr, doc) =
    idsOf (XmlCssSelect.queryAll env (CssSelect.parse selStr, doc))

  fun raisesSelectorError s =
    (ignore (CssSelect.parse s); false)
    handle CssSelect.SelectorError _ => true

  fun testParsingErrorsAndSpecificity () =
    let
      fun spec s = CssSelect.specificityOf (CssSelect.parse s)
    in
      check ("reject empty selector", raisesSelectorError "");
      check ("reject trailing comma", raisesSelectorError "rect,");
      check ("reject leading comma", raisesSelectorError ",rect");
      check ("reject trailing combinator", raisesSelectorError "g >");
      check ("reject leading combinator", raisesSelectorError "> rect");
      check ("reject non-id hash #123", raisesSelectorError "#123");
      check ("reject empty :not()", raisesSelectorError ":not()");
      check ("reject invalid An+B", raisesSelectorError ":nth-child(2n foo)");
      check ("reject invalid attr case flag", raisesSelectorError "[a=\"b\" x]");
      check ("reject nested :has() per Selectors Level 4", raisesSelectorError "div:has(:has(span))");
      check ("reject pseudo-element inside :not()", raisesSelectorError "div:not(span::before)");
      check ("reject non-subject pseudo-element", raisesSelectorError "div::before > span");
      check ("reject subclass after pseudo-element", raisesSelectorError "div::before.foo");
      check ("forgiving :is() drops pseudo-element branch",
             CssSelect.toString (CssSelect.parse ":is(div::before, rect)") = ":is(rect)");
      check ("attr case flag s round-trips distinctly from default",
             CssSelect.toString (CssSelect.parse "[a=\"b\"]") = "[a=\"b\"]"
             andalso CssSelect.toString (CssSelect.parse "[a=\"b\" s]") = "[a=\"b\" s]"
             andalso CssSelect.toString (CssSelect.parse "[a=\"b\" i]") = "[a=\"b\" i]");
      check ("deeply nested :is() exceeds depth cap cleanly",
             let
               val opens = String.concat (List.tabulate (150, fn _ => ":is("))
               val closes = String.concat (List.tabulate (150, fn _ => ")"))
             in
               raisesSelectorError (opens ^ "rect" ^ closes)
             end);

      (* Level 4 specificity *)
      check ("universal (0,0,0)", spec "*" = [{a = 0, b = 0, c = 0}]);
      check ("type (0,0,1)", spec "rect" = [{a = 0, b = 0, c = 1}]);
      check ("class+attr (0,2,0)", spec ".a[b]" = [{a = 0, b = 2, c = 0}]);
      check ("id+class+type+pseudo-el (1,1,2)",
             spec "g#main.hi::before" = [{a = 1, b = 1, c = 2}]);
      check (":where(#id) contributes zero specificity",
             spec ":where(#id.cls)" = [{a = 0, b = 0, c = 0}]);
      check (":is() takes max specificity of list",
             spec ":is(rect, #a.b, .c)" = [{a = 1, b = 1, c = 0}]);
      check (":not() takes max specificity of list",
             spec "rect:not(#a, .b.c)" = [{a = 1, b = 0, c = 1}]);
      check (":has() takes max specificity of relative list",
             spec "g:has(> rect, + #x.y)" = [{a = 1, b = 1, c = 1}]);
      check (":nth-child(2n of #a) adds (0,1,0) + max(of)",
             spec ":nth-child(2n of #a, .b)" = [{a = 1, b = 1, c = 0}]);
      check ("forgiving :is drops bad branch",
             spec ":is(rect, #123, .ok)" = [{a = 0, b = 1, c = 0}]);
      check ("compareSpecificity lexicographic order",
             CssSelect.compareSpecificity ({a = 1, b = 0, c = 0}, {a = 0, b = 99, c = 99}) = GREATER
             andalso CssSelect.compareSpecificity ({a = 0, b = 2, c = 0}, {a = 0, b = 1, c = 9}) = GREATER
             andalso CssSelect.compareSpecificity ({a = 0, b = 1, c = 2}, {a = 0, b = 1, c = 2}) = EQUAL)
    end

  fun testCombinatorsAndAttributes () =
    let
      val doc = Xml.parse
        ("<svg id=\"root\">"
         ^ "<!-- comment -->"
         ^ "  <g id=\"g1\" class=\"layer primary\" data-tags=\"alpha beta gamma\" lang-code=\"en-US\">"
         ^ "    <rect id=\"r1\" fill=\"#FF0088\" data-role=\"Bar-Top\"/>"
         ^ "    <!-- between siblings -->"
         ^ "    <circle id=\"c1\" fill=\"#00ff00\"/>"
         ^ "    <path id=\"p1\" class=\"primary\" d=\"M0 0\"/>"
         ^ "    <text id=\"t1\"></text>"
         ^ "  </g>"
         ^ "  <g id=\"g2\"><rect id=\"r2\" fill=\"blue\"/></g>"
         ^ "</svg>")
      val env = CssSelect.defaultMatchEnv
    in
      check ("descendant combinator",
             queryIds (env, "svg rect", doc) = ["r1", "r2"]);
      check ("child combinator",
             queryIds (env, "#g1 > rect", doc) = ["r1"]);
      check ("next-sibling combinator skips comments and whitespace text",
             queryIds (env, "rect + circle", doc) = ["c1"]);
      check ("subsequent-sibling combinator",
             queryIds (env, "rect ~ path", doc) = ["p1"]);
      check ("class selector",
             queryIds (env, ".primary", doc) = ["g1", "p1"]);
      check ("attr exists",
             queryIds (env, "[d]", doc) = ["p1"]);
      check ("attr exact case-sensitive and case-insensitive",
             queryIds (env, "[fill=\"#ff0088\"]", doc) = []
             andalso queryIds (env, "[fill=\"#ff0088\" i]", doc) = ["r1"]
             andalso queryIds (env, "[fill=\"#FF0088\" s]", doc) = ["r1"]);
      check ("attr ~= includes whitespace-separated word",
             queryIds (env, "[data-tags~=\"beta\"]", doc) = ["g1"]
             andalso queryIds (env, "[data-tags~=\"alp\"]", doc) = []);
      check ("attr |= dash-match",
             queryIds (env, "[lang-code|=\"en\"]", doc) = ["g1"]
             andalso queryIds (env, "[lang-code|=\"en-US\"]", doc) = ["g1"]
             andalso queryIds (env, "[lang-code|=\"e\"]", doc) = []);
      check ("attr ^= prefix, $= suffix, *= substr",
             queryIds (env, "[data-role^=\"bar\" i]", doc) = ["r1"]
             andalso queryIds (env, "[data-role$=\"Top\"]", doc) = ["r1"]
             andalso queryIds (env, "[data-role*=\"r-T\"]", doc) = ["r1"]);
      check ("queryFirst returns first preorder match",
             case XmlCssSelect.queryFirst env (CssSelect.parse "rect", doc) of
               SOME c => idsOf [c] = ["r1"]
             | NONE => false)
    end

  fun testStructuralAndNth () =
    let
      val doc = Xml.parse
        ("<g id=\"root\">"
         ^ "<rect id=\"i1\" class=\"a\"/>"
         ^ "<circle id=\"i2\" class=\"b\"/>"
         ^ "<rect id=\"i3\" class=\"a\"/>"
         ^ "<rect id=\"i4\" class=\"b\"/>"
         ^ "<circle id=\"i5\" class=\"a\">hello</circle>"
         ^ "<path id=\"i6\" class=\"a\"><!-- only comment --></path>"
         ^ "</g>")
      val env = CssSelect.defaultMatchEnv
    in
      check (":root", queryIds (env, ":root", doc) = ["root"]);
      check (":empty ignores comments, rejects text",
             queryIds (env, "#i5:empty, #i6:empty", doc) = ["i6"]);
      check (":first-child and :last-child",
             queryIds (env, "g > :first-child", doc) = ["i1"]
             andalso queryIds (env, "g > :last-child", doc) = ["i6"]);
      check (":only-child",
             queryIds (env, ":only-child", Xml.parse "<a><b id=\"only\"/></a>") = ["a", "only"]);
      check (":nth-child(odd) and :nth-child(even)",
             queryIds (env, "g > :nth-child(odd)", doc) = ["i1", "i3", "i5"]
             andalso queryIds (env, "g > :nth-child(even)", doc) = ["i2", "i4", "i6"]);
      check (":nth-child(-n+3)",
             queryIds (env, "g > :nth-child(-n+3)", doc) = ["i1", "i2", "i3"]);
      check (":nth-child(3n-1)",
             queryIds (env, "g > :nth-child(3n-1)", doc) = ["i2", "i5"]);
      check (":nth-child(+4)",
             queryIds (env, "g > :nth-child(+4)", doc) = ["i4"]);
      check (":nth-child(2n + 1 of .a)",
             queryIds (env, "g > :nth-child(2n + 1 of .a)", doc) = ["i1", "i5"]);
      check (":nth-last-child(1 of .a)",
             queryIds (env, "g > :nth-last-child(1 of .a)", doc) = ["i6"]);
      check (":first-of-type / :last-of-type / :only-of-type / :nth-of-type(2)",
             queryIds (env, "g > :first-of-type", doc) = ["i1", "i2", "i6"]
             andalso queryIds (env, "g > :last-of-type", doc) = ["i4", "i5", "i6"]
             andalso queryIds (env, "g > :only-of-type", doc) = ["i6"]
             andalso queryIds (env, "g > rect:nth-of-type(2)", doc) = ["i3"]
             andalso queryIds (env, "g > rect:nth-last-of-type(2)", doc) = ["i3"])
    end

  fun testLevel4FunctionalAndEnv () =
    let
      val doc = Xml.parse
        ("<svg xmlns=\"http://www.w3.org/2000/svg\" xmlns:x=\"urn:x\" id=\"s\" xml:lang=\"en-US\">"
         ^ "<g id=\"g1\"><rect id=\"r1\" class=\"hi\" x:tag=\"v\"/><circle id=\"c1\"/></g>"
         ^ "<g id=\"g2\" xml:lang=\"fr\"><path id=\"p1\"/></g>"
         ^ "<x:box id=\"xb\"/>"
         ^ "</svg>")
      val env : CssSelect.match_env = {
        namespaces = [(NONE, "http://www.w3.org/2000/svg"), (SOME "x", "urn:x")],
        targetId = SOME "c1",
        activeStates = ["hover", "focus"]
      }
    in
      check (":is() and :where()",
             queryIds (env, ":is(rect, path)", doc) = ["r1", "p1"]
             andalso queryIds (env, ":where(g > circle)", doc) = ["c1"]);
      check (":not() with complex selector",
             queryIds (env, "g:not(:has(> path))", doc) = ["g1"]);
      check (":has(> rect) and :has(+ circle) and :has(path)",
             queryIds (env, "g:has(> rect)", doc) = ["g1"]
             andalso queryIds (env, "rect:has(+ circle)", doc) = ["r1"]
             andalso queryIds (env, "svg:has(path)", doc) = ["s"]);
      check (":lang() inherits xml:lang and matches subtags",
             queryIds (env, ":lang(en)", doc) = ["s", "g1", "r1", "c1", "xb"]
             andalso queryIds (env, ":lang(fr)", doc) = ["g2", "p1"]);
      check (":target matches targetId",
             queryIds (env, ":target", doc) = ["c1"]);
      check (":hover and :focus match activeStates, :active does not",
             queryIds (env, "rect:hover:focus", doc) = ["r1"]
             andalso queryIds (env, "rect:active", doc) = []);
      check ("namespace prefixes: default, x|, *|, and attribute x|tag",
             queryIds (env, "x|box", doc) = ["xb"]
             andalso queryIds (env, "*|box", doc) = ["xb"]
             andalso queryIds (env, "box", doc) = []
             andalso queryIds (env, "[x|tag=\"v\"]", doc) = ["r1"]
             andalso queryIds (env, "[tag=\"v\"]", doc) = []);
      (* Overflow regression on Int.minInt in An+B formatting and matching *)
      check ("Int.minInt in nth formats and matches without Overflow",
             let
               val minI = Option.valOf Int.minInt
               val selA = [CssSelect.Complex {
                 head = [CssSelect.PseudoClass (CssSelect.PcNthChild ({a = minI, b = 1}, NONE))],
                 tail = []
               }]
               val selB = [CssSelect.Complex {
                 head = [CssSelect.PseudoClass (CssSelect.PcNthChild ({a = 2, b = minI}, NONE))],
                 tail = []
               }]
               val sA = CssSelect.toString selA
               val sB = CssSelect.toString selB
               val hitsA = XmlCssSelect.queryAll env (selA, doc)
               val hitsB = XmlCssSelect.queryAll env (selB, doc)
             in
               String.size sA > 0 andalso String.size sB > 0
               andalso List.length hitsA >= 1
               andalso List.length hitsB >= 0
             end);
      (* Polynomial DP matcher regression: deep nested descendant + wide sibling chains *)
      check ("deep descendant and wide sibling chains avoid exponential backtracking",
             let
               fun nest 0 = "<rect id=\"leaf\"/>"
                 | nest k = "<g>" ^ nest (k - 1) ^ "</g>"
               val deepDoc = Xml.parse ("<svg>" ^ nest 24 ^ "</svg>")
               val sibs = String.concat (List.tabulate (24, fn _ => "<rect/>")) ^ "<path id=\"end\"/>"
               val wideDoc = Xml.parse ("<svg>" ^ sibs ^ "</svg>")
               val deepFail = queryIds (CssSelect.defaultMatchEnv,
                                        "section g g g g g g g g g g g g rect", deepDoc)
               val deepPass = queryIds (CssSelect.defaultMatchEnv,
                                        "svg g g g g g g g g g g g g rect", deepDoc)
               val wideFail = queryIds (CssSelect.defaultMatchEnv,
                                        "circle ~ rect ~ rect ~ rect ~ rect ~ rect ~ rect ~ rect ~ rect ~ rect ~ path", wideDoc)
               val widePass = queryIds (CssSelect.defaultMatchEnv,
                                        "rect ~ rect ~ rect ~ rect ~ rect ~ rect ~ rect ~ rect ~ rect ~ path", wideDoc)
             in
               deepFail = [] andalso deepPass = ["leaf"]
               andalso wideFail = [] andalso widePass = ["end"]
             end)
    end

  val tests =
    Test.describe "css/selectors"
      [Test.it "parsing-errors-and-specificity" testParsingErrorsAndSpecificity,
       Test.it "combinators-and-attributes" testCombinatorsAndAttributes,
       Test.it "structural-and-nth" testStructuralAndNth,
       Test.it "level4-functional-and-env" testLevel4FunctionalAndEnv]
end

structure CssSelectTestsMain =
  Main (struct val name = "css/selectors" val tests = CssSelectTests.tests end)
val () = CssSelectTestsMain.main ()
