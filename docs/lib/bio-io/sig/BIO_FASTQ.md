# signature BIO_FASTQ

[Bioinformatics I/O](../README.md) &rsaquo; Science and engineering &rsaquo; **BIO_FASTQ**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 22 of 22 entries documented |
| Tests | not listed |
| Source | [lib/bio/io/bio\_fastq\_sig.sml](../../../../lib/bio/io/bio_fastq_sig.sml) |

## Synopsis

```sml
signature BIO_FASTQ
structure BioFastq :> BIO_FASTQ
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BioFastq`](../str/BioFastq.md) |  | [lib/bio/io/bio\_fastq.sml](../../../../lib/bio/io/bio_fastq.sml) |

Pure-SML FASTQ streaming reader/writer (plain, GZIP, and BGZF), synchronized
paired-end I/O, quality-encoding detection, FastQC-style summary statistics,
and read quality/adapter trimming.

## Contents

[Types](#types) &middot;
[Default Configs &amp; Detection](#default-configs--detection) &middot;
[Whole-Buffer &amp; Streaming I/O](#whole-buffer--streaming-io) &middot;
[Paired-End I/O, Trimming &amp; QC](#paired-end-io-trimming--qc)

## Interface

<pre>
signature BIO_FASTQ =
sig
  type <a href="#type-record">record</a> = {
    <a href="#fld-record.id">id</a> : string,
    <a href="#fld-record.description">description</a> : string option,
    <a href="#fld-record.seq">seq</a> : BioSeq.seq,
    <a href="#fld-record.qual">qual</a> : BioSeq.qual
  }
  type <a href="#type-read_config">read_config</a> = {
    <a href="#fld-read_config.alphabet">alphabet</a> : BioSeq.alphabet,
    <a href="#fld-read_config.qualencoding">qualEncoding</a> : BioSeq.qual_encoding,
    <a href="#fld-read_config.mode">mode</a> : BioError.parse_mode,
    <a href="#fld-read_config.limits">limits</a> : BioLimits.limits
  }
  type <a href="#type-cycle_stats">cycle_stats</a> = {
    <a href="#fld-cycle_stats.cycle">cycle</a> : int,
    <a href="#fld-cycle_stats.count">count</a> : IntInf.int,
    <a href="#fld-cycle_stats.mean">mean</a> : real,
    <a href="#fld-cycle_stats.q10">q10</a> : int,
    <a href="#fld-cycle_stats.q25">q25</a> : int,
    <a href="#fld-cycle_stats.median">median</a> : int,
    <a href="#fld-cycle_stats.q75">q75</a> : int,
    <a href="#fld-cycle_stats.q90">q90</a> : int
  }
  type <a href="#type-qc_summary">qc_summary</a> = {
    <a href="#fld-qc_summary.readcount">readCount</a> : IntInf.int,
    <a href="#fld-qc_summary.totalbases">totalBases</a> : IntInf.int,
    <a href="#fld-qc_summary.minlength">minLength</a> : int,
    <a href="#fld-qc_summary.maxlength">maxLength</a> : int,
    <a href="#fld-qc_summary.meanlength">meanLength</a> : real,
    <a href="#fld-qc_summary.gcfraction">gcFraction</a> : real,
    <a href="#fld-qc_summary.q20fraction">q20Fraction</a> : real,
    <a href="#fld-qc_summary.q30fraction">q30Fraction</a> : real,
    <a href="#fld-qc_summary.percycle">perCycle</a> : cycle_stats vector
  }
  type <a href="#type-reader">reader</a>
  type <a href="#type-writer">writer</a>
  type <a href="#type-paired_reader">paired_reader</a>
  val <a href="#val-defaultreadconfig">defaultReadConfig</a> : read_config
  val <a href="#val-detectqualencoding">detectQualEncoding</a> : string list -&gt; BioSeq.qual_encoding option
  val <a href="#val-parse">parse</a> : read_config -&gt; string -&gt; record list
  val <a href="#val-format">format</a> : BioSeq.qual_encoding -&gt; record list -&gt; string
  val <a href="#val-openreader">openReader</a> : read_config -&gt; ByteSource.source -&gt; reader
  val <a href="#val-nextrecord">nextRecord</a> : reader -&gt; record option
  val <a href="#val-closereader">closeReader</a> : reader -&gt; unit
  val <a href="#val-openwriter">openWriter</a> : BioSeq.qual_encoding -&gt; ByteSink.sink -&gt; writer
  val <a href="#val-writerecord">writeRecord</a> : writer * record -&gt; unit
  val <a href="#val-closewriter">closeWriter</a> : writer -&gt; unit
  val <a href="#val-openpairedreader">openPairedReader</a> : read_config -&gt; ByteSource.source * ByteSource.source -&gt; paired_reader
  val <a href="#val-nextpair">nextPair</a> : paired_reader -&gt; (record * record) option
  val <a href="#val-closepairedreader">closePairedReader</a> : paired_reader -&gt; unit
  val <a href="#val-trimquality">trimQuality</a> : {<a href="#fld-trimquality.cutoff">cutoff</a> : int, <a href="#fld-trimquality.minlength">minLength</a> : int} -&gt; record -&gt; record option
  val <a href="#val-summarizereader">summarizeReader</a> : reader -&gt; qc_summary
end
</pre>

## Types

### <a name="type-record"></a>`record`

```sml
type record = {
  id : string,
  description : string option,
  seq : BioSeq.seq,
  qual : BioSeq.qual
}
```

A single FASTQ sequencing read pairing identifier, description, sequence, and qualities.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-record.id"></a>`id` | `string` |  |
| <a name="fld-record.description"></a>`description` | `string option` |  |
| <a name="fld-record.seq"></a>`seq` | `BioSeq.seq` |  |
| <a name="fld-record.qual"></a>`qual` | `BioSeq.qual` |  |

### <a name="type-read_config"></a>`read_config`

```sml
type read_config = {
  alphabet : BioSeq.alphabet,
  qualEncoding : BioSeq.qual_encoding,
  mode : BioError.parse_mode,
  limits : BioLimits.limits
}
```

Configuration for FASTQ reading.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-read_config.alphabet"></a>`alphabet` | `BioSeq.alphabet` |  |
| <a name="fld-read_config.qualencoding"></a>`qualEncoding` | `BioSeq.qual_encoding` |  |
| <a name="fld-read_config.mode"></a>`mode` | `BioError.parse_mode` |  |
| <a name="fld-read_config.limits"></a>`limits` | `BioLimits.limits` |  |

### <a name="type-cycle_stats"></a>`cycle_stats`

```sml
type cycle_stats = {
  cycle : int,
  count : IntInf.int,
  mean : real,
  q10 : int,
  q25 : int,
  median : int,
  q75 : int,
  q90 : int
}
```

Per-cycle quality summary matching FastQC boxplots.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cycle_stats.cycle"></a>`cycle` | `int` |  |
| <a name="fld-cycle_stats.count"></a>`count` | `IntInf.int` |  |
| <a name="fld-cycle_stats.mean"></a>`mean` | `real` |  |
| <a name="fld-cycle_stats.q10"></a>`q10` | `int` |  |
| <a name="fld-cycle_stats.q25"></a>`q25` | `int` |  |
| <a name="fld-cycle_stats.median"></a>`median` | `int` |  |
| <a name="fld-cycle_stats.q75"></a>`q75` | `int` |  |
| <a name="fld-cycle_stats.q90"></a>`q90` | `int` |  |

### <a name="type-qc_summary"></a>`qc_summary`

```sml
type qc_summary = {
  readCount : IntInf.int,
  totalBases : IntInf.int,
  minLength : int,
  maxLength : int,
  meanLength : real,
  gcFraction : real,
  q20Fraction : real,
  q30Fraction : real,
  perCycle : cycle_stats vector
}
```

Aggregate read-set quality control summary computed in streaming memory.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-qc_summary.readcount"></a>`readCount` | `IntInf.int` |  |
| <a name="fld-qc_summary.totalbases"></a>`totalBases` | `IntInf.int` |  |
| <a name="fld-qc_summary.minlength"></a>`minLength` | `int` |  |
| <a name="fld-qc_summary.maxlength"></a>`maxLength` | `int` |  |
| <a name="fld-qc_summary.meanlength"></a>`meanLength` | `real` |  |
| <a name="fld-qc_summary.gcfraction"></a>`gcFraction` | `real` |  |
| <a name="fld-qc_summary.q20fraction"></a>`q20Fraction` | `real` |  |
| <a name="fld-qc_summary.q30fraction"></a>`q30Fraction` | `real` |  |
| <a name="fld-qc_summary.percycle"></a>`perCycle` | `cycle_stats vector` |  |

### <a name="type-reader"></a>`reader`

```sml
type reader
```

Mutable O(1)-memory streaming FASTQ reader.

### <a name="type-writer"></a>`writer`

```sml
type writer
```

Mutable O(1)-memory streaming FASTQ writer.

### <a name="type-paired_reader"></a>`paired_reader`

```sml
type paired_reader
```

Mutable O(1)-memory synchronized paired-end `(R1, R2)` FASTQ reader.

## Default Configs &amp; Detection

### <a name="val-defaultreadconfig"></a>`defaultReadConfig`

```sml
val defaultReadConfig : read_config
```

Default DNA Phred+33 strict FASTQ read config with [`BioLimits.defaultLimits`](../../bio/sig/BIO_LIMITS.md#val-defaultlimits).

### <a name="val-detectqualencoding"></a>`detectQualEncoding`

```sml
val detectQualEncoding : string list -> BioSeq.qual_encoding option
```

`detectQualEncoding recs` infers `Phred33`, `Phred64`, or `Solexa64` from raw quality byte ranges.

## Whole-Buffer &amp; Streaming I/O

### <a name="val-parse"></a>`parse`

```sml
val parse : read_config -> string -> record list
```

`parse cfg text` parses all FASTQ records in `text` under `cfg`.

**Raises** [`BioError.BioError`](../../bio/sig/BIO_ERROR.md#exn-bioerror) on malformed 4-line records, sequence/quality length mismatches, or exceeded limits.

### <a name="val-format"></a>`format`

```sml
val format : BioSeq.qual_encoding -> record list -> string
```

`format enc recs` formats `recs` as FASTQ text under quality encoding `enc`.

### <a name="val-openreader"></a>`openReader`

```sml
val openReader : read_config -> ByteSource.source -> reader
```

`openReader cfg src` opens a streaming FASTQ reader over plain, GZIP, or BGZF `src`.

### <a name="val-nextrecord"></a>`nextRecord`

```sml
val nextRecord : reader -> record option
```

`nextRecord r` reads the next FASTQ record, or `NONE` at EOF.

**Raises** [`BioError.BioError`](../../bio/sig/BIO_ERROR.md#exn-bioerror) on syntax, alphabet, length-mismatch, or limit errors.

### <a name="val-closereader"></a>`closeReader`

```sml
val closeReader : reader -> unit
```

`closeReader r` closes `r` and its underlying [`ByteSource.source`](../../io/sig/BYTE_SOURCE.md#type-source).

### <a name="val-openwriter"></a>`openWriter`

```sml
val openWriter : BioSeq.qual_encoding -> ByteSink.sink -> writer
```

`openWriter enc sink` opens a streaming FASTQ writer encoding qualities under `enc`.

### <a name="val-writerecord"></a>`writeRecord`

```sml
val writeRecord : writer * record -> unit
```

`writeRecord (w, item)` streams one FASTQ record to `w`, verifying `seq` and `qual` lengths match.

**Raises** [`BioError.BioError`](../../bio/sig/BIO_ERROR.md#exn-bioerror) with `Format` if `BioSeq.length (#seq item) <> BioSeq.qualLength (#qual item)`.

### <a name="val-closewriter"></a>`closeWriter`

```sml
val closeWriter : writer -> unit
```

`closeWriter w` flushes and closes `w`.

## Paired-End I/O, Trimming &amp; QC

### <a name="val-openpairedreader"></a>`openPairedReader`

```sml
val openPairedReader : read_config -> ByteSource.source * ByteSource.source -> paired_reader
```

`openPairedReader cfg (src1, src2)` opens synchronized R1/R2 readers verifying matching read names (ignoring `/1` and `/2` suffixes).

### <a name="val-nextpair"></a>`nextPair`

```sml
val nextPair : paired_reader -> (record * record) option
```

`nextPair pr` reads the next synchronized `(r1, r2)` pair, or `NONE` if both streams hit EOF together.

**Raises** [`BioError.BioError`](../../bio/sig/BIO_ERROR.md#exn-bioerror) with `Format` if one stream ends early or read IDs disagree.

### <a name="val-closepairedreader"></a>`closePairedReader`

```sml
val closePairedReader : paired_reader -> unit
```

`closePairedReader pr` closes both underlying readers.

### <a name="val-trimquality"></a>`trimQuality`

```sml
val trimQuality : {cutoff : int, minLength : int} -> record -> record option
```

`trimQuality {cutoff, minLength} item` applies Mott quality trimming and returns `NONE` if shorter than `minLength`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-trimquality.cutoff"></a>`cutoff` | `int` |  |
| <a name="fld-trimquality.minlength"></a>`minLength` | `int` |  |

### <a name="val-summarizereader"></a>`summarizeReader`

```sml
val summarizeReader : reader -> qc_summary
```

`summarizeReader r` streams all remaining reads from `r` in bounded memory and computes [`qc_summary`](#type-qc_summary).

---

<sub>Generated by runedoc from lib/bio/io/bio\_fastq\_sig.sml; do not edit.</sub>
