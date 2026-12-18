# signature ARCHIVE_FS

[Archive foundations](../README.md) &rsaquo; Compression and archives &rsaquo; **ARCHIVE_FS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 25 of 25 entries documented |
| Tests | not listed |
| Source | [lib/archive/archive\_fs\_sig.sml](../../../../lib/archive/archive_fs_sig.sml) |

## Synopsis

```sml
signature ARCHIVE_FS
structure ArchiveFs :> ARCHIVE_FS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ArchiveFs`](../str/ArchiveFs.md) | Safe filesystem extraction and deterministic directory traversal primitives. | [lib/archive/archive\_fs.sml](../../../../lib/archive/archive_fs.sml) |

Safe filesystem extraction and deterministic directory traversal primitives
shared across Rune archive libraries.

## Interface

<pre>
signature ARCHIVE_FS =
sig
  datatype <a href="#type-overwrite_policy">overwrite_policy</a> =
      <a href="#con-failifexists">FailIfExists</a>
    | <a href="#con-overwrite">Overwrite</a>
    | <a href="#con-skipexisting">SkipExisting</a>
  datatype <a href="#type-symlink_extract_policy">symlink_extract_policy</a> =
      <a href="#con-symlinkreject">SymlinkReject</a>
    | <a href="#con-symlinkignore">SymlinkIgnore</a>
    | <a href="#con-symlinkextractsafe">SymlinkExtractSafe</a>
  datatype <a href="#type-hardlink_extract_policy">hardlink_extract_policy</a> =
      <a href="#con-hardlinkreject">HardlinkReject</a>
    | <a href="#con-hardlinkignore">HardlinkIgnore</a>
    | <a href="#con-hardlinkextractsafe">HardlinkExtractSafe</a>
  datatype <a href="#type-special_file_policy">special_file_policy</a> =
      <a href="#con-specialreject">SpecialReject</a>
    | <a href="#con-specialignore">SpecialIgnore</a>
  datatype <a href="#type-symlink_pack_policy">symlink_pack_policy</a> =
      <a href="#con-packfollow">PackFollow</a>
    | <a href="#con-packstorelink">PackStoreLink</a>
    | <a href="#con-packskip">PackSkip</a>
  datatype <a href="#type-issue_severity">issue_severity</a> =
      <a href="#con-severityerror">SeverityError</a>
    | <a href="#con-severitywarning">SeverityWarning</a>
  type <a href="#type-extract_report">extract_report</a> = {
    <a href="#fld-extract_report.filesextracted">filesExtracted</a> : int,
    <a href="#fld-extract_report.dirscreated">dirsCreated</a> : int,
    <a href="#fld-extract_report.symlinkscreated">symlinksCreated</a> : int,
    <a href="#fld-extract_report.hardlinkscreated">hardlinksCreated</a> : int,
    <a href="#fld-extract_report.entriesskipped">entriesSkipped</a> : int,
    <a href="#fld-extract_report.byteswritten">bytesWritten</a> : IntInf.int
  }
  datatype <a href="#type-fs_error">fs_error</a> =
      <a href="#con-escapedroot">EscapedRoot</a> of string
    | <a href="#con-symlinktraversal">SymlinkTraversal</a> of string
    | <a href="#con-blockedbyfile">BlockedByFile</a> of string
  datatype <a href="#type-existing_error">existing_error</a> =
      <a href="#con-targetexists">TargetExists</a> of string
    | <a href="#con-existingsymlink">ExistingSymlink</a> of string
    | <a href="#con-cannotoverwritedirectory">CannotOverwriteDirectory</a> of string
  datatype <a href="#type-existing_action">existing_action</a> =
      <a href="#con-proceed">Proceed</a>
    | <a href="#con-skip">Skip</a>
  datatype <a href="#type-hardlink_error">hardlink_error</a> =
      <a href="#con-unsafetargetpath">UnsafeTargetPath</a> of ArchivePath.path_issue * string
    | <a href="#con-missingtarget">MissingTarget</a> of string
    | <a href="#con-symlinktarget">SymlinkTarget</a> of string
    | <a href="#con-directorytarget">DirectoryTarget</a> of string
    | <a href="#con-escapedtarget">EscapedTarget</a> of string
    | <a href="#con-hardlinkfserror">HardlinkFsError</a> of fs_error
    | <a href="#con-hardlinkexistingerror">HardlinkExistingError</a> of existing_error
  val <a href="#val-pathexists">pathExists</a> : string -&gt; bool
  val <a href="#val-iscontained">isContained</a> : {<a href="#fld-iscontained.rootreal">rootReal</a> : string, <a href="#fld-iscontained.canonicalpath">canonicalPath</a> : string} -&gt; bool
  val <a href="#val-ensuredestroot">ensureDestRoot</a> : string -&gt; string
  val <a href="#val-splitparentandleaf">splitParentAndLeaf</a> : string list -&gt; string list * string
  val <a href="#val-mkdirssafe">mkdirsSafe</a> : {
    <a href="#fld-mkdirssafe.rootreal">rootReal</a> : string,
    <a href="#fld-mkdirssafe.relsegments">relSegments</a> : string list,
    <a href="#fld-mkdirssafe.onerror">onError</a> : fs_error -&gt; 'a
  } -&gt; string * int
  val <a href="#val-checkexisting">checkExisting</a> : {
    <a href="#fld-checkexisting.overwrite">overwrite</a> : overwrite_policy,
    <a href="#fld-checkexisting.targetpath">targetPath</a> : string,
    <a href="#fld-checkexisting.onerror">onError</a> : existing_error -&gt; 'a
  } -&gt; existing_action
  val <a href="#val-createhardlinksafe">createHardlinkSafe</a> : {
    <a href="#fld-createhardlinksafe.rootreal">rootReal</a> : string,
    <a href="#fld-createhardlinksafe.entrysegments">entrySegments</a> : string list,
    <a href="#fld-createhardlinksafe.targetraw">targetRaw</a> : string,
    <a href="#fld-createhardlinksafe.overwrite">overwrite</a> : overwrite_policy,
    <a href="#fld-createhardlinksafe.onerror">onError</a> : hardlink_error -&gt; 'a
  } -&gt; {dirsCreated : int, created : bool}
  val <a href="#val-modebitstoposix">modeBitsToPosix</a> : {<a href="#fld-modebitstoposix.mode">mode</a> : Word32.word, <a href="#fld-modebitstoposix.stripspecial">stripSpecial</a> : bool} -&gt; Posix.FileSys.S.mode
  val <a href="#val-posixmodetoword32">posixModeToWord32</a> : Posix.FileSys.ST.stat -&gt; Word32.word
  val <a href="#val-applyunixmode">applyUnixMode</a> : {<a href="#fld-applyunixmode.path">path</a> : string, <a href="#fld-applyunixmode.mode">mode</a> : Word32.word, <a href="#fld-applyunixmode.stripspecial">stripSpecial</a> : bool} -&gt; unit
  val <a href="#val-applymtime">applyMtime</a> : {<a href="#fld-applymtime.path">path</a> : string, <a href="#fld-applymtime.instant">instant</a> : DateTime.instant} -&gt; unit
  val <a href="#val-readsortednames">readSortedNames</a> : string -&gt; string list
  datatype <a href="#type-walk_item">walk_item</a> =
      <a href="#con-walkfile">WalkFile</a> of {<a href="#fld-walkfile.relpath">relPath</a> : string, <a href="#fld-walkfile.fullpath">fullPath</a> : string}
    | <a href="#con-walkemptydir">WalkEmptyDir</a> of {<a href="#fld-walkemptydir.relpath">relPath</a> : string, <a href="#fld-walkemptydir.fullpath">fullPath</a> : string}
    | <a href="#con-walksymlink">WalkSymlink</a> of {<a href="#fld-walksymlink.relpath">relPath</a> : string, <a href="#fld-walksymlink.fullpath">fullPath</a> : string, <a href="#fld-walksymlink.target">target</a> : string}
  val <a href="#val-walkdirsorted">walkDirSorted</a> : {
    <a href="#fld-walkdirsorted.rootdir">rootDir</a> : string,
    <a href="#fld-walkdirsorted.symlinks">symlinks</a> : symlink_pack_policy,
    <a href="#fld-walkdirsorted.includeemptydirs">includeEmptyDirs</a> : bool,
    <a href="#fld-walkdirsorted.filter">filter</a> : (string -&gt; bool) option
  } -&gt; walk_item list
end
</pre>

### <a name="type-overwrite_policy"></a>`overwrite_policy`

```sml
datatype overwrite_policy =
    FailIfExists
  | Overwrite
  | SkipExisting
```

Policy when an extraction target path already exists on disk.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-failifexists"></a>`FailIfExists` |  |  |
| <a name="con-overwrite"></a>`Overwrite` |  |  |
| <a name="con-skipexisting"></a>`SkipExisting` |  |  |

### <a name="type-symlink_extract_policy"></a>`symlink_extract_policy`

```sml
datatype symlink_extract_policy =
    SymlinkReject
  | SymlinkIgnore
  | SymlinkExtractSafe
```

Policy for symbolic links encountered during extraction.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-symlinkreject"></a>`SymlinkReject` |  |  |
| <a name="con-symlinkignore"></a>`SymlinkIgnore` |  |  |
| <a name="con-symlinkextractsafe"></a>`SymlinkExtractSafe` |  |  |

### <a name="type-hardlink_extract_policy"></a>`hardlink_extract_policy`

```sml
datatype hardlink_extract_policy =
    HardlinkReject
  | HardlinkIgnore
  | HardlinkExtractSafe
```

Policy for hard links encountered during extraction.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-hardlinkreject"></a>`HardlinkReject` |  |  |
| <a name="con-hardlinkignore"></a>`HardlinkIgnore` |  |  |
| <a name="con-hardlinkextractsafe"></a>`HardlinkExtractSafe` |  |  |

### <a name="type-special_file_policy"></a>`special_file_policy`

```sml
datatype special_file_policy =
    SpecialReject
  | SpecialIgnore
```

Policy for device nodes, FIFOs, and special files encountered during extraction.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-specialreject"></a>`SpecialReject` |  |  |
| <a name="con-specialignore"></a>`SpecialIgnore` |  |  |

### <a name="type-symlink_pack_policy"></a>`symlink_pack_policy`

```sml
datatype symlink_pack_policy =
    PackFollow
  | PackStoreLink
  | PackSkip
```

Policy for symbolic links encountered during directory packing.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-packfollow"></a>`PackFollow` |  |  |
| <a name="con-packstorelink"></a>`PackStoreLink` |  |  |
| <a name="con-packskip"></a>`PackSkip` |  |  |

### <a name="type-issue_severity"></a>`issue_severity`

```sml
datatype issue_severity =
    SeverityError
  | SeverityWarning
```

Severity of an archive validation finding shared across archive formats.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-severityerror"></a>`SeverityError` |  |  |
| <a name="con-severitywarning"></a>`SeverityWarning` |  |  |

### <a name="type-extract_report"></a>`extract_report`

```sml
type extract_report = {
  filesExtracted : int,
  dirsCreated : int,
  symlinksCreated : int,
  hardlinksCreated : int,
  entriesSkipped : int,
  bytesWritten : IntInf.int
}
```

Summary returned by directory extraction routines.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-extract_report.filesextracted"></a>`filesExtracted` | `int` |  |
| <a name="fld-extract_report.dirscreated"></a>`dirsCreated` | `int` |  |
| <a name="fld-extract_report.symlinkscreated"></a>`symlinksCreated` | `int` |  |
| <a name="fld-extract_report.hardlinkscreated"></a>`hardlinksCreated` | `int` |  |
| <a name="fld-extract_report.entriesskipped"></a>`entriesSkipped` | `int` |  |
| <a name="fld-extract_report.byteswritten"></a>`bytesWritten` | `IntInf.int` |  |

### <a name="type-fs_error"></a>`fs_error`

```sml
datatype fs_error =
    EscapedRoot of string
  | SymlinkTraversal of string
  | BlockedByFile of string
```

Failure categories reported by [`mkdirsSafe`](#val-mkdirssafe) via caller error callbacks.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-escapedroot"></a>`EscapedRoot` | `string` |  |
| <a name="con-symlinktraversal"></a>`SymlinkTraversal` | `string` |  |
| <a name="con-blockedbyfile"></a>`BlockedByFile` | `string` |  |

### <a name="type-existing_error"></a>`existing_error`

```sml
datatype existing_error =
    TargetExists of string
  | ExistingSymlink of string
  | CannotOverwriteDirectory of string
```

Failure categories reported by [`checkExisting`](#val-checkexisting) via caller error callbacks.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-targetexists"></a>`TargetExists` | `string` |  |
| <a name="con-existingsymlink"></a>`ExistingSymlink` | `string` |  |
| <a name="con-cannotoverwritedirectory"></a>`CannotOverwriteDirectory` | `string` |  |

### <a name="type-existing_action"></a>`existing_action`

```sml
datatype existing_action =
    Proceed
  | Skip
```

Decision returned by [`checkExisting`](#val-checkexisting) for an extraction target path.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-proceed"></a>`Proceed` |  |  |
| <a name="con-skip"></a>`Skip` |  |  |

### <a name="type-hardlink_error"></a>`hardlink_error`

```sml
datatype hardlink_error =
    UnsafeTargetPath of ArchivePath.path_issue * string
  | MissingTarget of string
  | SymlinkTarget of string
  | DirectoryTarget of string
  | EscapedTarget of string
  | HardlinkFsError of fs_error
  | HardlinkExistingError of existing_error
```

Failure categories reported by [`createHardlinkSafe`](#val-createhardlinksafe) via caller error callbacks.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-unsafetargetpath"></a>`UnsafeTargetPath` | `ArchivePath.path_issue * string` |  |
| <a name="con-missingtarget"></a>`MissingTarget` | `string` |  |
| <a name="con-symlinktarget"></a>`SymlinkTarget` | `string` |  |
| <a name="con-directorytarget"></a>`DirectoryTarget` | `string` |  |
| <a name="con-escapedtarget"></a>`EscapedTarget` | `string` |  |
| <a name="con-hardlinkfserror"></a>`HardlinkFsError` | `fs_error` |  |
| <a name="con-hardlinkexistingerror"></a>`HardlinkExistingError` | `existing_error` |  |

### <a name="val-pathexists"></a>`pathExists`

```sml
val pathExists : string -> bool
```

`pathExists path` is `true` if `path` exists as a regular file, directory, or symlink (including dangling symlinks).

### <a name="val-iscontained"></a>`isContained`

```sml
val isContained : {rootReal : string, canonicalPath : string} -> bool
```

`isContained {rootReal, canonicalPath}` checks whether `canonicalPath` equals `rootReal` or lies strictly beneath `rootReal` (handling `rootReal = "/"` safely).

**Example** `isContained {rootReal = "/", canonicalPath = "/tmp/a"} andalso not (isContained {rootReal = "/tmp/a", canonicalPath = "/tmp/ab"})`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-iscontained.rootreal"></a>`rootReal` | `string` |  |
| <a name="fld-iscontained.canonicalpath"></a>`canonicalPath` | `string` |  |

### <a name="val-ensuredestroot"></a>`ensureDestRoot`

```sml
val ensureDestRoot : string -> string
```

`ensureDestRoot destDir` ensures `destDir` exists as a directory and returns its canonical [`OS.FileSys.fullPath`](../../basis/sig/OS_FILE_SYS.md#val-fullpath).

### <a name="val-splitparentandleaf"></a>`splitParentAndLeaf`

```sml
val splitParentAndLeaf : string list -> string list * string
```

`splitParentAndLeaf segs` splits non-empty path segments into `(parentSegs, leafName)`.

**Example** `splitParentAndLeaf ["a", "b", "c.txt"] = (["a", "b"], "c.txt")`

### <a name="val-mkdirssafe"></a>`mkdirsSafe`

```sml
val mkdirsSafe : {
  rootReal : string,
  relSegments : string list,
  onError : fs_error -> 'a
} -> string * int
```

`mkdirsSafe {rootReal, relSegments, onError}` safely creates directories under `rootReal`.

Verifies canonical containment, refuses to traverse any symlink component,
and returns `(finalDir, dirsCreated)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mkdirssafe.rootreal"></a>`rootReal` | `string` |  |
| <a name="fld-mkdirssafe.relsegments"></a>`relSegments` | `string list` |  |
| <a name="fld-mkdirssafe.onerror"></a>`onError` | `fs_error -> 'a` |  |

### <a name="val-checkexisting"></a>`checkExisting`

```sml
val checkExisting : {
  overwrite : overwrite_policy,
  targetPath : string,
  onError : existing_error -> 'a
} -> existing_action
```

`checkExisting {overwrite, targetPath, onError}` enforces `overwrite` on
an existing extraction target.

Removes any pre-existing file or symlink when `overwrite = Overwrite`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-checkexisting.overwrite"></a>`overwrite` | `overwrite_policy` |  |
| <a name="fld-checkexisting.targetpath"></a>`targetPath` | `string` |  |
| <a name="fld-checkexisting.onerror"></a>`onError` | `existing_error -> 'a` |  |

### <a name="val-createhardlinksafe"></a>`createHardlinkSafe`

```sml
val createHardlinkSafe : {
  rootReal : string,
  entrySegments : string list,
  targetRaw : string,
  overwrite : overwrite_policy,
  onError : hardlink_error -> 'a
} -> {dirsCreated : int, created : bool}
```

`createHardlinkSafe {rootReal, entrySegments, targetRaw, overwrite, onError}`
safely creates a hard link inside `rootReal`.

Links only to an already-extracted regular file inside `rootReal`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-createhardlinksafe.rootreal"></a>`rootReal` | `string` |  |
| <a name="fld-createhardlinksafe.entrysegments"></a>`entrySegments` | `string list` |  |
| <a name="fld-createhardlinksafe.targetraw"></a>`targetRaw` | `string` |  |
| <a name="fld-createhardlinksafe.overwrite"></a>`overwrite` | `overwrite_policy` |  |
| <a name="fld-createhardlinksafe.onerror"></a>`onError` | `hardlink_error -> 'a` |  |

### <a name="val-modebitstoposix"></a>`modeBitsToPosix`

```sml
val modeBitsToPosix : {mode : Word32.word, stripSpecial : bool} -> Posix.FileSys.S.mode
```

`modeBitsToPosix {mode, stripSpecial}` converts Unix permission bits (`0o0000..0o7777`) to [`Posix.FileSys.S.mode`](../../basis/sig/POSIX_FILE_SYS.md#type-s.mode), stripping setuid/setgid when `stripSpecial = true`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-modebitstoposix.mode"></a>`mode` | `Word32.word` |  |
| <a name="fld-modebitstoposix.stripspecial"></a>`stripSpecial` | `bool` |  |

### <a name="val-posixmodetoword32"></a>`posixModeToWord32`

```sml
val posixModeToWord32 : Posix.FileSys.ST.stat -> Word32.word
```

`posixModeToWord32 st` extracts permission bits (`0o0000..0o0777`) from a [`Posix.FileSys.ST.stat`](../../basis/sig/POSIX_FILE_SYS.md#type-st.stat) record.

### <a name="val-applyunixmode"></a>`applyUnixMode`

```sml
val applyUnixMode : {path : string, mode : Word32.word, stripSpecial : bool} -> unit
```

`applyUnixMode {path, mode, stripSpecial}` applies POSIX permissions to `path` (ignoring platform errors cleanly).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-applyunixmode.path"></a>`path` | `string` |  |
| <a name="fld-applyunixmode.mode"></a>`mode` | `Word32.word` |  |
| <a name="fld-applyunixmode.stripspecial"></a>`stripSpecial` | `bool` |  |

### <a name="val-applymtime"></a>`applyMtime`

```sml
val applyMtime : {path : string, instant : DateTime.instant} -> unit
```

`applyMtime {path, instant}` restores `path`'s modification timestamp from `instant`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-applymtime.path"></a>`path` | `string` |  |
| <a name="fld-applymtime.instant"></a>`instant` | `DateTime.instant` |  |

### <a name="val-readsortednames"></a>`readSortedNames`

```sml
val readSortedNames : string -> string list
```

`readSortedNames dir` reads and lexicographically sorts all entry names inside `dir`.

### <a name="type-walk_item"></a>`walk_item`

```sml
datatype walk_item =
    WalkFile of {relPath : string, fullPath : string}
  | WalkEmptyDir of {relPath : string, fullPath : string}
  | WalkSymlink of {relPath : string, fullPath : string, target : string}
```

One item emitted by [`walkDirSorted`](#val-walkdirsorted).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-walkfile"></a>`WalkFile` | `{relPath : string, fullPath : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-walkfile.relpath"></a>`relPath` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-walkfile.fullpath"></a>`fullPath` | `string` |  |
| <a name="con-walkemptydir"></a>`WalkEmptyDir` | `{relPath : string, fullPath : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-walkemptydir.relpath"></a>`relPath` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-walkemptydir.fullpath"></a>`fullPath` | `string` |  |
| <a name="con-walksymlink"></a>`WalkSymlink` | `{relPath : string, fullPath : string, target : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-walksymlink.relpath"></a>`relPath` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-walksymlink.fullpath"></a>`fullPath` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-walksymlink.target"></a>`target` | `string` |  |

### <a name="val-walkdirsorted"></a>`walkDirSorted`

```sml
val walkDirSorted : {
  rootDir : string,
  symlinks : symlink_pack_policy,
  includeEmptyDirs : bool,
  filter : (string -> bool) option
} -> walk_item list
```

`walkDirSorted {rootDir, symlinks, includeEmptyDirs, filter}` deterministically walks `rootDir` in sorted lexicographic order.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-walkdirsorted.rootdir"></a>`rootDir` | `string` |  |
| <a name="fld-walkdirsorted.symlinks"></a>`symlinks` | `symlink_pack_policy` |  |
| <a name="fld-walkdirsorted.includeemptydirs"></a>`includeEmptyDirs` | `bool` |  |
| <a name="fld-walkdirsorted.filter"></a>`filter` | `(string -> bool) option` |  |

---

<sub>Generated by runedoc from lib/archive/archive\_fs\_sig.sml; do not edit.</sub>
