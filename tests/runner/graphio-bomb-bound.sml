(* M22 capped-heap bomb-resistance proof for lib/graphio:
   verifies GraphML/GEXF XML Billion Laughs & depth bombs, Graph6/Sparse6/Digraph6
   bogus huge vertex-count headers on <= 20-byte inputs, Matrix Market/DIMACS/Pajek
   header pre-allocation bombs, GML deep bracket nesting, ELK JSON/ELKT cyclic/deep
   hierarchy bombs, and oversized line stream bombs are rejected cleanly inside a
   hard 16 MiB VM heap cap (--heap-size 16777216 --heap-limit 16777216) without OOM
   or stack overflow. *)
structure GraphIoBombBound =
struct
  val repeatStr = BombHarness.repeatStr

  fun raisesCode (label : string, expected : GraphIoError.error_code, f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = label,
      run = f,
      isExpected = fn GraphIoError.GraphIoError {code, ...} => code = expected | _ => false
    }

  fun raisesAnyGraphIo (label : string, f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = label,
      run = f,
      isExpected = fn GraphIoError.GraphIoError _ => true | _ => false
    }

  (* ---- 1. GraphML / GEXF XML Billion Laughs, XXE & depth bombs ---- *)

  fun testBomb1XmlBombs () : bool =
    let
      val billionLaughsMl =
        "<!DOCTYPE lolz [\n" ^
        " <!ENTITY lol \"lol\">\n" ^
        " <!ENTITY lol1 \"&lol;&lol;&lol;&lol;&lol;&lol;&lol;&lol;&lol;&lol;\">\n" ^
        " <!ENTITY lol2 \"&lol1;&lol1;&lol1;&lol1;&lol1;&lol1;&lol1;&lol1;&lol1;&lol1;\">\n" ^
        " <!ENTITY lol3 \"&lol2;&lol2;&lol2;&lol2;&lol2;&lol2;&lol2;&lol2;&lol2;&lol2;\">\n" ^
        " <!ENTITY lol4 \"&lol3;&lol3;&lol3;&lol3;&lol3;&lol3;&lol3;&lol3;&lol3;&lol3;\">\n" ^
        "]><graphml><graph edgedefault=\"directed\"><node id=\"a\"><data key=\"k\">&lol4;</data></node></graph></graphml>"

      val billionLaughsGexf =
        "<!DOCTYPE lolz [\n" ^
        " <!ENTITY lol \"lol\">\n" ^
        " <!ENTITY lol1 \"&lol;&lol;&lol;&lol;&lol;&lol;&lol;&lol;&lol;&lol;\">\n" ^
        " <!ENTITY lol2 \"&lol1;&lol1;&lol1;&lol1;&lol1;&lol1;&lol1;&lol1;&lol1;&lol1;\">\n" ^
        " <!ENTITY lol3 \"&lol2;&lol2;&lol2;&lol2;&lol2;&lol2;&lol2;&lol2;&lol2;&lol2;\">\n" ^
        "]><gexf version=\"1.3\"><graph><nodes><node id=\"0\" label=\"&lol3;\"/></nodes></graph></gexf>"

      val xxeMl =
        "<!DOCTYPE g [<!ENTITY secret SYSTEM \"file:///etc/passwd\">]>" ^
        "<graphml><graph edgedefault=\"directed\"><node id=\"a\"><data key=\"k\">&secret;</data></node></graph></graphml>"
      val xxeDoc = GraphMl.decodeWith GraphIoLimits.strictLimits xxeMl
      val xxeSafe =
        case GraphMl.toGraph xxeDoc of
          {graph, ...} =>
            (case #data (Graph.nodeLabel (graph, 0)) of
               [{value = GraphMl.DataText s, ...}] => not (String.isSubstring "root:" s)
             | _ => false)

      fun nestMl 0 = "<node id=\"leaf\"/>"
        | nestMl k = "<node id=\"n" ^ Int.toString k ^ "\"><graph edgedefault=\"directed\">" ^ nestMl (k - 1) ^ "</graph></node>"
      val deepMl = "<graphml><graph edgedefault=\"directed\">" ^ nestMl 160 ^ "</graph></graphml>"

      fun nestGexf 0 = "<node id=\"leaf\"/>"
        | nestGexf k = "<node id=\"n" ^ Int.toString k ^ "\"><nodes>" ^ nestGexf (k - 1) ^ "</nodes></node>"
      val deepGexf = "<gexf version=\"1.3\"><graph><nodes>" ^ nestGexf 160 ^ "</nodes></graph></gexf>"
    in
      raisesCode ("graphml-billion-laughs", GraphIoError.LimitExceeded, fn () =>
        GraphMl.decodeWith GraphIoLimits.strictLimits billionLaughsMl)
      andalso raisesCode ("gexf-billion-laughs", GraphIoError.LimitExceeded, fn () =>
        Gexf.decodeWith GraphIoLimits.strictLimits billionLaughsGexf)
      andalso xxeSafe
      andalso raisesCode ("graphml-depth-160-default", GraphIoError.LimitExceeded, fn () =>
        GraphMl.decode deepMl)
      andalso raisesCode ("gexf-depth-160-default", GraphIoError.LimitExceeded, fn () =>
        Gexf.decode deepGexf)
    end

  (* ---- 2. Graph6 / Sparse6 / Digraph6 bogus huge vertex-count headers ---- *)

  fun testBomb2Graph6BogusHeaders () : bool =
    let
      (* 9-byte bogus 36-bit n = 2^36 - 1 = 68,719,476,735 *)
      val hugeG6 = "~~zzzzzz?"
      val hugeS6 = ":~~zzzzzz?"
      val hugeD6 = "&~~zzzzzz?"
      (* 20-byte bogus huge 36-bit n = ~68B with padding *)
      val hugeG6_20 = "~~zzzzzz????????????"
      val hugeS6_20 = ":~~zzzzzz???????????"
      val hugeD6_20 = "&~~zzzzzz???????????"
      (* 4-byte 18-bit header n = 4032, truncated payload *)
      val truncG6 = "~?@?"
      val truncD6 = "&~?@?"
    in
      raisesCode ("g6-default-huge-9b", GraphIoError.LimitExceeded, fn () =>
        Graph6.decodeGraph6 hugeG6)
      andalso raisesCode ("s6-default-huge-10b", GraphIoError.LimitExceeded, fn () =>
        Graph6.decodeSparse6 hugeS6)
      andalso raisesCode ("d6-default-huge-10b", GraphIoError.LimitExceeded, fn () =>
        Graph6.decodeDigraph6 hugeD6)
      andalso raisesCode ("g6-strict-huge-20b", GraphIoError.LimitExceeded, fn () =>
        Graph6.decodeGraph6With GraphIoLimits.strictLimits hugeG6_20)
      andalso raisesCode ("s6-strict-huge-20b", GraphIoError.LimitExceeded, fn () =>
        Graph6.decodeSparse6With GraphIoLimits.strictLimits hugeS6_20)
      andalso raisesCode ("d6-strict-huge-20b", GraphIoError.LimitExceeded, fn () =>
        Graph6.decodeDigraph6With GraphIoLimits.strictLimits hugeD6_20)
      andalso raisesCode ("g6-truncated-n4032", GraphIoError.SyntaxError, fn () =>
        Graph6.decodeGraph6With GraphIoLimits.strictLimits truncG6)
      andalso raisesCode ("d6-truncated-n4032", GraphIoError.SyntaxError, fn () =>
        Graph6.decodeDigraph6With GraphIoLimits.strictLimits truncD6)
    end

  (* ---- 3. Matrix Market / DIMACS / Pajek header pre-allocation bombs ---- *)

  fun testBomb3HeaderPreAlloc () : bool =
    let
      fun srcOf s = ByteSource.fromBytes (Byte.stringToBytes s)
      val hugeMtx = "%%MatrixMarket matrix coordinate real general\n1000000000 1000000000 1000000000\n"
      val hugeDimacsSp = "p sp 1000000000 1000000000\n"
      val hugeDimacsMax = "p max 1000000000 1000000000\n"
      val hugeDimacsCol = "p edge 1000000000 1000000000\n"
      val hugePajek = "*Vertices 1000000000\n"
    in
      raisesCode ("mtx-default-huge", GraphIoError.LimitExceeded, fn () =>
        GraphStreamIo.readMatrixMarket (srcOf hugeMtx))
      andalso raisesCode ("dimacs-sp-huge", GraphIoError.LimitExceeded, fn () =>
        GraphStreamIo.readDimacs (srcOf hugeDimacsSp))
      andalso raisesCode ("dimacs-max-huge", GraphIoError.LimitExceeded, fn () =>
        GraphStreamIo.readDimacs (srcOf hugeDimacsMax))
      andalso raisesCode ("dimacs-col-huge", GraphIoError.LimitExceeded, fn () =>
        GraphStreamIo.readDimacs (srcOf hugeDimacsCol))
      andalso raisesCode ("pajek-huge", GraphIoError.LimitExceeded, fn () =>
        GraphStreamIo.readPajek (srcOf hugePajek))
    end

  (* ---- 4. GML deep bracket nesting & ELK JSON/ELKT cyclic/deep hierarchy bombs ---- *)

  fun testBomb4GmlElkDepthAndCycles () : bool =
    let
      val deepGml = repeatStr ("a [ ", 2000) ^ "x 1" ^ repeatStr (" ]", 2000)
      val deepJson = repeatStr ("{\"id\":\"n\",\"children\":[", 200) ^ "{}" ^ repeatStr ("]}", 200)
      val deepElkt = repeatStr ("node n {\n", 200) ^ "node leaf\n" ^ repeatStr ("}\n", 200)

      (* Cyclic / self-referential / invalid duplicate-id ELK & GEXF hierarchies *)
      val dupElkJson =
        "{\"id\":\"root\",\"children\":[{\"id\":\"a\",\"children\":[{\"id\":\"a\"}]}]}"
      val missingEndpointElk =
        "{\"id\":\"root\",\"children\":[{\"id\":\"a\"}],\"edges\":[{\"id\":\"e0\",\"sources\":[\"a\"],\"targets\":[\"missing\"]}]}"
      val selfCycleGexf = Gexf.decode (String.concat [
        "<gexf version=\"1.3\"><graph><nodes>",
        "<node id=\"a\" pid=\"b\"/><node id=\"b\" pid=\"a\"/>",
        "</nodes></graph></gexf>"
      ])
      val selfCycleOk =
        BombHarness.expectReject {
          name = "gexf-pid-cycle-rejected",
          run = fn () => Gexf.toGraph selfCycleGexf,
          isExpected = fn GraphError.GraphError _ => true
                        | GraphIoError.GraphIoError _ => true
                        | _ => false
        }
      val missingElktEndpoint =
        "node a\nedge a -> missing"
    in
      raisesCode ("gml-depth-2000", GraphIoError.LimitExceeded, fn () =>
        Gml.decode deepGml)
      andalso raisesCode ("elk-json-depth-200", GraphIoError.LimitExceeded, fn () =>
        ElkIo.decodeJson deepJson)
      andalso raisesCode ("elkt-depth-200", GraphIoError.LimitExceeded, fn () =>
        ElkIo.decodeElkt deepElkt)
      andalso raisesAnyGraphIo ("elk-duplicate-nested-id", fn () =>
        ElkIo.toGraph (ElkIo.decodeJson dupElkJson))
      andalso raisesAnyGraphIo ("elk-missing-endpoint", fn () =>
        ElkIo.toGraph (ElkIo.decodeJson missingEndpointElk))
      andalso raisesAnyGraphIo ("elkt-missing-endpoint", fn () =>
        ElkIo.toGraph (ElkIo.decodeElkt missingElktEndpoint))
      andalso selfCycleOk
    end

  (* ---- 5. Oversized line stream bombs in constant memory ---- *)

  fun testBomb5OversizedLineStreams () : bool =
    let
      val smallLim : GraphIoLimits.limits = {
        maxNodes = 1000,
        maxEdges = 1000,
        maxDepth = 32,
        maxXmlBytes = 2048,
        maxAttrCount = 256
      }
      val longLine = repeatStr ("a", 65536) ^ " b\n"
      val longCsvLine = repeatStr ("c", 65536) ^ ",d,1.0\n"
      val longAdjLine = "n0: " ^ repeatStr ("n1 ", 20000) ^ "\n"
      val longG6Stream = repeatStr ("~zzzz", 2000) ^ "\n"
      fun srcOf s = ByteSource.fromBytes (Byte.stringToBytes s)
    in
      raisesAnyGraphIo ("stream-edgelist-long-line", fn () =>
        GraphStreamIo.foldEdgeList smallLim (srcOf longLine) (fn (_, _, _, n) => n + 1) 0)
      andalso raisesAnyGraphIo ("stream-csv-long-line", fn () =>
        GraphStreamIo.foldCsvEdges smallLim GraphStreamIo.defaultCsvOptions
          (srcOf longCsvLine) (fn (_, _, _, n) => n + 1) 0)
      andalso raisesAnyGraphIo ("stream-adjlist-long-line", fn () =>
        GraphStreamIo.foldAdjList smallLim (srcOf longAdjLine) (fn (_, _, n) => n + 1) 0)
      andalso raisesAnyGraphIo ("stream-graph6-long-line", fn () =>
        let val r = Graph6.readerFromString smallLim longG6Stream
        in Graph6.next r end)
    end

  fun main () : unit =
    BombHarness.runSuite {
      suite = "graphio-bomb-bound",
      checks = [
        ("xml-billion-laughs-depth", testBomb1XmlBombs),
        ("graph6-bogus-headers", testBomb2Graph6BogusHeaders),
        ("mtx-dimacs-pajek-prealloc", testBomb3HeaderPreAlloc),
        ("gml-elk-depth-cycles", testBomb4GmlElkDepthAndCycles),
        ("oversized-line-streams", testBomb5OversizedLineStreams)
      ]
    }
end

val () = GraphIoBombBound.main ()
