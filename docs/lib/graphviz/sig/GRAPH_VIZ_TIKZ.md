# signature GRAPH_VIZ_TIKZ

[Graph Visualization](../README.md) &rsaquo; Graphics &rsaquo; **GRAPH_VIZ_TIKZ**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 5 of 5 entries documented |
| Tests | not listed |
| Source | [lib/graphviz/graphviz\_tikz\_sig.sml](../../../../lib/graphviz/graphviz_tikz_sig.sml) |

## Synopsis

```sml
signature GRAPH_VIZ_TIKZ
structure GraphVizTikz :> GRAPH_VIZ_TIKZ
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GraphVizTikz`](../str/GraphVizTikz.md) | Standalone and embeddable TikZ/PGF `.tex` export for compiled GraphViz diagrams and explicit GraphGeom.layout scenes. | [lib/graphviz/graphviz\_tikz.sml](../../../../lib/graphviz/graphviz_tikz.sml) |

Standalone and embeddable TikZ/PGF `.tex` export for compiled [`GraphViz`](../str/GraphViz.md)
diagrams and explicit [`GraphGeom.layout`](../sig/GRAPH_GEOM.md#type-layout) scenes.

## Contents

[Types](#types) &middot;
[Defaults and TikZ export](#defaults-and-tikz-export)

## Interface

<pre>
signature GRAPH_VIZ_TIKZ =
sig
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

## Defaults and TikZ export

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

`toTikzFromLayout opts spec` renders an explicit [`GraphGeom.layout`](../sig/GRAPH_GEOM.md#type-layout) and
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

<sub>Generated by runedoc from lib/graphviz/graphviz\_tikz\_sig.sml; do not edit.</sub>
