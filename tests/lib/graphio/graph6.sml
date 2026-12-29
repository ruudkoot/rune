(* libraries: test/unit graphio graph collections io *)
(* Unit tests for Graph6: Graph6, Sparse6, Digraph6 single-graph codecs,
   power-of-two Sparse6 padding corner cases, and multi-graph streaming. *)
structure Graph6Tests =
struct
  val check = Expect.that

  fun testKnownVectors () =
    let
      val k3 = Graph6.decodeGraph6 "Bw"
      val p3 = Graph6.decodeGraph6 "Bg"
      val petersen = Graph6.decodeGraph6 "IheA@GUAo"
      val s7 = Graph6.decodeSparse6 ":Fa@x^"
      val d2 = Graph6.decodeDigraph6 "&AO"
      val emptyG = Graph6.decodeGraph6 "?"
      val singletonG = Graph6.decodeGraph6 "@"
    in
      check ("empty graph ?", Graph.nodeCount emptyG = 0 andalso Graph.edgeCount emptyG = 0);
      check ("singleton @", Graph.nodeCount singletonG = 1 andalso Graph.edgeCount singletonG = 0);
      check ("K3 Bw", Graph.nodeCount k3 = 3 andalso Graph.edgeCount k3 = 3);
      check ("P3 Bg", Graph.nodeCount p3 = 3 andalso Graph.edgeCount p3 = 2);
      check ("Petersen IheA@GUAo has 10 nodes, 15 edges",
        Graph.nodeCount petersen = 10 andalso Graph.edgeCount petersen = 15);
      check ("Sparse6 :Fa@x^ has 7 nodes", Graph.nodeCount s7 = 7 andalso Graph.edgeCount s7 = 4);
      check ("Digraph6 &AO has 2 nodes, 1 directed edge 0->1",
        Graph.nodeCount d2 = 2 andalso Graph.edgeCount d2 = 1
        andalso Graph.edgeEndpoints (d2, 0) = (0, 1));
      check ("encodeGraph6 roundtrip on Petersen",
        Graph6.encodeGraph6 petersen = "IheA@GUAo");
      check ("decodeAuto dispatches all 3 formats",
        Graph.nodeCount (Graph6.decodeAuto ">>graph6<<Bw") = 3
        andalso Graph.nodeCount (Graph6.decodeAuto ">>sparse6<<:Fa@x^") = 7
        andalso Graph.direction (Graph6.decodeAuto ">>digraph6<<&AO") = GraphCsr.Directed)
    end

  fun testSparse6Pow2AndMultiEdges () =
    let
      (* n = 4 (2^2), lastV = 2 = n - 2, pad = 3 = k + 1 corner case *)
      val g4a = Graph.fromEdges GraphCsr.Undirected {
        nodes = [0, 1, 2, 3],
        edges = [(0, 2, ())]
      }
      val s4a = Graph6.encodeSparse6 g4a
      val g4aDec = Graph6.decodeSparse6 s4a

      (* Self-loops and parallel edges *)
      val gMulti = Graph.fromEdges GraphCsr.Undirected {
        nodes = [0, 1, 2, 3],
        edges = [(0, 0, ()), (0, 2, ()), (0, 2, ()), (3, 3, ())]
      }
      val sMulti = Graph6.encodeSparse6 gMulti
      val gMultiDec = Graph6.decodeSparse6 sMulti

      (* n = 8 and n = 16 power-of-2 cases *)
      val g8 = Graph.fromEdges GraphCsr.Undirected {
        nodes = List.tabulate (8, fn i => i),
        edges = [(0, 6, ())]
      }
      val g8Dec = Graph6.decodeSparse6 (Graph6.encodeSparse6 g8)

      val g16 = Graph.fromEdges GraphCsr.Undirected {
        nodes = List.tabulate (16, fn i => i),
        edges = [(0, 14, ())]
      }
      val g16Dec = Graph6.decodeSparse6 (Graph6.encodeSparse6 g16)
    in
      check ("Sparse6 n=4 lastV=n-2 avoids spurious self-loop",
        Graph.nodeCount g4aDec = 4 andalso Graph.edgeCount g4aDec = 1
        andalso Graph.edgeEndpoints (g4aDec, 0) = (0, 2));
      check ("Sparse6 preserves self-loops and parallel edges",
        Graph.nodeCount gMultiDec = 4 andalso Graph.edgeCount gMultiDec = 4);
      check ("Sparse6 n=8 lastV=n-2 exact",
        Graph.nodeCount g8Dec = 8 andalso Graph.edgeCount g8Dec = 1);
      check ("Sparse6 n=16 lastV=n-2 exact",
        Graph.nodeCount g16Dec = 16 andalso Graph.edgeCount g16Dec = 1)
    end

  fun testExtendedNAndStreaming () =
    let
      (* n = 70 requires 4-byte N(n) header *)
      val g70 = Graph.fromEdges GraphCsr.Undirected {
        nodes = List.tabulate (70, fn i => i),
        edges = [(0, 69, ()), (10, 50, ())]
      }
      val enc70 = Graph6.encodeGraph6 g70
      val dec70 = Graph6.decodeGraph6 enc70
      val encS70 = Graph6.encodeSparse6 g70
      val decS70 = Graph6.decodeSparse6 encS70

      val (sink, finish) = ByteSink.toBytes ()
      val w = Graph6.writerToSink {format = Graph6.FormatSparse6, writeHeader = true} sink
      val () = Graph6.writeGraph (w, g70)
      val () = Graph6.writeGraph (w, Graph.fromEdges GraphCsr.Undirected {nodes = [0, 1, 2], edges = [(0, 1, ())]})
      val () = Graph6.finishWriter w
      val streamText = Byte.bytesToString (finish ())
      val r = Graph6.readerFromString GraphIoLimits.defaultLimits streamText
      val gs = List.rev (Graph6.fold (fn (g, acc) => g :: acc) [] r)
      val () = Graph6.closeReader r
    in
      check ("Graph6 18-bit N(70) roundtrip",
        Graph.nodeCount dec70 = 70 andalso Graph.edgeCount dec70 = 2);
      check ("Sparse6 18-bit N(70) roundtrip",
        Graph.nodeCount decS70 = 70 andalso Graph.edgeCount decS70 = 2);
      check ("multi-graph stream read 2 graphs",
        length gs = 2
        andalso Graph.nodeCount (List.nth (gs, 0)) = 70
        andalso Graph.nodeCount (List.nth (gs, 1)) = 3)
    end

  fun testAuditRegressions () =
    let
      fun raisesValidation f =
        (ignore (f ()); false)
        handle GraphIoError.GraphIoError {code = GraphIoError.ValidationError, ...} => true
             | _ => false
      val multiDir = Graph.fromEdges GraphCsr.Directed {
        nodes = [0, 1],
        edges = [(0, 1, ()), (0, 1, ())]
      }
      (* Dense K_16 roundtrip for O(n^2) encoder *)
      val k16Edges =
        let
          fun go (i, j, acc) =
            if i >= 16 then acc
            else if j >= 16 then go (i + 1, i + 2, acc)
            else go (i, j + 1, (i, j, ()) :: acc)
        in go (0, 1, []) end
      val k16 = Graph.fromEdges GraphCsr.Undirected {nodes = List.tabulate (16, fn i => i), edges = k16Edges}
      val k16Dec = Graph6.decodeGraph6 (Graph6.encodeGraph6 k16)
      (* Bare CR multi-graph stream *)
      val r = Graph6.readerFromString GraphIoLimits.defaultLimits "Bw\rBg\r&AO\r"
      val gs = List.rev (Graph6.fold (fn (g, acc) => g :: acc) [] r)
      val () = Graph6.closeReader r
    in
      check ("encodeDigraph6 rejects parallel directed edges",
        raisesValidation (fn () => Graph6.encodeDigraph6 multiDir));
      check ("dense K16 encode -> decode exact",
        Graph.nodeCount k16Dec = 16 andalso Graph.edgeCount k16Dec = 120);
      check ("streaming reader handles bare CR line endings",
        length gs = 3 andalso Graph.edgeCount (List.nth (gs, 0)) = 3
        andalso Graph.edgeCount (List.nth (gs, 1)) = 2
        andalso Graph.direction (List.nth (gs, 2)) = GraphCsr.Directed)
    end

  val tests =
    Test.describe "graphio/graph6"
      [Test.it "known-vectors" testKnownVectors,
       Test.it "sparse6-pow2-and-multiedges" testSparse6Pow2AndMultiEdges,
       Test.it "extended-n-and-streaming" testExtendedNAndStreaming,
       Test.it "audit-regressions" testAuditRegressions]
end

structure Graph6TestsMain =
  Main (struct val name = "graphio/graph6" val tests = Graph6Tests.tests end)
val () = Graph6TestsMain.main ()
