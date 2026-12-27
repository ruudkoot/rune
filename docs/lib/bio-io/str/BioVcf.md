# structure BioVcf

[Bioinformatics I/O](../README.md) &rsaquo; Science and engineering &rsaquo; [Structures](../structures.md) &rsaquo; **BioVcf**

|  |  |
| --- | --- |
| Signature | [`BIO_VCF`](../sig/BIO_VCF.md) |
| Status | required |
| Members | 33 |
| Tests | not listed |
| Source | [lib/bio/io/bio\_vcf.sml](../../../../lib/bio/io/bio_vcf.sml) |

## Synopsis

```sml
structure BioVcf :> BIO_VCF
```

## Members

What each means is on [`BIO_VCF`](../sig/BIO_VCF.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`alt_allele`](../sig/BIO_VCF.md#type-alt_allele) | `AltBases` &#124; `AltSymbolic` &#124; `AltBreakend` &#124; `AltSpanningDel` &#124; `AltNonRef` |
| type | [`contig_meta`](../sig/BIO_VCF.md#type-contig_meta) | `{extra : (string * string) list, id : string, length : Int64.int option}` |
| type | [`field_meta`](../sig/BIO_VCF.md#type-field_meta) | `{description : string, extra : (string * string) list, fieldType : field_type, id : string, number : field_number}` |
| datatype | [`field_number`](../sig/BIO_VCF.md#type-field_number) | `NumFixed` &#124; `NumAllele` &#124; `NumRefAllele` &#124; `NumGenotype` &#124; `NumUnknown` |
| datatype | [`field_type`](../sig/BIO_VCF.md#type-field_type) | `TypeInteger` &#124; `TypeFloat` &#124; `TypeFlag` &#124; `TypeCharacter` &#124; `TypeString` |
| datatype | [`field_value`](../sig/BIO_VCF.md#type-field_value) | `ValFlag` &#124; `ValInts` &#124; `ValFloats` &#124; `ValChars` &#124; `ValStrings` &#124; `ValGenotype` |
| type | [`genotype`](../sig/BIO_VCF.md#type-genotype) | `gt_allele list` |
| type | [`gt_allele`](../sig/BIO_VCF.md#type-gt_allele) | `{allele : int option, phased : bool}` |
| type | [`header`](../sig/BIO_VCF.md#type-header) | `{alts : simple_meta list, contigs : contig_meta vector, fileFormat : string, filters : simple_meta list, formats : field_meta list, infos : field_meta list, otherMeta : (string * string) list, samples : string vector}` |
| type | [`read_config`](../sig/BIO_VCF.md#type-read_config) | `{limits : {maxAlignmentCells : IntInf.int option, maxAuxTags : int option, maxBgzfDecompressedBytes : IntInf.int option, maxBigWigZoomLevels : int option, maxCramSliceRecords : int option, maxHeaderBytes : IntInf.int option, maxIndexBins : int option, maxLineBytes : int option, maxRecordBytes : IntInf.int option, maxSequenceBytes : IntInf.int option, maxTreeDepth : int option}, mode : BioError.parse_mode}` |
| type | [`reader`](../sig/BIO_VCF.md#type-reader) | *a type of its own* |
| type | [`record`](../sig/BIO_VCF.md#type-record) | `{altAlleles : alt_allele list, chrom : string, filters : string list, formatKeys : string list, ids : string list, info : (string * field_value) list, pos : BioCoord.pos, qual : real option, refAllele : string, samples : (string * field_value) list vector}` |
| type | [`simple_meta`](../sig/BIO_VCF.md#type-simple_meta) | `{description : string, extra : (string * string) list, id : string}` |
| datatype | [`variant_kind`](../sig/BIO_VCF.md#type-variant_kind) | `KindRef` &#124; `KindSnv` &#124; `KindMnv` &#124; `KindIndel` &#124; `KindSymbolic` &#124; `KindBreakend` &#124; `KindMixed` |
| type | [`writer`](../sig/BIO_VCF.md#type-writer) | *a type of its own* |
| val | [`classify`](../sig/BIO_VCF.md#val-classify) | `record -> variant_kind` |
| val | [`closeReader`](../sig/BIO_VCF.md#val-closereader) | `reader -> unit` |
| val | [`closeWriter`](../sig/BIO_VCF.md#val-closewriter) | `writer -> unit` |
| val | [`defaultReadConfig`](../sig/BIO_VCF.md#val-defaultreadconfig) | `read_config` |
| val | [`findInfo`](../sig/BIO_VCF.md#val-findinfo) | `record * string -> field_value option` |
| val | [`findSampleFormat`](../sig/BIO_VCF.md#val-findsampleformat) | `record * int * string -> field_value option` |
| val | [`formatGenotype`](../sig/BIO_VCF.md#val-formatgenotype) | `genotype -> string` |
| val | [`formatHeader`](../sig/BIO_VCF.md#val-formatheader) | `header -> string` |
| val | [`headerOf`](../sig/BIO_VCF.md#val-headerof) | `reader -> header` |
| val | [`nextRecord`](../sig/BIO_VCF.md#val-nextrecord) | `reader -> record option` |
| val | [`normalize`](../sig/BIO_VCF.md#val-normalize) | `BioFasta.indexed * record -> record` |
| val | [`openReader`](../sig/BIO_VCF.md#val-openreader) | `read_config -> ByteSource.source -> reader` |
| val | [`openWriter`](../sig/BIO_VCF.md#val-openwriter) | `header * ByteSink.sink -> writer` |
| val | [`parseGenotype`](../sig/BIO_VCF.md#val-parsegenotype) | `string -> genotype` |
| val | [`parseHeader`](../sig/BIO_VCF.md#val-parseheader) | `read_config -> string -> header` |
| val | [`queryTabix`](../sig/BIO_VCF.md#val-querytabix) | `read_config -> {index : {begCol : int, endCol : int, format : BioIndex.tbi_format, metaChar : char, names : string vector, noCoordUnmapped : Word64.word option, refs : {bins : {binId : Word32.word, chunks : {start : BioBgzf.voffset, stop : BioBgzf.voffset} vector, loffset : BioBgzf.voffset option} vector, linearOffsets : BioBgzf.voffset vector, meta : {mappedCount : Word64.word, unmappedBegin : BioBgzf.voffset, unmappedCount : Word64.word, unmappedEnd : BioBgzf.voffset} option} vector, seqCol : int, skipLines : int, zeroBasedHalfOpen : bool}, region : BioCoord.region, source : ByteSource.source} -> record list` |
| val | [`recordRegion`](../sig/BIO_VCF.md#val-recordregion) | `record -> BioCoord.region` |
| val | [`writeRecord`](../sig/BIO_VCF.md#val-writerecord) | `writer * record -> unit` |

---

<sub>Generated by runedoc from lib/bio/io/bio\_vcf.sml; do not edit.</sub>
