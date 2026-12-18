(* Surgical lossless ARJ archive updater.

   Applies transactional additions, replacements, updates, freshening,
   deletions, renames, path stripping, metadata updates, raw garble/ungarble,
   chapter operations, comment/prefix edits, and ARJ-PROTECT updates while
   copying all untouched, renamed, metadata-only, and re-garbled entries raw
   with zero decompression or recompression.

   Area: Compression and archives *)
signature ARJ_EDITOR =
sig
  (* Mutable transactional edit session over an existing (or empty) ARJ archive. *)
  type editor

  (* Planned action for one entry in `plan`. *)
  datatype edit_action =
      KeepRaw of string
    | RenameRaw of {from : string, to : string}
    | UpdateMetaRaw of string
    | ReEncryptRaw of string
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
    prefixChanged : bool,
    securityEnvelopeCleared : bool,
    newChapter : int option
  }

  (* Metadata patch for `setMetadata`. *)
  type metadata_patch = {
    mtime : DateTime.instant option,
    atime : DateTime.instant option,
    ctime : DateTime.instant option,
    fileMode : Word32.word option,
    comment : string option,
    extendedHeaders : ArjFormat.ext_header list option,
    method : ArjFormat.method option
  }

  (* No-op metadata patch with all fields set to `NONE`. *)
  val emptyMetadataPatch : metadata_patch

  (* `openBytes data` opens an in-memory ARJ archive for surgical editing under `Arj.defaultReadOptions`. *)
  val openBytes : Word8Vector.vector -> editor

  (* `openBytesWith opts data` opens an in-memory ARJ archive for editing under `opts`. *)
  val openBytesWith : Arj.read_options -> Word8Vector.vector -> editor

  (* `openFile path` opens an on-disk ARJ archive for surgical editing under `Arj.defaultReadOptions`. *)
  val openFile : string -> editor

  (* `openFileWith opts path` opens an on-disk ARJ archive for editing under `opts`. *)
  val openFileWith : Arj.read_options -> string -> editor

  (* `openArchive arch` creates an edit session borrowing an already-open `Arj.archive` (does not close `arch`). *)
  val openArchive : Arj.archive -> editor

  (* `close ed` closes the underlying archive if owned by `ed` (idempotent). *)
  val close : editor -> unit

  (* `addBytes ed (hdr, data)` queues adding a new entry with bytes `data`. *)
  val addBytes : editor -> Arj.entry_header * Word8Vector.vector -> unit

  (* `addFile ed (hdr, diskPath)` queues adding a new entry streamed from `diskPath`. *)
  val addFile : editor -> Arj.entry_header * string -> unit

  (* `addDirectory ed name` queues adding a directory entry. *)
  val addDirectory : editor -> string -> unit

  (* `addSymlink ed {name, target, mtime}` queues adding a UNIX symlink entry. *)
  val addSymlink : editor -> {name : string, target : string, mtime : DateTime.instant option} -> unit

  (* `replaceBytes ed (name, data)` queues replacing an existing entry's payload while preserving metadata. *)
  val replaceBytes : editor -> string * Word8Vector.vector -> unit

  (* `replaceFile ed (name, diskPath)` queues replacing an existing entry streamed from `diskPath`. *)
  val replaceFile : editor -> string * string -> unit

  (* `updateBytes ed (hdr, data)` adds `hdr` if absent or replaces it if newer or different in size/CRC (mirroring `arj u`). *)
  val updateBytes : editor -> Arj.entry_header * Word8Vector.vector -> bool

  (* `freshenBytes ed (hdr, data)` replaces an existing entry only if newer or different, never adding new entries (mirroring `arj f`). *)
  val freshenBytes : editor -> Arj.entry_header * Word8Vector.vector -> bool

  (* `remove ed name` queues removing all entries named `name`, returning `true` if any matched. *)
  val remove : editor -> string -> bool

  (* `removeByIndex ed idx` queues removing original entry `idx` (0-based). *)
  val removeByIndex : editor -> int -> unit

  (* `removeMatching ed pred` queues removing every original entry matching `pred`, returning count removed. *)
  val removeMatching : editor -> (Arj.entry -> bool) -> int

  (* `rename ed {from, to}` queues renaming `from` to `to` (zero-recompression raw copy). *)
  val rename : editor -> {from : string, to : string} -> unit

  (* `stripPaths ed` strips directory prefixes from all entries (mirroring `arj r`, zero-recompression raw copy). *)
  val stripPaths : editor -> int

  (* `setMetadata ed (name, patch)` queues updating metadata on `name` (raw copy when compression method is unchanged). *)
  val setMetadata : editor -> string * metadata_patch -> unit

  (* `setEncryption ed {name, oldPassword, newEncryption}` encrypts, decrypts, or re-encrypts `name`'s raw compressed bytes without decompressing (mirroring `arj g`). *)
  val setEncryption : editor -> {
    name : string,
    oldPassword : string option,
    newEncryption : (ArjFormat.encryption * string) option
  } -> unit

  (* `setArchiveComment ed comment` updates the Main Header archive comment. *)
  val setArchiveComment : editor -> string -> unit

  (* `setArchiveName ed name` updates the Main Header archive filename. *)
  val setArchiveName : editor -> string -> unit

  (* `setPrefix ed prefix` sets, replaces, or clears (`empty`) any prepended SFX prefix bytes. *)
  val setPrefix : editor -> Word8Vector.vector -> unit

  (* `setProtectionFactor ed factorOpt` attaches/updates (`SOME 1..10`) or strips (`NONE`) an embedded `ARJ-PROTECT` trailer on commit. *)
  val setProtectionFactor : editor -> int option -> unit

  (* `commitAsNewChapter ed` marks this edit session to append a new ARJ 2.50+ chapter (`arj ac` semantics) rather than deleting prior versions. *)
  val commitAsNewChapter : editor -> unit

  (* `deleteChapter ed chap` queues removing chapter `chap` and any entries belonging exclusively to it (`arj dc` semantics). *)
  val deleteChapter : editor -> int -> unit

  (* `plan ed` returns a non-mutating summary of all queued actions before committing. *)
  val plan : editor -> edit_plan

  (* `commitToBytes opts ed` writes the updated ARJ archive into a new byte vector.

     Example: `let val a0 = Arj.createBytes Arj.defaultWriteOptions [{header = Arj.makeEntryHeader "a.txt", data = Byte.stringToBytes "one"}] val ed = openBytes a0 val () = addBytes ed (Arj.makeEntryHeader "b.txt", Byte.stringToBytes "two") val a1 = commitToBytes Arj.defaultWriteOptions ed in Arj.entryCount (Arj.openBytes a1) end = 2` *)
  val commitToBytes : Arj.write_options -> editor -> Word8Vector.vector

  (* `commitToFile opts ed outPath` writes the updated archive to `outPath` (leaving the source intact). *)
  val commitToFile : Arj.write_options -> editor -> string -> unit

  (* `commitAtomic opts ed targetPath` commits via `FileIo.withAtomicFile` (sibling temp + atomic `OS.FileSys.rename`). *)
  val commitAtomic : Arj.write_options -> editor -> string -> unit

  (* `appendToFile opts path additions` appends `additions` in O(new_bytes) over the trailing EOA marker.

     Falls back automatically to `commitAtomic` if `ARJ-PROTECT` or `SECURED_FLAG` is present. *)
  val appendToFile : Arj.write_options -> string -> Arj.entry_spec list -> unit
end
