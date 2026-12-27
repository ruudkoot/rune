# DOT Graph Bridge

<!-- Area: Data formats -->

Bidirectional conversion between Graphviz DOT abstract syntax trees
(`lib/dot`, `DotAst.graph`) and `lib/graph` (`Graph.t` and
`GraphHierarchy.t`).

Provides `DotGraph` for expanding chained edges, subgraph endpoints, scoped
default attributes, port/compass suffixes, `strict` edge deduplication, and
cluster hierarchies into typed attribute graphs, and serializing arbitrary
or attribute-annotated graphs back to `DotAst.graph`.
