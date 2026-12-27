# structure BioCram

[Bioinformatics I/O](../README.md) &rsaquo; Science and engineering &rsaquo; [Structures](../structures.md) &rsaquo; **BioCram**

|  |  |
| --- | --- |
| Signature | [`BIO_CRAM`](../sig/BIO_CRAM.md) |
| Status | required |
| Members | 19 |
| Tests | not listed |
| Source | [lib/bio/io/bio\_cram.sml](../../../../lib/bio/io/bio_cram.sml) |

## Synopsis

```sml
structure BioCram :> BIO_CRAM
```

GA4GH CRAM v3.0 &amp; v3.1 streaming and `.crai`\-indexed reader/writer.

## Members

What each means is on [`BIO_CRAM`](../sig/BIO_CRAM.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`profile`](../sig/BIO_CRAM.md#type-profile) | `ProfileFast` &#124; `ProfileNormal` &#124; `ProfileSmall` |
| type | [`read_config`](../sig/BIO_CRAM.md#type-read_config) | `{limits : {maxAlignmentCells : IntInf.int option, maxAuxTags : int option, maxBgzfDecompressedBytes : IntInf.int option, maxBigWigZoomLevels : int option, maxCramSliceRecords : int option, maxHeaderBytes : IntInf.int option, maxIndexBins : int option, maxLineBytes : int option, maxRecordBytes : IntInf.int option, maxSequenceBytes : IntInf.int option, maxTreeDepth : int option}, mode : BioError.parse_mode, reference : ref_source, verifySliceMd5 : bool}` |
| type | [`reader`](../sig/BIO_CRAM.md#type-reader) | *a type of its own* |
| datatype | [`ref_source`](../sig/BIO_CRAM.md#type-ref_source) | `NoReference` &#124; `IndexedFasta` &#124; `RefResolver` |
| datatype | [`version`](../sig/BIO_CRAM.md#type-version) | `Cram3_0` &#124; `Cram3_1` |
| type | [`write_config`](../sig/BIO_CRAM.md#type-write_config) | `{buildCrai : bool, embedReference : bool, profile : profile, recordsPerSlice : int, reference : ref_source, slicesPerContainer : int, version : version}` |
| type | [`writer`](../sig/BIO_CRAM.md#type-writer) | *a type of its own* |
| val | [`buildCrai`](../sig/BIO_CRAM.md#val-buildcrai) | `{maxAlignmentCells : IntInf.int option, maxAuxTags : int option, maxBgzfDecompressedBytes : IntInf.int option, maxBigWigZoomLevels : int option, maxCramSliceRecords : int option, maxHeaderBytes : IntInf.int option, maxIndexBins : int option, maxLineBytes : int option, maxRecordBytes : IntInf.int option, maxSequenceBytes : IntInf.int option, maxTreeDepth : int option} -> ByteSource.source -> {entries : {alignSpan : Int64.int, alignStart : Int64.int, containerOffset : IntInf.int, refId : int, sliceLength : IntInf.int, sliceOffset : IntInf.int} vector}` |
| val | [`closeReader`](../sig/BIO_CRAM.md#val-closereader) | `reader -> unit` |
| val | [`defaultReadConfig`](../sig/BIO_CRAM.md#val-defaultreadconfig) | `ref_source -> read_config` |
| val | [`defaultWriteConfig`](../sig/BIO_CRAM.md#val-defaultwriteconfig) | `ref_source -> write_config` |
| val | [`finishWriter`](../sig/BIO_CRAM.md#val-finishwriter) | `writer -> {entries : {alignSpan : Int64.int, alignStart : Int64.int, containerOffset : IntInf.int, refId : int, sliceLength : IntInf.int, sliceOffset : IntInf.int} vector} option` |
| val | [`headerOf`](../sig/BIO_CRAM.md#val-headerof) | `reader -> {comments : string list, groupOrder : string option, programs : {id : string, tags : (string * string) list} list, readGroups : {id : string, tags : (string * string) list} list, refSeqs : {extra : (string * string) list, length : Int64.int, md5 : string option, name : string, uri : string option} vector, sortOrder : BioSam.sort_order, version : string}` |
| val | [`nextRecord`](../sig/BIO_CRAM.md#val-nextrecord) | `reader -> {aux : (string * BioSam.aux_value) list, cigar : BioSam.cigar_op list, flag : Word16.word, mapq : int option, matePos : BioCoord.pos option, mateRefId : int option, pos : BioCoord.pos option, qname : string, qual : BioSeq.qual option, refId : int option, seq : BioSeq.seq option, tlen : Int64.int} option` |
| val | [`openReader`](../sig/BIO_CRAM.md#val-openreader) | `read_config -> ByteSource.source -> reader` |
| val | [`openWriter`](../sig/BIO_CRAM.md#val-openwriter) | `write_config -> {comments : string list, groupOrder : string option, programs : {id : string, tags : (string * string) list} list, readGroups : {id : string, tags : (string * string) list} list, refSeqs : {extra : (string * string) list, length : Int64.int, md5 : string option, name : string, uri : string option} vector, sortOrder : BioSam.sort_order, version : string} * ByteSink.sink -> writer` |
| val | [`queryRegion`](../sig/BIO_CRAM.md#val-queryregion) | `reader * {entries : {alignSpan : Int64.int, alignStart : Int64.int, containerOffset : IntInf.int, refId : int, sliceLength : IntInf.int, sliceOffset : IntInf.int} vector} * BioCoord.region -> {aux : (string * BioSam.aux_value) list, cigar : BioSam.cigar_op list, flag : Word16.word, mapq : int option, matePos : BioCoord.pos option, mateRefId : int option, pos : BioCoord.pos option, qname : string, qual : BioSeq.qual option, refId : int option, seq : BioSeq.seq option, tlen : Int64.int} list` |
| val | [`versionOf`](../sig/BIO_CRAM.md#val-versionof) | `reader -> version` |
| val | [`writeRecord`](../sig/BIO_CRAM.md#val-writerecord) | `writer * {aux : (string * BioSam.aux_value) list, cigar : BioSam.cigar_op list, flag : Word16.word, mapq : int option, matePos : BioCoord.pos option, mateRefId : int option, pos : BioCoord.pos option, qname : string, qual : BioSeq.qual option, refId : int option, seq : BioSeq.seq option, tlen : Int64.int} -> unit` |

---

<sub>Generated by runedoc from lib/bio/io/bio\_cram.sml; do not edit.</sub>
