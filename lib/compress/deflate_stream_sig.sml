(* Constant-memory streaming RFC 1951 DEFLATE compression and decompression,
   with opt-in PKWARE Enhanced Deflate (Deflate64, ZIP Method 9) decompression.

   Maintains a fixed 32 KiB (or 64 KiB for Deflate64) circular sliding window
   with 1-byte chunk invariance and exact consumed-byte reporting at stream end
   so framed formats such as ZIP Data Descriptors can locate trailing metadata
   without seeking.

   Area: Compression and archives *)
signature DEFLATE_STREAM =
sig
  (* Mutable streaming inflate state with a 32 KiB (or 64 KiB for Deflate64) window. *)
  type inflater

  (* Mutable streaming deflate state with a 32 KiB sliding history and hash chain. *)
  type deflater

  (* Byte counters and completion status of a streaming codec. *)
  type stats = {
    totalIn : IntInf.int,
    totalOut : IntInf.int,
    finished : bool
  }

  (* Options for creating a streaming inflater.

     `maxOutput` bounds total decompressed output bytes (`SOME n` or `NONE` for
     unbounded). `deflate64` enables PKWARE Enhanced Deflate (64 KiB window,
     distance codes 30-31, and 16-bit extra length on symbol 285) when `true`,
     or enforces strict RFC 1951 when `false`. *)
  type inflate_options = {
    maxOutput : IntInf.int option,
    deflate64 : bool
  }

  (* Default inflate options: `maxOutput = SOME (IntInf.fromInt Deflate.defaultMaxOutput)` and `deflate64 = false`.

     Example: `not (#deflate64 defaultInflateOptions)` *)
  val defaultInflateOptions : inflate_options

  (* `newInflater opts` allocates a fresh streaming inflater configured by `opts`.

     Raises: `Deflate.CompressError` with `"INVALID-LIMIT"` if `maxOutput` is negative. *)
  val newInflater : inflate_options -> inflater

  (* `inflateChunk (inf, sl)` feeds slice `sl` into `inf`, returning emitted output, exact bytes consumed from `sl`, and whether the final block completed.

     When `finished` is `true`, `consumed` stops at the exact byte boundary
     immediately following the final end-of-block symbol, leaving any trailing
     framed bytes (such as a ZIP Data Descriptor or GZIP trailer) unconsumed.

     Raises: `Deflate.CompressError` on malformed bitstreams or `"OUTPUT-LIMIT"`. *)
  val inflateChunk :
    inflater * Word8VectorSlice.slice -> {out : Word8Vector.vector, consumed : int, finished : bool}

  (* `inflateInto (inf, sl, emit)` inflates `sl` while streaming output slices directly to `emit`.

     Raises: `Deflate.CompressError` on malformed bitstreams or `"OUTPUT-LIMIT"`. *)
  val inflateInto :
    inflater * Word8VectorSlice.slice * (Word8VectorSlice.slice -> unit) -> {consumed : int, finished : bool}

  (* `finishInflate inf` asserts that `inf` reached the end of its final block.

     Raises: `Deflate.CompressError` with `"TRUNCATED"` if `inf` is not finished. *)
  val finishInflate : inflater -> unit

  (* `inflaterStats inf` returns total input/output byte counts and completion status of `inf`. *)
  val inflaterStats : inflater -> stats

  (* `decompressDeflate64Slice maxOut sl` inflates one PKWARE Deflate64 (Method 9) stream from `sl`, returning `{data, consumed}`.

     Raises: `Deflate.CompressError` on malformed streams or `"OUTPUT-LIMIT"`.

     Example: `#data (decompressDeflate64Slice (SOME (IntInf.fromInt 64)) (Word8VectorSlice.full (Deflate.compress Deflate.Default (Byte.stringToBytes "hello")))) = Byte.stringToBytes "hello"` *)
  val decompressDeflate64Slice :
    IntInf.int option -> Word8VectorSlice.slice -> {data : Word8Vector.vector, consumed : int}

  (* `newDeflater level` allocates a fresh streaming RFC 1951 deflater at effort `level`. *)
  val newDeflater : Deflate.level -> deflater

  (* `deflateChunk (def, sl)` feeds uncompressed bytes `sl` into `def` and returns any completed compressed output bytes.

     Raises: `Deflate.CompressError` with `"DEFLATE-FINISHED"` if called after `finishDeflate`. *)
  val deflateChunk : deflater * Word8VectorSlice.slice -> Word8Vector.vector

  (* `flushDeflate def` flushes all buffered input as byte-aligned non-final RFC 1951 blocks.

     Raises: `Deflate.CompressError` with `"DEFLATE-FINISHED"` if called after `finishDeflate`. *)
  val flushDeflate : deflater -> Word8Vector.vector

  (* `finishDeflate def` emits the final RFC 1951 block (`bfinal = 1`), byte-aligns, and seals `def`.

     Raises: `Deflate.CompressError` with `"DEFLATE-FINISHED"` if already finished.

     Example: `let val d = newDeflater Deflate.Default val a = deflateChunk (d, Word8VectorSlice.full (Byte.stringToBytes "hello stream")) val b = finishDeflate d in Deflate.decompress (Word8Vector.concat [a, b]) = Byte.stringToBytes "hello stream" end` *)
  val finishDeflate : deflater -> Word8Vector.vector

  (* `deflaterStats def` returns total input/output byte counts and completion status of `def`. *)
  val deflaterStats : deflater -> stats
end
