(* Hardened filesystem extraction and sorted directory packing for `lib/tar`.

   Built over `ArchiveFs` with O(1)-memory streaming pipe extraction and PEP
   706 / CVE-2007-4559 defenses: Zip-Slip containment (safely handling
   `"."`/`"./"` root entries), symlink-jail and hardlink-jail isolation,
   device/FIFO rejection, setuid/setgid stripping, and `Tar.limits` quotas
   across regular files and expanded sparse holes.

   Area: Compression *)
signature TAR_FS =
sig
  (* Policy when an extraction target path already exists on disk (shared with `ArchiveFs`). *)
  datatype overwrite_policy = datatype ArchiveFs.overwrite_policy

  (* Policy for symbolic links encountered during extraction (shared with `ArchiveFs`). *)
  datatype symlink_extract_policy = datatype ArchiveFs.symlink_extract_policy

  (* Policy for symbolic links encountered during directory packing (shared with `ArchiveFs`). *)
  datatype symlink_pack_policy = datatype ArchiveFs.symlink_pack_policy

  (* Policy for hard links (`TypeHardlink`) encountered during extraction. *)
  datatype hardlink_extract_policy =
      HardlinkReject
    | HardlinkIgnore
    | HardlinkExtractSafe

  (* Policy for device nodes and FIFOs (`TypeCharDev`, `TypeBlockDev`, `TypeFifo`) during extraction. *)
  datatype special_file_policy =
      SpecialReject
    | SpecialIgnore

  (* Summary returned by TAR directory extraction routines. *)
  type extract_report = {
    filesExtracted : int,
    dirsCreated : int,
    symlinksCreated : int,
    hardlinksCreated : int,
    entriesSkipped : int,
    bytesWritten : IntInf.int
  }

  (* Options for extracting a tarball to a directory. *)
  type extract_options = {
    readOptions : Tar.read_options,
    overwrite : overwrite_policy,
    symlinks : symlink_extract_policy,
    hardlinks : hardlink_extract_policy,
    specialFiles : special_file_policy,
    restoreTimestamps : bool,
    restorePermissions : bool,
    stripSpecialModeBits : bool,
    filter : (TarFormat.header -> bool) option
  }

  (* Safe default extraction options: `FailIfExists`, `SymlinkReject`, `HardlinkReject`, `SpecialReject`, special mode bits stripped. *)
  val defaultExtractOptions : extract_options

  (* Options for recursively packing a directory into a tarball. *)
  type pack_options = {
    writeOptions : Tar.write_options,
    symlinks : symlink_pack_policy,
    includeEmptyDirs : bool,
    detectHardlinks : bool,
    filter : (string -> bool) option
  }

  (* Default pack options: `Tar.defaultWriteOptions`, `PackFollow`, empty dirs included, hardlink detection enabled. *)
  val defaultPackOptions : pack_options

  (* `extractToDir opts {archive, destDir}` safely extracts `archive` into `destDir`. *)
  val extractToDir : extract_options -> {archive : Tar.archive, destDir : string} -> extract_report

  (* `extractStreamToDir opts {reader, destDir}` safely extracts a streaming `TarStream.reader` directly to `destDir` in O(1) memory. *)
  val extractStreamToDir : extract_options -> {reader : TarStream.reader, destDir : string} -> extract_report

  (* `extractFileToDir opts {path, destDir}` streams and safely extracts on-disk tarball `path` directly to `destDir`. *)
  val extractFileToDir : extract_options -> {path : string, destDir : string} -> extract_report

  (* `packDir opts {sourceDir, outPath}` deterministically packs `sourceDir` into `outPath` in O(1) memory. *)
  val packDir : pack_options -> {sourceDir : string, outPath : string} -> unit

  (* `packPaths opts {items, outPath}` packs explicit `(archiveName, diskPath)` pairs into `outPath`. *)
  val packPaths : pack_options -> {items : (string * string) list, outPath : string} -> unit
end
