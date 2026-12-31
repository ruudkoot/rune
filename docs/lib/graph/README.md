# Graph

Pure Standard ML graph representations, network data structures, and combinatorial
graph algorithms for compilers, solvers, analytics, and visualization.

Provides dual graph representations combining compact integer-indexed CSR/CSC
topology ([`GraphCsr`](str/GraphCsr.md), dense `node_map` and `edge_map` arrays, and zero-copy
filtered, reversed, and undirected `view` projections) with an ergonomic immutable
polymorphic graph ([`Graph`](str/Graph.md)), a high-throughput mutable builder ([`GraphBuilder`](str/GraphBuilder.md)),
combinatorial planar half-edge DCEL embeddings ([`GraphEmbed`](str/GraphEmbed.md)), rooted cluster
and coarsening hierarchies ([`GraphHierarchy`](str/GraphHierarchy.md)), hypergraphs ([`GraphHyper`](str/GraphHyper.md)),
temporal interval/event-stream graphs ([`GraphDynamic`](str/GraphDynamic.md)), and exact arbitrary-precision
integer network flows and matchings ([`GraphFlowInt`](str/GraphFlowInt.md), [`GraphMatchInt`](str/GraphMatchInt.md)), all guarded
by explicit resource caps ([`GraphLimits`](str/GraphLimits.md)) and structured errors ([`GraphError`](str/GraphError.md)).

Core `lib/graph` depends only on `collections` and `random`. Exact branch-and-bound
solvers (`GraphExact`) live in `lib/graph/exact`, and `SparseMat.f64` bridges plus
Lanczos spectral clustering (`GraphSparse`, `GraphCommunitySpectral`) live in
`lib/graph/sparse`.

This library is Rune-only per `docs/plans/lib/graphviz.md` D2: compiled,
documented, and executed exclusively with `rune` and `runevm`.

[How to read these pages](../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Mathematics

| Signature |  |
| --- | --- |
| [`GRAPH`](sig/GRAPH.md) | Ergonomic immutable polymorphic graphs (`Directed`, `Undirected`, `Mixed`) with parallel edges, self-loops, algebraic combinators, and CSR conversion. |
| [`GRAPH_BUILDER`](sig/GRAPH_BUILDER.md) | High-throughput mutable graph builder with dense free-lists and O(V + E) freeze. |
| [`GRAPH_CENTRALITY`](sig/GRAPH_CENTRALITY.md) | Degree, PageRank, HITS, eigenvector, Katz, exact Brandes, adaptive Kadabra betweenness, closeness, harmonic, eccentricity, and coreness centralities. |
| [`GRAPH_COMMUNITY`](sig/GRAPH_COMMUNITY.md) | Community detection, k-core/k-truss, triangles, structural cohesion, link prediction, and multilevel coarsening. |
| [`GRAPH_CSR`](sig/GRAPH_CSR.md) | Compact CSR/CSC graph topology, dense property maps, and zero-copy views. |
| [`GRAPH_DYNAMIC`](sig/GRAPH_DYNAMIC.md) | Temporal evolving graphs over time intervals and event streams with snapshots, time windows, and earliest-arrival temporal shortest paths. |
| [`GRAPH_EMBED`](sig/GRAPH_EMBED.md) | Combinatorial planar half-edge (DCEL) embedding with iterative face traversal, Euler verification, and dual graph construction. |
| [`GRAPH_ERROR`](sig/GRAPH_ERROR.md) | Structured graph error codes and exceptions for `lib/graph`. |
| [`GRAPH_FLOW`](sig/GRAPH_FLOW.md) | Maximum flow, minimum s-t cut, Stoer-Wagner global min-cut, Gomory-Hu cut trees, Successive Shortest Path, and Network Simplex min-cost flow. |
| [`GRAPH_FLOW_INT`](sig/GRAPH_FLOW_INT.md) | Exact arbitrary-precision (`IntInf.int`) 0-based directed network flows. |
| [`GRAPH_GEN`](sig/GRAPH_GEN.md) | Classic, tree/DAG/planar, and huge-network random graph generators producing compact [`GraphCsr.t`](sig/GRAPH_CSR.md#type-t) topologies via deterministic `Random.gen`. |
| [`GRAPH_HIERARCHY`](sig/GRAPH_HIERARCHY.md) | General rooted cluster, nesting, coarsening, and dendrogram hierarchies. |
| [`GRAPH_HYPER`](sig/GRAPH_HYPER.md) | Hypergraph representation with clique, star, and Levi bipartite expansions. |
| [`GRAPH_ISO`](sig/GRAPH_ISO.md) | Graph isomorphism (VF2), Weisfeiler-Leman color refinement, and McKay nauty/Traces canonical labeling with Schreier-Sims automorphism groups. |
| [`GRAPH_LIMITS`](sig/GRAPH_LIMITS.md) | Resource caps and solver budgets for `lib/graph`. |
| [`GRAPH_MATCH`](sig/GRAPH_MATCH.md) | Bipartite and general matching: Hopcroft-Karp, Hungarian, Jonker-Volgenant, Edmonds' Blossom (cardinality and max-weight), and Gale-Shapley stable matching. |
| [`GRAPH_MATCH_INT`](sig/GRAPH_MATCH_INT.md) | Exact arbitrary-precision (`IntInf.int`) assignment and perfect matching. |
| [`GRAPH_PATH`](sig/GRAPH_PATH.md) | Shortest paths, all-pairs paths, k-shortest paths, iFub diameter, minimum spanning trees, arborescences, and 2-approximate Steiner trees. |
| [`GRAPH_PLANAR`](sig/GRAPH_PLANAR.md) | Boyer-Myrvold O(V) planarity testing, Kuratowski witness extraction, combinatorial embedding, maximal planar subgraphs, and crossing planarization. |
| [`GRAPH_REPL`](sig/GRAPH_REPL.md) | REPL display options and automatic `Compiler.addPrettyPrinter` hooks for `('n, 'e) Graph.t` and [`GraphCsr.t`](sig/GRAPH_CSR.md#type-t). |
| [`GRAPH_STRUCT`](sig/GRAPH_STRUCT.md) | Structural graph classes and decompositions: series-parallel recognition, chordal PEO/LexBFS/MCS, vertex and edge coloring, cliques, cover, and MIS. |
| [`GRAPH_TRAVERSE`](sig/GRAPH_TRAVERSE.md) | Iterative graph traversals, topological ordering, connectivity, BC/SPQR decomposition, Lengauer-Tarjan dominators, O(1) LCA, Eulerian trails, and FAS. |

---

<sub>Generated by runedoc; do not edit.</sub>
