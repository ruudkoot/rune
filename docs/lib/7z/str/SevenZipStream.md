# structure SevenZipStream

[7z archives](../README.md) &rsaquo; Compression and archives &rsaquo; [Structures](../structures.md) &rsaquo; **SevenZipStream**

|  |  |
| --- | --- |
| Signature | [`SEVEN_ZIP_STREAM`](../sig/SEVEN_ZIP_STREAM.md) |
| Status | required |
| Members | 30 |
| Tests | not listed |
| Source | [lib/7z/seven\_zip\_stream.sml](../../../../lib/7z/seven_zip_stream.sml) |

## Synopsis

```sml
structure SevenZipStream :> SEVEN_ZIP_STREAM
```

Constant-memory 7z streaming writer and single-pass solid-block pull reader
(docs/plans/lib/7zip.md, M8).

## Members

What each means is on [`SEVEN_ZIP_STREAM`](../sig/SEVEN_ZIP_STREAM.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`entry_writer`](../sig/SEVEN_ZIP_STREAM.md#type-entry_writer) | *a type of its own* |
| type | [`reader`](../sig/SEVEN_ZIP_STREAM.md#type-reader) | *a type of its own* |
| type | [`stream_entry`](../sig/SEVEN_ZIP_STREAM.md#type-stream_entry) | *a type of its own* |
| type | [`stream_summary`](../sig/SEVEN_ZIP_STREAM.md#type-stream_summary) | `{entriesRead : int, foldersDecoded : int}` |
| type | [`writer`](../sig/SEVEN_ZIP_STREAM.md#type-writer) | *a type of its own* |
| val | [`addAntiItem`](../sig/SEVEN_ZIP_STREAM.md#val-addantiitem) | `writer -> string -> unit` |
| val | [`addDirectory`](../sig/SEVEN_ZIP_STREAM.md#val-adddirectory) | `writer -> string -> unit` |
| val | [`addEntry`](../sig/SEVEN_ZIP_STREAM.md#val-addentry) | `writer -> {atime : DateTime.instant option, ctime : DateTime.instant option, kind : SevenZipFormat.entry_kind, mtime : DateTime.instant option, name : string, posixMode : Word32.word option, winAttrs : Word32.word option} * Word8Vector.vector -> unit` |
| val | [`addSymlink`](../sig/SEVEN_ZIP_STREAM.md#val-addsymlink) | `writer -> {mtime : DateTime.instant option, name : string, target : string} -> unit` |
| val | [`beginEntry`](../sig/SEVEN_ZIP_STREAM.md#val-beginentry) | `writer -> {atime : DateTime.instant option, ctime : DateTime.instant option, kind : SevenZipFormat.entry_kind, mtime : DateTime.instant option, name : string, posixMode : Word32.word option, winAttrs : Word32.word option} -> entry_writer` |
| val | [`copyRawFolder`](../sig/SEVEN_ZIP_STREAM.md#val-copyrawfolder) | `writer -> {archive : SevenZip.archive, entries : ({atime : DateTime.instant option, crc32 : Word32.word option, ctime : DateTime.instant option, encrypted : bool, folderIndex : int option, index : int, kind : SevenZipFormat.entry_kind, methods : SevenZipFormat.method_id list, mtime : DateTime.instant option, name : string, offsetInFolder : IntInf.int, posixMode : Word32.word option, size : IntInf.int, winAttrs : Word32.word option} * {atime : DateTime.instant option, ctime : DateTime.instant option, kind : SevenZipFormat.entry_kind, mtime : DateTime.instant option, name : string, posixMode : Word32.word option, winAttrs : Word32.word option}) list, folderIndex : int} -> unit` |
| val | [`endEntry`](../sig/SEVEN_ZIP_STREAM.md#val-endentry) | `entry_writer -> unit` |
| val | [`entryInfo`](../sig/SEVEN_ZIP_STREAM.md#val-entryinfo) | `stream_entry -> {atime : DateTime.instant option, crc32 : Word32.word option, ctime : DateTime.instant option, encrypted : bool, folderIndex : int option, index : int, kind : SevenZipFormat.entry_kind, methods : SevenZipFormat.method_id list, mtime : DateTime.instant option, name : string, offsetInFolder : IntInf.int, posixMode : Word32.word option, size : IntInf.int, winAttrs : Word32.word option}` |
| val | [`finishReader`](../sig/SEVEN_ZIP_STREAM.md#val-finishreader) | `reader -> stream_summary` |
| val | [`finishWriter`](../sig/SEVEN_ZIP_STREAM.md#val-finishwriter) | `writer -> unit` |
| val | [`flushSolidFolder`](../sig/SEVEN_ZIP_STREAM.md#val-flushsolidfolder) | `writer -> unit` |
| val | [`newReader`](../sig/SEVEN_ZIP_STREAM.md#val-newreader) | `SevenZip.archive -> reader` |
| val | [`newWriter`](../sig/SEVEN_ZIP_STREAM.md#val-newwriter) | `{compressHeaders : bool, deterministicCryptoSeed : Word64.word option, encryptHeaders : bool, filter : SevenZip.write_filter, fixedTime : DateTime.instant option, kdfCyclesPower : int, method : SevenZip.write_method, password : string option, prefix : Word8Vector.vector, reproducible : bool, solid : SevenZip.solid_mode, sortEntries : bool} -> ByteSink.sink -> writer` |
| val | [`nextEntry`](../sig/SEVEN_ZIP_STREAM.md#val-nextentry) | `reader -> stream_entry option` |
| val | [`readAll`](../sig/SEVEN_ZIP_STREAM.md#val-readall) | `stream_entry -> Word8Vector.vector` |
| val | [`readChunk`](../sig/SEVEN_ZIP_STREAM.md#val-readchunk) | `stream_entry * int -> Word8Vector.vector` |
| val | [`readFromBytes`](../sig/SEVEN_ZIP_STREAM.md#val-readfrombytes) | `{limits : {allowDuplicateNames : bool, allowPrefixBytes : bool, allowTrailingBytes : bool, maxCodersPerFolder : int, maxCompressionRatio : int option, maxDictSize : int, maxEntries : int option, maxEntryUncompressed : IntInf.int option, maxFolderUncompressed : IntInf.int option, maxHeaderBytes : int, maxHeaderChainDepth : int, maxKdfCyclesPower : int, maxPpmdMemBytes : int, maxScanBytes : IntInf.int, maxTotalUncompressed : IntInf.int option, ratioMinBytes : IntInf.int}, password : string option} -> Word8Vector.vector -> reader` |
| val | [`readFromFile`](../sig/SEVEN_ZIP_STREAM.md#val-readfromfile) | `{limits : {allowDuplicateNames : bool, allowPrefixBytes : bool, allowTrailingBytes : bool, maxCodersPerFolder : int, maxCompressionRatio : int option, maxDictSize : int, maxEntries : int option, maxEntryUncompressed : IntInf.int option, maxFolderUncompressed : IntInf.int option, maxHeaderBytes : int, maxHeaderChainDepth : int, maxKdfCyclesPower : int, maxPpmdMemBytes : int, maxScanBytes : IntInf.int, maxTotalUncompressed : IntInf.int option, ratioMinBytes : IntInf.int}, password : string option} -> string -> reader` |
| val | [`readFromInstream`](../sig/SEVEN_ZIP_STREAM.md#val-readfrominstream) | `{limits : {allowDuplicateNames : bool, allowPrefixBytes : bool, allowTrailingBytes : bool, maxCodersPerFolder : int, maxCompressionRatio : int option, maxDictSize : int, maxEntries : int option, maxEntryUncompressed : IntInf.int option, maxFolderUncompressed : IntInf.int option, maxHeaderBytes : int, maxHeaderChainDepth : int, maxKdfCyclesPower : int, maxPpmdMemBytes : int, maxScanBytes : IntInf.int, maxTotalUncompressed : IntInf.int option, ratioMinBytes : IntInf.int}, password : string option} -> BinIO.instream -> reader` |
| val | [`readFromSource`](../sig/SEVEN_ZIP_STREAM.md#val-readfromsource) | `{limits : {allowDuplicateNames : bool, allowPrefixBytes : bool, allowTrailingBytes : bool, maxCodersPerFolder : int, maxCompressionRatio : int option, maxDictSize : int, maxEntries : int option, maxEntryUncompressed : IntInf.int option, maxFolderUncompressed : IntInf.int option, maxHeaderBytes : int, maxHeaderChainDepth : int, maxKdfCyclesPower : int, maxPpmdMemBytes : int, maxScanBytes : IntInf.int, maxTotalUncompressed : IntInf.int option, ratioMinBytes : IntInf.int}, password : string option} -> ByteSource.source -> reader` |
| val | [`skipEntry`](../sig/SEVEN_ZIP_STREAM.md#val-skipentry) | `stream_entry -> unit` |
| val | [`writeChunk`](../sig/SEVEN_ZIP_STREAM.md#val-writechunk) | `entry_writer * Word8VectorSlice.slice -> unit` |
| val | [`writeToBytes`](../sig/SEVEN_ZIP_STREAM.md#val-writetobytes) | `{compressHeaders : bool, deterministicCryptoSeed : Word64.word option, encryptHeaders : bool, filter : SevenZip.write_filter, fixedTime : DateTime.instant option, kdfCyclesPower : int, method : SevenZip.write_method, password : string option, prefix : Word8Vector.vector, reproducible : bool, solid : SevenZip.solid_mode, sortEntries : bool} -> writer * (unit -> Word8Vector.vector)` |
| val | [`writeToFile`](../sig/SEVEN_ZIP_STREAM.md#val-writetofile) | `{compressHeaders : bool, deterministicCryptoSeed : Word64.word option, encryptHeaders : bool, filter : SevenZip.write_filter, fixedTime : DateTime.instant option, kdfCyclesPower : int, method : SevenZip.write_method, password : string option, prefix : Word8Vector.vector, reproducible : bool, solid : SevenZip.solid_mode, sortEntries : bool} -> string -> writer` |
| val | [`writeToOutstream`](../sig/SEVEN_ZIP_STREAM.md#val-writetooutstream) | `{compressHeaders : bool, deterministicCryptoSeed : Word64.word option, encryptHeaders : bool, filter : SevenZip.write_filter, fixedTime : DateTime.instant option, kdfCyclesPower : int, method : SevenZip.write_method, password : string option, prefix : Word8Vector.vector, reproducible : bool, solid : SevenZip.solid_mode, sortEntries : bool} -> BinIO.outstream -> writer` |

---

<sub>Generated by runedoc from lib/7z/seven\_zip\_stream.sml; do not edit.</sub>
