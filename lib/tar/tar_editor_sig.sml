(* Surgical lossless TAR archive updater.

   Applies transactional additions, replacements, updates, freshening,
   deletions, renames, path stripping, metadata & PAX record patches, dialect
   conversion, and outer recompression while streaming untouched entries raw,
   committing crash-atomically, and supporting O(delta) append onto
   uncompressed `.tar` files.

   Area: Compression and archives *)
signature TAR_EDITOR =
sig
  (* Mutable transactional edit session over an existing TAR archive. *)
  type editor

  (* Planned action for one entry in `plan`. *)
  datatype edit_action =
      KeepRaw of string
    | RenameRaw of {from : string, to : string}
    | UpdateMetaRaw of string
    | Replace of string
    | Add of string
    | Remove of string

  (* Summary of queued edits before committing. *)
  type edit_plan = {
    actions : edit_action list,
    rawCopied : int,
    written : int,
    removed : int
  }

  (* Metadata patch for `setMetadata`. *)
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

  (* No-op metadata patch with all fields set to `NONE`. *)
  val emptyMetadataPatch : metadata_patch

  (* `openBytes data` opens an in-memory tarball for surgical editing under `Tar.defaultReadOptions`. *)
  val openBytes : Word8Vector.vector -> editor

  (* `openBytesWith opts data` opens an in-memory tarball for editing under `opts`. *)
  val openBytesWith : Tar.read_options -> Word8Vector.vector -> editor

  (* `openFile path` opens an on-disk tarball for surgical editing under `Tar.defaultReadOptions`. *)
  val openFile : string -> editor

  (* `openFileWith opts path` opens an on-disk tarball for editing under `opts`. *)
  val openFileWith : Tar.read_options -> string -> editor

  (* `openArchive arch` creates an edit session borrowing an already-open `Tar.archive` (does not close `arch`). *)
  val openArchive : Tar.archive -> editor

  (* `close ed` closes the underlying archive if owned by `ed` (idempotent). *)
  val close : editor -> unit

  (* `addBytes ed (hdr, data)` queues adding a new entry with bytes `data`. *)
  val addBytes : editor -> Tar.entry_header * Word8Vector.vector -> unit

  (* `addFile ed (hdr, diskPath)` queues adding a new entry streamed from `diskPath`. *)
  val addFile : editor -> Tar.entry_header * string -> unit

  (* `addDirectory ed name` queues adding a directory entry. *)
  val addDirectory : editor -> string -> unit

  (* `addSymlink ed {name, target, mtime}` queues adding a symbolic link entry. *)
  val addSymlink : editor -> {name : string, target : string, mtime : DateTime.instant option} -> unit

  (* `addHardlink ed {name, target}` queues adding a hard link entry. *)
  val addHardlink : editor -> {name : string, target : string} -> unit

  (* `replaceBytes ed (name, data)` queues replacing an existing entry's payload while preserving metadata. *)
  val replaceBytes : editor -> string * Word8Vector.vector -> unit

  (* `replaceFile ed (name, diskPath)` queues replacing an existing entry streamed from `diskPath`. *)
  val replaceFile : editor -> string * string -> unit

  (* `updateBytes ed (hdr, data)` adds `hdr` if absent or replaces it if newer or different in size (mirroring `tar -u`). *)
  val updateBytes : editor -> Tar.entry_header * Word8Vector.vector -> bool

  (* `freshenBytes ed (hdr, data)` replaces an existing entry only if newer or different in size, never adding new entries. *)
  val freshenBytes : editor -> Tar.entry_header * Word8Vector.vector -> bool

  (* `remove ed name` queues removing all entries named `name`, returning `true` if any matched. *)
  val remove : editor -> string -> bool

  (* `removeByIndex ed idx` queues removing original entry `idx` (0-based). *)
  val removeByIndex : editor -> int -> unit

  (* `removeMatching ed pred` queues removing every original entry matching `pred`, returning count removed. *)
  val removeMatching : editor -> (Tar.entry -> bool) -> int

  (* `rename ed {from, to}` queues renaming `from` to `to` (streaming payload raw). *)
  val rename : editor -> {from : string, to : string} -> unit

  (* `stripPaths ed` strips directory prefixes from all entries. *)
  val stripPaths : editor -> int

  (* `setMetadata ed (name, patch)` queues updating timestamps, permissions, ownership, xattrs, or PAX records on `name`. *)
  val setMetadata : editor -> string * metadata_patch -> unit

  (* `plan ed` returns a non-mutating summary of all queued edits. *)
  val plan : editor -> edit_plan

  (* `commitToBytes opts ed` writes the updated tarball into a new byte vector.

     Example: `let val a0 = Tar.createBytes Tar.defaultWriteOptions [{header = Tar.makeEntryHeader "a.txt", data = Byte.stringToBytes "one"}] val ed = openBytes a0 val () = addBytes ed (Tar.makeEntryHeader "b.txt", Byte.stringToBytes "two") val a1 = commitToBytes Tar.defaultWriteOptions ed in Tar.entryCount (Tar.openBytes a1) end = 2` *)
  val commitToBytes : Tar.write_options -> editor -> Word8Vector.vector

  (* `commitToFile opts ed outPath` writes the updated tarball to `outPath` (leaving source intact). *)
  val commitToFile : Tar.write_options -> editor -> string -> unit

  (* `commitAtomic opts ed targetPath` commits via `FileIo.withAtomicFile` (sibling temp + atomic `OS.FileSys.rename`). *)
  val commitAtomic : Tar.write_options -> editor -> string -> unit

  (* `appendToFile opts path additions` appends `additions` in O(delta) over the trailing zero EOA blocks of an uncompressed `.tar`.

     Falls back cleanly to `commitAtomic` for compressed tarballs or archives with global PAX headers. *)
  val appendToFile : Tar.write_options -> string -> Tar.entry_spec list -> unit
end
