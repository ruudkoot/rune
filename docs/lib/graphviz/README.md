# Graph Visualization

Pure Standard ML graph layout geometry, vector node shapes, port resolution,
visual graph themes, and quantitative aesthetic quality metrics.

Provides [`GraphVizLimits`](str/GraphVizLimits.md) for layout and solver resource caps; [`GraphShape`](str/GraphShape.md)
for the complete Graphviz, UML, synthetic-biology, flowchart, record, and custom
vector node-shape catalog with exact boundary ray-clipping; [`GraphPort`](str/GraphPort.md) for
port sides, constraints, compass points, and shape-aware anchor resolution;
[`GraphGeom`](str/GraphGeom.md) for immutable 2D and 3D resolved layout geometry; [`GraphTheme`](str/GraphTheme.md) for
curated visual graph themes extending `VizTheme.t`; and [`LayoutMetrics`](str/LayoutMetrics.md) for
evaluating crossings, overlaps, stress, bends, angular resolution, and symmetry.

Pure native with zero external file-format dependencies and Rune-only per
`docs/plans/lib/graphviz.md`.

[How to read these pages](../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Graphics

| Signature |  |
| --- | --- |
| [`GRAPHVIZ_LIMITS`](sig/GRAPHVIZ_LIMITS.md) | Resource caps and numerical tolerances for `lib/graphviz` layout, routing, overlap-removal, and rendering engines. |
| [`GRAPH_ANIM`](sig/GRAPH_ANIM.md) | Pure layout animation, easing curves, arc-length-resampled edge curve morphing, GraphDynamic temporal interpolation, Oklab style blending, and dirty-rect computation for DrawRaster.clipRectPx. |
| [`GRAPH_CIRCULAR`](sig/GRAPH_CIRCULAR.md) | Circular graph layout engine: Baur-Brandes and circular-sifting crossing minimization for single cycles, plus circo-style biconnected block-cut ring placement. |
| [`GRAPH_FORCE`](sig/GRAPH_FORCE.md) | Force-directed, stress majorization, spectral, constrained, and multilevel 2D graph layout engines with steppable incremental state, warm-starting, and pinned nodes. |
| [`GRAPH_GEOM`](sig/GRAPH_GEOM.md) | Pure immutable 2D and 3D resolved graph layout geometry, coordinate transforms, bounding boxes, and incremental layout diffing. |
| [`GRAPH_HIERARCHY_LAYOUT`](sig/GRAPH_HIERARCHY_LAYOUT.md) | Space-filling and hierarchical packing layouts: squarified/strip/slice-and-dice treemaps (patchwork), radial sunburst, linear icicle, Wang-Collins circle packing, osage clustered arrays, and elk.disco component rectangle packing. |
| [`GRAPH_LABEL`](sig/GRAPH_LABEL.md) | Conflict-free label placement for internal/external node labels (including LaTeX math and DrawTable records), port labels, edge midpoint/head/tail/curved labels, and greedy/LabelAdjust/annealing overlap elimination. |
| [`GRAPH_LAYERED`](sig/GRAPH_LAYERED.md) | Modular 5-phase Sugiyama hierarchical and layered layout engine with Network Simplex ranking, Brandes-Kopf coordinate assignment, ELK ports, compound hierarchies, hyperedges, and swimlanes. |
| [`GRAPH_ORTHO`](sig/GRAPH_ORTHO.md) | Orthogonal, planar straight-line, upward planar, visibility, series-parallel, and octilinear metro-map graph layout engines. |
| [`GRAPH_OVERLAP`](sig/GRAPH_OVERLAP.md) | Node overlap removal and topology-preserving compaction: VPSC, FTA, Graphviz PRISM over Delaunay and `SparseKrylov.cg`, Gephi Noverlap, and Spore compaction. |
| [`GRAPH_PORT`](sig/GRAPH_PORT.md) | First-class port model supporting ELK/yFiles port sides, ordering and ratio constraints, border offsets, and Graphviz compass point resolution. |
| [`GRAPH_RELATIONAL`](sig/GRAPH_RELATIONAL.md) | Statistical relational graph layouts (ggraph): arc/linear diagrams, weighted chord diagrams with ribbon Bezier arcs, hive plots, seriated adjacency matrices, and focus/ego/centrality concentric rings. |
| [`GRAPH_ROUTE`](sig/GRAPH_ROUTE.md) | Edge routing, self-loop, parallel-fan, visibility polyline, funnel spline, orthogonal channel/bus, octilinear routing, and Holten/FDEB edge bundling. |
| [`GRAPH_SHAPE`](sig/GRAPH_SHAPE.md) | Complete vector node-shape catalog supporting Graphviz polygons, synthetic-biology glyphs, flowchart and UML symbols, `DrawTable`\-backed records, custom `DrawPath`/`Draw.node` shapes, and exact ray clipping. |
| [`GRAPH_THEME`](sig/GRAPH_THEME.md) | Visual themes for graph diagrams extending `VizTheme.t` with node, edge, cluster, port, and label styling defaults across nine curated presets. |
| [`GRAPH_TREE`](sig/GRAPH_TREE.md) | Iterative O(n) tree, dendrogram, radial (twopi), phylogenetic, balloon, and cactus layouts handling forests and cyclic graphs via spanning-tree extraction without call-stack recursion. |
| [`GRAPH_VIZ`](sig/GRAPH_VIZ.md) | Tier-1 fluent graph visualization builder over `Graph.t`, TikZ-inspired topology combinators, cluster collapse, warm-start/pinned layout hooks, interactive `compile` / `hitTestGraph` / `regionQuery`, and `VizFigure.panel` bridge. |
| [`GRAPH_VIZ_3D`](sig/GRAPH_VIZ_3D.md) | 3D graph visualization supporting 3D Fruchterman-Reingold, 3D Stress Majorization, 3D Multilevel, and Spherical layouts lowered to Draw3d.scene3d with BspExactVector / DepthSortPainter / rasterizeZBuffer, Billboard3d labels, Tagged3d picking, and VizFigure.panel bridging. |
| [`GRAPH_VIZ_STAT`](sig/GRAPH_VIZ_STAT.md) | Tier-2 polymorphic typed ggraph and Gephi aesthetic projection layer over VizScale, VizLegend, VizFigure, and lib/graph analytics (community detection, centrality sizing, and small-multiple node/edge faceting). |
| [`LAYOUT_METRICS`](sig/LAYOUT_METRICS.md) | Quantitative aesthetic quality evaluator over resolved [`GraphGeom.layout`](sig/GRAPH_GEOM.md#type-layout) instances: crossings, overlaps, edge length stats, stress, bends, angular resolution, area, aspect ratio, and symmetry. |

---

<sub>Generated by runedoc; do not edit.</sub>
