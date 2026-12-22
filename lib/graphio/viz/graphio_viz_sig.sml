(* Bidirectional visual-geometry codecs between `lib/graphio` formats and
   `lib/graphviz`, plus TikZ/PGF `.tex` export and GEXF dynamic animation.

   Area: Graphics *)
signature GRAPH_IO_VIZ =
sig
  (* ---- Types ---- *)

  (* Extracted per-node visual styling attributes from a graph format. *)
  type node_style = {
    fill : Color.t option,
    stroke : Color.t option,
    strokeWidthPt : real option,
    shape : GraphShape.t option,
    label : string option
  }

  (* Extracted per-edge visual styling attributes from a graph format. *)
  type edge_style = {
    stroke : Color.t option,
    widthPt : real option,
    label : string option,
    curved : bool
  }

  (* Options controlling TikZ and PGF `.tex` code generation. *)
  type tikz_options = {
    standalone : bool,
    documentClass : string,
    scale : real,
    unit : string,
    emitPreambleLibraries : bool,
    nodeFillDefault : Color.t option,
    nodeStrokeDefault : Color.t option,
    edgeStrokeDefault : Color.t option,
    useCalcCoords : bool,
    flipY : bool,
    showPorts : bool,
    showClusters : bool,
    title : string option
  }

  (* ---- yFiles GraphML ---- *)

  (* `extractYfiles doc` extracts graph topology, hierarchy, layout geometry,
     and yFiles node/edge styles from a `GraphMl.document`.

     Raises: `GraphIoError.GraphIoError` on invalid GraphML references or
     malformed numeric yFiles attributes.

     Example: `let val xml = "<graphml xmlns=\"http://graphml.graphdrawing.org/xmlns\" xmlns:y=\"http://www.yworks.com/xml/graphml\"><key id=\"d0\" for=\"node\" yfiles.type=\"nodegraphics\"/><graph edgedefault=\"directed\"><node id=\"a\"><data key=\"d0\"><y:ShapeNode><y:Geometry x=\"10.0\" y=\"20.0\" width=\"40.0\" height=\"20.0\"/><y:NodeLabel>A</y:NodeLabel></y:ShapeNode></data></node></graph></graphml>" val r = extractYfiles (GraphMl.decode xml) in Vector.length (#nodes (#layout r)) = 1 end` *)
  val extractYfiles : GraphMl.document -> {
    graph : (GraphMl.node_payload, GraphMl.edge_payload) Graph.t,
    hierarchy : GraphHierarchy.t,
    layout : GraphGeom.layout,
    nodeStyles : (Graph.node_id * node_style) list,
    edgeStyles : (Graph.edge_id * edge_style) list
  }

  (* `yfilesToDiagram doc` converts a yFiles-annotated `GraphMl.document` into
     a styled `GraphViz.diagram` preserving layout and colors.

     Raises: `GraphIoError.GraphIoError` on invalid GraphML or yFiles data.

     Example: `let val xml = "<graphml xmlns=\"http://graphml.graphdrawing.org/xmlns\" xmlns:y=\"http://www.yworks.com/xml/graphml\"><key id=\"d0\" for=\"node\" yfiles.type=\"nodegraphics\"/><graph edgedefault=\"directed\"><node id=\"a\"><data key=\"d0\"><y:ShapeNode><y:Geometry x=\"0.0\" y=\"0.0\" width=\"50.0\" height=\"30.0\"/><y:NodeLabel>A</y:NodeLabel></y:ShapeNode></data></node></graph></graphml>" val cg = GraphViz.compile (FontBook.default ()) (yfilesToDiagram (GraphMl.decode xml)) in Vector.length (#nodes (#layout cg)) = 1 end` *)
  val yfilesToDiagram : GraphMl.document -> (GraphMl.node_payload, GraphMl.edge_payload) GraphViz.diagram

  (* `injectYfiles (doc, lay)` injects `y:ShapeNode`, `y:GroupNode`,
     `y:PolyLineEdge`/`y:BezierEdge`, and labels from `lay` into `doc`.

     Raises: `GraphIoError.GraphIoError` on invalid GraphML references.

     Example: `let val doc0 = GraphMl.decode "<graphml><graph edgedefault=\"directed\"><node id=\"a\"/><node id=\"b\"/><edge source=\"a\" target=\"b\"/></graph></graphml>" val lay = GraphGeom.makeLayout {nodes = Vector.fromList [{node = 0, box = {minX = 0.0, minY = 0.0, maxX = 40.0, maxY = 20.0}, center = Geom2d.pt (20.0, 10.0), shape = GraphShape.Box}, {node = 1, box = {minX = 80.0, minY = 0.0, maxX = 120.0, maxY = 20.0}, center = Geom2d.pt (100.0, 10.0), shape = GraphShape.Ellipse}], ports = Vector.fromList [], clusters = Vector.fromList [], edges = Vector.fromList [{edge = 0, segments = [Geom2d.SegLine (Geom2d.pt (40.0, 10.0), Geom2d.pt (80.0, 10.0))], bendPoints = [], junctionPoints = [], srcPort = NONE, dstPort = NONE}], labels = Vector.fromList []} val doc1 = injectYfiles (doc0, lay) val r = extractYfiles doc1 in Vector.length (#nodes (#layout r)) = 2 andalso Vector.length (#edges (#layout r)) = 1 end` *)
  val injectYfiles : GraphMl.document * GraphGeom.layout -> GraphMl.document

  (* `toYfilesGraphMl spec cg` builds a yFiles-annotated `GraphMl.document` from
     compiled graph `cg`.

     Example: `let val d = GraphViz.withNodeLabel (fn (_, s) => SOME s) (GraphViz.chain () ["A", "B"]) val cg = GraphViz.compile (FontBook.default ()) d val doc = toYfilesGraphMl {id = SOME "g", graph = GraphViz.graphOf d, hierarchy = NONE, nodeLabel = fn (_, s) => SOME s, edgeLabel = fn _ => NONE} cg val r = extractYfiles doc in Vector.length (#nodes (#layout r)) = 2 andalso Vector.length (#edges (#layout r)) = 1 end` *)
  val toYfilesGraphMl : {
    id : string option,
    graph : ('n, 'e) Graph.t,
    hierarchy : GraphHierarchy.t option,
    nodeLabel : Graph.node_id * 'n -> string option,
    edgeLabel : Graph.edge_id * 'e -> string option
  } -> GraphViz.compiled_graph -> GraphMl.document

  (* ---- GEXF 1.3 viz:* and Dynamic Animation ---- *)

  (* `extractGexfViz doc` extracts `viz:position`, `viz:size`, `viz:color`, and
     `viz:shape` from a `Gexf.document`.

     Raises: `GraphIoError.GraphIoError` on invalid GEXF or malformed `viz:*`
     attributes.

     Example: `let val xml = "<gexf xmlns=\"http://gexf.net/1.3\" xmlns:viz=\"http://gexf.net/1.3/viz\" version=\"1.3\"><graph><nodes><node id=\"n0\" label=\"A\"><viz:position x=\"10.0\" y=\"20.0\" z=\"0.0\"/><viz:size value=\"16.0\"/><viz:color r=\"255\" g=\"0\" b=\"0\" a=\"1.0\"/><viz:shape value=\"disc\"/></node></nodes><edges/></graph></gexf>" val r = extractGexfViz (Gexf.decode xml) in Vector.length (#nodes (#layout r)) = 1 end` *)
  val extractGexfViz : Gexf.document -> {
    graph : (Gexf.node_payload, Gexf.edge_payload) Graph.t,
    hierarchy : GraphHierarchy.t,
    layout : GraphGeom.layout,
    nodeStyles : (Graph.node_id * node_style) list,
    edgeStyles : (Graph.edge_id * edge_style) list
  }

  (* `injectGexfViz (doc, lay, cfg)` injects `viz:position`, `viz:size`,
     `viz:color`, and `viz:shape` extensions into `doc`.

     Raises: `GraphIoError.GraphIoError` on invalid GEXF structure.

     Example: `let val doc0 = Gexf.decode "<gexf version=\"1.3\"><graph><nodes><node id=\"n0\"/></nodes><edges/></graph></gexf>" val lay = GraphGeom.makeLayout {nodes = Vector.fromList [{node = 0, box = {minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 20.0}, center = Geom2d.pt (10.0, 10.0), shape = GraphShape.Circle}], ports = Vector.fromList [], clusters = Vector.fromList [], edges = Vector.fromList [], labels = Vector.fromList []} val doc1 = injectGexfViz (doc0, lay, {nodeFill = fn _ => SOME Color.black}) val r = extractGexfViz doc1 in Vector.length (#nodes (#layout r)) = 1 end` *)
  val injectGexfViz : Gexf.document * GraphGeom.layout * {
    nodeFill : Graph.node_id -> Color.t option
  } -> Gexf.document

  (* `toGexfWithViz spec cg` builds a `Gexf.document` with `viz:*` geometry
     and colors from compiled graph `cg`.

     Example: `let val d = GraphViz.chain () ["a", "b"] val cg = GraphViz.compile (FontBook.default ()) d val doc = toGexfWithViz {meta = NONE, graph = GraphViz.graphOf d, hierarchy = NONE, nodeLabel = fn (_, s) => SOME s, edgeLabel = fn _ => NONE, nodeColor = fn _ => SOME Color.black} cg val r = extractGexfViz doc in Graph.nodeCount (#graph r) = 2 end` *)
  val toGexfWithViz : {
    meta : Gexf.meta option,
    graph : ('n, 'e) Graph.t,
    hierarchy : GraphHierarchy.t option,
    nodeLabel : Graph.node_id * 'n -> string option,
    edgeLabel : Graph.edge_id * 'e -> string option,
    nodeColor : Graph.node_id * 'n -> Color.t option
  } -> GraphViz.compiled_graph -> Gexf.document

  (* `gexfToDiagram doc` converts a `Gexf.document` into a styled
     `GraphViz.diagram` using its `viz:*` geometry and attributes.

     Raises: `GraphIoError.GraphIoError` on invalid GEXF or `viz:*` syntax.

     Example: `let val xml = "<gexf xmlns=\"http://gexf.net/1.3\" xmlns:viz=\"http://gexf.net/1.3/viz\" version=\"1.3\"><graph><nodes><node id=\"a\" label=\"A\"><viz:position x=\"0.0\" y=\"0.0\"/><viz:size value=\"20.0\"/></node></nodes><edges/></graph></gexf>" val cg = GraphViz.compile (FontBook.default ()) (gexfToDiagram (Gexf.decode xml)) in Vector.length (#nodes (#layout cg)) = 1 end` *)
  val gexfToDiagram : Gexf.document -> (Gexf.node_payload, Gexf.edge_payload) GraphViz.diagram

  (* `gexfDynamicFrames cfg doc` plays back temporal `Gexf.document` `doc` via
     `GraphDynamic` and `GraphAnim` into animated `Draw.scene` frames.

     Raises: `GraphIoError.GraphIoError` on malformed GEXF temporal data or
     `GraphError.GraphError` if `#frames cfg < 1`.

     Example: `let val xml = "<gexf version=\"1.3\"><graph mode=\"dynamic\" timeformat=\"double\"><nodes><node id=\"a\" start=\"0.0\" end=\"10.0\"/><node id=\"b\" start=\"2.0\" end=\"8.0\"/></nodes><edges><edge source=\"a\" target=\"b\" start=\"3.0\" end=\"7.0\"/></edges></graph></gexf>" val fs = gexfDynamicFrames {book = FontBook.default (), theme = GraphTheme.publication, frames = 4, morph = GraphAnim.defaultMorph, sizePt = SOME (200.0, 140.0), engine = GraphViz.LayoutAuto} (Gexf.decode xml) in Vector.length fs = 4 end` *)
  val gexfDynamicFrames : {
    book : FontBook.t,
    theme : GraphTheme.t,
    frames : int,
    morph : GraphAnim.morph_options,
    sizePt : (real * real) option,
    engine : GraphViz.layout_engine
  } -> Gexf.document -> Draw.scene vector

  (* ---- GML graphics ---- *)

  (* `extractGmlGraphics doc` extracts `graphics` node boxes, shapes, fills,
     and edge `Line` polylines from a `Gml.document`.

     Raises: `GraphIoError.GraphIoError` on invalid GML structure.

     Example: `let val gml = "graph [ directed 1 node [ id 1 graphics [ x 10.0 y 20.0 w 30.0 h 20.0 type \"rectangle\" ] ] node [ id 2 graphics [ x 80.0 y 20.0 w 30.0 h 20.0 ] ] edge [ source 1 target 2 graphics [ Line [ point [ x 25.0 y 20.0 ] point [ x 65.0 y 20.0 ] ] ] ] ]" val r = extractGmlGraphics (Gml.decode gml) in Vector.length (#nodes (#layout r)) = 2 andalso Vector.length (#edges (#layout r)) = 1 end` *)
  val extractGmlGraphics : Gml.document -> {
    graph : (Gml.node_payload, Gml.edge_payload) Graph.t,
    layout : GraphGeom.layout,
    nodeStyles : (Graph.node_id * node_style) list,
    edgeStyles : (Graph.edge_id * edge_style) list
  }

  (* `injectGmlGraphics (doc, lay)` updates or inserts `graphics` blocks on
     nodes and edges in `doc` from `lay`.

     Raises: `GraphIoError.GraphIoError` on invalid GML structure.

     Example: `let val doc0 = Gml.decode "graph [ directed 1 node [ id 1 ] node [ id 2 ] edge [ source 1 target 2 ] ]" val lay = GraphGeom.makeLayout {nodes = Vector.fromList [{node = 0, box = {minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 20.0}, center = Geom2d.pt (10.0, 10.0), shape = GraphShape.Box}, {node = 1, box = {minX = 60.0, minY = 0.0, maxX = 80.0, maxY = 20.0}, center = Geom2d.pt (70.0, 10.0), shape = GraphShape.Box}], ports = Vector.fromList [], clusters = Vector.fromList [], edges = Vector.fromList [{edge = 0, segments = [Geom2d.SegLine (Geom2d.pt (20.0, 10.0), Geom2d.pt (60.0, 10.0))], bendPoints = [], junctionPoints = [], srcPort = NONE, dstPort = NONE}], labels = Vector.fromList []} val doc1 = injectGmlGraphics (doc0, lay) val r = extractGmlGraphics doc1 in Vector.length (#edges (#layout r)) = 1 end` *)
  val injectGmlGraphics : Gml.document * GraphGeom.layout -> Gml.document

  (* `toGmlWithGraphics spec cg` builds a `Gml.document` with `graphics` blocks
     from compiled graph `cg`.

     Example: `let val d = GraphViz.chain () ["x", "y"] val cg = GraphViz.compile (FontBook.default ()) d val doc = toGmlWithGraphics {graph = GraphViz.graphOf d, nodeLabel = fn (_, s) => SOME s, edgeLabel = fn _ => NONE, nodeFill = fn _ => NONE, edgeColor = fn _ => NONE} cg val r = extractGmlGraphics doc in Graph.nodeCount (#graph r) = 2 end` *)
  val toGmlWithGraphics : {
    graph : ('n, 'e) Graph.t,
    nodeLabel : Graph.node_id * 'n -> string option,
    edgeLabel : Graph.edge_id * 'e -> string option,
    nodeFill : Graph.node_id * 'n -> Color.t option,
    edgeColor : Graph.edge_id * 'e -> Color.t option
  } -> GraphViz.compiled_graph -> Gml.document

  (* `gmlToDiagram doc` converts a `Gml.document` with `graphics` into a
     styled `GraphViz.diagram`.

     Raises: `GraphIoError.GraphIoError` on invalid GML structure.

     Example: `let val doc = Gml.decode "graph [ node [ id 1 label \"One\" graphics [ x 20.0 y 20.0 w 40.0 h 20.0 ] ] ]" val cg = GraphViz.compile (FontBook.default ()) (gmlToDiagram doc) in Vector.length (#nodes (#layout cg)) = 1 end` *)
  val gmlToDiagram : Gml.document -> (Gml.node_payload, Gml.edge_payload) GraphViz.diagram

  (* ---- ELK JSON Layout Geometry ---- *)

  (* `extractElkLayout root` extracts hierarchical global coordinates, ports,
     edge sections, bends, and junction points into `GraphGeom.layout`.

     Raises: `GraphIoError.GraphIoError` on invalid ELK references.

     Example: `let val elk = ElkIo.decodeJson "{\"id\":\"root\",\"children\":[{\"id\":\"a\",\"x\":10,\"y\":10,\"width\":30,\"height\":20},{\"id\":\"b\",\"x\":80,\"y\":10,\"width\":30,\"height\":20}],\"edges\":[{\"id\":\"e0\",\"sources\":[\"a\"],\"targets\":[\"b\"],\"sections\":[{\"startPoint\":{\"x\":40,\"y\":20},\"bendPoints\":[{\"x\":60,\"y\":20}],\"endPoint\":{\"x\":80,\"y\":20}}],\"junctionPoints\":[{\"x\":60,\"y\":20}]}]}" val r = extractElkLayout elk in Vector.length (#nodes (#layout r)) = 2 andalso Vector.length (#edges (#layout r)) = 1 end` *)
  val extractElkLayout : ElkIo.elk_node -> {
    graph : (ElkIo.elk_node, ElkIo.elk_edge) Graph.t,
    hierarchy : GraphHierarchy.t,
    layout : GraphGeom.layout
  }

  (* `injectElkLayout (root, lay)` writes `x`, `y`, `width`, `height`, ports,
     edge sections, bendPoints, and junctionPoints from `lay` into `root`.

     Raises: `GraphIoError.GraphIoError` on invalid ELK references.

     Example: `let val elk0 = ElkIo.decodeJson "{\"id\":\"root\",\"children\":[{\"id\":\"a\"},{\"id\":\"b\"}],\"edges\":[{\"id\":\"e0\",\"sources\":[\"a\"],\"targets\":[\"b\"]}]}" val lay = GraphGeom.makeLayout {nodes = Vector.fromList [{node = 0, box = {minX = 0.0, minY = 0.0, maxX = 30.0, maxY = 20.0}, center = Geom2d.pt (15.0, 10.0), shape = GraphShape.Box}, {node = 1, box = {minX = 70.0, minY = 0.0, maxX = 100.0, maxY = 20.0}, center = Geom2d.pt (85.0, 10.0), shape = GraphShape.Box}], ports = Vector.fromList [], clusters = Vector.fromList [], edges = Vector.fromList [{edge = 0, segments = [Geom2d.SegLine (Geom2d.pt (30.0, 10.0), Geom2d.pt (70.0, 10.0))], bendPoints = [Geom2d.pt (50.0, 10.0)], junctionPoints = [], srcPort = NONE, dstPort = NONE}], labels = Vector.fromList []} val elk1 = injectElkLayout (elk0, lay) val r = extractElkLayout elk1 in Vector.length (#edges (#layout r)) = 1 end` *)
  val injectElkLayout : ElkIo.elk_node * GraphGeom.layout -> ElkIo.elk_node

  (* `toElkWithLayout spec cg` constructs a positioned `ElkIo.elk_node` tree
     from compiled graph `cg`.

     Example: `let val d = GraphViz.chain () ["a", "b"] val cg = GraphViz.compile (FontBook.default ()) d val elk = toElkWithLayout {rootId = "root", graph = GraphViz.graphOf d, hierarchy = NONE, nodeLabel = fn (_, s) => SOME s, edgeLabel = fn _ => NONE} cg val r = extractElkLayout elk in Vector.length (#nodes (#layout r)) = 2 end` *)
  val toElkWithLayout : {
    rootId : string,
    graph : ('n, 'e) Graph.t,
    hierarchy : GraphHierarchy.t option,
    nodeLabel : Graph.node_id * 'n -> string option,
    edgeLabel : Graph.edge_id * 'e -> string option
  } -> GraphViz.compiled_graph -> ElkIo.elk_node

  (* `elkToDiagram root` converts an `ElkIo.elk_node` into a styled
     `GraphViz.diagram`.

     Raises: `GraphIoError.GraphIoError` on invalid ELK references.

     Example: `let val elk = ElkIo.decodeJson "{\"id\":\"root\",\"children\":[{\"id\":\"a\",\"x\":0,\"y\":0,\"width\":40,\"height\":20}]}" val cg = GraphViz.compile (FontBook.default ()) (elkToDiagram elk) in Vector.length (#nodes (#layout cg)) = 1 end` *)
  val elkToDiagram : ElkIo.elk_node -> (ElkIo.elk_node, ElkIo.elk_edge) GraphViz.diagram

  (* ---- TikZ / PGF LaTeX Export ---- *)

  (* Default TikZ export options emitting an embeddable `tikzpicture` body.

     Example: `not (#standalone defaultTikzOptions) andalso #flipY defaultTikzOptions` *)
  val defaultTikzOptions : tikz_options

  (* Standalone TikZ export options emitting a complete `.tex` document.

     Example: `#standalone standaloneTikzOptions andalso #documentClass standaloneTikzOptions = "article"` *)
  val standaloneTikzOptions : tikz_options

  (* `toTikz opts cg` renders compiled graph `cg` to clean TikZ/PGF `.tex`
     source using `opts`.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `#scale opts` is
     non-positive or non-finite.

     Example: `let val d = GraphViz.withNodeLabel (fn (_, s) => SOME s) (GraphViz.chain () ["A", "B"]) val cg = GraphViz.compile (FontBook.default ()) d val tex = toTikz defaultTikzOptions cg in String.isSubstring "\\begin{tikzpicture}" tex andalso String.isSubstring "\\end{tikzpicture}" tex end` *)
  val toTikz : tikz_options -> GraphViz.compiled_graph -> string

  (* `toTikzFromLayout opts spec` renders an explicit `GraphGeom.layout` and
     `Graph.t` to TikZ/PGF `.tex` source.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `#scale opts` is
     non-positive or non-finite.

     Example: `let val g = Graph.fromEdges Graph.Directed {nodes = ["N0"], edges = []} val lay = GraphGeom.makeLayout {nodes = Vector.fromList [{node = 0, box = {minX = 0.0, minY = 0.0, maxX = 30.0, maxY = 20.0}, center = Geom2d.pt (15.0, 10.0), shape = GraphShape.Box}], ports = Vector.fromList [], clusters = Vector.fromList [], edges = Vector.fromList [], labels = Vector.fromList []} val tex = toTikzFromLayout standaloneTikzOptions {graph = g, layout = lay, nodeLabel = fn (_, s) => SOME s, edgeLabel = fn _ => NONE} in String.isSubstring "\\documentclass" tex end` *)
  val toTikzFromLayout : tikz_options -> {
    graph : ('n, 'e) Graph.t,
    layout : GraphGeom.layout,
    nodeLabel : Graph.node_id * 'n -> string option,
    edgeLabel : Graph.edge_id * 'e -> string option
  } -> string
end
