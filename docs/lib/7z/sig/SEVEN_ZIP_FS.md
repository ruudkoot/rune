# signature SEVEN_ZIP_FS

[7z archives](../README.md) &rsaquo; Compression and archives &rsaquo; **SEVEN_ZIP_FS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 13 of 13 entries documented |
| Tests | not listed |
| Source | [lib/7z/seven\_zip\_fs\_sig.sml](../../../../lib/7z/seven_zip_fs_sig.sml) |

## Synopsis

```sml
signature SEVEN_ZIP_FS
structure SevenZipFs :> SEVEN_ZIP_FS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SevenZipFs`](../str/SevenZipFs.md) | Single-pass solid-block-aware safe filesystem extraction and deterministic directory packing for `lib/7z` built over `ArchiveFs` (docs/plans/lib/7zip.md, M10). | [lib/7z/seven\_zip\_fs.sml](../../../../lib/7z/seven_zip_fs.sml) |

Single-pass solid-block-aware safe filesystem extraction and deterministic
directory packing for `lib/7z` built over [`ArchiveFs`](../../archive/str/ArchiveFs.md).

Enforces Zip-Slip containment, POSIX `S_IFLNK` symlink-jail isolation,
`AntiItemPolicy` ([`AntiIgnore`](#con-antiignore) by default), setuid/setgid stripping,
overwrite policies, and [`SevenZip.limits`](../sig/SEVEN_ZIP.md#type-limits) quotas.

## Interface

<pre>
signature SEVEN_ZIP_FS =
sig
  datatype <a href="#type-overwrite_policy">overwrite_policy</a> = datatype ArchiveFs.overwrite_policy
  datatype <a href="#type-symlink_extract_policy">symlink_extract_policy</a> = datatype ArchiveFs.symlink_extract_policy
  datatype <a href="#type-symlink_pack_policy">symlink_pack_policy</a> = datatype ArchiveFs.symlink_pack_policy
  datatype <a href="#type-anti_item_policy">anti_item_policy</a> =
      <a href="#con-antiignore">AntiIgnore</a>
    | <a href="#con-antireject">AntiReject</a>
    | <a href="#con-antideletesafe">AntiDeleteSafe</a>
  type <a href="#type-extract_report">extract_report</a> = ArchiveFs.extract_report
  type <a href="#type-extract_options">extract_options</a> = {
    <a href="#fld-extract_options.readoptions">readOptions</a> : SevenZip.read_options,
    <a href="#fld-extract_options.overwrite">overwrite</a> : overwrite_policy,
    <a href="#fld-extract_options.symlinks">symlinks</a> : symlink_extract_policy,
    <a href="#fld-extract_options.antiitems">antiItems</a> : anti_item_policy,
    <a href="#fld-extract_options.restoretimestamps">restoreTimestamps</a> : bool,
    <a href="#fld-extract_options.restorepermissions">restorePermissions</a> : bool,
    <a href="#fld-extract_options.stripspecialmodebits">stripSpecialModeBits</a> : bool,
    <a href="#fld-extract_options.filter">filter</a> : (SevenZip.entry -&gt; bool) option
  }
  val <a href="#val-defaultextractoptions">defaultExtractOptions</a> : extract_options
  type <a href="#type-pack_options">pack_options</a> = {
    <a href="#fld-pack_options.writeoptions">writeOptions</a> : SevenZip.write_options,
    <a href="#fld-pack_options.symlinks">symlinks</a> : symlink_pack_policy,
    <a href="#fld-pack_options.includeemptydirs">includeEmptyDirs</a> : bool,
    <a href="#fld-pack_options.filter">filter</a> : (string -&gt; bool) option
  }
  val <a href="#val-defaultpackoptions">defaultPackOptions</a> : pack_options
  val <a href="#val-extracttodir">extractToDir</a> : extract_options -&gt; {<a href="#fld-extracttodir.archive">archive</a> : SevenZip.archive, <a href="#fld-extracttodir.destdir">destDir</a> : string} -&gt; extract_report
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

### <a name="type-anti_item_policy"></a>`anti_item_policy`

```sml
datatype anti_item_policy =
    AntiIgnore
  | AntiReject
  | AntiDeleteSafe
```

Policy for 7z incremental `kAnti` deletion marker entries during extraction.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-antiignore"></a>`AntiIgnore` |  |  |
| <a name="con-antireject"></a>`AntiReject` |  |  |
| <a name="con-antideletesafe"></a>`AntiDeleteSafe` |  |  |

### <a name="type-extract_report"></a>`extract_report`

```sml
type extract_report = ArchiveFs.extract_report
```

Summary returned by directory extraction routines (shared with [`ArchiveFs`](../../archive/str/ArchiveFs.md)).

### <a name="type-extract_options"></a>`extract_options`

```sml
type extract_options = {
  readOptions : SevenZip.read_options,
  overwrite : overwrite_policy,
  symlinks : symlink_extract_policy,
  antiItems : anti_item_policy,
  restoreTimestamps : bool,
  restorePermissions : bool,
  stripSpecialModeBits : bool,
  filter : (SevenZip.entry -> bool) option
}
```

Options for extracting a 7z archive to a directory.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-extract_options.readoptions"></a>`readOptions` | `SevenZip.read_options` |  |
| <a name="fld-extract_options.overwrite"></a>`overwrite` | `overwrite_policy` |  |
| <a name="fld-extract_options.symlinks"></a>`symlinks` | `symlink_extract_policy` |  |
| <a name="fld-extract_options.antiitems"></a>`antiItems` | `anti_item_policy` |  |
| <a name="fld-extract_options.restoretimestamps"></a>`restoreTimestamps` | `bool` |  |
| <a name="fld-extract_options.restorepermissions"></a>`restorePermissions` | `bool` |  |
| <a name="fld-extract_options.stripspecialmodebits"></a>`stripSpecialModeBits` | `bool` |  |
| <a name="fld-extract_options.filter"></a>`filter` | `(SevenZip.entry -> bool) option` |  |

### <a name="val-defaultextractoptions"></a>`defaultExtractOptions`

```sml
val defaultExtractOptions : extract_options
```

Safe default extraction options: `FailIfExists`, `SymlinkReject`, [`AntiIgnore`](#con-antiignore), timestamps restored, special mode bits stripped.

### <a name="type-pack_options"></a>`pack_options`

```sml
type pack_options = {
  writeOptions : SevenZip.write_options,
  symlinks : symlink_pack_policy,
  includeEmptyDirs : bool,
  filter : (string -> bool) option
}
```

Options for recursively packing a directory into a 7z archive.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pack_options.writeoptions"></a>`writeOptions` | `SevenZip.write_options` |  |
| <a name="fld-pack_options.symlinks"></a>`symlinks` | `symlink_pack_policy` |  |
| <a name="fld-pack_options.includeemptydirs"></a>`includeEmptyDirs` | `bool` |  |
| <a name="fld-pack_options.filter"></a>`filter` | `(string -> bool) option` |  |

### <a name="val-defaultpackoptions"></a>`defaultPackOptions`

```sml
val defaultPackOptions : pack_options
```

Default pack options: [`SevenZip.defaultWriteOptions`](../sig/SEVEN_ZIP.md#val-defaultwriteoptions), `PackFollow`, empty dirs included.

### <a name="val-extracttodir"></a>`extractToDir`

```sml
val extractToDir : extract_options -> {archive : SevenZip.archive, destDir : string} -> extract_report
```

`extractToDir opts {archive, destDir}` safely extracts `archive` into `destDir` in a single pass per solid folder.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-extracttodir.archive"></a>`archive` | `SevenZip.archive` |  |
| <a name="fld-extracttodir.destdir"></a>`destDir` | `string` |  |

### <a name="val-extractfiletodir"></a>`extractFileToDir`

```sml
val extractFileToDir : extract_options -> {path : string, destDir : string} -> extract_report
```

`extractFileToDir opts {path, destDir}` opens `path` (or split .7z.001 volumes), extracts safely to `destDir`, and closes cleanly.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-extractfiletodir.path"></a>`path` | `string` |  |
| <a name="fld-extractfiletodir.destdir"></a>`destDir` | `string` |  |

### <a name="val-packdir"></a>`packDir`

```sml
val packDir : pack_options -> {sourceDir : string, outPath : string} -> unit
```

`packDir opts {sourceDir, outPath}` deterministically packs `sourceDir` into `outPath`.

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

<sub>Generated by runedoc from lib/7z/seven\_zip\_fs\_sig.sml; do not edit.</sub>
