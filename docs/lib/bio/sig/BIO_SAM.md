# signature BIO_SAM

[Bioinformatics](../README.md) &rsaquo; Science and engineering &rsaquo; **BIO_SAM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 46 of 46 entries documented |
| Tests | not listed |
| Source | [lib/bio/bio\_sam\_sig.sml](../../../../lib/bio/bio_sam_sig.sml) |

## Synopsis

```sml
signature BIO_SAM
structure BioSam :> BIO_SAM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BioSam`](../str/BioSam.md) |  | [lib/bio/bio\_sam.sml](../../../../lib/bio/bio_sam.sml) |

Unified SAMv1 alignment data model, bit-flags, CIGAR algebra, typed
auxiliary tags, and streaming SAM text reader/writer.

[`BioSam.header`](#type-header) and [`BioSam.record`](#type-record) are the single canonical alignment types
shared across [`BioSam`](../str/BioSam.md), [`BioBam`](../str/BioBam.md), [`BioCram`](../str/BioCram.md), and [`BioPileup`](../str/BioPileup.md). All reference
coordinates are stored internally as validated 0-based [`BioCoord.pos`](../sig/BIO_COORD.md#type-pos) /
[`BioCoord.region`](../sig/BIO_COORD.md#type-region) values and converted at the 1-based SAM text boundary.

## Contents

[Header Types](#header-types) &middot;
[CIGAR, Flags &amp; Auxiliary Tags](#cigar-flags--auxiliary-tags) &middot;
[Flag Bit Constants &amp; Predicates](#flag-bit-constants--predicates) &middot;
[CIGAR &amp; Alignment Geometry](#cigar--alignment-geometry) &middot;
[Header &amp; SAM Streaming I/O](#header--sam-streaming-io)

## Interface

<pre>
signature BIO_SAM =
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
  type <a href="#type-header">header</a> = {
    <a href="#fld-header.version">version</a> : string,
    <a href="#fld-header.sortorder">sortOrder</a> : sort_order,
    <a href="#fld-header.grouporder">groupOrder</a> : string option,
    <a href="#fld-header.refseqs">refSeqs</a> : ref_seq vector,
    <a href="#fld-header.readgroups">readGroups</a> : read_group list,
    <a href="#fld-header.programs">programs</a> : program list,
    <a href="#fld-header.comments">comments</a> : string list
  }
  datatype <a href="#type-cigar_op">cigar_op</a> =
      <a href="#con-match">Match</a> of int
    | <a href="#con-ins">Ins</a> of int
    | <a href="#con-del">Del</a> of int
    | <a href="#con-refskip">RefSkip</a> of int
    | <a href="#con-softclip">SoftClip</a> of int
    | <a href="#con-hardclip">HardClip</a> of int
    | <a href="#con-pad">Pad</a> of int
    | <a href="#con-seqmatch">SeqMatch</a> of int
    | <a href="#con-seqdiff">SeqDiff</a> of int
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
  type <a href="#type-record">record</a> = {
    <a href="#fld-record.qname">qname</a> : string,
    <a href="#fld-record.flag">flag</a> : Word16.word,
    <a href="#fld-record.refid">refId</a> : int option,
    <a href="#fld-record.pos">pos</a> : BioCoord.pos option,
    <a href="#fld-record.mapq">mapq</a> : int option,
    <a href="#fld-record.cigar">cigar</a> : cigar_op list,
    <a href="#fld-record.materefid">mateRefId</a> : int option,
    <a href="#fld-record.matepos">matePos</a> : BioCoord.pos option,
    <a href="#fld-record.tlen">tlen</a> : Int64.int,
    <a href="#fld-record.seq">seq</a> : BioSeq.seq option,
    <a href="#fld-record.qual">qual</a> : BioSeq.qual option,
    <a href="#fld-record.aux">aux</a> : aux_tag list
  }
  type <a href="#type-read_config">read_config</a> = {
    <a href="#fld-read_config.mode">mode</a> : BioError.parse_mode,
    <a href="#fld-read_config.limits">limits</a> : BioLimits.limits
  }
  type <a href="#type-reader">reader</a>
  type <a href="#type-writer">writer</a>
  val <a href="#val-flagpaired">flagPaired</a> : Word16.word
  val <a href="#val-flagproperpair">flagProperPair</a> : Word16.word
  val <a href="#val-flagunmapped">flagUnmapped</a> : Word16.word
  val <a href="#val-flagmateunmapped">flagMateUnmapped</a> : Word16.word
  val <a href="#val-flagreverse">flagReverse</a> : Word16.word
  val <a href="#val-flagmatereverse">flagMateReverse</a> : Word16.word
  val <a href="#val-flagread1">flagRead1</a> : Word16.word
  val <a href="#val-flagread2">flagRead2</a> : Word16.word
  val <a href="#val-flagsecondary">flagSecondary</a> : Word16.word
  val <a href="#val-flagqcfail">flagQcFail</a> : Word16.word
  val <a href="#val-flagduplicate">flagDuplicate</a> : Word16.word
  val <a href="#val-flagsupplementary">flagSupplementary</a> : Word16.word
  val <a href="#val-hasflag">hasFlag</a> : Word16.word * Word16.word -&gt; bool
  val <a href="#val-ismapped">isMapped</a> : record -&gt; bool
  val <a href="#val-isreverse">isReverse</a> : record -&gt; bool
  val <a href="#val-parsecigar">parseCigar</a> : string -&gt; cigar_op list
  val <a href="#val-formatcigar">formatCigar</a> : cigar_op list -&gt; string
  val <a href="#val-cigarreflength">cigarRefLength</a> : cigar_op list -&gt; Int64.int
  val <a href="#val-cigarquerylength">cigarQueryLength</a> : cigar_op list -&gt; int
  val <a href="#val-recordregion">recordRegion</a> : header * record -&gt; BioCoord.region option
  val <a href="#val-findaux">findAux</a> : record * string -&gt; aux_value option
  val <a href="#val-defaultreadconfig">defaultReadConfig</a> : read_config
  val <a href="#val-emptyheader">emptyHeader</a> : header
  val <a href="#val-findrefid">findRefId</a> : header * string -&gt; int option
  val <a href="#val-parseheader">parseHeader</a> : read_config -&gt; string -&gt; header
  val <a href="#val-formatheader">formatHeader</a> : header -&gt; string
  val <a href="#val-openreader">openReader</a> : read_config -&gt; ByteSource.source -&gt; reader
  val <a href="#val-headerof">headerOf</a> : reader -&gt; header
  val <a href="#val-nextrecord">nextRecord</a> : reader -&gt; record option
  val <a href="#val-closereader">closeReader</a> : reader -&gt; unit
  val <a href="#val-openwriter">openWriter</a> : header * ByteSink.sink -&gt; writer
  val <a href="#val-writerecord">writeRecord</a> : writer * record -&gt; unit
  val <a href="#val-closewriter">closeWriter</a> : writer -&gt; unit
end
</pre>

## Header Types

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
| <a name="con-sortunknown"></a>`SortUnknown` |  |  |
| <a name="con-sortunsorted"></a>`SortUnsorted` |  |  |
| <a name="con-sortqueryname"></a>`SortQueryname` |  |  |
| <a name="con-sortcoordinate"></a>`SortCoordinate` |  |  |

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

### <a name="type-header"></a>`header`

```sml
type header = {
  version : string,
  sortOrder : sort_order,
  groupOrder : string option,
  refSeqs : ref_seq vector,
  readGroups : read_group list,
  programs : program list,
  comments : string list
}
```

Parsed SAM/BAM/CRAM header shared across all alignment codecs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-header.version"></a>`version` | `string` |  |
| <a name="fld-header.sortorder"></a>`sortOrder` | `sort_order` |  |
| <a name="fld-header.grouporder"></a>`groupOrder` | `string option` |  |
| <a name="fld-header.refseqs"></a>`refSeqs` | `ref_seq vector` |  |
| <a name="fld-header.readgroups"></a>`readGroups` | `read_group list` |  |
| <a name="fld-header.programs"></a>`programs` | `program list` |  |
| <a name="fld-header.comments"></a>`comments` | `string list` |  |

## CIGAR, Flags &amp; Auxiliary Tags

### <a name="type-cigar_op"></a>`cigar_op`

```sml
datatype cigar_op =
    Match of int
  | Ins of int
  | Del of int
  | RefSkip of int
  | SoftClip of int
  | HardClip of int
  | Pad of int
  | SeqMatch of int
  | SeqDiff of int
```

SAMv1 CIGAR operation (`MIDNSHP=X`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-match"></a>`Match` | `int` | `M`: alignment match (sequence match or mismatch). |
| <a name="con-ins"></a>`Ins` | `int` | `I`: insertion to the reference. |
| <a name="con-del"></a>`Del` | `int` | `D`: deletion from the reference. |
| <a name="con-refskip"></a>`RefSkip` | `int` | `N`: skipped region from the reference (intron). |
| <a name="con-softclip"></a>`SoftClip` | `int` | `S`: soft clipping (clipped bases present in `seq`). |
| <a name="con-hardclip"></a>`HardClip` | `int` | `H`: hard clipping (clipped bases absent from `seq`). |
| <a name="con-pad"></a>`Pad` | `int` | `P`: silent deletion from padded reference. |
| <a name="con-seqmatch"></a>`SeqMatch` | `int` | `=`: exact sequence match. |
| <a name="con-seqdiff"></a>`SeqDiff` | `int` | `X`: sequence mismatch. |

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
| <a name="con-arri8"></a>`ArrI8` | `int vector` |  |
| <a name="con-arru8"></a>`ArrU8` | `Word8Vector.vector` |  |
| <a name="con-arri16"></a>`ArrI16` | `int vector` |  |
| <a name="con-arru16"></a>`ArrU16` | `int vector` |  |
| <a name="con-arri32"></a>`ArrI32` | `Int32.int vector` |  |
| <a name="con-arru32"></a>`ArrU32` | `Word32.word vector` |  |
| <a name="con-arrf32"></a>`ArrF32` | `real vector` |  |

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
| <a name="con-auxchar"></a>`AuxChar` | `char` |  |
| <a name="con-auxint"></a>`AuxInt` | `Int64.int` |  |
| <a name="con-auxfloat"></a>`AuxFloat` | `real` |  |
| <a name="con-auxstring"></a>`AuxString` | `string` |  |
| <a name="con-auxhex"></a>`AuxHex` | `Word8Vector.vector` |  |
| <a name="con-auxarray"></a>`AuxArray` | `aux_array` |  |

### <a name="type-aux_tag"></a>`aux_tag`

```sml
type aux_tag = string * aux_value
```

Single optional auxiliary tag `(twoCharTag, value)`.

### <a name="type-record"></a>`record`

```sml
type record = {
  qname : string,
  flag : Word16.word,
  refId : int option,
  pos : BioCoord.pos option,
  mapq : int option,
  cigar : cigar_op list,
  mateRefId : int option,
  matePos : BioCoord.pos option,
  tlen : Int64.int,
  seq : BioSeq.seq option,
  qual : BioSeq.qual option,
  aux : aux_tag list
}
```

Canonical HTS alignment record shared by [`BioSam`](../str/BioSam.md), [`BioBam`](../str/BioBam.md), and [`BioCram`](../str/BioCram.md).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-record.qname"></a>`qname` | `string` |  |
| <a name="fld-record.flag"></a>`flag` | `Word16.word` |  |
| <a name="fld-record.refid"></a>`refId` | `int option` | 0-based index into `#refSeqs header`, or `NONE` if unmapped. |
| <a name="fld-record.pos"></a>`pos` | `BioCoord.pos option` | 0-based leftmost mapping position on reference, or `NONE`. |
| <a name="fld-record.mapq"></a>`mapq` | `int option` | Mapping quality `0..254`, or `NONE` for unavailable (`255`). |
| <a name="fld-record.cigar"></a>`cigar` | `cigar_op list` |  |
| <a name="fld-record.materefid"></a>`mateRefId` | `int option` |  |
| <a name="fld-record.matepos"></a>`matePos` | `BioCoord.pos option` |  |
| <a name="fld-record.tlen"></a>`tlen` | `Int64.int` |  |
| <a name="fld-record.seq"></a>`seq` | `BioSeq.seq option` | `NONE` for SAM `*`. |
| <a name="fld-record.qual"></a>`qual` | `BioSeq.qual option` | `NONE` for SAM `*`. |
| <a name="fld-record.aux"></a>`aux` | `aux_tag list` |  |

### <a name="type-read_config"></a>`read_config`

```sml
type read_config = {
  mode : BioError.parse_mode,
  limits : BioLimits.limits
}
```

Configuration for SAM text parsing.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-read_config.mode"></a>`mode` | `BioError.parse_mode` |  |
| <a name="fld-read_config.limits"></a>`limits` | `BioLimits.limits` |  |

### <a name="type-reader"></a>`reader`

```sml
type reader
```

Mutable O(1)-memory streaming SAM text reader.

### <a name="type-writer"></a>`writer`

```sml
type writer
```

Mutable O(1)-memory streaming SAM text writer.

## Flag Bit Constants &amp; Predicates

### <a name="val-flagpaired"></a>`flagPaired`

```sml
val flagPaired : Word16.word
```

SAM flag `0x1`: template having multiple segments in sequencing.

### <a name="val-flagproperpair"></a>`flagProperPair`

```sml
val flagProperPair : Word16.word
```

SAM flag `0x2`: each segment properly aligned according to the aligner.

### <a name="val-flagunmapped"></a>`flagUnmapped`

```sml
val flagUnmapped : Word16.word
```

SAM flag `0x4`: segment unmapped.

### <a name="val-flagmateunmapped"></a>`flagMateUnmapped`

```sml
val flagMateUnmapped : Word16.word
```

SAM flag `0x8`: next segment in the template unmapped.

### <a name="val-flagreverse"></a>`flagReverse`

```sml
val flagReverse : Word16.word
```

SAM flag `0x10`: sequence being reverse complemented.

### <a name="val-flagmatereverse"></a>`flagMateReverse`

```sml
val flagMateReverse : Word16.word
```

SAM flag `0x20`: sequence of the next segment in the template being reverse complemented.

### <a name="val-flagread1"></a>`flagRead1`

```sml
val flagRead1 : Word16.word
```

SAM flag `0x40`: the first segment in the template.

### <a name="val-flagread2"></a>`flagRead2`

```sml
val flagRead2 : Word16.word
```

SAM flag `0x80`: the last segment in the template.

### <a name="val-flagsecondary"></a>`flagSecondary`

```sml
val flagSecondary : Word16.word
```

SAM flag `0x100`: secondary alignment.

### <a name="val-flagqcfail"></a>`flagQcFail`

```sml
val flagQcFail : Word16.word
```

SAM flag `0x200`: not passing filters, such as platform/vendor quality controls.

### <a name="val-flagduplicate"></a>`flagDuplicate`

```sml
val flagDuplicate : Word16.word
```

SAM flag `0x400`: PCR or optical duplicate.

### <a name="val-flagsupplementary"></a>`flagSupplementary`

```sml
val flagSupplementary : Word16.word
```

SAM flag `0x800`: supplementary alignment.

### <a name="val-hasflag"></a>`hasFlag`

```sml
val hasFlag : Word16.word * Word16.word -> bool
```

`hasFlag (flags, bit)` is `true` iff all bits of `bit` are set in `flags`.

### <a name="val-ismapped"></a>`isMapped`

```sml
val isMapped : record -> bool
```

`isMapped item` is `true` iff [`flagUnmapped`](#val-flagunmapped) is clear and `refId` and `pos` are set.

### <a name="val-isreverse"></a>`isReverse`

```sml
val isReverse : record -> bool
```

`isReverse item` is `true` iff [`flagReverse`](#val-flagreverse) is set.

## CIGAR &amp; Alignment Geometry

### <a name="val-parsecigar"></a>`parseCigar`

```sml
val parseCigar : string -> cigar_op list
```

`parseCigar s` parses a SAM CIGAR string (returning `[]` for `"*"`).

**Raises** [`BioError.BioError`](../sig/BIO_ERROR.md#exn-bioerror) with `Format` on invalid operators or non-positive lengths.

### <a name="val-formatcigar"></a>`formatCigar`

```sml
val formatCigar : cigar_op list -> string
```

`formatCigar ops` formats `ops` as a SAM CIGAR string (or `"*"` if empty).

### <a name="val-cigarreflength"></a>`cigarRefLength`

```sml
val cigarRefLength : cigar_op list -> Int64.int
```

`cigarRefLength ops` returns the total reference bases consumed (`M`, `D`, `N`, `=`, `X`).

### <a name="val-cigarquerylength"></a>`cigarQueryLength`

```sml
val cigarQueryLength : cigar_op list -> int
```

`cigarQueryLength ops` returns the total query sequence bases consumed (`M`, `I`, `S`, `=`, `X`).

### <a name="val-recordregion"></a>`recordRegion`

```sml
val recordRegion : header * record -> BioCoord.region option
```

`recordRegion (hdr, item)` computes the mapped reference [`BioCoord.region`](../sig/BIO_COORD.md#type-region) of `item`, or `NONE` if unmapped.

### <a name="val-findaux"></a>`findAux`

```sml
val findAux : record * string -> aux_value option
```

`findAux (item, tag)` looks up 2-character auxiliary tag `tag` in `item`.

## Header &amp; SAM Streaming I/O

### <a name="val-defaultreadconfig"></a>`defaultReadConfig`

```sml
val defaultReadConfig : read_config
```

Strict default SAM read config with [`BioLimits.defaultLimits`](../sig/BIO_LIMITS.md#val-defaultlimits).

### <a name="val-emptyheader"></a>`emptyHeader`

```sml
val emptyHeader : header
```

[`emptyHeader`](#val-emptyheader) is a minimal valid SAMv1.6 header with zero reference sequences.

### <a name="val-findrefid"></a>`findRefId`

```sml
val findRefId : header * string -> int option
```

`findRefId (hdr, name)` resolves contig `name` to its 0-based `refId` in `hdr`.

### <a name="val-parseheader"></a>`parseHeader`

```sml
val parseHeader : read_config -> string -> header
```

`parseHeader cfg text` parses SAM [`@`](../../basis/sig/LIST.md#val-op-at) header lines from `text`.

**Raises** [`BioError.BioError`](../sig/BIO_ERROR.md#exn-bioerror) with `Format` or `LimitExceeded`.

### <a name="val-formatheader"></a>`formatHeader`

```sml
val formatHeader : header -> string
```

`formatHeader hdr` serializes `hdr` into canonical `@HD`/`@SQ`/`@RG`/`@PG`/`@CO` lines.

### <a name="val-openreader"></a>`openReader`

```sml
val openReader : read_config -> ByteSource.source -> reader
```

`openReader cfg src` opens a streaming SAM reader over plain, GZIP, or BGZF `src` and parses its header.

### <a name="val-headerof"></a>`headerOf`

```sml
val headerOf : reader -> header
```

`headerOf r` returns the parsed SAM header of `r`.

### <a name="val-nextrecord"></a>`nextRecord`

```sml
val nextRecord : reader -> record option
```

`nextRecord r` reads the next SAM alignment record, or `NONE` at EOF.

### <a name="val-closereader"></a>`closeReader`

```sml
val closeReader : reader -> unit
```

`closeReader r` closes `r` and its underlying source.

### <a name="val-openwriter"></a>`openWriter`

```sml
val openWriter : header * ByteSink.sink -> writer
```

`openWriter (hdr, sink)` writes `hdr` and opens a streaming SAM writer to `sink`.

### <a name="val-writerecord"></a>`writeRecord`

```sml
val writeRecord : writer * record -> unit
```

`writeRecord (w, item)` streams one alignment record as a SAM line to `w`.

### <a name="val-closewriter"></a>`closeWriter`

```sml
val closeWriter : writer -> unit
```

`closeWriter w` flushes and closes `w`.

---

<sub>Generated by runedoc from lib/bio/bio\_sam\_sig.sml; do not edit.</sub>
