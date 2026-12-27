# signature BIO_INDEX

[Bioinformatics I/O](../README.md) &rsaquo; Science and engineering &rsaquo; **BIO_INDEX**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 30 of 30 entries documented |
| Tests | not listed |
| Source | [lib/bio/io/bio\_index\_sig.sml](../../../../lib/bio/io/bio_index_sig.sml) |

## Synopsis

```sml
signature BIO_INDEX
structure BioIndex :> BIO_INDEX
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BioIndex`](../str/BioIndex.md) |  | [lib/bio/io/bio\_index.sml](../../../../lib/bio/io/bio_index.sml) |

Shared HTSlib / SAMv1 genomic indexing codecs and UCSC hierarchical binning
math: `.fai` (FASTA index), `.bai` (BAM index), `.csi` (Coordinate-Sorted
Index supporting \>512 Mbp chromosomes), `.tbi` (Tabix generic BGZF index),
and `.crai` (CRAM index).

## Contents

[Types](#types) &middot;
[Hierarchical Binning Math](#hierarchical-binning-math) &middot;
[.fai Codecs](#fai-codecs) &middot;
[.bai Codecs &amp; Queries](#bai-codecs--queries) &middot;
[.csi Codecs &amp; Queries](#csi-codecs--queries) &middot;
[.tbi Codecs &amp; Queries](#tbi-codecs--queries) &middot;
[.crai Codecs &amp; Queries](#crai-codecs--queries)

## Interface

<pre>
signature BIO_INDEX =
sig
  type <a href="#type-fai_entry">fai_entry</a> = {
    <a href="#fld-fai_entry.name">name</a> : string,
    <a href="#fld-fai_entry.length">length</a> : Int64.int,
    <a href="#fld-fai_entry.offset">offset</a> : IntInf.int,
    <a href="#fld-fai_entry.linebases">lineBases</a> : int,
    <a href="#fld-fai_entry.linebytes">lineBytes</a> : int
  }
  type <a href="#type-fai">fai</a> = {
    <a href="#fld-fai.entries">entries</a> : fai_entry vector
  }
  type <a href="#type-chunk">chunk</a> = {
    <a href="#fld-chunk.start">start</a> : BioBgzf.voffset,
    <a href="#fld-chunk.stop">stop</a> : BioBgzf.voffset
  }
  type <a href="#type-bin">bin</a> = {
    <a href="#fld-bin.binid">binId</a> : Word32.word,
    <a href="#fld-bin.loffset">loffset</a> : BioBgzf.voffset option,
    <a href="#fld-bin.chunks">chunks</a> : chunk vector
  }
  type <a href="#type-ref_meta">ref_meta</a> = {
    <a href="#fld-ref_meta.unmappedbegin">unmappedBegin</a> : BioBgzf.voffset,
    <a href="#fld-ref_meta.unmappedend">unmappedEnd</a> : BioBgzf.voffset,
    <a href="#fld-ref_meta.mappedcount">mappedCount</a> : Word64.word,
    <a href="#fld-ref_meta.unmappedcount">unmappedCount</a> : Word64.word
  }
  type <a href="#type-ref_index">ref_index</a> = {
    <a href="#fld-ref_index.bins">bins</a> : bin vector,
    <a href="#fld-ref_index.linearoffsets">linearOffsets</a> : BioBgzf.voffset vector,
    <a href="#fld-ref_index.meta">meta</a> : ref_meta option
  }
  datatype <a href="#type-tbi_format">tbi_format</a> =
      <a href="#con-tbigeneric">TbiGeneric</a>
    | <a href="#con-tbisam">TbiSam</a>
    | <a href="#con-tbivcf">TbiVcf</a>
  type <a href="#type-bai">bai</a> = {
    <a href="#fld-bai.refs">refs</a> : ref_index vector,
    <a href="#fld-bai.nocoordunmapped">noCoordUnmapped</a> : Word64.word option
  }
  type <a href="#type-csi">csi</a> = {
    <a href="#fld-csi.minshift">minShift</a> : int,
    <a href="#fld-csi.depth">depth</a> : int,
    <a href="#fld-csi.aux">aux</a> : Word8Vector.vector,
    <a href="#fld-csi.refs">refs</a> : ref_index vector,
    <a href="#fld-csi.nocoordunmapped">noCoordUnmapped</a> : Word64.word option
  }
  type <a href="#type-tbi">tbi</a> = {
    <a href="#fld-tbi.format">format</a> : tbi_format,
    <a href="#fld-tbi.zerobasedhalfopen">zeroBasedHalfOpen</a> : bool,
    <a href="#fld-tbi.seqcol">seqCol</a> : int,
    <a href="#fld-tbi.begcol">begCol</a> : int,
    <a href="#fld-tbi.endcol">endCol</a> : int,
    <a href="#fld-tbi.metachar">metaChar</a> : char,
    <a href="#fld-tbi.skiplines">skipLines</a> : int,
    <a href="#fld-tbi.names">names</a> : string vector,
    <a href="#fld-tbi.refs">refs</a> : ref_index vector,
    <a href="#fld-tbi.nocoordunmapped">noCoordUnmapped</a> : Word64.word option
  }
  type <a href="#type-crai_entry">crai_entry</a> = {
    <a href="#fld-crai_entry.refid">refId</a> : int,
    <a href="#fld-crai_entry.alignstart">alignStart</a> : Int64.int,
    <a href="#fld-crai_entry.alignspan">alignSpan</a> : Int64.int,
    <a href="#fld-crai_entry.containeroffset">containerOffset</a> : IntInf.int,
    <a href="#fld-crai_entry.sliceoffset">sliceOffset</a> : IntInf.int,
    <a href="#fld-crai_entry.slicelength">sliceLength</a> : IntInf.int
  }
  type <a href="#type-crai">crai</a> = {
    <a href="#fld-crai.entries">entries</a> : crai_entry vector
  }
  val <a href="#val-reg2bin">reg2bin</a> : {<a href="#fld-reg2bin.minshift">minShift</a> : int, <a href="#fld-reg2bin.depth">depth</a> : int} -&gt; BioCoord.span -&gt; Word32.word
  val <a href="#val-reg2bins">reg2bins</a> : {<a href="#fld-reg2bins.minshift">minShift</a> : int, <a href="#fld-reg2bins.depth">depth</a> : int} -&gt; BioCoord.span -&gt; Word32.word list
  val <a href="#val-mergechunks">mergeChunks</a> : chunk list -&gt; chunk list
  val <a href="#val-parsefai">parseFai</a> : string -&gt; fai
  val <a href="#val-formatfai">formatFai</a> : fai -&gt; string
  val <a href="#val-findfai">findFai</a> : fai * string -&gt; fai_entry option
  val <a href="#val-decodebai">decodeBai</a> : BioLimits.limits -&gt; Word8Vector.vector -&gt; bai
  val <a href="#val-encodebai">encodeBai</a> : bai -&gt; Word8Vector.vector
  val <a href="#val-querybai">queryBai</a> : bai * int * BioCoord.span -&gt; chunk list
  val <a href="#val-decodecsi">decodeCsi</a> : BioLimits.limits -&gt; Word8Vector.vector -&gt; csi
  val <a href="#val-encodecsi">encodeCsi</a> : csi -&gt; Word8Vector.vector
  val <a href="#val-querycsi">queryCsi</a> : csi * int * BioCoord.span -&gt; chunk list
  val <a href="#val-decodetbi">decodeTbi</a> : BioLimits.limits -&gt; Word8Vector.vector -&gt; tbi
  val <a href="#val-encodetbi">encodeTbi</a> : tbi -&gt; Word8Vector.vector
  val <a href="#val-querytbi">queryTbi</a> : tbi * string * BioCoord.span -&gt; chunk list
  val <a href="#val-decodecrai">decodeCrai</a> : BioLimits.limits -&gt; Word8Vector.vector -&gt; crai
  val <a href="#val-encodecrai">encodeCrai</a> : crai -&gt; Word8Vector.vector
  val <a href="#val-querycrai">queryCrai</a> : crai * int * BioCoord.span -&gt; crai_entry list
end
</pre>

## Types

### <a name="type-fai_entry"></a>`fai_entry`

```sml
type fai_entry = {
  name : string,
  length : Int64.int,
  offset : IntInf.int,
  lineBases : int,
  lineBytes : int
}
```

Single sequence entry in a `.fai` FASTA index.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fai_entry.name"></a>`name` | `string` |  |
| <a name="fld-fai_entry.length"></a>`length` | `Int64.int` |  |
| <a name="fld-fai_entry.offset"></a>`offset` | `IntInf.int` |  |
| <a name="fld-fai_entry.linebases"></a>`lineBases` | `int` |  |
| <a name="fld-fai_entry.linebytes"></a>`lineBytes` | `int` |  |

### <a name="type-fai"></a>`fai`

```sml
type fai = {
  entries : fai_entry vector
}
```

Parsed `.fai` FASTA index.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fai.entries"></a>`entries` | `fai_entry vector` |  |

### <a name="type-chunk"></a>`chunk`

```sml
type chunk = {
  start : BioBgzf.voffset,
  stop : BioBgzf.voffset
}
```

Contiguous BGZF virtual-offset chunk `[start, stop)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-chunk.start"></a>`start` | `BioBgzf.voffset` |  |
| <a name="fld-chunk.stop"></a>`stop` | `BioBgzf.voffset` |  |

### <a name="type-bin"></a>`bin`

```sml
type bin = {
  binId : Word32.word,
  loffset : BioBgzf.voffset option,
  chunks : chunk vector
}
```

Single UCSC/HTSlib hierarchical bin with its sorted BGZF chunks.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bin.binid"></a>`binId` | `Word32.word` |  |
| <a name="fld-bin.loffset"></a>`loffset` | `BioBgzf.voffset option` | Set in CSI; `NONE` in BAI/TBI. |
| <a name="fld-bin.chunks"></a>`chunks` | `chunk vector` |  |

### <a name="type-ref_meta"></a>`ref_meta`

```sml
type ref_meta = {
  unmappedBegin : BioBgzf.voffset,
  unmappedEnd : BioBgzf.voffset,
  mappedCount : Word64.word,
  unmappedCount : Word64.word
}
```

Per-reference metadata stored in the pseudo-bin (`37450` in BAI/TBI or `(1 << (3 * depth + 3)) / 7` in CSI).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ref_meta.unmappedbegin"></a>`unmappedBegin` | `BioBgzf.voffset` |  |
| <a name="fld-ref_meta.unmappedend"></a>`unmappedEnd` | `BioBgzf.voffset` |  |
| <a name="fld-ref_meta.mappedcount"></a>`mappedCount` | `Word64.word` |  |
| <a name="fld-ref_meta.unmappedcount"></a>`unmappedCount` | `Word64.word` |  |

### <a name="type-ref_index"></a>`ref_index`

```sml
type ref_index = {
  bins : bin vector,
  linearOffsets : BioBgzf.voffset vector,
  meta : ref_meta option
}
```

Per-reference index entry in a BAI, CSI, or TBI index.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ref_index.bins"></a>`bins` | `bin vector` |  |
| <a name="fld-ref_index.linearoffsets"></a>`linearOffsets` | `BioBgzf.voffset vector` | Populated in BAI/TBI; empty in CSI. |
| <a name="fld-ref_index.meta"></a>`meta` | `ref_meta option` |  |

### <a name="type-tbi_format"></a>`tbi_format`

```sml
datatype tbi_format =
    TbiGeneric
  | TbiSam
  | TbiVcf
```

Tabix preset format flags stored in `.tbi` headers.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-tbigeneric"></a>`TbiGeneric` |  | Generic tab-delimited format (`0`). |
| <a name="con-tbisam"></a>`TbiSam` |  | SAM format (`1`). |
| <a name="con-tbivcf"></a>`TbiVcf` |  | VCF format (`2`). |

### <a name="type-bai"></a>`bai`

```sml
type bai = {
  refs : ref_index vector,
  noCoordUnmapped : Word64.word option
}
```

Parsed `.bai` BAM index.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bai.refs"></a>`refs` | `ref_index vector` |  |
| <a name="fld-bai.nocoordunmapped"></a>`noCoordUnmapped` | `Word64.word option` |  |

### <a name="type-csi"></a>`csi`

```sml
type csi = {
  minShift : int,
  depth : int,
  aux : Word8Vector.vector,
  refs : ref_index vector,
  noCoordUnmapped : Word64.word option
}
```

Parsed `.csi` Coordinate-Sorted Index with arbitrary `minShift` and `depth`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-csi.minshift"></a>`minShift` | `int` |  |
| <a name="fld-csi.depth"></a>`depth` | `int` |  |
| <a name="fld-csi.aux"></a>`aux` | `Word8Vector.vector` |  |
| <a name="fld-csi.refs"></a>`refs` | `ref_index vector` |  |
| <a name="fld-csi.nocoordunmapped"></a>`noCoordUnmapped` | `Word64.word option` |  |

### <a name="type-tbi"></a>`tbi`

```sml
type tbi = {
  format : tbi_format,
  zeroBasedHalfOpen : bool,
  seqCol : int,
  begCol : int,
  endCol : int,
  metaChar : char,
  skipLines : int,
  names : string vector,
  refs : ref_index vector,
  noCoordUnmapped : Word64.word option
}
```

Parsed `.tbi` Tabix index for BGZF-compressed BED, GFF3/GTF, SAM, and VCF files.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tbi.format"></a>`format` | `tbi_format` |  |
| <a name="fld-tbi.zerobasedhalfopen"></a>`zeroBasedHalfOpen` | `bool` |  |
| <a name="fld-tbi.seqcol"></a>`seqCol` | `int` |  |
| <a name="fld-tbi.begcol"></a>`begCol` | `int` |  |
| <a name="fld-tbi.endcol"></a>`endCol` | `int` |  |
| <a name="fld-tbi.metachar"></a>`metaChar` | `char` |  |
| <a name="fld-tbi.skiplines"></a>`skipLines` | `int` |  |
| <a name="fld-tbi.names"></a>`names` | `string vector` |  |
| <a name="fld-tbi.refs"></a>`refs` | `ref_index vector` |  |
| <a name="fld-tbi.nocoordunmapped"></a>`noCoordUnmapped` | `Word64.word option` |  |

### <a name="type-crai_entry"></a>`crai_entry`

```sml
type crai_entry = {
  refId : int,
  alignStart : Int64.int,
  alignSpan : Int64.int,
  containerOffset : IntInf.int,
  sliceOffset : IntInf.int,
  sliceLength : IntInf.int
}
```

Single slice entry in a `.crai` CRAM index.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-crai_entry.refid"></a>`refId` | `int` | `-1` for unmapped slices, `-2` for multi-ref slices. |
| <a name="fld-crai_entry.alignstart"></a>`alignStart` | `Int64.int` | 1-based alignment start (`0` when unmapped). |
| <a name="fld-crai_entry.alignspan"></a>`alignSpan` | `Int64.int` | Alignment span (`0` when unmapped). |
| <a name="fld-crai_entry.containeroffset"></a>`containerOffset` | `IntInf.int` |  |
| <a name="fld-crai_entry.sliceoffset"></a>`sliceOffset` | `IntInf.int` |  |
| <a name="fld-crai_entry.slicelength"></a>`sliceLength` | `IntInf.int` |  |

### <a name="type-crai"></a>`crai`

```sml
type crai = {
  entries : crai_entry vector
}
```

Parsed `.crai` CRAM index.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-crai.entries"></a>`entries` | `crai_entry vector` |  |

## Hierarchical Binning Math

### <a name="val-reg2bin"></a>`reg2bin`

```sml
val reg2bin : {minShift : int, depth : int} -> BioCoord.span -> Word32.word
```

`reg2bin {minShift, depth} span` returns the smallest CSI/BAI bin enclosing 0-based half-open `span`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-reg2bin.minshift"></a>`minShift` | `int` |  |
| <a name="fld-reg2bin.depth"></a>`depth` | `int` |  |

### <a name="val-reg2bins"></a>`reg2bins`

```sml
val reg2bins : {minShift : int, depth : int} -> BioCoord.span -> Word32.word list
```

`reg2bins {minShift, depth} span` returns all CSI/BAI bin IDs overlapping `span`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-reg2bins.minshift"></a>`minShift` | `int` |  |
| <a name="fld-reg2bins.depth"></a>`depth` | `int` |  |

### <a name="val-mergechunks"></a>`mergeChunks`

```sml
val mergeChunks : chunk list -> chunk list
```

`mergeChunks chunks` sorts and merges overlapping or adjacent BGZF chunks for minimal seeks.

## .fai Codecs

### <a name="val-parsefai"></a>`parseFai`

```sml
val parseFai : string -> fai
```

`parseFai text` parses a tab-separated `.fai` FASTA index.

**Raises** [`BioError.BioError`](../../bio/sig/BIO_ERROR.md#exn-bioerror) with `Index` on malformed lines.

### <a name="val-formatfai"></a>`formatFai`

```sml
val formatFai : fai -> string
```

`formatFai idx` formats `idx` as a canonical `.fai` file.

### <a name="val-findfai"></a>`findFai`

```sml
val findFai : fai * string -> fai_entry option
```

`findFai (idx, name)` looks up contig `name` in `idx`.

## .bai Codecs &amp; Queries

### <a name="val-decodebai"></a>`decodeBai`

```sml
val decodeBai : BioLimits.limits -> Word8Vector.vector -> bai
```

`decodeBai lim bytes` decodes a binary `.bai` file (`BAI\1`).

**Raises** [`BioError.BioError`](../../bio/sig/BIO_ERROR.md#exn-bioerror) with `Index` or `LimitExceeded`.

### <a name="val-encodebai"></a>`encodeBai`

```sml
val encodeBai : bai -> Word8Vector.vector
```

`encodeBai idx` serializes `idx` to binary `.bai` format.

### <a name="val-querybai"></a>`queryBai`

```sml
val queryBai : bai * int * BioCoord.span -> chunk list
```

`queryBai (idx, refId, span)` returns merged BGZF chunks overlapping `(refId, span)`.

## .csi Codecs &amp; Queries

### <a name="val-decodecsi"></a>`decodeCsi`

```sml
val decodeCsi : BioLimits.limits -> Word8Vector.vector -> csi
```

`decodeCsi lim bytes` decodes a BGZF-compressed binary `.csi` file (`CSI\1`).

**Raises** [`BioError.BioError`](../../bio/sig/BIO_ERROR.md#exn-bioerror) with `Index` or `LimitExceeded`.

### <a name="val-encodecsi"></a>`encodeCsi`

```sml
val encodeCsi : csi -> Word8Vector.vector
```

`encodeCsi idx` serializes `idx` to BGZF-compressed `.csi` format.

### <a name="val-querycsi"></a>`queryCsi`

```sml
val queryCsi : csi * int * BioCoord.span -> chunk list
```

`queryCsi (idx, refId, span)` returns merged BGZF chunks overlapping `(refId, span)`.

## .tbi Codecs &amp; Queries

### <a name="val-decodetbi"></a>`decodeTbi`

```sml
val decodeTbi : BioLimits.limits -> Word8Vector.vector -> tbi
```

`decodeTbi lim bytes` decodes a BGZF-compressed `.tbi` Tabix index (`TBI\1`).

**Raises** [`BioError.BioError`](../../bio/sig/BIO_ERROR.md#exn-bioerror) with `Index` or `LimitExceeded`.

### <a name="val-encodetbi"></a>`encodeTbi`

```sml
val encodeTbi : tbi -> Word8Vector.vector
```

`encodeTbi idx` serializes `idx` to BGZF-compressed `.tbi` format.

### <a name="val-querytbi"></a>`queryTbi`

```sml
val queryTbi : tbi * string * BioCoord.span -> chunk list
```

`queryTbi (idx, chrom, span)` returns merged BGZF chunks overlapping `(chrom, span)`.

## .crai Codecs &amp; Queries

### <a name="val-decodecrai"></a>`decodeCrai`

```sml
val decodeCrai : BioLimits.limits -> Word8Vector.vector -> crai
```

`decodeCrai lim bytes` decodes a GZIP-compressed or plain `.crai` CRAM index.

**Raises** [`BioError.BioError`](../../bio/sig/BIO_ERROR.md#exn-bioerror) with `Index` or `LimitExceeded`.

### <a name="val-encodecrai"></a>`encodeCrai`

```sml
val encodeCrai : crai -> Word8Vector.vector
```

`encodeCrai idx` serializes `idx` to GZIP-compressed `.crai` format.

### <a name="val-querycrai"></a>`queryCrai`

```sml
val queryCrai : crai * int * BioCoord.span -> crai_entry list
```

`queryCrai (idx, refId, span)` returns all CRAM slices overlapping `(refId, span)`.

---

<sub>Generated by runedoc from lib/bio/io/bio\_index\_sig.sml; do not edit.</sub>
