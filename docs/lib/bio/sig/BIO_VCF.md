# signature BIO_VCF

[Bioinformatics](../README.md) &rsaquo; Science and engineering &rsaquo; **BIO_VCF**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 33 of 33 entries documented |
| Tests | not listed |
| Source | [lib/bio/bio\_vcf\_sig.sml](../../../../lib/bio/bio_vcf_sig.sml) |

## Synopsis

```sml
signature BIO_VCF
structure BioVcf :> BIO_VCF
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BioVcf`](../str/BioVcf.md) |  | [lib/bio/bio\_vcf.sml](../../../../lib/bio/bio_vcf.sml) |

Pure-SML Variant Call Format (VCF 4.2, 4.3, and 4.5) unified data model,
streaming reader/writer (plain, GZIP, and BGZF), Tabix/CSI region queries,
variant classification, and Tan et al. (2015) parsimonious left-normalization.

[`BioVcf.header`](#type-header) and [`BioVcf.record`](#type-record) are shared verbatim by [`BioBcf`](../str/BioBcf.md) and
[`BioPopGen`](../str/BioPopGen.md). Genomic `pos` is stored internally as 0-based [`BioCoord.pos`](../sig/BIO_COORD.md#type-pos)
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
  datatype <a href="#type-field_number">field_number</a> =
      <a href="#con-numfixed">NumFixed</a> of int
    | <a href="#con-numallele">NumAllele</a>
    | <a href="#con-numrefallele">NumRefAllele</a>
    | <a href="#con-numgenotype">NumGenotype</a>
    | <a href="#con-numunknown">NumUnknown</a>
  datatype <a href="#type-field_type">field_type</a> =
      <a href="#con-typeinteger">TypeInteger</a>
    | <a href="#con-typefloat">TypeFloat</a>
    | <a href="#con-typeflag">TypeFlag</a>
    | <a href="#con-typecharacter">TypeCharacter</a>
    | <a href="#con-typestring">TypeString</a>
  type <a href="#type-field_meta">field_meta</a> = {
    <a href="#fld-field_meta.id">id</a> : string,
    <a href="#fld-field_meta.number">number</a> : field_number,
    <a href="#fld-field_meta.fieldtype">fieldType</a> : field_type,
    <a href="#fld-field_meta.description">description</a> : string,
    <a href="#fld-field_meta.extra">extra</a> : (string * string) list
  }
  type <a href="#type-simple_meta">simple_meta</a> = {
    <a href="#fld-simple_meta.id">id</a> : string,
    <a href="#fld-simple_meta.description">description</a> : string,
    <a href="#fld-simple_meta.extra">extra</a> : (string * string) list
  }
  type <a href="#type-contig_meta">contig_meta</a> = {
    <a href="#fld-contig_meta.id">id</a> : string,
    <a href="#fld-contig_meta.length">length</a> : Int64.int option,
    <a href="#fld-contig_meta.extra">extra</a> : (string * string) list
  }
  type <a href="#type-header">header</a> = {
    <a href="#fld-header.fileformat">fileFormat</a> : string,
    <a href="#fld-header.contigs">contigs</a> : contig_meta vector,
    <a href="#fld-header.filters">filters</a> : simple_meta list,
    <a href="#fld-header.infos">infos</a> : field_meta list,
    <a href="#fld-header.formats">formats</a> : field_meta list,
    <a href="#fld-header.alts">alts</a> : simple_meta list,
    <a href="#fld-header.othermeta">otherMeta</a> : (string * string) list,
    <a href="#fld-header.samples">samples</a> : string vector
  }
  datatype <a href="#type-alt_allele">alt_allele</a> =
      <a href="#con-altbases">AltBases</a> of string
    | <a href="#con-altsymbolic">AltSymbolic</a> of string
    | <a href="#con-altbreakend">AltBreakend</a> of string
    | <a href="#con-altspanningdel">AltSpanningDel</a>
    | <a href="#con-altnonref">AltNonRef</a>
  datatype <a href="#type-variant_kind">variant_kind</a> =
      <a href="#con-kindref">KindRef</a>
    | <a href="#con-kindsnv">KindSnv</a>
    | <a href="#con-kindmnv">KindMnv</a>
    | <a href="#con-kindindel">KindIndel</a>
    | <a href="#con-kindsymbolic">KindSymbolic</a>
    | <a href="#con-kindbreakend">KindBreakend</a>
    | <a href="#con-kindmixed">KindMixed</a>
  type <a href="#type-gt_allele">gt_allele</a> = {
    <a href="#fld-gt_allele.allele">allele</a> : int option,
    <a href="#fld-gt_allele.phased">phased</a> : bool
  }
  type <a href="#type-genotype">genotype</a> = gt_allele list
  datatype <a href="#type-field_value">field_value</a> =
      <a href="#con-valflag">ValFlag</a>
    | <a href="#con-valints">ValInts</a> of int option list
    | <a href="#con-valfloats">ValFloats</a> of real option list
    | <a href="#con-valchars">ValChars</a> of char option list
    | <a href="#con-valstrings">ValStrings</a> of string option list
    | <a href="#con-valgenotype">ValGenotype</a> of genotype
  type <a href="#type-record">record</a> = {
    <a href="#fld-record.chrom">chrom</a> : string,
    <a href="#fld-record.pos">pos</a> : BioCoord.pos,
    <a href="#fld-record.ids">ids</a> : string list,
    <a href="#fld-record.refallele">refAllele</a> : string,
    <a href="#fld-record.altalleles">altAlleles</a> : alt_allele list,
    <a href="#fld-record.qual">qual</a> : real option,
    <a href="#fld-record.filters">filters</a> : string list,
    <a href="#fld-record.info">info</a> : (string * field_value) list,
    <a href="#fld-record.formatkeys">formatKeys</a> : string list,
    <a href="#fld-record.samples">samples</a> : (string * field_value) list vector
  }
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
datatype field_number =
    NumFixed of int
  | NumAllele
  | NumRefAllele
  | NumGenotype
  | NumUnknown
```

VCF INFO/FORMAT field cardinality specification (`Number=`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-numfixed"></a>`NumFixed` | `int` | Fixed count (`0`, `1`, `2`, ...). |
| <a name="con-numallele"></a>`NumAllele` |  | `A`: one value per alternate allele. |
| <a name="con-numrefallele"></a>`NumRefAllele` |  | `R`: one value per allele including REF. |
| <a name="con-numgenotype"></a>`NumGenotype` |  | `G`: one value per possible genotype. |
| <a name="con-numunknown"></a>`NumUnknown` |  | `.`: variable or unknown count. |

### <a name="type-field_type"></a>`field_type`

```sml
datatype field_type =
    TypeInteger
  | TypeFloat
  | TypeFlag
  | TypeCharacter
  | TypeString
```

VCF INFO/FORMAT scalar value type (`Type=`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-typeinteger"></a>`TypeInteger` |  |  |
| <a name="con-typefloat"></a>`TypeFloat` |  |  |
| <a name="con-typeflag"></a>`TypeFlag` |  |  |
| <a name="con-typecharacter"></a>`TypeCharacter` |  |  |
| <a name="con-typestring"></a>`TypeString` |  |  |

### <a name="type-field_meta"></a>`field_meta`

```sml
type field_meta = {
  id : string,
  number : field_number,
  fieldType : field_type,
  description : string,
  extra : (string * string) list
}
```

Structured `##INFO` or `##FORMAT` header metadata line.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-field_meta.id"></a>`id` | `string` |  |
| <a name="fld-field_meta.number"></a>`number` | `field_number` |  |
| <a name="fld-field_meta.fieldtype"></a>`fieldType` | `field_type` |  |
| <a name="fld-field_meta.description"></a>`description` | `string` |  |
| <a name="fld-field_meta.extra"></a>`extra` | `(string * string) list` |  |

### <a name="type-simple_meta"></a>`simple_meta`

```sml
type simple_meta = {
  id : string,
  description : string,
  extra : (string * string) list
}
```

Structured `##FILTER` or `##ALT` header metadata line.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-simple_meta.id"></a>`id` | `string` |  |
| <a name="fld-simple_meta.description"></a>`description` | `string` |  |
| <a name="fld-simple_meta.extra"></a>`extra` | `(string * string) list` |  |

### <a name="type-contig_meta"></a>`contig_meta`

```sml
type contig_meta = {
  id : string,
  length : Int64.int option,
  extra : (string * string) list
}
```

Structured `##contig` header entry.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-contig_meta.id"></a>`id` | `string` |  |
| <a name="fld-contig_meta.length"></a>`length` | `Int64.int option` |  |
| <a name="fld-contig_meta.extra"></a>`extra` | `(string * string) list` |  |

### <a name="type-header"></a>`header`

```sml
type header = {
  fileFormat : string,
  contigs : contig_meta vector,
  filters : simple_meta list,
  infos : field_meta list,
  formats : field_meta list,
  alts : simple_meta list,
  otherMeta : (string * string) list,
  samples : string vector
}
```

Complete parsed VCF/BCF header shared by [`BioVcf`](../str/BioVcf.md) and [`BioBcf`](../str/BioBcf.md).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-header.fileformat"></a>`fileFormat` | `string` |  |
| <a name="fld-header.contigs"></a>`contigs` | `contig_meta vector` |  |
| <a name="fld-header.filters"></a>`filters` | `simple_meta list` |  |
| <a name="fld-header.infos"></a>`infos` | `field_meta list` |  |
| <a name="fld-header.formats"></a>`formats` | `field_meta list` |  |
| <a name="fld-header.alts"></a>`alts` | `simple_meta list` |  |
| <a name="fld-header.othermeta"></a>`otherMeta` | `(string * string) list` |  |
| <a name="fld-header.samples"></a>`samples` | `string vector` |  |

## Variant, Allele, Genotype &amp; Typed INFO/FORMAT Values

### <a name="type-alt_allele"></a>`alt_allele`

```sml
datatype alt_allele =
    AltBases of string
  | AltSymbolic of string
  | AltBreakend of string
  | AltSpanningDel
  | AltNonRef
```

Parsed VCF ALT allele classification.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-altbases"></a>`AltBases` | `string` | Concrete nucleotide replacement sequence. |
| <a name="con-altsymbolic"></a>`AltSymbolic` | `string` | Symbolic allele such as `<DEL>`, `<INS>`, `<DUP>`, `<CNV>`. |
| <a name="con-altbreakend"></a>`AltBreakend` | `string` | Structural-variant breakend notation (`t[p[`, `]p]t`, etc.). |
| <a name="con-altspanningdel"></a>`AltSpanningDel` |  | Upstream spanning deletion `*`. |
| <a name="con-altnonref"></a>`AltNonRef` |  | gVCF `<NON_REF>` / `<*>` reference block allele. |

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
type gt_allele = {
  allele : int option,
  phased : bool
}
```

Single allele call inside a sample genotype (`GT`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gt_allele.allele"></a>`allele` | `int option` | `SOME 0` for REF, `SOME k` for ALT k, `NONE` for missing `.`. |
| <a name="fld-gt_allele.phased"></a>`phased` | `bool` | `true` if preceded by `\|` rather than `/`. |

### <a name="type-genotype"></a>`genotype`

```sml
type genotype = gt_allele list
```

Parsed arbitrary-ploidy sample genotype (`GT`).

### <a name="type-field_value"></a>`field_value`

```sml
datatype field_value =
    ValFlag
  | ValInts of int option list
  | ValFloats of real option list
  | ValChars of char option list
  | ValStrings of string option list
  | ValGenotype of genotype
```

Typed value stored in an INFO or per-sample FORMAT field.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-valflag"></a>`ValFlag` |  |  |
| <a name="con-valints"></a>`ValInts` | `int option list` |  |
| <a name="con-valfloats"></a>`ValFloats` | `real option list` |  |
| <a name="con-valchars"></a>`ValChars` | `char option list` |  |
| <a name="con-valstrings"></a>`ValStrings` | `string option list` |  |
| <a name="con-valgenotype"></a>`ValGenotype` | `genotype` |  |

### <a name="type-record"></a>`record`

```sml
type record = {
  chrom : string,
  pos : BioCoord.pos,
  ids : string list,
  refAllele : string,
  altAlleles : alt_allele list,
  qual : real option,
  filters : string list,
  info : (string * field_value) list,
  formatKeys : string list,
  samples : (string * field_value) list vector
}
```

Canonical VCF/BCF variant record shared by [`BioVcf`](../str/BioVcf.md), [`BioBcf`](../str/BioBcf.md), and [`BioPopGen`](../str/BioPopGen.md).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-record.chrom"></a>`chrom` | `string` |  |
| <a name="fld-record.pos"></a>`pos` | `BioCoord.pos` | 0-based start position of `refAllele`. |
| <a name="fld-record.ids"></a>`ids` | `string list` | Empty list corresponds to `.`. |
| <a name="fld-record.refallele"></a>`refAllele` | `string` |  |
| <a name="fld-record.altalleles"></a>`altAlleles` | `alt_allele list` |  |
| <a name="fld-record.qual"></a>`qual` | `real option` |  |
| <a name="fld-record.filters"></a>`filters` | `string list` | Empty for `.`, `["PASS"]` for passing. |
| <a name="fld-record.info"></a>`info` | `(string * field_value) list` |  |
| <a name="fld-record.formatkeys"></a>`formatKeys` | `string list` |  |
| <a name="fld-record.samples"></a>`samples` | `(string * field_value) list vector` |  |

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

Strict default VCF read config with [`BioLimits.defaultLimits`](../sig/BIO_LIMITS.md#val-defaultlimits).

### <a name="val-recordregion"></a>`recordRegion`

```sml
val recordRegion : record -> BioCoord.region
```

`recordRegion item` returns the 0-based half-open [`BioCoord.region`](../sig/BIO_COORD.md#type-region) spanned by `item` (honoring `INFO/END` for symbolic variants).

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

**Raises** [`BioError.BioError`](../sig/BIO_ERROR.md#exn-bioerror) with `Format` on malformed genotype syntax.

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

**Raises** [`BioError.BioError`](../sig/BIO_ERROR.md#exn-bioerror) with `ReferenceMismatch` if `refAllele` disagrees with `fasta`.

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

<sub>Generated by runedoc from lib/bio/bio\_vcf\_sig.sml; do not edit.</sub>
