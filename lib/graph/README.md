# Graph

<!-- Area: Mathematics -->

Pure Standard ML graph representations, network data structures, and combinatorial
graph algorithms for compilers, solvers, analytics, and visualization.

Provides dual graph representations combining compact integer-indexed CSR/CSC
topology (`GraphCsr`, dense `node_map` and `edge_map` arrays, and zero-copy
filtered, reversed, and undirected `view` projections) with an ergonomic immutable
polymorphic graph (`Graph`), a high-throughput mutable builder (`GraphBuilder`),
combinatorial planar half-edge DCEL embeddings (`GraphEmbed`), rooted cluster
and coarsening hierarchies (`GraphHierarchy`), hypergraphs (`GraphHyper`),
temporal interval/event-stream graphs (`GraphDynamic`), and exact arbitrary-precision
integer network flows and matchings (`GraphFlowInt`, `GraphMatchInt`), all guarded
by explicit resource caps (`GraphLimits`) and structured errors (`GraphError`).

Core `lib/graph` depends only on `collections` and `random`. Exact branch-and-bound
solvers (`GraphExact`) live in `lib/graph/exact`, and `SparseMat.f64` bridges plus
Lanczos spectral clustering (`GraphSparse`, `GraphCommunitySpectral`) live in
`lib/graph/sparse`.

This library is Rune-only per `docs/plans/lib/graphviz.md` D2: compiled,
documented, and executed exclusively with `rune` and `runevm`.
