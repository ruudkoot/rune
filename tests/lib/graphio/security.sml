(* libraries: test/unit graphio graph collections io *)
(* Security negative tests and 16 MiB fixed-heap bomb proofs for `lib/graphio`:
   GraphML Billion Laughs & XXE, deep XML/GML/ELK nesting, bogus huge Graph6/
   Sparse6/Digraph6 headers rejected before allocation, and oversized
   MatrixMarket/DIMACS/Pajek headers rejected prior to allocation. *)
structure GraphIoSecurityTests =
struct
  val check = Expect.that

  fun raisesCode (expected : GraphIoError.error_code) (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle GraphIoError.GraphIoError {code, ...} => code = expected
         | _ => false

  fun raisesAnyGraphIo (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle GraphIoError.GraphIoError _ => true
         | _ => false

  fun testGraphMlBombs () =
    let
      val billionLaughs =
        "<!DOCTYPE lolz [\n" ^
        " <!ENTITY lol \"lol\">\n" ^
        " <!ENTITY lol1 \"&lol;&lol;&lol;&lol;&lol;&lol;&lol;&lol;&lol;&lol;\">\n" ^
        " <!ENTITY lol2 \"&lol1;&lol1;&lol1;&lol1;&lol1;&lol1;&lol1;&lol1;&lol1;&lol1;\">\n" ^
        " <!ENTITY lol3 \"&lol2;&lol2;&lol2;&lol2;&lol2;&lol2;&lol2;&lol2;&lol2;&lol2;\">\n" ^
        " <!ENTITY lol4 \"&lol3;&lol3;&lol3;&lol3;&lol3;&lol3;&lol3;&lol3;&lol3;&lol3;\">\n" ^
        "]><graphml><graph edgedefault=\"directed\"><node id=\"a\"><data key=\"k\">&lol4;</data></node></graph></graphml>"
      val xxe =
        "<!DOCTYPE g [<!ENTITY secret SYSTEM \"file:///etc/passwd\">]>" ^
        "<graphml><graph edgedefault=\"directed\"><node id=\"a\"><data key=\"k\">&secret;</data></node></graph></graphml>"
      fun nestXml 0 = "<node id=\"leaf\"/>"
        | nestXml k = "<node id=\"n" ^ Int.toString k ^ "\"><graph edgedefault=\"directed\">" ^ nestXml (k - 1) ^ "</graph></node>"
      val deepXml = "<graphml><graph edgedefault=\"directed\">" ^ nestXml 200 ^ "</graph></graphml>"
      val xxeDoc = GraphMl.decodeWith GraphIoLimits.strictLimits xxe
      val xxeData =
        case GraphMl.toGraph xxeDoc of
          {graph, ...} => #data (Graph.nodeLabel (graph, 0))
    in
      check ("GraphML Billion Laughs rejected with LimitExceeded",
        raisesCode GraphIoError.LimitExceeded (fn () => GraphMl.decodeWith GraphIoLimits.strictLimits billionLaughs));
      check ("GraphML XXE external entity left unexpanded (never reads /etc/passwd)",
        case xxeData of
          [{value = GraphMl.DataText s, ...}] => not (String.isSubstring "root:" s)
        | _ => false);
      check ("GraphML deep nesting (> maxDepth) rejected with LimitExceeded",
        raisesCode GraphIoError.LimitExceeded (fn () => GraphMl.decodeWith GraphIoLimits.strictLimits deepXml))
    end

  fun testGexfGmlElkDepthBombs () =
    let
      fun nestGexf 0 = "<node id=\"leaf\"/>"
        | nestGexf k = "<node id=\"n" ^ Int.toString k ^ "\"><nodes>" ^ nestGexf (k - 1) ^ "</nodes></node>"
      val deepGexf = "<gexf version=\"1.3\"><graph><nodes>" ^ nestGexf 150 ^ "</nodes></graph></gexf>"

      fun rep (0, _, acc) = String.concat acc
        | rep (k, s, acc) = rep (k - 1, s, s :: acc)
      val deepGml = rep (2000, "a [ ", []) ^ "x 1" ^ rep (2000, " ]", [])

      val deepJson = rep (200, "{\"id\":\"n\",\"children\":[", []) ^ "{}" ^ rep (200, "]}", [])
      val deepElkt = rep (200, "node n {\n", []) ^ "node leaf\n" ^ rep (200, "}\n", [])
      val smallLim : GraphIoLimits.limits = {
        maxNodes = 100,
        maxEdges = 200,
        maxDepth = 32,
        maxXmlBytes = 65536,
        maxAttrCount = 256
      }
      val hundredAs = String.concatWith "," (List.tabulate (100, fn _ => "\"a\""))
      val hundredBs = String.concatWith "," (List.tabulate (100, fn _ => "\"b\""))
      val hyperBombJson =
        "{\"id\":\"root\",\"children\":[{\"id\":\"a\"},{\"id\":\"b\"}]," ^
        "\"edges\":[{\"id\":\"e0\",\"sources\":[" ^ hundredAs ^ "],\"targets\":[" ^ hundredBs ^ "]}]}"
    in
      check ("GEXF deep nesting rejected with LimitExceeded",
        raisesCode GraphIoError.LimitExceeded (fn () => Gexf.decodeWith GraphIoLimits.strictLimits deepGexf));
      check ("GML 2000-level nesting rejected cleanly via iterative parser",
        raisesCode GraphIoError.LimitExceeded (fn () => Gml.decodeWith GraphIoLimits.strictLimits deepGml));
      check ("ELK JSON 200-level nesting rejected with LimitExceeded",
        raisesCode GraphIoError.LimitExceeded (fn () => ElkIo.decodeJsonWith GraphIoLimits.strictLimits deepJson));
      check ("ELKT 200-level nesting rejected with LimitExceeded",
        raisesCode GraphIoError.LimitExceeded (fn () => ElkIo.decodeElktWith GraphIoLimits.strictLimits deepElkt));
      check ("ELK hyperedge Cartesian product (100x100 > maxEdges=200) rejected before allocation",
        raisesCode GraphIoError.LimitExceeded (fn () =>
          ElkIo.toGraphWithLimits smallLim (ElkIo.decodeJsonWith smallLim hyperBombJson)))
    end

  fun testGraph6BogusHugeHeaders () =
    let
      (* ~~zzzzzz encodes n = 2^36 - 1 = 68,719,476,735 in 8 bytes *)
      val hugeG6 = "~~zzzzzz?"
      val hugeS6 = ":~~zzzzzz?"
      val hugeD6 = "&~~zzzzzz?"
      (* ~?@? encodes n = 4032 within 18-bit header, but missing payload bytes *)
      val truncG6 = "~?@?"
      (* ~B?? encodes n = 12288 > smallLim.maxNodes = 100 *)
      val smallLim : GraphIoLimits.limits = {
        maxNodes = 100,
        maxEdges = 200,
        maxDepth = 32,
        maxXmlBytes = 65536,
        maxAttrCount = 256
      }
    in
      check ("Graph6 36-bit bogus n rejected before allocation",
        raisesCode GraphIoError.LimitExceeded (fn () => Graph6.decodeGraph6With GraphIoLimits.strictLimits hugeG6));
      check ("Sparse6 36-bit bogus n rejected before allocation",
        raisesCode GraphIoError.LimitExceeded (fn () => Graph6.decodeSparse6With GraphIoLimits.strictLimits hugeS6));
      check ("Digraph6 36-bit bogus n rejected before allocation",
        raisesCode GraphIoError.LimitExceeded (fn () => Graph6.decodeDigraph6With GraphIoLimits.strictLimits hugeD6));
      check ("Graph6 truncated payload for n=4032 rejected before allocation",
        raisesCode GraphIoError.SyntaxError (fn () => Graph6.decodeGraph6With GraphIoLimits.strictLimits truncG6));
      check ("Sparse6 n > maxNodes rejected before allocation",
        raisesCode GraphIoError.LimitExceeded (fn () => Graph6.decodeSparse6With smallLim ":~B??"))
    end

  fun testStreamHeaderAndLineBombs () =
    let
      val hugeMtx = "%%MatrixMarket matrix coordinate real general\n1000000000 1000000000 1000000000\n"
      val hugeDimacs = "p sp 1000000000 1000000000\n"
      val hugePajek = "*Vertices 1000000000\n"
      val smallLim : GraphIoLimits.limits = {
        maxNodes = 100,
        maxEdges = 200,
        maxDepth = 32,
        maxXmlBytes = 1024,
        maxAttrCount = 256
      }
      val longLine = CharVector.tabulate (8192, fn _ => #"a") ^ " b\n"
    in
      check ("MatrixMarket huge header rejected before allocation",
        raisesCode GraphIoError.LimitExceeded (fn () =>
          GraphStreamIo.readMatrixMarketWith GraphIoLimits.strictLimits
            (ByteSource.fromBytes (Byte.stringToBytes hugeMtx))));
      check ("DIMACS huge header rejected before allocation",
        raisesCode GraphIoError.LimitExceeded (fn () =>
          GraphStreamIo.readDimacsWith GraphIoLimits.strictLimits
            (ByteSource.fromBytes (Byte.stringToBytes hugeDimacs))));
      check ("Pajek huge *Vertices rejected before allocation",
        raisesCode GraphIoError.LimitExceeded (fn () =>
          GraphStreamIo.readPajekWith GraphIoLimits.strictLimits
            (ByteSource.fromBytes (Byte.stringToBytes hugePajek))));
      check ("EdgeList oversized single line rejected",
        raisesAnyGraphIo (fn () =>
          GraphStreamIo.foldEdgeList smallLim
            (ByteSource.fromBytes (Byte.stringToBytes longLine))
            (fn (_, _, _, n) => n + 1) 0))
    end

  val tests =
    Test.describe "graphio/security"
      [Test.it "graphml-bombs" testGraphMlBombs,
       Test.it "gexf-gml-elk-depth-bombs" testGexfGmlElkDepthBombs,
       Test.it "graph6-bogus-huge-headers" testGraph6BogusHugeHeaders,
       Test.it "stream-header-and-line-bombs" testStreamHeaderAndLineBombs]
end

structure GraphIoSecurityTestsMain =
  Main (struct val name = "graphio/security" val tests = GraphIoSecurityTests.tests end)
val () = GraphIoSecurityTestsMain.main ()
