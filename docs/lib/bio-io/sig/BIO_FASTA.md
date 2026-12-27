# signature BIO_FASTA

[Bioinformatics I/O](../README.md) &rsaquo; Science and engineering &rsaquo; **BIO_FASTA**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 23 of 23 entries documented |
| Tests | not listed |
| Source | [lib/bio/io/bio\_fasta\_sig.sml](../../../../lib/bio/io/bio_fasta_sig.sml) |

## Synopsis

```sml
signature BIO_FASTA
structure BioFasta :> BIO_FASTA
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BioFasta`](../str/BioFasta.md) |  | [lib/bio/io/bio\_fasta.sml](../../../../lib/bio/io/bio_fasta.sml) |

Pure-SML FASTA streaming and indexed random-access reader/writer supporting
plain, GZIP, and BGZF inputs, `.fai` \+ `.gzi` O(1) region fetching, and
GA4GH Refget / SAM `@SQ M5` MD5 sequence digests.

## Contents

[Types](#types) &middot;
[Default Configs](#default-configs) &middot;
[Whole-Buffer &amp; Streaming I/O](#whole-buffer--streaming-io) &middot;
[Indexed O(1) Random Access &amp; Refget MD5](#indexed-o1-random-access--refget-md5)

## Interface

<pre>
signature BIO_FASTA =
sig
  type <a href="#type-record">record</a> = {
    <a href="#fld-record.id">id</a> : string,
    <a href="#fld-record.description">description</a> : string option,
    <a href="#fld-record.seq">seq</a> : BioSeq.seq
  }
  type <a href="#type-read_config">read_config</a> = {
    <a href="#fld-read_config.alphabet">alphabet</a> : BioSeq.alphabet,
    <a href="#fld-read_config.mode">mode</a> : BioError.parse_mode,
    <a href="#fld-read_config.limits">limits</a> : BioLimits.limits
  }
  type <a href="#type-write_config">write_config</a> = {
    <a href="#fld-write_config.linewidth">lineWidth</a> : int option
  }
  type <a href="#type-reader">reader</a>
  type <a href="#type-writer">writer</a>
  type <a href="#type-indexed">indexed</a>
  val <a href="#val-defaultreadconfig">defaultReadConfig</a> : read_config
  val <a href="#val-defaultwriteconfig">defaultWriteConfig</a> : write_config
  val <a href="#val-parse">parse</a> : read_config -&gt; string -&gt; record list
  val <a href="#val-format">format</a> : write_config -&gt; record list -&gt; string
  val <a href="#val-openreader">openReader</a> : read_config -&gt; ByteSource.source -&gt; reader
  val <a href="#val-nextrecord">nextRecord</a> : reader -&gt; record option
  val <a href="#val-closereader">closeReader</a> : reader -&gt; unit
  val <a href="#val-openwriter">openWriter</a> : write_config -&gt; ByteSink.sink -&gt; writer
  val <a href="#val-writerecord">writeRecord</a> : writer * record -&gt; unit
  val <a href="#val-closewriter">closeWriter</a> : writer -&gt; unit
  val <a href="#val-buildindex">buildIndex</a> : BioLimits.limits -&gt; ByteSource.source -&gt; {
    <a href="#fld-buildindex.fai">fai</a> : BioIndex.fai,
    <a href="#fld-buildindex.gzi">gzi</a> : BioBgzf.gzi_index option
  }
  val <a href="#val-openindexed">openIndexed</a> : read_config -&gt; {
    <a href="#fld-openindexed.source">source</a> : ByteSource.source,
    <a href="#fld-openindexed.fai">fai</a> : BioIndex.fai,
    <a href="#fld-openindexed.gzi">gzi</a> : BioBgzf.gzi_index option
  } -&gt; indexed
  val <a href="#val-indexof">indexOf</a> : indexed -&gt; BioIndex.fai
  val <a href="#val-fetch">fetch</a> : indexed * BioCoord.region -&gt; BioSeq.seq
  val <a href="#val-closeindexed">closeIndexed</a> : indexed -&gt; unit
  val <a href="#val-torefsource">toRefSource</a> : indexed -&gt; BioPileup.ref_source
  val <a href="#val-seqmd5">seqMd5</a> : BioSeq.seq -&gt; string
end
</pre>

## Types

### <a name="type-record"></a>`record`

```sml
type record = {
  id : string,
  description : string option,
  seq : BioSeq.seq
}
```

A single FASTA record pairing identifier, optional description, and sequence.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-record.id"></a>`id` | `string` |  |
| <a name="fld-record.description"></a>`description` | `string option` |  |
| <a name="fld-record.seq"></a>`seq` | `BioSeq.seq` |  |

### <a name="type-read_config"></a>`read_config`

```sml
type read_config = {
  alphabet : BioSeq.alphabet,
  mode : BioError.parse_mode,
  limits : BioLimits.limits
}
```

Configuration for FASTA reading.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-read_config.alphabet"></a>`alphabet` | `BioSeq.alphabet` |  |
| <a name="fld-read_config.mode"></a>`mode` | `BioError.parse_mode` |  |
| <a name="fld-read_config.limits"></a>`limits` | `BioLimits.limits` |  |

### <a name="type-write_config"></a>`write_config`

```sml
type write_config = {
  lineWidth : int option
}
```

Configuration for FASTA writing.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-write_config.linewidth"></a>`lineWidth` | `int option` | `SOME 60` or `SOME 80` wraps sequence lines; `NONE` writes one line per record. |

### <a name="type-reader"></a>`reader`

```sml
type reader
```

Mutable O(1)-memory streaming FASTA reader over plain, GZIP, or BGZF input.

### <a name="type-writer"></a>`writer`

```sml
type writer
```

Mutable O(1)-memory streaming FASTA writer.

### <a name="type-indexed"></a>`indexed`

```sml
type indexed
```

Random-access indexed FASTA handle backed by `.fai` (and optional `.gzi` for BGZF FASTA).

## Default Configs

### <a name="val-defaultreadconfig"></a>`defaultReadConfig`

```sml
val defaultReadConfig : read_config
```

Default DNA strict FASTA read config with [`BioLimits.defaultLimits`](../../bio/sig/BIO_LIMITS.md#val-defaultlimits).

### <a name="val-defaultwriteconfig"></a>`defaultWriteConfig`

```sml
val defaultWriteConfig : write_config
```

Default FASTA write config wrapping lines at 60 bases.

## Whole-Buffer &amp; Streaming I/O

### <a name="val-parse"></a>`parse`

```sml
val parse : read_config -> string -> record list
```

`parse cfg text` parses all FASTA records in `text` under `cfg`.

**Raises** [`BioError.BioError`](../../bio/sig/BIO_ERROR.md#exn-bioerror) on malformed headers, invalid alphabet symbols, or exceeded limits.

### <a name="val-format"></a>`format`

```sml
val format : write_config -> record list -> string
```

`format cfg recs` formats `recs` as a FASTA string under `cfg`.

### <a name="val-openreader"></a>`openReader`

```sml
val openReader : read_config -> ByteSource.source -> reader
```

`openReader cfg src` opens a streaming FASTA reader over plain, GZIP, or BGZF `src`.

### <a name="val-nextrecord"></a>`nextRecord`

```sml
val nextRecord : reader -> record option
```

`nextRecord r` reads and returns the next FASTA record, or `NONE` at EOF.

**Raises** [`BioError.BioError`](../../bio/sig/BIO_ERROR.md#exn-bioerror) on format, alphabet, or limit errors.

### <a name="val-closereader"></a>`closeReader`

```sml
val closeReader : reader -> unit
```

`closeReader r` closes `r` and its underlying [`ByteSource.source`](../../io/sig/BYTE_SOURCE.md#type-source).

### <a name="val-openwriter"></a>`openWriter`

```sml
val openWriter : write_config -> ByteSink.sink -> writer
```

`openWriter cfg sink` opens a streaming FASTA writer to `sink`.

### <a name="val-writerecord"></a>`writeRecord`

```sml
val writeRecord : writer * record -> unit
```

`writeRecord (w, item)` streams one FASTA record to `w`.

### <a name="val-closewriter"></a>`closeWriter`

```sml
val closeWriter : writer -> unit
```

`closeWriter w` flushes and closes `w`.

## Indexed O(1) Random Access &amp; Refget MD5

### <a name="val-buildindex"></a>`buildIndex`

```sml
val buildIndex : BioLimits.limits -> ByteSource.source -> {
  fai : BioIndex.fai,
  gzi : BioBgzf.gzi_index option
}
```

`buildIndex lim src` scans plain or BGZF FASTA `src` in O(1) memory to produce its `.fai` (and `.gzi` if BGZF).

**Raises** [`BioError.BioError`](../../bio/sig/BIO_ERROR.md#exn-bioerror) if sequence line widths are inconsistent (required by `.fai`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-buildindex.fai"></a>`fai` | `BioIndex.fai` |  |
| <a name="fld-buildindex.gzi"></a>`gzi` | `BioBgzf.gzi_index option` |  |

### <a name="val-openindexed"></a>`openIndexed`

```sml
val openIndexed : read_config -> {
  source : ByteSource.source,
  fai : BioIndex.fai,
  gzi : BioBgzf.gzi_index option
} -> indexed
```

`openIndexed cfg {source, fai, gzi}` opens an O(1) random-access FASTA reader.

**Raises** [`BioError.BioError`](../../bio/sig/BIO_ERROR.md#exn-bioerror) if `source` is BGZF without `gzi` or if `source` is non-BGZF GZIP.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-openindexed.source"></a>`source` | `ByteSource.source` |  |
| <a name="fld-openindexed.fai"></a>`fai` | `BioIndex.fai` |  |
| <a name="fld-openindexed.gzi"></a>`gzi` | `BioBgzf.gzi_index option` |  |

### <a name="val-indexof"></a>`indexOf`

```sml
val indexOf : indexed -> BioIndex.fai
```

`indexOf idx` returns the `.fai` table of `idx`.

### <a name="val-fetch"></a>`fetch`

```sml
val fetch : indexed * BioCoord.region -> BioSeq.seq
```

`fetch (idx, region)` fetches the exact subsequence for `region`, reverse-complementing when `strand = Minus`.

**Raises** [`BioError.BioError`](../../bio/sig/BIO_ERROR.md#exn-bioerror) with `Coordinate` or `Index` if the contig is missing or span exceeds contig length.

### <a name="val-closeindexed"></a>`closeIndexed`

```sml
val closeIndexed : indexed -> unit
```

`closeIndexed idx` releases handles associated with `idx`.

### <a name="val-torefsource"></a>`toRefSource`

```sml
val toRefSource : indexed -> BioPileup.ref_source
```

`toRefSource idx` adapts an indexed FASTA handle for [`BioPileup.config`](../../bio/sig/BIO_PILEUP.md#type-config) `#reference`.

### <a name="val-seqmd5"></a>`seqMd5`

```sml
val seqMd5 : BioSeq.seq -> string
```

`seqMd5 s` computes the lowercase 32-hex SAM `@SQ M5` / GA4GH Refget MD5 digest (uppercase ASCII, whitespace stripped).

---

<sub>Generated by runedoc from lib/bio/io/bio\_fasta\_sig.sml; do not edit.</sub>
