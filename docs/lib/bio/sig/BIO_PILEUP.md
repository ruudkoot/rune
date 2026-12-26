# signature BIO_PILEUP

[Bioinformatics](../README.md) &rsaquo; Science and engineering &rsaquo; **BIO_PILEUP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 22 of 22 entries documented |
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

Streaming alignment pileup engine over coordinate-sorted `BioSam`, `BioBam`,
and `BioCram` streams: per-locus base/quality/strand/indel columns, depth
histograms, consensus calling, and diploid Phred-scaled genotype likelihoods
(`GL`/`PL`) bridging directly to `BioVcf`.

## Contents

[Shared Alignment Data Model Types (re-exported by \`BioSam\`)](#shared-alignment-data-model-types-re-exported-by-biosam) &middot;
[Types](#types) &middot;
[Default Config &amp; Streaming Pileup](#default-config--streaming-pileup)

## Interface

<pre>
signature BIO_PILEUP =
sig
  datatype <a href="#type-sort_order">sort_order</a> =
      <a href="#con-sortunknown">SortUnknown</a>
    | <a href="#con-sortunsorted">SortUnsorted</a>
    | <a href="#con-sortqueryname">SortQueryname</a>
    | <a href="#con-sortcoordinate">SortCoordinate</a>
  type <a href="#type-ref_seq">ref_seq</a> = {
    <a href="#fld-ref_seq.name">name</a> : string,
    <a href="#fld-ref_seq.length">length</a> : Int64.int,
    <a href="#fld-ref_seq.md5">md5</a> : string option,
    <a href="#fld-ref_seq.uri">uri</a> : string option,
    <a href="#fld-ref_seq.extra">extra</a> : (string * string) list
  }
  type <a href="#type-read_group">read_group</a> = {
    <a href="#fld-read_group.id">id</a> : string,
    <a href="#fld-read_group.tags">tags</a> : (string * string) list
  }
  type <a href="#type-program">program</a> = {
    <a href="#fld-program.id">id</a> : string,
    <a href="#fld-program.tags">tags</a> : (string * string) list
  }
  type <a href="#type-sam_header">sam_header</a> = {
    <a href="#fld-sam_header.version">version</a> : string,
    <a href="#fld-sam_header.sortorder">sortOrder</a> : sort_order,
    <a href="#fld-sam_header.grouporder">groupOrder</a> : string option,
    <a href="#fld-sam_header.refseqs">refSeqs</a> : ref_seq vector,
    <a href="#fld-sam_header.readgroups">readGroups</a> : read_group list,
    <a href="#fld-sam_header.programs">programs</a> : program list,
    <a href="#fld-sam_header.comments">comments</a> : string list
  }
  datatype <a href="#type-aux_array">aux_array</a> =
      <a href="#con-arri8">ArrI8</a> of int vector
    | <a href="#con-arru8">ArrU8</a> of Word8Vector.vector
    | <a href="#con-arri16">ArrI16</a> of int vector
    | <a href="#con-arru16">ArrU16</a> of int vector
    | <a href="#con-arri32">ArrI32</a> of Int32.int vector
    | <a href="#con-arru32">ArrU32</a> of Word32.word vector
    | <a href="#con-arrf32">ArrF32</a> of real vector
  datatype <a href="#type-aux_value">aux_value</a> =
      <a href="#con-auxchar">AuxChar</a> of char
    | <a href="#con-auxint">AuxInt</a> of Int64.int
    | <a href="#con-auxfloat">AuxFloat</a> of real
    | <a href="#con-auxstring">AuxString</a> of string
    | <a href="#con-auxhex">AuxHex</a> of Word8Vector.vector
    | <a href="#con-auxarray">AuxArray</a> of aux_array
  type <a href="#type-aux_tag">aux_tag</a> = string * aux_value
  type <a href="#type-sam_record">sam_record</a> = {
    <a href="#fld-sam_record.qname">qname</a> : string,
    <a href="#fld-sam_record.flag">flag</a> : Word16.word,
    <a href="#fld-sam_record.refid">refId</a> : int option,
    <a href="#fld-sam_record.pos">pos</a> : BioCoord.pos option,
    <a href="#fld-sam_record.mapq">mapq</a> : int option,
    <a href="#fld-sam_record.cigar">cigar</a> : BioAlign.cigar_op list,
    <a href="#fld-sam_record.materefid">mateRefId</a> : int option,
    <a href="#fld-sam_record.matepos">matePos</a> : BioCoord.pos option,
    <a href="#fld-sam_record.tlen">tlen</a> : Int64.int,
    <a href="#fld-sam_record.seq">seq</a> : BioSeq.seq option,
    <a href="#fld-sam_record.qual">qual</a> : BioSeq.qual option,
    <a href="#fld-sam_record.aux">aux</a> : aux_tag list
  }
  type <a href="#type-ref_source">ref_source</a> = {
    <a href="#fld-ref_source.contiglength">contigLength</a> : string -&gt; Int64.int option,
    <a href="#fld-ref_source.fetch">fetch</a> : BioCoord.region -&gt; BioSeq.seq
  }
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
    <a href="#fld-config.reference">reference</a> : ref_source option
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
    <a href="#fld-openengine.header">header</a> : sam_header,
    <a href="#fld-openengine.nextrecord">nextRecord</a> : unit -&gt; sam_record option
  } -&gt; engine
  val <a href="#val-nextcolumn">nextColumn</a> : engine -&gt; column option
  val <a href="#val-calllocus">callLocus</a> : {<a href="#fld-calllocus.priorhet">priorHet</a> : real} -&gt; column -&gt; locus_call
  val <a href="#val-locuscalltovcf">locusCallToVcf</a> : BioPopGen.vcf_header * string * locus_call -&gt; BioPopGen.variant_record
  val <a href="#val-summarizedepth">summarizeDepth</a> : {<a href="#fld-summarizedepth.thresholds">thresholds</a> : int list} -&gt; engine * BioCoord.region -&gt; depth_summary
end
</pre>

## Shared Alignment Data Model Types (re-exported by \`BioSam\`)

### <a name="type-sort_order"></a>`sort_order`

```sml
datatype sort_order =
    SortUnknown
  | SortUnsorted
  | SortQueryname
  | SortCoordinate
```

SAM `@HD SO` sort order tag.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-sortunknown"></a>`SortUnknown` |  | Sort order unknown or unspecified. |
| <a name="con-sortunsorted"></a>`SortUnsorted` |  | Unsorted alignments. |
| <a name="con-sortqueryname"></a>`SortQueryname` |  | Sorted by query read name. |
| <a name="con-sortcoordinate"></a>`SortCoordinate` |  | Sorted by reference sequence ID and 0-based position. |

### <a name="type-ref_seq"></a>`ref_seq`

```sml
type ref_seq = {
  name : string,
  length : Int64.int,
  md5 : string option,
  uri : string option,
  extra : (string * string) list
}
```

SAM `@SQ` reference sequence dictionary entry.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ref_seq.name"></a>`name` | `string` |  |
| <a name="fld-ref_seq.length"></a>`length` | `Int64.int` |  |
| <a name="fld-ref_seq.md5"></a>`md5` | `string option` |  |
| <a name="fld-ref_seq.uri"></a>`uri` | `string option` |  |
| <a name="fld-ref_seq.extra"></a>`extra` | `(string * string) list` |  |

### <a name="type-read_group"></a>`read_group`

```sml
type read_group = {
  id : string,
  tags : (string * string) list
}
```

SAM `@RG` read group entry.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-read_group.id"></a>`id` | `string` |  |
| <a name="fld-read_group.tags"></a>`tags` | `(string * string) list` |  |

### <a name="type-program"></a>`program`

```sml
type program = {
  id : string,
  tags : (string * string) list
}
```

SAM `@PG` program entry.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-program.id"></a>`id` | `string` |  |
| <a name="fld-program.tags"></a>`tags` | `(string * string) list` |  |

### <a name="type-sam_header"></a>`sam_header`

```sml
type sam_header = {
  version : string,
  sortOrder : sort_order,
  groupOrder : string option,
  refSeqs : ref_seq vector,
  readGroups : read_group list,
  programs : program list,
  comments : string list
}
```

Parsed SAM/BAM/CRAM header shared across [`BioPileup`](../str/BioPileup.md), `BioSam`, `BioBam`, and `BioCram`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sam_header.version"></a>`version` | `string` |  |
| <a name="fld-sam_header.sortorder"></a>`sortOrder` | `sort_order` |  |
| <a name="fld-sam_header.grouporder"></a>`groupOrder` | `string option` |  |
| <a name="fld-sam_header.refseqs"></a>`refSeqs` | `ref_seq vector` |  |
| <a name="fld-sam_header.readgroups"></a>`readGroups` | `read_group list` |  |
| <a name="fld-sam_header.programs"></a>`programs` | `program list` |  |
| <a name="fld-sam_header.comments"></a>`comments` | `string list` |  |

### <a name="type-aux_array"></a>`aux_array`

```sml
datatype aux_array =
    ArrI8 of int vector
  | ArrU8 of Word8Vector.vector
  | ArrI16 of int vector
  | ArrU16 of int vector
  | ArrI32 of Int32.int vector
  | ArrU32 of Word32.word vector
  | ArrF32 of real vector
```

Typed SAMv1 auxiliary tag array (`B:<type>,...`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-arri8"></a>`ArrI8` | `int vector` | Signed 8-bit integer array (`c`). |
| <a name="con-arru8"></a>`ArrU8` | `Word8Vector.vector` | Unsigned 8-bit integer array (`C`). |
| <a name="con-arri16"></a>`ArrI16` | `int vector` | Signed 16-bit integer array (`s`). |
| <a name="con-arru16"></a>`ArrU16` | `int vector` | Unsigned 16-bit integer array (`S`). |
| <a name="con-arri32"></a>`ArrI32` | `Int32.int vector` | Signed 32-bit integer array (`i`). |
| <a name="con-arru32"></a>`ArrU32` | `Word32.word vector` | Unsigned 32-bit integer array (`I`). |
| <a name="con-arrf32"></a>`ArrF32` | `real vector` | 32-bit floating-point array (`f`). |

### <a name="type-aux_value"></a>`aux_value`

```sml
datatype aux_value =
    AuxChar of char
  | AuxInt of Int64.int
  | AuxFloat of real
  | AuxString of string
  | AuxHex of Word8Vector.vector
  | AuxArray of aux_array
```

Typed SAMv1 optional auxiliary tag payload (`A`/`i`/`f`/`Z`/`H`/`B`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-auxchar"></a>`AuxChar` | `char` | Single printable character (`A`). |
| <a name="con-auxint"></a>`AuxInt` | `Int64.int` | Signed/unsigned integer (`c`/`C`/`s`/`S`/`i`/`I`). |
| <a name="con-auxfloat"></a>`AuxFloat` | `real` | Single-precision float (`f`). |
| <a name="con-auxstring"></a>`AuxString` | `string` | Printable string (`Z`). |
| <a name="con-auxhex"></a>`AuxHex` | `Word8Vector.vector` | Hex-encoded byte array (`H`). |
| <a name="con-auxarray"></a>`AuxArray` | `aux_array` | Typed numeric array (`B`). |

### <a name="type-aux_tag"></a>`aux_tag`

```sml
type aux_tag = string * aux_value
```

Single optional auxiliary tag `(twoCharTag, value)`.

### <a name="type-sam_record"></a>`sam_record`

```sml
type sam_record = {
  qname : string,
  flag : Word16.word,
  refId : int option,
  pos : BioCoord.pos option,
  mapq : int option,
  cigar : BioAlign.cigar_op list,
  mateRefId : int option,
  matePos : BioCoord.pos option,
  tlen : Int64.int,
  seq : BioSeq.seq option,
  qual : BioSeq.qual option,
  aux : aux_tag list
}
```

Canonical HTS alignment record shared by [`BioPileup`](../str/BioPileup.md), `BioSam`, `BioBam`, and `BioCram`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sam_record.qname"></a>`qname` | `string` |  |
| <a name="fld-sam_record.flag"></a>`flag` | `Word16.word` |  |
| <a name="fld-sam_record.refid"></a>`refId` | `int option` | 0-based index into `#refSeqs header`, or `NONE` if unmapped. |
| <a name="fld-sam_record.pos"></a>`pos` | `BioCoord.pos option` | 0-based leftmost mapping position on reference, or `NONE`. |
| <a name="fld-sam_record.mapq"></a>`mapq` | `int option` | Mapping quality `0..254`, or `NONE` for unavailable (`255`). |
| <a name="fld-sam_record.cigar"></a>`cigar` | `BioAlign.cigar_op list` |  |
| <a name="fld-sam_record.materefid"></a>`mateRefId` | `int option` |  |
| <a name="fld-sam_record.matepos"></a>`matePos` | `BioCoord.pos option` |  |
| <a name="fld-sam_record.tlen"></a>`tlen` | `Int64.int` |  |
| <a name="fld-sam_record.seq"></a>`seq` | `BioSeq.seq option` | `NONE` for SAM `*`. |
| <a name="fld-sam_record.qual"></a>`qual` | `BioSeq.qual option` | `NONE` for SAM `*`. |
| <a name="fld-sam_record.aux"></a>`aux` | `aux_tag list` |  |

### <a name="type-ref_source"></a>`ref_source`

```sml
type ref_source = {
  contigLength : string -> Int64.int option,
  fetch : BioCoord.region -> BioSeq.seq
}
```

Reference sequence provider supplying contig lengths and region slices (e.g. from indexed FASTA in `bio/io`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ref_source.contiglength"></a>`contigLength` | `string -> Int64.int option` |  |
| <a name="fld-ref_source.fetch"></a>`fetch` | `BioCoord.region -> BioSeq.seq` |  |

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
  reference : ref_source option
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
| <a name="fld-config.reference"></a>`reference` | `ref_source option` |  |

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
  header : sam_header,
  nextRecord : unit -> sam_record option
} -> engine
```

`openEngine cfg {header, nextRecord}` creates a streaming pileup cursor over any coordinate-sorted alignment source.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-openengine.header"></a>`header` | `sam_header` |  |
| <a name="fld-openengine.nextrecord"></a>`nextRecord` | `unit -> sam_record option` |  |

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
val locusCallToVcf : BioPopGen.vcf_header * string * locus_call -> BioPopGen.variant_record
```

`locusCallToVcf (hdr, sampleName, call)` converts a non-reference [`locus_call`](#type-locus_call) into a [`BioPopGen.variant_record`](../sig/BIO_POPGEN.md#type-variant_record) (VCF record in `bio/io`).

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
