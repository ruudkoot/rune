(* libraries: test/unit graphio graph collections *)
(* Unit tests for Gexf: GEXF 1.3 static & dynamic spells, time-varying attvalues,
   nested hierarchy, and viz:* extension preservation. *)
structure GexfTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun testDynamicAndVizExtensions () =
    let
      val xml =
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n" ^
        "<gexf xmlns=\"http://gexf.net/1.3\" xmlns:viz=\"http://gexf.net/1.3/viz\" version=\"1.3\">\n" ^
        "  <meta lastmodifieddate=\"2025-01-01\">\n" ^
        "    <creator>Rune</creator>\n" ^
        "    <description>Dynamic temporal network</description>\n" ^
        "  </meta>\n" ^
        "  <graph mode=\"dynamic\" defaultedgetype=\"directed\" timeformat=\"double\" timerepresentation=\"interval\">\n" ^
        "    <attributes class=\"node\" mode=\"dynamic\">\n" ^
        "      <attribute id=\"score\" title=\"Score\" type=\"double\"/>\n" ^
        "    </attributes>\n" ^
        "    <nodes>\n" ^
        "      <node id=\"n0\" label=\"Start\" start=\"0.0\" end=\"10.0\">\n" ^
        "        <attvalues>\n" ^
        "          <attvalue for=\"score\" value=\"1.5\" start=\"0.0\" end=\"4.0\"/>\n" ^
        "          <attvalue for=\"score\" value=\"9.0\" start=\"5.0\" end=\"10.0\"/>\n" ^
        "        </attvalues>\n" ^
        "        <viz:color r=\"255\" g=\"0\" b=\"128\" a=\"1.0\"/>\n" ^
        "        <viz:position x=\"10.0\" y=\"20.0\" z=\"0.0\"/>\n" ^
        "        <viz:size value=\"15.0\"/>\n" ^
        "        <viz:shape value=\"disc\"/>\n" ^
        "      </node>\n" ^
        "      <node id=\"n1\" label=\"Mid\">\n" ^
        "        <spells>\n" ^
        "          <spell start=\"1.0\" end=\"5.0\"/>\n" ^
        "          <spell start=\"8.0\" end=\"12.0\"/>\n" ^
        "        </spells>\n" ^
        "      </node>\n" ^
        "      <node id=\"n2\" label=\"End\" start=\"2.0\" end=\"20.0\"/>\n" ^
        "    </nodes>\n" ^
        "    <edges>\n" ^
        "      <edge id=\"e0\" source=\"n0\" target=\"n1\" weight=\"2.0\" start=\"1.0\" end=\"4.0\"/>\n" ^
        "      <edge id=\"e1\" source=\"n1\" target=\"n2\" weight=\"1.5\" start=\"3.0\" end=\"10.0\"/>\n" ^
        "    </edges>\n" ^
        "  </graph>\n" ^
        "</gexf>"
      val doc = Gexf.decode xml
      val {graph, nodeIds, ...} = Gexf.toGraph doc
      val dyn = Gexf.toDynamic doc
      val g0 = GraphDynamic.snapshotAt 0.5 dyn
      val g3 = GraphDynamic.snapshotAt 3.5 dyn
      val g6 = GraphDynamic.snapshotAt 6.5 dyn
      val sp = GraphDynamic.temporalShortestPath {
        graph = dyn,
        src = 0,
        dst = 2,
        tStart = 0.0,
        tEnd = 20.0,
        travelTime = fn e => #weight e
      }
      val n0 = Graph.nodeLabel (graph, 0)
      val attsAt2 = Gexf.attvaluesAt Gexf.TimeDouble 2.0 (#attvalues n0)
      val attsAt7 = Gexf.attvaluesAt Gexf.TimeDouble 7.0 (#attvalues n0)
      val hasVizColor =
        List.exists (fn (el : Gexf.ext_elem) => #localName el = "color") (#extensions n0)
      val rt = Gexf.decode (Gexf.encode doc)
      val {graph = gRt, ...} = Gexf.toGraph rt
    in
      check ("3 nodes in static projection", Graph.nodeCount graph = 3 andalso length nodeIds = 3);
      check ("snapshotAt 0.5 has only n0", Graph.nodeCount g0 = 1);
      check ("snapshotAt 3.5 has all 3 nodes and 2 edges",
        Graph.nodeCount g3 = 3 andalso Graph.edgeCount g3 = 2);
      check ("snapshotAt 6.5 omits n1 (gap 5..8)",
        Graph.nodeCount g6 = 2 andalso not (Graph.hasNode (g6, 1)));
      check ("temporalShortestPath 0->1->2 succeeds",
        case sp of
          SOME {arrivalTime, hops} => length hops = 2 andalso arrivalTime >= 4.0
        | NONE => false);
      check ("attvaluesAt 2.0 returns score 1.5",
        length attsAt2 = 1 andalso #value (hd attsAt2) = "1.5");
      check ("attvaluesAt 7.0 returns score 9.0",
        length attsAt7 = 1 andalso #value (hd attsAt7) = "9.0");
      check ("viz:color preserved in extensions", hasVizColor);
      check ("viz:* extensions count = 4", length (#extensions n0) = 4);
      check ("GEXF encode -> decode roundtrip",
        Graph.nodeCount gRt = 3 andalso Graph.edgeCount gRt = 2
        andalso length (#extensions (Graph.nodeLabel (gRt, 0))) = 4)
    end

  fun testHierarchyAndIsoDates () =
    let
      val xml =
        "<gexf version=\"1.3\">\n" ^
        "  <graph mode=\"dynamic\" timeformat=\"date\" defaultedgetype=\"undirected\">\n" ^
        "    <nodes>\n" ^
        "      <node id=\"grp\" label=\"Group\" start=\"2024-01-01\" end=\"2024-12-31\">\n" ^
        "        <nodes>\n" ^
        "          <node id=\"c1\" start=\"2024-03-01\" end=\"2024-06-01\"/>\n" ^
        "          <node id=\"c2\"/>\n" ^
        "        </nodes>\n" ^
        "      </node>\n" ^
        "      <node id=\"ext\" pid=\"grp\"/>\n" ^
        "    </nodes>\n" ^
        "    <edges>\n" ^
        "      <edge source=\"c1\" target=\"c2\"/>\n" ^
        "    </edges>\n" ^
        "  </graph>\n" ^
        "</gexf>"
      val doc = Gexf.decode xml
      val {graph, hierarchy, ...} = Gexf.toGraph doc
      val dyn = Gexf.toDynamic doc
      val dJan = Gexf.parseTime Gexf.TimeDate "2024-01-15"
      val dApr = Gexf.parseTime Gexf.TimeDate "2024-04-15"
      val gJan = GraphDynamic.snapshotAt dJan dyn
      val gApr = GraphDynamic.snapshotAt dApr dyn
      val docRt = Gexf.fromGraph {meta = NONE, attributeSets = [], graph = graph, hierarchy = SOME hierarchy}
      val {graph = gRt, ...} = Gexf.toGraph (Gexf.decode (Gexf.encodePretty 80 docRt))
    in
      check ("4 nodes with nested & pid hierarchy", Graph.nodeCount graph = 4);
      check ("hierarchy has 2 clusters (root + grp)", GraphHierarchy.clusterCount hierarchy = 2);
      check ("Jan snapshot excludes c1", Graph.nodeCount gJan = 3);
      check ("Apr snapshot includes c1", Graph.nodeCount gApr = 4);
      check ("fromGraph roundtrip", Graph.nodeCount gRt = 4 andalso Graph.edgeCount gRt = 1)
    end

  fun testAuditRegressions () =
    let
      fun raisesValidation f =
        (ignore (f ()); false)
        handle GraphIoError.GraphIoError {code = GraphIoError.ValidationError, ...} => true
             | _ => false

      (* 1. Negative edge weight roundtrip without SML tilde *)
      val negXml =
        "<gexf version=\"1.3\"><graph defaultedgetype=\"directed\">" ^
        "<nodes><node id=\"a\"/><node id=\"b\"/></nodes>" ^
        "<edges><edge source=\"a\" target=\"b\" weight=\"-2.5\"/></edges>" ^
        "</graph></gexf>"
      val negDoc = Gexf.decode negXml
      val negEnc = Gexf.encode negDoc
      val {graph = negG, ...} = Gexf.toGraph (Gexf.decode negEnc)

      (* 2. 2-node parent cycle A -> B -> A rejected with ValidationError *)
      val cyc2Xml =
        "<gexf version=\"1.3\"><graph><nodes>" ^
        "<node id=\"a\" pid=\"b\"/><node id=\"b\" pid=\"a\"/>" ^
        "</nodes></graph></gexf>"

      (* 3. 0-edge defaultedgetype="undirected" preserved *)
      val emptyUndir =
        Gexf.toGraph (Gexf.decode "<gexf version=\"1.3\"><graph defaultedgetype=\"undirected\"><nodes><node id=\"a\"/></nodes></graph></gexf>")

      (* 4. Hierarchy roundtrip through fromGraph preserves cluster count *)
      val hierXml =
        "<gexf version=\"1.3\"><graph defaultedgetype=\"directed\"><nodes>" ^
        "<node id=\"grp\"><nodes><node id=\"c1\"/><node id=\"c2\"/></nodes></node>" ^
        "<node id=\"top\"/>" ^
        "</nodes></graph></gexf>"
      val {graph = hG, hierarchy = h0, ...} = Gexf.toGraph (Gexf.decode hierXml)
      val hDoc = Gexf.fromGraph {meta = NONE, attributeSets = [], graph = hG, hierarchy = SOME h0}
      val {hierarchy = hRt, ...} = Gexf.toGraph (Gexf.decode (Gexf.encode hDoc))

      (* 5. fromDynamic preserves event spells & negative timestamps *)
      val n0Pay : Gexf.node_payload = {gexfId = "n0", label = SOME "N0", attvalues = [], extensions = []}
      val n1Pay : Gexf.node_payload = {gexfId = "n1", label = SOME "N1", attvalues = [], extensions = []}
      val e0Pay : Gexf.edge_payload = {gexfId = SOME "e0", label = NONE, weight = 1.0, attvalues = [], extensions = []}
      val dynEv = GraphDynamic.fromEvents (GraphCsr.Directed, [
        GraphDynamic.AddNode {time = ~5.0, id = 0, data = n0Pay},
        GraphDynamic.AddNode {time = 1.0, id = 1, data = n1Pay},
        GraphDynamic.AddEdge {time = 2.0, id = 0, src = 0, dst = 1, data = e0Pay, directed = true},
        GraphDynamic.DelEdge {time = 6.0, id = 0},
        GraphDynamic.DelNode {time = 8.0, id = 1}
      ])
      val dynDoc = Gexf.fromDynamic {meta = NONE, attributeSets = [], dynamic = dynEv}
      val dynXml = Gexf.encode dynDoc
      val dynRt = Gexf.toDynamic (Gexf.decode dynXml)
    in
      check ("negative weight encodes with ASCII minus and roundtrips",
        not (String.isSubstring "~" negEnc)
        andalso approx (1.0e~12, #weight (Graph.edgeData (negG, 0)), ~2.5));
      check ("2-node parent cycle rejected with ValidationError",
        raisesValidation (fn () => Gexf.toGraph (Gexf.decode cyc2Xml)));
      check ("0-edge undirected GEXF preserves Undirected",
        Graph.direction (#graph emptyUndir) = GraphCsr.Undirected);
      check ("fromGraph preserves 2-cluster hierarchy roundtrip",
        GraphHierarchy.clusterCount h0 = 2 andalso GraphHierarchy.clusterCount hRt = 2);
      check ("ISO date/dateTime validation and timezone offsets",
        approx (1.0e~9, Gexf.parseTime Gexf.TimeDateTime "2025-01-01T12:00:00+02:00",
                        Gexf.parseTime Gexf.TimeDateTime "2025-01-01T10:00:00Z")
        andalso approx (1.0e~9, Gexf.parseTime Gexf.TimeDateTime "2025-01-01T10:00:00.5Z",
                                Gexf.parseTime Gexf.TimeDateTime "2025-01-01T10:00:00Z" + 0.5)
        andalso raisesValidation (fn () => Gexf.parseTime Gexf.TimeDate "2023-02-29")
        andalso raisesValidation (fn () => Gexf.parseTime Gexf.TimeDate "2024-01-01junk")
        andalso raisesValidation (fn () => Gexf.parseTime Gexf.TimeDateTime "2025-01-01T25:00:00Z")
        andalso raisesValidation (fn () => Gexf.parseTime Gexf.TimeDouble "1.5xyz"));
      check ("fromDynamic preserves event spells and negative start timestamp",
        not (String.isSubstring "~" dynXml)
        andalso Graph.nodeCount (GraphDynamic.snapshotAt ~2.0 dynRt) = 1
        andalso Graph.edgeCount (GraphDynamic.snapshotAt 4.0 dynRt) = 1
        andalso Graph.edgeCount (GraphDynamic.snapshotAt 7.0 dynRt) = 0)
    end

  val tests =
    Test.describe "graphio/gexf"
      [Test.it "dynamic-spells-and-viz-extensions" testDynamicAndVizExtensions,
       Test.it "hierarchy-and-iso-dates" testHierarchyAndIsoDates,
       Test.it "audit-regressions" testAuditRegressions]
end

structure GexfTestsMain =
  Main (struct val name = "graphio/gexf" val tests = GexfTests.tests end)
val () = GexfTestsMain.main ()
