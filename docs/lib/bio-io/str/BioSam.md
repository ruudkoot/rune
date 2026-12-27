# structure BioSam

[Bioinformatics I/O](../README.md) &rsaquo; Science and engineering &rsaquo; [Structures](../structures.md) &rsaquo; **BioSam**

|  |  |
| --- | --- |
| Signature | [`BIO_SAM`](../sig/BIO_SAM.md) |
| Status | required |
| Members | 46 |
| Tests | not listed |
| Source | [lib/bio/io/bio\_sam.sml](../../../../lib/bio/io/bio_sam.sml) |

## Synopsis

```sml
structure BioSam :> BIO_SAM
```

## Members

What each means is on [`BIO_SAM`](../sig/BIO_SAM.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`aux_array`](../sig/BIO_SAM.md#type-aux_array) | `ArrI8` &#124; `ArrU8` &#124; `ArrI16` &#124; `ArrU16` &#124; `ArrI32` &#124; `ArrU32` &#124; `ArrF32` |
| type | [`aux_tag`](../sig/BIO_SAM.md#type-aux_tag) | `string * aux_value` |
| datatype | [`aux_value`](../sig/BIO_SAM.md#type-aux_value) | `AuxChar` &#124; `AuxInt` &#124; `AuxFloat` &#124; `AuxString` &#124; `AuxHex` &#124; `AuxArray` |
| datatype | [`cigar_op`](../sig/BIO_SAM.md#type-cigar_op) | `Match` &#124; `Ins` &#124; `Del` &#124; `RefSkip` &#124; `SoftClip` &#124; `HardClip` &#124; `Pad` &#124; `SeqMatch` &#124; `SeqDiff` |
| type | [`header`](../sig/BIO_SAM.md#type-header) | `{comments : string list, groupOrder : string option, programs : program list, readGroups : program list, refSeqs : ref_seq vector, sortOrder : sort_order, version : string}` |
| type | [`program`](../sig/BIO_SAM.md#type-program) | `{id : string, tags : (string * string) list}` |
| type | [`read_config`](../sig/BIO_SAM.md#type-read_config) | `{limits : {maxAlignmentCells : IntInf.int option, maxAuxTags : int option, maxBgzfDecompressedBytes : IntInf.int option, maxBigWigZoomLevels : int option, maxCramSliceRecords : int option, maxHeaderBytes : IntInf.int option, maxIndexBins : int option, maxLineBytes : int option, maxRecordBytes : IntInf.int option, maxSequenceBytes : IntInf.int option, maxTreeDepth : int option}, mode : BioError.parse_mode}` |
| type | [`read_group`](../sig/BIO_SAM.md#type-read_group) | `{id : string, tags : (string * string) list}` |
| type | [`reader`](../sig/BIO_SAM.md#type-reader) | *a type of its own* |
| type | [`record`](../sig/BIO_SAM.md#type-record) | `{aux : aux_tag list, cigar : cigar_op list, flag : Word16.word, mapq : int option, matePos : BioCoord.pos option, mateRefId : int option, pos : BioCoord.pos option, qname : string, qual : BioSeq.qual option, refId : int option, seq : BioSeq.seq option, tlen : Int64.int}` |
| type | [`ref_seq`](../sig/BIO_SAM.md#type-ref_seq) | `{extra : (string * string) list, length : Int64.int, md5 : string option, name : string, uri : string option}` |
| datatype | [`sort_order`](../sig/BIO_SAM.md#type-sort_order) | `SortUnknown` &#124; `SortUnsorted` &#124; `SortQueryname` &#124; `SortCoordinate` |
| type | [`writer`](../sig/BIO_SAM.md#type-writer) | *a type of its own* |
| val | [`cigarQueryLength`](../sig/BIO_SAM.md#val-cigarquerylength) | `cigar_op list -> int` |
| val | [`cigarRefLength`](../sig/BIO_SAM.md#val-cigarreflength) | `cigar_op list -> Int64.int` |
| val | [`closeReader`](../sig/BIO_SAM.md#val-closereader) | `reader -> unit` |
| val | [`closeWriter`](../sig/BIO_SAM.md#val-closewriter) | `writer -> unit` |
| val | [`defaultReadConfig`](../sig/BIO_SAM.md#val-defaultreadconfig) | `read_config` |
| val | [`emptyHeader`](../sig/BIO_SAM.md#val-emptyheader) | `header` |
| val | [`findAux`](../sig/BIO_SAM.md#val-findaux) | `record * string -> aux_value option` |
| val | [`findRefId`](../sig/BIO_SAM.md#val-findrefid) | `header * string -> int option` |
| val | [`flagDuplicate`](../sig/BIO_SAM.md#val-flagduplicate) | `Word16.word` |
| val | [`flagMateReverse`](../sig/BIO_SAM.md#val-flagmatereverse) | `Word16.word` |
| val | [`flagMateUnmapped`](../sig/BIO_SAM.md#val-flagmateunmapped) | `Word16.word` |
| val | [`flagPaired`](../sig/BIO_SAM.md#val-flagpaired) | `Word16.word` |
| val | [`flagProperPair`](../sig/BIO_SAM.md#val-flagproperpair) | `Word16.word` |
| val | [`flagQcFail`](../sig/BIO_SAM.md#val-flagqcfail) | `Word16.word` |
| val | [`flagRead1`](../sig/BIO_SAM.md#val-flagread1) | `Word16.word` |
| val | [`flagRead2`](../sig/BIO_SAM.md#val-flagread2) | `Word16.word` |
| val | [`flagReverse`](../sig/BIO_SAM.md#val-flagreverse) | `Word16.word` |
| val | [`flagSecondary`](../sig/BIO_SAM.md#val-flagsecondary) | `Word16.word` |
| val | [`flagSupplementary`](../sig/BIO_SAM.md#val-flagsupplementary) | `Word16.word` |
| val | [`flagUnmapped`](../sig/BIO_SAM.md#val-flagunmapped) | `Word16.word` |
| val | [`formatCigar`](../sig/BIO_SAM.md#val-formatcigar) | `cigar_op list -> string` |
| val | [`formatHeader`](../sig/BIO_SAM.md#val-formatheader) | `header -> string` |
| val | [`hasFlag`](../sig/BIO_SAM.md#val-hasflag) | `Word16.word * Word16.word -> bool` |
| val | [`headerOf`](../sig/BIO_SAM.md#val-headerof) | `reader -> header` |
| val | [`isMapped`](../sig/BIO_SAM.md#val-ismapped) | `record -> bool` |
| val | [`isReverse`](../sig/BIO_SAM.md#val-isreverse) | `record -> bool` |
| val | [`nextRecord`](../sig/BIO_SAM.md#val-nextrecord) | `reader -> record option` |
| val | [`openReader`](../sig/BIO_SAM.md#val-openreader) | `read_config -> ByteSource.source -> reader` |
| val | [`openWriter`](../sig/BIO_SAM.md#val-openwriter) | `header * ByteSink.sink -> writer` |
| val | [`parseCigar`](../sig/BIO_SAM.md#val-parsecigar) | `string -> cigar_op list` |
| val | [`parseHeader`](../sig/BIO_SAM.md#val-parseheader) | `read_config -> string -> header` |
| val | [`recordRegion`](../sig/BIO_SAM.md#val-recordregion) | `header * record -> BioCoord.region option` |
| val | [`writeRecord`](../sig/BIO_SAM.md#val-writerecord) | `writer * record -> unit` |

---

<sub>Generated by runedoc from lib/bio/io/bio\_sam.sml; do not edit.</sub>
