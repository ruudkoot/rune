# signature BIO_INTERVAL

[Bioinformatics](../README.md) &rsaquo; Science and engineering &rsaquo; **BIO_INTERVAL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 27 of 27 entries documented |
| Tests | not listed |
| Source | [lib/bio/bio\_interval\_sig.sml](../../../../lib/bio/bio_interval_sig.sml) |

## Synopsis

```sml
signature BIO_INTERVAL
structure BioInterval :> BIO_INTERVAL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BioInterval`](../str/BioInterval.md) |  | [lib/bio/bio\_interval.sml](../../../../lib/bio/bio_interval.sml) |

High-performance genomic interval indexing (Nested Containment Lists /
Augmented Interval Lists) and `bedtools` / Bioconductor `GenomicRanges`
interval set algebra over type-safe 64-bit [`BioCoord.region`](../sig/BIO_COORD.md#type-region) intervals.

## Contents

[Types](#types) &middot;
[Spatial Indexing](#spatial-indexing) &middot;
[bedtools / GenomicRanges Set Algebra](#bedtools--genomicranges-set-algebra)

## Interface

<pre>
signature BIO_INTERVAL =
sig
  type 'a <a href="#type-entry">entry</a> = {
    <a href="#fld-entry.region">region</a> : BioCoord.region,
    <a href="#fld-entry.data">data</a> : 'a
  }
  type 'a <a href="#type-index">index</a>
  type <a href="#type-genome_sizes">genome_sizes</a> = (string * Int64.int) list
  type <a href="#type-jaccard_stats">jaccard_stats</a> = {
    <a href="#fld-jaccard_stats.intersectionbases">intersectionBases</a> : IntInf.int,
    <a href="#fld-jaccard_stats.unionbases">unionBases</a> : IntInf.int,
    <a href="#fld-jaccard_stats.jaccard">jaccard</a> : real,
    <a href="#fld-jaccard_stats.nintersections">nIntersections</a> : int
  }
  type 'a <a href="#type-coverage_entry">coverage_entry</a> = {
    <a href="#fld-coverage_entry.region">region</a> : BioCoord.region,
    <a href="#fld-coverage_entry.data">data</a> : 'a,
    <a href="#fld-coverage_entry.overlapcount">overlapCount</a> : int,
    <a href="#fld-coverage_entry.coveredbases">coveredBases</a> : Int64.int,
    <a href="#fld-coverage_entry.length">length</a> : Int64.int,
    <a href="#fld-coverage_entry.fraction">fraction</a> : real
  }
  type ('a, 'b) <a href="#type-closest_hit">closest_hit</a> = {
    <a href="#fld-closest_hit.query">query</a> : 'a entry,
    <a href="#fld-closest_hit.target">target</a> : 'b entry,
    <a href="#fld-closest_hit.distance">distance</a> : Int64.int
  }
  val <a href="#val-empty">empty</a> : 'a index
  val <a href="#val-build">build</a> : 'a entry list -&gt; 'a index
  val <a href="#val-size">size</a> : 'a index -&gt; int
  val <a href="#val-chroms">chroms</a> : 'a index -&gt; string list
  val <a href="#val-query">query</a> : {<a href="#fld-query.strandaware">strandAware</a> : bool} -&gt; 'a index * BioCoord.region -&gt; 'a entry list
  val <a href="#val-countoverlaps">countOverlaps</a> : {<a href="#fld-countoverlaps.strandaware">strandAware</a> : bool} -&gt; 'a index * BioCoord.region -&gt; int
  val <a href="#val-nearest">nearest</a> : {<a href="#fld-nearest.strandaware">strandAware</a> : bool} -&gt; 'a index * BioCoord.region -&gt; ('a entry * Int64.int) option
  val <a href="#val-sort">sort</a> : 'a entry list -&gt; 'a entry list
  val <a href="#val-merge">merge</a> : {<a href="#fld-merge.maxdistance">maxDistance</a> : Int64.int, <a href="#fld-merge.strandaware">strandAware</a> : bool} -&gt; BioCoord.region list -&gt; BioCoord.region list
  val <a href="#val-cluster">cluster</a> : {<a href="#fld-cluster.maxdistance">maxDistance</a> : Int64.int, <a href="#fld-cluster.strandaware">strandAware</a> : bool} -&gt; 'a entry list -&gt; (int * 'a entry) list
  val <a href="#val-intersect">intersect</a> : {
    <a href="#fld-intersect.strandaware">strandAware</a> : bool,
    <a href="#fld-intersect.minoverlapfraca">minOverlapFracA</a> : real option,
    <a href="#fld-intersect.minoverlapfracb">minOverlapFracB</a> : real option
  } -&gt; 'a entry list * 'b entry list -&gt; {
    overlap : BioCoord.region,
    left : 'a entry,
    right : 'b entry
  } list
  val <a href="#val-subtract">subtract</a> : {<a href="#fld-subtract.strandaware">strandAware</a> : bool} -&gt; BioCoord.region list * BioCoord.region list -&gt; BioCoord.region list
  val <a href="#val-complement">complement</a> : genome_sizes * BioCoord.region list -&gt; BioCoord.region list
  val <a href="#val-closest">closest</a> : {<a href="#fld-closest.strandaware">strandAware</a> : bool, <a href="#fld-closest.ignoreoverlaps">ignoreOverlaps</a> : bool} -&gt; 'a entry list * 'b entry list -&gt; ('a, 'b) closest_hit list
  val <a href="#val-window">window</a> : {
    <a href="#fld-window.upstream">upstream</a> : Int64.int,
    <a href="#fld-window.downstream">downstream</a> : Int64.int,
    <a href="#fld-window.strandaware">strandAware</a> : bool
  } -&gt; 'a entry list * 'b entry list -&gt; ('a entry * 'b entry) list
  val <a href="#val-coverage">coverage</a> : {<a href="#fld-coverage.strandaware">strandAware</a> : bool} -&gt; 'a entry list * 'b entry list -&gt; 'a coverage_entry list
  val <a href="#val-jaccard">jaccard</a> : {<a href="#fld-jaccard.strandaware">strandAware</a> : bool} -&gt; BioCoord.region list * BioCoord.region list -&gt; jaccard_stats
  val <a href="#val-flank">flank</a> : {
    <a href="#fld-flank.sizes">sizes</a> : genome_sizes,
    <a href="#fld-flank.left">left</a> : Int64.int,
    <a href="#fld-flank.right">right</a> : Int64.int,
    <a href="#fld-flank.strandaware">strandAware</a> : bool
  } -&gt; BioCoord.region list -&gt; BioCoord.region list
  val <a href="#val-slop">slop</a> : {
    <a href="#fld-slop.sizes">sizes</a> : genome_sizes,
    <a href="#fld-slop.left">left</a> : Int64.int,
    <a href="#fld-slop.right">right</a> : Int64.int,
    <a href="#fld-slop.strandaware">strandAware</a> : bool
  } -&gt; BioCoord.region list -&gt; BioCoord.region list
  val <a href="#val-shift">shift</a> : {<a href="#fld-shift.sizes">sizes</a> : genome_sizes, <a href="#fld-shift.delta">delta</a> : Int64.int} -&gt; BioCoord.region list -&gt; BioCoord.region list
  val <a href="#val-tile">tile</a> : {<a href="#fld-tile.windowsize">windowSize</a> : Int64.int, <a href="#fld-tile.stepsize">stepSize</a> : Int64.int} -&gt; genome_sizes -&gt; BioCoord.region list
end
</pre>

## Types

### <a name="type-entry"></a>`entry`

```sml
type 'a entry = {
  region : BioCoord.region,
  data : 'a
}
```

A genomic region paired with an arbitrary payload `'a`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-entry.region"></a>`region` | `BioCoord.region` |  |
| <a name="fld-entry.data"></a>`data` | `'a` |  |

### <a name="type-index"></a>`index`

```sml
type 'a index
```

Immutable per-chromosome Nested Containment List / AIList spatial index for O(log n + k) overlap queries.

### <a name="type-genome_sizes"></a>`genome_sizes`

```sml
type genome_sizes = (string * Int64.int) list
```

Reference genome chromosome lengths dictionary used by [`complement`](#val-complement), [`flank`](#val-flank), [`slop`](#val-slop), and [`tile`](#val-tile).

### <a name="type-jaccard_stats"></a>`jaccard_stats`

```sml
type jaccard_stats = {
  intersectionBases : IntInf.int,
  unionBases : IntInf.int,
  jaccard : real,
  nIntersections : int
}
```

Summary statistics produced by [`jaccard`](#val-jaccard).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-jaccard_stats.intersectionbases"></a>`intersectionBases` | `IntInf.int` |  |
| <a name="fld-jaccard_stats.unionbases"></a>`unionBases` | `IntInf.int` |  |
| <a name="fld-jaccard_stats.jaccard"></a>`jaccard` | `real` |  |
| <a name="fld-jaccard_stats.nintersections"></a>`nIntersections` | `int` |  |

### <a name="type-coverage_entry"></a>`coverage_entry`

```sml
type 'a coverage_entry = {
  region : BioCoord.region,
  data : 'a,
  overlapCount : int,
  coveredBases : Int64.int,
  length : Int64.int,
  fraction : real
}
```

Per-interval coverage summary produced by [`coverage`](#val-coverage).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-coverage_entry.region"></a>`region` | `BioCoord.region` |  |
| <a name="fld-coverage_entry.data"></a>`data` | `'a` |  |
| <a name="fld-coverage_entry.overlapcount"></a>`overlapCount` | `int` |  |
| <a name="fld-coverage_entry.coveredbases"></a>`coveredBases` | `Int64.int` |  |
| <a name="fld-coverage_entry.length"></a>`length` | `Int64.int` |  |
| <a name="fld-coverage_entry.fraction"></a>`fraction` | `real` |  |

### <a name="type-closest_hit"></a>`closest_hit`

```sml
type ('a, 'b) closest_hit = {
  query : 'a entry,
  target : 'b entry,
  distance : Int64.int
}
```

Nearest-neighbor result produced by [`closest`](#val-closest).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-closest_hit.query"></a>`query` | `'a entry` |  |
| <a name="fld-closest_hit.target"></a>`target` | `'b entry` |  |
| <a name="fld-closest_hit.distance"></a>`distance` | `Int64.int` | `0` for overlapping/adjacent intervals; signed when requested. |

## Spatial Indexing

### <a name="val-empty"></a>`empty`

```sml
val empty : 'a index
```

[`empty`](#val-empty) is an empty interval index.

### <a name="val-build"></a>`build`

```sml
val build : 'a entry list -> 'a index
```

`build entries` builds a per-chromosome NCList/AIList index from `entries`.

### <a name="val-size"></a>`size`

```sml
val size : 'a index -> int
```

`size idx` returns the total number of indexed intervals.

### <a name="val-chroms"></a>`chroms`

```sml
val chroms : 'a index -> string list
```

`chroms idx` returns the sorted list of chromosome names present in `idx`.

### <a name="val-query"></a>`query`

```sml
val query : {strandAware : bool} -> 'a index * BioCoord.region -> 'a entry list
```

`query {strandAware} (idx, reg)` returns all entries in `idx` overlapping `reg` in coordinate order.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-query.strandaware"></a>`strandAware` | `bool` |  |

### <a name="val-countoverlaps"></a>`countOverlaps`

```sml
val countOverlaps : {strandAware : bool} -> 'a index * BioCoord.region -> int
```

`countOverlaps {strandAware} (idx, reg)` counts overlaps with `reg` without allocating a result list.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-countoverlaps.strandaware"></a>`strandAware` | `bool` |  |

### <a name="val-nearest"></a>`nearest`

```sml
val nearest : {strandAware : bool} -> 'a index * BioCoord.region -> ('a entry * Int64.int) option
```

`nearest {strandAware} (idx, reg)` returns the closest entry on the same chromosome and its gap distance, or `NONE`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nearest.strandaware"></a>`strandAware` | `bool` |  |

## bedtools / GenomicRanges Set Algebra

### <a name="val-sort"></a>`sort`

```sml
val sort : 'a entry list -> 'a entry list
```

`sort entries` sorts `entries` deterministically by [`BioCoord.compareRegion`](../sig/BIO_COORD.md#val-compareregion).

### <a name="val-merge"></a>`merge`

```sml
val merge : {maxDistance : Int64.int, strandAware : bool} -> BioCoord.region list -> BioCoord.region list
```

`merge {maxDistance, strandAware} regs` merges overlapping or within-`maxDistance` intervals.

**Raises** [`BioError.BioError`](../sig/BIO_ERROR.md#exn-bioerror) with `InvalidArgument` if `maxDistance < 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-merge.maxdistance"></a>`maxDistance` | `Int64.int` |  |
| <a name="fld-merge.strandaware"></a>`strandAware` | `bool` |  |

### <a name="val-cluster"></a>`cluster`

```sml
val cluster : {maxDistance : Int64.int, strandAware : bool} -> 'a entry list -> (int * 'a entry) list
```

`cluster {maxDistance, strandAware} entries` assigns 1-based cluster IDs to entries within `maxDistance`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cluster.maxdistance"></a>`maxDistance` | `Int64.int` |  |
| <a name="fld-cluster.strandaware"></a>`strandAware` | `bool` |  |

### <a name="val-intersect"></a>`intersect`

```sml
val intersect : {
  strandAware : bool,
  minOverlapFracA : real option,
  minOverlapFracB : real option
} -> 'a entry list * 'b entry list -> {
  overlap : BioCoord.region,
  left : 'a entry,
  right : 'b entry
} list
```

`intersect {strandAware, minOverlapFracA, minOverlapFracB} (a, b)` computes all overlapping region intersections.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-intersect.strandaware"></a>`strandAware` | `bool` |  |
| <a name="fld-intersect.minoverlapfraca"></a>`minOverlapFracA` | `real option` |  |
| <a name="fld-intersect.minoverlapfracb"></a>`minOverlapFracB` | `real option` |  |

### <a name="val-subtract"></a>`subtract`

```sml
val subtract : {strandAware : bool} -> BioCoord.region list * BioCoord.region list -> BioCoord.region list
```

`subtract {strandAware} (a, b)` removes every base covered by `b` from each interval of `a`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-subtract.strandaware"></a>`strandAware` | `bool` |  |

### <a name="val-complement"></a>`complement`

```sml
val complement : genome_sizes * BioCoord.region list -> BioCoord.region list
```

`complement (sizes, regs)` returns all intervals in `sizes` not covered by `regs`.

### <a name="val-closest"></a>`closest`

```sml
val closest : {strandAware : bool, ignoreOverlaps : bool} -> 'a entry list * 'b entry list -> ('a, 'b) closest_hit list
```

`closest {strandAware, ignoreOverlaps} (a, b)` finds the closest `b` interval(s) for each `a`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-closest.strandaware"></a>`strandAware` | `bool` |  |
| <a name="fld-closest.ignoreoverlaps"></a>`ignoreOverlaps` | `bool` |  |

### <a name="val-window"></a>`window`

```sml
val window : {
  upstream : Int64.int,
  downstream : Int64.int,
  strandAware : bool
} -> 'a entry list * 'b entry list -> ('a entry * 'b entry) list
```

`window {upstream, downstream, strandAware} (a, b)` returns all `(a, b)` pairs within `(upstream, downstream)` bp.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-window.upstream"></a>`upstream` | `Int64.int` |  |
| <a name="fld-window.downstream"></a>`downstream` | `Int64.int` |  |
| <a name="fld-window.strandaware"></a>`strandAware` | `bool` |  |

### <a name="val-coverage"></a>`coverage`

```sml
val coverage : {strandAware : bool} -> 'a entry list * 'b entry list -> 'a coverage_entry list
```

`coverage {strandAware} (a, b)` computes per-interval overlap counts and base-level coverage depth of `a` by `b`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-coverage.strandaware"></a>`strandAware` | `bool` |  |

### <a name="val-jaccard"></a>`jaccard`

```sml
val jaccard : {strandAware : bool} -> BioCoord.region list * BioCoord.region list -> jaccard_stats
```

`jaccard {strandAware} (a, b)` computes exact nucleotide Jaccard similarity between two interval sets.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-jaccard.strandaware"></a>`strandAware` | `bool` |  |

### <a name="val-flank"></a>`flank`

```sml
val flank : {
  sizes : genome_sizes,
  left : Int64.int,
  right : Int64.int,
  strandAware : bool
} -> BioCoord.region list -> BioCoord.region list
```

`flank {sizes, left, right, strandAware} regs` computes upstream/downstream flanking regions clamped to chromosome bounds.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-flank.sizes"></a>`sizes` | `genome_sizes` |  |
| <a name="fld-flank.left"></a>`left` | `Int64.int` |  |
| <a name="fld-flank.right"></a>`right` | `Int64.int` |  |
| <a name="fld-flank.strandaware"></a>`strandAware` | `bool` |  |

### <a name="val-slop"></a>`slop`

```sml
val slop : {
  sizes : genome_sizes,
  left : Int64.int,
  right : Int64.int,
  strandAware : bool
} -> BioCoord.region list -> BioCoord.region list
```

`slop {sizes, left, right, strandAware} regs` expands intervals by `(left, right)` bp clamped to `sizes`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-slop.sizes"></a>`sizes` | `genome_sizes` |  |
| <a name="fld-slop.left"></a>`left` | `Int64.int` |  |
| <a name="fld-slop.right"></a>`right` | `Int64.int` |  |
| <a name="fld-slop.strandaware"></a>`strandAware` | `bool` |  |

### <a name="val-shift"></a>`shift`

```sml
val shift : {sizes : genome_sizes, delta : Int64.int} -> BioCoord.region list -> BioCoord.region list
```

`shift {sizes, delta} regs` shifts intervals by signed `delta` bp clamped to `sizes`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-shift.sizes"></a>`sizes` | `genome_sizes` |  |
| <a name="fld-shift.delta"></a>`delta` | `Int64.int` |  |

### <a name="val-tile"></a>`tile`

```sml
val tile : {windowSize : Int64.int, stepSize : Int64.int} -> genome_sizes -> BioCoord.region list
```

`tile {windowSize, stepSize} sizes` partitions chromosomes into fixed or sliding genomic windows.

**Raises** [`BioError.BioError`](../sig/BIO_ERROR.md#exn-bioerror) with `InvalidArgument` if `windowSize <= 0` or `stepSize <= 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tile.windowsize"></a>`windowSize` | `Int64.int` |  |
| <a name="fld-tile.stepsize"></a>`stepSize` | `Int64.int` |  |

---

<sub>Generated by runedoc from lib/bio/bio\_interval\_sig.sml; do not edit.</sub>
