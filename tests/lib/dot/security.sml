(* libraries: test/unit collections dot *)
(* Security, DoS limit enforcement, and iterative stack-safety tests for lib/dot. *)
structure DotSecurityTests =
struct
  val check = Expect.that

  fun raisesLimit (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle DotError.DotError {code = DotError.LimitExceeded, ...} => true
         | _ => false

  fun repeatStr (s : string, k : int) : string =
    let
      val buf = CharBuf.new (k * String.size s)
      fun go 0 = CharBuf.toString buf
        | go i = (CharBuf.pushString (buf, s); go (i - 1))
    in
      go k
    end

  fun testSubgraphDepthLimitAndIterativeSafety () =
    let
      val depth129 =
        "digraph G { " ^ repeatStr ("subgraph { ", 129) ^ "a; " ^ repeatStr ("} ", 129) ^ "}"
      val depth1500 =
        "digraph G { " ^ repeatStr ("subgraph { ", 1500) ^ "a; " ^ repeatStr ("} ", 1500) ^ "}"
      val raisedLim : DotLimits.limits = {
        maxInputBytes = 16777216,
        maxNodes = 1000000,
        maxEdges = 2000000,
        maxSubgraphDepth = 5000,
        maxChainLen = 4096,
        maxHtmlDepth = 64,
        maxTableCells = 50000,
        maxAttrBytes = 1048576,
        maxXdotOps = 1000000
      }
      val g1500 = DotParse.parseWithLimits raisedLim depth1500
      val printed1500 = DotPrint.toCompactString g1500
      val doc1500 = DotDoc.parseWithLimits raisedLim depth1500
      val doc1500Ren = DotDoc.renameNode (doc1500, "a", "b")
      val doc1500Str = DotDoc.toString doc1500Ren
      val doc1500Ast = DotDoc.toAst doc1500Ren
      val doc1500Stats = DotDoc.diffStats doc1500Ren
    in
      check ("depth 129 rejected by default maxSubgraphDepth=128",
             raisesLimit (fn () => DotParse.parse depth129));
      check ("CST parser also rejects depth 129",
             raisesLimit (fn () => DotDoc.parse depth129));
      check ("depth 1500 succeeds iteratively in DotParse, DotPrint, and DotDoc without stack overflow",
             length (#stmts g1500) = 1
             andalso String.isSubstring "a;" printed1500
             andalso String.isSubstring "b;" doc1500Str
             andalso length (#stmts doc1500Ast) = 1
             andalso #rewrittenNodes doc1500Stats = 1)
    end

  fun testHtmlDepthAndTableCellLimits () =
    let
      val html65 = repeatStr ("<B>", 65) ^ "x" ^ repeatStr ("</B>", 65)
      val html800 = repeatStr ("<B>", 800) ^ "x" ^ repeatStr ("</B>", 800)
      val raisedLim : DotLimits.limits = {
        maxInputBytes = 16777216,
        maxNodes = 1000000,
        maxEdges = 2000000,
        maxSubgraphDepth = 128,
        maxChainLen = 4096,
        maxHtmlDepth = 2000,
        maxTableCells = 50000,
        maxAttrBytes = 1048576,
        maxXdotOps = 1000000
      }
      val h800 = DotHtml.parseWithLimits raisedLim html800
      val cells10 = "<TABLE><TR>" ^ repeatStr ("<TD>a</TD>", 10) ^ "</TR></TABLE>"
      val tinyCellLim : DotLimits.limits = {
        maxInputBytes = 16777216,
        maxNodes = 1000000,
        maxEdges = 2000000,
        maxSubgraphDepth = 128,
        maxChainLen = 4096,
        maxHtmlDepth = 64,
        maxTableCells = 5,
        maxAttrBytes = 1048576,
        maxXdotOps = 1000000
      }
      val dotHtml66 = "digraph G { a [label=" ^ repeatStr ("<", 66) ^ "x" ^ repeatStr (">", 66) ^ "]; }"
      val cells50k = "<TABLE><TR>" ^ repeatStr ("<TD>a</TD>", 50010) ^ "</TR></TABLE>"
    in
      check ("HTML depth 65 rejected by default maxHtmlDepth=64",
             raisesLimit (fn () => DotHtml.parse html65));
      check ("DOT lexer rejects HTML bracket depth > 64",
             raisesLimit (fn () => DotLex.lex dotHtml66));
      check ("HTML depth 800 parses iteratively without stack overflow",
             DotHtml.toPlainText h800 = "x");
      check ("table cell cap enforced",
             raisesLimit (fn () => DotHtml.parseWithLimits tinyCellLim cells10));
      check ("50,010 table cells rejected cleanly under defaultLimits within 16 MiB heap",
             raisesLimit (fn () => DotHtml.parse cells50k))
    end

  fun testNodeEdgeChainAttrAndXdotCaps () =
    let
      val tinyLim : DotLimits.limits = {
        maxInputBytes = 200,
        maxNodes = 3,
        maxEdges = 2,
        maxSubgraphDepth = 4,
        maxChainLen = 2,
        maxHtmlDepth = 8,
        maxTableCells = 10,
        maxAttrBytes = 16,
        maxXdotOps = 3
      }
    in
      check ("maxNodes enforced",
             raisesLimit (fn () => DotParse.parseWithLimits tinyLim "digraph G { a; b; c; d; }"));
      check ("maxEdges enforced",
             raisesLimit (fn () => DotParse.parseWithLimits tinyLim "digraph G { a -> b; b -> c; c -> a; }"));
      check ("maxChainLen enforced",
             raisesLimit (fn () => DotParse.parseWithLimits tinyLim "digraph G { a -> b -> c -> d; }"));
      check ("maxAttrBytes enforced",
             raisesLimit (fn () => DotParse.parseWithLimits tinyLim "digraph G { a [label=\"0123456789abcdefg\"]; }"));
      check ("maxInputBytes enforced",
             raisesLimit (fn () => DotParse.parseWithLimits tinyLim (repeatStr (" ", 201))));
      check ("maxXdotOps enforced",
             raisesLimit (fn () => DotXdot.parseWithLimits tinyLim "t 1 t 2 t 3 t 4"));
      check ("huge xdot point count rejected before allocation",
             raisesLimit (fn () => DotXdot.parse "P 2000000 0 0"))
    end

  val tests =
    Test.describe "dot/security"
      [Test.it "subgraph-depth-and-iterative-safety" testSubgraphDepthLimitAndIterativeSafety,
       Test.it "html-depth-and-cell-limits" testHtmlDepthAndTableCellLimits,
       Test.it "node-edge-chain-attr-xdot-caps" testNodeEdgeChainAttrAndXdotCaps]
end

structure DotSecurityTestsMain =
  Main (struct val name = "dot/security" val tests = DotSecurityTests.tests end)
val () = DotSecurityTestsMain.main ()
