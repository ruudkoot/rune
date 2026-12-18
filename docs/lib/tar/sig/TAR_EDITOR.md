# signature TAR_EDITOR

[TAR Archives](../README.md) &rsaquo; Compression and archives &rsaquo; **TAR_EDITOR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 31 of 31 entries documented |
| Tests | not listed |
| Source | [lib/tar/tar\_editor\_sig.sml](../../../../lib/tar/tar_editor_sig.sml) |

## Synopsis

```sml
signature TAR_EDITOR
structure TarEditor :> TAR_EDITOR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`TarEditor`](../str/TarEditor.md) | Surgical lossless TAR archive updater with raw entry streaming, atomic commit, and O(delta) in-place append on uncompressed `.tar` files. | [lib/tar/tar\_editor.sml](../../../../lib/tar/tar_editor.sml) |

Surgical lossless TAR archive updater.

Applies transactional additions, replacements, updates, freshening,
deletions, renames, path stripping, metadata &amp; PAX record patches, dialect
conversion, and outer recompression while streaming untouched entries raw,
committing crash-atomically, and supporting O(delta) append onto
uncompressed `.tar` files.

## Interface

<pre>
signature TAR_EDITOR =
sig
  type <a href="#type-editor">editor</a>
  datatype <a href="#type-edit_action">edit_action</a> =
      <a href="#con-keepraw">KeepRaw</a> of string
    | <a href="#con-renameraw">RenameRaw</a> of {<a href="#fld-renameraw.from">from</a> : string, <a href="#fld-renameraw.to">to</a> : string}
    | <a href="#con-updatemetaraw">UpdateMetaRaw</a> of string
    | <a href="#con-replace">Replace</a> of string
    | <a href="#con-add">Add</a> of string
    | <a href="#con-remove">Remove</a> of string
  type <a href="#type-edit_plan">edit_plan</a> = {
    <a href="#fld-edit_plan.actions">actions</a> : edit_action list,
    <a href="#fld-edit_plan.rawcopied">rawCopied</a> : int,
    <a href="#fld-edit_plan.written">written</a> : int,
    <a href="#fld-edit_plan.removed">removed</a> : int
  }
  type <a href="#type-metadata_patch">metadata_patch</a> = {
    <a href="#fld-metadata_patch.mode">mode</a> : Word32.word option,
    <a href="#fld-metadata_patch.uid">uid</a> : IntInf.int option,
    <a href="#fld-metadata_patch.gid">gid</a> : IntInf.int option,
    <a href="#fld-metadata_patch.uname">uname</a> : string option,
    <a href="#fld-metadata_patch.gname">gname</a> : string option,
    <a href="#fld-metadata_patch.mtime">mtime</a> : DateTime.instant option,
    <a href="#fld-metadata_patch.atime">atime</a> : DateTime.instant option,
    <a href="#fld-metadata_patch.ctime">ctime</a> : DateTime.instant option,
    <a href="#fld-metadata_patch.xattrs">xattrs</a> : (string * Word8Vector.vector) list option,
    <a href="#fld-metadata_patch.paxrecords">paxRecords</a> : (string * string) list option
  }
  val <a href="#val-emptymetadatapatch">emptyMetadataPatch</a> : metadata_patch
  val <a href="#val-openbytes">openBytes</a> : Word8Vector.vector -&gt; editor
  val <a href="#val-openbyteswith">openBytesWith</a> : Tar.read_options -&gt; Word8Vector.vector -&gt; editor
  val <a href="#val-openfile">openFile</a> : string -&gt; editor
  val <a href="#val-openfilewith">openFileWith</a> : Tar.read_options -&gt; string -&gt; editor
  val <a href="#val-openarchive">openArchive</a> : Tar.archive -&gt; editor
  val <a href="#val-close">close</a> : editor -&gt; unit
  val <a href="#val-addbytes">addBytes</a> : editor -&gt; Tar.entry_header * Word8Vector.vector -&gt; unit
  val <a href="#val-addfile">addFile</a> : editor -&gt; Tar.entry_header * string -&gt; unit
  val <a href="#val-adddirectory">addDirectory</a> : editor -&gt; string -&gt; unit
  val <a href="#val-addsymlink">addSymlink</a> : editor -&gt; {<a href="#fld-addsymlink.name">name</a> : string, <a href="#fld-addsymlink.target">target</a> : string, <a href="#fld-addsymlink.mtime">mtime</a> : DateTime.instant option} -&gt; unit
  val <a href="#val-addhardlink">addHardlink</a> : editor -&gt; {<a href="#fld-addhardlink.name">name</a> : string, <a href="#fld-addhardlink.target">target</a> : string} -&gt; unit
  val <a href="#val-replacebytes">replaceBytes</a> : editor -&gt; string * Word8Vector.vector -&gt; unit
  val <a href="#val-replacefile">replaceFile</a> : editor -&gt; string * string -&gt; unit
  val <a href="#val-updatebytes">updateBytes</a> : editor -&gt; Tar.entry_header * Word8Vector.vector -&gt; bool
  val <a href="#val-freshenbytes">freshenBytes</a> : editor -&gt; Tar.entry_header * Word8Vector.vector -&gt; bool
  val <a href="#val-remove">remove</a> : editor -&gt; string -&gt; bool
  val <a href="#val-removebyindex">removeByIndex</a> : editor -&gt; int -&gt; unit
  val <a href="#val-removematching">removeMatching</a> : editor -&gt; (Tar.entry -&gt; bool) -&gt; int
  val <a href="#val-rename">rename</a> : editor -&gt; {<a href="#fld-rename.from">from</a> : string, <a href="#fld-rename.to">to</a> : string} -&gt; unit
  val <a href="#val-strippaths">stripPaths</a> : editor -&gt; int
  val <a href="#val-setmetadata">setMetadata</a> : editor -&gt; string * metadata_patch -&gt; unit
  val <a href="#val-plan">plan</a> : editor -&gt; edit_plan
  val <a href="#val-committobytes">commitToBytes</a> : Tar.write_options -&gt; editor -&gt; Word8Vector.vector
  val <a href="#val-committofile">commitToFile</a> : Tar.write_options -&gt; editor -&gt; string -&gt; unit
  val <a href="#val-commitatomic">commitAtomic</a> : Tar.write_options -&gt; editor -&gt; string -&gt; unit
  val <a href="#val-appendtofile">appendToFile</a> : Tar.write_options -&gt; string -&gt; Tar.entry_spec list -&gt; unit
end
</pre>

### <a name="type-editor"></a>`editor`

```sml
type editor
```

Mutable transactional edit session over an existing TAR archive.

### <a name="type-edit_action"></a>`edit_action`

```sml
datatype edit_action =
    KeepRaw of string
  | RenameRaw of {from : string, to : string}
  | UpdateMetaRaw of string
  | Replace of string
  | Add of string
  | Remove of string
```

Planned action for one entry in [`plan`](#val-plan).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-keepraw"></a>`KeepRaw` | `string` |  |
| <a name="con-renameraw"></a>`RenameRaw` | `{from : string, to : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-renameraw.from"></a>`from` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-renameraw.to"></a>`to` | `string` |  |
| <a name="con-updatemetaraw"></a>`UpdateMetaRaw` | `string` |  |
| <a name="con-replace"></a>`Replace` | `string` |  |
| <a name="con-add"></a>`Add` | `string` |  |
| <a name="con-remove"></a>`Remove` | `string` |  |

### <a name="type-edit_plan"></a>`edit_plan`

```sml
type edit_plan = {
  actions : edit_action list,
  rawCopied : int,
  written : int,
  removed : int
}
```

Summary of queued edits before committing.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-edit_plan.actions"></a>`actions` | `edit_action list` |  |
| <a name="fld-edit_plan.rawcopied"></a>`rawCopied` | `int` |  |
| <a name="fld-edit_plan.written"></a>`written` | `int` |  |
| <a name="fld-edit_plan.removed"></a>`removed` | `int` |  |

### <a name="type-metadata_patch"></a>`metadata_patch`

```sml
type metadata_patch = {
  mode : Word32.word option,
  uid : IntInf.int option,
  gid : IntInf.int option,
  uname : string option,
  gname : string option,
  mtime : DateTime.instant option,
  atime : DateTime.instant option,
  ctime : DateTime.instant option,
  xattrs : (string * Word8Vector.vector) list option,
  paxRecords : (string * string) list option
}
```

Metadata patch for [`setMetadata`](#val-setmetadata).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-metadata_patch.mode"></a>`mode` | `Word32.word option` |  |
| <a name="fld-metadata_patch.uid"></a>`uid` | `IntInf.int option` |  |
| <a name="fld-metadata_patch.gid"></a>`gid` | `IntInf.int option` |  |
| <a name="fld-metadata_patch.uname"></a>`uname` | `string option` |  |
| <a name="fld-metadata_patch.gname"></a>`gname` | `string option` |  |
| <a name="fld-metadata_patch.mtime"></a>`mtime` | `DateTime.instant option` |  |
| <a name="fld-metadata_patch.atime"></a>`atime` | `DateTime.instant option` |  |
| <a name="fld-metadata_patch.ctime"></a>`ctime` | `DateTime.instant option` |  |
| <a name="fld-metadata_patch.xattrs"></a>`xattrs` | `(string * Word8Vector.vector) list option` |  |
| <a name="fld-metadata_patch.paxrecords"></a>`paxRecords` | `(string * string) list option` |  |

### <a name="val-emptymetadatapatch"></a>`emptyMetadataPatch`

```sml
val emptyMetadataPatch : metadata_patch
```

No-op metadata patch with all fields set to `NONE`.

### <a name="val-openbytes"></a>`openBytes`

```sml
val openBytes : Word8Vector.vector -> editor
```

`openBytes data` opens an in-memory tarball for surgical editing under [`Tar.defaultReadOptions`](../sig/TAR.md#val-defaultreadoptions).

### <a name="val-openbyteswith"></a>`openBytesWith`

```sml
val openBytesWith : Tar.read_options -> Word8Vector.vector -> editor
```

`openBytesWith opts data` opens an in-memory tarball for editing under `opts`.

### <a name="val-openfile"></a>`openFile`

```sml
val openFile : string -> editor
```

`openFile path` opens an on-disk tarball for surgical editing under [`Tar.defaultReadOptions`](../sig/TAR.md#val-defaultreadoptions).

### <a name="val-openfilewith"></a>`openFileWith`

```sml
val openFileWith : Tar.read_options -> string -> editor
```

`openFileWith opts path` opens an on-disk tarball for editing under `opts`.

### <a name="val-openarchive"></a>`openArchive`

```sml
val openArchive : Tar.archive -> editor
```

`openArchive arch` creates an edit session borrowing an already-open [`Tar.archive`](../sig/TAR.md#type-archive) (does not close `arch`).

### <a name="val-close"></a>`close`

```sml
val close : editor -> unit
```

`close ed` closes the underlying archive if owned by `ed` (idempotent).

### <a name="val-addbytes"></a>`addBytes`

```sml
val addBytes : editor -> Tar.entry_header * Word8Vector.vector -> unit
```

`addBytes ed (hdr, data)` queues adding a new entry with bytes `data`.

### <a name="val-addfile"></a>`addFile`

```sml
val addFile : editor -> Tar.entry_header * string -> unit
```

`addFile ed (hdr, diskPath)` queues adding a new entry streamed from `diskPath`.

### <a name="val-adddirectory"></a>`addDirectory`

```sml
val addDirectory : editor -> string -> unit
```

`addDirectory ed name` queues adding a directory entry.

### <a name="val-addsymlink"></a>`addSymlink`

```sml
val addSymlink : editor -> {name : string, target : string, mtime : DateTime.instant option} -> unit
```

`addSymlink ed {name, target, mtime}` queues adding a symbolic link entry.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addsymlink.name"></a>`name` | `string` |  |
| <a name="fld-addsymlink.target"></a>`target` | `string` |  |
| <a name="fld-addsymlink.mtime"></a>`mtime` | `DateTime.instant option` |  |

### <a name="val-addhardlink"></a>`addHardlink`

```sml
val addHardlink : editor -> {name : string, target : string} -> unit
```

`addHardlink ed {name, target}` queues adding a hard link entry.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addhardlink.name"></a>`name` | `string` |  |
| <a name="fld-addhardlink.target"></a>`target` | `string` |  |

### <a name="val-replacebytes"></a>`replaceBytes`

```sml
val replaceBytes : editor -> string * Word8Vector.vector -> unit
```

`replaceBytes ed (name, data)` queues replacing an existing entry's payload while preserving metadata.

### <a name="val-replacefile"></a>`replaceFile`

```sml
val replaceFile : editor -> string * string -> unit
```

`replaceFile ed (name, diskPath)` queues replacing an existing entry streamed from `diskPath`.

### <a name="val-updatebytes"></a>`updateBytes`

```sml
val updateBytes : editor -> Tar.entry_header * Word8Vector.vector -> bool
```

`updateBytes ed (hdr, data)` adds `hdr` if absent or replaces it if newer or different in size (mirroring `tar -u`).

### <a name="val-freshenbytes"></a>`freshenBytes`

```sml
val freshenBytes : editor -> Tar.entry_header * Word8Vector.vector -> bool
```

`freshenBytes ed (hdr, data)` replaces an existing entry only if newer or different in size, never adding new entries.

### <a name="val-remove"></a>`remove`

```sml
val remove : editor -> string -> bool
```

`remove ed name` queues removing all entries named `name`, returning `true` if any matched.

### <a name="val-removebyindex"></a>`removeByIndex`

```sml
val removeByIndex : editor -> int -> unit
```

`removeByIndex ed idx` queues removing original entry `idx` (0-based).

### <a name="val-removematching"></a>`removeMatching`

```sml
val removeMatching : editor -> (Tar.entry -> bool) -> int
```

`removeMatching ed pred` queues removing every original entry matching `pred`, returning count removed.

### <a name="val-rename"></a>`rename`

```sml
val rename : editor -> {from : string, to : string} -> unit
```

`rename ed {from, to}` queues renaming `from` to `to` (streaming payload raw).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rename.from"></a>`from` | `string` |  |
| <a name="fld-rename.to"></a>`to` | `string` |  |

### <a name="val-strippaths"></a>`stripPaths`

```sml
val stripPaths : editor -> int
```

`stripPaths ed` strips directory prefixes from all entries.

### <a name="val-setmetadata"></a>`setMetadata`

```sml
val setMetadata : editor -> string * metadata_patch -> unit
```

`setMetadata ed (name, patch)` queues updating timestamps, permissions, ownership, xattrs, or PAX records on `name`.

### <a name="val-plan"></a>`plan`

```sml
val plan : editor -> edit_plan
```

`plan ed` returns a non-mutating summary of all queued edits.

### <a name="val-committobytes"></a>`commitToBytes`

```sml
val commitToBytes : Tar.write_options -> editor -> Word8Vector.vector
```

`commitToBytes opts ed` writes the updated tarball into a new byte vector.

**Example** `let val a0 = Tar.createBytes Tar.defaultWriteOptions [{header = Tar.makeEntryHeader "a.txt", data = Byte.stringToBytes "one"}] val ed = openBytes a0 val () = addBytes ed (Tar.makeEntryHeader "b.txt", Byte.stringToBytes "two") val a1 = commitToBytes Tar.defaultWriteOptions ed in Tar.entryCount (Tar.openBytes a1) end = 2`

### <a name="val-committofile"></a>`commitToFile`

```sml
val commitToFile : Tar.write_options -> editor -> string -> unit
```

`commitToFile opts ed outPath` writes the updated tarball to `outPath` (leaving source intact).

### <a name="val-commitatomic"></a>`commitAtomic`

```sml
val commitAtomic : Tar.write_options -> editor -> string -> unit
```

`commitAtomic opts ed targetPath` commits via [`FileIo.withAtomicFile`](../../io/sig/FILE_IO.md#val-withatomicfile) (sibling temp + atomic [`OS.FileSys.rename`](../../basis/sig/OS_FILE_SYS.md#val-rename)).

### <a name="val-appendtofile"></a>`appendToFile`

```sml
val appendToFile : Tar.write_options -> string -> Tar.entry_spec list -> unit
```

`appendToFile opts path additions` appends `additions` in O(delta) over the trailing zero EOA blocks of an uncompressed `.tar`.

Falls back cleanly to [`commitAtomic`](#val-commitatomic) for compressed tarballs or archives with global PAX headers.

---

<sub>Generated by runedoc from lib/tar/tar\_editor\_sig.sml; do not edit.</sub>
