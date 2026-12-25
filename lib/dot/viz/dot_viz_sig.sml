(* Visual bridge between Graphviz DOT, HTML-like labels, and `xdot` streams
   and pure-native `GraphViz` diagrams, `DrawTable` layouts, and `Draw.scene`.

   Area: Graphics *)
signature DOT_VIZ =
sig
  (* ---- HTML table conversion ---- *)

  (* `htmlToDrawTable cfg` converts a `DotHtml.table` AST into a `DrawTable.table`.

     Preserves `colspan`, `rowspan`, `<HR/>`, `<VR/>`, cell padding and spacing,
     per-side borders, `STYLE="ROUNDED"`, `BGCOLOR`, `COLOR`, inline `<FONT>`
     color/size hints, `ALIGN`/`VALIGN`, and `PORT` names.

     Example: `case DotHtml.parse "<TABLE><TR><TD PORT=\"a\">x</TD><TD>y</TD></TR></TABLE>" of DotHtml.Table t => List.length (#cells (htmlToDrawTable {table = t, defaultFontSizePt = 10.0, defaultColor = Color.black, defaultFill = NONE, colorscheme = NONE})) = 2 | _ => false` *)
  val htmlToDrawTable : {
    table : DotHtml.table,
    defaultFontSizePt : real,
    defaultColor : Color.t,
    defaultFill : Color.t option,
    colorscheme : string option
  } -> DrawTable.table

  (* ---- DOT <-> GraphViz conversion ---- *)

  (* `fromDot g` converts a `DotAst.graph` into a styled `GraphViz.diagram`.

     Preserves clusters, `rankdir`, `layout` engine, `splines`, `overlap`,
     `nodesep`, `ranksep`, node shapes including `record`/`Mrecord` and HTML
     `<TABLE>` labels, ports/compasses, arrowheads, colors, styles, and fonts.

     Raises: `DotError.DotError` on invalid attribute values or exceeded limits.

     Example: `let val g = DotParse.parse "digraph G { rankdir=LR; a [shape=box]; a -> b; }" val d = fromDot g in Graph.nodeCount (GraphViz.graphOf d) = 2 andalso Graph.edgeCount (GraphViz.graphOf d) = 1 end` *)
  val fromDot : DotAst.graph -> (DotAttr.node_attrs, DotAttr.edge_attrs) GraphViz.diagram

  (* `fromDotWithBook book g` converts `g` into a `GraphViz.diagram`, measuring
     HTML `<TABLE>` and `record` shapes against `book`.

     Raises: `DotError.DotError` on invalid attribute values or exceeded limits.

     Example: `let val g = DotParse.parse "digraph G { a -> b; }" val d = fromDotWithBook (FontBook.default ()) g in Graph.edgeCount (GraphViz.graphOf d) = 1 end` *)
  val fromDotWithBook : FontBook.t -> DotAst.graph -> (DotAttr.node_attrs, DotAttr.edge_attrs) GraphViz.diagram

  (* ---- Direct scene rendering ---- *)

  (* `renderDot book src` parses DOT source `src`, builds a diagram, and renders it via `GraphViz.toDraw`.

     Raises: `DotError.DotError` on parse or attribute errors, or `GraphError.GraphError` on layout limit errors.

     Example: `let val sc = renderDot (FontBook.default ()) "digraph G { a [shape=box]; a -> b; }" in #widthPt sc > 0.0 andalso #heightPt sc > 0.0 end` *)
  val renderDot : FontBook.t -> string -> Draw.scene

  (* `renderDotAst book g` converts `DotAst.graph` `g` and renders it via `GraphViz.toDraw`.

     Raises: `DotError.DotError` or `GraphError.GraphError` on invalid attributes or exceeded limits.

     Example: `let val sc = renderDotAst (FontBook.default ()) (DotParse.parse "digraph G { a -> b; }") in #widthPt sc > 0.0 end` *)
  val renderDotAst : FontBook.t -> DotAst.graph -> Draw.scene

  (* `toPanel g` wraps `DotAst.graph` `g` as a `VizFigure.panel` composable inside heterogeneous figures.

     Raises: `DotError.DotError` or `GraphError.GraphError` during figure compilation on invalid attributes or exceeded limits.

     Example: `let val g = DotParse.parse "digraph G { a -> b; }" val comp = VizFigure.compile (FontBook.default ()) (VizFigure.single (toPanel g)) in Vector.length (#panels comp) = 1 end` *)
  val toPanel : DotAst.graph -> VizFigure.panel

  (* `renderXdot book g` renders positioned `xdot` operations (`_draw_`, `_ldraw_`,
     `_hdraw_`, `_tdraw_`, `_hldraw_`, `_tldraw_`, `xdot`) from `g` into `Draw.scene`.

     Raises: `DotError.DotError` on malformed `xdot` streams or exceeded limits.

     Example: `let val g = DotParse.parse "digraph G { graph [bb=\"0,0,100,60\", _draw_=\"c 7 -#000000 e 50 30 20 10\"]; }" val sc = renderXdot (FontBook.default ()) g in Real.== (#widthPt sc, 100.0) andalso Real.== (#heightPt sc, 60.0) end` *)
  val renderXdot : FontBook.t -> DotAst.graph -> Draw.scene

  (* `renderXdotString book src` parses DOT/`xdot` source `src` and renders its `xdot` operations into `Draw.scene`.

     Raises: `DotError.DotError` on DOT or `xdot` parse errors or exceeded limits.

     Example: `let val sc = renderXdotString (FontBook.default ()) "digraph G { a [_draw_=\"c 7 -#000000 e 40 30 20 15\"]; }" in #widthPt sc > 0.0 andalso #heightPt sc > 0.0 end` *)
  val renderXdotString : FontBook.t -> string -> Draw.scene

  (* ---- Positioned DOT / xdot export ---- *)

  (* `toDotWithLayout cg` exports `cg` as a positioned `DotAst.graph`.

     Emits `bb`, `pos`, `lp`, `width`, `height`, `xdotversion`, and
     `_draw_`/`_ldraw_`/`_hdraw_` `xdot` attributes.

     Example: `let val book = FontBook.default () val cg = GraphViz.compile book (GraphViz.chain () ["a", "b"]) val dotG = toDotWithLayout cg val txt = DotPrint.toString dotG in String.isSubstring "bb=" txt andalso String.isSubstring "pos=" txt andalso String.isSubstring "_draw_=" txt end` *)
  val toDotWithLayout : GraphViz.compiled_graph -> DotAst.graph
end
