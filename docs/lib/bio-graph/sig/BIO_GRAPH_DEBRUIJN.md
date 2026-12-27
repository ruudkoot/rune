# signature BIO_GRAPH_DEBRUIJN

[Bio Graph](../README.md) &rsaquo; Science and engineering &rsaquo; **BIO_GRAPH_DEBRUIJN**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/bio/graph/bio\_graph\_debruijn\_sig.sml](../../../../lib/bio/graph/bio_graph_debruijn_sig.sml) |

## Synopsis

```sml
signature BIO_GRAPH_DEBRUIJN
structure BioGraphDebruijn :> BIO_GRAPH_DEBRUIJN
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BioGraphDebruijn`](../str/BioGraphDebruijn.md) |  | [lib/bio/graph/bio\_graph\_debruijn.sml](../../../../lib/bio/graph/bio_graph_debruijn.sml) |

Compacted canonical de Bruijn sequence assembly graph builder over [`BioSeq`](../../bio/str/BioSeq.md)
and `lib/graph`: k-mer abundance filtering, maximal non-branching unitig
compaction, dead-end tip &amp; simple bubble popping, [`Graph.t`](../../graph/sig/GRAPH.md#type-t) export, and
direct [`BioGfa.graph`](../../bio-io/sig/BIO_GFA.md#type-graph) and [`BioFasta.record`](../../bio-io/sig/BIO_FASTA.md#type-record) contig emission.

## Contents

[Types](#types) &middot;
[Construction &amp; Export](#construction--export)

## Interface

<pre>
signature BIO_GRAPH_DEBRUIJN =
sig
  type <a href="#type-build_config">build_config</a> = {
    <a href="#fld-build_config.k">k</a> : int,
    <a href="#fld-build_config.minkmercount">minKmerCount</a> : int,
    <a href="#fld-build_config.prunetipslen">pruneTipsLen</a> : int option,
    <a href="#fld-build_config.popbubbles">popBubbles</a> : bool,
    <a href="#fld-build_config.limits">limits</a> : BioLimits.limits
  }
  type <a href="#type-unitig">unitig</a> = {
    <a href="#fld-unitig.id">id</a> : int,
    <a href="#fld-unitig.seq">seq</a> : BioSeq.seq,
    <a href="#fld-unitig.meandepth">meanDepth</a> : real
  }
  type <a href="#type-dbg">dbg</a>
  val <a href="#val-defaultconfig">defaultConfig</a> : int -&gt; build_config
  val <a href="#val-build">build</a> : build_config -&gt; BioSeq.seq list -&gt; dbg
  val <a href="#val-kof">kOf</a> : dbg -&gt; int
  val <a href="#val-unitigs">unitigs</a> : dbg -&gt; unitig vector
  val <a href="#val-tograph">toGraph</a> : dbg -&gt; (unitig, {<a href="#fld-tograph.overlaplen">overlapLen</a> : int}) Graph.t
  val <a href="#val-togfa">toGfa</a> : dbg -&gt; BioGfa.graph
  val <a href="#val-tofasta">toFasta</a> : dbg -&gt; BioFasta.record list
end
</pre>

## Types

### <a name="type-build_config"></a>`build_config`

```sml
type build_config = {
  k : int,
  minKmerCount : int,
  pruneTipsLen : int option,
  popBubbles : bool,
  limits : BioLimits.limits
}
```

Configuration for de Bruijn graph construction and cleaning.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-build_config.k"></a>`k` | `int` | Odd k-mer size in `3..31`. |
| <a name="fld-build_config.minkmercount"></a>`minKmerCount` | `int` | Discard low-abundance error k-mers below this count. |
| <a name="fld-build_config.prunetipslen"></a>`pruneTipsLen` | `int option` | Optional dead-end unitig tip removal threshold in bp. |
| <a name="fld-build_config.popbubbles"></a>`popBubbles` | `bool` | Collapse simple low-coverage parallel sequencing-error bubbles. |
| <a name="fld-build_config.limits"></a>`limits` | `BioLimits.limits` |  |

### <a name="type-unitig"></a>`unitig`

```sml
type unitig = {
  id : int,
  seq : BioSeq.seq,
  meanDepth : real
}
```

Compacted unitig node with k-mer sequence and mean k-mer coverage depth.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-unitig.id"></a>`id` | `int` |  |
| <a name="fld-unitig.seq"></a>`seq` | `BioSeq.seq` |  |
| <a name="fld-unitig.meandepth"></a>`meanDepth` | `real` |  |

### <a name="type-dbg"></a>`dbg`

```sml
type dbg
```

Immutable compacted canonical de Bruijn assembly graph.

## Construction &amp; Export

### <a name="val-defaultconfig"></a>`defaultConfig`

```sml
val defaultConfig : int -> build_config
```

`defaultConfig k` returns default de Bruijn build settings for odd `k` (`minKmerCount = 2`, tip pruning and bubble popping enabled).

### <a name="val-build"></a>`build`

```sml
val build : build_config -> BioSeq.seq list -> dbg
```

`build cfg seqs` builds and compacts a canonical de Bruijn graph from `seqs`.

**Raises** [`BioError.BioError`](../../bio/sig/BIO_ERROR.md#exn-bioerror) with `InvalidArgument` if `k` is even or outside `3..31`, or `LimitExceeded`.

### <a name="val-kof"></a>`kOf`

```sml
val kOf : dbg -> int
```

`kOf g` returns the k-mer length `k` of `g`.

### <a name="val-unitigs"></a>`unitigs`

```sml
val unitigs : dbg -> unitig vector
```

`unitigs g` returns all compacted maximal unitigs in `g`.

### <a name="val-tograph"></a>`toGraph`

```sml
val toGraph : dbg -> (unitig, {overlapLen : int}) Graph.t
```

`toGraph g` exports `g` as a directed `(unitig, {overlapLen : int}) Graph.t` for `lib/graph` analysis.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tograph.overlaplen"></a>`overlapLen` | `int` |  |

### <a name="val-togfa"></a>`toGfa`

```sml
val toGfa : dbg -> BioGfa.graph
```

`toGfa g` exports `g` as a valid GFA 1.0 [`BioGfa.graph`](../../bio-io/sig/BIO_GFA.md#type-graph) with `(k - 1)M` link overlaps and `KC:i` coverage tags.

### <a name="val-tofasta"></a>`toFasta`

```sml
val toFasta : dbg -> BioFasta.record list
```

`toFasta g` exports all unitigs of `g` as [`BioFasta.record`](../../bio-io/sig/BIO_FASTA.md#type-record) contigs.

---

<sub>Generated by runedoc from lib/bio/graph/bio\_graph\_debruijn\_sig.sml; do not edit.</sub>
