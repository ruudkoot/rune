# signature BIO_PILEUP

[Bioinformatics](../README.md) &rsaquo; Science and engineering &rsaquo; **BIO_PILEUP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/bio/bio\_pileup\_sig.sml](../../../../lib/bio/bio_pileup_sig.sml) |

## Synopsis

```sml
signature BIO_PILEUP
structure BioPileup :> BIO_PILEUP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BioPileup`](../str/BioPileup.md) |  | [lib/bio/bio\_pileup.sml](../../../../lib/bio/bio_pileup.sml) |

Streaming alignment pileup engine over coordinate-sorted [`BioSam`](../str/BioSam.md), [`BioBam`](../str/BioBam.md),
and [`BioCram`](../str/BioCram.md) streams: per-locus base/quality/strand/indel columns, depth
histograms, consensus calling, and diploid Phred-scaled genotype likelihoods
(`GL`/`PL`) bridging directly to [`BioVcf`](../str/BioVcf.md).

## Contents

[Types](#types) &middot;
[Default Config &amp; Streaming Pileup](#default-config--streaming-pileup)

## Interface

<pre>
signature BIO_PILEUP =
sig
  type <a href="#type-base_call">base_call</a> = {
    <a href="#fld-base_call.base">base</a> : char option,
    <a href="#fld-base_call.qual">qual</a> : int,
    <a href="#fld-base_call.mapq">mapq</a> : int,
    <a href="#fld-base_call.strand">strand</a> : BioCoord.strand,
    <a href="#fld-base_call.isreadstart">isReadStart</a> : bool,
    <a href="#fld-base_call.isreadend">isReadEnd</a> : bool,
    <a href="#fld-base_call.indelafter">indelAfter</a> : string option
  }
  type <a href="#type-column">column</a> = {
    <a href="#fld-column.refid">refId</a> : int,
    <a href="#fld-column.chrom">chrom</a> : string,
    <a href="#fld-column.pos">pos</a> : BioCoord.pos,
    <a href="#fld-column.refbase">refBase</a> : char option,
    <a href="#fld-column.depth">depth</a> : int,
    <a href="#fld-column.calls">calls</a> : base_call vector
  }
  type <a href="#type-config">config</a> = {
    <a href="#fld-config.minmapq">minMapq</a> : int,
    <a href="#fld-config.minbasequal">minBaseQual</a> : int,
    <a href="#fld-config.excludeflags">excludeFlags</a> : Word16.word,
    <a href="#fld-config.maxdepth">maxDepth</a> : int,
    <a href="#fld-config.skipzerodepth">skipZeroDepth</a> : bool,
    <a href="#fld-config.reference">reference</a> : BioFasta.indexed option
  }
  type <a href="#type-locus_call">locus_call</a> = {
    <a href="#fld-locus_call.chrom">chrom</a> : string,
    <a href="#fld-locus_call.pos">pos</a> : BioCoord.pos,
    <a href="#fld-locus_call.refbase">refBase</a> : char,
    <a href="#fld-locus_call.altbases">altBases</a> : char list,
    <a href="#fld-locus_call.depth">depth</a> : int,
    <a href="#fld-locus_call.consensusbase">consensusBase</a> : char,
    <a href="#fld-locus_call.phredlikelihoods">phredLikelihoods</a> : int list,
    <a href="#fld-locus_call.qualphred">qualPhred</a> : real
  }
  type <a href="#type-depth_summary">depth_summary</a> = {
    <a href="#fld-depth_summary.region">region</a> : BioCoord.region,
    <a href="#fld-depth_summary.coveredbases">coveredBases</a> : Int64.int,
    <a href="#fld-depth_summary.totalbases">totalBases</a> : Int64.int,
    <a href="#fld-depth_summary.meandepth">meanDepth</a> : real,
    <a href="#fld-depth_summary.mediandepth">medianDepth</a> : real,
    <a href="#fld-depth_summary.maxdepth">maxDepth</a> : int,
    <a href="#fld-depth_summary.fractionatleast">fractionAtLeast</a> : (int * real) list
  }
  type <a href="#type-engine">engine</a>
  val <a href="#val-defaultconfig">defaultConfig</a> : config
  val <a href="#val-openengine">openEngine</a> : config -&gt; {
    <a href="#fld-openengine.header">header</a> : BioSam.header,
    <a href="#fld-openengine.nextrecord">nextRecord</a> : unit -&gt; BioSam.record option
  } -&gt; engine
  val <a href="#val-nextcolumn">nextColumn</a> : engine -&gt; column option
  val <a href="#val-calllocus">callLocus</a> : {<a href="#fld-calllocus.priorhet">priorHet</a> : real} -&gt; column -&gt; locus_call
  val <a href="#val-locuscalltovcf">locusCallToVcf</a> : BioVcf.header * string * locus_call -&gt; BioVcf.record
  val <a href="#val-summarizedepth">summarizeDepth</a> : {<a href="#fld-summarizedepth.thresholds">thresholds</a> : int list} -&gt; engine * BioCoord.region -&gt; depth_summary
end
</pre>

## Types

### <a name="type-base_call"></a>`base_call`

```sml
type base_call = {
  base : char option,
  qual : int,
  mapq : int,
  strand : BioCoord.strand,
  isReadStart : bool,
  isReadEnd : bool,
  indelAfter : string option
}
```

One aligned read observation at a genomic locus.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-base_call.base"></a>`base` | `char option` | `NONE` if spanned by a reference deletion (`*`). |
| <a name="fld-base_call.qual"></a>`qual` | `int` | Phred base quality (`0..93`). |
| <a name="fld-base_call.mapq"></a>`mapq` | `int` | Read mapping quality (`0..254`). |
| <a name="fld-base_call.strand"></a>`strand` | `BioCoord.strand` |  |
| <a name="fld-base_call.isreadstart"></a>`isReadStart` | `bool` |  |
| <a name="fld-base_call.isreadend"></a>`isReadEnd` | `bool` |  |
| <a name="fld-base_call.indelafter"></a>`indelAfter` | `string option` | `SOME "+AC"` for insertion or `SOME "-TT"` for deletion immediately after this base. |

### <a name="type-column"></a>`column`

```sml
type column = {
  refId : int,
  chrom : string,
  pos : BioCoord.pos,
  refBase : char option,
  depth : int,
  calls : base_call vector
}
```

Complete pileup column at a single reference locus.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-column.refid"></a>`refId` | `int` |  |
| <a name="fld-column.chrom"></a>`chrom` | `string` |  |
| <a name="fld-column.pos"></a>`pos` | `BioCoord.pos` |  |
| <a name="fld-column.refbase"></a>`refBase` | `char option` |  |
| <a name="fld-column.depth"></a>`depth` | `int` |  |
| <a name="fld-column.calls"></a>`calls` | `base_call vector` |  |

### <a name="type-config"></a>`config`

```sml
type config = {
  minMapq : int,
  minBaseQual : int,
  excludeFlags : Word16.word,
  maxDepth : int,
  skipZeroDepth : bool,
  reference : BioFasta.indexed option
}
```

Filtering and cap configuration for streaming pileup.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-config.minmapq"></a>`minMapq` | `int` |  |
| <a name="fld-config.minbasequal"></a>`minBaseQual` | `int` |  |
| <a name="fld-config.excludeflags"></a>`excludeFlags` | `Word16.word` | Default: unmapped \| secondary \| qcFail \| duplicate. |
| <a name="fld-config.maxdepth"></a>`maxDepth` | `int` | Cap active reads buffered per locus to keep memory O(maxDepth). |
| <a name="fld-config.skipzerodepth"></a>`skipZeroDepth` | `bool` |  |
| <a name="fld-config.reference"></a>`reference` | `BioFasta.indexed option` |  |

### <a name="type-locus_call"></a>`locus_call`

```sml
type locus_call = {
  chrom : string,
  pos : BioCoord.pos,
  refBase : char,
  altBases : char list,
  depth : int,
  consensusBase : char,
  phredLikelihoods : int list,
  qualPhred : real
}
```

Per-base diploid genotype likelihoods and consensus call at one pileup locus.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-locus_call.chrom"></a>`chrom` | `string` |  |
| <a name="fld-locus_call.pos"></a>`pos` | `BioCoord.pos` |  |
| <a name="fld-locus_call.refbase"></a>`refBase` | `char` |  |
| <a name="fld-locus_call.altbases"></a>`altBases` | `char list` |  |
| <a name="fld-locus_call.depth"></a>`depth` | `int` |  |
| <a name="fld-locus_call.consensusbase"></a>`consensusBase` | `char` |  |
| <a name="fld-locus_call.phredlikelihoods"></a>`phredLikelihoods` | `int list` | Phred-scaled `PL` normalized so minimum is `0`. |
| <a name="fld-locus_call.qualphred"></a>`qualPhred` | `real` |  |

### <a name="type-depth_summary"></a>`depth_summary`

```sml
type depth_summary = {
  region : BioCoord.region,
  coveredBases : Int64.int,
  totalBases : Int64.int,
  meanDepth : real,
  medianDepth : real,
  maxDepth : int,
  fractionAtLeast : (int * real) list
}
```

Depth and breadth-of-coverage summary across a target region or genome.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-depth_summary.region"></a>`region` | `BioCoord.region` |  |
| <a name="fld-depth_summary.coveredbases"></a>`coveredBases` | `Int64.int` |  |
| <a name="fld-depth_summary.totalbases"></a>`totalBases` | `Int64.int` |  |
| <a name="fld-depth_summary.meandepth"></a>`meanDepth` | `real` |  |
| <a name="fld-depth_summary.mediandepth"></a>`medianDepth` | `real` |  |
| <a name="fld-depth_summary.maxdepth"></a>`maxDepth` | `int` |  |
| <a name="fld-depth_summary.fractionatleast"></a>`fractionAtLeast` | `(int * real) list` | E.g., `[(1, 0.99), (10, 0.95), (30, 0.80)]`. |

### <a name="type-engine"></a>`engine`

```sml
type engine
```

Mutable O(maxDepth)-memory streaming pileup cursor over any coordinate-sorted record stream.

## Default Config &amp; Streaming Pileup

### <a name="val-defaultconfig"></a>`defaultConfig`

```sml
val defaultConfig : config
```

Default pileup config (`minMapq = 0`, `minBaseQual = 13`, `maxDepth = 8000`, `skipZeroDepth = true`).

### <a name="val-openengine"></a>`openEngine`

```sml
val openEngine : config -> {
  header : BioSam.header,
  nextRecord : unit -> BioSam.record option
} -> engine
```

`openEngine cfg {header, nextRecord}` creates a streaming pileup cursor over any coordinate-sorted alignment source.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-openengine.header"></a>`header` | `BioSam.header` |  |
| <a name="fld-openengine.nextrecord"></a>`nextRecord` | `unit -> BioSam.record option` |  |

### <a name="val-nextcolumn"></a>`nextColumn`

```sml
val nextColumn : engine -> column option
```

`nextColumn eng` advances and returns the next pileup [`column`](#type-column), or `NONE` at EOF.

**Raises** [`BioError.BioError`](../sig/BIO_ERROR.md#exn-bioerror) with `Format` if input records are not coordinate-sorted.

### <a name="val-calllocus"></a>`callLocus`

```sml
val callLocus : {priorHet : real} -> column -> locus_call
```

`callLocus {priorHet} col` computes exact diploid error-model genotype likelihoods (`PL`) and consensus call for `col`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-calllocus.priorhet"></a>`priorHet` | `real` |  |

### <a name="val-locuscalltovcf"></a>`locusCallToVcf`

```sml
val locusCallToVcf : BioVcf.header * string * locus_call -> BioVcf.record
```

`locusCallToVcf (hdr, sampleName, call)` converts a non-reference [`locus_call`](#type-locus_call) into a [`BioVcf.record`](../sig/BIO_VCF.md#type-record).

### <a name="val-summarizedepth"></a>`summarizeDepth`

```sml
val summarizeDepth : {thresholds : int list} -> engine * BioCoord.region -> depth_summary
```

`summarizeDepth {thresholds} (eng, region)` streams `eng` over `region` in bounded memory to compute [`depth_summary`](#type-depth_summary).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-summarizedepth.thresholds"></a>`thresholds` | `int list` |  |

---

<sub>Generated by runedoc from lib/bio/bio\_pileup\_sig.sml; do not edit.</sub>
