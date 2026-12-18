(* Surgical lossless LHA archive updater.

   Applies transactional additions, replacements, updates, freshening,
   deletions, renames, path stripping, metadata patches, header-level
   conversion (Levels 0-3), and SFX prefix edits while copying all untouched,
   renamed, metadata-only, and level-converted entries raw with zero
   decompression or recompression.

   Area: Compression and archives *)
signature LHA_EDITOR =
sig
  (* Mutable transactional edit session over an existing LHA archive. *)
  type editor

  (* Planned action for one entry in `plan`. *)
  datatype edit_action =
      KeepRaw of string
    | RenameRaw of {from : string, to : string}
    | UpdateMetaRaw of string
    | ConvertLevelRaw of {name : string, toLevel : LhaFormat.header_level}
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
    prefixChanged : bool
  }

  (* Metadata patch for `setMetadata`. *)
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

  (* No-op metadata patch with all fields set to `NONE`. *)
  val emptyMetadataPatch : metadata_patch

  (* `openBytes data` opens an in-memory LHA archive for surgical editing under `Lha.defaultReadOptions`. *)
  val openBytes : Word8Vector.vector -> editor

  (* `openBytesWith opts data` opens an in-memory LHA archive for editing under `opts`. *)
  val openBytesWith : Lha.read_options -> Word8Vector.vector -> editor

  (* `openFile path` opens an on-disk LHA archive for surgical editing under `Lha.defaultReadOptions`. *)
  val openFile : string -> editor

  (* `openFileWith opts path` opens an on-disk LHA archive for editing under `opts`. *)
  val openFileWith : Lha.read_options -> string -> editor

  (* `openArchive arch` creates an edit session borrowing an already-open `Lha.archive` (does not close `arch`). *)
  val openArchive : Lha.archive -> editor

  (* `close ed` closes the underlying archive if owned by `ed` (idempotent). *)
  val close : editor -> unit

  (* `addBytes ed (hdr, data)` queues adding a new entry with bytes `data`. *)
  val addBytes : editor -> Lha.entry_header * Word8Vector.vector -> unit

  (* `addFile ed (hdr, diskPath)` queues adding a new entry streamed from `diskPath`. *)
  val addFile : editor -> Lha.entry_header * string -> unit

  (* `addDirectory ed name` queues adding an `-lhd-` directory entry. *)
  val addDirectory : editor -> string -> unit

  (* `addSymlink ed {name, target, mtime}` queues adding a Unix `-lhd-` symlink entry. *)
  val addSymlink : editor -> {name : string, target : string, mtime : DateTime.instant option} -> unit

  (* `replaceBytes ed (name, data)` queues replacing an existing entry's payload while preserving metadata. *)
  val replaceBytes : editor -> string * Word8Vector.vector -> unit

  (* `replaceFile ed (name, diskPath)` queues replacing an existing entry streamed from `diskPath`. *)
  val replaceFile : editor -> string * string -> unit

  (* `updateBytes ed (hdr, data)` adds `hdr` if absent or replaces it if newer or different in size/CRC-16 (mirroring `lha u`). *)
  val updateBytes : editor -> Lha.entry_header * Word8Vector.vector -> bool

  (* `freshenBytes ed (hdr, data)` replaces an existing entry only if newer or different, never adding new entries (mirroring `lha f`). *)
  val freshenBytes : editor -> Lha.entry_header * Word8Vector.vector -> bool

  (* `remove ed name` queues removing all entries named `name`, returning `true` if any matched. *)
  val remove : editor -> string -> bool

  (* `removeByIndex ed idx` queues removing original entry `idx` (0-based). *)
  val removeByIndex : editor -> int -> unit

  (* `removeMatching ed pred` queues removing every original entry matching `pred`, returning count removed. *)
  val removeMatching : editor -> (Lha.entry -> bool) -> int

  (* `rename ed {from, to}` queues renaming `from` to `to` (zero-recompression raw copy). *)
  val rename : editor -> {from : string, to : string} -> unit

  (* `stripPaths ed` strips directory prefixes from all entries (zero-recompression raw copy). *)
  val stripPaths : editor -> int

  (* `setMetadata ed (name, patch)` queues updating metadata on `name` (raw copy when compression method is unchanged). *)
  val setMetadata : editor -> string * metadata_patch -> unit

  (* `convertHeaderLevel ed level` converts all kept entries to header `level` (`Level0`..`Level3`) without decompressing or recompressing payloads. *)
  val convertHeaderLevel : editor -> LhaFormat.header_level -> unit

  (* `setPrefix ed prefix` sets, replaces, or clears (`empty`) any prepended SFX stub bytes. *)
  val setPrefix : editor -> Word8Vector.vector -> unit

  (* `plan ed` returns a non-mutating summary of all queued actions before committing. *)
  val plan : editor -> edit_plan

  (* `commitToBytes opts ed` writes the updated LHA archive into a new byte vector.

     Example: `let val a0 = Lha.createBytes Lha.defaultWriteOptions [{header = Lha.makeEntryHeader "a.txt", data = Byte.stringToBytes "one"}] val ed = openBytes a0 val () = addBytes ed (Lha.makeEntryHeader "b.txt", Byte.stringToBytes "two") val a1 = commitToBytes Lha.defaultWriteOptions ed in Lha.entryCount (Lha.openBytes a1) end = 2` *)
  val commitToBytes : Lha.write_options -> editor -> Word8Vector.vector

  (* `commitToFile opts ed outPath` writes the updated archive to `outPath` (leaving the source intact). *)
  val commitToFile : Lha.write_options -> editor -> string -> unit

  (* `commitAtomic opts ed targetPath` commits via `FileIo.withAtomicFile` (sibling temp + atomic `OS.FileSys.rename`). *)
  val commitAtomic : Lha.write_options -> editor -> string -> unit

  (* `appendToFile opts path additions` appends `additions` in O(new_bytes) directly over the trailing `0x00` EOA byte.

     Falls back to `commitAtomic` if trailing junk exists after the end-of-archive marker. *)
  val appendToFile : Lha.write_options -> string -> Lha.entry_spec list -> unit
end
