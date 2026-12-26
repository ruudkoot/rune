# structure BioIndex

[Bioinformatics I/O](../README.md) &rsaquo; Science and engineering &rsaquo; [Structures](../structures.md) &rsaquo; **BioIndex**

|  |  |
| --- | --- |
| Signature | [`BIO_INDEX`](../sig/BIO_INDEX.md) |
| Status | required |
| Members | 30 |
| Tests | not listed |
| Source | [lib/bio/io/bio\_index.sml](../../../../lib/bio/io/bio_index.sml) |

## Synopsis

```sml
structure BioIndex :> BIO_INDEX
```

## Members

What each means is on [`BIO_INDEX`](../sig/BIO_INDEX.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`bai`](../sig/BIO_INDEX.md#type-bai) | `{noCoordUnmapped : Word64.word option, refs : ref_index vector}` |
| type | [`bin`](../sig/BIO_INDEX.md#type-bin) | `{binId : Word32.word, chunks : chunk vector, loffset : BioBgzf.voffset option}` |
| type | [`chunk`](../sig/BIO_INDEX.md#type-chunk) | `{start : BioBgzf.voffset, stop : BioBgzf.voffset}` |
| type | [`crai`](../sig/BIO_INDEX.md#type-crai) | `{entries : crai_entry vector}` |
| type | [`crai_entry`](../sig/BIO_INDEX.md#type-crai_entry) | `{alignSpan : Int64.int, alignStart : Int64.int, containerOffset : IntInf.int, refId : int, sliceLength : IntInf.int, sliceOffset : IntInf.int}` |
| type | [`csi`](../sig/BIO_INDEX.md#type-csi) | `{aux : Word8Vector.vector, depth : int, minShift : int, noCoordUnmapped : Word64.word option, refs : ref_index vector}` |
| type | [`fai`](../sig/BIO_INDEX.md#type-fai) | `{entries : fai_entry vector}` |
| type | [`fai_entry`](../sig/BIO_INDEX.md#type-fai_entry) | `{length : Int64.int, lineBases : int, lineBytes : int, name : string, offset : IntInf.int}` |
| type | [`ref_index`](../sig/BIO_INDEX.md#type-ref_index) | `{bins : bin vector, linearOffsets : BioBgzf.voffset vector, meta : ref_meta option}` |
| type | [`ref_meta`](../sig/BIO_INDEX.md#type-ref_meta) | `{mappedCount : Word64.word, unmappedBegin : BioBgzf.voffset, unmappedCount : Word64.word, unmappedEnd : BioBgzf.voffset}` |
| type | [`tbi`](../sig/BIO_INDEX.md#type-tbi) | `{begCol : int, endCol : int, format : tbi_format, metaChar : char, names : string vector, noCoordUnmapped : Word64.word option, refs : ref_index vector, seqCol : int, skipLines : int, zeroBasedHalfOpen : bool}` |
| datatype | [`tbi_format`](../sig/BIO_INDEX.md#type-tbi_format) | `TbiGeneric` &#124; `TbiSam` &#124; `TbiVcf` |
| val | [`decodeBai`](../sig/BIO_INDEX.md#val-decodebai) | `{maxAlignmentCells : IntInf.int option, maxAuxTags : int option, maxBgzfDecompressedBytes : IntInf.int option, maxBigWigZoomLevels : int option, maxCramSliceRecords : int option, maxHeaderBytes : IntInf.int option, maxIndexBins : int option, maxLineBytes : int option, maxRecordBytes : IntInf.int option, maxSequenceBytes : IntInf.int option, maxTreeDepth : int option} -> Word8Vector.vector -> bai` |
| val | [`decodeCrai`](../sig/BIO_INDEX.md#val-decodecrai) | `{maxAlignmentCells : IntInf.int option, maxAuxTags : int option, maxBgzfDecompressedBytes : IntInf.int option, maxBigWigZoomLevels : int option, maxCramSliceRecords : int option, maxHeaderBytes : IntInf.int option, maxIndexBins : int option, maxLineBytes : int option, maxRecordBytes : IntInf.int option, maxSequenceBytes : IntInf.int option, maxTreeDepth : int option} -> Word8Vector.vector -> crai` |
| val | [`decodeCsi`](../sig/BIO_INDEX.md#val-decodecsi) | `{maxAlignmentCells : IntInf.int option, maxAuxTags : int option, maxBgzfDecompressedBytes : IntInf.int option, maxBigWigZoomLevels : int option, maxCramSliceRecords : int option, maxHeaderBytes : IntInf.int option, maxIndexBins : int option, maxLineBytes : int option, maxRecordBytes : IntInf.int option, maxSequenceBytes : IntInf.int option, maxTreeDepth : int option} -> Word8Vector.vector -> csi` |
| val | [`decodeTbi`](../sig/BIO_INDEX.md#val-decodetbi) | `{maxAlignmentCells : IntInf.int option, maxAuxTags : int option, maxBgzfDecompressedBytes : IntInf.int option, maxBigWigZoomLevels : int option, maxCramSliceRecords : int option, maxHeaderBytes : IntInf.int option, maxIndexBins : int option, maxLineBytes : int option, maxRecordBytes : IntInf.int option, maxSequenceBytes : IntInf.int option, maxTreeDepth : int option} -> Word8Vector.vector -> tbi` |
| val | [`encodeBai`](../sig/BIO_INDEX.md#val-encodebai) | `bai -> Word8Vector.vector` |
| val | [`encodeCrai`](../sig/BIO_INDEX.md#val-encodecrai) | `crai -> Word8Vector.vector` |
| val | [`encodeCsi`](../sig/BIO_INDEX.md#val-encodecsi) | `csi -> Word8Vector.vector` |
| val | [`encodeTbi`](../sig/BIO_INDEX.md#val-encodetbi) | `tbi -> Word8Vector.vector` |
| val | [`findFai`](../sig/BIO_INDEX.md#val-findfai) | `fai * string -> fai_entry option` |
| val | [`formatFai`](../sig/BIO_INDEX.md#val-formatfai) | `fai -> string` |
| val | [`mergeChunks`](../sig/BIO_INDEX.md#val-mergechunks) | `chunk list -> chunk list` |
| val | [`parseFai`](../sig/BIO_INDEX.md#val-parsefai) | `string -> fai` |
| val | [`queryBai`](../sig/BIO_INDEX.md#val-querybai) | `bai * int * BioCoord.span -> chunk list` |
| val | [`queryCrai`](../sig/BIO_INDEX.md#val-querycrai) | `crai * int * BioCoord.span -> crai_entry list` |
| val | [`queryCsi`](../sig/BIO_INDEX.md#val-querycsi) | `csi * int * BioCoord.span -> chunk list` |
| val | [`queryTbi`](../sig/BIO_INDEX.md#val-querytbi) | `tbi * string * BioCoord.span -> chunk list` |
| val | [`reg2bin`](../sig/BIO_INDEX.md#val-reg2bin) | `{depth : int, minShift : int} -> BioCoord.span -> Word32.word` |
| val | [`reg2bins`](../sig/BIO_INDEX.md#val-reg2bins) | `{depth : int, minShift : int} -> BioCoord.span -> Word32.word list` |

---

<sub>Generated by runedoc from lib/bio/io/bio\_index.sml; do not edit.</sub>
