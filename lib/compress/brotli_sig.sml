(* RFC 7932 Brotli (`.br` and HTTP `Content-Encoding: br`) compression and
   bounded decompression.

   Implements the complete RFC 7932 bitstream specification: variable-width
   window headers (`WBITS` 10..24), empty/metadata/uncompressed/compressed
   meta-blocks, block types and counts, all four literal context modes
   (`LSB6`, `MSB6`, `UTF8`, `Signed`), RLE + Inverse Move-To-Front context
   maps, simple and complex canonical prefix codes, 704-symbol insert-and-copy
   commands, `NPOSTFIX`/`NDIRECT` distance coding with 4-entry recent distance
   ring buffer, the complete 122,784-byte Appendix A static dictionary with all
   121 Appendix B transforms, and pre-allocation window and output caps against
   Brotli decompression bombs.

   Area: Compression and archives *)
signature BROTLI =
sig
  (* Mutable streaming Brotli decoder state. *)
  type inflater

  (* Mutable streaming Brotli encoder state. *)
  type deflater

  (* Byte counters and completion status of a streaming Brotli codec. *)
  type stats = {
    totalIn : IntInf.int,
    totalOut : IntInf.int,
    finished : bool
  }

  (* Default maximum output window size (`16777216` = 16 MiB, RFC 7932 `WBITS = 24`).

     Example: `Brotli.defaultMaxWindowBytes = 16777216` *)
  val defaultMaxWindowBytes : int

  (* Decompression options bounding window and total decoded output size. *)
  type decode_options = {
    maxOutput : IntInf.int option,
    maxWindowBytes : int option
  }

  (* Default decode options (`maxOutput = SOME Deflate.defaultMaxOutput`, `maxWindowBytes = SOME defaultMaxWindowBytes`). *)
  val defaultDecodeOptions : decode_options

  (* `compress level data` compresses `data` into an RFC 7932 Brotli stream at effort `level`.

     Example: `Brotli.decompress (Brotli.compress Deflate.Default (Byte.stringToBytes "hello brotli brotli")) = Byte.stringToBytes "hello brotli brotli"` *)
  val compress : Deflate.level -> Word8Vector.vector -> Word8Vector.vector

  (* `decompress data` decodes an RFC 7932 Brotli stream under `defaultDecodeOptions`.

     Raises: `Deflate.CompressError` on malformed bitstreams, `"BROTLI-WINDOW-LIMIT"`, or `"OUTPUT-LIMIT"`. *)
  val decompress : Word8Vector.vector -> Word8Vector.vector

  (* `decompressWith opts data` decodes an RFC 7932 Brotli stream enforcing `opts`. *)
  val decompressWith : decode_options -> Word8Vector.vector -> Word8Vector.vector

  (* `decompressWithLimit maxOut data` decodes an RFC 7932 Brotli stream capped at `maxOut` output bytes. *)
  val decompressWithLimit : int option -> Word8Vector.vector -> Word8Vector.vector

  (* `newInflater opts` allocates a streaming Brotli decoder enforcing `opts`. *)
  val newInflater : decode_options -> inflater

  (* `inflateChunk (inf, sl)` feeds compressed bytes `sl` into `inf`, returning newly decoded output, bytes consumed, and completion flag. *)
  val inflateChunk : inflater * Word8VectorSlice.slice -> {out : Word8Vector.vector, consumed : int, finished : bool}

  (* `inflateInto (inf, sl, emit)` feeds compressed bytes `sl` into `inf`, streaming output slices directly to `emit`. *)
  val inflateInto :
    inflater * Word8VectorSlice.slice * (Word8VectorSlice.slice -> unit) -> {consumed : int, finished : bool}

  (* `finishInflate inf` finishes decoding any remaining buffered input and asserts clean RFC 7932 stream termination. *)
  val finishInflate : inflater -> Word8Vector.vector

  (* `inflaterStats inf` returns input/output byte counts and completion status of `inf`. *)
  val inflaterStats : inflater -> stats

  (* `newDeflater level` allocates a streaming Brotli encoder at effort `level`. *)
  val newDeflater : Deflate.level -> deflater

  (* `deflateChunk (def, sl)` feeds uncompressed slice `sl` into `def` and returns emitted Brotli meta-block bytes. *)
  val deflateChunk : deflater * Word8VectorSlice.slice -> Word8Vector.vector

  (* `finishDeflate def` flushes any remaining buffered bytes, emits the final empty meta-block, and seals `def`. *)
  val finishDeflate : deflater -> Word8Vector.vector

  (* `deflaterStats def` returns input/output byte counts and completion status of `def`. *)
  val deflaterStats : deflater -> stats
end
