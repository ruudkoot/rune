(* Streams of bytes as values: a connection's two directions behind
   functions, so that what reads and writes bytes -- a protocol, a log, a
   count -- is written once for TCP, a Unix socket, a future TLS session or
   a test's script (docs/plans/lib/net.md, D11). A read waits until there is
   a byte, the end of the stream (0) or the read deadline; a write moves
   some of what it is given.

   `Reader` reads lines, delimited runs and counts with a limit on what it
   holds, which is how a protocol keeps a peer from making it hold too much.
   `toBinIO` and `toTextIO` make the Basis's streams of a stream.

   Area: Networking and protocols

   See also: `NET_CONN`, `NET_ERROR` *)
signature NET_STREAM =
sig
  (* A stream of bytes, both ways. *)
  type stream

  (* `make {name, read, write, shutdownWrite, close, setReadDeadline,
     setWriteDeadline}` is the stream of the functions.

     `read` fills some of a slice (0 at the end), `write` sends some of the
     slices in order. *)
  val make : {name : string,
              read : Word8ArraySlice.slice -> int,
              write : Word8VectorSlice.slice list -> int,
              shutdownWrite : unit -> unit,
              close : unit -> unit,
              setReadDeadline : NetDeadline.t -> unit,
              setWriteDeadline : NetDeadline.t -> unit} -> stream

  (* `name s` is the stream's name, for messages. *)
  val name : stream -> string

  (* `read (s, slice)` reads at least one byte into `slice`, or 0 at the end;
     an empty slice reads nothing. *)
  val read : stream * Word8ArraySlice.slice -> int

  (* `readExactly (s, slice)` fills all of `slice`.

     Raises: `NetError.Error` with `UnexpectedEnd` where the stream ends
     first. *)
  val readExactly : stream * Word8ArraySlice.slice -> unit

  (* `readAll {maxBytes} s` reads everything until the end of `s`, up to `maxBytes` bytes.

     Raises: `NetError.Error` with `NetError.LimitExceeded` if more than `maxBytes` bytes arrive before end of stream, or `Domain` if `maxBytes < 0`. *)
  val readAll : {maxBytes : int} -> stream -> Word8Vector.vector

  (* `write (s, slices)` writes some of the slices, in order: how many bytes. *)
  val write : stream * Word8VectorSlice.slice list -> int

  (* `writeAll (s, slices)` writes all of them. *)
  val writeAll : stream * Word8VectorSlice.slice list -> unit

  (* `writeString (s, text)` writes all of `text`. *)
  val writeString : stream * string -> unit

  (* `shutdownWrite s` ends what is written; reading goes on. *)
  val shutdownWrite : stream -> unit

  (* `close s` closes both ways. *)
  val close : stream -> unit

  (* `setReadDeadline (s, d)` sets the deadline of the reads. *)
  val setReadDeadline : stream * NetDeadline.t -> unit

  (* `setWriteDeadline (s, d)` sets the deadline of the writes. *)
  val setWriteDeadline : stream * NetDeadline.t -> unit

  (* `limit (s, n)` is `s` read for at most `n` more bytes, then ended: a
     body of a known length. Writes go to `s`. *)
  val limit : stream * Position.int -> stream

  (* `copy (from, to)` copies what `from` gives until its end: how many
     bytes. *)
  val copy : stream * stream -> Position.int

  (* `scripted pieces` is a stream whose reads give the pieces, then the end,
     and the function that gives what was written to it: a peer for a test.

     A read gives at most one piece.

     Example: `let val (s, written) = scripted [Byte.stringToBytes "hi"] in writeString (s, "yo"); Byte.bytesToString (readAll {maxBytes = 1024} s) = "hi" andalso Byte.bytesToString (written ()) = "yo" end = true` *)
  val scripted : Word8Vector.vector list -> stream * (unit -> Word8Vector.vector)

  (* Reading with a buffer that holds what came beyond what was asked for. *)
  structure Reader :
  sig
    (* A reader of a stream. *)
    type reader

    (* `new (s, size)` is a reader of `s` that reads `size` bytes at a time. *)
    val new : stream * int -> reader

    (* `read (r, slice)` reads as `NetStream.read` does, what is held first. *)
    val read : reader * Word8ArraySlice.slice -> int

    (* `line (r, max)` is the next line, without its LF or CRLF, or `NONE` at
       the end; the last line need not end with LF.

       Raises: `Domain` when `max` is negative, and `NetError.Error` with
       `LimitExceeded` where no LF comes in `max` bytes.

       Example: `let val (s, _) = scripted [Byte.stringToBytes "a\r\nb"] val r = new (s, 8) in line (r, 80) = SOME "a" andalso line (r, 80) = SOME "b" andalso line (r, 80) = NONE end = true` *)
    val line : reader * int -> string option

    (* `until (r, delimiter, max)` is what comes before the next `delimiter`,
       which is read and dropped, or `NONE` at the end.

       Raises: `Domain` when `max` is negative, `NetError.Error` with
       `LimitExceeded` where it does not come in `max` bytes, and
       `UnexpectedEnd` where the stream ends after some bytes and before it. *)
    val until : reader * Word8Vector.vector * int -> Word8Vector.vector option

    (* `exactly (r, n)` is the next `n` bytes.

       Raises: `NetError.Error` with `UnexpectedEnd` where the stream ends
       first. *)
    val exactly : reader * int -> Word8Vector.vector

    (* `peek (r, n)` is up to `n` bytes that come next, read but not taken:
       fewer only at the end. *)
    val peek : reader * int -> Word8Vector.vector

    (* `buffered r` is how many bytes the reader holds. *)
    val buffered : reader -> int

    (* `rest r` is the rest of the stream, the bytes held first. *)
    val rest : reader -> stream
  end

  (* Writing with a buffer, sent when full or flushed. *)
  structure Writer :
  sig
    (* A writer to a stream. *)
    type writer

    (* `new (s, size)` buffers up to `size` bytes for `s`. *)
    val new : stream * int -> writer

    (* `write (w, slice)` adds `slice` to what is sent. *)
    val write : writer * Word8VectorSlice.slice -> unit

    (* `writeString (w, text)` adds `text`. *)
    val writeString : writer * string -> unit

    (* `flush w` sends what is buffered. *)
    val flush : writer -> unit

    (* `buffered w` is how many bytes wait to be sent. *)
    val buffered : writer -> int
  end

  (* `toBinIO s` is a stream of `BinIO` for each direction of `s`.

     Closing the output ends what is written, closing the input closes `s`. A
     failure arrives as `IO.Io` with `NetError.Error` as its cause. *)
  val toBinIO : stream -> BinIO.instream * BinIO.outstream

  (* `toTextIO s` is the same for `TextIO`: bytes as characters, with no
     translation of lines. *)
  val toTextIO : stream -> TextIO.instream * TextIO.outstream
end
