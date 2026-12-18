# structure ArjEditor

[ARJ archives](../README.md) &rsaquo; Compression and archives &rsaquo; [Structures](../structures.md) &rsaquo; **ArjEditor**

|  |  |
| --- | --- |
| Signature | [`ARJ_EDITOR`](../sig/ARJ_EDITOR.md) |
| Status | required |
| Members | 37 |
| Tests | not listed |
| Source | [lib/arj/arj\_editor.sml](../../../../lib/arj/arj_editor.sml) |

## Synopsis

```sml
structure ArjEditor :> ARJ_EDITOR
```

Surgical lossless ARJ archive updater (docs/plans/lib/arj.md, M9).

## Members

What each means is on [`ARJ_EDITOR`](../sig/ARJ_EDITOR.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`edit_action`](../sig/ARJ_EDITOR.md#type-edit_action) | `KeepRaw` &#124; `RenameRaw` &#124; `UpdateMetaRaw` &#124; `ReEncryptRaw` &#124; `Recompress` &#124; `Replace` &#124; `Add` &#124; `Remove` |
| type | [`edit_plan`](../sig/ARJ_EDITOR.md#type-edit_plan) | `{actions : edit_action list, commentChanged : bool, newChapter : int option, prefixChanged : bool, rawCopied : int, removed : int, securityEnvelopeCleared : bool, written : int}` |
| type | [`editor`](../sig/ARJ_EDITOR.md#type-editor) | *a type of its own* |
| type | [`metadata_patch`](../sig/ARJ_EDITOR.md#type-metadata_patch) | `{atime : DateTime.instant option, comment : string option, ctime : DateTime.instant option, extendedHeaders : ArjFormat.ext_header list option, fileMode : Word32.word option, method : ArjFormat.method option, mtime : DateTime.instant option}` |
| val | [`addBytes`](../sig/ARJ_EDITOR.md#val-addbytes) | `editor -> {atime : DateTime.instant option, comment : string, ctime : DateTime.instant option, dosTime : DateTime.plain option, encryption : (ArjFormat.encryption * string) option, extendedHeaders : ArjFormat.ext_header list, fileMode : Word32.word option, fileType : ArjFormat.file_type, firstChapter : int, lastChapter : int, method : ArjFormat.method option, mtime : DateTime.instant option, name : string, passwordModifier : Word8.word option} * Word8Vector.vector -> unit` |
| val | [`addDirectory`](../sig/ARJ_EDITOR.md#val-adddirectory) | `editor -> string -> unit` |
| val | [`addFile`](../sig/ARJ_EDITOR.md#val-addfile) | `editor -> {atime : DateTime.instant option, comment : string, ctime : DateTime.instant option, dosTime : DateTime.plain option, encryption : (ArjFormat.encryption * string) option, extendedHeaders : ArjFormat.ext_header list, fileMode : Word32.word option, fileType : ArjFormat.file_type, firstChapter : int, lastChapter : int, method : ArjFormat.method option, mtime : DateTime.instant option, name : string, passwordModifier : Word8.word option} * string -> unit` |
| val | [`addSymlink`](../sig/ARJ_EDITOR.md#val-addsymlink) | `editor -> {mtime : DateTime.instant option, name : string, target : string} -> unit` |
| val | [`appendToFile`](../sig/ARJ_EDITOR.md#val-appendtofile) | `{ansiCodepage : bool, archiveName : string, comment : string, defaultMethod : ArjFormat.method, emitR9Timestamps : bool, encoding : Encoding.scheme, encryption : (ArjFormat.encryption * string) option, fallbackToStore : bool, fixedTime : DateTime.instant option, hostOs : ArjFormat.host_os, maxStreamBufferBytes : int, passwordModifier : Word8.word option, prefix : Word8Vector.vector, protectionFactor : int option, reproducible : bool, sortEntries : bool} -> string -> {data : Word8Vector.vector, header : {atime : DateTime.instant option, comment : string, ctime : DateTime.instant option, dosTime : DateTime.plain option, encryption : (ArjFormat.encryption * string) option, extendedHeaders : ArjFormat.ext_header list, fileMode : Word32.word option, fileType : ArjFormat.file_type, firstChapter : int, lastChapter : int, method : ArjFormat.method option, mtime : DateTime.instant option, name : string, passwordModifier : Word8.word option}} list -> unit` |
| val | [`close`](../sig/ARJ_EDITOR.md#val-close) | `editor -> unit` |
| val | [`commitAsNewChapter`](../sig/ARJ_EDITOR.md#val-commitasnewchapter) | `editor -> unit` |
| val | [`commitAtomic`](../sig/ARJ_EDITOR.md#val-commitatomic) | `{ansiCodepage : bool, archiveName : string, comment : string, defaultMethod : ArjFormat.method, emitR9Timestamps : bool, encoding : Encoding.scheme, encryption : (ArjFormat.encryption * string) option, fallbackToStore : bool, fixedTime : DateTime.instant option, hostOs : ArjFormat.host_os, maxStreamBufferBytes : int, passwordModifier : Word8.word option, prefix : Word8Vector.vector, protectionFactor : int option, reproducible : bool, sortEntries : bool} -> editor -> string -> unit` |
| val | [`commitToBytes`](../sig/ARJ_EDITOR.md#val-committobytes) | `{ansiCodepage : bool, archiveName : string, comment : string, defaultMethod : ArjFormat.method, emitR9Timestamps : bool, encoding : Encoding.scheme, encryption : (ArjFormat.encryption * string) option, fallbackToStore : bool, fixedTime : DateTime.instant option, hostOs : ArjFormat.host_os, maxStreamBufferBytes : int, passwordModifier : Word8.word option, prefix : Word8Vector.vector, protectionFactor : int option, reproducible : bool, sortEntries : bool} -> editor -> Word8Vector.vector` |
| val | [`commitToFile`](../sig/ARJ_EDITOR.md#val-committofile) | `{ansiCodepage : bool, archiveName : string, comment : string, defaultMethod : ArjFormat.method, emitR9Timestamps : bool, encoding : Encoding.scheme, encryption : (ArjFormat.encryption * string) option, fallbackToStore : bool, fixedTime : DateTime.instant option, hostOs : ArjFormat.host_os, maxStreamBufferBytes : int, passwordModifier : Word8.word option, prefix : Word8Vector.vector, protectionFactor : int option, reproducible : bool, sortEntries : bool} -> editor -> string -> unit` |
| val | [`deleteChapter`](../sig/ARJ_EDITOR.md#val-deletechapter) | `editor -> int -> unit` |
| val | [`emptyMetadataPatch`](../sig/ARJ_EDITOR.md#val-emptymetadatapatch) | `metadata_patch` |
| val | [`freshenBytes`](../sig/ARJ_EDITOR.md#val-freshenbytes) | `editor -> {atime : DateTime.instant option, comment : string, ctime : DateTime.instant option, dosTime : DateTime.plain option, encryption : (ArjFormat.encryption * string) option, extendedHeaders : ArjFormat.ext_header list, fileMode : Word32.word option, fileType : ArjFormat.file_type, firstChapter : int, lastChapter : int, method : ArjFormat.method option, mtime : DateTime.instant option, name : string, passwordModifier : Word8.word option} * Word8Vector.vector -> bool` |
| val | [`openArchive`](../sig/ARJ_EDITOR.md#val-openarchive) | `Arj.archive -> editor` |
| val | [`openBytes`](../sig/ARJ_EDITOR.md#val-openbytes) | `Word8Vector.vector -> editor` |
| val | [`openBytesWith`](../sig/ARJ_EDITOR.md#val-openbyteswith) | `{encodingOverride : Encoding.scheme option, limits : {allowDuplicateNames : bool, allowEncrypted : bool, allowPrefixBytes : bool, allowTrailingBytes : bool, maxCompressionRatio : int option, maxEntries : int option, maxEntryUncompressed : IntInf.int option, maxExtendedHeaderBytes : int, maxExtendedHeaders : int, maxHeaderBytes : int, maxScanBytes : IntInf.int, maxTotalUncompressed : IntInf.int option, ratioMinBytes : IntInf.int, strictLzssDistances : bool}, normalizeTextMode : bool, textErrorMode : Encoding.error_mode} -> Word8Vector.vector -> editor` |
| val | [`openFile`](../sig/ARJ_EDITOR.md#val-openfile) | `string -> editor` |
| val | [`openFileWith`](../sig/ARJ_EDITOR.md#val-openfilewith) | `{encodingOverride : Encoding.scheme option, limits : {allowDuplicateNames : bool, allowEncrypted : bool, allowPrefixBytes : bool, allowTrailingBytes : bool, maxCompressionRatio : int option, maxEntries : int option, maxEntryUncompressed : IntInf.int option, maxExtendedHeaderBytes : int, maxExtendedHeaders : int, maxHeaderBytes : int, maxScanBytes : IntInf.int, maxTotalUncompressed : IntInf.int option, ratioMinBytes : IntInf.int, strictLzssDistances : bool}, normalizeTextMode : bool, textErrorMode : Encoding.error_mode} -> string -> editor` |
| val | [`plan`](../sig/ARJ_EDITOR.md#val-plan) | `editor -> edit_plan` |
| val | [`remove`](../sig/ARJ_EDITOR.md#val-remove) | `editor -> string -> bool` |
| val | [`removeByIndex`](../sig/ARJ_EDITOR.md#val-removebyindex) | `editor -> int -> unit` |
| val | [`removeMatching`](../sig/ARJ_EDITOR.md#val-removematching) | `editor -> ({altName : string option, archiverVer : int, atimeUtc : DateTime.instant option, comment : string, compressedSize : IntInf.int, crc32 : Word32.word, ctimeUtc : DateTime.instant option, encryption : ArjFormat.encryption, extendedHeaders : ArjFormat.ext_header list, fileMode : Word32.word, fileType : ArjFormat.file_type, firstChapter : int, flags : {backup : bool, dualName : bool, extFile : bool, garbled : bool, pathSym : bool, raw : Word8.word, volume : bool}, fragments : {compressedSize : IntInf.int, continuedFromPrev : bool, continuedToNext : bool, crc32 : Word32.word, dataOffset : IntInf.int, extFilePos : IntInf.int, headerOffset : IntInf.int, uncompressedSize : IntInf.int, volumeIndex : int} list, hostOs : ArjFormat.host_os, index : int, lastChapter : int, method : ArjFormat.method, minVerToExtract : int, mtimeDos : DateTime.plain option, mtimeUtc : DateTime.instant option, name : string, ownerName : {group : string option, user : string} option, ownerNumeric : {gid : Word32.word, uid : Word32.word} option, passwordModifier : Word8.word, rawComment : Word8Vector.vector, rawMtime : Word32.word, rawName : Word8Vector.vector, uncompressedSize : IntInf.int, unixMode : Word32.word option, unixSpecial : ArjFormat.ux_special option} -> bool) -> int` |
| val | [`rename`](../sig/ARJ_EDITOR.md#val-rename) | `editor -> {from : string, to : string} -> unit` |
| val | [`replaceBytes`](../sig/ARJ_EDITOR.md#val-replacebytes) | `editor -> string * Word8Vector.vector -> unit` |
| val | [`replaceFile`](../sig/ARJ_EDITOR.md#val-replacefile) | `editor -> string * string -> unit` |
| val | [`setArchiveComment`](../sig/ARJ_EDITOR.md#val-setarchivecomment) | `editor -> string -> unit` |
| val | [`setArchiveName`](../sig/ARJ_EDITOR.md#val-setarchivename) | `editor -> string -> unit` |
| val | [`setEncryption`](../sig/ARJ_EDITOR.md#val-setencryption) | `editor -> {name : string, newEncryption : (ArjFormat.encryption * string) option, oldPassword : string option} -> unit` |
| val | [`setMetadata`](../sig/ARJ_EDITOR.md#val-setmetadata) | `editor -> string * metadata_patch -> unit` |
| val | [`setPrefix`](../sig/ARJ_EDITOR.md#val-setprefix) | `editor -> Word8Vector.vector -> unit` |
| val | [`setProtectionFactor`](../sig/ARJ_EDITOR.md#val-setprotectionfactor) | `editor -> int option -> unit` |
| val | [`stripPaths`](../sig/ARJ_EDITOR.md#val-strippaths) | `editor -> int` |
| val | [`updateBytes`](../sig/ARJ_EDITOR.md#val-updatebytes) | `editor -> {atime : DateTime.instant option, comment : string, ctime : DateTime.instant option, dosTime : DateTime.plain option, encryption : (ArjFormat.encryption * string) option, extendedHeaders : ArjFormat.ext_header list, fileMode : Word32.word option, fileType : ArjFormat.file_type, firstChapter : int, lastChapter : int, method : ArjFormat.method option, mtime : DateTime.instant option, name : string, passwordModifier : Word8.word option} * Word8Vector.vector -> bool` |

---

<sub>Generated by runedoc from lib/arj/arj\_editor.sml; do not edit.</sub>
