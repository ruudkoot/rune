(* 1-byte-chunk-invariant incremental byte pull buffer for streaming parsers
   and archive readers.

   Area: Data structures, binary, and I/O *)
signature PULL_BUF =
sig
  (* A mutable incremental byte pull buffer. *)
  type t

  (* Raised when `takeExact` reaches end-of-stream with fewer than requested bytes. *)
  exception UnexpectedEof of {wanted : int, got : int}

  (* Raised when total bytes read would exceed a configured `maxBytes` cap. *)
  exception StreamLimitExceeded of {limit : IntInf.int}

  (* `fromChunks {nextChunk, maxBytes}` creates a pull buffer reading slices from `nextChunk`, capped at `maxBytes` if `SOME`.

     Example: `let val done = ref false val pb = PullBuf.fromChunks {nextChunk = fn () => if !done then NONE else (done := true; SOME (Word8VectorSlice.full (Byte.stringToBytes "ab"))), maxBytes = NONE} in Word8Vector.length (PullBuf.takeExact (pb, 2)) = 2 end` *)
  val fromChunks : {
    nextChunk : unit -> Word8VectorSlice.slice option,
    maxBytes : IntInf.int option
  } -> t

  (* `fromBytes v` wraps byte vector `v` as a pull buffer. *)
  val fromBytes : Word8Vector.vector -> t

  (* `fromInstream {instream, chunkSize, maxBytes}` wraps `BinIO.instream` as a pull buffer. *)
  val fromInstream : {
    instream : BinIO.instream,
    chunkSize : int,
    maxBytes : IntInf.int option
  } -> t

  (* `available pb` returns the number of currently buffered unread bytes. *)
  val available : t -> int

  (* `isEof pb` returns `true` iff no unread bytes remain and the source has ended. *)
  val isEof : t -> bool

  (* `totalRead pb` returns total bytes consumed from `pb` so far. *)
  val totalRead : t -> IntInf.int

  (* `ensure (pb, n)` pulls chunks until at least `n` bytes are buffered or EOF is reached; returns actual buffered count. *)
  val ensure : t * int -> int

  (* `peekByte (pb, i)` peeks at buffered byte `i` (`0`-based), pulling chunks if needed, or `NONE` at EOF.

     Raises: `Subscript` if `i < 0`. *)
  val peekByte : t * int -> Word8.word option

  (* `takeExact (pb, n)` consumes and returns exactly `n` bytes.

     Raises: `UnexpectedEof` if fewer than `n` bytes remain; `Domain` if `n < 0`. *)
  val takeExact : t * int -> Word8Vector.vector

  (* `takeUpTo (pb, n)` consumes and returns up to `n` bytes (`0` bytes only at EOF).

     Raises: `Domain` if `n < 0`. *)
  val takeUpTo : t * int -> Word8Vector.vector

  (* `drop (pb, n)` skips up to `n` bytes and returns the number of bytes actually skipped.

     Raises: `Domain` if `n < 0`. *)
  val drop : t * IntInf.int -> IntInf.int
end
