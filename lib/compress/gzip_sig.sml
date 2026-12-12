(* RFC 1952 GZIP single-member and multi-member stream compression and decoding.

   Supports all RFC 1952 header flags (`FTEXT`, `FHCRC`, `FEXTRA`, `FNAME`,
   `FCOMMENT`), deterministic header defaults (`mtime = 0`, `os = 255`),
   IEEE 802.3 CRC-32 and `ISIZE mod 2^32` trailer verification, and bounded
   output across concatenated multi-member streams.

   Area: Compression *)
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

  (* `decompressWithHeader maxOut data` inflates GZIP data returning first header and payload.

     Handles single-member and concatenated multi-member streams while
     enforcing `maxOut` across the combined output.

     Raises: `Deflate.CompressError` on invalid headers, `"OUTPUT-LIMIT"`,
     corrupt DEFLATE data, CRC-32 mismatch, or ISIZE mismatch. *)
  val decompressWithHeader :
    int option -> Word8Vector.vector -> {header : header, data : Word8Vector.vector}
end
