(* Safe filesystem extraction and deterministic directory packing for `lib/lha`
   built over `ArchiveFs`.

   Enforces Zip-Slip containment (after Shift_JIS decoding and `0xFF` path
   splitting), symlink-jail isolation on `-lhd-` `S_IFLNK` symlinks,
   setuid/setgid stripping, overwrite policies, and `Lha.limits` quotas.

   Area: Compression and archives *)
signature LHA_FS =
sig
  (* Policy when an extraction target already exists on disk (shared with `ArchiveFs`). *)
  datatype overwrite_policy = datatype ArchiveFs.overwrite_policy

  (* Policy for symbolic links encountered during extraction (shared with `ArchiveFs`). *)
  datatype symlink_extract_policy = datatype ArchiveFs.symlink_extract_policy

  (* Policy for symbolic links encountered during directory packing (shared with `ArchiveFs`). *)
  datatype symlink_pack_policy = datatype ArchiveFs.symlink_pack_policy

  (* Summary returned by directory extraction routines (shared with `ArchiveFs`). *)
  type extract_report = ArchiveFs.extract_report

  (* Options for extracting an LHA archive to a directory. *)
  type extract_options = {
    readOptions : Lha.read_options,
    overwrite : overwrite_policy,
    symlinks : symlink_extract_policy,
    restoreTimestamps : bool,
    restorePermissions : bool,
    stripSpecialModeBits : bool,
    filter : (Lha.entry -> bool) option
  }

  (* Safe default extraction options: `FailIfExists`, `SymlinkReject`, timestamps restored, special mode bits stripped. *)
  val defaultExtractOptions : extract_options

  (* Options for recursively packing a directory into an LHA archive. *)
  type pack_options = {
    writeOptions : Lha.write_options,
    symlinks : symlink_pack_policy,
    includeEmptyDirs : bool,
    filter : (string -> bool) option
  }

  (* Default pack options: `Lha.defaultWriteOptions`, `PackFollow`, empty dirs included. *)
  val defaultPackOptions : pack_options

  (* `extractToDir opts {archive, destDir}` safely extracts `archive` into `destDir`. *)
  val extractToDir : extract_options -> {archive : Lha.archive, destDir : string} -> extract_report

  (* `extractFileToDir opts {lhaPath, destDir}` opens `lhaPath`, extracts safely to `destDir`, and closes it. *)
  val extractFileToDir : extract_options -> {lhaPath : string, destDir : string} -> extract_report

  (* `packDir opts {sourceDir, outLhaPath}` deterministically packs `sourceDir` into `outLhaPath` in O(1) memory. *)
  val packDir : pack_options -> {sourceDir : string, outLhaPath : string} -> unit

  (* `packPaths opts {items, outLhaPath}` packs explicit `(archiveName, diskPath)` pairs into `outLhaPath`. *)
  val packPaths : pack_options -> {items : (string * string) list, outLhaPath : string} -> unit
end
