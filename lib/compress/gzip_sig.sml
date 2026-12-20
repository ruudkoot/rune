(* RFC 1952 GZIP single-member and multi-member stream compression and decoding.

   Supports all RFC 1952 header flags (`FTEXT`, `FHCRC`, `FEXTRA`, `FNAME`,
   `FCOMMENT`), deterministic header defaults (`mtime = 0`, `os = 255`),
   IEEE 802.3 CRC-32 and `ISIZE mod 2^32` trailer verification, and bounded
   output across concatenated multi-member streams.

   Area: Compression and archives *)
signature GZIP =
sig
  (* RFC 1952 GZIP member header metadata. *)
  type header = {
    mtime : Word32.word,
    os : Word8.word,
    filename : string option,
    comment : string option,
    extra : Word8Vector.vector option
  }

  (* Deterministic default header: `mtime = 0w0`, `os = 0w255` (unknown).

     Example: `#mtime defaultHeader = 0w0 andalso #os defaultHeader = 0w255` *)
  val defaultHeader : header

  (* `isGzip data` is `true` when `data` begins with magic bytes 0x1F 0x8B.

     Example: `isGzip (compress Deflate.Default (Byte.stringToBytes "svg"))` *)
  val isGzip : Word8Vector.vector -> bool

  (* `compress level data` compresses `data` as a deterministic GZIP member.

     Uses `defaultHeader` so repeated calls on identical input produce
     byte-for-byte identical output.

     Example: `decompress (compress Deflate.Default (Byte.stringToBytes "hello gzip")) = Byte.stringToBytes "hello gzip"` *)
  val compress : Deflate.level -> Word8Vector.vector -> Word8Vector.vector

  (* `compressWithHeader (level, hdr) data` compresses `data` with header `hdr`.

     Raises: `Deflate.CompressError` if `extra` exceeds 65535 bytes or if
     `filename` or `comment` contains a NUL byte. *)
  val compressWithHeader : Deflate.level * header -> Word8Vector.vector -> Word8Vector.vector

  (* `decompress data` inflates a single-member or multi-member GZIP stream.

     Uses `Deflate.defaultMaxOutput` across the full concatenated output.

     Raises: `Deflate.CompressError` on invalid headers, corrupt DEFLATE data,
     output cap exceeded, CRC-32 mismatch, or ISIZE mismatch. *)
  val decompress : Word8Vector.vector -> Word8Vector.vector

  (* `decompressWithLimit maxOut data` inflates GZIP data capped at `maxOut`.

     Pass `SOME n` to bound total output across all members to `n` bytes or
     `NONE` for unbounded output.

     Raises: `Deflate.CompressError` on invalid headers, `"OUTPUT-LIMIT"`,
     corrupt DEFLATE data, CRC-32 mismatch, or ISIZE mismatch. *)
  val decompressWithLimit : int option -> Word8Vector.vector -> Word8Vector.vector

  (* `decompressWith maxOut data` inflates GZIP data bounded by `IntInf.int option` `maxOut`. *)
  val decompressWith : IntInf.int option -> Word8Vector.vector -> Word8Vector.vector

  (* `decompressWithHeader maxOut data` inflates GZIP data returning first header and payload.

     Handles single-member and concatenated multi-member streams while
     enforcing `maxOut` across the combined output.

     Raises: `Deflate.CompressError` on invalid headers, `"OUTPUT-LIMIT"`,
     corrupt DEFLATE data, CRC-32 mismatch, or ISIZE mismatch. *)
  val decompressWithHeader :
    int option -> Word8Vector.vector -> {header : header, data : Word8Vector.vector}

  (* ---- Constant-Memory Streaming GZIP ---- *)

  (* Mutable constant-memory streaming GZIP decoder (supports concatenated multi-member `.gz` streams). *)
  type inflater

  (* Mutable constant-memory streaming GZIP encoder. *)
  type deflater

  (* Byte counters and completion status of a streaming GZIP codec. *)
  type stats = {
    totalIn : IntInf.int,
    totalOut : IntInf.int,
    finished : bool
  }

  (* `newInflater {maxOutput}` allocates a constant-memory streaming GZIP decoder capped at `maxOutput` total bytes across all members. *)
  val newInflater : {maxOutput : IntInf.int option} -> inflater

  (* `inflateChunk (inf, sl)` decodes compressed slice `sl`, returning emitted output, bytes consumed, and completion flag. *)
  val inflateChunk :
    inflater * Word8VectorSlice.slice -> {out : Word8Vector.vector, consumed : int, finished : bool}

  (* `inflateInto (inf, sl, emit)` streams decoded slices directly to `emit` in constant memory. *)
  val inflateInto :
    inflater * Word8VectorSlice.slice * (Word8VectorSlice.slice -> unit) -> {consumed : int, finished : bool}

  (* `finishInflate inf` asserts that `inf` ended cleanly on a verified GZIP member trailer boundary. *)
  val finishInflate : inflater -> unit

  (* `inflaterStats inf` returns input/output byte counts and completion status of `inf`. *)
  val inflaterStats : inflater -> stats

  (* `newDeflater level` allocates a streaming GZIP encoder with `defaultHeader`. *)
  val newDeflater : Deflate.level -> deflater

  (* `newDeflaterWithHeader (level, hdr)` allocates a streaming GZIP encoder with explicit header `hdr`. *)
  val newDeflaterWithHeader : Deflate.level * header -> deflater

  (* `deflateChunk (def, sl)` feeds uncompressed bytes `sl` into `def` and returns emitted GZIP bytes. *)
  val deflateChunk : deflater * Word8VectorSlice.slice -> Word8Vector.vector

  (* `finishDeflate def` flushes DEFLATE, writes the 8-byte CRC-32 + ISIZE trailer, and seals `def`.

     Example: `let val d = newDeflater Deflate.Default val a = deflateChunk (d, Word8VectorSlice.full (Byte.stringToBytes "stream gz")) val b = finishDeflate d in decompress (Word8Vector.concat [a, b]) = Byte.stringToBytes "stream gz" end` *)
  val finishDeflate : deflater -> Word8Vector.vector

  (* `deflaterStats def` returns input/output byte counts and completion status of `def`. *)
  val deflaterStats : deflater -> stats
end
