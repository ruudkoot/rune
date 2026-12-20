# DOT Visualization

<!-- Area: Graphics -->

Visual bridge between Graphviz DOT, HTML-like `<TABLE>` labels, and `xdot`
drawing streams (`lib/dot`) and pure-native `lib/graphviz` and `lib/draw`.

Provides `DotViz` for translating `DotAst.graph` values into styled
`GraphViz.diagram` builders (preserving clusters, `rankdir`, `layout` engine
selection, `splines`, `overlap`, `nodesep`, `ranksep`, node shapes including
`record`/`Mrecord` and HTML `<TABLE>` labels, ports and compasses, arrowheads,
colors, styles, and fonts), rendering DOT strings and `xdot` operation streams
into `Draw.scene`, and exporting positioned `GraphViz.compiled_graph` layouts
back into `DotAst.graph` carrying `bb`, `pos`, `lp`, `width`, `height`, and
`xdot` attributes.
