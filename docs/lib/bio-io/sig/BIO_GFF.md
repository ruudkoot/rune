# signature BIO_GFF

[Bioinformatics I/O](../README.md) &rsaquo; Science and engineering &rsaquo; **BIO_GFF**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 25 of 25 entries documented |
| Tests | not listed |
| Source | [lib/bio/io/bio\_gff\_sig.sml](../../../../lib/bio/io/bio_gff_sig.sml) |

## Synopsis

```sml
signature BIO_GFF
structure BioGff :> BIO_GFF
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BioGff`](../str/BioGff.md) |  | [lib/bio/io/bio\_gff.sml](../../../../lib/bio/io/bio_gff.sml) |

Pure-SML GFF3 (Sequence Ontology) and GTF (GFF2) streaming and Tabix-indexed
reader/writer, cycle-safe `ID`/`Parent` gene-transcript-exon-CDS hierarchy
assembler, and spliced transcript / CDS sequence extractor over [`BioFasta`](../str/BioFasta.md).

All 1-based closed GFF3/GTF start/end coordinates are converted into
validated 0-based half-open [`BioCoord.region`](../../bio/sig/BIO_COORD.md#type-region) values on parse and converted
back on write.

## Contents

[Types](#types) &middot;
[Default Config &amp; Attribute Helpers](#default-config--attribute-helpers) &middot;
[Parsing, Formatting &amp; Streaming](#parsing-formatting--streaming) &middot;
[Gene Hierarchy, Sequence Extraction &amp; Tabix](#gene-hierarchy-sequence-extraction--tabix)

## Interface

<pre>
signature BIO_GFF =
sig
  datatype <a href="#type-dialect">dialect</a> =
      <a href="#con-gff3">Gff3</a>
    | <a href="#con-gtf">Gtf</a>
  type <a href="#type-record">record</a> = {
    <a href="#fld-record.region">region</a> : BioCoord.region,
    <a href="#fld-record.source">source</a> : string,
    <a href="#fld-record.featuretype">featureType</a> : string,
    <a href="#fld-record.score">score</a> : real option,
    <a href="#fld-record.phase">phase</a> : int option,
    <a href="#fld-record.attributes">attributes</a> : (string * string list) list
  }
  datatype <a href="#type-directive">directive</a> =
      <a href="#con-gffversion">GffVersion</a> of string
    | <a href="#con-sequenceregion">SequenceRegion</a> of {<a href="#fld-sequenceregion.chrom">chrom</a> : string, <a href="#fld-sequenceregion.span">span</a> : BioCoord.span}
    | <a href="#con-syncmarker">SyncMarker</a>
    | <a href="#con-otherdirective">OtherDirective</a> of string * string
  type <a href="#type-transcript">transcript</a> = {
    <a href="#fld-transcript.id">id</a> : string,
    <a href="#fld-transcript.parentgeneid">parentGeneId</a> : string option,
    <a href="#fld-transcript.feature">feature</a> : record,
    <a href="#fld-transcript.exons">exons</a> : record list,
    <a href="#fld-transcript.cds">cds</a> : record list,
    <a href="#fld-transcript.utr5">utr5</a> : record list,
    <a href="#fld-transcript.utr3">utr3</a> : record list
  }
  type <a href="#type-gene_model">gene_model</a> = {
    <a href="#fld-gene_model.id">id</a> : string,
    <a href="#fld-gene_model.name">name</a> : string option,
    <a href="#fld-gene_model.feature">feature</a> : record,
    <a href="#fld-gene_model.transcripts">transcripts</a> : transcript list
  }
  type <a href="#type-read_config">read_config</a> = {
    <a href="#fld-read_config.dialect">dialect</a> : dialect,
    <a href="#fld-read_config.mode">mode</a> : BioError.parse_mode,
    <a href="#fld-read_config.limits">limits</a> : BioLimits.limits
  }
  type <a href="#type-reader">reader</a>
  type <a href="#type-writer">writer</a>
  val <a href="#val-defaultgff3config">defaultGff3Config</a> : read_config
  val <a href="#val-defaultgtfconfig">defaultGtfConfig</a> : read_config
  val <a href="#val-attrfirst">attrFirst</a> : record * string -&gt; string option
  val <a href="#val-attrvalues">attrValues</a> : record * string -&gt; string list
  val <a href="#val-parse">parse</a> : read_config -&gt; string -&gt; {<a href="#fld-parse.directives">directives</a> : directive list, <a href="#fld-parse.records">records</a> : record list}
  val <a href="#val-format">format</a> : dialect -&gt; {<a href="#fld-format.directives">directives</a> : directive list, <a href="#fld-format.records">records</a> : record list} -&gt; string
  val <a href="#val-openreader">openReader</a> : read_config -&gt; ByteSource.source -&gt; reader
  val <a href="#val-nextrecord">nextRecord</a> : reader -&gt; record option
  val <a href="#val-closereader">closeReader</a> : reader -&gt; unit
  val <a href="#val-openwriter">openWriter</a> : dialect -&gt; ByteSink.sink -&gt; writer
  val <a href="#val-writerecord">writeRecord</a> : writer * record -&gt; unit
  val <a href="#val-closewriter">closeWriter</a> : writer -&gt; unit
  val <a href="#val-buildgenemodels">buildGeneModels</a> : BioLimits.limits -&gt; record list -&gt; gene_model list
  val <a href="#val-extracttranscriptseq">extractTranscriptSeq</a> : BioFasta.indexed * transcript -&gt; BioSeq.seq
  val <a href="#val-extractcdsseq">extractCdsSeq</a> : BioFasta.indexed * transcript -&gt; BioSeq.seq
  val <a href="#val-toentries">toEntries</a> : record list -&gt; record BioInterval.entry list
  val <a href="#val-querytabix">queryTabix</a> : read_config -&gt; {
    <a href="#fld-querytabix.source">source</a> : ByteSource.source,
    <a href="#fld-querytabix.index">index</a> : BioIndex.tbi,
    <a href="#fld-querytabix.region">region</a> : BioCoord.region
  } -&gt; record list
end
</pre>

## Types

### <a name="type-dialect"></a>`dialect`

```sml
datatype dialect =
    Gff3
  | Gtf
```

Supported annotation dialects.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-gff3"></a>`Gff3` |  | GFF3 (`key=val;key2=v1,v2` with RFC 3986 percent-encoding). |
| <a name="con-gtf"></a>`Gtf` |  | GTF / GFF2 (`key "val";` with `gene_id` / `transcript_id`). |

### <a name="type-record"></a>`record`

```sml
type record = {
  region : BioCoord.region,
  source : string,
  featureType : string,
  score : real option,
  phase : int option,
  attributes : (string * string list) list
}
```

Single GFF3 or GTF annotation feature record.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-record.region"></a>`region` | `BioCoord.region` |  |
| <a name="fld-record.source"></a>`source` | `string` |  |
| <a name="fld-record.featuretype"></a>`featureType` | `string` |  |
| <a name="fld-record.score"></a>`score` | `real option` |  |
| <a name="fld-record.phase"></a>`phase` | `int option` | CDS reading-frame phase `0`, `1`, or `2`. |
| <a name="fld-record.attributes"></a>`attributes` | `(string * string list) list` |  |

### <a name="type-directive"></a>`directive`

```sml
datatype directive =
    GffVersion of string
  | SequenceRegion of {chrom : string, span : BioCoord.span}
  | SyncMarker
  | OtherDirective of string * string
```

GFF3 directive line (`##gff-version`, `##sequence-region`, `###`, etc.).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-gffversion"></a>`GffVersion` | `string` |  |
| <a name="con-sequenceregion"></a>`SequenceRegion` | `{chrom : string, span : BioCoord.span}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sequenceregion.chrom"></a>`chrom` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sequenceregion.span"></a>`span` | `BioCoord.span` |  |
| <a name="con-syncmarker"></a>`SyncMarker` |  |  |
| <a name="con-otherdirective"></a>`OtherDirective` | `string * string` |  |

### <a name="type-transcript"></a>`transcript`

```sml
type transcript = {
  id : string,
  parentGeneId : string option,
  feature : record,
  exons : record list,
  cds : record list,
  utr5 : record list,
  utr3 : record list
}
```

Assembled transcript model grouping ordered exons, CDS segments, and UTRs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-transcript.id"></a>`id` | `string` |  |
| <a name="fld-transcript.parentgeneid"></a>`parentGeneId` | `string option` |  |
| <a name="fld-transcript.feature"></a>`feature` | `record` |  |
| <a name="fld-transcript.exons"></a>`exons` | `record list` |  |
| <a name="fld-transcript.cds"></a>`cds` | `record list` |  |
| <a name="fld-transcript.utr5"></a>`utr5` | `record list` |  |
| <a name="fld-transcript.utr3"></a>`utr3` | `record list` |  |

### <a name="type-gene_model"></a>`gene_model`

```sml
type gene_model = {
  id : string,
  name : string option,
  feature : record,
  transcripts : transcript list
}
```

Assembled gene locus grouping child transcripts and unattached features.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gene_model.id"></a>`id` | `string` |  |
| <a name="fld-gene_model.name"></a>`name` | `string option` |  |
| <a name="fld-gene_model.feature"></a>`feature` | `record` |  |
| <a name="fld-gene_model.transcripts"></a>`transcripts` | `transcript list` |  |

### <a name="type-read_config"></a>`read_config`

```sml
type read_config = {
  dialect : dialect,
  mode : BioError.parse_mode,
  limits : BioLimits.limits
}
```

Configuration for GFF3/GTF parsing.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-read_config.dialect"></a>`dialect` | `dialect` |  |
| <a name="fld-read_config.mode"></a>`mode` | `BioError.parse_mode` |  |
| <a name="fld-read_config.limits"></a>`limits` | `BioLimits.limits` |  |

### <a name="type-reader"></a>`reader`

```sml
type reader
```

Mutable O(1)-memory streaming GFF3/GTF reader.

### <a name="type-writer"></a>`writer`

```sml
type writer
```

Mutable O(1)-memory streaming GFF3/GTF writer.

## Default Config &amp; Attribute Helpers

### <a name="val-defaultgff3config"></a>`defaultGff3Config`

```sml
val defaultGff3Config : read_config
```

Strict GFF3 default read config with [`BioLimits.defaultLimits`](../../bio/sig/BIO_LIMITS.md#val-defaultlimits).

### <a name="val-defaultgtfconfig"></a>`defaultGtfConfig`

```sml
val defaultGtfConfig : read_config
```

Strict GTF default read config with [`BioLimits.defaultLimits`](../../bio/sig/BIO_LIMITS.md#val-defaultlimits).

### <a name="val-attrfirst"></a>`attrFirst`

```sml
val attrFirst : record * string -> string option
```

`attrFirst (item, key)` returns the first attribute value for `key`, if present.

### <a name="val-attrvalues"></a>`attrValues`

```sml
val attrValues : record * string -> string list
```

`attrValues (item, key)` returns all comma/repeated attribute values for `key`.

## Parsing, Formatting &amp; Streaming

### <a name="val-parse"></a>`parse`

```sml
val parse : read_config -> string -> {directives : directive list, records : record list}
```

`parse cfg text` parses directives and feature records from `text`, stopping before any `##FASTA` trailer.

**Raises** [`BioError.BioError`](../../bio/sig/BIO_ERROR.md#exn-bioerror) with `Format`, `Coordinate`, or `LimitExceeded`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parse.directives"></a>`directives` | `directive list` |  |
| <a name="fld-parse.records"></a>`records` | `record list` |  |

### <a name="val-format"></a>`format`

```sml
val format : dialect -> {directives : directive list, records : record list} -> string
```

`format d {directives, records}` formats directives and records in dialect `d`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-format.directives"></a>`directives` | `directive list` |  |
| <a name="fld-format.records"></a>`records` | `record list` |  |

### <a name="val-openreader"></a>`openReader`

```sml
val openReader : read_config -> ByteSource.source -> reader
```

`openReader cfg src` opens a streaming GFF3/GTF reader over plain, GZIP, or BGZF `src`.

### <a name="val-nextrecord"></a>`nextRecord`

```sml
val nextRecord : reader -> record option
```

`nextRecord r` reads the next annotation feature record, or `NONE` at EOF or `##FASTA`.

### <a name="val-closereader"></a>`closeReader`

```sml
val closeReader : reader -> unit
```

`closeReader r` closes `r` and its underlying source.

### <a name="val-openwriter"></a>`openWriter`

```sml
val openWriter : dialect -> ByteSink.sink -> writer
```

`openWriter d sink` opens a streaming GFF3/GTF writer in dialect `d`.

### <a name="val-writerecord"></a>`writeRecord`

```sml
val writeRecord : writer * record -> unit
```

`writeRecord (w, item)` writes one feature record to `w`.

### <a name="val-closewriter"></a>`closeWriter`

```sml
val closeWriter : writer -> unit
```

`closeWriter w` flushes and closes `w`.

## Gene Hierarchy, Sequence Extraction &amp; Tabix

### <a name="val-buildgenemodels"></a>`buildGeneModels`

```sml
val buildGeneModels : BioLimits.limits -> record list -> gene_model list
```

`buildGeneModels lim recs` resolves `ID`/`Parent` (GFF3) or `gene_id`/`transcript_id` (GTF) links into cycle-checked gene models.

**Raises** [`BioError.BioError`](../../bio/sig/BIO_ERROR.md#exn-bioerror) with `Format` or `LimitExceeded` on cyclic `Parent` links or excessive hierarchy depth.

### <a name="val-extracttranscriptseq"></a>`extractTranscriptSeq`

```sml
val extractTranscriptSeq : BioFasta.indexed * transcript -> BioSeq.seq
```

`extractTranscriptSeq (fasta, tx)` fetches and splices all exons of `tx` in transcript 5'-to-3' orientation.

### <a name="val-extractcdsseq"></a>`extractCdsSeq`

```sml
val extractCdsSeq : BioFasta.indexed * transcript -> BioSeq.seq
```

`extractCdsSeq (fasta, tx)` fetches and splices CDS segments of `tx`, applying initial phase and reverse-complementing on `-` strand.

### <a name="val-toentries"></a>`toEntries`

```sml
val toEntries : record list -> record BioInterval.entry list
```

`toEntries recs` lifts GFF/GTF records into [`BioInterval.entry`](../../bio/sig/BIO_INTERVAL.md#type-entry) values.

### <a name="val-querytabix"></a>`queryTabix`

```sml
val queryTabix : read_config -> {
  source : ByteSource.source,
  index : BioIndex.tbi,
  region : BioCoord.region
} -> record list
```

`queryTabix cfg {source, index, region}` queries a BGZF+Tabix-indexed GFF3/GTF file for records overlapping `region`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-querytabix.source"></a>`source` | `ByteSource.source` |  |
| <a name="fld-querytabix.index"></a>`index` | `BioIndex.tbi` |  |
| <a name="fld-querytabix.region"></a>`region` | `BioCoord.region` |  |

---

<sub>Generated by runedoc from lib/bio/io/bio\_gff\_sig.sml; do not edit.</sub>
