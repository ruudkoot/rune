# signature GRAPH_IO_VIZ

[Graph Format Visualization](../README.md) &rsaquo; Graphics &rsaquo; **GRAPH_IO_VIZ**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 24 of 24 entries documented |
| Tests | not listed |
| Source | [lib/graphio/viz/graphio\_viz\_sig.sml](../../../../lib/graphio/viz/graphio_viz_sig.sml) |

## Synopsis

```sml
signature GRAPH_IO_VIZ
structure GraphIoViz :> GRAPH_IO_VIZ
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GraphIoViz`](../str/GraphIoViz.md) | Bidirectional visual-geometry codecs between `lib/graphio` formats and `lib/graphviz`, plus TikZ/PGF `.tex` export and GEXF dynamic animation. | [lib/graphio/viz/graphio\_viz.sml](../../../../lib/graphio/viz/graphio_viz.sml) |

Bidirectional visual-geometry codecs between `lib/graphio` formats and
`lib/graphviz`, plus TikZ/PGF `.tex` export and GEXF dynamic animation.

## Contents

[Types](#types) &middot;
[yFiles GraphML](#yfiles-graphml) &middot;
[GEXF 1.3 viz:\* and Dynamic Animation](#gexf-13-viz-and-dynamic-animation) &middot;
[GML graphics](#gml-graphics) &middot;
[ELK JSON Layout Geometry](#elk-json-layout-geometry) &middot;
[TikZ / PGF LaTeX Export](#tikz--pgf-latex-export)

## Interface

<pre>
signature GRAPH_IO_VIZ =
sig
  type <a href="#type-node_style">node_style</a> = {
    <a href="#fld-node_style.fill">fill</a> : Color.t option,
    <a href="#fld-node_style.stroke">stroke</a> : Color.t option,
    <a href="#fld-node_style.strokewidthpt">strokeWidthPt</a> : real option,
    <a href="#fld-node_style.shape">shape</a> : GraphShape.t option,
    <a href="#fld-node_style.label">label</a> : string option
  }
  type <a href="#type-edge_style">edge_style</a> = {
    <a href="#fld-edge_style.stroke">stroke</a> : Color.t option,
    <a href="#fld-edge_style.widthpt">widthPt</a> : real option,
    <a href="#fld-edge_style.label">label</a> : string option,
    <a href="#fld-edge_style.curved">curved</a> : bool
  }
  type <a href="#type-tikz_options">tikz_options</a> = {
    <a href="#fld-tikz_options.standalone">standalone</a> : bool,
    <a href="#fld-tikz_options.documentclass">documentClass</a> : string,
    <a href="#fld-tikz_options.scale">scale</a> : real,
    <a href="#fld-tikz_options.unit">unit</a> : string,
    <a href="#fld-tikz_options.emitpreamblelibraries">emitPreambleLibraries</a> : bool,
    <a href="#fld-tikz_options.nodefilldefault">nodeFillDefault</a> : Color.t option,
    <a href="#fld-tikz_options.nodestrokedefault">nodeStrokeDefault</a> : Color.t option,
    <a href="#fld-tikz_options.edgestrokedefault">edgeStrokeDefault</a> : Color.t option,
    <a href="#fld-tikz_options.usecalccoords">useCalcCoords</a> : bool,
    <a href="#fld-tikz_options.flipy">flipY</a> : bool,
    <a href="#fld-tikz_options.showports">showPorts</a> : bool,
    <a href="#fld-tikz_options.showclusters">showClusters</a> : bool,
    <a href="#fld-tikz_options.title">title</a> : string option
  }
  val <a href="#val-extractyfiles">extractYfiles</a> : GraphMl.document -&gt; {
    <a href="#fld-extractyfiles.graph">graph</a> : (GraphMl.node_payload, GraphMl.edge_payload) Graph.t,
    <a href="#fld-extractyfiles.hierarchy">hierarchy</a> : GraphHierarchy.t,
    <a href="#fld-extractyfiles.layout">layout</a> : GraphGeom.layout,
    <a href="#fld-extractyfiles.nodestyles">nodeStyles</a> : (Graph.node_id * node_style) list,
    <a href="#fld-extractyfiles.edgestyles">edgeStyles</a> : (Graph.edge_id * edge_style) list
  }
  val <a href="#val-yfilestodiagram">yfilesToDiagram</a> : GraphMl.document -&gt; (GraphMl.node_payload, GraphMl.edge_payload) GraphViz.diagram
  val <a href="#val-injectyfiles">injectYfiles</a> : GraphMl.document * GraphGeom.layout -&gt; GraphMl.document
  val <a href="#val-toyfilesgraphml">toYfilesGraphMl</a> : {
    <a href="#fld-toyfilesgraphml.id">id</a> : string option,
    <a href="#fld-toyfilesgraphml.graph">graph</a> : ('n, 'e) Graph.t,
    <a href="#fld-toyfilesgraphml.hierarchy">hierarchy</a> : GraphHierarchy.t option,
    <a href="#fld-toyfilesgraphml.nodelabel">nodeLabel</a> : Graph.node_id * 'n -&gt; string option,
    <a href="#fld-toyfilesgraphml.edgelabel">edgeLabel</a> : Graph.edge_id * 'e -&gt; string option
  } -&gt; GraphViz.compiled_graph -&gt; GraphMl.document
  val <a href="#val-extractgexfviz">extractGexfViz</a> : Gexf.document -&gt; {
    <a href="#fld-extractgexfviz.graph">graph</a> : (Gexf.node_payload, Gexf.edge_payload) Graph.t,
    <a href="#fld-extractgexfviz.hierarchy">hierarchy</a> : GraphHierarchy.t,
    <a href="#fld-extractgexfviz.layout">layout</a> : GraphGeom.layout,
    <a href="#fld-extractgexfviz.nodestyles">nodeStyles</a> : (Graph.node_id * node_style) list,
    <a href="#fld-extractgexfviz.edgestyles">edgeStyles</a> : (Graph.edge_id * edge_style) list
  }
  val <a href="#val-injectgexfviz">injectGexfViz</a> : Gexf.document * GraphGeom.layout * {
    <a href="#fld-injectgexfviz.nodefill">nodeFill</a> : Graph.node_id -&gt; Color.t option
  } -&gt; Gexf.document
  val <a href="#val-togexfwithviz">toGexfWithViz</a> : {
    <a href="#fld-togexfwithviz.meta">meta</a> : Gexf.meta option,
    <a href="#fld-togexfwithviz.graph">graph</a> : ('n, 'e) Graph.t,
    <a href="#fld-togexfwithviz.hierarchy">hierarchy</a> : GraphHierarchy.t option,
    <a href="#fld-togexfwithviz.nodelabel">nodeLabel</a> : Graph.node_id * 'n -&gt; string option,
    <a href="#fld-togexfwithviz.edgelabel">edgeLabel</a> : Graph.edge_id * 'e -&gt; string option,
    <a href="#fld-togexfwithviz.nodecolor">nodeColor</a> : Graph.node_id * 'n -&gt; Color.t option
  } -&gt; GraphViz.compiled_graph -&gt; Gexf.document
  val <a href="#val-gexftodiagram">gexfToDiagram</a> : Gexf.document -&gt; (Gexf.node_payload, Gexf.edge_payload) GraphViz.diagram
  val <a href="#val-gexfdynamicframes">gexfDynamicFrames</a> : {
    <a href="#fld-gexfdynamicframes.book">book</a> : FontBook.t,
    <a href="#fld-gexfdynamicframes.theme">theme</a> : GraphTheme.t,
    <a href="#fld-gexfdynamicframes.frames">frames</a> : int,
    <a href="#fld-gexfdynamicframes.morph">morph</a> : GraphAnim.morph_options,
    <a href="#fld-gexfdynamicframes.sizept">sizePt</a> : (real * real) option,
    <a href="#fld-gexfdynamicframes.engine">engine</a> : GraphViz.layout_engine
  } -&gt; Gexf.document -&gt; Draw.scene vector
  val <a href="#val-extractgmlgraphics">extractGmlGraphics</a> : Gml.document -&gt; {
    <a href="#fld-extractgmlgraphics.graph">graph</a> : (Gml.node_payload, Gml.edge_payload) Graph.t,
    <a href="#fld-extractgmlgraphics.layout">layout</a> : GraphGeom.layout,
    <a href="#fld-extractgmlgraphics.nodestyles">nodeStyles</a> : (Graph.node_id * node_style) list,
    <a href="#fld-extractgmlgraphics.edgestyles">edgeStyles</a> : (Graph.edge_id * edge_style) list
  }
  val <a href="#val-injectgmlgraphics">injectGmlGraphics</a> : Gml.document * GraphGeom.layout -&gt; Gml.document
  val <a href="#val-togmlwithgraphics">toGmlWithGraphics</a> : {
    <a href="#fld-togmlwithgraphics.graph">graph</a> : ('n, 'e) Graph.t,
    <a href="#fld-togmlwithgraphics.nodelabel">nodeLabel</a> : Graph.node_id * 'n -&gt; string option,
    <a href="#fld-togmlwithgraphics.edgelabel">edgeLabel</a> : Graph.edge_id * 'e -&gt; string option,
    <a href="#fld-togmlwithgraphics.nodefill">nodeFill</a> : Graph.node_id * 'n -&gt; Color.t option,
    <a href="#fld-togmlwithgraphics.edgecolor">edgeColor</a> : Graph.edge_id * 'e -&gt; Color.t option
  } -&gt; GraphViz.compiled_graph -&gt; Gml.document
  val <a href="#val-gmltodiagram">gmlToDiagram</a> : Gml.document -&gt; (Gml.node_payload, Gml.edge_payload) GraphViz.diagram
  val <a href="#val-extractelklayout">extractElkLayout</a> : ElkIo.elk_node -&gt; {
    <a href="#fld-extractelklayout.graph">graph</a> : (ElkIo.elk_node, ElkIo.elk_edge) Graph.t,
    <a href="#fld-extractelklayout.hierarchy">hierarchy</a> : GraphHierarchy.t,
    <a href="#fld-extractelklayout.layout">layout</a> : GraphGeom.layout
  }
  val <a href="#val-injectelklayout">injectElkLayout</a> : ElkIo.elk_node * GraphGeom.layout -&gt; ElkIo.elk_node
  val <a href="#val-toelkwithlayout">toElkWithLayout</a> : {
    <a href="#fld-toelkwithlayout.rootid">rootId</a> : string,
    <a href="#fld-toelkwithlayout.graph">graph</a> : ('n, 'e) Graph.t,
    <a href="#fld-toelkwithlayout.hierarchy">hierarchy</a> : GraphHierarchy.t option,
    <a href="#fld-toelkwithlayout.nodelabel">nodeLabel</a> : Graph.node_id * 'n -&gt; string option,
    <a href="#fld-toelkwithlayout.edgelabel">edgeLabel</a> : Graph.edge_id * 'e -&gt; string option
  } -&gt; GraphViz.compiled_graph -&gt; ElkIo.elk_node
  val <a href="#val-elktodiagram">elkToDiagram</a> : ElkIo.elk_node -&gt; (ElkIo.elk_node, ElkIo.elk_edge) GraphViz.diagram
  val <a href="#val-defaulttikzoptions">defaultTikzOptions</a> : tikz_options
  val <a href="#val-standalonetikzoptions">standaloneTikzOptions</a> : tikz_options
  val <a href="#val-totikz">toTikz</a> : tikz_options -&gt; GraphViz.compiled_graph -&gt; string
  val <a href="#val-totikzfromlayout">toTikzFromLayout</a> : tikz_options -&gt; {
    <a href="#fld-totikzfromlayout.graph">graph</a> : ('n, 'e) Graph.t,
    <a href="#fld-totikzfromlayout.layout">layout</a> : GraphGeom.layout,
    <a href="#fld-totikzfromlayout.nodelabel">nodeLabel</a> : Graph.node_id * 'n -&gt; string option,
    <a href="#fld-totikzfromlayout.edgelabel">edgeLabel</a> : Graph.edge_id * 'e -&gt; string option
  } -&gt; string
end
</pre>

## Types

### <a name="type-node_style"></a>`node_style`

```sml
type node_style = {
  fill : Color.t option,
  stroke : Color.t option,
  strokeWidthPt : real option,
  shape : GraphShape.t option,
  label : string option
}
```

Extracted per-node visual styling attributes from a graph format.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-node_style.fill"></a>`fill` | `Color.t option` |  |
| <a name="fld-node_style.stroke"></a>`stroke` | `Color.t option` |  |
| <a name="fld-node_style.strokewidthpt"></a>`strokeWidthPt` | `real option` |  |
| <a name="fld-node_style.shape"></a>`shape` | `GraphShape.t option` |  |
| <a name="fld-node_style.label"></a>`label` | `string option` |  |

### <a name="type-edge_style"></a>`edge_style`

```sml
type edge_style = {
  stroke : Color.t option,
  widthPt : real option,
  label : string option,
  curved : bool
}
```

Extracted per-edge visual styling attributes from a graph format.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-edge_style.stroke"></a>`stroke` | `Color.t option` |  |
| <a name="fld-edge_style.widthpt"></a>`widthPt` | `real option` |  |
| <a name="fld-edge_style.label"></a>`label` | `string option` |  |
| <a name="fld-edge_style.curved"></a>`curved` | `bool` |  |

### <a name="type-tikz_options"></a>`tikz_options`

```sml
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
```

Options controlling TikZ and PGF `.tex` code generation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tikz_options.standalone"></a>`standalone` | `bool` |  |
| <a name="fld-tikz_options.documentclass"></a>`documentClass` | `string` |  |
| <a name="fld-tikz_options.scale"></a>`scale` | `real` |  |
| <a name="fld-tikz_options.unit"></a>`unit` | `string` |  |
| <a name="fld-tikz_options.emitpreamblelibraries"></a>`emitPreambleLibraries` | `bool` |  |
| <a name="fld-tikz_options.nodefilldefault"></a>`nodeFillDefault` | `Color.t option` |  |
| <a name="fld-tikz_options.nodestrokedefault"></a>`nodeStrokeDefault` | `Color.t option` |  |
| <a name="fld-tikz_options.edgestrokedefault"></a>`edgeStrokeDefault` | `Color.t option` |  |
| <a name="fld-tikz_options.usecalccoords"></a>`useCalcCoords` | `bool` |  |
| <a name="fld-tikz_options.flipy"></a>`flipY` | `bool` |  |
| <a name="fld-tikz_options.showports"></a>`showPorts` | `bool` |  |
| <a name="fld-tikz_options.showclusters"></a>`showClusters` | `bool` |  |
| <a name="fld-tikz_options.title"></a>`title` | `string option` |  |

## yFiles GraphML

### <a name="val-extractyfiles"></a>`extractYfiles`

```sml
val extractYfiles : GraphMl.document -> {
  graph : (GraphMl.node_payload, GraphMl.edge_payload) Graph.t,
  hierarchy : GraphHierarchy.t,
  layout : GraphGeom.layout,
  nodeStyles : (Graph.node_id * node_style) list,
  edgeStyles : (Graph.edge_id * edge_style) list
}
```

`extractYfiles doc` extracts graph topology, hierarchy, layout geometry,
and yFiles node/edge styles from a [`GraphMl.document`](../../graphio/sig/GRAPH_ML.md#type-document).

**Raises** [`GraphIoError.GraphIoError`](../../graphio/sig/GRAPH_IO_ERROR.md#exn-graphioerror) on invalid GraphML references or
malformed numeric yFiles attributes.

**Example** `let val xml = "<graphml xmlns=\"http://graphml.graphdrawing.org/xmlns\" xmlns:y=\"http://www.yworks.com/xml/graphml\"><key id=\"d0\" for=\"node\" yfiles.type=\"nodegraphics\"/><graph edgedefault=\"directed\"><node id=\"a\"><data key=\"d0\"><y:ShapeNode><y:Geometry x=\"10.0\" y=\"20.0\" width=\"40.0\" height=\"20.0\"/><y:NodeLabel>A</y:NodeLabel></y:ShapeNode></data></node></graph></graphml>" val r = extractYfiles (GraphMl.decode xml) in Vector.length (#nodes (#layout r)) = 1 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-extractyfiles.graph"></a>`graph` | `(GraphMl.node_payload, GraphMl.edge_payload) Graph.t` |  |
| <a name="fld-extractyfiles.hierarchy"></a>`hierarchy` | `GraphHierarchy.t` |  |
| <a name="fld-extractyfiles.layout"></a>`layout` | `GraphGeom.layout` |  |
| <a name="fld-extractyfiles.nodestyles"></a>`nodeStyles` | `(Graph.node_id * node_style) list` |  |
| <a name="fld-extractyfiles.edgestyles"></a>`edgeStyles` | `(Graph.edge_id * edge_style) list` |  |

### <a name="val-yfilestodiagram"></a>`yfilesToDiagram`

```sml
val yfilesToDiagram : GraphMl.document -> (GraphMl.node_payload, GraphMl.edge_payload) GraphViz.diagram
```

`yfilesToDiagram doc` converts a yFiles-annotated [`GraphMl.document`](../../graphio/sig/GRAPH_ML.md#type-document) into
a styled [`GraphViz.diagram`](../../graphviz/sig/GRAPH_VIZ.md#val-diagram) preserving layout and colors.

**Raises** [`GraphIoError.GraphIoError`](../../graphio/sig/GRAPH_IO_ERROR.md#exn-graphioerror) on invalid GraphML or yFiles data.

**Example** `let val xml = "<graphml xmlns=\"http://graphml.graphdrawing.org/xmlns\" xmlns:y=\"http://www.yworks.com/xml/graphml\"><key id=\"d0\" for=\"node\" yfiles.type=\"nodegraphics\"/><graph edgedefault=\"directed\"><node id=\"a\"><data key=\"d0\"><y:ShapeNode><y:Geometry x=\"0.0\" y=\"0.0\" width=\"50.0\" height=\"30.0\"/><y:NodeLabel>A</y:NodeLabel></y:ShapeNode></data></node></graph></graphml>" val cg = GraphViz.compile (FontBook.default ()) (yfilesToDiagram (GraphMl.decode xml)) in Vector.length (#nodes (#layout cg)) = 1 end`

### <a name="val-injectyfiles"></a>`injectYfiles`

```sml
val injectYfiles : GraphMl.document * GraphGeom.layout -> GraphMl.document
```

`injectYfiles (doc, lay)` injects `y:ShapeNode`, `y:GroupNode`,
`y:PolyLineEdge`/`y:BezierEdge`, and labels from `lay` into `doc`.

**Raises** [`GraphIoError.GraphIoError`](../../graphio/sig/GRAPH_IO_ERROR.md#exn-graphioerror) on invalid GraphML references.

**Example** `let val doc0 = GraphMl.decode "<graphml><graph edgedefault=\"directed\"><node id=\"a\"/><node id=\"b\"/><edge source=\"a\" target=\"b\"/></graph></graphml>" val lay = GraphGeom.makeLayout {nodes = Vector.fromList [{node = 0, box = {minX = 0.0, minY = 0.0, maxX = 40.0, maxY = 20.0}, center = Geom2d.pt (20.0, 10.0), shape = GraphShape.Box}, {node = 1, box = {minX = 80.0, minY = 0.0, maxX = 120.0, maxY = 20.0}, center = Geom2d.pt (100.0, 10.0), shape = GraphShape.Ellipse}], ports = Vector.fromList [], clusters = Vector.fromList [], edges = Vector.fromList [{edge = 0, segments = [Geom2d.SegLine (Geom2d.pt (40.0, 10.0), Geom2d.pt (80.0, 10.0))], bendPoints = [], junctionPoints = [], srcPort = NONE, dstPort = NONE}], labels = Vector.fromList []} val doc1 = injectYfiles (doc0, lay) val r = extractYfiles doc1 in Vector.length (#nodes (#layout r)) = 2 andalso Vector.length (#edges (#layout r)) = 1 end`

### <a name="val-toyfilesgraphml"></a>`toYfilesGraphMl`

```sml
val toYfilesGraphMl : {
  id : string option,
  graph : ('n, 'e) Graph.t,
  hierarchy : GraphHierarchy.t option,
  nodeLabel : Graph.node_id * 'n -> string option,
  edgeLabel : Graph.edge_id * 'e -> string option
} -> GraphViz.compiled_graph -> GraphMl.document
```

`toYfilesGraphMl spec cg` builds a yFiles-annotated [`GraphMl.document`](../../graphio/sig/GRAPH_ML.md#type-document) from
compiled graph `cg`.

**Example** `let val d = GraphViz.withNodeLabel (fn (_, s) => SOME s) (GraphViz.chain () ["A", "B"]) val cg = GraphViz.compile (FontBook.default ()) d val doc = toYfilesGraphMl {id = SOME "g", graph = GraphViz.graphOf d, hierarchy = NONE, nodeLabel = fn (_, s) => SOME s, edgeLabel = fn _ => NONE} cg val r = extractYfiles doc in Vector.length (#nodes (#layout r)) = 2 andalso Vector.length (#edges (#layout r)) = 1 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-toyfilesgraphml.id"></a>`id` | `string option` |  |
| <a name="fld-toyfilesgraphml.graph"></a>`graph` | `('n, 'e) Graph.t` |  |
| <a name="fld-toyfilesgraphml.hierarchy"></a>`hierarchy` | `GraphHierarchy.t option` |  |
| <a name="fld-toyfilesgraphml.nodelabel"></a>`nodeLabel` | `Graph.node_id * 'n -> string option` |  |
| <a name="fld-toyfilesgraphml.edgelabel"></a>`edgeLabel` | `Graph.edge_id * 'e -> string option` |  |

## GEXF 1.3 viz:\* and Dynamic Animation

### <a name="val-extractgexfviz"></a>`extractGexfViz`

```sml
val extractGexfViz : Gexf.document -> {
  graph : (Gexf.node_payload, Gexf.edge_payload) Graph.t,
  hierarchy : GraphHierarchy.t,
  layout : GraphGeom.layout,
  nodeStyles : (Graph.node_id * node_style) list,
  edgeStyles : (Graph.edge_id * edge_style) list
}
```

`extractGexfViz doc` extracts `viz:position`, `viz:size`, `viz:color`, and
`viz:shape` from a [`Gexf.document`](../../graphio/sig/GEXF.md#type-document).

**Raises** [`GraphIoError.GraphIoError`](../../graphio/sig/GRAPH_IO_ERROR.md#exn-graphioerror) on invalid GEXF or malformed `viz:*`
attributes.

**Example** `let val xml = "<gexf xmlns=\"http://gexf.net/1.3\" xmlns:viz=\"http://gexf.net/1.3/viz\" version=\"1.3\"><graph><nodes><node id=\"n0\" label=\"A\"><viz:position x=\"10.0\" y=\"20.0\" z=\"0.0\"/><viz:size value=\"16.0\"/><viz:color r=\"255\" g=\"0\" b=\"0\" a=\"1.0\"/><viz:shape value=\"disc\"/></node></nodes><edges/></graph></gexf>" val r = extractGexfViz (Gexf.decode xml) in Vector.length (#nodes (#layout r)) = 1 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-extractgexfviz.graph"></a>`graph` | `(Gexf.node_payload, Gexf.edge_payload) Graph.t` |  |
| <a name="fld-extractgexfviz.hierarchy"></a>`hierarchy` | `GraphHierarchy.t` |  |
| <a name="fld-extractgexfviz.layout"></a>`layout` | `GraphGeom.layout` |  |
| <a name="fld-extractgexfviz.nodestyles"></a>`nodeStyles` | `(Graph.node_id * node_style) list` |  |
| <a name="fld-extractgexfviz.edgestyles"></a>`edgeStyles` | `(Graph.edge_id * edge_style) list` |  |

### <a name="val-injectgexfviz"></a>`injectGexfViz`

```sml
val injectGexfViz : Gexf.document * GraphGeom.layout * {
  nodeFill : Graph.node_id -> Color.t option
} -> Gexf.document
```

`injectGexfViz (doc, lay, cfg)` injects `viz:position`, `viz:size`,
`viz:color`, and `viz:shape` extensions into `doc`.

**Raises** [`GraphIoError.GraphIoError`](../../graphio/sig/GRAPH_IO_ERROR.md#exn-graphioerror) on invalid GEXF structure.

**Example** `let val doc0 = Gexf.decode "<gexf version=\"1.3\"><graph><nodes><node id=\"n0\"/></nodes><edges/></graph></gexf>" val lay = GraphGeom.makeLayout {nodes = Vector.fromList [{node = 0, box = {minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 20.0}, center = Geom2d.pt (10.0, 10.0), shape = GraphShape.Circle}], ports = Vector.fromList [], clusters = Vector.fromList [], edges = Vector.fromList [], labels = Vector.fromList []} val doc1 = injectGexfViz (doc0, lay, {nodeFill = fn _ => SOME Color.black}) val r = extractGexfViz doc1 in Vector.length (#nodes (#layout r)) = 1 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-injectgexfviz.nodefill"></a>`nodeFill` | `Graph.node_id -> Color.t option` |  |

### <a name="val-togexfwithviz"></a>`toGexfWithViz`

```sml
val toGexfWithViz : {
  meta : Gexf.meta option,
  graph : ('n, 'e) Graph.t,
  hierarchy : GraphHierarchy.t option,
  nodeLabel : Graph.node_id * 'n -> string option,
  edgeLabel : Graph.edge_id * 'e -> string option,
  nodeColor : Graph.node_id * 'n -> Color.t option
} -> GraphViz.compiled_graph -> Gexf.document
```

`toGexfWithViz spec cg` builds a [`Gexf.document`](../../graphio/sig/GEXF.md#type-document) with `viz:*` geometry
and colors from compiled graph `cg`.

**Example** `let val d = GraphViz.chain () ["a", "b"] val cg = GraphViz.compile (FontBook.default ()) d val doc = toGexfWithViz {meta = NONE, graph = GraphViz.graphOf d, hierarchy = NONE, nodeLabel = fn (_, s) => SOME s, edgeLabel = fn _ => NONE, nodeColor = fn _ => SOME Color.black} cg val r = extractGexfViz doc in Graph.nodeCount (#graph r) = 2 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-togexfwithviz.meta"></a>`meta` | `Gexf.meta option` |  |
| <a name="fld-togexfwithviz.graph"></a>`graph` | `('n, 'e) Graph.t` |  |
| <a name="fld-togexfwithviz.hierarchy"></a>`hierarchy` | `GraphHierarchy.t option` |  |
| <a name="fld-togexfwithviz.nodelabel"></a>`nodeLabel` | `Graph.node_id * 'n -> string option` |  |
| <a name="fld-togexfwithviz.edgelabel"></a>`edgeLabel` | `Graph.edge_id * 'e -> string option` |  |
| <a name="fld-togexfwithviz.nodecolor"></a>`nodeColor` | `Graph.node_id * 'n -> Color.t option` |  |

### <a name="val-gexftodiagram"></a>`gexfToDiagram`

```sml
val gexfToDiagram : Gexf.document -> (Gexf.node_payload, Gexf.edge_payload) GraphViz.diagram
```

`gexfToDiagram doc` converts a [`Gexf.document`](../../graphio/sig/GEXF.md#type-document) into a styled
[`GraphViz.diagram`](../../graphviz/sig/GRAPH_VIZ.md#val-diagram) using its `viz:*` geometry and attributes.

**Raises** [`GraphIoError.GraphIoError`](../../graphio/sig/GRAPH_IO_ERROR.md#exn-graphioerror) on invalid GEXF or `viz:*` syntax.

**Example** `let val xml = "<gexf xmlns=\"http://gexf.net/1.3\" xmlns:viz=\"http://gexf.net/1.3/viz\" version=\"1.3\"><graph><nodes><node id=\"a\" label=\"A\"><viz:position x=\"0.0\" y=\"0.0\"/><viz:size value=\"20.0\"/></node></nodes><edges/></graph></gexf>" val cg = GraphViz.compile (FontBook.default ()) (gexfToDiagram (Gexf.decode xml)) in Vector.length (#nodes (#layout cg)) = 1 end`

### <a name="val-gexfdynamicframes"></a>`gexfDynamicFrames`

```sml
val gexfDynamicFrames : {
  book : FontBook.t,
  theme : GraphTheme.t,
  frames : int,
  morph : GraphAnim.morph_options,
  sizePt : (real * real) option,
  engine : GraphViz.layout_engine
} -> Gexf.document -> Draw.scene vector
```

`gexfDynamicFrames cfg doc` plays back temporal [`Gexf.document`](../../graphio/sig/GEXF.md#type-document) `doc` via
[`GraphDynamic`](../../graph/str/GraphDynamic.md) and [`GraphAnim`](../../graphviz/str/GraphAnim.md) into animated [`Draw.scene`](../../draw/sig/DRAW.md#type-scene) frames.

**Raises** [`GraphIoError.GraphIoError`](../../graphio/sig/GRAPH_IO_ERROR.md#exn-graphioerror) on malformed GEXF temporal data or
[`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) if `#frames cfg < 1`.

**Example** `let val xml = "<gexf version=\"1.3\"><graph mode=\"dynamic\" timeformat=\"double\"><nodes><node id=\"a\" start=\"0.0\" end=\"10.0\"/><node id=\"b\" start=\"2.0\" end=\"8.0\"/></nodes><edges><edge source=\"a\" target=\"b\" start=\"3.0\" end=\"7.0\"/></edges></graph></gexf>" val fs = gexfDynamicFrames {book = FontBook.default (), theme = GraphTheme.publication, frames = 4, morph = GraphAnim.defaultMorph, sizePt = SOME (200.0, 140.0), engine = GraphViz.LayoutAuto} (Gexf.decode xml) in Vector.length fs = 4 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gexfdynamicframes.book"></a>`book` | `FontBook.t` |  |
| <a name="fld-gexfdynamicframes.theme"></a>`theme` | `GraphTheme.t` |  |
| <a name="fld-gexfdynamicframes.frames"></a>`frames` | `int` |  |
| <a name="fld-gexfdynamicframes.morph"></a>`morph` | `GraphAnim.morph_options` |  |
| <a name="fld-gexfdynamicframes.sizept"></a>`sizePt` | `(real * real) option` |  |
| <a name="fld-gexfdynamicframes.engine"></a>`engine` | `GraphViz.layout_engine` |  |

## GML graphics

### <a name="val-extractgmlgraphics"></a>`extractGmlGraphics`

```sml
val extractGmlGraphics : Gml.document -> {
  graph : (Gml.node_payload, Gml.edge_payload) Graph.t,
  layout : GraphGeom.layout,
  nodeStyles : (Graph.node_id * node_style) list,
  edgeStyles : (Graph.edge_id * edge_style) list
}
```

`extractGmlGraphics doc` extracts `graphics` node boxes, shapes, fills,
and edge `Line` polylines from a [`Gml.document`](../../graphio/sig/GML.md#type-document).

**Raises** [`GraphIoError.GraphIoError`](../../graphio/sig/GRAPH_IO_ERROR.md#exn-graphioerror) on invalid GML structure.

**Example** `let val gml = "graph [ directed 1 node [ id 1 graphics [ x 10.0 y 20.0 w 30.0 h 20.0 type \"rectangle\" ] ] node [ id 2 graphics [ x 80.0 y 20.0 w 30.0 h 20.0 ] ] edge [ source 1 target 2 graphics [ Line [ point [ x 25.0 y 20.0 ] point [ x 65.0 y 20.0 ] ] ] ] ]" val r = extractGmlGraphics (Gml.decode gml) in Vector.length (#nodes (#layout r)) = 2 andalso Vector.length (#edges (#layout r)) = 1 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-extractgmlgraphics.graph"></a>`graph` | `(Gml.node_payload, Gml.edge_payload) Graph.t` |  |
| <a name="fld-extractgmlgraphics.layout"></a>`layout` | `GraphGeom.layout` |  |
| <a name="fld-extractgmlgraphics.nodestyles"></a>`nodeStyles` | `(Graph.node_id * node_style) list` |  |
| <a name="fld-extractgmlgraphics.edgestyles"></a>`edgeStyles` | `(Graph.edge_id * edge_style) list` |  |

### <a name="val-injectgmlgraphics"></a>`injectGmlGraphics`

```sml
val injectGmlGraphics : Gml.document * GraphGeom.layout -> Gml.document
```

`injectGmlGraphics (doc, lay)` updates or inserts `graphics` blocks on
nodes and edges in `doc` from `lay`.

**Raises** [`GraphIoError.GraphIoError`](../../graphio/sig/GRAPH_IO_ERROR.md#exn-graphioerror) on invalid GML structure.

**Example** `let val doc0 = Gml.decode "graph [ directed 1 node [ id 1 ] node [ id 2 ] edge [ source 1 target 2 ] ]" val lay = GraphGeom.makeLayout {nodes = Vector.fromList [{node = 0, box = {minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 20.0}, center = Geom2d.pt (10.0, 10.0), shape = GraphShape.Box}, {node = 1, box = {minX = 60.0, minY = 0.0, maxX = 80.0, maxY = 20.0}, center = Geom2d.pt (70.0, 10.0), shape = GraphShape.Box}], ports = Vector.fromList [], clusters = Vector.fromList [], edges = Vector.fromList [{edge = 0, segments = [Geom2d.SegLine (Geom2d.pt (20.0, 10.0), Geom2d.pt (60.0, 10.0))], bendPoints = [], junctionPoints = [], srcPort = NONE, dstPort = NONE}], labels = Vector.fromList []} val doc1 = injectGmlGraphics (doc0, lay) val r = extractGmlGraphics doc1 in Vector.length (#edges (#layout r)) = 1 end`

### <a name="val-togmlwithgraphics"></a>`toGmlWithGraphics`

```sml
val toGmlWithGraphics : {
  graph : ('n, 'e) Graph.t,
  nodeLabel : Graph.node_id * 'n -> string option,
  edgeLabel : Graph.edge_id * 'e -> string option,
  nodeFill : Graph.node_id * 'n -> Color.t option,
  edgeColor : Graph.edge_id * 'e -> Color.t option
} -> GraphViz.compiled_graph -> Gml.document
```

`toGmlWithGraphics spec cg` builds a [`Gml.document`](../../graphio/sig/GML.md#type-document) with `graphics` blocks
from compiled graph `cg`.

**Example** `let val d = GraphViz.chain () ["x", "y"] val cg = GraphViz.compile (FontBook.default ()) d val doc = toGmlWithGraphics {graph = GraphViz.graphOf d, nodeLabel = fn (_, s) => SOME s, edgeLabel = fn _ => NONE, nodeFill = fn _ => NONE, edgeColor = fn _ => NONE} cg val r = extractGmlGraphics doc in Graph.nodeCount (#graph r) = 2 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-togmlwithgraphics.graph"></a>`graph` | `('n, 'e) Graph.t` |  |
| <a name="fld-togmlwithgraphics.nodelabel"></a>`nodeLabel` | `Graph.node_id * 'n -> string option` |  |
| <a name="fld-togmlwithgraphics.edgelabel"></a>`edgeLabel` | `Graph.edge_id * 'e -> string option` |  |
| <a name="fld-togmlwithgraphics.nodefill"></a>`nodeFill` | `Graph.node_id * 'n -> Color.t option` |  |
| <a name="fld-togmlwithgraphics.edgecolor"></a>`edgeColor` | `Graph.edge_id * 'e -> Color.t option` |  |

### <a name="val-gmltodiagram"></a>`gmlToDiagram`

```sml
val gmlToDiagram : Gml.document -> (Gml.node_payload, Gml.edge_payload) GraphViz.diagram
```

`gmlToDiagram doc` converts a [`Gml.document`](../../graphio/sig/GML.md#type-document) with `graphics` into a
styled [`GraphViz.diagram`](../../graphviz/sig/GRAPH_VIZ.md#val-diagram).

**Raises** [`GraphIoError.GraphIoError`](../../graphio/sig/GRAPH_IO_ERROR.md#exn-graphioerror) on invalid GML structure.

**Example** `let val doc = Gml.decode "graph [ node [ id 1 label \"One\" graphics [ x 20.0 y 20.0 w 40.0 h 20.0 ] ] ]" val cg = GraphViz.compile (FontBook.default ()) (gmlToDiagram doc) in Vector.length (#nodes (#layout cg)) = 1 end`

## ELK JSON Layout Geometry

### <a name="val-extractelklayout"></a>`extractElkLayout`

```sml
val extractElkLayout : ElkIo.elk_node -> {
  graph : (ElkIo.elk_node, ElkIo.elk_edge) Graph.t,
  hierarchy : GraphHierarchy.t,
  layout : GraphGeom.layout
}
```

`extractElkLayout root` extracts hierarchical global coordinates, ports,
edge sections, bends, and junction points into [`GraphGeom.layout`](../../graphviz/sig/GRAPH_GEOM.md#type-layout).

**Raises** [`GraphIoError.GraphIoError`](../../graphio/sig/GRAPH_IO_ERROR.md#exn-graphioerror) on invalid ELK references.

**Example** `let val elk = ElkIo.decodeJson "{\"id\":\"root\",\"children\":[{\"id\":\"a\",\"x\":10,\"y\":10,\"width\":30,\"height\":20},{\"id\":\"b\",\"x\":80,\"y\":10,\"width\":30,\"height\":20}],\"edges\":[{\"id\":\"e0\",\"sources\":[\"a\"],\"targets\":[\"b\"],\"sections\":[{\"startPoint\":{\"x\":40,\"y\":20},\"bendPoints\":[{\"x\":60,\"y\":20}],\"endPoint\":{\"x\":80,\"y\":20}}],\"junctionPoints\":[{\"x\":60,\"y\":20}]}]}" val r = extractElkLayout elk in Vector.length (#nodes (#layout r)) = 2 andalso Vector.length (#edges (#layout r)) = 1 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-extractelklayout.graph"></a>`graph` | `(ElkIo.elk_node, ElkIo.elk_edge) Graph.t` |  |
| <a name="fld-extractelklayout.hierarchy"></a>`hierarchy` | `GraphHierarchy.t` |  |
| <a name="fld-extractelklayout.layout"></a>`layout` | `GraphGeom.layout` |  |

### <a name="val-injectelklayout"></a>`injectElkLayout`

```sml
val injectElkLayout : ElkIo.elk_node * GraphGeom.layout -> ElkIo.elk_node
```

`injectElkLayout (root, lay)` writes `x`, `y`, `width`, `height`, ports,
edge sections, bendPoints, and junctionPoints from `lay` into `root`.

**Raises** [`GraphIoError.GraphIoError`](../../graphio/sig/GRAPH_IO_ERROR.md#exn-graphioerror) on invalid ELK references.

**Example** `let val elk0 = ElkIo.decodeJson "{\"id\":\"root\",\"children\":[{\"id\":\"a\"},{\"id\":\"b\"}],\"edges\":[{\"id\":\"e0\",\"sources\":[\"a\"],\"targets\":[\"b\"]}]}" val lay = GraphGeom.makeLayout {nodes = Vector.fromList [{node = 0, box = {minX = 0.0, minY = 0.0, maxX = 30.0, maxY = 20.0}, center = Geom2d.pt (15.0, 10.0), shape = GraphShape.Box}, {node = 1, box = {minX = 70.0, minY = 0.0, maxX = 100.0, maxY = 20.0}, center = Geom2d.pt (85.0, 10.0), shape = GraphShape.Box}], ports = Vector.fromList [], clusters = Vector.fromList [], edges = Vector.fromList [{edge = 0, segments = [Geom2d.SegLine (Geom2d.pt (30.0, 10.0), Geom2d.pt (70.0, 10.0))], bendPoints = [Geom2d.pt (50.0, 10.0)], junctionPoints = [], srcPort = NONE, dstPort = NONE}], labels = Vector.fromList []} val elk1 = injectElkLayout (elk0, lay) val r = extractElkLayout elk1 in Vector.length (#edges (#layout r)) = 1 end`

### <a name="val-toelkwithlayout"></a>`toElkWithLayout`

```sml
val toElkWithLayout : {
  rootId : string,
  graph : ('n, 'e) Graph.t,
  hierarchy : GraphHierarchy.t option,
  nodeLabel : Graph.node_id * 'n -> string option,
  edgeLabel : Graph.edge_id * 'e -> string option
} -> GraphViz.compiled_graph -> ElkIo.elk_node
```

`toElkWithLayout spec cg` constructs a positioned [`ElkIo.elk_node`](../../graphio/sig/ELK_IO.md#type-elk_node) tree
from compiled graph `cg`.

**Example** `let val d = GraphViz.chain () ["a", "b"] val cg = GraphViz.compile (FontBook.default ()) d val elk = toElkWithLayout {rootId = "root", graph = GraphViz.graphOf d, hierarchy = NONE, nodeLabel = fn (_, s) => SOME s, edgeLabel = fn _ => NONE} cg val r = extractElkLayout elk in Vector.length (#nodes (#layout r)) = 2 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-toelkwithlayout.rootid"></a>`rootId` | `string` |  |
| <a name="fld-toelkwithlayout.graph"></a>`graph` | `('n, 'e) Graph.t` |  |
| <a name="fld-toelkwithlayout.hierarchy"></a>`hierarchy` | `GraphHierarchy.t option` |  |
| <a name="fld-toelkwithlayout.nodelabel"></a>`nodeLabel` | `Graph.node_id * 'n -> string option` |  |
| <a name="fld-toelkwithlayout.edgelabel"></a>`edgeLabel` | `Graph.edge_id * 'e -> string option` |  |

### <a name="val-elktodiagram"></a>`elkToDiagram`

```sml
val elkToDiagram : ElkIo.elk_node -> (ElkIo.elk_node, ElkIo.elk_edge) GraphViz.diagram
```

`elkToDiagram root` converts an [`ElkIo.elk_node`](../../graphio/sig/ELK_IO.md#type-elk_node) into a styled
[`GraphViz.diagram`](../../graphviz/sig/GRAPH_VIZ.md#val-diagram).

**Raises** [`GraphIoError.GraphIoError`](../../graphio/sig/GRAPH_IO_ERROR.md#exn-graphioerror) on invalid ELK references.

**Example** `let val elk = ElkIo.decodeJson "{\"id\":\"root\",\"children\":[{\"id\":\"a\",\"x\":0,\"y\":0,\"width\":40,\"height\":20}]}" val cg = GraphViz.compile (FontBook.default ()) (elkToDiagram elk) in Vector.length (#nodes (#layout cg)) = 1 end`

## TikZ / PGF LaTeX Export

### <a name="val-defaulttikzoptions"></a>`defaultTikzOptions`

```sml
val defaultTikzOptions : tikz_options
```

Default TikZ export options emitting an embeddable `tikzpicture` body.

**Example** `not (#standalone defaultTikzOptions) andalso #flipY defaultTikzOptions`

### <a name="val-standalonetikzoptions"></a>`standaloneTikzOptions`

```sml
val standaloneTikzOptions : tikz_options
```

Standalone TikZ export options emitting a complete `.tex` document.

**Example** `#standalone standaloneTikzOptions andalso #documentClass standaloneTikzOptions = "article"`

### <a name="val-totikz"></a>`toTikz`

```sml
val toTikz : tikz_options -> GraphViz.compiled_graph -> string
```

`toTikz opts cg` renders compiled graph `cg` to clean TikZ/PGF `.tex`
source using `opts`.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `#scale opts` is
non-positive or non-finite.

**Example** `let val d = GraphViz.withNodeLabel (fn (_, s) => SOME s) (GraphViz.chain () ["A", "B"]) val cg = GraphViz.compile (FontBook.default ()) d val tex = toTikz defaultTikzOptions cg in String.isSubstring "\\begin{tikzpicture}" tex andalso String.isSubstring "\\end{tikzpicture}" tex end`

### <a name="val-totikzfromlayout"></a>`toTikzFromLayout`

```sml
val toTikzFromLayout : tikz_options -> {
  graph : ('n, 'e) Graph.t,
  layout : GraphGeom.layout,
  nodeLabel : Graph.node_id * 'n -> string option,
  edgeLabel : Graph.edge_id * 'e -> string option
} -> string
```

`toTikzFromLayout opts spec` renders an explicit [`GraphGeom.layout`](../../graphviz/sig/GRAPH_GEOM.md#type-layout) and
[`Graph.t`](../../graph/sig/GRAPH.md#type-t) to TikZ/PGF `.tex` source.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `#scale opts` is
non-positive or non-finite.

**Example** `let val g = Graph.fromEdges Graph.Directed {nodes = ["N0"], edges = []} val lay = GraphGeom.makeLayout {nodes = Vector.fromList [{node = 0, box = {minX = 0.0, minY = 0.0, maxX = 30.0, maxY = 20.0}, center = Geom2d.pt (15.0, 10.0), shape = GraphShape.Box}], ports = Vector.fromList [], clusters = Vector.fromList [], edges = Vector.fromList [], labels = Vector.fromList []} val tex = toTikzFromLayout standaloneTikzOptions {graph = g, layout = lay, nodeLabel = fn (_, s) => SOME s, edgeLabel = fn _ => NONE} in String.isSubstring "\\documentclass" tex end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-totikzfromlayout.graph"></a>`graph` | `('n, 'e) Graph.t` |  |
| <a name="fld-totikzfromlayout.layout"></a>`layout` | `GraphGeom.layout` |  |
| <a name="fld-totikzfromlayout.nodelabel"></a>`nodeLabel` | `Graph.node_id * 'n -> string option` |  |
| <a name="fld-totikzfromlayout.edgelabel"></a>`edgeLabel` | `Graph.edge_id * 'e -> string option` |  |

---

<sub>Generated by runedoc from lib/graphio/viz/graphio\_viz\_sig.sml; do not edit.</sub>
