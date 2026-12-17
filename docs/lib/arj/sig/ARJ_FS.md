# signature ARJ_FS

[ARJ archives](../README.md) &rsaquo; Compression &rsaquo; **ARJ_FS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/arj/arj\_fs\_sig.sml](../../../../lib/arj/arj_fs_sig.sml) |

## Synopsis

```sml
signature ARJ_FS
structure ArjFs :> ARJ_FS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ArjFs`](../str/ArjFs.md) | Safe filesystem extraction and deterministic directory packing for `lib/arj` built over `ArchiveFs` (docs/plans/lib/arj.md, M10). | [lib/arj/arj\_fs.sml](../../../../lib/arj/arj_fs.sml) |

Safe filesystem extraction and deterministic directory packing for `lib/arj`
built over [`ArchiveFs`](../../archive/str/ArchiveFs.md).

Enforces Zip-Slip containment, symlink-jail isolation, hardlink-jail
isolation (`'U'` `UXSB_HLNK`), special-device rejection (`UXSB_BLK` /
`UXSB_CHR` / `UXSB_FIFO`), setuid/setgid stripping, overwrite policies,
and [`Arj.limits`](../sig/ARJ.md#type-limits) quotas throughout.

## Interface

<pre>
signature ARJ_FS =
sig
  datatype <a href="#type-overwrite_policy">overwrite_policy</a> = datatype ArchiveFs.overwrite_policy
  datatype <a href="#type-symlink_extract_policy">symlink_extract_policy</a> = datatype ArchiveFs.symlink_extract_policy
  datatype <a href="#type-symlink_pack_policy">symlink_pack_policy</a> = datatype ArchiveFs.symlink_pack_policy
  type <a href="#type-extract_report">extract_report</a> = ArchiveFs.extract_report
  datatype <a href="#type-hardlink_extract_policy">hardlink_extract_policy</a> =
      <a href="#con-hardlinkreject">HardlinkReject</a>
    | <a href="#con-hardlinkignore">HardlinkIgnore</a>
    | <a href="#con-hardlinkextractsafe">HardlinkExtractSafe</a>
  datatype <a href="#type-special_device_policy">special_device_policy</a> =
      <a href="#con-specialreject">SpecialReject</a>
    | <a href="#con-specialignore">SpecialIgnore</a>
  type <a href="#type-extract_options">extract_options</a> = {
    <a href="#fld-extract_options.readoptions">readOptions</a> : Arj.read_options,
    <a href="#fld-extract_options.overwrite">overwrite</a> : overwrite_policy,
    <a href="#fld-extract_options.symlinks">symlinks</a> : symlink_extract_policy,
    <a href="#fld-extract_options.hardlinks">hardlinks</a> : hardlink_extract_policy,
    <a href="#fld-extract_options.specialdevices">specialDevices</a> : special_device_policy,
    <a href="#fld-extract_options.restoretimestamps">restoreTimestamps</a> : bool,
    <a href="#fld-extract_options.restorepermissions">restorePermissions</a> : bool,
    <a href="#fld-extract_options.stripspecialmodebits">stripSpecialModeBits</a> : bool,
    <a href="#fld-extract_options.password">password</a> : string option,
    <a href="#fld-extract_options.chapter">chapter</a> : int option,
    <a href="#fld-extract_options.filter">filter</a> : (Arj.entry -&gt; bool) option
  }
  val <a href="#val-defaultextractoptions">defaultExtractOptions</a> : extract_options
  type <a href="#type-pack_options">pack_options</a> = {
    <a href="#fld-pack_options.writeoptions">writeOptions</a> : Arj.write_options,
    <a href="#fld-pack_options.symlinks">symlinks</a> : symlink_pack_policy,
    <a href="#fld-pack_options.includeemptydirs">includeEmptyDirs</a> : bool,
    <a href="#fld-pack_options.filter">filter</a> : (string -&gt; bool) option
  }
  val <a href="#val-defaultpackoptions">defaultPackOptions</a> : pack_options
  val <a href="#val-extracttodir">extractToDir</a> : extract_options -&gt; {<a href="#fld-extracttodir.archive">archive</a> : Arj.archive, <a href="#fld-extracttodir.destdir">destDir</a> : string} -&gt; extract_report
  val <a href="#val-extractfiletodir">extractFileToDir</a> : extract_options -&gt; {<a href="#fld-extractfiletodir.arjpath">arjPath</a> : string, <a href="#fld-extractfiletodir.destdir">destDir</a> : string} -&gt; extract_report
  val <a href="#val-extractvolumestodir">extractVolumesToDir</a> : extract_options -&gt; {<a href="#fld-extractvolumestodir.firstvolumepath">firstVolumePath</a> : string, <a href="#fld-extractvolumestodir.destdir">destDir</a> : string} -&gt; extract_report
  val <a href="#val-packdir">packDir</a> : pack_options -&gt; {<a href="#fld-packdir.sourcedir">sourceDir</a> : string, <a href="#fld-packdir.outarjpath">outArjPath</a> : string} -&gt; unit
  val <a href="#val-packpaths">packPaths</a> : pack_options -&gt; {<a href="#fld-packpaths.items">items</a> : (string * string) list, <a href="#fld-packpaths.outarjpath">outArjPath</a> : string} -&gt; unit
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

### <a name="type-extract_report"></a>`extract_report`

```sml
type extract_report = ArchiveFs.extract_report
```

Summary returned by directory extraction routines (shared with [`ArchiveFs`](../../archive/str/ArchiveFs.md)).

### <a name="type-hardlink_extract_policy"></a>`hardlink_extract_policy`

```sml
datatype hardlink_extract_policy =
    HardlinkReject
  | HardlinkIgnore
  | HardlinkExtractSafe
```

Policy for ARJ `'U'` UNIX hardlinks (`UXSB_HLNK`) encountered during extraction.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-hardlinkreject"></a>`HardlinkReject` |  |  |
| <a name="con-hardlinkignore"></a>`HardlinkIgnore` |  |  |
| <a name="con-hardlinkextractsafe"></a>`HardlinkExtractSafe` |  |  |

### <a name="type-special_device_policy"></a>`special_device_policy`

```sml
datatype special_device_policy =
    SpecialReject
  | SpecialIgnore
```

Policy for ARJ `'U'` UNIX FIFOs and block/char device nodes encountered during extraction.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-specialreject"></a>`SpecialReject` |  |  |
| <a name="con-specialignore"></a>`SpecialIgnore` |  |  |

### <a name="type-extract_options"></a>`extract_options`

```sml
type extract_options = {
  readOptions : Arj.read_options,
  overwrite : overwrite_policy,
  symlinks : symlink_extract_policy,
  hardlinks : hardlink_extract_policy,
  specialDevices : special_device_policy,
  restoreTimestamps : bool,
  restorePermissions : bool,
  stripSpecialModeBits : bool,
  password : string option,
  chapter : int option,
  filter : (Arj.entry -> bool) option
}
```

Options for extracting an ARJ archive to a directory.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-extract_options.readoptions"></a>`readOptions` | `Arj.read_options` |  |
| <a name="fld-extract_options.overwrite"></a>`overwrite` | `overwrite_policy` |  |
| <a name="fld-extract_options.symlinks"></a>`symlinks` | `symlink_extract_policy` |  |
| <a name="fld-extract_options.hardlinks"></a>`hardlinks` | `hardlink_extract_policy` |  |
| <a name="fld-extract_options.specialdevices"></a>`specialDevices` | `special_device_policy` |  |
| <a name="fld-extract_options.restoretimestamps"></a>`restoreTimestamps` | `bool` |  |
| <a name="fld-extract_options.restorepermissions"></a>`restorePermissions` | `bool` |  |
| <a name="fld-extract_options.stripspecialmodebits"></a>`stripSpecialModeBits` | `bool` |  |
| <a name="fld-extract_options.password"></a>`password` | `string option` |  |
| <a name="fld-extract_options.chapter"></a>`chapter` | `int option` |  |
| <a name="fld-extract_options.filter"></a>`filter` | `(Arj.entry -> bool) option` |  |

### <a name="val-defaultextractoptions"></a>`defaultExtractOptions`

```sml
val defaultExtractOptions : extract_options
```

Safe default extraction options: `FailIfExists`, `SymlinkReject`, [`HardlinkReject`](#con-hardlinkreject), [`SpecialReject`](#con-specialreject), timestamps restored, special mode bits stripped.

### <a name="type-pack_options"></a>`pack_options`

```sml
type pack_options = {
  writeOptions : Arj.write_options,
  symlinks : symlink_pack_policy,
  includeEmptyDirs : bool,
  filter : (string -> bool) option
}
```

Options for recursively packing a directory into an ARJ archive.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pack_options.writeoptions"></a>`writeOptions` | `Arj.write_options` |  |
| <a name="fld-pack_options.symlinks"></a>`symlinks` | `symlink_pack_policy` |  |
| <a name="fld-pack_options.includeemptydirs"></a>`includeEmptyDirs` | `bool` |  |
| <a name="fld-pack_options.filter"></a>`filter` | `(string -> bool) option` |  |

### <a name="val-defaultpackoptions"></a>`defaultPackOptions`

```sml
val defaultPackOptions : pack_options
```

Default pack options: [`Arj.defaultWriteOptions`](../sig/ARJ.md#val-defaultwriteoptions), `PackFollow`, empty dirs included.

### <a name="val-extracttodir"></a>`extractToDir`

```sml
val extractToDir : extract_options -> {archive : Arj.archive, destDir : string} -> extract_report
```

`extractToDir opts {archive, destDir}` safely extracts `archive` into `destDir`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-extracttodir.archive"></a>`archive` | `Arj.archive` |  |
| <a name="fld-extracttodir.destdir"></a>`destDir` | `string` |  |

### <a name="val-extractfiletodir"></a>`extractFileToDir`

```sml
val extractFileToDir : extract_options -> {arjPath : string, destDir : string} -> extract_report
```

`extractFileToDir opts {arjPath, destDir}` opens `arjPath`, extracts safely to `destDir`, and closes it.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-extractfiletodir.arjpath"></a>`arjPath` | `string` |  |
| <a name="fld-extractfiletodir.destdir"></a>`destDir` | `string` |  |

### <a name="val-extractvolumestodir"></a>`extractVolumesToDir`

```sml
val extractVolumesToDir : extract_options -> {firstVolumePath : string, destDir : string} -> extract_report
```

`extractVolumesToDir opts {firstVolumePath, destDir}` extracts a multi-volume ARJ archive into `destDir`.

Discovers and opens consecutive sibling volumes starting from `firstVolumePath` and closes them on completion.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-extractvolumestodir.firstvolumepath"></a>`firstVolumePath` | `string` |  |
| <a name="fld-extractvolumestodir.destdir"></a>`destDir` | `string` |  |

### <a name="val-packdir"></a>`packDir`

```sml
val packDir : pack_options -> {sourceDir : string, outArjPath : string} -> unit
```

`packDir opts {sourceDir, outArjPath}` deterministically packs `sourceDir` into `outArjPath` in O(1) memory.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-packdir.sourcedir"></a>`sourceDir` | `string` |  |
| <a name="fld-packdir.outarjpath"></a>`outArjPath` | `string` |  |

### <a name="val-packpaths"></a>`packPaths`

```sml
val packPaths : pack_options -> {items : (string * string) list, outArjPath : string} -> unit
```

`packPaths opts {items, outArjPath}` packs explicit `(archiveName, diskPath)` pairs into `outArjPath`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-packpaths.items"></a>`items` | `(string * string) list` |  |
| <a name="fld-packpaths.outarjpath"></a>`outArjPath` | `string` |  |

---

<sub>Generated by runedoc from lib/arj/arj\_fs\_sig.sml; do not edit.</sub>
