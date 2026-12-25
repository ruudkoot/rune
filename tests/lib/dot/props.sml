(* libraries: test/unit random graph dot dot/graph *)
(* Property-based tests for DotParse, DotPrint, DotHtml, DotXdot, DotDoc, and DotGraph. *)
structure DotPropsTests =
struct
  val check = Expect.that

  fun genIdent (g : Random.gen) : string * Random.gen =
    let
      val (k, g) = Random.int (0, 20) g
    in
      ("n_" ^ Int.toString k, g)
    end

  fun genText (g : Random.gen) : string * Random.gen =
    let
      val (len, g) = Random.int (0, 12) g
      val alphabet = "abcXYZ012 _-\\\"\n"
      val m = String.size alphabet
      fun go (0, g, acc) = (String.implode (List.rev acc), g)
        | go (i, g, acc) =
            let val (idx, g) = Random.int (0, m - 1) g
            in go (i - 1, g, String.sub (alphabet, idx) :: acc) end
    in
      go (len, g, [])
    end

  fun genDotGraph (g : Random.gen) : DotAst.graph * Random.gen =
    let
      val (kTag, g) = Random.int (0, 1) g
      val (strictTag, g) = Random.int (0, 1) g
      val kind = if kTag = 0 then DotAst.DigraphKind else DotAst.GraphKind
      val opKind = if kTag = 0 then DotAst.DirectedOp else DotAst.UndirectedOp
      val (nStmts, g) = Random.int (1, 12) g
      fun mkStmt (0, g, acc) = (List.rev acc, g)
        | mkStmt (i, g, acc) =
            let
              val (which, g) = Random.int (0, 2) g
            in
              if which = 0 then
                let
                  val (nm, g) = genIdent g
                  val (lbl, g) = genText g
                  val st = DotAst.NodeStmt {
                    node = DotAst.simpleNode nm,
                    attrs = [[DotAst.attr ("label", DotPrint.quotedText lbl)]]
                  }
                in mkStmt (i - 1, g, st :: acc) end
              else if which = 1 then
                let
                  val (u, g) = genIdent g
                  val (v, g) = genIdent g
                  val (w, g) = Random.int (1, 10) g
                  val st = DotAst.EdgeStmt {
                    head = DotAst.NodeEndpoint (DotAst.simpleNode u),
                    rest = [(opKind, DotAst.NodeEndpoint (DotAst.simpleNode v))],
                    attrs = [[DotAst.attr ("weight", DotAst.Numeral (Int.toString w))]]
                  }
                in mkStmt (i - 1, g, st :: acc) end
              else
                let
                  val (nm, g) = genIdent g
                  val st = DotAst.GraphAttr (DotAst.attr ("label", DotPrint.quotedText nm))
                in mkStmt (i - 1, g, st :: acc) end
            end
      val (stmts, g) = mkStmt (nStmts, g, [])
    in
      ({strict = strictTag = 1, kind = kind, id = SOME (DotAst.Ident "G"), stmts = stmts}, g)
    end

  fun testPrintParseIdempotence () =
    let
      fun loop (0, _) = true
        | loop (n, rng) =
            let
              val (g, rng') = genDotGraph rng
              val s1 = DotPrint.toString g
              val g1 = DotParse.parse s1
              val s2 = DotPrint.toString g1
              val doc = DotDoc.parse s1
            in
              s1 = s2
              andalso DotDoc.toString doc = s1
              andalso length (#stmts g1) = length (#stmts g)
              andalso loop (n - 1, rng')
            end
    in
      check ("DotPrint/DotParse/DotDoc round-trip law (80 trials)",
             loop (80, Random.fromSeed 0w1101))
    end

  fun testDotGraphPreservesCounts () =
    let
      fun loop (0, _) = true
        | loop (n, rng) =
            let
              val (g, rng') = genDotGraph rng
              val (gr, h) = DotGraph.toGraph g
              val gBack = DotGraph.fromAttrGraph {
                kind = #kind g,
                strict = #strict g,
                id = #id g,
                graphAttrs = DotAttr.defaultGraphAttrs
              } (gr, h)
              val (gr2, _) = DotGraph.toGraph (DotParse.parse (DotPrint.toString gBack))
            in
              Graph.nodeCount gr = Graph.nodeCount gr2
              andalso Graph.edgeCount gr = Graph.edgeCount gr2
              andalso loop (n - 1, rng')
            end
    in
      check ("DotGraph <-> DotAst preserves node/edge counts (80 trials)",
             loop (80, Random.fromSeed 0w2202))
    end

  fun testHtmlAndXdotIdempotence () =
    let
      fun genHtml g =
        let
          val (a, g) = genIdent g
          val (b, g) = genIdent g
          val s = "<TABLE BORDER=\"1\"><TR><TD PORT=\"" ^ a ^ "\"><B>" ^ b ^ " &amp; 1</B></TD></TR></TABLE>"
        in (DotHtml.parse s, g) end
      fun loopH (0, _) = true
        | loopH (n, rng) =
            let
              val (lbl, rng') = genHtml rng
              val s1 = DotHtml.toString lbl
            in
              DotHtml.toString (DotHtml.parse s1) = s1
              andalso loopH (n - 1, rng')
            end
      fun genOps g =
        let
          val (x, g) = Random.int (0, 200) g
          val (y, g) = Random.int (0, 200) g
          val (txt, g) = genIdent g
          val ops = [
            DotXdot.PenColor "#112233",
            DotXdot.FilledEllipse {x = Real.fromInt x, y = Real.fromInt y, w = 10.0, h = 5.0},
            DotXdot.Text {x = Real.fromInt x, y = Real.fromInt y, align = DotXdot.TextCenter, width = 20.0, text = txt}
          ]
        in (ops, g) end
      fun loopX (0, _) = true
        | loopX (n, rng) =
            let
              val (ops, rng') = genOps rng
              val s1 = DotXdot.toString ops
            in
              DotXdot.toString (DotXdot.parse s1) = s1
              andalso loopX (n - 1, rng')
            end
    in
      check ("DotHtml toString/parse idempotent (60 trials)",
             loopH (60, Random.fromSeed 0w3303));
      check ("DotXdot toString/parse idempotent (60 trials)",
             loopX (60, Random.fromSeed 0w4404))
    end

  val tests =
    Test.describe "dot/props"
      [Test.it "print-parse-doc-roundtrip" testPrintParseIdempotence,
       Test.it "dot-graph-preserves-counts" testDotGraphPreservesCounts,
       Test.it "html-and-xdot-idempotence" testHtmlAndXdotIdempotence]
end

structure DotPropsTestsMain =
  Main (struct val name = "dot/props" val tests = DotPropsTests.tests end)
val () = DotPropsTestsMain.main ()
