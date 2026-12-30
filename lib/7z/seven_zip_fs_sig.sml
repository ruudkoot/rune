(* Single-pass solid-block-aware safe filesystem extraction and deterministic
   directory packing for `lib/7z` built over `ArchiveFs`.

   Enforces Zip-Slip containment, POSIX `S_IFLNK` symlink-jail isolation,
   `AntiItemPolicy` (`AntiIgnore` by default), setuid/setgid stripping,
   overwrite policies, and `SevenZip.limits` quotas.

   Area: Compression and archives *)
signature SEVEN_ZIP_FS =
sig
  (* Policy when an extraction target path already exists on disk (shared with `ArchiveFs`). *)
  datatype overwrite_policy = datatype ArchiveFs.overwrite_policy

  (* Policy for symbolic links encountered during extraction (shared with `ArchiveFs`). *)
  datatype symlink_extract_policy = datatype ArchiveFs.symlink_extract_policy

  (* Policy for symbolic links encountered during directory packing (shared with `ArchiveFs`). *)
  datatype symlink_pack_policy = datatype ArchiveFs.symlink_pack_policy

  (* Policy for 7z incremental `kAnti` deletion marker entries during extraction. *)
  datatype anti_item_policy =
      AntiIgnore
    | AntiReject
    | AntiDeleteSafe

  (* Summary returned by directory extraction routines (shared with `ArchiveFs`). *)
  type extract_report = ArchiveFs.extract_report

  (* Options for extracting a 7z archive to a directory. *)
  type extract_options = {
    readOptions : SevenZip.read_options,
    overwrite : overwrite_policy,
    symlinks : symlink_extract_policy,
    antiItems : anti_item_policy,
    restoreTimestamps : bool,
    restorePermissions : bool,
    stripSpecialModeBits : bool,
    filter : (SevenZip.entry -> bool) option
  }

  (* Safe default extraction options: `FailIfExists`, `SymlinkReject`, `AntiIgnore`, timestamps restored, special mode bits stripped. *)
  val defaultExtractOptions : extract_options

  (* Options for recursively packing a directory into a 7z archive. *)
  type pack_options = {
    writeOptions : SevenZip.write_options,
    symlinks : symlink_pack_policy,
    includeEmptyDirs : bool,
    filter : (string -> bool) option
  }

  (* Default pack options: `SevenZip.defaultWriteOptions`, `PackFollow`, empty dirs included. *)
  val defaultPackOptions : pack_options

  (* `extractToDir opts {archive, destDir}` safely extracts `archive` into `destDir` in a single pass per solid folder. *)
  val extractToDir : extract_options -> {archive : SevenZip.archive, destDir : string} -> extract_report

  (* `extractFileToDir opts {path, destDir}` opens `path` (or split .7z.001 volumes), extracts safely to `destDir`, and closes cleanly. *)
  val extractFileToDir : extract_options -> {path : string, destDir : string} -> extract_report

  (* `packDir opts {sourceDir, outPath}` deterministically packs `sourceDir` into `outPath`. *)
  val packDir : pack_options -> {sourceDir : string, outPath : string} -> unit

  (* `packPaths opts {items, outPath}` packs explicit `(archiveName, diskPath)` pairs into `outPath`. *)
  val packPaths : pack_options -> {items : (string * string) list, outPath : string} -> unit
end
