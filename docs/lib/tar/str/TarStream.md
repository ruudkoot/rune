# structure TarStream

[TAR Archives](../README.md) &rsaquo; Compression and archives &rsaquo; [Structures](../structures.md) &rsaquo; **TarStream**

|  |  |
| --- | --- |
| Signature | [`TAR_STREAM`](../sig/TAR_STREAM.md) |
| Status | required |
| Members | 28 |
| Tests | not listed |
| Source | [lib/tar/tar\_stream.sml](../../../../lib/tar/tar_stream.sml) |

## Synopsis

```sml
structure TarStream :> TAR_STREAM
```

Constant-memory non-seeking TAR streaming writer and 1-byte-chunk-invariant
pull reader supporting all dialects, sparse files, and outer compressions.

## Members

What each means is on [`TAR_STREAM`](../sig/TAR_STREAM.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`entry_writer`](../sig/TAR_STREAM.md#type-entry_writer) | *a type of its own* |
| type | [`reader`](../sig/TAR_STREAM.md#type-reader) | *a type of its own* |
| type | [`stream_entry`](../sig/TAR_STREAM.md#type-stream_entry) | *a type of its own* |
| type | [`stream_summary`](../sig/TAR_STREAM.md#type-stream_summary) | `{compression : TarCodec.compression, entriesRead : int}` |
| type | [`writer`](../sig/TAR_STREAM.md#type-writer) | *a type of its own* |
| val | [`addDirectory`](../sig/TAR_STREAM.md#val-adddirectory) | `writer -> string -> unit` |
| val | [`addEntry`](../sig/TAR_STREAM.md#val-addentry) | `writer -> {atime : DateTime.instant option, ctime : DateTime.instant option, devMajor : IntInf.int, devMinor : IntInf.int, entryType : TarFormat.entry_type, gid : IntInf.int option, gname : string, linkName : string, mode : Word32.word option, mtime : DateTime.instant option, name : string, paxRecords : (string * string) list, uid : IntInf.int option, uname : string, xattrs : (string * Word8Vector.vector) list} * Word8Vector.vector -> unit` |
| val | [`addHardlink`](../sig/TAR_STREAM.md#val-addhardlink) | `writer -> {name : string, target : string} -> unit` |
| val | [`addSparseEntry`](../sig/TAR_STREAM.md#val-addsparseentry) | `writer -> {header : {atime : DateTime.instant option, ctime : DateTime.instant option, devMajor : IntInf.int, devMinor : IntInf.int, entryType : TarFormat.entry_type, gid : IntInf.int option, gname : string, linkName : string, mode : Word32.word option, mtime : DateTime.instant option, name : string, paxRecords : (string * string) list, uid : IntInf.int option, uname : string, xattrs : (string * Word8Vector.vector) list}, realSize : IntInf.int, regions : {data : Word8Vector.vector, offset : IntInf.int} list} -> unit` |
| val | [`addSymlink`](../sig/TAR_STREAM.md#val-addsymlink) | `writer -> {mtime : DateTime.instant option, name : string, target : string} -> unit` |
| val | [`beginEntry`](../sig/TAR_STREAM.md#val-beginentry) | `writer -> {atime : DateTime.instant option, ctime : DateTime.instant option, devMajor : IntInf.int, devMinor : IntInf.int, entryType : TarFormat.entry_type, gid : IntInf.int option, gname : string, linkName : string, mode : Word32.word option, mtime : DateTime.instant option, name : string, paxRecords : (string * string) list, uid : IntInf.int option, uname : string, xattrs : (string * Word8Vector.vector) list} * IntInf.int -> entry_writer` |
| val | [`copyRawEntry`](../sig/TAR_STREAM.md#val-copyrawentry) | `writer -> Tar.archive * {atime : DateTime.instant option, ctime : DateTime.instant option, dataOffset : IntInf.int, devMajor : IntInf.int, devMinor : IntInf.int, entryType : TarFormat.entry_type, gid : IntInf.int, gname : string, header : {atime : DateTime.instant option, ctime : DateTime.instant option, devMajor : IntInf.int, devMinor : IntInf.int, entryType : TarFormat.entry_type, format : TarFormat.format, gid : IntInf.int, gname : string, linkName : string, mode : Word32.word, mtime : DateTime.instant, name : string, paxRecords : (string * string) list, physicalSize : IntInf.int, size : IntInf.int, sparseMap : {length : IntInf.int, offset : IntInf.int} list option, uid : IntInf.int, uname : string, xattrs : (string * Word8Vector.vector) list}, headerOffset : IntInf.int, index : int, linkName : string, mode : Word32.word, mtime : DateTime.instant, name : string, paxRecords : (string * string) list, physicalSize : IntInf.int, size : IntInf.int, sparseMap : {length : IntInf.int, offset : IntInf.int} list option, uid : IntInf.int, uname : string, xattrs : (string * Word8Vector.vector) list} * {atime : DateTime.instant option, ctime : DateTime.instant option, devMajor : IntInf.int, devMinor : IntInf.int, entryType : TarFormat.entry_type, gid : IntInf.int option, gname : string, linkName : string, mode : Word32.word option, mtime : DateTime.instant option, name : string, paxRecords : (string * string) list, uid : IntInf.int option, uname : string, xattrs : (string * Word8Vector.vector) list} option -> unit` |
| val | [`endEntry`](../sig/TAR_STREAM.md#val-endentry) | `entry_writer -> unit` |
| val | [`entryInfo`](../sig/TAR_STREAM.md#val-entryinfo) | `stream_entry -> {atime : DateTime.instant option, ctime : DateTime.instant option, devMajor : IntInf.int, devMinor : IntInf.int, entryType : TarFormat.entry_type, format : TarFormat.format, gid : IntInf.int, gname : string, linkName : string, mode : Word32.word, mtime : DateTime.instant, name : string, paxRecords : (string * string) list, physicalSize : IntInf.int, size : IntInf.int, sparseMap : {length : IntInf.int, offset : IntInf.int} list option, uid : IntInf.int, uname : string, xattrs : (string * Word8Vector.vector) list}` |
| val | [`finishReader`](../sig/TAR_STREAM.md#val-finishreader) | `reader -> stream_summary` |
| val | [`finishWriter`](../sig/TAR_STREAM.md#val-finishwriter) | `writer -> unit` |
| val | [`newReader`](../sig/TAR_STREAM.md#val-newreader) | `{compressionOverride : TarCodec.compression option, limits : {allowDuplicateNames : bool, allowTrailingBytes : bool, maxCompressionRatio : int option, maxDictSize : int, maxEntries : int option, maxEntryUncompressed : IntInf.int option, maxLz4BlockSize : int, maxMetaBytes : int, maxPaxRecords : int, maxSparseEntries : int, maxStreamBytes : IntInf.int option, maxTotalUncompressed : IntInf.int option, ratioMinBytes : IntInf.int, requireTwoZeroBlocks : bool}} -> (unit -> Word8Vector.vector) -> reader` |
| val | [`newWriter`](../sig/TAR_STREAM.md#val-newwriter) | `{compression : TarCodec.compression, fixedTime : DateTime.instant option, format : TarFormat.format, reproducible : bool, sortEntries : bool} -> ByteSink.sink -> writer` |
| val | [`nextEntry`](../sig/TAR_STREAM.md#val-nextentry) | `reader -> stream_entry option` |
| val | [`readAll`](../sig/TAR_STREAM.md#val-readall) | `stream_entry -> Word8Vector.vector` |
| val | [`readChunk`](../sig/TAR_STREAM.md#val-readchunk) | `stream_entry * int -> Word8Vector.vector` |
| val | [`readFromBytes`](../sig/TAR_STREAM.md#val-readfrombytes) | `{compressionOverride : TarCodec.compression option, limits : {allowDuplicateNames : bool, allowTrailingBytes : bool, maxCompressionRatio : int option, maxDictSize : int, maxEntries : int option, maxEntryUncompressed : IntInf.int option, maxLz4BlockSize : int, maxMetaBytes : int, maxPaxRecords : int, maxSparseEntries : int, maxStreamBytes : IntInf.int option, maxTotalUncompressed : IntInf.int option, ratioMinBytes : IntInf.int, requireTwoZeroBlocks : bool}} -> Word8Vector.vector -> reader` |
| val | [`readFromInstream`](../sig/TAR_STREAM.md#val-readfrominstream) | `{compressionOverride : TarCodec.compression option, limits : {allowDuplicateNames : bool, allowTrailingBytes : bool, maxCompressionRatio : int option, maxDictSize : int, maxEntries : int option, maxEntryUncompressed : IntInf.int option, maxLz4BlockSize : int, maxMetaBytes : int, maxPaxRecords : int, maxSparseEntries : int, maxStreamBytes : IntInf.int option, maxTotalUncompressed : IntInf.int option, ratioMinBytes : IntInf.int, requireTwoZeroBlocks : bool}} -> BinIO.instream -> reader` |
| val | [`skipEntry`](../sig/TAR_STREAM.md#val-skipentry) | `stream_entry -> unit` |
| val | [`writeChunk`](../sig/TAR_STREAM.md#val-writechunk) | `entry_writer * Word8VectorSlice.slice -> unit` |
| val | [`writeToBytes`](../sig/TAR_STREAM.md#val-writetobytes) | `{compression : TarCodec.compression, fixedTime : DateTime.instant option, format : TarFormat.format, reproducible : bool, sortEntries : bool} -> writer * (unit -> Word8Vector.vector)` |
| val | [`writeToFile`](../sig/TAR_STREAM.md#val-writetofile) | `{compression : TarCodec.compression, fixedTime : DateTime.instant option, format : TarFormat.format, reproducible : bool, sortEntries : bool} -> string -> writer` |
| val | [`writeToOutstream`](../sig/TAR_STREAM.md#val-writetooutstream) | `{compression : TarCodec.compression, fixedTime : DateTime.instant option, format : TarFormat.format, reproducible : bool, sortEntries : bool} -> BinIO.outstream -> writer` |

---

<sub>Generated by runedoc from lib/tar/tar\_stream.sml; do not edit.</sub>
