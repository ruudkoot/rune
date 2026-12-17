# signature RDF_GRAPH

[Resource Description Framework](../README.md) &rsaquo; XML and Web &rsaquo; **RDF_GRAPH**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 46 of 46 entries documented |
| Tests | not listed |
| Source | [lib/rdf/rdf\_graph\_sig.sml](../../../../lib/rdf/rdf_graph_sig.sml) |

## Synopsis

```sml
signature RDF_GRAPH
structure RdfGraph :> RDF_GRAPH
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RdfGraph`](../str/RdfGraph.md) | Indexed immutable RDF Graphs (SPO/POS/OSP) and RDF Datasets (docs/plans/lib/rdf.md, M2). | [lib/rdf/rdf\_graph.sml](../../../../lib/rdf/rdf_graph.sml) |

Indexed immutable RDF graphs (SPO/POS/OSP) and RDF datasets (default graph
plus named graphs), pattern matching, set algebra, collision-free blank-node
merging, and RDF collection/container utilities.

## Contents

[Graph Construction &amp; Modification](#graph-construction--modification) &middot;
[Indexed Graph Pattern Matching &amp; Queries](#indexed-graph-pattern-matching--queries) &middot;
[Graph Algebra &amp; Skolemization](#graph-algebra--skolemization) &middot;
[RDF Collections &amp; Containers](#rdf-collections--containers) &middot;
[RDF Datasets (Default Graph + Named Graphs)](#rdf-datasets-default-graph--named-graphs)

## Interface

<pre>
signature RDF_GRAPH =
sig
  type <a href="#type-graph">graph</a>
  type <a href="#type-dataset">dataset</a>
  type <a href="#type-quad_sink">quad_sink</a> = RdfTerm.quad -&gt; unit
  val <a href="#val-empty">empty</a> : graph
  val <a href="#val-fromtriples">fromTriples</a> : RdfTerm.triple list -&gt; graph
  val <a href="#val-add">add</a> : RdfTerm.triple * graph -&gt; graph
  val <a href="#val-addall">addAll</a> : RdfTerm.triple list * graph -&gt; graph
  val <a href="#val-remove">remove</a> : RdfTerm.triple * graph -&gt; graph
  val <a href="#val-contains">contains</a> : graph * RdfTerm.triple -&gt; bool
  val <a href="#val-size">size</a> : graph -&gt; int
  val <a href="#val-isempty">isEmpty</a> : graph -&gt; bool
  val <a href="#val-triples">triples</a> : graph -&gt; RdfTerm.triple list
  val <a href="#val-match">match</a> : graph -&gt; {<a href="#fld-match.s">s</a> : RdfTerm.term option, <a href="#fld-match.p">p</a> : RdfTerm.term option, <a href="#fld-match.obj">obj</a> : RdfTerm.term option} -&gt; RdfTerm.triple list
  val <a href="#val-subjects">subjects</a> : graph -&gt; RdfTerm.term list
  val <a href="#val-predicates">predicates</a> : graph -&gt; RdfTerm.term list
  val <a href="#val-objects">objects</a> : graph -&gt; RdfTerm.term list
  val <a href="#val-objectsof">objectsOf</a> : graph * RdfTerm.term * RdfTerm.term -&gt; RdfTerm.term list
  val <a href="#val-objectof">objectOf</a> : graph * RdfTerm.term * RdfTerm.term -&gt; RdfTerm.term option
  val <a href="#val-blanknodes">blankNodes</a> : graph -&gt; string list
  val <a href="#val-union">union</a> : graph * graph -&gt; graph
  val <a href="#val-inter">inter</a> : graph * graph -&gt; graph
  val <a href="#val-diff">diff</a> : graph * graph -&gt; graph
  val <a href="#val-merge">merge</a> : graph * graph -&gt; graph
  val <a href="#val-skolemize">skolemize</a> : {<a href="#fld-skolemize.baseorigin">baseOrigin</a> : string} -&gt; graph -&gt; graph
  val <a href="#val-deskolemize">deskolemize</a> : {<a href="#fld-deskolemize.baseorigin">baseOrigin</a> : string} -&gt; graph -&gt; graph
  val <a href="#val-readlist">readList</a> : graph * RdfTerm.term -&gt; RdfTerm.term list option
  val <a href="#val-buildlist">buildList</a> : {<a href="#fld-buildlist.freshblank">freshBlank</a> : unit -&gt; string} -&gt; RdfTerm.term list -&gt; RdfTerm.term * RdfTerm.triple list
  val <a href="#val-readcontainer">readContainer</a> : graph * RdfTerm.term -&gt; RdfTerm.term list
  val <a href="#val-emptydataset">emptyDataset</a> : dataset
  val <a href="#val-fromgraph">fromGraph</a> : graph -&gt; dataset
  val <a href="#val-fromquads">fromQuads</a> : RdfTerm.quad list -&gt; dataset
  val <a href="#val-defaultgraph">defaultGraph</a> : dataset -&gt; graph
  val <a href="#val-namedgraph">namedGraph</a> : dataset * RdfTerm.term -&gt; graph option
  val <a href="#val-namedgraphnames">namedGraphNames</a> : dataset -&gt; RdfTerm.term list
  val <a href="#val-withdefaultgraph">withDefaultGraph</a> : graph * dataset -&gt; dataset
  val <a href="#val-withnamedgraph">withNamedGraph</a> : RdfTerm.term * graph * dataset -&gt; dataset
  val <a href="#val-removenamedgraph">removeNamedGraph</a> : RdfTerm.term * dataset -&gt; dataset
  val <a href="#val-addquad">addQuad</a> : RdfTerm.quad * dataset -&gt; dataset
  val <a href="#val-addquads">addQuads</a> : RdfTerm.quad list * dataset -&gt; dataset
  val <a href="#val-removequad">removeQuad</a> : RdfTerm.quad * dataset -&gt; dataset
  val <a href="#val-containsquad">containsQuad</a> : dataset * RdfTerm.quad -&gt; bool
  val <a href="#val-quadcount">quadCount</a> : dataset -&gt; int
  val <a href="#val-quads">quads</a> : dataset -&gt; RdfTerm.quad list
  val <a href="#val-matchquads">matchQuads</a> : dataset -&gt; {
    <a href="#fld-matchquads.s">s</a> : RdfTerm.term option,
    <a href="#fld-matchquads.p">p</a> : RdfTerm.term option,
    <a href="#fld-matchquads.obj">obj</a> : RdfTerm.term option,
    <a href="#fld-matchquads.g">g</a> : RdfTerm.graph_name option
  } -&gt; RdfTerm.quad list
  val <a href="#val-uniongraph">unionGraph</a> : dataset -&gt; graph
  val <a href="#val-mergedatasets">mergeDatasets</a> : dataset * dataset -&gt; dataset
end
</pre>

### <a name="type-graph"></a>`graph`

```sml
type graph
```

Immutable indexed RDF graph (set of triples).

### <a name="type-dataset"></a>`dataset`

```sml
type dataset
```

Immutable indexed RDF dataset (default graph plus named graphs).

### <a name="type-quad_sink"></a>`quad_sink`

```sml
type quad_sink = RdfTerm.quad -> unit
```

Streaming callback receiving emitted quads.

## Graph Construction &amp; Modification

### <a name="val-empty"></a>`empty`

```sml
val empty : graph
```

Empty RDF graph.

### <a name="val-fromtriples"></a>`fromTriples`

```sml
val fromTriples : RdfTerm.triple list -> graph
```

`fromTriples ts` builds a graph from triple list `ts`.

### <a name="val-add"></a>`add`

```sml
val add : RdfTerm.triple * graph -> graph
```

`add (t, g)` inserts triple `t` into graph `g`.

### <a name="val-addall"></a>`addAll`

```sml
val addAll : RdfTerm.triple list * graph -> graph
```

`addAll (ts, g)` inserts every triple in `ts` into graph `g`.

### <a name="val-remove"></a>`remove`

```sml
val remove : RdfTerm.triple * graph -> graph
```

`remove (t, g)` deletes triple `t` from graph `g`.

### <a name="val-contains"></a>`contains`

```sml
val contains : graph * RdfTerm.triple -> bool
```

`contains (g, t)` returns `true` iff `t` is present in `g`.

### <a name="val-size"></a>`size`

```sml
val size : graph -> int
```

`size g` returns the number of distinct triples in `g`.

### <a name="val-isempty"></a>`isEmpty`

```sml
val isEmpty : graph -> bool
```

`isEmpty g` returns `true` iff `size g = 0`.

### <a name="val-triples"></a>`triples`

```sml
val triples : graph -> RdfTerm.triple list
```

`triples g` returns all triples of `g` in deterministic sorted order.

## Indexed Graph Pattern Matching &amp; Queries

### <a name="val-match"></a>`match`

```sml
val match : graph -> {s : RdfTerm.term option, p : RdfTerm.term option, obj : RdfTerm.term option} -> RdfTerm.triple list
```

`match g {s, p, obj}` returns all triples matching the given optional components using SPO/POS/OSP indexes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-match.s"></a>`s` | `RdfTerm.term option` |  |
| <a name="fld-match.p"></a>`p` | `RdfTerm.term option` |  |
| <a name="fld-match.obj"></a>`obj` | `RdfTerm.term option` |  |

### <a name="val-subjects"></a>`subjects`

```sml
val subjects : graph -> RdfTerm.term list
```

`subjects g` returns all distinct subjects in `g` in sorted order.

### <a name="val-predicates"></a>`predicates`

```sml
val predicates : graph -> RdfTerm.term list
```

`predicates g` returns all distinct predicates in `g` in sorted order.

### <a name="val-objects"></a>`objects`

```sml
val objects : graph -> RdfTerm.term list
```

`objects g` returns all distinct objects in `g` in sorted order.

### <a name="val-objectsof"></a>`objectsOf`

```sml
val objectsOf : graph * RdfTerm.term * RdfTerm.term -> RdfTerm.term list
```

`objectsOf (g, s, p)` returns all objects [`o`](../../basis/sig/GENERAL.md#val-o) such that `(s, p, obj)` is in `g`.

### <a name="val-objectof"></a>`objectOf`

```sml
val objectOf : graph * RdfTerm.term * RdfTerm.term -> RdfTerm.term option
```

`objectOf (g, s, p)` returns the first object [`o`](../../basis/sig/GENERAL.md#val-o) such that `(s, p, obj)` is in `g`, or `NONE`.

### <a name="val-blanknodes"></a>`blankNodes`

```sml
val blankNodes : graph -> string list
```

`blankNodes g` returns all distinct blank node identifiers occurring in `g` (including inside triple terms).

## Graph Algebra &amp; Skolemization

### <a name="val-union"></a>`union`

```sml
val union : graph * graph -> graph
```

`union (g1, g2)` computes the set union of `g1` and `g2` without renaming blank nodes.

### <a name="val-inter"></a>`inter`

```sml
val inter : graph * graph -> graph
```

`inter (g1, g2)` computes the set intersection of `g1` and `g2`.

### <a name="val-diff"></a>`diff`

```sml
val diff : graph * graph -> graph
```

`diff (g1, g2)` returns triples in `g1` that are not in `g2`.

### <a name="val-merge"></a>`merge`

```sml
val merge : graph * graph -> graph
```

`merge (g1, g2)` computes the RDF graph merge (renaming colliding blank nodes in `g2` apart from `g1`).

### <a name="val-skolemize"></a>`skolemize`

```sml
val skolemize : {baseOrigin : string} -> graph -> graph
```

`skolemize {baseOrigin} g` Skolemizes every blank node in `g`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-skolemize.baseorigin"></a>`baseOrigin` | `string` |  |

### <a name="val-deskolemize"></a>`deskolemize`

```sml
val deskolemize : {baseOrigin : string} -> graph -> graph
```

`deskolemize {baseOrigin} g` Deskolemizes every matching genid IRI in `g`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-deskolemize.baseorigin"></a>`baseOrigin` | `string` |  |

## RDF Collections &amp; Containers

### <a name="val-readlist"></a>`readList`

```sml
val readList : graph * RdfTerm.term -> RdfTerm.term list option
```

`readList (g, head)` extracts an `rdf:first`/`rdf:rest`/`rdf:nil` collection starting at `head`, returning `NONE` if malformed or cyclic.

### <a name="val-buildlist"></a>`buildList`

```sml
val buildList : {freshBlank : unit -> string} -> RdfTerm.term list -> RdfTerm.term * RdfTerm.triple list
```

`buildList {freshBlank} items` constructs an `rdf:first`/`rdf:rest`/`rdf:nil` collection, returning `(headTerm, triples)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-buildlist.freshblank"></a>`freshBlank` | `unit -> string` |  |

### <a name="val-readcontainer"></a>`readContainer`

```sml
val readContainer : graph * RdfTerm.term -> RdfTerm.term list
```

`readContainer (g, node)` extracts `rdf:_1`, `rdf:_2`, ... items of an `rdf:Seq`/`rdf:Bag`/`rdf:Alt` container in numeric order.

## RDF Datasets (Default Graph + Named Graphs)

### <a name="val-emptydataset"></a>`emptyDataset`

```sml
val emptyDataset : dataset
```

Empty RDF dataset.

### <a name="val-fromgraph"></a>`fromGraph`

```sml
val fromGraph : graph -> dataset
```

`fromGraph g` builds a dataset with default graph `g` and no named graphs.

### <a name="val-fromquads"></a>`fromQuads`

```sml
val fromQuads : RdfTerm.quad list -> dataset
```

`fromQuads qs` builds a dataset from quad list `qs`.

### <a name="val-defaultgraph"></a>`defaultGraph`

```sml
val defaultGraph : dataset -> graph
```

`defaultGraph ds` returns the default graph of `ds`.

### <a name="val-namedgraph"></a>`namedGraph`

```sml
val namedGraph : dataset * RdfTerm.term -> graph option
```

`namedGraph (ds, name)` returns the named graph labeled `name`, or `NONE`.

### <a name="val-namedgraphnames"></a>`namedGraphNames`

```sml
val namedGraphNames : dataset -> RdfTerm.term list
```

`namedGraphNames ds` returns all named graph labels in `ds` in deterministic sorted order.

### <a name="val-withdefaultgraph"></a>`withDefaultGraph`

```sml
val withDefaultGraph : graph * dataset -> dataset
```

`withDefaultGraph (g, ds)` replaces the default graph of `ds` with `g`.

### <a name="val-withnamedgraph"></a>`withNamedGraph`

```sml
val withNamedGraph : RdfTerm.term * graph * dataset -> dataset
```

`withNamedGraph (name, g, ds)` sets named graph `name` in `ds` to `g`.

### <a name="val-removenamedgraph"></a>`removeNamedGraph`

```sml
val removeNamedGraph : RdfTerm.term * dataset -> dataset
```

`removeNamedGraph (name, ds)` deletes named graph `name` from `ds`.

### <a name="val-addquad"></a>`addQuad`

```sml
val addQuad : RdfTerm.quad * dataset -> dataset
```

`addQuad (q, ds)` inserts quad `q` into `ds`.

### <a name="val-addquads"></a>`addQuads`

```sml
val addQuads : RdfTerm.quad list * dataset -> dataset
```

`addQuads (qs, ds)` inserts all quads in `qs` into `ds`.

### <a name="val-removequad"></a>`removeQuad`

```sml
val removeQuad : RdfTerm.quad * dataset -> dataset
```

`removeQuad (q, ds)` deletes quad `q` from `ds`.

### <a name="val-containsquad"></a>`containsQuad`

```sml
val containsQuad : dataset * RdfTerm.quad -> bool
```

`containsQuad (ds, q)` returns `true` iff quad `q` is in `ds`.

### <a name="val-quadcount"></a>`quadCount`

```sml
val quadCount : dataset -> int
```

`quadCount ds` returns the total number of distinct quads across default and named graphs.

### <a name="val-quads"></a>`quads`

```sml
val quads : dataset -> RdfTerm.quad list
```

`quads ds` returns all quads in `ds` in deterministic sorted order.

### <a name="val-matchquads"></a>`matchQuads`

```sml
val matchQuads : dataset -> {
  s : RdfTerm.term option,
  p : RdfTerm.term option,
  obj : RdfTerm.term option,
  g : RdfTerm.graph_name option
} -> RdfTerm.quad list
```

`matchQuads ds {s, p, obj, g}` returns all matching quads in `ds`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-matchquads.s"></a>`s` | `RdfTerm.term option` |  |
| <a name="fld-matchquads.p"></a>`p` | `RdfTerm.term option` |  |
| <a name="fld-matchquads.obj"></a>`obj` | `RdfTerm.term option` |  |
| <a name="fld-matchquads.g"></a>`g` | `RdfTerm.graph_name option` |  |

### <a name="val-uniongraph"></a>`unionGraph`

```sml
val unionGraph : dataset -> graph
```

`unionGraph ds` returns the set union of the default graph and all named graphs in `ds`.

### <a name="val-mergedatasets"></a>`mergeDatasets`

```sml
val mergeDatasets : dataset * dataset -> dataset
```

`mergeDatasets (d1, d2)` merges two datasets with collision-free blank-node renaming.

## See also

[`RDF_TERM`](../sig/RDF_TERM.md), [`RDF_CANON`](../sig/RDF_CANON.md), [`RDF_SPARQL`](../sig/RDF_SPARQL.md)

---

<sub>Generated by runedoc from lib/rdf/rdf\_graph\_sig.sml; do not edit.</sub>
