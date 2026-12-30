(* libraries: test/unit graphio graph collections *)
(* Unit tests for Gml: lexer, iterative depth-capped parser, AST helpers,
   Pretty writer, entity/escape handling, and Graph.t round-trip. *)
structure GmlTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun testParsePrintAndGraph () =
    let
      val src =
        "# GML sample graph\n" ^
        "graph [\n" ^
        "  directed 1\n" ^
        "  comment \"Hello &quot;world&quot; &amp; line\\n2\"\n" ^
        "  node [\n" ^
        "    id 10\n" ^
        "    label \"Start\"\n" ^
        "    graphics [\n" ^
        "      x 12.5\n" ^
        "      y -4.25e1\n" ^
        "      w 40.0\n" ^
        "      h 20.0\n" ^
        "      type \"rectangle\"\n" ^
        "    ]\n" ^
        "  ]\n" ^
        "  node [\n" ^
        "    id 20\n" ^
        "    label \"End\"\n" ^
        "  ]\n" ^
        "  edge [\n" ^
        "    source 10\n" ^
        "    target 20\n" ^
        "    label \"go\"\n" ^
        "    weight 2.5\n" ^
        "  ]\n" ^
        "]\n"
      val doc = Gml.decode src
      val {graph, nodeIds, graphAttrs} = Gml.toGraph doc
      val n0 = Graph.nodeLabel (graph, 0)
      val gfx = Gml.findList ("graphics", #attrs n0)
      val printed = Gml.encodePretty 80 (Gml.fromGraph {graph = graph, graphAttrs = graphAttrs})
      val doc2 = Gml.decode printed
      val {graph = graph2, ...} = Gml.toGraph doc2
    in
      check ("2 nodes, 1 directed edge",
        Graph.nodeCount graph = 2 andalso Graph.edgeCount graph = 1
        andalso Graph.direction graph = GraphCsr.Directed);
      check ("nodeIds mapped", length nodeIds = 2 andalso #1 (hd nodeIds) = IntInf.fromInt 10);
      check ("comment entities & escapes decoded",
        Gml.findString ("comment", graphAttrs) = SOME "Hello \"world\" & line\n2");
      check ("graphics x=12.5, y=-42.5 preserved",
        case gfx of
          SOME gks =>
            (case (Gml.findReal ("x", gks), Gml.findReal ("y", gks)) of
               (SOME x, SOME y) => approx (1.0e~12, x, 12.5) andalso approx (1.0e~12, y, ~42.5)
             | _ => false)
        | NONE => false);
      check ("fromGraph -> encodePretty -> decode -> toGraph roundtrip",
        Graph.nodeCount graph2 = 2 andalso Graph.edgeCount graph2 = 1
        andalso Gml.findString ("comment", #graphAttrs (Gml.toGraph doc2)) = SOME "Hello \"world\" & line\n2")
    end

  fun testUndirectedAndErrors () =
    let
      val undirGml = "graph [ directed 0 node [ id 1 ] node [ id 2 ] edge [ source 1 target 2 ] ]"
      val {graph, ...} = Gml.toGraph (Gml.decode undirGml)
      fun raisesCode (expected : GraphIoError.error_code) f =
        (ignore (f ()); false)
        handle GraphIoError.GraphIoError {code, ...} => code = expected
             | _ => false
    in
      check ("directed 0 yields Undirected", Graph.direction graph = GraphCsr.Undirected);
      check ("unclosed '[' raises SyntaxError",
        raisesCode GraphIoError.SyntaxError (fn () => Gml.decode "graph [ node [ id 1 ]"));
      check ("unexpected ']' raises SyntaxError",
        raisesCode GraphIoError.SyntaxError (fn () => Gml.decode "graph [ ] ]"));
      check ("dangling edge raises ValidationError",
        raisesCode GraphIoError.ValidationError (fn () =>
          Gml.toGraph (Gml.decode "graph [ node [ id 1 ] edge [ source 1 target 99 ] ]")))
    end

  fun testAuditRegressions () =
    let
      fun raisesCode (expected : GraphIoError.error_code) f =
        (ignore (f ()); false)
        handle GraphIoError.GraphIoError {code, ...} => code = expected
             | _ => false
      val entDoc = Gml.decode "a \"&#9999999999999999999999; &#xFFFFFFFFFFFFFFFF; &#65abc; &#65;\""
      val crDoc = Gml.decode "# comment with CR\rgraph [ directed 0 node [ id 1 ] ]"
    in
      check ("rejects malformed numbers 1-2, 1.2.3, 1e",
        raisesCode GraphIoError.SyntaxError (fn () => Gml.decode "graph [ x 1-2 ]")
        andalso raisesCode GraphIoError.SyntaxError (fn () => Gml.decode "graph [ x 1.2.3 ]")
        andalso raisesCode GraphIoError.SyntaxError (fn () => Gml.decode "graph [ x 1e ]"));
      check ("oversized/malformed entities do not overflow and valid &#65; decodes",
        Gml.findString ("a", entDoc) = SOME "&#9999999999999999999999; &#xFFFFFFFFFFFFFFFF; &#65abc; A");
      check ("bare CR ends # comments",
        Graph.nodeCount (#graph (Gml.toGraph crDoc)) = 1);
      check ("encode rejects invalid GML key injection",
        raisesCode GraphIoError.ValidationError (fn () =>
          Gml.encode [("bad key", Gml.GmlInt (IntInf.fromInt 1))])
        andalso raisesCode GraphIoError.ValidationError (fn () =>
          Gml.encode [("k\nnode [ id 9 ]", Gml.GmlInt (IntInf.fromInt 1))]))
    end

  val tests =
    Test.describe "graphio/gml"
      [Test.it "parse-print-and-graph" testParsePrintAndGraph,
       Test.it "undirected-and-errors" testUndirectedAndErrors,
       Test.it "audit-regressions" testAuditRegressions]
end

structure GmlTestsMain =
  Main (struct val name = "graphio/gml" val tests = GmlTests.tests end)
val () = GmlTestsMain.main ()
