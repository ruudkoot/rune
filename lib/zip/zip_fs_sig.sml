(* Safe filesystem extraction and deterministic directory archiving for `lib/zip`.

   Enforces Zip-Slip path containment, symlink-jail isolation, setuid/setgid
   stripping, overwrite policies, and `Zip.limits` quotas throughout.

   Area: Compression *)
signature ZIP_FS =
sig
  (* Policy when an extraction target path already exists on disk. *)
  datatype overwrite_policy =
      FailIfExists
    | Overwrite
    | SkipExisting

  (* Policy for symbolic links encountered during extraction. *)
  datatype symlink_extract_policy =
      SymlinkReject
    | SymlinkIgnore
    | SymlinkExtractSafe

  (* Policy for symbolic links encountered during directory packing. *)
  datatype symlink_pack_policy =
      PackFollow
    | PackStoreLink
    | PackSkip

  (* Options for extracting an archive to a directory. *)
  type extract_options = {
    readOptions : Zip.read_options,
    overwrite : overwrite_policy,
    symlinks : symlink_extract_policy,
    restoreTimestamps : bool,
    restorePermissions : bool,
    stripSpecialModeBits : bool,
    password : string option,
    filter : (Zip.entry -> bool) option
  }

  (* Safe default extraction options: `FailIfExists`, `SymlinkReject`, timestamps restored, special mode bits stripped. *)
  val defaultExtractOptions : extract_options

  (* Summary returned by `extractToDir`. *)
  type extract_report = {
    filesExtracted : int,
    dirsCreated : int,
    symlinksCreated : int,
    entriesSkipped : int,
    bytesWritten : IntInf.int
  }

  (* Options for recursively packing a directory into a ZIP archive. *)
  type pack_options = {
    writeOptions : Zip.write_options,
    symlinks : symlink_pack_policy,
    includeEmptyDirs : bool,
    filter : (string -> bool) option
  }

  (* Default pack options: `Zip.defaultWriteOptions`, `PackFollow`, empty dirs included. *)
  val defaultPackOptions : pack_options

  (* `extractToDir opts {archive, destDir}` safely extracts `archive` into `destDir`. *)
  val extractToDir : extract_options -> {archive : Zip.archive, destDir : string} -> extract_report

  (* `extractFileToDir opts {zipPath, destDir}` opens `zipPath`, extracts safely to `destDir`, and closes it. *)
  val extractFileToDir : extract_options -> {zipPath : string, destDir : string} -> extract_report

  (* `packDir opts {sourceDir, outZipPath}` deterministically packs `sourceDir` into `outZipPath` in O(1) memory. *)
  val packDir : pack_options -> {sourceDir : string, outZipPath : string} -> unit

  (* `packPaths opts {items, outZipPath}` packs explicit `(archiveName, diskPath)` pairs into `outZipPath`. *)
  val packPaths : pack_options -> {items : (string * string) list, outZipPath : string} -> unit
end
