# signature BIO_VCF

[Bioinformatics I/O](../README.md) &rsaquo; Science and engineering &rsaquo; **BIO_VCF**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 33 of 33 entries documented |
| Tests | not listed |
| Source | [lib/bio/io/bio\_vcf\_sig.sml](../../../../lib/bio/io/bio_vcf_sig.sml) |

## Synopsis

```sml
signature BIO_VCF
structure BioVcf :> BIO_VCF
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BioVcf`](../str/BioVcf.md) |  | [lib/bio/io/bio\_vcf.sml](../../../../lib/bio/io/bio_vcf.sml) |

Pure-SML Variant Call Format (VCF 4.2, 4.3, and 4.5) unified data model,
streaming reader/writer (plain, GZIP, and BGZF), Tabix/CSI region queries,
variant classification, and Tan et al. (2015) parsimonious left-normalization.

[`BioVcf.header`](#type-header) and [`BioVcf.record`](#type-record) are shared verbatim by [`BioBcf`](../str/BioBcf.md) and
[`BioPopGen`](../../bio/str/BioPopGen.md). Genomic `pos` is stored internally as 0-based [`BioCoord.pos`](../../bio/sig/BIO_COORD.md#type-pos)
and converted at the 1-based VCF text boundary.

## Contents

[Header Types](#header-types) &middot;
[Variant, Allele, Genotype &amp; Typed INFO/FORMAT Values](#variant-allele-genotype--typed-infoformat-values) &middot;
[Default Config &amp; Record Helpers](#default-config--record-helpers) &middot;
[Streaming I/O &amp; Tabix / CSI Queries](#streaming-io--tabix--csi-queries)

## Interface

<pre>
signature BIO_VCF =
sig
  datatype <a href="#type-field_number">field_number</a> = datatype BioPopGen.field_number
  datatype <a href="#type-field_type">field_type</a> = datatype BioPopGen.field_type
  type <a href="#type-field_meta">field_meta</a> = BioPopGen.field_meta
  type <a href="#type-simple_meta">simple_meta</a> = BioPopGen.simple_meta
  type <a href="#type-contig_meta">contig_meta</a> = BioPopGen.contig_meta
  type <a href="#type-header">header</a> = BioPopGen.vcf_header
  datatype <a href="#type-alt_allele">alt_allele</a> = datatype BioPopGen.alt_allele
  datatype <a href="#type-variant_kind">variant_kind</a> =
      <a href="#con-kindref">KindRef</a>
    | <a href="#con-kindsnv">KindSnv</a>
    | <a href="#con-kindmnv">KindMnv</a>
    | <a href="#con-kindindel">KindIndel</a>
    | <a href="#con-kindsymbolic">KindSymbolic</a>
    | <a href="#con-kindbreakend">KindBreakend</a>
    | <a href="#con-kindmixed">KindMixed</a>
  type <a href="#type-gt_allele">gt_allele</a> = BioPopGen.gt_allele
  type <a href="#type-genotype">genotype</a> = BioPopGen.genotype
  datatype <a href="#type-field_value">field_value</a> = datatype BioPopGen.field_value
  type <a href="#type-record">record</a> = BioPopGen.variant_record
  type <a href="#type-read_config">read_config</a> = {
    <a href="#fld-read_config.mode">mode</a> : BioError.parse_mode,
    <a href="#fld-read_config.limits">limits</a> : BioLimits.limits
  }
  type <a href="#type-reader">reader</a>
  type <a href="#type-writer">writer</a>
  val <a href="#val-defaultreadconfig">defaultReadConfig</a> : read_config
  val <a href="#val-recordregion">recordRegion</a> : record -&gt; BioCoord.region
  val <a href="#val-classify">classify</a> : record -&gt; variant_kind
  val <a href="#val-parsegenotype">parseGenotype</a> : string -&gt; genotype
  val <a href="#val-formatgenotype">formatGenotype</a> : genotype -&gt; string
  val <a href="#val-findinfo">findInfo</a> : record * string -&gt; field_value option
  val <a href="#val-findsampleformat">findSampleFormat</a> : record * int * string -&gt; field_value option
  val <a href="#val-normalize">normalize</a> : BioFasta.indexed * record -&gt; record
  val <a href="#val-parseheader">parseHeader</a> : read_config -&gt; string -&gt; header
  val <a href="#val-formatheader">formatHeader</a> : header -&gt; string
  val <a href="#val-openreader">openReader</a> : read_config -&gt; ByteSource.source -&gt; reader
  val <a href="#val-headerof">headerOf</a> : reader -&gt; header
  val <a href="#val-nextrecord">nextRecord</a> : reader -&gt; record option
  val <a href="#val-closereader">closeReader</a> : reader -&gt; unit
  val <a href="#val-openwriter">openWriter</a> : header * ByteSink.sink -&gt; writer
  val <a href="#val-writerecord">writeRecord</a> : writer * record -&gt; unit
  val <a href="#val-closewriter">closeWriter</a> : writer -&gt; unit
  val <a href="#val-querytabix">queryTabix</a> : read_config -&gt; {
    <a href="#fld-querytabix.source">source</a> : ByteSource.source,
    <a href="#fld-querytabix.index">index</a> : BioIndex.tbi,
    <a href="#fld-querytabix.region">region</a> : BioCoord.region
  } -&gt; record list
end
</pre>

## Header Types

### <a name="type-field_number"></a>`field_number`

```sml
datatype field_number = datatype BioPopGen.field_number
```

VCF INFO/FORMAT field cardinality specification (`Number=`).

### <a name="type-field_type"></a>`field_type`

```sml
datatype field_type = datatype BioPopGen.field_type
```

VCF INFO/FORMAT scalar value type (`Type=`).

### <a name="type-field_meta"></a>`field_meta`

```sml
type field_meta = BioPopGen.field_meta
```

Structured `##INFO` or `##FORMAT` header metadata line.

### <a name="type-simple_meta"></a>`simple_meta`

```sml
type simple_meta = BioPopGen.simple_meta
```

Structured `##FILTER` or `##ALT` header metadata line.

### <a name="type-contig_meta"></a>`contig_meta`

```sml
type contig_meta = BioPopGen.contig_meta
```

Structured `##contig` header entry.

### <a name="type-header"></a>`header`

```sml
type header = BioPopGen.vcf_header
```

Complete parsed VCF/BCF header shared by [`BioVcf`](../str/BioVcf.md) and [`BioBcf`](../str/BioBcf.md).

## Variant, Allele, Genotype &amp; Typed INFO/FORMAT Values

### <a name="type-alt_allele"></a>`alt_allele`

```sml
datatype alt_allele = datatype BioPopGen.alt_allele
```

Parsed VCF ALT allele classification.

### <a name="type-variant_kind"></a>`variant_kind`

```sml
datatype variant_kind =
    KindRef
  | KindSnv
  | KindMnv
  | KindIndel
  | KindSymbolic
  | KindBreakend
  | KindMixed
```

Coarse variant class derived from `(refAllele, altAlleles)`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-kindref"></a>`KindRef` |  |  |
| <a name="con-kindsnv"></a>`KindSnv` |  |  |
| <a name="con-kindmnv"></a>`KindMnv` |  |  |
| <a name="con-kindindel"></a>`KindIndel` |  |  |
| <a name="con-kindsymbolic"></a>`KindSymbolic` |  |  |
| <a name="con-kindbreakend"></a>`KindBreakend` |  |  |
| <a name="con-kindmixed"></a>`KindMixed` |  |  |

### <a name="type-gt_allele"></a>`gt_allele`

```sml
type gt_allele = BioPopGen.gt_allele
```

Single allele call inside a sample genotype (`GT`).

### <a name="type-genotype"></a>`genotype`

```sml
type genotype = BioPopGen.genotype
```

Parsed arbitrary-ploidy sample genotype (`GT`).

### <a name="type-field_value"></a>`field_value`

```sml
datatype field_value = datatype BioPopGen.field_value
```

Typed value stored in an INFO or per-sample FORMAT field.

### <a name="type-record"></a>`record`

```sml
type record = BioPopGen.variant_record
```

Canonical VCF/BCF variant record shared by [`BioVcf`](../str/BioVcf.md), [`BioBcf`](../str/BioBcf.md), and [`BioPopGen`](../../bio/str/BioPopGen.md).

### <a name="type-read_config"></a>`read_config`

```sml
type read_config = {
  mode : BioError.parse_mode,
  limits : BioLimits.limits
}
```

Configuration for VCF reading.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-read_config.mode"></a>`mode` | `BioError.parse_mode` |  |
| <a name="fld-read_config.limits"></a>`limits` | `BioLimits.limits` |  |

### <a name="type-reader"></a>`reader`

```sml
type reader
```

Mutable O(1)-memory streaming VCF reader (plain, GZIP, or BGZF).

### <a name="type-writer"></a>`writer`

```sml
type writer
```

Mutable O(1)-memory streaming VCF writer.

## Default Config &amp; Record Helpers

### <a name="val-defaultreadconfig"></a>`defaultReadConfig`

```sml
val defaultReadConfig : read_config
```

Strict default VCF read config with [`BioLimits.defaultLimits`](../../bio/sig/BIO_LIMITS.md#val-defaultlimits).

### <a name="val-recordregion"></a>`recordRegion`

```sml
val recordRegion : record -> BioCoord.region
```

`recordRegion item` returns the 0-based half-open [`BioCoord.region`](../../bio/sig/BIO_COORD.md#type-region) spanned by `item` (honoring `INFO/END` for symbolic variants).

### <a name="val-classify"></a>`classify`

```sml
val classify : record -> variant_kind
```

`classify item` returns the [`variant_kind`](#type-variant_kind) of `item`.

### <a name="val-parsegenotype"></a>`parseGenotype`

```sml
val parseGenotype : string -> genotype
```

`parseGenotype s` parses a VCF `GT` field (`"0/1"`, `"1|0"`, `"./."`, `"1"`).

**Raises** [`BioError.BioError`](../../bio/sig/BIO_ERROR.md#exn-bioerror) with `Format` on malformed genotype syntax.

### <a name="val-formatgenotype"></a>`formatGenotype`

```sml
val formatGenotype : genotype -> string
```

`formatGenotype gt` formats `gt` back into VCF `GT` notation.

### <a name="val-findinfo"></a>`findInfo`

```sml
val findInfo : record * string -> field_value option
```

`findInfo (item, key)` returns the typed INFO value for `key`, if present.

### <a name="val-findsampleformat"></a>`findSampleFormat`

```sml
val findSampleFormat : record * int * string -> field_value option
```

`findSampleFormat (item, sampleIdx, key)` returns the typed FORMAT value for `sampleIdx` and `key`.

### <a name="val-normalize"></a>`normalize`

```sml
val normalize : BioFasta.indexed * record -> record
```

`normalize (fasta, item)` applies Tan et al. (2015) parsimonious left-alignment normalization against `fasta`.

**Raises** [`BioError.BioError`](../../bio/sig/BIO_ERROR.md#exn-bioerror) with `ReferenceMismatch` if `refAllele` disagrees with `fasta`.

## Streaming I/O &amp; Tabix / CSI Queries

### <a name="val-parseheader"></a>`parseHeader`

```sml
val parseHeader : read_config -> string -> header
```

`parseHeader cfg text` parses VCF `##` meta lines and `#CHROM` header line.

### <a name="val-formatheader"></a>`formatHeader`

```sml
val formatHeader : header -> string
```

`formatHeader hdr` formats `hdr` as canonical VCF header lines.

### <a name="val-openreader"></a>`openReader`

```sml
val openReader : read_config -> ByteSource.source -> reader
```

`openReader cfg src` opens a streaming VCF reader over plain, GZIP, or BGZF `src`.

### <a name="val-headerof"></a>`headerOf`

```sml
val headerOf : reader -> header
```

`headerOf r` returns the parsed [`header`](#type-header) of `r`.

### <a name="val-nextrecord"></a>`nextRecord`

```sml
val nextRecord : reader -> record option
```

`nextRecord r` decodes the next VCF record in O(1) memory, or `NONE` at EOF.

### <a name="val-closereader"></a>`closeReader`

```sml
val closeReader : reader -> unit
```

`closeReader r` closes `r` and its underlying source.

### <a name="val-openwriter"></a>`openWriter`

```sml
val openWriter : header * ByteSink.sink -> writer
```

`openWriter (hdr, sink)` writes `hdr` and opens a streaming VCF writer to `sink`.

### <a name="val-writerecord"></a>`writeRecord`

```sml
val writeRecord : writer * record -> unit
```

`writeRecord (w, item)` streams `item` as a tab-delimited VCF line to `w`.

### <a name="val-closewriter"></a>`closeWriter`

```sml
val closeWriter : writer -> unit
```

`closeWriter w` flushes and closes `w`.

### <a name="val-querytabix"></a>`queryTabix`

```sml
val queryTabix : read_config -> {
  source : ByteSource.source,
  index : BioIndex.tbi,
  region : BioCoord.region
} -> record list
```

`queryTabix cfg {source, index, region}` queries a BGZF+Tabix-indexed VCF for records overlapping `region`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-querytabix.source"></a>`source` | `ByteSource.source` |  |
| <a name="fld-querytabix.index"></a>`index` | `BioIndex.tbi` |  |
| <a name="fld-querytabix.region"></a>`region` | `BioCoord.region` |  |

---

<sub>Generated by runedoc from lib/bio/io/bio\_vcf\_sig.sml; do not edit.</sub>
