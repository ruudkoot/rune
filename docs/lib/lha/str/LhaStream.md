# structure LhaStream

[LHA archives](../README.md) &rsaquo; Compression and archives &rsaquo; [Structures](../structures.md) &rsaquo; **LhaStream**

|  |  |
| --- | --- |
| Signature | [`LHA_STREAM`](../sig/LHA_STREAM.md) |
| Status | required |
| Members | 27 |
| Tests | not listed |
| Source | [lib/lha/lha\_stream.sml](../../../../lib/lha/lha_stream.sml) |

## Synopsis

```sml
structure LhaStream :> LHA_STREAM
```

Constant-memory sequential LHA streaming writer and 1-byte-chunk-invariant
pull-based reader (docs/plans/lib/lha.md, M6).

## Members

What each means is on [`LHA_STREAM`](../sig/LHA_STREAM.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`entry_writer`](../sig/LHA_STREAM.md#type-entry_writer) | *a type of its own* |
| type | [`reader`](../sig/LHA_STREAM.md#type-reader) | *a type of its own* |
| type | [`stream_entry`](../sig/LHA_STREAM.md#type-stream_entry) | *a type of its own* |
| type | [`stream_summary`](../sig/LHA_STREAM.md#type-stream_summary) | `{entriesRead : int, trailingBytes : IntInf.int}` |
| type | [`writer`](../sig/LHA_STREAM.md#type-writer) | *a type of its own* |
| val | [`addDirectory`](../sig/LHA_STREAM.md#val-adddirectory) | `writer -> string -> unit` |
| val | [`addEntry`](../sig/LHA_STREAM.md#val-addentry) | `writer -> {atime : DateTime.instant option, comment : string, ctime : DateTime.instant option, dosAttrs : Word8.word option, dosTime : DateTime.plain option, extraHeaders : LhaFormat.ext_header list, gid : int option, groupName : string option, kind : LhaFormat.entry_kind, level : LhaFormat.header_level option, method : LhaFormat.method option, mtime : DateTime.instant option, name : string, uid : int option, unixMode : Word32.word option, userName : string option} * Word8Vector.vector -> unit` |
| val | [`addSymlink`](../sig/LHA_STREAM.md#val-addsymlink) | `writer -> {mtime : DateTime.instant option, name : string, target : string} -> unit` |
| val | [`beginEntry`](../sig/LHA_STREAM.md#val-beginentry) | `writer -> {atime : DateTime.instant option, comment : string, ctime : DateTime.instant option, dosAttrs : Word8.word option, dosTime : DateTime.plain option, extraHeaders : LhaFormat.ext_header list, gid : int option, groupName : string option, kind : LhaFormat.entry_kind, level : LhaFormat.header_level option, method : LhaFormat.method option, mtime : DateTime.instant option, name : string, uid : int option, unixMode : Word32.word option, userName : string option} -> entry_writer` |
| val | [`copyRawEntry`](../sig/LHA_STREAM.md#val-copyrawentry) | `writer -> Lha.archive * {atimeUtc : DateTime.instant option, comment : string, compressedSize : IntInf.int, crc16 : Word32.word, ctimeUtc : DateTime.instant option, dataOffset : IntInf.int, gid : int option, groupName : string option, header : {atimeUtc : DateTime.instant option, codepage : int option, comment : string, commonCrc16 : Word32.word option, compressedSize : IntInf.int, crc16 : Word32.word, ctimeUtc : DateTime.instant option, dosAttrs : Word8.word, extendedHeaders : LhaFormat.ext_header list, gid : int option, groupName : string option, hostOs : LhaFormat.host_os, kind : LhaFormat.entry_kind, level : LhaFormat.header_level, method : LhaFormat.method, mtimeDos : DateTime.plain option, mtimeUtc : DateTime.instant option, name : string, rawDirectory : Word8Vector.vector, rawFilename : Word8Vector.vector, uid : int option, uncompressedSize : IntInf.int, unixMode : Word32.word option, userName : string option}, headerOffset : IntInf.int, hostOs : LhaFormat.host_os, index : int, kind : LhaFormat.entry_kind, level : LhaFormat.header_level, method : LhaFormat.method, mtimeDos : DateTime.plain option, mtimeUtc : DateTime.instant option, name : string, uid : int option, uncompressedSize : IntInf.int, unixMode : Word32.word option, userName : string option} -> unit` |
| val | [`copyRawEntryWith`](../sig/LHA_STREAM.md#val-copyrawentrywith) | `writer -> Lha.archive * {atimeUtc : DateTime.instant option, comment : string, compressedSize : IntInf.int, crc16 : Word32.word, ctimeUtc : DateTime.instant option, dataOffset : IntInf.int, gid : int option, groupName : string option, header : {atimeUtc : DateTime.instant option, codepage : int option, comment : string, commonCrc16 : Word32.word option, compressedSize : IntInf.int, crc16 : Word32.word, ctimeUtc : DateTime.instant option, dosAttrs : Word8.word, extendedHeaders : LhaFormat.ext_header list, gid : int option, groupName : string option, hostOs : LhaFormat.host_os, kind : LhaFormat.entry_kind, level : LhaFormat.header_level, method : LhaFormat.method, mtimeDos : DateTime.plain option, mtimeUtc : DateTime.instant option, name : string, rawDirectory : Word8Vector.vector, rawFilename : Word8Vector.vector, uid : int option, uncompressedSize : IntInf.int, unixMode : Word32.word option, userName : string option}, headerOffset : IntInf.int, hostOs : LhaFormat.host_os, index : int, kind : LhaFormat.entry_kind, level : LhaFormat.header_level, method : LhaFormat.method, mtimeDos : DateTime.plain option, mtimeUtc : DateTime.instant option, name : string, uid : int option, uncompressedSize : IntInf.int, unixMode : Word32.word option, userName : string option} * {comment : string option, extraHeaders : LhaFormat.ext_header list option, level : LhaFormat.header_level option, mtime : DateTime.instant option, name : string option, unixMode : Word32.word option} -> unit` |
| val | [`endEntry`](../sig/LHA_STREAM.md#val-endentry) | `entry_writer -> unit` |
| val | [`entryInfo`](../sig/LHA_STREAM.md#val-entryinfo) | `stream_entry -> {atimeUtc : DateTime.instant option, codepage : int option, comment : string, commonCrc16 : Word32.word option, compressedSize : IntInf.int, crc16 : Word32.word, ctimeUtc : DateTime.instant option, dosAttrs : Word8.word, extendedHeaders : LhaFormat.ext_header list, gid : int option, groupName : string option, hostOs : LhaFormat.host_os, kind : LhaFormat.entry_kind, level : LhaFormat.header_level, method : LhaFormat.method, mtimeDos : DateTime.plain option, mtimeUtc : DateTime.instant option, name : string, rawDirectory : Word8Vector.vector, rawFilename : Word8Vector.vector, uid : int option, uncompressedSize : IntInf.int, unixMode : Word32.word option, userName : string option}` |
| val | [`finishReader`](../sig/LHA_STREAM.md#val-finishreader) | `reader -> stream_summary` |
| val | [`finishWriter`](../sig/LHA_STREAM.md#val-finishwriter) | `writer -> unit` |
| val | [`newReader`](../sig/LHA_STREAM.md#val-newreader) | `{defaultEncoding : Encoding.scheme, encodingOverride : Encoding.scheme option, limits : {allowDuplicateNames : bool, allowPrefixBytes : bool, allowTrailingBytes : bool, maxCompressionRatio : int option, maxEntries : int option, maxEntryUncompressed : IntInf.int option, maxExtendedHeaders : int, maxHeaderBytes : int, maxScanBytes : IntInf.int, maxTotalUncompressed : IntInf.int option, ratioMinBytes : IntInf.int}, normalizeDosCase : bool, textErrorMode : Encoding.error_mode} -> (unit -> Word8Vector.vector) -> reader` |
| val | [`newWriter`](../sig/LHA_STREAM.md#val-newwriter) | `{defaultMethod : LhaFormat.method, emit64BitSizes : bool, emitCodepage : bool, emitWindowsTimestamps : bool, encoding : Encoding.scheme, fallbackToStore : bool, fixedTime : DateTime.instant option, headerLevel : LhaFormat.header_level, hostOs : LhaFormat.host_os, maxStreamBufferBytes : int, prefix : Word8Vector.vector, reproducible : bool, sortEntries : bool} -> ByteSink.sink -> writer` |
| val | [`nextEntry`](../sig/LHA_STREAM.md#val-nextentry) | `reader -> stream_entry option` |
| val | [`readAll`](../sig/LHA_STREAM.md#val-readall) | `stream_entry -> Word8Vector.vector` |
| val | [`readChunk`](../sig/LHA_STREAM.md#val-readchunk) | `stream_entry * int -> Word8Vector.vector` |
| val | [`readFromBytes`](../sig/LHA_STREAM.md#val-readfrombytes) | `{defaultEncoding : Encoding.scheme, encodingOverride : Encoding.scheme option, limits : {allowDuplicateNames : bool, allowPrefixBytes : bool, allowTrailingBytes : bool, maxCompressionRatio : int option, maxEntries : int option, maxEntryUncompressed : IntInf.int option, maxExtendedHeaders : int, maxHeaderBytes : int, maxScanBytes : IntInf.int, maxTotalUncompressed : IntInf.int option, ratioMinBytes : IntInf.int}, normalizeDosCase : bool, textErrorMode : Encoding.error_mode} -> Word8Vector.vector -> reader` |
| val | [`readFromInstream`](../sig/LHA_STREAM.md#val-readfrominstream) | `{defaultEncoding : Encoding.scheme, encodingOverride : Encoding.scheme option, limits : {allowDuplicateNames : bool, allowPrefixBytes : bool, allowTrailingBytes : bool, maxCompressionRatio : int option, maxEntries : int option, maxEntryUncompressed : IntInf.int option, maxExtendedHeaders : int, maxHeaderBytes : int, maxScanBytes : IntInf.int, maxTotalUncompressed : IntInf.int option, ratioMinBytes : IntInf.int}, normalizeDosCase : bool, textErrorMode : Encoding.error_mode} -> BinIO.instream -> reader` |
| val | [`skipEntry`](../sig/LHA_STREAM.md#val-skipentry) | `stream_entry -> unit` |
| val | [`writeChunk`](../sig/LHA_STREAM.md#val-writechunk) | `entry_writer * Word8VectorSlice.slice -> unit` |
| val | [`writeToBytes`](../sig/LHA_STREAM.md#val-writetobytes) | `{defaultMethod : LhaFormat.method, emit64BitSizes : bool, emitCodepage : bool, emitWindowsTimestamps : bool, encoding : Encoding.scheme, fallbackToStore : bool, fixedTime : DateTime.instant option, headerLevel : LhaFormat.header_level, hostOs : LhaFormat.host_os, maxStreamBufferBytes : int, prefix : Word8Vector.vector, reproducible : bool, sortEntries : bool} -> writer * (unit -> Word8Vector.vector)` |
| val | [`writeToFile`](../sig/LHA_STREAM.md#val-writetofile) | `{defaultMethod : LhaFormat.method, emit64BitSizes : bool, emitCodepage : bool, emitWindowsTimestamps : bool, encoding : Encoding.scheme, fallbackToStore : bool, fixedTime : DateTime.instant option, headerLevel : LhaFormat.header_level, hostOs : LhaFormat.host_os, maxStreamBufferBytes : int, prefix : Word8Vector.vector, reproducible : bool, sortEntries : bool} -> string -> writer` |
| val | [`writeToOutstream`](../sig/LHA_STREAM.md#val-writetooutstream) | `{defaultMethod : LhaFormat.method, emit64BitSizes : bool, emitCodepage : bool, emitWindowsTimestamps : bool, encoding : Encoding.scheme, fallbackToStore : bool, fixedTime : DateTime.instant option, headerLevel : LhaFormat.header_level, hostOs : LhaFormat.host_os, maxStreamBufferBytes : int, prefix : Word8Vector.vector, reproducible : bool, sortEntries : bool} -> BinIO.outstream -> writer` |

---

<sub>Generated by runedoc from lib/lha/lha\_stream.sml; do not edit.</sub>
