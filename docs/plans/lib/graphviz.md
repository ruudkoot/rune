# Roadmap: High-Performance Graph Theory (`lib/graph`), Shared Visualization (`lib/viz`), Graph File Formats (`lib/dot`, `lib/graphio`), and State-of-the-Art Graph Visualization (`lib/graphviz`)

Rune already provides a rich pure-Standard ML '97 graphics, mathematical, and
format foundation: 2D/3D affine geometry (`lib/geom2d`, `lib/geom3d`), perceptual
colorimetry (`lib/color`), OpenType shaping, Knuth-Plass paragraph layout, and
LaTeX/`MATH` typography (`lib/font`), native 2D/3D scalable vector graphics and
analytical scanline / BSP / Z-buffer rasterization (`lib/draw`), external vector
format bridges (`lib/svg/draw`, `lib/pdf/draw`), mathematical and statistical
plotting (`lib/plot`, [plot.md](plot.md)), dense linear algebra and statistics
(`lib/math`), XML/JSON/CSV/Pretty codecs (`lib/xml`, `lib/json`, `lib/csv`,
`lib/pretty`), and exact constraint solvers (`lib/simplex`, `lib/fd`).

Building directly on those foundations — and freely refactoring existing `lib/`
modules for architectural coherence and idiomatic API consistency (zero
backwards-compatibility shackles) — this roadmap plans **seven strictly acyclic,
Rune-only (`RuneOnly`) pure-SML '97 libraries** alongside **six targeted
cross-library refactors** across `lib/collections`, `lib/math`, `lib/geom2d`,
`lib/draw`, `lib/plot`, and `lib/logic`, with zero C FFI (`no _prim`), compiled,
tested, and documented exclusively by Rune (`bin/rune` on `bin/runevm`):

- **High-Performance General-Purpose Graph Theory & Network Analytics
  (`lib/graph`, `Area: Mathematics, time, and finance`):**
  A Layer 1 pure-SML graph engine designed for **all** of Rune (compilers,
  solvers, symbolic mathematics, databases, network science, and visualization
  — not only `lib/graphviz`), synthesizing the architectures and algorithmic
  breadth of **NetworkX**, **Boost Graph Library (BGL)**, **NetworKit**,
  **LEDA**, **igraph**, and **nauty/Traces**:
  - **Dual-representation huge-network architecture (`D3`):** Compact
    integer-indexed Compressed Sparse Row / Column (`GraphCsr`) topology with
    flat `int vector` offsets/targets, unboxed `real vector` weights, LEDA/BGL
    dense `NodeMap`/`EdgeMap` property arrays, and zero-copy `GraphView`
    filters/reversals/induced subgraphs capable of analyzing $10^5$–$10^6$ edges
    without pointer chasing or GC thrashing — paired with ergonomic immutable
    polymorphic `('n, 'e) Graph.t` (`Directed`, `Undirected`, `Mixed`, parallel
    edges, self-loops), mutable `GraphBuilder`, combinatorial planar half-edge
    embeddings (`GraphEmbed`), general hierarchical/cluster trees
    (`GraphHierarchy`), hypergraphs (`GraphHyper`), and temporal/evolving
    networks (`GraphDynamic`).
  - **Complete 6-pillar algorithmic coverage plus `nauty` & exact solvers
    (`D4`):** BGL-visitor traversal, SCC, BC-trees, **SPQR-trees**,
    Lengauer-Tarjan dominators, $O(1)$ LCA, Feedback Arc Set; Dijkstra, A*,
    0-1/Dial BFS, Bellman-Ford, Johnson/Floyd-Warshall APSP, Yen $k$-shortest,
    `iFub` diameter, Kruskal/Prim/Boruvka MST, Chu-Liu/Edmonds arborescence,
    Steiner 2-approx; Dinic, Push-Relabel, Stoer-Wagner, Gomory-Hu, **Min-Cost
    Flow & Network Simplex**, Hopcroft-Karp, Hungarian/Jonker-Volgenant,
    **Edmonds' Blossom** (cardinality + weighted), Gale-Shapley; **Boyer-Myrvold
    $O(V)$ planarity** (both Kuratowski witness & `GraphEmbed` dual) +
    planarization, series-parallel, chordal/LexBFS, DSATUR/Vizing coloring,
    Bron-Kerbosch; PageRank, HITS, eigenvector/Katz, exact Brandes + **NetworKit
    Kadabra/RK adaptive sampled betweenness** & pivot closeness, Chiba-Nishizeki
    triangles/clustering, **Louvain & Leiden**, LPA, spectral clustering,
    $O(V+E)$ $k$-core/$k$-truss, link prediction, multilevel coarsening;
    **VF2/VF2++** isomorphism, 1-WL, **McKay `nauty`/Traces-style canonical
    labeling & Schreier-Sims automorphism group**; demand-loaded **`GraphExact`**
    exact branch-and-bound NP-hard solvers (max-clique, chromatic coloring, TSP,
    min-FAS over `lib/simplex` & `lib/fd` with explicit budgets); and classical
    + huge-network generators (ER, BA, WS, SBM, LFR, Chung-Lu, RGG, Hyperbolic,
    Kronecker, DAGs, trees, series-parallel, planar triangulations).
- **Shared Visualization Primitives (`lib/viz`, `Area: Graphics`):**
  Factored cleanly out of `lib/plot` (`D5`) so `lib/plot` and `lib/graphviz`
  share one idiomatic foundation without duplicating scales, palettes, themes,
  legends, or multi-panel layout: `VizScale` (continuous `Linear`/`Log10`/
  `LogBase`/`Symlog`/`Sqrt`/`Reverse`, `Sequential`/`Diverging`/`Categorical`
  color scales, area/size scales, Extended Wilkinson ticks), `VizTheme`
  (typography via `FontBook.latinModernPair`, publication/classic/minimal/
  ggplotGray/dark/tufte palettes), `VizLegend` (discrete swatch legends,
  continuous colorbars, bubble/size legends), and `VizFigure` (heterogeneous
  multi-panel `grid`/`row`/`col` composing `Plot.plot2d`, `Plot.plot3d`,
  `GraphViz.diagram`, `GraphViz3d.diagram3d`, and arbitrary `Draw.scene` panels
  side by side with unified typography and legends).
- **Pure-Native State-of-the-Art Graph Visualization (`lib/graphviz`,
  `Area: Graphics`):**
  Companion to `lib/plot` built directly over `lib/graph`, `lib/draw`,
  `lib/font`, `lib/viz`, `lib/geom2d`, `lib/geom3d`, and `lib/math` — with
  **zero** dependency on external file formats (`xml`, `json`, `csv`, `svg`,
  `pdf`, `png`, `dot`), achieving feature parity across all 7 benchmark systems
  (**Graphviz**, **TikZ-graph**, **OGDF**, **yFiles**, **Eclipse Layout Kernel
  (ELK)**, **ggraph**, and **Gephi**):
  - **All 6 2D layout & routing families plus 3D graph layouts via `Draw3d`
    (`D7`):** Hierarchical/Layered (`dot` Sugiyama + Network Simplex +
    Brandes-Köpf, `elk.layered` port constraints/compound hierarchy/
    cross-hierarchy edges/hyperedges, yFiles swimlanes, TikZ modular phases);
    Orthogonal & Planar (OGDF planarization + Tamassia/Kandinsky min-cost-flow
    orthogonalization + compaction, Schnyder/FPP/Tutte straight-line,
    visibility, yFiles series-parallel, octilinear metro); Force-Directed,
    Stress & Multilevel (`neato` KK / Stress Majorization / PivotMDS /
    IPSep-CoLa constrained stress, `fdp`/`sfdp` & Yifan Hu multilevel +
    Barnes-Hut, OGDF FMMM multipole multilevel, Gephi ForceAtlas2 + FR +
    OpenOrd, spectral/Hall, cluster-aware organic); Trees, Radial, Circular &
    Space-Filling (Buchheim/Reingold-Tilford tidy trees, dendrograms,
    radial/`twopi`, phylogenetic, balloon, cactus, `circo` BC-tree circular,
    squarified/strip treemap `patchwork`, sunburst/icicle, circle packing,
    `osage` array & `elk.disco` component packing); Statistical/Relational
    diagrams (`ggraph` arc/linear, chord ribbons, hive plots, seriated adjacency
    matrices, focus/centrality rings); Complete Edge Routing, Bundling, Overlap
    Removal & Labels (straight, TikZ bends/loops, parallel fan, visibility
    polylines, triangulated-channel funnel B-splines/cubics, yFiles/ELK
    orthogonal channel/bus & octilinear routers, Holten hierarchical & FDEB
    bundling, VPSC/PRISM/Noverlap overlap removal, Spore compaction,
    conflict-free node/port/edge labels + curved text-along-path); and 3D graph
    layouts (`GraphViz3d`: 3D FR/Stress/Multilevel/Spherical via `Draw3d` BSP
    vector projection & Z-buffer rasterization with `Billboard3d` labels).
  - **Three-tier idiomatic SML API (`D8`):** Tier 1 fluent `GraphViz` builder +
    TikZ-inspired topology combinators + complete Graphviz/TikZ/yFiles/UML shape
    and arrowhead catalogs + seamless LaTeX `$...$` & HTML-like `<TABLE>`/`record`
    labels; Tier 2 polymorphic typed `GraphVizStat` (`ggraph`/Gephi aesthetic
    projection + `facetNodes`/`facetEdges` via `VizFigure`); Tier 3 decoupled
    `GraphGeom.layout` + pluggable OGDF/ELK/TikZ pipeline stages +
    `LayoutMetrics`.
  - **Future-ready for user interaction, animation, and incremental layout
    (`D9`):** `GraphViz.compile` -> `compiled_graph` (invertible
    `worldToScreen`/`screenToWorld`, typed `hitTestGraph`, R-tree `regionQuery`),
    `GraphAnim` (arc-length-resampled edge curve morphing, `GraphDynamic`
    enter/exit fade/scale, `Oklab` style morphing, `layoutDiff` dirty boxes for
    `DrawRaster.clipRectPx`, pure `Draw.scene` frame sampler), pinned nodes,
    warm-starting, steppable iterative solvers (`init`/`step`/`snapshot`), and
    compound cluster collapse/expand.
- **Companion Pure-Native Format Libraries & Visual Bridges
  (`lib/dot`, `lib/dot/viz`, `lib/graphio`, `lib/graphio/viz`,
  `Area: Data formats` / `Graphics`):**
  Following `{lib/svg, lib/svg/draw}` and `{lib/pdf, lib/pdf/draw}` (`D6`),
  non-graphical format codecs live beside `lib/graph`, and visual-geometry
  bridges live in `*/viz` sub-libraries:
  - **`lib/dot` & `lib/dot/viz`:** Full Graphviz DOT grammar, HTML-like
    `<TABLE>` label AST, typed Graphviz attribute model, `xdot` positioned
    codec, `Pretty` formatting, lossless CST updater (`DotDoc`), `DotGraph`
    bridge (replacing hand-coded DOT printers in `lib/logic/proof_export.sml`),
    and `DotViz` translating DOT + HTML labels + attributes + `xdot` directly
    to/from `lib/graphviz` and `Draw.scene`.
  - **`lib/graphio` & `lib/graphio/viz`:** GraphML (XML over `lib/xml`),
    GEXF 1.3 (static + temporal spells), GML, ELK JSON & ELKT, McKay
    Graph6/Sparse6/Digraph6, streaming Matrix Market (`.mtx`), DIMACS
    (`.gr`/`.col`/`.max`), Pajek (`.net`), streaming CSV/EdgeList — plus
    `GraphIoViz` for yFiles GraphML geometry, GEXF `viz:*` & dynamic animation,
    GML `graphics`, ELK JSON layout geometry, and clean TikZ/PGF `.tex` export.
- **Cross-Library Refactors (`D2`, `D5`):**
  1. `lib/collections`: rename 36-line `Graph` -> `DigraphOrder` (migrating all
     18 source files across 10 callers) so `lib/graph` owns `structure Graph` with zero collisions
     while 6-host Tier-A `lib/fd` stays untouched on its dependency tier.
  2. `lib/math`: add `SparseLinAlg` (CSR sparse matrices, SpMV, PCG, Lanczos
     symmetric eigensolver, power/shifted-inverse iteration, sparse $LDL^T$/RCM).
  3. `lib/geom2d`: add `Geom2dSpatial` (Barnes-Hut quadtree, 2D R-tree, spatial
     hash) and `Geom2dMesh` (robust `orient2d`/`incircle`, convex hull,
     Bowyer-Watson Delaunay & Voronoi dual, polygon clipping/offset, ray-shape
     boundary clipping, 2D visibility graphs, triangulated-channel funnel
     shortest path, VPSC active-set solver).
  4. `lib/draw`: add `DrawArrow`, `DrawTextPath`, `DrawTable`, and soft label
     halos / drop shadows (`Draw` + `DrawRaster`).
  5. `lib/plot`: refactor cleanly onto `lib/viz` (`VizScale`, `VizTheme`,
     `VizLegend`, `VizFigure`) with zero visual regressions.
  6. `lib/logic`: refactor `ProofExport`'s 4 hand-coded DOT emitters onto
     `lib/dot`.
- **Explicit non-goals (with future-roadmap readiness):**
  Interactive GUI windows, mouse/keyboard event loops, real-time 60 fps canvas
  playback, and video encoding (explicitly deferred to a future interactive
  visualization roadmap, while embedding full `GraphViz.compile`/picking,
  `GraphAnim` morphing, steppable solvers, warm-start, cluster collapse, and
  dirty-rect hooks so zero signatures break later, `D9`); a standalone
  Graphviz-compatible CLI binary (`bin/rdot`, `D12`); compilation on non-Rune
  SML '97 compilers (MLton, SML/NJ, Poly/ML, MLKit — all new libraries are
  `RuneOnly`, `D2`); and GPU compute shaders / C FFI wrappers (`no _prim`).

### Acyclic Dependency Architecture

```text
                    lib/collections (DigraphOrder)
                          |             |
            lib/math (+SparseLinAlg)   lib/geom2d (+Geom2dSpatial, Geom2dMesh)
                    |      \                 /        |
   lib/simplex, lib/fd ->  lib/graph        /   lib/draw (+DrawArrow, DrawTextPath,
                           (pure native)   /       |      DrawTable, halos/shadows)
                          /     |         /        |
                         /      |        /      lib/viz (VizScale, VizTheme,
                        /       |       /        /   \   VizLegend, VizFigure)
                       /        |      /        /     \
                      /         |     /   lib/plot     \
                     /          |    /   (refactored)   \
               lib/dot     lib/graphio              lib/graphviz (pure native)
            (non-graphic)  (non-graphic)             /         \
              /       \          \                  /           \
       lib/logic    lib/dot/viz <------------------+             |
      (ProofExport)                                       lib/graphio/viz
```

Callers compose external vector/raster export at the boundary via existing
`lib/svg/draw` (`SvgDraw.fromDraw`), `lib/pdf/draw` (`PdfDraw.fromDraw`), and
`lib/png` (`Png.encode` / `Png.encodeApng`), keeping `lib/graph`, `lib/viz`,
`lib/plot`, and `lib/graphviz` 100% pure native.

Written on 2026-12-20 in the `graphviz_roadmap_plan` worktree. All twelve
architectural decisions (`D1`–`D12`) were reviewed and approved during the
2026-12-20 `/grill-me` design interview.

What it rests on:

- **The codebase.** Inspection of [graph_sig.sml](../../../lib/collections/graph_sig.sml)
  (and all 18 source files across 10 repository callers of `Graph.sccInt`/`sccs`/`topoSortInt`/`topoSort`),
  [geom2d_sig.sml](../../../lib/geom2d/geom2d_sig.sml),
  [linalg_sig.sml](../../../lib/math/linalg_sig.sml),
  [optimize_sig.sml](../../../lib/math/optimize_sig.sml),
  [simplex_sig.sml](../../../lib/simplex/simplex_sig.sml),
  [color_palette_sig.sml](../../../lib/color/color_palette_sig.sml),
  [font_layout_sig.sml](../../../lib/font/font_layout_sig.sml),
  [draw_sig.sml](../../../lib/draw/draw_sig.sml),
  [draw_path_sig.sml](../../../lib/draw/draw_path_sig.sml),
  [draw3d_sig.sml](../../../lib/draw/draw3d_sig.sml),
  [plot_scale_sig.sml](../../../lib/plot/plot_scale_sig.sml),
  [plot_theme_sig.sml](../../../lib/plot/plot_theme_sig.sml),
  [plot_sig.sml](../../../lib/plot/plot_sig.sml),
  [plot_stat_sig.sml](../../../lib/plot/plot_stat_sig.sml),
  [proof_export.sml](../../../lib/logic/proof_export.sml),
  [svg/draw/library.build](../../../lib/svg/draw/library.build),
  [Makefile](../../../Makefile) (`REPL_LIBS`, `ARTIFACT_LIBS`, `docs_with_artifacts`,
  `EXTERNAL_SRCS`), [components.tsv](../../../tests/runner/components.tsv),
  [docchecks.sml](../../../tests/runner/docchecks.sml) (`docs-figures`),
  [libhosts.sml](../../../tests/runner/libhosts.sml),
  [exampleprojects.sml](../../../tests/runner/exampleprojects.sml),
  [tools.sml](../../../tests/runner/tools.sml), and
  [external-main.sml](../../../tests/runner/external-main.sml).
- **Probed host oracles (2026-12-20).** Live installed **Graphviz 2.43.0**
  (`/usr/bin/{dot,neato,fdp,sfdp,twopi,circo,osage,patchwork}`), **LuaLaTeX +
  PGF/TikZ** (`/usr/bin/lualatex`, `/usr/share/texlive/texmf-dist/tex/latex/pgf/frontendlayer/tikz.sty`),
  and **Python 3 + NumPy + SciPy** (`scipy.sparse.csgraph`, `scipy.sparse.linalg`,
  `scipy.spatial`), alongside optional auto-detected external runners for
  `networkx`, `igraph`, `networkit`, `nauty`, `elk`, and `ogdf`.
- **Specifications & foundational literature.** DOT Grammar & `xdot` spec,
  GraphML 1.0/1.1 & yFiles XML extensions, GEXF 1.3, GML, ELK JSON/ELKT, McKay
  Graph6/Sparse6/Digraph6, Matrix Market, DIMACS, Pajek, and the peer-reviewed
  graph-theory and graph-drawing literature listed in *References*.

---

## Status

| Milestone | Phase | Scope | Depends on | State |
|---|---|---|---|---|
| **M0** | Plan | This roadmap (`docs/plans/lib/graphviz.md`), `D1`–`D12` owner approval | `lib/plot`, `lib/draw`, `lib/math`, `lib/simplex`, `lib/fd` | **Done (2026-12-20)** |
| **M1** | A | `lib/collections` `Graph` -> `DigraphOrder` refactor (18 files / 10 callers + tests) & `lib/math` `SparseLinAlg` (CSR, SpMV, PCG, Lanczos eigensolver, power/inverse iteration, sparse $LDL^T$/RCM) | M0 | Done (2026-12-20) |
| **M2** | A | `lib/graph` Part 1 (Core Data Model): `GraphError`, `GraphLimits`, `GraphCsr` (CSR/CSC + `NodeMap`/`EdgeMap` + zero-copy `GraphView`), `Graph` (`('n, 'e) t`), `GraphBuilder`, `GraphEmbed` (DCEL), `GraphHierarchy`, `GraphHyper`, `GraphDynamic` | M1 | Done (2026-12-20) |
| **M3** | A | `lib/graph` Part 2 (Traversal, Ordering & Decomposition): `GraphTraverse` (BFS/DFS BGL visitors, bidir BFS, toposort, Tarjan/Kosaraju SCC, WCC, BC-trees, **SPQR-trees**, 2-edge-connected, Lengauer-Tarjan dominators, Eulerian trails, FAS, $O(1)$ LCA) | M2 | Done (2026-12-20) |
| **M4** | A | `lib/graph` Part 3 (Paths, Trees, Flows, Cuts & Matching): `GraphPath` (Dijkstra/A*/0-1/Dial/Bellman-Ford/SPFA/DAG/Johnson/FW/Yen/`iFub`/MST/arborescence/Steiner), `GraphFlow` (Dinic/Push-Relabel/EK/Stoer-Wagner/Gomory-Hu/**Min-Cost Flow & Network Simplex**), `GraphMatch` (Hopcroft-Karp/Hungarian/JV/**Edmonds' Blossom** card+weight/Gale-Shapley) | M3 | Done (2026-12-20) |
| **M5** | A | `lib/graph` Part 4 (Planarity & Structure): `GraphPlanar` (**Boyer-Myrvold $O(V)$ planarity** + Kuratowski witness + `GraphEmbed` rotation/faces/dual + maximal planar subgraph + dual-shortest-path planarization), `GraphStruct` (series-parallel, chordal/LexBFS/MCS/PEO, DSATUR/Welsh-Powell/Vizing coloring, Bron-Kerbosch Tomita cliques) | M3, M4 | Done (2026-12-20) |
| **M6** | A | `lib/graph` Part 5 (Large-Scale Network Analytics): `GraphCentrality` (degree/strength/PageRank/HITS/eigenvector/Katz/exact Brandes + **NetworKit Kadabra/RK sampled betweenness** + pivot closeness/harmonic), `GraphCommunity` (**Louvain & Leiden**, LPA, Girvan-Newman, spectral clustering, $O(V+E)$ $k$-core/$k$-truss, Chiba-Nishizeki triangles/clustering/assortativity/reciprocity/rich-club, NMI/ARI/modularity, link prediction, multilevel coarsening) | M1, M4 | Done (2026-12-20) |
| **M7** | A | `lib/graph` Part 6 (Isomorphism, `nauty`, Exact Solvers & Generators): `GraphIso` (**VF2/VF2++**, 1-WL, **McKay `nauty`/Traces canonical labeling & Schreier-Sims automorphism group**), demand-loaded `GraphExact` (exact B&B max-clique, chromatic coloring, TSP, min-FAS over `lib/simplex` & `lib/fd` with budgets), `GraphGen` (classic + huge-network ER/BA/WS/SBM/LFR/Chung-Lu/RGG/Hyperbolic/Kronecker/DAG/tree/SP/planar) | M3, M5, M6 | Done (2026-12-20) |
| **M8** | B | `lib/geom2d` Computational Geometry: `Geom2dSpatial` (Barnes-Hut quadtree, 2D R-tree, spatial hash) & `Geom2dMesh` (robust `orient2d`/`incircle`, convex hull, Bowyer-Watson Delaunay & Voronoi dual, polygon clipping/offset, ray-shape boundary intersection, 2D visibility graphs, triangulated-channel funnel, VPSC active-set solver) | M0 | Done (2026-12-20) |
| **M9** | B | `lib/draw` Diagramming Extensions: `DrawArrow` (Graphviz 11 primitives + `l`/`r`/`o` + chains, TikZ, yFiles/UML), `DrawTextPath` (curved text along `Geom2d.segment list`), `DrawTable` (HTML `<TABLE>`/`record`/`Mrecord`/UML table box with `FontLayout.layoutMixedMath`), soft label halos & drop shadows in `Draw`/`DrawRaster` | M8 | Done (2026-12-20) |
| **M10** | B | `lib/viz` Extraction & `lib/plot` Unification: `VizScale`, `VizTheme`, `VizLegend`, `VizFigure` (heterogeneous multi-panel composition); refactor `lib/plot` onto `lib/viz` cleanly with zero visual regressions and refreshed `docs/lib/plot/fig/` | M9 | Done (2026-12-20) |
| **M11** | B | `lib/dot` Pure DOT Format Library & `lib/logic` Refactor: `DotLex`, `DotAst`, `DotParse`, `DotHtml`, `DotAttr`, `DotXdot`, `DotPrint`, `DotDoc` (lossless CST), `DotGraph` (`lib/dot` <-> `lib/graph`); refactor `lib/logic/proof_export.sml` onto `lib/dot` | M2 | Done (2026-12-20) |
| **M12** | B | `lib/graphio` Non-DOT Format Library: GraphML, GEXF 1.3 (static + temporal spells), GML, ELK JSON & ELKT, McKay Graph6/Sparse6/Digraph6, streaming Matrix Market `.mtx`, DIMACS, Pajek `.net`, streaming CSV/EdgeList | M2, M7 | Done (2026-12-20) |
| **M13** | C | `lib/graphviz` Core Model, Shapes, Ports & Metrics: `GraphGeom`, `GraphPort`, `GraphShape` (complete Graphviz/TikZ/yFiles/UML/bio/custom catalog), `GraphTheme` (over `VizTheme`), `LayoutMetrics` (crossings, stress, bends, overlaps, area, aspect, edge-length variance) | M2, M9, M10 | Done (2026-12-20) |
| **M14** | C | `lib/graphviz` Hierarchical & Layered Engine (`GraphLayered`): modular 5-phase Sugiyama (`dot` Network Simplex + Brandes-Köpf + Coffman-Graham + rank constraints, `elk.layered` port sides/order/constraints + nested compound clusters + cross-hierarchy edges + hyperedges, yFiles swimlanes, TikZ phase hooks) | M4, M13 | Done (2026-12-20) |
| **M15** | C | `lib/graphviz` Orthogonal, Planar & Schematic Engine (`GraphOrtho`): OGDF planarization + Tamassia/Kandinsky min-cost-flow orthogonalization + visibility/flow compaction, Schnyder/FPP/Tutte straight-line & upward planar, Tamassia-Tollis visibility, yFiles series-parallel, octilinear metro layout | M4, M5, M13 | Done (2026-12-20) |
| **M16** | C | `lib/graphviz` Force-Directed, Stress & Multilevel Engine (`GraphForce`): Kamada-Kawai, Gansner-Koren-North Stress Majorization (`SparseLinAlg`), Brandes-Pich PivotMDS, IPSep-CoLa constrained stress (VPSC), Spectral/Hall; FR, Yifan Hu/`sfdp` multilevel + Barnes-Hut, OGDF FMMM multipole multilevel, Gephi ForceAtlas2 + OpenOrd, `fdp`/yFiles cluster-aware organic (all steppable `init`/`step`/`snapshot`) | M1, M6, M8, M13 | Done (2026-12-20) |
| **M17** | C | `lib/graphviz` Trees, Radial, Circular, Space-Filling & `ggraph` Relational Engines: `GraphTree` (Buchheim/Reingold-Tilford tidy trees, dendrograms, radial/`twopi`, phylogenetic, balloon, cactus), `GraphCircular` (single-cycle sifting, `circo` BC-tree circular), `GraphHierarchyLayout` (squarified/strip treemap `patchwork`, sunburst/icicle, circle packing, `osage` array, `elk.disco` component packing), `GraphRelational` (`ggraph` arc/linear, chord, hive, seriated matrix, centrality/focus rings) | M3, M6, M8, M13 | Done (2026-12-20) |
| **M18** | C | `lib/graphviz` Edge Routing, Bundling, Overlap Removal & Label Placement: `GraphRoute` (straight, TikZ bends/loops, parallel fan, visibility polylines, funnel B-splines/cubics, yFiles/ELK orthogonal channel/bus & octilinear routers, Holten & FDEB bundling), `GraphOverlap` (VPSC/FTA, Graphviz PRISM over Delaunay, Gephi Noverlap, Spore compaction), `GraphLabel` (conflict-free node/port/edge/external labels + curved text-along-path) | M8, M9, M13, M14, M15 | Done (2026-12-20) |
| **M19** | C | `lib/graphviz` Public API, `GraphVizStat`, 3D Graphs & Animation/Interaction Readiness: Tier-1 `GraphViz` fluent API + TikZ constructors + `compile`/`compiled_graph`/`hitTestGraph`/`regionQuery` + cluster collapse/expand + warm-start/pinned nodes; Tier-2 `GraphVizStat` (`ggraph`/Gephi + `facetNodes`/`facetEdges` via `VizFigure`); `GraphViz3d` (3D FR/Stress/Multilevel/Spherical via `Draw3d`); `GraphAnim` (arc-length curve morphing, `GraphDynamic` enter/exit, `Oklab` style morphing, `layoutDiff` dirty boxes, `Draw.scene` frame sampler) | M14–M18 | Done (2026-12-20) |
| **M20** | C | Visual Format Bridges: `lib/dot/viz` (`DotViz`: DOT + HTML `<TABLE>` + record + `xdot` <-> `lib/graphviz` & `Draw.scene`) & `lib/graphio/viz` (`GraphIoViz`: yFiles GraphML geometry, GEXF `viz:*` & dynamic animation, GML `graphics`, ELK JSON geometry, TikZ/PGF `.tex` export) | M11, M12, M19 | Done (2026-12-20) |
| **M21** | D | Live External Conformance Runners (`tests/runner/{graphconf,graphvizconf}.sml` in `bin/rune-external`): Python `NumPy`/`SciPy` (`csgraph`/`spatial`/`linalg`), live Graphviz 2.43.0 (all 8 engines: DOT parity + layout quality benchmarks), live `LuaLaTeX` + TikZ compile checks, golden KAT corpora, optional `networkx`/`igraph`/`networkit`/`nauty`/`elk` hooks | M7, M12, M20 | Done (2026-12-20) |
| **M22** | D | Scale Benchmarks & 16 MiB Fixed-Heap Bomb Proofs: `tests/lib/{graph,graphviz}/bench.sml` (`-O2 --count`, $10^5$–$10^6$ edges in `lib/graph`, $10^3$–$10^4$ nodes in `lib/graphviz`) & `tests/runner/{graph,dot,graphio,graphviz}-bomb-bound.sml` (`@bomb-bound` under 16 MiB heap cap) | M20 | Done (2026-12-20) |
| **M23** | D | Standalone `RuneOnly` Example Projects under `examples/{graph,dot,graphio,graphviz}/` (network analytics, DOT/HTML/xdot round-trip, GraphML/GEXF/ELK/TikZ interop, full layout gallery, `VizFigure` `Plot`+`GraphViz` dashboard, and APNG layout-morphing animation via `GraphAnim` + `Png.encodeApng`), registered in `ExampleProjects` | M20 | Done (2026-12-20) |
| **M24** | D | Rich `runedoc` `Figure:` Galleries (`ARTIFACT_LIBS := viz plot graphviz`), Full Repo Wiring (`Makefile`, `components.tsv`, `tools.sml`, `docchecks.sml`, `external-main.sml`, `quick.txt`, `AGENTS.md`), `make docs && make check-docs`, `docs-consistency`, `test-lib`, `test-install`, and `## Outcome` | M21, M22, M23 | Done (2026-12-20) |

### Parallelism in the Execution DAG

- **Day-one 2-way parallelism:** Track 1 (`M1` `DigraphOrder` + `SparseLinAlg` ->
  `M2` `lib/graph` Core) and Track 2 (`M8` `lib/geom2d` Computational Geometry ->
  `M9` `lib/draw` Extensions -> `M10` `lib/viz` + `lib/plot` Unification) have
  zero mutual dependencies and run concurrently from day one.
- **After `M2` (`lib/graph` Core):** `M11` (`lib/dot` + `lib/logic` refactor)
  runs in parallel with `M3` -> `M4` -> (`M5` || `M6`) -> `M7` (`lib/graph`
  algorithms) and with `M13` (`lib/graphviz` core once `M10` lands).
- **After `M13` (`lib/graphviz` Core):** All four primary layout families run in
  parallel as their `lib/graph` dependencies finish: `M14` (`GraphLayered`),
  `M15` (`GraphOrtho`), `M16` (`GraphForce`), and `M17` (`GraphTree`/
  `GraphCircular`/`GraphHierarchyLayout`/`GraphRelational`), converging into
  `M18` (`GraphRoute`/`GraphOverlap`/`GraphLabel`) -> `M19` (Public API, 3D,
  `GraphAnim`) -> `M20` (`lib/dot/viz` + `lib/graphio/viz`).
- **Verification wave:** `M21` (External Oracles), `M22` (Benchmarks + 16 MiB
  Bomb Proofs), and `M23` (Examples) run in parallel after `M20`, converging at
  `M24` (Doc Galleries, Repo Wiring & Final Sign-Off).

---

## The Request, Critical Objections, and Architectural Decisions (`D1`–`D12`)

The owner's draft brief:

> - this is a draft roadmap to add `lib/grahpviz` - a graph visualization library to rune
>   - read critically and object where you disagree
> - companion libraries like `lib/dot` for reading/writing dot files
> - companion to `lib/plot` and built on top of `lib/draw`
>   - refactor and reuse existing libraries under `lib/`. backwards compatibility is not concern. having a consistent and idiomatic api is important.
> - feature parity with existing libraries - closely study their apis and implementations
>   - graphviz
>   - tikz-graph
>   - ogdf
>   - yFiles
>   - eclipse layout kernel
>   - ggraph
>   - gephi
> - ready for user interaction and animation (e.g. interpolation between layouts) in future roadmaps
> - many beautiful examples in the library documentation like `lib/plot`

Owner interview directives (2026-12-20):

> - Split `lib/graph` (pure graph model, combinatorial algorithms, network analytics) + `lib/graphviz` (layout, routing, aesthetics, rendering) + format libs (`lib/dot`, `lib/graphio`, ...)
> - For `lib/graph`, the primary candidates to study are **NetworkX, Boost Graph Library (BGL), NetworKit, LEDA, igraph, etc.** `lib/graph` must admit highly efficient data structures and algorithms to analyze huge networks; extend this roadmap with a full `lib/graph` roadmap as well (`lib/graphviz` is built on top of it, not its only user)
> - Include full 6-pillar `lib/graph` parity PLUS `nauty`/Traces automorphism-group canonical labeling and exact branch-and-bound NP-hard solvers (max-clique, coloring, TSP, min-FAS via `lib/simplex`/`lib/fd`)
> - Make `lib/graph`, `lib/viz`, `lib/graphviz`, `lib/dot`, and `lib/graphio` `RuneOnly`; rename `lib/collections`'s 36-line `Graph` to `DigraphOrder` so `lib/graph` owns `structure Graph` cleanly
> - Refactor shared scales, themes, legends, and heterogeneous multi-panel figure composition into `lib/viz` used by both `lib/plot` and `lib/graphviz`, alongside refactors in `lib/math`, `lib/geom2d`, `lib/draw`, and `lib/logic`
> - Full 6 2D layout/routing families PLUS 3D graph layouts via `Draw3d`, full 3-tier API, full interaction/animation/incremental hooks, rich `runedoc` `Figure:` galleries, live external oracles, 16 MiB bomb proofs, and no separate CLI binary

| Brief / Interview Requirement | Resolved In |
|---|---|
| Typo `lib/grahpviz` -> `lib/graphviz` + pure `lib/graph` separation | Objection 1, `D1`, `D3`, `M2`–`M7`, `M13`–`M19` |
| `lib/collections` `Graph` collision & `RuneOnly` policy | Objection 2, `D2`, `M1`, `M24` |
| High-performance huge-network `lib/graph` (NetworkX/BGL/NetworKit/LEDA/igraph/nauty/exact) | `D3`, `D4`, `M1`–`M7`, `M21`–`M22` |
| Companion file formats (`lib/dot`, `lib/graphio`) without polluting pure-native core | Objection 3, `D6`, `M11`–`M12`, `M20` |
| Companion to `lib/plot` + aggressive cross-library refactoring (`lib/viz`, `lib/math`, `lib/geom2d`, `lib/draw`, `lib/logic`) | Objection 4, `D5`, `M1`, `M8`–`M11` |
| Feature parity with Graphviz, TikZ-graph, OGDF, yFiles, ELK, ggraph, Gephi + 3D | `D7`, `D8`, `M13`–`M19` |
| Ready for user interaction, animation & incremental layout | `D9`, `M16`, `M19` |
| Rich `runedoc` `Figure:` doc galleries + examples + live oracles + bomb proofs | `D10`–`D12`, `M21`–`M24` |

### Critical Objections & Approved Architectural Decisions

1. **D1 (Objection: Never bury general graph theory inside a visualization library — split `lib/graph` from `lib/graphviz`):**
   `lib/collections/graph.sml` is only 36 lines (Tarjan SCC and Kahn toposort).
   Reaching parity with OGDF, yFiles, ELK, and Gephi already demands flows,
   Network Simplex, Boyer-Myrvold planarity, BC/SPQR trees, spectral Laplacians,
   centrality, and Louvain/Leiden modularity. Embedding those inside
   `lib/graphviz` would tie pure graph theory to `lib/draw`/`lib/font` and
   deprive non-graphical users (compilers, symbolic mathematics, databases,
   solvers, network science) of a first-class graph engine. Extracting
   **`lib/graph`** as a standalone Layer 1 library modeled on **NetworkX, BGL,
   NetworKit, LEDA, igraph, and nauty/Traces** keeps `lib/graphviz` cleanly
   focused on layout, routing, aesthetics, and rendering while serving all of
   Rune.

2. **D2 (Objection: Resolving the top-level `structure Graph` module collision & setting `RuneOnly` policy):**
   Because Rune library exports share a flat top-level namespace, exporting
   `structure Graph` from `lib/graph` collides directly with `lib/collections`'s
   existing `structure Graph` for any client writing `requires collections
   graph`. Furthermore, `lib/fd` (a 6-host Tier-A library in
   [libhosts.sml](../../../tests/runner/libhosts.sml)) calls `Graph.sccInt`,
   while `lib/graph` benefits directly from `RuneOnly` `lib/math`
   (`SparseLinAlg`).
   - **Resolution:** Rename `lib/collections`'s 36-line `Graph` module to
     **`DigraphOrder`** (`DIGRAPH_ORDER`) and migrate all 18 source files across
     10 existing callers (keeping `lib/fd` 100% Tier-A 6-host portable). Make `lib/graph`,
     `lib/viz`, `lib/graphviz`, `lib/dot`, `lib/dot/viz`, `lib/graphio`, and
     `lib/graphio/viz` **`RuneOnly`** (matching `lib/math`, `lib/font`,
     `lib/draw`, `lib/plot`, `lib/logic`, `lib/relation`, `lib/cube`), freeing
     `structure Graph` cleanly for `lib/graph`.

3. **D3 (Dual-representation `lib/graph` core for huge networks, keeping visual ports out of `lib/graph`):**
   Pure tree-backed persistent graphs (NetworkX/FGL style) allocate heavily and
   thrash caches on $10^5$–$10^6$ edges, whereas forcing diagramming concepts
   like visual ports into core CSR arrays bloats every non-graphical network
   algorithm.
   - **Resolution:** `lib/graph` provides a **two-tier representation**:
     (a) compact integer-indexed CSR/CSC topology (`GraphCsr`: contiguous
     `int vector` offsets/targets/edge-IDs + unboxed `real vector` weights +
     LEDA/BGL dense `NodeMap`/`EdgeMap` arrays + zero-copy `GraphView` filters,
     reversals, and induced views) for raw array-speed analytics; and
     (b) ergonomic immutable polymorphic `('n, 'e) Graph.t` (`Directed`,
     `Undirected`, `Mixed`, parallel edges, self-loops) + mutable `GraphBuilder`,
     plus specialized topological structures (`GraphEmbed` planar DCEL,
     `GraphHierarchy` general nested cluster/coarsening/dendrogram trees,
     `GraphHyper` hypergraphs, `GraphDynamic` temporal intervals/snapshots).
     Diagram-specific **ports** (`GraphPort`: port sides, border offsets,
     compass constraints) live cleanly in `lib/graphviz`.

4. **D4 (Full 6-pillar `lib/graph` parity + `nauty`/Traces + demand-loaded exact NP-hard solvers):**
   `lib/graph` implements all six foundational pillars across NetworkX, BGL,
   NetworKit, LEDA, and igraph — traversal/BC/SPQR/dominators/LCA, shortest
   paths/MST/arborescence/Steiner, flows/cuts/Network Simplex/Blossom matching,
   Boyer-Myrvold planarity/planarization/coloring/cliques, NetworKit/Gephi
   large-scale centrality/Louvain/Leiden/k-core/coarsening, and VF2/VF2++
   isomorphism/generators — **plus** McKay `nauty`/Traces-style equitable
   partition refinement + Schreier-Sims canonical labeling & automorphism groups
   (`GraphIso`), **plus** a demand-loaded `GraphExact` module providing exact
   branch-and-bound max-clique, exact chromatic coloring, exact TSP, and exact
   minimum feedback arc set reusing `lib/simplex` and `lib/fd` under strict
   explicit budgets (`maxNodes`, `maxPivots`, `maxSteps`).

5. **D5 (Objection: Eliminate cross-library duplication via `lib/viz` and lower-layer refactors rather than duplicating inside `lib/graphviz`):**
   Putting sparse linear algebra privately inside `lib/graph`, Delaunay/quadtree/
   visibility/VPSC privately inside `lib/graphviz`, arrowheads/text-along-path/
   HTML-tables privately inside `lib/graphviz`, or duplicating `PlotScale`/
   `PlotTheme`/legends/grids between `lib/plot` and `lib/graphviz` would violate
   Rune's architecture.
   - **Resolution:** Execute five clean refactors upfront:
     (1) `lib/math` gains `SparseLinAlg`;
     (2) `lib/geom2d` gains `Geom2dSpatial` & `Geom2dMesh`;
     (3) `lib/draw` gains `DrawArrow`, `DrawTextPath`, `DrawTable`, and soft
     label halos/shadows;
     (4) extract **`lib/viz`** (`VizScale`, `VizTheme`, `VizLegend`,
     `VizFigure`) and refactor `lib/plot` cleanly onto it so plots and graphs
     share one scale/theme/legend/multi-panel system; and
     (5) refactor `lib/logic/proof_export.sml`'s 4 hand-coded DOT printers onto
     `lib/dot`.

6. **D6 (Objection: Keep `lib/graph` and `lib/graphviz` 100% pure native — isolate file formats in `lib/dot` & `lib/graphio` with `*/viz` bridges):**
   Mirroring `{lib/png, lib/svg/draw, lib/pdf/draw} -> {lib/image, lib/draw}`
   (`plot.md` `D2`), neither `lib/graph` nor `lib/graphviz` depends on `xml`,
   `json`, `csv`, `svg`, `pdf`, `png`, or `dot`. Format parsing/emission lives
   in non-graphical **`lib/dot`** (DOT grammar, HTML `<TABLE>` AST, typed
   attributes, `xdot`, lossless `DotDoc` CST, `DotGraph`) and **`lib/graphio`**
   (GraphML, GEXF 1.3, GML, ELK JSON/ELKT, Graph6/Sparse6/Digraph6, Matrix
   Market, DIMACS, Pajek, streaming CSV/EdgeList), while visual-geometry format
   bridges live in **`lib/dot/viz`** (`DotViz`) and **`lib/graphio/viz`**
   (`GraphIoViz`: yFiles GraphML, GEXF `viz:*`, GML `graphics`, ELK JSON
   geometry, TikZ/PGF `.tex` export).

7. **D7 (Full 6-family 2D layout & routing parity plus 3D graph layouts via `Draw3d`):**
   `lib/graphviz` covers every major layout & routing paradigm across Graphviz,
   TikZ-graph, OGDF, yFiles, ELK, ggraph, and Gephi — Hierarchical/Layered,
   Orthogonal/Planar/Schematic, Force/Stress/Multilevel, Trees/Radial/Circular/
   Space-Filling, Statistical/Relational (`ggraph`), and full Edge Routing/
   Bundling/Overlap Removal/Label Placement — plus **`GraphViz3d`** projecting
   3D force/stress/multilevel/spherical layouts through `Draw3d` (`BspExactVector`
   for SVG/PDF, `rasterizeZBuffer` for PNG, `Billboard3d` labels, `Tagged3d`
   picking), mirroring `Plot.plot3d`.

8. **D8 (Three-tier idiomatic SML '97 API mirroring `Plot`/`PlotStat` + OGDF/ELK/TikZ modularity):**
   - **Tier 1 (`GraphViz`):** Fluent `with*` builder over `('n, 'e) Graph.t`,
     concise TikZ-inspired topology combinators (`chain`, `tree`, `cycle`,
     `grid`, `cluster`, `connect`), complete Graphviz/TikZ/yFiles/UML shape &
     arrowhead catalogs, seamless LaTeX `$...$` math via `FontLayout.layoutMixedMath`
     & `FontBook.latinModernPair`.
   - **Tier 2 (`GraphVizStat`):** Polymorphic typed `ggraph`/Gephi aesthetic
     projections (`nodeColorBy`, `nodeSizeBy`, `edgeWidthBy`, `edgeGeom`, direct
     projection of `lib/graph` centrality/community maps) onto `VizScale` +
     `VizLegend` + `facetNodes`/`facetEdges` via `VizFigure`.
   - **Tier 3 (`GraphGeom` + modular stage APIs + `LayoutMetrics`):** Pure
     layout geometry decoupled from rendering, swappable OGDF/ELK/TikZ phases,
     and quantitative layout quality scoring.

9. **D9 (Full future-readiness for interaction, animation, and incremental layout):**
   Without building a GUI/event loop now, embed all three zero-regret layers:
   (1) `GraphViz.compile` -> `compiled_graph` (`worldToScreen`/`screenToWorld`,
   typed `hitTestGraph`, R-tree `regionQuery`);
   (2) `GraphAnim` (arc-length-resampled edge curve morphing, `GraphDynamic`
   enter/exit fade/scale, `Oklab` style morphing, `layoutDiff` dirty boxes for
   `DrawRaster.clipRectPx`, pure `Draw.scene` frame sampler); and
   (3) incremental/mental-map hooks (pinned nodes, warm-starting from prior
   `GraphGeom.layout`, steppable iterative solvers `init`/`step`/`snapshot`, and
   compound cluster collapse/expand into proxy super-nodes).

10. **D10 (Single unified roadmap document):**
    Keep Phase A (`lib/graph` + `lib/math` + `lib/collections`), Phase B
    (`lib/geom2d` + `lib/draw` + `lib/viz`/`lib/plot` + `lib/dot` +
    `lib/graphio`), Phase C (`lib/graphviz` + `*/viz`), and Phase D
    (Verification, Benchmarks, Examples, Docs) in this single unified roadmap
    `docs/plans/lib/graphviz.md`, matching [plot.md](plot.md).

11. **D11 (Rigorous security/DoS caps, 16 MiB fixed-heap bomb proofs & huge-network scale benchmarks):**
    Every parser, combinatorial solver, planarizer, and layout engine enforces
    explicit resource limits (`GraphLimits`, `DotLimits`, `GraphIoLimits`,
    `GraphVizLimits`), proven under `--heap-size 16777216 --heap-limit 16777216`
    (`{graph,dot,graphio,graphviz}/@bomb-bound`), alongside `-O2 --count` scale
    benchmarks proving $10^5$–$10^6$ edge throughput in `lib/graph` and
    $10^3$–$10^4$ node layout throughput in `lib/graphviz`.

12. **D12 (Live differential oracles, rich `runedoc` `Figure:` galleries, standalone examples, no CLI binary):**
    Wire `bin/rune-external graphconf` & `graphvizconf` against live installed
    **Graphviz 2.43.0** (all 8 engines), **LuaLaTeX + PGF/TikZ**, and **Python 3
    (`NumPy` + `SciPy`)**, plus optional auto-detected `networkx`/`igraph`/
    `networkit`/`nauty`/`elk`; extend `ARTIFACT_LIBS := viz plot graphviz` so
    `runedoc` renders and verifies byte-for-byte deterministic SVG `Figure:`
    galleries across `lib/viz` and `lib/graphviz`; deliver standalone `RuneOnly`
    examples under `examples/{graph,dot,graphio,graphviz}/` (including an APNG
    layout-morphing example via `GraphAnim` + `Png.encodeApng`); and keep
    deliverables strictly as libraries (no standalone CLI binary).

---

## Cross-Library Audit & Refactoring Matrix (`M1`, `M8`–`M11`)

| Target Library | Files Touched / Added | Refactor / Addition | Rationale & Verification Invariant |
|---|---|---|---|
| **`lib/collections`** (`M1`) | `graph_sig.sml` -> `digraph_order_sig.sml`, `graph.sml` -> `digraph_order.sml`, `library.build`, `tests/lib/collections/*`, + 18 files across 10 callers (`lib/fd`, `lib/xproc`, `lib/yaml`, `lib/sqlite`, `lib/logic`, `lib/relation`, `lib/language/haskell`, `lib/language/scheme`, `src/rhc`, `src/rprolog`) | Rename 36-line `structure Graph : GRAPH` -> `structure DigraphOrder : DIGRAPH_ORDER` (keeping identical `sccInt`, `sccs`, `topoSortInt`, `topoSort`, `topo_result`). | Eliminates top-level `Graph` name collision with `lib/graph` while keeping 6-host Tier-A `lib/fd` and `lib/collections` 100% untouched on their host portability tier (`make test-lib-hosts` stays green). |
| **`lib/math`** (`M1`) | `sparse_linalg_sig.sml`, `sparse_linalg.sml`, `library.build` | Add `SparseLinAlg` (`SPARSE_LIN_ALG`): immutable CSR sparse real matrices, SpMV, transpose, Jacobi/SSOR/IC0 preconditioned Conjugate Gradient (`solveCg`), **Lanczos symmetric eigensolver** (`symEigenSmallest` / `symEigenLargest` with full reorthogonalization), power & shifted-inverse iteration, and RCM fill-reducing ordering + sparse $LDL^T$ / Cholesky (`solveSparseSym`). | Shared numerical backbone for `lib/graph` (spectral Laplacian, Fiedler vector, PageRank, HITS, eigenvector/Katz centrality), `lib/graphviz` (Stress Majorization, Spectral/Hall layout, PRISM), and future Layer 1 math roadmaps. Differential-verified against `scipy.sparse.linalg`. |
| **`lib/geom2d`** (`M8`) | `geom2d_spatial_sig.sml`, `geom2d_spatial.sml`, `geom2d_mesh_sig.sml`, `geom2d_mesh.sml`, `library.build` | Add `Geom2dSpatial` (Barnes-Hut 2D quadtree with multipole moments, dynamic/STR-packed 2D R-tree, uniform spatial hash) and `Geom2dMesh` (Shewchuk adaptive-exact `orient2d`/`incircle`, Andrew convex hull, Bowyer-Watson Delaunay triangulation & Voronoi dual, polygon clipping/offset, exact ray-to-shape boundary intersection, 2D visibility graphs, triangulated-channel funnel shortest path, Dwyer-Marriott-Stuckey VPSC active-set solver). | Reusable computational geometry powering Barnes-Hut force layouts (`sfdp`/ForceAtlas2/FMMM), PRISM Voronoi overlap removal, obstacle-avoiding spline funnels, orthogonal/polyline visibility routing, node-boundary edge clipping, and R-tree marquee `regionQuery`. Verified against `scipy.spatial`. |
| **`lib/draw`** (`M9`) | `draw_arrow_sig.sml`, `draw_arrow.sml`, `draw_text_path_sig.sml`, `draw_text_path.sml`, `draw_table_sig.sml`, `draw_table.sml`, `draw_sig.sml`, `draw.sml`, `draw_raster.sml`, `library.build` | Add `DrawArrow` (complete Graphviz 11 primitive shapes + `l`/`r`/`o` modifiers + compound arrow chains, TikZ Stealth/Latex/Barbed, yFiles/UML crowsfoot/diamond/triangle), `DrawTextPath` (curved glyph placement along `Geom2d.segment list`), `DrawTable` (HTML-like `<TABLE>`/`<TR>`/`<TD>` colspan/rowspan/borders/fills, Graphviz `record`/`Mrecord`, UML compartments, rich legends using `FontLayout.layoutMixedMath`), plus soft `Halo` / `DropShadow` support in `Draw` & `DrawRaster` (separable linear-sRGB Gaussian blur) and `SvgDraw`/`PdfDraw` support. | Eliminates duplicated arrowhead, curved-label, and box-table code across `lib/graphviz`, `lib/plot`, and `lib/dot/viz`. Existing `lib/draw`, `lib/svg/draw`, and `lib/pdf/draw` tests stay 100% green. |
| **`lib/viz` & `lib/plot`** (`M10`) | New `lib/viz/{library.build,README.md,viz_scale*,viz_theme*,viz_legend*,viz_figure*}`; refactor `lib/plot/{library.build,plot_scale*,plot_theme*,plot_layout.sml,plot*,plot_stat*}` + `examples/plot/*` + `tests/lib/plot/*` | Extract `VizScale` (continuous/color/size scales + Talbot-Lin-Hanrahan ticks), `VizTheme` (typography + palettes + publication/classic/minimal/ggplotGray/dark/tufte presets), `VizLegend` (swatch/colorbar/size legends), and `VizFigure` (heterogeneous multi-panel `grid`/`row`/`col` composing any `panel` producing `Draw.scene` + picking views). Refactor `lib/plot` cleanly onto `lib/viz` (dropping duplicate scale/theme types; `PlotTheme.t` extends `VizTheme.t` with Cartesian spine/grid fields; `Plot.figure` unifies with `VizFigure.t`). | Gives Rune one idiomatic visualization ecosystem where `Plot` and `GraphViz` share scales, palettes, themes, legends, and multi-panel figures natively. Verified by re-running all `lib/plot` suites, `plotconf`, `examples/plot/*`, and `docs-figures`. |
| **`lib/logic`** (`M11`) | `lib/logic/proof_export.sml`, `lib/logic/library.build` | Refactor `ProofExport.folProofToDot`, `kripkeModelToDot`, `robddToDot`, and `rewriteProofToDot` from hand-concatenated strings to `Dot` AST + `DotPrint`. | Eliminates ad-hoc DOT escaping bugs and proves `lib/dot`'s zero-graphics ergonomics on a real Rune client. |

---

## Comparative Study & Feature-Parity Matrix

### Part I: General-Purpose Graph Libraries -> `lib/graph`

| Capability | NetworkX | BGL | NetworKit | LEDA | igraph | nauty / Traces | Rune `lib/graph` Module & Design |
|---|---|---|---|---|---|---|---|
| **Compact huge-graph storage** | Dict-of-dicts (slow on $10^6$ edges) | `compressed_sparse_row_graph` | Compact integer CSR/adj + free-list | Static/dynamic `graph` + `node_array` | Indexed edge-list + sorted CSR (`oi`/`ii`) | Dense bitsets & sparse `sparsegraph` | **`GraphCsr`** (flat `int vector` CSR/CSC + unboxed `real vector` weights + `NodeMap`/`EdgeMap`) + **`GraphBuilder`** |
| **Polymorphic / ergonomic API** | Arbitrary node/edge dicts | Property maps + vertex/edge descriptors | Integer IDs + external vectors | Parameterized `GRAPH<v,e>` | Vertex/edge attribute vectors | Integer vertices + vertex colors | **`Graph`** (`('n, 'e) Graph.t`, `Directed`/`Undirected`/`Mixed`, multi/self-loops) + zero-copy **`GraphView`** |
| **Specialized topology** | Subgraph/multi views | `filtered_graph`, `reverse_graph`, planar faces | Dynamic edge-stream `GraphEvent` | `planar_map`, `ugraph` | Bipartite, incidence | Colored graphs | **`GraphEmbed`** (planar DCEL/dual), **`GraphHierarchy`** (nested clusters/coarsening), **`GraphHyper`**, **`GraphDynamic`** |
| **Traversal & decomposition** | BFS/DFS, SCC, biconnected, dominators, bridges | Visitor-based BFS/DFS, SCC, biconnected, dominators | Parallel BFS/DFS, SCC, biconnected | BFS/DFS, SCC, biconnected, triconnected | BFS/DFS, SCC, biconnected, bridges, dominators | — | **`GraphTraverse`**: BGL-visitor BFS/DFS, bidir BFS, toposort, Tarjan/Kosaraju SCC, WCC, **BC-trees**, **SPQR-trees**, Lengauer-Tarjan dominators, Eulerian, FAS, $O(1)$ LCA |
| **Shortest paths & spanning trees** | Dijkstra, A*, BF, Johnson, FW, Yen, MST, arborescence, Steiner | Dijkstra, A*, BF, Johnson, FW, Kruskal, Prim | Dijkstra, BFS, `iFub` diameter, approx distances | Dijkstra, BF, Johnson, MST | Dijkstra, BF, Johnson, Yen, MST | — | **`GraphPath`**: BFS, Dijkstra (4-ary heap), A*, 0-1/Dial, Bellman-Ford + neg cycle, SPFA, DAG critical path, Johnson, FW, Yen $k$-shortest, `iFub` diameter/radius, Kruskal/Prim/Boruvka MST, Chu-Liu/Edmonds arborescence, Steiner 2-approx |
| **Flows, cuts & matching** | Preflow-push, Dinic, EK, Stoer-Wagner, Gomory-Hu, **Network Simplex**, Blossom, Hungarian | Edmonds-Karp, Push-Relabel, Boykov-Kolmogorov, SSP min-cost, Edmonds matching | — | Dinic, Preflow-push, min-cost flow, max-weight Blossom, Stoer-Wagner | Push-Relabel, Gomory-Hu, bipartite matching | — | **`GraphFlow`** (Dinic w/ scaling, Push-Relabel w/ gap/global, EK, Stoer-Wagner, Gomory-Hu, **SSP + Network Simplex**) & **`GraphMatch`** (Hopcroft-Karp, Hungarian/JV, **Edmonds' Blossom** card & max-weight, Gale-Shapley) |
| **Planarity & graph structure** | Left-Right planarity, chordal, coloring, Bron-Kerbosch | **Boyer-Myrvold** planarity + Kuratowski + planar embedding | Core, triangles | Planarity + Kuratowski + embedding, series-parallel | Chordal, coloring, maximal cliques | — | **`GraphPlanar`** (**Boyer-Myrvold $O(V)$** + Kuratowski witness + `GraphEmbed` dual + maximal planar subgraph + dual planarization) & **`GraphStruct`** (series-parallel, chordal/LexBFS/MCS/PEO, DSATUR/Welsh-Powell/Vizing, Bron-Kerbosch Tomita) |
| **Large-scale network analytics** | PageRank, HITS, Brandes, Louvain, k-core, triangles, link pred | Betweenness, clustering, PageRank | **Kadabra/RK sampled betweenness**, pivot closeness, **PLM/PLP (Louvain/Leiden)**, Chiba-Nishizeki, k-core, coarsening | — | PageRank, HITS, Brandes, **Leiden/Louvain**, LPA, k-core, motifs, assortativity | — | **`GraphCentrality`** (PageRank, HITS, eigenvector/Katz via `SparseLinAlg`, exact Brandes + **Kadabra/RK adaptive sampling**, pivot closeness/harmonic) & **`GraphCommunity`** (**Louvain & Leiden**, LPA, Girvan-Newman, spectral, $O(V+E)$ $k$-core/$k$-truss, Chiba-Nishizeki triangles/clustering, assortativity/rich-club, NMI/ARI, link prediction, multilevel coarsening) |
| **Isomorphism, automorphisms & exact NP-hard** | VF2 / VF2++, Weisfeiler-Leman | VF2 subgraph isomorphism | — | — | VF2, BLISS canonical labeling | **Equitable partition refinement, Schreier-Sims orbit pruning, canonical form** | **`GraphIso`** (VF2/VF2++ graph & subgraph iso, 1-WL, **McKay `nauty`/Traces canonical labeling & automorphism generators**) + demand-loaded **`GraphExact`** (exact B&B max-clique, chromatic coloring, TSP, min-FAS via `lib/simplex` & `lib/fd`) |
| **Generators** | 80+ classic & random models | Random / small-world / PLOD | ER, BA, Chung-Lu, LFR, Hyperbolic, RGG, Kronecker | Classic, planar, random | ER, BA, WS, SBM, geometric, trees | All small graphs / G6 | **`GraphGen`**: Classic ($K_n, C_n, P_n$, Grid, Torus, Petersen, Platonic, Hypercube), ER, BA, WS, SBM, LFR, Chung-Lu, RGG, Hyperbolic, Kronecker, random DAGs/trees/series-parallel/planar |

### Part II: Graph Visualization Systems -> `lib/graphviz`, `lib/dot`, `lib/graphio`

| Capability | Graphviz | TikZ-graph | OGDF | yFiles | ELK | ggraph | Gephi | Rune Mapping |
|---|---|---|---|---|---|---|---|---|
| **Hierarchical / Layered** | `dot` (Sugiyama, Network Simplex, rank `same`/`min`/`max`, clusters) | `layered` (modular phases, TeX math labels) | `SugiyamaLayout` (pluggable cycle/rank/cross/coord) | `HierarchicLayout` (ports, swimlanes, incremental, groups) | `elk.layered` (ports, port sides/order, nested compound, cross-hierarchy, hyperedges) | `sugiyama` | — | **`GraphLayered`** (pluggable 5-phase + Network Simplex + Brandes-Köpf + ports + compound clusters + cross-hierarchy + hyperedges + swimlanes) |
| **Orthogonal & Planar** | `splines=ortho` (routing only) | — | **Planarization + Tamassia/Kandinsky min-cost-flow + compaction, Schnyder/FPP/Tutte, visibility** | `OrthogonalLayout`, `SeriesParallelLayout`, metro/octilinear | Orthogonal channel routing | — | — | **`GraphOrtho`** (OGDF planarization + Tamassia/Kandinsky flow + compaction, Schnyder/FPP/Tutte, visibility, series-parallel, octilinear) |
| **Force, Stress & Multilevel** | `neato` (KK/Stress Majorization/IPSep), `fdp`, `sfdp` (Hu multilevel + quadtree) | `spring`, `spring electrical` (Hu multilevel) | **FMMM** (multipole multilevel), **PivotMDS**, **StressMinimization**, Davidson-Harel | `OrganicLayout` (groups, overlap, constraints) | `elk.stress`, `elk.force` | `stress`, `fr`, `kk`, `drl`, `lgl`, `backbone` | **ForceAtlas2** (LinLog/BH/hubs/gravity/overlap), **Yifan Hu**, FR, **OpenOrd** | **`GraphForce`** (KK, Stress Majorization, PivotMDS, IPSep-CoLa, Spectral, FR, Yifan Hu/`sfdp`, FMMM, ForceAtlas2, OpenOrd, cluster-organic; all steppable) |
| **Trees, Radial, Circular & Space-Filling** | `twopi`, `circo` (BC-tree), `osage`, `patchwork` (squarified treemap) | `tree` (Reingold-Tilford), `phylogenetic`, `circular` | `TreeLayout`, `RadialTree`, `BalloonLayout`, `CircularLayout` | `TreeLayout`, `RadialLayout`, `Balloon`, `Circular`, `CactusGroup` | `elk.mrtree`, `elk.radial`, `elk.rectpacking`, `elk.box`, `elk.disco` | `tree`, `dendrogram`, `treemap`, `circlepack`, `partition` (sunburst/icicle), `cactus` | Radial axis | **`GraphTree`**, **`GraphCircular`**, **`GraphHierarchyLayout`** (tidy trees, dendrogram, radial/`twopi`, phylogenetic, balloon, cactus, `circo`/cycle circular, treemap, sunburst/icicle, circlepack, `osage`, `elk.disco` packing) |
| **Statistical / Relational Diagrams** | — | — | — | — | — | **Arc/linear, chord, hive, adjacency matrix, centrality, focus/ego, `facet_nodes`/`facet_edges`** | Ego/modularity/centrality sizing & coloring | **`GraphRelational`** + **`GraphVizStat`** (typed `ggraph` aesthetics over `VizScale` + `VizLegend` + `VizFigure` faceting) |
| **Edge Routing, Bundling, Overlap & Labels** | Funnel B-splines, polyline, ortho, PRISM overlap, HTML `<TABLE>`/`record`, head/tail/xlabels | `in`/`out`, `bend left/right`, loops, node-on-edge, LaTeX math | Edge routing, label placement | **Orthogonal channel/bus router**, polyline, curved, generic profit-based labeler, bundling | Port-stub ortho/polyline/spline, node/port/edge label placement, `sporeOverlap`/`sporeCompaction` | `geom_edge_link/arc/fan/bend/diagonal/elbow/bundle/loop`, **Holten bundling** | **Noverlap**, **LabelAdjust**, curved edges | **`GraphRoute`** (straight, TikZ bends/loops, fan, visibility polyline, funnel spline, ortho channel/bus, octilinear, Holten & FDEB bundling), **`GraphOverlap`** (VPSC/PRISM/Noverlap/Spore), **`GraphLabel`** (conflict-free + `DrawTextPath`), **`DrawTable`** + `FontLayout.layoutMixedMath` |
| **3D Graph Visualization** | — | — | — | — | — | — | — | **`GraphViz3d`** (3D FR/Stress/Multilevel/Spherical via `Draw3d` BSP vector + Z-buffer + `Billboard3d` + `Tagged3d`) |
| **File Formats** | DOT / `xdot` / HTML labels | TikZ `.tex` | GML, GraphML | GraphML (`y:*` extensions) | ELK JSON, ELKT | tidygraph / R | **GEXF 1.3** (`viz:*`, temporal), GraphML, GML, Pajek, CSV | **`lib/dot` + `lib/dot/viz`** & **`lib/graphio` + `lib/graphio/viz`** |
| **Interaction, Animation & Incremental** | — | — | — | **Hit-testing, incremental/sketch layout, cluster collapse/expand, morphing** | Incremental hints, ports, compound collapse | — | **Live ForceAtlas2 ticks, temporal network playback, marquee selection** | **`GraphViz.compile`** (`hitTestGraph`, R-tree `regionQuery`), **`GraphAnim`** (curve-resampled morph, dynamic enter/exit, `layoutDiff`), pinned/warm-start/steppable/cluster-collapse |

---

## Technical Architecture & Public Signatures

All signatures follow Rune's 7-bit ASCII Standard ML '97 discipline (no `_prim`,
no `withtype` inside `sig ... end`, direct `structure Foo :> FOO` opaque sealing,
`annotate "demand" in` for demand-loaded compilation, full `docs/doc-comments.md`
usage heads, `Example:` claims, and `Figure:` blocks in `lib/viz` & `lib/graphviz`).

### 1. `lib/math` Extension: `SparseLinAlg` (`M1`)

Added demand-loaded to `lib/math/library.build`:

```sml
signature SPARSE_LIN_ALG =
sig
  type csr_mat

  datatype precond = PrecondNone | PrecondJacobi | PrecondSsor of real | PrecondIc0

  type cg_options = {
    tol : real,
    maxIter : int,
    precond : precond
  }

  type cg_result = {
    solution : real vector,
    residualNorm : real,
    iterations : int,
    converged : bool
  }

  type eigen_options = {
    k : int,
    tol : real,
    maxIter : int,
    seed : Word64.word
  }

  type eigen_result = {
    values : real vector,
    vectors : real vector vector,
    converged : bool
  }

  val fromTriplets : {rows : int, cols : int, entries : (int * int * real) list} -> csr_mat
  val fromCsr : {rows : int, cols : int, rowPtr : int vector, colIdx : int vector, values : real vector} -> csr_mat
  val rows : csr_mat -> int
  val cols : csr_mat -> int
  val nnz : csr_mat -> int
  val transpose : csr_mat -> csr_mat
  val matVec : csr_mat * real vector -> real vector
  val matVecT : csr_mat * real vector -> real vector
  val diag : csr_mat -> real vector

  (* Reverse Cuthill-McKee bandwidth-reducing permutation for symmetric sparsity patterns. *)
  val rcmOrder : csr_mat -> int vector

  (* Preconditioned Conjugate Gradient for SPD sparse linear systems `A x = b`. *)
  val solveCg : cg_options -> csr_mat * real vector * real vector option -> cg_result

  (* Sparse direct LDL^T / Cholesky solver with RCM ordering for medium SPD systems (e.g., Stress Majorization). *)
  val solveSparseSym : csr_mat * real vector -> real vector

  (* Lanczos symmetric eigensolver with full reorthogonalization for smallest or largest `k` eigenpairs. *)
  val symEigenSmallest : eigen_options -> csr_mat -> eigen_result
  val symEigenLargest : eigen_options -> csr_mat -> eigen_result

  (* Power iteration for dominant eigenpair (PageRank / HITS / eigenvector centrality). *)
  val powerIteration : {tol : real, maxIter : int, seed : Word64.word} -> (real vector -> real vector) * int -> {
    value : real,
    vector : real vector,
    iterations : int,
    converged : bool
  }
end
```

### 2. `lib/graph` Architecture & Module Inventory (`M2`–`M7`)

20 demand-loaded modules in `lib/graph/library.build` (`requires collections random math simplex fd end`; `GraphExact` is demand-loaded so clients not calling exact NP-hard solvers never link `simplex`/`fd`):

| Module | Signature | Purpose & Key Complexity Targets |
|---|---|---|
| `GraphError` | `GRAPH_ERROR` | Structured errors (`InvalidNode`, `InvalidEdge`, `NegativeCycle`, `NotPlanar`, `NotDag`, `LimitExceeded`, `BudgetExceeded`). |
| `GraphLimits` | `GRAPH_LIMITS` | DoS/resource bounds (`maxNodes`, `maxEdges`, `maxCrossings`, `maxIsoStates`, `exactBudget`). |
| `GraphCsr` | `GRAPH_CSR` | Compact immutable CSR/CSC topology (`int vector` `outPtr`/`outDst`/`outEdge`, optional `inPtr`/`inSrc`/`inEdge`, unboxed `real vector` weights), $O(1)$ degree/slice access, dense `NodeMap`/`EdgeMap` arrays, zero-copy `GraphView` (filtered, reversed, undirected projection, induced subgraph). |
| `Graph` | `GRAPH` | Ergonomic immutable polymorphic `('n, 'e) Graph.t` (`Directed`, `Undirected`, `Mixed`), opaque `node_id = int`, `edge_id = int`, parallel edges, self-loops, `toCsr` / `fromCsr`, fold/map/filter/contract/complement/line-graph/cartesian-product. |
| `GraphBuilder` | `GRAPH_BUILDER` | Mutable high-throughput builder (dense free-list, batch edge insertion, contraction, compaction, $O(V + E)$ `freeze : ('n, 'e) t -> ('n, 'e) Graph.t` and `freezeCsr`). |
| `GraphEmbed` | `GRAPH_EMBED` | Combinatorial planar half-edge / DCEL structure (`dart_id`, `twin`, `next`, `prev`, `origin`, `face`, `outerFace`), face enumeration, Euler characteristic check $V - E + F = 2$, and `dualGraph`. |
| `GraphHierarchy` | `GRAPH_HIERARCHY` | General rooted cluster/nesting tree over vertices (`parent`, `children`, `depth`, `lca`, `leaves`, `inducedCut`, multilevel coarsening chains, hierarchical dendrograms). |
| `GraphHyper` | `GRAPH_HYPER` | Hypergraph (`node_id`, `hyperedge_id`, incidence lists, clique/star/bipartite-Levi expansion). |
| `GraphDynamic` | `GRAPH_DYNAMIC` | Temporal/evolving graphs: node & edge time intervals `[tStart, tEnd]`, event streams (`AddNode`, `DelNode`, `AddEdge`, `DelEdge`, `SetWeight`), `snapshotAt : real -> t -> ('n, 'e) Graph.t`, `window : real * real -> t -> ('n, 'e) Graph.t`, temporal paths. |
| `GraphTraverse` | `GRAPH_TRAVERSE` | BGL-style visitor BFS/DFS, bidirectional BFS, Kahn/DFS toposort, Tarjan & Kosaraju SCC, WCC, **BC-tree** (articulation points, bridges, biconnected blocks), **SPQR-tree** (Gutwenger-Mutzel triconnected S/P/Q/R skeleton decomposition), 2-edge-connected components, Lengauer-Tarjan dominators, Eulerian path/circuit, Feedback Arc Set (Eades-Lin-Smyth $O(V+E)$ + Berger-Shor), $O(1)$ Euler-tour sparse-table LCA. |
| `GraphPath` | `GRAPH_PATH` | Unweighted BFS SSSP, 4-ary heap Dijkstra, A*, 0-1/Dial BFS, Bellman-Ford (+ negative cycle witness), SPFA, DAG shortest & longest (critical) paths, Johnson sparse APSP, Floyd-Warshall, Yen $k$-shortest loopless paths, `iFub` exact/approx diameter & radius + eccentricity, Kruskal/Prim/Boruvka MST/MSF, Chu-Liu/Edmonds minimum spanning arborescence, Kou-Markowsky-Berman Steiner tree 2-approx. |
| `GraphFlow` | `GRAPH_FLOW` | Dinic (with capacity scaling), Push-Relabel (highest-label + global/gap relabeling), Edmonds-Karp, min $s$-$t$ cut, Stoer-Wagner global min-cut, Gomory-Hu cut tree, **Min-Cost Flow** (Successive Shortest Path w/ Johnson potentials) & **Network Simplex** (spanning-tree basis with candidate-list block pivoting — directly serving `dot` ranking and Tamassia orthogonalization). |
| `GraphMatch` | `GRAPH_MATCH` | Hopcroft-Karp bipartite max-cardinality ($O(E \sqrt{V})$), Hungarian / Jonker-Volgenant min/max-weight bipartite assignment ($O(V^3)$), **Edmonds' Blossom** general max-cardinality matching AND general maximum-weight matching (primal-dual blossom shrinking/expansion), Gale-Shapley stable matching. |
| `GraphPlanar` | `GRAPH_PLANAR` | **Boyer-Myrvold $O(V)$ planarity test** producing EITHER a verified `GraphEmbed.t` combinatorial planar embedding OR a verified Kuratowski subdivision witness ($K_5$ or $K_{3,3}$); maximal planar subgraph (PQ/DFS heuristic); edge re-insertion via shortest path in the dual graph with crossing dummy nodes (`planarize`, OGDF's exact foundation). |
| `GraphStruct` | `GRAPH_STRUCT` | Series-parallel recognition & SP-tree decomposition, chordal recognition (LexBFS + PEO + MCS), greedy graph coloring (DSATUR, Welsh-Powell, smallest-last), Vizing / Misra-Gries edge coloring ($\le \Delta + 1$), maximal cliques (Bron-Kerbosch with Tomita pivoting & degeneracy ordering), greedy/2-approx vertex cover & independent set. |
| `GraphCentrality` | `GRAPH_CENTRALITY` | Degree/in-degree/out-degree/weighted strength, PageRank (CSR power iteration + personalized teleport vector), HITS (hubs & authorities), Eigenvector & Katz centrality (via `SparseLinAlg`), exact Brandes betweenness (unweighted & weighted, node & edge), **NetworKit Kadabra / Riondato-Kornaropoulos adaptive-sampling betweenness** ($(\epsilon, \delta)$-guarantee for $10^5$–$10^6$ edges), exact & pivot-sampled closeness/harmonic centrality, eccentricity, coreness. |
| `GraphCommunity` | `GRAPH_COMMUNITY` | **Louvain** & **Leiden** (Traag-Waltman-van Eck refinement phase guaranteeing connected communities) modularity optimization, Label Propagation (LPA), Girvan-Newman hierarchical edge-betweenness, Spectral bipartition & $k$-way clustering (Fiedler/normalized Laplacian via `SparseLinAlg.symEigenSmallest`), $O(V+E)$ Batagelj-Zaversnik **$k$-core** & **$k$-truss**, Chiba-Nishizeki triangle counting & local/global clustering coefficient, assortativity, reciprocity, rich-club, partition quality (modularity $Q$, NMI, ARI), link prediction (Common Neighbors, Jaccard, Adamic-Adar, Resource Allocation, Preferential Attachment, SimRank), **multilevel graph coarsening** (`HeavyEdgeMatching`, `WalshawHu`, `AlgebraicDistance`, returning a `GraphHierarchy.t` + coarse `GraphCsr.t` chain). |
| `GraphIso` | `GRAPH_ISO` | **VF2 / VF2++** exact graph & induced/monomorphic subgraph isomorphism (with optional node/edge color/label predicates), 1-WL Weisfeiler-Leman color refinement & canonical graph hash, and **McKay `nauty`/Traces-style canonical labeling & automorphism group**: equitable partition refinement, individualization-refinement search tree, target-cell selection, Schreier-Sims orbit pruning, returning `{canonicalOrder : int vector, generators : int vector list, groupSize : IntInf.int, orbits : int vector}`. |
| `GraphExact` | `GRAPH_EXACT` | *(Demand-loaded over `lib/simplex` & `lib/fd`)* Budget-guarded exact NP-hard combinatorial solvers: `maxClique` (Tomita MCQ/MCS branch-and-bound with coloring upper bounds), `exactColoring` (DSATUR B&B + `Fd` constraint solver), `exactTsp` (Held-Karp DP for $n \le 20$ + Little/Simplex subtour-elimination B&B), `exactMinFas` (cycle-cut ILP via `FloatSimplex.bbInf` / B&B for small exact Sugiyama cycle breaking). |
| `GraphGen` | `GRAPH_GEN` | Deterministic seeded (`Random.t`) & classic graph generators: Complete $K_n$, Cycle $C_n$, Path $P_n$, Wheel, Star, Complete Bipartite $K_{m,n}$, Grid, Torus, Hypercube $Q_d$, Petersen, Platonic solids, Balanced/Random Trees, Random DAGs, Series-Parallel, Maximal Planar Triangulations, Erdős-Rényi $G(n,p)$ & $G(n,m)$, Watts-Strogatz, Barabási-Albert, Stochastic Block Model (SBM), LFR community benchmark, Chung-Lu, Random Geometric Graph (RGG), Hyperbolic Random Graph, Kronecker/RMAT (for $10^6$-edge stress benchmarks). |

Core `GRAPH_CSR` and `GRAPH` sketch:

```sml
signature GRAPH_CSR =
sig
  datatype direction = Directed | Undirected | Mixed

  type node_id = int
  type edge_id = int
  type t

  (* Zero-copy filtered/reversed/projected read-only view over a CSR topology. *)
  type view

  val direction : t -> direction
  val nodeCount : t -> int
  val edgeCount : t -> int
  val isMulti : t -> bool
  val hasSelfLoops : t -> bool

  (* O(1) slice access into contiguous CSR/CSC adjacency arrays. *)
  val outDegree : t * node_id -> int
  val inDegree : t * node_id -> int
  val outNeighbors : t * node_id -> {offsets : int * int, dst : node_id vector, edges : edge_id vector}
  val inNeighbors : t * node_id -> {offsets : int * int, src : node_id vector, edges : edge_id vector}
  val edgeEndpoints : t * edge_id -> node_id * node_id
  val edgeDirected : t * edge_id -> bool
  val edgeWeight : t * edge_id -> real (* 1.0 when unweighted *)
  val foldOut : (node_id * edge_id * 'a -> 'a) -> 'a -> t * node_id -> 'a
  val foldIn : (node_id * edge_id * 'a -> 'a) -> 'a -> t * node_id -> 'a

  (* Zero-copy BGL/NetworkX-style views. *)
  val fullView : t -> view
  val reverseView : view -> view
  val undirectedView : view -> view
  val filterNodes : (node_id -> bool) -> view -> view
  val filterEdges : (edge_id -> bool) -> view -> view
  val materialize : view -> t
end
```

### 3. `lib/geom2d` Computational Geometry Extensions (`M8`)

Added demand-loaded to `lib/geom2d/library.build`:

- **`Geom2dSpatial` (`GEOM2D_SPATIAL`):**
  - `quadtree`: Barnes-Hut spatial tree over weighted points `{pos : Geom2d.point, mass : real, id : int}` with center-of-mass + optional quadrupole moment expansion (supporting both Barnes-Hut force layouts and OGDF FMMM multipole evaluation), `build`, `foldForces : {theta : real} -> ...`, `queryBox`, `nearestK`.
  - `rtree`: Bulk-loaded Sort-Tile-Recursive (STR) 2D R-tree over `(int * Geom2d.box)` supporting $O(\log n + k)$ `queryBox` (marquee selection & overlap detection), `queryPoint`, `nearestK`, and incremental insert/delete.
- **`Geom2dMesh` (`GEOM2D_MESH`):**
  - Adaptive-robust geometric predicates (`orient2d`, `incircle` with Shewchuk error-free expansion fallback for degenerate/collinear points).
  - `convexHull : Geom2d.point vector -> Geom2d.point vector` (Andrew's monotone chain).
  - `delaunay : Geom2d.point vector -> {points : Geom2d.point vector, triangles : (int * int * int) vector, edges : (int * int) vector}` (Bowyer-Watson with super-triangle cleanup) & `voronoi` (clipped dual Voronoi cells over a bounding box).
  - `rayIntersectShape : {origin : Geom2d.point, dir : Geom2d.vec, contours : Geom2d.segment list list} -> Geom2d.point option` (exact edge endpoint clipping to arbitrary node shapes — boxes, ellipses, polygons, rounded rects, stars!).
  - `visibilityGraph : {obstacles : Geom2d.point vector vector, terminals : Geom2d.point vector} -> ...` and `funnelShortestPath : {corridor : (Geom2d.point * Geom2d.point) vector, start : Geom2d.point, goal : Geom2d.point} -> Geom2d.point vector` (exact Lee-Preparata / Hershberger-Snoeyink funnel for Graphviz obstacle-avoiding B-splines & polylines!).
  - `vpscSolve : {vars : {desired : real, weight : real} vector, sepConstraints : {left : int, right : int, gap : real} list} -> real vector` (Dwyer-Marriott-Stuckey active-set Variable Placement with Separation Constraints in $O(m \log m)$ — powering IPSep-CoLa, VPSC overlap removal, and layered compaction!).

### 4. `lib/draw` Diagramming Extensions (`M9`)

Added demand-loaded to `lib/draw/library.build` (and propagated cleanly in `SvgDraw` & `PdfDraw`):

- **`DrawArrow` (`DRAW_ARROW`):**
  - Complete catalog of arrow primitives: Graphviz's full 11 primitive shapes (`ArrowNormal`, `ArrowInv`, `ArrowDot`, `ArrowBox`, `ArrowCrow`, `ArrowDiamond`, `ArrowTee`, `ArrowVee`, `ArrowCurve`, `ArrowIcurve`, `ArrowNone`) with `SideBoth | SideLeft | SideRight` and `Filled | Open` modifiers plus compound chains (up to 4 stacked heads per endpoint, matching Graphviz `arrowhead="odiamondnormal"`), TikZ arrows (`TikzStealth`, `TikzLatex`, `TikzBarbed`, `TikzTo`), and yFiles/UML arrows (`UmlGeneralization`, `UmlComposition`, `UmlAggregation`, `ErOne`, `ErMany`, `ErZeroOrOne`, `ErZeroOrMany`).
  - `placeArrow : {spec : spec, tip : Geom2d.point, tangentAngleRad : real, sizePt : real, strokeWidthPt : real, color : Color.t} -> {node : Draw.node, trimDistPt : real}` (automatically computes shaft pullback `trimDistPt` so thick strokes never poke through pointed arrowheads!).
- **`DrawTextPath` (`DRAW_TEXT_PATH`):**
  - Places any `FontShape.shaped_glyph list` or mixed-math run along an arbitrary `Geom2d.segment list` at arc-length offset `s` with upright-orientation enforcement (never upside-down labels!) and perpendicular offset `normalOffsetPt`.
- **`DrawTable` (`DRAW_TABLE`):**
  - Full 2D constraint-solved grid/table box renderer supporting `colspan`, `rowspan`, cell alignment (`Left`/`Center`/`Right`, `Top`/`Middle`/`Bottom`), cell padding/spacing, per-cell & table borders/sides/rounded corners, background fills/gradients, **port anchors** (`portName -> Geom2d.box`, directly exposing exact cell port coordinates for Graphviz `<TD PORT="p">` and `record`/`Mrecord` `<p>` fields!), and inline LaTeX `$...$` math via `FontLayout.layoutMixedMath`.
- **Halos & Soft Shadows (`Draw` / `DrawRaster`):**
  - `Draw.DropShadow of {dxPt : real, dyPt : real, blurRadiusPt : real, color : Color.t, child : Draw.node}` (implemented via separable linear-sRGB Gaussian blur in `DrawRaster`, SVG `<filter><feDropShadow>` in `SvgDraw`, and clean soft-offset fallback in `PdfDraw`) + `Draw.labelHalo` helper for crisp edge labels crossing dense edge bundles.

### 5. `lib/viz` Shared Visualization Layer & `lib/plot` Unification (`M10`)

Four demand-loaded modules in `lib/viz/library.build` (`requires collections color geom2d geom3d font image draw end`):

- **`VizScale` (`VIZ_SCALE`):** Absorbs and generalizes `PlotScale` (`continuous`: `Linear`, `Log10`, `LogBase`, `Symlog`, `Sqrt`, `Reverse`; `color_scale`: `Sequential`, `Diverging`, `Categorical`; new `size_scale`: `AreaLinear`, `RadiusLinear`, `LogSize`; `tick`; `forward`/`inverse`/`ticks`/`sampleColor`/`sampleSize`).
- **`VizTheme` (`VIZ_THEME`):** Shared base visual theme record (`name`, `background`, `surface`, `foreground`, `mutedForeground`, `borderColor`, `typeface : FontBook.typeface_pair`, `titleSizePt`, `subtitleSizePt`, `labelSizePt`, `smallSizePt`, `palette`, `colormap`, `divergingColormap`) with curated presets (`publication`, `classic`, `minimal`, `ggplotGray`, `dark`, `tufte`, `tikz`).
- **`VizLegend` (`VIZ_LEGEND`):** Shared layout & rendering for discrete swatch/shape/line legends, continuous vertical/horizontal Oklab colorbars with Talbot ticks, and nested bubble/node-size legends — emitting `Draw.node` + `Tagged` picking entries for both `Plot` and `GraphViz`.
- **`VizFigure` (`VIZ_FIGURE`):** Unified heterogeneous multi-panel figure layout (`panel`, `figure`, `single`, `fromScene`, `grid`, `row`, `col`, `inset`, `withFigureTitle`, `withFigureTheme`, `compile`, `toDraw`, `toImage`), letting users compose `Plot.toPanel p` right next to `GraphViz.toPanel g` in a single publication figure!
- **`lib/plot` Refactor:** `PlotTheme.t` embeds `base : VizTheme.t` + Cartesian fields (`gridColor`, `showMajorGrid`, `showMinorGrid`, `showTopRightSpines`); `Plot` uses `VizScale` directly and exposes `Plot.toPanel : plot2d -> VizFigure.panel` / `Plot.toPanel3d : plot3d -> VizFigure.panel` while keeping `Plot.single`/`grid`/`row`/`col`/`compile`/`toDraw`/`toImage` delegating cleanly to `VizFigure`!

### 6. Companion File Format Libraries (`lib/dot`, `lib/dot/viz`, `lib/graphio`, `lib/graphio/viz`) (`M11`, `M12`, `M20`)

- **`lib/dot` (`requires collections unicode entities source pretty color graph end`, zero graphics deps):**
  - `DotLex` / `DotParse` / `DotAst`: Complete Graphviz DOT grammar (`strict`, `graph`/`digraph`, `subgraph`, chained edges `a -> b -> c [attrs]`, port/compass `id:port:nw`, C `/* */` + C++ `//` + `#` preprocessor line comments, string concatenation `"a" + "b"`, escape sequences `\n`/`\l`/`\r`/`\N`/`\E`/`\G`/`\T`/`\H`/`\L`, HTML-like string `<...>`).
  - `DotHtml`: Full Graphviz HTML-like label parser & AST (`<TABLE>`, `<TR>`, `<TD>`, `<VR/>`, `<HR/>`, `<BR/>`, `<FONT>`, `<B>`, `<I>`, `<U>`, `<O>`, `<S>`, `<SUB>`, `<SUP>`, `<IMG/>`, `PORT`, `COLSPAN`, `ROWSPAN`, `BGCOLOR`, `COLOR`, `BORDER`, `CELLBORDER`, `CELLPADDING`, `CELLSPACING`, `ALIGN`, `VALIGN`, `SIDES`, `STYLE="ROUNDED"`), using `lib/entities` for HTML named entities!
  - `DotAttr`: Strongly typed interpretation of the full Graphviz attribute catalog (layouts, `rankdir`, `splines`, `overlap`, `nodesep`, `ranksep`, `sep`, `pad`, `margin`, `shape`, `style`, `color`/`fillcolor`/`fontcolor`/`colorscheme` including X11 & Brewer palettes, `arrowhead`/`arrowtail`/`dir`/`arrowsize`, `fontname`/`fontsize`, `pos`/`lp`/`bb`/`rects`/`width`/`height`, `cluster`, `compound`/`lhead`/`ltail`, `constraint`, `minlen`, `weight`, `samehead`/`sametail`).
  - `DotXdot`: Parser & emitter for Graphviz `xdot` drawing operations (`E`, `e`, `P`, `p`, `L`, `B`, `b`, `T`, `t`, `C`, `c`, `F`, `S`, `I`, `H`) for round-trip interop and differential testing against `/usr/bin/dot -Txdot`.
  - `DotDoc`: Span-preserving lossless CST minimal-diff editor (matching `JsonDoc`/`YamlDoc`/`TomlDoc`) + `DotPrint` (`Pretty` formatted & compact emission).
  - `DotGraph`: Bidirectional `DotAst.graph <-> (DotAttr.node_attrs, DotAttr.edge_attrs) Graph.t * GraphHierarchy.t`.
- **`lib/dot/viz` (`requires dot graphviz draw font color geom2d end`):**
  - `DotViz`: `fromDot : DotAst.graph -> GraphViz.diagram`, `renderDot : FontBook.t -> string -> Draw.scene`, `renderXdot : FontBook.t -> DotAst.graph -> Draw.scene`, and `toDotWithLayout : GraphViz.compiled_graph -> DotAst.graph` (emitting valid positioned DOT + `pos`/`bb`/`lp`/`xdot` attributes!).
- **`lib/graphio` (`requires collections unicode source io binary xml json csv pretty graph end`, zero graphics deps):**
  - `GraphMl`: W3C/GraphML 1.0 & 1.1 reader/writer over `lib/xml` (typed `<key>`/`<data>`, default values, nested `<graph>` compound hierarchy, `<port>`, `<hyperedge>`, lossless `<data>` extension preservation for yFiles).
  - `Gexf`: Gephi GEXF 1.3 reader/writer over `lib/xml` (static + `mode="dynamic"` `<spells>`/`start`/`end`, time-varying `<attvalues>`, nested hierarchy, preserving `<viz:*>` extension elements).
  - `Gml`: OGDF/igraph/yEd Graph Modeling Language recursive key-value lexer, parser, AST, and `Pretty` writer.
  - `ElkIo`: Eclipse Layout Kernel JSON (`ElkGraph` over `lib/json` with nested `children`, `ports`, `edges`, `labels`, `layoutOptions`) and ELKT text DSL parser/emitter.
  - `Graph6`: Brendan McKay's compact `Graph6`, `Sparse6`, and `Digraph6` binary-ASCII codecs (both single-graph and multi-graph streaming readers for `nauty` corpora!).
  - `GraphStreamIo`: Constant-memory streaming parsers & writers for Matrix Market (`.mtx` coordinate/array, symmetric/skew/general), DIMACS (`.gr` shortest-path, `.max` max-flow, `.col` coloring), Pajek (`.net`), and CSV/TSV/EdgeList/AdjacencyList over `lib/io` & `lib/csv`.
- **`lib/graphio/viz` (`requires graphio graphviz draw font color geom2d pretty end`):**
  - `GraphIoViz`: Bidirectional visual-geometry codecs for **yFiles GraphML** (`y:ShapeNode`, `y:PolyLineEdge`, `y:BezierEdge`, `y:GroupNode`, `y:NodeLabel`, `y:EdgeLabel`), **GEXF 1.3 `viz:*`** (`viz:position`, `viz:size`, `viz:color`, `viz:shape`, plus temporal `GraphDynamic` -> `GraphAnim` playback!), **GML `graphics`** (`x`/`y`/`w`/`h`/`type`/`fill`/`Line`), **ELK JSON** (`x`/`y`/`width`/`height`/`sections`/`bendPoints`/`junctionPoints`), and clean **TikZ / PGF `.tex` export** (`toTikz : tikz_options -> GraphViz.compiled_graph -> string` producing standalone or embeddable `tikzpicture` code verified live with `/usr/bin/lualatex`!).

### 7. `lib/graphviz` Complete Module Inventory & Key Signatures (`M13`–`M19`)

19 demand-loaded modules in `lib/graphviz/library.build` (`requires collections random color geom2d geom3d math font image draw viz graph end`, **zero** external file-format dependencies):

| Module | Purpose |
|---|---|
| `GraphGeom` | Pure immutable resolved layout geometry (`node_geom`, `port_geom`, `cluster_geom`, `edge_geom` with `Geom2d.segment list` + bend points + junction points, `label_geom`, `layout`, `layout3d`), coordinate transforms, bounds, `layoutDiff`. |
| `GraphPort` | First-class ELK/yFiles/DOT port model (`port_id`, `port_side` `North`/`South`/`East`/`West`/`Free`, `port_constraint` `Free`/`FixedSide`/`FixedOrder`/`FixedRatio`/`FixedPos`, border offset, compass points `N`/`NE`/`E`/`SE`/`S`/`SW`/`W`/`NW`/`C`). |
| `GraphShape` | Complete vector node-shape catalog: Graphviz polygon/geometric/record/Mrecord/bio/UML/flowchart shapes, TikZ shapes, yFiles group/tab/folder/cylinder/diamond/hexagon/star/stadium/pill, plus arbitrary custom `DrawPath` / `Draw.node` shapes and exact boundary-port/clipping hooks. |
| `GraphTheme` | Visual graph themes extending `VizTheme.t` with node/edge/cluster/port/label styling defaults (`publication`, `classic`, `minimal`, `dark`, `tufte`, `tikz`, `graphviz`, `gephi`, `elk`). |
| `LayoutMetrics` | Quantitative aesthetic quality evaluator: edge-edge crossing count (Bentley-Ottmann / sweep), edge-node overlap count, node-node overlap area, label overlap count, total & mean edge length, edge length coefficient of variation, normalized stress energy, total bend count, minimum angular resolution, bounding-box area, aspect ratio, symmetry score. |
| `GraphLayered` | Modular 5-phase Sugiyama + `dot` + `elk.layered` + yFiles swimlanes engine (cycle removal, Network Simplex / Coffman-Graham / Longest-Path / constrained rank assignment, barycenter/median/sifting/transpose port-aware crossing min, Brandes-Köpf / Network Simplex horizontal placement, nested compound clusters, cross-hierarchy edges, hyperedges, swimlanes, TikZ phase hooks). |
| `GraphOrtho` | OGDF planarization + Tamassia / Kandinsky min-cost-flow orthogonalization (`GraphFlow.networkSimplex`) + flow/visibility compaction, planar straight-line (Schnyder / FPP / Tutte / upward planar), Tamassia-Tollis visibility representations, yFiles series-parallel, octilinear metro-map layout. |
| `GraphForce` | Stress & force-directed engines: Kamada-Kawai, Gansner-Koren-North Stress Majorization (`SparseLinAlg`), Brandes-Pich PivotMDS, IPSep-CoLa constrained stress (`Geom2dMesh.vpscSolve`), Spectral/Hall; Fruchterman-Reingold, Yifan Hu / `sfdp` multilevel (Barnes-Hut + `GraphCommunity.coarsen`), OGDF FMMM multipole multilevel, Gephi ForceAtlas2 (LinLog, dissuade hubs, edge-weight influence, gravity, strong gravity, prevent overlap, Barnes-Hut, adaptive speed), OpenOrd, `fdp`/yFiles cluster-aware organic. All expose steppable `init`/`step`/`energy`/`converged`/`snapshot` state! |
| `GraphTree` | Buchheim-Jünger-Leipert / Reingold-Tilford $O(n)$ tidy trees (arbitrary node sizes, top-down/bottom-up/left-right/compact), dendrograms (branch heights + aligned leaves), radial trees (`twopi` + radial tidy), phylogenetic / cladogram trees, balloon trees, cactus group trees. |
| `GraphCircular` | Single-cycle circular crossing minimization (Baur-Brandes + sifting) and biconnected circular (`circo` / yFiles `CircularLayout`) using `GraphTraverse.bcTree`. |
| `GraphHierarchyLayout` | Space-filling & container packing: squarified / strip / slice-and-dice treemaps (`patchwork` / `ggraph`), sunburst & icicle partitions, Wang-Collins circle packing, `osage` clustered array packing, and `elk.disco` connected-component rectangle packing (Skyline / Guillotine / Aspect-ratio optimal). |
| `GraphRelational` | Statistical network diagrams (`ggraph`): arc / linear diagrams (ordered by degree, modularity, spectral/RCM seriation, or custom key), weighted chord diagrams (ribbon Bezier arcs), hive plots (radial axes partitioned by node metric), seriated adjacency matrix plots, and focus / ego / centrality concentric-ring layouts. |
| `GraphRoute` | Edge routing & bundling: straight, TikZ curved (`in`/`out`/`bendLeft`/`bendRight`/`looseness`), multi-edge parallel fan separation, self-loop routing, visibility-graph polylines, triangulated-channel funnel B-splines & cubics (`splines=true`), **yFiles/ELK orthogonal channel/bus router** (A* with bend/crossing penalties + port stubs + bus merging), octilinear router, **Holten hierarchical edge bundling** & **FDEB force-directed edge bundling**. |
| `GraphOverlap` | Node overlap removal & compaction: Dwyer-Marriott-Stuckey VPSC / FTA, **Graphviz PRISM** (Proximity Stress Model over Delaunay triangulation), Gephi Noverlap, and `elk.sporeCompaction` (Voronoi/visibility compaction). |
| `GraphLabel` | Automatic conflict-free label placement: internal/external node labels (LaTeX `$...$` + `DrawTable`), port labels, midpoint/head/tail/external edge labels, curved text-along-path (`DrawTextPath`), and greedy/simulated-annealing Gephi `LabelAdjust` / yFiles profit-based overlap elimination. |
| `GraphViz` | Tier-1 fluent diagram builder (`diagram`, `fromEdges`, `chain`, `tree`, `cycle`, `grid`, `cluster`, `withLayout`, `withRouting`, `withTheme`, `withTitle`, `withPorts`, `withClusters`, `withSwimlanes`, `withConstraints`, `withCollapsedClusters`, `withWarmStart`, `withPinned`, `withLegend`, `withSizePt`), interaction-ready **`compile`** -> `compiled_graph` (`hitTestGraph`, `regionQuery`), `toPanel` (for `VizFigure`), `toDraw`, `toImage`. |
| `GraphVizStat` | Tier-2 polymorphic typed `ggraph`/Gephi aesthetics (`visualizeBy`, `nodeColorBy`, `nodeSizeBy`, `nodeShapeBy`, `nodeLabelBy`, `edgeColorBy`, `edgeWidthBy`, `edgeDashBy`, `edgeGeom`, direct analytics bindings `colorByCommunity`, `sizeByCentrality`, `facetNodes`, `facetEdges` -> `VizFigure.t`). |
| `GraphViz3d` | 3D graph layouts (3D Fruchterman-Reingold, 3D Stress Majorization, 3D Multilevel, Spherical / Geodesic) lowered to `Draw3d.scene3d` (`BspExactVector` / `DepthSortPainter` / `rasterizeZBuffer`, `Billboard3d` labels, `Tagged3d` picking, `GraphViz3d.toPanel` for `VizFigure`). |
| `GraphAnim` | Pure animation & layout-morphing primitives: easing curves (`Linear`, `EaseInOutCubic`, `EaseOutBack`, `Spring`), `interpolate` between any two `GraphGeom.layout`s with arc-length-matched curve resampling, `interpolateDynamic` over `GraphDynamic.t` with smooth enter/exit fade & scale, `Oklab` style morphing, `layoutDiff` dirty boxes, and `sampleFrames : {fps : real, durationSec : real} -> (real -> GraphViz.diagram) -> Draw.scene vector` (or lazy frame generator). |

Key `GRAPH_VIZ` & `GRAPH_ANIM` interaction/animation contract sketch:

```sml
signature GRAPH_VIZ =
sig
  type ('n, 'e) diagram

  datatype hit_target =
      HitNode of Graph.node_id
    | HitEdge of Graph.edge_id
    | HitPort of {node : Graph.node_id, port : GraphPort.port_id}
    | HitCluster of GraphHierarchy.cluster_id
    | HitNodeLabel of Graph.node_id
    | HitEdgeLabel of Graph.edge_id
    | HitLegendItem of string

  type graph_view = {
    screenRectPt : Geom2d.box,
    worldBox : Geom2d.box,
    worldToScreen : Geom2d.point -> Geom2d.point,
    screenToWorld : Geom2d.point -> Geom2d.point
  }

  type compiled_graph = {
    scene : Draw.scene,
    layout : GraphGeom.layout,
    metrics : LayoutMetrics.t,
    view : graph_view,
    hits : (int * hit_target) vector,
    spatialIndex : Geom2dSpatial.rtree
  }

  val compile : FontBook.t -> ('n, 'e) diagram -> compiled_graph
  val hitTestGraph : compiled_graph * Geom2d.point * real -> hit_target list
  val regionQuery : compiled_graph * Geom2d.box -> hit_target list
  val toPanel : ('n, 'e) diagram -> VizFigure.panel
  val toDraw : FontBook.t -> ('n, 'e) diagram -> Draw.scene
  val toImage : FontBook.t * {dpi : real} -> ('n, 'e) diagram -> Image.t
end

signature GRAPH_ANIM =
sig
  datatype easing =
      EaseLinear
    | EaseInOutQuad
    | EaseInOutCubic
    | EaseOutCubic
    | EaseInOutSine
    | EaseCustom of real -> real

  type morph_options = {
    easing : easing,
    curveSamples : int,
    colorSpace : ColorPalette.interp_space,
    enterScale : real,
    exitScale : real
  }

  val defaultMorph : morph_options

  (* Smoothly morphs node boxes, ports, cluster boxes, labels, and arc-length-resampled edge curves at `t in [0, 1]`. *)
  val interpolateLayout : morph_options -> real -> GraphGeom.layout * GraphGeom.layout -> GraphGeom.layout

  (* Returns the tight dirty bounding box of elements changed between two layouts for `DrawRaster.clipRectPx`. *)
  val layoutDiff : GraphGeom.layout * GraphGeom.layout -> Geom2d.bbox

  (* Evaluates a normalized-time layout/scene trajectory at `frameCount` evenly spaced timestamps. *)
  val renderMorphFrames : FontBook.t * morph_options * {frames : int} ->
    GraphViz.compiled_graph * GraphViz.compiled_graph -> Draw.scene vector
end
```

---

## Security, Resource Limits & 16 MiB Bomb-Resistance Contract (`D11`)

Every boundary enforces explicit, caller-overridable resource caps proven inside
a 16 MiB fixed-heap VM (`--heap-size 16777216 --heap-limit 16777216`):

| Library | Limit Struct | Bomb Classes Defeated |
|---|---|---|
| **`lib/graph`** | `GraphLimits` | Pre-allocated huge-header adjacency arrays; degenerate zero-capacity/negative-cycle infinite flow loops; planarization crossing explosion (`maxCrossings`); VF2/`nauty` pathological regular-graph backtracking (`maxIsoStates`); `GraphExact` NP-hard B&B / `Simplex` / `Fd` step/node/pivot caps (`exactBudget`). |
| **`lib/dot`** | `DotLimits` | Deeply nested `subgraph { subgraph { ... } }` (`maxSubgraphDepth = 128`); giant chained edges `a -> b -> ...` (`maxChainLen`); HTML-like `<TABLE>` nesting bombs (`maxHtmlDepth = 64`, `maxTableCells = 50,000`) & entity expansion bombs; unbounded string concatenation. |
| **`lib/graphio`** | `GraphIoLimits` | GraphML/GEXF XML entity/depth bombs (via `XmlConfig` strict limits); Graph6/Sparse6 bogus vertex-count headers claiming $10^9$ vertices on 20-byte files; Matrix Market `.mtx` / DIMACS header pre-allocation bombs (`maxNodes`, `maxEdges`); GML deep recursive bracket nesting; ELK JSON cyclic/deep hierarchy bombs. |
| **`lib/graphviz`** | `GraphVizLimits` | Degenerate zero-distance / NaN force repulsion blowups (clamped softening $\epsilon$); Barnes-Hut coincident-point infinite quadtree subdivision (`maxQuadtreeDepth = 32`); Sugiyama extreme long-edge dummy-node explosion (`maxDummyNodes`); orthogonal channel grid explosion; extreme canvas/DPI rasterization (`DrawRaster` pixel limits). |

---

## Detailed Milestone Plan (`M1`–`M24`)

### Phase A — Layer 1 Foundations & `lib/graph`

#### M1: `lib/collections` `DigraphOrder` Refactor & `lib/math` `SparseLinAlg`
- **Deliverables:**
  - Rename `lib/collections/{graph_sig.sml,graph.sml}` -> `digraph_order_sig.sml` / `digraph_order.sml` (`DIGRAPH_ORDER` / `DigraphOrder`), update `lib/collections/library.build`, `tests/lib/collections/*`, and all 18 source files across 10 callers (`lib/fd`, `lib/xproc`, `lib/yaml`, `lib/sqlite`, `lib/logic`, `lib/relation`, `lib/language/haskell`, `lib/language/scheme`, `src/rhc`, `src/rprolog`).
  - Add `lib/math/{sparse_linalg_sig.sml,sparse_linalg.sml}`, export `SparseLinAlg` / `SPARSE_LIN_ALG` in `lib/math/library.build`, and add `tests/lib/math/sparse_linalg.sml`.
- **Acceptance:** `bin/rune-test run --level milestone --changed` passes across all 10 migrated callers; `SparseLinAlg` matches `scipy.sparse.linalg` (`cg`, `eigsh`, `splu`) within `1e-9` on symmetric Laplacians up to $n = 2000$ (`nnz = 20000`).

#### M2: `lib/graph` Core Data Model
- **Deliverables:** `lib/graph/{library.build,README.md,graph_error*,graph_limits*,graph_csr*,graph_sig.sml,graph.sml,graph_builder*,graph_embed*,graph_hierarchy*,graph_hyper*,graph_dynamic*}` and `tests/lib/graph/{core,csr,views,embed,hierarchy,hyper,dynamic}.sml`.
- **Acceptance:** Round-trip equivalence between `Graph`, `GraphBuilder`, and `GraphCsr` across directed/undirected/mixed multigraphs with self-loops; zero-copy `GraphView` matches materialized subgraphs; `GraphEmbed` enforces Euler/DCEL invariants; `GraphDynamic` snapshot/window queries verified by QuickCheck properties.

#### M3: `lib/graph` Traversal, Ordering & Structural Decomposition
- **Deliverables:** `lib/graph/{graph_traverse_sig.sml,graph_traverse.sml}` and `tests/lib/graph/{traverse,bc_spqr,dominators}.sml`.
- **Acceptance:** Iterative stack-safe BFS/DFS (no stack overflow on $10^5$-node paths), Tarjan/Kosaraju SCC, BC-tree and **SPQR-tree** triconnected skeletons verified on cyclic/planar/non-planar suites (including canonical Gutwenger-Mutzel test cases), Lengauer-Tarjan dominators verified against naive $O(V^2)$ definition, $O(1)$ LCA, Eulerian trails, and Feedback Arc Set leaving strictly acyclic remainders.

#### M4: `lib/graph` Shortest Paths, Trees, Flows, Cuts & Matching
- **Deliverables:** `lib/graph/{graph_path*,graph_flow*,graph_match*}` and `tests/lib/graph/{paths,trees,flows,matching}.sml`.
- **Acceptance:** Dijkstra/A*/0-1/Bellman-Ford/Johnson/FW/Yen agree on random weighted/negative-edge graphs; `iFub` matches exact APSP diameter; Kruskal/Prim/Boruvka produce equal MST weights; Chu-Liu/Edmonds arborescence verified against brute-force on small digraphs; Dinic/Push-Relabel/Edmonds-Karp agree on max-flow & min-cut certificates; Stoer-Wagner & Gomory-Hu satisfy cut-tree invariants; **SSP & Network Simplex** produce identical optimal min-cost flows with verified complementary-slackness potentials; Hopcroft-Karp/Hungarian/JV/**Edmonds' Blossom** (cardinality + max-weight) verified by dual/odd-set optimality certificates and against brute-force on small graphs.

#### M5: `lib/graph` Planarity, Embeddings & Structural Graph Theory
- **Deliverables:** `lib/graph/{graph_planar*,graph_struct*}` and `tests/lib/graph/{planarity,struct}.sml`.
- **Acceptance:** **Boyer-Myrvold $O(V)$ planarity** independently self-certifies EVERY answer: planar graphs yield a verified combinatorial `GraphEmbed` satisfying $V - E + F = 2$ and consistent face walks, while non-planar graphs yield an explicitly verified homeomorphic $K_5$ or $K_{3,3}$ Kuratowski subgraph! Planarization produces a valid planarized graph with crossing dummy nodes; series-parallel, chordal PEO, DSATUR/Vizing colorings, and Bron-Kerbosch maximal cliques verified by property tests.

#### M6: `lib/graph` Large-Scale Network Science & Analytics
- **Deliverables:** `lib/graph/{graph_centrality*,graph_community*}` and `tests/lib/graph/{centrality,community,coarsen}.sml`.
- **Acceptance:** PageRank/HITS/eigenvector/Katz converge to $< 10^{-10}$ residual; exact Brandes matches naive all-shortest-paths betweenness; **Kadabra/RK adaptive sampled betweenness** stays within theoretical $(\epsilon, \delta)$ error bounds while achieving $10\times+$ speedup on $10^4$-node graphs; **Louvain & Leiden** produce strictly connected communities (Leiden invariant!) with modularity $Q$ matching/exceeding reference baselines on Karate Club & SBM/LFR benchmarks; Chiba-Nishizeki triangles, $k$-core/$k$-truss, spectral Fiedler clustering, link prediction, and multilevel coarsening verified.

#### M7: `lib/graph` Isomorphism, `nauty`, Exact Solvers & Generators
- **Deliverables:** `lib/graph/{graph_iso*,graph_exact*,graph_gen*}` and `tests/lib/graph/{iso_nauty,exact,generators,props}.sml`.
- **Acceptance:** **VF2/VF2++** matches brute-force on random/isomorphic/subgraph instances; **McKay `nauty`/Traces canonical labeling** produces byte-identical canonical forms across arbitrary random vertex permutations and exact automorphism group orders on classic graphs ($|Aut(K_n)| = n!$, $|Aut(C_n)| = 2n$, $|Aut(\text{Petersen})| = 120$, $|Aut(Q_3)| = 48$, strongly regular graphs); `GraphExact` finds provably optimal max-clique, chromatic number, TSP tour, and min-FAS under explicit budgets (cleanly raising `BudgetExceeded` when capped); all `GraphGen` generators deterministic under `Random.t` seeds.

---

### Phase B — Computational 2D Geometry, Drawing Extensions, `lib/viz` & Format Libraries

#### M8: `lib/geom2d` Computational Geometry Extensions
- **Deliverables:** `lib/geom2d/{geom2d_spatial*,geom2d_mesh*}`, `lib/geom2d/library.build`, and `tests/lib/geom2d/{spatial,mesh}.sml`.
- **Acceptance:** Quadtree Barnes-Hut approximates direct $O(n^2)$ forces within expected $\theta$ tolerance; R-tree `queryBox`/`nearestK` matches linear scan 100%; Delaunay satisfies exact empty-circumcircle property (including cocircular grids via robust `incircle`) and matches `scipy.spatial.Delaunay`; Voronoi dual edges perpendicular to Delaunay; funnel shortest path lies strictly inside triangulated corridors; VPSC satisfies all separation constraints and KKT optimality conditions.

#### M9: `lib/draw` Diagramming Extensions
- **Deliverables:** `lib/draw/{draw_arrow*,draw_text_path*,draw_table*}`, halo/drop-shadow support in `lib/draw/{draw_sig.sml,draw.sml,draw_raster.sml}`, `lib/svg/draw/svg_draw.sml`, `lib/pdf/draw/pdf_draw.sml`, and `tests/lib/draw/{arrow,text_path,table,shadow}.sml`.
- **Acceptance:** Every Graphviz/TikZ/yFiles/UML arrowhead renders cleanly with accurate shaft trimming; `DrawTextPath` places shaped glyphs upright along straight/arc/cubic segments without character overlap; `DrawTable` lays out colspan/rowspan HTML-like & `record` boxes with inline LaTeX math and exact cell port boxes; `DropShadow` rasterizes smoothly in `DrawRaster` and exports cleanly in `SvgDraw` (`<feDropShadow>`) and `PdfDraw`.

#### M10: `lib/viz` Shared Visualization Layer & `lib/plot` Unification
- **Deliverables:** `lib/viz/{library.build,README.md,viz_scale*,viz_theme*,viz_legend*,viz_figure*}`; refactor `lib/plot/*`, `examples/plot/*`, `tests/lib/plot/*` onto `lib/viz`; `tests/lib/viz/{scale,theme,legend,figure}.sml`.
- **Acceptance:** All existing `lib/plot` tests, `plotconf`, `examples/plot/*`, and `docs/lib/plot/fig/` figures compile and pass with zero visual regressions; `VizFigure` cleanly composes mixed `Plot` + custom `Draw.scene` panels with shared `VizTheme` and `VizLegend`.

#### M11: `lib/dot` Pure DOT Format Library & `lib/logic` Refactor
- **Deliverables:** `lib/dot/{library.build,README.md,dot_error*,dot_limits*,dot_ast*,dot_lex*,dot_html*,dot_parse*,dot_attr*,dot_xdot*,dot_print*,dot_doc*,dot_graph*}`, `tests/lib/dot/{parse,html,attr,xdot,doc_cst,graph,security,props}.sml`, and refactored `lib/logic/{proof_export.sml,library.build}`.
- **Acceptance:** Zero graphics dependencies in `lib/dot`; parses 100% of Graphviz DOT gallery corpora including nested clusters, HTML `<TABLE>` labels, ports/compasses, C/C++/`#` comments, and `xdot` outputs; `DotDoc` surgical edits preserve untouched comments/formatting byte-for-byte; `lib/logic` test suite passes unchanged using `lib/dot`.

#### M12: `lib/graphio` Non-DOT Format Library
- **Deliverables:** `lib/graphio/{library.build,README.md,graphio_error*,graphio_limits*,graphml*,gexf*,gml*,elk_io*,graph6*,graph_stream_io*}` and `tests/lib/graphio/{graphml,gexf,gml,elk,graph6,stream,security,props}.sml`.
- **Acceptance:** Zero graphics dependencies in `lib/graphio`; full round-trip fidelity for GraphML (nested graphs, ports, typed keys, yFiles `<data>` preservation), GEXF 1.3 (static + dynamic `<spells>` + `viz:*` preservation), GML, ELK JSON & ELKT, McKay Graph6/Sparse6/Digraph6, Matrix Market `.mtx`, DIMACS, Pajek `.net`, and streaming CSV/EdgeList; all pre-allocation and nesting bombs cleanly rejected.

---

### Phase C — `lib/graphviz` Layout Engines, Routing, Visual API & Format Bridges

#### M13: `lib/graphviz` Core Model, Shapes, Ports, Themes & Metrics
- **Deliverables:** `lib/graphviz/{library.build,README.md,graphviz_limits*,graph_geom*,graph_port*,graph_shape*,graph_theme*,layout_metrics*}` and `tests/lib/graphviz/{geom,shapes,ports,metrics}.sml`.
- **Acceptance:** Complete shape catalog (Graphviz polygon/record/Mrecord/UML/bio/custom) with exact boundary ray-clipping via `Geom2dMesh`; port side/offset/compass resolution; `LayoutMetrics` accurately counts crossings, overlaps, bends, stress, and angular resolution on analytical test fixtures.

#### M14: Hierarchical & Layered Layout Engine (`GraphLayered`)
- **Deliverables:** `lib/graphviz/{graph_layered_sig.sml,graph_layered.sml}` (with internal submodules for rank, crossing, coordinates, compound/ports) and `tests/lib/graphviz/{layered,layered_elk_ports,layered_compound_swimlanes}.sml`.
- **Acceptance:** Zero upward edges on DAGs; Network Simplex produces optimal total edge-length ranks matching `dot`; explicit `same`/`min`/`max`/`source`/`sink` rank constraints respected; Brandes-Köpf balanced coordinate alignment; ELK port sides/order/border constraints, nested compound containers with cross-hierarchy edges, hyperedges, and yFiles swimlanes produce overlap-free, legible hierarchical drawings; pluggable TikZ/OGDF stage hooks verified.

#### M15: Orthogonal, Planar & Schematic Layout Engine (`GraphOrtho`)
- **Deliverables:** `lib/graphviz/{graph_ortho_sig.sml,graph_ortho.sml}` and `tests/lib/graphviz/{ortho_planar,ortho_kandinsky,planar_straight,metro}.sml`.
- **Acceptance:** Planar graphs drawn with **0 crossings** under Schnyder/FPP/Tutte straight-line, Tamassia-Tollis visibility, and Tamassia/Kandinsky orthogonal layouts; non-planar graphs planarized via `GraphPlanar.planarize` with Network Simplex minimum-bend orthogonalization and compaction; every orthogonal edge segment strictly horizontal or vertical with zero node-segment collisions; series-parallel and octilinear metro layouts verified.

#### M16: Force-Directed, Stress & Multilevel Layout Engine (`GraphForce`)
- **Deliverables:** `lib/graphviz/{graph_force_sig.sml,graph_force.sml}` and `tests/lib/graphviz/{stress_mds,force_multilevel,force_atlas2,cola_constraints}.sml`.
- **Acceptance:** Stress Majorization monotonically decreases stress energy across iterations; PivotMDS scales cleanly to $10^4$ nodes; IPSep-CoLa satisfies exact separation & alignment constraints via VPSC; Yifan Hu/`sfdp`, FMMM, and Gephi ForceAtlas2 converge deterministically under fixed seeds using Barnes-Hut quadtrees + `GraphCommunity.coarsen`; cluster-aware organic respects compound group boundaries; steppable `init`/`step`/`snapshot` API produces bit-identical output to monolithic `solve`.

#### M17: Trees, Radial, Circular, Space-Filling & `ggraph` Relational Layouts
- **Deliverables:** `lib/graphviz/{graph_tree*,graph_circular*,graph_hierarchy_layout*,graph_relational*}` and `tests/lib/graphviz/{trees,circular,space_filling,relational}.sml`.
- **Acceptance:** Buchheim/Reingold-Tilford tidy trees run in $O(n)$ with zero node overlaps on variable-sized nodes; radial/`twopi`, dendrogram, phylogenetic, balloon, and cactus layouts overlap-free; `circo` lays out BC-tree biconnected rings cleanly; squarified treemap (`patchwork`), sunburst, icicle, circle packing, `osage`, and `elk.disco` component packing preserve area proportionality and zero container overlaps; `ggraph` arc, chord, hive, seriated matrix, and focus/centrality rings verified.

#### M18: Edge Routing, Bundling, Overlap Removal & Label Placement
- **Deliverables:** `lib/graphviz/{graph_route*,graph_overlap*,graph_label*}` and `tests/lib/graphviz/{routing_splines,routing_ortho_bus,bundling,overlap_labels}.sml`.
- **Acceptance:** Funnel B-splines & visibility polylines avoid every node obstacle strictly; yFiles/ELK orthogonal channel/bus router & octilinear router respect port stubs and minimize bends/crossings; parallel multi-edges fan cleanly without overlap; self-loops attach cleanly at requested angles/ports; Holten & FDEB bundling produce smooth converged bundles; VPSC/PRISM/Noverlap eliminate 100% of node overlaps; `GraphLabel` places node/port/edge/curved labels with minimal/zero overlap.

#### M19: Public `lib/graphviz` API, `GraphVizStat`, `GraphViz3d` & `GraphAnim`
- **Deliverables:** `lib/graphviz/{graphviz_sig.sml,graphviz.sml,graphviz_stat*,graphviz_3d*,graph_anim*}` and `tests/lib/graphviz/{api,stat_ggraph,graph3d,anim_interp,picking_incremental,security,props}.sml`.
- **Acceptance:** Fluent Tier-1 API + TikZ topology builders + Tier-2 `GraphVizStat` (`facetNodes`/`facetEdges` via `VizFigure`); `GraphViz.compile` `hitTestGraph` & R-tree `regionQuery` accurate to `< 1e-9`; compound cluster collapse/expand, pinned nodes, and warm-start verified; `GraphViz3d` renders cleanly via `Draw3d` BSP vector & Z-buffer; `GraphAnim.interpolateLayout` produces continuous $C^0$/smooth morphs across heterogeneous layouts (e.g., Layered -> Circular -> ForceAtlas2) with exact boundary identities at $t = 0$ and $t = 1$ and accurate `layoutDiff` dirty boxes.

#### M20: Visual Format Bridges (`lib/dot/viz` & `lib/graphio/viz`)
- **Deliverables:** `lib/dot/viz/{library.build,README.md,dot_viz*}`, `lib/graphio/viz/{library.build,README.md,graphio_viz*}`, and `tests/lib/{dot/viz,graphio/viz}/*.sml`.
- **Acceptance:** `DotViz` renders real Graphviz `.dot` files (clusters, HTML `<TABLE>` labels, `record`/`Mrecord`, ports, arrowheads, styles, `xdot`) into crisp `Draw.scene` / SVG / PDF / PNG; `GraphIoViz` round-trips yFiles GraphML, GEXF `viz:*` & dynamic animations, GML `graphics`, and ELK JSON layout geometry, and emits clean TikZ `.tex` compiling cleanly under `/usr/bin/lualatex`.

---

### Phase D — Oracles, Benchmarks, Bomb Proofs, Examples & Documentation

#### M21: External Conformance Runners (`graphconf` & `graphvizconf`)
- **Deliverables:** `tests/runner/{graphconf,graphvizconf}.sml`, golden KAT fixtures under `tests/lib/{graph,dot,graphio,graphviz}/fixtures/`, and wiring in `tests/runner/external-main.sml` & `Makefile`.
- **Acceptance:** `bin/rune-external graphconf` & `bin/rune-external graphvizconf` pass 100% (0 failures, 0 required skips):
  - **Python `NumPy` + `SciPy` (`scipy.sparse.csgraph`, `scipy.sparse.linalg`, `scipy.spatial`):** differential verification of `SparseLinAlg`, `Geom2dMesh` Delaunay/Voronoi/ConvexHull, Dijkstra/Bellman-Ford/FW/MST/max-flow/bipartite-matching/SCC/RCM/Laplacian.
  - **Live Graphviz 2.43.0 (`dot`, `neato`, `fdp`, `sfdp`, `twopi`, `circo`, `osage`, `patchwork`):** DOT parsing/canonicalization parity, `xdot` rendering cross-checks, and quantitative `LayoutMetrics` comparison across canonical DAGs, clusters, trees, and networks.
  - **Live `LuaLaTeX` + PGF/TikZ:** compiles exported `.tex` diagrams to valid PDF with 0 TeX errors.
  - **Optional auto-detected hooks:** `--networkx`, `--igraph`, `--networkit`, `--nauty-bin`, `--elk-cli`, `--ogdf-bin` run automatically when installed.

#### M22: Huge-Network Scale Benchmarks & 16 MiB Fixed-Heap Bomb Proofs
- **Deliverables:** `tests/lib/graph/bench.sml`, `tests/lib/graphviz/bench.sml`, `tests/runner/{graph,dot,graphio,graphviz}-bomb-bound.sml`, and registration in `tests/runner/tools.sml`.
- **Acceptance:**
  - Scale benchmarks (`bin/rune -O2` + `bin/runevm --count`):
    - `lib/graph`: CSR build, BFS, SCC, $k$-core, PageRank, Louvain/Leiden, and Kadabra sampled betweenness on $10^5$–$10^6$ edges (RMAT/BA/ER) complete cleanly with linear memory scaling.
    - `lib/graphviz`: PivotMDS / Yifan Hu / ForceAtlas2 / Barnes-Hut on $10^3$–$10^4$ nodes, Sugiyama/ELK layered on 200+ nodes with ports & clusters, and OGDF planarization/orthogonal on Rome-graph fixtures ($10$–$100$ nodes).
  - All 4 `@bomb-bound` harnesses (`graph`, `dot`, `graphio`, `graphviz`) pass cleanly under `--heap-size 16777216 --heap-limit 16777216`.

#### M23: Standalone `RuneOnly` Example Projects
- **Deliverables:** Registered in `tests/runner/exampleprojects.sml` (`gate = RuneOnly`):
  1. `examples/graph/network_analytics.build` — Build/stream a realistic network, compute Leiden communities, PageRank, Kadabra betweenness, $k$-core, shortest paths, and `nauty` automorphism group.
  2. `examples/graph/flows_planarity_and_exact.build` — Network Simplex min-cost flow, Edmonds' Blossom max-weight matching, Boyer-Myrvold planarity/Kuratowski witness, and exact TSP/coloring via `GraphExact`.
  3. `examples/dot/parse_edit_and_render.build` — Lossless CST edit of a `.dot` file with HTML `<TABLE>` labels, layout via `DotViz`, export to SVG, PDF 2.0, PNG, and positioned `xdot`.
  4. `examples/graphio/formats_and_tikz_interop.build` — Convert across GraphML (yFiles), GEXF 1.3, GML, ELK JSON, Graph6, Matrix Market, and TikZ `.tex`.
  5. `examples/graphviz/layout_gallery.build` — Publication showcase of Layered/ELK-ports/swimlanes, OGDF orthogonal/planar, ForceAtlas2/Stress, Tidy/Radial/Treemap/CirclePack, `ggraph` Arc/Chord/Hive/Matrix, and 3D graph projection.
  6. `examples/graphviz/analytics_dashboard_and_morph.build` — Side-by-side `VizFigure` dashboard pairing a `GraphVizStat` Leiden-colored network with `Plot` degree-distribution & centrality histograms, PLUS a smooth **APNG layout-morphing animation** (`Layered -> Circular -> ForceAtlas2`) generated via `GraphAnim` -> `DrawRaster` -> `Png.encodeApng`!
- **Acceptance:** All 6 examples compile with 0 warnings on `bin/rune`, run deterministically offline on `bin/runevm`, and pass `example-project-inventory` without touching non-Rune SML hosts.

#### M24: `runedoc` `Figure:` Documentation Galleries, Repo Wiring & Final Sign-Off
- **Deliverables:**
  - Rich, curated `Figure:` doc comments across `lib/viz` (`VIZ_SCALE`, `VIZ_THEME`, `VIZ_LEGEND`, `VIZ_FIGURE`) and `lib/graphviz` (`GRAPH_SHAPE`, `GRAPH_THEME`, `GRAPH_LAYERED`, `GRAPH_ORTHO`, `GRAPH_FORCE`, `GRAPH_TREE`, `GRAPH_CIRCULAR`, `GRAPH_HIERARCHY_LAYOUT`, `GRAPH_RELATIONAL`, `GRAPH_ROUTE`, `GRAPH_OVERLAP`, `GRAPH_LABEL`, `GRAPH_VIZ`, `GRAPH_VIZ_STAT`, `GRAPH_VIZ_3D`, `GRAPH_ANIM`) — targeting **40+ deterministic SVG figures** matching `docs/lib/plot/fig/`'s publication standard!
  - Wire `ARTIFACT_LIBS := viz plot graphviz`, `REPL_LIBS`, `DOCS_DEDICATED_LIBS` (`dot/viz`, `graphio/viz`), `--library-docs`, `--library-page`, and `EXTERNAL_SRCS` in [Makefile](../../../Makefile); update [components.tsv](../../../tests/runner/components.tsv), [tools.sml](../../../tests/runner/tools.sml), [docchecks.sml](../../../tests/runner/docchecks.sml) (`figuresTree` adding `component:viz` & `component:graphviz`), [quick.txt](../../../tests/lib/quick.txt), and `AGENTS.md` (`RuneOnly` list).
  - Run `make docs && make check-docs`, `bin/rune-test run --tier docs-consistency` (including byte-for-byte `docs-figures`), `bin/rune-test run --tier test-lib`, `bin/rune-test run 'scenarios/install/rbc'`, `bin/rune-external graphconf`, `bin/rune-external graphvizconf`, and a 7-bit ASCII source audit across every new/modified `.sml`/`.build` file (wrapping heavy runs in the workstation's `systemd-run --user` memory scope with bounded `-j 6` / `-j 4`).
  - Record final measurements and verification results in a `## Outcome` section at the bottom of this roadmap.

---

## References

### Format Specifications & Standards
- **Graphviz DOT Grammar, Attributes, HTML-Like Labels & `xdot`:** https://graphviz.org/doc/info/lang.html , https://graphviz.org/docs/outputs/canon/#xdot
- **GraphML 1.0 / 1.1 & yFiles GraphML Extensions:** http://graphml.graphdrawing.org/specification.html
- **GEXF 1.3 File Format Specification (Gephi):** https://gexf.net/schema.html
- **GML (Graph Modeling Language, Himsolt 1997):** https://github.com/GunterMueller/UNI_PASSAU_FMI_Graph_Drawing
- **Eclipse Layout Kernel (ELK) JSON & ELKT:** https://eclipse.dev/elk/documentation/tooldevelopers/graphdatastructure/jsonformat.html
- **Graph6 / Sparse6 / Digraph6 Format (B. D. McKay):** https://users.cecs.anu.edu.au/~bdm/data/formats.txt
- **Matrix Market Exchange Format (NIST):** https://math.nist.gov/MatrixMarket/formats.html

### Foundational Graph Theory & Network Science Literature
- **R. E. Tarjan (1972)**, *Depth-First Search and Linear Graph Algorithms*, SIAM J. Comput. 1(2), 146–160.
- **T. Lengauer & R. E. Tarjan (1979)**, *A Fast Algorithm for Finding Dominators in a Flowgraph*, ACM TOPLAS 1(1), 121–141.
- **C. Gutwenger & P. Mutzel (2001)**, *A Linear Time Implementation of SPQR-Trees*, GD 2000, LNCS 1984, 77–90.
- **J. M. Boyer & W. J. Myrvold (2004)**, *On the Cutting Edge: Simplified $O(n)$ Planarity by Edge Addition*, JGAA 8(3), 241–273.
- **J. Edmonds (1965)**, *Paths, Trees, and Flowers* & *Maximum Matching and a Polyhedron with 0,1-Vertices*, J. Res. NBS 69B.
- **E. A. Dinic (1970)**; **A. V. Goldberg & R. E. Tarjan (1988)**, *A New Approach to the Maximum-Flow Problem*, JACM 35(4), 921–940.
- **M. Stoer & F. Wagner (1997)**, *A Simple Min-Cut Algorithm*, JACM 44(4), 585–591; **R. E. Gomory & T. C. Hu (1961)**, *Multi-Terminal Network Flows*, J. SIAM 9(4).
- **R. K. Ahuja, T. L. Magnanti & J. B. Orlin (1993)**, *Network Flows: Theory, Algorithms, and Applications* (Network Simplex & SSP).
- **U. Brandes (2001)**, *A Faster Algorithm for Betweenness Centrality*, J. Math. Sociol. 25(2), 163–177.
- **M. Riondato & E. M. Kornaropoulos (2016)** & **M. Borassi & E. Natale (2019)**, *KADABRA is an ADaptive Algorithm for Betweenness via Random Approximation*, ACM JEA 24(1).
- **V. D. Blondel et al. (2008)**, *Fast Unfolding of Communities in Large Networks* (Louvain); **V. A. Traag, L. Waltman & N. J. van Eck (2019)**, *From Louvain to Leiden: Guaranteeing Well-Connected Communities*, Sci. Rep. 9, 5233.
- **N. Chiba & T. Nishizeki (1985)**, *Arboricity and Subgraph Listing Algorithms*, SIAM J. Comput. 14(1); **V. Batagelj & M. Zaversnik (2003)**, *An $O(m)$ Algorithm for Cores Decomposition of Networks*.
- **L. P. Cordella et al. (2004)** (VF2); **A. Jüttner & P. Madarasi (2018)**, *VF2++ — An Improved Subgraph Isomorphism Algorithm*, Discrete Appl. Math. 242.
- **B. D. McKay & A. Piperno (2014)**, *Practical Graph Isomorphism, II* (`nauty` & `Traces`), J. Symbolic Comput. 60, 94–112.

### Foundational Graph Drawing & Visualization Literature
- **K. Sugiyama, S. Tagawa & M. Toda (1981)**, *Methods for Visual Understanding of Hierarchical System Structures*, IEEE TSMC 11(2), 109–125.
- **E. R. Gansner, E. Koutsofios, S. C. North & K.-P. Vo (1993)**, *A Technique for Drawing Directed Graphs* (`dot`), IEEE TSE 19(3), 214–230.
- **U. Brandes & B. Köpf (2002)**, *Fast and Simple Horizontal Coordinate Assignment*, GD 2001, LNCS 2265, 31–44.
- **C. D. Schulze, M. Spönemann & R. von Hanxleden (2014)**, *Drawing Layered Graphs with Port Constraints* (`elk.layered`), JVLC 25(2), 89–106.
- **R. Tamassia (1987)**, *On Embedding a Graph in the Grid with the Minimum Number of Bends*, SIAM J. Comput. 16(3), 421–444; **U. Fößmeier & M. Kaufmann (1996)** (Kandinsky).
- **W. Schnyder (1990)**, *Embedding Planar Graphs on the Grid*; **H. de Fraysseix, J. Pach & R. Pollack (1990)**; **W. T. Tutte (1963)**, *How to Draw a Graph*.
- **T. Kamada & S. Kawai (1989)**; **E. R. Gansner, Y. Koren & S. North (2005)**, *Graph Drawing by Stress Majorization*, GD 2004, LNCS 3383, 239–250.
- **U. Brandes & C. Pich (2007)**, *Eigensolver Methods for Progressive Multidimensional Scaling of Large Data* (`PivotMDS`), GD 2006, LNCS 4372, 42–53.
- **T. Dwyer, Y. Koren & K. Marriott (2006)**, *IPSep-CoLa: An Incremental Procedure for Separation Constraint Layout of Graphs* & *Fast Node Overlap Removal* (VPSC), IEEE TVCG 12(5).
- **T. M. J. Fruchterman & E. M. Reingold (1991)**; **Y. Hu (2005)**, *Efficient, High-Quality Force-Directed Graph Drawing* (`sfdp`), Mathematica J. 10(1), 37–71.
- **S. Hachul & M. Jünger (2004)**, *Drawing Large Graphs with a Potential-Field-Based Multilevel Algorithm* (`FMMM`), GD 2004, LNCS 3383, 285–295.
- **M. Jacomy, T. Venturini, S. Heymann & M. Bastian (2014)**, *ForceAtlas2, a Continuous Graph Layout Algorithm for Handy Network Visualization Designed for the Gephi Software*, PLoS ONE 9(6).
- **E. R. Gansner & Y. Hu (2010)**, *Efficient, Proximity-Preserving Node Overlap Removal* (`PRISM`), JGAA 14(1), 53–74.
- **C. Buchheim, M. Jünger & S. Leipert (2002)**, *Improving Walker's Algorithm to Run in Linear Time*, GD 2002, LNCS 2528, 344–353.
- **M. Bruls, K. Huizing & J. J. van Wijk (2000)**, *Squarified Treemaps*; **W. Wang et al. (2006)**, *Visualization of Large Hierarchical Data by Circle Packing*, CHI 2006.
- **D. Holten (2006)**, *Hierarchical Edge Bundles*, IEEE TVCG 12(5); **D. Holten & J. J. van Wijk (2009)**, *Force-Directed Edge Bundling for Graph Visualization*, EuroVis 2009.
- **T. Tantau (2013)**, *Graph Drawing in TikZ*, JGAA 17(4), 495–513.
- **T. L. Pedersen**, *`ggraph`: An Implementation of Grammar of Graphics for Graphs and Networks*.
- **J. R. Shewchuk (1997)**, *Adaptive Precision Floating-Point Arithmetic and Fast Robust Geometric Predicates*, Discrete Comput. Geom. 18(3), 305–363.

### Related Rune Documents
- [plot.md](plot.md) (3D geometry, numerical math, OpenType font/LaTeX rendering, `lib/draw`, `lib/plot`, `lib/svg/draw`, `lib/pdf/draw`)
- [svg.md](svg.md) (`lib/color`, `lib/geom2d`, `lib/svg`)
- [image.md](image.md) (`lib/image`, `lib/png` incl. APNG)
- [logic.md](logic.md) (`lib/logic` `ProofExport` refactored onto `lib/dot`)
- [mathml.md](mathml.md) (sub-library `/draw` split pattern)
- [lib-refactor3.md](lib-refactor3.md) (repository hygiene, Tier-A vs `RuneOnly` policy, permanent guards)
- [architecture.md](../../architecture.md), [build.md](../../build.md), [doc-comments.md](../../doc-comments.md), [testing.md](../../testing.md)

## Outcome

All 24 implementation milestones (`M1`–`M24`) landed on `2026-12-20`, delivering
seven strictly acyclic, `RuneOnly` pure-SML '97 libraries (`lib/graph`,
`lib/viz`, `lib/graphviz`, `lib/dot`, `lib/dot/viz`, `lib/graphio`,
`lib/graphio/viz`), six cross-library refactors (`lib/collections`, `lib/math`,
`lib/geom2d`, `lib/draw`, `lib/plot`, `lib/logic`), live external conformance
runners, 16 MiB fixed-heap bomb proofs, `-O2 --count` scale benchmarks, six
standalone `RuneOnly` example projects, 50 new deterministic `runedoc` `Figure:`
SVG galleries (`117` total across `ARTIFACT_LIBS := viz plot graphviz`), and full
repository wiring — with zero `_prim`/`_overload`/`allowAddress` declarations,
zero external format library dependencies in `lib/{graph,viz,plot,graphviz}`, zero
standalone `bin/rdot` CLI binary, and `/home/ruud/.gemini/antigravity/worktrees/notes/graphviz_roadmap_plan`
left untouched.

### Delivered Artifacts

| Component | Path | Public Signatures / Structures | Notes & Coverage |
|---|---|---|---|
| `lib/collections` `DigraphOrder` Refactor (`M1`) | `lib/collections/` | `DIGRAPH_ORDER` / `DigraphOrder` | Renamed `Graph` -> `DigraphOrder` across all 18 source files / 10 callers (`lib/fd`, `lib/xproc`, `lib/yaml`, `lib/sqlite`, `lib/logic`, `lib/relation`, `lib/language/haskell`, `lib/language/scheme`, `src/rhc`, `src/rprolog`), tests, `README.md`, and regenerated `*.plan` files; `lib/fd` remains 6-host Tier-A portable. |
| `lib/math` Sparse Linear Algebra (`M1`) | `lib/math/` | `SPARSE_LIN_ALG` / `SparseLinAlg` | CSR sparse matrices, SpMV, transpose, RCM ordering, Jacobi/SSOR/IC0 PCG, sparse $LDL^T$/Cholesky, Lanczos symmetric eigensolver, power iteration. |
| `lib/geom2d` Computational Geometry (`M8`) | `lib/geom2d/` | `GEOM2D_SPATIAL` / `Geom2dSpatial`, `GEOM2D_MESH` / `Geom2dMesh` | Barnes-Hut quadtree, STR 2D R-tree, 31-bit-safe spatial hash; adaptive-exact `orient2d`/`incircle`, convex hull, Delaunay & Voronoi dual, polygon clip/offset, ray-shape clipping, visibility graphs, funnel shortest paths, active-set VPSC. |
| `lib/draw` Diagramming Extensions (`M9`) | `lib/draw/`, `lib/svg/draw/`, `lib/pdf/draw/` | `DRAW_ARROW` / `DrawArrow`, `DRAW_TEXT_PATH` / `DrawTextPath`, `DRAW_TABLE` / `DrawTable`, `Draw.DropShadow`, `Draw.labelHalo` | Complete Graphviz/TikZ/yFiles/UML arrowheads with shaft pullback, curved text along `Geom2d.segment list`, HTML `<TABLE>`/`record` boxes with inline LaTeX math and ports, separable Gaussian blur `DropShadow` in `DrawRaster` + `SvgDraw` (`<feDropShadow>`) + `PdfDraw`. |
| `lib/viz` & `lib/plot` Unification (`M10`) | `lib/viz/`, `lib/plot/` | `VIZ_SCALE` / `VizScale`, `VIZ_THEME` / `VizTheme`, `VIZ_LEGEND` / `VizLegend`, `VIZ_FIGURE` / `VizFigure` | Extracted shared scales/themes/legends/heterogeneous multi-panel composition; unified `Plot` and `PlotTheme.t` onto `lib/viz` (`8` new SVG figures in `docs/lib/viz/artifacts.tsv`, `67` refreshed SVG figures in `docs/lib/plot/artifacts.tsv`). |
| `lib/graph` Pure-Native Graph Engine (`M2`–`M7`) | `lib/graph/` | `GraphError`, `GraphLimits`, `GraphCsr`, `Graph`, `GraphBuilder`, `GraphEmbed`, `GraphHierarchy`, `GraphHyper`, `GraphDynamic`, `GraphTraverse`, `GraphPath`, `GraphFlow`, `GraphMatch`, `GraphPlanar`, `GraphStruct`, `GraphCentrality`, `GraphCommunity`, `GraphIso`, `GraphExact`, `GraphGen` (20 sigs / 20 structs) | Dual CSR/CSC + `GraphView` + polymorphic `('n, 'e) Graph.t`; BC/SPQR/dominators/LCA; Dijkstra/A*/Johnson/Yen/`iFub`/MST/arborescence/Steiner; Dinic/Push-Relabel/Stoer-Wagner/Gomory-Hu/Network Simplex; Hopcroft-Karp/Hungarian/Blossom; Boyer-Myrvold planarity; PageRank/HITS/Brandes/Kadabra/Louvain/Leiden/k-core/coarsen; VF2/VF2++ & `nauty` canonical labeling + demand-loaded `GraphExact` (`FloatSimplex` / `FdSolver`); classic & huge-network generators. |
| `lib/dot` & `lib/logic` Refactor (`M11`) | `lib/dot/`, `lib/logic/` | `DotError`, `DotLimits`, `DotAst`, `DotLex`, `DotHtml`, `DotParse`, `DotAttr`, `DotXdot`, `DotPrint`, `DotDoc`, `DotGraph` (11 sigs / 11 structs) | Zero-graphics DOT/HTML-label/X11-Brewer/`xdot`/lossless-CST library; refactored `ProofExport`'s 4 DOT emitters in `lib/logic/proof_export.sml` onto `lib/dot`. |
| `lib/graphio` Non-DOT Formats (`M12`) | `lib/graphio/` | `GraphIoError`, `GraphIoLimits`, `GraphMl`, `Gexf`, `Gml`, `ElkIo`, `Graph6`, `GraphStreamIo` (8 sigs / 8 structs) | Zero-graphics codecs with native preserved-extension ASTs for GraphML, GEXF 1.3 (static + dynamic spells), GML, ELK JSON & ELKT, Graph6/Sparse6/Digraph6, Matrix Market `.mtx`, DIMACS, Pajek `.net`, and streaming CSV/EdgeList. |
| `lib/graphviz` Visualization Engine (`M13`–`M19`) | `lib/graphviz/` | `GraphVizLimits`, `GraphShape`, `GraphPort`, `GraphGeom`, `GraphTheme`, `LayoutMetrics`, `GraphLayered`, `GraphOrtho`, `GraphForce`, `GraphTree`, `GraphCircular`, `GraphHierarchyLayout`, `GraphRelational`, `GraphRoute`, `GraphOverlap`, `GraphLabel`, `GraphAnim`, `GraphViz`, `GraphVizStat`, `GraphViz3d` (20 sigs / 20 structs) | All 6 2D layout & routing families + 3D `Draw3d` layouts, 3-tier API (`GraphViz`, `GraphVizStat`, `GraphGeom`), `compile`/`hitTestGraph`/R-tree `regionQuery`, steppable solvers, cluster collapse, warm-start, `GraphAnim` morphing & `layoutDiff`, plus `42` SVG `Figure:` galleries (`docs/lib/graphviz/artifacts.tsv`). |
| Visual Format Bridges (`M20`) | `lib/dot/viz/`, `lib/graphio/viz/` | `DOT_VIZ` / `DotViz`, `GRAPH_IO_VIZ` / `GraphIoViz` | DOT/HTML/record/`xdot` <-> `GraphViz` & `Draw.scene`; yFiles GraphML, GEXF `viz:*` & dynamic playback, GML `graphics`, ELK JSON geometry, and TikZ/PGF `.tex` export. |
| External Oracles, Benchmarks & Examples (`M21`–`M24`) | `tests/runner/`, `examples/{graph,dot,graphio,graphviz}/` | `GraphConf`, `GraphVizConf`, 4 `@bomb-bound` harnesses, 6 `RuneOnly` examples | `graphconf` (`NumPy`/`SciPy`), `graphvizconf` (Graphviz 2.43.0, `LuaLaTeX` + TikZ), 16 MiB fixed-heap bomb proofs, `-O2 --count` benchmarks, 6 `ExampleProjects` entries (incl. APNG layout morph via `GraphAnim` + `Png.encodeAnimation`), and full `Makefile`/`components.tsv`/`tools.sml`/`docchecks.sml`/`quick.txt`/`AGENTS.md` wiring. |

### Verification Gates

| Gate | Command | Result |
|---|---|---|
| Full Build | `make -j 6` | **PASS** (exit `0`) |
| Full Library Suite (`RuneOnly` + migrated callers) | `bin/rune-test run -j 6 --tier test-lib` | **PASS 1185 / 1185** (`1900.6 s` wall, `11520.9 s` CPU) |
| Runner Structure, Levels & Hygiene | `bin/rune-test run -j 4 'runner/levels' 'runner/shards' 'runner/components' 'low-level/hygiene-dead-requires' 'expectations/lib-quick'` | **PASS 10 / 10** (`5.1 s` wall, `17.6 s` CPU) |
| Level Timing Budget Check | `./bin/rune-test levels` | **PASS** (`milestone`: `14796` tests, `11491.7 s` <= `11500.0 s`; `levels: 0 problems`) |
| Documentation Consistency & Figures | `bin/rune-test run -j 4 --tier docs-consistency` | **PASS 12 / 12** (`77.5 s` wall, `165.5 s` CPU) |
| `make check-docs` | `make -j 4 check-docs` | **PASS 12 / 12** (`82.4 s` wall, `175.0 s` CPU) |
| Install Bytecode Scenario | `bin/rune-test run -j 4 'scenarios/install/rbc'` | **PASS 6 / 6** (`98.8 s` wall, `65.1 s` CPU) |
| 16 MiB Fixed-Heap `@bomb-bound` Proofs | `bin/rune-test run -j 4 'lib/graph/@bomb-bound' 'lib/dot/@bomb-bound' 'lib/graphio/@bomb-bound' 'lib/graphviz/@bomb-bound' 'lib/plot/@bomb-bound'` | **PASS 10 / 10** (`23.7 s` wall, `63.2 s` CPU) |
| Six `RuneOnly` Example Projects | `bin/rune-test run -j 4 'lib/examples/graph/' 'lib/examples/dot/' 'lib/examples/graphio/' 'lib/examples/graphviz/'` | **PASS 11 / 11** (incl. 5 canary checks; `10.6 s` wall, `35.2 s` CPU) |
| Live External Oracle (`graphconf`) | `bin/rune-external graphconf --all` | **PASS 15 / 15** (`0 fail`, `1 skip`: optional `opt/networkit` module absent) |
| Live External Oracle (`graphvizconf`) | `bin/rune-external graphvizconf --all` | **PASS 8 / 8** (`0 fail`, `2 skip`: optional `opt/elk-cli`, `opt/ogdf-bin` absent) |
| Live External Oracle (`plotconf`) | `bin/rune-external plotconf --all` | **PASS 17 / 17** (`0 fail`, `0 skip`) |
| Basis-Check, ASCII, `_prim` & Policy Audit | `bin/rune --library <name> --basis-check` (`13/13`), ASCII scan (`1332` files), `_prim` scan, `library.build` audit | **PASS** (`13/13` `--basis-check`, `0` non-ASCII bytes, `0` `_prim`, `50` new SVGs across `viz` (`8`) + `graphviz` (`42`), `notes` untouched, no `bin/rdot`) |

### Performance (`-O2 --count`) & 16 MiB Fixed-Heap Measurements

Measured with `bin/rune -O2` on `bin/runevm --count`:

| Benchmark / Harness | Scope | Time (ms) | Counts (`insns` / `bytes` / `objects`) |
|---|---|---:|---|
| `tests/lib/graph/bench.sml --bench 100k` | 11 workloads (CSR `129.5 ms`, R-MAT `131.3 ms`, BA `33.5 ms`, ER `34.5 ms`, BFS `13.0 ms`, SCC `18.2 ms`, kCore `41.1 ms`, PageRank `75.6 ms`, Louvain `1015.6 ms`, Leiden `1124.0 ms`, Kadabra `141.7 ms`) | 2,758.0 | `1,465,250,556` insns / `1,101,341,040` B / `39,130,101` objs |
| `tests/lib/graph/bench.sml --bench 1m` | 7 workloads (1M R-MAT `1388.0 ms`, BFS `71.8 ms`, SCC `225.3 ms`, kCore `519.6 ms`, PageRank `354.5 ms`, 400k BA `163.2 ms`, kCore `193.6 ms`) | 2,916.1 | `1,893,275,401` insns / `1,048,470,704` B / `31,228,525` objs |
| `tests/lib/graphviz/bench.sml --bench layered` | 6 workloads (Sugiyama+Ports+Clust 240/490 `299.5 ms`, Rome-10 `5.4 ms`, Rome-30 `23.6 ms`, Rome-60 `70.9 ms`, Rome-100 `218.8 ms`, Kandinsky Rome-60 `54.3 ms`) | 672.5 | `440,235,492` insns / `411,645,824` B / `8,116,844` objs |
| `tests/lib/graphviz/bench.sml --bench force` | 7 workloads (PivotMDS 1k `598.2 ms` / 5k `2734.7 ms`, YifanHuSfdp 1k `581.9 ms` / 3k `1796.9 ms`, ForceAtlas2 1k `724.2 ms` / 3k `2176.9 ms`, Barnes-Hut 10k `102.9 ms`) | 8,715.8 | `3,125,954,506` insns / `3,224,156,640` B / `118,445,811` objs |
| `@bomb-bound` (`16 MiB` fixed heap) | `graph` (`6.0 s`), `dot` (`4.4 s`), `graphio` (`8.1 s`), `graphviz` (`20.1 s`), `plot` (`23.7 s`) | 23,700 (wall) | **10 / 10 PASS** (`63.2 s` CPU under `--heap-size 16777216 --heap-limit 16777216`) |
