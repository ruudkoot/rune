(* TIFF PackBits and PDF RunLengthDecode byte-oriented run-length codec.

   Supports TIFF 6.0 PackBits (Tag 32773, where header byte 128 is a no-op)
   and PDF RunLengthDecode (ISO 32000-2 section 7.4.5, where header byte 128
   is End-Of-Data), with bounded output against decompression bombs.

   Area: Compression and archives *)
signature PACK_BITS =
sig
  (* `compress data` encodes `data` in TIFF PackBits format without a trailing 0x80 byte.

     Example: `decompress (compress (Byte.stringToBytes "AAAABBC")) = Byte.stringToBytes "AAAABBC"` *)
  val compress : Word8Vector.vector -> Word8Vector.vector

  (* `compressPdfRunLength data` encodes `data` for PDF RunLengthDecode with a trailing 0x80 EOD byte.

     Example: `decompressPdfRunLength (compressPdfRunLength (Byte.stringToBytes "hello")) = Byte.stringToBytes "hello"` *)
  val compressPdfRunLength : Word8Vector.vector -> Word8Vector.vector

  (* `decompress data` decodes a TIFF PackBits stream using `Deflate.defaultMaxOutput`.

     Treats header byte 128 (0x80) as a no-op per TIFF 6.0 section 9.

     Raises: `Deflate.CompressError` on truncated input or if output exceeds
     `Deflate.defaultMaxOutput` bytes (`"OUTPUT-LIMIT"`). *)
  val decompress : Word8Vector.vector -> Word8Vector.vector

  (* `decompressPdfRunLength data` decodes a PDF RunLengthDecode stream using `Deflate.defaultMaxOutput`.

     Stops decoding at the first header byte 128 (0x80) per ISO 32000-2 section 7.4.5.

     Raises: `Deflate.CompressError` on truncated input or if output exceeds
     `Deflate.defaultMaxOutput` bytes (`"OUTPUT-LIMIT"`). *)
  val decompressPdfRunLength : Word8Vector.vector -> Word8Vector.vector

  (* Byte counters and completion status of a streaming PackBits codec. *)
  type stats = {
    totalIn : IntInf.int,
    totalOut : IntInf.int,
    finished : bool
  }

  (* Bounded decompression options for PackBits/RunLength streams (`IntInf.int option` limit). *)
  type decode_options = {
    eodOn128 : bool,
    maxOutput : IntInf.int option
  }

  (* Default PackBits decode options: `eodOn128 = false` and `maxOutput = SOME Deflate.defaultMaxOutput`. *)
  val defaultDecodeOptions : decode_options

  (* Mutable streaming PackBits decoder state. *)
  type inflater

  (* Mutable streaming PackBits encoder state. *)
  type deflater

  (* `decompressWith {eodOn128, maxOutput} data` decodes PackBits data with explicit EOD and size controls.

     When `eodOn128` is `true`, header byte 128 stops decoding (PDF mode); when
     `false`, header byte 128 is skipped as a no-op (TIFF mode). Pass
     `SOME n` in `maxOutput` to bound output to `n` bytes or `NONE` for
     unbounded output.

     Raises: `Deflate.CompressError` on negative `maxOutput` (`"INVALID-LIMIT"`),
     truncated runs (`"TRUNCATED"`), or exceeded `maxOutput` (`"OUTPUT-LIMIT"`).

     Example: `decompressWith {eodOn128 = true, maxOutput = SOME 16} (Word8Vector.fromList [0wxFE, 0wx41, 0wx80, 0wx00, 0wx42]) = Byte.stringToBytes "AAA"` *)
  val decompressWith : {eodOn128 : bool, maxOutput : int option}
                       -> Word8Vector.vector -> Word8Vector.vector

  (* `decompressBounded opts data` decodes PackBits data bounded by `IntInf.int option` `maxOutput`. *)
  val decompressBounded : decode_options -> Word8Vector.vector -> Word8Vector.vector

  (* `newInflater opts` allocates a constant-memory streaming PackBits decoder. *)
  val newInflater : decode_options -> inflater

  (* `inflateChunk (inf, sl)` decodes PackBits slice `sl`, returning output, consumed bytes, and completion status. *)
  val inflateChunk :
    inflater * Word8VectorSlice.slice -> {out : Word8Vector.vector, consumed : int, finished : bool}

  (* `inflateInto (inf, sl, emit)` decodes `sl` while streaming output slices directly to `emit`. *)
  val inflateInto :
    inflater * Word8VectorSlice.slice * (Word8VectorSlice.slice -> unit) -> {consumed : int, finished : bool}

  (* `finishInflate inf` verifies no incomplete PackBits run remains at EOF. *)
  val finishInflate : inflater -> unit

  (* `inflaterStats inf` returns input/output byte counts and completion status of `inf`. *)
  val inflaterStats : inflater -> stats

  (* `newDeflater {eodOn128}` allocates a streaming PackBits encoder (emitting trailing `0x80` if `eodOn128`). *)
  val newDeflater : {eodOn128 : bool} -> deflater

  (* `deflateChunk (def, sl)` feeds uncompressed bytes `sl` into `def` and returns PackBits bytes. *)
  val deflateChunk : deflater * Word8VectorSlice.slice -> Word8Vector.vector

  (* `finishDeflate def` flushes any trailing EOD marker (`0x80` if configured) and seals `def`. *)
  val finishDeflate : deflater -> Word8Vector.vector

  (* `deflaterStats def` returns input/output byte counts and completion status of `def`. *)
  val deflaterStats : deflater -> stats
end
