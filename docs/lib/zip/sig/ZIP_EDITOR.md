# signature ZIP_EDITOR

[ZIP archives](../README.md) &rsaquo; Compression and archives &rsaquo; **ZIP_EDITOR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 33 of 33 entries documented |
| Tests | not listed |
| Source | [lib/zip/zip\_editor\_sig.sml](../../../../lib/zip/zip_editor_sig.sml) |

## Synopsis

```sml
signature ZIP_EDITOR
structure ZipEditor :> ZIP_EDITOR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ZipEditor`](../str/ZipEditor.md) | Surgical lossless ZIP archive updater. | [lib/zip/zip\_editor.sml](../../../../lib/zip/zip_editor.sml) |

Surgical lossless ZIP archive updater.

Applies transactional additions, replacements, deletions, renames, metadata
updates, comment edits, and prefix edits to an existing archive while
copying all untouched, renamed, and metadata-only entries raw with zero
decompression or recompression.

## Interface

<pre>
signature ZIP_EDITOR =
sig
  type <a href="#type-editor">editor</a>
  datatype <a href="#type-edit_action">edit_action</a> =
      <a href="#con-keepraw">KeepRaw</a> of string
    | <a href="#con-renameraw">RenameRaw</a> of {<a href="#fld-renameraw.from">from</a> : string, <a href="#fld-renameraw.to">to</a> : string}
    | <a href="#con-updatemetaraw">UpdateMetaRaw</a> of string
    | <a href="#con-recompress">Recompress</a> of string
    | <a href="#con-replace">Replace</a> of string
    | <a href="#con-add">Add</a> of string
    | <a href="#con-remove">Remove</a> of string
  type <a href="#type-edit_plan">edit_plan</a> = {
    <a href="#fld-edit_plan.actions">actions</a> : edit_action list,
    <a href="#fld-edit_plan.rawcopied">rawCopied</a> : int,
    <a href="#fld-edit_plan.written">written</a> : int,
    <a href="#fld-edit_plan.removed">removed</a> : int,
    <a href="#fld-edit_plan.commentchanged">commentChanged</a> : bool,
    <a href="#fld-edit_plan.prefixchanged">prefixChanged</a> : bool
  }
  type <a href="#type-metadata_patch">metadata_patch</a> = {
    <a href="#fld-metadata_patch.mtime">mtime</a> : DateTime.instant option,
    <a href="#fld-metadata_patch.unixmode">unixMode</a> : Word32.word option,
    <a href="#fld-metadata_patch.comment">comment</a> : string option,
    <a href="#fld-metadata_patch.extra">extra</a> : ZipFormat.extra_field list option,
    <a href="#fld-metadata_patch.method">method</a> : ZipFormat.method option,
    <a href="#fld-metadata_patch.deflatelevel">deflateLevel</a> : Deflate.level option,
    <a href="#fld-metadata_patch.encryption">encryption</a> : (ZipFormat.encryption * string) option
  }
  val <a href="#val-emptymetadatapatch">emptyMetadataPatch</a> : metadata_patch
  val <a href="#val-openbytes">openBytes</a> : Word8Vector.vector -&gt; editor
  val <a href="#val-openbyteswith">openBytesWith</a> : Zip.read_options -&gt; Word8Vector.vector -&gt; editor
  val <a href="#val-openfile">openFile</a> : string -&gt; editor
  val <a href="#val-openfilewith">openFileWith</a> : Zip.read_options -&gt; string -&gt; editor
  val <a href="#val-openarchive">openArchive</a> : Zip.archive -&gt; editor
  val <a href="#val-close">close</a> : editor -&gt; unit
  val <a href="#val-addbytes">addBytes</a> : editor -&gt; Zip.entry_header * Word8Vector.vector -&gt; unit
  val <a href="#val-prependstoredraw">prependStoredRaw</a> : editor -&gt; {<a href="#fld-prependstoredraw.name">name</a> : string, <a href="#fld-prependstoredraw.data">data</a> : Word8Vector.vector, <a href="#fld-prependstoredraw.dostime">dosTime</a> : DateTime.plain option} -&gt; unit
  val <a href="#val-addfile">addFile</a> : editor -&gt; Zip.entry_header * string -&gt; unit
  val <a href="#val-adddirectory">addDirectory</a> : editor -&gt; string -&gt; unit
  val <a href="#val-addsymlink">addSymlink</a> : editor -&gt; {<a href="#fld-addsymlink.name">name</a> : string, <a href="#fld-addsymlink.target">target</a> : string, <a href="#fld-addsymlink.mtime">mtime</a> : DateTime.instant option} -&gt; unit
  val <a href="#val-replacebytes">replaceBytes</a> : editor -&gt; string * Word8Vector.vector -&gt; unit
  val <a href="#val-replacefile">replaceFile</a> : editor -&gt; string * string -&gt; unit
  val <a href="#val-updatebytes">updateBytes</a> : editor -&gt; Zip.entry_header * Word8Vector.vector -&gt; bool
  val <a href="#val-freshenbytes">freshenBytes</a> : editor -&gt; Zip.entry_header * Word8Vector.vector -&gt; bool
  val <a href="#val-remove">remove</a> : editor -&gt; string -&gt; bool
  val <a href="#val-removebyindex">removeByIndex</a> : editor -&gt; int -&gt; unit
  val <a href="#val-removematching">removeMatching</a> : editor -&gt; (Zip.entry -&gt; bool) -&gt; int
  val <a href="#val-rename">rename</a> : editor -&gt; {<a href="#fld-rename.from">from</a> : string, <a href="#fld-rename.to">to</a> : string} -&gt; unit
  val <a href="#val-strippaths">stripPaths</a> : editor -&gt; int
  val <a href="#val-setmetadata">setMetadata</a> : editor -&gt; string * metadata_patch -&gt; unit
  val <a href="#val-setarchivecomment">setArchiveComment</a> : editor -&gt; string -&gt; unit
  val <a href="#val-setprefix">setPrefix</a> : editor -&gt; Word8Vector.vector -&gt; unit
  val <a href="#val-plan">plan</a> : editor -&gt; edit_plan
  val <a href="#val-committobytes">commitToBytes</a> : Zip.write_options -&gt; editor -&gt; Word8Vector.vector
  val <a href="#val-committofile">commitToFile</a> : Zip.write_options -&gt; editor -&gt; string -&gt; unit
  val <a href="#val-commitatomic">commitAtomic</a> : Zip.write_options -&gt; editor -&gt; string -&gt; unit
  val <a href="#val-appendtofile">appendToFile</a> : Zip.write_options -&gt; string -&gt; Zip.entry_spec list -&gt; unit
end
</pre>

### <a name="type-editor"></a>`editor`

```sml
type editor
```

Mutable transactional edit session over an existing (or empty) archive.

### <a name="type-edit_action"></a>`edit_action`

```sml
datatype edit_action =
    KeepRaw of string
  | RenameRaw of {from : string, to : string}
  | UpdateMetaRaw of string
  | Recompress of string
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
| <a name="con-recompress"></a>`Recompress` | `string` |  |
| <a name="con-replace"></a>`Replace` | `string` |  |
| <a name="con-add"></a>`Add` | `string` |  |
| <a name="con-remove"></a>`Remove` | `string` |  |

### <a name="type-edit_plan"></a>`edit_plan`

```sml
type edit_plan = {
  actions : edit_action list,
  rawCopied : int,
  written : int,
  removed : int,
  commentChanged : bool,
  prefixChanged : bool
}
```

Summary of queued edits before committing.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-edit_plan.actions"></a>`actions` | `edit_action list` |  |
| <a name="fld-edit_plan.rawcopied"></a>`rawCopied` | `int` |  |
| <a name="fld-edit_plan.written"></a>`written` | `int` |  |
| <a name="fld-edit_plan.removed"></a>`removed` | `int` |  |
| <a name="fld-edit_plan.commentchanged"></a>`commentChanged` | `bool` |  |
| <a name="fld-edit_plan.prefixchanged"></a>`prefixChanged` | `bool` |  |

### <a name="type-metadata_patch"></a>`metadata_patch`

```sml
type metadata_patch = {
  mtime : DateTime.instant option,
  unixMode : Word32.word option,
  comment : string option,
  extra : ZipFormat.extra_field list option,
  method : ZipFormat.method option,
  deflateLevel : Deflate.level option,
  encryption : (ZipFormat.encryption * string) option
}
```

Metadata patch for [`setMetadata`](#val-setmetadata).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-metadata_patch.mtime"></a>`mtime` | `DateTime.instant option` |  |
| <a name="fld-metadata_patch.unixmode"></a>`unixMode` | `Word32.word option` |  |
| <a name="fld-metadata_patch.comment"></a>`comment` | `string option` |  |
| <a name="fld-metadata_patch.extra"></a>`extra` | `ZipFormat.extra_field list option` |  |
| <a name="fld-metadata_patch.method"></a>`method` | `ZipFormat.method option` |  |
| <a name="fld-metadata_patch.deflatelevel"></a>`deflateLevel` | `Deflate.level option` |  |
| <a name="fld-metadata_patch.encryption"></a>`encryption` | `(ZipFormat.encryption * string) option` |  |

### <a name="val-emptymetadatapatch"></a>`emptyMetadataPatch`

```sml
val emptyMetadataPatch : metadata_patch
```

No-op metadata patch with all fields set to `NONE`.

### <a name="val-openbytes"></a>`openBytes`

```sml
val openBytes : Word8Vector.vector -> editor
```

`openBytes data` opens an in-memory ZIP archive for surgical editing under [`Zip.defaultReadOptions`](../sig/ZIP.md#val-defaultreadoptions).

### <a name="val-openbyteswith"></a>`openBytesWith`

```sml
val openBytesWith : Zip.read_options -> Word8Vector.vector -> editor
```

`openBytesWith opts data` opens an in-memory ZIP archive for editing under `opts`.

### <a name="val-openfile"></a>`openFile`

```sml
val openFile : string -> editor
```

`openFile path` opens an on-disk ZIP archive for surgical editing under [`Zip.defaultReadOptions`](../sig/ZIP.md#val-defaultreadoptions).

### <a name="val-openfilewith"></a>`openFileWith`

```sml
val openFileWith : Zip.read_options -> string -> editor
```

`openFileWith opts path` opens an on-disk ZIP archive for editing under `opts`.

### <a name="val-openarchive"></a>`openArchive`

```sml
val openArchive : Zip.archive -> editor
```

`openArchive arch` creates an edit session borrowing an already-open [`Zip.archive`](../sig/ZIP.md#type-archive) (does not close `arch`).

### <a name="val-close"></a>`close`

```sml
val close : editor -> unit
```

`close ed` closes the underlying archive if owned by `ed` (idempotent).

### <a name="val-addbytes"></a>`addBytes`

```sml
val addBytes : editor -> Zip.entry_header * Word8Vector.vector -> unit
```

`addBytes ed (hdr, data)` queues adding a new entry with bytes `data`.

### <a name="val-prependstoredraw"></a>`prependStoredRaw`

```sml
val prependStoredRaw : editor -> {name : string, data : Word8Vector.vector, dosTime : DateTime.plain option} -> unit
```

`prependStoredRaw ed {name, data, dosTime}` places `name` as entry 0, stored uncompressed with zero extra fields and no Data Descriptor.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-prependstoredraw.name"></a>`name` | `string` |  |
| <a name="fld-prependstoredraw.data"></a>`data` | `Word8Vector.vector` |  |
| <a name="fld-prependstoredraw.dostime"></a>`dosTime` | `DateTime.plain option` |  |

### <a name="val-addfile"></a>`addFile`

```sml
val addFile : editor -> Zip.entry_header * string -> unit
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

### <a name="val-replacebytes"></a>`replaceBytes`

```sml
val replaceBytes : editor -> string * Word8Vector.vector -> unit
```

`replaceBytes ed (name, data)` queues replacing an existing entry's bytes while preserving its metadata.

### <a name="val-replacefile"></a>`replaceFile`

```sml
val replaceFile : editor -> string * string -> unit
```

`replaceFile ed (name, diskPath)` queues replacing an existing entry's content streamed from `diskPath`.

### <a name="val-updatebytes"></a>`updateBytes`

```sml
val updateBytes : editor -> Zip.entry_header * Word8Vector.vector -> bool
```

`updateBytes ed (hdr, data)` adds `hdr` or replaces an existing entry only when `hdr` is newer or differs in size, returning `true` iff modified.

### <a name="val-freshenbytes"></a>`freshenBytes`

```sml
val freshenBytes : editor -> Zip.entry_header * Word8Vector.vector -> bool
```

`freshenBytes ed (hdr, data)` replaces an existing entry only when `hdr` is newer or differs in size (no-op if absent), returning `true` iff modified.

### <a name="val-remove"></a>`remove`

```sml
val remove : editor -> string -> bool
```

`remove ed name` queues removing all entries named `name`, returning `true` if any matched.

### <a name="val-removebyindex"></a>`removeByIndex`

```sml
val removeByIndex : editor -> int -> unit
```

`removeByIndex ed idx` queues removing the original entry at 0-based Central Directory index `idx`.

### <a name="val-removematching"></a>`removeMatching`

```sml
val removeMatching : editor -> (Zip.entry -> bool) -> int
```

`removeMatching ed pred` queues removing every original entry satisfying `pred`, returning how many matched.

### <a name="val-rename"></a>`rename`

```sml
val rename : editor -> {from : string, to : string} -> unit
```

`rename ed {from, to}` queues renaming entry `from` to `to` (copying compressed payload raw without recompression).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rename.from"></a>`from` | `string` |  |
| <a name="fld-rename.to"></a>`to` | `string` |  |

### <a name="val-strippaths"></a>`stripPaths`

```sml
val stripPaths : editor -> int
```

`stripPaths ed` strips directory prefixes from all non-removed original/replaced entries, returning the count renamed.

### <a name="val-setmetadata"></a>`setMetadata`

```sml
val setMetadata : editor -> string * metadata_patch -> unit
```

`setMetadata ed (name, patch)` queues updating metadata on entry `name` (raw copy when compression/encryption is unchanged).

### <a name="val-setarchivecomment"></a>`setArchiveComment`

```sml
val setArchiveComment : editor -> string -> unit
```

`setArchiveComment ed comment` updates the archive-level EOCD comment.

### <a name="val-setprefix"></a>`setPrefix`

```sml
val setPrefix : editor -> Word8Vector.vector -> unit
```

`setPrefix ed prefix` sets or replaces any prepended SFX prefix bytes.

### <a name="val-plan"></a>`plan`

```sml
val plan : editor -> edit_plan
```

`plan ed` returns a non-mutating summary of all queued actions before committing.

### <a name="val-committobytes"></a>`commitToBytes`

```sml
val commitToBytes : Zip.write_options -> editor -> Word8Vector.vector
```

`commitToBytes opts ed` writes the updated archive into a new byte vector.

**Example** `let val z0 = Zip.createBytes Zip.defaultWriteOptions [{header = Zip.makeEntryHeader "a.txt", data = Byte.stringToBytes "one"}] val ed = openBytes z0 val () = addBytes ed (Zip.makeEntryHeader "b.txt", Byte.stringToBytes "two") val z1 = commitToBytes Zip.defaultWriteOptions ed in Zip.entryCount (Zip.openBytes z1) end = 2`

### <a name="val-committofile"></a>`commitToFile`

```sml
val commitToFile : Zip.write_options -> editor -> string -> unit
```

`commitToFile opts ed outPath` writes the updated archive to `outPath` (leaving the source intact).

### <a name="val-commitatomic"></a>`commitAtomic`

```sml
val commitAtomic : Zip.write_options -> editor -> string -> unit
```

`commitAtomic opts ed targetPath` commits via [`FileIo.withAtomicFile`](../../io/sig/FILE_IO.md#val-withatomicfile) (sibling temp + atomic [`OS.FileSys.rename`](../../basis/sig/OS_FILE_SYS.md#val-rename)).

### <a name="val-appendtofile"></a>`appendToFile`

```sml
val appendToFile : Zip.write_options -> string -> Zip.entry_spec list -> unit
```

`appendToFile opts path additions` appends `additions` in O(new\_bytes + CD\_size) without copying existing payloads.

Overwrites starting from the old Central Directory offset and writes the
updated Central Directory and EOCD record in place.

---

<sub>Generated by runedoc from lib/zip/zip\_editor\_sig.sml; do not edit.</sub>
