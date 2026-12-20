# structure ArchiveFs

[Archive foundations](../README.md) &rsaquo; Compression and archives &rsaquo; [Structures](../structures.md) &rsaquo; **ArchiveFs**

|  |  |
| --- | --- |
| Signature | [`ARCHIVE_FS`](../sig/ARCHIVE_FS.md) |
| Status | required |
| Members | 30 |
| Tests | not listed |
| Source | [lib/archive/archive\_fs.sml](../../../../lib/archive/archive_fs.sml) |

## Synopsis

```sml
structure ArchiveFs :> ARCHIVE_FS
```

Safe filesystem extraction and deterministic directory traversal primitives.

## Members

What each means is on [`ARCHIVE_FS`](../sig/ARCHIVE_FS.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`existing_action`](../sig/ARCHIVE_FS.md#type-existing_action) | `Proceed` &#124; `Skip` |
| datatype | [`existing_error`](../sig/ARCHIVE_FS.md#type-existing_error) | `TargetExists` &#124; `ExistingSymlink` &#124; `CannotOverwriteDirectory` |
| type | [`extract_report`](../sig/ARCHIVE_FS.md#type-extract_report) | `{bytesWritten : IntInf.int, dirsCreated : int, entriesSkipped : int, filesExtracted : int, hardlinksCreated : int, symlinksCreated : int}` |
| datatype | [`fs_error`](../sig/ARCHIVE_FS.md#type-fs_error) | `EscapedRoot` &#124; `SymlinkTraversal` &#124; `BlockedByFile` |
| datatype | [`hardlink_error`](../sig/ARCHIVE_FS.md#type-hardlink_error) | `UnsafeTargetPath` &#124; `MissingTarget` &#124; `SymlinkTarget` &#124; `DirectoryTarget` &#124; `EscapedTarget` &#124; `HardlinkFsError` &#124; `HardlinkExistingError` |
| datatype | [`hardlink_extract_policy`](../sig/ARCHIVE_FS.md#type-hardlink_extract_policy) | `HardlinkReject` &#124; `HardlinkIgnore` &#124; `HardlinkExtractSafe` |
| datatype | [`issue_severity`](../sig/ARCHIVE_FS.md#type-issue_severity) | `SeverityError` &#124; `SeverityWarning` |
| datatype | [`overwrite_policy`](../sig/ARCHIVE_FS.md#type-overwrite_policy) | `FailIfExists` &#124; `Overwrite` &#124; `SkipExisting` |
| datatype | [`special_file_policy`](../sig/ARCHIVE_FS.md#type-special_file_policy) | `SpecialReject` &#124; `SpecialIgnore` |
| type | [`stat_meta`](../sig/ARCHIVE_FS.md#type-stat_meta) | `{isDir : bool, isLink : bool, mode : Word32.word, mtime : DateTime.instant, size : IntInf.int}` |
| datatype | [`symlink_error`](../sig/ARCHIVE_FS.md#type-symlink_error) | `UnsafeLinkTarget` &#124; `SymlinkFsError` &#124; `SymlinkExistingError` |
| datatype | [`symlink_extract_policy`](../sig/ARCHIVE_FS.md#type-symlink_extract_policy) | `SymlinkReject` &#124; `SymlinkIgnore` &#124; `SymlinkExtractSafe` |
| datatype | [`symlink_pack_policy`](../sig/ARCHIVE_FS.md#type-symlink_pack_policy) | `PackFollow` &#124; `PackStoreLink` &#124; `PackSkip` |
| datatype | [`walk_item`](../sig/ARCHIVE_FS.md#type-walk_item) | `WalkFile` &#124; `WalkEmptyDir` &#124; `WalkSymlink` |
| val | [`applyMtime`](../sig/ARCHIVE_FS.md#val-applymtime) | `{instant : DateTime.instant, path : string} -> unit` |
| val | [`applyUnixMode`](../sig/ARCHIVE_FS.md#val-applyunixmode) | `{mode : Word32.word, path : string, stripSpecial : bool} -> unit` |
| val | [`checkExisting`](../sig/ARCHIVE_FS.md#val-checkexisting) | `{onError : existing_error -> 'a, overwrite : overwrite_policy, targetPath : string} -> existing_action` |
| val | [`createHardlinkSafe`](../sig/ARCHIVE_FS.md#val-createhardlinksafe) | `{entrySegments : string list, onError : hardlink_error -> 'a, overwrite : overwrite_policy, rootReal : string, targetRaw : string} -> {created : bool, dirsCreated : int}` |
| val | [`createSymlinkSafe`](../sig/ARCHIVE_FS.md#val-createsymlinksafe) | `{entrySegments : string list, onError : symlink_error -> 'a, overwrite : overwrite_policy, rootReal : string, targetRaw : string} -> {created : bool, dirsCreated : int}` |
| val | [`ensureDestRoot`](../sig/ARCHIVE_FS.md#val-ensuredestroot) | `string -> string` |
| val | [`extractFileSafe`](../sig/ARCHIVE_FS.md#val-extractfilesafe) | `{entrySegments : string list, mode : Word32.word option, mtime : DateTime.instant option, onExistingError : existing_error -> 'a, onFsError : fs_error -> 'b, overwrite : overwrite_policy, rootReal : string, stripSpecial : bool, writeTo : ByteSink.sink -> IntInf.int} -> {bytesWritten : IntInf.int, dirsCreated : int, extracted : bool}` |
| val | [`isContained`](../sig/ARCHIVE_FS.md#val-iscontained) | `{canonicalPath : string, rootReal : string} -> bool` |
| val | [`lstatMeta`](../sig/ARCHIVE_FS.md#val-lstatmeta) | `string -> stat_meta` |
| val | [`mkdirsSafe`](../sig/ARCHIVE_FS.md#val-mkdirssafe) | `{onError : fs_error -> 'a, relSegments : string list, rootReal : string} -> string * int` |
| val | [`pathExists`](../sig/ARCHIVE_FS.md#val-pathexists) | `string -> bool` |
| val | [`readSortedNames`](../sig/ARCHIVE_FS.md#val-readsortednames) | `string -> string list` |
| val | [`splitParentAndLeaf`](../sig/ARCHIVE_FS.md#val-splitparentandleaf) | `string list -> string list * string` |
| val | [`statMeta`](../sig/ARCHIVE_FS.md#val-statmeta) | `string -> stat_meta` |
| val | [`streamDiskFile`](../sig/ARCHIVE_FS.md#val-streamdiskfile) | `{chunkSize : int, onChunk : Word8VectorSlice.slice -> unit, path : string} -> IntInf.int` |
| val | [`walkDirSorted`](../sig/ARCHIVE_FS.md#val-walkdirsorted) | `{filter : (string -> bool) option, includeEmptyDirs : bool, rootDir : string, symlinks : symlink_pack_policy} -> walk_item list` |

---

<sub>Generated by runedoc from lib/archive/archive\_fs.sml; do not edit.</sub>
