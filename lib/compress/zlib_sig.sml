(* RFC 1950 ZLIB stream framing over DEFLATE with Adler-32 verification.

   Validates the two-byte CMF/FLG header (method 8, window size up to 32 KiB,
   FCHECK mod 31, and rejecting preset dictionaries with `ZLIB-FDICT`) and the
   big-endian four-byte Adler-32 trailer.

   Area: Compression and archives *)
signature ZLIB =
sig
  (* Parsed RFC 1950 ZLIB header fields.

     `windowBits` is `CINFO + 8` (`8..15`), `flevel` is the compression hint
     (`0..3`), and `hasDict` reports whether `FDICT` is set. *)
  type header = {
    windowBits : int,
    flevel : int,
    hasDict : bool
  }

  (* `compress level data` wraps `data` in an RFC 1950 ZLIB stream at `level`.

     Example: `decompress (compress Deflate.Default (Byte.stringToBytes "zlib test")) = Byte.stringToBytes "zlib test"` *)
  val compress : Deflate.level -> Word8Vector.vector -> Word8Vector.vector

  (* `decompress data` decodes a ZLIB stream using `Deflate.defaultMaxOutput`.

     Raises: `Deflate.CompressError` on invalid headers, preset dictionaries
     (`"ZLIB-FDICT"`), malformed DEFLATE data, output cap exceeded, or Adler-32
     mismatch. *)
  val decompress : Word8Vector.vector -> Word8Vector.vector

  (* `decompressWithLimit maxOut data` decodes a ZLIB stream capped at `maxOut`.

     Pass `SOME n` to bound output to `n` bytes or `NONE` for unbounded output.

     Raises: `Deflate.CompressError` on invalid headers, `"ZLIB-FDICT"`,
     `"OUTPUT-LIMIT"`, malformed DEFLATE data, or Adler-32 mismatch. *)
  val decompressWithLimit : int option -> Word8Vector.vector -> Word8Vector.vector

  (* `decompressWith maxOut data` decodes a ZLIB stream bounded by `IntInf.int option` `maxOut`. *)
  val decompressWith : IntInf.int option -> Word8Vector.vector -> Word8Vector.vector

  (* `inspectHeader data` parses the leading ZLIB header, or `NONE` if invalid.

     Example: `inspectHeader (compress Deflate.Default (Byte.stringToBytes "hi")) = SOME {windowBits = 15, flevel = 2, hasDict = false}` *)
  val inspectHeader : Word8Vector.vector -> header option

  (* ---- Constant-Memory Streaming ZLIB ---- *)

  (* Mutable constant-memory streaming ZLIB decoder (validates CMF/FLG and trailing Adler-32). *)
  type inflater

  (* Mutable constant-memory streaming ZLIB encoder. *)
  type deflater

  (* Byte counters and completion status of a streaming ZLIB codec. *)
  type stats = {
    totalIn : IntInf.int,
    totalOut : IntInf.int,
    finished : bool
  }

  (* `newInflater {maxOutput}` allocates a constant-memory streaming ZLIB decoder capped at `maxOutput` bytes. *)
  val newInflater : {maxOutput : IntInf.int option} -> inflater

  (* `inflateChunk (inf, sl)` decodes compressed slice `sl`, returning emitted output, bytes consumed, and completion flag. *)
  val inflateChunk : inflater * Word8VectorSlice.slice -> {out : Word8Vector.vector, consumed : int, finished : bool}

  (* `inflateInto (inf, sl, emit)` decodes `sl` while streaming output slices directly to `emit` in constant memory. *)
  val inflateInto : inflater * Word8VectorSlice.slice * (Word8VectorSlice.slice -> unit) -> {consumed : int, finished : bool}

  (* `finishInflate inf` asserts that `inf` ended cleanly on a verified Adler-32 trailer. *)
  val finishInflate : inflater -> unit

  (* `inflaterStats inf` returns total input/output byte counts and completion status of `inf`. *)
  val inflaterStats : inflater -> stats

  (* `newDeflater level` allocates a streaming ZLIB encoder at compression effort `level`. *)
  val newDeflater : Deflate.level -> deflater

  (* `deflateChunk (def, sl)` feeds uncompressed bytes `sl` into `def` and returns emitted ZLIB bytes. *)
  val deflateChunk : deflater * Word8VectorSlice.slice -> Word8Vector.vector

  (* `finishDeflate def` flushes DEFLATE, writes the 4-byte Adler-32 trailer, and seals `def`.

     Example: `let val d = newDeflater Deflate.Default val a = deflateChunk (d, Word8VectorSlice.full (Byte.stringToBytes "stream zlib")) val b = finishDeflate d in decompress (Word8Vector.concat [a, b]) = Byte.stringToBytes "stream zlib" end` *)
  val finishDeflate : deflater -> Word8Vector.vector

  (* `deflaterStats def` returns total input/output byte counts and completion status of `def`. *)
  val deflaterStats : deflater -> stats
end
