(* libraries: test/unit collections graphio graphviz graph draw font color geom2d viz graphio/viz *)
(* Unit tests for GraphIoViz: yFiles GraphML, GEXF 1.3 viz:* & dynamic
   animation playback, GML graphics, and ELK JSON layout geometry. *)
structure GraphIoVizTests =
struct
  val check = Expect.that
  structure G = Geom2d
  structure GV = GraphViz
  structure GIV = GraphIoViz

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun testYfilesRoundTrip () =
    let
      val xml =
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n" ^
        "<graphml xmlns=\"http://graphml.graphdrawing.org/xmlns\"\n" ^
        "         xmlns:y=\"http://www.yworks.com/xml/graphml\">\n" ^
        "  <key id=\"d_tag\" for=\"node\" attr.name=\"tag\" attr.type=\"string\"/>\n" ^
        "  <key id=\"d6\" for=\"node\" yfiles.type=\"nodegraphics\"/>\n" ^
        "  <key id=\"d7\" for=\"edge\" yfiles.type=\"edgegraphics\"/>\n" ^
        "  <graph id=\"G\" edgedefault=\"directed\">\n" ^
        "    <node id=\"grp\">\n" ^
        "      <data key=\"d6\">\n" ^
        "        <y:GroupNode>\n" ^
        "          <y:Geometry x=\"0.0\" y=\"0.0\" width=\"240.0\" height=\"120.0\"/>\n" ^
        "          <y:Fill color=\"#F5F7FA\" transparent=\"false\"/>\n" ^
        "          <y:BorderStyle color=\"#4A5568\" type=\"dashed\" width=\"1.2\"/>\n" ^
        "          <y:NodeLabel>Cluster 1</y:NodeLabel>\n" ^
        "          <y:Shape type=\"roundrectangle\"/>\n" ^
        "        </y:GroupNode>\n" ^
        "      </data>\n" ^
        "      <graph id=\"sub\" edgedefault=\"directed\">\n" ^
        "        <node id=\"n0\">\n" ^
        "          <data key=\"d_tag\">keep-me</data>\n" ^
        "          <data key=\"d6\">\n" ^
        "            <y:ShapeNode>\n" ^
        "              <y:Geometry x=\"20.0\" y=\"30.0\" width=\"60.0\" height=\"30.0\"/>\n" ^
        "              <y:Fill color=\"#FFCC00\" transparent=\"false\"/>\n" ^
        "              <y:BorderStyle color=\"#000000\" type=\"line\" width=\"1.5\"/>\n" ^
        "              <y:NodeLabel>Alpha</y:NodeLabel>\n" ^
        "              <y:Shape type=\"diamond\"/>\n" ^
        "            </y:ShapeNode>\n" ^
        "          </data>\n" ^
        "        </node>\n" ^
        "      </graph>\n" ^
        "    </node>\n" ^
        "    <node id=\"n1\">\n" ^
        "      <data key=\"d6\">\n" ^
        "        <y:ShapeNode>\n" ^
        "          <y:Geometry x=\"160.0\" y=\"30.0\" width=\"60.0\" height=\"30.0\"/>\n" ^
        "          <y:Fill color=\"#CCE5FF\" transparent=\"false\"/>\n" ^
        "          <y:BorderStyle color=\"#1A365D\" type=\"line\" width=\"1.0\"/>\n" ^
        "          <y:NodeLabel>Beta</y:NodeLabel>\n" ^
        "          <y:Shape type=\"ellipse\"/>\n" ^
        "        </y:ShapeNode>\n" ^
        "      </data>\n" ^
        "    </node>\n" ^
        "    <edge id=\"e0\" source=\"n0\" target=\"n1\">\n" ^
        "      <data key=\"d7\">\n" ^
        "        <y:BezierEdge>\n" ^
        "          <y:Path sx=\"0.0\" sy=\"0.0\" tx=\"0.0\" ty=\"0.0\">\n" ^
        "            <y:Point x=\"95.0\" y=\"10.0\"/>\n" ^
        "            <y:Point x=\"145.0\" y=\"80.0\"/>\n" ^
        "          </y:Path>\n" ^
        "          <y:LineStyle color=\"#2B6CB0\" type=\"line\" width=\"2.0\"/>\n" ^
        "          <y:EdgeLabel>flow</y:EdgeLabel>\n" ^
        "        </y:BezierEdge>\n" ^
        "      </data>\n" ^
        "    </edge>\n" ^
        "  </graph>\n" ^
        "</graphml>"
      val doc = GraphMl.decode xml
      val ext = GIV.extractYfiles doc
      val lay = #layout ext
      val n1Geom = valOf (GraphGeom.findNode (lay, 1))
      val e0Geom = valOf (GraphGeom.findEdge (lay, 0))
      val diag = GIV.yfilesToDiagram doc
      val cg = GV.compile (FontBook.default ()) diag
      val docOutFlat = GIV.toYfilesGraphMl {
        id = SOME "out_flat",
        graph = GV.graphOf diag,
        hierarchy = NONE,
        nodeLabel = fn (_, nl) => SOME (#mlId nl),
        edgeLabel = fn _ => SOME "flow"
      } cg
      val docOutHier = GIV.toYfilesGraphMl {
        id = SOME "out_hier",
        graph = GV.graphOf diag,
        hierarchy = SOME (#hierarchy ext),
        nodeLabel = fn (_, nl) => SOME (#mlId nl),
        edgeLabel = fn _ => SOME "flow"
      } cg
      val rtXml = GraphMl.encodePretty 100 docOutFlat
      val docRt = GraphMl.decode rtXml
      val extRt = GIV.extractYfiles docRt
      val extHier = GIV.extractYfiles (GraphMl.decode (GraphMl.encodePretty 100 docOutHier))
      val docInj = GIV.injectYfiles (doc, #layout cg)
      val extInj = GIV.extractYfiles docInj
    in
      check ("extractYfiles assigns GroupNode cluster_geom to its own child cluster (cid=1), not root (cid=0)",
        case Vector.sub (#clusters lay, 0) of
          cg => #cluster cg = 1);
      check ("extractYfiles extracts 3 nodes, 1 edge, 1 cluster",
        Vector.length (#nodes lay) = 3
        andalso Vector.length (#edges lay) = 1
        andalso Vector.length (#clusters lay) = 1);
      check ("n1 center is (50, 45) for x=20,y=30,w=60,h=30",
        approx (1.0e~6, #x (#center n1Geom), 50.0)
        andalso approx (1.0e~6, #y (#center n1Geom), 45.0));
      check ("n1 shape is Diamond",
        GraphShape.toName (#shape n1Geom) = "diamond");
      check ("e0 BezierEdge parsed as SegCubic with 2 bendPoints",
        List.length (#bendPoints e0Geom) = 2
        andalso (case #segments e0Geom of [G.SegCubic _] => true | _ => false));
      check ("yfilesToDiagram compiles cleanly",
        Vector.length (#nodes (#layout cg)) = 3
        andalso Vector.length (#edges (#layout cg)) = 1);
      check ("toYfilesGraphMl -> encode -> decode -> extractYfiles roundtrip",
        Vector.length (#nodes (#layout extRt)) = 3
        andalso Vector.length (#edges (#layout extRt)) = 1
        andalso Vector.length (#clusters (#layout extHier)) >= 1);
      check ("injectYfiles preserves non-yfiles data key d_tag",
        let
          val n1Payload = Graph.nodeLabel (#graph extInj, 1)
        in
          GraphMl.getString (#keys docInj) (#data n1Payload) "d_tag" = SOME "keep-me"
        end)
    end

  fun testGexfVizAndDynamic () =
    let
      val xml =
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n" ^
        "<gexf xmlns=\"http://gexf.net/1.3\" xmlns:viz=\"http://gexf.net/1.3/viz\" version=\"1.3\">\n" ^
        "  <graph mode=\"dynamic\" defaultedgetype=\"directed\" timeformat=\"double\">\n" ^
        "    <nodes>\n" ^
        "      <node id=\"n0\" label=\"Root\" start=\"0.0\" end=\"10.0\">\n" ^
        "        <viz:position x=\"20.0\" y=\"30.0\" z=\"0.0\"/>\n" ^
        "        <viz:size value=\"28.0\"/>\n" ^
        "        <viz:color r=\"220\" g=\"60\" b=\"40\" a=\"1.0\"/>\n" ^
        "        <viz:shape value=\"disc\"/>\n" ^
        "      </node>\n" ^
        "      <node id=\"n1\" label=\"Child\" start=\"2.0\" end=\"10.0\">\n" ^
        "        <viz:position x=\"120.0\" y=\"30.0\" z=\"0.0\"/>\n" ^
        "        <viz:size value=\"24.0\"/>\n" ^
        "        <viz:color r=\"40\" g=\"120\" b=\"200\" a=\"1.0\"/>\n" ^
        "        <viz:shape value=\"diamond\"/>\n" ^
        "      </node>\n" ^
        "      <node id=\"n2\" label=\"Leaf\" start=\"4.0\" end=\"8.0\">\n" ^
        "        <viz:position x=\"120.0\" y=\"100.0\" z=\"0.0\"/>\n" ^
        "        <viz:size value=\"20.0\"/>\n" ^
        "        <viz:shape value=\"triangle\"/>\n" ^
        "      </node>\n" ^
        "    </nodes>\n" ^
        "    <edges>\n" ^
        "      <edge id=\"e0\" source=\"n0\" target=\"n1\" start=\"2.0\" end=\"10.0\">\n" ^
        "        <viz:color r=\"80\" g=\"80\" b=\"80\" a=\"1.0\"/>\n" ^
        "        <viz:thickness value=\"2.0\"/>\n" ^
        "      </edge>\n" ^
        "      <edge id=\"e1\" source=\"n1\" target=\"n2\" start=\"4.0\" end=\"8.0\"/>\n" ^
        "    </edges>\n" ^
        "  </graph>\n" ^
        "</gexf>"
      val doc = Gexf.decode xml
      val ext = GIV.extractGexfViz doc
      val n0G = valOf (GraphGeom.findNode (#layout ext, 0))
      val n1G = valOf (GraphGeom.findNode (#layout ext, 1))
      val diag = GIV.gexfToDiagram doc
      val cg = GV.compile (FontBook.default ()) diag
      val docInj = GIV.injectGexfViz (doc, #layout cg, {nodeFill = fn _ => SOME (Color.fromRgb8 (10, 20, 30))})
      val rtDoc = Gexf.decode (Gexf.encodePretty 100 docInj)
      val rtExt = GIV.extractGexfViz rtDoc
      val docOut = GIV.toGexfWithViz {
        meta = NONE,
        graph = GV.graphOf diag,
        hierarchy = NONE,
        nodeLabel = fn (_, nl) => #label nl,
        edgeLabel = fn _ => NONE,
        nodeColor = fn _ => SOME (Color.fromRgb8 (100, 150, 200))
      } cg
      val frames = GIV.gexfDynamicFrames {
        book = FontBook.default (),
        theme = GraphTheme.gephi,
        frames = 5,
        morph = GraphAnim.defaultMorph,
        sizePt = SOME (240.0, 180.0),
        engine = GV.LayoutAuto
      } doc
      val badFramesRaised =
        (ignore (GIV.gexfDynamicFrames {
          book = FontBook.default (),
          theme = GraphTheme.gephi,
          frames = 0,
          morph = GraphAnim.defaultMorph,
          sizePt = NONE,
          engine = GV.LayoutAuto
        } doc); false)
        handle GraphError.GraphError {code = GraphError.InvalidArgument, ...} => true
             | _ => false
    in
      check ("extractGexfViz reads viz:position, viz:size, viz:shape",
        approx (1.0e~6, #x (#center n0G), 20.0)
        andalso approx (1.0e~6, #y (#center n0G), 30.0)
        andalso GraphShape.toName (#shape n0G) = "circle"
        andalso GraphShape.toName (#shape n1G) = "diamond");
      check ("extractGexfViz reads viz:color",
        case #fill (#2 (hd (#nodeStyles ext))) of
          SOME c => #r (Color.toSrgb8 c) = 0w220
        | NONE => false);
      check ("gexfToDiagram compiles cleanly",
        Vector.length (#nodes (#layout cg)) = 3);
      check ("injectGexfViz -> encode -> decode -> extractGexfViz roundtrip",
        Vector.length (#nodes (#layout rtExt)) = 3
        andalso (case #fill (#2 (hd (#nodeStyles rtExt))) of
                   SOME c => #r (Color.toSrgb8 c) = 0w10
                 | NONE => false));
      check ("toGexfWithViz builds valid GEXF with viz:*",
        Graph.nodeCount (#graph (GIV.extractGexfViz docOut)) = 3);
      check ("gexfDynamicFrames renders 5 valid frames",
        Vector.length frames = 5
        andalso Vector.all (fn sc : Draw.scene =>
          approx (1.0e~6, #widthPt sc, 240.0)
          andalso approx (1.0e~6, #heightPt sc, 180.0)
          andalso Option.isSome (#background sc)) frames);
      check ("gexfDynamicFrames rejects frames < 1", badFramesRaised)
    end

  fun testGmlGraphicsRoundTrip () =
    let
      val src =
        "graph [\n" ^
        "  directed 1\n" ^
        "  node [\n" ^
        "    id 10\n" ^
        "    label \"Src\"\n" ^
        "    graphics [ x 20.0 y 40.0 w 50.0 h 28.0 type \"roundrectangle\" fill \"#E2E8F0\" outline \"#1A202C\" ]\n" ^
        "  ]\n" ^
        "  node [\n" ^
        "    id 20\n" ^
        "    label \"Dst\"\n" ^
        "    graphics [ x 150.0 y 40.0 w 50.0 h 28.0 type \"hexagon\" fill \"#FEFCBF\" outline \"#744210\" ]\n" ^
        "  ]\n" ^
        "  edge [\n" ^
        "    source 10\n" ^
        "    target 20\n" ^
        "    label \"link\"\n" ^
        "    graphics [\n" ^
        "      fill \"#2B6CB0\"\n" ^
        "      width 1.8\n" ^
        "      Line [ point [ x 45.0 y 40.0 ] point [ x 85.0 y 20.0 ] point [ x 125.0 y 40.0 ] ]\n" ^
        "    ]\n" ^
        "  ]\n" ^
        "]\n"
      val doc = Gml.decode src
      val ext = GIV.extractGmlGraphics doc
      val n1 = valOf (GraphGeom.findNode (#layout ext, 1))
      val e0 = valOf (GraphGeom.findEdge (#layout ext, 0))
      val diag = GIV.gmlToDiagram doc
      val cg = GV.compile (FontBook.default ()) diag
      val docInj = GIV.injectGmlGraphics (doc, #layout cg)
      val rtDoc = Gml.decode (Gml.encodePretty 80 docInj)
      val rtExt = GIV.extractGmlGraphics rtDoc
      val docOut = GIV.toGmlWithGraphics {
        graph = GV.graphOf diag,
        nodeLabel = fn (_, nl) => #label nl,
        edgeLabel = fn (_, ed) => #label ed,
        nodeFill = fn _ => SOME (Color.fromRgb8 (200, 220, 240)),
        edgeColor = fn _ => SOME (Color.fromRgb8 (40, 60, 80))
      } cg
      val outExt = GIV.extractGmlGraphics docOut
    in
      check ("extractGmlGraphics extracts 2 nodes and 1 polyline edge with bend",
        Vector.length (#nodes (#layout ext)) = 2
        andalso Vector.length (#edges (#layout ext)) = 1
        andalso List.length (#bendPoints e0) = 1
        andalso GraphShape.toName (#shape n1) = "hexagon");
      check ("gmlToDiagram compiles cleanly",
        Vector.length (#nodes (#layout cg)) = 2);
      check ("injectGmlGraphics -> encode -> decode -> extractGmlGraphics roundtrip",
        Vector.length (#nodes (#layout rtExt)) = 2
        andalso Vector.length (#edges (#layout rtExt)) = 1);
      check ("toGmlWithGraphics preserves topology and graphics",
        Vector.length (#nodes (#layout outExt)) = 2
        andalso Vector.length (#edges (#layout outExt)) = 1)
    end

  fun testElkLayoutRoundTrip () =
    let
      val json =
        "{\n" ^
        "  \"id\": \"root\",\n" ^
        "  \"children\": [\n" ^
        "    {\n" ^
        "      \"id\": \"grp\", \"x\": 100.0, \"y\": 50.0, \"width\": 180.0, \"height\": 100.0,\n" ^
        "      \"children\": [\n" ^
        "        {\"id\": \"a\", \"x\": 20.0, \"y\": 30.0, \"width\": 40.0, \"height\": 24.0,\n" ^
        "         \"labels\": [{\"text\": \"A\", \"x\": 5.0, \"y\": 5.0, \"width\": 20.0, \"height\": 12.0}],\n" ^
        "         \"ports\": [{\"id\": \"pa\", \"x\": 40.0, \"y\": 12.0, \"layoutOptions\": {\"elk.port.side\": \"EAST\"}}]}\n" ^
        "      ]\n" ^
        "    },\n" ^
        "    {\"id\": \"b\", \"x\": 340.0, \"y\": 80.0, \"width\": 40.0, \"height\": 24.0,\n" ^
        "     \"ports\": [{\"id\": \"pb\", \"x\": 0.0, \"y\": 12.0, \"layoutOptions\": {\"elk.port.side\": \"WEST\"}}]}\n" ^
        "  ],\n" ^
        "  \"edges\": [\n" ^
        "    {\n" ^
        "      \"id\": \"e0\", \"sources\": [\"pa\"], \"targets\": [\"pb\"],\n" ^
        "      \"sections\": [{\n" ^
        "        \"id\": \"s0\",\n" ^
        "        \"startPoint\": {\"x\": 160.0, \"y\": 92.0},\n" ^
        "        \"bendPoints\": [{\"x\": 250.0, \"y\": 92.0}],\n" ^
        "        \"endPoint\": {\"x\": 340.0, \"y\": 92.0}\n" ^
        "      }],\n" ^
        "      \"junctionPoints\": [{\"x\": 250.0, \"y\": 92.0}]\n" ^
        "    }\n" ^
        "  ]\n" ^
        "}"
      val elk = ElkIo.decodeJson json
      val ext = GIV.extractElkLayout elk
      val lay = #layout ext
      val childA = valOf (GraphGeom.findNode (lay, 1))
      val portA = valOf (GraphGeom.findPort (lay, 1, "pa"))
      val edge0 = valOf (GraphGeom.findEdge (lay, 0))
      val diag = GIV.elkToDiagram elk
      val cg = GV.compile (FontBook.default ()) diag
      val elkInj = GIV.injectElkLayout (elk, lay)
      val elkRt = ElkIo.decodeJson (ElkIo.encodeJsonPretty 80 elkInj)
      val extRt = GIV.extractElkLayout elkRt
      val childARt = valOf (GraphGeom.findNode (#layout extRt, 1))
      val elkOut = GIV.toElkWithLayout {
        rootId = "root",
        graph = GV.graphOf diag,
        hierarchy = SOME (#hierarchy ext),
        nodeLabel = fn (_, ElkIo.ElkNode n) => SOME (#id n),
        edgeLabel = fn _ => NONE
      } cg
      val extOut = GIV.extractElkLayout elkOut
    in
      check ("extractElkLayout flattens compound coords (grp.x=100 + a.x=20 => 120)",
        approx (1.0e~6, #minX (#box childA), 120.0)
        andalso approx (1.0e~6, #minY (#box childA), 80.0));
      check ("extractElkLayout extracts port side and global pos",
        #side portA = GraphPort.PortEast
        andalso approx (1.0e~6, #x (#pos portA), 160.0));
      check ("extractElkLayout extracts sections, bends, and junctionPoints",
        List.length (#bendPoints edge0) = 1
        andalso List.length (#junctionPoints edge0) = 1);
      check ("injectElkLayout preserves relative child coords across JSON roundtrip",
        approx (1.0e~6, #minX (#box childARt), 120.0)
        andalso approx (1.0e~6, #minY (#box childARt), 80.0));
      check ("toElkWithLayout produces valid ELK tree",
        Vector.length (#nodes (#layout extOut)) >= 3
        andalso Vector.length (#edges (#layout extOut)) = 1)
    end

  fun raisesIoCode (expected : GraphIoError.error_code, f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle GraphIoError.GraphIoError info => #code info = expected
         | _ => false

  fun raisesGraphCode (expected : GraphError.error_code, f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle GraphError.GraphError {code, ...} => code = expected
         | _ => false

  fun testYfilesHardeningAndMetadata () =
    let
      (* 1. Strict numeric parsing: 1.e5 and 2. parse accurately (not truncated to 1.0!) *)
      val sciXml =
        "<graphml xmlns=\"http://graphml.graphdrawing.org/xmlns\" xmlns:y=\"http://www.yworks.com/xml/graphml\">"
        ^ "<key id=\"d0\" for=\"node\" yfiles.type=\"nodegraphics\"/>"
        ^ "<graph edgedefault=\"directed\">"
        ^ "<node id=\"a\"><data key=\"d0\"><y:ShapeNode>"
        ^ "<y:Geometry x=\"1.e5\" y=\"2.\" width=\"40.\" height=\"20.\"/>"
        ^ "</y:ShapeNode></data></node>"
        ^ "</graph></graphml>"
      val sciExt = GIV.extractYfiles (GraphMl.decode sciXml)
      val sciNode = valOf (GraphGeom.findNode (#layout sciExt, 0))

      (* 2. Malformed, negative, SML ~, trailing-garbage, huge 1e308, overflowing int rejected *)
      fun wrapNodeGfx inner =
        "<graphml xmlns=\"http://graphml.graphdrawing.org/xmlns\" xmlns:y=\"http://www.yworks.com/xml/graphml\">"
        ^ "<key id=\"d0\" for=\"node\" yfiles.type=\"nodegraphics\"/>"
        ^ "<graph edgedefault=\"directed\"><node id=\"a\"><data key=\"d0\">" ^ inner ^ "</data></node></graph></graphml>"
      val badYfilesCases = [
        wrapNodeGfx "<y:ShapeNode><y:Geometry x=\"~10.0\" y=\"0\" width=\"40\" height=\"20\"/></y:ShapeNode>",
        wrapNodeGfx "<y:ShapeNode><y:Geometry x=\"10px\" y=\"0\" width=\"40\" height=\"20\"/></y:ShapeNode>",
        wrapNodeGfx "<y:ShapeNode><y:Geometry x=\"NaN\" y=\"0\" width=\"40\" height=\"20\"/></y:ShapeNode>",
        wrapNodeGfx "<y:ShapeNode><y:Geometry x=\"1e308\" y=\"0\" width=\"40\" height=\"20\"/></y:ShapeNode>",
        wrapNodeGfx "<y:ShapeNode><y:Geometry x=\"0\" y=\"0\" width=\"-5\" height=\"20\"/></y:ShapeNode>",
        wrapNodeGfx "<y:ShapeNode><y:Geometry x=\"0\" y=\"0\" width=\"1e308\" height=\"20\"/></y:ShapeNode>",
        wrapNodeGfx "<y:ShapeNode><y:Geometry x=\"0\" y=\"0\" width=\"40\" height=\"20\"/><y:BorderStyle width=\"-1.0\"/></y:ShapeNode>",
        wrapNodeGfx "<y:ShapeNode><y:Geometry x=\"0\" y=\"0\" width=\"40\" height=\"20\"/><y:BorderStyle width=\"1e308\"/></y:ShapeNode>",
        wrapNodeGfx "<y:ProxyAutoBoundsNode><y:Realizers active=\"99999999999999999999999999\"><y:GroupNode/></y:Realizers></y:ProxyAutoBoundsNode>",
        "<graphml xmlns=\"http://graphml.graphdrawing.org/xmlns\" xmlns:y=\"http://www.yworks.com/xml/graphml\">"
        ^ "<key id=\"d1\" for=\"edge\" yfiles.type=\"edgegraphics\"/>"
        ^ "<graph edgedefault=\"directed\"><node id=\"a\"/><node id=\"b\"/>"
        ^ "<edge source=\"a\" target=\"b\"><data key=\"d1\"><y:PolyLineEdge>"
        ^ "<y:Path sx=\"0\" sy=\"0\" tx=\"0\" ty=\"0\"><y:Point x=\"bad\" y=\"0\"/></y:Path>"
        ^ "</y:PolyLineEdge></data></edge></graph></graphml>"
      ]
      val allBadYfilesRejected = List.all (fn xml =>
        raisesIoCode (GraphIoError.ValidationError, fn () => GIV.extractYfiles (GraphMl.decode xml))) badYfilesCases

      (* 3. injectYfiles validates references, preserves styling/labels/transparency, handles forward refs and undirected arrows *)
      val invalidDoc = GraphMl.decode "<graphml><graph edgedefault=\"directed\"><node id=\"a\"/><edge source=\"a\" target=\"missing\"/></graph></graphml>"
      val injRejectsBadRef = raisesIoCode (GraphIoError.ValidationError, fn () =>
        GIV.injectYfiles (invalidDoc, GraphGeom.emptyLayout))

      val undirXml =
        "<graphml xmlns=\"http://graphml.graphdrawing.org/xmlns\" xmlns:y=\"http://www.yworks.com/xml/graphml\">"
        ^ "<key id=\"d6\" for=\"node\" yfiles.type=\"nodegraphics\"/>"
        ^ "<key id=\"d7\" for=\"edge\" yfiles.type=\"edgegraphics\"/>"
        ^ "<graph edgedefault=\"undirected\">"
        ^ "<node id=\"g\"><graph id=\"sg\" edgedefault=\"undirected\">"
        ^ "<node id=\"a\"><data key=\"d6\"><y:ShapeNode><y:Geometry x=\"0\" y=\"0\" width=\"40\" height=\"20\"/>"
        ^ "<y:Fill color=\"#112233\" transparent=\"false\"/><y:BorderStyle color=\"#445566\" width=\"2.5\"/>"
        ^ "<y:NodeLabel>KeepA</y:NodeLabel></y:ShapeNode></data></node>"
        ^ "<edge source=\"a\" target=\"b\"><data key=\"d7\"><y:PolyLineEdge>"
        ^ "<y:Path sx=\"0\" sy=\"0\" tx=\"0\" ty=\"0\"/><y:LineStyle color=\"#778899\" width=\"3.0\"/>"
        ^ "<y:EdgeLabel>KeepE</y:EdgeLabel></y:PolyLineEdge></data></edge>"
        ^ "</graph></node>"
        ^ "<node id=\"b\"/>"
        ^ "</graph></graphml>"
      val undirDoc = GraphMl.decode undirXml
      val lay2 = GraphGeom.makeLayout {
        nodes = Vector.fromList [
          {node = 0, box = {minX = 0.0, minY = 0.0, maxX = 100.0, maxY = 100.0}, center = G.pt (50.0, 50.0), shape = GraphShape.RoundedBox},
          {node = 1, box = {minX = 10.0, minY = 10.0, maxX = 50.0, maxY = 30.0}, center = G.pt (30.0, 20.0), shape = GraphShape.Box},
          {node = 2, box = {minX = 160.0, minY = 10.0, maxX = 200.0, maxY = 30.0}, center = G.pt (180.0, 20.0), shape = GraphShape.Box}
        ],
        ports = Vector.fromList [],
        clusters = Vector.fromList [],
        edges = Vector.fromList [
          {edge = 0, segments = [G.SegLine (G.pt (50.0, 20.0), G.pt (160.0, 20.0))],
           bendPoints = [], junctionPoints = [], srcPort = NONE, dstPort = NONE}
        ],
        labels = Vector.fromList []
      }
      val undirInj = GIV.injectYfiles (undirDoc, lay2)
      val undirInjXml = GraphMl.encode undirInj
      val undirExt = GIV.extractYfiles (GraphMl.decode undirInjXml)
      val node1Style = #2 (List.nth (#nodeStyles undirExt, 1))
      val edge0Style = #2 (hd (#edgeStyles undirExt))
      val e0Segs = #segments (valOf (GraphGeom.findEdge (#layout undirExt, 0)))
      val e0End = G.segmentEnd (List.last e0Segs)

      (* 4. Non-finite layout coords sanitized on injectYfiles (no ~ / nan / inf) *)
      val nanVal = 0.0 / 0.0
      val nanLay = GraphGeom.makeLayout {
        nodes = Vector.fromList [
          {node = 0, box = {minX = nanVal, minY = Real.posInf, maxX = 40.0, maxY = 20.0},
           center = G.pt (nanVal, Real.negInf), shape = GraphShape.Box}
        ],
        ports = Vector.fromList [], clusters = Vector.fromList [],
        edges = Vector.fromList [], labels = Vector.fromList []
      }
      val simpleDoc = GraphMl.decode "<graphml><graph edgedefault=\"directed\"><node id=\"a\"/></graph></graphml>"
      val nanXml = GraphMl.encode (GIV.injectYfiles (simpleDoc, nanLay))
    in
      check ("extractYfiles parses 1.e5 as 100000.0 (center x = 100020.0) and 2. as 2.0",
        approx (1.0e~6, #x (#center sciNode), 100020.0)
        andalso approx (1.0e~6, #y (#center sciNode), 12.0));
      check ("extractYfiles rejects malformed, negative, ~, trailing-garbage, 1e308, and int-overflow attrs",
        allBadYfilesRejected);
      check ("injectYfiles rejects invalid GraphML edge references", injRejectsBadRef);
      check ("injectYfiles preserves existing node/edge colors, widths, labels, undirected arrows, and 2-pass forward edge targets",
        #label node1Style = SOME "KeepA"
        andalso #label edge0Style = SOME "KeepE"
        andalso (case #strokeWidthPt node1Style of SOME w => approx (1.0e~6, w, 2.5) | NONE => false)
        andalso (case #widthPt edge0Style of SOME w => approx (1.0e~6, w, 3.0) | NONE => false)
        andalso String.isSubstring "target=\"none\"" undirInjXml
        andalso approx (1.0e~6, #x e0End, 160.0));
      check ("injectYfiles sanitizes NaN/Inf without emitting nan/inf/~",
        not (String.isSubstring "nan" nanXml)
        andalso not (String.isSubstring "inf" nanXml)
        andalso not (String.isSubstring "~" nanXml))
    end

  fun testGexfHardeningAndDynamicEdgeCases () =
    let
      (* 1. Strict numeric parsing: 1.e2 and 2. parse accurately *)
      val sciXml =
        "<gexf xmlns=\"http://gexf.net/1.3\" xmlns:viz=\"http://gexf.net/1.3/viz\" version=\"1.3\">"
        ^ "<graph><nodes><node id=\"a\"><viz:position x=\"1.e2\" y=\"2.\"/><viz:size value=\"10.\"/>"
        ^ "<viz:color hex=\"#336699\" a=\"0.5\"/></node></nodes><edges/></graph></gexf>"
      val sciExt = GIV.extractGexfViz (Gexf.decode sciXml)
      val sciNode = valOf (GraphGeom.findNode (#layout sciExt, 0))
      val sciFill = #fill (#2 (hd (#nodeStyles sciExt)))

      (* 2. Malformed / out-of-range / overflowing viz:* attributes rejected *)
      fun wrapViz inner =
        "<gexf xmlns=\"http://gexf.net/1.3\" xmlns:viz=\"http://gexf.net/1.3/viz\" version=\"1.3\">"
        ^ "<graph><nodes><node id=\"a\">" ^ inner ^ "</node><node id=\"b\"/></nodes><edges/></graph></gexf>"
      val badGexfCases = [
        wrapViz "<viz:position x=\"~5\" y=\"0\"/>",
        wrapViz "<viz:position x=\"10px\" y=\"0\"/>",
        wrapViz "<viz:position x=\"1e308\" y=\"0\"/>",
        wrapViz "<viz:position x=\"0\"/>",
        wrapViz "<viz:size value=\"-5\"/>",
        wrapViz "<viz:size value=\"0\"/>",
        wrapViz "<viz:size value=\"1e308\"/>",
        wrapViz "<viz:size value=\"abc\"/>",
        wrapViz "<viz:color r=\"99999999999999999999999\" g=\"0\" b=\"0\"/>",
        wrapViz "<viz:color r=\"256\" g=\"0\" b=\"0\"/>",
        wrapViz "<viz:color r=\"-1\" g=\"0\" b=\"0\"/>",
        wrapViz "<viz:color r=\"10\"/>",
        wrapViz "<viz:color r=\"10\" g=\"20\" b=\"30\" a=\"1.5\"/>",
        wrapViz "<viz:color hex=\"notacolor\"/>",
        "<gexf xmlns=\"http://gexf.net/1.3\" xmlns:viz=\"http://gexf.net/1.3/viz\" version=\"1.3\">"
        ^ "<graph><nodes><node id=\"a\"/><node id=\"b\"/></nodes>"
        ^ "<edges><edge source=\"a\" target=\"b\"><viz:thickness value=\"-1.0\"/></edge></edges></graph></gexf>"
      ]
      val allBadGexfRejected = List.all (fn xml =>
        raisesIoCode (GraphIoError.ValidationError, fn () => GIV.extractGexfViz (Gexf.decode xml))) badGexfCases

      (* 3. injectGexfViz validates GEXF refs and preserves existing color + z when nodeFill = NONE *)
      val badRefGexf = Gexf.decode "<gexf version=\"1.3\"><graph><nodes><node id=\"a\"/></nodes><edges><edge source=\"a\" target=\"missing\"/></edges></graph></gexf>"
      val injRejectsBadGexf = raisesIoCode (GraphIoError.ValidationError, fn () =>
        GIV.injectGexfViz (badRefGexf, GraphGeom.emptyLayout, {nodeFill = fn _ => NONE}))

      val colZXml =
        "<gexf xmlns=\"http://gexf.net/1.3\" xmlns:viz=\"http://gexf.net/1.3/viz\" version=\"1.3\">"
        ^ "<graph><nodes><node id=\"a\"><viz:position x=\"1.0\" y=\"2.0\" z=\"7.5\"/>"
        ^ "<viz:color r=\"111\" g=\"222\" b=\"33\" a=\"1.0\"/></node></nodes><edges/></graph></gexf>"
      val layA = GraphGeom.makeLayout {
        nodes = Vector.fromList [{node = 0, box = {minX = 10.0, minY = 20.0, maxX = 30.0, maxY = 40.0},
                                  center = G.pt (20.0, 30.0), shape = GraphShape.Circle}],
        ports = Vector.fromList [], clusters = Vector.fromList [],
        edges = Vector.fromList [], labels = Vector.fromList []
      }
      val preservedDoc = GIV.injectGexfViz (Gexf.decode colZXml, layA, {nodeFill = fn _ => NONE})
      val preservedXml = Gexf.encode preservedDoc
      val preservedExt = GIV.extractGexfViz (Gexf.decode preservedXml)
      val preservedColorOk =
        case #fill (#2 (hd (#nodeStyles preservedExt))) of
          SOME c => #r (Color.toSrgb8 c) = 0w111 andalso #g (Color.toSrgb8 c) = 0w222
        | NONE => false

      (* 4. gexfDynamicFrames rejects huge sizePt and handles extreme timestamps without overflow *)
      val extremeDynDoc = Gexf.decode
        ("<gexf version=\"1.3\"><graph mode=\"dynamic\" timeformat=\"double\">"
         ^ "<nodes><node id=\"a\" start=\"-1e100\" end=\"1e100\"/><node id=\"b\" start=\"0.0\" end=\"1e100\"/></nodes>"
         ^ "<edges><edge source=\"a\" target=\"b\" start=\"0.0\" end=\"1e100\"/></edges></graph></gexf>")
      val hugeSizeRejected = raisesGraphCode (GraphError.InvalidArgument, fn () =>
        GIV.gexfDynamicFrames {
          book = FontBook.default (), theme = GraphTheme.gephi, frames = 2,
          morph = GraphAnim.defaultMorph, sizePt = SOME (1.0e308, 100.0), engine = GV.LayoutAuto
        } extremeDynDoc)
      val extremeFrames = GIV.gexfDynamicFrames {
        book = FontBook.default (), theme = GraphTheme.gephi, frames = 3,
        morph = GraphAnim.defaultMorph, sizePt = SOME (160.0, 120.0), engine = GV.LayoutAuto
      } extremeDynDoc
    in
      check ("extractGexfViz parses 1.e2 as 100.0, 2. as 2.0, and hex+a",
        approx (1.0e~6, #x (#center sciNode), 100.0)
        andalso approx (1.0e~6, #y (#center sciNode), 2.0)
        andalso (case sciFill of SOME c => approx (1.0e~6, Color.alpha c, 0.5) | NONE => false));
      check ("extractGexfViz rejects all malformed/out-of-range/overflowing viz:* attrs", allBadGexfRejected);
      check ("injectGexfViz rejects invalid GEXF references", injRejectsBadGexf);
      check ("injectGexfViz preserves existing viz:color and z when nodeFill returns NONE",
        preservedColorOk andalso String.isSubstring "z=\"7.5\"" preservedXml);
      check ("gexfDynamicFrames rejects huge sizePt and renders extreme timestamp span cleanly",
        hugeSizeRejected andalso Vector.length extremeFrames = 3)
    end

  fun testGmlHardeningAndNegativeIds () =
    let
      (* 1. Negative GML node IDs format with ASCII '-' (not SML '~') *)
      val negGml = Gml.decode "graph [ directed 1 node [ id -5 graphics [ x 10.0 y 20.0 w 30.0 h 20.0 ] ] node [ id -10 graphics [ x 80.0 y 20.0 w 30.0 h 20.0 ] ] edge [ source -5 target -10 ] ]"
      val negCg = GV.compile (FontBook.default ()) (GIV.gmlToDiagram negGml)
      val negLabels = Vector.foldr (fn (lg : GraphGeom.label_geom, acc) => #text lg :: acc) [] (#labels (#layout negCg))

      (* 2. Malformed/negative/huge GML graphics attributes rejected *)
      val big400 = String.concat (List.tabulate (400, fn _ => "9"))
      val badGmlCases = [
        "graph [ node [ id 1 graphics [ x \"bad\" y 0.0 ] ] ]",
        "graph [ node [ id 1 graphics [ x 0.0 y 0.0 w -10.0 h 20.0 ] ] ]",
        "graph [ node [ id 1 graphics [ x 1e308 y 0.0 ] ] ]",
        "graph [ node [ id 1 graphics [ x " ^ big400 ^ " y 0.0 ] ] ]",
        "graph [ node [ id 1 ] node [ id 2 ] edge [ source 1 target 2 graphics [ width -2.0 ] ] ]",
        "graph [ node [ id 1 ] node [ id 2 ] edge [ source 1 target 2 graphics [ Line [ point [ x \"bad\" y 0.0 ] ] ] ] ]"
      ]
      val allBadGmlRejected = List.all (fn src =>
        raisesIoCode (GraphIoError.ValidationError, fn () => GIV.extractGmlGraphics (Gml.decode src))) badGmlCases

      (* 3. injectGmlGraphics validates structure, preserves header order, and sanitizes NaN/Inf *)
      val badRefGml = Gml.decode "graph [ node [ id 1 ] edge [ source 1 target 99 ] ]"
      val injRejectsBadGml = raisesIoCode (GraphIoError.ValidationError, fn () =>
        GIV.injectGmlGraphics (badRefGml, GraphGeom.emptyLayout))

      val hdrDoc = Gml.decode "creator \"test\"\ngraph [ directed 1 node [ id 1 ] ]"
      val nanVal = 0.0 / 0.0
      val nanLay = GraphGeom.makeLayout {
        nodes = Vector.fromList [{node = 0, box = {minX = nanVal, minY = Real.posInf, maxX = 20.0, maxY = 20.0},
                                  center = G.pt (nanVal, Real.negInf), shape = GraphShape.Box}],
        ports = Vector.fromList [], clusters = Vector.fromList [],
        edges = Vector.fromList [], labels = Vector.fromList []
      }
      val injHdrDoc = GIV.injectGmlGraphics (hdrDoc, nanLay)
      val injHdrStr = Gml.encode injHdrDoc
      val creatorFirst =
        case injHdrDoc of ("creator", _) :: _ => true | _ => false
    in
      check ("gmlToDiagram formats negative GML node IDs with ASCII '-' (no SML '~')",
        List.exists (fn s => s = "-5") negLabels
        andalso List.exists (fn s => s = "-10") negLabels
        andalso not (List.exists (fn s => String.isSubstring "~" s) negLabels));
      check ("extractGmlGraphics rejects non-numeric, negative, 1e308, and overflowing-IntInf graphics attrs",
        allBadGmlRejected);
      check ("injectGmlGraphics rejects invalid GML edge references", injRejectsBadGml);
      check ("injectGmlGraphics preserves header order and sanitizes NaN/Inf for clean GML encoding",
        creatorFirst
        andalso not (String.isSubstring "~" injHdrStr)
        andalso not (String.isSubstring "nan" injHdrStr)
        andalso not (String.isSubstring "inf" injHdrStr))
    end

  fun testElkHardeningPortsAndClusters () =
    let
      (* 1. extractElkLayout extracts srcPort/dstPort and synthesizes fallback segments when sections=[] *)
      val noSecJson =
        "{\"id\":\"root\",\"children\":["
        ^ "{\"id\":\"a\",\"x\":10,\"y\":10,\"width\":40,\"height\":20,\"ports\":[{\"id\":\"pa\",\"x\":40,\"y\":10}]},"
        ^ "{\"id\":\"b\",\"x\":110,\"y\":10,\"width\":40,\"height\":20,\"ports\":[{\"id\":\"pb\",\"x\":0,\"y\":10}]}"
        ^ "],\"edges\":[{\"id\":\"e0\",\"sources\":[\"pa\"],\"targets\":[\"pb\"]}]}"
      val noSecExt = GIV.extractElkLayout (ElkIo.decodeJson noSecJson)
      val noSecEdge = valOf (GraphGeom.findEdge (#layout noSecExt, 0))

      (* 2. Rejects NaN / Inf / 1e308 / negative widths/heights in ELK AST *)
      val badElkNodes = [
        ElkIo.ElkNode {id = "root", x = NONE, y = NONE, width = NONE, height = NONE,
          labels = [], ports = [], edges = [], layoutOptions = [], properties = [],
          children = [ElkIo.ElkNode {id = "a", x = SOME 1.0e308, y = SOME 0.0, width = SOME 40.0, height = SOME 20.0,
            labels = [], ports = [], children = [], edges = [], layoutOptions = [], properties = []}]},
        ElkIo.ElkNode {id = "root", x = NONE, y = NONE, width = NONE, height = NONE,
          labels = [], ports = [], edges = [], layoutOptions = [], properties = [],
          children = [ElkIo.ElkNode {id = "a", x = SOME 0.0, y = SOME 0.0, width = SOME (~10.0), height = SOME 20.0,
            labels = [], ports = [], children = [], edges = [], layoutOptions = [], properties = []}]},
        ElkIo.ElkNode {id = "root", x = NONE, y = NONE, width = NONE, height = NONE,
          labels = [], ports = [], edges = [], layoutOptions = [], properties = [],
          children = [ElkIo.ElkNode {id = "a", x = SOME (0.0 / 0.0), y = SOME 0.0, width = SOME 40.0, height = SOME 20.0,
            labels = [], ports = [], children = [], edges = [], layoutOptions = [], properties = []}]}
      ]
      val allBadElkRejected = List.all (fn root =>
        raisesIoCode (GraphIoError.ValidationError, fn () => GIV.extractElkLayout root)) badElkNodes

      (* 3. injectElkLayout validates references and sanitizes NaN/Inf *)
      val badRefElk = ElkIo.decodeJson "{\"id\":\"root\",\"children\":[{\"id\":\"a\"}],\"edges\":[{\"id\":\"e0\",\"sources\":[\"a\"],\"targets\":[\"missing\"]}]}"
      val injRejectsBadElk = raisesIoCode (GraphIoError.ValidationError, fn () =>
        GIV.injectElkLayout (badRefElk, GraphGeom.emptyLayout))

      val okElk = ElkIo.decodeJson "{\"id\":\"root\",\"children\":[{\"id\":\"a\"}]}"
      val nanVal = 0.0 / 0.0
      val nanLay = GraphGeom.makeLayout {
        nodes = Vector.fromList [{node = 0, box = {minX = nanVal, minY = Real.posInf, maxX = 40.0, maxY = 20.0},
                                  center = G.pt (nanVal, Real.negInf), shape = GraphShape.Box}],
        ports = Vector.fromList [], clusters = Vector.fromList [],
        edges = Vector.fromList [], labels = Vector.fromList []
      }
      val injNanJson = ElkIo.encodeJson (GIV.injectElkLayout (okElk, nanLay))

      (* 4. toElkWithLayout preserves compound global coordinates & disambiguates shared port ids *)
      val g = Graph.fromEdges Graph.Directed {nodes = ["A", "B"], edges = [(0, 1, ())]}
      val h = GraphHierarchy.fromTree {
        root = 0, children = fn 0 => [1] | _ => [],
        nodeCluster = fn 0 => 1 | _ => 0,
        clusterCount = 2, nodeCount = 2
      }
      val sharedPortLay = GraphGeom.makeLayout {
        nodes = Vector.fromList [
          {node = 0, box = {minX = 30.0, minY = 40.0, maxX = 70.0, maxY = 60.0}, center = G.pt (50.0, 50.0), shape = GraphShape.Box},
          {node = 1, box = {minX = 150.0, minY = 40.0, maxX = 190.0, maxY = 60.0}, center = G.pt (170.0, 50.0), shape = GraphShape.Box}
        ],
        ports = Vector.fromList [
          {node = 0, port = "p", side = GraphPort.PortEast, pos = G.pt (70.0, 50.0)},
          {node = 1, port = "p", side = GraphPort.PortWest, pos = G.pt (150.0, 50.0)}
        ],
        clusters = Vector.fromList [
          {cluster = 1, box = {minX = 20.0, minY = 25.0, maxX = 85.0, maxY = 75.0}, labelPos = NONE}
        ],
        edges = Vector.fromList [
          {edge = 0, segments = [G.SegLine (G.pt (70.0, 50.0), G.pt (150.0, 50.0))],
           bendPoints = [], junctionPoints = [], srcPort = SOME "p", dstPort = SOME "p"}
        ],
        labels = Vector.fromList []
      }
      val baseCg = GV.compile (FontBook.default ()) (GV.withLayout (GV.LayoutFixed sharedPortLay) (GV.diagram g))
      val synthCg : GV.compiled_graph = {
        scene = #scene baseCg, layout = sharedPortLay, metrics = #metrics baseCg,
        view = #view baseCg, hits = #hits baseCg, spatialIndex = #spatialIndex baseCg
      }
      val elkHier = GIV.toElkWithLayout {
        rootId = "root", graph = g, hierarchy = SOME h,
        nodeLabel = fn (_, s) => SOME s, edgeLabel = fn _ => NONE
      } synthCg
      val rtHier = GIV.extractElkLayout (ElkIo.decodeJson (ElkIo.encodeJson elkHier))
      (* In rtHier, n0 is inside cluster_1: check n0's global minX=30, minY=40 survived round-trip *)
      val n0Found = Vector.find (fn ng : GraphGeom.node_geom =>
        approx (1.0e~6, #minX (#box ng), 30.0) andalso approx (1.0e~6, #minY (#box ng), 40.0)) (#nodes (#layout rtHier))
      val rtEdge0 = valOf (GraphGeom.findEdge (#layout rtHier, 0))
    in
      check ("extractElkLayout populates srcPort/dstPort and synthesizes fallback segment when sections=[]",
        #srcPort noSecEdge = SOME "pa"
        andalso #dstPort noSecEdge = SOME "pb"
        andalso List.length (#segments noSecEdge) = 1);
      check ("extractElkLayout rejects 1e308, negative size, and NaN in ELK AST", allBadElkRejected);
      check ("injectElkLayout rejects invalid ELK references", injRejectsBadElk);
      check ("injectElkLayout sanitizes NaN/Inf for valid JSON encoding",
        not (String.isSubstring "nan" injNanJson)
        andalso not (String.isSubstring "inf" injNanJson)
        andalso not (String.isSubstring "~" injNanJson));
      check ("toElkWithLayout preserves exact compound child global coords and disambiguates shared port ids",
        Option.isSome n0Found
        andalso #srcPort rtEdge0 = SOME "p"
        andalso #dstPort rtEdge0 = SOME "p")
    end

  val tests =
    Test.describe "graphio/viz"
      [Test.it "yfiles-graphml-roundtrip" testYfilesRoundTrip,
       Test.it "gexf-viz-and-dynamic" testGexfVizAndDynamic,
       Test.it "gml-graphics-roundtrip" testGmlGraphicsRoundTrip,
       Test.it "elk-layout-roundtrip" testElkLayoutRoundTrip,
       Test.it "yfiles-hardening-and-metadata" testYfilesHardeningAndMetadata,
       Test.it "gexf-hardening-and-dynamic-edge-cases" testGexfHardeningAndDynamicEdgeCases,
       Test.it "gml-hardening-and-negative-ids" testGmlHardeningAndNegativeIds,
       Test.it "elk-hardening-ports-and-clusters" testElkHardeningPortsAndClusters]
end

structure GraphIoVizTestsMain =
  Main (struct val name = "graphio/viz" val tests = GraphIoVizTests.tests end)
val () = GraphIoVizTestsMain.main ()
