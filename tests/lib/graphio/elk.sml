(* libraries: test/unit graphio graph collections *)
(* Unit tests for ElkIo: ELK JSON and ELKT text DSL parsing, emission,
   ports, sections, bendPoints, junctionPoints, and compound hierarchy. *)
structure ElkIoTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun testElkJson () =
    let
      val json =
        "{\n" ^
        "  \"id\": \"root\",\n" ^
        "  \"layoutOptions\": {\"elk.algorithm\": \"layered\", \"elk.direction\": \"RIGHT\"},\n" ^
        "  \"children\": [\n" ^
        "    {\n" ^
        "      \"id\": \"n1\", \"x\": 10, \"y\": 20, \"width\": 60, \"height\": 40,\n" ^
        "      \"labels\": [{\"text\": \"Node 1\"}],\n" ^
        "      \"ports\": [{\"id\": \"p1\", \"x\": 60, \"y\": 20}],\n" ^
        "      \"customProp\": {\"nested\": [1, true]}\n" ^
        "    },\n" ^
        "    {\n" ^
        "      \"id\": \"grp\",\n" ^
        "      \"children\": [\n" ^
        "        {\"id\": \"n2\", \"ports\": [{\"id\": \"p2\"}]}\n" ^
        "      ]\n" ^
        "    }\n" ^
        "  ],\n" ^
        "  \"edges\": [\n" ^
        "    {\n" ^
        "      \"id\": \"e1\",\n" ^
        "      \"sources\": [\"p1\"],\n" ^
        "      \"targets\": [\"p2\"],\n" ^
        "      \"sections\": [{\n" ^
        "        \"id\": \"s1\",\n" ^
        "        \"startPoint\": {\"x\": 70, \"y\": 40},\n" ^
        "        \"bendPoints\": [{\"x\": 100, \"y\": 40}, {\"x\": 100, \"y\": 80}],\n" ^
        "        \"endPoint\": {\"x\": 130, \"y\": 80}\n" ^
        "      }],\n" ^
        "      \"junctionPoints\": [{\"x\": 100, \"y\": 40}]\n" ^
        "    }\n" ^
        "  ]\n" ^
        "}"
      val elk = ElkIo.decodeJson json
      val {graph, hierarchy, nodeIds, portOwners} = ElkIo.toGraph elk
      val ElkIo.ElkNode rootRec = elk
      val ElkIo.ElkNode n1Rec = hd (#children rootRec)
      val e1 = Graph.edgeData (graph, 0)
      val rtJson = ElkIo.encodeJsonPretty 80 elk
      val elk2 = ElkIo.decodeJson rtJson
      val {graph = g2, ...} = ElkIo.toGraph elk2
    in
      check ("3 nodes (n1, grp, n2) and 1 port-resolved edge",
        Graph.nodeCount graph = 3 andalso Graph.edgeCount graph = 1 andalso length nodeIds = 3);
      check ("portOwners maps p1->n1, p2->n2", length portOwners = 2);
      check ("compound hierarchy has 2 clusters (root + grp)",
        GraphHierarchy.clusterCount hierarchy = 2);
      check ("edge connects n1 (0) to n2 (2)",
        Graph.edgeEndpoints (graph, 0) = (0, 2));
      check ("edge section has 2 bendPoints and 1 junctionPoint",
        length (#sections e1) = 1
        andalso length (#bendPoints (hd (#sections e1))) = 2
        andalso length (#junctionPoints e1) = 1);
      check ("customProp preserved as native ext_json",
        case #properties n1Rec of
          [("customProp", ElkIo.JsonObject [("nested", ElkIo.JsonArray _)])] => true
        | _ => false);
      check ("ELK JSON roundtrip preserves graph",
        Graph.nodeCount g2 = 3 andalso Graph.edgeCount g2 = 1)
    end

  fun testElktDsl () =
    let
      val elkt =
        "// ELKT sample\n" ^
        "algorithm: layered\n" ^
        "elk.direction: DOWN\n" ^
        "node n1 {\n" ^
        "  layout [ position: 10, 20 size: 50, 30 ]\n" ^
        "  label \"Alpha\"\n" ^
        "  port pOut\n" ^
        "}\n" ^
        "node n2 {\n" ^
        "  port pIn\n" ^
        "}\n" ^
        "edge e0: n1.pOut -> n2.pIn {\n" ^
        "  layout [\n" ^
        "    section s0 [ start: 35, 50 bends: 35, 70 | 60, 70 end: 60, 90 ]\n" ^
        "    junctionPoints: 35, 70\n" ^
        "  ]\n" ^
        "}\n"
      val elk = ElkIo.decodeElkt elkt
      val {graph, ...} = ElkIo.toGraph elk
      val emitted = ElkIo.encodeElkt elk
      val elk2 = ElkIo.decodeElkt emitted
      val {graph = g2, ...} = ElkIo.toGraph elk2
      val e0 = Graph.edgeData (g2, 0)
    in
      check ("ELKT parsed 2 nodes and 1 edge",
        Graph.nodeCount graph = 2 andalso Graph.edgeCount graph = 1);
      check ("ELKT encodeElkt -> decodeElkt roundtrip",
        Graph.nodeCount g2 = 2 andalso Graph.edgeCount g2 = 1
        andalso length (#sections e0) = 1
        andalso length (#bendPoints (hd (#sections e0))) = 2
        andalso length (#junctionPoints e0) = 1
        andalso approx (1.0e~12, #x (hd (#junctionPoints e0)), 35.0))
    end

  fun testAuditRegressions () =
    let
      fun raisesCode (expected : GraphIoError.error_code) f =
        (ignore (f ()); false)
        handle GraphIoError.GraphIoError {code, ...} => code = expected
             | _ => false

      (* 1. ELKT arrow without spaces and duplicate port names across nodes *)
      val noSpaceElkt =
        "node n1 { port out }\n" ^
        "node n2 { port out }\n" ^
        "edge e0: n1.out->n2.out\n"
      val {graph = nsG, ...} = ElkIo.toGraph (ElkIo.decodeElkt noSpaceElkt)

      (* 2. Unknown qualified port rejected with ValidationError *)
      val badPortElkt = "node n1 { port p1 }\nnode n2\nedge n1.NONEXISTENT -> n2\n"

      (* 3. Reserved/special ELKT layoutOption key roundtrip *)
      val optNode = ElkIo.ElkNode {
        id = "root", x = NONE, y = NONE, width = NONE, height = NONE,
        labels = [], ports = [], children = [], edges = [],
        layoutOptions = [("node", "v1"), ("bad key: {", "a } b")],
        properties = []
      }
      val ElkIo.ElkNode optRt = ElkIo.decodeElkt (ElkIo.encodeElkt optNode)

      (* 4. Non-finite real in encodeJson raises ValidationError *)
      val nanNode = ElkIo.ElkNode {
        id = "root", x = SOME (0.0 / 0.0), y = NONE, width = NONE, height = NONE,
        labels = [], ports = [], children = [], edges = [],
        layoutOptions = [], properties = []
      }
    in
      check ("ELKT no-space arrow & same-named ports resolve to distinct endpoints (0, 1)",
        Graph.nodeCount nsG = 2 andalso Graph.edgeCount nsG = 1
        andalso Graph.edgeEndpoints (nsG, 0) = (0, 1));
      check ("unknown qualified port n1.NONEXISTENT rejected with ValidationError",
        raisesCode GraphIoError.ValidationError (fn () => ElkIo.toGraph (ElkIo.decodeElkt badPortElkt)));
      check ("ELKT reserved/special option keys quote and roundtrip cleanly",
        #layoutOptions optRt = [("node", "v1"), ("bad key: {", "a } b")]);
      check ("ELKT rejects trailing junk in numeric coordinates",
        raisesCode GraphIoError.SyntaxError (fn () =>
          ElkIo.decodeElkt "node n1 { layout [ position: 10abc, 20 ] }"));
      check ("encodeJson rejects NaN with ValidationError",
        raisesCode GraphIoError.ValidationError (fn () => ElkIo.encodeJson nanNode))
    end

  val tests =
    Test.describe "graphio/elk"
      [Test.it "elk-json" testElkJson,
       Test.it "elkt-dsl" testElktDsl,
       Test.it "audit-regressions" testAuditRegressions]
end

structure ElkIoTestsMain =
  Main (struct val name = "graphio/elk" val tests = ElkIoTests.tests end)
val () = ElkIoTestsMain.main ()
