# signature DOT_VIZ

[DOT Visualization](../README.md) &rsaquo; Graphics &rsaquo; **DOT_VIZ**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 9 of 9 entries documented |
| Tests | not listed |
| Source | [lib/dot/viz/dot\_viz\_sig.sml](../../../../lib/dot/viz/dot_viz_sig.sml) |

## Synopsis

```sml
signature DOT_VIZ
structure DotViz :> DOT_VIZ
```

| Implementation |  | Source |
| --- | --- | --- |
| [`DotViz`](../str/DotViz.md) | Visual bridge between Graphviz DOT, HTML-like labels, and xdot streams and pure-native GraphViz diagrams, DrawTable layouts, and Draw.scene. | [lib/dot/viz/dot\_viz.sml](../../../../lib/dot/viz/dot_viz.sml) |

Visual bridge between Graphviz DOT, HTML-like labels, and `xdot` streams
and pure-native [`GraphViz`](../../graphviz/str/GraphViz.md) diagrams, [`DrawTable`](../../draw/str/DrawTable.md) layouts, and [`Draw.scene`](../../draw/sig/DRAW.md#type-scene).

## Contents

[HTML table conversion](#html-table-conversion) &middot;
[DOT \<-\> GraphViz conversion](#dot---graphviz-conversion) &middot;
[Direct scene rendering](#direct-scene-rendering) &middot;
[Positioned DOT / xdot export](#positioned-dot--xdot-export)

## Interface

<pre>
signature DOT_VIZ =
sig
  val <a href="#val-htmltodrawtable">htmlToDrawTable</a> : {
    <a href="#fld-htmltodrawtable.table">table</a> : DotHtml.table,
    <a href="#fld-htmltodrawtable.defaultfontsizept">defaultFontSizePt</a> : real,
    <a href="#fld-htmltodrawtable.defaultcolor">defaultColor</a> : Color.t,
    <a href="#fld-htmltodrawtable.defaultfill">defaultFill</a> : Color.t option,
    <a href="#fld-htmltodrawtable.colorscheme">colorscheme</a> : string option
  } -&gt; DrawTable.table
  val <a href="#val-fromdot">fromDot</a> : DotAst.graph -&gt; (DotAttr.node_attrs, DotAttr.edge_attrs) GraphViz.diagram
  val <a href="#val-fromdotwithbook">fromDotWithBook</a> : FontBook.t -&gt; DotAst.graph -&gt; (DotAttr.node_attrs, DotAttr.edge_attrs) GraphViz.diagram
  val <a href="#val-renderdot">renderDot</a> : FontBook.t -&gt; string -&gt; Draw.scene
  val <a href="#val-renderdotast">renderDotAst</a> : FontBook.t -&gt; DotAst.graph -&gt; Draw.scene
  val <a href="#val-topanel">toPanel</a> : DotAst.graph -&gt; VizFigure.panel
  val <a href="#val-renderxdot">renderXdot</a> : FontBook.t -&gt; DotAst.graph -&gt; Draw.scene
  val <a href="#val-renderxdotstring">renderXdotString</a> : FontBook.t -&gt; string -&gt; Draw.scene
  val <a href="#val-todotwithlayout">toDotWithLayout</a> : GraphViz.compiled_graph -&gt; DotAst.graph
end
</pre>

## HTML table conversion

### <a name="val-htmltodrawtable"></a>`htmlToDrawTable`

```sml
val htmlToDrawTable : {
  table : DotHtml.table,
  defaultFontSizePt : real,
  defaultColor : Color.t,
  defaultFill : Color.t option,
  colorscheme : string option
} -> DrawTable.table
```

`htmlToDrawTable cfg` converts a [`DotHtml.table`](../../dot/sig/DOT_HTML.md#type-table) AST into a [`DrawTable.table`](../../draw/sig/DRAW_TABLE.md#type-table).

Preserves `colspan`, `rowspan`, `<HR/>`, `<VR/>`, cell padding and spacing,
per-side borders, `STYLE="ROUNDED"`, `BGCOLOR`, [`COLOR`](../../color/sig/COLOR.md), inline `<FONT>`
color/size hints, `ALIGN`/`VALIGN`, and `PORT` names.

**Example** `case DotHtml.parse "<TABLE><TR><TD PORT=\"a\">x</TD><TD>y</TD></TR></TABLE>" of DotHtml.Table t => List.length (#cells (htmlToDrawTable {table = t, defaultFontSizePt = 10.0, defaultColor = Color.black, defaultFill = NONE, colorscheme = NONE})) = 2 | _ => false`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-htmltodrawtable.table"></a>`table` | `DotHtml.table` |  |
| <a name="fld-htmltodrawtable.defaultfontsizept"></a>`defaultFontSizePt` | `real` |  |
| <a name="fld-htmltodrawtable.defaultcolor"></a>`defaultColor` | `Color.t` |  |
| <a name="fld-htmltodrawtable.defaultfill"></a>`defaultFill` | `Color.t option` |  |
| <a name="fld-htmltodrawtable.colorscheme"></a>`colorscheme` | `string option` |  |

## DOT \<-\> GraphViz conversion

### <a name="val-fromdot"></a>`fromDot`

```sml
val fromDot : DotAst.graph -> (DotAttr.node_attrs, DotAttr.edge_attrs) GraphViz.diagram
```

`fromDot g` converts a [`DotAst.graph`](../../dot/sig/DOT_AST.md#type-graph) into a styled [`GraphViz.diagram`](../../graphviz/sig/GRAPH_VIZ.md#val-diagram).

Preserves clusters, `rankdir`, `layout` engine, `splines`, `overlap`,
`nodesep`, `ranksep`, node shapes including `record`/`Mrecord` and HTML
`<TABLE>` labels, ports/compasses, arrowheads, colors, styles, and fonts.

**Raises** [`DotError.DotError`](../../dot/sig/DOT_ERROR.md#exn-doterror) on invalid attribute values or exceeded limits.

**Example** `let val g = DotParse.parse "digraph G { rankdir=LR; a [shape=box]; a -> b; }" val d = fromDot g in Graph.nodeCount (GraphViz.graphOf d) = 2 andalso Graph.edgeCount (GraphViz.graphOf d) = 1 end`

### <a name="val-fromdotwithbook"></a>`fromDotWithBook`

```sml
val fromDotWithBook : FontBook.t -> DotAst.graph -> (DotAttr.node_attrs, DotAttr.edge_attrs) GraphViz.diagram
```

`fromDotWithBook book g` converts `g` into a [`GraphViz.diagram`](../../graphviz/sig/GRAPH_VIZ.md#val-diagram), measuring
HTML `<TABLE>` and `record` shapes against `book`.

**Raises** [`DotError.DotError`](../../dot/sig/DOT_ERROR.md#exn-doterror) on invalid attribute values or exceeded limits.

**Example** `let val g = DotParse.parse "digraph G { a -> b; }" val d = fromDotWithBook (FontBook.default ()) g in Graph.edgeCount (GraphViz.graphOf d) = 1 end`

## Direct scene rendering

### <a name="val-renderdot"></a>`renderDot`

```sml
val renderDot : FontBook.t -> string -> Draw.scene
```

`renderDot book src` parses DOT source `src`, builds a diagram, and renders it via [`GraphViz.toDraw`](../../graphviz/sig/GRAPH_VIZ.md#val-todraw).

**Raises** [`DotError.DotError`](../../dot/sig/DOT_ERROR.md#exn-doterror) on parse or attribute errors, or [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) on layout limit errors.

**Example** `let val sc = renderDot (FontBook.default ()) "digraph G { a [shape=box]; a -> b; }" in #widthPt sc > 0.0 andalso #heightPt sc > 0.0 end`

### <a name="val-renderdotast"></a>`renderDotAst`

```sml
val renderDotAst : FontBook.t -> DotAst.graph -> Draw.scene
```

`renderDotAst book g` converts [`DotAst.graph`](../../dot/sig/DOT_AST.md#type-graph) `g` and renders it via [`GraphViz.toDraw`](../../graphviz/sig/GRAPH_VIZ.md#val-todraw).

**Raises** [`DotError.DotError`](../../dot/sig/DOT_ERROR.md#exn-doterror) or [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) on invalid attributes or exceeded limits.

**Example** `let val sc = renderDotAst (FontBook.default ()) (DotParse.parse "digraph G { a -> b; }") in #widthPt sc > 0.0 end`

### <a name="val-topanel"></a>`toPanel`

```sml
val toPanel : DotAst.graph -> VizFigure.panel
```

`toPanel g` wraps [`DotAst.graph`](../../dot/sig/DOT_AST.md#type-graph) `g` as a [`VizFigure.panel`](../../viz/sig/VIZ_FIGURE.md#type-panel) composable inside heterogeneous figures.

**Raises** [`DotError.DotError`](../../dot/sig/DOT_ERROR.md#exn-doterror) or [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) during figure compilation on invalid attributes or exceeded limits.

**Example** `let val g = DotParse.parse "digraph G { a -> b; }" val comp = VizFigure.compile (FontBook.default ()) (VizFigure.single (toPanel g)) in Vector.length (#panels comp) = 1 end`

### <a name="val-renderxdot"></a>`renderXdot`

```sml
val renderXdot : FontBook.t -> DotAst.graph -> Draw.scene
```

`renderXdot book g` renders positioned `xdot` operations (`_draw_`, `_ldraw_`,
`_hdraw_`, `_tdraw_`, `_hldraw_`, `_tldraw_`, `xdot`) from `g` into [`Draw.scene`](../../draw/sig/DRAW.md#type-scene).

**Raises** [`DotError.DotError`](../../dot/sig/DOT_ERROR.md#exn-doterror) on malformed `xdot` streams or exceeded limits.

**Example** `let val g = DotParse.parse "digraph G { graph [bb=\"0,0,100,60\", _draw_=\"c 7 -#000000 e 50 30 20 10\"]; }" val sc = renderXdot (FontBook.default ()) g in Real.== (#widthPt sc, 100.0) andalso Real.== (#heightPt sc, 60.0) end`

### <a name="val-renderxdotstring"></a>`renderXdotString`

```sml
val renderXdotString : FontBook.t -> string -> Draw.scene
```

`renderXdotString book src` parses DOT/`xdot` source `src` and renders its `xdot` operations into [`Draw.scene`](../../draw/sig/DRAW.md#type-scene).

**Raises** [`DotError.DotError`](../../dot/sig/DOT_ERROR.md#exn-doterror) on DOT or `xdot` parse errors or exceeded limits.

**Example** `let val sc = renderXdotString (FontBook.default ()) "digraph G { a [_draw_=\"c 7 -#000000 e 40 30 20 15\"]; }" in #widthPt sc > 0.0 andalso #heightPt sc > 0.0 end`

## Positioned DOT / xdot export

### <a name="val-todotwithlayout"></a>`toDotWithLayout`

```sml
val toDotWithLayout : GraphViz.compiled_graph -> DotAst.graph
```

`toDotWithLayout cg` exports `cg` as a positioned [`DotAst.graph`](../../dot/sig/DOT_AST.md#type-graph).

Emits `bb`, `pos`, `lp`, `width`, `height`, `xdotversion`, and
`_draw_`/`_ldraw_`/`_hdraw_` `xdot` attributes.

**Example** `let val book = FontBook.default () val cg = GraphViz.compile book (GraphViz.chain () ["a", "b"]) val dotG = toDotWithLayout cg val txt = DotPrint.toString dotG in String.isSubstring "bb=" txt andalso String.isSubstring "pos=" txt andalso String.isSubstring "_draw_=" txt end`

---

<sub>Generated by runedoc from lib/dot/viz/dot\_viz\_sig.sml; do not edit.</sub>
