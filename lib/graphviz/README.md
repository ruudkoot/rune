# Graph Visualization

<!-- Area: Graphics -->

Pure Standard ML graph layout geometry, vector node shapes, port resolution,
visual graph themes, and quantitative aesthetic quality metrics.

Provides `GraphVizLimits` for layout and solver resource caps; `GraphShape`
for the complete Graphviz, UML, synthetic-biology, flowchart, record, and custom
vector node-shape catalog with exact boundary ray-clipping; `GraphPort` for
port sides, constraints, compass points, and shape-aware anchor resolution;
`GraphGeom` for immutable 2D and 3D resolved layout geometry; `GraphTheme` for
curated visual graph themes extending `VizTheme.t`; `LayoutMetrics` for
evaluating crossings, overlaps, stress, bends, angular resolution, and symmetry;
and `GraphVizTikz` for standalone and embeddable TikZ/PGF `.tex` export.

Pure native with zero external file-format dependencies and Rune-only per
`docs/plans/lib/graphviz.md`.
