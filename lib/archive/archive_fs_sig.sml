(* Safe filesystem extraction and deterministic directory traversal primitives
   shared across Rune archive libraries.

   Area: Compression and archives *)
signature ARCHIVE_FS =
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

  (* Policy for hard links encountered during extraction. *)
  datatype hardlink_extract_policy =
      HardlinkReject
    | HardlinkIgnore
    | HardlinkExtractSafe

  (* Policy for device nodes, FIFOs, and special files encountered during extraction. *)
  datatype special_file_policy =
      SpecialReject
    | SpecialIgnore

  (* Policy for symbolic links encountered during directory packing. *)
  datatype symlink_pack_policy =
      PackFollow
    | PackStoreLink
    | PackSkip

  (* Severity of an archive validation finding shared across archive formats. *)
  datatype issue_severity =
      SeverityError
    | SeverityWarning

  (* Summary returned by directory extraction routines. *)
  type extract_report = {
    filesExtracted : int,
    dirsCreated : int,
    symlinksCreated : int,
    hardlinksCreated : int,
    entriesSkipped : int,
    bytesWritten : IntInf.int
  }

  (* Failure categories reported by `mkdirsSafe` via caller error callbacks. *)
  datatype fs_error =
      EscapedRoot of string
    | SymlinkTraversal of string
    | BlockedByFile of string

  (* Failure categories reported by `checkExisting` via caller error callbacks. *)
  datatype existing_error =
      TargetExists of string
    | ExistingSymlink of string
    | CannotOverwriteDirectory of string

  (* Decision returned by `checkExisting` for an extraction target path. *)
  datatype existing_action =
      Proceed
    | Skip

  (* Failure categories reported by `createHardlinkSafe` via caller error callbacks. *)
  datatype hardlink_error =
      UnsafeTargetPath of ArchivePath.path_issue * string
    | MissingTarget of string
    | SymlinkTarget of string
    | DirectoryTarget of string
    | EscapedTarget of string
    | HardlinkFsError of fs_error
    | HardlinkExistingError of existing_error

  (* Failure categories reported by `createSymlinkSafe` via caller error callbacks. *)
  datatype symlink_error =
      UnsafeLinkTarget of string
    | SymlinkFsError of fs_error
    | SymlinkExistingError of existing_error

  (* Platform-neutral filesystem metadata snapshot returned by `statMeta` / `lstatMeta`. *)
  type stat_meta = {
    size : IntInf.int,
    mode : Word32.word,
    mtime : DateTime.instant,
    isDir : bool,
    isLink : bool
  }

  (* `pathExists path` is `true` if `path` exists as a regular file, directory, or symlink (including dangling symlinks). *)
  val pathExists : string -> bool

  (* `isContained {rootReal, canonicalPath}` checks whether `canonicalPath` equals `rootReal` or lies strictly beneath `rootReal` (handling `rootReal = "/"` safely).

     Example: `isContained {rootReal = "/", canonicalPath = "/tmp/a"} andalso not (isContained {rootReal = "/tmp/a", canonicalPath = "/tmp/ab"})` *)
  val isContained : {rootReal : string, canonicalPath : string} -> bool

  (* `ensureDestRoot destDir` ensures `destDir` exists as a directory and returns its canonical `OS.FileSys.fullPath`. *)
  val ensureDestRoot : string -> string

  (* `splitParentAndLeaf segs` splits non-empty path segments into `(parentSegs, leafName)`.

     Example: `splitParentAndLeaf ["a", "b", "c.txt"] = (["a", "b"], "c.txt")` *)
  val splitParentAndLeaf : string list -> string list * string

  (* `mkdirsSafe {rootReal, relSegments, onError}` safely creates directories under `rootReal`.

     Verifies canonical containment, refuses to traverse any symlink component,
     and returns `(finalDir, dirsCreated)`. *)
  val mkdirsSafe : {
    rootReal : string,
    relSegments : string list,
    onError : fs_error -> 'a
  } -> string * int

  (* `checkExisting {overwrite, targetPath, onError}` enforces `overwrite` on
     an existing extraction target.

     Removes any pre-existing file or symlink when `overwrite = Overwrite`. *)
  val checkExisting : {
    overwrite : overwrite_policy,
    targetPath : string,
    onError : existing_error -> 'a
  } -> existing_action

  (* `createHardlinkSafe {rootReal, entrySegments, targetRaw, overwrite, onError}`
     safely creates a hard link inside `rootReal`.

     Links only to an already-extracted regular file inside `rootReal`. *)
  val createHardlinkSafe : {
    rootReal : string,
    entrySegments : string list,
    targetRaw : string,
    overwrite : overwrite_policy,
    onError : hardlink_error -> 'a
  } -> {dirsCreated : int, created : bool}

  (* `createSymlinkSafe {rootReal, entrySegments, targetRaw, overwrite, onError}`
     safely creates a contained relative symlink inside `rootReal`.

     Verifies `ArchivePath.isSafeRelativeSymlinkTarget`, creates safe parent
     directories, and enforces `overwrite` before creating the symlink. *)
  val createSymlinkSafe : {
    rootReal : string,
    entrySegments : string list,
    targetRaw : string,
    overwrite : overwrite_policy,
    onError : symlink_error -> 'a
  } -> {dirsCreated : int, created : bool}

  (* `extractFileSafe opts` safely extracts a regular file under `rootReal`.

     Creates parent directories for `#entrySegments opts`, enforces
     `#overwrite opts`, opens a `ByteSink.sink`, streams payload via
     `#writeTo opts`, and restores permissions and modification time. *)
  val extractFileSafe : {
    rootReal : string,
    entrySegments : string list,
    overwrite : overwrite_policy,
    mode : Word32.word option,
    mtime : DateTime.instant option,
    stripSpecial : bool,
    writeTo : ByteSink.sink -> IntInf.int,
    onFsError : fs_error -> 'a,
    onExistingError : existing_error -> 'b
  } -> {dirsCreated : int, extracted : bool, bytesWritten : IntInf.int}

  (* `streamDiskFile {path, chunkSize, onChunk}` reads `path` in chunks of up to `chunkSize` bytes, calling `onChunk` and returning total bytes read. *)
  val streamDiskFile : {
    path : string,
    chunkSize : int,
    onChunk : Word8VectorSlice.slice -> unit
  } -> IntInf.int

  (* `statMeta path` returns filesystem metadata for `path`, following symbolic links. *)
  val statMeta : string -> stat_meta

  (* `lstatMeta path` returns filesystem metadata for `path`, without following a final symbolic link. *)
  val lstatMeta : string -> stat_meta

  (* `applyUnixMode {path, mode, stripSpecial}` applies POSIX permissions to `path` (ignoring platform errors cleanly). *)
  val applyUnixMode : {path : string, mode : Word32.word, stripSpecial : bool} -> unit

  (* `applyMtime {path, instant}` restores `path`'s modification timestamp from `instant`. *)
  val applyMtime : {path : string, instant : DateTime.instant} -> unit

  (* `readSortedNames dir` reads and lexicographically sorts all entry names inside `dir`. *)
  val readSortedNames : string -> string list

  (* One item emitted by `walkDirSorted`. *)
  datatype walk_item =
      WalkFile of {relPath : string, fullPath : string}
    | WalkEmptyDir of {relPath : string, fullPath : string}
    | WalkSymlink of {relPath : string, fullPath : string, target : string}

  (* `walkDirSorted {rootDir, symlinks, includeEmptyDirs, filter}` deterministically walks `rootDir` in sorted lexicographic order. *)
  val walkDirSorted : {
    rootDir : string,
    symlinks : symlink_pack_policy,
    includeEmptyDirs : bool,
    filter : (string -> bool) option
  } -> walk_item list
end
