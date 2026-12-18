(* Safe filesystem extraction and deterministic directory packing for `lib/arj`
   built over `ArchiveFs`.

   Enforces Zip-Slip containment, symlink-jail isolation, hardlink-jail
   isolation (`'U'` `UXSB_HLNK`), special-device rejection (`UXSB_BLK` /
   `UXSB_CHR` / `UXSB_FIFO`), setuid/setgid stripping, overwrite policies,
   and `Arj.limits` quotas throughout.

   Area: Compression and archives *)
signature ARJ_FS =
sig
  (* Policy when an extraction target path already exists on disk (shared with `ArchiveFs`). *)
  datatype overwrite_policy = datatype ArchiveFs.overwrite_policy

  (* Policy for symbolic links encountered during extraction (shared with `ArchiveFs`). *)
  datatype symlink_extract_policy = datatype ArchiveFs.symlink_extract_policy

  (* Policy for symbolic links encountered during directory packing (shared with `ArchiveFs`). *)
  datatype symlink_pack_policy = datatype ArchiveFs.symlink_pack_policy

  (* Summary returned by directory extraction routines (shared with `ArchiveFs`). *)
  type extract_report = ArchiveFs.extract_report

  (* Policy for ARJ `'U'` UNIX hardlinks (`UXSB_HLNK`) encountered during extraction (shared with `ArchiveFs`). *)
  datatype hardlink_extract_policy = datatype ArchiveFs.hardlink_extract_policy

  (* Policy for ARJ `'U'` UNIX FIFOs and block/char device nodes encountered during extraction (shared with `ArchiveFs`). *)
  datatype special_device_policy = datatype ArchiveFs.special_file_policy

  (* Options for extracting an ARJ archive to a directory. *)
  type extract_options = {
    readOptions : Arj.read_options,
    overwrite : overwrite_policy,
    symlinks : symlink_extract_policy,
    hardlinks : hardlink_extract_policy,
    specialDevices : special_device_policy,
    restoreTimestamps : bool,
    restorePermissions : bool,
    stripSpecialModeBits : bool,
    password : string option,
    chapter : int option,
    filter : (Arj.entry -> bool) option
  }

  (* Safe default extraction options: `FailIfExists`, `SymlinkReject`, `HardlinkReject`, `SpecialReject`, timestamps restored, special mode bits stripped. *)
  val defaultExtractOptions : extract_options

  (* Options for recursively packing a directory into an ARJ archive. *)
  type pack_options = {
    writeOptions : Arj.write_options,
    symlinks : symlink_pack_policy,
    includeEmptyDirs : bool,
    filter : (string -> bool) option
  }

  (* Default pack options: `Arj.defaultWriteOptions`, `PackFollow`, empty dirs included. *)
  val defaultPackOptions : pack_options

  (* `extractToDir opts {archive, destDir}` safely extracts `archive` into `destDir`. *)
  val extractToDir : extract_options -> {archive : Arj.archive, destDir : string} -> extract_report

  (* `extractFileToDir opts {arjPath, destDir}` opens `arjPath`, extracts safely to `destDir`, and closes it. *)
  val extractFileToDir : extract_options -> {arjPath : string, destDir : string} -> extract_report

  (* `extractVolumesToDir opts {firstVolumePath, destDir}` extracts a multi-volume ARJ archive into `destDir`.

     Discovers and opens consecutive sibling volumes starting from `firstVolumePath` and closes them on completion. *)
  val extractVolumesToDir : extract_options -> {firstVolumePath : string, destDir : string} -> extract_report

  (* `packDir opts {sourceDir, outArjPath}` deterministically packs `sourceDir` into `outArjPath` in O(1) memory. *)
  val packDir : pack_options -> {sourceDir : string, outArjPath : string} -> unit

  (* `packPaths opts {items, outArjPath}` packs explicit `(archiveName, diskPath)` pairs into `outArjPath`. *)
  val packPaths : pack_options -> {items : (string * string) list, outArjPath : string} -> unit
end
