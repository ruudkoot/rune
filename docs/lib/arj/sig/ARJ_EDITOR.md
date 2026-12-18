# signature ARJ_EDITOR

[ARJ archives](../README.md) &rsaquo; Compression and archives &rsaquo; **ARJ_EDITOR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 37 of 37 entries documented |
| Tests | not listed |
| Source | [lib/arj/arj\_editor\_sig.sml](../../../../lib/arj/arj_editor_sig.sml) |

## Synopsis

```sml
signature ARJ_EDITOR
structure ArjEditor :> ARJ_EDITOR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ArjEditor`](../str/ArjEditor.md) | Surgical lossless ARJ archive updater (docs/plans/lib/arj.md, M9). | [lib/arj/arj\_editor.sml](../../../../lib/arj/arj_editor.sml) |

Surgical lossless ARJ archive updater.

Applies transactional additions, replacements, updates, freshening,
deletions, renames, path stripping, metadata updates, raw garble/ungarble,
chapter operations, comment/prefix edits, and ARJ-PROTECT updates while
copying all untouched, renamed, metadata-only, and re-garbled entries raw
with zero decompression or recompression.

## Interface

<pre>
signature ARJ_EDITOR =
sig
  type <a href="#type-editor">editor</a>
  datatype <a href="#type-edit_action">edit_action</a> =
      <a href="#con-keepraw">KeepRaw</a> of string
    | <a href="#con-renameraw">RenameRaw</a> of {<a href="#fld-renameraw.from">from</a> : string, <a href="#fld-renameraw.to">to</a> : string}
    | <a href="#con-updatemetaraw">UpdateMetaRaw</a> of string
    | <a href="#con-reencryptraw">ReEncryptRaw</a> of string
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
    <a href="#fld-edit_plan.prefixchanged">prefixChanged</a> : bool,
    <a href="#fld-edit_plan.securityenvelopecleared">securityEnvelopeCleared</a> : bool,
    <a href="#fld-edit_plan.newchapter">newChapter</a> : int option
  }
  type <a href="#type-metadata_patch">metadata_patch</a> = {
    <a href="#fld-metadata_patch.mtime">mtime</a> : DateTime.instant option,
    <a href="#fld-metadata_patch.atime">atime</a> : DateTime.instant option,
    <a href="#fld-metadata_patch.ctime">ctime</a> : DateTime.instant option,
    <a href="#fld-metadata_patch.filemode">fileMode</a> : Word32.word option,
    <a href="#fld-metadata_patch.comment">comment</a> : string option,
    <a href="#fld-metadata_patch.extendedheaders">extendedHeaders</a> : ArjFormat.ext_header list option,
    <a href="#fld-metadata_patch.method">method</a> : ArjFormat.method option
  }
  val <a href="#val-emptymetadatapatch">emptyMetadataPatch</a> : metadata_patch
  val <a href="#val-openbytes">openBytes</a> : Word8Vector.vector -&gt; editor
  val <a href="#val-openbyteswith">openBytesWith</a> : Arj.read_options -&gt; Word8Vector.vector -&gt; editor
  val <a href="#val-openfile">openFile</a> : string -&gt; editor
  val <a href="#val-openfilewith">openFileWith</a> : Arj.read_options -&gt; string -&gt; editor
  val <a href="#val-openarchive">openArchive</a> : Arj.archive -&gt; editor
  val <a href="#val-close">close</a> : editor -&gt; unit
  val <a href="#val-addbytes">addBytes</a> : editor -&gt; Arj.entry_header * Word8Vector.vector -&gt; unit
  val <a href="#val-addfile">addFile</a> : editor -&gt; Arj.entry_header * string -&gt; unit
  val <a href="#val-adddirectory">addDirectory</a> : editor -&gt; string -&gt; unit
  val <a href="#val-addsymlink">addSymlink</a> : editor -&gt; {<a href="#fld-addsymlink.name">name</a> : string, <a href="#fld-addsymlink.target">target</a> : string, <a href="#fld-addsymlink.mtime">mtime</a> : DateTime.instant option} -&gt; unit
  val <a href="#val-replacebytes">replaceBytes</a> : editor -&gt; string * Word8Vector.vector -&gt; unit
  val <a href="#val-replacefile">replaceFile</a> : editor -&gt; string * string -&gt; unit
  val <a href="#val-updatebytes">updateBytes</a> : editor -&gt; Arj.entry_header * Word8Vector.vector -&gt; bool
  val <a href="#val-freshenbytes">freshenBytes</a> : editor -&gt; Arj.entry_header * Word8Vector.vector -&gt; bool
  val <a href="#val-remove">remove</a> : editor -&gt; string -&gt; bool
  val <a href="#val-removebyindex">removeByIndex</a> : editor -&gt; int -&gt; unit
  val <a href="#val-removematching">removeMatching</a> : editor -&gt; (Arj.entry -&gt; bool) -&gt; int
  val <a href="#val-rename">rename</a> : editor -&gt; {<a href="#fld-rename.from">from</a> : string, <a href="#fld-rename.to">to</a> : string} -&gt; unit
  val <a href="#val-strippaths">stripPaths</a> : editor -&gt; int
  val <a href="#val-setmetadata">setMetadata</a> : editor -&gt; string * metadata_patch -&gt; unit
  val <a href="#val-setencryption">setEncryption</a> : editor -&gt; {
    <a href="#fld-setencryption.name">name</a> : string,
    <a href="#fld-setencryption.oldpassword">oldPassword</a> : string option,
    <a href="#fld-setencryption.newencryption">newEncryption</a> : (ArjFormat.encryption * string) option
  } -&gt; unit
  val <a href="#val-setarchivecomment">setArchiveComment</a> : editor -&gt; string -&gt; unit
  val <a href="#val-setarchivename">setArchiveName</a> : editor -&gt; string -&gt; unit
  val <a href="#val-setprefix">setPrefix</a> : editor -&gt; Word8Vector.vector -&gt; unit
  val <a href="#val-setprotectionfactor">setProtectionFactor</a> : editor -&gt; int option -&gt; unit
  val <a href="#val-commitasnewchapter">commitAsNewChapter</a> : editor -&gt; unit
  val <a href="#val-deletechapter">deleteChapter</a> : editor -&gt; int -&gt; unit
  val <a href="#val-plan">plan</a> : editor -&gt; edit_plan
  val <a href="#val-committobytes">commitToBytes</a> : Arj.write_options -&gt; editor -&gt; Word8Vector.vector
  val <a href="#val-committofile">commitToFile</a> : Arj.write_options -&gt; editor -&gt; string -&gt; unit
  val <a href="#val-commitatomic">commitAtomic</a> : Arj.write_options -&gt; editor -&gt; string -&gt; unit
  val <a href="#val-appendtofile">appendToFile</a> : Arj.write_options -&gt; string -&gt; Arj.entry_spec list -&gt; unit
end
</pre>

### <a name="type-editor"></a>`editor`

```sml
type editor
```

Mutable transactional edit session over an existing (or empty) ARJ archive.

### <a name="type-edit_action"></a>`edit_action`

```sml
datatype edit_action =
    KeepRaw of string
  | RenameRaw of {from : string, to : string}
  | UpdateMetaRaw of string
  | ReEncryptRaw of string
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
| <a name="con-reencryptraw"></a>`ReEncryptRaw` | `string` |  |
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
  prefixChanged : bool,
  securityEnvelopeCleared : bool,
  newChapter : int option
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
| <a name="fld-edit_plan.securityenvelopecleared"></a>`securityEnvelopeCleared` | `bool` |  |
| <a name="fld-edit_plan.newchapter"></a>`newChapter` | `int option` |  |

### <a name="type-metadata_patch"></a>`metadata_patch`

```sml
type metadata_patch = {
  mtime : DateTime.instant option,
  atime : DateTime.instant option,
  ctime : DateTime.instant option,
  fileMode : Word32.word option,
  comment : string option,
  extendedHeaders : ArjFormat.ext_header list option,
  method : ArjFormat.method option
}
```

Metadata patch for [`setMetadata`](#val-setmetadata).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-metadata_patch.mtime"></a>`mtime` | `DateTime.instant option` |  |
| <a name="fld-metadata_patch.atime"></a>`atime` | `DateTime.instant option` |  |
| <a name="fld-metadata_patch.ctime"></a>`ctime` | `DateTime.instant option` |  |
| <a name="fld-metadata_patch.filemode"></a>`fileMode` | `Word32.word option` |  |
| <a name="fld-metadata_patch.comment"></a>`comment` | `string option` |  |
| <a name="fld-metadata_patch.extendedheaders"></a>`extendedHeaders` | `ArjFormat.ext_header list option` |  |
| <a name="fld-metadata_patch.method"></a>`method` | `ArjFormat.method option` |  |

### <a name="val-emptymetadatapatch"></a>`emptyMetadataPatch`

```sml
val emptyMetadataPatch : metadata_patch
```

No-op metadata patch with all fields set to `NONE`.

### <a name="val-openbytes"></a>`openBytes`

```sml
val openBytes : Word8Vector.vector -> editor
```

`openBytes data` opens an in-memory ARJ archive for surgical editing under [`Arj.defaultReadOptions`](../sig/ARJ.md#val-defaultreadoptions).

### <a name="val-openbyteswith"></a>`openBytesWith`

```sml
val openBytesWith : Arj.read_options -> Word8Vector.vector -> editor
```

`openBytesWith opts data` opens an in-memory ARJ archive for editing under `opts`.

### <a name="val-openfile"></a>`openFile`

```sml
val openFile : string -> editor
```

`openFile path` opens an on-disk ARJ archive for surgical editing under [`Arj.defaultReadOptions`](../sig/ARJ.md#val-defaultreadoptions).

### <a name="val-openfilewith"></a>`openFileWith`

```sml
val openFileWith : Arj.read_options -> string -> editor
```

`openFileWith opts path` opens an on-disk ARJ archive for editing under `opts`.

### <a name="val-openarchive"></a>`openArchive`

```sml
val openArchive : Arj.archive -> editor
```

`openArchive arch` creates an edit session borrowing an already-open [`Arj.archive`](../sig/ARJ.md#type-archive) (does not close `arch`).

### <a name="val-close"></a>`close`

```sml
val close : editor -> unit
```

`close ed` closes the underlying archive if owned by `ed` (idempotent).

### <a name="val-addbytes"></a>`addBytes`

```sml
val addBytes : editor -> Arj.entry_header * Word8Vector.vector -> unit
```

`addBytes ed (hdr, data)` queues adding a new entry with bytes `data`.

### <a name="val-addfile"></a>`addFile`

```sml
val addFile : editor -> Arj.entry_header * string -> unit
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

`addSymlink ed {name, target, mtime}` queues adding a UNIX symlink entry.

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
val updateBytes : editor -> Arj.entry_header * Word8Vector.vector -> bool
```

`updateBytes ed (hdr, data)` adds `hdr` if absent or replaces it if newer or different in size/CRC (mirroring `arj u`).

### <a name="val-freshenbytes"></a>`freshenBytes`

```sml
val freshenBytes : editor -> Arj.entry_header * Word8Vector.vector -> bool
```

`freshenBytes ed (hdr, data)` replaces an existing entry only if newer or different, never adding new entries (mirroring `arj f`).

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
val removeMatching : editor -> (Arj.entry -> bool) -> int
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

`stripPaths ed` strips directory prefixes from all entries (mirroring `arj r`, zero-recompression raw copy).

### <a name="val-setmetadata"></a>`setMetadata`

```sml
val setMetadata : editor -> string * metadata_patch -> unit
```

`setMetadata ed (name, patch)` queues updating metadata on `name` (raw copy when compression method is unchanged).

### <a name="val-setencryption"></a>`setEncryption`

```sml
val setEncryption : editor -> {
  name : string,
  oldPassword : string option,
  newEncryption : (ArjFormat.encryption * string) option
} -> unit
```

`setEncryption ed {name, oldPassword, newEncryption}` encrypts, decrypts, or re-encrypts `name`'s raw compressed bytes without decompressing (mirroring `arj g`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-setencryption.name"></a>`name` | `string` |  |
| <a name="fld-setencryption.oldpassword"></a>`oldPassword` | `string option` |  |
| <a name="fld-setencryption.newencryption"></a>`newEncryption` | `(ArjFormat.encryption * string) option` |  |

### <a name="val-setarchivecomment"></a>`setArchiveComment`

```sml
val setArchiveComment : editor -> string -> unit
```

`setArchiveComment ed comment` updates the Main Header archive comment.

### <a name="val-setarchivename"></a>`setArchiveName`

```sml
val setArchiveName : editor -> string -> unit
```

`setArchiveName ed name` updates the Main Header archive filename.

### <a name="val-setprefix"></a>`setPrefix`

```sml
val setPrefix : editor -> Word8Vector.vector -> unit
```

`setPrefix ed prefix` sets, replaces, or clears (`empty`) any prepended SFX prefix bytes.

### <a name="val-setprotectionfactor"></a>`setProtectionFactor`

```sml
val setProtectionFactor : editor -> int option -> unit
```

`setProtectionFactor ed factorOpt` attaches/updates (`SOME 1..10`) or strips (`NONE`) an embedded `ARJ-PROTECT` trailer on commit.

### <a name="val-commitasnewchapter"></a>`commitAsNewChapter`

```sml
val commitAsNewChapter : editor -> unit
```

`commitAsNewChapter ed` marks this edit session to append a new ARJ 2.50+ chapter (`arj ac` semantics) rather than deleting prior versions.

### <a name="val-deletechapter"></a>`deleteChapter`

```sml
val deleteChapter : editor -> int -> unit
```

`deleteChapter ed chap` queues removing chapter `chap` and any entries belonging exclusively to it (`arj dc` semantics).

### <a name="val-plan"></a>`plan`

```sml
val plan : editor -> edit_plan
```

`plan ed` returns a non-mutating summary of all queued actions before committing.

### <a name="val-committobytes"></a>`commitToBytes`

```sml
val commitToBytes : Arj.write_options -> editor -> Word8Vector.vector
```

`commitToBytes opts ed` writes the updated ARJ archive into a new byte vector.

**Example** `let val a0 = Arj.createBytes Arj.defaultWriteOptions [{header = Arj.makeEntryHeader "a.txt", data = Byte.stringToBytes "one"}] val ed = openBytes a0 val () = addBytes ed (Arj.makeEntryHeader "b.txt", Byte.stringToBytes "two") val a1 = commitToBytes Arj.defaultWriteOptions ed in Arj.entryCount (Arj.openBytes a1) end = 2`

### <a name="val-committofile"></a>`commitToFile`

```sml
val commitToFile : Arj.write_options -> editor -> string -> unit
```

`commitToFile opts ed outPath` writes the updated archive to `outPath` (leaving the source intact).

### <a name="val-commitatomic"></a>`commitAtomic`

```sml
val commitAtomic : Arj.write_options -> editor -> string -> unit
```

`commitAtomic opts ed targetPath` commits via [`FileIo.withAtomicFile`](../../io/sig/FILE_IO.md#val-withatomicfile) (sibling temp + atomic [`OS.FileSys.rename`](../../basis/sig/OS_FILE_SYS.md#val-rename)).

### <a name="val-appendtofile"></a>`appendToFile`

```sml
val appendToFile : Arj.write_options -> string -> Arj.entry_spec list -> unit
```

`appendToFile opts path additions` appends `additions` in O(new\_bytes) over the trailing EOA marker.

Falls back automatically to [`commitAtomic`](#val-commitatomic) if `ARJ-PROTECT` or `SECURED_FLAG` is present.

---

<sub>Generated by runedoc from lib/arj/arj\_editor\_sig.sml; do not edit.</sub>
