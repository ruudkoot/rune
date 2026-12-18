# structure SevenZipEditor

[7z archives](../README.md) &rsaquo; Compression and archives &rsaquo; [Structures](../structures.md) &rsaquo; **SevenZipEditor**

|  |  |
| --- | --- |
| Signature | [`SEVEN_ZIP_EDITOR`](../sig/SEVEN_ZIP_EDITOR.md) |
| Status | required |
| Members | 32 |
| Tests | not listed |
| Source | [lib/7z/seven\_zip\_editor.sml](../../../../lib/7z/seven_zip_editor.sml) |

## Synopsis

```sml
structure SevenZipEditor :> SEVEN_ZIP_EDITOR
```

Surgical lossless 7z archive updater (docs/plans/lib/7zip.md, M9).

## Members

What each means is on [`SEVEN_ZIP_EDITOR`](../sig/SEVEN_ZIP_EDITOR.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`edit_action`](../sig/SEVEN_ZIP_EDITOR.md#type-edit_action) | `KeepRaw` &#124; `RenameRaw` &#124; `UpdateMetaRaw` &#124; `RepackSolidMember` &#124; `Replace` &#124; `Add` &#124; `Remove` |
| type | [`edit_plan`](../sig/SEVEN_ZIP_EDITOR.md#type-edit_plan) | `{actions : edit_action list, addedEntries : int, headerOnlyEdit : bool, prefixChanged : bool, rawCopiedFolders : int, removedEntries : int, repackedFolders : int}` |
| type | [`editor`](../sig/SEVEN_ZIP_EDITOR.md#type-editor) | *a type of its own* |
| type | [`metadata_patch`](../sig/SEVEN_ZIP_EDITOR.md#type-metadata_patch) | `{atime : DateTime.instant option, ctime : DateTime.instant option, mtime : DateTime.instant option, posixMode : Word32.word option, winAttrs : Word32.word option}` |
| val | [`addAntiItem`](../sig/SEVEN_ZIP_EDITOR.md#val-addantiitem) | `editor -> string -> unit` |
| val | [`addBytes`](../sig/SEVEN_ZIP_EDITOR.md#val-addbytes) | `editor -> {atime : DateTime.instant option, ctime : DateTime.instant option, kind : SevenZipFormat.entry_kind, mtime : DateTime.instant option, name : string, posixMode : Word32.word option, winAttrs : Word32.word option} * Word8Vector.vector -> unit` |
| val | [`addDirectory`](../sig/SEVEN_ZIP_EDITOR.md#val-adddirectory) | `editor -> string -> unit` |
| val | [`addFile`](../sig/SEVEN_ZIP_EDITOR.md#val-addfile) | `editor -> {atime : DateTime.instant option, ctime : DateTime.instant option, kind : SevenZipFormat.entry_kind, mtime : DateTime.instant option, name : string, posixMode : Word32.word option, winAttrs : Word32.word option} * string -> unit` |
| val | [`addSymlink`](../sig/SEVEN_ZIP_EDITOR.md#val-addsymlink) | `editor -> {mtime : DateTime.instant option, name : string, target : string} -> unit` |
| val | [`appendToFile`](../sig/SEVEN_ZIP_EDITOR.md#val-appendtofile) | `{compressHeaders : bool, deterministicCryptoSeed : Word64.word option, encryptHeaders : bool, filter : SevenZip.write_filter, fixedTime : DateTime.instant option, kdfCyclesPower : int, method : SevenZip.write_method, password : string option, prefix : Word8Vector.vector, reproducible : bool, solid : SevenZip.solid_mode, sortEntries : bool} -> string -> {data : Word8Vector.vector, header : {atime : DateTime.instant option, ctime : DateTime.instant option, kind : SevenZipFormat.entry_kind, mtime : DateTime.instant option, name : string, posixMode : Word32.word option, winAttrs : Word32.word option}} list -> unit` |
| val | [`close`](../sig/SEVEN_ZIP_EDITOR.md#val-close) | `editor -> unit` |
| val | [`commitAtomic`](../sig/SEVEN_ZIP_EDITOR.md#val-commitatomic) | `{compressHeaders : bool, deterministicCryptoSeed : Word64.word option, encryptHeaders : bool, filter : SevenZip.write_filter, fixedTime : DateTime.instant option, kdfCyclesPower : int, method : SevenZip.write_method, password : string option, prefix : Word8Vector.vector, reproducible : bool, solid : SevenZip.solid_mode, sortEntries : bool} -> editor -> string -> unit` |
| val | [`commitToBytes`](../sig/SEVEN_ZIP_EDITOR.md#val-committobytes) | `{compressHeaders : bool, deterministicCryptoSeed : Word64.word option, encryptHeaders : bool, filter : SevenZip.write_filter, fixedTime : DateTime.instant option, kdfCyclesPower : int, method : SevenZip.write_method, password : string option, prefix : Word8Vector.vector, reproducible : bool, solid : SevenZip.solid_mode, sortEntries : bool} -> editor -> Word8Vector.vector` |
| val | [`commitToFile`](../sig/SEVEN_ZIP_EDITOR.md#val-committofile) | `{compressHeaders : bool, deterministicCryptoSeed : Word64.word option, encryptHeaders : bool, filter : SevenZip.write_filter, fixedTime : DateTime.instant option, kdfCyclesPower : int, method : SevenZip.write_method, password : string option, prefix : Word8Vector.vector, reproducible : bool, solid : SevenZip.solid_mode, sortEntries : bool} -> editor -> string -> unit` |
| val | [`emptyMetadataPatch`](../sig/SEVEN_ZIP_EDITOR.md#val-emptymetadatapatch) | `metadata_patch` |
| val | [`freshenBytes`](../sig/SEVEN_ZIP_EDITOR.md#val-freshenbytes) | `editor -> {atime : DateTime.instant option, ctime : DateTime.instant option, kind : SevenZipFormat.entry_kind, mtime : DateTime.instant option, name : string, posixMode : Word32.word option, winAttrs : Word32.word option} * Word8Vector.vector -> bool` |
| val | [`openArchive`](../sig/SEVEN_ZIP_EDITOR.md#val-openarchive) | `SevenZip.archive -> editor` |
| val | [`openBytes`](../sig/SEVEN_ZIP_EDITOR.md#val-openbytes) | `Word8Vector.vector -> editor` |
| val | [`openBytesWith`](../sig/SEVEN_ZIP_EDITOR.md#val-openbyteswith) | `{limits : {allowDuplicateNames : bool, allowPrefixBytes : bool, allowTrailingBytes : bool, maxCodersPerFolder : int, maxCompressionRatio : int option, maxDictSize : int, maxEntries : int option, maxEntryUncompressed : IntInf.int option, maxFolderUncompressed : IntInf.int option, maxHeaderBytes : int, maxHeaderChainDepth : int, maxKdfCyclesPower : int, maxPpmdMemBytes : int, maxScanBytes : IntInf.int, maxTotalUncompressed : IntInf.int option, ratioMinBytes : IntInf.int}, password : string option} -> Word8Vector.vector -> editor` |
| val | [`openFile`](../sig/SEVEN_ZIP_EDITOR.md#val-openfile) | `string -> editor` |
| val | [`openFileWith`](../sig/SEVEN_ZIP_EDITOR.md#val-openfilewith) | `{limits : {allowDuplicateNames : bool, allowPrefixBytes : bool, allowTrailingBytes : bool, maxCodersPerFolder : int, maxCompressionRatio : int option, maxDictSize : int, maxEntries : int option, maxEntryUncompressed : IntInf.int option, maxFolderUncompressed : IntInf.int option, maxHeaderBytes : int, maxHeaderChainDepth : int, maxKdfCyclesPower : int, maxPpmdMemBytes : int, maxScanBytes : IntInf.int, maxTotalUncompressed : IntInf.int option, ratioMinBytes : IntInf.int}, password : string option} -> string -> editor` |
| val | [`plan`](../sig/SEVEN_ZIP_EDITOR.md#val-plan) | `editor -> edit_plan` |
| val | [`remove`](../sig/SEVEN_ZIP_EDITOR.md#val-remove) | `editor -> string -> bool` |
| val | [`removeByIndex`](../sig/SEVEN_ZIP_EDITOR.md#val-removebyindex) | `editor -> int -> unit` |
| val | [`removeMatching`](../sig/SEVEN_ZIP_EDITOR.md#val-removematching) | `editor -> ({atime : DateTime.instant option, crc32 : Word32.word option, ctime : DateTime.instant option, encrypted : bool, folderIndex : int option, index : int, kind : SevenZipFormat.entry_kind, methods : SevenZipFormat.method_id list, mtime : DateTime.instant option, name : string, offsetInFolder : IntInf.int, posixMode : Word32.word option, size : IntInf.int, winAttrs : Word32.word option} -> bool) -> int` |
| val | [`rename`](../sig/SEVEN_ZIP_EDITOR.md#val-rename) | `editor -> {from : string, to : string} -> unit` |
| val | [`replaceBytes`](../sig/SEVEN_ZIP_EDITOR.md#val-replacebytes) | `editor -> string * Word8Vector.vector -> unit` |
| val | [`replaceFile`](../sig/SEVEN_ZIP_EDITOR.md#val-replacefile) | `editor -> string * string -> unit` |
| val | [`setMetadata`](../sig/SEVEN_ZIP_EDITOR.md#val-setmetadata) | `editor -> string * metadata_patch -> unit` |
| val | [`setPrefix`](../sig/SEVEN_ZIP_EDITOR.md#val-setprefix) | `editor -> Word8Vector.vector -> unit` |
| val | [`stripPaths`](../sig/SEVEN_ZIP_EDITOR.md#val-strippaths) | `editor -> int` |
| val | [`updateBytes`](../sig/SEVEN_ZIP_EDITOR.md#val-updatebytes) | `editor -> {atime : DateTime.instant option, ctime : DateTime.instant option, kind : SevenZipFormat.entry_kind, mtime : DateTime.instant option, name : string, posixMode : Word32.word option, winAttrs : Word32.word option} * Word8Vector.vector -> bool` |

---

<sub>Generated by runedoc from lib/7z/seven\_zip\_editor.sml; do not edit.</sub>
