# signature LHA_EDITOR

[LHA archives](../README.md) &rsaquo; Compression and archives &rsaquo; **LHA_EDITOR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 32 of 32 entries documented |
| Tests | not listed |
| Source | [lib/lha/lha\_editor\_sig.sml](../../../../lib/lha/lha_editor_sig.sml) |

## Synopsis

```sml
signature LHA_EDITOR
structure LhaEditor :> LHA_EDITOR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`LhaEditor`](../str/LhaEditor.md) | Surgical lossless LHA archive updater (docs/plans/lib/lha.md, M7). | [lib/lha/lha\_editor.sml](../../../../lib/lha/lha_editor.sml) |

Surgical lossless LHA archive updater.

Applies transactional additions, replacements, updates, freshening,
deletions, renames, path stripping, metadata patches, header-level
conversion (Levels 0-3), and SFX prefix edits while copying all untouched,
renamed, metadata-only, and level-converted entries raw with zero
decompression or recompression.

## Interface

<pre>
signature LHA_EDITOR =
sig
  type <a href="#type-editor">editor</a>
  datatype <a href="#type-edit_action">edit_action</a> =
      <a href="#con-keepraw">KeepRaw</a> of string
    | <a href="#con-renameraw">RenameRaw</a> of {<a href="#fld-renameraw.from">from</a> : string, <a href="#fld-renameraw.to">to</a> : string}
    | <a href="#con-updatemetaraw">UpdateMetaRaw</a> of string
    | <a href="#con-convertlevelraw">ConvertLevelRaw</a> of {<a href="#fld-convertlevelraw.name">name</a> : string, <a href="#fld-convertlevelraw.tolevel">toLevel</a> : LhaFormat.header_level}
    | <a href="#con-recompress">Recompress</a> of string
    | <a href="#con-replace">Replace</a> of string
    | <a href="#con-add">Add</a> of string
    | <a href="#con-remove">Remove</a> of string
  type <a href="#type-edit_plan">edit_plan</a> = {
    <a href="#fld-edit_plan.actions">actions</a> : edit_action list,
    <a href="#fld-edit_plan.rawcopied">rawCopied</a> : int,
    <a href="#fld-edit_plan.written">written</a> : int,
    <a href="#fld-edit_plan.removed">removed</a> : int,
    <a href="#fld-edit_plan.prefixchanged">prefixChanged</a> : bool
  }
  type <a href="#type-metadata_patch">metadata_patch</a> = {
    <a href="#fld-metadata_patch.mtime">mtime</a> : DateTime.instant option,
    <a href="#fld-metadata_patch.atime">atime</a> : DateTime.instant option,
    <a href="#fld-metadata_patch.ctime">ctime</a> : DateTime.instant option,
    <a href="#fld-metadata_patch.unixmode">unixMode</a> : Word32.word option,
    <a href="#fld-metadata_patch.comment">comment</a> : string option,
    <a href="#fld-metadata_patch.level">level</a> : LhaFormat.header_level option,
    <a href="#fld-metadata_patch.extraheaders">extraHeaders</a> : LhaFormat.ext_header list option,
    <a href="#fld-metadata_patch.method">method</a> : LhaFormat.method option
  }
  val <a href="#val-emptymetadatapatch">emptyMetadataPatch</a> : metadata_patch
  val <a href="#val-openbytes">openBytes</a> : Word8Vector.vector -&gt; editor
  val <a href="#val-openbyteswith">openBytesWith</a> : Lha.read_options -&gt; Word8Vector.vector -&gt; editor
  val <a href="#val-openfile">openFile</a> : string -&gt; editor
  val <a href="#val-openfilewith">openFileWith</a> : Lha.read_options -&gt; string -&gt; editor
  val <a href="#val-openarchive">openArchive</a> : Lha.archive -&gt; editor
  val <a href="#val-close">close</a> : editor -&gt; unit
  val <a href="#val-addbytes">addBytes</a> : editor -&gt; Lha.entry_header * Word8Vector.vector -&gt; unit
  val <a href="#val-addfile">addFile</a> : editor -&gt; Lha.entry_header * string -&gt; unit
  val <a href="#val-adddirectory">addDirectory</a> : editor -&gt; string -&gt; unit
  val <a href="#val-addsymlink">addSymlink</a> : editor -&gt; {<a href="#fld-addsymlink.name">name</a> : string, <a href="#fld-addsymlink.target">target</a> : string, <a href="#fld-addsymlink.mtime">mtime</a> : DateTime.instant option} -&gt; unit
  val <a href="#val-replacebytes">replaceBytes</a> : editor -&gt; string * Word8Vector.vector -&gt; unit
  val <a href="#val-replacefile">replaceFile</a> : editor -&gt; string * string -&gt; unit
  val <a href="#val-updatebytes">updateBytes</a> : editor -&gt; Lha.entry_header * Word8Vector.vector -&gt; bool
  val <a href="#val-freshenbytes">freshenBytes</a> : editor -&gt; Lha.entry_header * Word8Vector.vector -&gt; bool
  val <a href="#val-remove">remove</a> : editor -&gt; string -&gt; bool
  val <a href="#val-removebyindex">removeByIndex</a> : editor -&gt; int -&gt; unit
  val <a href="#val-removematching">removeMatching</a> : editor -&gt; (Lha.entry -&gt; bool) -&gt; int
  val <a href="#val-rename">rename</a> : editor -&gt; {<a href="#fld-rename.from">from</a> : string, <a href="#fld-rename.to">to</a> : string} -&gt; unit
  val <a href="#val-strippaths">stripPaths</a> : editor -&gt; int
  val <a href="#val-setmetadata">setMetadata</a> : editor -&gt; string * metadata_patch -&gt; unit
  val <a href="#val-convertheaderlevel">convertHeaderLevel</a> : editor -&gt; LhaFormat.header_level -&gt; unit
  val <a href="#val-setprefix">setPrefix</a> : editor -&gt; Word8Vector.vector -&gt; unit
  val <a href="#val-plan">plan</a> : editor -&gt; edit_plan
  val <a href="#val-committobytes">commitToBytes</a> : Lha.write_options -&gt; editor -&gt; Word8Vector.vector
  val <a href="#val-committofile">commitToFile</a> : Lha.write_options -&gt; editor -&gt; string -&gt; unit
  val <a href="#val-commitatomic">commitAtomic</a> : Lha.write_options -&gt; editor -&gt; string -&gt; unit
  val <a href="#val-appendtofile">appendToFile</a> : Lha.write_options -&gt; string -&gt; Lha.entry_spec list -&gt; unit
end
</pre>

### <a name="type-editor"></a>`editor`

```sml
type editor
```

Mutable transactional edit session over an existing LHA archive.

### <a name="type-edit_action"></a>`edit_action`

```sml
datatype edit_action =
    KeepRaw of string
  | RenameRaw of {from : string, to : string}
  | UpdateMetaRaw of string
  | ConvertLevelRaw of {name : string, toLevel : LhaFormat.header_level}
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
| <a name="con-convertlevelraw"></a>`ConvertLevelRaw` | `{name : string, toLevel : LhaFormat.header_level}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-convertlevelraw.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-convertlevelraw.tolevel"></a>`toLevel` | `LhaFormat.header_level` |  |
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
| <a name="fld-edit_plan.prefixchanged"></a>`prefixChanged` | `bool` |  |

### <a name="type-metadata_patch"></a>`metadata_patch`

```sml
type metadata_patch = {
  mtime : DateTime.instant option,
  atime : DateTime.instant option,
  ctime : DateTime.instant option,
  unixMode : Word32.word option,
  comment : string option,
  level : LhaFormat.header_level option,
  extraHeaders : LhaFormat.ext_header list option,
  method : LhaFormat.method option
}
```

Metadata patch for [`setMetadata`](#val-setmetadata).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-metadata_patch.mtime"></a>`mtime` | `DateTime.instant option` |  |
| <a name="fld-metadata_patch.atime"></a>`atime` | `DateTime.instant option` |  |
| <a name="fld-metadata_patch.ctime"></a>`ctime` | `DateTime.instant option` |  |
| <a name="fld-metadata_patch.unixmode"></a>`unixMode` | `Word32.word option` |  |
| <a name="fld-metadata_patch.comment"></a>`comment` | `string option` |  |
| <a name="fld-metadata_patch.level"></a>`level` | `LhaFormat.header_level option` |  |
| <a name="fld-metadata_patch.extraheaders"></a>`extraHeaders` | `LhaFormat.ext_header list option` |  |
| <a name="fld-metadata_patch.method"></a>`method` | `LhaFormat.method option` |  |

### <a name="val-emptymetadatapatch"></a>`emptyMetadataPatch`

```sml
val emptyMetadataPatch : metadata_patch
```

No-op metadata patch with all fields set to `NONE`.

### <a name="val-openbytes"></a>`openBytes`

```sml
val openBytes : Word8Vector.vector -> editor
```

`openBytes data` opens an in-memory LHA archive for surgical editing under [`Lha.defaultReadOptions`](../sig/LHA.md#val-defaultreadoptions).

### <a name="val-openbyteswith"></a>`openBytesWith`

```sml
val openBytesWith : Lha.read_options -> Word8Vector.vector -> editor
```

`openBytesWith opts data` opens an in-memory LHA archive for editing under `opts`.

### <a name="val-openfile"></a>`openFile`

```sml
val openFile : string -> editor
```

`openFile path` opens an on-disk LHA archive for surgical editing under [`Lha.defaultReadOptions`](../sig/LHA.md#val-defaultreadoptions).

### <a name="val-openfilewith"></a>`openFileWith`

```sml
val openFileWith : Lha.read_options -> string -> editor
```

`openFileWith opts path` opens an on-disk LHA archive for editing under `opts`.

### <a name="val-openarchive"></a>`openArchive`

```sml
val openArchive : Lha.archive -> editor
```

`openArchive arch` creates an edit session borrowing an already-open [`Lha.archive`](../sig/LHA.md#type-archive) (does not close `arch`).

### <a name="val-close"></a>`close`

```sml
val close : editor -> unit
```

`close ed` closes the underlying archive if owned by `ed` (idempotent).

### <a name="val-addbytes"></a>`addBytes`

```sml
val addBytes : editor -> Lha.entry_header * Word8Vector.vector -> unit
```

`addBytes ed (hdr, data)` queues adding a new entry with bytes `data`.

### <a name="val-addfile"></a>`addFile`

```sml
val addFile : editor -> Lha.entry_header * string -> unit
```

`addFile ed (hdr, diskPath)` queues adding a new entry streamed from `diskPath`.

### <a name="val-adddirectory"></a>`addDirectory`

```sml
val addDirectory : editor -> string -> unit
```

`addDirectory ed name` queues adding an `-lhd-` directory entry.

### <a name="val-addsymlink"></a>`addSymlink`

```sml
val addSymlink : editor -> {name : string, target : string, mtime : DateTime.instant option} -> unit
```

`addSymlink ed {name, target, mtime}` queues adding a Unix `-lhd-` symlink entry.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addsymlink.name"></a>`name` | `string` |  |
| <a name="fld-addsymlink.target"></a>`target` | `string` |  |
| <a name="fld-addsymlink.mtime"></a>`mtime` | `DateTime.instant option` |  |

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
val updateBytes : editor -> Lha.entry_header * Word8Vector.vector -> bool
```

`updateBytes ed (hdr, data)` adds `hdr` if absent or replaces it if newer or different in size/CRC-16 (mirroring `lha u`).

### <a name="val-freshenbytes"></a>`freshenBytes`

```sml
val freshenBytes : editor -> Lha.entry_header * Word8Vector.vector -> bool
```

`freshenBytes ed (hdr, data)` replaces an existing entry only if newer or different, never adding new entries (mirroring `lha f`).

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
val removeMatching : editor -> (Lha.entry -> bool) -> int
```

`removeMatching ed pred` queues removing every original entry matching `pred`, returning count removed.

### <a name="val-rename"></a>`rename`

```sml
val rename : editor -> {from : string, to : string} -> unit
```

`rename ed {from, to}` queues renaming `from` to `to` (zero-recompression raw copy).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rename.from"></a>`from` | `string` |  |
| <a name="fld-rename.to"></a>`to` | `string` |  |

### <a name="val-strippaths"></a>`stripPaths`

```sml
val stripPaths : editor -> int
```

`stripPaths ed` strips directory prefixes from all entries (zero-recompression raw copy).

### <a name="val-setmetadata"></a>`setMetadata`

```sml
val setMetadata : editor -> string * metadata_patch -> unit
```

`setMetadata ed (name, patch)` queues updating metadata on `name` (raw copy when compression method is unchanged).

### <a name="val-convertheaderlevel"></a>`convertHeaderLevel`

```sml
val convertHeaderLevel : editor -> LhaFormat.header_level -> unit
```

`convertHeaderLevel ed level` converts all kept entries to header `level` (`Level0`..`Level3`) without decompressing or recompressing payloads.

### <a name="val-setprefix"></a>`setPrefix`

```sml
val setPrefix : editor -> Word8Vector.vector -> unit
```

`setPrefix ed prefix` sets, replaces, or clears (`empty`) any prepended SFX stub bytes.

### <a name="val-plan"></a>`plan`

```sml
val plan : editor -> edit_plan
```

`plan ed` returns a non-mutating summary of all queued actions before committing.

### <a name="val-committobytes"></a>`commitToBytes`

```sml
val commitToBytes : Lha.write_options -> editor -> Word8Vector.vector
```

`commitToBytes opts ed` writes the updated LHA archive into a new byte vector.

**Example** `let val a0 = Lha.createBytes Lha.defaultWriteOptions [{header = Lha.makeEntryHeader "a.txt", data = Byte.stringToBytes "one"}] val ed = openBytes a0 val () = addBytes ed (Lha.makeEntryHeader "b.txt", Byte.stringToBytes "two") val a1 = commitToBytes Lha.defaultWriteOptions ed in Lha.entryCount (Lha.openBytes a1) end = 2`

### <a name="val-committofile"></a>`commitToFile`

```sml
val commitToFile : Lha.write_options -> editor -> string -> unit
```

`commitToFile opts ed outPath` writes the updated archive to `outPath` (leaving the source intact).

### <a name="val-commitatomic"></a>`commitAtomic`

```sml
val commitAtomic : Lha.write_options -> editor -> string -> unit
```

`commitAtomic opts ed targetPath` commits via [`FileIo.withAtomicFile`](../../io/sig/FILE_IO.md#val-withatomicfile) (sibling temp + atomic [`OS.FileSys.rename`](../../basis/sig/OS_FILE_SYS.md#val-rename)).

### <a name="val-appendtofile"></a>`appendToFile`

```sml
val appendToFile : Lha.write_options -> string -> Lha.entry_spec list -> unit
```

`appendToFile opts path additions` appends `additions` in O(new\_bytes) directly over the trailing `0x00` EOA byte.

Falls back to [`commitAtomic`](#val-commitatomic) if trailing junk exists after the end-of-archive marker.

---

<sub>Generated by runedoc from lib/lha/lha\_editor\_sig.sml; do not edit.</sub>
