# structure BioBgzf

[Bioinformatics I/O](../README.md) &rsaquo; Science and engineering &rsaquo; [Structures](../structures.md) &rsaquo; **BioBgzf**

|  |  |
| --- | --- |
| Signature | [`BIO_BGZF`](../sig/BIO_BGZF.md) |
| Status | required |
| Members | 42 |
| Tests | not listed |
| Source | [lib/bio/io/bio\_bgzf.sml](../../../../lib/bio/io/bio_bgzf.sml) |

## Synopsis

```sml
structure BioBgzf :> BIO_BGZF
```

## Members

What each means is on [`BIO_BGZF`](../sig/BIO_BGZF.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`auto_reader`](../sig/BIO_BGZF.md#type-auto_reader) | *a type of its own* |
| type | [`gzi_entry`](../sig/BIO_BGZF.md#type-gzi_entry) | `{compressedOffset : IntInf.int, uncompressedOffset : IntInf.int}` |
| type | [`gzi_index`](../sig/BIO_BGZF.md#type-gzi_index) | `{entries : gzi_entry vector}` |
| type | [`reader`](../sig/BIO_BGZF.md#type-reader) | *a type of its own* |
| datatype | [`stream_kind`](../sig/BIO_BGZF.md#type-stream_kind) | `Plain` &#124; `Gzip` &#124; `Bgzf` |
| type | [`voffset`](../sig/BIO_BGZF.md#type-voffset) | *a type of its own* |
| type | [`writer`](../sig/BIO_BGZF.md#type-writer) | *a type of its own* |
| val | [`autoClose`](../sig/BIO_BGZF.md#val-autoclose) | `auto_reader -> unit` |
| val | [`autoKind`](../sig/BIO_BGZF.md#val-autokind) | `auto_reader -> stream_kind` |
| val | [`autoReadBytes`](../sig/BIO_BGZF.md#val-autoreadbytes) | `auto_reader * int -> Word8Vector.vector` |
| val | [`autoReadLine`](../sig/BIO_BGZF.md#val-autoreadline) | `auto_reader -> string option` |
| val | [`buildGzi`](../sig/BIO_BGZF.md#val-buildgzi) | `{maxAlignmentCells : IntInf.int option, maxAuxTags : int option, maxBgzfDecompressedBytes : IntInf.int option, maxBigWigZoomLevels : int option, maxCramSliceRecords : int option, maxHeaderBytes : IntInf.int option, maxIndexBins : int option, maxLineBytes : int option, maxRecordBytes : IntInf.int option, maxSequenceBytes : IntInf.int option, maxTreeDepth : int option} -> ByteSource.source -> gzi_index` |
| val | [`closeReader`](../sig/BIO_BGZF.md#val-closereader) | `reader -> unit` |
| val | [`compareVoffset`](../sig/BIO_BGZF.md#val-comparevoffset) | `voffset * voffset -> order` |
| val | [`compress`](../sig/BIO_BGZF.md#val-compress) | `Deflate.level -> Word8Vector.vector -> Word8Vector.vector` |
| val | [`currentVoffset`](../sig/BIO_BGZF.md#val-currentvoffset) | `reader -> voffset` |
| val | [`decodeGzi`](../sig/BIO_BGZF.md#val-decodegzi) | `Word8Vector.vector -> gzi_index` |
| val | [`decompress`](../sig/BIO_BGZF.md#val-decompress) | `{maxAlignmentCells : IntInf.int option, maxAuxTags : int option, maxBgzfDecompressedBytes : IntInf.int option, maxBigWigZoomLevels : int option, maxCramSliceRecords : int option, maxHeaderBytes : IntInf.int option, maxIndexBins : int option, maxLineBytes : int option, maxRecordBytes : IntInf.int option, maxSequenceBytes : IntInf.int option, maxTreeDepth : int option} -> Word8Vector.vector -> Word8Vector.vector` |
| val | [`encodeGzi`](../sig/BIO_BGZF.md#val-encodegzi) | `gzi_index -> Word8Vector.vector` |
| val | [`eofMarker`](../sig/BIO_BGZF.md#val-eofmarker) | `Word8Vector.vector` |
| val | [`finishWriter`](../sig/BIO_BGZF.md#val-finishwriter) | `writer -> gzi_index option` |
| val | [`flushBlock`](../sig/BIO_BGZF.md#val-flushblock) | `writer -> unit` |
| val | [`hasEofMarker`](../sig/BIO_BGZF.md#val-haseofmarker) | `reader -> bool` |
| val | [`makeVoffset`](../sig/BIO_BGZF.md#val-makevoffset) | `{coffset : IntInf.int, uoffset : int} -> voffset` |
| val | [`maxBlockPayload`](../sig/BIO_BGZF.md#val-maxblockpayload) | `int` |
| val | [`openAutoReader`](../sig/BIO_BGZF.md#val-openautoreader) | `{maxAlignmentCells : IntInf.int option, maxAuxTags : int option, maxBgzfDecompressedBytes : IntInf.int option, maxBigWigZoomLevels : int option, maxCramSliceRecords : int option, maxHeaderBytes : IntInf.int option, maxIndexBins : int option, maxLineBytes : int option, maxRecordBytes : IntInf.int option, maxSequenceBytes : IntInf.int option, maxTreeDepth : int option} -> ByteSource.source -> auto_reader` |
| val | [`openReader`](../sig/BIO_BGZF.md#val-openreader) | `{maxAlignmentCells : IntInf.int option, maxAuxTags : int option, maxBgzfDecompressedBytes : IntInf.int option, maxBigWigZoomLevels : int option, maxCramSliceRecords : int option, maxHeaderBytes : IntInf.int option, maxIndexBins : int option, maxLineBytes : int option, maxRecordBytes : IntInf.int option, maxSequenceBytes : IntInf.int option, maxTreeDepth : int option} -> ByteSource.source -> reader` |
| val | [`openWriter`](../sig/BIO_BGZF.md#val-openwriter) | `{buildGzi : bool, level : Deflate.level} -> ByteSink.sink -> writer` |
| val | [`readBytes`](../sig/BIO_BGZF.md#val-readbytes) | `reader * int -> Word8Vector.vector` |
| val | [`readExact`](../sig/BIO_BGZF.md#val-readexact) | `reader * int -> Word8Vector.vector` |
| val | [`readLine`](../sig/BIO_BGZF.md#val-readline) | `reader -> string option` |
| val | [`seekVoffset`](../sig/BIO_BGZF.md#val-seekvoffset) | `reader * voffset -> unit` |
| val | [`sniffKind`](../sig/BIO_BGZF.md#val-sniffkind) | `Word8Vector.vector -> stream_kind` |
| val | [`uncompressedToVoffset`](../sig/BIO_BGZF.md#val-uncompressedtovoffset) | `gzi_index * IntInf.int -> voffset` |
| val | [`voffsetCoffset`](../sig/BIO_BGZF.md#val-voffsetcoffset) | `voffset -> IntInf.int` |
| val | [`voffsetFromWord64`](../sig/BIO_BGZF.md#val-voffsetfromword64) | `Word64.word -> voffset` |
| val | [`voffsetToWord64`](../sig/BIO_BGZF.md#val-voffsettoword64) | `voffset -> Word64.word` |
| val | [`voffsetUoffset`](../sig/BIO_BGZF.md#val-voffsetuoffset) | `voffset -> int` |
| val | [`writeBytes`](../sig/BIO_BGZF.md#val-writebytes) | `writer * Word8Vector.vector -> unit` |
| val | [`writeSlice`](../sig/BIO_BGZF.md#val-writeslice) | `writer * Word8VectorSlice.slice -> unit` |
| val | [`writeString`](../sig/BIO_BGZF.md#val-writestring) | `writer * string -> unit` |
| val | [`writerVoffset`](../sig/BIO_BGZF.md#val-writervoffset) | `writer -> voffset` |

---

<sub>Generated by runedoc from lib/bio/io/bio\_bgzf.sml; do not edit.</sub>
