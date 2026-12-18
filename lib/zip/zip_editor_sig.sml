(* Surgical lossless ZIP archive updater.

   Applies transactional additions, replacements, deletions, renames, metadata
   updates, comment edits, and prefix edits to an existing archive while
   copying all untouched, renamed, and metadata-only entries raw with zero
   decompression or recompression.

   Area: Compression and archives *)
signature ZIP_EDITOR =
sig
  (* Mutable transactional edit session over an existing (or empty) archive. *)
  type editor

  (* Planned action for one entry in `plan`. *)
  datatype edit_action =
      KeepRaw of string
    | RenameRaw of {from : string, to : string}
    | UpdateMetaRaw of string
    | Recompress of string
    | Replace of string
    | Add of string
    | Remove of string

  (* Summary of queued edits before committing. *)
  type edit_plan = {
    actions : edit_action list,
    rawCopied : int,
    written : int,
    removed : int,
    commentChanged : bool,
    prefixChanged : bool
  }

  (* Metadata patch for `setMetadata`. *)
  type metadata_patch = {
    mtime : DateTime.instant option,
    unixMode : Word32.word option,
    comment : string option,
    extra : ZipFormat.extra_field list option,
    method : ZipFormat.method option,
    deflateLevel : Deflate.level option,
    encryption : (ZipFormat.encryption * string) option
  }

  (* No-op metadata patch with all fields set to `NONE`. *)
  val emptyMetadataPatch : metadata_patch

  (* `openBytes data` opens an in-memory ZIP archive for surgical editing under `Zip.defaultReadOptions`. *)
  val openBytes : Word8Vector.vector -> editor

  (* `openBytesWith opts data` opens an in-memory ZIP archive for editing under `opts`. *)
  val openBytesWith : Zip.read_options -> Word8Vector.vector -> editor

  (* `openFile path` opens an on-disk ZIP archive for surgical editing under `Zip.defaultReadOptions`. *)
  val openFile : string -> editor

  (* `openFileWith opts path` opens an on-disk ZIP archive for editing under `opts`. *)
  val openFileWith : Zip.read_options -> string -> editor

  (* `openArchive arch` creates an edit session borrowing an already-open `Zip.archive` (does not close `arch`). *)
  val openArchive : Zip.archive -> editor

  (* `close ed` closes the underlying archive if owned by `ed` (idempotent). *)
  val close : editor -> unit

  (* `addBytes ed (hdr, data)` queues adding a new entry with bytes `data`. *)
  val addBytes : editor -> Zip.entry_header * Word8Vector.vector -> unit

  (* `prependStoredRaw ed {name, data, dosTime}` places `name` as entry 0, stored uncompressed with zero extra fields and no Data Descriptor. *)
  val prependStoredRaw : editor -> {name : string, data : Word8Vector.vector, dosTime : DateTime.plain option} -> unit

  (* `addFile ed (hdr, diskPath)` queues adding a new entry streamed from `diskPath`. *)
  val addFile : editor -> Zip.entry_header * string -> unit

  (* `addDirectory ed name` queues adding a directory entry. *)
  val addDirectory : editor -> string -> unit

  (* `addSymlink ed {name, target, mtime}` queues adding a symbolic link entry. *)
  val addSymlink : editor -> {name : string, target : string, mtime : DateTime.instant option} -> unit

  (* `replaceBytes ed (name, data)` queues replacing an existing entry's bytes while preserving its metadata. *)
  val replaceBytes : editor -> string * Word8Vector.vector -> unit

  (* `replaceFile ed (name, diskPath)` queues replacing an existing entry's content streamed from `diskPath`. *)
  val replaceFile : editor -> string * string -> unit

  (* `updateBytes ed (hdr, data)` adds `hdr` or replaces an existing entry only when `hdr` is newer or differs in size, returning `true` iff modified. *)
  val updateBytes : editor -> Zip.entry_header * Word8Vector.vector -> bool

  (* `freshenBytes ed (hdr, data)` replaces an existing entry only when `hdr` is newer or differs in size (no-op if absent), returning `true` iff modified. *)
  val freshenBytes : editor -> Zip.entry_header * Word8Vector.vector -> bool

  (* `remove ed name` queues removing all entries named `name`, returning `true` if any matched. *)
  val remove : editor -> string -> bool

  (* `removeByIndex ed idx` queues removing the original entry at 0-based Central Directory index `idx`. *)
  val removeByIndex : editor -> int -> unit

  (* `removeMatching ed pred` queues removing every original entry satisfying `pred`, returning how many matched. *)
  val removeMatching : editor -> (Zip.entry -> bool) -> int

  (* `rename ed {from, to}` queues renaming entry `from` to `to` (copying compressed payload raw without recompression). *)
  val rename : editor -> {from : string, to : string} -> unit

  (* `stripPaths ed` strips directory prefixes from all non-removed original/replaced entries, returning the count renamed. *)
  val stripPaths : editor -> int

  (* `setMetadata ed (name, patch)` queues updating metadata on entry `name` (raw copy when compression/encryption is unchanged). *)
  val setMetadata : editor -> string * metadata_patch -> unit

  (* `setArchiveComment ed comment` updates the archive-level EOCD comment. *)
  val setArchiveComment : editor -> string -> unit

  (* `setPrefix ed prefix` sets or replaces any prepended SFX prefix bytes. *)
  val setPrefix : editor -> Word8Vector.vector -> unit

  (* `plan ed` returns a non-mutating summary of all queued actions before committing. *)
  val plan : editor -> edit_plan

  (* `commitToBytes opts ed` writes the updated archive into a new byte vector.

     Example: `let val z0 = Zip.createBytes Zip.defaultWriteOptions [{header = Zip.makeEntryHeader "a.txt", data = Byte.stringToBytes "one"}] val ed = openBytes z0 val () = addBytes ed (Zip.makeEntryHeader "b.txt", Byte.stringToBytes "two") val z1 = commitToBytes Zip.defaultWriteOptions ed in Zip.entryCount (Zip.openBytes z1) end = 2` *)
  val commitToBytes : Zip.write_options -> editor -> Word8Vector.vector

  (* `commitToFile opts ed outPath` writes the updated archive to `outPath` (leaving the source intact). *)
  val commitToFile : Zip.write_options -> editor -> string -> unit

  (* `commitAtomic opts ed targetPath` commits via `FileIo.withAtomicFile` (sibling temp + atomic `OS.FileSys.rename`). *)
  val commitAtomic : Zip.write_options -> editor -> string -> unit

  (* `appendToFile opts path additions` appends `additions` in O(new_bytes + CD_size) without copying existing payloads.

     Overwrites starting from the old Central Directory offset and writes the
     updated Central Directory and EOCD record in place. *)
  val appendToFile : Zip.write_options -> string -> Zip.entry_spec list -> unit
end
