(* Portable bounded file reads and crash-atomic file replacement over the
   Standard ML Basis Library (replacing nine ad-hoc POSIX and `BinIO` copies
   across data formats and archives).

   Area: Data structures, binary, and I/O *)
signature FILE_IO =
sig
  (* Raised when a bounded read exceeds its configured byte limit. *)
  exception FileTooLarge of {path : string, limit : IntInf.int}

  (* `readBytes path` reads the entire contents of `path` as raw bytes. *)
  val readBytes : string -> Word8Vector.vector

  (* `readBytesBounded (maxBytes, path)` reads `path` strictly capped at `maxBytes` bytes.

     Raises: `FileTooLarge` if `path` exceeds `maxBytes`; `Domain` if `maxBytes < 0`. *)
  val readBytesBounded : IntInf.int * string -> Word8Vector.vector

  (* `readText path` reads the entire contents of `path` as a raw `string`. *)
  val readText : string -> string

  (* `readTextBounded (maxBytes, path)` reads `path` as a `string` capped at `maxBytes` bytes.

     Raises: `FileTooLarge` if `path` exceeds `maxBytes`. *)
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
end
