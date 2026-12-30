(* libraries: test/unit dot *)
(* Unit tests for DotLex, DotParse, DotAst, and DotPrint. *)
structure DotParseTests =
struct
  val check = Expect.that

  fun raisesLexOrParse (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle DotError.DotError {code = DotError.LexError, ...} => true
         | DotError.DotError {code = DotError.ParseError, ...} => true
         | _ => false

  fun testLexAndComments () =
    let
      val src =
        "# preprocessor line comment\n"
        ^ "// C++ line comment\n"
        ^ "/* block\n   comment */\n"
        ^ "StRiCt DiGrApH G {\n"
        ^ "  \"a\" + /* split */ \"b\" -> c [label=\"hello\\nworld\\lleft\\\\slash\\\"q\\N\"];\n"
        ^ "  n1 [weight=-.5, pos=\"12.,0\"];\n"
        ^ "  n2 [label=<<B>hi</B>>];\n"
        ^ "}\n"
      val toks = DotLex.lex src
      val g = DotParse.parse src
    in
      check ("lex non-empty tokens ending with Eof",
             length toks > 10 andalso #kind (List.last toks) = DotLex.Eof);
      check ("strict digraph parsed", #strict g andalso #kind g = DotAst.DigraphKind);
      check ("graph id is G",
             case #id g of SOME (DotAst.Ident "G") => true | _ => false);
      check ("3 statements parsed", length (#stmts g) = 3);
      check ("concatenated string id ab",
             case hd (#stmts g) of
               DotAst.EdgeStmt {head = DotAst.NodeEndpoint {id = DotAst.Quoted "ab", ...}, ...} => true
             | _ => false);
      check ("escaped quotes & escapes preserved",
             case hd (#stmts g) of
               DotAst.EdgeStmt {attrs = [[{value = DotAst.Quoted s, ...}]], ...} =>
                 String.isSubstring "\"q" s andalso String.isSubstring "\\l" s andalso String.isSubstring "\\N" s
             | _ => false)
    end

  fun testPortsSubgraphsAndChains () =
    let
      val src =
        "graph U {\n"
        ^ "  node [shape=box];\n"
        ^ "  edge [color=red];\n"
        ^ "  rankdir=LR;\n"
        ^ "  subgraph cluster_0 {\n"
        ^ "    label=\"Cluster 0\";\n"
        ^ "    a:p1:nw -- b:se -- c:p2;\n"
        ^ "  }\n"
        ^ "  { x y } -- { z w } [weight=2];\n"
        ^ "}\n"
      val g = DotParse.parse src
      val printed = DotPrint.toString g
      val g2 = DotParse.parse printed
      val compact = DotPrint.toCompactString g
      val g3 = DotParse.parse compact
    in
      check ("undirected graph parsed with 5 stmts",
             #kind g = DotAst.GraphKind andalso length (#stmts g) = 5);
      check ("roundtrip via DotPrint.toString preserves stmt count",
             length (#stmts g2) = length (#stmts g));
      check ("roundtrip via DotPrint.toCompactString preserves stmt count",
             length (#stmts g3) = length (#stmts g));
      check ("ports and compass points parsed",
             case List.nth (#stmts g, 3) of
               DotAst.SubgraphStmt (DotAst.Subgraph {stmts = [_, DotAst.EdgeStmt {head, rest, ...}], ...}) =>
                 (case head of
                    DotAst.NodeEndpoint {port = SOME {id = SOME p, compass = SOME DotAst.CompassNW}, ...} =>
                      DotAst.idValue p = "p1"
                  | _ => false)
                 andalso length rest = 2
             | _ => false)
    end

  fun testQuotedKeywordsAndLineCont () =
    let
      val src =
        "digraph \"graph\" {\n"
        ^ "  \"node\" [label=\"line1\\\nline2\"];\n"
        ^ "  \"edge\" -> \"strict\";\n"
        ^ "}\n"
      val g = DotParse.parse src
      val printed = DotPrint.toString g
      val g2 = DotParse.parse printed
    in
      check ("quoted keywords accepted as ids",
             length (#stmts g) = 2 andalso length (#stmts g2) = 2);
      check ("line continuation stripped",
             case hd (#stmts g) of
               DotAst.NodeStmt {attrs = [[{value = DotAst.Quoted "line1line2", ...}]], ...} => true
             | _ => false);
      check ("DotPrint quotes keyword identifiers",
             String.isSubstring "\"node\"" printed andalso String.isSubstring "\"strict\"" printed)
    end

  fun testRejectsMalformed () =
    let
      val bad1 = "digraph G { a -- b; }"
      val bad2 = "graph G { a -> b; }"
      val bad3 = "digraph G { a [label=\"unterminated]; }"
      val bad4 = "digraph G { /* unterminated }"
      val bad5 = "digraph G { a [label=<<b>unclosed>]; }"
      val bad6 = "digraph G { a -> b }"
    in
      check ("rejects -- in digraph", raisesLexOrParse (fn () => DotParse.parse bad1));
      check ("rejects -> in graph", raisesLexOrParse (fn () => DotParse.parse bad2));
      check ("rejects unterminated string", raisesLexOrParse (fn () => DotParse.parse bad3));
      check ("rejects unterminated block comment", raisesLexOrParse (fn () => DotParse.parse bad4));
      check ("rejects extra tokens", raisesLexOrParse (fn () => DotParse.parse (bad6 ^ " extra")));
      check ("accepts valid HTML label brackets",
             (ignore (DotParse.parse bad5); true))
    end

  fun testQuotedEscapesPortsAndHtmlComments () =
    let
      (* HTML comment containing '>' must not prematurely close DOT HTML string *)
      val htmlCommentSrc = "digraph G { a [label=<<!-- a > b --><B>ok</B>>]; }"
      val gHtml = DotParse.parse htmlCommentSrc
      (* Unterminated HTML comment rejected *)
      val badHtmlComment = "digraph G { a [label=<<!-- unterminated>]; }"
      (* Quoted string containing backslash before quote/newline/tab round-trips safely *)
      val astTricky : DotAst.graph = {
        strict = false,
        kind = DotAst.DigraphKind,
        id = SOME (DotAst.Ident "G"),
        stmts = [
          DotAst.NodeStmt {
            node = {id = DotAst.Ident "a", port = SOME {id = SOME (DotAst.Ident "n"), compass = NONE}},
            attrs = [[DotAst.attr ("label", DotAst.Quoted "x\\\ny")]]
          }
        ]
      }
      val printedTricky = DotPrint.toString astTricky
      val reparsedTricky = DotParse.parse printedTricky
      (* HTML token rejected as compass point *)
      val badCompass = "digraph G { a:p1:<n> -> b; }"
    in
      check ("HTML comment with '>' lexes and parses cleanly",
             case hd (#stmts gHtml) of
               DotAst.NodeStmt {attrs = [[{value = DotAst.Html s, ...}]], ...} =>
                 s = "<!-- a > b --><B>ok</B>"
             | _ => false);
      check ("unterminated HTML comment inside DOT HTML string rejected",
             raisesLexOrParse (fn () => DotParse.parse badHtmlComment));
      check ("Ident port colliding with compass point quotes on print and preserves port on reparse",
             case hd (#stmts reparsedTricky) of
               DotAst.NodeStmt {node = {port = SOME {id = SOME pid, compass = NONE}, ...}, ...} =>
                 DotAst.idValue pid = "n"
             | _ => false);
      check ("Quoted backslash before raw newline does not emit line continuation",
             not (String.isSubstring "\\\n" printedTricky)
             andalso (case hd (#stmts reparsedTricky) of
                        DotAst.NodeStmt {attrs = [[{value = DotAst.Quoted v, ...}]], ...} =>
                          String.isSubstring "x" v andalso String.isSubstring "y" v andalso String.isSubstring "\\n" v
                      | _ => false));
      check ("HTML token rejected as compass point",
             raisesLexOrParse (fn () => DotParse.parse badCompass))
    end

  val tests =
    Test.describe "dot/parse"
      [Test.it "lex-comments-and-escapes" testLexAndComments,
       Test.it "ports-subgraphs-and-chains" testPortsSubgraphsAndChains,
       Test.it "quoted-keywords-and-line-continuation" testQuotedKeywordsAndLineCont,
       Test.it "rejects-malformed-input" testRejectsMalformed,
       Test.it "quoted-escapes-ports-and-html-comments" testQuotedEscapesPortsAndHtmlComments]
end

structure DotParseTestsMain =
  Main (struct val name = "dot/parse" val tests = DotParseTests.tests end)
val () = DotParseTestsMain.main ()
