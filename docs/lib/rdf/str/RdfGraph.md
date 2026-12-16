# structure RdfGraph

[Resource Description Framework](../README.md) &rsaquo; XML and Web &rsaquo; [Structures](../structures.md) &rsaquo; **RdfGraph**

|  |  |
| --- | --- |
| Signature | [`RDF_GRAPH`](../sig/RDF_GRAPH.md) |
| Status | required |
| Members | 46 |
| Tests | not listed |
| Source | [lib/rdf/rdf\_graph.sml](../../../../lib/rdf/rdf_graph.sml) |

## Synopsis

```sml
structure RdfGraph :> RDF_GRAPH
```

Indexed immutable RDF Graphs (SPO/POS/OSP) and RDF Datasets
(docs/plans/lib/rdf.md, M2).

## Members

What each means is on [`RDF_GRAPH`](../sig/RDF_GRAPH.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`dataset`](../sig/RDF_GRAPH.md#type-dataset) | *a type of its own* |
| type | [`graph`](../sig/RDF_GRAPH.md#type-graph) | *a type of its own* |
| type | [`quad_sink`](../sig/RDF_GRAPH.md#type-quad_sink) | `{g : RdfTerm.graph_name, obj : RdfTerm.term, p : RdfTerm.term, s : RdfTerm.term} -> unit` |
| val | [`add`](../sig/RDF_GRAPH.md#val-add) | `{obj : RdfTerm.term, p : RdfTerm.term, s : RdfTerm.term} * graph -> graph` |
| val | [`addAll`](../sig/RDF_GRAPH.md#val-addall) | `{obj : RdfTerm.term, p : RdfTerm.term, s : RdfTerm.term} list * graph -> graph` |
| val | [`addQuad`](../sig/RDF_GRAPH.md#val-addquad) | `{g : RdfTerm.graph_name, obj : RdfTerm.term, p : RdfTerm.term, s : RdfTerm.term} * dataset -> dataset` |
| val | [`addQuads`](../sig/RDF_GRAPH.md#val-addquads) | `{g : RdfTerm.graph_name, obj : RdfTerm.term, p : RdfTerm.term, s : RdfTerm.term} list * dataset -> dataset` |
| val | [`blankNodes`](../sig/RDF_GRAPH.md#val-blanknodes) | `graph -> string list` |
| val | [`buildList`](../sig/RDF_GRAPH.md#val-buildlist) | `{freshBlank : unit -> string} -> RdfTerm.term list -> RdfTerm.term * {obj : RdfTerm.term, p : RdfTerm.term, s : RdfTerm.term} list` |
| val | [`contains`](../sig/RDF_GRAPH.md#val-contains) | `graph * {obj : RdfTerm.term, p : RdfTerm.term, s : RdfTerm.term} -> bool` |
| val | [`containsQuad`](../sig/RDF_GRAPH.md#val-containsquad) | `dataset * {g : RdfTerm.graph_name, obj : RdfTerm.term, p : RdfTerm.term, s : RdfTerm.term} -> bool` |
| val | [`defaultGraph`](../sig/RDF_GRAPH.md#val-defaultgraph) | `dataset -> graph` |
| val | [`deskolemize`](../sig/RDF_GRAPH.md#val-deskolemize) | `{baseOrigin : string} -> graph -> graph` |
| val | [`diff`](../sig/RDF_GRAPH.md#val-diff) | `graph * graph -> graph` |
| val | [`empty`](../sig/RDF_GRAPH.md#val-empty) | `graph` |
| val | [`emptyDataset`](../sig/RDF_GRAPH.md#val-emptydataset) | `dataset` |
| val | [`fromGraph`](../sig/RDF_GRAPH.md#val-fromgraph) | `graph -> dataset` |
| val | [`fromQuads`](../sig/RDF_GRAPH.md#val-fromquads) | `{g : RdfTerm.graph_name, obj : RdfTerm.term, p : RdfTerm.term, s : RdfTerm.term} list -> dataset` |
| val | [`fromTriples`](../sig/RDF_GRAPH.md#val-fromtriples) | `{obj : RdfTerm.term, p : RdfTerm.term, s : RdfTerm.term} list -> graph` |
| val | [`inter`](../sig/RDF_GRAPH.md#val-inter) | `graph * graph -> graph` |
| val | [`isEmpty`](../sig/RDF_GRAPH.md#val-isempty) | `graph -> bool` |
| val | [`match`](../sig/RDF_GRAPH.md#val-match) | `graph -> {obj : RdfTerm.term option, p : RdfTerm.term option, s : RdfTerm.term option} -> {obj : RdfTerm.term, p : RdfTerm.term, s : RdfTerm.term} list` |
| val | [`matchQuads`](../sig/RDF_GRAPH.md#val-matchquads) | `dataset -> {g : RdfTerm.graph_name option, obj : RdfTerm.term option, p : RdfTerm.term option, s : RdfTerm.term option} -> {g : RdfTerm.graph_name, obj : RdfTerm.term, p : RdfTerm.term, s : RdfTerm.term} list` |
| val | [`merge`](../sig/RDF_GRAPH.md#val-merge) | `graph * graph -> graph` |
| val | [`mergeDatasets`](../sig/RDF_GRAPH.md#val-mergedatasets) | `dataset * dataset -> dataset` |
| val | [`namedGraph`](../sig/RDF_GRAPH.md#val-namedgraph) | `dataset * RdfTerm.term -> graph option` |
| val | [`namedGraphNames`](../sig/RDF_GRAPH.md#val-namedgraphnames) | `dataset -> RdfTerm.term list` |
| val | [`objectOf`](../sig/RDF_GRAPH.md#val-objectof) | `graph * RdfTerm.term * RdfTerm.term -> RdfTerm.term option` |
| val | [`objects`](../sig/RDF_GRAPH.md#val-objects) | `graph -> RdfTerm.term list` |
| val | [`objectsOf`](../sig/RDF_GRAPH.md#val-objectsof) | `graph * RdfTerm.term * RdfTerm.term -> RdfTerm.term list` |
| val | [`predicates`](../sig/RDF_GRAPH.md#val-predicates) | `graph -> RdfTerm.term list` |
| val | [`quadCount`](../sig/RDF_GRAPH.md#val-quadcount) | `dataset -> int` |
| val | [`quads`](../sig/RDF_GRAPH.md#val-quads) | `dataset -> {g : RdfTerm.graph_name, obj : RdfTerm.term, p : RdfTerm.term, s : RdfTerm.term} list` |
| val | [`readContainer`](../sig/RDF_GRAPH.md#val-readcontainer) | `graph * RdfTerm.term -> RdfTerm.term list` |
| val | [`readList`](../sig/RDF_GRAPH.md#val-readlist) | `graph * RdfTerm.term -> RdfTerm.term list option` |
| val | [`remove`](../sig/RDF_GRAPH.md#val-remove) | `{obj : RdfTerm.term, p : RdfTerm.term, s : RdfTerm.term} * graph -> graph` |
| val | [`removeNamedGraph`](../sig/RDF_GRAPH.md#val-removenamedgraph) | `RdfTerm.term * dataset -> dataset` |
| val | [`removeQuad`](../sig/RDF_GRAPH.md#val-removequad) | `{g : RdfTerm.graph_name, obj : RdfTerm.term, p : RdfTerm.term, s : RdfTerm.term} * dataset -> dataset` |
| val | [`size`](../sig/RDF_GRAPH.md#val-size) | `graph -> int` |
| val | [`skolemize`](../sig/RDF_GRAPH.md#val-skolemize) | `{baseOrigin : string} -> graph -> graph` |
| val | [`subjects`](../sig/RDF_GRAPH.md#val-subjects) | `graph -> RdfTerm.term list` |
| val | [`triples`](../sig/RDF_GRAPH.md#val-triples) | `graph -> {obj : RdfTerm.term, p : RdfTerm.term, s : RdfTerm.term} list` |
| val | [`union`](../sig/RDF_GRAPH.md#val-union) | `graph * graph -> graph` |
| val | [`unionGraph`](../sig/RDF_GRAPH.md#val-uniongraph) | `dataset -> graph` |
| val | [`withDefaultGraph`](../sig/RDF_GRAPH.md#val-withdefaultgraph) | `graph * dataset -> dataset` |
| val | [`withNamedGraph`](../sig/RDF_GRAPH.md#val-withnamedgraph) | `RdfTerm.term * graph * dataset -> dataset` |

---

<sub>Generated by runedoc from lib/rdf/rdf\_graph.sml; do not edit.</sub>
