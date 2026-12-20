(* libraries: test/unit collections graphio graphviz graph draw font color geom2d pretty viz graphio/viz *)
(* Unit tests for GraphIoViz: yFiles GraphML, GEXF 1.3 viz:* & dynamic
   animation playback, GML graphics, ELK JSON layout geometry, and TikZ/PGF
   .tex export. *)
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

  fun testTikzExport () =
    let
      val book = FontBook.default ()
      val g = Graph.fromEdges Graph.Directed {
        nodes = ["Input_0 & Co", "$f(x) = x^2$", "50% Gate"],
        edges = [(0, 1, "$\\alpha$"), (1, 2, "w_1")]
      }
      val h = GraphHierarchy.fromTree {
        root = 0,
        children = fn 0 => [1] | _ => [],
        nodeCluster = fn u => if u <= 1 then 1 else 0,
        clusterCount = 2,
        nodeCount = 3
      }
      val d =
        GV.withTheme GraphTheme.tikz (
          GV.withClusters h (
            GV.withClusterLabel (fn 1 => SOME "Stage_1 & Front" | _ => NONE) (
              GV.withNodeShape (fn (0, _) => GraphShape.RoundedBox
                                 | (1, _) => GraphShape.Diamond
                                 | _ => GraphShape.Hexagon) (
                GV.withNodeLabel (fn (_, s) => SOME s) (
                  GV.withEdgeLabel (fn (_, s) => SOME s) (
                    GV.withSizePt (320.0, 200.0) (GV.diagram g)))))))
      val cg = GV.compile book d
      val texEmbed = GIV.toTikz GIV.defaultTikzOptions cg
      val optsStand : GIV.tikz_options = {
        standalone = true,
        documentClass = #documentClass GIV.standaloneTikzOptions,
        scale = #scale GIV.standaloneTikzOptions,
        unit = #unit GIV.standaloneTikzOptions,
        emitPreambleLibraries = #emitPreambleLibraries GIV.standaloneTikzOptions,
        nodeFillDefault = #nodeFillDefault GIV.standaloneTikzOptions,
        nodeStrokeDefault = #nodeStrokeDefault GIV.standaloneTikzOptions,
        edgeStrokeDefault = #edgeStrokeDefault GIV.standaloneTikzOptions,
        useCalcCoords = #useCalcCoords GIV.standaloneTikzOptions,
        flipY = #flipY GIV.standaloneTikzOptions,
        showPorts = #showPorts GIV.standaloneTikzOptions,
        showClusters = #showClusters GIV.standaloneTikzOptions,
        title = SOME "Graph $G(\\lambda)$"
      }
      val texStand = GIV.toTikz optsStand cg

      (* Explicit layout with cubic Bezier and ports *)
      val layCustom = GraphGeom.makeLayout {
        nodes = Vector.fromList [
          {node = 0, box = {minX = 10.0, minY = 20.0, maxX = 60.0, maxY = 50.0}, center = G.pt (35.0, 35.0), shape = GraphShape.Box},
          {node = 1, box = {minX = 120.0, minY = 20.0, maxX = 170.0, maxY = 50.0}, center = G.pt (145.0, 35.0), shape = GraphShape.Circle}
        ],
        ports = Vector.fromList [{node = 0, port = "p", side = GraphPort.PortEast, pos = G.pt (60.0, 35.0)}],
        clusters = Vector.fromList [],
        edges = Vector.fromList [{
          edge = 0,
          segments = [G.SegCubic (G.pt (60.0, 35.0), G.pt (80.0, 10.0), G.pt (100.0, 60.0), G.pt (120.0, 35.0))],
          bendPoints = [],
          junctionPoints = [],
          srcPort = SOME "p",
          dstPort = NONE
        }],
        labels = Vector.fromList []
      }
      val g2 = Graph.fromEdges Graph.Directed {nodes = ["A", "B"], edges = [(0, 1, "e")]}
      val texCustom = GIV.toTikzFromLayout optsStand {
        graph = g2, layout = layCustom,
        nodeLabel = fn (_, s) => SOME s, edgeLabel = fn (_, s) => SOME s
      }
      val badScaleRaised =
        (ignore (GIV.toTikz {
          standalone = false, documentClass = "standalone", scale = 0.0,
          unit = "pt", emitPreambleLibraries = true, nodeFillDefault = NONE,
          nodeStrokeDefault = NONE, edgeStrokeDefault = NONE, useCalcCoords = false,
          flipY = true, showPorts = true, showClusters = true, title = NONE
        } cg); false)
        handle GraphError.GraphError {code = GraphError.InvalidArgument, ...} => true
             | _ => false
    in
      check ("embeddable TikZ omits \\documentclass and emits tikzpicture",
        not (String.isSubstring "\\documentclass" texEmbed)
        andalso String.isSubstring "\\begin{tikzpicture}" texEmbed
        andalso String.isSubstring "\\end{tikzpicture}" texEmbed);
      check ("standalone TikZ includes documentclass, libraries, math, and escaped specials",
        String.isSubstring "\\documentclass{article}" texStand
        andalso String.isSubstring "\\usetikzlibrary" texStand
        andalso String.isSubstring "$f(x) = x^2$" texStand
        andalso String.isSubstring "Input\\_0 \\& Co" texStand
        andalso String.isSubstring "50\\% Gate" texStand);
      check ("toTikzFromLayout emits Bezier controls and port marker",
        String.isSubstring ".. controls" texCustom
        andalso String.isSubstring "\\filldraw" texCustom);
      check ("toTikz rejects non-positive scale", badScaleRaised)
    end

  val tests =
    Test.describe "graphio/viz"
      [Test.it "yfiles-graphml-roundtrip" testYfilesRoundTrip,
       Test.it "gexf-viz-and-dynamic" testGexfVizAndDynamic,
       Test.it "gml-graphics-roundtrip" testGmlGraphicsRoundTrip,
       Test.it "elk-layout-roundtrip" testElkLayoutRoundTrip,
       Test.it "tikz-pgf-export" testTikzExport]
end

structure GraphIoVizTestsMain =
  Main (struct val name = "graphio/viz" val tests = GraphIoVizTests.tests end)
val () = GraphIoVizTestsMain.main ()
