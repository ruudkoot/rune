# signature ZIP_FS

[ZIP archives](../README.md) &rsaquo; Compression &rsaquo; **ZIP_FS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/zip/zip\_fs\_sig.sml](../../../../lib/zip/zip_fs_sig.sml) |

## Synopsis

```sml
signature ZIP_FS
structure ZipFs :> ZIP_FS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ZipFs`](../str/ZipFs.md) | Safe filesystem extraction and deterministic directory archiving for `lib/zip`. | [lib/zip/zip\_fs.sml](../../../../lib/zip/zip_fs.sml) |

Safe filesystem extraction and deterministic directory archiving for `lib/zip`.

Enforces Zip-Slip path containment, symlink-jail isolation, setuid/setgid
stripping, overwrite policies, and [`Zip.limits`](../sig/ZIP.md#type-limits) quotas throughout.

## Interface

<pre>
signature ZIP_FS =
sig
  datatype <a href="#type-overwrite_policy">overwrite_policy</a> =
      <a href="#con-failifexists">FailIfExists</a>
    | <a href="#con-overwrite">Overwrite</a>
    | <a href="#con-skipexisting">SkipExisting</a>
  datatype <a href="#type-symlink_extract_policy">symlink_extract_policy</a> =
      <a href="#con-symlinkreject">SymlinkReject</a>
    | <a href="#con-symlinkignore">SymlinkIgnore</a>
    | <a href="#con-symlinkextractsafe">SymlinkExtractSafe</a>
  datatype <a href="#type-symlink_pack_policy">symlink_pack_policy</a> =
      <a href="#con-packfollow">PackFollow</a>
    | <a href="#con-packstorelink">PackStoreLink</a>
    | <a href="#con-packskip">PackSkip</a>
  type <a href="#type-extract_options">extract_options</a> = {
    <a href="#fld-extract_options.readoptions">readOptions</a> : Zip.read_options,
    <a href="#fld-extract_options.overwrite">overwrite</a> : overwrite_policy,
    <a href="#fld-extract_options.symlinks">symlinks</a> : symlink_extract_policy,
    <a href="#fld-extract_options.restoretimestamps">restoreTimestamps</a> : bool,
    <a href="#fld-extract_options.restorepermissions">restorePermissions</a> : bool,
    <a href="#fld-extract_options.stripspecialmodebits">stripSpecialModeBits</a> : bool,
    <a href="#fld-extract_options.password">password</a> : string option,
    <a href="#fld-extract_options.filter">filter</a> : (Zip.entry -&gt; bool) option
  }
  val <a href="#val-defaultextractoptions">defaultExtractOptions</a> : extract_options
  type <a href="#type-extract_report">extract_report</a> = {
    <a href="#fld-extract_report.filesextracted">filesExtracted</a> : int,
    <a href="#fld-extract_report.dirscreated">dirsCreated</a> : int,
    <a href="#fld-extract_report.symlinkscreated">symlinksCreated</a> : int,
    <a href="#fld-extract_report.entriesskipped">entriesSkipped</a> : int,
    <a href="#fld-extract_report.byteswritten">bytesWritten</a> : IntInf.int
  }
  type <a href="#type-pack_options">pack_options</a> = {
    <a href="#fld-pack_options.writeoptions">writeOptions</a> : Zip.write_options,
    <a href="#fld-pack_options.symlinks">symlinks</a> : symlink_pack_policy,
    <a href="#fld-pack_options.includeemptydirs">includeEmptyDirs</a> : bool,
    <a href="#fld-pack_options.filter">filter</a> : (string -&gt; bool) option
  }
  val <a href="#val-defaultpackoptions">defaultPackOptions</a> : pack_options
  val <a href="#val-extracttodir">extractToDir</a> : extract_options -&gt; {<a href="#fld-extracttodir.archive">archive</a> : Zip.archive, <a href="#fld-extracttodir.destdir">destDir</a> : string} -&gt; extract_report
  val <a href="#val-extractfiletodir">extractFileToDir</a> : extract_options -&gt; {<a href="#fld-extractfiletodir.zippath">zipPath</a> : string, <a href="#fld-extractfiletodir.destdir">destDir</a> : string} -&gt; extract_report
  val <a href="#val-packdir">packDir</a> : pack_options -&gt; {<a href="#fld-packdir.sourcedir">sourceDir</a> : string, <a href="#fld-packdir.outzippath">outZipPath</a> : string} -&gt; unit
  val <a href="#val-packpaths">packPaths</a> : pack_options -&gt; {<a href="#fld-packpaths.items">items</a> : (string * string) list, <a href="#fld-packpaths.outzippath">outZipPath</a> : string} -&gt; unit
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

### <a name="type-extract_options"></a>`extract_options`

```sml
type extract_options = {
  readOptions : Zip.read_options,
  overwrite : overwrite_policy,
  symlinks : symlink_extract_policy,
  restoreTimestamps : bool,
  restorePermissions : bool,
  stripSpecialModeBits : bool,
  password : string option,
  filter : (Zip.entry -> bool) option
}
```

Options for extracting an archive to a directory.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-extract_options.readoptions"></a>`readOptions` | `Zip.read_options` |  |
| <a name="fld-extract_options.overwrite"></a>`overwrite` | `overwrite_policy` |  |
| <a name="fld-extract_options.symlinks"></a>`symlinks` | `symlink_extract_policy` |  |
| <a name="fld-extract_options.restoretimestamps"></a>`restoreTimestamps` | `bool` |  |
| <a name="fld-extract_options.restorepermissions"></a>`restorePermissions` | `bool` |  |
| <a name="fld-extract_options.stripspecialmodebits"></a>`stripSpecialModeBits` | `bool` |  |
| <a name="fld-extract_options.password"></a>`password` | `string option` |  |
| <a name="fld-extract_options.filter"></a>`filter` | `(Zip.entry -> bool) option` |  |

### <a name="val-defaultextractoptions"></a>`defaultExtractOptions`

```sml
val defaultExtractOptions : extract_options
```

Safe default extraction options: [`FailIfExists`](#con-failifexists), [`SymlinkReject`](#con-symlinkreject), timestamps restored, special mode bits stripped.

### <a name="type-extract_report"></a>`extract_report`

```sml
type extract_report = {
  filesExtracted : int,
  dirsCreated : int,
  symlinksCreated : int,
  entriesSkipped : int,
  bytesWritten : IntInf.int
}
```

Summary returned by [`extractToDir`](#val-extracttodir).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-extract_report.filesextracted"></a>`filesExtracted` | `int` |  |
| <a name="fld-extract_report.dirscreated"></a>`dirsCreated` | `int` |  |
| <a name="fld-extract_report.symlinkscreated"></a>`symlinksCreated` | `int` |  |
| <a name="fld-extract_report.entriesskipped"></a>`entriesSkipped` | `int` |  |
| <a name="fld-extract_report.byteswritten"></a>`bytesWritten` | `IntInf.int` |  |

### <a name="type-pack_options"></a>`pack_options`

```sml
type pack_options = {
  writeOptions : Zip.write_options,
  symlinks : symlink_pack_policy,
  includeEmptyDirs : bool,
  filter : (string -> bool) option
}
```

Options for recursively packing a directory into a ZIP archive.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pack_options.writeoptions"></a>`writeOptions` | `Zip.write_options` |  |
| <a name="fld-pack_options.symlinks"></a>`symlinks` | `symlink_pack_policy` |  |
| <a name="fld-pack_options.includeemptydirs"></a>`includeEmptyDirs` | `bool` |  |
| <a name="fld-pack_options.filter"></a>`filter` | `(string -> bool) option` |  |

### <a name="val-defaultpackoptions"></a>`defaultPackOptions`

```sml
val defaultPackOptions : pack_options
```

Default pack options: [`Zip.defaultWriteOptions`](../sig/ZIP.md#val-defaultwriteoptions), [`PackFollow`](#con-packfollow), empty dirs included.

### <a name="val-extracttodir"></a>`extractToDir`

```sml
val extractToDir : extract_options -> {archive : Zip.archive, destDir : string} -> extract_report
```

`extractToDir opts {archive, destDir}` safely extracts `archive` into `destDir`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-extracttodir.archive"></a>`archive` | `Zip.archive` |  |
| <a name="fld-extracttodir.destdir"></a>`destDir` | `string` |  |

### <a name="val-extractfiletodir"></a>`extractFileToDir`

```sml
val extractFileToDir : extract_options -> {zipPath : string, destDir : string} -> extract_report
```

`extractFileToDir opts {zipPath, destDir}` opens `zipPath`, extracts safely to `destDir`, and closes it.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-extractfiletodir.zippath"></a>`zipPath` | `string` |  |
| <a name="fld-extractfiletodir.destdir"></a>`destDir` | `string` |  |

### <a name="val-packdir"></a>`packDir`

```sml
val packDir : pack_options -> {sourceDir : string, outZipPath : string} -> unit
```

`packDir opts {sourceDir, outZipPath}` deterministically packs `sourceDir` into `outZipPath` in O(1) memory.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-packdir.sourcedir"></a>`sourceDir` | `string` |  |
| <a name="fld-packdir.outzippath"></a>`outZipPath` | `string` |  |

### <a name="val-packpaths"></a>`packPaths`

```sml
val packPaths : pack_options -> {items : (string * string) list, outZipPath : string} -> unit
```

`packPaths opts {items, outZipPath}` packs explicit `(archiveName, diskPath)` pairs into `outZipPath`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-packpaths.items"></a>`items` | `(string * string) list` |  |
| <a name="fld-packpaths.outzippath"></a>`outZipPath` | `string` |  |

---

<sub>Generated by runedoc from lib/zip/zip\_fs\_sig.sml; do not edit.</sub>
