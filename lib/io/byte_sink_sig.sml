(* Sequential and seekable byte sinks with bounded in-memory buffers and
   fixed-memory range copying (promoted from `lib/archive` `ArchiveIo`).

   Area: Data structures, binary, and I/O *)
signature BYTE_SINK =
sig
  (* A sequential byte sink with optional random-access backpatching support. *)
  type sink

  (* Raised when a bounded sink would exceed its configured `maxBytes` cap. *)
  exception CapacityExceeded

  (* `toBytes ()` allocates an in-memory seekable sink and a finalizer returning the written vector.

     Example: `let val (s, finish) = ByteSink.toBytes () in ByteSink.writeBytes (s, Byte.stringToBytes "hi"); Byte.bytesToString (finish ()) end = "hi"` *)
  val toBytes : unit -> sink * (unit -> Word8Vector.vector)

  (* `toBytesBounded maxBytes` allocates an in-memory seekable sink capped at `maxBytes`.

     Raises: `Domain` if `maxBytes < 0`; writes exceeding `maxBytes` raise `CapacityExceeded`. *)
  val toBytesBounded : int -> sink * (unit -> Word8Vector.vector)

  (* `toFile path` opens or truncates `path` as a seekable binary file sink. *)
  val toFile : string -> sink

  (* `toOutstream out` wraps a sequential non-seekable `BinIO.outstream` as a sink. *)
  val toOutstream : BinIO.outstream -> sink

  (* `toWriter {write, seekAndWrite, flush, close}` wraps a custom byte sink. *)
  val toWriter : {
    write : Word8VectorSlice.slice -> unit,
    seekAndWrite : (IntInf.int * Word8VectorSlice.slice -> unit) option,
    flush : unit -> unit,
    close : unit -> unit
  } -> sink

  (* `position s` returns the total sequential bytes written to `s`. *)
  val position : sink -> IntInf.int

  (* `isSeekable s` is `true` iff `s` supports `patchAt`. *)
  val isSeekable : sink -> bool

  (* `writeSlice (s, sl)` appends slice `sl` to `s`. *)
  val writeSlice : sink * Word8VectorSlice.slice -> unit

  (* `writeBytes (s, v)` appends vector `v` to `s`. *)
  val writeBytes : sink * Word8Vector.vector -> unit

  (* `writeString (s, text)` appends the raw bytes of `text` to `s`. *)
  val writeString : sink * string -> unit

  (* `patchAt (s, offset, sl)` overwrites bytes at `offset` and restores the cursor.

     Raises: `IO.Io` if `s` is not seekable. *)
  val patchAt : sink * IntInf.int * Word8VectorSlice.slice -> unit

  (* `flush s` flushes buffered output to the underlying device. *)
  val flush : sink -> unit

  (* `close s` flushes and closes `s` (idempotent). *)
  val close : sink -> unit

  (* `copyRange {src, offset, length, dst}` streams `length` bytes from `src` at `offset` into `dst` in fixed 64 KiB chunks. *)
  val copyRange : {
    src : ByteSource.source,
    offset : IntInf.int,
    length : IntInf.int,
    dst : sink
  } -> unit
end
