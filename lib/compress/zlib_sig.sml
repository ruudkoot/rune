(* RFC 1950 ZLIB stream framing over DEFLATE with Adler-32 verification.

   Validates the two-byte CMF/FLG header (method 8, window size up to 32 KiB,
   FCHECK mod 31, and rejecting preset dictionaries with `ZLIB-FDICT`) and the
   big-endian four-byte Adler-32 trailer.

   Area: Compression *)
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

  (* `inspectHeader data` parses the leading ZLIB header, or `NONE` if invalid.

     Example: `inspectHeader (compress Deflate.Default (Byte.stringToBytes "hi")) = SOME {windowBits = 15, flevel = 2, hasDict = false}` *)
  val inspectHeader : Word8Vector.vector -> header option
end
