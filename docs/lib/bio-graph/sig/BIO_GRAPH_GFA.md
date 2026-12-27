# signature BIO_GRAPH_GFA

[Bio Graph](../README.md) &rsaquo; Science and engineering &rsaquo; **BIO_GRAPH_GFA**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/bio/graph/bio\_graph\_gfa\_sig.sml](../../../../lib/bio/graph/bio_graph_gfa_sig.sml) |

## Synopsis

```sml
signature BIO_GRAPH_GFA
structure BioGraphGfa :> BIO_GRAPH_GFA
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BioGraphGfa`](../str/BioGraphGfa.md) |  | [lib/bio/graph/bio\_graph\_gfa.sml](../../../../lib/bio/graph/bio_graph_gfa.sml) |

Bidirectional bridge between GFA 1.0/1.1/2.0 sequence/pangenome graphs
([`BioGfa.graph`](../../bio-io/sig/BIO_GFA.md#type-graph)) and Rune's general graph library (`lib/graph` [`Graph.t`](../../graph/sig/GRAPH.md#type-t) and
[`GraphCsr.t`](../../graph/sig/GRAPH_CSR.md#type-t)), plus bidirected bubble/superbubble detection, tip pruning,
and shortest-walk queries.

## Contents

[Types](#types) &middot;
[Conversions &amp; Graph Algorithms](#conversions--graph-algorithms)

## Interface

<pre>
signature BIO_GRAPH_GFA =
sig
  type <a href="#type-vertex_label">vertex_label</a> = {
    <a href="#fld-vertex_label.segmentname">segmentName</a> : string,
    <a href="#fld-vertex_label.orient">orient</a> : BioGfa.orient,
    <a href="#fld-vertex_label.length">length</a> : Int64.int
  }
  type <a href="#type-edge_label">edge_label</a> = {
    <a href="#fld-edge_label.overlap">overlap</a> : BioSam.cigar_op list,
    <a href="#fld-edge_label.overlaplen">overlapLen</a> : Int64.int
  }
  type <a href="#type-superbubble">superbubble</a> = {
    <a href="#fld-superbubble.source">source</a> : BioGfa.oriented_seg,
    <a href="#fld-superbubble.sink">sink</a> : BioGfa.oriented_seg,
    <a href="#fld-superbubble.interior">interior</a> : BioGfa.oriented_seg list
  }
  val <a href="#val-todirectedgraph">toDirectedGraph</a> : BioGfa.graph -&gt; (vertex_label, edge_label) Graph.t
  val <a href="#val-tocsr">toCsr</a> : BioGfa.graph -&gt; {<a href="#fld-tocsr.csr">csr</a> : GraphCsr.t, <a href="#fld-tocsr.vertices">vertices</a> : vertex_label vector}
  val <a href="#val-fromdirectedgraph">fromDirectedGraph</a> : {
    <a href="#fld-fromdirectedgraph.version">version</a> : BioGfa.version,
    <a href="#fld-fromdirectedgraph.seqs">seqs</a> : (string * BioSeq.seq) list
  } -&gt; (vertex_label, edge_label) Graph.t -&gt; BioGfa.graph
  val <a href="#val-connectedcomponents">connectedComponents</a> : BioGfa.graph -&gt; string list list
  val <a href="#val-findsuperbubbles">findSuperbubbles</a> : BioGfa.graph -&gt; superbubble list
  val <a href="#val-prunetips">pruneTips</a> : {<a href="#fld-prunetips.maxtiplength">maxTipLength</a> : Int64.int} -&gt; BioGfa.graph -&gt; BioGfa.graph
  val <a href="#val-shortestwalk">shortestWalk</a> : BioGfa.graph * BioGfa.oriented_seg * BioGfa.oriented_seg -&gt; BioGfa.oriented_seg list option
end
</pre>

## Types

### <a name="type-vertex_label"></a>`vertex_label`

```sml
type vertex_label = {
  segmentName : string,
  orient : BioGfa.orient,
  length : Int64.int
}
```

Double-stranded vertex `(segmentName, orient)` in a bidirected sequence graph.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-vertex_label.segmentname"></a>`segmentName` | `string` |  |
| <a name="fld-vertex_label.orient"></a>`orient` | `BioGfa.orient` |  |
| <a name="fld-vertex_label.length"></a>`length` | `Int64.int` |  |

### <a name="type-edge_label"></a>`edge_label`

```sml
type edge_label = {
  overlap : BioSam.cigar_op list,
  overlapLen : Int64.int
}
```

Directed overlap edge label carrying CIGAR overlap length.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-edge_label.overlap"></a>`overlap` | `BioSam.cigar_op list` |  |
| <a name="fld-edge_label.overlaplen"></a>`overlapLen` | `Int64.int` |  |

### <a name="type-superbubble"></a>`superbubble`

```sml
type superbubble = {
  source : BioGfa.oriented_seg,
  sink : BioGfa.oriented_seg,
  interior : BioGfa.oriented_seg list
}
```

Detected ultrabubble / superbubble bounded by entrance and exit oriented vertices.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-superbubble.source"></a>`source` | `BioGfa.oriented_seg` |  |
| <a name="fld-superbubble.sink"></a>`sink` | `BioGfa.oriented_seg` |  |
| <a name="fld-superbubble.interior"></a>`interior` | `BioGfa.oriented_seg list` |  |

## Conversions &amp; Graph Algorithms

### <a name="val-todirectedgraph"></a>`toDirectedGraph`

```sml
val toDirectedGraph : BioGfa.graph -> (vertex_label, edge_label) Graph.t
```

`toDirectedGraph g` converts bidirected [`BioGfa.graph`](../../bio-io/sig/BIO_GFA.md#type-graph) `g` into a double-stranded directed `(vertex_label, edge_label) Graph.t`.

### <a name="val-tocsr"></a>`toCsr`

```sml
val toCsr : BioGfa.graph -> {csr : GraphCsr.t, vertices : vertex_label vector}
```

`toCsr g` converts `g` into a compact [`GraphCsr.t`](../../graph/sig/GRAPH_CSR.md#type-t) weighted by segment lengths for fast traversal and flow queries.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tocsr.csr"></a>`csr` | `GraphCsr.t` |  |
| <a name="fld-tocsr.vertices"></a>`vertices` | `vertex_label vector` |  |

### <a name="val-fromdirectedgraph"></a>`fromDirectedGraph`

```sml
val fromDirectedGraph : {
  version : BioGfa.version,
  seqs : (string * BioSeq.seq) list
} -> (vertex_label, edge_label) Graph.t -> BioGfa.graph
```

`fromDirectedGraph {version, seqs} gr` projects a directed assembly graph back into a valid [`BioGfa.graph`](../../bio-io/sig/BIO_GFA.md#type-graph).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromdirectedgraph.version"></a>`version` | `BioGfa.version` |  |
| <a name="fld-fromdirectedgraph.seqs"></a>`seqs` | `(string * BioSeq.seq) list` |  |

### <a name="val-connectedcomponents"></a>`connectedComponents`

```sml
val connectedComponents : BioGfa.graph -> string list list
```

`connectedComponents g` partitions segments of `g` into weakly connected subgraphs via `lib/graph`.

### <a name="val-findsuperbubbles"></a>`findSuperbubbles`

```sml
val findSuperbubbles : BioGfa.graph -> superbubble list
```

`findSuperbubbles g` detects all acyclic superbubbles / snarls in `g` in linear time.

### <a name="val-prunetips"></a>`pruneTips`

```sml
val pruneTips : {maxTipLength : Int64.int} -> BioGfa.graph -> BioGfa.graph
```

`pruneTips {maxTipLength} g` removes dead-end tips shorter than `maxTipLength` bp and returns the cleaned GFA graph.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-prunetips.maxtiplength"></a>`maxTipLength` | `Int64.int` |  |

### <a name="val-shortestwalk"></a>`shortestWalk`

```sml
val shortestWalk : BioGfa.graph * BioGfa.oriented_seg * BioGfa.oriented_seg -> BioGfa.oriented_seg list option
```

`shortestWalk (g, startSeg, endSeg)` finds the minimum-base-length oriented walk between `startSeg` and `endSeg`.

---

<sub>Generated by runedoc from lib/bio/graph/bio\_graph\_gfa\_sig.sml; do not edit.</sub>
