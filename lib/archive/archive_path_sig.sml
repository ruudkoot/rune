(* Archive member path normalization, Zip-Slip prevention, and relative
   symlink/hardlink jail verification shared across Rune archive libraries.

   Area: Compression and archives *)
signature ARCHIVE_PATH =
sig
  (* Path-safety violation reasons detected by `validateSafePath`. *)
  datatype path_issue =
      EmptyPath
    | NulByte
    | AbsolutePath
    | DrivePrefix
    | ParentTraversal
    | ControlCharacter

  (* Result of validating and normalizing an archive member path. *)
  datatype path_check =
      SafePath of string
    | UnsafePath of path_issue

  (* `normalizeSeparators s` converts all MS-DOS `\` separators in `s` to `/`.

     Example: `normalizeSeparators "a\\b\\c.txt" = "a/b/c.txt"` *)
  val normalizeSeparators : string -> string

  (* `validateSafePath name` normalizes `\` to `/`, strips redundant `.` segments, and rejects Zip-Slip / absolute / drive / NUL / control paths.

     Example: `validateSafePath "a/b/c.txt" = SafePath "a/b/c.txt" andalso validateSafePath "../etc/passwd" = UnsafePath ParentTraversal` *)
  val validateSafePath : string -> path_check

  (* `isSafeRelativeSymlinkTarget {entryPath, linkTarget}` verifies that resolving `linkTarget` relative to `entryPath` stays strictly inside the archive root.

     Example: `isSafeRelativeSymlinkTarget {entryPath = "a/b/link", linkTarget = "../c.txt"} andalso not (isSafeRelativeSymlinkTarget {entryPath = "a/link", linkTarget = "../../etc/passwd"})` *)
  val isSafeRelativeSymlinkTarget : {entryPath : string, linkTarget : string} -> bool

  (* `splitSegments cleanPath` splits a normalized path into non-empty path segments.

     Example: `splitSegments "a/b/c.txt" = ["a", "b", "c.txt"]` *)
  val splitSegments : string -> string list

  (* `filespecPosition path` returns the 0-based byte offset of the filename component following the last `/` or `\` (used by ARJ header `entry_pos`).

     Example: `filespecPosition "dir/sub/file.txt" = 8 andalso filespecPosition "file.txt" = 0` *)
  val filespecPosition : string -> int
end
