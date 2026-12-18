(* Surgical lossless 7z archive updater.

   Applies transactional additions, replacements, updates, freshening,
   deletions, renames, path stripping, metadata patches, and SFX prefix edits
   while copying EVERY untouched folder (both non-solid AND untouched solid
   blocks) raw with zero decompression or recompression, repacking only
   modified solid folders.

   Area: Compression and archives *)
signature SEVEN_ZIP_EDITOR =
sig
  (* Mutable transactional edit session over an existing 7z archive. *)
  type editor

  (* Planned action for one entry in `plan`. *)
  datatype edit_action =
      KeepRaw of string
    | RenameRaw of {from : string, to : string}
    | UpdateMetaRaw of string
    | RepackSolidMember of string
    | Replace of string
    | Add of string
    | Remove of string

  (* Summary of queued edits before committing. *)
  type edit_plan = {
    actions : edit_action list,
    rawCopiedFolders : int,
    repackedFolders : int,
    addedEntries : int,
    removedEntries : int,
    headerOnlyEdit : bool,
    prefixChanged : bool
  }

  (* Metadata patch for `setMetadata`. *)
  type metadata_patch = {
    ctime : DateTime.instant option,
    atime : DateTime.instant option,
    mtime : DateTime.instant option,
    winAttrs : Word32.word option,
    posixMode : Word32.word option
  }

  (* No-op metadata patch with all fields set to `NONE`. *)
  val emptyMetadataPatch : metadata_patch

  (* `openBytes data` opens an in-memory 7z archive for surgical editing under `SevenZip.defaultReadOptions`. *)
  val openBytes : Word8Vector.vector -> editor

  (* `openBytesWith opts data` opens an in-memory 7z archive for editing under `opts`. *)
  val openBytesWith : SevenZip.read_options -> Word8Vector.vector -> editor

  (* `openFile path` opens an on-disk 7z archive for surgical editing under `SevenZip.defaultReadOptions`. *)
  val openFile : string -> editor

  (* `openFileWith opts path` opens an on-disk 7z archive for surgical editing under `opts`. *)
  val openFileWith : SevenZip.read_options -> string -> editor

  (* `openArchive arch` creates an edit session borrowing an already-open `SevenZip.archive` (does not close `arch`). *)
  val openArchive : SevenZip.archive -> editor

  (* `close ed` closes the underlying archive if owned by `ed` (idempotent). *)
  val close : editor -> unit

  (* `addBytes ed (hdr, data)` queues adding a new entry with bytes `data`. *)
  val addBytes : editor -> SevenZip.entry_header * Word8Vector.vector -> unit

  (* `addFile ed (hdr, diskPath)` queues adding a new entry streamed from `diskPath`. *)
  val addFile : editor -> SevenZip.entry_header * string -> unit

  (* `addDirectory ed name` queues adding a directory entry. *)
  val addDirectory : editor -> string -> unit

  (* `addSymlink ed {name, target, mtime}` queues adding a POSIX symlink entry. *)
  val addSymlink : editor -> {name : string, target : string, mtime : DateTime.instant option} -> unit

  (* `addAntiItem ed name` queues adding an incremental `kAnti` deletion marker. *)
  val addAntiItem : editor -> string -> unit

  (* `replaceBytes ed (name, data)` queues replacing an existing entry's payload while preserving metadata. *)
  val replaceBytes : editor -> string * Word8Vector.vector -> unit

  (* `replaceFile ed (name, diskPath)` queues replacing an existing entry streamed from `diskPath`. *)
  val replaceFile : editor -> string * string -> unit

  (* `updateBytes ed (hdr, data)` adds `hdr` if absent or replaces it if newer or different in size/CRC-32 (mirroring `7z u`). *)
  val updateBytes : editor -> SevenZip.entry_header * Word8Vector.vector -> bool

  (* `freshenBytes ed (hdr, data)` replaces an existing entry only if newer or different, never adding new entries. *)
  val freshenBytes : editor -> SevenZip.entry_header * Word8Vector.vector -> bool

  (* `remove ed name` queues removing all entries named `name`, returning `true` if any matched. *)
  val remove : editor -> string -> bool

  (* `removeByIndex ed idx` queues removing original entry `idx` (0-based). *)
  val removeByIndex : editor -> int -> unit

  (* `removeMatching ed pred` queues removing every original entry matching `pred`, returning count removed. *)
  val removeMatching : editor -> (SevenZip.entry -> bool) -> int

  (* `rename ed {from, to}` queues renaming `from` to `to` (zero-recompression header-only update). *)
  val rename : editor -> {from : string, to : string} -> unit

  (* `stripPaths ed` strips directory prefixes from all entries (zero-recompression header-only update). *)
  val stripPaths : editor -> int

  (* `setMetadata ed (name, patch)` queues updating timestamps/attributes on `name` (zero-recompression header-only update). *)
  val setMetadata : editor -> string * metadata_patch -> unit

  (* `setPrefix ed prefix` sets, replaces, or clears (`empty`) any prepended SFX stub bytes. *)
  val setPrefix : editor -> Word8Vector.vector -> unit

  (* `plan ed` returns a non-mutating summary of raw-copied vs repacked folders and queued actions. *)
  val plan : editor -> edit_plan

  (* `commitToBytes opts ed` writes the updated 7z archive into a new byte vector.

     Example: `let val a0 = SevenZip.createBytes SevenZip.defaultWriteOptions [{header = SevenZip.makeEntryHeader "a.txt", data = Byte.stringToBytes "one"}] val ed = openBytes a0 val () = addBytes ed (SevenZip.makeEntryHeader "b.txt", Byte.stringToBytes "two") val a1 = commitToBytes SevenZip.defaultWriteOptions ed in SevenZip.entryCount (SevenZip.openBytes a1) end = 2` *)
  val commitToBytes : SevenZip.write_options -> editor -> Word8Vector.vector

  (* `commitToFile opts ed outPath` writes the updated archive to `outPath` (leaving the source intact). *)
  val commitToFile : SevenZip.write_options -> editor -> string -> unit

  (* `commitAtomic opts ed targetPath` commits via `FileIo.withAtomicFile` (sibling temp + atomic `OS.FileSys.rename`). *)
  val commitAtomic : SevenZip.write_options -> editor -> string -> unit

  (* `appendToFile opts path additions` appends `additions` in O(delta + header) over the footer header.

     Backpatches the 32-byte `SignatureHeader` in place, falling back cleanly to `commitAtomic` if an SFX stub or compressed/encrypted footer is present. *)
  val appendToFile : SevenZip.write_options -> string -> SevenZip.entry_spec list -> unit
end
