# structure BioBam

[Bioinformatics I/O](../README.md) &rsaquo; Science and engineering &rsaquo; [Structures](../structures.md) &rsaquo; **BioBam**

|  |  |
| --- | --- |
| Signature | [`BIO_BAM`](../sig/BIO_BAM.md) |
| Status | required |
| Members | 24 |
| Tests | not listed |
| Source | [lib/bio/io/bio\_bam.sml](../../../../lib/bio/io/bio_bam.sml) |

## Synopsis

```sml
structure BioBam :> BIO_BAM
```

## Members

What each means is on [`BIO_BAM`](../sig/BIO_BAM.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`built_index`](../sig/BIO_BAM.md#type-built_index) | `BuiltNone` &#124; `BuiltBai` &#124; `BuiltCsi` |
| type | [`flagstat`](../sig/BIO_BAM.md#type-flagstat) | `{duplicates : IntInf.int, mapped : IntInf.int, mateDiffChr : IntInf.int, paired : IntInf.int, primary : IntInf.int, properlyPaired : IntInf.int, qcFailed : IntInf.int, read1 : IntInf.int, read2 : IntInf.int, secondary : IntInf.int, singletons : IntInf.int, supplementary : IntInf.int, total : IntInf.int, withItselfAndMateMapped : IntInf.int}` |
| type | [`idxstats_row`](../sig/BIO_BAM.md#type-idxstats_row) | `{mapped : Word64.word, refLength : Int64.int, refName : string, unmapped : Word64.word}` |
| datatype | [`index_handle`](../sig/BIO_BAM.md#type-index_handle) | `BaiIndex` &#124; `CsiIndex` |
| type | [`read_config`](../sig/BIO_BAM.md#type-read_config) | `{limits : {maxAlignmentCells : IntInf.int option, maxAuxTags : int option, maxBgzfDecompressedBytes : IntInf.int option, maxBigWigZoomLevels : int option, maxCramSliceRecords : int option, maxHeaderBytes : IntInf.int option, maxIndexBins : int option, maxLineBytes : int option, maxRecordBytes : IntInf.int option, maxSequenceBytes : IntInf.int option, maxTreeDepth : int option}, mode : BioError.parse_mode}` |
| type | [`reader`](../sig/BIO_BAM.md#type-reader) | *a type of its own* |
| type | [`write_config`](../sig/BIO_BAM.md#type-write_config) | `{index : write_index, level : Deflate.level}` |
| datatype | [`write_index`](../sig/BIO_BAM.md#type-write_index) | `WriteIndexNone` &#124; `WriteIndexBai` &#124; `WriteIndexCsi` |
| type | [`writer`](../sig/BIO_BAM.md#type-writer) | *a type of its own* |
| val | [`buildBai`](../sig/BIO_BAM.md#val-buildbai) | `read_config -> ByteSource.source -> {noCoordUnmapped : Word64.word option, refs : {bins : {binId : Word32.word, chunks : {start : BioBgzf.voffset, stop : BioBgzf.voffset} vector, loffset : BioBgzf.voffset option} vector, linearOffsets : BioBgzf.voffset vector, meta : {mappedCount : Word64.word, unmappedBegin : BioBgzf.voffset, unmappedCount : Word64.word, unmappedEnd : BioBgzf.voffset} option} vector}` |
| val | [`buildCsi`](../sig/BIO_BAM.md#val-buildcsi) | `read_config -> {depth : int, minShift : int} -> ByteSource.source -> {aux : Word8Vector.vector, depth : int, minShift : int, noCoordUnmapped : Word64.word option, refs : {bins : {binId : Word32.word, chunks : {start : BioBgzf.voffset, stop : BioBgzf.voffset} vector, loffset : BioBgzf.voffset option} vector, linearOffsets : BioBgzf.voffset vector, meta : {mappedCount : Word64.word, unmappedBegin : BioBgzf.voffset, unmappedCount : Word64.word, unmappedEnd : BioBgzf.voffset} option} vector}` |
| val | [`closeReader`](../sig/BIO_BAM.md#val-closereader) | `reader -> unit` |
| val | [`computeFlagstat`](../sig/BIO_BAM.md#val-computeflagstat) | `reader -> flagstat` |
| val | [`currentVoffset`](../sig/BIO_BAM.md#val-currentvoffset) | `reader -> BioBgzf.voffset` |
| val | [`defaultReadConfig`](../sig/BIO_BAM.md#val-defaultreadconfig) | `read_config` |
| val | [`defaultWriteConfig`](../sig/BIO_BAM.md#val-defaultwriteconfig) | `write_config` |
| val | [`finishWriter`](../sig/BIO_BAM.md#val-finishwriter) | `writer -> built_index` |
| val | [`headerOf`](../sig/BIO_BAM.md#val-headerof) | `reader -> {comments : string list, groupOrder : string option, programs : {id : string, tags : (string * string) list} list, readGroups : {id : string, tags : (string * string) list} list, refSeqs : {extra : (string * string) list, length : Int64.int, md5 : string option, name : string, uri : string option} vector, sortOrder : BioSam.sort_order, version : string}` |
| val | [`idxstats`](../sig/BIO_BAM.md#val-idxstats) | `{comments : string list, groupOrder : string option, programs : {id : string, tags : (string * string) list} list, readGroups : {id : string, tags : (string * string) list} list, refSeqs : {extra : (string * string) list, length : Int64.int, md5 : string option, name : string, uri : string option} vector, sortOrder : BioSam.sort_order, version : string} * index_handle -> idxstats_row list` |
| val | [`nextRecord`](../sig/BIO_BAM.md#val-nextrecord) | `reader -> {aux : (string * BioSam.aux_value) list, cigar : BioSam.cigar_op list, flag : Word16.word, mapq : int option, matePos : BioCoord.pos option, mateRefId : int option, pos : BioCoord.pos option, qname : string, qual : BioSeq.qual option, refId : int option, seq : BioSeq.seq option, tlen : Int64.int} option` |
| val | [`openReader`](../sig/BIO_BAM.md#val-openreader) | `read_config -> ByteSource.source -> reader` |
| val | [`openWriter`](../sig/BIO_BAM.md#val-openwriter) | `write_config -> {comments : string list, groupOrder : string option, programs : {id : string, tags : (string * string) list} list, readGroups : {id : string, tags : (string * string) list} list, refSeqs : {extra : (string * string) list, length : Int64.int, md5 : string option, name : string, uri : string option} vector, sortOrder : BioSam.sort_order, version : string} * ByteSink.sink -> writer` |
| val | [`queryRegion`](../sig/BIO_BAM.md#val-queryregion) | `reader * index_handle * BioCoord.region -> {aux : (string * BioSam.aux_value) list, cigar : BioSam.cigar_op list, flag : Word16.word, mapq : int option, matePos : BioCoord.pos option, mateRefId : int option, pos : BioCoord.pos option, qname : string, qual : BioSeq.qual option, refId : int option, seq : BioSeq.seq option, tlen : Int64.int} list` |
| val | [`writeRecord`](../sig/BIO_BAM.md#val-writerecord) | `writer * {aux : (string * BioSam.aux_value) list, cigar : BioSam.cigar_op list, flag : Word16.word, mapq : int option, matePos : BioCoord.pos option, mateRefId : int option, pos : BioCoord.pos option, qname : string, qual : BioSeq.qual option, refId : int option, seq : BioSeq.seq option, tlen : Int64.int} -> unit` |

---

<sub>Generated by runedoc from lib/bio/io/bio\_bam.sml; do not edit.</sub>
