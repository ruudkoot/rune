# Graph Formats

<!-- Area: Data formats -->

Pure Standard ML readers, writers, and streaming codecs for standard graph
interchange formats with strict pre-allocation caps and bounded-depth parsing.

Covers W3C GraphML 1.0/1.1 (`GraphMl`) with typed keys, defaults, nested
compound hierarchies, ports, hyperedges, and lossless yFiles extension
preservation; Gephi GEXF 1.3 (`Gexf`) with static and dynamic temporal spells,
nested hierarchies, and `viz:*` extension preservation; OGDF/yEd GML (`Gml`)
with iterative depth-capped parsing and `Pretty` output; Eclipse Layout Kernel
JSON and ELKT (`ElkIo`); McKay `Graph6`, `Sparse6`, and `Digraph6` (`Graph6`)
with header validation before allocation; and constant-memory streaming codecs
(`GraphStreamIo`) for Matrix Market (`.mtx`), DIMACS (`.gr`, `.max`, `.col`),
Pajek (`.net`), and CSV/TSV/EdgeList/AdjacencyList.

All extension payloads use `graphio`-native AST types so downstream visualizers
never depend directly on `xml` or `json`. This library is Rune-only per
`docs/plans/lib/graphviz.md`.
