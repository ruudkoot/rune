# signature TAR_FS

[TAR Archives](../README.md) &rsaquo; Compression &rsaquo; **TAR_FS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/tar/tar\_fs\_sig.sml](../../../../lib/tar/tar_fs_sig.sml) |

## Synopsis

```sml
signature TAR_FS
structure TarFs :> TAR_FS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`TarFs`](../str/TarFs.md) | PEP 706 / CVE-2007-4559 hardened TAR filesystem extraction and deterministic sorted directory packing with optional `(dev, ino)` hardlink detection. | [lib/tar/tar\_fs.sml](../../../../lib/tar/tar_fs.sml) |

Hardened filesystem extraction and sorted directory packing for `lib/tar`.

Built over [`ArchiveFs`](../../archive/str/ArchiveFs.md) with O(1)-memory streaming pipe extraction and PEP
706 / CVE-2007-4559 defenses: Zip-Slip containment (safely handling
`"."`/`"./"` root entries), symlink-jail and hardlink-jail isolation,
device/FIFO rejection, setuid/setgid stripping, and [`Tar.limits`](../sig/TAR.md#type-limits) quotas
across regular files and expanded sparse holes.

## Interface

<pre>
signature TAR_FS =
sig
  datatype <a href="#type-overwrite_policy">overwrite_policy</a> = datatype ArchiveFs.overwrite_policy
  datatype <a href="#type-symlink_extract_policy">symlink_extract_policy</a> = datatype ArchiveFs.symlink_extract_policy
  datatype <a href="#type-symlink_pack_policy">symlink_pack_policy</a> = datatype ArchiveFs.symlink_pack_policy
  datatype <a href="#type-hardlink_extract_policy">hardlink_extract_policy</a> =
      <a href="#con-hardlinkreject">HardlinkReject</a>
    | <a href="#con-hardlinkignore">HardlinkIgnore</a>
    | <a href="#con-hardlinkextractsafe">HardlinkExtractSafe</a>
  datatype <a href="#type-special_file_policy">special_file_policy</a> =
      <a href="#con-specialreject">SpecialReject</a>
    | <a href="#con-specialignore">SpecialIgnore</a>
  type <a href="#type-extract_report">extract_report</a> = {
    <a href="#fld-extract_report.filesextracted">filesExtracted</a> : int,
    <a href="#fld-extract_report.dirscreated">dirsCreated</a> : int,
    <a href="#fld-extract_report.symlinkscreated">symlinksCreated</a> : int,
    <a href="#fld-extract_report.hardlinkscreated">hardlinksCreated</a> : int,
    <a href="#fld-extract_report.entriesskipped">entriesSkipped</a> : int,
    <a href="#fld-extract_report.byteswritten">bytesWritten</a> : IntInf.int
  }
  type <a href="#type-extract_options">extract_options</a> = {
    <a href="#fld-extract_options.readoptions">readOptions</a> : Tar.read_options,
    <a href="#fld-extract_options.overwrite">overwrite</a> : overwrite_policy,
    <a href="#fld-extract_options.symlinks">symlinks</a> : symlink_extract_policy,
    <a href="#fld-extract_options.hardlinks">hardlinks</a> : hardlink_extract_policy,
    <a href="#fld-extract_options.specialfiles">specialFiles</a> : special_file_policy,
    <a href="#fld-extract_options.restoretimestamps">restoreTimestamps</a> : bool,
    <a href="#fld-extract_options.restorepermissions">restorePermissions</a> : bool,
    <a href="#fld-extract_options.stripspecialmodebits">stripSpecialModeBits</a> : bool,
    <a href="#fld-extract_options.filter">filter</a> : (TarFormat.header -&gt; bool) option
  }
  val <a href="#val-defaultextractoptions">defaultExtractOptions</a> : extract_options
  type <a href="#type-pack_options">pack_options</a> = {
    <a href="#fld-pack_options.writeoptions">writeOptions</a> : Tar.write_options,
    <a href="#fld-pack_options.symlinks">symlinks</a> : symlink_pack_policy,
    <a href="#fld-pack_options.includeemptydirs">includeEmptyDirs</a> : bool,
    <a href="#fld-pack_options.detecthardlinks">detectHardlinks</a> : bool,
    <a href="#fld-pack_options.filter">filter</a> : (string -&gt; bool) option
  }
  val <a href="#val-defaultpackoptions">defaultPackOptions</a> : pack_options
  val <a href="#val-extracttodir">extractToDir</a> : extract_options -&gt; {<a href="#fld-extracttodir.archive">archive</a> : Tar.archive, <a href="#fld-extracttodir.destdir">destDir</a> : string} -&gt; extract_report
  val <a href="#val-extractstreamtodir">extractStreamToDir</a> : extract_options -&gt; {<a href="#fld-extractstreamtodir.reader">reader</a> : TarStream.reader, <a href="#fld-extractstreamtodir.destdir">destDir</a> : string} -&gt; extract_report
  val <a href="#val-extractfiletodir">extractFileToDir</a> : extract_options -&gt; {<a href="#fld-extractfiletodir.path">path</a> : string, <a href="#fld-extractfiletodir.destdir">destDir</a> : string} -&gt; extract_report
  val <a href="#val-packdir">packDir</a> : pack_options -&gt; {<a href="#fld-packdir.sourcedir">sourceDir</a> : string, <a href="#fld-packdir.outpath">outPath</a> : string} -&gt; unit
  val <a href="#val-packpaths">packPaths</a> : pack_options -&gt; {<a href="#fld-packpaths.items">items</a> : (string * string) list, <a href="#fld-packpaths.outpath">outPath</a> : string} -&gt; unit
end
</pre>

### <a name="type-overwrite_policy"></a>`overwrite_policy`

```sml
datatype overwrite_policy = datatype ArchiveFs.overwrite_policy
```

Policy when an extraction target path already exists on disk (shared with [`ArchiveFs`](../../archive/str/ArchiveFs.md)).

### <a name="type-symlink_extract_policy"></a>`symlink_extract_policy`

```sml
datatype symlink_extract_policy = datatype ArchiveFs.symlink_extract_policy
```

Policy for symbolic links encountered during extraction (shared with [`ArchiveFs`](../../archive/str/ArchiveFs.md)).

### <a name="type-symlink_pack_policy"></a>`symlink_pack_policy`

```sml
datatype symlink_pack_policy = datatype ArchiveFs.symlink_pack_policy
```

Policy for symbolic links encountered during directory packing (shared with [`ArchiveFs`](../../archive/str/ArchiveFs.md)).

### <a name="type-hardlink_extract_policy"></a>`hardlink_extract_policy`

```sml
datatype hardlink_extract_policy =
    HardlinkReject
  | HardlinkIgnore
  | HardlinkExtractSafe
```

Policy for hard links (`TypeHardlink`) encountered during extraction.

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

Policy for device nodes and FIFOs (`TypeCharDev`, `TypeBlockDev`, `TypeFifo`) during extraction.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-specialreject"></a>`SpecialReject` |  |  |
| <a name="con-specialignore"></a>`SpecialIgnore` |  |  |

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

Summary returned by TAR directory extraction routines.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-extract_report.filesextracted"></a>`filesExtracted` | `int` |  |
| <a name="fld-extract_report.dirscreated"></a>`dirsCreated` | `int` |  |
| <a name="fld-extract_report.symlinkscreated"></a>`symlinksCreated` | `int` |  |
| <a name="fld-extract_report.hardlinkscreated"></a>`hardlinksCreated` | `int` |  |
| <a name="fld-extract_report.entriesskipped"></a>`entriesSkipped` | `int` |  |
| <a name="fld-extract_report.byteswritten"></a>`bytesWritten` | `IntInf.int` |  |

### <a name="type-extract_options"></a>`extract_options`

```sml
type extract_options = {
  readOptions : Tar.read_options,
  overwrite : overwrite_policy,
  symlinks : symlink_extract_policy,
  hardlinks : hardlink_extract_policy,
  specialFiles : special_file_policy,
  restoreTimestamps : bool,
  restorePermissions : bool,
  stripSpecialModeBits : bool,
  filter : (TarFormat.header -> bool) option
}
```

Options for extracting a tarball to a directory.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-extract_options.readoptions"></a>`readOptions` | `Tar.read_options` |  |
| <a name="fld-extract_options.overwrite"></a>`overwrite` | `overwrite_policy` |  |
| <a name="fld-extract_options.symlinks"></a>`symlinks` | `symlink_extract_policy` |  |
| <a name="fld-extract_options.hardlinks"></a>`hardlinks` | `hardlink_extract_policy` |  |
| <a name="fld-extract_options.specialfiles"></a>`specialFiles` | `special_file_policy` |  |
| <a name="fld-extract_options.restoretimestamps"></a>`restoreTimestamps` | `bool` |  |
| <a name="fld-extract_options.restorepermissions"></a>`restorePermissions` | `bool` |  |
| <a name="fld-extract_options.stripspecialmodebits"></a>`stripSpecialModeBits` | `bool` |  |
| <a name="fld-extract_options.filter"></a>`filter` | `(TarFormat.header -> bool) option` |  |

### <a name="val-defaultextractoptions"></a>`defaultExtractOptions`

```sml
val defaultExtractOptions : extract_options
```

Safe default extraction options: `FailIfExists`, `SymlinkReject`, [`HardlinkReject`](#con-hardlinkreject), [`SpecialReject`](#con-specialreject), special mode bits stripped.

### <a name="type-pack_options"></a>`pack_options`

```sml
type pack_options = {
  writeOptions : Tar.write_options,
  symlinks : symlink_pack_policy,
  includeEmptyDirs : bool,
  detectHardlinks : bool,
  filter : (string -> bool) option
}
```

Options for recursively packing a directory into a tarball.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pack_options.writeoptions"></a>`writeOptions` | `Tar.write_options` |  |
| <a name="fld-pack_options.symlinks"></a>`symlinks` | `symlink_pack_policy` |  |
| <a name="fld-pack_options.includeemptydirs"></a>`includeEmptyDirs` | `bool` |  |
| <a name="fld-pack_options.detecthardlinks"></a>`detectHardlinks` | `bool` |  |
| <a name="fld-pack_options.filter"></a>`filter` | `(string -> bool) option` |  |

### <a name="val-defaultpackoptions"></a>`defaultPackOptions`

```sml
val defaultPackOptions : pack_options
```

Default pack options: [`Tar.defaultWriteOptions`](../sig/TAR.md#val-defaultwriteoptions), `PackFollow`, empty dirs included, hardlink detection enabled.

### <a name="val-extracttodir"></a>`extractToDir`

```sml
val extractToDir : extract_options -> {archive : Tar.archive, destDir : string} -> extract_report
```

`extractToDir opts {archive, destDir}` safely extracts `archive` into `destDir`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-extracttodir.archive"></a>`archive` | `Tar.archive` |  |
| <a name="fld-extracttodir.destdir"></a>`destDir` | `string` |  |

### <a name="val-extractstreamtodir"></a>`extractStreamToDir`

```sml
val extractStreamToDir : extract_options -> {reader : TarStream.reader, destDir : string} -> extract_report
```

`extractStreamToDir opts {reader, destDir}` safely extracts a streaming [`TarStream.reader`](../sig/TAR_STREAM.md#type-reader) directly to `destDir` in O(1) memory.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-extractstreamtodir.reader"></a>`reader` | `TarStream.reader` |  |
| <a name="fld-extractstreamtodir.destdir"></a>`destDir` | `string` |  |

### <a name="val-extractfiletodir"></a>`extractFileToDir`

```sml
val extractFileToDir : extract_options -> {path : string, destDir : string} -> extract_report
```

`extractFileToDir opts {path, destDir}` streams and safely extracts on-disk tarball `path` directly to `destDir`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-extractfiletodir.path"></a>`path` | `string` |  |
| <a name="fld-extractfiletodir.destdir"></a>`destDir` | `string` |  |

### <a name="val-packdir"></a>`packDir`

```sml
val packDir : pack_options -> {sourceDir : string, outPath : string} -> unit
```

`packDir opts {sourceDir, outPath}` deterministically packs `sourceDir` into `outPath` in O(1) memory.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-packdir.sourcedir"></a>`sourceDir` | `string` |  |
| <a name="fld-packdir.outpath"></a>`outPath` | `string` |  |

### <a name="val-packpaths"></a>`packPaths`

```sml
val packPaths : pack_options -> {items : (string * string) list, outPath : string} -> unit
```

`packPaths opts {items, outPath}` packs explicit `(archiveName, diskPath)` pairs into `outPath`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-packpaths.items"></a>`items` | `(string * string) list` |  |
| <a name="fld-packpaths.outpath"></a>`outPath` | `string` |  |

---

<sub>Generated by runedoc from lib/tar/tar\_fs\_sig.sml; do not edit.</sub>
