# structure TarEditor

[TAR Archives](../README.md) &rsaquo; Compression and archives &rsaquo; [Structures](../structures.md) &rsaquo; **TarEditor**

|  |  |
| --- | --- |
| Signature | [`TAR_EDITOR`](../sig/TAR_EDITOR.md) |
| Status | required |
| Members | 31 |
| Tests | not listed |
| Source | [lib/tar/tar\_editor.sml](../../../../lib/tar/tar_editor.sml) |

## Synopsis

```sml
structure TarEditor :> TAR_EDITOR
```

Surgical lossless TAR archive updater with raw entry streaming, atomic
commit, and O(delta) in-place append on uncompressed `.tar` files.

## Members

What each means is on [`TAR_EDITOR`](../sig/TAR_EDITOR.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`edit_action`](../sig/TAR_EDITOR.md#type-edit_action) | `KeepRaw` &#124; `RenameRaw` &#124; `UpdateMetaRaw` &#124; `Replace` &#124; `Add` &#124; `Remove` |
| type | [`edit_plan`](../sig/TAR_EDITOR.md#type-edit_plan) | `{actions : edit_action list, rawCopied : int, removed : int, written : int}` |
| type | [`editor`](../sig/TAR_EDITOR.md#type-editor) | *a type of its own* |
| type | [`metadata_patch`](../sig/TAR_EDITOR.md#type-metadata_patch) | `{atime : DateTime.instant option, ctime : DateTime.instant option, gid : IntInf.int option, gname : string option, mode : Word32.word option, mtime : DateTime.instant option, paxRecords : (string * string) list option, uid : IntInf.int option, uname : string option, xattrs : (string * Word8Vector.vector) list option}` |
| val | [`addBytes`](../sig/TAR_EDITOR.md#val-addbytes) | `editor -> {atime : DateTime.instant option, ctime : DateTime.instant option, devMajor : IntInf.int, devMinor : IntInf.int, entryType : TarFormat.entry_type, gid : IntInf.int option, gname : string, linkName : string, mode : Word32.word option, mtime : DateTime.instant option, name : string, paxRecords : (string * string) list, uid : IntInf.int option, uname : string, xattrs : (string * Word8Vector.vector) list} * Word8Vector.vector -> unit` |
| val | [`addDirectory`](../sig/TAR_EDITOR.md#val-adddirectory) | `editor -> string -> unit` |
| val | [`addFile`](../sig/TAR_EDITOR.md#val-addfile) | `editor -> {atime : DateTime.instant option, ctime : DateTime.instant option, devMajor : IntInf.int, devMinor : IntInf.int, entryType : TarFormat.entry_type, gid : IntInf.int option, gname : string, linkName : string, mode : Word32.word option, mtime : DateTime.instant option, name : string, paxRecords : (string * string) list, uid : IntInf.int option, uname : string, xattrs : (string * Word8Vector.vector) list} * string -> unit` |
| val | [`addHardlink`](../sig/TAR_EDITOR.md#val-addhardlink) | `editor -> {name : string, target : string} -> unit` |
| val | [`addSymlink`](../sig/TAR_EDITOR.md#val-addsymlink) | `editor -> {mtime : DateTime.instant option, name : string, target : string} -> unit` |
| val | [`appendToFile`](../sig/TAR_EDITOR.md#val-appendtofile) | `{compression : TarCodec.compression, fixedTime : DateTime.instant option, format : TarFormat.format, reproducible : bool, sortEntries : bool} -> string -> {data : Word8Vector.vector, header : {atime : DateTime.instant option, ctime : DateTime.instant option, devMajor : IntInf.int, devMinor : IntInf.int, entryType : TarFormat.entry_type, gid : IntInf.int option, gname : string, linkName : string, mode : Word32.word option, mtime : DateTime.instant option, name : string, paxRecords : (string * string) list, uid : IntInf.int option, uname : string, xattrs : (string * Word8Vector.vector) list}} list -> unit` |
| val | [`close`](../sig/TAR_EDITOR.md#val-close) | `editor -> unit` |
| val | [`commitAtomic`](../sig/TAR_EDITOR.md#val-commitatomic) | `{compression : TarCodec.compression, fixedTime : DateTime.instant option, format : TarFormat.format, reproducible : bool, sortEntries : bool} -> editor -> string -> unit` |
| val | [`commitToBytes`](../sig/TAR_EDITOR.md#val-committobytes) | `{compression : TarCodec.compression, fixedTime : DateTime.instant option, format : TarFormat.format, reproducible : bool, sortEntries : bool} -> editor -> Word8Vector.vector` |
| val | [`commitToFile`](../sig/TAR_EDITOR.md#val-committofile) | `{compression : TarCodec.compression, fixedTime : DateTime.instant option, format : TarFormat.format, reproducible : bool, sortEntries : bool} -> editor -> string -> unit` |
| val | [`emptyMetadataPatch`](../sig/TAR_EDITOR.md#val-emptymetadatapatch) | `metadata_patch` |
| val | [`freshenBytes`](../sig/TAR_EDITOR.md#val-freshenbytes) | `editor -> {atime : DateTime.instant option, ctime : DateTime.instant option, devMajor : IntInf.int, devMinor : IntInf.int, entryType : TarFormat.entry_type, gid : IntInf.int option, gname : string, linkName : string, mode : Word32.word option, mtime : DateTime.instant option, name : string, paxRecords : (string * string) list, uid : IntInf.int option, uname : string, xattrs : (string * Word8Vector.vector) list} * Word8Vector.vector -> bool` |
| val | [`openArchive`](../sig/TAR_EDITOR.md#val-openarchive) | `Tar.archive -> editor` |
| val | [`openBytes`](../sig/TAR_EDITOR.md#val-openbytes) | `Word8Vector.vector -> editor` |
| val | [`openBytesWith`](../sig/TAR_EDITOR.md#val-openbyteswith) | `{compressionOverride : TarCodec.compression option, limits : {allowDuplicateNames : bool, allowTrailingBytes : bool, maxCompressionRatio : int option, maxDictSize : int, maxEntries : int option, maxEntryUncompressed : IntInf.int option, maxLz4BlockSize : int, maxMetaBytes : int, maxPaxRecords : int, maxSparseEntries : int, maxStreamBytes : IntInf.int option, maxTotalUncompressed : IntInf.int option, ratioMinBytes : IntInf.int, requireTwoZeroBlocks : bool}} -> Word8Vector.vector -> editor` |
| val | [`openFile`](../sig/TAR_EDITOR.md#val-openfile) | `string -> editor` |
| val | [`openFileWith`](../sig/TAR_EDITOR.md#val-openfilewith) | `{compressionOverride : TarCodec.compression option, limits : {allowDuplicateNames : bool, allowTrailingBytes : bool, maxCompressionRatio : int option, maxDictSize : int, maxEntries : int option, maxEntryUncompressed : IntInf.int option, maxLz4BlockSize : int, maxMetaBytes : int, maxPaxRecords : int, maxSparseEntries : int, maxStreamBytes : IntInf.int option, maxTotalUncompressed : IntInf.int option, ratioMinBytes : IntInf.int, requireTwoZeroBlocks : bool}} -> string -> editor` |
| val | [`plan`](../sig/TAR_EDITOR.md#val-plan) | `editor -> edit_plan` |
| val | [`remove`](../sig/TAR_EDITOR.md#val-remove) | `editor -> string -> bool` |
| val | [`removeByIndex`](../sig/TAR_EDITOR.md#val-removebyindex) | `editor -> int -> unit` |
| val | [`removeMatching`](../sig/TAR_EDITOR.md#val-removematching) | `editor -> ({atime : DateTime.instant option, ctime : DateTime.instant option, dataOffset : IntInf.int, devMajor : IntInf.int, devMinor : IntInf.int, entryType : TarFormat.entry_type, gid : IntInf.int, gname : string, header : {atime : DateTime.instant option, ctime : DateTime.instant option, devMajor : IntInf.int, devMinor : IntInf.int, entryType : TarFormat.entry_type, format : TarFormat.format, gid : IntInf.int, gname : string, linkName : string, mode : Word32.word, mtime : DateTime.instant, name : string, paxRecords : (string * string) list, physicalSize : IntInf.int, size : IntInf.int, sparseMap : {length : IntInf.int, offset : IntInf.int} list option, uid : IntInf.int, uname : string, xattrs : (string * Word8Vector.vector) list}, headerOffset : IntInf.int, index : int, linkName : string, mode : Word32.word, mtime : DateTime.instant, name : string, paxRecords : (string * string) list, physicalSize : IntInf.int, size : IntInf.int, sparseMap : {length : IntInf.int, offset : IntInf.int} list option, uid : IntInf.int, uname : string, xattrs : (string * Word8Vector.vector) list} -> bool) -> int` |
| val | [`rename`](../sig/TAR_EDITOR.md#val-rename) | `editor -> {from : string, to : string} -> unit` |
| val | [`replaceBytes`](../sig/TAR_EDITOR.md#val-replacebytes) | `editor -> string * Word8Vector.vector -> unit` |
| val | [`replaceFile`](../sig/TAR_EDITOR.md#val-replacefile) | `editor -> string * string -> unit` |
| val | [`setMetadata`](../sig/TAR_EDITOR.md#val-setmetadata) | `editor -> string * metadata_patch -> unit` |
| val | [`stripPaths`](../sig/TAR_EDITOR.md#val-strippaths) | `editor -> int` |
| val | [`updateBytes`](../sig/TAR_EDITOR.md#val-updatebytes) | `editor -> {atime : DateTime.instant option, ctime : DateTime.instant option, devMajor : IntInf.int, devMinor : IntInf.int, entryType : TarFormat.entry_type, gid : IntInf.int option, gname : string, linkName : string, mode : Word32.word option, mtime : DateTime.instant option, name : string, paxRecords : (string * string) list, uid : IntInf.int option, uname : string, xattrs : (string * Word8Vector.vector) list} * Word8Vector.vector -> bool` |

---

<sub>Generated by runedoc from lib/tar/tar\_editor.sml; do not edit.</sub>
