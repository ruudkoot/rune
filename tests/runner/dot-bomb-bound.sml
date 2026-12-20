(* M22 capped-heap bomb-resistance proof for lib/dot:
   verifies deeply nested subgraph (> maxSubgraphDepth), huge chained edges
   (> maxChainLen), HTML <TABLE> depth/cell bombs (> maxHtmlDepth / maxTableCells),
   entity expansion, and unbounded attr/string/xdot bombs are rejected or bounded
   cleanly inside a hard 16 MiB VM heap cap (--heap-size 16777216 --heap-limit 16777216)
   without OOM or stack overflow. *)
structure DotBombBound =
struct
  val repeatStr = BombHarness.repeatStr

  fun raisesCode (label : string, expected : DotError.error_code, f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = label,
      run = f,
      isExpected = fn DotError.DotError {code, ...} => code = expected | _ => false
    }

  (* ---- 1. Deeply nested subgraph (> maxSubgraphDepth = 128) ---- *)

  fun testBomb1SubgraphDepth () : bool =
    let
      val depth200 =
        "digraph G { " ^ repeatStr ("subgraph { ", 200) ^ "a -> b; " ^ repeatStr ("} ", 200) ^ "}"
      val depth1500 =
        "digraph G { " ^ repeatStr ("subgraph { ", 1500) ^ "a; " ^ repeatStr ("} ", 1500) ^ "}"
      val raisedLim : DotLimits.limits = {
        maxInputBytes = 16777216,
        maxNodes = 1000000,
        maxEdges = 2000000,
        maxSubgraphDepth = 3000,
        maxChainLen = 4096,
        maxHtmlDepth = 64,
        maxTableCells = 50000,
        maxAttrBytes = 1048576,
        maxXdotOps = 1000000
      }
      val g1500 = DotParse.parseWithLimits raisedLim depth1500
    in
      raisesCode ("dot-parse-subgraph-depth-200", DotError.LimitExceeded, fn () =>
        DotParse.parse depth200)
      andalso raisesCode ("dot-doc-subgraph-depth-200", DotError.LimitExceeded, fn () =>
        DotDoc.parse depth200)
      andalso List.length (#stmts g1500) = 1
    end

  (* ---- 2. Huge chained edge a -> b -> ... (> maxChainLen = 4096) ---- *)

  fun testBomb2ChainedEdges () : bool =
    let
      val buf = CharBuf.new 32000
      val () = CharBuf.pushString (buf, "digraph G { n0")
      fun buildChain i =
        if i > 4500 then ()
        else (CharBuf.pushString (buf, " -> n");
              CharBuf.pushString (buf, Int.toString i);
              buildChain (i + 1))
      val () = buildChain 1
      val () = CharBuf.pushString (buf, "; }")
      val chainDot = CharBuf.toString buf

      val tinyChainLim : DotLimits.limits = {
        maxInputBytes = 16777216,
        maxNodes = 1000000,
        maxEdges = 2000000,
        maxSubgraphDepth = 128,
        maxChainLen = 8,
        maxHtmlDepth = 64,
        maxTableCells = 50000,
        maxAttrBytes = 1048576,
        maxXdotOps = 1000000
      }
      val chain10 = "digraph G { a -> b -> c -> d -> e -> f -> g -> h -> i -> j; }"
      val ast10 = DotParse.parse chain10
      val tinyEdgeLim : DotLimits.limits = {
        maxInputBytes = 16777216,
        maxNodes = 1000000,
        maxEdges = 4,
        maxSubgraphDepth = 128,
        maxChainLen = 4096,
        maxHtmlDepth = 64,
        maxTableCells = 50000,
        maxAttrBytes = 1048576,
        maxXdotOps = 1000000
      }
    in
      raisesCode ("dot-parse-chain-4500", DotError.LimitExceeded, fn () =>
        DotParse.parse chainDot)
      andalso raisesCode ("dot-doc-chain-4500", DotError.LimitExceeded, fn () =>
        DotDoc.parse chainDot)
      andalso raisesCode ("dot-parse-chain-tight", DotError.LimitExceeded, fn () =>
        DotParse.parseWithLimits tinyChainLim chain10)
      andalso raisesCode ("dot-graph-edges-tight", DotError.LimitExceeded, fn () =>
        DotGraph.toGraphWithLimits tinyEdgeLim ast10)
    end

  (* ---- 3. HTML <TABLE> depth & cell bombs (> maxHtmlDepth / maxTableCells) ---- *)

  fun testBomb3HtmlDepthAndTableCells () : bool =
    let
      val tableDepth80 =
        repeatStr ("<TABLE><TR><TD>", 80) ^ "x" ^ repeatStr ("</TD></TR></TABLE>", 80)
      val dotHtmlAngle80 =
        "digraph G { a [label=" ^ repeatStr ("<", 80) ^ "x" ^ repeatStr (">", 80) ^ "]; }"
      val tableDepth400 =
        repeatStr ("<TABLE><TR><TD>", 400) ^ "x" ^ repeatStr ("</TD></TR></TABLE>", 400)
      val raisedHtmlLim : DotLimits.limits = {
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
      val parsed400 = DotHtml.parseWithLimits raisedHtmlLim tableDepth400

      (* 5,010 cells > cap maxTableCells = 5,000 *)
      val midCellLim : DotLimits.limits = {
        maxInputBytes = 16777216,
        maxNodes = 1000000,
        maxEdges = 2000000,
        maxSubgraphDepth = 128,
        maxChainLen = 4096,
        maxHtmlDepth = 64,
        maxTableCells = 5000,
        maxAttrBytes = 1048576,
        maxXdotOps = 1000000
      }
      val cells5k = "<TABLE><TR>" ^ repeatStr ("<TD>a</TD>", 5010) ^ "</TR></TABLE>"

      val tightCellLim : DotLimits.limits = {
        maxInputBytes = 16777216,
        maxNodes = 1000000,
        maxEdges = 2000000,
        maxSubgraphDepth = 128,
        maxChainLen = 4096,
        maxHtmlDepth = 64,
        maxTableCells = 16,
        maxAttrBytes = 1048576,
        maxXdotOps = 1000000
      }
      val cells30 = "<TABLE><TR>" ^ repeatStr ("<TD>a</TD>", 30) ^ "</TR></TABLE>"
    in
      raisesCode ("dot-html-table-depth-80", DotError.LimitExceeded, fn () =>
        DotHtml.parse tableDepth80)
      andalso raisesCode ("dot-lex-html-depth-80", DotError.LimitExceeded, fn () =>
        DotLex.lex dotHtmlAngle80)
      andalso raisesCode ("dot-parse-html-depth-80", DotError.LimitExceeded, fn () =>
        DotParse.parse dotHtmlAngle80)
      andalso DotHtml.toPlainText parsed400 = "x"
      andalso raisesCode ("dot-html-cells-5010", DotError.LimitExceeded, fn () =>
        DotHtml.parseWithLimits midCellLim cells5k)
      andalso raisesCode ("dot-html-cells-tight", DotError.LimitExceeded, fn () =>
        DotHtml.parseWithLimits tightCellLim cells30)
    end

  (* ---- 4. Entity floods, unbounded attr/string concat & xdot pre-alloc bombs ---- *)

  fun testBomb4EntityAttrAndXdot () : bool =
    let
      (* 4a. Large entity streams in DotHtml decode linearly within bounded heap *)
      val entFlood = repeatStr ("&amp;&lt;&gt;&alpha;&#x41;", 5000)
      val badEntFlood = repeatStr ("&not_a_real_entity_bomb;", 100)
      val hEnt = DotHtml.parse entFlood
      val entOk =
        String.size (DotHtml.toPlainText hEnt) > 20000
        andalso raisesCode ("dot-html-unknown-entity", DotError.HtmlError, fn () =>
          DotHtml.parse badEntFlood)
        andalso raisesCode ("dot-html-long-entity", DotError.HtmlError, fn () =>
          DotHtml.parse ("&" ^ repeatStr ("a", 128) ^ ";"))

      (* 4b. Unbounded quoted string (> maxAttrBytes = 1 MiB) & string concatenation *)
      val bigStr = repeatStr ("A", 1048600)
      val bigQuotedDot = "digraph G { a [label=\"" ^ bigStr ^ "\"]; }"
      val halfStr = repeatStr ("B", 524300)
      val concatDot = "digraph G { a [label=\"" ^ halfStr ^ "\" + \"" ^ halfStr ^ "\"]; }"
      val tightAttrLim : DotLimits.limits = {
        maxInputBytes = 16777216,
        maxNodes = 1000000,
        maxEdges = 2000000,
        maxSubgraphDepth = 128,
        maxChainLen = 4096,
        maxHtmlDepth = 64,
        maxTableCells = 50000,
        maxAttrBytes = 64,
        maxXdotOps = 1000000
      }
      val smallConcatDot =
        "digraph G { a [label=\"" ^ repeatStr ("x", 40) ^ "\" + \"" ^ repeatStr ("y", 40) ^ "\"]; }"
    in
      entOk
      andalso raisesCode ("dot-lex-attr-1mb", DotError.LimitExceeded, fn () =>
        DotLex.lex bigQuotedDot)
      andalso raisesCode ("dot-parse-concat-1mb", DotError.LimitExceeded, fn () =>
        DotParse.parse concatDot)
      andalso raisesCode ("dot-doc-concat-tight", DotError.LimitExceeded, fn () =>
        DotDoc.parseWithLimits tightAttrLim smallConcatDot)
      andalso raisesCode ("dot-xdot-poly-prealloc", DotError.LimitExceeded, fn () =>
        DotXdot.parse "P 5000000 0 0")
      andalso raisesCode ("dot-xdot-bezier-prealloc", DotError.LimitExceeded, fn () =>
        DotXdot.parse "B 5000000 0 0")
      andalso raisesCode ("dot-input-bytes-cap", DotError.LimitExceeded, fn () =>
        DotParse.parseWithLimits {
          maxInputBytes = 100, maxNodes = 1000, maxEdges = 1000,
          maxSubgraphDepth = 128, maxChainLen = 4096, maxHtmlDepth = 64,
          maxTableCells = 50000, maxAttrBytes = 1048576, maxXdotOps = 1000
        } (repeatStr (" ", 101)))
    end

  fun main () : unit =
    BombHarness.runSuite {
      suite = "dot-bomb-bound",
      checks = [
        ("subgraph-depth", testBomb1SubgraphDepth),
        ("chained-edges", testBomb2ChainedEdges),
        ("html-depth-table-cells", testBomb3HtmlDepthAndTableCells),
        ("entity-attr-xdot", testBomb4EntityAttrAndXdot)
      ]
    }
end

val () = DotBombBound.main ()
