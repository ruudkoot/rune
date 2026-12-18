# signature SEVEN_ZIP_EDITOR

[7z archives](../README.md) &rsaquo; Compression and archives &rsaquo; **SEVEN_ZIP_EDITOR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 32 of 32 entries documented |
| Tests | not listed |
| Source | [lib/7z/seven\_zip\_editor\_sig.sml](../../../../lib/7z/seven_zip_editor_sig.sml) |

## Synopsis

```sml
signature SEVEN_ZIP_EDITOR
structure SevenZipEditor :> SEVEN_ZIP_EDITOR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SevenZipEditor`](../str/SevenZipEditor.md) | Surgical lossless 7z archive updater (docs/plans/lib/7zip.md, M9). | [lib/7z/seven\_zip\_editor.sml](../../../../lib/7z/seven_zip_editor.sml) |

Surgical lossless 7z archive updater.

Applies transactional additions, replacements, updates, freshening,
deletions, renames, path stripping, metadata patches, and SFX prefix edits
while copying EVERY untouched folder (both non-solid AND untouched solid
blocks) raw with zero decompression or recompression, repacking only
modified solid folders.

## Interface

<pre>
signature SEVEN_ZIP_EDITOR =
sig
  type <a href="#type-editor">editor</a>
  datatype <a href="#type-edit_action">edit_action</a> =
      <a href="#con-keepraw">KeepRaw</a> of string
    | <a href="#con-renameraw">RenameRaw</a> of {<a href="#fld-renameraw.from">from</a> : string, <a href="#fld-renameraw.to">to</a> : string}
    | <a href="#con-updatemetaraw">UpdateMetaRaw</a> of string
    | <a href="#con-repacksolidmember">RepackSolidMember</a> of string
    | <a href="#con-replace">Replace</a> of string
    | <a href="#con-add">Add</a> of string
    | <a href="#con-remove">Remove</a> of string
  type <a href="#type-edit_plan">edit_plan</a> = {
    <a href="#fld-edit_plan.actions">actions</a> : edit_action list,
    <a href="#fld-edit_plan.rawcopiedfolders">rawCopiedFolders</a> : int,
    <a href="#fld-edit_plan.repackedfolders">repackedFolders</a> : int,
    <a href="#fld-edit_plan.addedentries">addedEntries</a> : int,
    <a href="#fld-edit_plan.removedentries">removedEntries</a> : int,
    <a href="#fld-edit_plan.headeronlyedit">headerOnlyEdit</a> : bool,
    <a href="#fld-edit_plan.prefixchanged">prefixChanged</a> : bool
  }
  type <a href="#type-metadata_patch">metadata_patch</a> = {
    <a href="#fld-metadata_patch.ctime">ctime</a> : DateTime.instant option,
    <a href="#fld-metadata_patch.atime">atime</a> : DateTime.instant option,
    <a href="#fld-metadata_patch.mtime">mtime</a> : DateTime.instant option,
    <a href="#fld-metadata_patch.winattrs">winAttrs</a> : Word32.word option,
    <a href="#fld-metadata_patch.posixmode">posixMode</a> : Word32.word option
  }
  val <a href="#val-emptymetadatapatch">emptyMetadataPatch</a> : metadata_patch
  val <a href="#val-openbytes">openBytes</a> : Word8Vector.vector -&gt; editor
  val <a href="#val-openbyteswith">openBytesWith</a> : SevenZip.read_options -&gt; Word8Vector.vector -&gt; editor
  val <a href="#val-openfile">openFile</a> : string -&gt; editor
  val <a href="#val-openfilewith">openFileWith</a> : SevenZip.read_options -&gt; string -&gt; editor
  val <a href="#val-openarchive">openArchive</a> : SevenZip.archive -&gt; editor
  val <a href="#val-close">close</a> : editor -&gt; unit
  val <a href="#val-addbytes">addBytes</a> : editor -&gt; SevenZip.entry_header * Word8Vector.vector -&gt; unit
  val <a href="#val-addfile">addFile</a> : editor -&gt; SevenZip.entry_header * string -&gt; unit
  val <a href="#val-adddirectory">addDirectory</a> : editor -&gt; string -&gt; unit
  val <a href="#val-addsymlink">addSymlink</a> : editor -&gt; {<a href="#fld-addsymlink.name">name</a> : string, <a href="#fld-addsymlink.target">target</a> : string, <a href="#fld-addsymlink.mtime">mtime</a> : DateTime.instant option} -&gt; unit
  val <a href="#val-addantiitem">addAntiItem</a> : editor -&gt; string -&gt; unit
  val <a href="#val-replacebytes">replaceBytes</a> : editor -&gt; string * Word8Vector.vector -&gt; unit
  val <a href="#val-replacefile">replaceFile</a> : editor -&gt; string * string -&gt; unit
  val <a href="#val-updatebytes">updateBytes</a> : editor -&gt; SevenZip.entry_header * Word8Vector.vector -&gt; bool
  val <a href="#val-freshenbytes">freshenBytes</a> : editor -&gt; SevenZip.entry_header * Word8Vector.vector -&gt; bool
  val <a href="#val-remove">remove</a> : editor -&gt; string -&gt; bool
  val <a href="#val-removebyindex">removeByIndex</a> : editor -&gt; int -&gt; unit
  val <a href="#val-removematching">removeMatching</a> : editor -&gt; (SevenZip.entry -&gt; bool) -&gt; int
  val <a href="#val-rename">rename</a> : editor -&gt; {<a href="#fld-rename.from">from</a> : string, <a href="#fld-rename.to">to</a> : string} -&gt; unit
  val <a href="#val-strippaths">stripPaths</a> : editor -&gt; int
  val <a href="#val-setmetadata">setMetadata</a> : editor -&gt; string * metadata_patch -&gt; unit
  val <a href="#val-setprefix">setPrefix</a> : editor -&gt; Word8Vector.vector -&gt; unit
  val <a href="#val-plan">plan</a> : editor -&gt; edit_plan
  val <a href="#val-committobytes">commitToBytes</a> : SevenZip.write_options -&gt; editor -&gt; Word8Vector.vector
  val <a href="#val-committofile">commitToFile</a> : SevenZip.write_options -&gt; editor -&gt; string -&gt; unit
  val <a href="#val-commitatomic">commitAtomic</a> : SevenZip.write_options -&gt; editor -&gt; string -&gt; unit
  val <a href="#val-appendtofile">appendToFile</a> : SevenZip.write_options -&gt; string -&gt; SevenZip.entry_spec list -&gt; unit
end
</pre>

### <a name="type-editor"></a>`editor`

```sml
type editor
```

Mutable transactional edit session over an existing 7z archive.

### <a name="type-edit_action"></a>`edit_action`

```sml
datatype edit_action =
    KeepRaw of string
  | RenameRaw of {from : string, to : string}
  | UpdateMetaRaw of string
  | RepackSolidMember of string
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
| <a name="con-repacksolidmember"></a>`RepackSolidMember` | `string` |  |
| <a name="con-replace"></a>`Replace` | `string` |  |
| <a name="con-add"></a>`Add` | `string` |  |
| <a name="con-remove"></a>`Remove` | `string` |  |

### <a name="type-edit_plan"></a>`edit_plan`

```sml
type edit_plan = {
  actions : edit_action list,
  rawCopiedFolders : int,
  repackedFolders : int,
  addedEntries : int,
  removedEntries : int,
  headerOnlyEdit : bool,
  prefixChanged : bool
}
```

Summary of queued edits before committing.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-edit_plan.actions"></a>`actions` | `edit_action list` |  |
| <a name="fld-edit_plan.rawcopiedfolders"></a>`rawCopiedFolders` | `int` |  |
| <a name="fld-edit_plan.repackedfolders"></a>`repackedFolders` | `int` |  |
| <a name="fld-edit_plan.addedentries"></a>`addedEntries` | `int` |  |
| <a name="fld-edit_plan.removedentries"></a>`removedEntries` | `int` |  |
| <a name="fld-edit_plan.headeronlyedit"></a>`headerOnlyEdit` | `bool` |  |
| <a name="fld-edit_plan.prefixchanged"></a>`prefixChanged` | `bool` |  |

### <a name="type-metadata_patch"></a>`metadata_patch`

```sml
type metadata_patch = {
  ctime : DateTime.instant option,
  atime : DateTime.instant option,
  mtime : DateTime.instant option,
  winAttrs : Word32.word option,
  posixMode : Word32.word option
}
```

Metadata patch for [`setMetadata`](#val-setmetadata).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-metadata_patch.ctime"></a>`ctime` | `DateTime.instant option` |  |
| <a name="fld-metadata_patch.atime"></a>`atime` | `DateTime.instant option` |  |
| <a name="fld-metadata_patch.mtime"></a>`mtime` | `DateTime.instant option` |  |
| <a name="fld-metadata_patch.winattrs"></a>`winAttrs` | `Word32.word option` |  |
| <a name="fld-metadata_patch.posixmode"></a>`posixMode` | `Word32.word option` |  |

### <a name="val-emptymetadatapatch"></a>`emptyMetadataPatch`

```sml
val emptyMetadataPatch : metadata_patch
```

No-op metadata patch with all fields set to `NONE`.

### <a name="val-openbytes"></a>`openBytes`

```sml
val openBytes : Word8Vector.vector -> editor
```

`openBytes data` opens an in-memory 7z archive for surgical editing under [`SevenZip.defaultReadOptions`](../sig/SEVEN_ZIP.md#val-defaultreadoptions).

### <a name="val-openbyteswith"></a>`openBytesWith`

```sml
val openBytesWith : SevenZip.read_options -> Word8Vector.vector -> editor
```

`openBytesWith opts data` opens an in-memory 7z archive for editing under `opts`.

### <a name="val-openfile"></a>`openFile`

```sml
val openFile : string -> editor
```

`openFile path` opens an on-disk 7z archive for surgical editing under [`SevenZip.defaultReadOptions`](../sig/SEVEN_ZIP.md#val-defaultreadoptions).

### <a name="val-openfilewith"></a>`openFileWith`

```sml
val openFileWith : SevenZip.read_options -> string -> editor
```

`openFileWith opts path` opens an on-disk 7z archive for surgical editing under `opts`.

### <a name="val-openarchive"></a>`openArchive`

```sml
val openArchive : SevenZip.archive -> editor
```

`openArchive arch` creates an edit session borrowing an already-open [`SevenZip.archive`](../sig/SEVEN_ZIP.md#type-archive) (does not close `arch`).

### <a name="val-close"></a>`close`

```sml
val close : editor -> unit
```

`close ed` closes the underlying archive if owned by `ed` (idempotent).

### <a name="val-addbytes"></a>`addBytes`

```sml
val addBytes : editor -> SevenZip.entry_header * Word8Vector.vector -> unit
```

`addBytes ed (hdr, data)` queues adding a new entry with bytes `data`.

### <a name="val-addfile"></a>`addFile`

```sml
val addFile : editor -> SevenZip.entry_header * string -> unit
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

`addSymlink ed {name, target, mtime}` queues adding a POSIX symlink entry.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addsymlink.name"></a>`name` | `string` |  |
| <a name="fld-addsymlink.target"></a>`target` | `string` |  |
| <a name="fld-addsymlink.mtime"></a>`mtime` | `DateTime.instant option` |  |

### <a name="val-addantiitem"></a>`addAntiItem`

```sml
val addAntiItem : editor -> string -> unit
```

`addAntiItem ed name` queues adding an incremental `kAnti` deletion marker.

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
val updateBytes : editor -> SevenZip.entry_header * Word8Vector.vector -> bool
```

`updateBytes ed (hdr, data)` adds `hdr` if absent or replaces it if newer or different in size/CRC-32 (mirroring `7z u`).

### <a name="val-freshenbytes"></a>`freshenBytes`

```sml
val freshenBytes : editor -> SevenZip.entry_header * Word8Vector.vector -> bool
```

`freshenBytes ed (hdr, data)` replaces an existing entry only if newer or different, never adding new entries.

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
val removeMatching : editor -> (SevenZip.entry -> bool) -> int
```

`removeMatching ed pred` queues removing every original entry matching `pred`, returning count removed.

### <a name="val-rename"></a>`rename`

```sml
val rename : editor -> {from : string, to : string} -> unit
```

`rename ed {from, to}` queues renaming `from` to `to` (zero-recompression header-only update).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rename.from"></a>`from` | `string` |  |
| <a name="fld-rename.to"></a>`to` | `string` |  |

### <a name="val-strippaths"></a>`stripPaths`

```sml
val stripPaths : editor -> int
```

`stripPaths ed` strips directory prefixes from all entries (zero-recompression header-only update).

### <a name="val-setmetadata"></a>`setMetadata`

```sml
val setMetadata : editor -> string * metadata_patch -> unit
```

`setMetadata ed (name, patch)` queues updating timestamps/attributes on `name` (zero-recompression header-only update).

### <a name="val-setprefix"></a>`setPrefix`

```sml
val setPrefix : editor -> Word8Vector.vector -> unit
```

`setPrefix ed prefix` sets, replaces, or clears (`empty`) any prepended SFX stub bytes.

### <a name="val-plan"></a>`plan`

```sml
val plan : editor -> edit_plan
```

`plan ed` returns a non-mutating summary of raw-copied vs repacked folders and queued actions.

### <a name="val-committobytes"></a>`commitToBytes`

```sml
val commitToBytes : SevenZip.write_options -> editor -> Word8Vector.vector
```

`commitToBytes opts ed` writes the updated 7z archive into a new byte vector.

**Example** `let val a0 = SevenZip.createBytes SevenZip.defaultWriteOptions [{header = SevenZip.makeEntryHeader "a.txt", data = Byte.stringToBytes "one"}] val ed = openBytes a0 val () = addBytes ed (SevenZip.makeEntryHeader "b.txt", Byte.stringToBytes "two") val a1 = commitToBytes SevenZip.defaultWriteOptions ed in SevenZip.entryCount (SevenZip.openBytes a1) end = 2`

### <a name="val-committofile"></a>`commitToFile`

```sml
val commitToFile : SevenZip.write_options -> editor -> string -> unit
```

`commitToFile opts ed outPath` writes the updated archive to `outPath` (leaving the source intact).

### <a name="val-commitatomic"></a>`commitAtomic`

```sml
val commitAtomic : SevenZip.write_options -> editor -> string -> unit
```

`commitAtomic opts ed targetPath` commits via [`FileIo.withAtomicFile`](../../io/sig/FILE_IO.md#val-withatomicfile) (sibling temp + atomic [`OS.FileSys.rename`](../../basis/sig/OS_FILE_SYS.md#val-rename)).

### <a name="val-appendtofile"></a>`appendToFile`

```sml
val appendToFile : SevenZip.write_options -> string -> SevenZip.entry_spec list -> unit
```

`appendToFile opts path additions` appends `additions` in O(delta + header) over the footer header.

Backpatches the 32-byte `SignatureHeader` in place, falling back cleanly to [`commitAtomic`](#val-commitatomic) if an SFX stub or compressed/encrypted footer is present.

---

<sub>Generated by runedoc from lib/7z/seven\_zip\_editor\_sig.sml; do not edit.</sub>
