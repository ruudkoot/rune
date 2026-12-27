# signature BIO_PAF

[Bioinformatics I/O](../README.md) &rsaquo; Science and engineering &rsaquo; **BIO_PAF**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 20 of 20 entries documented |
| Tests | not listed |
| Source | [lib/bio/io/bio\_paf\_sig.sml](../../../../lib/bio/io/bio_paf_sig.sml) |

## Synopsis

```sml
signature BIO_PAF
structure BioPaf :> BIO_PAF
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BioPaf`](../str/BioPaf.md) |  | [lib/bio/io/bio\_paf.sml](../../../../lib/bio/io/bio_paf.sml) |

Pure-SML minimap2 Pairwise mApping Format (PAF) streaming reader/writer,
SAM-style typed auxiliary tags (`cg`, `tp`, `dv`, `NM`), and `cs` short/long
difference-string parser and generator.

## Contents

[Types](#types) &middot;
[Default Config &amp; Parsing](#default-config--parsing) &middot;
[cs String, CIGAR &amp; Region Helpers](#cs-string-cigar--region-helpers)

## Interface

<pre>
signature BIO_PAF =
sig
  datatype <a href="#type-cs_op">cs_op</a> =
      <a href="#con-csmatchlen">CsMatchLen</a> of int
    | <a href="#con-csmatchseq">CsMatchSeq</a> of string
    | <a href="#con-cssub">CsSub</a> of char * char
    | <a href="#con-csins">CsIns</a> of string
    | <a href="#con-csdel">CsDel</a> of string
    | <a href="#con-csintron">CsIntron</a> of {
        <a href="#fld-csintron.donor">donor</a> : string,
        <a href="#fld-csintron.length">length</a> : int,
        <a href="#fld-csintron.acceptor">acceptor</a> : string
      }
  type <a href="#type-record">record</a> = {
    <a href="#fld-record.queryname">queryName</a> : string,
    <a href="#fld-record.querylength">queryLength</a> : Int64.int,
    <a href="#fld-record.queryspan">querySpan</a> : BioCoord.span,
    <a href="#fld-record.strand">strand</a> : BioCoord.strand,
    <a href="#fld-record.targetname">targetName</a> : string,
    <a href="#fld-record.targetlength">targetLength</a> : Int64.int,
    <a href="#fld-record.targetspan">targetSpan</a> : BioCoord.span,
    <a href="#fld-record.residuematches">residueMatches</a> : Int64.int,
    <a href="#fld-record.alignblocklen">alignBlockLen</a> : Int64.int,
    <a href="#fld-record.mapq">mapq</a> : int,
    <a href="#fld-record.tags">tags</a> : BioSam.aux_tag list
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
  val <a href="#val-parsecs">parseCs</a> : string -&gt; cs_op list
  val <a href="#val-formatcs">formatCs</a> : cs_op list -&gt; string
  val <a href="#val-cigarof">cigarOf</a> : record -&gt; BioSam.cigar_op list option
  val <a href="#val-targetregion">targetRegion</a> : record -&gt; BioCoord.region
  val <a href="#val-queryregion">queryRegion</a> : record -&gt; BioCoord.region
  val <a href="#val-blastidentity">blastIdentity</a> : record -&gt; real
end
</pre>

## Types

### <a name="type-cs_op"></a>`cs_op`

```sml
datatype cs_op =
    CsMatchLen of int
  | CsMatchSeq of string
  | CsSub of char * char
  | CsIns of string
  | CsDel of string
  | CsIntron of {
      donor : string,
      length : int,
      acceptor : string
    }
```

Single operation inside a minimap2 `cs` difference string.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-csmatchlen"></a>`CsMatchLen` | `int` | `:N`: `N` identical bases (short `cs`). |
| <a name="con-csmatchseq"></a>`CsMatchSeq` | `string` | `=ACGT`: exact matching sequence (long `cs`). |
| <a name="con-cssub"></a>`CsSub` | `char * char` | `*ra`: substitution from reference `r` to query `a`. |
| <a name="con-csins"></a>`CsIns` | `string` | `+acgt`: insertion in query. |
| <a name="con-csdel"></a>`CsDel` | `string` | `-acgt`: deletion from reference. |
| <a name="con-csintron"></a>`CsIntron` | `{ donor : string, length : int, acceptor : string }` | `~gt123ag`: spliced intron. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-csintron.donor"></a>`donor` | `string` | 2-bp donor splice motif. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-csintron.length"></a>`length` | `int` | Intron length. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-csintron.acceptor"></a>`acceptor` | `string` | 2-bp acceptor splice motif. |

### <a name="type-record"></a>`record`

```sml
type record = {
  queryName : string,
  queryLength : Int64.int,
  querySpan : BioCoord.span,
  strand : BioCoord.strand,
  targetName : string,
  targetLength : Int64.int,
  targetSpan : BioCoord.span,
  residueMatches : Int64.int,
  alignBlockLen : Int64.int,
  mapq : int,
  tags : BioSam.aux_tag list
}
```

Single PAF alignment record (12 mandatory columns + optional typed tags).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-record.queryname"></a>`queryName` | `string` |  |
| <a name="fld-record.querylength"></a>`queryLength` | `Int64.int` |  |
| <a name="fld-record.queryspan"></a>`querySpan` | `BioCoord.span` | 0-based half-open `[qstart, qend)`. |
| <a name="fld-record.strand"></a>`strand` | `BioCoord.strand` | `Plus` or `Minus` relative strand. |
| <a name="fld-record.targetname"></a>`targetName` | `string` |  |
| <a name="fld-record.targetlength"></a>`targetLength` | `Int64.int` |  |
| <a name="fld-record.targetspan"></a>`targetSpan` | `BioCoord.span` | 0-based half-open `[tstart, tend)`. |
| <a name="fld-record.residuematches"></a>`residueMatches` | `Int64.int` |  |
| <a name="fld-record.alignblocklen"></a>`alignBlockLen` | `Int64.int` |  |
| <a name="fld-record.mapq"></a>`mapq` | `int` | `0..255` (`255` \= missing). |
| <a name="fld-record.tags"></a>`tags` | `BioSam.aux_tag list` |  |

### <a name="type-read_config"></a>`read_config`

```sml
type read_config = {
  mode : BioError.parse_mode,
  limits : BioLimits.limits
}
```

Configuration for PAF reading.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-read_config.mode"></a>`mode` | `BioError.parse_mode` |  |
| <a name="fld-read_config.limits"></a>`limits` | `BioLimits.limits` |  |

### <a name="type-reader"></a>`reader`

```sml
type reader
```

Mutable O(1)-memory streaming PAF reader.

### <a name="type-writer"></a>`writer`

```sml
type writer
```

Mutable O(1)-memory streaming PAF writer.

## Default Config &amp; Parsing

### <a name="val-defaultreadconfig"></a>`defaultReadConfig`

```sml
val defaultReadConfig : read_config
```

Strict default PAF read config with [`BioLimits.defaultLimits`](../../bio/sig/BIO_LIMITS.md#val-defaultlimits).

### <a name="val-parse"></a>`parse`

```sml
val parse : read_config -> string -> record list
```

`parse cfg text` parses all PAF records from `text`.

**Raises** [`BioError.BioError`](../../bio/sig/BIO_ERROR.md#exn-bioerror) with `Format`, `Coordinate`, or `LimitExceeded`.

### <a name="val-format"></a>`format`

```sml
val format : record list -> string
```

`format recs` formats `recs` as tab-delimited PAF lines.

### <a name="val-openreader"></a>`openReader`

```sml
val openReader : read_config -> ByteSource.source -> reader
```

`openReader cfg src` opens a streaming PAF reader over plain, GZIP, or BGZF `src`.

### <a name="val-nextrecord"></a>`nextRecord`

```sml
val nextRecord : reader -> record option
```

`nextRecord r` returns the next PAF record, or `NONE` at EOF.

### <a name="val-closereader"></a>`closeReader`

```sml
val closeReader : reader -> unit
```

`closeReader r` closes `r` and its underlying source.

### <a name="val-openwriter"></a>`openWriter`

```sml
val openWriter : ByteSink.sink -> writer
```

`openWriter sink` opens a streaming PAF writer to `sink`.

### <a name="val-writerecord"></a>`writeRecord`

```sml
val writeRecord : writer * record -> unit
```

`writeRecord (w, item)` writes one PAF record to `w`.

### <a name="val-closewriter"></a>`closeWriter`

```sml
val closeWriter : writer -> unit
```

`closeWriter w` flushes and closes `w`.

## cs String, CIGAR &amp; Region Helpers

### <a name="val-parsecs"></a>`parseCs`

```sml
val parseCs : string -> cs_op list
```

`parseCs s` parses a minimap2 short or long `cs` difference string into `cs_op list`.

**Raises** [`BioError.BioError`](../../bio/sig/BIO_ERROR.md#exn-bioerror) with `Format` on malformed `cs` syntax.

### <a name="val-formatcs"></a>`formatCs`

```sml
val formatCs : cs_op list -> string
```

`formatCs ops` formats `ops` as a minimap2 `cs` string.

### <a name="val-cigarof"></a>`cigarOf`

```sml
val cigarOf : record -> BioSam.cigar_op list option
```

`cigarOf item` parses the `cg:Z` CIGAR tag of `item` if present.

### <a name="val-targetregion"></a>`targetRegion`

```sml
val targetRegion : record -> BioCoord.region
```

`targetRegion item` returns the target [`BioCoord.region`](../../bio/sig/BIO_COORD.md#type-region) of `item`.

### <a name="val-queryregion"></a>`queryRegion`

```sml
val queryRegion : record -> BioCoord.region
```

`queryRegion item` returns the query [`BioCoord.region`](../../bio/sig/BIO_COORD.md#type-region) of `item`.

### <a name="val-blastidentity"></a>`blastIdentity`

```sml
val blastIdentity : record -> real
```

`blastIdentity item` computes `residueMatches / alignBlockLen` (or `0.0` if `alignBlockLen = 0`).

---

<sub>Generated by runedoc from lib/bio/io/bio\_paf\_sig.sml; do not edit.</sub>
