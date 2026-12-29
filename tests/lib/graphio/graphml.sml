(* libraries: test/unit graphio graph collections *)
(* Unit tests for GraphMl: typed keys/defaults, nested compound hierarchy,
   ports, hyperedges, lossless yFiles extension preservation, and round-trips. *)
structure GraphMlTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun testTypedKeysDefaultsAndYfiles () =
    let
      val xml =
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n" ^
        "<graphml xmlns=\"http://graphml.graphdrawing.org/xmlns\"\n" ^
        "         xmlns:y=\"http://www.yworks.com/xml/graphml\">\n" ^
        "  <key id=\"d0\" for=\"node\" attr.name=\"label\" attr.type=\"string\">\n" ^
        "    <default>unnamed</default>\n" ^
        "  </key>\n" ^
        "  <key id=\"d1\" for=\"node\" attr.name=\"rank\" attr.type=\"int\">\n" ^
        "    <default>42</default>\n" ^
        "  </key>\n" ^
        "  <key id=\"d2\" for=\"edge\" attr.name=\"weight\" attr.type=\"double\"/>\n" ^
        "  <key id=\"d3\" for=\"node\" attr.name=\"active\" attr.type=\"boolean\"/>\n" ^
        "  <key id=\"d6\" for=\"node\" yfiles.type=\"nodegraphics\"/>\n" ^
        "  <graph id=\"G\" edgedefault=\"directed\">\n" ^
        "    <node id=\"n0\">\n" ^
        "      <data key=\"d0\">Alpha</data>\n" ^
        "      <data key=\"d3\">true</data>\n" ^
        "      <data key=\"d6\">\n" ^
        "        <y:ShapeNode>\n" ^
        "          <y:Geometry x=\"10.0\" y=\"20.0\" width=\"80.0\" height=\"40.0\"/>\n" ^
        "          <y:NodeLabel>Alpha</y:NodeLabel>\n" ^
        "        </y:ShapeNode>\n" ^
        "      </data>\n" ^
        "      <port name=\"pNorth\"/>\n" ^
        "    </node>\n" ^
        "    <node id=\"n1\">\n" ^
        "      <data key=\"d1\">7</data>\n" ^
        "      <port name=\"pSouth\"/>\n" ^
        "    </node>\n" ^
        "    <edge id=\"e0\" source=\"n0\" target=\"n1\" sourceport=\"pNorth\" targetport=\"pSouth\">\n" ^
        "      <data key=\"d2\">3.5</data>\n" ^
        "    </edge>\n" ^
        "  </graph>\n" ^
        "</graphml>"
      val doc = GraphMl.decode xml
      val keys = #keys doc
      val {graph, hierarchy, ...} = GraphMl.toGraph doc
      val n0 = Graph.nodeLabel (graph, 0)
      val n1 = Graph.nodeLabel (graph, 1)
      val e0 = Graph.edgeData (graph, 0)
      val yData = GraphMl.resolveData keys (#data n0) "d6"
      val hasYShape =
        case yData of
          SOME (GraphMl.DataXml nodes) =>
            List.exists (fn GraphMl.ExtElem el => #localName el = "ShapeNode" | _ => false) nodes
        | _ => false
      val rtXml = GraphMl.encode doc
      val doc2 = GraphMl.decode rtXml
      val {graph = graph2, ...} = GraphMl.toGraph doc2
    in
      check ("5 keys parsed", length keys = 5);
      check ("n0 explicit label", GraphMl.getString keys (#data n0) "d0" = SOME "Alpha");
      check ("n0 default rank=42", GraphMl.getInt keys (#data n0) "d1" = SOME 42);
      check ("n0 active=true", GraphMl.getBool keys (#data n0) "d3" = SOME true);
      check ("n1 default label=unnamed", GraphMl.getString keys (#data n1) "d0" = SOME "unnamed");
      check ("n1 explicit rank=7", GraphMl.getInt keys (#data n1) "d1" = SOME 7);
      check ("e0 weight=3.5",
        case GraphMl.getReal keys (#data e0) "d2" of
          SOME w => approx (1.0e~12, w, 3.5)
        | NONE => false);
      check ("ports preserved", length (#ports n0) = 1 andalso #name (hd (#ports n0)) = "pNorth");
      check ("edge ports preserved", #srcPort e0 = SOME "pNorth" andalso #dstPort e0 = SOME "pSouth");
      check ("yFiles ShapeNode preserved as native ext_node", hasYShape);
      check ("flat hierarchy has 1 cluster", GraphHierarchy.clusterCount hierarchy = 1);
      check ("encode -> decode roundtrip preserves graph",
        Graph.nodeCount graph2 = 2 andalso Graph.edgeCount graph2 = 1)
    end

  fun testNestedHierarchyAndHyperedges () =
    let
      val xml =
        "<graphml xmlns=\"http://graphml.graphdrawing.org/xmlns\">\n" ^
        "  <graph id=\"root\" edgedefault=\"undirected\">\n" ^
        "    <node id=\"outer\">\n" ^
        "      <graph id=\"sub1\" edgedefault=\"undirected\">\n" ^
        "        <node id=\"a\"/>\n" ^
        "        <node id=\"b\">\n" ^
        "          <graph id=\"sub2\" edgedefault=\"undirected\">\n" ^
        "            <node id=\"c\"/>\n" ^
        "          </graph>\n" ^
        "        </node>\n" ^
        "      </graph>\n" ^
        "    </node>\n" ^
        "    <node id=\"d\"/>\n" ^
        "    <edge source=\"a\" target=\"c\"/>\n" ^
        "    <edge source=\"c\" target=\"d\" directed=\"true\"/>\n" ^
        "    <hyperedge id=\"he1\">\n" ^
        "      <endpoint node=\"a\"/>\n" ^
        "      <endpoint node=\"b\"/>\n" ^
        "      <endpoint node=\"d\"/>\n" ^
        "    </hyperedge>\n" ^
        "  </graph>\n" ^
        "</graphml>"
      val doc = GraphMl.decode xml
      val {graph, hierarchy, clusterMap, hyperedges, ...} = GraphMl.toGraph doc
      val hg = GraphMl.toHypergraph doc
      val docOut = GraphMl.fromGraph {id = SOME "root", keys = [], graph = graph, hierarchy = SOME hierarchy}
      val docOut2 = GraphMl.decode (GraphMl.encodePretty 80 docOut)
      val {graph = g2, hierarchy = h2, ...} = GraphMl.toGraph docOut2
      val docFlat = GraphMl.fromGraph {id = SOME "root", keys = [], graph = graph, hierarchy = NONE}
      val {graph = gFlat, ...} = GraphMl.toGraph (GraphMl.decode (GraphMl.encode docFlat))
    in
      check ("5 nodes across nested graphs", Graph.nodeCount graph = 5);
      check ("mixed directionality detected", Graph.direction graph = GraphCsr.Mixed);
      check ("3 clusters (root, sub1, sub2)", GraphHierarchy.clusterCount hierarchy = 3 andalso length clusterMap = 3);
      check ("1 hyperedge parsed", length hyperedges = 1);
      check ("GraphHyper has 5 nodes, 1 hyperedge",
        GraphHyper.nodeCount hg = 5 andalso GraphHyper.hyperedgeCount hg = 1);
      check ("fromGraph flat roundtrip preserves exact 5 nodes, 2 edges",
        Graph.nodeCount gFlat = 5 andalso Graph.edgeCount gFlat = 2);
      check ("fromGraph hierarchical roundtrip preserves edges and 3 clusters",
        Graph.nodeCount g2 >= 5 andalso Graph.edgeCount g2 = 2
        andalso GraphHierarchy.clusterCount h2 = 3)
    end

  fun testValidationErrors () =
    let
      val badEdge =
        "<graphml><graph edgedefault=\"directed\"><node id=\"a\"/><edge source=\"a\" target=\"missing\"/></graph></graphml>"
      val dupNode =
        "<graphml><graph edgedefault=\"directed\"><node id=\"a\"/><node id=\"a\"/></graph></graphml>"
      fun raisesCode (expected : GraphIoError.error_code) f =
        (ignore (f ()); false)
        handle GraphIoError.GraphIoError {code, ...} => code = expected
             | _ => false
    in
      check ("unknown edge target raises ValidationError",
        raisesCode GraphIoError.ValidationError (fn () => GraphMl.toGraph (GraphMl.decode badEdge)));
      check ("duplicate node id raises ValidationError",
        raisesCode GraphIoError.ValidationError (fn () => GraphMl.toGraph (GraphMl.decode dupNode)))
    end

  fun testAuditRegressions () =
    let
      (* 1. Forward edge reference from first compound subgraph to sibling subgraph *)
      val fwdXml =
        "<graphml xmlns=\"http://graphml.graphdrawing.org/xmlns\">\n" ^
        "  <graph id=\"G\" edgedefault=\"directed\">\n" ^
        "    <node id=\"c1\"><graph id=\"g1\" edgedefault=\"directed\">\n" ^
        "      <node id=\"a\"/>\n" ^
        "      <edge source=\"a\" target=\"b\"/>\n" ^
        "    </graph></node>\n" ^
        "    <node id=\"c2\"><graph id=\"g2\" edgedefault=\"directed\">\n" ^
        "      <node id=\"b\"/>\n" ^
        "    </graph></node>\n" ^
        "  </graph>\n" ^
        "</graphml>"
      val {graph = fwdG, ...} = GraphMl.toGraph (GraphMl.decode fwdXml)

      (* 2. 0-edge undirected graph preserves Undirected direction *)
      val emptyUndirXml =
        "<graphml><graph edgedefault=\"undirected\"><node id=\"a\"/><node id=\"b\"/>" ^
        "<hyperedge><endpoint node=\"a\"/><endpoint node=\"b\"/></hyperedge></graph></graphml>"
      val emptyUndirDoc = GraphMl.decode emptyUndirXml
      val {graph = uG, ...} = GraphMl.toGraph emptyUndirDoc
      val uHg = GraphMl.toHypergraph emptyUndirDoc

      (* 3. Strict getInt/getReal/getBool on negative ASCII, whitespace, overflow, trailing junk *)
      val entries = [
        {key = "negI", value = GraphMl.DataText "  -42  "},
        {key = "junkI", value = GraphMl.DataText "42abc"},
        {key = "bigI", value = GraphMl.DataText "999999999999999999999999999999"},
        {key = "negR", value = GraphMl.DataText " -3.5e-2 "},
        {key = "junkR", value = GraphMl.DataText "3.14xyz"},
        {key = "wsB", value = GraphMl.DataText " true "}
      ]

      (* 4. fromGraph avoids cluster_1 id collision *)
      val collideG = Graph.fromEdges GraphCsr.Directed {
        nodes = [
          {mlId = "cluster_1", desc = NONE, data = [], ports = []},
          {mlId = "leaf", desc = NONE, data = [], ports = []}
        ],
        edges = [(0, 1, {mlId = NONE, desc = NONE, srcPort = NONE, dstPort = NONE, data = []})]
      }
      val collideH = GraphHierarchy.fromParentArray {
        clusterCount = 2,
        clusterParents = Vector.fromList [NONE, SOME 0],
        nodeClusters = Vector.fromList [0, 1]
      }
      val collideDoc = GraphMl.fromGraph {id = SOME "G", keys = [], graph = collideG, hierarchy = SOME collideH}
      val {graph = collideRt, ...} = GraphMl.toGraph (GraphMl.decode (GraphMl.encode collideDoc))
    in
      check ("forward edge across sibling compound subgraphs resolves",
        Graph.nodeCount fwdG = 4 andalso Graph.edgeCount fwdG = 1);
      check ("0-edge undirected GraphML preserves Undirected in toGraph and toHypergraph",
        Graph.direction uG = GraphCsr.Undirected
        andalso GraphHyper.direction uHg = GraphHyper.Undirected);
      check ("getInt/getReal/getBool handle negative, whitespace, overflow, and junk strictly",
        GraphMl.getInt [] entries "negI" = SOME ~42
        andalso GraphMl.getInt [] entries "junkI" = NONE
        andalso GraphMl.getInt [] entries "bigI" = NONE
        andalso (case GraphMl.getReal [] entries "negR" of SOME r => approx (1.0e~12, r, ~0.035) | NONE => false)
        andalso not (Option.isSome (GraphMl.getReal [] entries "junkR"))
        andalso GraphMl.getBool [] entries "wsB" = SOME true);
      check ("fromGraph avoids cluster_1 id collision on roundtrip",
        Graph.edgeCount collideRt = 1 andalso Graph.nodeCount collideRt = 3)
    end

  val tests =
    Test.describe "graphio/graphml"
      [Test.it "typed-keys-defaults-yfiles" testTypedKeysDefaultsAndYfiles,
       Test.it "nested-hierarchy-hyperedges" testNestedHierarchyAndHyperedges,
       Test.it "validation-errors" testValidationErrors,
       Test.it "audit-regressions" testAuditRegressions]
end

structure GraphMlTestsMain =
  Main (struct val name = "graphio/graphml" val tests = GraphMlTests.tests end)
val () = GraphMlTestsMain.main ()
