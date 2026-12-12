(* Safe filesystem extraction and deterministic directory traversal primitives
   shared across Rune archive libraries.

   Area: Compression *)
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

  (* Policy for symbolic links encountered during directory packing. *)
  datatype symlink_pack_policy =
      PackFollow
    | PackStoreLink
    | PackSkip

  (* Summary returned by directory extraction routines. *)
  type extract_report = {
    filesExtracted : int,
    dirsCreated : int,
    symlinksCreated : int,
    entriesSkipped : int,
    bytesWritten : IntInf.int
  }

  (* Failure categories reported by `mkdirsSafe` via caller error callbacks. *)
  datatype fs_error =
      EscapedRoot of string
    | SymlinkTraversal of string
    | BlockedByFile of string

  (* `pathExists path` is `true` if `path` exists as a regular file, directory, or symlink (including dangling symlinks). *)
  val pathExists : string -> bool

  (* `mkdirsSafe {rootReal, relSegments, onError}` safely creates directories under `rootReal`.

     Verifies canonical containment, refuses to traverse any symlink component,
     and returns `(finalDir, dirsCreated)`. *)
  val mkdirsSafe : {
    rootReal : string,
    relSegments : string list,
    onError : fs_error -> 'a
  } -> string * int

  (* `modeBitsToPosix {mode, stripSpecial}` converts Unix permission bits (`0o0000..0o7777`) to `Posix.FileSys.S.mode`, stripping setuid/setgid when `stripSpecial = true`. *)
  val modeBitsToPosix : {mode : Word32.word, stripSpecial : bool} -> Posix.FileSys.S.mode

  (* `posixModeToWord32 st` extracts permission bits (`0o0000..0o0777`) from a `Posix.FileSys.ST.stat` record. *)
  val posixModeToWord32 : Posix.FileSys.ST.stat -> Word32.word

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
