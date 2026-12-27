(* Portable bounded file reads, crash-atomic file replacement, directory
   helpers, and seekable in-place R/W patching over the Standard ML Basis
   Library (replacing ad-hoc POSIX and `BinIO` copies across data formats
   and archives).

   Area: Data structures, binary, and I/O *)
signature FILE_IO =
sig
  (* Raised when a bounded read exceeds its configured byte limit. *)
  exception FileTooLarge of {path : string, limit : IntInf.int}

  (* Open random-access read-write file handle for in-place patching and truncation. *)
  type patch_file

  (* `readBytes path` reads the entire contents of `path` as raw bytes. *)
  val readBytes : string -> Word8Vector.vector

  (* `readBytesBounded (maxBytes, path)` reads `path` strictly capped at `maxBytes` bytes.

     Raises: `FileTooLarge` if `path` exceeds `maxBytes`; `Domain` if `maxBytes < 0`. *)
  val readBytesBounded : IntInf.int * string -> Word8Vector.vector

  (* `readPrefixBytes (maxBytes, path)` reads at most the first `maxBytes` bytes of `path` without raising on larger files.

     Raises: `Domain` if `maxBytes < 0`. *)
  val readPrefixBytes : int * string -> Word8Vector.vector

  (* `readText path` reads the entire contents of `path` as a raw `string`. *)
  val readText : string -> string

  (* `readTextBounded (maxBytes, path)` reads `path` as a `string` capped at `maxBytes` bytes.

     Raises: `FileTooLarge` if `path` exceeds `maxBytes`.

     Raises: `Domain` if `maxBytes < 0`. *)
  val readTextBounded : IntInf.int * string -> string

  (* `writeBytes (path, data)` writes `data` directly to `path`. *)
  val writeBytes : string * Word8Vector.vector -> unit

  (* `writeText (path, text)` writes `text` directly to `path`. *)
  val writeText : string * string -> unit

  (* `withAtomicFile path f` runs `f` on a sibling temp sink, flushes, closes, and atomically renames onto `path`.

     Removes the temporary file if `f` or the rename raises an exception. *)
  val withAtomicFile : string -> (ByteSink.sink -> 'a) -> 'a

  (* `writeBytesAtomic (path, data)` atomically replaces `path` with `data`. *)
  val writeBytesAtomic : string * Word8Vector.vector -> unit

  (* `writeTextAtomic (path, text)` atomically replaces `path` with `text`. *)
  val writeTextAtomic : string * string -> unit

  (* `withPatchFile path f` opens `path` for in-place random-access writes and guarantees closing on exit. *)
  val withPatchFile : string -> (patch_file -> 'a) -> 'a

  (* `patchWriteAt (pf, offset, sl)` writes all bytes of `sl` at byte `offset` in `pf`.

     Raises: `Subscript` if `offset < 0`; `IO.Io` if `pf` is closed or a short write occurs. *)
  val patchWriteAt : patch_file * IntInf.int * Word8VectorSlice.slice -> unit

  (* `patchTruncate (pf, newSize)` truncates or extends `pf` to `newSize` bytes.

     Raises: `Domain` if `newSize < 0`; `IO.Io` if `pf` is closed. *)
  val patchTruncate : patch_file * IntInf.int -> unit

  (* `mkdirs dir` creates `dir` and any missing parent directories (idempotent if `dir` exists). *)
  val mkdirs : string -> unit

  (* `removeTree path` recursively removes `path` (file, symlink, or directory tree); succeeds if absent. *)
  val removeTree : string -> unit
end
