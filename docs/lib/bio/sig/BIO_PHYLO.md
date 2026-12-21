# signature BIO_PHYLO

[Bioinformatics](../README.md) &rsaquo; Science and engineering &rsaquo; **BIO_PHYLO**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 28 of 28 entries documented |
| Tests | not listed |
| Source | [lib/bio/bio\_phylo\_sig.sml](../../../../lib/bio/bio_phylo_sig.sml) |

## Synopsis

```sml
signature BIO_PHYLO
structure BioPhylo :> BIO_PHYLO
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BioPhylo`](../str/BioPhylo.md) |  | [lib/bio/bio\_phylo.sml](../../../../lib/bio/bio_phylo.sml) |

Phylogenetic tree data model, Newick (including NHX and BEAST/FigTree
extended comments) and NEXUS (`TAXA`, `TREES`, `CHARACTERS`, `DATA`,
`DISTANCES`) codecs, and exact tree algebra: rooting, midpoint rooting,
O(1) Euler-tour LCA, patristic distances, splits, Robinson-Foulds distance,
pruning, ladderization, and consensus trees.

## Contents

[Types](#types) &middot;
[Newick &amp; NEXUS Codecs](#newick--nexus-codecs) &middot;
[Tree Queries, Rooting &amp; Manipulation](#tree-queries-rooting--manipulation) &middot;
[Splits, Robinson-Foulds &amp; Consensus](#splits-robinson-foulds--consensus)

## Interface

<pre>
signature BIO_PHYLO =
sig
  type <a href="#type-node_meta">node_meta</a> = (string * string) list
  datatype <a href="#type-node">node</a> = <a href="#con-node">Node</a> of {
    <a href="#fld-node.id">id</a> : int,
    <a href="#fld-node.name">name</a> : string option,
    <a href="#fld-node.branchlength">branchLength</a> : real option,
    <a href="#fld-node.support">support</a> : real option,
    <a href="#fld-node.meta">meta</a> : node_meta,
    <a href="#fld-node.children">children</a> : node list
  }
  type <a href="#type-tree">tree</a> = {
    <a href="#fld-tree.name">name</a> : string option,
    <a href="#fld-tree.rooted">rooted</a> : bool,
    <a href="#fld-tree.root">root</a> : node
  }
  type <a href="#type-nexus_doc">nexus_doc</a> = {
    <a href="#fld-nexus_doc.taxa">taxa</a> : string vector,
    <a href="#fld-nexus_doc.trees">trees</a> : tree list,
    <a href="#fld-nexus_doc.characters">characters</a> : BioMsa.msa option,
    <a href="#fld-nexus_doc.distances">distances</a> : {labels : string vector, matrix : LinAlg.mat} option
  }
  type <a href="#type-split">split</a> = {
    <a href="#fld-split.taxa">taxa</a> : string vector,
    <a href="#fld-split.sidea">sideA</a> : bool vector,
    <a href="#fld-split.branchlength">branchLength</a> : real option
  }
  type <a href="#type-rf_distance">rf_distance</a> = {
    <a href="#fld-rf_distance.rf">rf</a> : int,
    <a href="#fld-rf_distance.maxrf">maxRf</a> : int,
    <a href="#fld-rf_distance.normalizedrf">normalizedRf</a> : real,
    <a href="#fld-rf_distance.weightedrf">weightedRf</a> : real
  }
  datatype <a href="#type-consensus_rule">consensus_rule</a> =
      <a href="#con-strictconsensus">StrictConsensus</a>
    | <a href="#con-majorityrule">MajorityRule</a>
    | <a href="#con-extendedmajorityrule">ExtendedMajorityRule</a>
    | <a href="#con-thresholdconsensus">ThresholdConsensus</a> of real
  type <a href="#type-lca_index">lca_index</a>
  val <a href="#val-parsenewick">parseNewick</a> : BioLimits.limits -&gt; string -&gt; tree
  val <a href="#val-parsenewickmany">parseNewickMany</a> : BioLimits.limits -&gt; string -&gt; tree list
  val <a href="#val-formatnewick">formatNewick</a> : {<a href="#fld-formatnewick.includemeta">includeMeta</a> : bool, <a href="#fld-formatnewick.precision">precision</a> : int} -&gt; tree -&gt; string
  val <a href="#val-parsenexus">parseNexus</a> : BioLimits.limits -&gt; string -&gt; nexus_doc
  val <a href="#val-formatnexus">formatNexus</a> : nexus_doc -&gt; string
  val <a href="#val-leafnames">leafNames</a> : tree -&gt; string list
  val <a href="#val-nodecount">nodeCount</a> : tree -&gt; int
  val <a href="#val-totalbranchlength">totalBranchLength</a> : tree -&gt; real
  val <a href="#val-buildlca">buildLca</a> : tree -&gt; lca_index
  val <a href="#val-lca">lca</a> : lca_index * string * string -&gt; int
  val <a href="#val-patristicdistance">patristicDistance</a> : tree * string * string -&gt; real
  val <a href="#val-patristicmatrix">patristicMatrix</a> : tree -&gt; {<a href="#fld-patristicmatrix.labels">labels</a> : string vector, <a href="#fld-patristicmatrix.matrix">matrix</a> : LinAlg.mat}
  val <a href="#val-rerootoutgroup">rerootOutgroup</a> : tree * string -&gt; tree
  val <a href="#val-rerootmidpoint">rerootMidpoint</a> : tree -&gt; tree
  val <a href="#val-pruneleaves">pruneLeaves</a> : tree * string list -&gt; tree
  val <a href="#val-extractclade">extractClade</a> : tree * int -&gt; tree
  val <a href="#val-ladderize">ladderize</a> : {<a href="#fld-ladderize.ascending">ascending</a> : bool} -&gt; tree -&gt; tree
  val <a href="#val-splits">splits</a> : tree -&gt; split list
  val <a href="#val-robinsonfoulds">robinsonFoulds</a> : tree * tree -&gt; rf_distance
  val <a href="#val-consensus">consensus</a> : consensus_rule -&gt; tree list -&gt; tree
end
</pre>

## Types

### <a name="type-node_meta"></a>`node_meta`

```sml
type node_meta = (string * string) list
```

Key-value metadata parsed from NHX (`[&&NHX:k=v]`) or BEAST (`[&k=v,...]`) node comments.

### <a name="type-node"></a>`node`

```sml
datatype node = Node of {
  id : int,
  name : string option,
  branchLength : real option,
  support : real option,
  meta : node_meta,
  children : node list
}
```

Immutable phylogenetic tree node with optional label, branch length, support value, and metadata.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-node"></a>`Node` | `{ id : int, name : string option, branchLength : real option, support : real option, meta : node_meta, children : node list }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-node.id"></a>`id` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-node.name"></a>`name` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-node.branchlength"></a>`branchLength` | `real option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-node.support"></a>`support` | `real option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-node.meta"></a>`meta` | `node_meta` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-node.children"></a>`children` | `node list` |  |

### <a name="type-tree"></a>`tree`

```sml
type tree = {
  name : string option,
  rooted : bool,
  root : node
}
```

Named phylogenetic tree distinguishing rooted vs unrooted interpretation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tree.name"></a>`name` | `string option` |  |
| <a name="fld-tree.rooted"></a>`rooted` | `bool` |  |
| <a name="fld-tree.root"></a>`root` | `node` |  |

### <a name="type-nexus_doc"></a>`nexus_doc`

```sml
type nexus_doc = {
  taxa : string vector,
  trees : tree list,
  characters : BioMsa.msa option,
  distances : {labels : string vector, matrix : LinAlg.mat} option
}
```

Parsed NEXUS file containing taxa, trees, optional alignment matrix, and optional distance matrix.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nexus_doc.taxa"></a>`taxa` | `string vector` |  |
| <a name="fld-nexus_doc.trees"></a>`trees` | `tree list` |  |
| <a name="fld-nexus_doc.characters"></a>`characters` | `BioMsa.msa option` |  |
| <a name="fld-nexus_doc.distances"></a>`distances` | `{labels : string vector, matrix : LinAlg.mat} option` |  |

### <a name="type-split"></a>`split`

```sml
type split = {
  taxa : string vector,
  sideA : bool vector,
  branchLength : real option
}
```

Bipartition / clade split over a canonical leaf ordering.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-split.taxa"></a>`taxa` | `string vector` |  |
| <a name="fld-split.sidea"></a>`sideA` | `bool vector` |  |
| <a name="fld-split.branchlength"></a>`branchLength` | `real option` |  |

### <a name="type-rf_distance"></a>`rf_distance`

```sml
type rf_distance = {
  rf : int,
  maxRf : int,
  normalizedRf : real,
  weightedRf : real
}
```

Robinson-Foulds and branch-score tree comparison metrics.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rf_distance.rf"></a>`rf` | `int` | Unweighted symmetric difference of non-trivial splits. |
| <a name="fld-rf_distance.maxrf"></a>`maxRf` | `int` | Maximum possible RF for the shared leaf set. |
| <a name="fld-rf_distance.normalizedrf"></a>`normalizedRf` | `real` | `rf / maxRf` in `[0.0, 1.0]`. |
| <a name="fld-rf_distance.weightedrf"></a>`weightedRf` | `real` | Sum of absolute branch-length differences across all splits. |

### <a name="type-consensus_rule"></a>`consensus_rule`

```sml
datatype consensus_rule =
    StrictConsensus
  | MajorityRule
  | ExtendedMajorityRule
  | ThresholdConsensus of real
```

Consensus tree rule across a bootstrap or posterior tree collection.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-strictconsensus"></a>`StrictConsensus` |  | Splits present in 100% of trees. |
| <a name="con-majorityrule"></a>`MajorityRule` |  | Splits present in `> 50%` of trees. |
| <a name="con-extendedmajorityrule"></a>`ExtendedMajorityRule` |  | Greedy compatible splits down to any frequency. |
| <a name="con-thresholdconsensus"></a>`ThresholdConsensus` | `real` | Splits with frequency `>= p` in `(0.5, 1.0]`. |

### <a name="type-lca_index"></a>`lca_index`

```sml
type lca_index
```

Precomputed O(1) lowest-common-ancestor lookup index for a tree.

## Newick &amp; NEXUS Codecs

### <a name="val-parsenewick"></a>`parseNewick`

```sml
val parseNewick : BioLimits.limits -> string -> tree
```

`parseNewick lim text` parses a single Newick tree (supporting quoted names, branch lengths, support labels, NHX, and BEAST comments).

**Raises** [`BioError.BioError`](../sig/BIO_ERROR.md#exn-bioerror) with `Format` or `LimitExceeded`.

### <a name="val-parsenewickmany"></a>`parseNewickMany`

```sml
val parseNewickMany : BioLimits.limits -> string -> tree list
```

`parseNewickMany lim text` parses one or more semicolon-terminated Newick trees from `text`.

### <a name="val-formatnewick"></a>`formatNewick`

```sml
val formatNewick : {includeMeta : bool, precision : int} -> tree -> string
```

`formatNewick {includeMeta, precision} t` serializes `t` into canonical Newick syntax.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-formatnewick.includemeta"></a>`includeMeta` | `bool` |  |
| <a name="fld-formatnewick.precision"></a>`precision` | `int` |  |

### <a name="val-parsenexus"></a>`parseNexus`

```sml
val parseNexus : BioLimits.limits -> string -> nexus_doc
```

`parseNexus lim text` parses a `#NEXUS` file (`TAXA`, `TREES` \+ `TRANSLATE`, `CHARACTERS`/`DATA`, `DISTANCES`).

**Raises** [`BioError.BioError`](../sig/BIO_ERROR.md#exn-bioerror) with `Format` or `LimitExceeded`.

### <a name="val-formatnexus"></a>`formatNexus`

```sml
val formatNexus : nexus_doc -> string
```

`formatNexus doc` serializes `doc` into valid `#NEXUS` format.

## Tree Queries, Rooting &amp; Manipulation

### <a name="val-leafnames"></a>`leafNames`

```sml
val leafNames : tree -> string list
```

`leafNames t` returns all tip/leaf labels in left-to-right pre-order.

### <a name="val-nodecount"></a>`nodeCount`

```sml
val nodeCount : tree -> int
```

`nodeCount t` returns total nodes (internal + leaves) in `t`.

### <a name="val-totalbranchlength"></a>`totalBranchLength`

```sml
val totalBranchLength : tree -> real
```

`totalBranchLength t` returns the sum of all branch lengths in `t`.

### <a name="val-buildlca"></a>`buildLca`

```sml
val buildLca : tree -> lca_index
```

`buildLca t` preprocesses `t` for O(1) lowest-common-ancestor queries.

### <a name="val-lca"></a>`lca`

```sml
val lca : lca_index * string * string -> int
```

`lca (idx, leafA, leafB)` returns the node ID of the lowest common ancestor of `leafA` and `leafB`.

**Raises** [`BioError.BioError`](../sig/BIO_ERROR.md#exn-bioerror) with `InvalidArgument` if either leaf is absent.

### <a name="val-patristicdistance"></a>`patristicDistance`

```sml
val patristicDistance : tree * string * string -> real
```

`patristicDistance (t, leafA, leafB)` computes the branch-length path distance between `leafA` and `leafB`.

### <a name="val-patristicmatrix"></a>`patristicMatrix`

```sml
val patristicMatrix : tree -> {labels : string vector, matrix : LinAlg.mat}
```

`patristicMatrix t` computes the full symmetric pairwise patristic distance matrix over `leafNames t`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-patristicmatrix.labels"></a>`labels` | `string vector` |  |
| <a name="fld-patristicmatrix.matrix"></a>`matrix` | `LinAlg.mat` |  |

### <a name="val-rerootoutgroup"></a>`rerootOutgroup`

```sml
val rerootOutgroup : tree * string -> tree
```

`rerootOutgroup (t, outgroupLeaf)` reroots `t` on the branch leading to `outgroupLeaf`.

### <a name="val-rerootmidpoint"></a>`rerootMidpoint`

```sml
val rerootMidpoint : tree -> tree
```

`rerootMidpoint t` reroots `t` at the midpoint of its longest tip-to-tip path.

### <a name="val-pruneleaves"></a>`pruneLeaves`

```sml
val pruneLeaves : tree * string list -> tree
```

`pruneLeaves (t, keepLeaves)` induces the minimal subtree connecting `keepLeaves`, suppressing degree-2 nodes and summing collapsed branch lengths.

### <a name="val-extractclade"></a>`extractClade`

```sml
val extractClade : tree * int -> tree
```

`extractClade (t, nodeId)` extracts the rooted subtree descending from `nodeId`.

### <a name="val-ladderize"></a>`ladderize`

```sml
val ladderize : {ascending : bool} -> tree -> tree
```

`ladderize {ascending} t` reorders sibling subtrees by descending or ascending clade leaf count.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ladderize.ascending"></a>`ascending` | `bool` |  |

## Splits, Robinson-Foulds &amp; Consensus

### <a name="val-splits"></a>`splits`

```sml
val splits : tree -> split list
```

`splits t` extracts all canonical bipartitions (unrooted) or clades (rooted) of `t`.

### <a name="val-robinsonfoulds"></a>`robinsonFoulds`

```sml
val robinsonFoulds : tree * tree -> rf_distance
```

`robinsonFoulds (t1, t2)` computes unweighted, normalized, and weighted Robinson-Foulds distance between trees over identical leaf sets.

**Raises** [`BioError.BioError`](../sig/BIO_ERROR.md#exn-bioerror) with `InvalidArgument` if leaf sets differ.

### <a name="val-consensus"></a>`consensus`

```sml
val consensus : consensus_rule -> tree list -> tree
```

`consensus rule trees` computes the strict, majority-rule, extended majority-rule, or threshold consensus tree with split support values.

**Raises** [`BioError.BioError`](../sig/BIO_ERROR.md#exn-bioerror) with `InvalidArgument` if `trees` is empty or leaf sets differ.

---

<sub>Generated by runedoc from lib/bio/bio\_phylo\_sig.sml; do not edit.</sub>
