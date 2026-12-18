# structure LhaEditor

[LHA archives](../README.md) &rsaquo; Compression and archives &rsaquo; [Structures](../structures.md) &rsaquo; **LhaEditor**

|  |  |
| --- | --- |
| Signature | [`LHA_EDITOR`](../sig/LHA_EDITOR.md) |
| Status | required |
| Members | 32 |
| Tests | not listed |
| Source | [lib/lha/lha\_editor.sml](../../../../lib/lha/lha_editor.sml) |

## Synopsis

```sml
structure LhaEditor :> LHA_EDITOR
```

Surgical lossless LHA archive updater (docs/plans/lib/lha.md, M7).

## Members

What each means is on [`LHA_EDITOR`](../sig/LHA_EDITOR.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`edit_action`](../sig/LHA_EDITOR.md#type-edit_action) | `KeepRaw` &#124; `RenameRaw` &#124; `UpdateMetaRaw` &#124; `ConvertLevelRaw` &#124; `Recompress` &#124; `Replace` &#124; `Add` &#124; `Remove` |
| type | [`edit_plan`](../sig/LHA_EDITOR.md#type-edit_plan) | `{actions : edit_action list, prefixChanged : bool, rawCopied : int, removed : int, written : int}` |
| type | [`editor`](../sig/LHA_EDITOR.md#type-editor) | *a type of its own* |
| type | [`metadata_patch`](../sig/LHA_EDITOR.md#type-metadata_patch) | `{atime : DateTime.instant option, comment : string option, ctime : DateTime.instant option, extraHeaders : LhaFormat.ext_header list option, level : LhaFormat.header_level option, method : LhaFormat.method option, mtime : DateTime.instant option, unixMode : Word32.word option}` |
| val | [`addBytes`](../sig/LHA_EDITOR.md#val-addbytes) | `editor -> {atime : DateTime.instant option, comment : string, ctime : DateTime.instant option, dosAttrs : Word8.word option, dosTime : DateTime.plain option, extraHeaders : LhaFormat.ext_header list, gid : int option, groupName : string option, kind : LhaFormat.entry_kind, level : LhaFormat.header_level option, method : LhaFormat.method option, mtime : DateTime.instant option, name : string, uid : int option, unixMode : Word32.word option, userName : string option} * Word8Vector.vector -> unit` |
| val | [`addDirectory`](../sig/LHA_EDITOR.md#val-adddirectory) | `editor -> string -> unit` |
| val | [`addFile`](../sig/LHA_EDITOR.md#val-addfile) | `editor -> {atime : DateTime.instant option, comment : string, ctime : DateTime.instant option, dosAttrs : Word8.word option, dosTime : DateTime.plain option, extraHeaders : LhaFormat.ext_header list, gid : int option, groupName : string option, kind : LhaFormat.entry_kind, level : LhaFormat.header_level option, method : LhaFormat.method option, mtime : DateTime.instant option, name : string, uid : int option, unixMode : Word32.word option, userName : string option} * string -> unit` |
| val | [`addSymlink`](../sig/LHA_EDITOR.md#val-addsymlink) | `editor -> {mtime : DateTime.instant option, name : string, target : string} -> unit` |
| val | [`appendToFile`](../sig/LHA_EDITOR.md#val-appendtofile) | `{defaultMethod : LhaFormat.method, emit64BitSizes : bool, emitCodepage : bool, emitWindowsTimestamps : bool, encoding : Encoding.scheme, fallbackToStore : bool, fixedTime : DateTime.instant option, headerLevel : LhaFormat.header_level, hostOs : LhaFormat.host_os, maxStreamBufferBytes : int, prefix : Word8Vector.vector, reproducible : bool, sortEntries : bool} -> string -> {data : Word8Vector.vector, header : {atime : DateTime.instant option, comment : string, ctime : DateTime.instant option, dosAttrs : Word8.word option, dosTime : DateTime.plain option, extraHeaders : LhaFormat.ext_header list, gid : int option, groupName : string option, kind : LhaFormat.entry_kind, level : LhaFormat.header_level option, method : LhaFormat.method option, mtime : DateTime.instant option, name : string, uid : int option, unixMode : Word32.word option, userName : string option}} list -> unit` |
| val | [`close`](../sig/LHA_EDITOR.md#val-close) | `editor -> unit` |
| val | [`commitAtomic`](../sig/LHA_EDITOR.md#val-commitatomic) | `{defaultMethod : LhaFormat.method, emit64BitSizes : bool, emitCodepage : bool, emitWindowsTimestamps : bool, encoding : Encoding.scheme, fallbackToStore : bool, fixedTime : DateTime.instant option, headerLevel : LhaFormat.header_level, hostOs : LhaFormat.host_os, maxStreamBufferBytes : int, prefix : Word8Vector.vector, reproducible : bool, sortEntries : bool} -> editor -> string -> unit` |
| val | [`commitToBytes`](../sig/LHA_EDITOR.md#val-committobytes) | `{defaultMethod : LhaFormat.method, emit64BitSizes : bool, emitCodepage : bool, emitWindowsTimestamps : bool, encoding : Encoding.scheme, fallbackToStore : bool, fixedTime : DateTime.instant option, headerLevel : LhaFormat.header_level, hostOs : LhaFormat.host_os, maxStreamBufferBytes : int, prefix : Word8Vector.vector, reproducible : bool, sortEntries : bool} -> editor -> Word8Vector.vector` |
| val | [`commitToFile`](../sig/LHA_EDITOR.md#val-committofile) | `{defaultMethod : LhaFormat.method, emit64BitSizes : bool, emitCodepage : bool, emitWindowsTimestamps : bool, encoding : Encoding.scheme, fallbackToStore : bool, fixedTime : DateTime.instant option, headerLevel : LhaFormat.header_level, hostOs : LhaFormat.host_os, maxStreamBufferBytes : int, prefix : Word8Vector.vector, reproducible : bool, sortEntries : bool} -> editor -> string -> unit` |
| val | [`convertHeaderLevel`](../sig/LHA_EDITOR.md#val-convertheaderlevel) | `editor -> LhaFormat.header_level -> unit` |
| val | [`emptyMetadataPatch`](../sig/LHA_EDITOR.md#val-emptymetadatapatch) | `metadata_patch` |
| val | [`freshenBytes`](../sig/LHA_EDITOR.md#val-freshenbytes) | `editor -> {atime : DateTime.instant option, comment : string, ctime : DateTime.instant option, dosAttrs : Word8.word option, dosTime : DateTime.plain option, extraHeaders : LhaFormat.ext_header list, gid : int option, groupName : string option, kind : LhaFormat.entry_kind, level : LhaFormat.header_level option, method : LhaFormat.method option, mtime : DateTime.instant option, name : string, uid : int option, unixMode : Word32.word option, userName : string option} * Word8Vector.vector -> bool` |
| val | [`openArchive`](../sig/LHA_EDITOR.md#val-openarchive) | `Lha.archive -> editor` |
| val | [`openBytes`](../sig/LHA_EDITOR.md#val-openbytes) | `Word8Vector.vector -> editor` |
| val | [`openBytesWith`](../sig/LHA_EDITOR.md#val-openbyteswith) | `{defaultEncoding : Encoding.scheme, encodingOverride : Encoding.scheme option, limits : {allowDuplicateNames : bool, allowPrefixBytes : bool, allowTrailingBytes : bool, maxCompressionRatio : int option, maxEntries : int option, maxEntryUncompressed : IntInf.int option, maxExtendedHeaders : int, maxHeaderBytes : int, maxScanBytes : IntInf.int, maxTotalUncompressed : IntInf.int option, ratioMinBytes : IntInf.int}, normalizeDosCase : bool, textErrorMode : Encoding.error_mode} -> Word8Vector.vector -> editor` |
| val | [`openFile`](../sig/LHA_EDITOR.md#val-openfile) | `string -> editor` |
| val | [`openFileWith`](../sig/LHA_EDITOR.md#val-openfilewith) | `{defaultEncoding : Encoding.scheme, encodingOverride : Encoding.scheme option, limits : {allowDuplicateNames : bool, allowPrefixBytes : bool, allowTrailingBytes : bool, maxCompressionRatio : int option, maxEntries : int option, maxEntryUncompressed : IntInf.int option, maxExtendedHeaders : int, maxHeaderBytes : int, maxScanBytes : IntInf.int, maxTotalUncompressed : IntInf.int option, ratioMinBytes : IntInf.int}, normalizeDosCase : bool, textErrorMode : Encoding.error_mode} -> string -> editor` |
| val | [`plan`](../sig/LHA_EDITOR.md#val-plan) | `editor -> edit_plan` |
| val | [`remove`](../sig/LHA_EDITOR.md#val-remove) | `editor -> string -> bool` |
| val | [`removeByIndex`](../sig/LHA_EDITOR.md#val-removebyindex) | `editor -> int -> unit` |
| val | [`removeMatching`](../sig/LHA_EDITOR.md#val-removematching) | `editor -> ({atimeUtc : DateTime.instant option, comment : string, compressedSize : IntInf.int, crc16 : Word32.word, ctimeUtc : DateTime.instant option, dataOffset : IntInf.int, gid : int option, groupName : string option, header : {atimeUtc : DateTime.instant option, codepage : int option, comment : string, commonCrc16 : Word32.word option, compressedSize : IntInf.int, crc16 : Word32.word, ctimeUtc : DateTime.instant option, dosAttrs : Word8.word, extendedHeaders : LhaFormat.ext_header list, gid : int option, groupName : string option, hostOs : LhaFormat.host_os, kind : LhaFormat.entry_kind, level : LhaFormat.header_level, method : LhaFormat.method, mtimeDos : DateTime.plain option, mtimeUtc : DateTime.instant option, name : string, rawDirectory : Word8Vector.vector, rawFilename : Word8Vector.vector, uid : int option, uncompressedSize : IntInf.int, unixMode : Word32.word option, userName : string option}, headerOffset : IntInf.int, hostOs : LhaFormat.host_os, index : int, kind : LhaFormat.entry_kind, level : LhaFormat.header_level, method : LhaFormat.method, mtimeDos : DateTime.plain option, mtimeUtc : DateTime.instant option, name : string, uid : int option, uncompressedSize : IntInf.int, unixMode : Word32.word option, userName : string option} -> bool) -> int` |
| val | [`rename`](../sig/LHA_EDITOR.md#val-rename) | `editor -> {from : string, to : string} -> unit` |
| val | [`replaceBytes`](../sig/LHA_EDITOR.md#val-replacebytes) | `editor -> string * Word8Vector.vector -> unit` |
| val | [`replaceFile`](../sig/LHA_EDITOR.md#val-replacefile) | `editor -> string * string -> unit` |
| val | [`setMetadata`](../sig/LHA_EDITOR.md#val-setmetadata) | `editor -> string * metadata_patch -> unit` |
| val | [`setPrefix`](../sig/LHA_EDITOR.md#val-setprefix) | `editor -> Word8Vector.vector -> unit` |
| val | [`stripPaths`](../sig/LHA_EDITOR.md#val-strippaths) | `editor -> int` |
| val | [`updateBytes`](../sig/LHA_EDITOR.md#val-updatebytes) | `editor -> {atime : DateTime.instant option, comment : string, ctime : DateTime.instant option, dosAttrs : Word8.word option, dosTime : DateTime.plain option, extraHeaders : LhaFormat.ext_header list, gid : int option, groupName : string option, kind : LhaFormat.entry_kind, level : LhaFormat.header_level option, method : LhaFormat.method option, mtime : DateTime.instant option, name : string, uid : int option, unixMode : Word32.word option, userName : string option} * Word8Vector.vector -> bool` |

---

<sub>Generated by runedoc from lib/lha/lha\_editor.sml; do not edit.</sub>
