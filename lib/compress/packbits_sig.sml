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
end
