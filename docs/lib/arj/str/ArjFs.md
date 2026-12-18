# structure ArjFs

[ARJ archives](../README.md) &rsaquo; Compression and archives &rsaquo; [Structures](../structures.md) &rsaquo; **ArjFs**

|  |  |
| --- | --- |
| Signature | [`ARJ_FS`](../sig/ARJ_FS.md) |
| Status | required |
| Members | 15 |
| Tests | not listed |
| Source | [lib/arj/arj\_fs.sml](../../../../lib/arj/arj_fs.sml) |

## Synopsis

```sml
structure ArjFs :> ARJ_FS
```

Safe filesystem extraction and deterministic directory packing for `lib/arj`
built over [`ArchiveFs`](../../archive/str/ArchiveFs.md) (docs/plans/lib/arj.md, M10).

## Members

What each means is on [`ARJ_FS`](../sig/ARJ_FS.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`extract_options`](../sig/ARJ_FS.md#type-extract_options) | `{chapter : int option, filter : ({altName : string option, archiverVer : int, atimeUtc : DateTime.instant option, comment : string, compressedSize : IntInf.int, crc32 : Word32.word, ctimeUtc : DateTime.instant option, encryption : ArjFormat.encryption, extendedHeaders : ArjFormat.ext_header list, fileMode : Word32.word, fileType : ArjFormat.file_type, firstChapter : int, flags : {backup : bool, dualName : bool, extFile : bool, garbled : bool, pathSym : bool, raw : Word8.word, volume : bool}, fragments : {compressedSize : IntInf.int, continuedFromPrev : bool, continuedToNext : bool, crc32 : Word32.word, dataOffset : IntInf.int, extFilePos : IntInf.int, headerOffset : IntInf.int, uncompressedSize : IntInf.int, volumeIndex : int} list, hostOs : ArjFormat.host_os, index : int, lastChapter : int, method : ArjFormat.method, minVerToExtract : int, mtimeDos : DateTime.plain option, mtimeUtc : DateTime.instant option, name : string, ownerName : {group : string option, user : string} option, ownerNumeric : {gid : Word32.word, uid : Word32.word} option, passwordModifier : Word8.word, rawComment : Word8Vector.vector, rawMtime : Word32.word, rawName : Word8Vector.vector, uncompressedSize : IntInf.int, unixMode : Word32.word option, unixSpecial : ArjFormat.ux_special option} -> bool) option, hardlinks : hardlink_extract_policy, overwrite : overwrite_policy, password : string option, readOptions : {encodingOverride : Encoding.scheme option, limits : {allowDuplicateNames : bool, allowEncrypted : bool, allowPrefixBytes : bool, allowTrailingBytes : bool, maxCompressionRatio : int option, maxEntries : int option, maxEntryUncompressed : IntInf.int option, maxExtendedHeaderBytes : int, maxExtendedHeaders : int, maxHeaderBytes : int, maxScanBytes : IntInf.int, maxTotalUncompressed : IntInf.int option, ratioMinBytes : IntInf.int, strictLzssDistances : bool}, normalizeTextMode : bool, textErrorMode : Encoding.error_mode}, restorePermissions : bool, restoreTimestamps : bool, specialDevices : ArchiveFs.special_file_policy, stripSpecialModeBits : bool, symlinks : symlink_extract_policy}` |
| type | [`extract_report`](../sig/ARJ_FS.md#type-extract_report) | `{bytesWritten : IntInf.int, dirsCreated : int, entriesSkipped : int, filesExtracted : int, hardlinksCreated : int, symlinksCreated : int}` |
| datatype | [`hardlink_extract_policy`](../sig/ARJ_FS.md#type-hardlink_extract_policy) | `HardlinkReject` &#124; `HardlinkIgnore` &#124; `HardlinkExtractSafe` |
| datatype | [`overwrite_policy`](../sig/ARJ_FS.md#type-overwrite_policy) | `FailIfExists` &#124; `Overwrite` &#124; `SkipExisting` |
| type | [`pack_options`](../sig/ARJ_FS.md#type-pack_options) | `{filter : (string -> bool) option, includeEmptyDirs : bool, symlinks : symlink_pack_policy, writeOptions : {ansiCodepage : bool, archiveName : string, comment : string, defaultMethod : ArjFormat.method, emitR9Timestamps : bool, encoding : Encoding.scheme, encryption : (ArjFormat.encryption * string) option, fallbackToStore : bool, fixedTime : DateTime.instant option, hostOs : ArjFormat.host_os, maxStreamBufferBytes : int, passwordModifier : Word8.word option, prefix : Word8Vector.vector, protectionFactor : int option, reproducible : bool, sortEntries : bool}}` |
| datatype | [`special_device_policy`](../sig/ARJ_FS.md#type-special_device_policy) | `SpecialReject` &#124; `SpecialIgnore` |
| datatype | [`symlink_extract_policy`](../sig/ARJ_FS.md#type-symlink_extract_policy) | `SymlinkReject` &#124; `SymlinkIgnore` &#124; `SymlinkExtractSafe` |
| datatype | [`symlink_pack_policy`](../sig/ARJ_FS.md#type-symlink_pack_policy) | `PackFollow` &#124; `PackStoreLink` &#124; `PackSkip` |
| val | [`defaultExtractOptions`](../sig/ARJ_FS.md#val-defaultextractoptions) | `extract_options` |
| val | [`defaultPackOptions`](../sig/ARJ_FS.md#val-defaultpackoptions) | `pack_options` |
| val | [`extractFileToDir`](../sig/ARJ_FS.md#val-extractfiletodir) | `extract_options -> {arjPath : string, destDir : string} -> extract_report` |
| val | [`extractToDir`](../sig/ARJ_FS.md#val-extracttodir) | `extract_options -> {archive : Arj.archive, destDir : string} -> extract_report` |
| val | [`extractVolumesToDir`](../sig/ARJ_FS.md#val-extractvolumestodir) | `extract_options -> {destDir : string, firstVolumePath : string} -> extract_report` |
| val | [`packDir`](../sig/ARJ_FS.md#val-packdir) | `pack_options -> {outArjPath : string, sourceDir : string} -> unit` |
| val | [`packPaths`](../sig/ARJ_FS.md#val-packpaths) | `pack_options -> {items : (string * string) list, outArjPath : string} -> unit` |

---

<sub>Generated by runedoc from lib/arj/arj\_fs.sml; do not edit.</sub>
