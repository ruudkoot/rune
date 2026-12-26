# signature BIO_BAM

[Bioinformatics I/O](../README.md) &rsaquo; Science and engineering &rsaquo; **BIO_BAM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 24 of 24 entries documented |
| Tests | not listed |
| Source | [lib/bio/io/bio\_bam\_sig.sml](../../../../lib/bio/io/bio_bam_sig.sml) |

## Synopsis

```sml
signature BIO_BAM
structure BioBam :> BIO_BAM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BioBam`](../str/BioBam.md) |  | [lib/bio/io/bio\_bam.sml](../../../../lib/bio/io/bio_bam.sml) |

Pure-SML SAMv1 Binary Alignment/Map (BAM) reader, writer, `.bai`/`.csi`
random-access query engine, on-the-fly index builder, and [`flagstat`](#type-flagstat) /
[`idxstats`](#val-idxstats) QC summaries over [`BioBgzf`](../str/BioBgzf.md) and [`BioSam`](../str/BioSam.md).

## Contents

[Types](#types) &middot;
[Default Configs](#default-configs) &middot;
[Streaming &amp; Random-Access BAM Reading](#streaming--random-access-bam-reading) &middot;
[Streaming BAM Writing &amp; Index Building](#streaming-bam-writing--index-building) &middot;
[QC &amp; Index Summaries](#qc--index-summaries)

## Interface

<pre>
signature BIO_BAM =
sig
  type <a href="#type-read_config">read_config</a> = {
    <a href="#fld-read_config.mode">mode</a> : BioError.parse_mode,
    <a href="#fld-read_config.limits">limits</a> : BioLimits.limits
  }
  datatype <a href="#type-write_index">write_index</a> =
      <a href="#con-writeindexnone">WriteIndexNone</a>
    | <a href="#con-writeindexbai">WriteIndexBai</a>
    | <a href="#con-writeindexcsi">WriteIndexCsi</a> of {<a href="#fld-writeindexcsi.minshift">minShift</a> : int, <a href="#fld-writeindexcsi.depth">depth</a> : int}
  type <a href="#type-write_config">write_config</a> = {
    <a href="#fld-write_config.level">level</a> : Deflate.level,
    <a href="#fld-write_config.index">index</a> : write_index
  }
  datatype <a href="#type-built_index">built_index</a> =
      <a href="#con-builtnone">BuiltNone</a>
    | <a href="#con-builtbai">BuiltBai</a> of BioIndex.bai
    | <a href="#con-builtcsi">BuiltCsi</a> of BioIndex.csi
  datatype <a href="#type-index_handle">index_handle</a> =
      <a href="#con-baiindex">BaiIndex</a> of BioIndex.bai
    | <a href="#con-csiindex">CsiIndex</a> of BioIndex.csi
  type <a href="#type-flagstat">flagstat</a> = {
    <a href="#fld-flagstat.total">total</a> : IntInf.int,
    <a href="#fld-flagstat.primary">primary</a> : IntInf.int,
    <a href="#fld-flagstat.secondary">secondary</a> : IntInf.int,
    <a href="#fld-flagstat.supplementary">supplementary</a> : IntInf.int,
    <a href="#fld-flagstat.duplicates">duplicates</a> : IntInf.int,
    <a href="#fld-flagstat.mapped">mapped</a> : IntInf.int,
    <a href="#fld-flagstat.paired">paired</a> : IntInf.int,
    <a href="#fld-flagstat.read1">read1</a> : IntInf.int,
    <a href="#fld-flagstat.read2">read2</a> : IntInf.int,
    <a href="#fld-flagstat.properlypaired">properlyPaired</a> : IntInf.int,
    <a href="#fld-flagstat.withitselfandmatemapped">withItselfAndMateMapped</a> : IntInf.int,
    <a href="#fld-flagstat.singletons">singletons</a> : IntInf.int,
    <a href="#fld-flagstat.matediffchr">mateDiffChr</a> : IntInf.int,
    <a href="#fld-flagstat.qcfailed">qcFailed</a> : IntInf.int
  }
  type <a href="#type-idxstats_row">idxstats_row</a> = {
    <a href="#fld-idxstats_row.refname">refName</a> : string,
    <a href="#fld-idxstats_row.reflength">refLength</a> : Int64.int,
    <a href="#fld-idxstats_row.mapped">mapped</a> : Word64.word,
    <a href="#fld-idxstats_row.unmapped">unmapped</a> : Word64.word
  }
  type <a href="#type-reader">reader</a>
  type <a href="#type-writer">writer</a>
  val <a href="#val-defaultreadconfig">defaultReadConfig</a> : read_config
  val <a href="#val-defaultwriteconfig">defaultWriteConfig</a> : write_config
  val <a href="#val-openreader">openReader</a> : read_config -&gt; ByteSource.source -&gt; reader
  val <a href="#val-headerof">headerOf</a> : reader -&gt; BioSam.header
  val <a href="#val-nextrecord">nextRecord</a> : reader -&gt; BioSam.record option
  val <a href="#val-currentvoffset">currentVoffset</a> : reader -&gt; BioBgzf.voffset
  val <a href="#val-queryregion">queryRegion</a> : reader * index_handle * BioCoord.region -&gt; BioSam.record list
  val <a href="#val-closereader">closeReader</a> : reader -&gt; unit
  val <a href="#val-openwriter">openWriter</a> : write_config -&gt; BioSam.header * ByteSink.sink -&gt; writer
  val <a href="#val-writerecord">writeRecord</a> : writer * BioSam.record -&gt; unit
  val <a href="#val-finishwriter">finishWriter</a> : writer -&gt; built_index
  val <a href="#val-buildbai">buildBai</a> : read_config -&gt; ByteSource.source -&gt; BioIndex.bai
  val <a href="#val-buildcsi">buildCsi</a> : read_config -&gt; {<a href="#fld-buildcsi.minshift">minShift</a> : int, <a href="#fld-buildcsi.depth">depth</a> : int} -&gt; ByteSource.source -&gt; BioIndex.csi
  val <a href="#val-computeflagstat">computeFlagstat</a> : reader -&gt; flagstat
  val <a href="#val-idxstats">idxstats</a> : BioSam.header * index_handle -&gt; idxstats_row list
end
</pre>

## Types

### <a name="type-read_config"></a>`read_config`

```sml
type read_config = {
  mode : BioError.parse_mode,
  limits : BioLimits.limits
}
```

Configuration for BAM reading.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-read_config.mode"></a>`mode` | `BioError.parse_mode` |  |
| <a name="fld-read_config.limits"></a>`limits` | `BioLimits.limits` |  |

### <a name="type-write_index"></a>`write_index`

```sml
datatype write_index =
    WriteIndexNone
  | WriteIndexBai
  | WriteIndexCsi of {minShift : int, depth : int}
```

Index kind built on the fly during streaming BAM writing.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-writeindexnone"></a>`WriteIndexNone` |  |  |
| <a name="con-writeindexbai"></a>`WriteIndexBai` |  |  |
| <a name="con-writeindexcsi"></a>`WriteIndexCsi` | `{minShift : int, depth : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-writeindexcsi.minshift"></a>`minShift` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-writeindexcsi.depth"></a>`depth` | `int` |  |

### <a name="type-write_config"></a>`write_config`

```sml
type write_config = {
  level : Deflate.level,
  index : write_index
}
```

Configuration for BAM writing.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-write_config.level"></a>`level` | `Deflate.level` |  |
| <a name="fld-write_config.index"></a>`index` | `write_index` |  |

### <a name="type-built_index"></a>`built_index`

```sml
datatype built_index =
    BuiltNone
  | BuiltBai of BioIndex.bai
  | BuiltCsi of BioIndex.csi
```

Built index returned by [`finishWriter`](#val-finishwriter) when requested.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-builtnone"></a>`BuiltNone` |  |  |
| <a name="con-builtbai"></a>`BuiltBai` | `BioIndex.bai` |  |
| <a name="con-builtcsi"></a>`BuiltCsi` | `BioIndex.csi` |  |

### <a name="type-index_handle"></a>`index_handle`

```sml
datatype index_handle =
    BaiIndex of BioIndex.bai
  | CsiIndex of BioIndex.csi
```

Random-access index handle accepted by [`queryRegion`](#val-queryregion).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-baiindex"></a>`BaiIndex` | `BioIndex.bai` |  |
| <a name="con-csiindex"></a>`CsiIndex` | `BioIndex.csi` |  |

### <a name="type-flagstat"></a>`flagstat`

```sml
type flagstat = {
  total : IntInf.int,
  primary : IntInf.int,
  secondary : IntInf.int,
  supplementary : IntInf.int,
  duplicates : IntInf.int,
  mapped : IntInf.int,
  paired : IntInf.int,
  read1 : IntInf.int,
  read2 : IntInf.int,
  properlyPaired : IntInf.int,
  withItselfAndMateMapped : IntInf.int,
  singletons : IntInf.int,
  mateDiffChr : IntInf.int,
  qcFailed : IntInf.int
}
```

`samtools flagstat`\-compatible alignment flag breakdown.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-flagstat.total"></a>`total` | `IntInf.int` |  |
| <a name="fld-flagstat.primary"></a>`primary` | `IntInf.int` |  |
| <a name="fld-flagstat.secondary"></a>`secondary` | `IntInf.int` |  |
| <a name="fld-flagstat.supplementary"></a>`supplementary` | `IntInf.int` |  |
| <a name="fld-flagstat.duplicates"></a>`duplicates` | `IntInf.int` |  |
| <a name="fld-flagstat.mapped"></a>`mapped` | `IntInf.int` |  |
| <a name="fld-flagstat.paired"></a>`paired` | `IntInf.int` |  |
| <a name="fld-flagstat.read1"></a>`read1` | `IntInf.int` |  |
| <a name="fld-flagstat.read2"></a>`read2` | `IntInf.int` |  |
| <a name="fld-flagstat.properlypaired"></a>`properlyPaired` | `IntInf.int` |  |
| <a name="fld-flagstat.withitselfandmatemapped"></a>`withItselfAndMateMapped` | `IntInf.int` |  |
| <a name="fld-flagstat.singletons"></a>`singletons` | `IntInf.int` |  |
| <a name="fld-flagstat.matediffchr"></a>`mateDiffChr` | `IntInf.int` |  |
| <a name="fld-flagstat.qcfailed"></a>`qcFailed` | `IntInf.int` |  |

### <a name="type-idxstats_row"></a>`idxstats_row`

```sml
type idxstats_row = {
  refName : string,
  refLength : Int64.int,
  mapped : Word64.word,
  unmapped : Word64.word
}
```

`samtools idxstats`\-compatible per-reference mapped/unmapped count row.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-idxstats_row.refname"></a>`refName` | `string` |  |
| <a name="fld-idxstats_row.reflength"></a>`refLength` | `Int64.int` |  |
| <a name="fld-idxstats_row.mapped"></a>`mapped` | `Word64.word` |  |
| <a name="fld-idxstats_row.unmapped"></a>`unmapped` | `Word64.word` |  |

### <a name="type-reader"></a>`reader`

```sml
type reader
```

Mutable O(1)-memory streaming and seekable BAM reader.

### <a name="type-writer"></a>`writer`

```sml
type writer
```

Mutable O(1)-memory streaming BAM writer.

## Default Configs

### <a name="val-defaultreadconfig"></a>`defaultReadConfig`

```sml
val defaultReadConfig : read_config
```

Strict default BAM read config with [`BioLimits.defaultLimits`](../../bio/sig/BIO_LIMITS.md#val-defaultlimits).

### <a name="val-defaultwriteconfig"></a>`defaultWriteConfig`

```sml
val defaultWriteConfig : write_config
```

Default BAM write config ([`Deflate.Default`](../../compress/sig/DEFLATE.md#con-default), [`WriteIndexNone`](#con-writeindexnone)).

## Streaming &amp; Random-Access BAM Reading

### <a name="val-openreader"></a>`openReader`

```sml
val openReader : read_config -> ByteSource.source -> reader
```

`openReader cfg src` validates BAM magic (`BAM\1`), parses the SAM header and binary reference dictionary, and opens `r`.

**Raises** [`BioError.BioError`](../../bio/sig/BIO_ERROR.md#exn-bioerror) with `Format`, `Codec`, `Checksum`, or `LimitExceeded`.

### <a name="val-headerof"></a>`headerOf`

```sml
val headerOf : reader -> BioSam.header
```

`headerOf r` returns the parsed [`BioSam.header`](../sig/BIO_SAM.md#type-header) of `r`.

### <a name="val-nextrecord"></a>`nextRecord`

```sml
val nextRecord : reader -> BioSam.record option
```

`nextRecord r` decodes the next BAM record in O(1) memory, or `NONE` at EOF.

**Raises** [`BioError.BioError`](../../bio/sig/BIO_ERROR.md#exn-bioerror) on malformed CIGAR, auxiliary tags, or exceeded caps.

### <a name="val-currentvoffset"></a>`currentVoffset`

```sml
val currentVoffset : reader -> BioBgzf.voffset
```

`currentVoffset r` returns the BGZF virtual offset of the next BAM record to be read.

### <a name="val-queryregion"></a>`queryRegion`

```sml
val queryRegion : reader * index_handle * BioCoord.region -> BioSam.record list
```

`queryRegion (r, idx, reg)` seeks through merged BGZF chunks from `idx` and returns all records overlapping `reg`.

**Raises** [`BioError.BioError`](../../bio/sig/BIO_ERROR.md#exn-bioerror) with `Index` or `Coordinate` if the contig is absent from the BAM header.

### <a name="val-closereader"></a>`closeReader`

```sml
val closeReader : reader -> unit
```

`closeReader r` closes `r` and its underlying [`BioBgzf.reader`](../sig/BIO_BGZF.md#type-reader).

## Streaming BAM Writing &amp; Index Building

### <a name="val-openwriter"></a>`openWriter`

```sml
val openWriter : write_config -> BioSam.header * ByteSink.sink -> writer
```

`openWriter cfg (hdr, sink)` writes the BAM header and reference table to `sink` via BGZF.

### <a name="val-writerecord"></a>`writeRecord`

```sml
val writeRecord : writer * BioSam.record -> unit
```

`writeRecord (w, item)` encodes and streams `item` (including long CIGAR `CG:B,I` support for \>65,535 ops).

### <a name="val-finishwriter"></a>`finishWriter`

```sml
val finishWriter : writer -> built_index
```

`finishWriter w` flushes BGZF with EOF marker, closes `w`, and returns any requested `.bai` or `.csi` index.

### <a name="val-buildbai"></a>`buildBai`

```sml
val buildBai : read_config -> ByteSource.source -> BioIndex.bai
```

`buildBai cfg src` scans a coordinate-sorted BAM in O(1) memory and constructs its `.bai` index.

### <a name="val-buildcsi"></a>`buildCsi`

```sml
val buildCsi : read_config -> {minShift : int, depth : int} -> ByteSource.source -> BioIndex.csi
```

`buildCsi cfg {minShift, depth} src` scans a coordinate-sorted BAM in O(1) memory and constructs its `.csi` index.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-buildcsi.minshift"></a>`minShift` | `int` |  |
| <a name="fld-buildcsi.depth"></a>`depth` | `int` |  |

## QC &amp; Index Summaries

### <a name="val-computeflagstat"></a>`computeFlagstat`

```sml
val computeFlagstat : reader -> flagstat
```

`computeFlagstat r` streams all remaining records of `r` in O(1) memory to compute [`flagstat`](#type-flagstat).

### <a name="val-idxstats"></a>`idxstats`

```sml
val idxstats : BioSam.header * index_handle -> idxstats_row list
```

`idxstats (hdr, idx)` computes O(1) `samtools idxstats` counts directly from BAI or CSI pseudo-bin metadata.

---

<sub>Generated by runedoc from lib/bio/io/bio\_bam\_sig.sml; do not edit.</sub>
