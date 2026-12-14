# structure ZipStream

[ZIP archives](../README.md) &rsaquo; Compression &rsaquo; [Structures](../structures.md) &rsaquo; **ZipStream**

|  |  |
| --- | --- |
| Signature | [`ZIP_STREAM`](../sig/ZIP_STREAM.md) |
| Status | required |
| Members | 29 |
| Tests | not listed |
| Source | [lib/zip/zip\_stream.sml](../../../../lib/zip/zip_stream.sml) |

## Synopsis

```sml
structure ZipStream :> ZIP_STREAM
```

Constant-memory sequential ZIP streaming writer and pull-based reader.

## Members

What each means is on [`ZIP_STREAM`](../sig/ZIP_STREAM.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`entry_writer`](../sig/ZIP_STREAM.md#type-entry_writer) | *a type of its own* |
| type | [`local_entry_info`](../sig/ZIP_STREAM.md#type-local_entry_info) | `{compressedSize : IntInf.int, crc32 : Word32.word, dosTime : DateTime.plain, encryption : ZipFormat.encryption, extra : ZipFormat.extra_field list, flags : {centralDirEncrypted : bool, dataDescriptor : bool, encrypted : bool, lzmaEosMarker : bool, raw : Word32.word, strongEncryption : bool, utf8 : bool}, hasDataDescriptor : bool, method : ZipFormat.method, name : string, rawName : Word8Vector.vector, uncompressedSize : IntInf.int, utcTime : DateTime.instant option}` |
| type | [`reader`](../sig/ZIP_STREAM.md#type-reader) | *a type of its own* |
| type | [`stream_entry`](../sig/ZIP_STREAM.md#type-stream_entry) | *a type of its own* |
| type | [`stream_summary`](../sig/ZIP_STREAM.md#type-stream_summary) | `{centralDirectoryVerified : bool, comment : string, entriesRead : int}` |
| type | [`writer`](../sig/ZIP_STREAM.md#type-writer) | *a type of its own* |
| val | [`addDirectory`](../sig/ZIP_STREAM.md#val-adddirectory) | `writer -> string -> unit` |
| val | [`addEntry`](../sig/ZIP_STREAM.md#val-addentry) | `writer -> {comment : string, deflateLevel : Deflate.level option, dosTime : DateTime.plain option, encryption : (ZipFormat.encryption * string) option, externalAttrs : Word32.word option, extra : ZipFormat.extra_field list, kind : ZipFormat.entry_kind, method : ZipFormat.method option, mtime : DateTime.instant option, name : string, unixMode : Word32.word option} * Word8Vector.vector -> unit` |
| val | [`addStoredRaw`](../sig/ZIP_STREAM.md#val-addstoredraw) | `writer -> {data : Word8Vector.vector, dosTime : DateTime.plain option, name : string} -> unit` |
| val | [`addSymlink`](../sig/ZIP_STREAM.md#val-addsymlink) | `writer -> {mtime : DateTime.instant option, name : string, target : string} -> unit` |
| val | [`beginEntry`](../sig/ZIP_STREAM.md#val-beginentry) | `writer -> {comment : string, deflateLevel : Deflate.level option, dosTime : DateTime.plain option, encryption : (ZipFormat.encryption * string) option, externalAttrs : Word32.word option, extra : ZipFormat.extra_field list, kind : ZipFormat.entry_kind, method : ZipFormat.method option, mtime : DateTime.instant option, name : string, unixMode : Word32.word option} -> entry_writer` |
| val | [`copyRawEntry`](../sig/ZIP_STREAM.md#val-copyrawentry) | `writer -> Zip.archive * {comment : string, compressedSize : IntInf.int, crc32 : Word32.word, dosTime : DateTime.plain, encryption : ZipFormat.encryption, externalAttrs : Word32.word, extra : ZipFormat.extra_field list, flags : {centralDirEncrypted : bool, dataDescriptor : bool, encrypted : bool, lzmaEosMarker : bool, raw : Word32.word, strongEncryption : bool, utf8 : bool}, gid : IntInf.int option, hostOs : ZipFormat.host_os, index : int, internalAttrs : int, isZip64 : bool, kind : ZipFormat.entry_kind, localHeaderOffset : IntInf.int, method : ZipFormat.method, name : string, rawComment : Word8Vector.vector, rawExtra : Word8Vector.vector, rawName : Word8Vector.vector, uid : IntInf.int option, uncompressedSize : IntInf.int, unixMode : Word32.word option, utcTime : DateTime.instant option, versionMadeBy : int, versionNeeded : int} -> unit` |
| val | [`copyRawEntryWith`](../sig/ZIP_STREAM.md#val-copyrawentrywith) | `writer -> Zip.archive * {comment : string, compressedSize : IntInf.int, crc32 : Word32.word, dosTime : DateTime.plain, encryption : ZipFormat.encryption, externalAttrs : Word32.word, extra : ZipFormat.extra_field list, flags : {centralDirEncrypted : bool, dataDescriptor : bool, encrypted : bool, lzmaEosMarker : bool, raw : Word32.word, strongEncryption : bool, utf8 : bool}, gid : IntInf.int option, hostOs : ZipFormat.host_os, index : int, internalAttrs : int, isZip64 : bool, kind : ZipFormat.entry_kind, localHeaderOffset : IntInf.int, method : ZipFormat.method, name : string, rawComment : Word8Vector.vector, rawExtra : Word8Vector.vector, rawName : Word8Vector.vector, uid : IntInf.int option, uncompressedSize : IntInf.int, unixMode : Word32.word option, utcTime : DateTime.instant option, versionMadeBy : int, versionNeeded : int} * {comment : string option, extra : ZipFormat.extra_field list option, mtime : DateTime.instant option, name : string option, unixMode : Word32.word option} -> unit` |
| val | [`endEntry`](../sig/ZIP_STREAM.md#val-endentry) | `entry_writer -> unit` |
| val | [`entryInfo`](../sig/ZIP_STREAM.md#val-entryinfo) | `stream_entry -> local_entry_info` |
| val | [`finishReader`](../sig/ZIP_STREAM.md#val-finishreader) | `reader -> stream_summary` |
| val | [`finishWriter`](../sig/ZIP_STREAM.md#val-finishwriter) | `writer -> unit` |
| val | [`newReader`](../sig/ZIP_STREAM.md#val-newreader) | `{codecs : (int * {name : string, newDecoder : IntInf.int option -> {feed : Word8VectorSlice.slice -> {consumed : int, finished : bool, out : Word8Vector.vector}, finish : unit -> unit}, newEncoder : (Deflate.level -> {feed : Word8VectorSlice.slice -> Word8Vector.vector, finish : unit -> Word8Vector.vector}) option}) list, legacyEncoding : Encoding.scheme, limits : {allowDuplicateNames : bool, allowOverlappingEntries : bool, allowPrefixBytes : bool, allowTrailingBytes : bool, checkLocalCentralConsistency : bool, iso21320Only : bool, maxCommentBytes : int, maxCompressionRatio : int option, maxEntries : int option, maxEntryUncompressed : IntInf.int option, maxExtraBytes : int, maxLzmaDictBytes : int option, maxTotalUncompressed : IntInf.int option, maxZstdWindowBytes : IntInf.int option, ratioMinBytes : IntInf.int}, utf8Mode : Encoding.error_mode} -> (unit -> Word8Vector.vector) -> reader` |
| val | [`newWriter`](../sig/ZIP_STREAM.md#val-newwriter) | `{bzip2BlockSize : int, codecs : (int * {name : string, newDecoder : IntInf.int option -> {feed : Word8VectorSlice.slice -> {consumed : int, finished : bool, out : Word8Vector.vector}, finish : unit -> unit}, newEncoder : (Deflate.level -> {feed : Word8VectorSlice.slice -> Word8Vector.vector, finish : unit -> Word8Vector.vector}) option}) list, comment : string, defaultMethod : ZipFormat.method, deflateLevel : Deflate.level, emitExtendedTimestamp : bool, fixedTime : DateTime.instant option, forceZip64 : bool, lzmaProps : {dictSize : int, lc : int, lp : int, pb : int}, prefix : Word8Vector.vector, reproducible : bool, rngSeed : Word64.word option, sortEntries : bool, useDataDescriptor : bool, zstdOptions : {checksum : bool, level : Deflate.level, windowLog : int}} -> ArchiveIo.sink -> writer` |
| val | [`nextEntry`](../sig/ZIP_STREAM.md#val-nextentry) | `reader -> stream_entry option` |
| val | [`readAll`](../sig/ZIP_STREAM.md#val-readall) | `stream_entry -> Word8Vector.vector` |
| val | [`readChunk`](../sig/ZIP_STREAM.md#val-readchunk) | `stream_entry * int -> Word8Vector.vector` |
| val | [`readFromBytes`](../sig/ZIP_STREAM.md#val-readfrombytes) | `{codecs : (int * {name : string, newDecoder : IntInf.int option -> {feed : Word8VectorSlice.slice -> {consumed : int, finished : bool, out : Word8Vector.vector}, finish : unit -> unit}, newEncoder : (Deflate.level -> {feed : Word8VectorSlice.slice -> Word8Vector.vector, finish : unit -> Word8Vector.vector}) option}) list, legacyEncoding : Encoding.scheme, limits : {allowDuplicateNames : bool, allowOverlappingEntries : bool, allowPrefixBytes : bool, allowTrailingBytes : bool, checkLocalCentralConsistency : bool, iso21320Only : bool, maxCommentBytes : int, maxCompressionRatio : int option, maxEntries : int option, maxEntryUncompressed : IntInf.int option, maxExtraBytes : int, maxLzmaDictBytes : int option, maxTotalUncompressed : IntInf.int option, maxZstdWindowBytes : IntInf.int option, ratioMinBytes : IntInf.int}, utf8Mode : Encoding.error_mode} -> Word8Vector.vector -> reader` |
| val | [`readFromInstream`](../sig/ZIP_STREAM.md#val-readfrominstream) | `{codecs : (int * {name : string, newDecoder : IntInf.int option -> {feed : Word8VectorSlice.slice -> {consumed : int, finished : bool, out : Word8Vector.vector}, finish : unit -> unit}, newEncoder : (Deflate.level -> {feed : Word8VectorSlice.slice -> Word8Vector.vector, finish : unit -> Word8Vector.vector}) option}) list, legacyEncoding : Encoding.scheme, limits : {allowDuplicateNames : bool, allowOverlappingEntries : bool, allowPrefixBytes : bool, allowTrailingBytes : bool, checkLocalCentralConsistency : bool, iso21320Only : bool, maxCommentBytes : int, maxCompressionRatio : int option, maxEntries : int option, maxEntryUncompressed : IntInf.int option, maxExtraBytes : int, maxLzmaDictBytes : int option, maxTotalUncompressed : IntInf.int option, maxZstdWindowBytes : IntInf.int option, ratioMinBytes : IntInf.int}, utf8Mode : Encoding.error_mode} -> BinIO.instream -> reader` |
| val | [`setPassword`](../sig/ZIP_STREAM.md#val-setpassword) | `stream_entry * string -> unit` |
| val | [`skipEntry`](../sig/ZIP_STREAM.md#val-skipentry) | `stream_entry -> unit` |
| val | [`writeChunk`](../sig/ZIP_STREAM.md#val-writechunk) | `entry_writer * Word8VectorSlice.slice -> unit` |
| val | [`writeToBytes`](../sig/ZIP_STREAM.md#val-writetobytes) | `{bzip2BlockSize : int, codecs : (int * {name : string, newDecoder : IntInf.int option -> {feed : Word8VectorSlice.slice -> {consumed : int, finished : bool, out : Word8Vector.vector}, finish : unit -> unit}, newEncoder : (Deflate.level -> {feed : Word8VectorSlice.slice -> Word8Vector.vector, finish : unit -> Word8Vector.vector}) option}) list, comment : string, defaultMethod : ZipFormat.method, deflateLevel : Deflate.level, emitExtendedTimestamp : bool, fixedTime : DateTime.instant option, forceZip64 : bool, lzmaProps : {dictSize : int, lc : int, lp : int, pb : int}, prefix : Word8Vector.vector, reproducible : bool, rngSeed : Word64.word option, sortEntries : bool, useDataDescriptor : bool, zstdOptions : {checksum : bool, level : Deflate.level, windowLog : int}} -> writer * (unit -> Word8Vector.vector)` |
| val | [`writeToFile`](../sig/ZIP_STREAM.md#val-writetofile) | `{bzip2BlockSize : int, codecs : (int * {name : string, newDecoder : IntInf.int option -> {feed : Word8VectorSlice.slice -> {consumed : int, finished : bool, out : Word8Vector.vector}, finish : unit -> unit}, newEncoder : (Deflate.level -> {feed : Word8VectorSlice.slice -> Word8Vector.vector, finish : unit -> Word8Vector.vector}) option}) list, comment : string, defaultMethod : ZipFormat.method, deflateLevel : Deflate.level, emitExtendedTimestamp : bool, fixedTime : DateTime.instant option, forceZip64 : bool, lzmaProps : {dictSize : int, lc : int, lp : int, pb : int}, prefix : Word8Vector.vector, reproducible : bool, rngSeed : Word64.word option, sortEntries : bool, useDataDescriptor : bool, zstdOptions : {checksum : bool, level : Deflate.level, windowLog : int}} -> string -> writer` |

---

<sub>Generated by runedoc from lib/zip/zip\_stream.sml; do not edit.</sub>
