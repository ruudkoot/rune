(* Cross-platform 64-bit random-access byte sources and seekable/streaming
   byte sinks for `lib/zip`.

   Supports in-memory `Word8Vector.vector`, standard Basis `BinPrimIO` disk
   files (portable across Linux, macOS, and Windows), and caller-supplied
   custom readers and writers.

   Area: Compression *)
signature ZIP_SOURCE =
sig
  (* A random-access read-only byte source with known total byte size. *)
  type source

  (* A sequential byte sink with optional random-access backpatching support. *)
  type sink

  (* `fromBytes v` wraps `v` as a zero-copy in-memory random-access source.

     Example: `size (fromBytes (Byte.stringToBytes "PK")) = IntInf.fromInt 2` *)
  val fromBytes : Word8Vector.vector -> source

  (* `fromFile path` opens `path` for 64-bit random-access reading via `BinPrimIO`.

     Raises: `IO.Io` / `OS.SysErr` if `path` cannot be opened or is not seekable. *)
  val fromFile : string -> source

  (* `fromReader {size, readAt, close}` wraps a custom random-access reader.

     `readAt (offset, len)` must return up to `len` bytes starting at `offset`
     (a shorter vector indicates EOF). *)
  val fromReader : {
    size : IntInf.int,
    readAt : IntInf.int * int -> Word8Vector.vector,
    close : unit -> unit
  } -> source

  (* `size src` returns the total byte length of `src`. *)
  val size : source -> IntInf.int

  (* `readAt (src, offset, len)` reads up to `len` bytes from `src` starting at `offset`.

     Raises: `Subscript` if `offset < 0` or `len < 0`. *)
  val readAt : source * IntInf.int * int -> Word8Vector.vector

  (* `readExact (src, offset, len)` reads exactly `len` bytes starting at `offset`.

     Raises: `IO.Io` if fewer than `len` bytes are available. *)
  val readExact : source * IntInf.int * int -> Word8Vector.vector

  (* `closeSource src` releases any underlying OS handle (idempotent). *)
  val closeSource : source -> unit

  (* `toBytes ()` allocates an in-memory seekable sink and a finalizer returning the written vector.

     Example: `let val (s, finish) = toBytes () in writeBytes (s, Byte.stringToBytes "ab"); patchAt (s, IntInf.fromInt 0, Word8VectorSlice.full (Byte.stringToBytes "Z")); Byte.bytesToString (finish ()) end = "Zb"` *)
  val toBytes : unit -> sink * (unit -> Word8Vector.vector)

  (* `toBytesBounded maxBytes` allocates an in-memory seekable sink capped at `maxBytes`. *)
  val toBytesBounded : int -> sink * (unit -> Word8Vector.vector)

  (* `toFile path` opens or truncates `path` as a seekable binary file sink. *)
  val toFile : string -> sink

  (* `toOutstream out` wraps a sequential (non-seekable) `BinIO.outstream` as a streaming sink.

     Does not close `out` when `closeSink` is called. *)
  val toOutstream : BinIO.outstream -> sink

  (* `toWriter {write, seekAndWrite, flush, close}` wraps a custom byte sink. *)
  val toWriter : {
    write : Word8VectorSlice.slice -> unit,
    seekAndWrite : (IntInf.int * Word8VectorSlice.slice -> unit) option,
    flush : unit -> unit,
    close : unit -> unit
  } -> sink

  (* `position s` returns the total number of sequential bytes written to `s`. *)
  val position : sink -> IntInf.int

  (* `isSeekable s` is `true` iff `s` supports `patchAt`. *)
  val isSeekable : sink -> bool

  (* `writeSlice (s, sl)` appends `sl` to `s`. *)
  val writeSlice : sink * Word8VectorSlice.slice -> unit

  (* `writeBytes (s, v)` appends `v` to `s`. *)
  val writeBytes : sink * Word8Vector.vector -> unit

  (* `patchAt (s, offset, sl)` overwrites bytes at `offset` on a seekable sink and restores the write cursor.

     Raises: `IO.Io` if `s` is not seekable. *)
  val patchAt : sink * IntInf.int * Word8VectorSlice.slice -> unit

  (* `flushSink s` flushes buffered output to the underlying device. *)
  val flushSink : sink -> unit

  (* `closeSink s` flushes and closes `s` (idempotent). *)
  val closeSink : sink -> unit
end
