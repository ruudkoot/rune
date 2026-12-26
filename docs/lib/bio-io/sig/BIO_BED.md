# signature BIO_BED

[Bioinformatics I/O](../README.md) &rsaquo; Science and engineering &rsaquo; **BIO_BED**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 27 of 27 entries documented |
| Tests | not listed |
| Source | [lib/bio/io/bio\_bed\_sig.sml](../../../../lib/bio/io/bio_bed_sig.sml) |

## Synopsis

```sml
signature BIO_BED
structure BioBed :> BIO_BED
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BioBed`](../str/BioBed.md) |  | [lib/bio/io/bio\_bed.sml](../../../../lib/bio/io/bio_bed.sml) |

Pure-SML UCSC BED (BED3 through BED12), bedGraph, ENCODE narrowPeak, and
broadPeak streaming and Tabix/CSI-indexed reader/writer over 0-based
half-open [`BioCoord.region`](../../bio/sig/BIO_COORD.md#type-region) intervals.

## Contents

[Types](#types) &middot;
[Default Config](#default-config) &middot;
[BED3-12 I/O](#bed3-12-io) &middot;
[bedGraph, narrowPeak &amp; broadPeak](#bedgraph-narrowpeak--broadpeak) &middot;
[BED12 Expansion, Tabix Query &amp; BioInterval Bridge](#bed12-expansion-tabix-query--biointerval-bridge)

## Interface

<pre>
signature BIO_BED =
sig
  type <a href="#type-rgb">rgb</a> = {<a href="#fld-rgb.r">r</a> : int, <a href="#fld-rgb.g">g</a> : int, <a href="#fld-rgb.b">b</a> : int}
  type <a href="#type-block">block</a> = {
    <a href="#fld-block.relstart">relStart</a> : Int64.int,
    <a href="#fld-block.size">size</a> : Int64.int
  }
  type <a href="#type-record">record</a> = {
    <a href="#fld-record.region">region</a> : BioCoord.region,
    <a href="#fld-record.name">name</a> : string option,
    <a href="#fld-record.score">score</a> : real option,
    <a href="#fld-record.thickspan">thickSpan</a> : BioCoord.span option,
    <a href="#fld-record.itemrgb">itemRgb</a> : rgb option,
    <a href="#fld-record.blocks">blocks</a> : block list option,
    <a href="#fld-record.extrafields">extraFields</a> : string list
  }
  type <a href="#type-bedgraph_record">bedgraph_record</a> = {
    <a href="#fld-bedgraph_record.region">region</a> : BioCoord.region,
    <a href="#fld-bedgraph_record.value">value</a> : real
  }
  type <a href="#type-narrow_peak">narrow_peak</a> = {
    <a href="#fld-narrow_peak.region">region</a> : BioCoord.region,
    <a href="#fld-narrow_peak.name">name</a> : string,
    <a href="#fld-narrow_peak.score">score</a> : int,
    <a href="#fld-narrow_peak.signalvalue">signalValue</a> : real,
    <a href="#fld-narrow_peak.pvalue">pValue</a> : real,
    <a href="#fld-narrow_peak.qvalue">qValue</a> : real,
    <a href="#fld-narrow_peak.peakoffset">peakOffset</a> : Int64.int option
  }
  type <a href="#type-broad_peak">broad_peak</a> = {
    <a href="#fld-broad_peak.region">region</a> : BioCoord.region,
    <a href="#fld-broad_peak.name">name</a> : string,
    <a href="#fld-broad_peak.score">score</a> : int,
    <a href="#fld-broad_peak.signalvalue">signalValue</a> : real,
    <a href="#fld-broad_peak.pvalue">pValue</a> : real,
    <a href="#fld-broad_peak.qvalue">qValue</a> : real
  }
  type <a href="#type-read_config">read_config</a> = {
    <a href="#fld-read_config.mode">mode</a> : BioError.parse_mode,
    <a href="#fld-read_config.limits">limits</a> : BioLimits.limits
  }
  type <a href="#type-reader">reader</a>
  type <a href="#type-writer">writer</a>
  val <a href="#val-defaultreadconfig">defaultReadConfig</a> : read_config
  val <a href="#val-parse">parse</a> : read_config -&gt; string -&gt; record list
  val <a href="#val-format">format</a> : record list -&gt; string
  val <a href="#val-openreader">openReader</a> : read_config -&gt; ByteSource.source -&gt; reader
  val <a href="#val-nextrecord">nextRecord</a> : reader -&gt; record option
  val <a href="#val-closereader">closeReader</a> : reader -&gt; unit
  val <a href="#val-openwriter">openWriter</a> : ByteSink.sink -&gt; writer
  val <a href="#val-writerecord">writeRecord</a> : writer * record -&gt; unit
  val <a href="#val-closewriter">closeWriter</a> : writer -&gt; unit
  val <a href="#val-parsebedgraph">parseBedGraph</a> : read_config -&gt; string -&gt; bedgraph_record list
  val <a href="#val-formatbedgraph">formatBedGraph</a> : bedgraph_record list -&gt; string
  val <a href="#val-parsenarrowpeak">parseNarrowPeak</a> : read_config -&gt; string -&gt; narrow_peak list
  val <a href="#val-formatnarrowpeak">formatNarrowPeak</a> : narrow_peak list -&gt; string
  val <a href="#val-parsebroadpeak">parseBroadPeak</a> : read_config -&gt; string -&gt; broad_peak list
  val <a href="#val-formatbroadpeak">formatBroadPeak</a> : broad_peak list -&gt; string
  val <a href="#val-expandblocks">expandBlocks</a> : record -&gt; BioCoord.region list
  val <a href="#val-toentries">toEntries</a> : record list -&gt; record BioInterval.entry list
  val <a href="#val-querytabix">queryTabix</a> : read_config -&gt; {
    <a href="#fld-querytabix.source">source</a> : ByteSource.source,
    <a href="#fld-querytabix.index">index</a> : BioIndex.tbi,
    <a href="#fld-querytabix.region">region</a> : BioCoord.region
  } -&gt; record list
end
</pre>

## Types

### <a name="type-rgb"></a>`rgb`

```sml
type rgb = {r : int, g : int, b : int}
```

8-bit RGB display color stored in BED9+ `itemRgb`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rgb.r"></a>`r` | `int` |  |
| <a name="fld-rgb.g"></a>`g` | `int` |  |
| <a name="fld-rgb.b"></a>`b` | `int` |  |

### <a name="type-block"></a>`block`

```sml
type block = {
  relStart : Int64.int,
  size : Int64.int
}
```

Single sub-exon block within a BED12 record (`start` is 0-based relative to record start).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-block.relstart"></a>`relStart` | `Int64.int` |  |
| <a name="fld-block.size"></a>`size` | `Int64.int` |  |

### <a name="type-record"></a>`record`

```sml
type record = {
  region : BioCoord.region,
  name : string option,
  score : real option,
  thickSpan : BioCoord.span option,
  itemRgb : rgb option,
  blocks : block list option,
  extraFields : string list
}
```

General BED3 through BED12 record with optional extra columns.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-record.region"></a>`region` | `BioCoord.region` |  |
| <a name="fld-record.name"></a>`name` | `string option` |  |
| <a name="fld-record.score"></a>`score` | `real option` |  |
| <a name="fld-record.thickspan"></a>`thickSpan` | `BioCoord.span option` |  |
| <a name="fld-record.itemrgb"></a>`itemRgb` | `rgb option` |  |
| <a name="fld-record.blocks"></a>`blocks` | `block list option` |  |
| <a name="fld-record.extrafields"></a>`extraFields` | `string list` |  |

### <a name="type-bedgraph_record"></a>`bedgraph_record`

```sml
type bedgraph_record = {
  region : BioCoord.region,
  value : real
}
```

Quantitative bedGraph interval record.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bedgraph_record.region"></a>`region` | `BioCoord.region` |  |
| <a name="fld-bedgraph_record.value"></a>`value` | `real` |  |

### <a name="type-narrow_peak"></a>`narrow_peak`

```sml
type narrow_peak = {
  region : BioCoord.region,
  name : string,
  score : int,
  signalValue : real,
  pValue : real,
  qValue : real,
  peakOffset : Int64.int option
}
```

ENCODE narrowPeak (BED6+4) ChIP-seq / ATAC-seq peak record.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-narrow_peak.region"></a>`region` | `BioCoord.region` |  |
| <a name="fld-narrow_peak.name"></a>`name` | `string` |  |
| <a name="fld-narrow_peak.score"></a>`score` | `int` |  |
| <a name="fld-narrow_peak.signalvalue"></a>`signalValue` | `real` |  |
| <a name="fld-narrow_peak.pvalue"></a>`pValue` | `real` |  |
| <a name="fld-narrow_peak.qvalue"></a>`qValue` | `real` |  |
| <a name="fld-narrow_peak.peakoffset"></a>`peakOffset` | `Int64.int option` | 0-based offset of summit from `start`, or `NONE` for `-1`. |

### <a name="type-broad_peak"></a>`broad_peak`

```sml
type broad_peak = {
  region : BioCoord.region,
  name : string,
  score : int,
  signalValue : real,
  pValue : real,
  qValue : real
}
```

ENCODE broadPeak (BED6+3) record.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-broad_peak.region"></a>`region` | `BioCoord.region` |  |
| <a name="fld-broad_peak.name"></a>`name` | `string` |  |
| <a name="fld-broad_peak.score"></a>`score` | `int` |  |
| <a name="fld-broad_peak.signalvalue"></a>`signalValue` | `real` |  |
| <a name="fld-broad_peak.pvalue"></a>`pValue` | `real` |  |
| <a name="fld-broad_peak.qvalue"></a>`qValue` | `real` |  |

### <a name="type-read_config"></a>`read_config`

```sml
type read_config = {
  mode : BioError.parse_mode,
  limits : BioLimits.limits
}
```

Configuration for BED parsing.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-read_config.mode"></a>`mode` | `BioError.parse_mode` |  |
| <a name="fld-read_config.limits"></a>`limits` | `BioLimits.limits` |  |

### <a name="type-reader"></a>`reader`

```sml
type reader
```

Mutable O(1)-memory streaming BED reader (supports plain, GZIP, and BGZF).

### <a name="type-writer"></a>`writer`

```sml
type writer
```

Mutable O(1)-memory streaming BED writer.

## Default Config

### <a name="val-defaultreadconfig"></a>`defaultReadConfig`

```sml
val defaultReadConfig : read_config
```

Strict default BED read config with [`BioLimits.defaultLimits`](../../bio/sig/BIO_LIMITS.md#val-defaultlimits).

## BED3-12 I/O

### <a name="val-parse"></a>`parse`

```sml
val parse : read_config -> string -> record list
```

`parse cfg text` parses BED3-12 records from `text`, skipping `track`/`browser`/`#` headers.

**Raises** [`BioError.BioError`](../../bio/sig/BIO_ERROR.md#exn-bioerror) with `Format`, `Coordinate`, or `LimitExceeded`.

### <a name="val-format"></a>`format`

```sml
val format : record list -> string
```

`format recs` serializes `recs` as tab-delimited BED lines.

### <a name="val-openreader"></a>`openReader`

```sml
val openReader : read_config -> ByteSource.source -> reader
```

`openReader cfg src` opens a streaming BED reader over plain, GZIP, or BGZF `src`.

### <a name="val-nextrecord"></a>`nextRecord`

```sml
val nextRecord : reader -> record option
```

`nextRecord r` returns the next BED record, or `NONE` at EOF.

### <a name="val-closereader"></a>`closeReader`

```sml
val closeReader : reader -> unit
```

`closeReader r` closes `r` and its underlying [`ByteSource.source`](../../io/sig/BYTE_SOURCE.md#type-source).

### <a name="val-openwriter"></a>`openWriter`

```sml
val openWriter : ByteSink.sink -> writer
```

`openWriter sink` opens a streaming BED writer to `sink`.

### <a name="val-writerecord"></a>`writeRecord`

```sml
val writeRecord : writer * record -> unit
```

`writeRecord (w, item)` streams one BED record to `w`.

### <a name="val-closewriter"></a>`closeWriter`

```sml
val closeWriter : writer -> unit
```

`closeWriter w` flushes and closes `w`.

## bedGraph, narrowPeak &amp; broadPeak

### <a name="val-parsebedgraph"></a>`parseBedGraph`

```sml
val parseBedGraph : read_config -> string -> bedgraph_record list
```

`parseBedGraph cfg text` parses bedGraph signal intervals from `text`.

### <a name="val-formatbedgraph"></a>`formatBedGraph`

```sml
val formatBedGraph : bedgraph_record list -> string
```

`formatBedGraph recs` formats `recs` as 4-column tab-delimited bedGraph text.

### <a name="val-parsenarrowpeak"></a>`parseNarrowPeak`

```sml
val parseNarrowPeak : read_config -> string -> narrow_peak list
```

`parseNarrowPeak cfg text` parses ENCODE narrowPeak records from `text`.

### <a name="val-formatnarrowpeak"></a>`formatNarrowPeak`

```sml
val formatNarrowPeak : narrow_peak list -> string
```

`formatNarrowPeak recs` formats `recs` as 10-column narrowPeak text.

### <a name="val-parsebroadpeak"></a>`parseBroadPeak`

```sml
val parseBroadPeak : read_config -> string -> broad_peak list
```

`parseBroadPeak cfg text` parses ENCODE broadPeak records from `text`.

### <a name="val-formatbroadpeak"></a>`formatBroadPeak`

```sml
val formatBroadPeak : broad_peak list -> string
```

`formatBroadPeak recs` formats `recs` as 9-column broadPeak text.

## BED12 Expansion, Tabix Query &amp; BioInterval Bridge

### <a name="val-expandblocks"></a>`expandBlocks`

```sml
val expandBlocks : record -> BioCoord.region list
```

`expandBlocks item` expands a BED12 record's `blocks` into absolute genomic exon regions (or `[#region item]` if no blocks).

### <a name="val-toentries"></a>`toEntries`

```sml
val toEntries : record list -> record BioInterval.entry list
```

`toEntries recs` lifts BED records into [`BioInterval.entry`](../../bio/sig/BIO_INTERVAL.md#type-entry) values for interval algebra.

### <a name="val-querytabix"></a>`queryTabix`

```sml
val queryTabix : read_config -> {
  source : ByteSource.source,
  index : BioIndex.tbi,
  region : BioCoord.region
} -> record list
```

`queryTabix cfg {source, index, region}` performs an indexed BGZF+Tabix region query on a BED file.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-querytabix.source"></a>`source` | `ByteSource.source` |  |
| <a name="fld-querytabix.index"></a>`index` | `BioIndex.tbi` |  |
| <a name="fld-querytabix.region"></a>`region` | `BioCoord.region` |  |

---

<sub>Generated by runedoc from lib/bio/io/bio\_bed\_sig.sml; do not edit.</sub>
