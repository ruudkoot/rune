# structure BioBcf

[Bioinformatics I/O](../README.md) &rsaquo; Science and engineering &rsaquo; [Structures](../structures.md) &rsaquo; **BioBcf**

|  |  |
| --- | --- |
| Signature | [`BIO_BCF`](../sig/BIO_BCF.md) |
| Status | required |
| Members | 16 |
| Tests | not listed |
| Source | [lib/bio/io/bio\_bcf.sml](../../../../lib/bio/io/bio_bcf.sml) |

## Synopsis

```sml
structure BioBcf :> BIO_BCF
```

## Members

What each means is on [`BIO_BCF`](../sig/BIO_BCF.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`read_config`](../sig/BIO_BCF.md#type-read_config) | `{limits : {maxAlignmentCells : IntInf.int option, maxAuxTags : int option, maxBgzfDecompressedBytes : IntInf.int option, maxBigWigZoomLevels : int option, maxCramSliceRecords : int option, maxHeaderBytes : IntInf.int option, maxIndexBins : int option, maxLineBytes : int option, maxRecordBytes : IntInf.int option, maxSequenceBytes : IntInf.int option, maxTreeDepth : int option}, mode : BioError.parse_mode}` |
| type | [`reader`](../sig/BIO_BCF.md#type-reader) | *a type of its own* |
| type | [`write_config`](../sig/BIO_BCF.md#type-write_config) | `{buildCsi : {depth : int, minShift : int} option, level : Deflate.level}` |
| type | [`writer`](../sig/BIO_BCF.md#type-writer) | *a type of its own* |
| val | [`buildCsi`](../sig/BIO_BCF.md#val-buildcsi) | `read_config -> {depth : int, minShift : int} -> ByteSource.source -> {aux : Word8Vector.vector, depth : int, minShift : int, noCoordUnmapped : Word64.word option, refs : {bins : {binId : Word32.word, chunks : {start : BioBgzf.voffset, stop : BioBgzf.voffset} vector, loffset : BioBgzf.voffset option} vector, linearOffsets : BioBgzf.voffset vector, meta : {mappedCount : Word64.word, unmappedBegin : BioBgzf.voffset, unmappedCount : Word64.word, unmappedEnd : BioBgzf.voffset} option} vector}` |
| val | [`closeReader`](../sig/BIO_BCF.md#val-closereader) | `reader -> unit` |
| val | [`currentVoffset`](../sig/BIO_BCF.md#val-currentvoffset) | `reader -> BioBgzf.voffset` |
| val | [`defaultReadConfig`](../sig/BIO_BCF.md#val-defaultreadconfig) | `read_config` |
| val | [`defaultWriteConfig`](../sig/BIO_BCF.md#val-defaultwriteconfig) | `write_config` |
| val | [`finishWriter`](../sig/BIO_BCF.md#val-finishwriter) | `writer -> {aux : Word8Vector.vector, depth : int, minShift : int, noCoordUnmapped : Word64.word option, refs : {bins : {binId : Word32.word, chunks : {start : BioBgzf.voffset, stop : BioBgzf.voffset} vector, loffset : BioBgzf.voffset option} vector, linearOffsets : BioBgzf.voffset vector, meta : {mappedCount : Word64.word, unmappedBegin : BioBgzf.voffset, unmappedCount : Word64.word, unmappedEnd : BioBgzf.voffset} option} vector} option` |
| val | [`headerOf`](../sig/BIO_BCF.md#val-headerof) | `reader -> {alts : {description : string, extra : (string * string) list, id : string} list, contigs : {extra : (string * string) list, id : string, length : Int64.int option} vector, fileFormat : string, filters : {description : string, extra : (string * string) list, id : string} list, formats : {description : string, extra : (string * string) list, fieldType : BioVcf.field_type, id : string, number : BioVcf.field_number} list, infos : {description : string, extra : (string * string) list, fieldType : BioVcf.field_type, id : string, number : BioVcf.field_number} list, otherMeta : (string * string) list, samples : string vector}` |
| val | [`nextRecord`](../sig/BIO_BCF.md#val-nextrecord) | `reader -> {altAlleles : BioVcf.alt_allele list, chrom : string, filters : string list, formatKeys : string list, ids : string list, info : (string * BioVcf.field_value) list, pos : BioCoord.pos, qual : real option, refAllele : string, samples : (string * BioVcf.field_value) list vector} option` |
| val | [`openReader`](../sig/BIO_BCF.md#val-openreader) | `read_config -> ByteSource.source -> reader` |
| val | [`openWriter`](../sig/BIO_BCF.md#val-openwriter) | `write_config -> {alts : {description : string, extra : (string * string) list, id : string} list, contigs : {extra : (string * string) list, id : string, length : Int64.int option} vector, fileFormat : string, filters : {description : string, extra : (string * string) list, id : string} list, formats : {description : string, extra : (string * string) list, fieldType : BioVcf.field_type, id : string, number : BioVcf.field_number} list, infos : {description : string, extra : (string * string) list, fieldType : BioVcf.field_type, id : string, number : BioVcf.field_number} list, otherMeta : (string * string) list, samples : string vector} * ByteSink.sink -> writer` |
| val | [`queryRegion`](../sig/BIO_BCF.md#val-queryregion) | `reader * {aux : Word8Vector.vector, depth : int, minShift : int, noCoordUnmapped : Word64.word option, refs : {bins : {binId : Word32.word, chunks : {start : BioBgzf.voffset, stop : BioBgzf.voffset} vector, loffset : BioBgzf.voffset option} vector, linearOffsets : BioBgzf.voffset vector, meta : {mappedCount : Word64.word, unmappedBegin : BioBgzf.voffset, unmappedCount : Word64.word, unmappedEnd : BioBgzf.voffset} option} vector} * BioCoord.region -> {altAlleles : BioVcf.alt_allele list, chrom : string, filters : string list, formatKeys : string list, ids : string list, info : (string * BioVcf.field_value) list, pos : BioCoord.pos, qual : real option, refAllele : string, samples : (string * BioVcf.field_value) list vector} list` |
| val | [`writeRecord`](../sig/BIO_BCF.md#val-writerecord) | `writer * {altAlleles : BioVcf.alt_allele list, chrom : string, filters : string list, formatKeys : string list, ids : string list, info : (string * BioVcf.field_value) list, pos : BioCoord.pos, qual : real option, refAllele : string, samples : (string * BioVcf.field_value) list vector} -> unit` |

---

<sub>Generated by runedoc from lib/bio/io/bio\_bcf.sml; do not edit.</sub>
