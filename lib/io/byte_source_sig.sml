(* Cross-platform 64-bit random-access read-only byte sources (promoted from
   `lib/archive` `ArchiveIo`).

   Area: Data structures, binary, and I/O *)
signature BYTE_SOURCE =
sig
  (* A random-access read-only byte source with known total byte length. *)
  type source

  (* `fromBytes v` wraps `v` as a zero-copy in-memory random-access source.

     Example: `ByteSource.size (ByteSource.fromBytes (Byte.stringToBytes "abc")) = IntInf.fromInt 3` *)
  val fromBytes : Word8Vector.vector -> source

  (* `fromFile path` opens `path` for 64-bit random-access reading via `BinPrimIO`.

     Raises: `IO.Io` if `path` cannot be opened or is not seekable. *)
  val fromFile : string -> source

  (* `fromReader {size, readAt, close}` wraps a custom random-access reader.

     Raises: `Subscript` if `size < 0`. *)
  val fromReader : {
    size : IntInf.int,
    readAt : IntInf.int * int -> Word8Vector.vector,
    close : unit -> unit
  } -> source

  (* `concatSources srcs` creates a virtual 64-bit random-access source spanning `srcs` in order.

     Handles partial short reads cleanly without skipping unread trailing bytes
     and closes every underlying source when closed. *)
  val concatSources : source list -> source

  (* `size src` returns the total byte length of `src`. *)
  val size : source -> IntInf.int

  (* `readAt (src, offset, len)` reads up to `len` bytes starting at `offset`.

     Raises: `Subscript` if `offset < 0` or `len < 0`. *)
  val readAt : source * IntInf.int * int -> Word8Vector.vector

  (* `readExact (src, offset, len)` reads exactly `len` bytes starting at `offset`.

     Raises: `IO.Io` if fewer than `len` bytes are available. *)
  val readExact : source * IntInf.int * int -> Word8Vector.vector

  (* `close src` releases any underlying handle (idempotent). *)
  val close : source -> unit
end
