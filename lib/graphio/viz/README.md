# Graph Format Visualization

<!-- Area: Graphics -->

Bidirectional visual-geometry bridges between `lib/graphio` graph formats and
`lib/graphviz` (`GraphIoViz`), plus standalone and embeddable TikZ/PGF `.tex`
export.

Provides extraction and injection of visual layout geometry and styling for
yFiles GraphML (`y:ShapeNode`, `y:GroupNode`, `y:PolyLineEdge`, `y:BezierEdge`,
`y:NodeLabel`, `y:EdgeLabel`), Gephi GEXF 1.3 (`viz:position`, `viz:size`,
`viz:color`, `viz:shape`, plus temporal `GraphDynamic` animation playback via
`GraphAnim`), GML `graphics` (`x`, `y`, `w`, `h`, `type`, `fill`, `Line`), and
ELK JSON (`x`, `y`, `width`, `height`, `sections`, `bendPoints`,
`junctionPoints`), together with `toTikz` for generating clean `tikzpicture`
LaTeX code. This library is Rune-only per `docs/plans/lib/graphviz.md`.
