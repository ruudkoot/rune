(* libraries: test/unit graphio graph collections io *)
(* Unit tests for GraphStreamIo: Matrix Market, DIMACS, Pajek, CSV/TSV,
   EdgeList, AdjacencyList, and constant-memory large-stream folding. *)
structure GraphStreamIoTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun testMatrixMarket () =
    let
      val mtxSym =
        "%%MatrixMarket matrix coordinate real symmetric\n" ^
        "% 3x3 symmetric\n" ^
        "3 3 2\n" ^
        "2 1 4.5\n" ^
        "3 2 1.25\n"
      val {header, graph} = GraphStreamIo.readMatrixMarket (ByteSource.fromBytes (Byte.stringToBytes mtxSym))
      val (sink, finish) = ByteSink.toBytes ()
      val () = GraphStreamIo.writeMatrixMarket (sink, header, graph)
      val mtxOut = Byte.bytesToString (finish ())
      val {graph = gRt, ...} = GraphStreamIo.readMatrixMarket (ByteSource.fromBytes (Byte.stringToBytes mtxOut))

      val mtxPat =
        "%%MatrixMarket matrix coordinate pattern general\n" ^
        "2 2 2\n" ^
        "1 2\n" ^
        "2 1\n"
      val {graph = gPat, ...} = GraphStreamIo.readMatrixMarket (ByteSource.fromBytes (Byte.stringToBytes mtxPat))

      val mtxSkew =
        "%%MatrixMarket matrix coordinate integer skew-symmetric\n" ^
        "2 2 1\n" ^
        "2 1 5\n"
      val {graph = gSkew, ...} = GraphStreamIo.readMatrixMarket (ByteSource.fromBytes (Byte.stringToBytes mtxSkew))
    in
      check ("symmetric mtx is Undirected 3 nodes, 2 edges",
        Graph.direction graph = GraphCsr.Undirected
        andalso Graph.nodeCount graph = 3 andalso Graph.edgeCount graph = 2);
      check ("mtx write -> read roundtrip",
        Graph.nodeCount gRt = 3 andalso Graph.edgeCount gRt = 2
        andalso approx (1.0e~12, Graph.edgeData (gRt, 0), 4.5));
      check ("pattern mtx defaults weight to 1.0",
        Graph.edgeCount gPat = 2 andalso approx (1.0e~12, Graph.edgeData (gPat, 0), 1.0));
      check ("skew-symmetric adds negated transpose edge",
        Graph.edgeCount gSkew = 2
        andalso approx (1.0e~12, Graph.edgeData (gSkew, 0), 5.0)
        andalso approx (1.0e~12, Graph.edgeData (gSkew, 1), ~5.0))
    end

  fun testDimacs () =
    let
      val maxFlowSrc =
        "c max flow instance\n" ^
        "p max 4 5\n" ^
        "n 1 s\n" ^
        "n 4 t\n" ^
        "a 1 2 10\n" ^
        "a 1 3 5\n" ^
        "a 2 3 4\n" ^
        "a 2 4 8\n" ^
        "a 3 4 9\n"
      val res = GraphStreamIo.readDimacs (ByteSource.fromBytes (Byte.stringToBytes maxFlowSrc))
      val (sink, finish) = ByteSink.toBytes ()
      val () = GraphStreamIo.writeDimacs (sink, #kind res, {
        sourceNode = #sourceNode res,
        sinkNode = #sinkNode res,
        graph = #graph res
      })
      val rtRes = GraphStreamIo.readDimacs (ByteSource.fromBytes (finish ()))

      val colSrc =
        "p edge 3 2\n" ^
        "e 1 2\n" ^
        "e 2 3\n"
      val colRes = GraphStreamIo.readDimacs (ByteSource.fromBytes (Byte.stringToBytes colSrc))
    in
      check ("DIMACS max flow 4 nodes, 5 arcs, source 0, sink 3",
        #kind res = GraphStreamIo.DimacsMaxFlow
        andalso Graph.nodeCount (#graph res) = 4
        andalso Graph.edgeCount (#graph res) = 5
        andalso #sourceNode res = SOME 0 andalso #sinkNode res = SOME 3);
      check ("DIMACS write -> read roundtrip",
        Graph.nodeCount (#graph rtRes) = 4 andalso Graph.edgeCount (#graph rtRes) = 5
        andalso #sourceNode rtRes = SOME 0 andalso #sinkNode rtRes = SOME 3);
      check ("DIMACS col undirected",
        #kind colRes = GraphStreamIo.DimacsColoring
        andalso Graph.direction (#graph colRes) = GraphCsr.Undirected
        andalso Graph.edgeCount (#graph colRes) = 2)
    end

  fun testPajek () =
    let
      val net =
        "*Vertices 3\n" ^
        "1 \"Alpha Node\" 0.1 0.2 0.0\n" ^
        "2 \"Beta\" 0.5 0.6 0.0\n" ^
        "3 \"Gamma\"\n" ^
        "*Arcs\n" ^
        "1 2 2.0\n" ^
        "*Edges\n" ^
        "2 3 3.5\n"
      val g = GraphStreamIo.readPajek (ByteSource.fromBytes (Byte.stringToBytes net))
      val (sink, finish) = ByteSink.toBytes ()
      val () = GraphStreamIo.writePajek (sink, g)
      val gRt = GraphStreamIo.readPajek (ByteSource.fromBytes (finish ()))
    in
      check ("Pajek mixed graph with quoted labels and coords",
        Graph.direction g = GraphCsr.Mixed
        andalso Graph.nodeCount g = 3 andalso Graph.edgeCount g = 2
        andalso #label (Graph.nodeLabel (g, 0)) = SOME "Alpha Node"
        andalso Option.isSome (#coords (Graph.nodeLabel (g, 0))));
      check ("Pajek write -> read roundtrip",
        Graph.direction gRt = GraphCsr.Mixed
        andalso Graph.nodeCount gRt = 3 andalso Graph.edgeCount gRt = 2
        andalso #label (Graph.nodeLabel (gRt, 0)) = SOME "Alpha Node")
    end

  fun testCsvEdgeAndAdjList () =
    let
      val csvText = "source,target,weight\n\"a,1\",b,2.5\nb,c,1.0\n"
      val gCsv = GraphStreamIo.readCsvEdges GraphIoLimits.defaultLimits GraphStreamIo.defaultCsvOptions
        (ByteSource.fromBytes (Byte.stringToBytes csvText))
      val (sinkCsv, finishCsv) = ByteSink.toBytes ()
      val () = GraphStreamIo.writeCsvEdges GraphStreamIo.defaultCsvOptions (sinkCsv, gCsv)
      val gCsvRt = GraphStreamIo.readCsvEdges GraphIoLimits.defaultLimits GraphStreamIo.defaultCsvOptions
        (ByteSource.fromBytes (finishCsv ()))

      val edgeText = "# comment\nu v 1.5\nv w\n"
      val gEdge = GraphStreamIo.readEdgeList GraphIoLimits.defaultLimits GraphCsr.Directed
        (ByteSource.fromBytes (Byte.stringToBytes edgeText))
      val (sinkEdge, finishEdge) = ByteSink.toBytes ()
      val () = GraphStreamIo.writeEdgeList (sinkEdge, fn s => s, SOME, gEdge)
      val gEdgeRt = GraphStreamIo.readEdgeList GraphIoLimits.defaultLimits GraphCsr.Directed
        (ByteSource.fromBytes (finishEdge ()))

      val adjText = "# adjacency list\na: b c\nb: c\nc:\n"
      val gAdj = GraphStreamIo.readAdjList GraphIoLimits.defaultLimits GraphCsr.Directed
        (ByteSource.fromBytes (Byte.stringToBytes adjText))
      val (sinkAdj, finishAdj) = ByteSink.toBytes ()
      val () = GraphStreamIo.writeAdjList (sinkAdj, fn s => s, gAdj)
      val gAdjRt = GraphStreamIo.readAdjList GraphIoLimits.defaultLimits GraphCsr.Directed
        (ByteSource.fromBytes (finishAdj ()))
    in
      check ("CSV read & quoted node name preserved",
        Graph.nodeCount gCsv = 3 andalso Graph.edgeCount gCsv = 2
        andalso Graph.nodeLabel (gCsv, 0) = "a,1");
      check ("CSV write -> read roundtrip",
        Graph.nodeCount gCsvRt = 3 andalso Graph.edgeCount gCsvRt = 2
        andalso Graph.nodeLabel (gCsvRt, 0) = "a,1");
      check ("EdgeList read & roundtrip",
        Graph.nodeCount gEdgeRt = 3 andalso Graph.edgeCount gEdgeRt = 2);
      check ("AdjList read & roundtrip",
        Graph.nodeCount gAdj = 3 andalso Graph.edgeCount gAdj = 3
        andalso Graph.nodeCount gAdjRt = 3 andalso Graph.edgeCount gAdjRt = 3)
    end

  fun testConstantMemoryStream () =
    let
      (* Stream 20,000 edges through foldEdgeList without building a Graph.t *)
      val lines = List.tabulate (20000, fn i => Int.toString i ^ " " ^ Int.toString (i + 1) ^ " 1.0\n")
      val payload = String.concat lines
      val count =
        GraphStreamIo.foldEdgeList GraphIoLimits.defaultLimits
          (ByteSource.fromBytes (Byte.stringToBytes payload))
          (fn (_, _, _, acc) => acc + 1) 0
    in
      check ("streamed 20,000 edges in constant memory", count = 20000)
    end

  fun testOverflowIndices () =
    let
      val hugeIdx = "99999999999999999999999999999"
      fun raisesValidation f =
        (ignore (f ()); false)
        handle GraphIoError.GraphIoError {code = GraphIoError.ValidationError, ...} => true
             | _ => false
      val badMtx =
        "%%MatrixMarket matrix coordinate real general\n" ^
        "2 2 1\n" ^
        hugeIdx ^ " 1 1.0\n"
      val badDimacs =
        "p sp 2 1\n" ^
        "a 1 " ^ hugeIdx ^ " 1.0\n"
      val badPajekVert =
        "*Vertices 2\n" ^
        hugeIdx ^ " \"bad\"\n"
      val badPajekArc =
        "*Vertices 2\n1 \"a\"\n2 \"b\"\n*Arcs\n1 " ^ hugeIdx ^ " 1.0\n"
    in
      check ("MatrixMarket >63-bit coordinate index raises GraphIoError (not Overflow)",
        raisesValidation (fn () =>
          GraphStreamIo.readMatrixMarket (ByteSource.fromBytes (Byte.stringToBytes badMtx))));
      check ("DIMACS >63-bit vertex index raises GraphIoError (not Overflow)",
        raisesValidation (fn () =>
          GraphStreamIo.readDimacs (ByteSource.fromBytes (Byte.stringToBytes badDimacs))));
      check ("Pajek >63-bit vertex id raises GraphIoError (not Overflow)",
        raisesValidation (fn () =>
          GraphStreamIo.readPajek (ByteSource.fromBytes (Byte.stringToBytes badPajekVert))));
      check ("Pajek >63-bit arc endpoint raises GraphIoError (not Overflow)",
        raisesValidation (fn () =>
          GraphStreamIo.readPajek (ByteSource.fromBytes (Byte.stringToBytes badPajekArc))))
    end

  fun testAuditRegressions () =
    let
      fun raisesCode (expected : GraphIoError.error_code) f =
        (ignore (f ()); false)
        handle GraphIoError.GraphIoError {code, ...} => code = expected
             | _ => false
      fun srcOf s = ByteSource.fromBytes (Byte.stringToBytes s)

      (* 1. Matrix Market symmetric array (3x3 lower triangle: 6 entries col-major) *)
      val mtxArrSym =
        "%%MatrixMarket matrix array real symmetric\n" ^
        "3 3\n1.0\n2.0\n3.0\n4.0\n5.0\n6.0\n"
      val arrSymRes = GraphStreamIo.readMatrixMarket (srcOf mtxArrSym)

      (* 2. Matrix Market skew-symmetric array (3x3 strictly lower: 3 entries -> 6 directed edges) *)
      val mtxArrSkew =
        "%%MatrixMarket matrix array integer skew-symmetric\n" ^
        "3 3\n2\n3\n5\n"
      val arrSkewRes = GraphStreamIo.readMatrixMarket (srcOf mtxArrSkew)

      (* 3. Matrix Market complex coordinate roundtrip *)
      val mtxCplx =
        "%%MatrixMarket matrix coordinate complex general\n" ^
        "2 2 1\n1 2 -3.5 0.25\n"
      val cplxRes = GraphStreamIo.readMatrixMarket (srcOf mtxCplx)
      val (cSink, cFinish) = ByteSink.toBytes ()
      val () = GraphStreamIo.writeMatrixMarket (cSink, #header cplxRes, #graph cplxRes)
      val cplxRt = GraphStreamIo.readMatrixMarket (ByteSource.fromBytes (cFinish ()))

      (* 4. Bare CR line endings *)
      val crEdgeList = "u v 1.5\rv w 2.5\r"
      val gCr = GraphStreamIo.readEdgeList GraphIoLimits.defaultLimits GraphCsr.Directed (srcOf crEdgeList)

      (* 5. Pajek label quote/newline escaping + style keywords *)
      val hostileLabel = "Alpha \"Q\" \\x\n*Arcs\n1 2 999.0"
      val gHostile = Graph.fromEdges GraphCsr.Directed {
        nodes = [
          {pajekId = 1, label = SOME hostileLabel, coords = SOME (0.1, 0.2, 0.0)},
          {pajekId = 2, label = SOME "Beta", coords = NONE}
        ],
        edges = [(0, 1, 1.5)]
      }
      val (pSink, pFinish) = ByteSink.toBytes ()
      val () = GraphStreamIo.writePajek (pSink, gHostile)
      val gPajekRt = GraphStreamIo.readPajek (ByteSource.fromBytes (pFinish ()))

      val pajekStyled =
        "*Vertices 2\n" ^
        "1 \"A\" 0.1 0.2 box ic Red\n" ^
        "2 \"B\" ic Blue\n" ^
        "*Arcs\n" ^
        "1 2 c Green\n"
      val gStyled = GraphStreamIo.readPajek (srcOf pajekStyled)
    in
      check ("MtxArray symmetric reads 6 lower-triangle entries",
        #nnz (#header arrSymRes) = 6 andalso Graph.edgeCount (#graph arrSymRes) = 6
        andalso Graph.direction (#graph arrSymRes) = GraphCsr.Undirected);
      check ("MtxArray skew-symmetric reads 3 strict-lower entries -> 6 directed edges",
        #nnz (#header arrSkewRes) = 3 andalso Graph.edgeCount (#graph arrSkewRes) = 6);
      check ("MtxComplex coordinate write -> read roundtrip",
        Graph.edgeCount (#graph cplxRt) = 1
        andalso approx (1.0e~12, Graph.edgeData (#graph cplxRt, 0), ~3.5));
      check ("Mtx negative column dimension rejected with ValidationError",
        raisesCode GraphIoError.ValidationError (fn () =>
          GraphStreamIo.readMatrixMarket (srcOf "%%MatrixMarket matrix coordinate real general\n3 -2 0\n")));
      check ("Mtx non-square symmetric rejected with ValidationError",
        raisesCode GraphIoError.ValidationError (fn () =>
          GraphStreamIo.readMatrixMarket (srcOf "%%MatrixMarket matrix coordinate real symmetric\n2 3 0\n")));
      check ("Mtx array + pattern rejected with ValidationError",
        raisesCode GraphIoError.ValidationError (fn () =>
          GraphStreamIo.readMatrixMarket (srcOf "%%MatrixMarket matrix array pattern general\n2 2\n")));
      check ("Mtx pattern rejects spurious weight token",
        raisesCode GraphIoError.SyntaxError (fn () =>
          GraphStreamIo.readMatrixMarket (srcOf "%%MatrixMarket matrix coordinate pattern general\n2 2 1\n1 2 9.0\n")));
      check ("strict number parsing rejects trailing junk and NaN",
        raisesCode GraphIoError.SyntaxError (fn () =>
          GraphStreamIo.readEdgeList GraphIoLimits.defaultLimits GraphCsr.Directed (srcOf "a b 1.5xyz\n"))
        andalso raisesCode GraphIoError.ValidationError (fn () =>
          GraphStreamIo.readEdgeList GraphIoLimits.defaultLimits GraphCsr.Directed (srcOf "a b NaN\n")));
      check ("bare CR line endings parsed as separate lines",
        Graph.nodeCount gCr = 3 andalso Graph.edgeCount gCr = 2);
      check ("Pajek label escaping prevents quote/newline section injection",
        Graph.edgeCount gPajekRt = 1
        andalso #label (Graph.nodeLabel (gPajekRt, 0)) = SOME hostileLabel);
      check ("Pajek optional vertex/edge style keywords accepted",
        Graph.nodeCount gStyled = 2 andalso Graph.edgeCount gStyled = 1
        andalso Option.isSome (#coords (Graph.nodeLabel (gStyled, 0)))
        andalso not (Option.isSome (#coords (Graph.nodeLabel (gStyled, 1)))));
      check ("Pajek duplicate *Vertices and excess *Matrix rows rejected",
        raisesCode GraphIoError.SyntaxError (fn () =>
          GraphStreamIo.readPajek (srcOf "*Vertices 1\n1 \"a\"\n*Vertices 1\n1 \"b\"\n"))
        andalso raisesCode GraphIoError.SyntaxError (fn () =>
          GraphStreamIo.readPajek (srcOf "*Vertices 1\n*Matrix\n0\n0\n")));
      check ("CSV negative column index rejected",
        raisesCode GraphIoError.ValidationError (fn () =>
          GraphStreamIo.readCsvEdges GraphIoLimits.defaultLimits
            {delim = #",", hasHeader = false, srcCol = ~1, dstCol = 1, weightCol = NONE, directed = true}
            (srcOf "a,b\n")))
    end

  val tests =
    Test.describe "graphio/stream"
      [Test.it "matrix-market" testMatrixMarket,
       Test.it "dimacs" testDimacs,
       Test.it "pajek" testPajek,
       Test.it "csv-edgelist-adjlist" testCsvEdgeAndAdjList,
       Test.it "constant-memory-stream" testConstantMemoryStream,
       Test.it "overflow-indices" testOverflowIndices,
       Test.it "audit-regressions" testAuditRegressions]
end

structure GraphStreamIoTestsMain =
  Main (struct val name = "graphio/stream" val tests = GraphStreamIoTests.tests end)
val () = GraphStreamIoTestsMain.main ()
