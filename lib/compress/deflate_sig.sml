(* RFC 1951 raw DEFLATE compression and bounded decompression.

   Supports stored (`00`), fixed Huffman (`01`), and dynamic Huffman (`10`)
   blocks on both compression and decompression, with a default 256 MiB output
   cap (`defaultMaxOutput`) against decompression bombs.

   Area: Compression and archives *)
signature DEFLATE =
sig
  (* Compression effort level trading speed against compressed size.

     `Store` emits uncompressed stored blocks; `Fast`, `Default`, and `Best`
     run 32 KiB hash-chain LZ77 with length-limited canonical Huffman coding
     and pick the smallest of stored, fixed, and dynamic per block. *)
  datatype level = Store | Fast | Default | Best

  (* Raised on malformed streams, checksum failures, or exceeded output caps.

     `code` identifies the failure category (such as `"OUTPUT-LIMIT"`,
     `"TRUNCATED"`, `"BAD-NLEN"`, `"INVALID-HUFFMAN"`, `"INVALID-DIST"`,
     `"ZLIB-FDICT"`, or `"GZIP-CRC"`), `message` explains the cause, and
     `byteOffset` locates the failing input byte. *)
  exception CompressError of {code : string, message : string, byteOffset : int}

  (* Default decompression output cap (256 MiB, 268435456 bytes) against zip bombs.

     Example: `defaultMaxOutput = 268435456` *)
  val defaultMaxOutput : int

  (* `compress level data` compresses `data` into an RFC 1951 DEFLATE stream.

     Example: `decompress (compress Default (Byte.stringToBytes "hello hello hello")) = Byte.stringToBytes "hello hello hello"` *)
  val compress : level -> Word8Vector.vector -> Word8Vector.vector

  (* `decompress data` inflates a DEFLATE stream using `defaultMaxOutput`.

     Raises: `CompressError` if `data` is malformed, truncated, or exceeds
     `defaultMaxOutput` bytes.

     Example: `decompress (compress Store (Byte.stringToBytes "abc")) = Byte.stringToBytes "abc"` *)
  val decompress : Word8Vector.vector -> Word8Vector.vector

  (* `decompressWithLimit maxOut data` inflates `data` with output limit `maxOut`.

     Pass `SOME n` to cap output at `n` bytes or `NONE` for unbounded output.

     Raises: `CompressError` with code `"OUTPUT-LIMIT"` if output would exceed
     `maxOut`, or on malformed or truncated input. *)
  val decompressWithLimit : int option -> Word8Vector.vector -> Word8Vector.vector

  (* `decompressWith maxOut data` inflates `data` with `IntInf.int` output limit `maxOut`.

     Raises: `CompressError` with code `"OUTPUT-LIMIT"` if output would exceed
     `maxOut`, `"INVALID-LIMIT"` if negative, or on malformed/truncated input. *)
  val decompressWith : IntInf.int option -> Word8Vector.vector -> Word8Vector.vector

  (* `decompressSlice maxOut sl` inflates one DEFLATE stream from `sl`, returning `{data, consumed}`.

     `consumed` is the exact number of input bytes consumed from `sl` up to
     the byte boundary following the final block, enabling framed formats such
     as ZLIB and GZIP to read trailers immediately after the payload.

     Raises: `CompressError` with code `"OUTPUT-LIMIT"` if output would exceed
     `maxOut`, or on malformed or truncated input. *)
  val decompressSlice :
    int option -> Word8VectorSlice.slice -> {data : Word8Vector.vector, consumed : int}

  (* `decompressSliceWith maxOut sl` inflates one DEFLATE stream from `sl` bounded by `IntInf.int option` `maxOut`. *)
  val decompressSliceWith :
    IntInf.int option -> Word8VectorSlice.slice -> {data : Word8Vector.vector, consumed : int}
end
